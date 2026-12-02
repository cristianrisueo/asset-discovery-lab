#!/usr/bin/env bash
# The build–audit loop of one story, unattended: make story STORY=<n>
#
#   .claude/run-story.sh [--dry-run] <story>
#
# Each step is a fresh `claude -p` session: `/build <story> auto`, then
# `/audit <story> auto`. On CHANGES REQUESTED it repeats the pair (at most two
# fix rounds, three audits). It stops on APPROVED and prints the next command;
# /ship is always run by hand. It stops on HALTED, on any error and on any
# state or verdict it does not know, and prints why.
#
# What happened is decided from git and GitHub (.claude/story.sh state), never
# from the exit code of claude: a session that stops early still exits 0. After
# /build the task must have an open PR whose branch head moved; after /audit,
# audit.md must hold one more round.
#
# Permissions: nobody is there to approve, so the session gets Bash and file
# edits up front (--allowedTools Bash, --permission-mode acceptEdits). Safety
# comes from the layers that do not depend on a prompt, and all stay active:
#   - the deny rules of .claude/settings.json (force push, push to main,
#     make clean, volume removal…);
#   - guard.sh (G1–G7) and, during /audit, the audit guard (only audit.md);
#   - --permission-prompts none: whatever would still prompt (every "ask" rule,
#     such as gh pr merge or edits to .claude/) is denied, so the loop can never
#     merge or change the harness.
# `auto` in the prompt tells the skills there is nobody to approve a plan:
# /build does not wait for Cristian.
#
# Preflight: Docker must be running (make test and lint use builder
# containers), and gh must be logged in.
#
# Logs: one folder per run, .claude/logs/<story>-<time>-<id>/, with per step
# <n>-<build|audit>.jsonl (stream-json), .log (the session's final message) and
# .stderr. CLAUDE_BIN overrides the claude binary.
set -uo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
root=$(cd "$here/.." && pwd)
story_sh=$here/story.sh
logs=$here/logs
claude_bin=${CLAUDE_BIN:-claude}
max_audits=3
claude_flags=(--allowedTools Bash --permission-mode acceptEdits --permission-prompts none --output-format stream-json --verbose)

dry=0
story=""
for a in "$@"; do
  case $a in
    --dry-run) dry=1 ;;
    *) story=$a ;;
  esac
done
[[ $story =~ ^[0-9]+$ ]] || { echo "usage: .claude/run-story.sh [--dry-run] <story>" >&2; exit 2; }

say() { printf '[run-story #%s] %s\n' "$story" "$*"; }
stop() { say "STOP: $*"; exit 1; }

# Fills S_state, S_round, S_pr, S_head, S_branch, S_task, S_reason…
read_state() {
  local out k v
  out=$(CLAUDE_PROJECT_DIR=$root "$story_sh" state "$story" 2>&1) || stop "story.sh state $story failed: $out"
  S_state="" S_round=0 S_pr="" S_head="" S_branch="" S_task="" S_n="" S_reason="" S_stack="" S_gates=""
  while IFS='=' read -r k v; do
    case $k in
      state) S_state=$v ;; round) S_round=$v ;; pr) S_pr=$v ;; head) S_head=$v ;;
      branch) S_branch=$v ;; task) S_task=$v ;; n) S_n=$v ;; reason) S_reason=$v ;;
      stack) S_stack=$v ;; gates) S_gates=$v ;;
    esac
  done <<<"$out"
}

show_cmd() { printf '  %s -p "%s"' "$claude_bin" "$1"; printf ' %s' "${claude_flags[@]}"; printf '\n'; }

run_step() { # <step> <prompt>
  local step=$1 prompt=$2 base rc denials
  seq=$((seq + 1))
  base=$run_logs/$seq-$step
  say "→ $prompt   (log: ${base#"$root"/}.log)"
  (cd "$root" && "$claude_bin" -p "$prompt" "${claude_flags[@]}") >"$base.jsonl" 2>"$base.stderr"
  rc=$?
  jq -r 'select(.type == "result") | .result // empty' "$base.jsonl" >"$base.log" 2>/dev/null || true
  denials=$(jq -r 'select(.type == "result") | (.permission_denials // [])[] |
    "  denied: \(.tool_name) \(.tool_input | tostring | .[0:160])"' "$base.jsonl" 2>/dev/null || true)
  [[ -n $denials ]] && { say "permission denials in $step:"; printf '%s\n' "$denials"; }
  tail -n 3 "$base.log" 2>/dev/null | sed 's/^/  │ /'
  ((rc == 0)) || stop "claude exited $rc during $step (see ${base#"$root"/}.stderr)"
}

do_build() {
  local before=$S_head
  run_step build "/build $story auto"
  read_state
  [[ -n $S_pr ]] || stop "/build left $S_n #$S_task without an open PR (state $S_state: $S_reason). See the build log."
  [[ -n $S_head && $S_head != "$before" ]] || stop "/build pushed nothing new to $S_branch. See the build log."
}

audits=0
do_audit() {
  local before=$S_round
  ((audits < max_audits)) || stop "$max_audits audits already ran in this loop; the audit should have halted. Cristian decides."
  run_step audit "/audit $story auto"
  audits=$((audits + 1))
  read_state
  ((S_round == before + 1)) || stop "/audit did not add a round to audit.md (round $S_round, was $before). See the audit log."
  say "audit round $S_round: $S_state"
}

dry_run() {
  say "dry run: nothing is launched"
  say "task: ${S_n:-–} #${S_task:-–}, branch ${S_branch:-–}, Stack ${S_stack:-–}, Gates ${S_gates:-–}, PR ${S_pr:-none}, state $S_state, round $S_round"
  case $S_state in
    done) say "every task of the story is checked: nothing to run." ;;
    new | changes-requested)
      say "would run, in $root:"
      show_cmd "/build $story auto"
      show_cmd "/audit $story auto"
      say "then, by the verdict: CHANGES REQUESTED → the pair again (at most $max_audits audits); APPROVED → print 'Siguiente: /ship $story'; HALTED → stop."
      ;;
    audit-missing)
      say "would run, in $root:"
      show_cmd "/audit $story auto"
      ;;
    approved) say "nothing to run. Siguiente: /ship $story" ;;
    *) say "would stop: state $S_state ${S_reason:+($S_reason)}" ;;
  esac
  exit 0
}

read_state
((dry)) && dry_run

command -v "$claude_bin" >/dev/null 2>&1 || stop "$claude_bin is not on the PATH"
command -v jq >/dev/null 2>&1 || stop "jq is not installed"
command -v docker >/dev/null 2>&1 || stop "docker is not on the PATH"
docker info >/dev/null 2>&1 || stop "Docker is not running: start Docker Desktop and run make story STORY=$story again"
gh auth status >/dev/null 2>&1 || stop "gh is not logged in: run gh auth login"
mkdir -p "$logs"
run_logs=$(mktemp -d "$logs/$story-$(date +%Y%m%d-%H%M%S)-XXXX") || stop "cannot create a log folder in $logs"
seq=0
if command -v caffeinate >/dev/null 2>&1; then
  caffeinate -i -w $$ >/dev/null 2>&1 &
fi

while :; do
  case $S_state in
    done) say "every task of the story is checked: nothing to run."; exit 0 ;;
    approved) say "APPROVED: $S_n #$S_task, PR #$S_pr, round $S_round."; echo "Siguiente: /ship $story"; exit 0 ;;
    halted) stop "HALTED at round $S_round of $S_n #$S_task (PR #$S_pr): Cristian decides (see its audit.md)." ;;
    new | changes-requested) do_build; do_audit ;;
    audit-missing) do_audit ;;
    *) stop "state '${S_state:-?}' of $S_n #$S_task: ${S_reason:-no reason given}" ;;
  esac
done