package buildcheck

import (
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
)

// fakeMvn fails until its attempt number reaches MVN_FAKE_SUCCEED_ON (0: never
// succeeds) and records each call's arguments, one call per line.
const fakeMvn = `#!/usr/bin/env bash
echo "$*" >> "$FAKE_DIR/calls"
n=$(wc -l < "$FAKE_DIR/calls")
if [ "${MVN_FAKE_SUCCEED_ON:-0}" -ne 0 ] && [ "$n" -ge "$MVN_FAKE_SUCCEED_ON" ]; then exit 0; fi
exit 7
`

// fakeSleep records each delay instead of waiting.
const fakeSleep = `#!/usr/bin/env bash
echo "$1" >> "$FAKE_DIR/sleeps"
`

type retryRun struct {
	exitCode int
	calls    []string
	sleeps   []int
	output   string
}

// runRetry runs processor/mvn-retry.sh with a fake mvn and a fake sleep first
// on PATH, so it takes no real time.
func runRetry(t *testing.T, attempts, succeedOn int) retryRun {
	t.Helper()
	script, err := filepath.Abs(filepath.Join("..", "..", "processor", "mvn-retry.sh"))
	if err != nil {
		t.Fatal(err)
	}
	dir := t.TempDir()
	for name, body := range map[string]string{"mvn": fakeMvn, "sleep": fakeSleep} {
		if err := os.WriteFile(filepath.Join(dir, name), []byte(body), 0o755); err != nil {
			t.Fatal(err)
		}
	}

	cmd := exec.Command("bash", script, "mvn", "-B", "-q", "resolve-step")
	cmd.Env = append(os.Environ(),
		"PATH="+dir+string(os.PathListSeparator)+os.Getenv("PATH"),
		"FAKE_DIR="+dir,
		"MVN_FAKE_SUCCEED_ON="+strconv.Itoa(succeedOn),
		"MVN_RETRY_ATTEMPTS="+strconv.Itoa(attempts),
		"MVN_RETRY_DELAY=1",
		"MVN_RETRY_MAX_DELAY=1000",
	)
	out, err := cmd.CombinedOutput()

	run := retryRun{output: string(out)}
	var exitErr *exec.ExitError
	switch {
	case err == nil:
	case errors.As(err, &exitErr):
		run.exitCode = exitErr.ExitCode()
	default:
		t.Fatalf("run %s: %v", script, err)
	}
	run.calls = readLines(t, filepath.Join(dir, "calls"))
	for _, s := range readLines(t, filepath.Join(dir, "sleeps")) {
		d, err := strconv.Atoi(s)
		if err != nil {
			t.Fatalf("sleep got a non-integer delay %q", s)
		}
		run.sleeps = append(run.sleeps, d)
	}
	return run
}

func readLines(t *testing.T, path string) []string {
	t.Helper()
	b, err := os.ReadFile(path)
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	if err != nil {
		t.Fatal(err)
	}
	var lines []string
	for l := range strings.SplitSeq(string(b), "\n") {
		if l = strings.TrimSpace(l); l != "" {
			lines = append(lines, l)
		}
	}
	return lines
}

func TestMvnRetryRetriesWithBackoff(t *testing.T) {
	run := runRetry(t, 5, 4)

	if run.exitCode != 0 {
		t.Errorf("exit code = %d, want 0 once mvn succeeds\n%s", run.exitCode, run.output)
	}
	if len(run.calls) != 4 {
		t.Fatalf("mvn ran %d times, want 4 (three failures, then success)\n%s", len(run.calls), run.output)
	}
	for i, c := range run.calls {
		if c != "-B -q resolve-step" {
			t.Errorf("call %d got args %q, want the script's arguments unchanged", i+1, c)
		}
	}
	if len(run.sleeps) != 3 {
		t.Fatalf("slept %d times (%v), want 3: once between each pair of attempts", len(run.sleeps), run.sleeps)
	}
	for i := 1; i < len(run.sleeps); i++ {
		if run.sleeps[i] <= run.sleeps[i-1] {
			t.Errorf("delays %v do not grow: backoff must increase between attempts", run.sleeps)
			break
		}
	}
	if run.sleeps[0] != 1 {
		t.Errorf("first delay = %d, want MVN_RETRY_DELAY (1)", run.sleeps[0])
	}
}

func TestMvnRetryGivesUpAfterLastAttempt(t *testing.T) {
	run := runRetry(t, 3, 0)

	if run.exitCode != 7 {
		t.Errorf("exit code = %d, want mvn's own exit code (7) after the last attempt\n%s", run.exitCode, run.output)
	}
	if len(run.calls) != 3 {
		t.Errorf("mvn ran %d times, want exactly MVN_RETRY_ATTEMPTS (3)\n%s", len(run.calls), run.output)
	}
	if len(run.sleeps) != 2 {
		t.Errorf("slept %d times (%v), want 2: never after the last attempt", len(run.sleeps), run.sleeps)
	}
}
