#!/usr/bin/env bash
# Acceptance 3: applying two changes in both orders gives the same state id.
# (jj proxy for a content-derived state id: hash of the resulting tree content.)
source "$(dirname "$0")/lib.sh"
R1=$(mktemp -d /tmp/zygo-conf-t03a.XXXXXX); setup_pair "$R1"
$JJ new "$A" "$B" -m 'join A B' >/dev/null 2>&1
h1=$(content_hash)
R2=$(mktemp -d /tmp/zygo-conf-t03b.XXXXXX); setup_pair "$R2"
$JJ new "$B" "$A" -m 'join B A' >/dev/null 2>&1
h2=$(content_hash)
[ "$h1" = "$h2" ] || fail "application order changed the state: $h1 vs $h2"
pass
