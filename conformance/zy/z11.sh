#!/usr/bin/env bash
# Acceptance 11 (zygote): every read is JSON; nothing prompts (C3, C6).
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-zy-t11.XXXXXX); znew_repo "$R"
C=$(jget "$(zy "$R" new --intent c)" change)
zy "$R" put "$C" f.txt hi >/dev/null
ST=$(jget "$(zy "$R" join "$C")" 'd["state"]["id"]')
for cmd in "status" "log" "query not-landed" "query change $C" "query state $ST" "help --json" "version --json" "workspace list"; do
  out=$(zy "$R" $cmd < /dev/null) || fail "zygo $cmd exited $?"
  jassert "$out" "isinstance(d, dict)" || fail "zygo $cmd did not return a JSON object"
done
pass
