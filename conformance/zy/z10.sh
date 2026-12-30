#!/usr/bin/env bash
# Acceptance 10 (zygote): "what is not landed yet" is one query (I5).
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-zy-t10.XXXXXX); znew_repo "$R"
A=$(jget "$(zy "$R" new --intent a)" change)
B=$(jget "$(zy "$R" new --intent b)" change)
zy "$R" land "$A" >/dev/null
out=$(zy "$R" query not-landed)
n=$(jget "$out" 'len(d["changes"])')
[ "$n" = 1 ] || fail "not-landed should list exactly 1 change, got $n: $out"
got=$(jget "$out" 'd["changes"][0]')
[ "$got" = "$B" ] || fail "not-landed should be exactly B ($B), got $got"
pass
