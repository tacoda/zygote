# Properties of a version control system for agents

A contract for a VCS whose primary user is a process, not a person.
A property **holds** only if a test can demonstrate it.

Status column: **jj** (Jujutsu 0.48), **pijul** (1.0.0-beta), **hg** (Mercurial 7.x),
**git** (2.54).  ✔ holds · ~ partial · ✘ does not.

---

## 0. Assumptions about the user

| # | Assumption | Consequence |
|---|---|---|
| A1 | An agent has no memory between commands. Context may be compacted or truncated. | All state must be discoverable from the repository alone. |
| A2 | An agent has no reliable model of "where am I". | State must be named by argument, never by ambient pointer. |
| A3 | An agent produces wrong, partial, and exploratory work at a high rate. | Most work is throw-away. Losing it must be impossible. |
| A4 | Many agents share one project and act at the same time. | Concurrency and isolation are first-class. |
| A5 | An agent cannot be trusted with destructive authority. | Guardrails must be structural, not prompt-based. |
| A6 | A human must be able to understand later what happened and why. | Intent and actor are recorded objects. |

These invert Git's priorities. For a human, speed of a typed command matters.
For an agent, **reversibility, totality, and explicitness** matter more.

---

## 1. Model — what a state is

| # | Property | jj | pijul | hg | git |
|---|---|---|---|---|---|
| M1 | **State is an immutable value.** Its identity comes from its content. No mutable pointer is part of the identity. | ✔ | ✔ | ~ | ~ |
| M2 | **The change is the unit**, not the commit-with-parents. A change has an identity independent of where it is applied. | ✔ | ✔ | ✘ | ✘ |
| M3 | **Independent changes commute.** Apply A then B gives the same state id as B then A. There is no rebase. | ✘ | ✔ | ✘ | ✘ |
| M4 | **Join always exists.** Any two states have a least common state containing both. Merge is a function, never a failure. | ✔ | ✔ | ✘ | ✘ |
| M5 | **Order is preserved; ambiguity is explicit.** A merge never silently reorders content. Undetermined order becomes a conflict. | ✘ | ✔ | ✘ | ✘ |
| M6 | **Conflict is a value with identity**, derived from the conflicting changes. It lives in stored state, not in the working tree. | ✔ | ✔ | ✘ | ✘ |
| M7 | **Resolution is a change.** It names the conflict and applies to that pair of changes everywhere, forever. | ~ | ✔ | ✘ | ✘ |
| M8 | **Supersession, not destruction.** Rewriting creates a successor and links the predecessor. Nothing is deleted by a user command. | ✔ | ~ | ✔ | ✘ |
| M9 | **Stable names for unstable content.** A change keeps its id across rewrite, move, and reparenting. | ✔ | ✔ | ✘ | ✘ |

Notes.
- M1: `~` for hg/git because branch pointers, refs, and HEAD are part of how you find a state.
- M3 is the Pijul bet. It is the expensive one (see §6, bet 1).
- M7: jj records the resolution in a commit, keyed by content, not by the pair of changes. Pijul keys it by pair, so it never returns. This is the strongest single property Pijul has and jj lacks.
- M8: hg's obsolescence markers are a true supersession edge; jj's *evolution log* (`jj evolog`) does the same per change.

## 2. Operations — what a command guarantees

| # | Property | jj | pijul | hg | git |
|---|---|---|---|---|---|
| O1 | **No operation fails because of repository state.** Apply, merge, switch, undo are total. No conflict stop, no `--continue` / `--abort`. | ✔ | ✔ | ✘ | ✘ |
| O2 | **No half-applied state.** An operation does the whole thing or nothing. | ✔ | ✔ | ~ | ✘ |
| O3 | **Everything is reversible.** Every operation is in an append-only log. Any prior state restores by id. | ✔ | ✘ | ~ | ✘ |
| O4 | **No uncommitted work.** The working tree is continuously captured. No index, no staging, no stash, no dirty state that blocks anything. | ✔ | ✘ | ~ | ✘ |
| O5 | **No hidden state.** The repository is the single source of truth. The working copy is derived and rebuildable. | ✔ | ✔ | ✔ | ✔ |
| O6 | **No operation destroys content.** A delete is a state that omits something; the content stays addressable. | ✔ | ~ | ✔ | ✘ |
| O7 | **Concurrent operations are safe.** Two agents on one repo never corrupt it, never need a lock that can fail. Concurrent ops are recorded as a mergeable branch of the log. | ✔ | ~ | ✘ | ✘ |
| O8 | **Isolation is cheap.** An isolated working copy costs references, not a copy of the repository. | ✔ | ~ | ~ | ✔ (worktree) |
| O9 | **Landing is monotone.** "Landed" is an explicit set that grows only by a recorded action, is not moved by ordinary edits, and cannot be rewritten by an agent. | ✔ (`immutable_heads`) | ~ | ✔ (public phase) | ✘ |
| O10 | **Idempotent.** The same operation with the same inputs has the same effect twice as once. | ✔ | ✔ | ~ | ~ |

- O1 is the property agents feel most. In Git a conflict is an *error that stops the world*; in jj and pijul it is *data that is stored*.
- O4: jj snapshots the working copy as a commit on every command, auto-tracks new files, and has no index. This removes an entire class of agent failure (forgot `git add`, staged half a change, lost work on checkout).
- O3: jj's operation log is the only real implementation. `jj undo`, `jj op restore`, `jj evolog`.
- O7: jj was designed for lock-free concurrency (operation log with divergent operations).

## 3. Interface — what an agent sees

| # | Property | jj | pijul | hg | git |
|---|---|---|---|---|---|
| I1 | **Small closed vocabulary.** A few nouns (state, change, workspace, conflict, operation) and verbs. No synonyms, no three modes of one command. | ✔ | ~ | ✘ | ✘ |
| I2 | **Explicit arguments, no ambient context.** A command names its object. CWD or "current branch" never silently changes meaning. | ~ | ~ | ✘ | ✘ |
| I3 | **Machine-first output.** Every read has a structured form (JSON). Ids everywhere. No terminal, pager, or editor. | ✔ (templates) | ~ | ~ | ~ |
| I4 | **Stable command surface.** Non-interactive and versioned. An agent trained on N works on N+1. | ~ (0.x churn) | ~ | ✔ | ✔ |
| I5 | **Queryable state.** A query language over the graph, so "what is not landed and conflicts with it" is one question. | ✔ (revsets) | ✘ | ✔ (revsets) | ✘ |
| I6 | **Diffs are named objects.** A diff between two states can be cited, stored, reviewed, attached. | ✔ | ✔ | ✔ | ~ |
| I7 | **Structured, actionable errors.** Failing id, reason, alternative. Never a prose banner. | ~ | ~ | ✘ | ✘ |
| I8 | **The system records the actor.** Every operation records who (agent id), when, command, and why. Not just a commit author string. | ~ (op log) | ✘ | ~ | ✘ |
| I9 | **An agent cannot wedge the repo.** No operation makes the next operation fail. | ✔ | ✔ | ✘ | ✘ |
| I10 | **Human-readable too.** A person can read the same state without reconstruction. | ✔ | ✔ | ✔ | ✔ |

- I1: Git has ~20 overlapping concepts. jj has ~5.
- I8 is mostly missing everywhere. jj's op log carries user, hostname, timestamps, description, and the command line — the hook exists, but nothing is agent-aware.

## 4. Multi-agent coordination — what the VCS must add beyond VCS

| # | Property | Status |
|---|---|---|
| C1 | **Workspace per agent.** Isolation is a view, not a copy. | jj (`workspace add`), git worktree |
| C2 | **Single-writer landing.** One serialized step decides what enters the landed set, in order, on evidence. | none — belongs to the orchestrator |
| C3 | **Conflict is a work item.** Named, assignable, dated, closable. Not a local error message. | none |
| C4 | **Evidence attaches to a change.** Test results, review verdicts, approvals are recorded objects linked to a change. | none |
| C5 | **Intent is part of the record.** The reason is stored, mandatory, structured. | partial (commit message) |

C2–C5 are where the "one copy per agent" idea was reaching. It is an orchestration layer, not a VCS feature.

## 5. Non-goals and limits — what no VCS can do

- **N1** A VCS cannot decide whether two changes are semantically compatible. Clean merge ≠ correct code.
- **N2** It cannot make a bad plan good.
- **N3** It cannot replace tests or review.
- **N4** It should not own build, CI, deployment, or chat.

A VCS can guarantee the *mechanical* half: apply is total, nothing is lost, conflict is memoized, merge depends only on the set of changes. The *semantic* half is review.

## 6. Four design bets you have to make

1. **Patch or snapshot.**
   Patch semantics (Pijul) buy M2–M4, M6–M7 and cost compute: state is a join over history.
   Snapshot semantics (git, jj) are cheap but force 3-way merge and are order-dependent.
   Hybrid: snapshot storage, patch semantics in the index. The line-based patch graph is the expensive part; that is the research.
2. **What is a file.** Text = line-based patches. Binary = atomic whole-file change (two edits conflict, always). Directories and symlinks must be decided explicitly — jj still cannot resolve conflicts of that kind (issue #19).
3. **What conflict identity keys on.** Pair of change ids (Pijul) gives "resolved once, never again". Content (jj) gives less. Pair-keying requires M9 (stable change ids).
4. **How "no operation fails" survives concurrency without locks.** Needs a mergeable append-only op log (jj's model: concurrent ops form a divergent branch you integrate). The most underestimated piece.

## 7. Acceptance tests — a candidate system passes if these pass

1. Merge two overlapping edits → command exits 0; conflict is stored; working copy shows markers; repo is usable.
2. Resolve that conflict; bring the same two changes together again → it does not reappear. (pijul ✔, jj ✘)
3. Apply the two changes in both orders → same state id. (pijul ✔, jj ✘)
4. Try to reach a "dirty state that blocks the next command" → no such state exists.
5. Delete the working tree → state is fully reconstructible from the repository alone.
6. Two processes run commands at once → both succeed, no corruption, both in the log.
7. Restore any past state by id → works.
8. Undo the last 10 operations → all reversible.
9. Rewrite a landed change as an agent → refused without an explicit override.
10. Ask "what is not landed yet" → one query, not a walk over branches.
11. Every read has JSON output; nothing prompts.
12. After all of the above, no commit is unreachable.

## 8. If you build one

- **Start with the op log and the auto-snapshot.** They give O3, O4, O7 cheaply and remove most agent failure on their own. Neither needs the patch theory.
- **Then conflict as a value** keyed by pair of change ids (M6, M7). This is the differentiator over jj.
- **Then commutation** (M3, M4, M5). This is the hard part; budget for it.
- **Never ship a destructive command.** No reset, no force, no drop. Deletion is only garbage collection of unreachable content.
- **Decide the file model early** (text/binary/dir/symlink) — it constrains everything above.
- **Do not start from scratch for storage** unless you must: `jj-lib` and Pijul's `libpijul` are the two existing libraries to study.

---

## Current pick

- **Use now:** jj, over git storage, one workspace per agent, `immutable_heads` fence, serialized landing queue, agent id in the op log.
- **Model to copy:** Pijul — commuting changes, pair-keyed conflict resolution, order-preserving merge.
- **Copy from hg:** `absorb`, obsolescence markers, phases, revsets.
- **Do not build:** copies of the repository per agent.
