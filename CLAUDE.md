# asset-discovery-lab

## Language

Talk to Cristian in Spanish (Castilian): replies, summaries, questions and interviews. Files, code, comments, commits, issues and PRs are in English.

## Project

A local data-platform lab (Go, Java/Flink, Rust, React; Kafka, Doris, Iceberg) run with Docker Compose. The source of truth for what it is: `specs/system-spec.md`. `docs/development/` is the frozen history of the original build: read it if useful, never change it.

## How we work

Work arrives as GitHub issues. A **story** is a parent issue in product language (label `feature`, `bug` or `chore`). A **task** is a native sub-issue of the story, technical; one task is one `/build` session and one PR.

1. `/plan <story>`: plans the whole story and creates its tasks.
2. For each task, in order: `/build <task>` opens the PR → `/audit <pr>` → on CHANGES REQUESTED, `/build <task>` again (fix round) and `/audit <pr>` again → on APPROVED, `/ship <pr>` squash-merges.
3. The story closes with the `/ship` of its last task.

- Every skill runs in a clean context: `/clear` between skills. State lives in `specs/` files, never in the conversation.
- Every piece of work starts in plan mode. The audit is mandatory for every task.
- Every skill ends by naming the next command.

## Commands

Use the Makefile verb; never call the underlying tool when a verb exists.

- `make test`, `make lint`, `make fmt`: unit tests, linters, formatters. `COMPONENTS="datacore web"` narrows them; without it they cover everything. `make -s components` lists the components: `proto datacore adapter adlctl labkit acceptance processor explorer web infra`.
- `make build`, `make up`, `make down`, `make ps`, `make logs SERVICE=…`: the stack.
- `make acceptance`, `make acceptance-gate GATE=X`, `make reconcile`: against the running stack.
- `make generate`: the only way to change generated code. `make harness-test`: tests of `.claude/hooks`.
- Components that run in the stack: `proto datacore adapter processor explorer web infra`, plus `docker-compose.yml`.

## Specs

Everything in `specs/` is versioned, and each file travels inside the PR of its task.

| File | Written by | Enters git |
|---|---|---|
| `specs/system-spec.md` | `/ship` only, when a story changes something permanent | In the PR of the story's last task |
| `specs/stories/<story>-<slug>/plan.md` | `/plan`, on `main`, uncommitted | With the first task's PR |
| `…/tasks/<task>-<slug>/build.md` | `/build` | With the task's code |
| `…/tasks/<task>-<slug>/audit.md` | `/audit`, its only write | Committed and pushed alone to the PR branch |

If the code and the spec disagree, stop and say so. Never pick one silently.

## Git

- One short branch per task, from `main`: `feat/<story>-<task>-<slug>`.
- Conventional Commits (`feat:`, `fix:`, `test:`, `docs:`, `chore:`).
- Merge only by squash, through `/ship`.
- Each task updates `CHANGELOG.md` (under `## [Unreleased]`) in its own PR. When a tag is created, Cristian turns Unreleased into the version.
- Never commit or push to `main`; never force push.

## Testing

- Tests first. Red fails on assertions, not on compilation.
- Paste the red and green output verbatim in `build.md`.
- The 38 acceptance cases in `acceptance/` on `main` are never weakened, skipped or deleted. New cases go in new files.

## Environment

- The whole stack has an 11.5 GiB budget, and only one stack runs at a time.
- Builder containers (`make test`, `make lint`, `make fmt`, `make build`) never run with the stack up: `make down` first. `make build` always comes before `make up`.
- From gate C on, the stack must have been created with the lake enabled (`make up`, never `make up-core` since the last `make clean`).
- Only Cristian runs `make clean`. If a gate needs it, ask Cristian to run `! make clean`.

## Safety

- A hook block is final: adapt, or stop and report. Never look for another way to do the same thing.
- No secrets in git.

## Compaction

When compacting, keep: the story, the task, the branch, the round, the files changed, the verification commands and their results, and the open decisions.
