// Compiled with the authority tests in a temporary module by test_audit_receipt.py.
package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
)

func sshProducer() grant {
	return grant{Identity: "ssh-issuer", Kinds: map[string][]string{"ssh-issuer.issue": {"issued"}}}
}

func TestBrokerFixture(t *testing.T) {
	runFixture(t, grant{
		Identity: "admin-broker", Kinds: map[string][]string{
			"admin-approval.retire": {"retired"}, "admin-approval.switch": {"approved"},
		},
	}, sshProducer(), 3)
}

func TestIssuerFixture(t *testing.T) {
	runFixture(t, grant{
		Identity: "ca-1", Kinds: map[string][]string{
			"issuer.issue": {"issued"}, "issuer.revoke": {"revoked"},
		},
	}, sshProducer(), 2)
}

func TestTargetFixture(t *testing.T) {
	runFixture(t, grant{
		Identity: "target", Kinds: map[string][]string{
			"target.authorize": {"authorized"}, "session.terminate": {"terminated"},
		},
	}, sshProducer(), 2)
}

func TestWithdrawalFixture(t *testing.T) {
	runFixture(t,
		grant{Identity: "realm", Kinds: map[string][]string{"keycloak.withdraw": {"withdrawn"}}},
		grant{Identity: "workstation", Kinds: map[string][]string{"workstation.withdraw": {"withdrawn"}}}, 2)
}

func runFixture(t *testing.T, primary, secondary grant, expected int) {
	serveFixture(t, bufio.NewScanner(os.Stdin), []grant{primary, secondary}, expected)
}

func TestMatrixFixture(t *testing.T) {
	scanner := bufio.NewScanner(os.Stdin)
	var producers []grant
	if !scanner.Scan() || json.Unmarshal(scanner.Bytes(), &producers) != nil || len(producers) == 0 {
		t.Fatal("expected producer grants from the selected model")
	}
	// Each exercise checks its own expected count against the same receiver.
	serveFixture(t, scanner, producers, -1)
}

// Observe the original remote commit even if the gateway lost the reply.
func (c *gateway) original(t *testing.T, cfg config, content string) string {
	t.Helper()
	c.mu.Lock()
	defer c.mu.Unlock()
	var saved retained
	row := c.rows[namespace+"record/"+content]
	raw, ok := row["value"].([]byte)
	if !ok || !exact(raw, &saved) || saved.Content != content || saved.Scope != cfg.Scope {
		t.Fatal("missing or inconsistent retained receipt")
	}
	for _, suffix := range []string{"operation/" + saved.Operation, "event/" + saved.Event} {
		index := c.rows[namespace+suffix]
		value, ok := index["value"].([]byte)
		if !ok || string(value) != content+":"+saved.ID || index["create_revision"] != row["create_revision"] {
			t.Fatal("missing, changed or separately committed receipt index")
		}
	}
	for _, g := range cfg.Producers {
		if saved.Producer == g.Identity && verifyTerminal(saved.submission, g) {
			return saved.ID
		}
	}
	t.Fatal("unauthorized retained receipt")
	return ""
}

func serveFixture(t *testing.T, scanner *bufio.Scanner, producers []grant, expected int) {
	f := pki(t)
	c := cluster(t, f, 3)
	// Independent disposable producer credentials. Only the intake trusts
	// every client root. The gateway still accepts its original client alone.
	dir := filepath.Dir(f.cfg.ClientCA)
	f.cfg.Scope = "control-audit"
	f.cfg.Producers = map[string]grant{}
	var roots []byte
	var directories []string
	for i, g := range producers {
		peer := f
		if i != 0 {
			peer = pki(t)
		}
		root, err := os.ReadFile(peer.cfg.ClientCA)
		must(t, err)
		roots = append(roots, root...)
		directories = append(directories, filepath.Dir(peer.cfg.ClientCA))
		f.cfg.Producers[hash(peer.client.Certificate[0])] = g
	}
	f.cfg.ClientCA = write(t, filepath.Join(dir, "client-roots.pem"), roots)
	fmt.Println(strings.TrimSuffix(f.serve(t), "/v1/receipts"), strings.Join(directories, "\n"))
	check := func(count int) int {
		t.Helper()
		c.mu.Lock()
		defer c.mu.Unlock()
		if len(c.rows) != 3*(c.revision-1) || (count >= 0 && c.revision != 1+count) {
			t.Fatal("expected one durable acceptance and two indexes per operation")
		}
		return c.revision - 1
	}
	for scanner.Scan() {
		if number, ok := strings.CutPrefix(scanner.Text(), "offline-"); ok {
			i, err := strconv.Atoi(number)
			must(t, err)
			if i < 0 || i >= len(f.cfg.Etcd.MemberIDs) {
				t.Fatal("unknown voter")
			}
			c.faults("offline-"+f.cfg.Etcd.MemberIDs[i], 0)
			fmt.Println("ready")
			continue
		}
		if content, ok := strings.CutPrefix(scanner.Text(), "receipt "); ok {
			fmt.Println(c.original(t, f.cfg, content))
			continue
		}
		switch scanner.Text() {
		case "unavailable":
			c.mu.Lock()
			fmt.Println(c.unavailableCalls)
			c.mu.Unlock()
			continue
		case "count":
			fmt.Println(check(-1))
			continue
		case "healthy":
			c.faults("", 0)
		case "lost":
			c.faults("lost", 0)
		case "minority":
			c.faults("", 2)
		case "degraded":
			c.faults("", 1)
		case "retirement":
			check(1)
		case "stop":
			check(expected)
			return
		default:
			t.Fatal("unknown fixture request")
		}
		fmt.Println("ready")
	}
	t.Fatal("exercise did not finish")
}
