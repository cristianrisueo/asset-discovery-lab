# Build: #7 Highlight changed fields in the history table

- **Story:** #6 · **Plan:** `specs/stories/6-history-diff/plan.md` (T1)
- **Branch:** `feat/6-7-history-diff` · **Base:** `2bd7542fe1c012973c282b4de3aa6629914faae3`
- **Stack:** no · **Gates:** none

## Approved plan

## Context
Story #6: the history table should highlight what changed in each version. Task #7 (T1, `Stack: no`, no gates).
A previous `/build` was interrupted after step 4: branch `feat/6-7-history-diff` exists (at `2bd7542` = `main` = `origin/main`), with the untracked test `web/src/HistoryTable.test.tsx` and no commit/PR. Cristian chose to **resume** (adopt the existing test as the red step) and, **exceptionally, include the `.claude/settings.json` permission changes in this task's commit** (recorded as a deviation in build.md).

Preconditions checked: `main` == `origin/main` (`2bd7542`); latest `e2e.yml` on `main` is success (run 46928270136); T1 is the first task (no earlier tasks). Base SHA: `2bd7542fe1c012973c282b4de3aa6629914faae3`.

## Criteria → tests (`web/src/HistoryTable.test.tsx`, already written)
- **C1** `highlights only the fields that changed from the previous version`: v5..v9 fixture (LT-0042 shape); asserts the exact set of `changed` columns per row (Site; OS+Hostname; Kind; none), and `not.toHaveClass('changed')` on Version and Changed at in every row; only data columns can carry the class.
- **C2** `highlights nothing in the oldest version`: row 0 has no `changed` cell, row 1 has Site.
- **C3** `highlights an owner that becomes unassigned or assigned`: U-0117 → null (Owner changed, shows "Unassigned") → null (nothing) → U-0117 (Owner changed).
- Extra guard: `highlights nothing for a history of a single version` — passes already on the current table (not a red test); noted as a deviation.

Render with mocked `fetch` (same as `AssetPage.test.tsx`); `test-setup.ts` already does cleanup + `unstubAllGlobals`.

## Changes (scope)
- `web/src/HistoryTable.tsx`: small pure helper `changedFields(prev, cur)` over `['site','os','owner_user_id','hostname','kind']` comparing raw values (D4); in the map, use the previous row by index (D3, no sorting); add `className="changed"` to the differing data `<td>`s only (D1/D2). Version and Changed at untouched.
- `web/src/styles.css`: `.history td.changed { background: #fff3bf; }` (colour only).
- `CHANGELOG.md`: `### Added` under `[Unreleased]`: "The asset history table highlights the fields (site, OS, owner, hostname, kind) that changed from the previous version."
- `specs/stories/6-history-diff/plan.md` (first task) and `.../tasks/7-history-diff/build.md`.
- `.claude/settings.json` (Cristian's exception).
Nothing in explorer, API, other pages or the asset card.

## Steps
1. Already on `<B>`. Red: `make test COMPONENTS="web"` → must fail on assertions (C1, C2, C3), keep output verbatim.
2. Green: implement above; `make test COMPONENTS="web"` green, keep output.
3. Gates (`Stack: no`): `make ps` (down if up), `make fmt`, `make test lint` (full). No stack, no acceptance.
4. CHANGELOG entry; fill `build-template.md` into `specs/stories/6-history-diff/tasks/7-history-diff/build.md` (plan, base SHA, red/green, gates, `git diff main --stat`, changelog, deviations: resumed session, extra single-version test, settings.json included by Cristian's decision).
5. Commit by path: `feat(web): highlight changed fields in the history table`; `git status` clean.
6. `git push -u origin feat/6-7-history-diff`; `gh pr create` (Closes #7, Story #6, build report path).
7. No `.github/workflows/` change → no e2e on branch.
8. End: `Next: /clear, then /audit 6`.

After approval: continue /build 6 from step 4 of .claude/skills/build/SKILL.md

## Red

Command: `make test COMPONENTS="web"` (exit 2)

```text
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/web:/workspace" -v adl-web-node-modules:/workspace/node_modules -v adl-npm-cache:/root/.npm -w /workspace --memory 1536m node:24.22.3-bookworm-slim sh -c "npm ci --no-audit --no-fund && npm test"

added 224 packages in 8s

> adl-web@0.1.0 test
> vitest run


 RUN  v5.1.2 /workspace

 ✓ src/AssetCard.test.tsx (3 tests) 327ms
 ❯ src/HistoryTable.test.tsx (4 tests | 3 failed) 413ms
   ❯ HistoryTable (4)
     × highlights only the fields that changed from the previous version 343ms
     × highlights nothing in the oldest version 23ms
     ✓ highlights nothing for a history of a single version 19ms
     × highlights an owner that becomes unassigned or assigned 19ms
 ✓ src/AssetPage.test.tsx (4 tests) 436ms
   ✓ AssetPage (4)
     ✓ prefills LT-0042 and shows its card 311ms

⎯⎯⎯⎯⎯⎯⎯ Failed Tests 3 ⎯⎯⎯⎯⎯⎯⎯

 FAIL  src/HistoryTable.test.tsx > HistoryTable > highlights only the fields that changed from the previous version
AssertionError: expected [] to deeply equal [ 'Site' ]

- Expected
+ Received

- [
-   "Site",
- ]
+ []

 ❯ src/HistoryTable.test.tsx:58:37
     56|
     57|     expect(rows).toHaveLength(5);
     58|     expect(changedColumns(rows[1])).toEqual(['Site']);
       |                                     ^
     59|     expect(changedColumns(rows[2])).toEqual(['OS', 'Hostname']);
     60|     expect(changedColumns(rows[3])).toEqual(['Kind']);

⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯[1/3]⎯

 FAIL  src/HistoryTable.test.tsx > HistoryTable > highlights nothing in the oldest version
AssertionError: expected [] to deeply equal [ 'Site' ]

- Expected
+ Received

- [
-   "Site",
- ]
+ []

 ❯ src/HistoryTable.test.tsx:80:37
     78|
     79|     expect(changedColumns(rows[0])).toEqual([]);
     80|     expect(changedColumns(rows[1])).toEqual(['Site']);
       |                                     ^
     81|   });
     82|

⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯[2/3]⎯

 FAIL  src/HistoryTable.test.tsx > HistoryTable > highlights an owner that becomes unassigned or assigned
AssertionError: expected [] to deeply equal [ 'Owner' ]

- Expected
+ Received

- [
-   "Owner",
- ]
+ []

 ❯ src/HistoryTable.test.tsx:98:37
     96|     ]);
     97|
     98|     expect(changedColumns(rows[1])).toEqual(['Owner']);
       |                                     ^
     99|     expect(rows[1]).toHaveTextContent('Unassigned');
    100|     expect(changedColumns(rows[2])).toEqual([]);

⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯⎯[3/3]⎯


 Test Files  1 failed | 2 passed (3)
      Tests  3 failed | 8 passed (11)
   Start at  18:31:51
   Duration  1.86s (environment 47%, tests 24%, transform 16%, setup 10%, import 2%)

make: *** [test] Error 1
```

## Green

Command: `make test COMPONENTS="web"` (exit 0)

```text
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/web:/workspace" -v adl-web-node-modules:/workspace/node_modules -v adl-npm-cache:/root/.npm -w /workspace --memory 1536m node:24.22.3-bookworm-slim sh -c "npm ci --no-audit --no-fund && npm test"

added 224 packages in 6s

> adl-web@0.1.0 test
> vitest run


 RUN  v5.1.2 /workspace

 ✓ src/AssetCard.test.tsx (3 tests) 100ms
 ✓ src/AssetPage.test.tsx (4 tests) 193ms
 ✓ src/HistoryTable.test.tsx (4 tests) 224ms

 Test Files  3 passed (3)
      Tests  11 passed (11)
   Start at  18:32:12
   Duration  1.25s (environment 58%, tests 16%, setup 14%, transform 10%, import 1%)
```

## Gates

The stack was up (`make ps`); `make down` ran before any builder container.

### `make fmt`: exit 0

```text
gofmt -l -w datacore adapter adlctl labkit acceptance infra
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/processor:/workspace" -v adl-maven-repo:/root/.m2 -w /workspace --memory 1536m -e MAVEN_OPTS=-Xmx512m maven:3.9.16-eclipse-temurin-17 mvn -B spotless:apply
[INFO] Scanning for projects...
[INFO] 
[INFO] ---------------< io.github.cristianrisueo.adl:processor >---------------
[INFO] Building adl-processor 0.1.0
[INFO]   from pom.xml
[INFO] --------------------------------[ jar ]---------------------------------
[INFO] 
[INFO] --- spotless:3.12.0:apply (default-cli) @ processor ---
[INFO] Spotless.Java is keeping 27 files clean - 0 were changed to be clean, 0 were already clean, 27 were skipped because caching determined they were already clean
[INFO] ------------------------------------------------------------------------
[INFO] BUILD SUCCESS
[INFO] ------------------------------------------------------------------------
[INFO] Total time:  1.157 s
[INFO] Finished at: 2026-12-02T18:32:22Z
[INFO] ------------------------------------------------------------------------
/Library/Developer/CommandLineTools/usr/bin/make --no-print-directory rust-toolchain
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/explorer:/workspace" -v adl-cargo-registry:/usr/local/cargo/registry -v adl-cargo-target:/workspace/target -w /workspace --memory 3g -e CARGO_BUILD_JOBS=4 adl/explorer-toolchain:0.1.0 cargo fmt
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/web:/workspace" -v adl-web-node-modules:/workspace/node_modules -v adl-npm-cache:/root/.npm -w /workspace --memory 1536m node:24.22.3-bookworm-slim sh -c "npm ci --no-audit --no-fund && npm run format"

added 224 packages in 8s

> adl-web@0.1.0 format
> prettier --write .

.prettierrc.json 35ms (unchanged)
eslint.config.js 21ms (unchanged)
index.html 38ms (unchanged)
package.json 4ms (unchanged)
src/api.ts 112ms (unchanged)
src/App.tsx 25ms (unchanged)
src/AssetCard.test.tsx 14ms (unchanged)
src/AssetCard.tsx 16ms (unchanged)
src/AssetPage.test.tsx 17ms (unchanged)
src/AssetPage.tsx 23ms (unchanged)
src/fixtures.ts 3ms (unchanged)
src/HistoryTable.test.tsx 31ms
src/HistoryTable.tsx 17ms (unchanged)
src/main.tsx 2ms (unchanged)
src/StatsPage.tsx 28ms (unchanged)
src/Status.tsx 3ms (unchanged)
src/styles.css 48ms (unchanged)
src/test-setup.ts 2ms (unchanged)
tsconfig.json 2ms (unchanged)
vite.config.ts 3ms (unchanged)
```

### `make test lint`: exit 0

```text
> vitest run


 RUN  v5.1.2 /workspace

 ✓ src/AssetCard.test.tsx (3 tests) 148ms
 ✓ src/HistoryTable.test.tsx (4 tests) 259ms
 ✓ src/AssetPage.test.tsx (4 tests) 226ms

 Test Files  3 passed (3)
      Tests  11 passed (11)
   Start at  18:33:49
   Duration  1.51s (environment 61%, tests 16%, setup 13%, transform 8%, import 1%)

go run github.com/bufbuild/buf/cmd/buf@v1.75.0 lint
buf breaking --against '.git#branch=main'
go run github.com/golangci/golangci-lint/v2/cmd/golangci-lint@v2.15.0 run ./...
0 issues.
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/processor:/workspace" -v adl-maven-repo:/root/.m2 -w /workspace --memory 1536m -e MAVEN_OPTS=-Xmx512m maven:3.9.16-eclipse-temurin-17 mvn -B spotless:check
[INFO] Scanning for projects...
[INFO] 
[INFO] ---------------< io.github.cristianrisueo.adl:processor >---------------
[INFO] Building adl-processor 0.1.0
[INFO]   from pom.xml
[INFO] --------------------------------[ jar ]---------------------------------
[INFO] 
[INFO] --- spotless:3.12.0:check (default-cli) @ processor ---
[INFO] Spotless.Java is keeping 27 files clean - 0 needs changes to be clean, 0 were already clean, 27 were skipped because caching determined they were already clean
[INFO] ------------------------------------------------------------------------
[INFO] BUILD SUCCESS
[INFO] ------------------------------------------------------------------------
[INFO] Total time:  0.915 s
[INFO] Finished at: 2026-12-02T18:34:02Z
[INFO] ------------------------------------------------------------------------
/Library/Developer/CommandLineTools/usr/bin/make --no-print-directory rust-toolchain
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/explorer:/workspace" -v adl-cargo-registry:/usr/local/cargo/registry -v adl-cargo-target:/workspace/target -w /workspace --memory 3g -e CARGO_BUILD_JOBS=4 adl/explorer-toolchain:0.1.0 cargo fmt --check
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/explorer:/workspace" -v adl-cargo-registry:/usr/local/cargo/registry -v adl-cargo-target:/workspace/target -w /workspace --memory 3g -e CARGO_BUILD_JOBS=4 adl/explorer-toolchain:0.1.0 cargo clippy --all-targets --locked -- -D warnings
    Finished `dev` profile [unoptimized + debuginfo] target(s) in 0.28s
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/web:/workspace" -v adl-web-node-modules:/workspace/node_modules -v adl-npm-cache:/root/.npm -w /workspace --memory 1536m node:24.22.3-bookworm-slim sh -c "npm ci --no-audit --no-fund && npm run lint && npm run typecheck"

added 224 packages in 6s

> adl-web@0.1.0 lint
> eslint . && prettier --check .

Checking formatting...
All matched files use Prettier code style!

> adl-web@0.1.0 typecheck
> tsc --noEmit
```

### `make acceptance-gate GATE=<X>`: not run, Stack: no

### `make reconcile`: not run, Stack: no

## e2e on the branch

Not run, no workflow changed.

## Scope

```text
 .claude/settings.json         |   7 +++
 CHANGELOG.md                  |   1 +
 web/src/HistoryTable.test.tsx | 113 ++++++++++++++++++++++++++++++++++++++++++
 web/src/HistoryTable.tsx      |  48 ++++++++++++------
 web/src/styles.css            |   4 ++
 5 files changed, 159 insertions(+), 14 deletions(-)
```

(Plus this `build.md` and the story's `plan.md`, untracked when the stat was taken.)

Tests touched:

- `web/src/HistoryTable.test.tsx` (new): `highlights only the fields that changed from the previous version` (C1), `highlights nothing in the oldest version` (C2), `highlights an owner that becomes unassigned or assigned` (C3), and `highlights nothing for a history of a single version` (guard).

## Changelog

`### Added` under `## [Unreleased]`: "The asset history table highlights, in each version, the fields (site, OS, owner, hostname, kind) that changed from the previous version, including an owner that becomes unassigned or assigned again. Version and Changed at are never highlighted."

## Deviations

- **Resumed session.** A previous `/build 6` stopped after creating the branch and writing `web/src/HistoryTable.test.tsx`, with no commit and no PR (`story.sh state 6` reported `other`: branch without a PR). Cristian chose to resume: the existing test file was adopted as the red step. Its assertions are unchanged; the only change is that Prettier (`make fmt`) wrapped the two long v8/v9 fixture lines.
- **Extra test.** `highlights nothing for a history of a single version` is not one of the plan's three criterion tests. It is a guard, and it passes on the table before the change (it is not part of the red step). The three criterion tests fail on assertions in the red step.
- **`.claude/settings.json` in this PR.** It adds Bash permissions (`docker info`, `docker version`, `tail`, `head`, `tee`, `grep`, `cd`) that are unrelated to the task. Cristian decided, as an exception, that they go in with this task.
- **First `make test lint` run discarded.** It ran in the background while the Stop hook (`.claude/hooks/stop-tests.sh`) ran `make fmt`/`make test COMPONENTS="web"`. Both ran `npm ci` on the shared `adl-web-node-modules` volume at the same time. The web step failed with `npm error ENOTEMPTY ... rmdir '/workspace/node_modules/undici/types'`, and the hook's own run failed with `vitest: not found`. The Go, Java and Rust steps had passed. `make test lint` was rerun in the foreground, alone, and the result above (exit 0) is from that rerun.
- **ANSI colour codes** were stripped from the outputs above. The text is otherwise verbatim.
