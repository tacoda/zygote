#!/usr/bin/env bash
# Acceptance 5: delete the working tree -> the state is fully reconstructible
# from the repository alone.
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-conf-t05.XXXXXX)
new_repo "$R"; cd "$R"
printf 'hello\n' > f.txt
$JJ describe -m 'base' >/dev/null 2>&1
C=$($JJ log --no-graph -r @ -T 'change_id.short()')
$JJ workspace add "$R-ws" -r "$C" >/dev/null 2>&1
[ -f "$R-ws/f.txt" ] || fail "fresh workspace did not materialize files from the repo alone"
pass
