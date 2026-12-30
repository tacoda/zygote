# Tessera

An agent-first version control system. The primary user is an agent: one
short command, JSON in and out, no git underneath. A *tessera* is one tile of
a mosaic — a **change** is a tile, a **state** is the picture.

This repository is developed on the **Phase-0 baseline** (PLAN.md §6): jj
0.48.0 over git storage, one workspace per agent, an `immutable_heads` fence,
and a single serialized integrator that writes `landed`. jj is the stand-in
and the reference, not the product — what gets built here is the `tess` CLI
and the `tessera-core` library in Rust.

## Version control for this repo

- **jj 0.48.0 (pinned)**, git-colocated — this directory is also a git repo.
- Remote: `origin = tacoda_github:tacoda/tessera.git`
- Trunk bookmark: `main`; the `trunk()` revset alias resolves to `main@origin`.

```sh
jj git fetch                                   # sync from GitHub
jj git push --remote origin --bookmark main   # publish trunk (landing controller only)
```

Agents never push — see `AGENTS.md`.

## Layout

| Path | What |
|---|---|
| `PLAN.md` | the work plan: product, Kiln integration, phases, gates, name |
| `PROPERTIES.md` | the properties a VCS for agents must guarantee, with acceptance tests |
| `AGENTS.md` | the contract every agent follows in this repo |
| `bin/tess` | Phase-0 agent entrypoint (stamps the actor, execs jj) |
| `demo/jj-demo.sh` | reproducible demo of the jj agent workflow |
| `demo/jj-demo-output.txt` | output of the last demo run |

## Phase-0 baseline checklist (PLAN.md §6)

- [x] jj pinned at 0.48.0; shared repo config in `.jj/repo/config.toml`
- [x] Fence: `revset-aliases."immutable_heads()" = "trunk() | landed()"`
- [ ] Single serialized integrator writes `landed`
- [x] `bin/tess` sets `JJ_USER="agent:<id>"`; `jj op log` is the journal
- [x] `.gitignore` hygiene; `.jj/` kept out of git via `.git/info/exclude`
- [ ] `jj sparse set` / `jj util gc` timer
- [x] Agent contract in `AGENTS.md`: no `jj git push`, no `jj op restore`, no `--ignore-immutable`

**Gate A:** 20+ concurrent agent sessions, one repo, zero lost work, zero
wedged repos, every action undoable.
