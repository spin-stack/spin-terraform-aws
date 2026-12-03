package main

import (
	"bytes"
	"context"
	"strings"
	"testing"
)

const recipient = "age1qyqszqgpqyqszqgpqyqszqgpqyqszqgpqyqszqgpqyqszqgpqyqs3290gq"

// holding sets what the workflow passes the hold, and puts an age that refuses every recipient
// but the one above; it returns the calls.
func holding(t *testing.T, minutes, upgrade, to string) string {
	t.Helper()
	t.Setenv("HOLD_MINUTES", minutes)
	t.Setenv("UPGRADE", upgrade)
	t.Setenv("WALK_AGE_RECIPIENT", to)
	return fakes(t, map[string]string{"age": `[ "$2" = ` + recipient + ` ] || { echo "age: error: unknown recipient type" >&2; exit 1; }`})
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
}
