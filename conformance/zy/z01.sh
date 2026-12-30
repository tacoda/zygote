#!/usr/bin/env bash
# Acceptance 1 (zygote): overlapping edits -> join exits 0, conflict is stored
# pair-keyed, repo stays usable.
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-zy-t01.XXXXXX); znew_repo "$R"
A=$(jget "$(zy "$R" new --intent 'change A')" change)
B=$(jget "$(zy "$R" new --intent 'change B')" change)
zy "$R" put "$A" fruit.txt $'apple\ngrape\norange\n' >/dev/null
zy "$R" put "$B" fruit.txt $'APPLE\nGRAPE\nORANGE\n' >/dev/null
out=$(zy "$R" join "$A" "$B") || fail "join exited $?"
jassert "$out" 'len(d["state"]["conflicts"]) == 1' || fail "conflict not stored in the join"
jassert "$out" 'd["state"]["conflicts"][0].startswith("cf_")' || fail "conflict id not pair-keyed form"
zy "$R" status >/dev/null || fail "repo wedged after conflict"
pass
