package buildcheck

import (
	"strings"
	"testing"
)

// workflowSteps splits a workflow with a single job into its steps: each
// element holds one step's lines, from its "- " line up to the next step.
func workflowSteps(t *testing.T, rel string) []string {
	t.Helper()
	var steps []string
	var cur []string
	indent := ""
	inSteps := false
	for line := range strings.SplitSeq(repoFile(t, rel), "\n") {
		trimmed := strings.TrimSpace(line)
		if trimmed == "steps:" {
			inSteps = true
			continue
		}
		if !inSteps || trimmed == "" || strings.HasPrefix(trimmed, "#") {
			continue
		}
		lead := line[:len(line)-len(strings.TrimLeft(line, " "))]
		if indent == "" && strings.HasPrefix(trimmed, "- ") {
			indent = lead
		}
		if lead == indent && strings.HasPrefix(trimmed, "- ") {
			if cur != nil {
				steps = append(steps, strings.Join(cur, "\n"))
			}
			cur = nil
		}
		cur = append(cur, line)
	}
	if cur != nil {
		steps = append(steps, strings.Join(cur, "\n"))
	}
	return steps
}

func TestE2ERestoresMavenCacheBeforeBuild(t *testing.T) {
	steps := workflowSteps(t, ".github/workflows/e2e.yml")
	find := func(match func(string) bool) int { return indexOf(steps, match) }

	build := find(func(s string) bool { return strings.Contains(s, "run: make build") })
	restore := find(func(s string) bool { return strings.Contains(s, "uses: actions/cache@") })
	dance := find(func(s string) bool {
		return strings.Contains(s, "uses: reproducible-containers/buildkit-cache-dance@v3")
	})

	if build < 0 {
		t.Fatalf("e2e.yml has no `make build` step")
	}
	if restore < 0 {
		t.Fatalf("e2e.yml has no actions/cache step to restore the Maven repository")
	}
	if dance < 0 {
		t.Fatalf("e2e.yml has no buildkit-cache-dance v3 step to inject the cache mount")
	}

	cache := steps[restore]
	for _, want := range []string{"hashFiles('processor/pom.xml'", "'processor/.mvn/**'", "restore-keys:"} {
		if !strings.Contains(cache, want) {
			t.Errorf("the actions/cache step lacks %q:\n%s", want, cache)
		}
	}
	if !strings.Contains(steps[dance], "/root/.m2") {
		t.Errorf("the buildkit-cache-dance step does not target /root/.m2:\n%s", steps[dance])
	}
	if dance <= restore || build <= dance {
		t.Errorf("steps out of order: actions/cache (%d), cache-dance (%d) and make build (%d) must run in that order",
			restore, dance, build)
	}
}
