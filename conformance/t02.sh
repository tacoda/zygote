#!/usr/bin/env bash
# Acceptance 2: resolve a conflict; bringing the same two changes together again
# must NOT re-conflict (resolution is pair-keyed). Expected miss for jj.
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-conf-t02.XXXXXX)
setup_conflict_pair "$R"
$JJ new "$A" "$B" -m 'join A+B' >/dev/null 2>&1
printf 'APPLE\nGRAPEFRUIT\nORANGE\n' > fruit.txt
$JJ describe -m 'resolved' >/dev/null 2>&1
$JJ log --no-graph -r @ -T 'self.conflict()' 2>/dev/null | grep -qx false || fail "resolution did not clear the conflict"
$JJ new "$A" "$B" -m 'join A+B again' >/dev/null 2>&1
if $JJ log --no-graph -r @ -T 'self.conflict()' 2>/dev/null | grep -qx true; then
  fail "conflict reappeared for the same change pair (resolution not pair-keyed)"
fi
pass
