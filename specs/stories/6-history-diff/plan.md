# Plan: #6 As an operator, I want the asset history to highlight what changed in each version, so that I can follow an asset's journey at a glance

- **Story:** #6 (https://github.com/cristianrisueo/asset-discovery-lab/issues/6), type `feature`
- **Folder:** `specs/stories/6-history-diff/`
- **Planned:** 2026-12-02, on `main` at `2bd7542`

## Problem

The history table (`web/src/HistoryTable.tsx`, spec §14.1) shows every field of every version. To see what changed between two versions, the operator compares rows field by field. The explorer already returns the versions in ascending order (§13.3, D03), so the web app can compute the difference itself and highlight the changed cells. Only the web app changes: the explorer and its API stay as they are.

## Decisions

| # | Decision | Why | Source |
|---|---|---|---|
| D1 | Compare only the data columns: Site, OS, Owner, Hostname, Kind. Version and Changed at are never highlighted. **This narrows the story's wording, "every field the history table shows", to these five data columns. C1 as written in this plan, not the story's wording, is the criterion `/audit` judges.** The decision is also recorded as a comment on #6. | They differ in every version, so highlighting them would add noise and hide the real changes. | Interview |
| D2 | Mark a changed cell by colour only: the `<td>` gets the class `changed`, styled in `styles.css`. No previous value and no extra text. | Cristian chose this. The class gives the tests something to assert. | Interview |
| D3 | A version is compared with the row just before it, in the order the explorer returns. The client does not sort, and does not fill gaps between version numbers. | §13.3/D03 guarantee ascending order. "The previous version" means the previous one the operator can see. | spec §13.3, §16.4 D03 |
| D4 | Compare the raw API values (`owner_user_id` is `string \| null`), not the displayed text. A change from null to `U-0117`, or back, counts as a change. | This covers the story's "to or from empty" case without depending on the "Unassigned" label. | Story, `web/src/api.ts` |
| D5 | The comparison is a pure function in `HistoryTable.tsx` (or a small `historyDiff.ts` beside it). The new tests render `HistoryTable` with a mocked `fetch`, the same way `AssetPage.test.tsx` does. | This reuses the existing Vitest and Testing Library setup, and needs no new dependency. | `web/src/AssetPage.test.tsx` |
| D6 | One task, `Stack: no`, no gates. | `CLAUDE.md` defines `Stack: yes` as "changes the behaviour of the running stack". This change is client-side rendering in the browser: no service, API, data flow or acceptance case behaves differently. D07 WebServes checks only for `<div id="root">`. All three criteria are proven by Vitest, and the CI `images` job (`ci.yml`) already builds the web image on the PR. | `CLAUDE.md` "Gates per task", `.github/workflows/ci.yml`, spec §16.4 |

## Criteria → tasks

Two or three criteria on the observable result, each in exactly one task. Never the Definition of done of `CLAUDE.md`. No custom measurements unless the story is about performance.

| # | Acceptance criterion | Task | Verified by |
|---|---|---|---|
| C1 | Given an asset with several versions, in each version every data field (Site, OS, Owner, Hostname, Kind) that differs from the previous version is highlighted, unchanged data fields are not, and Version and Changed at are never highlighted. | T1 | unit test: `web/src/HistoryTable.test.tsx`: `highlights only the fields that changed from the previous version` (new) |
| C2 | The oldest version shown has no highlighted field. | T1 | unit test: `web/src/HistoryTable.test.tsx`: `highlights nothing in the oldest version` (new) |
| C3 | A field that changes to or from empty (an owner that becomes unassigned, or gets one again) is highlighted. | T1 | unit test: `web/src/HistoryTable.test.tsx`: `highlights an owner that becomes unassigned or assigned` (new) |

## Tasks

### T1 · #7 · Highlight changed fields in the history table

- **Folder:** `tasks/7-history-diff/` · **Branch:** `feat/6-7-history-diff`
- **Stack:** no (client-side rendering only. No service or acceptance case behaves differently, see D6)
- **Gates:** none
- **Depends on:** none
- **Scope:**
  - `web/src/HistoryTable.tsx`: for each row after the first, compare site, os, owner_user_id, hostname and kind with the previous row, and add `className="changed"` to the cells that differ.
  - `web/src/styles.css`: a `.history td.changed` background colour.
  - New `web/src/HistoryTable.test.tsx`, with a history fixture modelled on LT-0042: v5 → v6 (Alicante → Madrid), then an owner that goes to null and back.
  - Out of scope: the explorer, its API, other pages, and the asset card.
- **Criteria:** C1, C2, C3
- **Tests (red → green):** the three tests above. Each one asserts the `changed` class on exactly the expected cells (`toHaveClass` / `not.toHaveClass`), so red fails on assertions against the current table. The C1 test also asserts `not.toHaveClass('changed')` on the Version and Changed at cells of every row, so D1 is verified and not just assumed.
- **Spec:** §14.1, §14.4 (on the last task, `/ship` updates these sections or says why not)

## Checklist

- [ ] T1 #7 Highlight changed fields in the history table

## Risks

- A colour-only highlight is not perceptible to every operator (accessibility). → This was Cristian's choice (D2). If it matters later, a `title` with the previous value can be added without touching the logic.
- A gap in the version numbers (a version the lake did not keep) would show as one combined change against the previous row. → Accepted (D3). That is exactly what changed between the two rows on screen.
- With `Stack: no`, the running web container is not checked before the merge. → CI's `images` job builds the web image on the PR, and the e2e run on `main` after `/ship` runs the full suite, D07 included.

## Summary

Story #6: the history table highlights what changed in each version. All of it happens in the web app, with no change to the explorer.
- D1: only Site, OS, Owner, Hostname and Kind are compared. Version and Changed at always change, so they are never highlighted. This narrows the story's "every field the history table shows", and C1 in plan.md is the criterion `/audit` judges.
- D2: a changed cell is marked by colour only (class `changed`), with no previous value.
- D3/D4: each row is compared with the row before it, as the explorer returns them in ascending order, on raw values. An owner that goes to or from null counts as a change.
- One task (T1), `Stack: no` (client-side rendering only, proven by Vitest, and the web image is built by CI): `HistoryTable.tsx`, `styles.css`, and the new `HistoryTable.test.tsx`.
- Criteria: changed fields highlighted and unchanged ones not (C1), the oldest version never highlighted (C2), changes to or from empty highlighted (C3). Each one is a Vitest test in `web/src/HistoryTable.test.tsx`.
- Risks: a colour-only highlight is a limit for accessibility (accepted). A gap between versions shows as one combined change (accepted).
- Spec to update at `/ship`: §14.1 and §14.4.
