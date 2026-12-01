#!/usr/bin/env bash
# PreToolUse guard for Bash|Edit|Write|NotebookEdit (.claude/settings.json).
# Permanent blocks that hold whatever the permission rules say. Exit 0 allows;
# exit 2 blocks, and stderr goes to Claude. It knows paths, branches, git and
# docker, never a language or a build tool (that lives in the Makefile).
#
#   G1 data        make clean; docker compose down -v/--volumes; docker volume
#                  rm/prune; docker system prune --volumes
#   G2 main        git commit on main; git push to main; force pushes; deleting
#                  remote branches; gh api calls that merge a PR or delete a ref
#                  (main only changes through gh pr merge, run by /ship)
#   G3 no task     writing, moving or deleting code outside a feat/* branch: the
#                  component directories, gen/, docker-compose.yml, go.mod,
#                  go.sum, buf.yaml, buf.gen.yaml, .github/workflows/
#   G4 acceptance  modifying or deleting an acceptance/ file that exists on main
#                  (new files are allowed)
#   G5 generated   writing gen/go/** or processor/src/generated/** (only
#                  make generate changes them)
#   G6 history     writing docs/development/**
#   G7 fail closed jq missing, an unreadable payload, a file tool call without a
#                  path, or any internal error of this script
#
# audit-guard.sh sources this file for its helpers; the checks below only run
# when this file is executed.
set -uo pipefail

# The component directories (spec §17.1). They must equal `make -s components`:
# guard_test.sh checks it.
COMPONENT_DIRS=(proto datacore adapter adlctl labkit acceptance processor explorer web infra)

GUARD_NAME=.claude/hooks/guard.sh
GUARD_FOOTER='This block is final: adapt, or stop and report. Do not look for another way to do the same thing.'
FAIL_RULE=G7

block() { # <rule> <message>
  printf 'BLOCKED by %s [%s]\n%s\n%s\n' "$GUARD_NAME" "$1" "$2" "$GUARD_FOOTER" >&2
  exit 2
}

# Fail closed: any exit other than 0 or 2 (an internal error, an unset
# variable) becomes a block, never an allow.
guard_init() {
  trap 'rc=$?; if [[ $rc != 0 && $rc != 2 ]]; then printf "BLOCKED by %s [%s]\nInternal error (exit %s): the call could not be checked, so it is blocked.\n%s\n" "$GUARD_NAME" "$FAIL_RULE" "$rc" "$GUARD_FOOTER" >&2; exit 2; fi' EXIT
}

# Reads the hook payload into PAYLOAD, TOOL, SESSION_ID, CWD, PROJECT_DIR and
# CURRENT_BRANCH. BRANCH follows `git switch` inside a compound command.
read_payload() {
  command -v jq >/dev/null 2>&1 ||
    block "$FAIL_RULE" "jq is not installed, so the tool call cannot be read. Every call is blocked until jq is on the PATH: ask Cristian to install it."
  PAYLOAD=$(cat)
  jq -e 'type == "object"' >/dev/null 2>&1 <<<"$PAYLOAD" ||
    block "$FAIL_RULE" "The hook payload is not a JSON object, so the call cannot be checked."
  TOOL=$(jq -r '.tool_name // ""' <<<"$PAYLOAD")
  SESSION_ID=$(jq -r '.session_id // ""' <<<"$PAYLOAD")
  CWD=$(jq -r '.cwd // ""' <<<"$PAYLOAD")
  PROJECT_DIR=${CLAUDE_PROJECT_DIR:-${CWD:-$(pwd)}}
  [[ -n $CWD ]] || CWD=$PROJECT_DIR
  CURRENT_BRANCH=$(git -C "$PROJECT_DIR" branch --show-current 2>/dev/null || true)
  BRANCH=$CURRENT_BRANCH
}

file_path_of() {
  jq -r '.tool_input.file_path // .tool_input.notebook_path // ""' <<<"$PAYLOAD"
}

unquote() { local w=${1//\"/}; printf '%s' "${w//\'/}"; }

# Resolves . and .. lexically, without touching the filesystem.
normalize() {
  local p=$1 lead="" part parts out=()
  [[ $p == /* ]] && lead=/
  IFS=/ read -r -a parts <<<"$p"
  for part in ${parts[@]+"${parts[@]}"}; do
    case $part in
      '' | .) ;;
      ..) ((${#out[@]} > 0)) && unset "out[$((${#out[@]} - 1))]" ;;
      *) out+=("$part") ;;
    esac
  done
  local IFS=/
  printf '%s%s' "$lead" "${out[*]-}"
}

# Path relative to the project root ("." for the root itself). Paths outside
# the project stay absolute. A glob in the first component may match anything
# at the top level, so it counts as the root.
rel_path() {
  local p root
  p=$(unquote "$1")
  [[ -n $p ]] || return 0
  [[ $p == /* ]] || p=$CWD/$p
  p=$(normalize "$p")
  root=$(normalize "$PROJECT_DIR")
  if [[ $p == "$root" ]]; then
    p=.
  elif [[ $p == "$root"/* ]]; then
    p=${p#"$root"/}
  else
    printf '%s' "$p"
    return 0
  fi
  [[ ${p%%/*} == *[\*\?\[]* ]] && p=.
  printf '%s' "$p"
}

# True if writing <path> touches <protected>: the path is it or is inside it,
# or (mode D, a recursive delete or move) the path contains it.
touches() { # <protected> <relative path> <W|D>
  local prot=$1 p=$2 mode=${3:-W}
  [[ $p == "$prot" || $p == "$prot"/* ]] && return 0
  [[ $mode == D ]] && [[ $p == . || $prot == "$p"/* ]]
}

# Heredoc bodies are data (PR bodies, comments), not commands, so they are
# dropped, unless a shell reads them (bash <<EOF). Here-strings stay.
strip_heredocs() {
  local line term="" tabs=0 keep=0 spec cmp
  while IFS= read -r line || [[ -n $line ]]; do
    if [[ -n $term ]]; then
      cmp=$line
      ((tabs)) && cmp=${cmp#"${cmp%%[!$'\t']*}"}
      if [[ $cmp == "$term" ]]; then
        term=""
      elif ((keep)); then
        printf '%s\n' "$line"
      fi
      continue
    fi
    printf '%s\n' "$line"
    spec=$(printf '%s\n' "$line" | sed -nE "s/(^|.*[^<])<<(-?)[[:space:]]*[\"']?([A-Za-z_][A-Za-z0-9_]*)[\"']?.*/\2 \3/p")
    if [[ -n $spec ]]; then
      tabs=0
      [[ ${spec%% *} == - ]] && tabs=1
      term=${spec#* }
      keep=0
      [[ ${line%%<<*} =~ (^|[^[:alnum:]_.-])(ba|z|da|k)?sh[[:space:]]*(-[a-z]+[[:space:]]*)*$ ]] && keep=1
    fi
  done <<<"$1"
}

# Splits one simple command into SEG_PROG and SEG_ARGS, skipping leading
# variable assignments and wrappers that run their argument (env, xargs, ...).
parse_segment() {
  local words=() i=0 w wrapped=0
  read -r -a words <<<"$1"
  SEG_PROG=""
  SEG_ARGS=()
  while ((i < ${#words[@]})); do
    w=${words[i]}
    case $w in
      [A-Za-z_]*=*) i=$((i + 1)) ;;
      sudo | command | builtin | exec | nohup | time | nice | noglob | env | xargs | then | do | else | if | while | until | '!' | '{' | '(')
        wrapped=1
        i=$((i + 1))
        ;;
      timeout) i=$((i + 2)) ;;
      -*) if ((wrapped)); then i=$((i + 1)); else break; fi ;;
      *) break ;;
    esac
  done
  ((i < ${#words[@]})) || return 0
  SEG_PROG=$(unquote "${words[i]}")
  SEG_PROG=${SEG_PROG##*/}
  ((i + 1 < ${#words[@]})) && SEG_ARGS=("${words[@]:i+1}")
  return 0
}

# Runs <callback> once per simple command of <command>. Pass 1 splits on ; & |
# and newlines; pass 2 also on ( ) and backticks, to reach commands inside
# subshells and substitutions. BRANCH restarts at the real branch each pass.
scan_bash() { # <callback> <command>
  local cb=$1 seg pass
  STRIPPED_CMD=$(strip_heredocs "$2")
  for pass in ';&|' ';&|()`'; do
    BRANCH=$CURRENT_BRANCH
    while IFS= read -r seg; do
      parse_segment "$seg"
      [[ -n $SEG_PROG ]] && "$cb"
    done < <(printf '%s\n' "$STRIPPED_CMD" | tr "$pass" '\n\n\n\n\n\n')
  done
  BRANCH=$CURRENT_BRANCH
}

# Targets of output redirections (> file, >> file; not >&2 or 2>&1).
redirect_targets() {
  local t
  while IFS= read -r t; do
    t=${t#>}
    t=${t#>}
    t=${t#"${t%%[![:space:]]*}"}
    [[ -n $t ]] && printf '%s\n' "$t"
  done < <(printf '%s\n' "$1" | grep -oE '>>?[[:space:]]*[^[:space:]&|;<>()]+' || true)
}

operands() { # arguments that are not options
  local w
  for w in "$@"; do
    w=$(unquote "$w")
    [[ -n $w && $w != -* ]] && printf '%s\n' "$w"
  done
}

# Sets GIT_SUB (the subcommand) and GIT_REST (its arguments), skipping git's
# global options.
git_split() {
  GIT_SUB=""
  GIT_REST=()
  local args=("$@") i=0
  while ((i < ${#args[@]})); do
    case ${args[i]} in
      -C | -c | --git-dir | --work-tree | --namespace) i=$((i + 2)) ;;
      -*) i=$((i + 1)) ;;
      *)
        GIT_SUB=$(unquote "${args[i]}")
        i=$((i + 1))
        break
        ;;
    esac
  done
  ((i < ${#args[@]})) && GIT_REST=("${args[@]:i}")
  return 0
}

# Prints "<W|D> <path>" for each path the current segment writes (W) or
# deletes or moves away (D).
segment_writes() {
  local w last=""
  case $SEG_PROG in
    rm | rmdir | unlink | shred) operands ${SEG_ARGS[@]+"${SEG_ARGS[@]}"} | sed 's/^/D /' ;;
    mv) operands ${SEG_ARGS[@]+"${SEG_ARGS[@]}"} | sed 's/^/D /' ;;
    truncate | touch | tee | mkdir) operands ${SEG_ARGS[@]+"${SEG_ARGS[@]}"} | sed 's/^/W /' ;;
    cp | install | ln)
      while IFS= read -r w; do last=$w; done < <(operands ${SEG_ARGS[@]+"${SEG_ARGS[@]}"})
      [[ -n $last ]] && printf 'W %s\n' "$last"
      ;;
    sed | gsed | perl)
      for w in ${SEG_ARGS[@]+"${SEG_ARGS[@]}"}; do
        if [[ $w =~ ^-[A-Za-z]*i || $w == --in-place* ]]; then
          operands ${SEG_ARGS[@]+"${SEG_ARGS[@]}"} | sed 's/^/W /'
          break
        fi
      done
      ;;
    git)
      git_split ${SEG_ARGS[@]+"${SEG_ARGS[@]}"}
      case $GIT_SUB in
        mv | rm) operands ${GIT_REST[@]+"${GIT_REST[@]}"} | sed 's/^/D /' ;;
      esac
      ;;
  esac
  return 0
}

in_main() { # <relative path>
  git -C "$PROJECT_DIR" cat-file -e "main:$1" 2>/dev/null ||
    git -C "$PROJECT_DIR" cat-file -e "origin/main:$1" 2>/dev/null
}

# G3 to G6 for one path about to be written (W) or deleted or moved (D).
check_path() { # <path> <W|D>
  local p mode=${2:-W} prot
  p=$(rel_path "$1")
  [[ -n $p && $p != /* ]] || return 0

  if touches docs/development "$p" "$mode"; then
    block G6 "Writing, moving or deleting '$p'. docs/development/ is the frozen history of the original build and never changes.
Allowed: the living spec is specs/system-spec.md, and new decisions go in the story's plan.md and the task's build.md."
  fi
  for prot in gen/go processor/src/generated; do
    if touches "$prot" "$p" "$mode"; then
      block G5 "Writing, moving or deleting '$p', which is generated code (under $prot/).
Allowed: change the contracts in proto/ and run 'make generate' on the task's feat/* branch."
    fi
  done
  if touches acceptance "$p" "$mode"; then
    if [[ $p != acceptance/* || $p == *[\*\?\[]* ]] || in_main "$p"; then
      block G4 "Modifying or deleting '$p', which exists on main. The acceptance cases on main are never weakened, skipped or deleted.
Allowed: add the new cases in a new file under acceptance/. If an existing case looks wrong, stop and report it."
    fi
  fi
  if [[ $BRANCH != feat/* ]]; then
    for prot in "${COMPONENT_DIRS[@]}" gen docker-compose.yml go.mod go.sum buf.yaml buf.gen.yaml .github/workflows; do
      if touches "$prot" "$p" "$mode"; then
        block G3 "Writing, moving or deleting '$p' on branch '${BRANCH:-detached HEAD}'. Code only changes on a task branch.
Allowed: /build <task> creates feat/<story>-<task>-<slug> from main. specs/, .claude/, CLAUDE.md and the Makefile are not affected by this rule."
      fi
    done
  fi
  return 0
}

check_data() { # G1
  local w s=""
  case $SEG_PROG in
    make | gmake)
      for w in ${SEG_ARGS[@]+"${SEG_ARGS[@]}"}; do
        if [[ $(unquote "$w") == clean ]]; then
          block G1 "'make clean' removes every container and volume of the stack. Only Cristian runs it.
Allowed: 'make down' keeps the volumes. If a gate needs a clean stack, ask Cristian to run '! make clean'."
        fi
      done
      ;;
    docker | docker-compose)
      for w in "$SEG_PROG" ${SEG_ARGS[@]+"${SEG_ARGS[@]}"}; do s+=" $(unquote "$w")"; done
      s+=" "
      if [[ $s =~ \ volume\ (.*\ )?(rm|prune)\  ]]; then
        block G1 "'${s# }' deletes Docker volumes, which hold the stack's data.
Allowed: 'make down' keeps the volumes. Deleting data is Cristian's call."
      fi
      if [[ $s == *" down "* && $s =~ \ (-v|--volumes(=[^ ]*)?|-[A-Za-z]*v[A-Za-z]*)\  ]]; then
        block G1 "'${s# }' deletes the stack's volumes (-v/--volumes).
Allowed: 'make down'. If a gate needs a clean stack, ask Cristian to run '! make clean'."
      fi
      if [[ $s == *" system prune "* && $s == *" --volumes "* ]]; then
        block G1 "'${s# }' deletes Docker volumes.
Allowed: 'make down'. Deleting data is Cristian's call."
      fi
      ;;
  esac
  return 0
}

check_git() { # G2, and the branch a compound command moves to
  local w refspecs=() n j
  git_split ${SEG_ARGS[@]+"${SEG_ARGS[@]}"}
  case $GIT_SUB in
    switch | checkout)
      for w in ${GIT_REST[@]+"${GIT_REST[@]}"}; do
        w=$(unquote "$w")
        [[ $w == -- ]] && break
        [[ $w == -* ]] && continue
        BRANCH=$w
        break
      done
      ;;
    commit)
      if [[ $BRANCH == main ]]; then
        block G2 "'git commit' on main. main only changes through the squash merge of a task's PR (/ship).
Allowed: commit on the task branch feat/<story>-<task>-<slug>."
      fi
      ;;
    push)
      for w in ${GIT_REST[@]+"${GIT_REST[@]}"}; do
        w=$(unquote "$w")
        case $w in
          --force | --force=* | --force-with-lease* | --force-if-includes | --mirror | --all | --branches | --delete | --prune)
            block G2 "'git push $w' rewrites, deletes or mass-pushes remote branches.
Allowed: git push -u origin feat/<story>-<task>-<slug>."
            ;;
          --*) ;;
          -*)
            if [[ $w =~ ^-[A-Za-z]*[fd] ]]; then
              block G2 "'git push $w' force-pushes or deletes a remote branch.
Allowed: git push -u origin feat/<story>-<task>-<slug>."
            fi
            ;;
          *) refspecs+=("$w") ;;
        esac
      done
      n=${#refspecs[@]}
      for ((j = 1; j < n; j++)); do
        w=${refspecs[j]}
        [[ $w == +* ]] && block G2 "'$w' is a force refspec.
Allowed: git push -u origin feat/<story>-<task>-<slug>."
        [[ $w == :* ]] && block G2 "'$w' deletes a remote branch. /ship deletes the task branch through gh pr merge --delete-branch.
Allowed: git push -u origin feat/<story>-<task>-<slug>."
        if [[ $w =~ ^(.*:)?(refs/heads/)?main$ ]] || [[ $BRANCH == main && ($w == HEAD || $w == @) ]]; then
          block G2 "'git push ... $w' targets main. main only changes through the squash merge of a task's PR (/ship).
Allowed: git push -u origin feat/<story>-<task>-<slug>."
        fi
      done
      if ((n <= 1)) && [[ $BRANCH == main ]]; then
        block G2 "'git push' from main pushes main. main only changes through the squash merge of a task's PR (/ship).
Allowed: switch to the task branch and git push -u origin feat/<story>-<task>-<slug>."
      fi
      ;;
  esac
  return 0
}

check_gh() { # G2: gh api calls that merge a PR or delete a ref
  local args=() words=() w i method=""
  for w in ${SEG_ARGS[@]+"${SEG_ARGS[@]}"}; do
    w=$(unquote "$w")
    args+=("$w")
    [[ $w == -* ]] || words+=("$w")
  done
  [[ ${words[0]-} == api ]] || return 0
  for ((i = 0; i < ${#args[@]}; i++)); do
    case ${args[i]} in
      -X | --method) method=${args[i + 1]-} ;;
      -X*) method=${args[i]#-X} ;;
      --method=*) method=${args[i]#--method=} ;;
    esac
  done
  method=$(printf '%s' "$method" | tr '[:lower:]' '[:upper:]')
  for w in ${words[@]+"${words[@]}"}; do
    if [[ $w =~ (^|/)pulls/[0-9]+/merge$ ]]; then
      block G2 "'gh api $w' merges a PR outside the permission prompt of gh pr merge.
Allowed: /ship merges with gh pr merge <pr> --squash --delete-branch, after asking Cristian."
    fi
    if [[ $method == DELETE && $w =~ (^|/)git/refs/ ]]; then
      block G2 "'gh api -X DELETE $w' deletes a remote ref.
Allowed: /ship deletes the task branch through gh pr merge --delete-branch."
    fi
  done
  return 0
}

guard_segment() {
  local line
  check_data
  case $SEG_PROG in
    git) check_git ;;
    gh) check_gh ;;
  esac
  while IFS= read -r line; do
    check_path "${line:2}" "${line:0:1}"
  done < <(segment_writes)
  return 0
}

guard_main() {
  local cmd path t
  guard_init
  read_payload
  case $TOOL in
    Bash)
      cmd=$(jq -r '.tool_input.command // ""' <<<"$PAYLOAD")
      scan_bash guard_segment "$cmd"
      while IFS= read -r t; do check_path "$t" W; done < <(redirect_targets "$STRIPPED_CMD")
      ;;
    Edit | Write | NotebookEdit | MultiEdit)
      path=$(file_path_of)
      [[ -n $path ]] || block G7 "The $TOOL call has neither file_path nor notebook_path, so what it writes cannot be checked.
Allowed: call $TOOL with an explicit path."
      check_path "$path" W
      ;;
  esac
  exit 0
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  guard_main
fi
