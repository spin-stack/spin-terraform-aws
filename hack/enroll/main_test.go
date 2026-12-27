package main

import (
	"bytes"
	"crypto/ed25519"
	"crypto/sha256"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"slices"
	"testing"
)

// signedIn is a passkey a run before this one kept and the session it was registered in, each in
// its file.
func signedIn(t *testing.T) (a *authenticator, passkeyFile, tokenFile string) {
	t.Helper()
	dir := t.TempDir()
	passkeyFile, tokenFile = filepath.Join(dir, "passkey.json"), filepath.Join(dir, "token")
	a, err := newAuthenticator("r30.example")
	if err != nil {
		t.Fatal(err)
	}
	if err := a.save(passkeyFile); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(tokenFile, []byte("session"), 0o600); err != nil {
		t.Fatal(err)
	}
	return a, passkeyFile, tokenFile
}

// stepUp is a PasskeyAssertion, as the control plane reads one.
type stepUp struct {
	Challenge, CredentialID, ClientDataJSON, AuthenticatorData, Signature []byte
}

// of says whether s is a's assertion over challenge.
func (s *stepUp) of(a *authenticator, challenge []byte) bool {
	if s == nil || !bytes.Equal(s.Challenge, challenge) || !bytes.Equal(s.CredentialID, a.id) {
		return false
	}
	clientHash := sha256.Sum256(s.ClientDataJSON)
	signed := append(append([]byte{}, s.AuthenticatorData...), clientHash[:]...)
	return ed25519.Verify(a.key.Public().(ed25519.PublicKey), signed, s.Signature)
}

// TestARunProvesASessionThatAdministersNothingYet is the smoke after an upgrade: its session was
// opened on the release before, and administers nothing until the passkey that run kept answers for
// it (spin's AuthService.ProveSession). A session proven already, or of a release that asks this of
// none, is asked for nothing.
func TestARunProvesASessionThatAdministersNothingYet(t *testing.T) {
	key := filepath.Join(t.TempDir(), "key.pub")
	if err := os.WriteFile(key, []byte("ssh-ed25519 AAAA fresh-install"), 0o600); err != nil {
		t.Fatal(err)
	}
	for name, c := range map[string]struct {
		me   map[string]any
		want []string
	}{
		"unproven":  {map[string]any{"unprovenInstanceRoles": []string{"INSTANCE_ROLE_ADMIN"}}, []string{"ProveSession", "AddSSHKey"}},
		"asks none": {map[string]any{}, []string{"AddSSHKey"}},
	} {
		t.Run(name, func(t *testing.T) {
			a, passkeyFile, tokenFile := signedIn(t)
			var took []string
			srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				var req struct {
					Purpose, Subject string
					StepUp           *stepUp
				}
				if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
					t.Error(err)
				}
				// A challenge is its purpose's, so an assertion made for another is refused.
				takes := func(purpose, name string) {
					if !req.StepUp.of(a, []byte(purpose)) {
						http.Error(w, "this takes your passkey", http.StatusForbidden)
						return
					}
					took = append(took, name)
					_, _ = w.Write([]byte("{}"))
				}
				switch r.URL.Path {
				case "/spin.v1.AuthService/GetCurrentUser":
					_ = json.NewEncoder(w).Encode(c.me)
				case "/spin.v1.PasskeyService/BeginPasskeyCeremony":
					if req.Purpose == "PASSKEY_PURPOSE_PROVE_SESSION" && req.Subject != "" {
						http.Error(w, "a ceremony for a login names no subject", http.StatusBadRequest)
						return
					}
					_ = json.NewEncoder(w).Encode(map[string]any{"challenge": []byte(req.Purpose), "rpId": a.rpID, "credentialIds": [][]byte{a.id}})
				case "/spin.v1.AuthService/ProveSession":
					takes("PASSKEY_PURPOSE_PROVE_SESSION", "ProveSession")
				case "/spin.v1.SSHKeyService/AddSSHKey":
					takes("PASSKEY_PURPOSE_ADD_SSH_KEY", "AddSSHKey")
				default:
					http.NotFound(w, r)
				}
			}))
			defer srv.Close()
			if err := run(srv.URL, tokenFile, key, passkeyFile); err != nil {
				t.Fatal(err)
			}
			if !slices.Equal(took, c.want) {
				t.Errorf("asserted for %v, want %v", took, c.want)
			}
		})
	}
}

// TestDeletePasskeySignsItsOwnDeletion is a held run giving up the passkey it registered: the
// control plane deletes it only on an assertion of that passkey over the challenge it issued for
// deleting it, as spin's PasskeyService.DeletePasskey does.
func TestDeletePasskeySignsItsOwnDeletion(t *testing.T) {
	a, passkeyFile, tokenFile := signedIn(t)
	const id = "0b7f3c1e-6f0e-4d7b-9a51-2f7f8b1d0c42"
	challenge := []byte("delete-challenge")
	var deleted []string
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Purpose, Subject, ID string
			StepUp               *stepUp
		}
		if err := json.NewDecoder(r.Body).Decode(&req); err != nil {
			t.Error(err)
		}
		switch r.URL.Path {
		case "/spin.v1.PasskeyService/ListPasskeys":
			_ = json.NewEncoder(w).Encode(map[string]any{"passkeys": []map[string]any{
				{"id": "someone-elses", "credentialId": []byte("other")},
				{"id": id, "credentialId": a.id},
			}})
		case "/spin.v1.PasskeyService/BeginPasskeyCeremony":
			if req.Purpose != "PASSKEY_PURPOSE_DELETE_PASSKEY" || req.Subject != id {
				http.Error(w, "unexpected ceremony "+req.Purpose+" "+req.Subject, http.StatusBadRequest)
				return
			}
			_ = json.NewEncoder(w).Encode(map[string]any{"challenge": challenge, "rpId": "r30.example"})
		case "/spin.v1.PasskeyService/DeletePasskey":
			if !req.StepUp.of(a, challenge) {
				http.Error(w, "this takes your passkey", http.StatusForbidden)
				return
			}
			deleted = append(deleted, req.ID)
			_, _ = w.Write([]byte("{}"))
		default:
			http.NotFound(w, r)
		}
	}))
	defer srv.Close()

	if err := deletePasskey(srv.URL, tokenFile, passkeyFile); err != nil {
		t.Fatal(err)
	}
	if len(deleted) != 1 || deleted[0] != id {
		t.Fatalf("deleted %q, want [%s] once", deleted, id)
	}
}
