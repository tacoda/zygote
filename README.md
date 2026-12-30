# Zygote

An agent-first version control system. The primary user is an agent: one
short command, JSON in and out, no git underneath. The name Zygote is branding
only — cells growing into tissue over time, fitting for a system written in
Blood. The vocabulary is deliberately plain: a **change**, a **state**, a
workspace, a conflict.

This repository is developed on the **Phase-0 baseline** (PLAN.md §6): jj
0.48.0 over git storage, one workspace per agent, an `immutable_heads` fence,
and a single serialized integrator that writes `landed`. jj is the stand-in
and the reference, not the product — what gets built here is the `zygo` CLI
and the `zygote-core` package in **Blood** 0.0.25, not Rust (see below).

## Version control for this repo

- **jj 0.48.0 (pinned)**, git-colocated — this directory is also a git repo.
- Remote: `origin = tacoda_github:tacoda/zygote.git`
- Trunk bookmark: `main`; the `trunk()` revset alias resolves to `main@origin`.

```sh
jj git fetch                                   # sync from GitHub
jj git push --remote origin --bookmark main   # publish trunk (landing controller only)
```

Agents never push — see `AGENTS.md`.

## Implementation language

**Blood** 0.0.25 (`~/.blood/bin/blood`) — one package `zygote`
(`package.blood` + `*.blood` sources; conventions per `~/tacoda/harmonograph`):

```sh
blood check          # type-check
blood test           # tests (auto-syncs disk)
blood build -o zygo  # native CLI binary
```

## Layout

| Path | What |
|---|---|
| `PLAN.md` | the work plan: product, Kiln integration, phases, gates, name |
| `PROPERTIES.md` | the properties a VCS for agents must guarantee, with acceptance tests |
| `MODEL.md` | Phase-1 spec: objects, id formats, operations, invariants, algebra laws, wire errors |
| `conformance/` | the 12 acceptance tests (PROPERTIES.md §7); `bash conformance/run.sh` — jj scores 11/12 (Gate B) |
| `package.blood`, `main.blood`, `zygod.blood`, `core.blood`, `store.blood` | the Blood package `zygote`: `zygo` CLI (`zygote.main`) and `zygod` HTTP/JSON service (`zygote.zygod.main`) |
| `conformance/run-zygo.sh`, `conformance/delivery.sh`, `conformance/context.sh`, `conformance/signing.sh`, `conformance/zygod.sh`, `conformance/model.sh`, `conformance/fault.sh`, `conformance/parallel.sh`, `conformance/gc.sh` | 12 acceptance tests; delivery checks; sessions/logs context; signing; zygod HTTP smoke; model-based, fault-injection, concurrency, GC tests |
| `bench/zygo-scale.sh`, `bench/last-run-zygo.txt`, `bench/last-run-zygo-10k.txt` | scale/latency bench (N changes, C agents) and its baselines (200 and 10k changes) |
| `bench/storage-vs-git.sh`, `bench/last-run-storage-vs-git.txt` | storage overhead vs git on the same 200-version history |
| `bench/jj-baseline.sh` | benchmark skeleton: jj op latencies on a synthetic repo |
| `AGENTS.md` | the contract every agent follows in this repo |
| `bin/zygo` | Phase-0 agent entrypoint (stamps the actor, execs jj) |
| `docs/jj-workflow.md` | the jj workflow for one change + a git→jj cheat sheet |
| `demo/zygo-project-demo.sh` | end-to-end run on a fresh temporary project (workspace, conflict, resolution, candidate, evidence, policy, land, landed-trace, zygod, undo, gc) |
| `demo/jj-demo.sh` | reproducible demo of the jj agent workflow |
| `demo/jj-demo-output.txt` | output of the last demo run |

## Phase-0 baseline checklist (PLAN.md §6)

- [x] jj pinned at 0.48.0; shared repo config in `.jj/repo/config.toml`
- [x] Fence: `revset-aliases."immutable_heads()" = "trunk() | landed()"`
- [x] Single serialized integrator writes `landed` — procedure in `docs/jj-workflow.md`, demonstrated on `main`
- [x] `bin/zygo` sets `JJ_USER="agent:<id>"`; `jj op log` is the journal
- [x] `.gitignore` hygiene; `.jj/` kept out of git via `.git/info/exclude`
- [x] `jj util gc` timer: `bin/zygo-gc` (+ `--print-timer`); `jj sparse set` not used (small repo, see `docs/jj-workflow.md`)
- [x] Agent contract in `AGENTS.md`: no `jj git push`, no `jj op restore`, no `--ignore-immutable`

**Gate A:** 20+ concurrent agent sessions, one repo, zero lost work, zero
wedged repos, every action undoable.
