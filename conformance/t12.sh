#!/usr/bin/env bash
# Acceptance 12: after all of the above, no commit is unreachable.
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-conf-t12.XXXXXX)
new_repo "$R"; cd "$R"
printf 'x\n' > f.txt
$JJ describe -m 'base' >/dev/null 2>&1
ids=()
for i in 1 2 3 4 5; do
  $JJ new -m "c$i" >/dev/null 2>&1
  ids+=("$($JJ log --no-graph -r @ -T 'change_id.short()')")
done
for id in "${ids[@]}"; do
  $JJ log -r "$id" >/dev/null 2>&1 || fail "change $id became unreachable"
done
pass
