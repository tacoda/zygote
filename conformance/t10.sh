#!/usr/bin/env bash
# Acceptance 10: "what is not landed yet" is one query, not a walk over branches.
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-conf-t10.XXXXXX)
new_repo "$R"; cd "$R"
printf 'x\n' > f.txt
$JJ describe -m 'base' >/dev/null 2>&1
$JJ bookmark create landed -r @ >/dev/null 2>&1
$JJ new -m 'c1' >/dev/null 2>&1
$JJ new -m 'c2' >/dev/null 2>&1
$JJ new -m 'c3' >/dev/null 2>&1
out=$($JJ log --no-graph -r 'all() ~ ancestors(landed())' -T 'description.first_line() ++ "\n"' 2>/dev/null)
for c in c1 c2 c3; do echo "$out" | grep -qx "$c" || fail "unlanded change $c missing from query"; done
echo "$out" | grep -qx 'base' && fail "landed change leaked into the not-landed query"
pass
