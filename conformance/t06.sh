#!/usr/bin/env bash
# Acceptance 6: two processes run commands at once -> both succeed, no
# corruption, both recorded in the operation log.
set +e
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-conf-t06.XXXXXX)
new_repo "$R"; cd "$R"
printf 'base\n' > f.txt
$JJ describe -m 'base' >/dev/null 2>&1
BASE=$($JJ log --no-graph -r @ -T 'change_id.short()')
$JJ workspace add "$R-ws1" -r "$BASE" >/dev/null 2>&1
$JJ workspace add "$R-ws2" -r "$BASE" >/dev/null 2>&1
( cd "$R-ws1"; printf 'a\n' > a.txt; $JJ describe -m 'w1' >/dev/null 2>&1; echo "$?" > "$R/rc1" ) &
( cd "$R-ws2"; printf 'b\n' > b.txt; $JJ describe -m 'w2' >/dev/null 2>&1; echo "$?" > "$R/rc2" ) &
wait
[ "$(cat "$R/rc1")" = 0 ] || fail "concurrent process 1 failed (rc=$(cat "$R/rc1"))"
[ "$(cat "$R/rc2")" = 0 ] || fail "concurrent process 2 failed (rc=$(cat "$R/rc2"))"
[ -n "$($JJ log --no-graph -r 'description(substring:"w1")' -T 'change_id.short()' 2>/dev/null)" ] || fail "w1 change missing"
[ -n "$($JJ log --no-graph -r 'description(substring:"w2")' -T 'change_id.short()' 2>/dev/null)" ] || fail "w2 change missing"
ops=$($JJ op log --no-graph -T 'id.short() ++ "\n"' 2>/dev/null | grep -c .)
[ "$ops" -ge 2 ] || fail "op log missing concurrent ops"
$JJ log >/dev/null 2>&1 || fail "repo corrupt after concurrent ops"
pass
