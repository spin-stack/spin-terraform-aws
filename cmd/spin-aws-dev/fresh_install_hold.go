package main

import (
	"errors"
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
the run holds the one it made for HOLD_MINUTES once every check has passed, then removes it as it
removes any. Its sign-in leaves the run only encrypted, as the artifact ` + walkArtifact + `: to
WALK_AGE_RECIPIENT, the owner's, and to WALKER_AGE_RECIPIENT when the run was given one, the
walker's own, made for the walk, so that an agent reads the sign-in with no key of the owner's.
The administrator's password in it opens no login after an hour, however long the hold: the walker
logs in as it begins, then chooses a password and registers a passkey of their own.

HOLD_MINUTES is a whole number from 0, unset or empty on a scheduled run, which holds nothing,
up to ` + strconv.Itoa(maxHoldMinutes) + `. Above 0 it needs WALK_AGE_RECIPIENT, which age has to take as a recipient,
and it cannot be an upgrade (UPGRADE=true): what that run checks is the update, not the release.
WALKER_AGE_RECIPIENT needs a hold, and age has to take it too.

--check says whether the hold can happen and fails if not, before anything is made: a run that
would fail at the hold should not install first. Without it, the verb waits the minutes out, or
until the run is cancelled.`,
		Args: cobra.NoArgs,
		RunE: func(c *cobra.Command, _ []string) error {
			h, err := parseHold(os.Getenv("HOLD_MINUTES"), os.Getenv("UPGRADE"), os.Getenv("WALK_AGE_RECIPIENT"),
				os.Getenv("WALKER_AGE_RECIPIENT"))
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

// hold is what a run was asked to keep its installation for, and who its sign-in is encrypted to:
// the owner, and the walker when the run was given one.
type hold struct {
	minutes   int
	recipient string
	walker    string
}

// parseHold is the hold the workflow's input asks for, or why there can be none.
func parseHold(minutes, upgrade, recipient, walker string) (hold, error) {
	n := 0
	if minutes != "" {
		var err error
		if n, err = strconv.Atoi(minutes); err != nil || n < 0 || n > maxHoldMinutes {
			return hold{}, fmt.Errorf("hold_minutes is %q: a whole number of minutes from 0 to %d", minutes, maxHoldMinutes)
		}
	}
	if n == 0 && walker != "" {
		return hold{}, errors.New("walker_recipient is set and hold_minutes is 0: nothing is held for a walker to sign in to")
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
	return hold{minutes: n, recipient: recipient, walker: walker}, nil
}

// checkHold proves the recipients by encrypting nothing to them, which is all age needs to refuse
// one it cannot use. The walker's is proved beside the owner's, as walk encrypts: age refuses to
// mix a post-quantum recipient with a classic one, which each alone would pass.
func checkHold(p programs, h hold) error {
	if h.minutes == 0 {
		say(p, "no hold: the installation is removed once its checks end")
		return nil
	}
	if _, err := p.read("age", "-r", h.recipient); err != nil {
		return fmt.Errorf("WALK_AGE_RECIPIENT is not a recipient age can encrypt to: %w", err)
	}
	if h.walker != "" {
		if _, err := p.read("age", "-r", h.recipient, "-r", h.walker); err != nil {
			return fmt.Errorf("walker_recipient is not a recipient age can encrypt to beside WALK_AGE_RECIPIENT, "+
				"which takes one of the same kind, post-quantum or classic (age-keygen -pq=false): %w", err)
		}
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
	to := "WALK_AGE_RECIPIENT"
	if h.walker != "" {
		to += " and the walker's recipient"
	}
	say(p, "held until %s: the sign-in is the artifact %s, encrypted to %s", time.Now().Add(d).UTC().Format(time.RFC3339), walkArtifact, to)
	say(p, "  gh run download %s -R %s -n %s && age -d -i <identity> sign-in.json.age", os.Getenv("GITHUB_RUN_ID"), os.Getenv("GITHUB_REPOSITORY"), walkArtifact)
	say(p, "log in within the hour: the administrator's password in it opens no login after that")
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
