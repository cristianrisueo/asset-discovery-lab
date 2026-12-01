# Plan: #3 Make the e2e build resilient to Maven Central rate limits

- **Story:** #3 (https://github.com/cristianrisueo/asset-discovery-lab/issues/3), type `chore`
- **Folder:** `specs/stories/3-maven-cache/`
- **Planned:** 2026-12-01, on `main` at `a464d63`

## Problem

Attempt 1 of e2e run 46647129625 (2026-12-01) failed in `make build`: Maven Central answered `429 Too Many Requests` for `org.junit:junit-bom:5.14.4`, and attempt 2 passed. Retries already exist. `processor/.mvn/maven.config` retries 429/503 10 times with linear backoff (10 + 20 + … + 100 s = 550 s), and the step died at 554.2 s, so Central kept rate-limiting for about 9 minutes. The real gap is that the BuildKit cache mount for `/root/.m2` is lost between GitHub Actions runs. Every e2e run downloads every dependency again, and timeouts and 5xx other than 503 are not retried at all. A red e2e on main blocks `/build`, so these false alarms block all work.

## Decisions

| # | Decision | Why | Source |
|---|---|---|---|
| D1 | Persist the `/root/.m2` cache mount between e2e runs. `actions/cache` restores it (key `hashFiles('processor/pom.xml','processor/.mvn/**')`, with a restore-keys prefix fallback). `reproducible-containers/buildkit-cache-dance` v3 then injects it (`cache-map` → target `/root/.m2`) before `make build`. Its post step extracts the mount again so the cache can be saved. | This is the workaround in Docker's GitHub Actions cache docs. The builder does not change (default `docker` driver), so images need no loading and no extra disk. Only e2e.yml changes. After a pom change, the prefix fallback still restores most dependencies. | Interview; Docker docs, "Cache management with GitHub Actions" |
| D2 | Split the build stage of `processor/Dockerfile`. Step 1 copies `.mvn` and `pom.xml` and resolves dependencies through the new `processor/mvn-retry.sh`. The script retries the whole command with exponential backoff, at least 3 attempts, and tests can set the delays by env. Step 2 copies `src` and packages, without retry. Both steps keep the cache mount. Step 2 does not use `-o`, because ci.yml's image job can hit the step 1 layer with an empty mount. | The script covers timeouts, which the resolver's standard retry handler does not retry, and the case where Maven exhausts its own retries. A compile error is never retried. Locally, the resolve layer is reused while pom.xml is unchanged. | Interview; Maven Resolver 1.9.x retry semantics |
| D3 | Add `500,502,504` to `aether.connector.http.retryHandler.serviceUnavailable` in `processor/.mvn/maven.config`, keeping 429 and 503. | Maven then backs off on 5xx itself, before the outer retry. | Resolver 1.9.x configuration (default `429,503`) |
| D4 | The resolve step names the plugin by its full coordinates, with no `dependency:` prefix lookup. `/build` chooses the goal (`go-offline`, or a package run on the pom only) and proves it with the e2e log. | A prefix lookup refreshes group metadata daily, which would contact Central even with a warm cache. | Maven behaviour |
| D5 | Tests go in a new Go test-only package, `infra/buildcheck`, run by `go test ./...` locally and in the CI `go` job. It holds a behavioural test of `mvn-retry.sh` with a fake `mvn`, plus wiring checks of the Dockerfile, maven.config and e2e.yml. `infra` joins `GO_UNIT` in the Makefile so that `COMPONENTS=infra` runs them. | Red→green on assertions, in CI that already exists. | Interview |
| D6 | Before the merge, `/build` dispatches e2e twice on the task branch. Run 1 saves the cache. Run 2 must restore it and make no Central downloads. | This proves C1 and C4 before main. A later run on the same branch can read that branch's caches. | Interview |
| D7 | `Stack: yes`. | The flink-job image is built differently, so `make acceptance` and `make reconcile` must prove that it still submits and runs. | Skill rule |
| D8 | Cargo, npm and ci.yml's image job keep today's behaviour. | Out of scope per the story. A possible follow-up. | Story |

## Criteria → tasks

Each acceptance criterion of the story belongs to exactly one task.

| # | Acceptance criterion | Task | Verified by |
|---|---|---|---|
| C1 | Given an e2e run whose `processor/pom.xml` has not changed since the previous run, when `make build` runs, then the Maven dependencies come from a cache and not from Maven Central. | T1 | `infra/buildcheck/e2e_test.go`: `TestE2ERestoresMavenCacheBeforeBuild` (new). In e2e dispatch run 2 on the task branch, the whole processor image build log (resolve step and package step) contains zero `Downloading from central` lines. The run id and the grep result go in build.md. |
| C2 | Given a transient network error from Maven Central (429, 5xx or a timeout), when the processor image is built, then the download is retried with backoff before the build fails. | T1 | `infra/buildcheck/retry_test.go`: `TestMvnRetryRetriesWithBackoff`, `TestMvnRetryGivesUpAfterLastAttempt` (new). `infra/buildcheck/dockerfile_test.go`: `TestDockerfileResolvesThroughRetry`, `TestMavenConfigRetries5xx` (new). |
| C3 | Given the change, when `make build` runs locally on the reference machine, then it behaves as before and is not slower. | T1 | First, before editing anything, a baseline on `main`: `time make build` warm, and again after a src-only change. The criterion passes when the warm build is not slower than its baseline and the cold build (after a src-only change) is within 110% of its baseline. Both numbers go in build.md. |
| C4 | `ci.yml` keeps passing, and the e2e workflow passes on main after the merge. | T1 | ci.yml green on the PR, and both e2e dispatch runs on the task branch green (`make build`, `make up`, `make acceptance`). The e2e run on main after `/ship` stays in the Definition of done, and `/audit` does not have to prove it. |
| C5 | No new containers, and the stack stays within the 11.5 GiB memory cap. | T1 | `git diff main -- docker-compose.yml` is empty, and `make acceptance` (the existing 38 cases) and `make reconcile` pass. |

## Tasks

### T1 · #4 · Persist and retry the processor's Maven dependencies in e2e

- **Folder:** `tasks/4-maven-cache/` · **Branch:** `feat/3-4-maven-cache`
- **Stack:** yes. The flink-job image is built differently, so acceptance and reconcile prove it still works.
- **Depends on:** none
- **Scope:**
  - processor: `processor/Dockerfile` (resolve step with retry, then the package step), new `processor/mvn-retry.sh`, `processor/.mvn/maven.config` (5xx codes).
  - CI: `.github/workflows/e2e.yml` (cache restore and cache-dance before `make build`, header comment).
  - infra: `Makefile` (`infra` in `GO_UNIT`), new `infra/buildcheck/*_test.go`.
  - `CHANGELOG.md`.
  - Out of scope: dependency versions, Cargo and npm caching, README, `docker-compose.yml`, ci.yml's image job.
- **Criteria:** C1, C2, C3, C4, C5
- **Tests (red → green):**
  - `TestMvnRetryRetriesWithBackoff`: a fake `mvn` fails N−1 times and then succeeds. The script exits 0 after N attempts, with growing delays.
  - `TestMvnRetryGivesUpAfterLastAttempt`: a fake `mvn` always fails. The script exits non-zero after the last attempt.
  - `TestDockerfileResolvesThroughRetry`: the resolve step runs through `mvn-retry.sh`, uses full plugin coordinates, and comes before `COPY src`.
  - `TestMavenConfigRetries5xx`: `serviceUnavailable` includes 429, 500, 502, 503 and 504.
  - `TestE2ERestoresMavenCacheBeforeBuild`: the cache restore (keyed on `processor/pom.xml`) and the cache-dance step for `/root/.m2` both come before `make build`.
  - Red fails on assertions, not on compilation.
- **Spec:** §15.11, §16.6, §17.1 (updated by `/ship`).

## Checklist

- [ ] T1 #4 Persist and retry the processor's Maven dependencies in e2e

## Risks

- cache-dance with the default `docker` driver is undocumented, because the README examples use setup-buildx. Dispatch run 1 proves it. Fallback: set the `builder` input to `default`. If that also fails, stop and report rather than silently switching the builder.
- `actions/cache` saves only when the job succeeds, so the first green run after the merge downloads everything once. Mitigation: the retries (D2, D3) and the restore-keys fallback.
- The worst-case build time grows to Maven's ~550 s multiplied by the outer attempts. e2e's timeout is 240 min, so this is acceptable. The script documents its cap.
- The cache (a few hundred MB) counts against the repository's 10 GB cache, next to ci.yml's gha caches. The pom-hash key keeps one live entry.

## Summary

- Root cause: retries already exist. On 2026-12-01 Maven retried 429 for 554 s, and Central kept rate-limiting it. The real gap is that the `/root/.m2` BuildKit cache mount is lost between e2e runs, so every run downloads everything.
- D1: e2e persists the cache mount with `actions/cache` (keyed on `processor/pom.xml`) plus `buildkit-cache-dance`, the workaround Docker documents. The builder does not change, and the change stays inside e2e.yml.
- D2/D3: the Dockerfile splits into a resolve step (`pom.xml` + `.mvn`), wrapped in `processor/mvn-retry.sh` with exponential backoff to cover timeouts, and a package step. maven.config adds 500/502/504 to the codes Maven backs off on.
- D5: the tests are a new Go test-only package, `infra/buildcheck`, with a behavioural test of the retry script and wiring checks of the Dockerfile, maven.config and e2e.yml.
- Verification before the merge: two e2e `workflow_dispatch` runs on the task branch, both green. In run 2, the whole processor build log has zero `Downloading from central` lines. Local `make build` is measured against a baseline taken on main before any edit: warm not slower, and the build after a src-only change within 110%.
- One task (T1, Stack: yes); everything is small and tightly coupled.
- Risks: cache-dance with the default docker driver is undocumented (run 1 proves it, or we stop and report), the first run after the merge downloads once, the worst-case build time grows, and the cache uses repository cache quota.
- Out of scope: Cargo and npm, ci.yml's image job, dependency versions.
