---
name: plan
description: Plan a GitHub story end to end - interview Cristian, split it into the fewest tasks, write specs/stories/<story>-<slug>/plan.md and create one native sub-issue per task. No branch, no commit.
argument-hint: <story-issue-number>
model: opus
effort: high
disable-model-invocation: true
---

# /plan $0

Story `#$0`. `CLAUDE.md` applies and is not repeated here. This skill writes `specs/stories/$0-<slug>/plan.md` and GitHub issues and comments, and nothing else: no branch, no commit.

## 1. Preconditions (plan mode)

Stop and report the first one that fails:

- `git branch --show-current` is `main`, `git status --porcelain` is empty, and after `git fetch origin main`, `git rev-parse main` equals `git rev-parse origin/main`.
- **Tracker (GitHub):** `gh issue view $0 --json number,title,body,labels,state,url`. The issue is open and has exactly one of the labels `feature`, `bug`, `chore`: that label is the story's **type**.
- No `specs/stories/$0-*` folder exists.

## 2. Read

- The story: its problem, its acceptance criteria and its open questions.
- The sections of `specs/system-spec.md` it touches, and the code it affects. When it spans several components, use the Explore subagent and keep only its conclusions.
- If the story contradicts the spec, stop and say so.

## 3. Interview

Ask Cristian, in Spanish and with AskUserQuestion, about every open question of the story and every decision you cannot take alone. Do not ask what the spec or the code already answers. Each answer becomes a decision with its reason.

## 4. Split into tasks

The fewest tasks with which no PR is excessive. How to split is your call, within these rules:

- After merging any task, `main` stays green and deployable. Schema or contract changes widen first and use later: contract, then consumers, then producer.
- Each acceptance criterion of the story belongs to exactly one task, with its **Verified by**: the test that proves it (file and test name, new or existing).
- Each task has its own red-to-green tests.
- `Stack: yes` only for a task that changes the behaviour of the running stack: it runs `make acceptance` and `make reconcile`. Otherwise `Stack: no`.
- Slugs are 1 to 3 kebab-case words. Story folder: `specs/stories/$0-<slug>/`. Each task gets folder `tasks/<task>-<slug>/` and branch `feat/$0-<task>-<slug>`, where `<task>` is its sub-issue number (known after step 7).

## 5. Approval

Present the plan with ExitPlanMode: decisions with their reasons, the tasks (scope, criteria with Verified by, Stack, dependencies) and the risks. End the plan with the line `After approval: continue /plan $0 from step 6 of .claude/skills/plan/SKILL.md`. Nothing is created on GitHub before approval, and there is no PR for the plan.

## 6. Write plan.md

Fill `.claude/skills/plan/plan-template.md` into `specs/stories/$0-<slug>/plan.md`, with `#?` in place of the issue numbers for now.

## 7. Create the tasks

For each task, in order:

1. **Tracker (GitHub):** create it with the story's type as label:
   ```bash
   gh issue create --title "<task title>" --label <type> --body-file - <<'EOF'
   Story: #$0
   ## Scope
   <scope, and what is out of scope>
   ## Acceptance criteria
   - <criterion> (Verified by: `<file>`: `<test>`)
   ## Depends on
   <#issue of the previous task, or none>
   Plan: `specs/stories/$0-<slug>/plan.md` (T<n>)
   EOF
   ```
2. **Tracker (GitHub):** link it as a native sub-issue of the story (`gh` has no flag for it):
   ```bash
   parent=$(gh issue view $0 --json id -q .id); child=$(gh issue view <task> --json id -q .id)
   gh api graphql -f query='mutation($p:ID!,$c:ID!){addSubIssue(input:{issueId:$p,subIssueId:$c}){subIssue{number}}}' -f p="$parent" -f c="$child"
   ```
3. Write its number into `plan.md`: the checklist line, the task heading, its folder and its branch.

## 8. Publish

**Tracker (GitHub):** post the `## Summary` section of `plan.md` (10 to 15 lines: decisions, the split into tasks, risks) and the path of `plan.md` as a comment on the story: `gh issue comment $0 --body-file - <<'EOF' … EOF`.

## 9. Finish

`plan.md` stays untracked on `main`, with no branch and no commit: the `/build` of the first task carries it into its PR. Report the tasks with their numbers, then end with exactly:

`Next: /clear, then /build <first task number>`
