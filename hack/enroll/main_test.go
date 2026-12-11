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
	"testing"
)

// TestDeletePasskeySignsItsOwnDeletion is a held run giving up the passkey it registered: the
// control plane deletes it only on an assertion of that passkey over the challenge it issued for
// deleting it, as spin's PasskeyService.DeletePasskey does.
func TestDeletePasskeySignsItsOwnDeletion(t *testing.T) {
	dir := t.TempDir()
	passkeyFile := filepath.Join(dir, "passkey.json")
	tokenFile := filepath.Join(dir, "token")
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

	const id = "0b7f3c1e-6f0e-4d7b-9a51-2f7f8b1d0c42"
	challenge := []byte("delete-challenge")
	var deleted []string
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		var req struct {
			Purpose, Subject, ID string
			StepUp               *struct {
				Challenge, CredentialID, ClientDataJSON, AuthenticatorData, Signature []byte
			}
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
			s := req.StepUp
			if s == nil || !bytes.Equal(s.Challenge, challenge) || !bytes.Equal(s.CredentialID, a.id) {
				http.Error(w, "this takes your passkey", http.StatusForbidden)
				return
			}
			clientHash := sha256.Sum256(s.ClientDataJSON)
			signed := append(append([]byte{}, s.AuthenticatorData...), clientHash[:]...)
			if !ed25519.Verify(a.key.Public().(ed25519.PublicKey), signed, s.Signature) {
				http.Error(w, "the assertion's signature does not verify", http.StatusForbidden)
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
