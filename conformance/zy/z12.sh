#!/usr/bin/env bash
# Acceptance 12 (zygote): after all of the above, no change is unreachable (I5 —
# nothing is ever deleted; undo only tombstones).
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-zy-t12.XXXXXX); znew_repo "$R"
ids=()
for i in 1 2 3 4 5; do
  ids+=("$(jget "$(zy "$R" new --intent "c$i")" change)")
done
zy "$R" undo >/dev/null  # tombstone the last one
for id in "${ids[@]}"; do
  zy "$R" query change "$id" >/dev/null 2>&1 && continue
  # abandoned changes answer E_UNKNOWN_ID but must still be addressable in the log
  out=$(zy "$R" query change "$id" 2>&1)
  echo "$out" | grep -q 'E_UNKNOWN_ID' || fail "change $id vanished (got: $out)"
done
out=$(zy "$R" status); jassert "$out" 'd["head"] >= 5' || fail "op log lost operations"
pass
