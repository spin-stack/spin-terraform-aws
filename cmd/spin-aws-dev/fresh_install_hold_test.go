package main

import (
	"bytes"
	"context"
	"strings"
	"testing"
)

const (
	recipient = "age1qyqszqgpqyqszqgpqyqszqgpqyqszqgpqyqszqgpqyqszqgpqyqs3290gq"
	walker    = "age1zvkyg2lqzraa2lnjvqej32nkuu0ues2s82hzrye869xeexvn73equnujwj"
	// A post-quantum recipient, which age takes alone and refuses beside a classic one.
	pqWalker = "age1pq1walker"
)

// holding sets what the workflow passes the hold, the walker's recipient none, and puts an age
// that knows the recipients above and nothing else, as age does; it returns the calls.
func holding(t *testing.T, minutes, upgrade, to string) string {
	t.Helper()
	t.Setenv("HOLD_MINUTES", minutes)
	t.Setenv("UPGRADE", upgrade)
	t.Setenv("WALK_AGE_RECIPIENT", to)
	t.Setenv("WALKER_AGE_RECIPIENT", "")
	return fakes(t, map[string]string{"age": `classic= pq=
while [ $# -gt 0 ]; do
  case "$1 $2" in
    "-r ` + recipient + `" | "-r ` + walker + `") classic=1 ;;
    "-r ` + pqWalker + `") pq=1 ;;
    -r*) echo "age: error: unknown recipient type" >&2; exit 1 ;;
  esac
  shift 2
done
[ -z "$classic" ] || [ -z "$pq" ] || { echo "age: error: incompatible recipients" >&2; exit 1; }`})
}

func TestTheHoldCheckPassesWhatAHeldRunCanDo(t *testing.T) {
	for _, tc := range []struct{ minutes, upgrade, to, says string }{
		{"", "true", "", "no hold"},
		{"0", "true", "", "no hold"},
		{"30", "false", recipient, "holding the installation 30 minutes"},
		{"120", "", recipient, "holding the installation 120 minutes"},
	} {
		calls := holding(t, tc.minutes, tc.upgrade, tc.to)
		stdout, stderr, status := verb(t, "fresh-install", "hold", "--check")
		if status != 0 || !strings.HasPrefix(stdout, tc.says) {
			t.Errorf("HOLD_MINUTES=%q: exit %d: %s%s", tc.minutes, status, stdout, stderr)
		}
		if ran := read(t, calls); (tc.to != "") != (ran == "age -r "+recipient+"\n") {
			t.Errorf("HOLD_MINUTES=%q ran %q", tc.minutes, ran)
		}
	}
}

func TestTheHoldCheckRefusesWhatAHeldRunCannotDo(t *testing.T) {
	for _, tc := range []struct{ minutes, upgrade, to, says string }{
		{"-1", "false", recipient, `hold_minutes is "-1": a whole number of minutes from 0 to 120`},
		{"abc", "false", recipient, `hold_minutes is "abc"`},
		{"1.5", "false", recipient, `hold_minutes is "1.5"`},
		{"121", "false", recipient, `hold_minutes is "121"`},
		{"30", "true", recipient, "on an upgrade"},
		{"30", "false", "", "WALK_AGE_RECIPIENT is not set"},
		{"30", "false", "age1nope", "WALK_AGE_RECIPIENT is not a recipient age can encrypt to"},
	} {
		holding(t, tc.minutes, tc.upgrade, tc.to)
		stdout, stderr, status := verb(t, "fresh-install", "hold", "--check")
		if status != 1 || !strings.Contains(stderr, tc.says) {
			t.Errorf("HOLD_MINUTES=%q UPGRADE=%q: exit %d: %s%s", tc.minutes, tc.upgrade, status, stdout, stderr)
		}
	}
}

// A walker's recipient is checked beside the owner's, as the walk encrypts to both, and is refused
// with nothing held to sign in to.
func TestTheHoldCheckTakesAWalkersRecipient(t *testing.T) {
	calls := holding(t, "30", "false", recipient)
	t.Setenv("WALKER_AGE_RECIPIENT", walker)
	stdout, stderr, status := verb(t, "fresh-install", "hold", "--check")
	if status != 0 || !strings.HasPrefix(stdout, "holding the installation 30 minutes") {
		t.Errorf("exit %d: %s%s", status, stdout, stderr)
	}
	if ran := read(t, calls); ran != "age -r "+recipient+"\nage -r "+recipient+" -r "+walker+"\n" {
		t.Errorf("ran %q", ran)
	}
	for _, tc := range []struct{ minutes, walker, says string }{
		{"30", "age1nope", "walker_recipient is not a recipient age can encrypt to"},
		{"30", pqWalker, "which takes one of the same kind, post-quantum or classic (age-keygen -pq=false)"},
		{"0", walker, "walker_recipient is set and hold_minutes is 0"},
		{"", walker, "walker_recipient is set and hold_minutes is 0"},
	} {
		holding(t, tc.minutes, "false", recipient)
		t.Setenv("WALKER_AGE_RECIPIENT", tc.walker)
		stdout, stderr, status := verb(t, "fresh-install", "hold", "--check")
		if status != 1 || !strings.Contains(stderr, tc.says) {
			t.Errorf("HOLD_MINUTES=%q WALKER_AGE_RECIPIENT=%q: exit %d: %s%s", tc.minutes, tc.walker, status, stdout, stderr)
		}
	}
}

func TestNoHoldWaitsForNothing(t *testing.T) {
	holding(t, "0", "false", "")
	if stdout, stderr, status := verb(t, "fresh-install", "hold"); status != 0 || stdout != "" {
		t.Errorf("exit %d: %s%s", status, stdout, stderr)
	}
}

func TestACancelledRunEndsTheHold(t *testing.T) {
	holding(t, "120", "false", recipient)
	t.Setenv("GITHUB_RUN_ID", "9")
	t.Setenv("GITHUB_REPOSITORY", "spin-stack/spin-terraform-aws")
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	c := root()
	c.SetArgs([]string{"fresh-install", "hold"})
	var o bytes.Buffer
	c.SetOut(&o)
	err := c.ExecuteContext(ctx)
	if exitCode(err) != 1 || !strings.Contains(err.Error(), "the hold ended early") {
		t.Errorf("err %v", err)
	}
	if !strings.Contains(o.String(), "gh run download 9 -R spin-stack/spin-terraform-aws -n walk-sign-in") {
		t.Errorf("said:\n%s", o.String())
	}
	// Which may be half the hold: a walker who does not know reads a password that opens nothing.
	if !strings.Contains(o.String(), "log in within the hour") {
		t.Errorf("does not say when the sign-in's password ends:\n%s", o.String())
	}
}
