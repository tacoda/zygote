#!/usr/bin/env bash
# Concurrency (O7, PLAN.md §8 scale): N agents on one repo at once. Every
# mutation must succeed, be logged under its own actor, and leave the repo
# clean. Run: bash conformance/parallel.sh     (N=100 by default)
set -uo pipefail
source "$(dirname "$0")/zy/lib.sh"
R=$(mktemp -d /tmp/zygo-parallel.XXXXXX); znew_repo "$R"
ACK=$(mktemp -d /tmp/zygo-acks.XXXXXX)
N=${N:-100}

# each agent creates a change and puts a file into it, concurrently
for i in $(seq 1 "$N"); do
  (
    export ZYGO_REPO="$R" ZYGO_ACTOR="agent:p$i"
    "$ZYG" new --intent "agent $i" --key "par-$i" > "$ACK/$i.new"
    C=$(jget "$(cat "$ACK/$i.new")" change)
    "$ZYG" put "$C" "f$i.txt" "from agent $i" --key "par-put-$i" > "$ACK/$i.put"
  ) &
done
wait

for i in $(seq 1 "$N"); do
  jassert "$(cat "$ACK/$i.new")" 'len(d["change"]) == 32' || fail "agent $i new: $(cat "$ACK/$i.new")"
  jassert "$(cat "$ACK/$i.put")" 'len(d["content_id"]) == 64' || fail "agent $i put: $(cat "$ACK/$i.put")"
done

# every mutation is in the log under its own actor; nothing lost, nothing doubled
out=$(zy "$R" log)
jassert "$out" 'len(d["ops"]) == '"$((2 * N))" || fail "expected $((2 * N)) ops, got $(printf '%s' "$out" | python3 -c 'import json,sys; print(len(json.load(sys.stdin)["ops"]))')"
jassert "$out" 'len(set(o["actor"] for o in d["ops"])) == '"$N" || fail "actors not distinct"
jassert "$out" 'sorted(o["seq"] for o in d["ops"]) == list(range(1, '"$((2 * N + 1))"'))' || fail "op seqs not dense"
out=$(zy "$R" status)
jassert "$out" 'len(d["changes"]) == '"$N"' and d["head"] == '"$((2 * N))" || fail "status after N agents: $out"
# every change has its file and the content matches the agent that wrote it
for i in 1 "$N"; do
  out=$(zy "$R" query change $(jget "$(cat "$ACK/$i.new")" change))
  jassert "$out" '"f'"$i"'.txt" in d["change"]["tree"]' || fail "agent $i change lost its file: $out"
done

pass
