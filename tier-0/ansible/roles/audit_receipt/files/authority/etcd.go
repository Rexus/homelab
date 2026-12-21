package main

import (
	"bytes"
	"context"
	"crypto/tls"
	"crypto/x509"
	"encoding/json"
	"errors"
	"io"
	"net"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"
)

const namespace = "/homelab/audit-receipts/v1/"

var unavailable = errors.New("unconfirmed store")

type backend struct {
	Endpoints   []string `json:"endpoints"`
	ClusterID   string   `json:"clusterId"`
	MemberIDs   []string `json:"memberIds"`
	CA          string   `json:"ca"`
	Certificate string   `json:"certificate"`
	PrivateKey  string   `json:"privateKey"`
}

func number(s string) bool {
	n, err := strconv.ParseUint(s, 10, 64)
	return err == nil && n != 0 && strconv.FormatUint(n, 10) == s
}

func (b backend) valid() bool {
	if !number(b.ClusterID) || len(b.Endpoints) < 3 || len(b.Endpoints) != len(b.MemberIDs) {
		return false
	}
	voters, hosts := map[string]bool{}, map[string]bool{}
	for i, endpoint := range b.Endpoints {
		id := b.MemberIDs[i]
		u, err := url.Parse(endpoint)
		if err != nil || u.Scheme != "https" || u.Hostname() == "" || u.User != nil || endpoint != "https://"+u.Host {
			return false
		}
		port, err := strconv.ParseUint(u.Port(), 10, 16)
		host := strings.ToLower(u.Host)
		if err != nil || port == 0 || hosts[host] || !number(id) || voters[id] {
			return false
		}
		voters[id], hosts[host] = true, true
	}
	return true
}

type store struct {
	backend
	client *http.Client
}

func newStore(b backend) (*store, error) {
	pair, roots, err := credentials(b.Certificate, b.PrivateKey, b.CA, x509.ExtKeyUsageClientAuth)
	if err != nil {
		return nil, err
	}
	// Refuse to send any requests to a server that did not even ask for
	// our certificate. Gateway authorization must be commissioned separately.
	dial := func(ctx context.Context, network, addr string) (net.Conn, error) {
		requested := false
		cfg := &tls.Config{MinVersion: tls.VersionTLS13, RootCAs: roots,
			GetClientCertificate: func(*tls.CertificateRequestInfo) (*tls.Certificate, error) {
				requested = true
				return &pair, nil
			}}
		d := tls.Dialer{Config: cfg, NetDialer: &net.Dialer{Timeout: 2 * time.Second}}
		conn, err := d.DialContext(ctx, network, addr)
		if err == nil && !requested {
			conn.Close()
			return nil, invalid
		}
		return conn, err
	}
	return &store{b, &http.Client{
		Timeout:       2500 * time.Millisecond,
		CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
		Transport: &http.Transport{DialTLSContext: dial, DisableCompression: true,
			MaxConnsPerHost: 32, MaxResponseHeaderBytes: 8192, IdleConnTimeout: 15 * time.Second},
	}}, nil
}

// etcd v3 JSON gateway protobuf fields use decimal strings and base64 bytes.
// See https://etcd.io/docs/v3.6/dev-guide/api_grpc_gateway/
type response struct {
	Header struct {
		Cluster  string `json:"cluster_id"`
		Member   string `json:"member_id"`
		Revision string `json:"revision"`
	} `json:"header"`
	Members []struct {
		ID      string `json:"ID"`
		Name    string `json:"name"`
		Learner bool   `json:"isLearner"`
	} `json:"members"`
	Succeeded bool `json:"succeeded"`
	Responses []struct {
		Range *struct {
			Count string `json:"count"`
			More  bool   `json:"more"`
			KVs   []struct {
				Key      []byte `json:"key"`
				Value    []byte `json:"value"`
				Created  string `json:"create_revision"`
				Modified string `json:"mod_revision"`
				Version  string `json:"version"`
				Lease    string `json:"lease"`
			} `json:"kvs"`
		} `json:"response_range"`
	} `json:"responses"`
}

func (db *store) post(ctx context.Context, i int, path string, body any) (response, error) {
	var out response
	req, err := http.NewRequestWithContext(ctx, "POST", db.Endpoints[i]+path, bytes.NewReader(encode(body)))
	if err != nil {
		return out, invalid
	}
	req.Header.Set("Content-Type", "application/json")
	r, err := db.client.Do(req)
	if err != nil {
		return out, unavailable
	}
	defer r.Body.Close()
	if r.StatusCode != http.StatusOK {
		return out, unavailable
	}
	raw, err := io.ReadAll(io.LimitReader(r.Body, 65537))
	var shape any
	if err != nil || len(raw) > 65536 || json.Unmarshal(raw, &shape) != nil ||
		!matches(json.NewDecoder(bytes.NewReader(raw)), shape) || json.Unmarshal(raw, &out) != nil ||
		out.Header.Cluster != db.ClusterID || out.Header.Member != db.MemberIDs[i] {
		return out, invalid
	}
	return out, nil
}

// Verify distinct initialized voters before writing and before returning a
// receipt. Even a healthy majority cannot qualify a different membership.
func (db *store) voter(ctx context.Context, i int) error {
	r, err := db.post(ctx, i, "/v3/cluster/member/list", map[string]bool{"linearizable": true})
	if err != nil {
		return err
	}
	if len(r.Members) != len(db.MemberIDs) {
		return invalid
	}
	seen := map[string]bool{}
	for _, m := range r.Members {
		if m.Learner || strings.TrimSpace(m.Name) == "" || seen[m.ID] {
			return invalid
		}
		seen[m.ID] = true
	}
	for _, id := range db.MemberIDs {
		if !seen[id] {
			return invalid
		}
	}
	return nil
}

func (db *store) quorum(ctx context.Context) (int, error) {
	ctx, cancel := context.WithTimeout(ctx, 2500*time.Millisecond)
	defer cancel()
	type vote struct {
		i   int
		err error
	}
	votes := make(chan vote, len(db.Endpoints))
	jobs := make(chan int, len(db.Endpoints))
	for i := range db.Endpoints {
		jobs <- i
	}
	close(jobs)
	for range min(len(db.Endpoints), 16) {
		go func() {
			for i := range jobs {
				votes <- vote{i, db.voter(ctx, i)}
			}
		}()
	}
	live, first := 0, -1
	for range db.Endpoints {
		v := <-votes
		if v.err == invalid {
			return -1, invalid
		}
		if v.err == nil {
			live++
			if first < 0 {
				first = v.i
			}
		}
	}
	if live <= len(db.Endpoints)/2 {
		return -1, unavailable
	}
	return first, nil
}

type retained struct {
	submission
	ID string `json:"receiptIdentity"`
}

func (db *store) accept(ctx context.Context, s submission, id string) (string, error) {
	i, err := db.quorum(ctx)
	if err != nil {
		return "", err
	}
	keys := []string{namespace + "record/" + s.Content, namespace + "operation/" + s.Operation, namespace + "event/" + s.Event}
	record := encode(retained{s, id})
	index := []byte(s.Content + ":" + id)
	type object = map[string]any
	var comparisons, puts, reads []object
	for j, k := range keys {
		key := []byte(k)
		value := index
		if j == 0 {
			value = record
		}
		comparisons = append(comparisons, object{"key": key, "target": "VERSION", "result": "EQUAL", "version": "0"})
		puts = append(puts, object{"requestPut": object{"key": key, "value": value}})
		reads = append(reads, object{"requestRange": object{"key": key, "serializable": false}})
	}
	// On a lost reply leave the operation pending. Repeating these same
	// comparisons never replaces a previously committed ID or repairs torn state.
	write, err := db.post(ctx, i, "/v3/kv/txn", object{"compare": comparisons, "success": puts})
	if err != nil {
		return "", err
	}
	// All three current keys must be read at a single linearizable snapshot.
	read, err := db.post(ctx, i, "/v3/kv/txn", object{"success": reads})
	if err != nil || !read.Succeeded || len(read.Responses) != len(keys) {
		return "", unavailable
	}
	snapshot, err := strconv.ParseUint(read.Header.Revision, 10, 64)
	written, writeErr := strconv.ParseUint(write.Header.Revision, 10, 64)
	if err != nil || writeErr != nil || written == 0 || written > snapshot {
		return "", unavailable
	}
	var original retained
	var created string
	for j, op := range read.Responses {
		r := op.Range
		if r == nil || r.More {
			return "", unavailable
		}
		if len(r.KVs) == 0 {
			return "", conflict
		}
		if r.Count != "1" || len(r.KVs) != 1 {
			return "", unavailable
		}
		kv := r.KVs[0]
		if string(kv.Key) != keys[j] || kv.Version != "1" || kv.Created != kv.Modified ||
			(kv.Lease != "" && kv.Lease != "0") {
			return "", unavailable
		}
		if j == 0 {
			created = kv.Created
			rev, err := strconv.ParseUint(created, 10, 64)
			if err != nil || rev == 0 || rev > snapshot || !exact(kv.Value, &original) || !hexID.MatchString(original.ID) {
				return "", unavailable
			}
			if original.submission != s {
				return "", conflict
			}
			if write.Succeeded && (id != original.ID || write.Header.Revision != created) {
				return "", unavailable
			}
		} else if kv.Created != created || string(kv.Value) != s.Content+":"+original.ID {
			return "", conflict
		}
	}
	if _, err := db.quorum(ctx); err != nil {
		return "", err
	}
	return original.ID, nil
}
