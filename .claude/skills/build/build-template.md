# Build: #<task> <task title>

- **Story:** #<story> · **Plan:** `specs/stories/<story>-<slug>/plan.md` (T<n>)
- **Branch:** `feat/<story>-<task>-<slug>` · **Base:** `<full SHA of main when the branch was created>`
- **Stack:** <yes | no> · **Gates:** <A, C | none>

## Approved plan

<The plan approved in plan mode, verbatim. In an unattended run (`/build <story> auto`), the heading is `## Plan (unattended run, not approved by Cristian)`.>

## Red

Command: `<exact command>`

```text
<exact output: the new tests fail on assertions, not on compilation>
```

## Green

Command: `<exact command>`

```text
<exact output>
```

## Gates

### `make fmt`: exit <n>

```text
<last 50 lines>
```

### `make test lint`: exit <n>

```text
<last 50 lines>
```

### `make acceptance-gate GATE=<X>`: exit <n> <or: not run, Stack: no>

<One block per gate in the task's Gates.>

```text
<last 50 lines>
```

### `make reconcile`: exit <n> <or: not run, Stack: no>

```text
<last 50 lines>
```

## e2e on the branch

<Only if the diff touches `.github/workflows/`: the run's link, head SHA and conclusion. Otherwise: not run, no workflow changed.>

## Scope

```text
<git diff main --stat>
```

Tests touched:

- `<path>`: <tests added or changed>

## Changelog

<The entry added under `## [Unreleased]` in `CHANGELOG.md` (section and text), or: no entry, because <the task changes nothing visible: why>.>

## Deviations

<None. | What differs from the approved plan, and why.>

<!-- One section per fix round, appended below; never edit the sections above. -->

## Fix round <N>

- **Audit round:** <R> · **Base:** `<HEAD before the fix>`

### Finding <k>: <title, as in audit.md>

- **Fix:** <what changed>
- **Red:** `<command>`

```text
<exact output>
```

- **Green:** `<command>`

```text
<exact output>
```

### Gates

<The same gates as above: command, exit code, last 50 lines.>
