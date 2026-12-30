# AGENTS.md — drop-in contract for repos using Zygote (`zygo`)

Copy this file into any repository that uses Zygote as its `vcs`. It is the
whole contract; `zygo help --json` is the machine-readable reference.

## The nouns

Core nouns, no synonyms: **state · change · workspace · conflict · resolution ·
candidate · evidence · landing · operation · actor**. First-class context
objects: **annotation · session · log · policy**. Every command, object, and
JSON field uses these plain names.

## Rules

1. **JSON everywhere.** Every read returns a JSON object carrying
   `"version": "v1"`. Every error is structured:
   `{ "code", "objects": [...], "message", "hint", "retryable" }`.
   Error codes: `E_IMMUTABLE`, `E_UNKNOWN_ID`, `E_POLICY_DENIED`,
   `E_INVALID_ARG`, `E_STALE_STATE`. A refused command is still a JSON answer
   and the process exits 0 — branch on `code`, never on the exit status.
2. **First call is `zygo version --json`.** Then `zygo help --json`.
3. **Explicit arguments only.** No ambient state, no "current branch". The
   repo is `ZYGO_REPO` (default `.`), the actor is `ZYGO_ACTOR` (default
   `agent:local`). Everything else is a command argument.
4. **Idempotent mutations.** Pass `--key <unique-key>` to any mutation
   (`new`, `describe`, `put`, `resolve`, `land`, `undo`, `workspace`,
   `checkout`, `snapshot`, `candidate`, `evidence`, `conflict`, `annotate`,
   `policy`). A retry after a timeout with the same key replays the recorded
   result instead of re-applying.
5. **Non-interactive.** Nothing prompts, no editor, no pager. If a command
   would need input, it fails with `E_INVALID_ARG` and a hint.
6. **Never touch the landed set.** Landing is the integrator's job:
   `zygo land <change|cd_id>`. Rewriting a landed change answers `E_IMMUTABLE`.
   When a policy object exists, landing needs the `land` role and writes to
   protected path prefixes need `admin`; otherwise the answer is
   `E_POLICY_DENIED`. Agents never run git commands; the git bridge is
   server-side.
7. **Undo is safe.** `zygo undo [op_seq]` reverses via the operation log and
   never destroys content (tombstones/supersede only).
8. **Inspect everything.** `zygo status`, `zygo log`, `zygo query unlanded`,
   `zygo query candidates`, `zygo query change <id>`, `zygo query state <st_id>`,
   `zygo diff <a> <b>`, `zygo conflict list`,
   `zygo query annotations <change>`, `zygo policy show`,
   `zygo session list|show <ss_id>`, `zygo query logs <ss_id>`,
   `zygo query landed-trace <cd_id|change>`. A change landed as part of a
   landed candidate counts as landed (fenced, absent from `unlanded`, and
   `landed-trace <change>` resolves its candidate).
9. **Intents are structured.** `new`/`describe` take `--message`/`--intent`
   (summary, mandatory), `--why` and repeatable `--ref`; all of them stay on
   the change object.
10. **Conflicts are work items.** `zygo conflict list` shows owner and status
    (open | resolved | closed); `zygo conflict assign <cf_id> --owner <actor>`;
    `zygo conflict close <cf_id>` needs an active resolution first.
11. **Annotate content, not lines.** `zygo annotate <change> <path> --body
    <text>` anchors to (change, content id). Read them with
    `zygo query annotations <change> [--path <p>]`; undo supersedes.
12. **Sessions and logs are context, and context is first-class.**
    `zygo session start --intent "<what for>" [--model <name>] [--workspace
    <slug>]` returns an `ss_` id. Export `ZYGO_SESSION=<ss_id>` (or pass
    `--session <ss_id>`) so every mutation in the session is attributed in the
    operation log. Append context with `zygo session append <ss_id> --kind
    <note|plan|summary|output|transcript> (--body <text> | --file <path>)
    [--ref <id>]...` — logs are append-only, file payloads live in the content
    store (`content_id`), and `--ref` links them to changes, states,
    evidence, ... Read them with `zygo query logs <ss_id> [--kind] [--ref]`;
    `zygo session show <ss_id>` gives the session, its logs, its ops, and the
    changes it touched; `zygo session list` summarises sessions.
    `zygo evidence record <st_id> ... --log <lg_id>` links a verdict to the
    captured output it came from. `zygo session end <ss_id>` closes a
    session.
13. **Optional signing.** `zygo key gen --out <file>` registers an ed25519
    public key for your actor and writes the private seed only to `<file>`.
    `zygo evidence record ... --sign <key_id> --key-file <file>` signs the
    verdict; `zygo verify evidence <ev_id>` checks it (`signed`, `valid`,
    `reason`). Unsigned evidence is still allowed.

## The one query you will use most

```bash
zygo query unlanded
```

answers, in one JSON object: which **changes** are not landed yet, the **state**
they join to, and which **conflicts** are present (pair-keyed, so a
**resolution** for a pair never reappears).

## Typical loop

```bash
zygo version --json                                   # C8
zygo init                                             # once per repo
C=$(zygo new --intent "fix: thing" --key "$TASK_ID" | jq -r .change)
zygo checkout ws1 "$C"                               # materialize a workspace
# ... edit files under .zygote/workspaces/ws1/ ...
zygo snapshot "$C" ws1                             # snapshot back into the change
zygo join "$C"                                       # state id + conflicts
zygo query unlanded                                  # what is not landed, what conflicts
# resolve conflicts with: zygo resolve <cf_id> <content_id>
# conflicts as work items: zygo conflict list | assign | close
# annotate content:        zygo annotate "$C" path --body "note"
# the integrator lands:    zygo land "$C"  (or a candidate cd_...)
# candidate:               zygo candidate new [--base <change>] "$C" ... -> cd_... + state id
# evidence:                zygo evidence record <st_id> --check tests --verdict pass --log <ref>
#                          zygo land "$CD"   (needs passing evidence for that state id)
zygo query landed-trace "$CD"                        # what was tested, by whom, on which state
```

See `agent/examples.md` for ten worked examples and `agent/SKILL.md` for the
skill file to install.
