#!/usr/bin/env bash
# Acceptance 4 (zygote): every command returns valid JSON and exit 0 — no dirty
# state that blocks the next command (C3, I7).
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-zy-t04.XXXXXX); znew_repo "$R"
out=$(zy "$R" status); jassert "$out" 'd["version"] == "v1"' || fail "status not JSON v1"
out=$(zy "$R" log); jassert "$out" 'd["version"] == "v1"' || fail "log not JSON v1"
out=$(zy "$R" query not-landed); jassert "$out" 'd["version"] == "v1"' || fail "query not JSON v1"
C=$(jget "$(zy "$R" new --intent x)" change)
zy "$R" put "$C" f.txt hello >/dev/null || fail "put after reads failed"
pass
