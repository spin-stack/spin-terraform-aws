package hack

import (
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
)

// The control plane protects its runners' machines from a scale-in, so a group that is asked for none keeps them, and AWS
// deletes no group with machines in it unless it is forced to. Whoever takes an installation down forces each of them.
func TestTheRunnersGroupsGoWithTheirProtectedMachines(t *testing.T) {
	for name, by := range map[string]struct{ file, script string }{
		"a destroy":                       {"../modules/runners/groups.tf", `(?s)command = <<-EOT\n(.*?)\n\s*EOT\n`},
		"the fresh install's taking down": {"fresh-install-remove.sh", `(?ms)^(stop_spending\(\) \{\n.*?^\})$`},
	} {
		t.Run(name, func(t *testing.T) {
			text, err := os.ReadFile(by.file)
			if err != nil {
				t.Fatal(err)
			}
			script := regexp.MustCompile(by.script).FindSubmatch(text)
			if script == nil {
				t.Fatalf("%s has no such step", by.file)
			}
			dir := t.TempDir()
			for _, group := range []string{"spin-runners-default", "spin-runners-gpu"} {
				if err := os.WriteFile(filepath.Join(dir, group), nil, 0o600); err != nil {
					t.Fatal(err)
				}
			}
			bin := t.TempDir()
			if err := os.WriteFile(filepath.Join(bin, "aws"), []byte(`#!/bin/bash
cd "$GROUPS_OF" || exit 9
case "$*" in
  *describe-auto-scaling-groups*) echo spin-runners-* | grep -v '[*]' ;;
  *delete-auto-scaling-group*)
    group=$(sed 's/.*--auto-scaling-group-name \([^ ]*\).*/\1/' <<< "$*")
    case "$*" in *--force-delete*) rm "$group" ;; *) echo ResourceInUse >&2; exit 254 ;; esac ;;
  *update-auto-scaling-group*) ;;
  *) echo "aws $*" >&2; exit 1 ;;
esac
`), 0o755); err != nil {
				t.Fatal(err)
			}
			// It waits for as long as a group is there: asked once more, it is not going.
			if err := os.WriteFile(filepath.Join(bin, "sleep"), []byte("#!/bin/sh\necho still there >&2\nkill $PPID\n"), 0o755); err != nil {
				t.Fatal(err)
			}
			cmd := exec.Command("bash", "-c", strings.TrimSuffix(string(script[1]), "\n")+"\ncase $(type -t stop_spending) in function) stop_spending ;; esac")
			cmd.Env = append(os.Environ(), "PATH="+bin+":"+os.Getenv("PATH"), "GROUPS_OF="+dir, "INSTALLATION=spin", "name=spin", "tmp="+dir)
			out, err := cmd.CombinedOutput()
			if err != nil {
				t.Errorf("%v: %s", err, out)
			}
			if left, _ := filepath.Glob(filepath.Join(dir, "spin-runners-*")); len(left) > 0 {
				t.Errorf("left: %v: %s", left, out)
			}
		})
	}
}
