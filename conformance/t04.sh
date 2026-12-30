#!/usr/bin/env bash
# Acceptance 4: no "dirty state that blocks the next command" exists.
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-conf-t04.XXXXXX)
setup_conflict_pair "$R"
$JJ new "$A" "$B" -m 'join' >/dev/null 2>&1   # leaves an unresolved conflict
$JJ new -m 'cmd after conflict' >/dev/null 2>&1 && rc=0 || rc=$?
[ "$rc" -eq 0 ] || fail "command failed while conflict unresolved (rc=$rc)"
$JJ describe -m 'another cmd' >/dev/null 2>&1 || fail "describe failed with conflict present"
$JJ log >/dev/null 2>&1 || fail "log failed with conflict present"
pass
