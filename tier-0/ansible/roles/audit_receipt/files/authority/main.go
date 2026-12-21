// Command audit-receipt accepts terminal evidence. It does not execute, authorize
// or independently verify the service operation described by the producer.
package main

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/sha256"
	"crypto/tls"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"errors"
	"flag"
	"fmt"
	"io"
	"log"
	"net/http"
	"net/netip"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"time"
)

type grant struct {
	Identity string              `json:"identity"`
	Kinds    map[string][]string `json:"kinds"`
}

type config struct {
	Listen      string           `json:"listen"`
	Scope       string           `json:"scope"`
	Certificate string           `json:"certificate"`
	PrivateKey  string           `json:"privateKey"`
	ClientCA    string           `json:"clientCA"`
	Producers   map[string]grant `json:"producers"`
	Etcd        backend          `json:"etcd"`
}

type correlation struct {
	Operation string `json:"operationIdentity"`
	Event     string `json:"eventIdentity"`
	Content   string `json:"contentIdentity"`
	Producer  string `json:"authenticatedProducerIdentity"`
	Scope     string `json:"receiverScopeIdentity"`
}
type submission struct {
	correlation
	Terminal string `json:"terminal"`
}
type receipt struct {
	correlation
	ID string `json:"receiptIdentity"`
}

// Declaration order fixes the producer's compact, sorted JSON encoding.
type terminal struct {
	Decision  string `json:"decision"`
	Event     string `json:"eventIdentity"`
	Kind      string `json:"kind"`
	Operation string `json:"operationIdentity"`
	Outcome   string `json:"outcomeIdentity"`
	Status    string `json:"status"`
	Version   int    `json:"version"`
}

var (
	hexID    = regexp.MustCompile("^[0-9a-f]{64}$")
	slug     = regexp.MustCompile("^[a-z0-9][a-z0-9-]{0,62}$")
	kind     = regexp.MustCompile(`^[a-z][a-z0-9-]{0,62}\.[a-z][a-z0-9-]{0,62}$`)
	decision = regexp.MustCompile("^[a-z][a-z0-9-]{0,62}$")
	invalid  = errors.New("invalid input")
	conflict = errors.New("evidence conflict")
)

func hash(data []byte) string { return fmt.Sprintf("%x", sha256.Sum256(data)) }

// Only called on our fixed wire types, which contain no unsupported values.
func encode(v any) []byte {
	b, err := json.Marshal(v)
	if err != nil {
		panic("invalid wire type")
	}
	return b
}

// encoding/json normally accepts duplicate keys and case variations. Match
// exactly the shape of the typed value, in any object order, once per key.
func matches(d *json.Decoder, target any) bool {
	token, err := d.Token()
	if err != nil || token == nil {
		return false
	}
	switch value := target.(type) {
	case map[string]any:
		if token != json.Delim('{') {
			return false
		}
		for d.More() {
			field, err := d.Token()
			key, ok := field.(string)
			if err != nil || !ok || !matches(d, value[key]) {
				return false
			}
			delete(value, key)
		}
		end, err := d.Token()
		return err == nil && end == json.Delim('}') && len(value) == 0
	case []any:
		if token != json.Delim('[') {
			return false
		}
		for _, item := range value {
			if !matches(d, item) {
				return false
			}
		}
		end, err := d.Token()
		return err == nil && end == json.Delim(']')
	default:
		return token == target
	}
}

func exact(raw []byte, target any) bool {
	if json.Unmarshal(raw, target) != nil {
		return false
	}
	var shape any
	return json.Unmarshal(encode(target), &shape) == nil && matches(json.NewDecoder(bytes.NewReader(raw)), shape)
}

func verifyTerminal(s submission, g grant) bool {
	if !hexID.MatchString(s.Operation) || !hexID.MatchString(s.Event) || !hexID.MatchString(s.Content) {
		return false
	}
	b, err := base64.StdEncoding.Strict().DecodeString(s.Terminal)
	if err != nil || base64.StdEncoding.EncodeToString(b) != s.Terminal || hash(b) != s.Content {
		return false
	}
	var t terminal
	return json.Unmarshal(b, &t) == nil && bytes.Equal(encode(t), b) &&
		t.Version == 1 && t.Status == "committed" && t.Operation == s.Operation && t.Event == s.Event &&
		hexID.MatchString(t.Outcome) && slices.Contains(g.Kinds[t.Kind], t.Decision)
}

type authority struct {
	scope  string
	grants map[string]grant
	store  *store
	slots  chan struct{}
}

func (a *authority) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Cache-Control", "no-store")
	if r.Method != "POST" || r.RequestURI != "/v1/receipts" || r.Header.Get("Content-Type") != "application/json" || r.Header.Get("Content-Encoding") != "" {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	if r.TLS == nil || len(r.TLS.VerifiedChains) == 0 {
		w.WriteHeader(http.StatusForbidden)
		return
	}
	leaf := r.TLS.VerifiedChains[0][0]
	g, ok := a.grants[hash(leaf.Raw)]
	if !ok || leaf.IsCA || !time.Now().Before(leaf.NotAfter) {
		w.WriteHeader(http.StatusForbidden)
		return
	}
	select {
	case a.slots <- struct{}{}:
		defer func() { <-a.slots }()
	default:
		w.WriteHeader(http.StatusServiceUnavailable)
		return
	}
	body, err := io.ReadAll(http.MaxBytesReader(w, r.Body, 4096))
	var s submission
	if err != nil || !exact(body, &s) {
		w.WriteHeader(http.StatusBadRequest)
		return
	}
	if s.Producer != g.Identity || s.Scope != a.scope || !verifyTerminal(s, g) {
		w.WriteHeader(http.StatusForbidden)
		return
	}
	s.Producer, s.Scope = g.Identity, a.scope
	ctx, cancel := context.WithTimeout(r.Context(), 11*time.Second)
	defer cancel()
	var nonce [32]byte
	rand.Read(nonce[:])
	id, err := a.store.accept(ctx, s, fmt.Sprintf("%x", nonce))
	if errors.Is(err, conflict) {
		w.WriteHeader(http.StatusConflict)
		return
	}
	if err != nil || ctx.Err() != nil {
		w.WriteHeader(http.StatusServiceUnavailable)
		return
	}
	w.Header().Set("Content-Type", "application/json")
	w.Write(encode(receipt{s.correlation, id}))
}

func (c config) valid() bool {
	addr, err := netip.ParseAddrPort(c.Listen)
	if err != nil || addr.Port() == 0 || addr.Addr().IsUnspecified() || !slug.MatchString(c.Scope) || len(c.Producers) == 0 || !c.Etcd.valid() {
		return false
	}
	for pin, g := range c.Producers {
		if !hexID.MatchString(pin) || !slug.MatchString(g.Identity) || len(g.Kinds) == 0 {
			return false
		}
		for k, decisions := range g.Kinds {
			if !kind.MatchString(k) || len(decisions) == 0 {
				return false
			}
			for _, v := range decisions {
				if !decision.MatchString(v) {
					return false
				}
			}
		}
	}
	return true
}

func regular(p string, private bool) bool {
	if !filepath.IsAbs(p) || filepath.Clean(p) != p {
		return false
	}
	st, err := os.Lstat(p)
	return err == nil && st.Mode().IsRegular() && st.Size() <= 1<<20 &&
		st.Mode().Perm()&0022 == 0 && (!private || st.Mode().Perm()&0007 == 0)
}

func credentials(certFile, keyFile, caFile string, usage x509.ExtKeyUsage) (tls.Certificate, *x509.CertPool, error) {
	if !regular(certFile, false) || !regular(keyFile, true) || !regular(caFile, false) {
		return tls.Certificate{}, nil, invalid
	}
	pair, err := tls.LoadX509KeyPair(certFile, keyFile)
	if err != nil {
		return pair, nil, invalid
	}
	leaf, err := x509.ParseCertificate(pair.Certificate[0])
	if err != nil || leaf.IsCA || time.Now().Before(leaf.NotBefore) || !time.Now().Before(leaf.NotAfter) ||
		!slices.Contains(leaf.ExtKeyUsage, usage) {
		return pair, nil, invalid
	}
	roots := x509.NewCertPool()
	bundle, err := os.ReadFile(caFile)
	if err != nil || len(bytes.TrimSpace(bundle)) == 0 {
		return pair, nil, invalid
	}
	for len(bytes.TrimSpace(bundle)) > 0 {
		block, rest := pem.Decode(bundle)
		if block == nil || block.Type != "CERTIFICATE" {
			return pair, nil, invalid
		}
		cert, err := x509.ParseCertificate(block.Bytes)
		if err != nil || !cert.IsCA || time.Now().Before(cert.NotBefore) || !time.Now().Before(cert.NotAfter) {
			return pair, nil, invalid
		}
		roots.AddCert(cert)
		bundle = rest
	}
	return pair, roots, nil
}

func prepare(c config) (*http.Server, *store, error) {
	if !c.valid() {
		return nil, nil, invalid
	}
	pair, clients, err := credentials(c.Certificate, c.PrivateKey, c.ClientCA, x509.ExtKeyUsageServerAuth)
	if err != nil {
		return nil, nil, err
	}
	db, err := newStore(c.Etcd)
	if err != nil {
		return nil, nil, err
	}
	a := &authority{c.Scope, c.Producers, db, make(chan struct{}, 32)}
	server := &http.Server{Addr: c.Listen, Handler: a,
		TLSConfig: &tls.Config{MinVersion: tls.VersionTLS13, Certificates: []tls.Certificate{pair},
			ClientCAs: clients, ClientAuth: tls.RequireAndVerifyClientCert, SessionTicketsDisabled: true},
		ReadHeaderTimeout: 3 * time.Second, ReadTimeout: 4 * time.Second, WriteTimeout: 16 * time.Second,
		MaxHeaderBytes: 8192, ErrorLog: log.New(io.Discard, "", 0)}
	server.SetKeepAlivesEnabled(false)
	return server, db, nil
}

func run(args []string) error {
	flags := flag.NewFlagSet("audit-receipt", flag.ContinueOnError)
	path := flags.String("config", "", "absolute configuration path")
	check := flags.Bool("check", false, "validate local configuration without contacting the store")
	cluster := flags.Bool("check-cluster", false, "check configured voting membership without writing")
	if flags.Parse(args) != nil || flags.NArg() != 0 || !regular(*path, false) || *check && *cluster {
		return invalid
	}
	raw, err := os.ReadFile(*path)
	var c config
	if err != nil || len(raw) > 1<<20 || !exact(raw, &c) {
		return invalid
	}
	server, db, err := prepare(c)
	if err != nil || *check {
		return err
	}
	if *cluster {
		_, err = db.quorum(context.Background())
		return err
	}
	return server.ListenAndServeTLS("", "")
}

func main() {
	if run(os.Args[1:]) != nil {
		fmt.Fprintln(os.Stderr, "audit receipt authority unavailable")
		os.Exit(1)
	}
}
