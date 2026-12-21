package main

import (
	"bytes"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"io"
	"log"
	"math/big"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

// All credentials and sockets are ephemeral and private to this test.
type fixture struct {
	cfg                     config
	server, client, backend tls.Certificate
	roots                   *x509.CertPool
}

func must(t *testing.T, err error) {
	t.Helper()
	if err != nil {
		t.Fatal(err)
	}
}

func write(t *testing.T, path string, b []byte) string {
	t.Helper()
	must(t, os.WriteFile(path, b, 0600))
	return path
}

func pki(t *testing.T) *fixture {
	dir := t.TempDir()
	f := &fixture{roots: x509.NewCertPool()}
	caKey, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	must(t, err)
	ca := &x509.Certificate{SerialNumber: big.NewInt(1), Subject: pkix.Name{CommonName: "fixture root"},
		NotBefore: time.Now().Add(-time.Hour), NotAfter: time.Now().Add(time.Hour), KeyUsage: x509.KeyUsageCertSign, IsCA: true, BasicConstraintsValid: true}
	der, err := x509.CreateCertificate(rand.Reader, ca, ca, &caKey.PublicKey, caKey)
	must(t, err)
	root, err := x509.ParseCertificate(der)
	must(t, err)
	f.roots.AddCert(root)
	caFile := write(t, filepath.Join(dir, "root.pem"), pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der}))
	issue := func(serial int64, name string, usage x509.ExtKeyUsage) (tls.Certificate, string, string) {
		key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
		must(t, err)
		leaf := &x509.Certificate{SerialNumber: big.NewInt(serial), Subject: pkix.Name{CommonName: name},
			NotBefore: ca.NotBefore, NotAfter: ca.NotAfter, IPAddresses: []net.IP{net.ParseIP("127.0.0.1")},
			ExtKeyUsage: []x509.ExtKeyUsage{usage}, KeyUsage: x509.KeyUsageDigitalSignature}
		der, err := x509.CreateCertificate(rand.Reader, leaf, root, &key.PublicKey, caKey)
		must(t, err)
		private, err := x509.MarshalPKCS8PrivateKey(key)
		must(t, err)
		certFile := write(t, filepath.Join(dir, name+".pem"), pem.EncodeToMemory(&pem.Block{Type: "CERTIFICATE", Bytes: der}))
		keyFile := write(t, filepath.Join(dir, name+".key"), pem.EncodeToMemory(&pem.Block{Type: "PRIVATE KEY", Bytes: private}))
		pair, err := tls.LoadX509KeyPair(certFile, keyFile)
		must(t, err)
		return pair, certFile, keyFile
	}
	f.cfg = config{Listen: "127.0.0.1:9443", Scope: "protected", ClientCA: caFile, Etcd: backend{CA: caFile, ClusterID: "12585971608760269493"}}
	f.server, f.cfg.Certificate, f.cfg.PrivateKey = issue(2, "authority", x509.ExtKeyUsageServerAuth)
	f.client, _, _ = issue(3, "producer", x509.ExtKeyUsageClientAuth)
	f.backend, f.cfg.Etcd.Certificate, f.cfg.Etcd.PrivateKey = issue(4, "gateway", x509.ExtKeyUsageClientAuth)
	f.cfg.Producers = map[string]grant{hash(f.client.Certificate[0]): {Identity: "operator", Kinds: map[string][]string{"access.retire": {"retired"}}}}
	return f
}

func sample(op, event, outcome string) submission {
	b := encode(terminal{"retired", hash([]byte(event)), "access.retire", hash([]byte(op)), hash([]byte(outcome)), "committed", 1})
	return submission{correlation{hash([]byte(op)), hash([]byte(event)), hash(b), "operator", "protected"}, base64.StdEncoding.EncodeToString(b)}
}

func (f *fixture) serve(t *testing.T) string {
	parsed, db, err := prepare(f.cfg)
	must(t, err)
	t.Cleanup(db.client.CloseIdleConnections)
	s := httptest.NewUnstartedServer(parsed.Handler)
	s.TLS = parsed.TLSConfig
	s.Config.ErrorLog = log.New(io.Discard, "", 0)
	s.StartTLS()
	t.Cleanup(s.Close)
	return s.URL + "/v1/receipts"
}

func (f *fixture) send(t *testing.T, uri string, body []byte, code int, certs ...tls.Certificate) receipt {
	t.Helper()
	client := &http.Client{Timeout: 14 * time.Second, Transport: &http.Transport{DisableKeepAlives: true, TLSClientConfig: &tls.Config{
		Certificates: certs, RootCAs: f.roots, MinVersion: tls.VersionTLS13}}}
	r, err := client.Post(uri, "application/json", bytes.NewReader(body))
	if code == 0 {
		if err == nil {
			r.Body.Close()
			t.Fatal("expected handshake failure")
		}
		return receipt{}
	}
	must(t, err)
	defer r.Body.Close()
	b, err := io.ReadAll(r.Body)
	must(t, err)
	if r.StatusCode != code {
		t.Fatalf("status %d, want %d", r.StatusCode, code)
	}
	var result receipt
	if code == 200 {
		if !exact(b, &result) || !hexID.MatchString(result.ID) {
			t.Fatal("wrong receipt schema")
		}
	} else if len(b) > 0 {
		t.Fatal("unexpected data on error")
	}
	return result
}

func TestAdmission(t *testing.T) {
	f := pki(t)
	c := cluster(t, f, 3)
	uri := f.serve(t)
	s := sample("op", "ev", "out")
	raw := encode(s)
	f.send(t, uri, raw, 0)
	f.send(t, uri, raw, 403, f.backend)
	f.send(t, uri+"?q=1", raw, 400, f.client)
	for _, bad := range [][]byte{
		bytes.Replace(raw, []byte("terminal"), []byte("Terminal"), 1),
		bytes.Replace(raw, []byte("{"), []byte(`{"terminal":"extra",`), 1),
		bytes.Replace(raw, []byte("{"), []byte(`{"extra":true,`), 1),
		append(raw, '{', '}'), bytes.Repeat([]byte("x"), 4097),
	} {
		f.send(t, uri, bad, 400, f.client)
	}
	for _, change := range []func(*submission){
		func(i *submission) { i.Producer = "other" },
		func(i *submission) { i.Scope = "other" },
		func(i *submission) { i.Content = strings.Repeat("0", 64) },
		func(i *submission) { i.Operation = i.Event },
		func(i *submission) { i.Event = i.Content },
		func(i *submission) { i.Terminal = "not-base64" },
	} {
		copy := s
		change(&copy)
		f.send(t, uri, encode(copy), 403, f.client)
	}
	b, err := base64.StdEncoding.DecodeString(s.Terminal)
	must(t, err)
	for _, pair := range [][2]string{{"retired", "refused"}, {"committed", "pending"}, {"access.retire", "other.retire"}, {"{", "{ "}, {"1}", "2}"}} {
		changed := bytes.Replace(b, []byte(pair[0]), []byte(pair[1]), 1)
		other := s
		other.Content = hash(changed)
		other.Terminal = base64.StdEncoding.EncodeToString(changed)
		f.send(t, uri, encode(other), 403, f.client)
	}
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.calls != 0 {
		t.Fatal("denied input reached store")
	}
}

func TestLocalChecksAndReadiness(t *testing.T) {
	f := pki(t)
	c := cluster(t, f, 3)
	path := write(t, filepath.Join(t.TempDir(), "authority.json"), encode(f.cfg))
	check := func(args ...string) error { return run(append([]string{"-config", path}, args...)) }
	must(t, check("-check"))
	must(t, os.Chmod(f.cfg.PrivateKey, 0644))
	if check("-check") == nil {
		t.Fatal("world-readable key")
	}
	must(t, os.Chmod(f.cfg.PrivateKey, 0600))
	if c.calls != 0 {
		t.Fatal("local check contacted store")
	}
	must(t, check("-check-cluster"))
	c.mu.Lock()
	if c.calls != 3 || len(c.rows) > 0 {
		t.Error("membership check wrote or skipped an endpoint")
	}
	c.mu.Unlock()
	for _, change := range []func(*config){
		func(c *config) { c.Etcd.MemberIDs[1] = c.Etcd.MemberIDs[0] },
		func(c *config) { c.Etcd.Endpoints[0] = "http://127.0.0.1:2379" },
		func(c *config) { c.Etcd.Endpoints = c.Etcd.Endpoints[:1]; c.Etcd.MemberIDs = c.Etcd.MemberIDs[:1] },
		func(c *config) { c.PrivateKey = c.Etcd.PrivateKey },
		func(c *config) { c.ClientCA = "relative" },
		func(c *config) { c.ClientCA = c.Certificate },
		func(c *config) { c.Producers = nil },
		func(c *config) { c.Scope = "" }, func(c *config) { c.Listen = "0.0.0.0:1234" },
	} {
		var cfg config
		must(t, json.Unmarshal(encode(f.cfg), &cfg))
		change(&cfg)
		write(t, path, encode(cfg))
		if check("-check") == nil {
			t.Fatal("accepted invalid configuration")
		}
	}
}
