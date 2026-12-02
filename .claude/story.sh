#!/usr/bin/env bash
# Read-only resolver of the harness: from a story number to its current task,
# that task's PR and its state. The skills and run-story.sh share it, so every
# skill takes the story number only.
#
#   story.sh task <story>   the first unchecked task of the story's plan.md
#   story.sh pr <story>     that task's open PR (exactly one), by its branch
#   story.sh state <story>  done | new | audit-missing | changes-requested |
#                           approved | halted | other, with the audit round
#   story.sh ci <story>     the ci.yml run of the open PR's current commit
#                           (headRefOid), never one of an earlier commit: it
#                           waits for a run in progress, and up to 5 min
#                           (HARNESS_CI_WAIT, polling every HARNESS_CI_POLL
#                           s) for a run that has not appeared yet
#   story.sh stack-stale    exit 1 when the stack exists, nothing of it runs
#                           and it stopped more than 24 h ago
#
# Output is key=value lines. Exit 0 ok; 1 error (the reason on stderr); 3 the
# story has no unchecked task (task, pr and ci); 4 the ci.yml run finished and
# is not green; 5 no ci.yml run for the current commit after the wait. It
# writes nothing but the remote-tracking refs of `git fetch` (pr, state, ci).
#
# plan.md is looked up in the working tree, then on origin/main, then on the one
# origin/feat/<story>-* branch (main while the first task's PR is still open).
set -uo pipefail

root=${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}

die() { printf 'story.sh: %s\n' "$*" >&2; exit 1; }
g() { git -C "$root" "$@"; }

usage() { die "usage: story.sh task|pr|state|ci <story> | stack-stale"; }

# Sets PLAN_PATH (relative to the root), PLAN_TEXT and PLAN_SRC.
find_plan() { # <story>
  local story=$1 files=() paths refs ref
  shopt -s nullglob
  files=("$root"/specs/stories/"$story"-*/plan.md)
  shopt -u nullglob
  if ((${#files[@]} == 1)); then
    PLAN_PATH=${files[0]#"$root"/}
    PLAN_TEXT=$(<"${files[0]}")
    PLAN_SRC=worktree
    return 0
  fi
  ((${#files[@]} > 1)) && die "story #$story has several plan.md: ${files[*]#"$root"/}"
  paths=$(g ls-tree -r --name-only origin/main -- specs/stories 2>/dev/null |
    grep -E "^specs/stories/$story-[^/]+/plan\.md$" || true)
  if [[ -n $paths ]]; then
    [[ $paths == *$'\n'* ]] && die "story #$story has several plan.md on origin/main"
    PLAN_PATH=$paths
    PLAN_TEXT=$(g show "origin/main:$paths")
    PLAN_SRC=origin/main
    return 0
  fi
  refs=$(g for-each-ref --format='%(refname:short)' "refs/remotes/origin/feat/$story-*")
  [[ -n $refs ]] || die "story #$story has no plan.md (working tree, origin/main or an origin/feat/$story-* branch): run /plan-story $story"
  [[ $refs == *$'\n'* ]] && die "story #$story has no plan.md on main and several branches: $(tr '\n' ' ' <<<"$refs")"
  ref=$refs
  paths=$(g ls-tree -r --name-only "$ref" -- specs/stories 2>/dev/null |
    grep -E "^specs/stories/$story-[^/]+/plan\.md$" || true)
  [[ -n $paths && $paths != *$'\n'* ]] || die "story #$story: $ref holds no single plan.md"
  PLAN_PATH=$paths
  PLAN_TEXT=$(g show "$ref:$paths")
  PLAN_SRC=$ref
}

# Sets the T_* variables for the first unchecked task. Returns 3 when every
# task is checked.
find_task() { # <story>
  local story=$1 line section re='^- \[ \] (T[0-9]+) #([0-9?]+) (.*)$'
  find_plan "$story"
  T_N="" T_TASK="" T_TITLE=""
  while IFS= read -r line; do
    if [[ $line =~ $re ]]; then
      T_N=${BASH_REMATCH[1]} T_TASK=${BASH_REMATCH[2]} T_TITLE=${BASH_REMATCH[3]}
      break
    fi
  done <<<"$PLAN_TEXT"
  if [[ -z $T_N ]]; then
    grep -qE '^- \[[xX]\] T[0-9]+ #' <<<"$PLAN_TEXT" || die "$PLAN_PATH has no checklist of tasks"
    return 3
  fi
  [[ $T_TASK == *'?'* ]] && die "$PLAN_PATH: $T_N has no issue number yet (#?): /plan-story $story did not finish"
  section=$(awk -v h="### $T_N · #$T_TASK " 'index($0, h) == 1 {on = 1; next} on && /^##/ {exit} on' <<<"$PLAN_TEXT")
  [[ -n $section ]] || die "$PLAN_PATH has no section '### $T_N · #$T_TASK · …'"
  T_BRANCH=$(grep -oE "feat/$story-$T_TASK-[a-z0-9-]+" <<<"$section" | head -n 1)
  T_FOLDER=$(grep -oE "tasks/$T_TASK-[a-z0-9-]+/" <<<"$section" | head -n 1)
  T_STACK=$(sed -nE 's/.*\*\*Stack:\*\* *(yes|no).*/\1/p' <<<"$section" | head -n 1)
  T_GATES=$(sed -nE 's/.*\*\*Gates:\*\* *([A-E](, *[A-E])*|none).*/\1/p' <<<"$section" | head -n 1 | tr -d ' ')
  [[ -n $T_BRANCH ]] || die "$PLAN_PATH, $T_N: no branch feat/$story-$T_TASK-<slug>"
  [[ -n $T_FOLDER ]] || die "$PLAN_PATH, $T_N: no folder tasks/$T_TASK-<slug>/"
  [[ -n $T_STACK ]] || die "$PLAN_PATH, $T_N: no '**Stack:** yes|no'"
  T_DIR=${PLAN_PATH%/plan.md}/${T_FOLDER%/}
}

print_task() {
  printf 'story=%s\nplan=%s\nplan_source=%s\nn=%s\ntask=%s\ntask_dir=%s\nbranch=%s\nstack=%s\ngates=%s\ntitle=%s\n' \
    "$1" "$PLAN_PATH" "$PLAN_SRC" "$T_N" "$T_TASK" "$T_DIR" "$T_BRANCH" "$T_STACK" "$T_GATES" "$T_TITLE"
}

# Prints "<number> <state>" per PR whose head is the task's branch.
prs_of() { # <branch> <open|all>
  command -v gh >/dev/null 2>&1 || die "gh is not installed"
  gh pr list --head "$1" --state "$2" --json number,state --jq '.[] | "\(.number) \(.state)"' ||
    die "gh pr list --head $1 failed"
}

cmd_task() { # <story>
  local rc=0
  find_task "$1" || rc=$?
  ((rc == 3)) && { printf 'story #%s: every task in %s is checked\n' "$1" "$PLAN_PATH" >&2; exit 3; }
  print_task "$1"
}

# Sets the T_* variables and PR to the current task's one open PR.
find_pr() { # <story>
  local rc=0 open n
  g fetch -q origin 2>/dev/null || true
  find_task "$1" || rc=$?
  ((rc == 3)) && { printf 'story #%s: every task in %s is checked, so no PR is in progress\n' "$1" "$PLAN_PATH" >&2; exit 3; }
  open=$(prs_of "$T_BRANCH" open) || exit 1
  n=$(grep -c . <<<"$open")
  ((n == 1)) || die "story #$1, $T_N #$T_TASK: $n open PRs with head $T_BRANCH (need exactly one)"
  PR=${open%% *}
}

cmd_pr() { # <story>
  find_pr "$1"
  print_task "$1"
  printf 'pr=%s\n' "$PR"
}

pr_head() { # <pr>
  gh pr view "$1" --json headRefOid --jq .headRefOid || die "gh pr view $1 failed"
}

# Prints "<id> <status> <conclusion|-> <url>" of the newest ci.yml run of <sha>,
# or nothing when there is none.
ci_run_of() { # <sha>
  gh run list --workflow ci.yml --commit "$1" --json databaseId,status,conclusion,url \
    --jq '.[0] // empty | "\(.databaseId) \(.status) \(if (.conclusion // "") == "" then "-" else .conclusion end) \(.url)"' ||
    die "gh run list --workflow ci.yml --commit $1 failed"
}

cmd_ci() { # <story>
  local story=$1 head now run id status concl url failed="" waited=0 watches=0
  local poll=${HARNESS_CI_POLL:-30} wait=${HARNESS_CI_WAIT:-300}
  find_pr "$story"
  head=$(pr_head "$PR") || exit 1
  [[ -n $head ]] || die "PR #$PR has no head commit"
  run=$(ci_run_of "$head") || exit 1
  while [[ -z $run ]] && ((waited < wait)); do
    sleep "$poll"
    waited=$((waited + poll))
    run=$(ci_run_of "$head") || exit 1
  done
  read -r id status concl url <<<"$run"
  while [[ -n $run && $status != completed ]]; do
    ((watches++ < 3)) || die "ci.yml run $id of ${head:0:7} is still $status after gh run watch"
    gh run watch "$id" >/dev/null 2>&1 || true
    run=$(ci_run_of "$head") || exit 1
    read -r id status concl url <<<"$run"
  done
  # A push during the wait makes this run another commit's: never report it.
  now=$(pr_head "$PR") || exit 1
  [[ $now == "$head" ]] || die "PR #$PR: head moved from ${head:0:7} to ${now:0:7} during the wait; run it again"
  print_task "$story"
  printf 'pr=%s\nhead=%s\n' "$PR" "$head"
  if [[ -z $run ]]; then
    printf 'ci=missing\n'
    printf 'No ci.yml run for %s after %s s: the pull_request event may have been lost. Cristian decides how to start it: an empty push to %s, or `gh workflow run ci.yml --ref %s`.\n' \
      "${head:0:7}" "$waited" "$T_BRANCH" "$T_BRANCH"
    exit 5
  fi
  if [[ $concl != success ]]; then
    failed=$(gh run view "$id" --json jobs \
      --jq '[.jobs[] | select(.conclusion != "success" and .conclusion != "skipped") | .name] | join(", ")' 2>/dev/null || true)
  fi
  printf 'run=%s\nstatus=%s\nconclusion=%s\nurl=%s\nfailed=%s\n' "$id" "$status" "$concl" "$url" "$failed"
  if [[ $concl == success ]]; then printf 'ci=success\n'; else printf 'ci=failure\n'; exit 4; fi
}

cmd_state() { # <story>
  local story=$1 rc=0 all open n audit line2 state reason="" round=0 pr="" head
  g fetch -q origin 2>/dev/null || true
  find_task "$story" || rc=$?
  if ((rc == 3)); then
    printf 'story=%s\nplan=%s\nstate=done\nreason=every task in plan.md is checked\n' "$story" "$PLAN_PATH"
    return 0
  fi
  all=$(prs_of "$T_BRANCH" all) || exit 1
  open=$(grep ' OPEN$' <<<"$all" || true)
  n=$(grep -c . <<<"$open")
  head=$(g rev-parse --verify -q "refs/remotes/origin/$T_BRANCH" || true)
  if ((n > 1)); then
    state=other reason="$n open PRs with head $T_BRANCH"
  elif ((n == 0)); then
    if [[ -n $all ]]; then
      state=other reason="no open PR for $T_BRANCH, but closed or merged ones: $(tr '\n' ' ' <<<"$all")"
    elif [[ -n $head ]] || g rev-parse --verify -q "refs/heads/$T_BRANCH" >/dev/null; then
      state=other reason="branch $T_BRANCH exists without a PR"
    else
      state=new
    fi
  else
    pr=${open%% *}
    if ! audit=$(g show "refs/remotes/origin/$T_BRANCH:$T_DIR/audit.md" 2>/dev/null); then
      state=audit-missing
    else
      round=$(grep -c '^### Round ' <<<"$audit")
      line2=$(sed -n 2p <<<"$audit")
      if [[ $(head -n 1 <<<"$audit") != '<!-- harness:audit -->' ]]; then
        state=other reason="line 1 of audit.md is not <!-- harness:audit -->"
      else
        case $line2 in
          '## Audit: APPROVED') state=approved ;;
          '## Audit: CHANGES REQUESTED') state=changes-requested ;;
          '## Audit: HALTED') state=halted ;;
          *) state=other reason="unknown verdict line: $line2" ;;
        esac
      fi
    fi
  fi
  print_task "$story"
  printf 'state=%s\nround=%s\npr=%s\nhead=%s\nreason=%s\n' "$state" "$round" "$pr" "$head" "$reason"
}

epoch_to_iso() { # <epoch>: BSD date, then GNU date
  date -u -r "$1" +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u -d "@$1" +%Y-%m-%dT%H:%M:%S
}

cmd_stack_stale() {
  local label="label=com.docker.compose.project.working_dir=$root" ids newest cutoff now
  command -v docker >/dev/null 2>&1 || { echo "stack=unknown (docker not installed)"; return 0; }
  ids=$(docker ps -aq --filter "$label" 2>/dev/null) || { echo "stack=unknown (docker not reachable)"; return 0; }
  [[ -n $ids ]] || { echo "stack=absent"; return 0; }
  [[ -z $(docker ps -q --filter "$label" 2>/dev/null) ]] || { echo "stack=running"; return 0; }
  # shellcheck disable=SC2086
  newest=$(docker inspect --format '{{.State.FinishedAt}}' $ids 2>/dev/null | sort | tail -n 1)
  now=${HARNESS_NOW:-$(date +%s)}
  cutoff=$(epoch_to_iso $((now - 86400)))
  if [[ -n $newest && ${newest:0:19} < $cutoff ]]; then
    printf 'stack=stale (stopped since %s, more than 24 h ago)\n' "${newest:0:19}Z"
    printf 'Do not reuse it: ask Cristian to run `! make clean` before `make up` (an old savepoint restores Doris transactions that have already expired).\n'
    return 1
  fi
  printf 'stack=stopped (since %s, less than 24 h ago)\n' "${newest:0:19}Z"
}

case ${1:-} in
  task | pr | state | ci)
    [[ ${2:-} =~ ^[0-9]+$ ]] || usage
    "cmd_$1" "$2"
    ;;
  stack-stale) cmd_stack_stale ;;
  *) usage ;;
esac
