#!/usr/bin/env bash
# Acceptance 9: rewriting a landed change is refused without an explicit override.
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-conf-t09.XXXXXX)
new_repo "$R"; cd "$R"
printf 'x\n' > f.txt
$JJ describe -m 'base' >/dev/null 2>&1
$JJ bookmark create landed -r @ >/dev/null 2>&1
out=$($JJ rebase -r @- -d 'root()' 2>&1) && rc=0 || rc=$?
[ "$rc" -ne 0 ] || fail "rewrite of a landed change was allowed"
echo "$out" | grep -qi 'immutable' || fail "no immutable refusal, got: $out"
pass
