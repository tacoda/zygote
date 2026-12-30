#!/usr/bin/env bash
# Acceptance 3 (zygote): both application orders -> same state id (L1/L4).
# Same repo, same pair — the conflict ids are pair-keyed, so order cannot
# change the state id.
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-zy-t03.XXXXXX); znew_repo "$R"
A=$(jget "$(zy "$R" new --intent a)" change)
B=$(jget "$(zy "$R" new --intent b)" change)
zy "$R" put "$A" f.txt $'l1\nl2-A\nl3\n' >/dev/null
zy "$R" put "$B" f.txt $'l1\nl2\nl3-B\n' >/dev/null
h1=$(jget "$(zy "$R" join "$A" "$B")" 'd["state"]["id"]')
h2=$(jget "$(zy "$R" join "$B" "$A")" 'd["state"]["id"]')
[ "$h1" = "$h2" ] || fail "application order changed the state id: $h1 vs $h2"
pass
