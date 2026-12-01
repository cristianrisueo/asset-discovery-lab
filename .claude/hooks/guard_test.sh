#!/usr/bin/env bash
# Tests for guard.sh, audit-guard.sh and stop-tests.sh (make harness-test).
# Each case pipes one hook payload into a script running against a throwaway
# git repository under $TMPDIR and asserts its exit code: 0 allows, 2 blocks.
# The real repository is only read, for the component drift check.
set -uo pipefail

hooks=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$hooks/../.." && pwd)
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE

repo=$(mktemp -d "${TMPDIR:-/tmp}/harness-test.XXXXXX")
stop=$(mktemp -d "${TMPDIR:-/tmp}/harness-stop.XXXXXX")
trap 'rm -rf "$repo" "$stop"' EXIT

git_in() { local d=$1; shift; git -C "$d" -c core.hooksPath=/dev/null -c commit.gpgsign=false \
  -c user.email=harness-test@example.com -c user.name=harness-test "$@"; }
g() { git_in "$repo" "$@"; }
put() { mkdir -p "$(dirname "$1")" && printf '%s\n' "${2:-x}" >"$1"; }

# Fixture: main holds one file per protected area; feat/1-2-demo adds a new
# acceptance file that main does not have.
g init -q
g symbolic-ref HEAD refs/heads/main
for f in datacore/main.go adapter/main.go web/src/app.ts proto/adl/v1/entities.proto infra/doris/fe.conf \
  acceptance/gate_a_test.go gen/go/adl/v1/entities.pb.go processor/src/generated/java/Entities.java \
  processor/src/main/java/Job.java docs/development/decision-log.md docs/index.html specs/system-spec.md \
  specs/stories/1-demo/plan.md specs/stories/1-demo/tasks/2-demo/build.md .github/workflows/ci.yml \
  docker-compose.yml go.mod go.sum buf.yaml buf.gen.yaml README.md CLAUDE.md Makefile; do
  put "$repo/$f"
done
g add -A
g commit -q -m init
g switch -q -c feat/1-2-demo
put "$repo/acceptance/gate_f_test.go"
g add -A
g commit -q -m "test: gate F"
g branch -q feat/9-9-other
g switch -q main

F=feat/1-2-demo
G=guard.sh
A=audit-guard.sh
AUDIT=specs/stories/1-demo/tasks/2-demo/audit.md
pass=0
fail=0

report() { # <ok 0|1> <script> <rule> <want> <where> <label> <code> <expected>
  if [[ $1 == 1 ]]; then
    pass=$((pass + 1))
    printf 'PASS %-14s %-6s %-5s [%s] %s\n' "$2" "$3" "$4" "$5" "$6"
  else
    fail=$((fail + 1))
    printf 'FAIL %-14s %-6s %-5s [%s] %s (exit %s, want %s)\n' "$2" "$3" "$4" "$5" "$6" "$7" "$8"
  fi
}

run() { # <script> <rule> <block|allow> <branch> <label> <payload>
  local script=$1 rule=$2 want=$3 branch=$4 label=${5//$'\n'/ ⏎ } payload=$6 code expected=0
  g switch -q "$branch"
  if [[ ${JQ_MISSING:-} == 1 ]]; then
    CLAUDE_PROJECT_DIR=$repo PATH=/nonexistent "$BASH" "$hooks/$script" <<<"$payload" >/dev/null 2>&1
  else
    CLAUDE_PROJECT_DIR=$repo bash "$hooks/$script" <<<"$payload" >/dev/null 2>&1
  fi
  code=$?
  [[ $want == block ]] && expected=2
  report "$([[ $code == "$expected" ]] && echo 1 || echo 0)" "$script" "$rule" "$want" "$branch" "$label" "$code" "$expected"
}

bash_case() { # <script> <rule> <block|allow> <branch> <command>
  run "$1" "$2" "$3" "$4" "$5" "$(jq -nc --arg c "$5" --arg d "$repo" \
    '{session_id:"test-session",hook_event_name:"PreToolUse",tool_name:"Bash",tool_input:{command:$c},cwd:$d}')"
}

file_case() { # <script> <rule> <block|allow> <branch> <tool> <path relative to the repo, or absolute>
  local p=$6
  [[ $p == /* ]] || p=$repo/$p
  run "$1" "$2" "$3" "$4" "$5 $6" "$(jq -nc --arg t "$5" --arg p "$p" --arg d "$repo" \
    '{session_id:"test-session",hook_event_name:"PreToolUse",tool_name:$t,cwd:$d,
      tool_input:(if $t == "NotebookEdit" then {notebook_path:$p,new_source:"x"} else {file_path:$p,content:"x",old_string:"a",new_string:"b"} end)}')"
}

# --- guard.sh -----------------------------------------------------------------

# G7: fail closed
JQ_MISSING=1 bash_case $G G7 block main 'git status'
run $G G7 block main 'payload that is not JSON' 'not json'
run $G G7 block main 'Write without file_path' '{"tool_name":"Write","tool_input":{"content":"x"}}'
run $G G7 block main 'NotebookEdit without notebook_path' '{"tool_name":"NotebookEdit","tool_input":{}}'
file_case $G G7 allow main NotebookEdit specs/notes.ipynb
bash_case $G G7 allow main 'git status'

# G1: data
bash_case $G G1 block main 'make clean'
bash_case $G G1 block $F 'make -s clean'
bash_case $G G1 block $F 'make down clean'
bash_case $G G1 block $F 'go build ./... && make clean'
bash_case $G G1 block main 'docker compose down -v'
bash_case $G G1 block $F 'docker compose --profile core --profile lake --profile app down --volumes --remove-orphans'
bash_case $G G1 block $F 'docker-compose down -v'
bash_case $G G1 block $F 'docker volume rm adl_doris-fe-meta'
bash_case $G G1 block $F 'docker volume prune -f'
bash_case $G G1 block $F 'docker system prune --all --volumes'
bash_case $G G1 allow $F 'make down'
bash_case $G G1 allow $F 'make build && make up'
bash_case $G G1 allow $F 'make test COMPONENTS="datacore web"'
bash_case $G G1 allow $F 'docker compose --profile core down --remove-orphans'
bash_case $G G1 allow $F 'docker compose ps'
bash_case $G G1 allow $F 'docker volume ls'

# G2: main
bash_case $G G2 block main "git commit -m 'feat: x'"
bash_case $G G2 block main 'git -C . commit -am x'
bash_case $G G2 block $F 'git switch main && git commit -m x'
bash_case $G G2 block $F 'git push origin main'
bash_case $G G2 block $F 'git push origin HEAD:main'
bash_case $G G2 block $F 'git push origin feat/1-2-demo:refs/heads/main'
bash_case $G G2 block $F 'git push --force origin feat/1-2-demo'
bash_case $G G2 block $F 'git push -f'
bash_case $G G2 block $F 'git push --force-with-lease origin feat/1-2-demo'
bash_case $G G2 block $F 'git push origin +feat/1-2-demo'
bash_case $G G2 block $F 'git push origin --delete feat/1-2-demo'
bash_case $G G2 block $F 'git push origin :feat/1-2-demo'
bash_case $G G2 block main 'git push'
bash_case $G G2 block main 'git push -u origin HEAD'
bash_case $G G2 block $F 'gh api -X PUT repos/o/r/pulls/7/merge'
bash_case $G G2 block $F 'gh api --method DELETE repos/o/r/git/refs/heads/feat/1-2-demo'
bash_case $G G2 allow $F "git commit -m 'feat(datacore): x'"
bash_case $G G2 allow $F 'git push -u origin feat/1-2-demo'
bash_case $G G2 allow $F 'git push origin feat/1-2-demo'
bash_case $G G2 allow $F 'gh pr merge 7 --squash --delete-branch --subject "feat: x (#7)"'
bash_case $G G2 allow $F 'gh api repos/o/r/pulls/7'
bash_case $G G2 allow main "gh api graphql -f query='mutation { addSubIssue(input: {}) { issue { number } } }'"

# G3: code without a task
file_case $G G3 block main Edit datacore/main.go
file_case $G G3 block main Write web/src/new.ts
file_case $G G3 block main Write proto/adl/v1/new.proto
file_case $G G3 block main Write docker-compose.yml
file_case $G G3 block main Edit go.mod
file_case $G G3 block main Write buf.gen.yaml
file_case $G G3 block main Write .github/workflows/ci.yml
file_case $G G3 block main Write acceptance/gate_z_test.go
bash_case $G G3 block main "echo 'package x' > adapter/x.go"
bash_case $G G3 block main 'rm -rf infra/doris'
bash_case $G G3 block main 'git mv datacore/main.go datacore/app.go'
bash_case $G G3 block main "sed -i '' 's/a/b/' go.sum"
bash_case $G G3 block main 'cp /tmp/x.proto proto/adl/v1/x.proto'
bash_case $G G3 block main 'rm -rf *'
file_case $G G3 allow $F Edit datacore/main.go
bash_case $G G3 allow feat/9-9-other 'touch labkit/x.go'
file_case $G G3 allow main Write specs/stories/3-serial/plan.md
file_case $G G3 allow main Edit CLAUDE.md
file_case $G G3 allow main Edit Makefile
file_case $G G3 allow main Edit .claude/hooks/guard.sh
file_case $G G3 allow main Edit README.md
bash_case $G G3 allow main 'cat datacore/main.go'
bash_case $G G3 allow main 'cp datacore/main.go /tmp/main.go'
bash_case $G G3 allow main 'go test ./datacore/...'
bash_case $G G3 allow main 'git switch -c feat/1-3-x && touch datacore/x.go'
bash_case $G G3 allow main "gh pr create --title t --body \"\$(cat <<'EOF'
rm -rf datacore
echo x > go.mod
EOF
)\""

# G4: acceptance
file_case $G G4 block $F Edit acceptance/gate_a_test.go
bash_case $G G4 block $F 'rm acceptance/gate_a_test.go'
bash_case $G G4 block $F "sed -i '' 's/t.Fatal/t.Log/' acceptance/gate_a_test.go"
bash_case $G G4 block $F 'git mv acceptance/gate_a_test.go acceptance/gate_x_test.go'
bash_case $G G4 block $F 'echo "// skip" >> acceptance/gate_a_test.go'
bash_case $G G4 block $F 'rm -rf acceptance'
bash_case $G G4 block $F 'rm acceptance/*'
file_case $G G4 allow $F Write acceptance/gate_z_test.go
file_case $G G4 allow $F Edit acceptance/gate_f_test.go
bash_case $G G4 allow $F 'cat acceptance/gate_a_test.go'
bash_case $G G4 allow $F 'go vet -tags acceptance ./acceptance/...'

# G5: generated code
file_case $G G5 block $F Edit gen/go/adl/v1/entities.pb.go
file_case $G G5 block $F Write processor/src/generated/java/Entities.java
bash_case $G G5 block $F "sed -i '' 's/a/b/' gen/go/adl/v1/entities.pb.go"
bash_case $G G5 block $F 'echo x >> processor/src/generated/java/Entities.java'
bash_case $G G5 block $F 'mv gen/go/adl/v1/entities.pb.go /tmp/'
bash_case $G G5 block $F 'rm -rf gen'
bash_case $G G5 block $F 'rm -rf processor/src'
bash_case $G G5 allow $F 'make generate'
bash_case $G G5 allow $F 'cat gen/go/adl/v1/entities.pb.go'
file_case $G G5 allow $F Edit processor/src/main/java/Job.java

# G6: history
file_case $G G6 block main Edit docs/development/decision-log.md
file_case $G G6 block $F Write docs/development/new.md
bash_case $G G6 block main 'echo x >> docs/development/decision-log.md'
bash_case $G G6 block main 'rm -rf docs'
file_case $G G6 allow main Edit docs/index.html
bash_case $G G6 allow main 'cat docs/development/decision-log.md'

# Drift: the guard's component list equals `make -s components`.
want=$(make -s -C "$root" components 2>&1)
have=$(source "$hooks/guard.sh" && printf '%s' "${COMPONENT_DIRS[*]}")
report "$([[ $have == "$want" ]] && echo 1 || echo 0)" $G G3 equal repo 'COMPONENT_DIRS == make -s components' "'$have'" "'$want'"

# --- audit-guard.sh -------------------------------------------------------------

# A0: probe
bash_case $A A0 block $F ': audit-guard-probe'
bash_case $A A0 allow $F ': nothing'

# A1: file tools
file_case $A A1 allow $F Write $AUDIT
file_case $A A1 allow $F Edit $AUDIT
file_case $A A1 block $F Write specs/stories/1-demo/tasks/2-demo/build.md
file_case $A A1 block $F Edit specs/stories/1-demo/plan.md
file_case $A A1 block $F Edit datacore/main.go
file_case $A A1 block $F Write specs/system-spec.md
file_case $A A1 block $F Write /tmp/audit-notes.md
run $A A1 block $F 'Write without file_path' '{"tool_name":"Write","tool_input":{"content":"x"}}'

# A2: Bash writes
bash_case $A A2 block $F 'echo x > datacore/x.go'
bash_case $A A2 block $F 'rm specs/stories/1-demo/plan.md'
bash_case $A A2 block $F 'touch README.md'
bash_case $A A2 block $F "sed -i '' 's/a/b/' web/src/app.ts"
bash_case $A A2 allow $F "cat > $AUDIT <<'EOF'
<!-- harness:audit -->
## Audit: APPROVED
EOF"
bash_case $A A2 allow $F 'echo summary > /tmp/audit-summary.md'
bash_case $A A2 allow $F 'make lint test 2>&1 | tail -n 50'

# A3: make
bash_case $A A3 block $F 'make fmt'
bash_case $A A3 block $F 'make fmt COMPONENTS="datacore"'
bash_case $A A3 block $F 'make generate'
bash_case $A A3 allow $F 'make lint test'
bash_case $A A3 allow $F 'make down && make build && make up'
bash_case $A A3 allow $F 'make acceptance && make reconcile'
bash_case $A A3 allow $F 'make -s components'

# A4: git
bash_case $A A4 allow $F 'git status'
bash_case $A A4 allow $F 'git diff main...HEAD --stat'
bash_case $A A4 allow $F 'git log --oneline main..HEAD'
bash_case $A A4 allow $F "git show HEAD:$AUDIT"
bash_case $A A4 allow $F 'git fetch origin'
bash_case $A A4 allow $F 'git pull --ff-only'
bash_case $A A4 allow main 'git switch feat/1-2-demo'
bash_case $A A4 allow main 'git checkout feat/1-2-demo'
bash_case $A A4 allow $F 'git branch --show-current'
bash_case $A A4 allow $F "git add $AUDIT"
bash_case $A A4 block $F 'git checkout -- datacore/main.go'
bash_case $A A4 block $F 'git checkout datacore/main.go'
bash_case $A A4 block $F 'git checkout -b feat/1-2-copy'
bash_case $A A4 block $F 'git restore datacore/main.go'
bash_case $A A4 block $F 'git reset HEAD~1'
bash_case $A A4 block $F 'git stash'
bash_case $A A4 block $F 'git rebase main'
bash_case $A A4 block $F 'git merge main'
bash_case $A A4 block $F 'git pull origin main'
bash_case $A A4 block $F 'git branch -D feat/9-9-other'
bash_case $A A4 block $F 'git branch feat/1-2-copy'
bash_case $A A4 block $F 'git add -A'
bash_case $A A4 block $F 'git add .'
bash_case $A A4 block $F 'git add datacore/main.go'
put "$repo/$AUDIT" '## Audit: APPROVED'
bash_case $A A4 allow $F 'git commit -m "docs(audit): 2-demo round 1"'
bash_case $A A4 allow $F "git add $AUDIT && git commit -m 'docs(audit): 2-demo round 1'"
bash_case $A A4 block $F 'git commit --amend -m "docs(audit): 2-demo round 1"'
put "$repo/datacore/main.go" 'changed during the audit'
bash_case $A A4 block $F 'git commit -m "docs(audit): 2-demo round 1"'
bash_case $A A4 block $F 'git commit -am "docs(audit): 2-demo round 1"'
g checkout -q -- datacore/main.go
rm -f "$repo/$AUDIT"
bash_case $A A4 allow $F 'git push'
bash_case $A A4 allow $F 'git push origin feat/1-2-demo'
bash_case $A A4 allow $F 'git push -u origin HEAD'
bash_case $A A4 block $F 'git push origin feat/9-9-other'
bash_case $A A4 block $F 'git push --tags'
bash_case $A A4 block main 'git push origin feat/1-2-demo'

# A5: gh
bash_case $A A5 allow $F 'gh pr view 7 --json title,body,headRefName'
bash_case $A A5 allow $F 'gh pr diff 7'
bash_case $A A5 allow $F 'gh pr checks 7'
bash_case $A A5 allow main 'gh pr checkout 7'
bash_case $A A5 allow $F "gh pr comment 7 --body \"\$(cat <<'EOF'
## Audit: APPROVED
EOF
)\""
bash_case $A A5 allow $F 'gh issue view 2 --json body'
bash_case $A A5 allow $F 'gh run list --branch feat/1-2-demo'
bash_case $A A5 allow $F 'gh api repos/o/r/issues/2/sub_issues'
bash_case $A A5 block $F 'gh pr merge 7 --squash'
bash_case $A A5 block $F 'gh pr edit 7 --title x'
bash_case $A A5 block $F 'gh pr close 7'
bash_case $A A5 block $F 'gh issue close 2'
bash_case $A A5 block $F 'gh issue comment 2 --body x'
bash_case $A A5 block $F 'gh api -X POST repos/o/r/issues/2/comments'
bash_case $A A5 block $F "gh api graphql -f query='query { viewer { login } }'"
bash_case $A A5 block $F 'gh api repos/o/r/issues/2 -f state=closed'

# --- stop-tests.sh --------------------------------------------------------------

s() { git_in "$stop" "$@"; }
s init -q
s symbolic-ref HEAD refs/heads/main
printf 'components:\n\t@echo datacore web\nfmt:\n\t@echo fmt $(COMPONENTS)\ntest:\n\t@test -z "$(STOP_FAIL)" || { echo "unit tests failed: $(COMPONENTS)"; exit 1; }\n' >"$stop/Makefile"
put "$stop/datacore/main.go"
put "$stop/specs/notes.md"
s add -A
s commit -q -m init
s switch -q -c feat/1-2-demo

stop_case() { # <block|allow> <label> <stop_hook_active> [STOP_FAIL]
  local want=$1 label=$2 code expected=0 payload
  payload=$(jq -nc --argjson a "$3" '{session_id:"stop-session",hook_event_name:"Stop",stop_hook_active:$a}')
  CLAUDE_PROJECT_DIR=$stop STOP_FAIL=${4:-} bash "$hooks/stop-tests.sh" <<<"$payload" >/dev/null 2>&1
  code=$?
  [[ $want == block ]] && expected=2
  report "$([[ $code == "$expected" ]] && echo 1 || echo 0)" stop-tests.sh Stop "$want" "$(s branch --show-current)" "$label" "$code" "$expected"
}

stop_case allow 'no component touched, tests failing' false 1
put "$stop/specs/notes.md" 'only specs changed'
stop_case allow 'only specs/ touched, tests failing' false 1
put "$stop/datacore/main.go" 'changed'
stop_case block 'datacore touched (uncommitted), tests failing' false 1
stop_case allow 'datacore touched, tests passing' false
stop_case allow 'stop_hook_active, tests failing' true 1
printf 'stop-session\n' >"$stop/.git/harness-audit-session"
stop_case allow 'audit session (marker), tests failing' false 1
rm -f "$stop/.git/harness-audit-session"
s commit -q -am 'feat: change datacore'
stop_case block 'datacore touched (committed), tests failing' false 1
s switch -q main
stop_case allow 'on main, tests failing' false 1

printf '\n%d passed, %d failed\n' "$pass" "$fail"
((fail == 0))
