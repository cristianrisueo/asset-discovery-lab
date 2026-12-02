---
name: ship
description: Squash-merge the audited PR of a story's current task - check the PR's CI, main's latest e2e and the APPROVED audit.md, tick the task in plan.md (and settle the spec sections the plan cites on the story's last task), merge once Cristian confirms, clean up, and close the story after its last task.
argument-hint: <story-issue-number>
model: sonnet
effort: medium
disable-model-invocation: true
---

# /ship $0

Story `#$0`. `CLAUDE.md` applies and is not repeated here.

## 1. Preconditions (plan mode)

Stop and report the first one that fails:

- `.claude/story.sh pr $0` gives the current task's `task`, `n`, `task_dir` (`<T>`), `branch` (`<B>`) and its one open `pr` (`<pr>`). If it fails (no task left, or not exactly one open PR), stop and report its message.
- **Tracker (GitHub):** `gh pr view <pr> --json number,state,title,body,baseRefName,headRefName,url`. Base `main`, head `<B>`, body with `Closes #<task>`.
- **Tracker (GitHub):** `gh pr checks <pr>`. Every check passes; if some are pending, `gh pr checks <pr> --watch`. A red check: stop, and name it with its link. These are the PR's checks (`ci.yml`).
- **Main is green.** `gh run list --workflow e2e.yml --branch main -L 1 --json databaseId,status,conclusion,url`. This is the e2e of the previous merge, so nothing new lands on a broken `main`:
  - `completed` and `success`: go on;
  - in progress or queued: `gh run watch <databaseId>`, then check again;
  - anything else (failure, cancelled, timed out): stop, and report it with its link. Cristian decides.
- `git fetch origin <B>`. `git show origin/<B>:<T>/audit.md | head -n 2` is exactly `<!-- harness:audit -->` and `## Audit: APPROVED`. Otherwise stop:
  - no `audit.md`: `Next: /clear, then /audit $0`;
  - `## Audit: CHANGES REQUESTED`: `Next: /clear, then /build $0`;
  - `## Audit: HALTED`, or anything else: Cristian decides.
- The `**Audited commit:**` of the latest round is the head of `origin/<B>`, or `git diff --name-only <audited commit> origin/<B>` lists only files under `specs/`. Otherwise the branch changed after the audit: `Next: /clear, then /audit $0`.
- **Last task:** every other checklist line of the story's `plan.md` is already `- [x]`.

## 2. Approval

Present with ExitPlanMode: the PR, the task, the PR's CI, main's latest e2e (run and conclusion), the verdict, the squash subject and body (step 4), and whether this is the story's last task. If it is, list the sections of `specs/system-spec.md` that the **Spec:** lines of the plan's tasks cite, and for each one whether you will update it or why it needs no change. End with `After approval: continue /ship $0 from step 3 of .claude/skills/ship/SKILL.md`.

## 3. Last commit on the branch

1. `gh pr checkout <pr>`. `git status --porcelain` must be empty.
2. Tick this task in the checklist of the story's `plan.md`: `- [x] T<n> #<task> <title>`.
3. Only on the story's last task: update each cited section of `specs/system-spec.md` to match what was built, or keep, for the closing comment of step 5, one line per section saying why it needs no change. Never skip a cited section silently. Nothing else in the spec changes.
4. `git add` those files by path, `git commit -m "docs(specs): ship #<task>"` and `git push`.
5. Wait for the PR's checks again: `gh pr checks <pr> --watch` (`ci.yml` only). A red check: stop and report it.

## 4. Merge

1. Ask Cristian with AskUserQuestion, in Spanish, to confirm the squash merge of PR #<pr> with its subject. Merge only on a yes.
2. A clean squash commit, without the list of the branch's commits. The task issue closes through `Closes #<task>`:

   ```bash
   gh pr merge <pr> --squash --delete-branch --subject "<PR title> (#<pr>)" --body-file - <<'EOF'
   <two to four lines: what changed and why>

   Closes #<task>
   Story: #$0
   EOF
   ```

3. **Clean up.** `gh pr view <pr> --json state -q .state` must be `MERGED`; otherwise stop and report it. Then `git switch main`, `git pull --ff-only`, `git branch -D <B>` if `git branch --list <B>` still shows it, and `git fetch --prune`.
4. This merge starts a new e2e run on `main` (unless the change only touches paths e2e ignores). Do not wait for it: the next `/ship` checks it before merging.

## 5. Story

Only after the story's last task, **Tracker (GitHub):**

1. `gh issue comment $0 --body-file - <<'EOF' … EOF` with the tasks shipped (issue and PR numbers) and, for each spec section the plan cites, whether it was updated or why it needed no change.
2. `gh issue close $0 --reason completed`.

## 6. Next

End with exactly one line:

- More tasks left: `Next: /clear, then /build $0`
- Last task: `Story #$0 is done.`
