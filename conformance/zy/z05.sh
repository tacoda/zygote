#!/usr/bin/env bash
# Acceptance 5 (zygote): delete the workspace -> fully reconstructible from the
# repo alone (I7).
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-zy-t05.XXXXXX); znew_repo "$R"
C=$(jget "$(zy "$R" new --intent c)" change)
zy "$R" put "$C" f.txt $'hello\nworld\n' >/dev/null
ST=$(jget "$(zy "$R" join "$C")" 'd["state"]["id"]')
zy "$R" checkout w1 "$ST" >/dev/null
[ -f "$R/.zygote/workspaces/w1/f.txt" ] || fail "workspace did not materialize"
h1=$(cat "$R/.zygote/workspaces/w1/f.txt" | sha256sum | cut -d' ' -f1)
rm -rf "$R/.zygote/workspaces/w1"
zy "$R" checkout w1 "$ST" >/dev/null || fail "re-checkout failed"
h2=$(cat "$R/.zygote/workspaces/w1/f.txt" | sha256sum | cut -d' ' -f1)
[ "$h1" = "$h2" ] || fail "reconstructed content differs"
pass
