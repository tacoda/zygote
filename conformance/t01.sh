#!/usr/bin/env bash
# Acceptance 1: overlapping edits -> join exits 0, conflict is stored, working
# copy shows markers, repo stays usable.
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-conf-t01.XXXXXX)
setup_conflict_pair "$R"
$JJ new "$A" "$B" -m 'join A+B' >/dev/null 2>&1 && rc=0 || rc=$?
[ "$rc" -eq 0 ] || fail "join exited $rc"
$JJ log --no-graph -r @ -T 'self.conflict()' 2>/dev/null | grep -qx true || fail "conflict not stored in the join"
grep -q '<<<<<<<' fruit.txt || fail "no conflict markers in working copy"
$JJ new -m 'still usable' >/dev/null 2>&1 || fail "repo wedged after conflict"
pass
