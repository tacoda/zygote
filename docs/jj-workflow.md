# The jj workflow for one change

How to work in this repo with jj 0.48.0, through `bin/zygo`. Written for
someone who knows git. Everything below is runnable; `demo/jj-demo.sh` is the
same workflow as a script (uses `/tmp`, safe to re-run). The name Zygote is
branding only — the vocabulary here is plain: change, state, workspace,
conflict.

## The mental model (differs from git in five ways)

1. **There is no staging area.** The working copy is snapshotted into a
   change on *every* command. You never `add`; you edit and `describe`.
2. **The working-copy commit `@` is a normal, mutable change.** Edit files,
   then `zygo describe -m '...'` to name it. Its *change id* survives any
   rewrite — that is the stable identity; the commit hash is not.
3. **Bookmarks are the only pointers.** No HEAD branch you're "on"; you name
   changes by argument. `main` is trunk, `landed` is the landed set.
4. **Merge never fails.** `zygo new A B` always exits 0; disagreements become
   a stored conflict (data), not a stop-the-world error.
5. **Every command is in the operation log.** `zygo op log` is the reflog on
   steroids; `zygo undo` reverses the last operation.

## git → jj cheat sheet

| git | jj (via `bin/zygo`) |
|---|---|
| `git init` | `jj git init --colocate .` (done; this dir is also a git repo) |
| `git clone <url>` | `jj git clone <url>` |
| `git add` + `git commit -m` | edit files, then `zygo describe -m '...'` — no staging |
| `git status` | `zygo status` |
| `git diff` / `git diff --cached` | `zygo diff` (working copy is always "staged") |
| `git log` | `zygo log` (add `-p` for patches) |
| `git checkout -b topic` | `zygo new -m '...'` then `zygo bookmark create topic` |
| `git branch` | `zygo bookmark list` |
| `git merge other` | `zygo new main other` — succeeds even with conflicts |
| `git rebase -d` | `zygo rebase -d <dest>` |
| `git switch <rev>` | `zygo new <rev>` (new working-copy change on it) |
| `git worktree add ../x` | `zygo workspace add ../zygote-<id> -r 'trunk()'` |
| `git cherry-pick <c>` | `zygo duplicate <c>` |
| `git commit --amend` | edit + `zygo describe` — **change id stays the same** |
| `git reset --hard` / reflog | `zygo op log` + `zygo undo` (agents: `undo` only, never `op restore`) |
| `git stash` | not needed — every snapshot is already a change |
| `git push` | `zygo git push` — **integrator only, never agents** |

## The workflow for one change

```sh
cd ~/tacoda/zygote                 # or your own workspace (below)
bin/zygo status                    # where am I? what changed?
# ... edit files ...               # snapshot happens automatically
bin/zygo describe -m 'what and why'   # intent is part of the record
bin/zygo diff                      # review your change
bin/zygo log -r @ -T 'change_id.short() ++ " " ++ description.first_line() ++ "\n"'
```

The change is now done from the agent's side: described, inspectable, and
reversible. Landing is not the agent's job (see below).

## One workspace per agent

A workspace is a view, not a copy — cheap and disposable:

```sh
bin/zygo workspace add ../zygote-<your-id> -r 'trunk()'
cd ../zygote-<your-id>
# work as above
bin/zygo workspace list
```

## Conflicts are data

```sh
bin/zygo new "$CHANGE_A" "$CHANGE_B" -m 'join A+B'   # exit 0 even if conflicting
bin/zygo status                                       # lists conflicted paths
# edit the conflicted file to resolve it
bin/zygo log -r @ -T 'self.conflict()'               # true -> false when resolved
```

Nothing blocks while a conflict is unresolved. The repo is always usable.

## Undo and the operation log

```sh
bin/zygo op log        # every command, newest first, with actor and time
bin/zygo undo          # reverse the last operation
```

## Machine-readable reads (JSON)

```sh
bin/zygo log --no-graph -r 'all()' -T 'json({"change" => change_id.short(), "desc" => description.first_line(), "conflict" => self.conflict()}) ++ "\n"'
bin/zygo op log --no-graph -T 'json({"op" => id.short(), "desc" => description.first_line()}) ++ "\n"'
```

No pager, no editor, no prompts: add `--no-pager` (or set `ui.paginate = false`)
if a command would page.

## Useful revsets in this repo

- `trunk()` — `main@origin` (what's landed upstream)
- `landed()` — the landed set (local bookmark)
- `immutable_heads()` — `trunk() | landed()`, the fence
- `all() ~ immutable_heads()` — **what is not landed yet** (one query)
- `description(substring:"kiwi")` — find a change by intent
- `@`, `@-`, `@--` — working copy and its parents

## Landing — the integrator only

Agents never push. One serialized integrator moves the bookmarks and pushes:

```sh
bin/zygo bookmark set main -r <change>     # trunk moves
bin/zygo bookmark set landed -r <change>   # landed set grows (local; part of the fence)
bin/zygo git push --remote origin --bookmark main
bin/zygo git fetch                          # now trunk() includes it; it is immutable
bin/zygo new                                # fresh working-copy change for the next task
```

## The fence (structural, not advisory)

`revset-aliases."immutable_heads()" = "trunk() | landed()"`. Once a change is
under `trunk()` or `landed()` it cannot be rewritten — jj refuses:

```sh
bin/zygo rebase -r <landed-change> -d 'root()'
# Error: Commit ... is immutable
```

Never `--ignore-immutable`. Never `zygo op restore` (`undo` only). Never
`zygo git push` as an agent. A refusal is the system working.

## Sync

```sh
bin/zygo git fetch     # update main@origin / trunk()
```

## Maintenance (Phase 0 baseline)

The repo is the jj stand-in: keep its op log and store healthy with a timer.

```sh
bin/zygo-gc               # run `jj util gc` now (default: prune older than 2 weeks)
bin/zygo-gc --print-timer # print the launchd plist and crontab line to install
```

The timer is daily at 03:30 local; `--ignore-working-copy` keeps it from
snapshotting the working copy. `jj sparse set` is intentionally not used: the
repository is small and each agent workspace is a full checkout, so sparse
would add a pattern to maintain and buy nothing.
