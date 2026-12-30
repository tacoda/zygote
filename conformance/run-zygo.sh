#!/usr/bin/env bash
# Zygote-native conformance suite — the 12 acceptance tests of PROPERTIES.md §7
# run against the zygo CLI itself (Gate C), not the jj stand-in.
# Usage: bash conformance/run-zygo.sh     (adapter: the built zygo binary,
#         override with ZYG=/path/to/zygo)
set -uo pipefail
cd "$(dirname "$0")"
pass=0; fail=0; declare -a lines
for t in zy/z*.sh; do
  out=$(bash "$t" 2>&1); rc=$?
  if [ "$rc" -eq 0 ]; then pass=$((pass+1)); lines+=("  PASS  $t  $out")
  else fail=$((fail+1)); lines+=("  FAIL  $t  $out"); fi
done
echo "conformance run (adapter: zygo ${ZYG:-built}): $pass passed, $fail failed of 12"
printf '%s\n' "${lines[@]}"
{ echo "conformance run (adapter: zygo ${ZYG:-built}): $pass passed, $fail failed of 12"
  printf '%s\n' "${lines[@]}"; } > last-run-zygo.txt
[ "$fail" -eq 0 ]
