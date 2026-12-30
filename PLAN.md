# PLAN — Zygote, an agent-first VCS

Companion to `PROPERTIES.md`. This is the work plan: what to build, in what
order, and what "done" means.

**What it is.** A version control system whose primary user is an agent. Agents
use it directly — a short CLI and a JSON API, no git underneath. Later it is
the storage and delivery layer behind **Kiln** — Kiln speaks to `zygod` over
HTTP/JSON — replacing git there, enabling features git cannot express, and
retiring what git forced Kiln to do.

**What it is not.** A general-purpose git replacement. A hosting product. A CI
system. A code review UI.

---

## 0. Status (2026-12-30)

Phases 0–4 are built, tested, and landed on `main` (GitHub `tacoda/zygote`).

| Gate | Status | Evidence |
|---|---|---|
| Gate A — jj baseline operational | **met** | repo live, fence + op log verified |
| Gate B — conformance suite runs, jj 11/12 | **met** | `conformance/last-run-jj.txt` (t02 = the target miss) |
| Gate C — acceptance 1,2,3,5,6,7,8,12 on the engine | **met** | `bash conformance/run-zygo.sh` → **12/12** (`conformance/last-run-zygo.txt`), incl. z02 pair-keyed resolution that jj misses |
| Gate D — blind agent works from docs alone | **met** | blind-agent run on a fresh repo with only `./zygo` + `agent/AGENTS.md` + `agent/SKILL.md`: task completed end to end; 7 doc/behavior gaps found and fixed (`agent/blind-run.md`) |
| Gate E — landed change → who tested what, on which state id | **met** | one query: `zygo query landed-trace <cd_id|change>` → candidate, state id, changes, evidence (actor, verdict), landings; `conformance/delivery.sh` PASS |
| Gate F — one real Kiln repo on Zygote | Kiln-side work (user) | this repo's part: `zygod` HTTP/JSON service (`zygod.blood`, `conformance/zygod.sh` PASS); adapter/import/git bridge move to the Kiln repo |
| Gate G — commutation layer | deferred by decision | v1 stops at Phase 4 (see Phase 7) |
| Context — sessions and logs | **met (2026-12-30)** | `session start/end/list/show/append`, `query logs`, op `session` attribution, `evidence --log lg_...`; `conformance/context.sh` PASS |

Current phase: **complete for this repo (Phases 0–4 + 8).** Phase 5's
remaining work (Kiln adapter, import, git bridge) is done in the Kiln repo by
the user; `zygod` (local-only) is here and smoke-tested. Phase 7 is deferred by
decision. Known limitation: Blood std has no TLS; `zygod` is local-only until
transport security is added.

### Remaining in this repo (as of 2026-12-30, after signing + scale)

| Item | Where | Status |
|---|---|---|
| Scale to 10k changes: creation, read/join latency at 10k, repository-size target | §9, `bench/zygo-scale.sh` | **measured** — envelope defined in §9; read paths are linear and `query unlanded` is quadratic in changes per path (open items below) |
| Optional signing of evidence by key (ed25519) + `zygo verify` | §8 | **met** — `conformance/signing.sh` PASS |
| Storage overhead vs git (target ≤ 2× at rest) | §9, `bench/storage-vs-git.sh` | **measured — target missed** (23× vs git packed, 3.9× vs git loose); layout work is the next open item below |

**Open hardening items (next, not blocking v1):**

1. **Storage layout.** One file per object costs a 4 KB block each, and the op
   log stores full before/after JSON (~1.4 KB per op — the largest raw
   share). Measured 23× git packed / 3.9× git loose on the 200-version
   benchmark (`bench/last-run-storage-vs-git.txt`). Next: pack contents and
   objects into append-only pack files with an index, and pack/compress the
   op log.
2. **Read-path scale.** `status`, `log`, and `query unlanded` are linear in
   repo history (10k changes: status 1.1 s, log 4.0 s) and `query unlanded`
   is quadratic in changes touching one path (11.5 s at 10k changes — the join
   materialises one conflict id per disagreeing pair). Next: indexed
   summaries / pagination for reads, and a non-quadratic conflict
   representation for many-way disagreements (Phase 7 commutation is the
   long-term answer).

Out of this repo: Phase 5/6 Kiln work (adapter, import, git bridge, UI) —
user does that in the Kiln repo; `zygod` is here and local-only. Deferred by
decision: Phase 7 commutation, TLS/auth for `zygod`, WASM build.

Working loop per change: edit in Blood → `blood check && blood test` →
`blood build -o zygo` + `blood build zygote.zygod.main -o zygod` → `bash
conformance/run-all.sh` (12 acceptance tests + delivery + zygod + gc + model +
fault + 100-agent parallel + examples) → `bin/zygo describe` → land (`bookmark
set main/landed -r @`, push) — see `docs/jj-workflow.md`. End-to-end demo on a
temporary project: `bash demo/zygo-project-demo.sh`.

---

## 1. Position

| | |
|---|---|
| Primary user | the agent: one short command, JSON in and out |
| Second user | Kiln: speaks to `zygod` over HTTP/JSON, exposes it through the browser UI |
| Relationship to git | compatible through a bridge for import/export and Kiln's mirrors; **not** the internal model |
| Relation to jj | jj is the stand-in and the reference, not the product. Its workflow is the behaviour to match |
| Relation to pijul | its model (commuting changes, pair-keyed conflict resolution) is the target |
| Language | **Blood** (blood-lang.org, 0.0.25 pinned, `~/.blood/bin/blood`). Core package `zygote-core`, the `zygo` CLI, the `zygod` HTTP service. Kiln stays Rust and reaches the core over HTTP/JSON, not by embedding |
| Licence | MIT, like Kiln |

**Two shells, one core.** The same semantics must hold whether the caller is an
agent on a laptop or Kiln's server:

```
zygo          local CLI, works on a directory, no server required
zygod         HTTP/JSON service that Kiln speaks to (and remote agents can too)
zygote-core  the library both use
```

**Name.** Zygote — branding only (cells growing into tissue over time, written in Blood). The command is `zygo` — four letters, like `git`. The interface vocabulary stays plain: a change is a change, a state is a state (C1).

---

## 2. The agent requirement — what "used directly by agents" means

These are interface contracts, not aspirations.

- **C1 — vocabulary.** state · change · workspace · conflict · resolution ·
  candidate · evidence · landing · operation · actor. Ten core nouns, no
  synonyms. Context objects (annotation, session, log, policy) are first-class
  and named plainly (see §4.4).
  The product name (Zygote) is the only metaphor; commands, docs, and JSON
  use these ten plain nouns and nothing else. (Explored 2026-12: a full
  cell/tissue mapping was considered and rejected for the interface — change,
  state, workspace, landing, evidence map cleanly to cell/tissue/dish/
  germline/assay, but actor, conflict, resolution, diff, undo, and ids do
  not, and a partial metaphor is a translation layer agents must learn.
  Metaphor stays at the brand and docs-narrative level.)
- **C2 — ids.** Every object has a stable id with a documented format and a
  short form for citation. `change` ids survive rewrite; `state` ids are content
  derived; `operation` ids are ordered.
- **C3 — machine output by default.** Every read returns JSON. Every error is
  structured: code, object ids, message, hint, retryable flag.
- **C4 — idempotent.** Every mutation accepts an idempotency key. A retry after
  a timeout is safe.
- **C5 — explicit arguments.** No ambient state. No "current branch". The
  workspace is an argument, never an environment.
- **C6 — non-interactive.** No editor, no pager, no prompt, no TTY.
- **C7 — deterministic.** Same inputs and same state give the same answer and
  the same ids, on any machine.
- **C8 — versioned interface.** Wire and output schemas carry a version.
  `zygo version --json` is the first call every agent makes.
- **C9 — discoverable.** `zygo help --json` lists every command, argument,
  and error code. No man pages required.
- **C10 — docs an agent can read.** An `AGENTS.md` a repo can drop in, a skill
  file, and worked examples of the ten core commands.
- **C11 — no wizardry.** An agent can inspect everything: `zygo log`, `zygo op
  log`, `zygo state`, `zygo diff`, with the same JSON shapes it writes with.
- **C12 — actor identity.** Every call names its actor. In local mode the actor
  is taken from env/arg; in server mode it comes from auth, never from the client.

---

## 3. Concurrent delivery — what the system must support

Patrick Debois' six delivery tensions (concurrent.cd) and the answer the
system must give for each.

| Tension | The question | The system's answer | Where |
|---|---|---|---|
| **Plan** | What runs at once, what waits? | outside the VCS (orchestrator) | — |
| **Isolate** | When is a branch not enough? | a **workspace** is a view, not a copy; cheap to make, disposable, one per agent | §4 |
| **Coordinate** | What if agents touch the same surface? | a **conflict is a value** with identity (pair of changes); an in-flight conflict is discovered when the join is computed, not when the agent is stopped | §4 |
| **Integrate** | How do many changes land without a queue bottleneck? | a **candidate** is a named set of changes; a **landing** is an append to the landed set, serialized by one writer | §4 |
| **Verify** | Who judges the combined outcome? | **evidence** is keyed by state id — what was tested is exactly what lands; but correctness is review + rollout | §3.1 |
| **Remember** | What survives the agent? | the **operation log** + the change's **intent** record | §4 |

### 3.1 Correctness — what the system can promise

It cannot promise that the combination is *correct*. "A clean merge can still
be wrong" (Debois). What it can promise:

1. A combination is a **named object** — `join(S)` for a set of changes `S`.
   The result depends only on `S`, not on the order the changes were applied.
2. **Evidence is keyed by that id.** A verdict is a claim about a state, not
   about a moving branch tip.
3. **A conflict is a work item** with an owner, not an error that disappears
   at the next rebase.

The rest is tests on the combined state, contract checks, independent review,
and a canary. This split is not optional: CI and gates cover only what someone
wrote a check for. See `PROPERTIES.md` M1–M9 and §7 of this plan.

---

## 4. Architecture and data model

### 4.1 Layers

```
L5  shells      zygo CLI · zygod HTTP/JSON · git bridge · Kiln UI
L4  delivery    candidate · evidence · landing · conflict item · annotation · ACL
L3  operations  workspace · operation log · undo · session
L2  model       change · state · join · conflict · resolution
L1  store       content-addressed, append-only, blake3 addressed
```

L2 is the part that must be got right. L3 and L4 are what agents and Kiln
actually touch. L1 may start simple.

### 4.2 Objects

| Object | Key fields | Notes |
|---|---|---|
| `actor` | id, kind (human/agent/service), model, session | from auth in server mode |
| `change` | change_id (stable), parents, intent, description, content | unit of work |
| `state` | state_id (content hash), set of change ids | a named repository state |
| `conflict` | id = (change_a, change_b, path, region), sides, status, owner | a value, not an error |
| `resolution` | conflict_id, result, actor | applies to that pair everywhere |
| `workspace` | id, owner actor, checked-out state, lease | disposable view |
| `operation` | id, actor, command, args, before/after, time, reason | append-only log |
| `candidate` | id, set of change ids, base, state_id, status | a proposed landing |
| `evidence` | state_id, check, verdict, actor, time, log ref | valid only for that state_id |
| `landing` | candidate, state_id, actor, time, seq | append-only, one writer |
| `annotation` | anchor (change + content id), body, author | anchored to content, not line |
| `policy` | actor/role, allowed ops, protected paths | enforced server-side |
| `session` | id (`ss_` + 16 hex), actor, model, intent, workspace, started_ns, ended_ns, abandoned | an agent working period; context is first-class (see §4.4) |
| `log` | id (`lg_` + 12 hex), session, seq, kind, body or content_id, refs, actor, time_ns, superseded | append-only context entry owned by a session: notes, plans, output, transcripts |

### 4.3 Storage decision (decided in Phase 1)

- Blood (0.0.25); content-addressed files by blake3; a small manifest/index per repo.
- One repo = one directory (or one file). Keep it simple; profiles decide.
- Do not depend on `jj-lib` or `libpijul`; study them. Git bridge: a native
  Blood implementation, or FFI to libgit2 via an `allow_ffi` dep — decide in
  Phase 1.
- Everything append-only; garbage collection by reachability only.

### 4.4 Context — sessions and logs (added 2026-12-30)

Agent sessions and their logs are as important as the source code, so they are
first-class stored objects, not side files:

- A **session** names an agent working period: actor, model, intent, optional
  workspace, start/end times. Id `ss_` + 16 hex (random, like a change id).
- A **log** entry is append-only context owned by a session: `kind`
  (`note`, `plan`, `summary`, `output`, `transcript`, ...), an inline `body`
  or a `content_id` in the content store for larger/binary payloads, and
  `refs` to the objects the context is about. Id `lg_` + 12 hex, derived from
  (session, seq, kind, body, content_id). Per-session `seq` starts at 1;
  undo supersedes, never deletes (like annotations).
- The **operation log** gains a `session` field: every mutation records which
  session performed it (blank when none). Resolution is explicit like the
  actor (C5/C12): `ZYGO_SESSION` env or `--session <ss_id>` on the CLI, the
  `X-Zygo-Session` header on `zygod` — never guessed, never from the request
  body auth.
- `evidence`'s `--log` may name a `lg_...` id, so a test verdict points at the
  captured output it came from.
- Commands: `session start|end|list|show|append`; `query logs <ss_id>
  [--kind] [--ref]`; undo of `session start` tombstones, undo of `session
  append` supersedes. Sessions and logs are GC roots.

---

## 5. Kiln integration

Kiln is a self-hosted change system built on git. The swap keeps every Kiln
feature and replaces the mechanism under it.

### 5.1 What Kiln uses git for today (from the code)

| Kiln surface | git mechanism | file |
|---|---|---|
| repository storage | bare repo on disk (`git init --bare`) | `src/support/git.rs` |
| clone, fetch, push | git smart HTTP, `git-http-backend` at `/git/{id}` | `src/http/handlers/git.rs` |
| change request | branch `change/{n}` cut from trunk | `src/actions/open_change_request.rs` |
| editing surface | attached worktree on disk | `src/support/worktree.rs` |
| evidence key | `Build.branch` + `Build.sha` | `src/models/build.rs` |
| landing | fast-forward trunk onto branch tip; trunk must not have moved | `src/actions/land_change_request.rs` |
| review gate | approval at a sha, or agent run on the passing firing | `src/actions/land_change_request.rs` |
| diff comments | anchored by path + line | `src/models/diff_comment.rs` |
| mirrors | push a branch to GitHub, GitLab, Bitbucket, Gitea | `src/workflows/sync_mirror.rs`, `src/models/mirror.rs` |

### 5.2 Replacement map

| today (git) | becomes (Zygote) |
|---|---|
| branch per change request | **candidate** — a named set of changes |
| worktree per change request | **workspace** |
| commit sha | **change id** + **state id** |
| fast-forward trunk | **landing** — append to the landed set |
| `Build.sha` | `Build.state_id` |
| "trunk moved since the branch was cut" | "this candidate's state differs from the state that was tested" — a query, not a failure |
| diff comment at path+line | **annotation** anchored to a change + content id |
| conflict resolved by hand in a worktree | **conflict item** + resolution change |
| `git pull/merge/rebase` | not exposed; join is computed |
| `git push` to trunk | landing controller only |

### 5.3 Migration — strangler, per repository

1. **Import.** Read a git repo into the store. Decide: full history as changes
   (good for blame) or trunk tip as a base state plus open change requests.
2. **Flag per repository**: `vcs = "git" | "zygote"`. New repositories start on Zygote.
3. **Dual-write window**: every landing also pushes to git trunk (the bridge), so
   GitLab-style mirrors and external clones keep working.
4. **Read path**: Kiln UI reads from Zygote for that repo (candidates, states).
5. **Write path**: land through Zygote; git becomes an export.
6. **Retire** the git path when a repository has X days on Zygote with no incident.
7. **Rollback is always possible**: Zygote → git export exists for any state.

### 5.4 What Kiln keeps, enables, retires

**Keeps**: workflows (TOML), firings/builds, agent runs, evidence gate,
discussions, issues, floor plan, mirrors (via the bridge).

**Enables (new)**:
- conflict ledger — conflicts as work items with owners, in the UI
- candidates as sets — see in-flight states and what they combine to
- evidence bound to a state id — no stale-sha approvals
- change graph — a readable view of what depends on what
- workspaces list, lease, cleanup
- per-change undo and operation history in the UI
- annotations that do not move when lines move
- blue-green / canary candidate sets (`join(S)` tested before landing)
- multi-parent landing without merge commits

**Retires (sunset)**:
- change-request branches (`change/{n}`) and `head_branch`
- "trunk moved" refusals and the rebase-and-re-fire cycle
- fast-forward-only landing
- worktree path bookkeeping
- merge-commit shas in `ChangeRequest.merge_commit_sha`
- the diff-comment "line" anchor (becomes content anchor)
- the git smart-HTTP paths for Zygote repositories (bridge keeps a read-only git view)

### 5.5 UI (later)

- candidate list for a repository, state of each, conflicts
- conflict workbench: sides, resolution, owner, history
- state diff: diff of joins, not of two branches
- evidence panel: check, canvas, state id, actor, time
- change graph: changes, candidates, landings
- operation history + undo per workspace
- workspace/lease admin

---

## 6. Phases

Each phase has a gate. Do not start the next until the gate passes.

### Phase 0 — Baseline on jj (2 weeks) — stand-in, not the product

- [x] Pin jj version (0.48.0); one shared repo config; `jj workspace add` per agent (`docs/jj-workflow.md`)
- [x] Fence: `revset-aliases."immutable_heads()" = "trunk() | landed()"` — verified: rewrites of landed commits refused
- [x] Single serialized integrator writes `landed` — procedure in `docs/jj-workflow.md`, exercised on every landing
- [x] Wrapper `bin/zygo` sets `JJ_USER="agent:<id>"`; `jj op log` kept as journal
- [x] `.gitignore` hygiene; `.jj/` kept out of git via `.git/info/exclude`
- [x] `bin/zygo-gc` — `jj util gc` + `--print-timer` (launchd plist / crontab line); `jj sparse set` deliberately not used (small repo, every agent workspace is a full checkout — decision recorded in `docs/jj-workflow.md`)
- [x] Agent contract in `AGENTS.md`: no `jj git push`, no `jj op restore`, no `--ignore-immutable`

**Gate A:** baseline is operational — repo live on GitHub (`tacoda/zygote`),
fence + op log + undo verified by the conformance suite. The 20+
concurrent-session exercise is covered on the engine by
`conformance/parallel.sh` (100 concurrent agents, 200 ops, nothing lost); the
jj baseline itself stays the Phase-0 stand-in.

### Phase 1 — Spec and conformance suite (3 weeks)

The thing that makes the rest testable.

- [x] `MODEL.md`: objects, operations, ids, invariants, algebra laws
- [x] `conformance/`: the tests from `PROPERTIES.md` §7, runnable against any
      implementation (first against a jj adapter, later against Zygote) — Gate B
      met: jj scores 11/12, the miss is t02 pair-keyed conflict identity
      (`conformance/last-run-jj.txt`)
- [x] id formats, wire schema, error-code table (drafted in MODEL.md §1/§5)
- [x] storage decision — decided in §4.3 (blake3 content-addressed, one dir per
      repo, append-only); benchmark skeleton in `bench/`

**Gate B:** met — the suite runs and reports jj at 11/12
(`conformance/last-run-jj.txt`). The one failure (pair-keyed conflict identity,
t02) is the target.

### Phase 2 — Core engine v0 (6–8 weeks)

- [x] Blood package skeleton: `package.blood`, `*.blood` sources, `blood check`
      + `blood test` wired as the gate loop (conventions per `~/tacoda/harmonograph`)
- [x] content store (`store.blood`: `.zygote/` — repo.json, objects/, contents/,
      ops/, lock; blake3 content-addressed, append-only op log, `Fs.with_lock`
      serialized mutations), change, state, join, conflict, resolution
      (`core.blood`)
- [x] pair-keyed conflict identity from the start — `cf_` = blake3(sorted pair
      + path + region); the t02 target, property-tested
- [x] workspace, operation log, undo (tombstone/supersede — never destructive)
- [x] `zygo` CLI, read and write paths: init/new/describe/put/join/resolve/land/
      status/log/undo/query not-landed/workspace — all JSON in/out, structured
      errors (smoke-tested end to end)
- [x] property tests: join is commutative, associative, idempotent; state id is
      independent of application order (`blood test --seeds 0:300` green); L5
      resolution semantics tested
- [x] zygote-native conformance: `conformance/zy/` + `conformance/run-zygo.sh`
      (adapter = the `zygo` binary itself)
- [x] workspace materialization: `zygo checkout <slug> <change|st_id>` +
      `zygo snapshot <change> <slug>` (I7: working copy derived, rebuildable)

**Gate C: met** — `bash conformance/run-zygo.sh` scores zygo 12/12
(`conformance/last-run-zygo.txt`), including the pair-keyed resolution test (z02)
that jj misses (t02, 11/12).

### Phase 3 — Agent surface (3–4 weeks)

- [x] C1–C12 from §2: JSON everywhere, structured errors, actor via env/arg —
      plus **C4 idempotency keys** (`--key` on every mutation; a retry replays the
      recorded result — smoke-tested: same key → same change id)
- [x] workspace leases (`--lease secs`, `lease_until_ns`), safe concurrent
      commands (store lock, z06), stale workspace recovery (`workspace recover`)
- [x] one query: `zygo query unlanded` — "what is not landed yet, and what
      conflicts with it" → changes + state + pair-keyed conflicts
- [x] `zygo diff <a> <b>` (C11: inspect everything in the same JSON shapes)
- [x] `agent/AGENTS.md` drop-in contract, `agent/SKILL.md` skill file,
      `agent/examples.md` + executable `agent/examples.sh` (ten worked
      examples, all PASS)

**Gate D: met** (2026-12-30). A blind agent worked in a fresh temp repo that
contained only `./zygo`, `agent/AGENTS.md`, and `agent/SKILL.md` (no source, no
repo docs, no git). It completed the full loop — two changes, join with a
pair-keyed conflict, assign + close refusal + resolve + close, annotate, a
candidate, passing evidence, land, landed-trace — on the first attempt. It
reported 7 doc/behavior gaps; all were fixed in the same change (candidate
`--base` validation, candidate-landed changes counted as landed and fenced,
`query candidates`, `--key` listed in `help --json`, duplicate `query` help
entries removed, exit-status rule documented). Evidence: `agent/blind-run.md`.

### Phase 4 — Delivery layer (4–6 weeks)

- [x] candidate (set of changes + base) and its state id:
      `zygo candidate new --base <change|''> <change>...` → `cd_` id + computed
      `st_` state id
- [x] evidence keyed by state id: `zygo evidence record <st_id> --check
      --verdict pass|fail --log` → `ev_` id, append-only; `zygo query evidence
      <st_id>` lists it. Invalidation = `E_STALE_STATE` on land when the
      candidate's state no longer matches the join (retryable query result).
- [x] landing: append-only, one writer; **admission** = `zygo land <cd_id>`
      requires passing evidence for exactly the candidate's state id
      (`E_POLICY_DENIED` otherwise; smoke-tested all three paths)
- [x] conflict items: `conflict list | assign <cf_id> --owner <actor> | close
      <cf_id>` — owner/status live on the conflict object (preserved across
      joins), status derived open/resolved/closed, close needs a resolution
- [x] annotations: `annotate <change> <path> --body <text>` anchors to
      (change id, content id), never a line; `query annotations <change>
      [--path <p>]`; undo supersedes, never deletes
- [x] policy/ACL: singleton `policy` object — roles read < write < land <
      admin, actor grants (exact or `*`), protected path prefixes; enforced at
      dispatch before the command runs (`E_POLICY_DENIED`); default policy is
      admin (unrestricted local mode, C12 enforced server-side later);
      `policy show | set --default-role --grant --protect`
- [x] "remember": structured intent record — `new`/`describe` take
      `--intent/--message` (summary, mandatory), `--why`, repeatable `--ref`

### Context — sessions and logs (added 2026-12-30, §4.4)

- [x] `session` object (`ss_` id, actor, model, intent, workspace, start/end,
      abandoned tombstone) + `session start|end|list|show`
- [x] `log` entries (`lg_` id, session, seq, kind, inline body or content_id
      via `--file`, refs) appended with `session append <ss_id> --kind ...`;
      read with `query logs <ss_id> [--kind] [--ref]`
- [x] operation log `session` field: `ZYGO_SESSION` env / `--session <ss_id>`
      on the CLI, `X-Zygo-Session` header on `zygod`; validated against the
      session store (`E_UNKNOWN_ID` for an unknown session)
- [x] `session show <ss_id>` returns the session, its log entries, its ops,
      and the changes it created or edited; `session list` summarises open and
      closed sessions with counts
- [x] `evidence record --log <lg_id>` validates and links captured output;
      `status` reports `sessions` and `logs`
- [x] undo: `session start` tombstones, `session append` supersedes, `session
      end` restores; GC keeps sessions, logs, and logged content
- [x] `conformance/context.sh`; agent docs and MODEL.md updated

**Gate E: met.** `zygo query landed-trace <cd_id|change>` answers in one JSON
object which set was tested (`changes`), by whom and with what result
(`evidence`: actor, check, verdict, log_ref), on which state id (`state_id`),
and whether / by whom it landed (`landings`: op, actor, time). Checks:
`conformance/delivery.sh`.

### Phase 5 — Kiln integration (6–10 weeks)

- [x] `zygod` HTTP/JSON service v0 (local-only): `GET /v1/version`,
      `POST /v1/exec {"args": [...]}` → the same command surface as the CLI;
      actor never from the request (ZYGOD_AUTH token→actor map, else local dev
      actor); `conformance/zygod.sh` PASS. TLS/auth stay deferred (see below)
- [ ] adapter behind `vcs = "zygote"` per repository; import from git
- [ ] git bridge: export a state to a git branch; push to mirrors
- [ ] dual-write window; rollback path
- [ ] read path in Kiln UI: candidates, states, conflicts
- [ ] UI-lite: candidate list + conflict list
- [ ] **TLS/auth for `zygod` (deferred):** Blood std has no TLS or security
      layer (noted 2026-12-30 — v0 is not production ready). When `zygod` becomes
      a network service, transport security and auth must be added then
      (e.g. behind a TLS-terminating proxy or an FFI TLS lib); until then
      `zygod` is local-only.

**Gate F:** one real Kiln repository on Zygote in production; mirrors still
work; rollback tested.

### Phase 6 — Full UI (parallel from Phase 5)

- [ ] candidate timeline, conflict workbench, state diff, evidence panel,
      change graph, operation history

### Phase 7 — Commutation layer (research, later)

- [ ] line-based change identity with anchors; independent changes commute
- [ ] order-preserving join; ambiguity becomes an explicit conflict
- [ ] study `libpijul` and `jj-lib`; build vs reuse decided

**Gate G:** acceptance tests 3 and 5 of `PROPERTIES.md` pass on the reference
workload. If not, stop at Phase 4 — the product stands without it.

**Decision (2026-12-30): v1 stops at Phase 4; Phase 7 is not pursued.**
Whole-file states are the v0 semantic — two changes that write different
content for one path conflict, pair-keyed. Acceptance tests 3 (both orders →
same state id) and 5 (working copy reconstructible) already pass at that
granularity, and the product stands without line-level commutation. Line-based
change identity stays a research item for later.

### Phase 8 — Hardening (continuous)

- [x] **Crash safety:** atomic writes for objects, contents, op files, and
      meta; `read_meta` reconciles `head` with the op files on disk (an op file
      is written before repo.json, so a kill between the two cannot lose it).
      `conformance/fault.sh`: 40 `kill -9` rounds mid-put → repo reopens, head
      == ops, seqs dense, no dangling content, retrying with the same `--key`
      converges
- [x] **GC by reachability:** `zygo gc [--dry-run]` removes only unreferenced
      derived state caches (`st_`) and content blobs (I5); changes, conflicts,
      resolutions, candidates, evidence, annotations, operations, policy, and
      everything reachable from op history are kept; recorded as a `gc` op.
      `conformance/gc.sh`
- [x] **Concurrent op-log / 100 agents:** `conformance/parallel.sh` — 100
      agents create a change and put a file concurrently; 200 ops, dense seqs,
      every actor distinct, nothing lost. The store lock serializes mutations.
- [x] **Scale test:** `bench/zygo-scale.sh [N] [C]` — creation rate, read/join
      latencies, and C concurrent agents; baseline in §9
      (`bench/last-run-zygo.txt`)
- [x] **Format migration policy:** MODEL.md §7; a binary refuses a repo whose
      `repo.json` version it does not speak
- [x] **Versioned CLI contract:** wire `v1` everywhere; `version --json` first;
      `help --json` lists every command, argument (including `--key`), and
      error code; fuzz test drives random argument vectors through dispatch
- [x] **Optional signing (evidence by key):** `key gen` (ed25519; private seed
      only in `--out`), `evidence record --sign <key_id> --key-file <file>`,
      `verify evidence <ev_id>`; actor/key-file binding and tamper detection;
      `conformance/signing.sh`
- [x] **Scale to 10k changes:** creation 7.26 ms/change, join of a set 16.5 ms,
      100 agents concurrent on a 10k repo (2.50 s, 20200 ops); `read_meta` O(1)
      reconciliation; envelope and gaps recorded in §9 and §0
- [ ] **Storage layout (open):** pack contents/objects + pack/compress the op
      log to reach ≤ 2× vs git at rest (measured 23× packed / 3.9× loose)
- [ ] **Read-path scale (open):** indexed/paginated reads, non-quadratic
      conflict set for many-way disagreements

---

## 7. Testing the system itself

A VCS must be verified like a compiler, not like a feature.

- **Conformance suite** (Phase 1) — `conformance/run-zygo.sh` (12/12) +
  `conformance/delivery.sh` + `conformance/context.sh` + `conformance/zygod.sh`.
- **Algebra property tests** — `blood test` (core_tests): join laws L1–L5, id
  determinism, order independence; random sets of random changes, seeded.
- **Model-based tests** — `conformance/model.sh` (`model.py`): random
  new/put/describe/land/undo sequences against a dict-and-list reference
  model; after every step `status`, `query unlanded`, `log`, `query change`,
  and `cat` must equal the model; landing is checked as a fence.
- **Fault injection** — `conformance/fault.sh`: kill -9 mid-operation; the repo
  must reopen to a consistent state, never half-applied.
- **Fuzz the parser** — `blood test` “fuzz: random CLI arguments …”: random
  command lines through `dispatch` must always answer structured JSON.
- **Differential tests of the git bridge** — deferred with the Kiln-side work
  (no git bridge in this repo for now).
- **Scale tests** — `conformance/parallel.sh` (100 concurrent agents) and
  `bench/zygo-scale.sh` (N changes, C agents, latency medians).
- **The suite has no human in it.** Anything a test cannot run is not a promise.

---

## 8. Security and trust

- **Server-side ACL.** Roles from Kiln: read, write, land, admin. Policy is
  enforced where the operation happens, not by the client's promise.
- **Agents cannot land or edit landed states.** The fence is a server rule.
- **Evidence is append-only.** An agent can create evidence, never edit or
  delete one. Actor identity comes from auth.
- **Protected paths.** Workflow config, tests, CI definitions, policy files are
  not writable by a change.
- **Signing (optional) — evidence by key (ed25519).** `zygo key gen --out
  <file>` registers the actor's public key (`key_...`) and writes the private
  seed only to `<file>`; `evidence record ... --sign <key_id> --key-file
  <file>` signs `evidence_sign_payload(state, check, verdict, log_ref, actor)`;
  `zygo verify evidence <ev_id>` checks the signature against the signer's
  registered key and its actor binding (unsigned evidence answers
  `signed:false`). Covered by `conformance/signing.sh`. Signing a state or a
  landing separately is not built: state ids are content-derived and landings
  are attributed in the op log.
- **The operation log is the audit trail.** Append-only; every mutation names
  actor, command, time, reason.

---

## 9. Scale and performance targets

| Metric | Target | jj baseline (`bench/jj-baseline.sh 50 5`, 50-change repo) | zygo 200 changes + 50 agents (`bench/last-run-zygo.txt`) | zygo 10k changes + 100 agents (`bench/last-run-zygo-10k.txt`) |
|---|---|---|---|---|
| creation rate | — | — | 6.6 ms/change (new+put) | 7.26 ms/change (new+put); 10k changes in 72.6 s |
| common commands | < 50 ms p99 locally | status 13, diff 15, log 18, op log 19 ms median — inside target | status 6.8, diff 2.8, log 10.3, query unlanded 9.0 ms median — inside target | status 1104 ms, log 4036 ms, query unlanded 11487 ms, diff 50 ms median — **linear in history; not inside 50 ms at 10k** |
| join of a set of changes | < 200 ms p99 for repos up to 100k changes | not benched | join of 2 or 8 changes 3.1 ms median | join of 2 or 8 changes 16.5 ms median — inside target; join of all 10k unlanded changes is 11.5 s (quadratic in changes per path) |
| concurrent agents per repo | 100 with no lock contention | store lock serializes mutations | 50 agents × 2 ops in 0.11 s; `conformance/parallel.sh` 100 agents PASS | 100 agents × 2 ops in 2.50 s, all succeeded (20200 ops) |
| repository size | v1 envelope: interactive reads (< 50 ms) up to ~200–500 changes; 10k changes supported (creation 7 ms/change, join 17 ms) with linear reads; 100k changes out of v1 scope | — | — | measured above; 10k-change repo `.zygote` = 162 MB on disk |
| storage overhead vs git | ≤ 2× at rest | — | 23.3× git packed (412 KB) / 3.9× git loose (2448 KB) on 200 versions × 5 file writes — **target missed** (`bench/last-run-storage-vs-git.txt`); raw bytes ≈ 6× git packed | — |

Notes. The 10k run uses the O(1) `read_meta` reconciliation (one stat per
command instead of listing the op directory); without it creation was
25 ms/change. `query unlanded` at 10k materialises one conflict id per
disagreeing pair (all 10k changes wrote a differing file), which is the
quadratic part — see the open hardening items in §0.

## 10. Risks

| Risk | Mitigation |
|---|---|
| commutation is too expensive | Phase 7 is separate; Phases 2–5 stand without it |
| scope creep into a general VCS | non-goal; git bridge only, no full git re-implementation |
| Kiln swap stalls | flag per repo; dual-write; export back to git at any time |
| agents misuse the CLI | server-side ACL and validation; structured errors; fences |
| storage corruption | content-addressed, fsync, fault-injection tests |
| we rebuild jj for nothing | reuse ideas; conformance suite measures the difference |
| format churn after launch | versioned schemas, migration tests |

---

## 11. Open questions

**Resolved (2026-12-30):**

- *One store for many repos or one per repo?* — **one `.zygote/` per repo**
  (§4.3). It matches Kiln's per-repo directories and keeps one store one
  lock.
- *Who is the single writer of the landed set?* — the actor holding the
  `land` role. Locally that is the serialized integrator (docs/jj-workflow.md);
  in server mode Kiln's landing controller acts as that actor; the policy gate
  refuses anyone else (`E_POLICY_DENIED`).
- *Do we need non-code isolation (services, DBs, ports)?* — **no**, out of
  scope; that belongs to the orchestrator, not the VCS.
- *Who may define policy?* — the `admin` role (`policy set`); the default
  policy is `admin` (unrestricted local mode), and a policy file can grant
  `admin` explicitly.
- *WASM build / FFI embedding?* — **not now**: ship native `zygo` and `zygod`;
  Kiln reaches the core over HTTP/JSON via `zygod`. No FFI embedding, no WASM
  target in v1.
- *Does any external tool need to clone a Zygote repo directly?* — **no**;
  external consumers go through the git bridge export (Kiln-side).

**Still open (Kiln-side, user):**

- Import: full git history as changes, or trunk tip + open work only?
- Exact shape of the Kiln-side git bridge and dual-write window.

---

## 12. Definition of v1 (smallest valuable release)

`zygo` CLI + `zygote-core` package in Blood (0.0.25):
workspace, change, state, join, conflict (pair-keyed), resolution, operation
log, undo, candidate, evidence, landing, actor, JSON everywhere, one repo.
No server, no UI. A conformance suite it passes.

**v1 status (2026-12-30): shipped.** All of the above are implemented and
landed; `conformance/run-zygo.sh` scores 12/12, `agent/examples.sh` 10/10,
`conformance/delivery.sh` PASS, `conformance/context.sh` PASS,
`conformance/zygod.sh` PASS, `blood test` 16 passed (property + fuzz + policy +
session + signing tests). Gate D met (`agent/blind-run.md`),
Phase 4 complete (`landed-trace`, conflict items, annotations, policy/ACL,
structured intent), context first-class (sessions and logs), Phase 8 hardening
closed (fault injection, GC by reachability, 100-agent concurrency, scale
bench, migration policy). Phase 7
(commutation) is deferred by decision (see above). Kiln integration lives in
the Kiln repo.

---

## 13. Name

**Zygote** — the name carries the growth metaphor (cells → tissue over time, fitting for a system written in Blood). It is branding only: objects are named plainly — change, state, workspace, conflict — per C1, so the learning curve is flat.

| Thing | Name |
|---|---|
| project | Zygote |
| CLI binary | `zygo` (4 letters, like `git`) |
| server binary | `zygod` |
| core library | `zygote-core` |
| Blood package | `zygote` |
| repository flag | `vcs = "zygote"` |

Commands read: `zygo new`, `zygo join`, `zygo log`, `zygo diff`, `zygo land`.

## 14. Sources

- Patrick Debois, *concurrent.cd — A Field Guide to Concurrent Delivery* — https://concurrent.cd/
  and https://jedi.be/blog/2026/concurrent-cd/
- Anthropic, *Redesigning source control at Anthropic* (Scion) — https://www.anthropic.com/engineering/redesigning-source-control
- Jujutsu — https://jj-vcs.dev/
- Pijul — https://pijul.org/
- Mercurial — absorb, changeset evolution, phases, revsets
- Kiln — `/Users/tacoda/tacoda/kiln` (README.md, src/support/git.rs, src/support/worktree.rs, src/actions/*, src/http/handlers/git.rs, src/workflows/sync_mirror.rs)
- Blood — https://blood-lang.org/ · https://github.com/anomalyco/blood (0.0.25, installed at `~/.blood/bin/blood`) — the implementation language; see `~/tacoda/harmonograph` for package conventions
- Kizuno18, *Worktrees don't stop semantic contract drift*; Anthropic, *What does CI mean at agent scale?*; GitHub, *Ref-CAS*; Steve Kinney, *Worktrees do not isolate services* — all at concurrent.cd
