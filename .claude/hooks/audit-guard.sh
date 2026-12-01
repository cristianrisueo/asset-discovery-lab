#!/usr/bin/env bash
# PreToolUse guard of /audit, registered in the `hooks` field of
# .claude/skills/audit/SKILL.md. Claude Code loads it when /audit is invoked and
# drops it at /clear, so it restricts the audit session only. It runs alongside
# guard.sh, never instead of it. Exit 0 allows; exit 2 blocks.
#
#   A0 probe   ': audit-guard-probe' is always blocked: /audit runs it to prove
#              that this guard is loaded before it touches anything
#   A1 files   Edit/Write/NotebookEdit only on specs/stories/*/tasks/*/audit.md
#   A2 writes  Bash writes inside the project only to that audit.md; writes
#              outside the project (a temporary file) are allowed
#   A3 make    no make fmt or make generate: they rewrite code
#   A4 git     read-only subcommands, fetch, pull --ff-only and switching
#              branches; add only of audit.md; commit only when the working
#              tree holds no change but audit.md, never --amend; push only of
#              the current feat/* branch. Everything else is blocked.
#   A5 gh      pr view/diff/checks/list/checkout/comment/status, issue
#              view/list/status, run list/view/watch, repo view, and api GET
#              requests. Everything else is blocked.
#
# It cannot know whether a given tool rewrites code (that needs language
# knowledge), but A4 keeps any such change out of every commit and push.
# It also records the session id in <git dir>/harness-audit-session, which
# tells stop-tests.sh not to run `make fmt` during an audit.
set -uo pipefail

here=${BASH_SOURCE[0]%/*}
[[ $here == "${BASH_SOURCE[0]}" ]] && here=.
# shellcheck source=guard.sh
if ! source "$here/guard.sh"; then
  printf 'BLOCKED by .claude/hooks/audit-guard.sh: cannot load guard.sh, so the call cannot be checked.\n' >&2
  exit 2
fi

GUARD_NAME=.claude/hooks/audit-guard.sh
GUARD_FOOTER='This block is final: adapt, or stop and report. If /audit has finished, run /clear: this guard lives until then.'
FAIL_RULE=A-fail-closed
AUDIT_RE='^specs/stories/[^/]+/tasks/[^/]+/audit\.md$'

record_session() {
  local dir
  [[ -n $SESSION_ID ]] || return 0
  dir=$(git -C "$PROJECT_DIR" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || return 0
  printf '%s\n' "$SESSION_ID" >"$dir/harness-audit-session" 2>/dev/null || true
}

is_audit_md() { [[ $(rel_path "$1") =~ $AUDIT_RE ]]; }

audit_write() { # <path> written by a Bash command
  local p
  p=$(rel_path "$1")
  [[ -z $p || $p == /* || $p =~ $AUDIT_RE ]] && return 0
  block A2 "Writing, moving or deleting '$p' during /audit. The audit is read-only: its only write is its audit.md.
Allowed: write specs/stories/<story>/tasks/<task>/audit.md, or a temporary file outside the project."
}

audit_make() { # A3
  local args=() w i
  for w in ${SEG_ARGS[@]+"${SEG_ARGS[@]}"}; do args+=("$(unquote "$w")"); done
  for ((i = 0; i < ${#args[@]}; i++)); do
    case ${args[i]} in
      -C | -f | -I | -o | -W | --directory | --file | --include-dir) i=$((i + 1)) ;;
      fmt | generate)
        block A3 "'make ${args[i]}' rewrites code, and /audit never changes code.
Allowed: make lint, make test, make acceptance, make reconcile (and make build/up/down to run them). A formatting problem is a lint failure: report it."
        ;;
    esac
  done
  return 0
}

audit_git() { # A4
  local rest=() w words=() listing=0 line path bad=() out
  git_split ${SEG_ARGS[@]+"${SEG_ARGS[@]}"}
  for w in ${GIT_REST[@]+"${GIT_REST[@]}"}; do rest+=("$(unquote "$w")"); done
  case $GIT_SUB in
    '' | status | diff | log | show | rev-parse | ls-files | ls-tree | cat-file | merge-base | rev-list | blame | grep | ls-remote | describe | shortlog | show-ref | for-each-ref | name-rev | help | version | fetch)
      return 0
      ;;
    remote)
      [[ ${#rest[@]} == 0 || ${rest[0]} == -v || ${rest[0]} == get-url || ${rest[0]} == show ]] && return 0
      ;;
    pull)
      [[ " ${rest[*]-} " == *" --ff-only "* ]] && return 0
      block A4 "'git pull' without --ff-only can create a merge commit during /audit.
Allowed: git pull --ff-only, or gh pr checkout <pr>."
      ;;
    branch)
      for w in ${rest[@]+"${rest[@]}"}; do
        case $w in
          -d | -D | --delete | -m | -M | --move | -c | -C | --copy | -f | --force | -u | --set-upstream-to* | --unset-upstream | --edit-description | -t | --track*)
            block A4 "'git branch $w' changes branches during /audit.
Allowed: git branch --show-current, git branch -a, git branch --list."
            ;;
          --list | -l | --contains | --no-contains | --merged | --no-merged | --points-at | -a | --all | -r | --remotes) listing=1 ;;
          -*) ;;
          *) words+=("$w") ;;
        esac
      done
      ((${#words[@]} > 0 && !listing)) || return 0
      ;;
    switch)
      for w in ${rest[@]+"${rest[@]}"}; do
        case $w in
          -c | -C | --create | --force-create | --orphan | --discard-changes | -f | --force | -m | --merge)
            block A4 "'git switch $w' creates a branch or discards changes during /audit.
Allowed: gh pr checkout <pr>, or git switch <existing branch>."
            ;;
          -*) ;;
          *)
            BRANCH=$w
            break
            ;;
        esac
      done
      return 0
      ;;
    checkout)
      for w in ${rest[@]+"${rest[@]}"}; do
        case $w in
          -- | -b | -B | --orphan | -f | --force | -p | --patch | -m | --merge | --ours | --theirs)
            block A4 "'git checkout $w' creates a branch or rewrites files during /audit.
Allowed: gh pr checkout <pr>, or git checkout <existing branch>."
            ;;
          -*) ;;
          *) words+=("$w") ;;
        esac
      done
      if ((${#words[@]} == 1)) && { git -C "$PROJECT_DIR" rev-parse --verify -q "${words[0]}^{commit}" >/dev/null 2>&1 ||
        git -C "$PROJECT_DIR" rev-parse --verify -q "refs/remotes/origin/${words[0]}" >/dev/null 2>&1; }; then
        BRANCH=${words[0]}
        return 0
      fi
      block A4 "'git checkout ${words[*]-}' is not a switch to one existing branch, so it may rewrite files during /audit.
Allowed: gh pr checkout <pr>, or git checkout <existing branch>."
      ;;
    add)
      for w in ${rest[@]+"${rest[@]}"}; do
        case $w in
          -- | -v | --verbose) ;;
          *)
            if [[ $w == -* ]] || ! is_audit_md "$w"; then
              block A4 "'git add $w' during /audit. The audit commits its audit.md and nothing else.
Allowed: git add specs/stories/<story>/tasks/<task>/audit.md."
            fi
            words+=("$w")
            ;;
        esac
      done
      ((${#words[@]} > 0)) && return 0
      ;;
    commit)
      for w in ${rest[@]+"${rest[@]}"}; do
        [[ $w == --amend ]] && block A4 "'git commit --amend' rewrites the task's history during /audit.
Allowed: a new commit that holds only audit.md."
      done
      out=$(git -C "$PROJECT_DIR" status --porcelain --untracked-files=all 2>&1) ||
        block A4 "'git status' failed, so the commit cannot be checked: $out"
      while IFS= read -r line; do
        [[ -n $line ]] || continue
        path=$(unquote "${line:3}")
        path=${path##* -> }
        [[ $path =~ $AUDIT_RE ]] || bad+=("$path")
      done <<<"$out"
      ((${#bad[@]} == 0)) && return 0
      block A4 "'git commit' while the working tree holds changes other than audit.md: ${bad[*]}. The audit commit holds audit.md and nothing else.
Allowed: report these changes (something wrote code during the audit) and stop; do not commit them, revert them or work around this."
      ;;
    push)
      [[ $BRANCH == feat/* ]] || block A4 "'git push' from '${BRANCH:-detached HEAD}'. The audit only pushes its commit to the PR's feat/* branch.
Allowed: gh pr checkout <pr>, then git push."
      for w in ${rest[@]+"${rest[@]}"}; do
        case $w in
          -u | --set-upstream | -q | --quiet | -v | --verbose | --porcelain) ;;
          -*) block A4 "'git push $w' is not allowed during /audit.
Allowed: git push, or git push origin $BRANCH." ;;
          *) words+=("$w") ;;
        esac
      done
      ((${#words[@]} <= 1)) && return 0
      if ((${#words[@]} == 2)); then
        case ${words[1]} in
          HEAD | "$BRANCH" | "$BRANCH:$BRANCH" | "HEAD:$BRANCH" | "refs/heads/$BRANCH") return 0 ;;
        esac
      fi
      block A4 "'git push ${words[*]}' pushes something other than the current branch '$BRANCH'.
Allowed: git push, or git push origin $BRANCH."
      ;;
  esac
  block A4 "'git $GIT_SUB ${rest[*]-}' is not allowed during /audit: the audit only reads, and commits and pushes its audit.md.
Allowed: read-only git commands, git fetch, gh pr checkout <pr>, git add/commit of audit.md, git push of the PR branch."
}

audit_gh() { # A5
  local args=() words=() w i method=""
  for w in ${SEG_ARGS[@]+"${SEG_ARGS[@]}"}; do args+=("$(unquote "$w")"); done
  for ((i = 0; i < ${#args[@]}; i++)); do
    case ${args[i]} in
      -R | --repo) i=$((i + 1)) ;;
      -*) ;;
      *) words+=("${args[i]}") ;;
    esac
  done
  case "${words[0]-} ${words[1]-}" in
    ' ' | 'pr view' | 'pr diff' | 'pr checks' | 'pr list' | 'pr checkout' | 'pr comment' | 'pr status' | 'issue view' | 'issue list' | 'issue status' | 'run list' | 'run view' | 'run watch' | 'repo view' | 'auth status')
      return 0
      ;;
  esac
  if [[ ${words[0]-} == api ]]; then
    for ((i = 0; i < ${#args[@]}; i++)); do
      case ${args[i]} in
        -X | --method) method=${args[i + 1]-} ;;
        -X*) method=${args[i]#-X} ;;
        --method=*) method=${args[i]#--method=} ;;
        -f | -F | --field | --raw-field | --input | -f?* | -F?* | --field=* | --raw-field=* | --input=*) method=POST ;;
      esac
    done
    method=$(printf '%s' "$method" | tr '[:lower:]' '[:upper:]')
    [[ -z $method || $method == GET ]] && return 0
    block A5 "'gh api' with method $method writes to GitHub during /audit.
Allowed: gh api GET requests, gh pr view/diff/checks, and gh pr comment for the audit summary."
  fi
  block A5 "'gh ${words[*]-}' is not allowed during /audit.
Allowed: gh pr view/diff/checks/list/checkout/comment, gh issue view/list, gh run list/view/watch, gh api GET requests."
}

audit_segment() {
  local line
  case $SEG_PROG in
    make | gmake) audit_make ;;
    git) audit_git ;;
    gh) audit_gh ;;
  esac
  while IFS= read -r line; do
    audit_write "${line:2}"
  done < <(segment_writes)
  return 0
}

audit_main() {
  local cmd path t
  guard_init
  read_payload
  record_session
  case $TOOL in
    Bash)
      cmd=$(jq -r '.tool_input.command // ""' <<<"$PAYLOAD")
      if [[ $cmd =~ (^|[\;\&\|[:space:]]):[[:space:]]+audit-guard-probe([[:space:]]|$) ]]; then
        printf 'BLOCKED by %s [A0]\naudit-guard is active: this is the probe /audit runs to prove its write guard is loaded. Go on with the audit.\n' "$GUARD_NAME" >&2
        exit 2
      fi
      scan_bash audit_segment "$cmd"
      while IFS= read -r t; do audit_write "$t"; done < <(redirect_targets "$STRIPPED_CMD")
      ;;
    Edit | Write | NotebookEdit | MultiEdit)
      path=$(file_path_of)
      [[ -n $path ]] || block A1 "The $TOOL call has no path, so what it writes cannot be checked."
      is_audit_md "$path" || block A1 "$TOOL on '$(rel_path "$path")' during /audit. The audit is read-only: its only write is its audit.md.
Allowed: write specs/stories/<story>/tasks/<task>/audit.md."
      ;;
  esac
  exit 0
}

audit_main
