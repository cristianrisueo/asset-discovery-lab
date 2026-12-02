<!-- harness:audit -->
## Audit: APPROVED

### Round 2

- **PR:** #8 · **Task:** #7 · **Branch:** `feat/6-7-history-diff`
- **Audited commit:** `7ff8f73a9af78a45dc2411b5fc5498aff841239d`
- **Date:** 2026-12-02

Why there is a round 2: after round 1 (APPROVED on `34b443f`), two commits reached the branch. `536df1b` is the round 1 `audit.md`. `7ff8f73`, "chore: Script permissions updated", was authored by Cristian and changes only `.claude/run-story.sh`. The task's code is unchanged since round 1: `git diff --stat 34b443f 7ff8f73 -- web/ CHANGELOG.md specs/stories/6-history-diff/tasks/7-history-diff/build.md docker-compose.yml acceptance/` is empty.

#### Gates

**Not rerun in this round, by Cristian's decision** (asked during this audit: "No corras ningún test. Ha sido una excepción mía. Pásalo como approved y listo"). The last gate results are round 1's, on `34b443f`, whose task code is identical to the audited commit's.

##### `make lint`: not rerun (round 1: exit 0 on `34b443f`)

##### `make test`: not rerun (round 1: exit 0 on `34b443f`, `src/HistoryTable.test.tsx (4 tests)` passed)

##### `make acceptance`: not run, Stack: no

##### `make reconcile`: not run, Stack: no

##### e2e on the branch: not required, no workflow changed

#### Evidence matrix

| Criterion | Verified by | State | Evidence |
|---|---|---|---|
| C1 Changed data fields (Site, OS, Owner, Hostname, Kind) highlighted, unchanged not, Version and Changed at never | `web/src/HistoryTable.test.tsx`: `highlights only the fields that changed from the previous version` | Proven | Carried over from round 1: same test and code (`web/` unchanged since `34b443f`), green reproduced in round 1, red in `build.md`. |
| C2 The oldest version shown has no highlighted field | `web/src/HistoryTable.test.tsx`: `highlights nothing in the oldest version` | Proven | Carried over from round 1, as above. |
| C3 A field changing to or from empty (owner unassigned / reassigned) is highlighted | `web/src/HistoryTable.test.tsx`: `highlights an owner that becomes unassigned or assigned` | Proven | Carried over from round 1, as above. |

#### Definition of done

| Item | State | Evidence |
|---|---|---|
| No new container (unless the story asks) | Met | `git diff --stat main...HEAD -- docker-compose.yml`: empty |
| Memory within the 11.5 GiB budget | Met | `docker-compose.yml` unchanged, limits unchanged |
| CI green | Met | By Cristian's decision, the `ci.yml` run on `34b443f` counts: run 46942127803, 15/15 check runs `success`. The head commit `7ff8f73` (and `536df1b`) has no CI run: `gh pr checks 8` reports "no checks reported". The delta since `34b443f` is `audit.md` and `.claude/run-story.sh`, which no `ci.yml` job covers. |
| Acceptance cases on `main` untouched | Met | `git diff --stat main...HEAD -- acceptance/`: empty |
| Changelog entry under `## [Unreleased]` | Met | Unchanged since round 1 (`### Added`, the history table highlight entry). |

Harness rules: no change under `gen/go/`, `processor/src/generated/`, `proto/`, `docs/development/` or `.github/` (`git diff --stat main...HEAD` empty for all). No commit to `main`, no force push.

#### Blocking findings

None.

#### Observations

- **`.claude/run-story.sh` is outside the task's scope** (`7ff8f73`). Cristian's own exception, like `.claude/settings.json` in round 1, so it does not block. What it changes: the unattended loop now runs with `--allowedTools Bash`, so every Bash command runs without a prompt. The deny rules of `.claude/settings.json`, `guard.sh`, the audit guard and `--permission-prompts none` (for "ask" rules) still apply, so it relies on those layers alone. It also adds preflight checks (`docker` on the PATH, `docker info`, `gh auth status`) and rewrites the header comment. `make harness-test` was not run on it, by Cristian's decision. The file now lacks a trailing newline.
- **No CI on the head commit.** Neither `536df1b` nor `7ff8f73` triggered `ci.yml`. The DoD relies on the green run on `34b443f` (see above).
- **Gates not rerun in this round**, by Cristian's decision. Everything this round asserts about tests rests on round 1's runs on identical task code.
- The squash commit will carry two harness changes (`.claude/settings.json`, `.claude/run-story.sh`) under a `feat(web):` title.
- Spec §14.1 and §14.4 are to be updated by `/ship` on this (the story's last) task.

#### Previous findings

Round 1 had no blocking findings.

---

### Round 1

- **PR:** #8 · **Task:** #7 · **Branch:** `feat/6-7-history-diff`
- **Audited commit:** `34b443fbbf0edd366c7bbe5f04915bb8c71c827f`
- **Date:** 2026-12-02

#### Gates

The stack was already stopped (`make ps`: every container `Exited`), so no `make down` was needed before the builder containers.

##### `make lint`: exit 0

```text
[INFO] 
[INFO] --- spotless:3.12.0:check (default-cli) @ processor ---
[INFO] Spotless.Java is keeping 27 files clean - 0 needs changes to be clean, 0 were already clean, 27 were skipped because caching determined they were already clean
[INFO] ------------------------------------------------------------------------
[INFO] BUILD SUCCESS
[INFO] ------------------------------------------------------------------------
[INFO] Total time:  0.833 s
[INFO] Finished at: 2026-12-02T18:40:07Z
[INFO] ------------------------------------------------------------------------
/Library/Developer/CommandLineTools/usr/bin/make --no-print-directory rust-toolchain
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/explorer:/workspace" -v adl-cargo-registry:/usr/local/cargo/registry -v adl-cargo-target:/workspace/target -w /workspace --memory 3g -e CARGO_BUILD_JOBS=4 adl/explorer-toolchain:0.1.0 cargo fmt --check
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/explorer:/workspace" -v adl-cargo-registry:/usr/local/cargo/registry -v adl-cargo-target:/workspace/target -w /workspace --memory 3g -e CARGO_BUILD_JOBS=4 adl/explorer-toolchain:0.1.0 cargo clippy --all-targets --locked -- -D warnings
    Finished `dev` profile [unoptimized + debuginfo] target(s) in 0.11s
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/web:/workspace" -v adl-web-node-modules:/workspace/node_modules -v adl-npm-cache:/root/.npm -w /workspace --memory 1536m node:24.22.3-bookworm-slim sh -c "npm ci --no-audit --no-fund && npm run lint && npm run typecheck"

added 224 packages in 6s

> adl-web@0.1.0 lint
> eslint . && prettier --check .

Checking formatting...
All matched files use Prettier code style!

> adl-web@0.1.0 typecheck
> tsc --noEmit
```

(Earlier in the same run: `buf lint`, `buf breaking --against '.git#branch=main'` and `golangci-lint run ./...` → `0 issues.`)

##### `make test`: exit 0

```text
test validate::tests::asset_ids ... ok
test health::tests::closed_port_fails ... ok
test validate::tests::list_params ... ok
test validate::tests::minutes_param ... ok
test validate::tests::filters ... ok
test sql::tests::list_filters ... ok
test sql::tests::statements_match_the_spec ... ok

test result: ok. 24 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.01s

docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/web:/workspace" -v adl-web-node-modules:/workspace/node_modules -v adl-npm-cache:/root/.npm -w /workspace --memory 1536m node:24.22.3-bookworm-slim sh -c "npm ci --no-audit --no-fund && npm test"

added 224 packages in 6s

> adl-web@0.1.0 test
> vitest run


 RUN  v5.1.2 /workspace

 ✓ src/AssetCard.test.tsx (3 tests) 102ms
 ✓ src/AssetPage.test.tsx (4 tests) 179ms
 ✓ src/HistoryTable.test.tsx (4 tests) 196ms

 Test Files  3 passed (3)
      Tests  11 passed (11)
   Start at  18:40:45
   Duration  1.13s (environment 56%, tests 17%, setup 15%, transform 11%, import 1%, worker 1%)
```

(Earlier in the same run: `go test ./...` all `ok`; processor `mvn -B test` → `Tests run: 37, Failures: 0, Errors: 0, Skipped: 0`, `BUILD SUCCESS`. ANSI colour codes stripped.)

##### `make acceptance`: not run, Stack: no

##### `make reconcile`: not run, Stack: no

##### e2e on the branch: not required, no workflow changed

#### Evidence matrix

| Criterion | Verified by | State | Evidence |
|---|---|---|---|
| C1 Changed data fields (Site, OS, Owner, Hostname, Kind) highlighted, unchanged not, Version and Changed at never | `web/src/HistoryTable.test.tsx`: `highlights only the fields that changed from the previous version` | Proven | Green reproduced: `✓ src/HistoryTable.test.tsx (4 tests)`. Asserts the exact set per row (`['Site']`, `['OS','Hostname']`, `['Kind']`, `[]`) and `not.toHaveClass('changed')` on Version and Changed at in every row. Red in `build.md`: `AssertionError: expected [] to deeply equal [ 'Site' ]` at line 58. |
| C2 The oldest version shown has no highlighted field | `web/src/HistoryTable.test.tsx`: `highlights nothing in the oldest version` | Proven | Green reproduced (same file, 4/4). Red in `build.md`: `AssertionError: expected [] to deeply equal [ 'Site' ]` at line 80 (the companion assertion on row 1; row 0 `[]` is meaningful only once row 1 is highlighted, which the red proves was not). |
| C3 A field changing to or from empty (owner unassigned / reassigned) is highlighted | `web/src/HistoryTable.test.tsx`: `highlights an owner that becomes unassigned or assigned` | Proven | Green reproduced (same file, 4/4). Asserts `['Owner']` on U-0117→null and null→U-0117, `[]` on null→null, and the `Unassigned` label. Red in `build.md`: `AssertionError: expected [] to deeply equal [ 'Owner' ]` at line 98. |

The implementation matches the plan's decisions: `changedFields` compares raw values (D4) of the five `DIFF_FIELDS` (D1) against `versions[i - 1]` with no sorting (D3), and sets `className="changed"` only on those `<td>`s (D2). `.history td.changed` in `web/src/styles.css` matches `<table className="history">` (`web/src/HistoryTable.tsx:43`).

#### Definition of done

| Item | State | Evidence |
|---|---|---|
| No new container (unless the story asks) | Met | `git diff --stat main...HEAD -- docker-compose.yml`: empty |
| Memory within the 11.5 GiB budget | Met | `docker-compose.yml` unchanged, limits unchanged |
| CI green | Met | `gh pr checks 8`: all 15 checks `pass` (contracts, detect components, go, java, rust, web, 9 × image incl. `image web`), run 46942127803 |
| Acceptance cases on `main` untouched | Met | `git diff --stat main...HEAD -- acceptance/`: empty |
| Changelog entry under `## [Unreleased]` | Met | `### Added`: "The asset history table highlights, in each version, the fields (site, OS, owner, hostname, kind) that changed from the previous version, including an owner that becomes unassigned or assigned again. Version and Changed at are never highlighted." |

Harness rules: no change under `gen/go/`, `processor/src/generated/`, `proto/`, `docs/development/` or `.github/` (`git diff --stat` empty for all). One commit on the branch (`34b443f`), no commit to `main`.

#### Blocking findings

None.

#### Observations

- **`.claude/settings.json` is outside the plan's scope.** The diff adds seven Bash allow rules (`docker info*`, `docker version*`, `tail *`, `head *`, `tee *`, `grep *`, `cd *`) unrelated to task #7. Not blocking: the plan approved by Cristian at `/build` (in `build.md`, "Approved plan" → "Changes (scope)") lists it explicitly as "Cristian's exception", and the PR body says so. Worth noting for the future: `tee *` lets the agent write arbitrary files without a prompt (the hooks still apply), and the squash commit will carry a harness change under a `feat(web):` title.
- **C2's red is indirect.** The test's first assertion (`row 0 → []`) passes on the old table; the red fails on the second (`row 1 → ['Site']`). Together they still prove the criterion, since the green requires row 1 highlighted while row 0 is not.
- **Extra guard test** `highlights nothing for a history of a single version` passes before and after the change; it is not a red test, as `build.md` states.
- **Accessibility**: colour-only highlight, accepted in the plan (D2, Risks).
- Spec §14.1 and §14.4 are to be updated by `/ship` on this (the story's last) task.

---
