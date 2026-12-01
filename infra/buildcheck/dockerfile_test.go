// Package buildcheck holds test-only checks of the build wiring that has no
// code of its own: the processor's Dockerfile, its Maven configuration, its
// retry script and the e2e workflow (story #3).
package buildcheck

import (
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
)

// repoFile reads a file by its path relative to the repository root.
func repoFile(t *testing.T, rel string) string {
	t.Helper()
	b, err := os.ReadFile(filepath.Join("..", "..", filepath.FromSlash(rel)))
	if err != nil {
		t.Fatalf("read %s: %v", rel, err)
	}
	return string(b)
}

// buildStage returns the instructions of the processor Dockerfile's first
// stage, one per element, with line continuations joined.
func buildStage(t *testing.T) []string {
	t.Helper()
	var out []string
	var cur strings.Builder
	froms := 0
	for line := range strings.SplitSeq(repoFile(t, "processor/Dockerfile"), "\n") {
		trimmed := strings.TrimSpace(line)
		if cur.Len() == 0 && (trimmed == "" || strings.HasPrefix(trimmed, "#")) {
			continue
		}
		if head, ok := strings.CutSuffix(trimmed, "\\"); ok {
			cur.WriteString(head)
			cur.WriteString(" ")
			continue
		}
		cur.WriteString(trimmed)
		instr := cur.String()
		cur.Reset()
		if strings.HasPrefix(instr, "FROM ") {
			froms++
			if froms > 1 {
				break
			}
		}
		out = append(out, instr)
	}
	return out
}

func indexOf(instrs []string, match func(string) bool) int {
	for i, s := range instrs {
		if match(s) {
			return i
		}
	}
	return -1
}

// fullCoordinates matches a plugin goal named as group:artifact:version:goal,
// which needs no prefix lookup in the group metadata (plan D4).
var fullCoordinates = regexp.MustCompile(`\b[a-z][a-z0-9.]*:[a-z0-9-]+-plugin:[0-9][0-9A-Za-z.-]*:[a-z-]+\b`)

func TestDockerfileResolvesThroughRetry(t *testing.T) {
	instrs := buildStage(t)
	pom := indexOf(instrs, func(s string) bool { return strings.HasPrefix(s, "COPY pom.xml") })
	src := indexOf(instrs, func(s string) bool { return strings.HasPrefix(s, "COPY src") })
	resolve := indexOf(instrs, func(s string) bool {
		return strings.HasPrefix(s, "RUN ") && strings.Contains(s, "mvn-retry.sh")
	})
	pkg := indexOf(instrs, func(s string) bool {
		return strings.HasPrefix(s, "RUN ") && strings.Contains(s, " package")
	})

	if pom < 0 || src < 0 || pkg < 0 {
		t.Fatalf("build stage lacks COPY pom.xml (%d), COPY src (%d) or the package RUN (%d):\n%s",
			pom, src, pkg, strings.Join(instrs, "\n"))
	}
	if resolve < 0 {
		t.Fatalf("no RUN in the build stage goes through mvn-retry.sh:\n%s", strings.Join(instrs, "\n"))
	}
	if resolve <= pom || src <= resolve {
		t.Errorf("the resolve step (%d) must come after COPY pom.xml (%d) and before COPY src (%d)", resolve, pom, src)
	}
	if pkg < src {
		t.Errorf("the package step (%d) must come after COPY src (%d)", pkg, src)
	}
	copyScript := indexOf(instrs, func(s string) bool {
		return strings.HasPrefix(s, "COPY ") && strings.Contains(s, "mvn-retry.sh")
	})
	if copyScript < 0 || copyScript > resolve {
		t.Errorf("mvn-retry.sh must be copied (%d) before the resolve step (%d)", copyScript, resolve)
	}

	step := instrs[resolve]
	if !fullCoordinates.MatchString(step) {
		t.Errorf("the resolve step must name its plugin by full coordinates (group:artifact:version:goal): %s", step)
	}
	if regexp.MustCompile(`\sdependency:`).MatchString(step) {
		t.Errorf("the resolve step must not use the dependency: prefix: %s", step)
	}
	for i, s := range map[string]string{"resolve": step, "package": instrs[pkg]} {
		if !strings.Contains(s, "--mount=type=cache,target=/root/.m2") {
			t.Errorf("the %s step must keep the /root/.m2 cache mount: %s", i, s)
		}
	}
	if strings.Contains(instrs[pkg], "mvn-retry.sh") {
		t.Errorf("the package step must not be retried (a compile error is never transient): %s", instrs[pkg])
	}
}

func TestMavenConfigRetries5xx(t *testing.T) {
	props := map[string]string{}
	for line := range strings.SplitSeq(repoFile(t, "processor/.mvn/maven.config"), "\n") {
		line = strings.TrimSpace(line)
		if k, v, ok := strings.Cut(strings.TrimPrefix(line, "-D"), "="); ok {
			props[k] = v
		}
	}

	const prefix = "aether.connector.http.retryHandler."
	if got := props[prefix+"count"]; got != "10" {
		t.Errorf("%scount = %q, want 10", prefix, got)
	}
	if got := props[prefix+"interval"]; got != "10000" {
		t.Errorf("%sinterval = %q, want 10000", prefix, got)
	}
	codes := map[string]bool{}
	for c := range strings.SplitSeq(props[prefix+"serviceUnavailable"], ",") {
		codes[strings.TrimSpace(c)] = true
	}
	for _, want := range []string{"429", "500", "502", "503", "504"} {
		if !codes[want] {
			t.Errorf("%sserviceUnavailable = %q, missing %s", prefix, props[prefix+"serviceUnavailable"], want)
		}
	}
}
