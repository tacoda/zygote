# AGENTS.md — contract for agents in the Zygote repo

Read this before your first command. It is the Phase-0 agent contract
(PLAN.md §6) plus the interface rules (PLAN.md §2, C1–C12).

## Entrypoint and identity

- Run everything through `bin/zygo` — it sets `JJ_USER="agent:<your-id>"` and
  execs jj. Every operation is recorded under that actor in `zygo op log`.
- If you must call `jj` directly, export `JJ_USER` yourself. Never let a
  change be created under the empty identity.

## Vocabulary — ten nouns, no synonyms

state · change · workspace · conflict · resolution · candidate · evidence ·
landing · operation · actor

## Workspaces — one per agent

```sh
bin/zygo workspace add ../zygote-<your-id> -r 'trunk()'
```

A workspace is a view, not a copy. Never work in another agent's workspace.

## The fence is structural, not advisory

- `immutable_heads() = trunk() | landed()` — trunk and landed are
  unrewritable.
- Never pass `--ignore-immutable`. Never run `zygo op restore`; `zygo undo`
  only. A refusal is the system working, not a failure.

## Landing

- Agents do not land and do not push. One serialized integrator writes the
  `landed` bookmark and pushes `main` to `origin`.
- Never `zygo git push`.

## Working rules

- The working copy is snapshotted on every command — no add, no stage, no
  stash, no dirty state that blocks anything.
- Describe every change: `bin/zygo describe -m 'what and why'`. Intent is part
  of the record.
- Machine reads are JSON: `bin/zygo log -T 'json(...)'`,
  `bin/zygo op log -T 'json(...)'`. No pager, no editor, no prompts.
- Implementation language is **Blood** (package `zygote`: `package.blood` +
  `*.blood`). After every edit run `blood check` and `blood test`; consult
  `blood guide` for syntax and laws.
- Before you finish: `bin/zygo status`, `bin/zygo diff`, and a description on
  your change. The repo alone must tell the next agent where things stand.

## Docs

- `PLAN.md` — what is being built, in what order, with gates.
- `PROPERTIES.md` — the guarantees (M/O/I/C properties) and the acceptance tests.
- `docs/jj-workflow.md` — the jj workflow for one change + a git→jj cheat sheet. Read it before your first change.
- `demo/jj-demo.sh` — the workflow in action; run it, it is safe (uses /tmp).
