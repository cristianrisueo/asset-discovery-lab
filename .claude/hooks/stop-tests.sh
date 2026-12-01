#!/usr/bin/env bash
# Stop hook. On a feat/* branch Claude cannot finish while `make fmt` or
# `make test` fails for the components the branch touches. Exit 0 lets Claude
# stop; exit 2 sends the failure back to Claude. The full `make test lint` is
# not run here: /build and /audit run it.
#
# It lets Claude stop without running anything when:
#   - the branch is not feat/*;
#   - stop_hook_active is true (Claude is already continuing because of this hook);
#   - the session is an /audit session (audit-guard.sh records its session id):
#     `make fmt` would write code, and the audit never changes code;
#   - the stack is up: builder containers must not run next to it (memory budget);
#   - no component is touched.
# The components touched are the top-level directories changed against main
# (commits, uncommitted changes and untracked files) that `make -s components`
# lists. This script knows no language: the Makefile does.
set -uo pipefail

project_dir=${CLAUDE_PROJECT_DIR:-$(pwd)}
payload=$(cat)

branch=$(git -C "$project_dir" branch --show-current 2>/dev/null || true)
[[ $branch == feat/* ]] || exit 0

field() { # <name>: a top-level scalar of the payload
  if command -v jq >/dev/null 2>&1; then
    jq -r --arg k "$1" '.[$k] // "" | tostring' <<<"$payload" 2>/dev/null
  else
    sed -nE "s/.*\"$1\"[[:space:]]*:[[:space:]]*\"?([^\",}]*)\"?.*/\1/p" <<<"$payload" | head -n 1
  fi
}

[[ $(field stop_hook_active) == true ]] && exit 0

session=$(field session_id)
git_dir=$(git -C "$project_dir" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)
marker=$git_dir/harness-audit-session
if [[ -n $session && -n $git_dir && -f $marker && $(<"$marker") == "$session" ]]; then
  exit 0
fi

if command -v docker >/dev/null 2>&1 &&
  [[ -n $(docker ps -q --filter "label=com.docker.compose.project.working_dir=$project_dir" 2>/dev/null) ]]; then
  exit 0
fi

command -v make >/dev/null 2>&1 || exit 0
known=$(make -s -C "$project_dir" components 2>/dev/null) || exit 0

base=$(git -C "$project_dir" merge-base HEAD main 2>/dev/null ||
  git -C "$project_dir" merge-base HEAD origin/main 2>/dev/null || true)
changed=$(
  {
    [[ -n $base ]] && git -C "$project_dir" diff --name-only "$base" HEAD
    git -C "$project_dir" diff --name-only HEAD
    git -C "$project_dir" ls-files --others --exclude-standard
  } 2>/dev/null | cut -d/ -f1 | sort -u
)

components=()
for c in $known; do
  grep -qxF "$c" <<<"$changed" && components+=("$c")
done
((${#components[@]} > 0)) || exit 0

list="${components[*]}"
out=$({ make -C "$project_dir" fmt COMPONENTS="$list" && make -C "$project_dir" test COMPONENTS="$list"; } 2>&1) && exit 0

{
  tail -n 30 <<<"$out"
  printf '\nmake fmt/test COMPONENTS="%s" is failing. Fix it before finishing, or stop and explain why.\n' "$list"
} >&2
exit 2
