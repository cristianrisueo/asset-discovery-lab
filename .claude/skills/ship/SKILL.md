---
name: ship
description: Squash-merge an audited task PR - check CI and the APPROVED audit.md, tick the task in plan.md (and update the living spec on the story's last task), merge once Cristian confirms, and close the story after its last task.
argument-hint: <pr-number>
model: sonnet
effort: medium
disable-model-invocation: true
---

# /ship $0

PR `#$0`. `CLAUDE.md` applies and is not repeated here.

## 1. Preconditions (plan mode)

Stop and report the first one that fails:

- **Tracker (GitHub):** `gh pr view $0 --json number,state,title,body,baseRefName,headRefName,url`. Open, base `main`, head `<B>` = `feat/<story>-<task>-<slug>`, body with `Closes #<task>`.
- **Tracker (GitHub):** `gh pr checks $0`. Every check passes; if some are pending, `gh pr checks $0 --watch`. A red check: stop, and name it with its link. These are the PR's checks (`ci.yml`) and nothing else: never wait for `e2e.yml`, which runs on `main` after the merge.
- `git fetch origin <B>`. In `origin/<B>`, the checklist line `#<task>` of `specs/stories/*/plan.md` gives the story folder `<S>` and the task folder `<T>`.
- `git show origin/<B>:<T>/audit.md | head -n 2` is exactly `<!-- harness:audit -->` and `## Audit: APPROVED`. Otherwise stop:
  - no `audit.md`: `Next: /clear, then /audit $0`;
  - `## Audit: CHANGES REQUESTED`: `Next: /clear, then /build <task>`;
  - `## Audit: HALTED`, or anything else: Cristian decides.
- The `**Audited commit:**` of the latest round is the head of `origin/<B>`, or `git diff --name-only <audited commit> origin/<B>` lists only files under `specs/`. Otherwise the branch changed after the audit: `Next: /clear, then /audit $0`.
- **Last task:** every other checklist line of `<S>/plan.md` is already `- [x]`.

## 2. Approval

Present with ExitPlanMode: the PR, the task, CI, the verdict, whether this is the story's last task and, if it is, whether the story changed something permanent (data model, contracts, architecture) and which sections of `specs/system-spec.md` you would update. End with `After approval: continue /ship $0 from step 3 of .claude/skills/ship/SKILL.md`.

## 3. Last commit on the branch

1. `gh pr checkout $0`. `git status --porcelain` must be empty.
2. Tick this task in the checklist of `<S>/plan.md`: `- [x] T<n> #<task> <title>`.
3. Only on the story's last task, and only if the story changed something permanent: update the affected sections of `specs/system-spec.md` to match what was built. Nothing else changes in it.
4. `git add` those files by path, `git commit -m "docs(specs): ship #<task>"` and `git push`.
5. Wait for the PR's checks again: `gh pr checks $0 --watch` (`ci.yml` only; never wait for `e2e.yml`). A red check: stop and report it.

## 4. Merge

1. Ask Cristian with AskUserQuestion, in Spanish, to confirm the squash merge of PR #$0 and its title. Merge only on a yes.
2. `gh pr merge $0 --squash --delete-branch --subject "<PR title> (#$0)"`. The task issue closes through `Closes #<task>`.
3. `git switch main && git pull --ff-only`.

## 5. Story

Only after the story's last task, **Tracker (GitHub):**

1. `gh issue comment <story> --body-file - <<'EOF' … EOF` with the tasks shipped (issue and PR numbers) and whether `specs/system-spec.md` changed.
2. `gh issue close <story> --reason completed`.

## 6. Next

End with exactly one line:

- More tasks left: `Next: /clear, then /build <next task in the checklist>`
- Last task: `Story #<story> is done.`
