# Build: #4 Persist and retry the processor's Maven dependencies in e2e

- **Story:** #3 · **Plan:** `specs/stories/3-maven-cache/plan.md` (T1)
- **Branch:** `feat/3-4-maven-cache` · **Base:** `a464d638846a480c874cab25e3d8b7685e59f0e6`
- **Stack:** yes

## Approved plan

### /build 4 — Persist and retry the processor's Maven dependencies in e2e

Story #3 (chore) · Task T1 · branch `feat/3-4-maven-cache` · mode: new task · base `a464d63` (main = origin/main, e2e on main green) · Stack: yes.

#### Context
Attempt 1 of e2e run 46647129625 failed on a Maven Central 429. Retries already exist; the real gap is that the BuildKit `/root/.m2` cache mount is lost between e2e runs. Fix: persist it in e2e.yml (actions/cache + buildkit-cache-dance), split the processor Dockerfile into resolve + package, and wrap the resolve in an exponential-backoff script. Plan: `specs/stories/3-maven-cache/plan.md` (D1–D8).

#### Verified by (per criterion)
All tests are stdlib-only Go (no YAML dep in go.mod) in new package `infra/buildcheck`, reading files via `../../…` paths.

| Criterion | Test | Asserts |
|---|---|---|
| C1 | `e2e_test.go` `TestE2ERestoresMavenCacheBeforeBuild` | e2e.yml has an `actions/cache` step whose key uses `hashFiles('processor/pom.xml'` and `processor/.mvn/**` plus `restore-keys`; a `reproducible-containers/buildkit-cache-dance` step whose cache-map targets `/root/.m2`; both appear before the `make build` step. |
| C1 (live) | e2e dispatch run 2 on the branch | zero `Downloading from central` lines in the whole processor image build log; run id and grep result in build.md. |
| C2 | `retry_test.go` `TestMvnRetryRetriesWithBackoff` | fake `mvn` and fake `sleep` on PATH; `mvn` fails N−1 times then succeeds → script exits 0 after exactly N attempts; recorded sleeps are strictly growing (exponential, delays set by env so the test is instant). |
| C2 | `retry_test.go` `TestMvnRetryGivesUpAfterLastAttempt` | `mvn` always fails → non-zero exit after exactly MAX attempts, no sleep after the last one. |
| C2 | `dockerfile_test.go` `TestDockerfileResolvesThroughRetry` | resolve `RUN` goes through `mvn-retry.sh`, uses full plugin coordinates (`group:artifact:version:goal`, no `dependency:` prefix), and comes after `COPY pom.xml` and before `COPY src`; the package step stays after `COPY src`. |
| C2 | `dockerfile_test.go` `TestMavenConfigRetries5xx` | `maven.config` `serviceUnavailable` includes 429, 500, 502, 503, 504 (and keeps count/interval lines). |
| C3 | baseline + after, numbers in build.md | `time make build` warm and after a src-only change, measured on `main` **before any edit** (right after `git switch -c`, stack down); then again on the branch. Pass: warm not slower; src-only ≤ 110% of baseline. |
| C4 | ci.yml green on the PR + e2e dispatch runs 1 and 2 green | `make build`, `make up`, `make acceptance`. |
| C5 | `git diff main -- docker-compose.yml` empty; `make acceptance` (38 cases) and `make reconcile` pass | |

Red: the test files are created together with a stub `processor/mvn-retry.sh` that runs nothing and exits non-zero. Everything compiles, and each test fails on its assertions: the stub makes no attempts and no sleeps, and the Dockerfile, maven.config and e2e.yml do not have the new content yet.

#### Files I will touch (inside the T1 scope only)
- `processor/Dockerfile` — build stage: `COPY .mvn`, `COPY pom.xml`, `COPY --chmod=0755 mvn-retry.sh`, resolve `RUN --mount=type=cache,target=/root/.m2 mvn-retry.sh mvn -B -q <full-coordinates>:go-offline`, then `COPY src` and the unchanged `mvn -B -q -DskipTests package` (no `-o`, per D2). Comment updated.
- `processor/mvn-retry.sh` (new) — `mvn-retry.sh <cmd…>`; env `MVN_RETRY_ATTEMPTS` (default 4), `MVN_RETRY_DELAY` (initial s, default 15, doubles), `MVN_RETRY_MAX_DELAY` cap; header documents the worst-case time; never retries after the last attempt.
- `processor/.mvn/maven.config` — `serviceUnavailable=429,500,502,503,504`.
- `.github/workflows/e2e.yml` — after setup-go, before `make build`: `actions/cache@v6.1.0` (path `maven-cache`, key on `processor/pom.xml` + `processor/.mvn/**`, restore-keys prefix) and `reproducible-containers/buildkit-cache-dance@v3.4.0` (cache-map `maven-cache` → `/root/.m2`); header comment updated.
- `Makefile` — add `infra` to `GO_UNIT`.
- `infra/buildcheck/{retry,dockerfile,e2e}_test.go` (new).
- `CHANGELOG.md` — `### Changed` entry under Unreleased (e2e persists and retries Maven dependencies).
- `specs/stories/3-maven-cache/tasks/4-maven-cache/build.md` and `specs/stories/3-maven-cache/plan.md` (first task).

Not touched: `docker-compose.yml`, ci.yml, dependency versions, Cargo/npm, README, `specs/system-spec.md` (`/ship` only).

#### Staying inside the scope
`git diff main --stat` is checked against the list above before commit. If `go-offline` or cache-dance cannot meet C1 inside this scope, I stop and report (plan Risks: try `builder: default` once; if that also fails, stop, no silent builder switch).

#### Open decisions I resolve with evidence during the build (per D4)
- Exact goal and plugin version for the resolve step (`maven-dependency-plugin` `go-offline` vs a package run on the pom only): proven by the run-2 e2e log (zero Central downloads across both steps).
- Pinned action versions: `actions/cache` v6.1.0 and cache-dance v3.4.0 (latest releases today); to be confirmed when writing the workflow.

#### Gates (step 7)
`make ps` (stack is down: all containers exited) → `make fmt` → `make test lint` (full, no COMPONENTS) → `make build`, `make up`, `make acceptance`, `make reconcile` → CI: push, ci.yml green, then `gh workflow run e2e.yml --ref feat/3-4-maven-cache` twice (run 1 saves the cache, run 2 must restore it). Dispatching e2e is an outward-facing action on the branch the plan (D6) already prescribes; I will not run `make clean` (Cristian only).

#### Sequence after approval
1. `git switch -c feat/3-4-maven-cache`; baseline `time make build` (warm; then src-only touch) with no edits.
2. Red → green → gates → changelog → `build.md` → commit → push → PR (`chore(processor): …`, `Closes #4`, `Story: #3`).
3. Dispatch e2e runs 1 and 2 on the pushed branch. Record their run ids and the grep result in `build.md` with a follow-up commit on the same branch (they can only run after the push). Then `Next: /clear, then /audit <pr>`.

After approval: continue /build 4 from step 4 of .claude/skills/build/SKILL.md

## Red

Command: `make test COMPONENTS="infra"` (exit 2)

```text
go test ./infra/...
--- FAIL: TestDockerfileResolvesThroughRetry (0.00s)
    dockerfile_test.go:84: no RUN in the build stage goes through mvn-retry.sh:
        FROM maven:3.9.16-eclipse-temurin-17 AS build
        WORKDIR /workspace
        COPY .mvn ./.mvn
        COPY pom.xml .
        COPY src ./src
        RUN --mount=type=cache,target=/root/.m2 mvn -B -q -DskipTests package
--- FAIL: TestMavenConfigRetries5xx (0.00s)
    dockerfile_test.go:138: aether.connector.http.retryHandler.serviceUnavailable = "", missing 429
    dockerfile_test.go:138: aether.connector.http.retryHandler.serviceUnavailable = "", missing 500
    dockerfile_test.go:138: aether.connector.http.retryHandler.serviceUnavailable = "", missing 502
    dockerfile_test.go:138: aether.connector.http.retryHandler.serviceUnavailable = "", missing 503
    dockerfile_test.go:138: aether.connector.http.retryHandler.serviceUnavailable = "", missing 504
--- FAIL: TestE2ERestoresMavenCacheBeforeBuild (0.00s)
    e2e_test.go:57: e2e.yml has no actions/cache step to restore the Maven repository
--- FAIL: TestMvnRetryRetriesWithBackoff (0.01s)
    retry_test.go:102: exit code = 1, want 0 once mvn succeeds
    retry_test.go:105: mvn ran 0 times, want 4 (three failures, then success)
--- FAIL: TestMvnRetryGivesUpAfterLastAttempt (0.01s)
    retry_test.go:130: exit code = 1, want mvn's own exit code (7) after the last attempt
    retry_test.go:133: mvn ran 0 times, want exactly MVN_RETRY_ATTEMPTS (3)
    retry_test.go:136: slept 0 times ([]), want 2: never after the last attempt
FAIL
FAIL	github.com/cristianrisueo/asset-discovery-lab/infra/buildcheck	0.524s
FAIL
make: *** [test] Error 1
```

## Green

Command: `make test COMPONENTS="infra"` (exit 0; run after `go clean -testcache`, on the final code)

```text
go test ./infra/...
ok  	github.com/cristianrisueo/asset-discovery-lab/infra/buildcheck	3.405s
```

## Gates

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
[INFO] Total time:  0.848 s
[INFO] Finished at: 2026-12-01T19:20:23Z
[INFO] ------------------------------------------------------------------------
/Library/Developer/CommandLineTools/usr/bin/make --no-print-directory rust-toolchain
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/explorer:/workspace" -v adl-cargo-registry:/usr/local/cargo/registry -v adl-cargo-target:/workspace/target -w /workspace --memory 3g -e CARGO_BUILD_JOBS=4 adl/explorer-toolchain:0.1.0 cargo fmt
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/web:/workspace" -v adl-web-node-modules:/workspace/node_modules -v adl-npm-cache:/root/.npm -w /workspace --memory 1536m node:24.22.3-bookworm-slim sh -c "npm ci --no-audit --no-fund && npm run format"

added 224 packages in 8s

> adl-web@0.1.0 format
> prettier --write .

.prettierrc.json 44ms (unchanged)
eslint.config.js 23ms (unchanged)
index.html 41ms (unchanged)
package.json 7ms (unchanged)
src/api.ts 139ms (unchanged)
src/App.tsx 28ms (unchanged)
src/AssetCard.test.tsx 14ms (unchanged)
src/AssetCard.tsx 18ms (unchanged)
src/AssetPage.test.tsx 97ms (unchanged)
src/AssetPage.tsx 30ms (unchanged)
src/fixtures.ts 6ms (unchanged)
src/HistoryTable.tsx 17ms (unchanged)
src/main.tsx 3ms (unchanged)
src/StatsPage.tsx 42ms (unchanged)
src/Status.tsx 4ms (unchanged)
src/styles.css 70ms (unchanged)
src/test-setup.ts 5ms (unchanged)
tsconfig.json 5ms (unchanged)
vite.config.ts 5ms (unchanged)
```

### `make test lint`: exit 0

```text


 RUN  v5.1.2 /workspace

 ✓ src/AssetCard.test.tsx (3 tests) 409ms
   ✓ AssetCard (3)
     ✓ renders every field of the asset from a fixture 380ms
 ✓ src/AssetPage.test.tsx (4 tests) 378ms

 Test Files  2 passed (2)
      Tests  7 passed (7)
   Start at  19:21:00
   Duration  4.60s (environment 65%, transform 16%, tests 9%, setup 9%, import 1%)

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
[INFO] Total time:  0.835 s
[INFO] Finished at: 2026-12-01T19:21:18Z
[INFO] ------------------------------------------------------------------------
/Library/Developer/CommandLineTools/usr/bin/make --no-print-directory rust-toolchain
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/explorer:/workspace" -v adl-cargo-registry:/usr/local/cargo/registry -v adl-cargo-target:/workspace/target -w /workspace --memory 3g -e CARGO_BUILD_JOBS=4 adl/explorer-toolchain:0.1.0 cargo fmt --check
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/explorer:/workspace" -v adl-cargo-registry:/usr/local/cargo/registry -v adl-cargo-target:/workspace/target -w /workspace --memory 3g -e CARGO_BUILD_JOBS=4 adl/explorer-toolchain:0.1.0 cargo clippy --all-targets --locked -- -D warnings
    Finished `dev` profile [unoptimized + debuginfo] target(s) in 0.91s
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/web:/workspace" -v adl-web-node-modules:/workspace/node_modules -v adl-npm-cache:/root/.npm -w /workspace --memory 1536m node:24.22.3-bookworm-slim sh -c "npm ci --no-audit --no-fund && npm run lint && npm run typecheck"

added 224 packages in 8s

> adl-web@0.1.0 lint
> eslint . && prettier --check .

Checking formatting...
All matched files use Prettier code style!

> adl-web@0.1.0 typecheck
> tsc --noEmit
```

### `make build`: exit 0, then `make up`: exit 0

The stack was created after `make clean` (run by Cristian), with the lake (`make up`).

```text
iceberg-rest              healthy                yes
kafka                     healthy                yes
kafka-init                completed              yes
rustfs                    healthy                yes
rustfs-init               completed              yes
web                       healthy                yes
doris-be (SHOW BACKENDS)  172.30.0.3 alive=true  yes
flink job adl-processor   not submitted          no
2026-12-01T19:37:42Z
COMPONENT                 STATUS                 READY
adapter                   healthy                yes
datacore                  healthy                yes
doris-be                  healthy                yes
doris-fe                  healthy                yes
doris-init                completed              yes
doris-init-lake           completed              yes
dragonfly                 healthy                yes
explorer                  healthy                yes
flink-job                 running                no
flink-jobmanager          healthy                yes
flink-taskmanager         running                yes
iceberg-rest              healthy                yes
kafka                     healthy                yes
kafka-init                completed              yes
rustfs                    healthy                yes
rustfs-init               completed              yes
web                       healthy                yes
doris-be (SHOW BACKENDS)  172.30.0.3 alive=true  yes
flink job adl-processor   RUNNING                yes
COMPONENT                 STATUS                 READY
adapter                   healthy                yes
datacore                  healthy                yes
doris-be                  healthy                yes
doris-fe                  healthy                yes
doris-init                completed              yes
doris-init-lake           completed              yes
dragonfly                 healthy                yes
explorer                  healthy                yes
flink-job                 completed              yes
flink-jobmanager          healthy                yes
flink-taskmanager         running                yes
iceberg-rest              healthy                yes
kafka                     healthy                yes
kafka-init                completed              yes
rustfs                    healthy                yes
rustfs-init               completed              yes
web                       healthy                yes
doris-be (SHOW BACKENDS)  172.30.0.3 alive=true  yes
flink job adl-processor   RUNNING                yes
wait: ready
```

### `make acceptance`: exit 0

38 passed, 0 failed, 0 skipped.

```text
--- PASS: TestGateC_04_NoDuplicatesInLake (3.64s)
=== RUN   TestGateC_05_LakeReconciled
    reconcile.go:406: reconcile attempt 1: 37 differences
    reconcile.go:406: reconcile attempt 2: 37 differences
--- PASS: TestGateC_05_LakeReconciled (7.39s)
=== RUN   TestGateD_01_AssetEndpoint
--- PASS: TestGateD_01_AssetEndpoint (8.33s)
=== RUN   TestGateD_02_ErrorsAndValidation
--- PASS: TestGateD_02_ErrorsAndValidation (0.12s)
=== RUN   TestGateD_03_HistoryEndpoint
--- PASS: TestGateD_03_HistoryEndpoint (19.72s)
=== RUN   TestGateD_04_ListEndpoint
    reconcile.go:406: reconcile attempt 1: 14 differences
    reconcile.go:406: reconcile attempt 2: 14 differences
    reconcile.go:406: reconcile attempt 3: 14 differences
    reconcile.go:406: reconcile attempt 4: 14 differences
    reconcile.go:406: reconcile attempt 5: 14 differences
--- PASS: TestGateD_04_ListEndpoint (11.44s)
=== RUN   TestGateD_05_StatsEndpoints
--- PASS: TestGateD_05_StatsEndpoints (1.60s)
=== RUN   TestGateD_06_FlightSqlTransport
--- PASS: TestGateD_06_FlightSqlTransport (0.04s)
=== RUN   TestGateD_07_WebServes
--- PASS: TestGateD_07_WebServes (0.43s)
=== RUN   TestGateD_08_HealthEndpoints
--- PASS: TestGateD_08_HealthEndpoints (0.03s)
=== RUN   TestGateE_01_ChaosSoak
    gate_e_test.go:33: chaos soak: 180 s at 20 changes per second
    reconcile.go:406: reconcile attempt 1: 172 differences
    reconcile.go:406: reconcile attempt 2: 172 differences
    reconcile.go:406: reconcile attempt 3: 71 differences
--- PASS: TestGateE_01_ChaosSoak (189.23s)
=== RUN   TestGateE_02_KillAdapterMidBurst
--- PASS: TestGateE_02_KillAdapterMidBurst (43.66s)
=== RUN   TestGateE_03_KillTaskManagerMidBurst
--- PASS: TestGateE_03_KillTaskManagerMidBurst (35.20s)
=== RUN   TestGateE_04_GracefulRestart
    reconcile.go:406: reconcile attempt 1: 34 differences
    reconcile.go:406: reconcile attempt 2: 34 differences
    reconcile.go:406: reconcile attempt 3: 34 differences
    reconcile.go:406: reconcile attempt 4: 33 differences
--- PASS: TestGateE_04_GracefulRestart (166.06s)
=== RUN   TestGateE_05_CacheDown
--- PASS: TestGateE_05_CacheDown (9.41s)
=== RUN   TestGateE_06_DatacoreRestart
    reconcile.go:406: reconcile attempt 1: 8 differences
    reconcile.go:406: reconcile attempt 2: 8 differences
--- PASS: TestGateE_06_DatacoreRestart (20.79s)
PASS
ok  	github.com/cristianrisueo/asset-discovery-lab/acceptance	874.854s
```

### `make reconcile`: exit 0

```text
go run ./adlctl reconcile --timeout 3m
reconcile attempt 1: 62 differences
reconcile attempt 2: 62 differences
reconcile: PASS (checked assets=3018 groups=11 lake_assets=3018 users=303)
  missing_in_doris                 0
  extra_in_doris                   0
  doris_behind                     0
  doris_ahead                      0
  same_version_different_fields    0
  missing_in_lake                  0
  lake_behind                      0
  lake_ahead                       0
  lake_duplicate_id_version        0
```

### C3: local `make build` time (reference machine: 12 CPUs, 11.6 GiB for Docker)

Measured with `time make build`, stack down. The baseline was taken on the branch right after `git switch -c`, before any edit (code = `main` at the base SHA), after one untimed warm-up build. The src-only change was the same line (`// c3-baseline-src-change`) appended to `processor/src/main/java/io/github/cristianrisueo/adl/processor/JobOptions.java` and reverted with `git checkout` after each measurement.

| Measurement | Baseline (main) | Branch | Limit | Result |
|---|---|---|---|---|
| Warm (nothing changed) | 3.868 s | 2.938 s | not slower than baseline | pass |
| After a src-only change | 37.029 s | 34.908 s | ≤ 110% of baseline (40.73 s) | pass (94%) |

In the branch's src-only build the resolve step is `#35 CACHED` and the log has 0 `Downloading from` lines.

### e2e dispatch runs on the task branch (C1, C4)

Dispatched with `gh workflow run e2e.yml --ref feat/3-4-maven-cache` after the push of `4d332b6`; added in a follow-up commit, since they can only run once the branch is pushed. Logs fetched with `gh run view <id> --log`.

| Run | Id | Conclusion | Maven cache | `grep -c 'Downloading from central'` (whole run log) |
|---|---|---|---|---|
| 1 | [46731679239](https://github.com/cristianrisueo/asset-discovery-lab/actions/runs/46731679239) | success (`make build`, `make up`, `make acceptance` green) | `Cache not found for input keys: maven-Linux-eb70ebdf…`; post step saved `maven-Linux-eb70ebdf3a2863385f4d70940be7815add53d214b16980df75da555377410a21` (458,002,270 bytes) | 1254 |
| 2 | [46737306638](https://github.com/cristianrisueo/asset-discovery-lab/actions/runs/46737306638) | success (`make build`, `make up`, `make acceptance` green) | `Cache restored from key: maven-Linux-eb70ebdf3a2863385f4d70940be7815add53d214b16980df75da555377410a21` | **0** (`Downloaded from`: 0) |

Run 2's log does hold the processor build output, so the zero is not an empty log: both Maven steps ran (neither is `CACHED`) and printed in full, with no clipped-log notice:

```text
#92 [flink-job build 6/8] RUN --mount=type=cache,target=/root/.m2     mvn-retry.sh mvn -B       org.apache.maven.plugins:maven-dependency-plugin:3.11
#92 2.825 [INFO] Building adl-processor 0.1.0
#92 9.823 [INFO] BUILD SUCCESS
#94 [flink-job build 8/8] RUN --mount=type=cache,target=/root/.m2 mvn -B -DskipTests package
#94 3.503 [INFO] Building adl-processor 0.1.0
#94 50.18 [INFO] Replacing original artifact with shaded artifact.
#94 50.19 [INFO] BUILD SUCCESS
```

buildkit-cache-dance worked with the default `docker` driver, without the `builder` input (plan Risks).

ci.yml on the PR: every job green, on the push run [46731628883](https://github.com/cristianrisueo/asset-discovery-lab/actions/runs/46731628883) and the pull_request run [46731664128](https://github.com/cristianrisueo/asset-discovery-lab/actions/runs/46731664128), `image flink-job` included.

### C5

`git diff main -- docker-compose.yml`: empty (0 lines). `make acceptance` and `make reconcile` pass (above).

## Scope

```text
 .github/workflows/e2e.yml           |  22 ++++++
 CHANGELOG.md                        |   5 ++
 Makefile                            |   2 +-
 infra/buildcheck/dockerfile_test.go | 141 ++++++++++++++++++++++++++++++++++++
 infra/buildcheck/e2e_test.go        |  76 +++++++++++++++++++
 infra/buildcheck/retry_test.go      | 138 +++++++++++++++++++++++++++++++++++
 processor/.mvn/maven.config         |   1 +
 processor/Dockerfile                |  20 ++++-
 processor/mvn-retry.sh              |  47 ++++++++++++
 9 files changed, 448 insertions(+), 4 deletions(-)
```

(Plus this `build.md` and `specs/stories/3-maven-cache/plan.md`, which enters git with this first task.)

Tests touched:

- `infra/buildcheck/retry_test.go`: `TestMvnRetryRetriesWithBackoff`, `TestMvnRetryGivesUpAfterLastAttempt` (new).
- `infra/buildcheck/dockerfile_test.go`: `TestDockerfileResolvesThroughRetry`, `TestMavenConfigRetries5xx` (new).
- `infra/buildcheck/e2e_test.go`: `TestE2ERestoresMavenCacheBeforeBuild` (new).
- No existing test changed; the 38 acceptance cases are untouched.

## Changelog

`CHANGELOG.md`, `## [Unreleased]` → `### Changed`:

- `e2e.yml` keeps the processor's Maven repository between runs, so a run whose `processor/pom.xml` has not changed downloads nothing from Maven Central.
- The processor image resolves its Maven dependencies in a separate step, before copying the sources, and retries it with exponential backoff (`processor/mvn-retry.sh`) on timeouts and lasting rate limits. Maven itself now also backs off on HTTP 500, 502 and 504, besides 429 and 503.

## Deviations

1. **Resolve goal: `resolve` + `resolve-plugins`, not `go-offline`** (the open decision D4 left to `/build`). Locally, with an empty `.m2`, `org.apache.maven.plugins:maven-dependency-plugin:3.11.0:go-offline` followed by `mvn -B -o -DskipTests package` failed: `Could not resolve dependencies ... com.fasterxml.jackson.core:jackson-core:jar:2.18.2 ... has not been downloaded from it before`. go-offline mediates versions on its own (it fetched jackson-core 2.23.0, Maven's build picks 2.18.2). With `…:3.11.0:resolve …:3.11.0:resolve-plugins`, the same offline package ended in `BUILD SUCCESS`. Both goals keep full coordinates, as D4 requires.
2. **`-q` removed from both Maven steps.** The approved plan kept the package step "unchanged" with `-q`. Quiet mode hides the `Downloading from central` lines, so C1's grep of the e2e log would pass trivially. Without `-q` the transfer lines show in the plain build log (the branch's first local build showed 743 of them, for the new dependency plugin).
3. **`make test lint` was red once.** golangci-lint (staticcheck QF1001, De Morgan) flagged `infra/buildcheck/dockerfile_test.go:86` and `infra/buildcheck/e2e_test.go:72`. Both conditions were rewritten with the same meaning, and every gate was rerun; the results above are from the rerun.
4. **First stack run was invalid.** The first `make up` reused containers and volumes from a run five days old (no `make clean` since). `flink-job` restored savepoint `savepoint-c876fb-6b1cd69bb9be` (run id 20261126142307), whose pre-committed Doris transactions Doris had expired (`transaction [1043] not found`); the job restarted in a loop and `TestGateB_01_SeedInDoris` failed with 1036 `doris_behind`. The run was stopped, Cristian ran `make clean`, and the gates above come from the clean stack.
