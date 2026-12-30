# Gate D — blind-agent exercise (2026-12-30)

The test of C10 and Gate D: can an agent that has **never seen the source, the
tests, or the repo** complete a real task from the two drop-in documents alone?

## Setup

- A fresh temp directory held exactly three files: `zygo` (the built binary),
  `AGENTS.md` (a copy of `agent/AGENTS.md`), and `SKILL.md` (a copy of
  `agent/SKILL.md`).
- A separate agent session (different model, no shared context) got only that
  directory, those two documents, and the task. It was told: no git, no jj, no
  network, do not look outside the directory. The `zygo` help and every JSON
  answer were fair game — those are the product surface.

## Task (7 steps)

1. `zygo init`
2. two changes that both write `fruit.txt` with different content (conflict)
3. join them; find the pair-keyed conflict id
4. assign the conflict; try to close before resolving (expect refusal);
   resolve in favour of A; confirm resolved; close
5. annotate A's `fruit.txt`; read annotations back
6. candidate for `{A, B}`; record passing evidence for its state id; land;
   `query landed-trace` the candidate
7. report ids, whether it landed, and **every doc gap**

## Result — task completed on the first attempt

| Object | Value |
|---|---|
| change A | `0aa875d46e8a5d0e1c176af48e8fd77c` |
| change B | `6667b70aa246913e34136dbe5b0273eb` |
| conflict | `cf_c6e7f8e720d021f3` (owner `agent:blind`, resolved then closed) |
| resolution | `rs_82162d65817fc066` (content A) |
| annotation | `an_6398f62291d4` on A / `fruit.txt` |
| candidate | `cd_fb7a969de08e` → `st_16b4502be1df927376517ae598dc42e6d63e6bc54c877a41343a24d8e785605e` |
| evidence | `ev_1284402ba185` check=tests verdict=pass |
| landing | `op_16_25548c12`; landed-trace showed landed:true, both changes, evidence |

## Gaps the blind agent reported — all fixed

1. **`candidate new --base` was misleading and unchecked.** `--base A,B` or a
   non-change id silently created an empty candidate. Fixed: `--base` must be
   one existing change id (32 hex) and at least one positional change is
   required; usage text now reads `candidate new [--base <change>] <change>...`.
2. **`help --json` did not list `--key`** although AGENTS.md mandates it.
   Fixed: every mutation's args list now shows `--key k`.
3. **Exit status 0 on a refused command was ambiguous.** Fixed in the docs:
   a refusal is a JSON answer with `code`; branch on `code`, not exit status.
4. **Candidate landings were invisible to change-level queries.** After landing
   `cd_...`, `query unlanded` still listed its changes and `landed-trace
   <change>` said landed:false. Fixed: the landed set expands landed candidates
   — `query unlanded`/`not-landed` exclude them, `fence_check` covers them
   (`E_IMMUTABLE`), `landed-trace <change>` resolves the candidate and its
   landings, `land` on them is a no-op.
5. **No way to list candidates.** Fixed: `query candidates` (id, base,
   changes, state_id, landed).
6. **Duplicate `query` entries in `help --json`.** Fixed: one `query` entry.
7. Pre-resolution join state is superseded by the resolved join state — expected
   (state id is content-derived), recorded as no doc gap.
