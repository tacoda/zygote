#!/usr/bin/env bash
# Acceptance 8: undo the last 10 operations -> all reversible.
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-conf-t08.XXXXXX)
new_repo "$R"; cd "$R"
printf 'x\n' > f.txt
$JJ describe -m 'base' >/dev/null 2>&1
for i in $(seq 1 10); do $JJ new -m "op $i" >/dev/null 2>&1; done
for i in $(seq 1 10); do
  $JJ undo >/dev/null 2>&1 || fail "undo #$i failed"
done
$JJ log >/dev/null 2>&1 || fail "repo inconsistent after 10 undos"
pass
