#!/usr/bin/env bash
# Zygote conformance suite — the 12 acceptance tests of PROPERTIES.md §7.
# Usage: bash conformance/run.sh        (adapter: jj 0.48, override with JJ=...)
# Gate B: jj must score 11/12; the single expected miss is t02
# (pair-keyed conflict identity).
set -uo pipefail
cd "$(dirname "$0")"
pass=0; fail=0; declare -a lines
for t in t*.sh; do
  out=$(bash "$t" 2>&1); rc=$?
  if [ "$rc" -eq 0 ]; then pass=$((pass+1)); lines+=("  PASS  $t  $out")
  else fail=$((fail+1)); lines+=("  FAIL  $t  $out"); fi
done
echo "conformance run (adapter: ${JJ:-jj}): $pass passed, $fail failed of 12"
printf '%s\n' "${lines[@]}"
[ "$fail" -eq 0 ]
