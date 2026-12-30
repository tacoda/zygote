# MODEL.md — Zygote v1 (Phase 1 spec)

The contract every implementation runs the conformance suite against
(PROPERTIES.md §7). First target: a jj adapter (Gate B — jj must score 11/12,
the miss being pair-keyed conflict identity). Then `zygote-core` in Blood.

Vocabulary is fixed (C1): state · change · workspace · conflict · resolution ·
candidate · evidence · landing · operation · actor.

---

## 1. Objects and id formats

| Object | Id format | Short form | Notes |
|---|---|---|---|
| actor | `agent:<id>` / `human:<id>` / `service:<id>` | as-is | local mode: env/arg; server mode: from auth, never the client (C12) |
| change | 32 lowercase hex (128-bit, random at creation) | first 8 | survives rewrite, move, reparenting (M9); rewrite links predecessor → successor (M8) |
| state | `st_` + 64 hex, blake3 of the canonical state encoding | first 12 | content-derived, immutable value (M1) |
| operation | `op_<seq>_<8hex>` | `op_<seq>` | seq monotonic per repo; hash covers actor+command+args+before/after |
| workspace | `ws_<slug>` | as-is | disposable view; owner actor + lease |
| conflict | `cf_` + 16 hex blake3(change_a, change_b, path, region) | first 8 | **pair-keyed** — a value in stored state, not an error (M6); also a work item: `owner`, `status` (C3) |
| resolution | `rs_` + 16 hex blake3(conflict_id, result) | first 8 | applies to that pair of changes everywhere, forever (M7) |
| candidate | `cd_` + 12 hex | first 8 | named set of change ids + base + computed state_id |
| evidence | `ev_` + 12 hex | first 8 | keyed by state_id — valid only for that state (C4) |
| landing | integer seq | `#<n>` | append-only, one writer (C2, O9); landing a candidate marks its changes landed (fence + unlanded queries expand landed candidates) |
| annotation | `an_` + 12 hex blake3(change, content_id, body, actor) | first 8 | anchored to (change, content), never to a line number |
| policy | `policy` (singleton object) | — | grants actor → role (read < write < land < admin), protected path prefixes; absent = default admin (unrestricted local mode) |
| session | `ss_` + 16 hex (random) | first 8 | first-class context: an agent working period — actor, model, intent, workspace, started_ns, ended_ns (0 = open), abandoned (undo tombstone) |
| log | `lg_` + 12 hex = blake3(session, seq, kind, body, content_id) | first 8 | append-only context owned by a session: kind (`note`, `plan`, `summary`, `output`, `transcript`, `command`, ...), inline body or `content_id` (content store, `--file`), refs, actor, time_ns, superseded (undo) |
| key | `key_` + 12 hex = blake3(actor, public_key) | first 8 | ed25519 signing key: actor, public_key (64 hex), created_ns. `key gen --out <file>` writes the private seed only to `<file>`, never into the repo |
| evidence signature | `signer`, `signature` fields on `evidence` | — | optional (§8): `evidence record ... --sign <key_id> --key-file <file>` signs `evidence_sign_payload`; `zygo verify evidence <ev_id>` checks it against the signer's registered key and actor |

**Context is first-class.** Sessions and their logs are stored objects with
ids, not side files. Every operation carries a `session` field (blank when
none); the session is resolved explicitly — `ZYGO_SESSION` env or `--session
<ss_id>` on the CLI, the `X-Zygo-Session` header on `zygod` — and validated
(`E_UNKNOWN_ID` for an unknown session). `session show` returns the session,
its log entries, its operations, and the changes it created or edited.
`evidence --log` may cite a `lg_...` id. Undo of `session start` tombstones the
session; undo of `session append` supersedes the entry (append-only, never
deleted). Sessions, logs, and logged content are GC roots.

## 2. Operations — total, idempotent, non-interactive (C4–C6)

Every mutation takes an explicit idempotency key; a retry after a timeout is
safe (C4). Every call names its actor (C12). No editor, pager, prompt, TTY.

| Operation | Arguments (all explicit — C5) | Effect |
|---|---|---|
| `new` | parents, intent? | creates a change; working copy snapshots into it (O4) |
| `describe` | change, message, why?, refs? | sets the structured intent record (C5): summary (mandatory), why, refs |
| `join` | set of changes S | computes state `join(S)` — always exists (M4) |
| `resolve` | conflict, result | creates a resolution bound to the conflict's change pair |
| `conflict list/assign/close` | conflict, owner? | the conflict as a work item: owner, status (open/resolved/closed); close needs an active resolution |
| `annotate` | change, path, body | appends an annotation anchored to (change id, content id) — never a line |
| `policy show/set` | grants, default role, protected prefixes | writes the singleton policy; enforced at dispatch before the command runs (C12) |
| `session start/end/list/show/append` | intent, model?, workspace?; ss_id; kind, body or file, refs | opens/closes a session, appends an append-only log entry (inline or in the content store), reads sessions |
| `query logs` | ss_id, kind?, ref? | the session's log entries in seq order |
| `key gen/list` | `--out <file>` | creates an ed25519 key (public key in the repo, private seed only in the named file); lists keys |
| `verify evidence` | ev_id | verifies a signature against the signer's registered key and actor; unsigned evidence answers `signed:false` |
| `land` | candidate, evidence | integrator only; appends to landed set (O9) |
| `undo` | op? | reverses via the operation log (O3); never destructive |
| `workspace add/remove` | workspace, rev, lease | disposable views per agent (C1) |
| `evidence record` | state_id, check, verdict, log ref | append-only; agents can create, never edit (C4) |
| `query` | revset/ids | JSON answer — e.g. "not landed yet" is one query (I5); `candidates` lists candidates with landed; `landed-trace <cd_id|change>` joins candidate + evidence + landings for Gate E (a candidate-landed change resolves to its candidate) |
| `export-git` | state | bridge: writes a git branch (import/export, mirrors) |
| `version --json` / `help --json` | — | first call every agent makes (C8, C9) |

## 3. Invariants

- **I1** The operation log is append-only; concurrent operations form a
  mergeable branch of the log, never a failed lock (O7).
- **I2** `state_id` is a pure function of the state's content; application
  order never changes it (M1).
- **I3** A conflict is stored, pair-keyed state; it is discovered when a join
  is computed, not when an agent is stopped (M6).
- **I4** The landed set grows only by a recorded landing action and cannot be
  rewritten by an agent; the fence is a server-side rule (O9, A5).
- **I5** No command destroys content. Deletion is a state that omits
  something; content stays addressable; GC is by reachability only (O6).
- **I6** Every mutation records actor, session, command, args, before/after,
  time, reason (I8).
- **I7** The repository is the single source of truth; the working copy is
  derived and rebuildable (O5).
- **I8** Deterministic: same inputs + same state → same answer and same ids on
  any machine (C7).

## 4. Algebra laws (property-tested in Phase 2)

- **L1** join is commutative: `join(A,B) = join(B,A)`.
- **L2** join is associative: `join(join(A,B),C) = join(A,join(B,C))`.
- **L3** join is idempotent: `join(A,A) = A`.
- **L4** `state_id(join(S))` depends only on the *set* S, never on order (M3).
- **L5** A resolution applies to its conflict pair everywhere, forever (M7).
- **L6** Rewriting creates a successor and a predecessor link; nothing is
  deleted by a user command (M8).
- **L7** *(Phase 7 target)* joins preserve order; undetermined order becomes
  an explicit conflict, never a silent reorder (M5).

## 5. Wire schema and errors (v1)

- Every read returns JSON carrying `"version": "v1"`. Schemas are versioned;
  an agent trained on N works on N+1 (I4/C8).
- Every error is structured:
  `{ "code", "objects": [ids], "message", "hint", "retryable" }` (I7).

| Code | Meaning | retryable |
|---|---|---|
| `E_IMMUTABLE` | object is under the fence (trunk/landed) | no |
| `E_UNKNOWN_ID` | no such change/state/operation | no |
| `E_POLICY_DENIED` | actor role lacks the op, or the path is protected (C12; enforced in local mode by the policy object) | no |
| `E_INVALID_ARG` | malformed id/args/schema | no |
| `E_STALE_STATE` | candidate's state_id ≠ the state that was tested — a query result, not a failure | yes |

## 6. Conformance mapping (PROPERTIES.md §7)

| # | Acceptance test | Exercised via |
|---|---|---|
| 1 | overlapping edits → exit 0, conflict stored, repo usable | `join` |
| 2 | resolution never reappears for the same pair | `resolve` + L5 |
| 3 | both application orders → same state id | L1–L4 |
| 4 | no dirty state that blocks the next command | I7, O4 |
| 5 | delete working tree → fully reconstructible | I7 |
| 6 | two concurrent processes → both succeed, both logged | I1 |
| 7 | restore any past state by id | `query` + op log (O3) |
| 8 | undo last 10 operations | `undo` |
| 9 | rewrite a landed change → refused | I4, `E_IMMUTABLE` |
| 10 | "what is not landed yet" → one query | `query(all ~ landed)` |
| 11 | every read has JSON; nothing prompts | C3, C6 |
| 12 | no commit unreachable after all of the above | I5 |


---

## 7. Format and migration policy (Phase 8)

- **Versioned from day one (C8).** `repo.json` and every wire response carry
  `"version": "v1"`. `zygo version --json` is the first call every agent makes.
- **Additive within a version.** New JSON fields must have defaults: an old
  reader ignores unknown fields, and a new reader accepts a missing field.
  This is how `why`/`refs`, `owner`/`status`, and `superseded` were added
  without breaking v1.
- **Breaking changes bump the wire.** Removing or renaming a field, changing
  an id format or a state-hash encoding input, or changing a lock/op-file
  layout bumps `WIRE` to the next version. A binary refuses a repository whose
  `repo.json` version it does not speak (`E_INVALID_ARG`, message names both
  versions); a breaking change ships a migration step that rewrites the store
  to the new version.
- **No silent migration.** `zygo` never rewrites an existing store in place on
  read. `init` writes the current version.
- **GC never changes format.** `zygo gc` removes only unreferenced derived
  state caches (`st_`) and unreferenced content; ids and encodings are stable.
