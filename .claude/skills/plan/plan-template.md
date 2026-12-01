# Plan: #<story> <story title>

- **Story:** #<story> (<url>), type `<feature | bug | chore>`
- **Folder:** `specs/stories/<story>-<slug>/`
- **Planned:** <YYYY-MM-DD>, on `main` at `<short SHA>`

## Problem

<Two to five lines in your own words: what is wrong or missing, and for whom.>

## Decisions

| # | Decision | Why | Source |
|---|---|---|---|
| D1 | <decision> | <reason> | <spec §n, interview, code path> |

## Criteria → tasks

Each acceptance criterion of the story belongs to exactly one task.

| # | Acceptance criterion | Task | Verified by |
|---|---|---|---|
| C1 | <criterion, as the story states it> | T1 | `<path>`: `<TestName>` (new or existing) |

## Tasks

### T1 · #<issue> · <task title>

- **Folder:** `tasks/<issue>-<slug>/` · **Branch:** `feat/<story>-<issue>-<slug>`
- **Stack:** <yes | no> (<why: does it change the behaviour of the running stack?>)
- **Depends on:** <none | T<n>>
- **Scope:** <what changes, per component; and what explicitly does not>
- **Criteria:** <C1, C2>
- **Tests (red → green):** <the new or changed tests and what each one asserts>
- **Spec:** <§n, §n>

## Checklist

- [ ] T1 #<issue> <task title>

## Risks

- <risk> → <mitigation>

## Summary

<10 to 15 lines, posted as a comment on the story: the decisions, the split into tasks and why, and the risks.>
