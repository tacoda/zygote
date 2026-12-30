#!/usr/bin/env bash
# Acceptance 9 (zygote): rewriting a landed change is refused (I4, E_IMMUTABLE).
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-zy-t09.XXXXXX); znew_repo "$R"
C=$(jget "$(zy "$R" new --intent c)" change)
zy "$R" land "$C" >/dev/null || fail "land failed"
out=$(zy "$R" put "$C" f.txt nope 2>&1); rc=$?
[ "$rc" -eq 0 ] || fail "put on landed change exited $rc (want structured error, rc 0)"
jassert "$out" 'd["code"] == "E_IMMUTABLE"' || fail "expected E_IMMUTABLE, got: $out"
pass
