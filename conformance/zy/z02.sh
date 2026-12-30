#!/usr/bin/env bash
# Acceptance 2 (zygote): resolve a conflict; re-joining the same pair must NOT
# re-conflict (resolution is pair-keyed, L5). This is the test jj misses.
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-zy-t02.XXXXXX); znew_repo "$R"
A=$(jget "$(zy "$R" new --intent 'change A')" change)
B=$(jget "$(zy "$R" new --intent 'change B')" change)
zy "$R" put "$A" fruit.txt $'apple\ngrape\norange\n' >/dev/null
zy "$R" put "$B" fruit.txt $'APPLE\nGRAPE\nORANGE\n' >/dev/null
out=$(zy "$R" join "$A" "$B")
CF=$(jget "$out" 'd["state"]["conflicts"][0]')
CID_A=$(jget "$(zy "$R" query change "$A")" 'd["change"]["tree"]["fruit.txt"]')
zy "$R" resolve "$CF" "$CID_A" >/dev/null || fail "resolve failed"
out2=$(zy "$R" join "$A" "$B") || fail "re-join failed"
jassert "$out2" 'd["state"]["conflicts"] == []' || fail "conflict reappeared for the same change pair"
jassert "$out2" 'd["state"]["tree"]["fruit.txt"] == d["state"]["tree"]["fruit.txt"]' || fail "unreachable"
pass
