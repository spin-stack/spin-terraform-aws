// Command enroll adds an SSH key to the person a session is, confirmed with a passkey, as a person
// does once in the browser: the fresh install's smoke has nobody to touch a key, and spin certifies
// only a key added with a passkey's assertion. The passkey is made here, in memory, and registered
// as the person's first - which their session alone may do - so it is the installation's first
// administrator on an installation nobody else has signed in to, and it ends with this process.
//
// It is spin's passkeytest (internal/passkey/passkeytest) over the control plane's API as JSON:
// spin is private, so this repository cannot build what spin's e2e lane runs, and the authenticator
// needs only the standard library. A file with no module, so no toolchain or dependency is pinned:
//
//	go run hack/enroll/main.go -endpoint https://app.<domain> -token-file <file> -key <id_ed25519.pub> -passkey <file>
//
// The passkey is kept in -passkey, so a later run on the same installation - the upgrade's, on the
// next release - asserts with the one registered instead of finding the person already has one.
// It proves the session with it too, where the control plane asks that of an administrator's login.
//
// With -delete, the passkey -passkey keeps is deleted instead, signed by itself, and the person has
// none: a held run gives up its own so that a walk's browser registers the account's first, which
// only a person with no passkey can do on a session alone (spin-terraform-aws#177). It is for a
// release before spin-stack/spin#4766, and goes with the walk's use of it (hack/fresh-install.sh).
//
//	go run hack/enroll/main.go -delete -endpoint https://app.<domain> -token-file <file> -passkey <file>
package main

import (
	"bytes"
	"crypto/ed25519"
	"crypto/rand"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/binary"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"net/http"
	"os"
	"slices"
	"strings"
	"time"
)

// name is what the passkey and the key are called in the person's list.
const name = "fresh-install"

func main() {
	endpoint := flag.String("endpoint", "", "the control plane, https://app.<domain>")
	// A file, never a flag: a session token on a command line is in ps.
	tokenFile := flag.String("token-file", "", "the file holding the person's session token")
	keyFile := flag.String("key", "", "the SSH public key to add, as ssh-keygen writes it")
	passkeyFile := flag.String("passkey", "", "where the passkey is kept between runs of this: made there when it is not")
	del := flag.Bool("delete", false, "delete the passkey -passkey keeps, signed by itself, and add no key")
	flag.Parse()
	var err error
	if *del {
		err = deletePasskey(*endpoint, *tokenFile, *passkeyFile)
	} else {
		err = run(*endpoint, *tokenFile, *keyFile, *passkeyFile)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "enroll:", err)
		os.Exit(1)
	}
}

func run(endpoint, tokenFile, keyFile, passkeyFile string) error {
	if endpoint == "" || tokenFile == "" || keyFile == "" || passkeyFile == "" {
		return errors.New("-endpoint, -token-file, -key and -passkey are all required")
	}
	c, err := newClient(endpoint, tokenFile)
	if err != nil {
		return err
	}
	line, err := os.ReadFile(keyFile)
	if err != nil {
		return err
	}
	key, fingerprint, err := publicKey(string(line))
	if err != nil {
		return err
	}

	reg, err := c.begin("PASSKEY_PURPOSE_REGISTER", "")
	if err != nil {
		return err
	}
	a, err := loadAuthenticator(passkeyFile)
	if err != nil {
		return err
	}
	if a != nil && a.rpID != reg.RPID {
		return fmt.Errorf("%s keeps a passkey for %s, and this installation is %s", passkeyFile, a.rpID, reg.RPID)
	}
	switch {
	case a != nil && slices.ContainsFunc(reg.CredentialIDs, func(id []byte) bool { return bytes.Equal(id, a.id) }):
		// Registered by an earlier run of this - the upgrade's, before the release changed.
	case len(reg.CredentialIDs) > 0:
		// Only a first passkey is registered with a session alone: one already there is somebody's
		// this process cannot assert with.
		return fmt.Errorf("the person has %d passkeys already, none of them the one %s keeps", len(reg.CredentialIDs), passkeyFile)
	default:
		if a, err = newAuthenticator(reg.RPID); err != nil {
			return err
		}
		if err := register(c, a, reg.Challenge); err != nil {
			return err
		}
		if err := a.save(passkeyFile); err != nil {
			return err
		}
	}

	if err := prove(c, a); err != nil {
		return err
	}

	add, err := c.begin("PASSKEY_PURPOSE_ADD_SSH_KEY", fingerprint)
	if err != nil {
		return err
	}
	stepUp, err := a.assert(add.Challenge)
	if err != nil {
		return err
	}
	if err := c.call("spin.v1.SSHKeyService/AddSSHKey", map[string]any{
		"name": name, "publicKey": key, "stepUp": stepUp, "forSession": false,
	}, nil); err != nil {
		return err
	}
	fmt.Printf("added %s with a passkey registered for %s\n", fingerprint, reg.RPID)
	return nil
}

// prove has the person's session administer the installation, where it does not until their passkey
// answers for it (spin-stack/spin#4766): a session the upgrade's release before opened does not, and
// the host check after the upgrade administers in it. The one-time password proved a first sign-in's,
// and an earlier release asks this of none, so neither is asked.
func prove(c client, a *authenticator) error {
	var me struct {
		Unproven []string `json:"unprovenInstanceRoles"`
	}
	if err := c.call("spin.v1.AuthService/GetCurrentUser", map[string]any{}, &me); err != nil {
		return err
	}
	if len(me.Unproven) == 0 {
		return nil
	}
	ask, err := c.begin("PASSKEY_PURPOSE_PROVE_SESSION", "")
	if err != nil {
		return err
	}
	stepUp, err := a.assert(ask.Challenge)
	if err != nil {
		return err
	}
	if err := c.call("spin.v1.AuthService/ProveSession", map[string]any{"stepUp": stepUp}, nil); err != nil {
		return err
	}
	fmt.Printf("proved the session with the passkey registered for %s\n", a.rpID)
	return nil
}

// deletePasskey deletes the passkey passkeyFile keeps from the person's, with an assertion of that
// same passkey. A run that kept none - its smoke did not run - registered none, and has none to
// delete.
func deletePasskey(endpoint, tokenFile, passkeyFile string) error {
	if endpoint == "" || tokenFile == "" || passkeyFile == "" {
		return errors.New("-endpoint, -token-file and -passkey are all required")
	}
	a, err := loadAuthenticator(passkeyFile)
	if err != nil {
		return err
	}
	if a == nil {
		fmt.Printf("%s keeps no passkey: none to delete\n", passkeyFile)
		return nil
	}
	c, err := newClient(endpoint, tokenFile)
	if err != nil {
		return err
	}
	var list struct {
		Passkeys []passkey `json:"passkeys"`
	}
	if err := c.call("spin.v1.PasskeyService/ListPasskeys", map[string]any{}, &list); err != nil {
		return err
	}
	i := slices.IndexFunc(list.Passkeys, func(p passkey) bool { return bytes.Equal(p.CredentialID, a.id) })
	if i < 0 {
		return fmt.Errorf("the person has no passkey %s keeps", passkeyFile)
	}
	id := list.Passkeys[i].ID
	del, err := c.begin("PASSKEY_PURPOSE_DELETE_PASSKEY", id)
	if err != nil {
		return err
	}
	stepUp, err := a.assert(del.Challenge)
	if err != nil {
		return err
	}
	if err := c.call("spin.v1.PasskeyService/DeletePasskey", map[string]any{"id": id, "stepUp": stepUp}, nil); err != nil {
		return err
	}
	fmt.Printf("deleted passkey %s: the person has %d left\n", id, len(list.Passkeys)-1)
	return nil
}

// passkey is one of the person's, as ListPasskeys answers it.
type passkey struct {
	ID           string `json:"id"`
	CredentialID []byte `json:"credentialId"`
}

// register has a registered as the person's first passkey.
func register(c client, a *authenticator, challenge []byte) error {
	return c.call("spin.v1.PasskeyService/RegisterPasskey", map[string]any{
		"name": name, "challenge": challenge, "credentialId": a.id,
		"clientDataJson": a.clientData("webauthn.create", challenge), "authenticatorData": a.attested(),
	}, nil)
}

// publicKey is an authorized_keys line's type and key, without its comment, and the key's
// fingerprint as ssh-keygen -l prints it: what a step-up to add it names.
func publicKey(line string) (string, string, error) {
	fields := strings.Fields(line)
	if len(fields) < 2 {
		return "", "", errors.New("the key file holds no public key")
	}
	blob, err := base64.StdEncoding.DecodeString(fields[1])
	if err != nil {
		return "", "", fmt.Errorf("the key file's key: %w", err)
	}
	sum := sha256.Sum256(blob)
	return fields[0] + " " + fields[1], "SHA256:" + base64.RawStdEncoding.EncodeToString(sum[:]), nil
}

// client is the control plane's Connect API, as JSON, under the person's session.
type client struct {
	endpoint, token string
	http            *http.Client
}

// ceremony is what BeginPasskeyCeremony answers. Bytes are base64 in proto's JSON, which
// encoding/json reads into a []byte as it is.
type ceremony struct {
	Challenge     []byte   `json:"challenge"`
	RPID          string   `json:"rpId"`
	CredentialIDs [][]byte `json:"credentialIds"`
}

func newClient(endpoint, tokenFile string) (client, error) {
	token, err := os.ReadFile(tokenFile)
	if err != nil {
		return client{}, err
	}
	return client{endpoint: strings.TrimRight(endpoint, "/"), token: strings.TrimSpace(string(token)),
		http: &http.Client{Timeout: 30 * time.Second}}, nil
}

func (c client) begin(purpose, subject string) (ceremony, error) {
	var got ceremony
	err := c.call("spin.v1.PasskeyService/BeginPasskeyCeremony", map[string]any{"purpose": purpose, "subject": subject}, &got)
	if err == nil && (len(got.Challenge) == 0 || got.RPID == "") {
		err = fmt.Errorf("a %s ceremony began with no challenge or no relying party", purpose)
	}
	return got, err
}

func (c client) call(procedure string, req, resp any) error {
	body, err := json.Marshal(req)
	if err != nil {
		return err
	}
	r, err := http.NewRequest(http.MethodPost, c.endpoint+"/"+procedure, bytes.NewReader(body))
	if err != nil {
		return err
	}
	r.Header.Set("Content-Type", "application/json")
	r.Header.Set("Authorization", "Bearer "+c.token)
	res, err := c.http.Do(r)
	if err != nil {
		return fmt.Errorf("%s: %w", procedure, err)
	}
	defer res.Body.Close() //nolint:errcheck // read to the end below; a close error says nothing more
	out, err := io.ReadAll(res.Body)
	if err != nil {
		return fmt.Errorf("%s: %w", procedure, err)
	}
	if res.StatusCode != http.StatusOK {
		return fmt.Errorf("%s: %s: %s", procedure, res.Status, strings.TrimSpace(string(out)))
	}
	if resp == nil {
		return nil
	}
	return json.Unmarshal(out, resp)
}

// authenticator is one passkey, held in memory, answering as a browser's authenticator does: an
// Ed25519 key (EdDSA, which spin asks for first; it takes no P-256 passkey), user present and
// verified.
type authenticator struct {
	key     ed25519.PrivateKey
	id      []byte
	rpID    string
	counter uint32
}

func newAuthenticator(rpID string) (*authenticator, error) {
	_, key, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		return nil, err
	}
	id := make([]byte, 16)
	if _, err := rand.Read(id); err != nil {
		return nil, err
	}
	return &authenticator{key: key, id: id, rpID: rpID}, nil
}

// kept is a passkey as a file holds it. Its counter is not kept: spin holds no counter to one
// that only goes up (a synced passkey's stays at zero), and the run's runner is the only reader.
type kept struct {
	Key  []byte `json:"key"` // PKCS #8
	ID   []byte `json:"id"`
	RPID string `json:"rpId"`
}

// loadAuthenticator is the passkey path keeps, nil when it keeps none.
func loadAuthenticator(path string) (*authenticator, error) {
	raw, err := os.ReadFile(path)
	if errors.Is(err, os.ErrNotExist) {
		return nil, nil
	}
	if err != nil {
		return nil, err
	}
	var k kept
	if err := json.Unmarshal(raw, &k); err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	parsed, err := x509.ParsePKCS8PrivateKey(k.Key)
	if err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	key, ok := parsed.(ed25519.PrivateKey)
	if !ok {
		return nil, fmt.Errorf("%s keeps a %T, not an Ed25519 key", path, parsed)
	}
	return &authenticator{key: key, id: k.ID, rpID: k.RPID}, nil
}

// save keeps a at path, readable by this user alone: it logs in as the person.
func (a *authenticator) save(path string) error {
	der, err := x509.MarshalPKCS8PrivateKey(a.key)
	if err != nil {
		return err
	}
	raw, err := json.Marshal(kept{Key: der, ID: a.id, RPID: a.rpID})
	if err != nil {
		return err
	}
	return os.WriteFile(path, raw, 0o600)
}

// clientData is the page's: the dashboard's origin, which is a name under the relying party.
func (a *authenticator) clientData(ceremony string, challenge []byte) []byte {
	return fmt.Appendf(nil, `{"type":%q,"challenge":%q,"origin":%q,"crossOrigin":false}`,
		ceremony, base64.RawURLEncoding.EncodeToString(challenge), "https://app."+a.rpID)
}

// authenticatorData is the relying party's hash, the flags (user present 0x01, verified 0x04) and
// a counter that only goes up.
func (a *authenticator) authenticatorData() []byte {
	a.counter++
	rp := sha256.Sum256([]byte(a.rpID))
	d := make([]byte, 37)
	copy(d, rp[:])
	d[32] = 0x05
	binary.BigEndian.PutUint32(d[33:], a.counter)
	return d
}

// attested is a registration's authenticator data: the flags add attested credential data (0x40),
// which follows the counter - a zero AAGUID, the credential id's length and the id, and its public
// key as a COSE_Key: OKP (1), EdDSA (3: -8), Ed25519 (-1: 6), x (-2).
func (a *authenticator) attested() []byte {
	d := a.authenticatorData()
	d[32] |= 0x40
	d = append(d, make([]byte, 16)...)
	d = binary.BigEndian.AppendUint16(d, uint16(len(a.id)))
	d = append(d, a.id...)
	d = append(d, 0xa4, 0x01, 0x01, 0x03, 0x27, 0x20, 0x06, 0x21, 0x58, ed25519.PublicKeySize)
	return append(d, a.key.Public().(ed25519.PublicKey)...)
}

// assert is the passkey's assertion over challenge, as spin's PasskeyAssertion carries it.
func (a *authenticator) assert(challenge []byte) (map[string]any, error) {
	client := a.clientData("webauthn.get", challenge)
	auth := a.authenticatorData()
	clientHash := sha256.Sum256(client)
	sig := ed25519.Sign(a.key, append(append([]byte{}, auth...), clientHash[:]...))
	return map[string]any{
		"challenge": challenge, "credentialId": a.id, "clientDataJson": client,
		"authenticatorData": auth, "signature": sig,
	}, nil
}
