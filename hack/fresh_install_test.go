// Package hack is the fresh install's steps (fresh-install.sh) that decide by what an installation
// answers, run here with stand-ins for the programs that reach one: they run for real once a week
// at most, an hour into an installation that is then removed.
package hack

import (
	"encoding/json"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"testing"
)

// signIn is first_sign_in as outputs.tf writes it: the command that prints the first start's
// one-time password, in a session on the control plane's machine.
const signIn = `{"url": "https://app.r7.qa.example", "user": "admin@r7.qa.example", ` +
	`"password": "aws --region us-east-1 ssm start-session --target $(aws --region us-east-1 autoscaling describe-auto-scaling-groups` +
	` --auto-scaling-group-names fresh-controlplane --query \"AutoScalingGroups[0].Instances[?LifecycleState=='InService'] | [0].InstanceId\" --output text)` +
	` --document-name AWS-StartInteractiveCommand --parameters command='sudo spin-controlplane bootstrap-password'"}`

// walking runs the walk step on an installation whose machine answers a session with machine, a
// shell script given the command the session ran as $1, or with no session when that is empty. It returns what the run printed, the
// sign-in it encrypted, nil when it encrypted none, and what it ran, a line each.
func walking(t *testing.T, machine string) (said string, encrypted map[string]any, calls string, err error) {
	t.Helper()
	// Read here, so that go test's cache knows a run after the script changed is a new one.
	if _, err := os.ReadFile("fresh-install.sh"); err != nil {
		t.Fatal(err)
	}
	temp, bin := t.TempDir(), t.TempDir()
	ran := filepath.Join(temp, "calls")
	for path, body := range map[string]string{
		filepath.Join(temp, "walk.json"): `{"url": "https://app.r7.qa.example", "email": "admin@r7.qa.example", "password": "Aa1chosen-by-the-run",` +
			` "member": {"email": "member@r7.qa.example"}}`,
		filepath.Join(temp, "machine"): machine,
		filepath.Join(bin, "tofu"):     "#!/bin/sh\necho '" + strings.ReplaceAll(signIn, "'", `'\''`) + "'\n",
		filepath.Join(bin, "aws"): `#!/bin/bash
case "$*" in
  *describe-auto-scaling-groups*) echo i-0aaaaaaaaaaaaaaa1 ;;
  *"ssm start-session --target i-0aaaaaaaaaaaaaaa1 --document-name AWS-StartInteractiveCommand"*)
    last=${!#}
    [ -s "$RUNNER_TEMP/machine" ] || { echo 'An error occurred (TargetNotConnected) when calling the StartSession operation' >&2; exit 254; }
    { echo; echo 'Starting session with SessionId: fresh-install-0'; sh "$RUNNER_TEMP/machine" "${last#command=}"; echo; echo 'Exiting session with sessionId: fresh-install-0.'; } | sed 's/$/\r/'
    ;;
  *) echo "aws $*" >&2; exit 1 ;;
esac
`,
		// The passkey's deletion, which hack/enroll's own test runs.
		filepath.Join(bin, "go"): "#!/bin/sh\necho \"go $*\" >> \"$RUNNER_TEMP/calls\"\n",
		filepath.Join(bin, "age"): `#!/bin/bash
echo "age $*" >> "$RUNNER_TEMP/calls"
while [ $# -gt 1 ]; do [ "$1" != -o ] || out=$2; shift; done
cp "$1" "$out"
`,
	} {
		if err := os.WriteFile(path, []byte(body), 0o755); err != nil {
			t.Fatal(err)
		}
	}
	cmd := exec.Command("bash", "fresh-install.sh", "walk")
	cmd.Env = append(os.Environ(), "PATH="+bin+":"+os.Getenv("PATH"), "RUNNER_TEMP="+temp, "FRESH_INSTALL_BEFORE=",
		"SPIN_ENDPOINT=https://app.r7.qa.example", "WALK_AGE_RECIPIENT=age1owner", "WALKER_AGE_RECIPIENT=age1walker")
	out, err := cmd.CombinedOutput()
	calledWith, _ := os.ReadFile(ran)
	if sealed, readErr := os.ReadFile(filepath.Join(temp, "walk", "sign-in.json.age")); readErr == nil {
		if err := json.Unmarshal(sealed, &encrypted); err != nil {
			t.Fatalf("the sign-in encrypted is not JSON: %v: %s", err, sealed)
		}
		if _, err := os.Stat(filepath.Join(temp, "walk.json")); !os.IsNotExist(err) {
			t.Errorf("the sign-in is still there in the clear: %v", err)
		}
	}
	return string(out), encrypted, strings.ReplaceAll(string(calledWith), temp, "$TEMP"), err
}

const oneTime = "ABCDEFGHIJKLMNOPQRSTUVWX27"

// The walk's browser registers the administrator's first passkey, which only the login a one-time
// password opens may: so the walk is handed one made for it, and the smoke's passkey is cleared.
func TestTheWalkIsHandedAOneTimePasswordOfTheMachines(t *testing.T) {
	said, encrypted, calls, err := walking(t, `
[ "$1" = 'sudo spin-controlplane bootstrap-password --for admin@r7.qa.example --clear-passkeys' ] || { echo "ran $1"; exit 1; }
echo 'Log in as admin@r7.qa.example with this password, once and within the hour: https://app.r7.qa.example/login?with=password'
echo `+oneTime)
	if err != nil {
		t.Fatalf("%v: %s", err, said)
	}
	if encrypted["password"] != oneTime || encrypted["email"] != "admin@r7.qa.example" || encrypted["url"] != "https://app.r7.qa.example" || encrypted["member"] == nil {
		t.Errorf("handed over %v", encrypted)
	}
	if strings.TrimSpace(said) != "::add-mask::"+oneTime {
		t.Errorf("a public run printed %q, not the mask alone", said)
	}
	if strings.Contains(calls, "go run") || !strings.Contains(calls, "age -r age1owner -r age1walker -o ") {
		t.Errorf("ran:\n%s", calls)
	}
}

// A release before spin-stack/spin#4766 makes no such password, and there a session registers a
// first passkey: the walk keeps the password the run chose, and the smoke's passkey deletes itself.
// The machine's answer is v20261227.01's.
func TestTheWalkOfAnEarlierReleaseKeepsThePasswordTheRunChose(t *testing.T) {
	said, encrypted, calls, err := walking(t, `echo '{"level":"error","error":"unknown flag: --for","time":"2026-12-27T07:16:40Z","message":"Command failed"}'; exit 1`)
	if err != nil {
		t.Fatalf("%v: %s", err, said)
	}
	if encrypted["password"] != "Aa1chosen-by-the-run" {
		t.Errorf("handed over %v", encrypted)
	}
	if !strings.Contains(calls, "go run hack/enroll/main.go -delete -endpoint https://app.r7.qa.example -token-file $TEMP/session-token -passkey $TEMP/passkey.json\n") {
		t.Errorf("ran:\n%s", calls)
	}
}

// Anything else fails the step with what the machine said, since a walk with no way in is an hour
// of an installation for nothing; but never with a password, in a public run's log.
func TestTheWalkSaysWhyTheMachineMadeNoPassword(t *testing.T) {
	for why, machine := range map[string]string{
		"connecting to PostgreSQL: refused": `echo 'connecting to PostgreSQL: refused'; echo "half a line ` + oneTime + `"`,
		"TargetNotConnected":                "",
	} {
		said, encrypted, calls, err := walking(t, machine)
		if err == nil || encrypted != nil || strings.Contains(calls, "go run") {
			t.Errorf("%s: err %v, handed over %v, ran:\n%s", why, err, encrypted, calls)
		}
		if _, reason, _ := strings.Cut(said, "::error::"); !strings.Contains(reason, why) || strings.Contains(said, oneTime) {
			t.Errorf("%s: said:\n%s", why, said)
		}
	}
}
