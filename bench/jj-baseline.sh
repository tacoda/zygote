#!/usr/bin/env bash
# Benchmark skeleton — PLAN.md Phase 1 ("storage decision + benchmark skeleton")
# feeding the §9 scale targets. Baseline latencies of common jj 0.48 ops on a
# synthetic repo with N changes.
# Usage: bash bench/jj-baseline.sh [N_CHANGES] [REPS]     (default: 100 10)
set -euo pipefail
N=${1:-100}
REPS=${2:-10}
R=$(mktemp -d /tmp/zygo-bench.XXXXXX)
cd "$R"
jj git init --colocate . >/dev/null 2>&1
jj config set --repo user.name bench >/dev/null 2>&1
jj config set --repo user.email bench@example.com >/dev/null 2>&1
printf 'seed\n' > f.txt
jj describe -m seed >/dev/null 2>&1
for i in $(seq 1 "$N"); do
  printf 'line %s\n' "$i" >> f.txt
  jj describe -m "change $i" >/dev/null 2>&1
  jj new >/dev/null 2>&1
done
echo "repo: $N changes in $R"

measure() { # label, then command...
  local label=$1; shift
  local times=()
  for r in $(seq 1 "$REPS"); do
    local t0 t1
    t0=$(date +%s%N)
    "$@" >/dev/null 2>&1
    t1=$(date +%s%N)
    times+=($(( (t1 - t0) / 1000000 )))
  done
  printf '%s\n' "${times[@]}" | sort -n | awk -v l="$label" '{a[NR]=$1} END {printf "%-10s min=%dms median=%dms max=%dms (n=%d)\n", l, a[1], a[int((NR+1)/2)], a[NR], NR}'
}

measure "jj log" jj log
measure "jj status" jj status
measure "jj diff" jj diff
measure "jj op log" jj op log
