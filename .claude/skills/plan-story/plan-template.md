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

Two or three criteria on the observable result, each in exactly one task. Never the Definition of done of `CLAUDE.md`. No custom measurements unless the story is about performance.

| # | Acceptance criterion | Task | Verified by |
|---|---|---|---|
| C1 | <observable result> | T1 | <unit test, acceptance case or CI check>: `<path>`: `<TestName>` (new or existing) |

## Tasks

### T1 · #<issue> · <task title>

- **Folder:** `tasks/<issue>-<slug>/` · **Branch:** `feat/<story>-<issue>-<slug>`
- **Stack:** <yes | no> (<why: does it change the behaviour of the running stack?>)
- **Gates:** <A, C | none> (<the acceptance gates the change can affect; none for Stack: no>)
- **Depends on:** <none | T<n>>
- **Scope:** <what changes, per component; and what explicitly does not>
- **Criteria:** <C1, C2>
- **Tests (red → green):** <the new or changed tests and what each one asserts>
- **Spec:** <§n, §n | none> (on the last task, `/ship` updates these sections or says why not)

## Checklist

- [ ] T1 #<issue> <task title>

## Risks

- <risk> → <mitigation>

## Summary

<10 to 15 lines, posted as a comment on the story: the decisions, the split into tasks and why, and the risks.>
