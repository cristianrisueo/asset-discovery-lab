---
name: audit
description: Audit the PR of a story's current task from scratch - rerun the gates, build the evidence matrix, check the Definition of done and write the verdict (APPROVED, CHANGES REQUESTED or HALTED) to the task's audit.md, its only write.
argument-hint: <story-issue-number> [auto]
model: opus
effort: high
disable-model-invocation: true
hooks:
  PreToolUse:
    - matcher: "Bash|Edit|Write|NotebookEdit"
      hooks:
        - type: command
          command: '"${CLAUDE_PROJECT_DIR}"/.claude/hooks/audit-guard.sh'
---

# /audit $0

Story `#$0`. `CLAUDE.md` applies and is not repeated here. Read-only with respect to code: the only write is the task's `audit.md`. `.claude/hooks/audit-guard.sh` enforces it; it loads with this skill and is dropped at `/clear`.

**Unattended run** (`$1` is `auto`, passed only by `.claude/run-story.sh`): never call ExitPlanMode or AskUserQuestion; go straight from step 1 to step 2. If something needs Cristian (a `make clean`), write nothing and end with the reason as the last line.

## Verdict markers

The first two lines of `audit.md` are always the latest verdict: `<!-- harness:audit -->`, then exactly one of these lines. `/build`, `/ship`, `.claude/story.sh` and `.claude/run-story.sh` read them verbatim, so never reword them.

| Line 2 | Means |
|---|---|
| `## Audit: APPROVED` | No blocking finding: next is `/ship` |
| `## Audit: CHANGES REQUESTED` | Blocking findings: next is a fix round |
| `## Audit: HALTED` | Round 3 still not approvable, or the spec and the plan contradict each other: Cristian decides |

## 1. Locate (plan mode)

- `.claude/story.sh pr $0` gives the current task's `task`, `task_dir` (`<T>`), `branch` (`<B>`), `stack`, `gates` and its one open `pr` (`<pr>`). If it fails (no task left, or not exactly one open PR), stop and report its message.
- **Tracker (GitHub):** `gh pr view <pr> --json number,state,title,body,headRefName,baseRefName,url`. Base `main`, head `<B>`, body with `Closes #<task>`. Otherwise stop.
- `git fetch origin <B>`. Round `R` = the number of `### Round` headings in `<T>/audit.md` on `origin/<B>` (0 if it does not exist), plus 1.
- Read the task's section of `plan.md`, `<T>/build.md` and `git diff main...origin/<B>`.
- Present with ExitPlanMode: PR, task, round, and the gates you will run (by `Stack`). End with `After approval: continue /audit $0 from step 2 of .claude/skills/audit/SKILL.md`.

## 2. Guard check

Run `: audit-guard-probe`. It must come back BLOCKED with `[A0]`. If it runs, the guard is not loaded (for example, the plan was approved with "clear context"): stop, write nothing, and end with `Next: /clear, then /audit $0`.

## 3. Checkout

`gh pr checkout <pr>`. `git status --porcelain` must be empty. Record the audited commit: `git rev-parse HEAD`.

## 4. Gates, from scratch

Never trust `build.md`: rerun the gates yourself, by the "Gates per task" table of `CLAUDE.md`.

- If the stack is up (`make ps`), `make down` first. Then `make lint` and `make test`, in full.
- `Stack: yes` only: `.claude/story.sh stack-stale`; if it exits 1, ask Cristian to run `! make clean` and wait. Then `make build`, `make up`, `make acceptance` (the full suite, once) and `make reconcile`.
- If the diff touches `.github/workflows/`: the `e2e.yml` run on `<B>` for the audited commit (`gh run list --workflow e2e.yml --branch <B> --json headSha,conclusion,url`) must be green.
- Record each gate: command, exit code, last 30 lines.

## 5. Evidence matrix

One row per criterion of the task in `plan.md`, in exactly one state:

- **Proven:** a test in the diff asserts it, you reproduced its green run in step 4, and `build.md` shows its red run failing on assertions.
- **Claimed only:** `build.md` or the PR says it is done, but no output you reproduced proves it.
- **Missing:** neither the test nor the code is there.

Then the **Definition of done** of `CLAUDE.md`, item by item, with its evidence (`git diff main...HEAD -- docker-compose.yml acceptance/`, `gh pr checks <pr>`, the `CHANGELOG.md` diff).

## 6. Findings

Only three things block. Each blocking finding names what fails, its evidence and the criterion or rule it breaks:

1. A criterion of the task that is not met or not **Proven**.
2. A red gate, or a Definition of done item that fails.
3. A broken harness rule: a change outside the task's scope; generated code edited by hand (`gen/go/`, `processor/src/generated/` changed without the matching `proto/` change); `docs/development/` touched; a forbidden commit or push.

Everything else (improvements, debt, style, the wording of the changelog entry) is an observation: list it. It never blocks, and you open no issues.

From round 2 on, only check that every previous blocking finding is fixed (with its red and green in the `## Fix round` of `build.md`), that the gates are still green, and that the fix broke nothing. A new finding blocks only if the fix caused it.

## 7. Verdict

- **APPROVED:** no blocking finding.
- **CHANGES REQUESTED:** at least one blocking finding, and `R` is 1 or 2.
- **HALTED:** `R` is 3 and the task is still not approvable; or the spec and the plan contradict each other (name both parts).

Write `<T>/audit.md` from `.claude/skills/audit/audit-template.md`: the two marker lines, then the new round, then `---` and the previous rounds unchanged, without their marker lines.

## 8. Publish

1. `git status --porcelain` must show only `<T>/audit.md`. Anything else means something wrote code: stop and report it.
2. `git add <T>/audit.md`, `git commit -m "docs(audit): #<task> round <R>, <verdict>"`, `git push`.
3. **Tracker (GitHub):** `gh pr comment <pr> --body-file - <<'EOF' … EOF` with the verdict, the round, the audited commit, one line per blocking finding, and the path of `audit.md`. The verdict that counts is `audit.md` on the branch, not this comment.

## 9. Next

End with exactly one line:

- CHANGES REQUESTED: `Next: /clear, then /build $0`
- APPROVED: `Next: /clear, then /ship $0`
- HALTED: `Next: Cristian decides (see <T>/audit.md)`
