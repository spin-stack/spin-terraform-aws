package main

import (
	"encoding/json"

	"github.com/spf13/cobra"
)

// reds is the issue each kind of fresh install keeps open while its runs fail. One a kind, since an
// install that passes says nothing of an upgrade that fails: on Wednesdays the upgrade runs alone.
var reds = map[string]alert{
	"install": {label: "fresh-install-red", description: "The fresh install fails", title: "The fresh install is red"},
	"upgrade": {label: "fresh-install-upgrade-red", description: "The fresh install's upgrade fails", title: "The fresh install's upgrade is red"},
}

func freshInstallRedCmd() *cobra.Command {
	var report, pass, dry bool
	c := &cobra.Command{
		Use:   "red",
		Short: "Open an issue for a fresh install that failed, or close it once one passes",
		Long: `A fresh install runs once a week, and one that fails otherwise says so only in a list of runs:
from 9 to 16 December 2026 every run failed, each for a reason of its own, and nobody heard (#203).

--report opens the open issue labelled for the run's kind, or comments on it, with RUN_URL, the
kind and the step that failed, assigned to ALERT_ASSIGNEE. The kind is an upgrade when UPGRADE is
true and an install otherwise, each with its own issue (` + reds["install"].label + `,
` + reds["upgrade"].label + `). The step is the run's first that failed or was cancelled, as
GitHub records it for GITHUB_RUN_ID while the job still runs: the workflow names no step of its own,
and a step that ran out of time reports nothing itself.

--pass closes the kind's open issue, if there is one, saying RUN_URL.`,
		Args: cobra.NoArgs,
		RunE: func(c *cobra.Command, _ []string) error {
			names := []string{"RUN_URL", "UPGRADE"}
			if report {
				names = append(names, "ALERT_ASSIGNEE", "GITHUB_RUN_ID")
			}
			e, err := env(names...)
			if err != nil {
				return err
			}
			kind := "install"
			if e["UPGRADE"] == "true" {
				kind = "upgrade"
			}
			p := programsOf(c, dry)
			if pass {
				reds[kind].close(p, "The "+kind+" passed: "+e["RUN_URL"])
				return nil
			}
			return reds[kind].report(p, e["ALERT_ASSIGNEE"], redBody(e["RUN_URL"], kind, failedStep(p, e["GITHUB_RUN_ID"])))
		},
	}
	c.Flags().BoolVar(&report, "report", false, "open or comment on the issue with the run that failed")
	c.Flags().BoolVar(&pass, "pass", false, "close the issue with the run that passed")
	c.Flags().BoolVar(&dry, "dry-run", false, "say the issue's changes instead of making them")
	c.MarkFlagsMutuallyExclusive("report", "pass")
	c.MarkFlagsOneRequired("report", "pass")
	return c
}

// failedStep is the run's first step that failed or was cancelled, or "" when gh cannot say: the
// issue is still worth opening without it.
func failedStep(p programs, runID string) string {
	raw, err := p.read("gh", "run", "view", runID, "--json", "jobs")
	if err != nil {
		return ""
	}
	var run struct {
		Jobs []struct {
			Steps []struct {
				Name       string `json:"name"`
				Conclusion string `json:"conclusion"`
			} `json:"steps"`
		} `json:"jobs"`
	}
	if json.Unmarshal([]byte(raw), &run) != nil {
		return ""
	}
	for _, j := range run.Jobs {
		for _, s := range j.Steps {
			if s.Conclusion == "failure" || s.Conclusion == "cancelled" {
				return s.Name
			}
		}
	}
	return ""
}

// redBody is the issue's text: the run, its kind and the step it stopped at.
func redBody(runURL, kind, step string) string {
	if step == "" {
		step = "not recorded; the run's log says"
	}
	return "A fresh install failed. The next " + kind + " that passes closes this.\n\nRun: " + runURL +
		"\nKind: " + kind + "\nStep: " + step
}
