package main

import (
	"bytes"
	"context"
	"crypto/tls"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"net/http/httptest"
	"strconv"
	"strings"
	"sync"
	"testing"
)

// A shared in-memory etcd gateway fixture. Each voter has its own mTLS
// endpoint. This exercises the wire contract, not Raft or disk durability.
type fields = map[string]any
type gateway struct {
	mu                       sync.Mutex
	calls, revision, offline int
	unavailableCalls         int
	rows                     map[string]fields
	fault                    string
}

func cluster(t *testing.T, f *fixture, n int) *gateway {
	c := &gateway{rows: map[string]fields{}, revision: 1}
	for i := range n {
		id := strconv.Itoa(i + 10)
		f.cfg.Etcd.MemberIDs = append(f.cfg.Etcd.MemberIDs, id)
		srv := httptest.NewUnstartedServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if len(r.TLS.VerifiedChains) == 0 || !bytes.Equal(r.TLS.PeerCertificates[0].Raw, f.backend.Certificate[0]) {
				t.Error("missing backend identity")
				w.WriteHeader(403)
				return
			}
			c.mu.Lock()
			defer c.mu.Unlock()
			c.calls++
			if i >= n-c.offline || c.fault == "offline-"+id {
				c.unavailableCalls++
				w.WriteHeader(503)
				return
			}
			if c.fault == "redirect" && r.RequestURI == "/v3/cluster/member/list" {
				http.Redirect(w, r, "/unapproved", http.StatusTemporaryRedirect)
				return
			}
			header := fields{"cluster_id": f.cfg.Etcd.ClusterID, "member_id": id, "revision": strconv.Itoa(c.revision)}
			if i == 0 && c.fault == "foreign" {
				header["cluster_id"] = "1"
			}
			if i == 1 && c.fault == "alias" {
				header["member_id"] = "10"
			}
			result := fields{"header": header}
			switch r.RequestURI {
			case "/v3/cluster/member/list":
				var req struct{ Linearizable bool }
				if json.NewDecoder(r.Body).Decode(&req) != nil || !req.Linearizable {
					t.Error("membership read not linearizable")
					w.WriteHeader(400)
					return
				}
				var members []fields
				for j, key := range f.cfg.Etcd.MemberIDs {
					member := fields{"ID": key, "name": "voter-" + key, "clientURLs": []string{f.cfg.Etcd.Endpoints[j]}}
					if j == 0 {
						switch c.fault {
						case "learner":
							member["isLearner"] = true
						case "uninitialized":
							member["name"] = ""
						case "substituted":
							member["ID"] = "999"
						case "post-write-change":
							if c.revision > 1 {
								member["isLearner"] = true
							}
						}
					}
					members = append(members, member)
				}
				result["members"] = members
			case "/v3/kv/txn":
				if !c.txn(t, w, r, header, result) {
					return
				}
			default:
				t.Errorf("unexpected gateway call")
				w.WriteHeader(400)
				return
			}
			w.Header().Set("Content-Type", "application/json")
			if c.fault == "duplicate" {
				w.Write(bytes.Replace(encode(result), []byte("{"), []byte(`{"header":{},`), 1))
				return
			}
			json.NewEncoder(w).Encode(result)
		}))
		srv.Config.ErrorLog = log.New(io.Discard, "", 0)
		srv.TLS = &tls.Config{MinVersion: tls.VersionTLS13, Certificates: []tls.Certificate{f.server}, ClientAuth: tls.RequireAndVerifyClientCert, ClientCAs: f.roots}
		srv.StartTLS()
		t.Cleanup(srv.Close)
		f.cfg.Etcd.Endpoints = append(f.cfg.Etcd.Endpoints, srv.URL)
	}
	return c
}

func (c *gateway) txn(t *testing.T, w http.ResponseWriter, r *http.Request, header, result fields) bool {
	var q struct {
		Compare []struct {
			Key                     []byte
			Target, Result, Version string
		}
		Success []struct {
			RequestPut   *struct{ Key, Value []byte }
			RequestRange *struct {
				Key          []byte
				Serializable bool
			}
		}
	}
	d := json.NewDecoder(r.Body)
	d.DisallowUnknownFields()
	if err := d.Decode(&q); err != nil || len(q.Success) != 3 {
		t.Errorf("bad transaction %v", err)
		w.WriteHeader(400)
		return false
	}
	if len(q.Compare) != 0 {
		if len(q.Compare) != 3 {
			t.Error("incomplete create guard")
			w.WriteHeader(400)
			return false
		}
		for i, cmp := range q.Compare {
			if cmp.Target != "VERSION" || cmp.Result != "EQUAL" || cmp.Version != "0" ||
				q.Success[i].RequestPut == nil || !bytes.Equal(cmp.Key, q.Success[i].RequestPut.Key) {
				t.Error("unconditional write")
				w.WriteHeader(400)
				return false
			}
			if _, exists := c.rows[string(cmp.Key)]; exists {
				return true
			}
		}
		c.revision++
		rev := strconv.Itoa(c.revision)
		header["revision"] = rev
		for _, cmd := range q.Success {
			put := cmd.RequestPut
			c.rows[string(put.Key)] = fields{"key": put.Key, "value": put.Value, "create_revision": rev, "mod_revision": rev, "version": "1"}
		}
		if c.fault == "lost" {
			conn, _, err := w.(http.Hijacker).Hijack()
			if err != nil {
				t.Error(err)
			} else {
				conn.Close()
			}
			return false
		}
		result["responses"] = []fields{{"response_put": fields{}}, {"response_put": fields{}}, {"response_put": fields{}}}
	} else {
		if c.fault == "no-readback" {
			w.WriteHeader(503)
			return false
		}
		var responses []fields
		for _, cmd := range q.Success {
			if cmd.RequestRange == nil || cmd.RequestRange.Serializable {
				t.Error("invalid current read")
				w.WriteHeader(400)
				return false
			}
			entry := fields{"header": fields{"revision": header["revision"]}}
			if kv, ok := c.rows[string(cmd.RequestRange.Key)]; ok {
				entry["kvs"] = []fields{kv}
				entry["count"] = "1"
			}
			responses = append(responses, fields{"response_range": entry})
		}
		result["responses"] = responses
	}
	result["succeeded"] = true
	return true
}

func (c *gateway) faults(fault string, offline int) {
	c.mu.Lock()
	defer c.mu.Unlock()
	c.fault, c.offline, c.unavailableCalls = fault, offline, 0
}

func TestAtomicRetryAndConflict(t *testing.T) {
	f := pki(t)
	c := cluster(t, f, 3)
	uri := f.serve(t)
	s := sample("a", "b", "outcome")
	c.faults("lost", 0)
	f.send(t, uri, encode(s), 503, f.client)
	c.faults("", 1)
	got := f.send(t, uri, encode(s), 200, f.client)
	if got.correlation != s.correlation {
		t.Fatal("unrelated receipt")
	}
	// Retrying through a fresh authority must return the original acceptance ID.
	if f.send(t, f.serve(t), encode(s), 200, f.client) != got {
		t.Fatal("retry changed receipt")
	}
	for _, other := range []submission{sample("a", "c", "outcome"), sample("d", "b", "outcome"), sample("a", "b", "changed")} {
		f.send(t, uri, encode(other), 409, f.client)
	}
	// A second configured scope must not be a new idempotency namespace.
	other := *f
	other.cfg.Scope = "changed"
	changed := s
	changed.Scope = other.cfg.Scope
	other.send(t, other.serve(t), encode(changed), 409, other.client)
	c.mu.Lock()
	defer c.mu.Unlock()
	record := c.rows[namespace+"record/"+s.Content]
	if len(c.rows) != 3 || c.revision != 2 || !bytes.Equal(record["value"].([]byte), encode(retained{s, got.ID})) {
		t.Fatal("original changed")
	}
}

func TestNoReceiptWithoutQuorumAndLinearizableReadback(t *testing.T) {
	f := pki(t)
	c := cluster(t, f, 5)
	uri := f.serve(t)
	s := sample("a", "b", "outcome")
	send := func(code int) { t.Helper(); f.send(t, uri, encode(s), code, f.client) }
	for _, fault := range []string{"foreign", "alias", "learner", "uninitialized", "substituted", "redirect", "duplicate"} {
		c.faults(fault, 0)
		send(503)
	}
	c.faults("", 3)
	send(503)
	c.mu.Lock()
	if c.revision != 1 {
		t.Error("wrong membership reached writes")
	}
	c.mu.Unlock()
	c.faults("no-readback", 0)
	send(503)
	c.faults("post-write-change", 0)
	send(503)
	c.faults("", 2)
	send(200)
	c.faults("", 3)
	send(503)
}

func TestReconciliationRefusesCorruptState(t *testing.T) {
	f := pki(t)
	c := cluster(t, f, 3)
	uri := f.serve(t)
	s := sample("a", "b", "outcome")
	f.send(t, uri, encode(s), 200, f.client)
	for field, value := range (fields{"lease": "1", "version": "2", "mod_revision": "3", "key": []byte("foreign"), "value": []byte("swapped")}) {
		c.mu.Lock()
		row := c.rows[namespace+"operation/"+s.Operation]
		old, present := row[field]
		row[field] = value
		c.mu.Unlock()
		code := 503
		if field == "value" {
			code = 409
		}
		f.send(t, uri, encode(s), code, f.client)
		c.mu.Lock()
		if present {
			row[field] = old
		} else {
			delete(row, field)
		}
		c.mu.Unlock()
	}
	c.mu.Lock()
	delete(c.rows, namespace+"event/"+s.Event)
	c.mu.Unlock()
	f.send(t, uri, encode(s), 409, f.client)
}

func TestConcurrentRetries(t *testing.T) {
	f := pki(t)
	cluster(t, f, 3)
	db, err := newStore(f.cfg.Etcd)
	must(t, err)
	defer db.client.CloseIdleConnections()
	s := sample("op", "ev", "out")
	ids := make(chan string, 6)
	for i := range cap(ids) {
		go func() {
			id, err := db.accept(context.Background(), s, strings.Repeat(fmt.Sprint(i), 64))
			if err != nil {
				t.Error(err)
			}
			ids <- id
		}()
	}
	first := <-ids
	for range cap(ids) - 1 {
		if <-ids != first {
			t.Fatal("multiple receipts")
		}
	}
}
