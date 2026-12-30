#!/usr/bin/env bash
# Acceptance 7: any past state restores by id.
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-conf-t07.XXXXXX)
new_repo "$R"; cd "$R"
printf 'v1\n' > f.txt
$JJ describe -m 'v1' >/dev/null 2>&1
C=$($JJ log --no-graph -r @ -T 'change_id.short()')
$JJ new -m 'v2 state' >/dev/null 2>&1
printf 'v2\n' > f.txt
$JJ describe -m 'v2' >/dev/null 2>&1
$JJ new "$C" -m 'back to v1' >/dev/null 2>&1 && rc=0 || rc=$?
[ "$rc" -eq 0 ] || fail "restore by change id failed (rc=$rc)"
grep -qx 'v1' f.txt || fail "working copy not at the restored state"
pass
