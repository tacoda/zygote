#!/usr/bin/env bash
# Acceptance 8 (zygote): undo the last 10 operations -> all reversible, log intact.
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-zy-t08.XXXXXX); znew_repo "$R"
for i in $(seq 1 10); do zy "$R" new --intent "op $i" >/dev/null || fail "new #$i failed"; done
for i in $(seq 1 10); do zy "$R" undo >/dev/null || fail "undo #$i failed"; done
out=$(zy "$R" log); jassert "$out" 'len(d["ops"]) == 20' || fail "op log inconsistent after 10 undos"
zy "$R" status >/dev/null || fail "repo inconsistent after 10 undos"
pass
