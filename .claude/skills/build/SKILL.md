---
name: build
description: Build the current task of a planned story (its first unchecked task) tests first on its feat/ branch, record the raw red and green output and the gates in build.md, and open the PR; or run the fix round when the PR's audit.md says CHANGES REQUESTED.
argument-hint: <story-issue-number> [auto]
model: sonnet
effort: high
disable-model-invocation: true
---

# /build $0

Story `#$0`. `CLAUDE.md` applies and is not repeated here. Work alone: no subagents, also in fix rounds.

**Unattended run** (`$1` is `auto`, passed only by `.claude/run-story.sh`): nobody is watching. Never call ExitPlanMode or AskUserQuestion. Write the plan you would have presented into `build.md` under `## Plan (unattended run, not approved by Cristian)` and go on. Anything that needs Cristian (a `make clean`, a red `main`, a contradiction) ends the session, with the reason as its last line.

## 0. Locate the task and choose the mode (plan mode)

- `.claude/story.sh state $0` resolves the story's first unchecked task in its `plan.md`. It prints `task` (`<task>`), `n`, `task_dir` (`<T>`), `branch` (`<B>`), `stack`, `gates`, `pr`, `state` and `reason`. If it fails, stop and report its message.
- **Tracker (GitHub):** `gh issue view <task> --json number,title,body,state,labels` and `gh issue view $0 --json title,state`.

| `state` | Mode |
|---|---|
| `new` | **New task** |
| `changes-requested` | **Fix round** |
| `audit-missing` | Stop: the audit is missing. `Next: /clear, then /audit $0` |
| `approved` | Stop. `Next: /clear, then /ship $0` |
| `halted` | Stop: Cristian decides |
| `done` | Stop: every task of the story is checked |
| `other` | Stop and report its `reason` |

## New task

1. **Preconditions.** On `main`. After `git fetch origin main`, `main` equals `origin/main`. `git status --porcelain` is empty, except `?? <story folder>/plan.md` when this is the first task. Every earlier task of the checklist is closed (**Tracker (GitHub):** `gh issue view <n> --json state`). The latest `e2e.yml` run on `main` is not red: `gh run list --workflow e2e.yml --branch main -L 1 --json status,conclusion,url`. In progress or cancelled: go on. Failed: stop and tell Cristian, with its link; never build on a broken `main`. Otherwise stop.
2. **Read only:** this task's section of `plan.md` and the decisions it relies on, the spec sections it cites, the previous task's `build.md` (if any) and the code it touches. Record the base: `git rev-parse HEAD`.
3. **Plan mode.** Present with ExitPlanMode: for each criterion, its Verified by test (file, name, what it asserts); the files you will touch; how you stay inside the scope; the gates you will run (by `Stack` and `Gates`). End with `After approval: continue /build $0 from step 4 of .claude/skills/build/SKILL.md`. Wait for approval (unattended: see above).
4. **Branch:** `git switch -c <B>`.
5. **Red.** Write the tests first, with stubs that compile. Run them with the narrowest verb (`make test COMPONENTS="…"`). They must fail on assertions, not on compilation. Keep the exact command and output.
6. **Green.** The minimum inside the scope. Never widen the scope to pass a test: if the task cannot be met inside it, stop and say so. Keep the exact command and output.
7. **Gates**, by the "Gates per task" table of `CLAUDE.md`:
   - If the stack is up (`make ps`), `make down` first. `make fmt`, then `make test lint` in full (no `COMPONENTS`).
   - `Stack: no`: nothing else. No stack, no acceptance.
   - `Stack: yes`: run `.claude/story.sh stack-stale`. If it exits 1, ask Cristian to run `! make clean` and wait (unattended: stop). Then `make build`, `make up`, `make acceptance-gate GATE=X` for each gate in `gates` (with no `Gates` line in the plan, `make acceptance`), and `make reconcile`.
   - If a gate fails, fix it inside the scope and rerun every gate. Never weaken a test.
8. **Changelog.** Add an entry under `## [Unreleased]` in `CHANGELOG.md`, in the section that fits (`### Added`, `### Changed` or `### Fixed`; create it if missing), written for people and in the style of the existing entries (Keep a Changelog). If the task changes nothing visible (an internal refactor, tests only), add no entry and say why in `build.md`.
9. **build.md.** Fill `.claude/skills/build/build-template.md` into `<T>/build.md`: the plan, the base SHA, red and green verbatim, the gates (command, exit code, last 50 lines), the scope (`git diff main --stat` and the tests touched), the changelog entry or why there is none, and the deviations.
10. **Commit.** Stage the code, the tests, `CHANGELOG.md` and `build.md` by path (plus the story's `plan.md` for the first task). Check that `git status` shows nothing else. Conventional Commits. The type follows the story: `feat` for `feature`, `fix` for `bug`, `chore` for `chore`.
11. **Push and PR.** `git push -u origin <B>`, then **Tracker (GitHub):**
    ```bash
    gh pr create --base main --head <B> --title "<type>(<scope>): <task title>" --body-file - <<'EOF'
    ## Summary
    <three to six lines: what changed and why>

    Closes #<task>
    Story: #$0
    Build report: `<T>/build.md`
    EOF
    ```
12. **e2e on the branch**, only if `git diff main --name-only` touches `.github/workflows/`: `gh workflow run e2e.yml --ref <B>`, then find the run (`gh run list --workflow e2e.yml --branch <B> -L 1 --json databaseId,headSha,url`) and `gh run watch <id> --exit-status`. Record its link, head SHA and conclusion under `## e2e on the branch` in `build.md`, then commit and push. If it is red, treat it as a red gate.
13. End with exactly: `Next: /clear, then /audit $0`

## Fix round

1. `git switch <B>` and `git pull --ff-only`. Round `N` = the number of `## Fix round` sections in `<T>/build.md`, plus 1.
2. Read only the numbered **blocking findings** of the latest verdict, at the top of `<T>/audit.md`. Ignore its observations.
3. **Plan mode.** Present with ExitPlanMode how you will fix each blocking finding, and the test that proves each fix. Nothing else: no observations, nothing outside the scope. End with `After approval: continue /build $0 from fix round step 4 of .claude/skills/build/SKILL.md` (unattended: write it into the fix round section instead).
4. Fix on the same branch: one red-to-green test per finding where possible. Keep the exact commands and outputs.
5. Run the gates of step 7 of "New task" again, and step 12 if the fix touches `.github/workflows/`.
6. Append `## Fix round N` to `build.md`, as in the template: each finding, its fix, red and green verbatim, and the gates.
7. Commit (`fix(<scope>): address audit round <N>` or the story's type) and `git push`. The PR updates itself.
8. End with exactly: `Next: /clear, then /audit $0`
