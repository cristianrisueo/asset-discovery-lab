<!-- harness:audit -->
## Audit: <APPROVED | CHANGES REQUESTED | HALTED>

### Round <R>

- **PR:** #<pr> · **Task:** #<task> · **Branch:** `feat/<story>-<task>-<slug>`
- **Audited commit:** `<full SHA of HEAD before this audit's own commit>`
- **Date:** <YYYY-MM-DD>

#### Gates

##### `make lint`: exit <n>

```text
<last 30 lines>
```

##### `make test`: exit <n>

```text
<last 30 lines>
```

##### `make acceptance`: exit <n> <or: not run, the diff touches only docs, specs or the harness>

```text
<last 30 lines>
```

##### `make reconcile`: exit <n> <or: not run, same reason>

```text
<last 30 lines>
```

#### Evidence matrix

| Criterion | Verified by | State | Evidence |
|---|---|---|---|
| C1 <criterion> | `<path>`: `<TestName>` | <Proven / Claimed only / Missing> | <the line of output you reproduced, or what is missing> |

#### Blocking findings

<None. | A numbered list:>

1. **<what fails>.** Evidence: <output or `path:line`>. Breaks: <criterion C<n> | gate `<command>` | harness rule: <rule>>.

#### Observations

<None. | Non-blocking notes: improvements, debt, style. No issues are opened for them.>

- <observation>

#### Previous findings

<Round 1: omit this section. From round 2 on, one row per blocking finding of every earlier round.>

| Finding | Round | State | Evidence |
|---|---|---|---|
| <title> | <r> | <Fixed / Not fixed> | <test, output or `path:line`> |

#### Halted

<Only for HALTED: why (round 3 still not approvable, or the two parts of the spec and the plan that contradict each other). Then: Halted: Cristian decides.>

---

<The previous rounds, newest first, exactly as they were, without their two marker lines.>
