package main

import "fmt"

// alert is the one open issue, under its label and assigned to somebody, that says a scheduled run
// found something wrong: each run that finds it wrong again comments on it, and the first that finds
// it right closes it, so a week of red is one issue and not a list of runs nobody reads.
type alert struct {
	label, description, title string
}

// report opens the issue, assigned to assignee, or comments on the one already open, with body.
func (a alert) report(p programs, assignee, body string) error {
	_ = p.write("", "gh", "label", "create", a.label, "--color", "B60205", "--description", a.description, "--force")
	if issue, err := a.open(p); err == nil && issue != "" {
		return p.write("", "gh", "issue", "comment", issue, "--body", body)
	}
	return p.write("", "gh", "issue", "create", "--title", a.title, "--label", a.label, "--assignee", assignee, "--body", body)
}

// close closes the open issue, if there is one, saying why. What it watched is right either way, so
// a failure here is said and fails nothing.
func (a alert) close(p programs, why string) {
	issue, err := a.open(p)
	if err == nil && issue != "" {
		err = p.write("", "gh", "issue", "close", issue, "--comment", why)
	}
	if err != nil {
		_, _ = fmt.Fprintf(p.err, "closing the issue: %v\n", err)
	}
}

func (a alert) open(p programs) (string, error) {
	raw, err := p.read("gh", "issue", "list", "--label", a.label, "--state", "open", "--limit", "1", "--json", "number")
	if err != nil {
		return "", err
	}
	return firstNumber(raw)
}
