#!/usr/bin/env bash
# Tests for story.sh and run-story.sh (make harness-test). They run against a
# throwaway repository with a bare origin under $TMPDIR, and fake gh, docker
# and claude on the PATH. The real repository is never touched.
set -uo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE CLAUDE_PROJECT_DIR

tmp=$(mktemp -d "${TMPDIR:-/tmp}/story-test.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
origin=$tmp/origin.git
repo=$tmp/repo
bin=$tmp/bin
export FAKE_PRS=$tmp/prs FAKE_VERDICTS=$tmp/verdicts FAKE_HEAD_FILE=$tmp/head FAKE_RUNS=$tmp/runs \
  FAKE_CALLS=$tmp/run-list-calls
mkdir -p "$bin"
: >"$FAKE_PRS"

export GIT_CONFIG_COUNT=4 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=/dev/null \
  GIT_CONFIG_KEY_1=commit.gpgsign GIT_CONFIG_VALUE_1=false GIT_CONFIG_KEY_2=user.email \
  GIT_CONFIG_VALUE_2=harness-test@example.com GIT_CONFIG_KEY_3=user.name GIT_CONFIG_VALUE_3=harness-test
g() { git -C "$repo" "$@"; }

# Fake gh: `gh pr list --head <b> --state open|all` prints "<number> <STATE>"
# for each "<branch> <number> <STATE>" line of $FAKE_PRS. `gh pr view` prints
# the PR's head commit from $FAKE_HEAD_FILE. `gh run list --commit <sha>` prints
# the first "<sha> <id> <status> <conclusion>" line of $FAKE_RUNS for that sha
# (newest first), but nothing in its first $FAKE_RUNS_DELAY calls. `gh run watch
# <id>` completes that run with $FAKE_WATCH_CONCLUSION and, with
# $FAKE_PUSH_DURING_WATCH, moves the PR's head. `gh run view` prints $FAKE_FAILED_JOBS.
cat >"$bin/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "pr view") cat "$FAKE_HEAD_FILE"; exit 0 ;;
  "run list")
    sha=""
    while (($#)); do [[ $1 == --commit ]] && { sha=$2; shift; }; shift; done
    c=$(($(cat "$FAKE_CALLS" 2>/dev/null || echo 0) + 1)) && echo "$c" >"$FAKE_CALLS"
    ((c > ${FAKE_RUNS_DELAY:-0})) || exit 0
    while read -r s id st co; do
      [[ $s == "$sha" ]] && { echo "$id $st $co https://example.test/runs/$id"; break; }
    done <"$FAKE_RUNS"
    exit 0 ;;
  "run watch")
    awk -v id="$3" -v c="${FAKE_WATCH_CONCLUSION:-success}" '$2 == id {$3 = "completed"; $4 = c} 1' \
      "$FAKE_RUNS" >"$FAKE_RUNS.new" && mv "$FAKE_RUNS.new" "$FAKE_RUNS"
    [[ -n ${FAKE_PUSH_DURING_WATCH:-} ]] && echo "$FAKE_PUSH_DURING_WATCH" >"$FAKE_HEAD_FILE"
    exit 0 ;;
  "run view") echo "${FAKE_FAILED_JOBS:-}"; exit 0 ;;
esac
head="" state=open
while (($#)); do case $1 in --head) head=$2; shift ;; --state) state=$2; shift ;; esac; shift; done
while read -r b n s; do
  [[ $b == "$head" ]] || continue
  [[ $state == all || $s == OPEN ]] && echo "$n $s"
done <"$FAKE_PRS"
exit 0
EOF
# Fake docker: ids from FAKE_ALL, running ids from FAKE_RUNNING, FinishedAt
# from FAKE_FINISHED (one per line).
cat >"$bin/docker" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "ps -aq") printf '%s' "${FAKE_ALL:-}" ;;
  "ps -q") printf '%s' "${FAKE_RUNNING:-}" ;;
  inspect*) printf '%b\n' "${FAKE_FINISHED:-}" ;;
esac
EOF
# Fake claude: /build commits to the task branch, pushes it and opens its PR;
# /audit writes the next round of audit.md with the next verdict of
# $FAKE_VERDICTS. With FAKE_IDLE=1 it does nothing.
cat >"$bin/claude" <<'EOF'
#!/usr/bin/env bash
prompt=$2 b=feat/7-11-alpha a=specs/stories/7-alpha/tasks/11-alpha/audit.md
if [[ ${FAKE_IDLE:-} != 1 ]]; then
  case $prompt in
    "/build 7 auto")
      git switch -q "$b" 2>/dev/null || git switch -q -c "$b"
      date +%s%N >>work.txt && git add -A && git commit -q -m build && git push -q -u origin "$b" 2>/dev/null
      grep -q "^$b " "$FAKE_PRS" || echo "$b 21 OPEN" >>"$FAKE_PRS"
      ;;
    "/audit 7 auto")
      r=$(( $(grep -c '^### Round ' "$a" 2>/dev/null || true) + 1 ))
      v=$(sed -n "${r}p" "$FAKE_VERDICTS")
      mkdir -p "$(dirname "$a")"
      { printf '<!-- harness:audit -->\n## Audit: %s\n\n### Round %s\n' "$v" "$r"
        [[ -f $a ]] && grep '^### Round ' "$a"; } >"$a.new"
      mv "$a.new" "$a"
      git add "$a" && git commit -q -m audit && git push -q 2>/dev/null
      ;;
  esac
fi
echo '{"type":"result","result":"Next: fake step done","permission_denials":[]}'
EOF
chmod +x "$bin"/*
export PATH=$bin:$PATH

pass=0
fail=0
check() { # <label> <ok 0|1> <detail>
  if [[ $2 == 1 ]]; then pass=$((pass + 1)); printf 'PASS %s\n' "$1"
  else fail=$((fail + 1)); printf 'FAIL %s\n%s\n' "$1" "$3" | sed '2,$s/^/     /'; fi
}
# <label> <want exit> <want substring…> -- <command…>
expect() {
  local label=$1 want=$2 out rc ok=1 w
  shift 2
  local subs=()
  while [[ $1 != -- ]]; do subs+=("$1"); shift; done
  shift
  out=$(cd "$repo" && "$@" 2>&1)
  rc=$?
  [[ $rc == "$want" ]] || ok=0
  for w in ${subs[@]+"${subs[@]}"}; do [[ $out == *"$w"* ]] || ok=0; done
  check "$label" "$ok" "exit $rc (want $want); output:"$'\n'"$out"
}
SS=$repo/.claude/story.sh
RS=$repo/.claude/run-story.sh
S() { bash "$SS" "$@"; }
R() { bash "$RS" "$@"; }

plan() { # <T1 box> <T2 box> [T2 issue]
  mkdir -p "$repo/specs/stories/7-alpha"
  cat >"$repo/specs/stories/7-alpha/plan.md" <<EOF
# Plan: #7 Alpha

## Tasks

### T1 · #11 · First thing

- **Folder:** \`tasks/11-alpha/\` · **Branch:** \`feat/7-11-alpha\`
- **Stack:** yes (it changes the adapter)
- **Gates:** A, C

### T2 · #${3:-12} · Second thing

- **Folder:** \`tasks/${3:-12}-beta/\` · **Branch:** \`feat/7-${3:-12}-beta\`
- **Stack:** no (docs only)
- **Gates:** none

## Checklist

- [$1] T1 #11 First thing
- [$2] T2 #${3:-12} Second thing
EOF
}
audit() { # <verdict> <rounds>: commit audit.md on the task branch and push it
  local a=specs/stories/7-alpha/tasks/11-alpha/audit.md r
  g switch -q feat/7-11-alpha
  mkdir -p "$repo/$(dirname "$a")"
  { printf '<!-- harness:audit -->\n## Audit: %s\n' "$1"; for ((r = $2; r >= 1; r--)); do printf '\n### Round %s\n' "$r"; done; } >"$repo/$a"
  g add -A && g commit -q -m "audit $1" && g push -q 2>/dev/null
  g switch -q main
}

git init -q --bare "$origin"
git init -q "$repo"
g symbolic-ref HEAD refs/heads/main
mkdir -p "$repo/.claude"
cp "$here/story.sh" "$here/run-story.sh" "$repo/.claude/"
printf 'x\n' >"$repo/README.md"
printf '.claude/logs/\n' >"$repo/.gitignore"
g add -A && g commit -q -m init && g remote add origin "$origin" && g push -q -u origin main 2>/dev/null

# --- story.sh task ------------------------------------------------------------
expect 'task: no plan.md' 1 'has no plan.md' -- S task 7
expect 'task: bad usage' 1 'usage' -- S task x
plan ' ' ' '
expect 'task: first unchecked task, untracked plan on main' 0 'task=11' 'n=T1' 'branch=feat/7-11-alpha' \
  'task_dir=specs/stories/7-alpha/tasks/11-alpha' 'stack=yes' 'gates=A,C' 'plan_source=worktree' -- S task 7
expect 'state: new (no PR, no branch)' 0 'state=new' 'pr=' -- S state 7
expect 'pr: no open PR' 1 '0 open PRs with head feat/7-11-alpha' -- S pr 7

# The first task's branch carries plan.md; back on main, plan.md is only on the branch.
g switch -q -c feat/7-11-alpha && g add -A && g commit -q -m T1 && g push -q -u origin feat/7-11-alpha 2>/dev/null
g switch -q main
expect 'state: branch without PR' 0 'state=other' 'exists without a PR' -- S state 7
echo 'feat/7-11-alpha 21 OPEN' >"$FAKE_PRS"
expect 'state: open PR, no audit.md; plan read from the branch' 0 'state=audit-missing' 'pr=21' \
  'plan_source=origin/feat/7-11-alpha' -- S state 7
expect 'pr: exactly one open PR' 0 'pr=21' 'task=11' -- S pr 7

# story.sh ci: only the ci.yml run of the PR's current commit counts.
ci() { # <head> <"sha id status conclusion"…>: the PR's head and its runs, newest first
  echo "$1" >"$FAKE_HEAD_FILE"
  shift
  printf '%s\n' "$@" >"$FAKE_RUNS"
  rm -f "$FAKE_CALLS"
}
C() { env HARNESS_CI_POLL=1 HARNESS_CI_WAIT=2 "$@" bash "$SS" ci 7; }
ci bbb 'bbb 102 completed success' 'aaa 101 completed success'
expect 'ci: green run of the current commit' 0 'ci=success' 'pr=21' 'head=bbb' 'run=102' -- C
ci bbb 'aaa 101 completed success'
expect 'ci: a green of an earlier commit does not count' 5 'ci=missing' 'may have been lost' \
  'gh workflow run ci.yml --ref feat/7-11-alpha' -- C
ci bbb 'bbb 102 completed success'
expect 'ci: the run appears during the wait' 0 'ci=success' -- C FAKE_RUNS_DELAY=1
ci bbb 'bbb 102 in_progress -'
expect 'ci: in progress, watched until green' 0 'ci=success' 'conclusion=success' -- C
ci bbb 'bbb 102 queued -'
expect 'ci: in progress, watched until red' 4 'ci=failure' 'conclusion=failure' 'failed=image web' -- \
  C FAKE_WATCH_CONCLUSION=failure FAKE_FAILED_JOBS='image web'
ci bbb 'bbb 102 completed cancelled'
expect 'ci: finished and cancelled' 4 'ci=failure' 'conclusion=cancelled' -- C
ci bbb 'bbb 102 in_progress -'
expect 'ci: a push during the wait' 1 'head moved from bbb to ccc' -- C FAKE_PUSH_DURING_WATCH=ccc
audit 'CHANGES REQUESTED' 1
expect 'state: CHANGES REQUESTED, round 1' 0 'state=changes-requested' 'round=1' -- S state 7
audit 'APPROVED' 2
expect 'state: APPROVED, round 2' 0 'state=approved' 'round=2' -- S state 7
audit 'HALTED' 3
expect 'state: HALTED, round 3' 0 'state=halted' 'round=3' -- S state 7
audit 'MAYBE' 1
expect 'state: unknown verdict' 0 'state=other' 'unknown verdict' -- S state 7
echo 'feat/7-11-alpha 22 OPEN' >>"$FAKE_PRS"
expect 'pr: two open PRs' 1 '2 open PRs' -- S pr 7
expect 'state: two open PRs' 0 'state=other' '2 open PRs' -- S state 7

# T1 merged (ticked on main); T2 is next.
g switch -q feat/7-11-alpha && plan x ' ' && g add -A && g commit -q -m tick && g push -q 2>/dev/null
g switch -q main && g merge -q --squash feat/7-11-alpha >/dev/null && g commit -q -m 'T1 (#21)' && g push -q 2>/dev/null
echo 'feat/7-11-alpha 21 MERGED' >"$FAKE_PRS"
expect 'task: next unchecked task after a merge' 0 'task=12' 'n=T2' 'stack=no' 'gates=none' -- S task 7
expect 'state: next task is new' 0 'state=new' 'task=12' -- S state 7
plan x x && g commit -q -am 'T2 (#23)'
expect 'task: every task checked' 3 'every task' -- S task 7
expect 'state: done' 0 'state=done' -- S state 7
expect 'pr: done' 3 'no PR is in progress' -- S pr 7
plan x ' ' '?'
expect 'task: issue number missing' 1 'no issue number yet' -- S task 7
g checkout -q -- .

# --- story.sh stack-stale --------------------------------------------------------
now=1764633600 # 2025-12-02T00:00:00Z
expect 'stack-stale: no stack' 0 'stack=absent' -- env FAKE_ALL= bash "$SS" stack-stale
expect 'stack-stale: running' 0 'stack=running' -- env FAKE_ALL=a FAKE_RUNNING=a bash "$SS" stack-stale
expect 'stack-stale: stopped 2 h ago' 0 'stack=stopped' -- env HARNESS_NOW=$now FAKE_ALL=$'a\nb' \
  FAKE_FINISHED='2025-11-28T10:00:00.1Z\n2025-12-01T22:00:00.123456789Z' bash "$SS" stack-stale
expect 'stack-stale: stopped 3 days ago' 1 'stack=stale' 'make clean' -- env HARNESS_NOW=$now FAKE_ALL=$'a\nb' \
  FAKE_FINISHED='0001-01-01T00:00:00Z\n2025-11-29T00:00:00.5Z' bash "$SS" stack-stale

# --- run-story.sh ------------------------------------------------------------------
# Fresh story state: T1 unchecked, no branch, no PR.
g push -q origin --delete feat/7-11-alpha 2>/dev/null
g branch -q -D feat/7-11-alpha
g reset -q --hard HEAD~2 && g push -q -f origin main 2>/dev/null
rm -rf "$repo/specs" && plan ' ' ' '
: >"$FAKE_PRS"
expect 'run-story: bad usage' 2 'usage' -- R
expect 'run-story: dry run of a new task launches nothing' 0 'dry run' '-p "/build 7 auto"' '-p "/audit 7 auto"' \
  '--permission-mode acceptEdits' -- env CLAUDE_BIN=/nonexistent bash "$RS" --dry-run 7
expect 'run-story: a step that does nothing stops the loop' 1 'without an open PR' -- env FAKE_IDLE=1 bash "$RS" 7
printf 'CHANGES REQUESTED\nAPPROVED\n' >"$FAKE_VERDICTS"
expect 'run-story: CHANGES REQUESTED, fix round, then APPROVED' 0 'audit round 1: changes-requested' \
  'audit round 2: approved' 'Siguiente: /ship 7' -- R 7
n=$(find "$repo/.claude/logs" -name '*.log' | wc -l | tr -d ' ')
check 'run-story: one log per step (2 builds, 2 audits, 1 idle build)' "$([[ $n == 5 ]] && echo 1 || echo 0)" "logs: $n"
expect 'run-story: dry run of an approved task' 0 'Siguiente: /ship 7' -- R --dry-run 7
g switch -q feat/7-11-alpha
printf 'CHANGES REQUESTED\nCHANGES REQUESTED\nHALTED\n' >"$FAKE_VERDICTS"
git -C "$repo" rm -q specs/stories/7-alpha/tasks/11-alpha/audit.md && g commit -q -m reset && g push -q 2>/dev/null
expect 'run-story: two fix rounds, then HALTED stops' 1 'audit round 3: halted' 'HALTED at round 3' -- R 7
printf 'BOGUS\n' >"$FAKE_VERDICTS"
git -C "$repo" rm -q specs/stories/7-alpha/tasks/11-alpha/audit.md && g commit -q -m reset && g push -q 2>/dev/null
expect 'run-story: an unknown verdict stops' 1 'unknown verdict' -- R 7

printf '\n%d passed, %d failed\n' "$pass" "$fail"
((fail == 0))
