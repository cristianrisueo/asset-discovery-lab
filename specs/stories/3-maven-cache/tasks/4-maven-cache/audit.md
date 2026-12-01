<!-- harness:audit -->
## Audit: APPROVED

### Round 1

- **PR:** #5 · **Task:** #4 · **Branch:** `feat/3-4-maven-cache`
- **Audited commit:** `e6812836f789c7231dc03755d70888b410b1040e`
- **Date:** 2026-12-01

#### Gates

The stack was down at the start (`make ps`: every container exited), so no `make down` was needed. `make lint` and `make test` ran in full, without COMPONENTS, after `go clean -testcache`.

##### `make lint`: exit 0

```text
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
[INFO] Total time:  1.031 s
[INFO] Finished at: 2026-12-01T22:08:29Z
[INFO] ------------------------------------------------------------------------
/Library/Developer/CommandLineTools/usr/bin/make --no-print-directory rust-toolchain
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/explorer:/workspace" -v adl-cargo-registry:/usr/local/cargo/registry -v adl-cargo-target:/workspace/target -w /workspace --memory 3g -e CARGO_BUILD_JOBS=4 adl/explorer-toolchain:0.1.0 cargo fmt --check
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/explorer:/workspace" -v adl-cargo-registry:/usr/local/cargo/registry -v adl-cargo-target:/workspace/target -w /workspace --memory 3g -e CARGO_BUILD_JOBS=4 adl/explorer-toolchain:0.1.0 cargo clippy --all-targets --locked -- -D warnings
    Finished `dev` profile [unoptimized + debuginfo] target(s) in 1.20s
docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/web:/workspace" -v adl-web-node-modules:/workspace/node_modules -v adl-npm-cache:/root/.npm -w /workspace --memory 1536m node:24.22.3-bookworm-slim sh -c "npm ci --no-audit --no-fund && npm run lint && npm run typecheck"

added 224 packages in 16s

> adl-web@0.1.0 lint
> eslint . && prettier --check .

Checking formatting...
All matched files use Prettier code style!

> adl-web@0.1.0 typecheck
> tsc --noEmit
```

##### `make test`: exit 0

```text
test validate::tests::filters ... ok
test flight::tests::locations_are_translated ... ok
test health::tests::closed_port_fails ... ok
test sql::tests::statements_match_the_spec ... ok
test validate::tests::asset_ids ... ok
test validate::tests::list_params ... ok
test error::tests::grpc_status_classification ... ok
test validate::tests::minutes_param ... ok
test health::tests::status_lines ... ok

test result: ok. 24 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.01s

docker run --rm -v "/Users/cristianrisuenoceledonio/Desktop/asset-discovery-lab/web:/workspace" -v adl-web-node-modules:/workspace/node_modules -v adl-npm-cache:/root/.npm -w /workspace --memory 1536m node:24.22.3-bookworm-slim sh -c "npm ci --no-audit --no-fund && npm test"

added 224 packages in 6s

> adl-web@0.1.0 test
> vitest run


 RUN  v5.1.2 /workspace

 ✓ src/AssetCard.test.tsx (3 tests) 104ms
 ✓ src/AssetPage.test.tsx (4 tests) 296ms

 Test Files  2 passed (2)
      Tests  7 passed (7)
   Start at  22:09:50
   Duration  1.33s (environment 52%, tests 19%, transform 14%, setup 14%, import 1%)
```

The same `make test` log holds `ok  github.com/cristianrisueo/asset-discovery-lab/infra/buildcheck  7.008s`. The new tests, by name (`go test -count=1 -v ./infra/...`):

```text
--- PASS: TestDockerfileResolvesThroughRetry (0.00s)
--- PASS: TestMavenConfigRetries5xx (0.00s)
--- PASS: TestE2ERestoresMavenCacheBeforeBuild (0.00s)
--- PASS: TestMvnRetryRetriesWithBackoff (0.54s)
--- PASS: TestMvnRetryGivesUpAfterLastAttempt (0.51s)
ok  	github.com/cristianrisueo/asset-discovery-lab/infra/buildcheck	1.309s
```

##### `make build` (timed): exit 0

```text
#106 [adapter] resolving provenance for metadata file
#106 DONE 0.0s

#107 [datacore] resolving provenance for metadata file
#107 DONE 0.0s
 Image adl/adapter:0.1.0 Built 
 Image adl/doris-be:0.1.0 Built 
 Image adl/processor:0.1.0 Built 
 Image adl/flink:0.1.0 Built 
 Image adl/datacore:0.1.0 Built 
 Image adl/doris-fe:0.1.0 Built 
 Image adl/flink:0.1.0 Built 
 Image adl/web:0.1.0 Built 
 Image adl/explorer:0.1.0 Built 
make build  0.73s user 0.84s system 48% cpu 3.260 total
```

##### `make up`: exit 0

`make up` (lake enabled) reused the containers and volumes of the stack created after Cristian's `make clean` earlier on 2026-12-01, during `/build`. `make up-core` has not run since.

```text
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

##### `make acceptance`: exit 0

38 passed, 0 failed, 0 skipped.

```text
=== RUN   TestGateE_01_ChaosSoak
    gate_e_test.go:33: chaos soak: 180 s at 20 changes per second
    reconcile.go:406: reconcile attempt 1: 99 differences
    reconcile.go:406: reconcile attempt 2: 99 differences
    reconcile.go:406: reconcile attempt 3: 99 differences
--- PASS: TestGateE_01_ChaosSoak (191.91s)
=== RUN   TestGateE_02_KillAdapterMidBurst
--- PASS: TestGateE_02_KillAdapterMidBurst (50.08s)
=== RUN   TestGateE_03_KillTaskManagerMidBurst
    reconcile.go:406: reconcile attempt 1: 1438 differences
    reconcile.go:406: reconcile attempt 2: 1438 differences
    reconcile.go:406: reconcile attempt 3: 1438 differences
    reconcile.go:406: reconcile attempt 4: 1438 differences
    reconcile.go:406: reconcile attempt 5: 1438 differences
    reconcile.go:406: reconcile attempt 6: 1438 differences
    reconcile.go:406: reconcile attempt 7: 1438 differences
--- PASS: TestGateE_03_KillTaskManagerMidBurst (61.34s)
=== RUN   TestGateE_04_GracefulRestart
    reconcile.go:406: reconcile attempt 1: 19 differences
    reconcile.go:406: reconcile attempt 2: 19 differences
    reconcile.go:406: reconcile attempt 3: 19 differences
    reconcile.go:406: reconcile attempt 4: 19 differences
--- PASS: TestGateE_04_GracefulRestart (189.70s)
=== RUN   TestGateE_05_CacheDown
--- PASS: TestGateE_05_CacheDown (10.24s)
=== RUN   TestGateE_06_DatacoreRestart
    reconcile.go:406: reconcile attempt 1: 35 differences
--- PASS: TestGateE_06_DatacoreRestart (35.68s)
PASS
ok  	github.com/cristianrisueo/asset-discovery-lab/acceptance	964.491s
```

##### `make reconcile`: exit 0

```text
go run ./adlctl reconcile --timeout 3m
reconcile attempt 1: 170 differences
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

#### Evidence matrix

C3, C4 and C5 have no unit test by design of the plan. For them, "Proven" means that this audit reproduced the evidence the plan names under **Verified by**.

| Criterion | Verified by | State | Evidence |
|---|---|---|---|
| C1 Unchanged pom → dependencies come from a cache, not Central | `infra/buildcheck/e2e_test.go`: `TestE2ERestoresMavenCacheBeforeBuild`; e2e dispatch run 2 | Proven | `--- PASS: TestE2ERestoresMavenCacheBeforeBuild`; red in build.md: `e2e_test.go:57: e2e.yml has no actions/cache step…`. Live, from `gh run view <id> --log`: run 1 [46731679239](https://github.com/cristianrisueo/asset-discovery-lab/actions/runs/46731679239) `Cache not found for input keys: maven-Linux-eb70ebdf…`, 1254 `Downloading from central`, `Cache saved with key: maven-Linux-eb70ebdf…`. Run 2 [46737306638](https://github.com/cristianrisueo/asset-discovery-lab/actions/runs/46737306638) `Cache restored from key: maven-Linux-eb70ebdf…`, `grep -c 'Downloading from central'` = 0 and `Downloaded from` = 0 over the whole log (3696 lines). Both Maven steps ran (`#92 [flink-job build 6/8] RUN … mvn-retry.sh mvn -B …resolve …resolve-plugins`, `#94 [flink-job build 8/8] RUN … mvn -B -DskipTests package`) with 2 `BUILD SUCCESS`. |
| C2 Transient 429/5xx/timeout is retried with backoff | `infra/buildcheck/retry_test.go`: `TestMvnRetryRetriesWithBackoff`, `TestMvnRetryGivesUpAfterLastAttempt`; `infra/buildcheck/dockerfile_test.go`: `TestDockerfileResolvesThroughRetry`, `TestMavenConfigRetries5xx` | Proven | All four `--- PASS` (above). Red in build.md on assertions: `retry_test.go:105: mvn ran 0 times, want 4`, `retry_test.go:136: slept 0 times ([]), want 2`, `dockerfile_test.go:84: no RUN in the build stage goes through mvn-retry.sh`, `dockerfile_test.go:138: …serviceUnavailable = "", missing 500`. |
| C3 Local `make build` behaves as before and is not slower | Baseline on main before edits: warm not slower; src-only change ≤ 110% | Claimed only (src-only half) | Warm reproduced: `make build … 3.260 total` vs baseline 3.868 s (pass). The src-only rebuild (34.908 s vs 37.029 s, limit 40.73 s) appears only in build.md. Reproducing it needs an edit to `processor/src/`, which a read-only audit cannot make. Cristian decided on 2026-12-01 that this half does not block (see Observations). |
| C4 ci.yml passes; e2e passes | ci.yml green on the PR; e2e dispatch runs 1 and 2 green | Proven | `gh pr checks 5`: every job `pass` on the push run [46741728503](https://github.com/cristianrisueo/asset-discovery-lab/actions/runs/46741728503) and the pull_request run [46741744223](https://github.com/cristianrisueo/asset-discovery-lab/actions/runs/46741744223) (go, java, rust, web and the 9 image jobs, `image flink-job` included). Both e2e runs: `completed success workflow_dispatch feat/3-4-maven-cache 4d332b6…`. `git diff --stat 4d332b6 e681283` touches only build.md. |
| C5 No new containers; within 11.5 GiB | `git diff main -- docker-compose.yml` empty; acceptance and reconcile pass | Proven | `docker-compose.yml` is not in `git diff --name-only main...HEAD`; `make acceptance` 38/0/0 and `make reconcile: PASS` (above). |

#### Blocking findings

None.

Harness rules checked: the whole diff is inside the T1 scope of `plan.md`. No file under `acceptance/`, `gen/go/`, `processor/src/generated/`, `docs/development/` or `docker-compose.yml` is touched. The branch has two commits by the author, only on `feat/3-4-maven-cache` (`main` is still `a464d63`). `CHANGELOG.md` has two `### Changed` entries under `## [Unreleased]` that describe the change.

#### Observations

- **C3 is approved with half of its evidence claimed only, by Cristian's decision.** It is low risk: the resolve `RUN` sits before `COPY src ./src` in `processor/Dockerfile`, so a src-only change cannot invalidate that layer, and build.md's src-only build shows the resolve step `#35 CACHED`. Lesson for future plans: a performance criterion that needs a source edit cannot be re-measured by `/audit`, because the audit guard allows no writes besides `audit.md`.
- **Two deviations in build.md are justified and stay inside D4:** `resolve` + `resolve-plugins` instead of `go-offline` (go-offline mediates versions on its own and missed `jackson-core 2.18.2`), and `-q` dropped from both Maven steps so the C1 grep is meaningful. Dropping `-q` makes the local and CI build logs longer.
- `workflowSteps` in `infra/buildcheck/e2e_test.go` assumes a single job. If e2e.yml gains a second job, steps from both jobs fall into one list and the order check could compare steps across jobs.
- `TestDockerfileResolvesThroughRetry` finds the package step as any build-stage `RUN` that contains ` package`. That is fine today, but brittle if a later step mentions the word.
- The `infra/buildcheck` tests need `bash` on `PATH`. It is present on macOS and on the ubuntu runners.
- Each pom change creates a new ~458 MB `maven-Linux-*` cache entry. Branch runs also save entries. GitHub's LRU eviction handles the 10 GB quota (a plan Risk).
- The e2e dispatch runs ran on `4d332b6`. The audited HEAD `e681283` adds only their record to build.md, so they apply to this code.
