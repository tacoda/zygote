---
name: zygote-vcs
description: >
  Work in a repository versioned by Zygote (the `zygo` CLI). Use when the task
  involves creating, joining, resolving, querying, diffing, landing, or undoing
  changes in a zygote repo — i.e. almost any code change here. Never use git or
  jj directly; the VCS surface is `zygo` only.
---

# Zygote VCS skill

Zygote is an agent-first VCS. Vocabulary is plain and fixed: core nouns are
state, change, workspace, conflict, resolution, candidate, evidence, landing,
operation, actor; first-class context objects are annotation, session, log,
policy. Everything is JSON; every error is structured
(`{code, objects, message, hint, retryable}`).

## Always

0. Commands answer JSON, including refusals: a refused command prints
   `{"code": ...}` and exits 0. Branch on `code`, not on the exit status.
1. `zygo version --json` — first call; check `wire` is `v1`.
2. `zygo help --json` — the full command/error list.
3. Name the actor: `export ZYGO_ACTOR="agent:<your-id>"`; repo via
   `ZYGO_REPO` (default `.`).
4. Give every mutation a `--key` (e.g. the task id) so retries are safe (C4).

## The loop for one task

```bash
C=$(zygo new --intent "<task>" --key "$TASK" | jq -r .change)   # change
zygo checkout ws-$TASK "$C"                                     # workspace
# edit files under .zygote/workspaces/ws-$TASK/
zygo snapshot "$C" ws-$TASK                                       # back into the change
zygo join "$C" ...                                                # state id + conflicts
zygo query unlanded                                               # not landed + conflicts
```

If `join`/`query unlanded` shows a `cf_...` conflict touching your change:
`zygo resolve <cf_id> <content_id>` (choose one of the pair's two
`content_*` values from the conflict object). Resolutions are pair-keyed and
never reappear. `zygo conflict list` shows each conflict as a work item
(owner, status open/resolved/closed); `conflict assign <cf_id> --owner <actor>`
assigns it; `conflict close <cf_id>` needs a resolution first.

Record intent with `new --intent <summary> --why <text> --ref <ref>...` or
`describe <change> --message <summary> --why <text> --ref <ref>...`. Annotate
a change's content with `zygo annotate <change> <path> --body <text>` (the
anchor is (change, content id), never a line); read with
`zygo query annotations <change> [--path <p>]`.

When a policy object exists, `land` needs the `land` role and protected path
prefixes need `admin`; otherwise the answer is `E_POLICY_DENIED`. Inspect with
`zygo policy show`. After a landing, `zygo query landed-trace <cd_id|change>`
shows the tested set, evidence, and who landed it. `zygo query candidates`
lists candidates with their `landed` flag; a change landed inside a candidate
is landed for `unlanded`, the fence, and `landed-trace`.

## Context: sessions and logs

Sessions and logs are first-class objects, like changes.

```bash
SS=$(zygo session start --intent "add greeting" --model "<your model>" | jq -r .session.id)
export ZYGO_SESSION="$SS"                  # every mutation is attributed to it
# ... work: new / put / join / ...
zygo session append "$SS" --kind note --body "why this approach" --ref "$C"
zygo session append "$SS" --kind output --file ./test-output.log --ref "$C"
zygo query logs "$SS" [--kind note] [--ref "$C"]
zygo session show "$SS"                    # logs, ops, changes touched
zygo session end "$SS"
```

Logs are append-only (undo supersedes), `--file` payloads go to the content
store (`content_id`), and `zygo evidence record ... --log <lg_id>` can cite a
log entry as the output a verdict came from.

Evidence can be signed (optional): `zygo key gen --out <file>` (private seed
stays in `<file>`), then `zygo evidence record ... --sign <key_id> --key-file
<file>`. Check it with `zygo verify evidence <ev_id>` (`signed`, `valid`).

## Never

- Never `git`/`jj` anything. Never push. Landing is the integrator's:
  `zygo land <change>` (rewriting landed changes is `E_IMMUTABLE`).
- Never delete objects; `zygo undo [op_seq]` tombstones/supersedes instead.
- Never parse non-JSON output; if a command fails, read `code` + `hint`,
  fix the arguments, retry with the same `--key`.

## Reference

- Drop-in repo contract: `agent/AGENTS.md`.
- Ten worked examples (executable): `bash agent/examples.sh` →
  `agent/examples.md`.
- Wire schema, id formats, laws: `MODEL.md`.
