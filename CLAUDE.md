# asset-discovery-lab

## Language

Talk to Cristian in Spanish (Castilian): replies, summaries, questions and interviews. Files, code, comments, commits, issues and PRs are in English.

## Project

A local data-platform lab (Go, Java/Flink, Rust, React; Kafka, Doris, Iceberg) run with Docker Compose. The source of truth for what it is: `specs/system-spec.md`. `docs/development/` is the frozen history of the original build: read it if useful, never change it.

## How we work

Work arrives as GitHub issues. A **story** is a parent issue in product language (label `feature`, `bug` or `chore`). A **task** is a native sub-issue of the story, technical; one task is one `/build` session and one PR.

1. `/plan-story <story>`: plans the whole story and creates its tasks.
2. For each task, in order: `/build <story>` opens the PR of the story's first unchecked task → `/audit <story>` → on CHANGES REQUESTED, `/build <story>` again (fix round, at most two) and `/audit <story>` again → on APPROVED, `/ship <story>` squash-merges.
3. The story closes with the `/ship` of its last task.

- Every skill takes the story number only. `.claude/story.sh` resolves the rest: the current task (the first unchecked line of the plan's checklist), its branch, its open PR and its state.
- `make story STORY=<story>` runs the build–audit loop unattended (`.claude/run-story.sh`, one `claude -p` session per step). It stops at APPROVED, HALTED or any error, and prints why. `/ship` is always run by hand. Claude never runs it.
- Every skill runs in a clean context: `/clear` between skills. State lives in `specs/` files, never in the conversation.
- Every piece of work starts in plan mode. The audit is mandatory for every task.
- Every skill ends by naming the next command, with the story number.

## Definition of done (every task)

These hold for every task. `/plan-story` never repeats them as acceptance criteria, and `/audit` always checks them:

- No new container, unless the story asks for one.
- The memory limits of the long-running services stay within the 11.5 GiB budget of spec §15.4 (one-shot containers do not count).
- CI (`ci.yml`) is green on the PR.
- The acceptance cases in `acceptance/` on `main` are not weakened, skipped or deleted. New cases go in new files.
- `CHANGELOG.md` has an entry under `## [Unreleased]` that describes the change, or `build.md` says why the task changes nothing visible.

## Gates per task

The plan marks each task `Stack: yes` (it changes the behaviour of the running stack) or `Stack: no` (docs, CI, code with no effect on the running stack), and a `Stack: yes` task lists its `Gates` (A to E).

| Task | `/build` | `/audit` |
|---|---|---|
| `Stack: no` | `make fmt`, `make test lint` | `make test lint` |
| `Stack: yes` | as above, then `make build`, `make up`, `make acceptance-gate GATE=X` per gate of the task, `make reconcile` | as above, then `make build`, `make up`, `make acceptance` (the full suite, once), `make reconcile` |

- A task that changes `.github/workflows/`: `/build` also dispatches `e2e.yml` on its branch, and `/audit` checks that run is green. For every other task, the safety net is the e2e run on `main` after the merge, which `/build` checks before it starts.

## Commands

Use the Makefile verb; never call the underlying tool when a verb exists.

- `make test`, `make lint`, `make fmt`: unit tests, linters, formatters. `COMPONENTS="datacore web"` narrows them; without it they cover everything. `make -s components` lists the components: `proto datacore adapter adlctl labkit acceptance processor explorer web infra`.
- `make build`, `make up`, `make down`, `make ps`, `make logs SERVICE=…`: the stack.
- `make acceptance`, `make acceptance-gate GATE=X`, `make reconcile`: against the running stack.
- `make generate`: the only way to change generated code. `make harness-test`: tests of `.claude/hooks`, `.claude/story.sh` and `.claude/run-story.sh`.
- `make story STORY=<n>` (`DRY_RUN=1` only prints the steps): the unattended build–audit loop, for Cristian only.
- Components that run in the stack: `proto datacore adapter processor explorer web infra`, plus `docker-compose.yml`.

## Specs

Everything in `specs/` is versioned, and each file travels inside the PR of its task.

| File | Written by | Enters git |
|---|---|---|
| `specs/system-spec.md` | `/ship` only, on the story's last task: the sections its plan cites (or the closing comment says why not) | In the PR of the story's last task |
| `specs/stories/<story>-<slug>/plan.md` | `/plan-story`, on `main`, uncommitted | With the first task's PR |
| `…/tasks/<task>-<slug>/build.md` | `/build` | With the task's code |
| `…/tasks/<task>-<slug>/audit.md` | `/audit`, its only write | Committed and pushed alone to the PR branch |

If the code and the spec disagree, stop and say so. Never pick one silently.

## Git

- One short branch per task, from `main`: `feat/<story>-<task>-<slug>`.
- Conventional Commits (`feat:`, `fix:`, `test:`, `docs:`, `chore:`).
- Merge only by squash, through `/ship`.
- Each task updates `CHANGELOG.md` (under `## [Unreleased]`) in its own PR (Definition of done). When a tag is created, Cristian turns Unreleased into the version.
- Never commit or push to `main`; never force push.

## Testing

- Tests first. Red fails on assertions, not on compilation.
- Paste the red and green output verbatim in `build.md`.

## Environment

- The whole stack has an 11.5 GiB budget, and only one stack runs at a time.
- Builder containers (`make test`, `make lint`, `make fmt`, `make build`) never run with the stack up: `make down` first. `make build` always comes before `make up`.
- From gate C on, the stack must have been created with the lake enabled (`make up`, never `make up-core` since the last `make clean`).
- Only Cristian runs `make clean`. If a gate needs it, ask Cristian to run `! make clean`.
- A stack stopped more than 24 h ago is never reused. Before `make up`, run `.claude/story.sh stack-stale`. If it exits 1, ask Cristian for `! make clean` first. An old savepoint restores Doris transactions that have already expired; a separate story fixes that bug.

## Safety

- A hook block is final: adapt, or stop and report. Never look for another way to do the same thing.
- No secrets in git.

## Compaction

When compacting, keep: the story, the task, the branch, the PR, the round, the files changed, the verification commands and their results, and the open decisions.
