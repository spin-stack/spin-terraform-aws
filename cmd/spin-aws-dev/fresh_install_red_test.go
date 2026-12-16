package main

import (
	"path/filepath"
	"strings"
	"testing"
)

// freshRun is a fresh install's run of kind upgrade ("true" or "false") whose gh answers issues for the
// open issue list and jobs for the run's record, or fails to read it when jobs is empty; it returns
// the calls.
func freshRun(t *testing.T, upgrade, issues, jobs string) string {
	t.Helper()
	t.Setenv("RUN_URL", runURL)
	t.Setenv("UPGRADE", upgrade)
	t.Setenv("ALERT_ASSIGNEE", "aledbf")
	t.Setenv("GITHUB_RUN_ID", "9")
	dir := t.TempDir()
	put(t, filepath.Join(dir, "issues.json"), issues, 0o644)
	put(t, filepath.Join(dir, "jobs.json"), jobs, 0o644)
	return fakes(t, map[string]string{
		"gh": `case "$1 $2" in
"issue list") cat ` + filepath.Join(dir, "issues.json") + `;;
"run view") [ -s ` + filepath.Join(dir, "jobs.json") + ` ] || exit 1; cat ` + filepath.Join(dir, "jobs.json") + `;;
"issue close"|"issue comment"|"issue create"|"label create") ;;
*) exit 3;;
esac`,
	})
}

func TestAFailedInstallOpensItsIssueNamingTheStepItStoppedAt(t *testing.T) {
	calls := freshRun(t, "false", `[]`, `{"jobs":[{"steps":[
{"name":"Install","conclusion":"success"},{"name":"Smoke","conclusion":"failure"},
{"name":"Posture","conclusion":"skipped"},{"name":"Remove everything","conclusion":"failure"}]}]}`)
	if _, stderr, status := verb(t, "fresh-install", "red", "--report"); status != 0 {
		t.Fatalf("exit %d: %s", status, stderr)
	}
	got := read(t, calls)
	if !strings.Contains(got, "gh run view 9 --json jobs\n") ||
		!strings.Contains(got, "gh issue list --label fresh-install-red --state open") ||
		!strings.Contains(got, "gh issue create --title The fresh install is red --label fresh-install-red --assignee aledbf --body "+
			"A fresh install failed. The next install that passes closes this.\n\nRun: "+runURL+"\nKind: install\nStep: Smoke\n") {
		t.Errorf("ran:\n%s", got)
	}
}

func TestAFailedUpgradeGHCannotReadIsStillReportedOnItsOwnIssue(t *testing.T) {
	calls := freshRun(t, "true", `[]`, "")
	if _, stderr, status := verb(t, "fresh-install", "red", "--report"); status != 0 {
		t.Fatalf("exit %d: %s", status, stderr)
	}
	if got := read(t, calls); !strings.Contains(got, "gh issue create --title The fresh install's upgrade is red --label fresh-install-upgrade-red") ||
		!strings.Contains(got, "Kind: upgrade\nStep: not recorded; the run's log says\n") {
		t.Errorf("ran:\n%s", got)
	}
}

func TestAPassingUpgradeClosesTheUpgradesIssue(t *testing.T) {
	calls := freshRun(t, "true", `[{"number":7}]`, "")
	if _, stderr, status := verb(t, "fresh-install", "red", "--pass"); status != 0 {
		t.Fatalf("exit %d: %s", status, stderr)
	}
	got := read(t, calls)
	if !strings.Contains(got, "gh issue list --label fresh-install-upgrade-red --state open") ||
		!strings.HasSuffix(got, "gh issue close 7 --comment The upgrade passed: "+runURL+"\n") || strings.Contains(got, "run view") {
		t.Errorf("ran:\n%s", got)
	}
}
