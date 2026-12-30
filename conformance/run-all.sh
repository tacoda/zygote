#!/usr/bin/env bash
# Run every conformance check: the 12 acceptance tests plus the delivery,
# zygod, GC, model-based, fault-injection, and 100-agent checks; then the
# agent examples. Usage: bash conformance/run-all.sh
set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
fail=0
for s in run-zygo.sh delivery.sh context.sh signing.sh zygod.sh gc.sh model.sh fault.sh parallel.sh; do
  out=$(bash "$HERE/$s" 2>&1); rc=$?
  if [ "$rc" -eq 0 ]; then
    printf 'ok   %-18s %s\n' "$s" "$(printf '%s' "$out" | tail -1)"
  else
    printf 'FAIL %-18s %s\n' "$s" "$(printf '%s' "$out" | tail -3)"
    fail=1
  fi
done
out=$(bash "$HERE/../agent/examples.sh" 2>&1); rc=$?
if [ "$rc" -eq 0 ]; then printf 'ok   %-18s %s\n' "examples.sh" "$(printf '%s' "$out" | tail -1)"; else printf 'FAIL examples.sh: %s\n' "$out"; fail=1; fi
exit $fail
