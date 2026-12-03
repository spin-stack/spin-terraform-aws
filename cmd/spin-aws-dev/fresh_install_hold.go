package main

import (
	"fmt"
	"os"
	"strconv"
	"time"

	"github.com/spf13/cobra"
)

// maxHoldMinutes is the longest a run holds its installation. A held run's job may take 360
// minutes, the most a GitHub-hosted runner gives, and the install and its removal keep the 240 an
// unheld run has: the hold is what is left.
const maxHoldMinutes = 120

// walkArtifact is the artifact fresh-install.yml uploads the walk's encrypted sign-in as.
const walkArtifact = "walk-sign-in"

func freshInstallHoldCmd() *cobra.Command {
	var check bool
	c := &cobra.Command{
		Use:   "hold",
		Short: "Keep the installation for HOLD_MINUTES once its checks pass, for a walk through it",
		Long: `A UX walk (spin-stack/spin#2249) runs on an installation of its own, never on one in daily use:
the run holds the one it made for HOLD_MINUTES, after its checks and before the host check that
retires a runner, then removes it as it removes any. Its sign-in leaves the run only encrypted to
WALK_AGE_RECIPIENT, as the artifact ` + walkArtifact + `.

HOLD_MINUTES is a whole number from 0, unset or empty on a scheduled run, which holds nothing,
up to ` + strconv.Itoa(maxHoldMinutes) + `. Above 0 it needs WALK_AGE_RECIPIENT, which age has to take as a recipient,
and it cannot be an upgrade (UPGRADE=true): what that run checks is the update, not the release.

--check says whether the hold can happen and fails if not, before anything is made: a run that
would fail at the hold should not install first. Without it, the verb waits the minutes out, or
until the run is cancelled.`,
		Args: cobra.NoArgs,
		RunE: func(c *cobra.Command, _ []string) error {
			h, err := parseHold(os.Getenv("HOLD_MINUTES"), os.Getenv("UPGRADE"), os.Getenv("WALK_AGE_RECIPIENT"))
			if err != nil {
				return err
			}
			p := programsOf(c, false)
			if check {
				return checkHold(p, h)
			}
			return holdFor(p, h)
		},
	}
	c.Flags().BoolVar(&check, "check", false, "say whether the hold can happen, and wait for nothing")
	return c
}

// hold is what a run was asked to keep its installation for, and who its sign-in is encrypted to.
type hold struct {
	minutes   int
	recipient string
}

// parseHold is the hold the workflow's input asks for, or why there can be none.
func parseHold(minutes, upgrade, recipient string) (hold, error) {
	if minutes == "" {
		return hold{}, nil
	}
	n, err := strconv.Atoi(minutes)
	if err != nil || n < 0 || n > maxHoldMinutes {
		return hold{}, fmt.Errorf("hold_minutes is %q: a whole number of minutes from 0 to %d", minutes, maxHoldMinutes)
	}
	if n == 0 {
		return hold{}, nil
	}
	if upgrade == "true" {
		return hold{}, fmt.Errorf("hold_minutes is %d on an upgrade: only an install from nothing is held", n)
	}
	if recipient == "" {
		return hold{}, fmt.Errorf("hold_minutes is %d and WALK_AGE_RECIPIENT is not set: the sign-in has nobody to be encrypted to", n)
	}
	return hold{minutes: n, recipient: recipient}, nil
}

// checkHold proves the recipient by encrypting nothing to it, which is all age needs to refuse one
// it cannot use.
func checkHold(p programs, h hold) error {
	if h.minutes == 0 {
		say(p, "no hold: the installation is removed once its checks end")
		return nil
	}
	if _, err := p.read("age", "-r", h.recipient); err != nil {
		return fmt.Errorf("WALK_AGE_RECIPIENT is not a recipient age can encrypt to: %w", err)
	}
	say(p, "holding the installation %d minutes once its checks pass", h.minutes)
	return nil
}

// holdFor waits the hold out. A cancelled run ends it early, and the removal runs either way.
func holdFor(p programs, h hold) error {
	if h.minutes == 0 {
		return nil
	}
	d := time.Duration(h.minutes) * time.Minute
	say(p, "held until %s: the sign-in is the artifact %s, encrypted to WALK_AGE_RECIPIENT", time.Now().Add(d).UTC().Format(time.RFC3339), walkArtifact)
	say(p, "  gh run download %s -R %s -n %s && age -d -i <identity> sign-in.json.age", os.Getenv("GITHUB_RUN_ID"), os.Getenv("GITHUB_REPOSITORY"), walkArtifact)
	say(p, "cancel the run to end the hold early")
	t := time.NewTimer(d)
	defer t.Stop()
	select {
	case <-t.C:
		say(p, "the hold is over")
		return nil
	case <-p.ctx.Done():
		return fmt.Errorf("the hold ended early: %w", p.ctx.Err())
	}
}
