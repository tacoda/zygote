#!/usr/bin/env bash
# Acceptance 7 (zygote): any past state restores by id.
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-zy-t07.XXXXXX); znew_repo "$R"
C1=$(jget "$(zy "$R" new --intent v1)" change)
zy "$R" put "$C1" f.txt $'v1\n' >/dev/null
ST1=$(jget "$(zy "$R" join "$C1")" 'd["state"]["id"]')
C2=$(jget "$(zy "$R" new --intent v2)" change)
zy "$R" put "$C2" f.txt $'v2\n' >/dev/null
ST2=$(jget "$(zy "$R" join "$C2")" 'd["state"]["id"]')
zy "$R" checkout w "$ST1" >/dev/null || fail "restore by state id failed"
grep -qx 'v1' "$R/.zygote/workspaces/w/f.txt" || fail "workspace not at the restored state"
zy "$R" checkout w "$ST2" >/dev/null
grep -qx 'v2' "$R/.zygote/workspaces/w/f.txt" || fail "second restore failed"
pass
