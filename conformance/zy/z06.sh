#!/usr/bin/env bash
# Acceptance 6 (zygote): two concurrent processes -> both succeed, both logged
# (I1 — the store lock serializes, never fails).
set +e
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-zy-t06.XXXXXX); znew_repo "$R"
( A=$(jget "$(zy "$R" new --intent w1)" change); zy "$R" put "$A" a.txt a >/dev/null 2>&1; echo "$?" > "$R/rc1" ) &
( B=$(jget "$(zy "$R" new --intent w2)" change); zy "$R" put "$B" b.txt b >/dev/null 2>&1; echo "$?" > "$R/rc2" ) &
wait
[ "$(cat "$R/rc1")" = 0 ] || fail "concurrent process 1 failed"
[ "$(cat "$R/rc2")" = 0 ] || fail "concurrent process 2 failed"
ops=$(jget "$(zy "$R" log)" 'len(d["ops"])')
[ "$ops" -ge 4 ] || fail "op log missing concurrent ops (ops=$ops)"
zy "$R" status >/dev/null 2>&1 || fail "repo corrupt after concurrent ops"
pass
