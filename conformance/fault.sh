#!/usr/bin/env bash
# Fault injection (PLAN.md §7): kill -9 agents mid-mutation, then reopen.
# The repo must open to a consistent state (no torn files, head == ops, every
# referenced content present), and retrying killed mutations with the same
# --key must converge (C4). Run: bash conformance/fault.sh
set -uo pipefail
source "$(dirname "$0")/zy/lib.sh"
R=$(mktemp -d /tmp/zygo-fault.XXXXXX); znew_repo "$R"
C=$(jget "$(zy "$R" new --intent base)" change)

# 1. 40 keyed puts, each killed after a random short delay
for i in $(seq 1 40); do
  ZYGO_REPO="$R" "$ZYG" put "$C" "f$((i % 3)).txt" "v$i" --key "k$i" >/dev/null 2>&1 &
  pid=$!
  delay=$(python3 -c 'import random; print(random.uniform(0.0, 0.03))')
  sleep "$delay"
  kill -9 "$pid" 2>/dev/null || true
  wait "$pid" 2>/dev/null || true
done

# 2. the repo reopens: reads answer structured JSON, no torn or half-applied state
out=$(zy "$R" status); jassert "$out" '"head" in d and "landed" in d' || fail "status after kills: $out"
head=$(jget "$out" head)
out=$(zy "$R" log)
jassert "$out" 'all(o["id"].startswith("op_") for o in d["ops"])' || fail "log after kills: $out"
jassert "$out" "len(d[\"ops\"]) == $head" || fail "head ($head) does not match the op files: $out"
jassert "$out" 'sorted(o["seq"] for o in d["ops"]) == list(range(1, '"$head"' + 1))' || fail "op seqs not dense: $out"

# 3. the change tree never references missing content
out=$(zy "$R" query change "$C")
for cid in $(printf '%s' "$out" | python3 -c 'import json,sys; print(" ".join(json.load(sys.stdin)["change"]["tree"].values()))'); do
  [ -f "$R/.zygote/contents/$cid" ] || fail "change tree references missing content $cid"
done

# 4. retry every killed keyed mutation: same key + same input converges
for i in $(seq 1 39); do
  out=$(zy "$R" put "$C" "f$((i % 3)).txt" "v$i" --key "k$i")
  jassert "$out" '"content_id" in d' || fail "retry k$i: $out"
done
out=$(zy "$R" put "$C" "f1.txt" "v40" --key "k40")
jassert "$out" '"content_id" in d' || fail "retry k40: $out"
# the last retry writing each file wins: f0 <- v39, f1 <- v40, f2 <- v38
out=$(zy "$R" query change "$C")
jassert "$out" 'sorted(d["change"]["tree"].keys()) == ["f0.txt", "f1.txt", "f2.txt"]' || fail "tree after retries: $out"
for pair in "f0:39" "f1:40" "f2:38"; do
  f=${pair%%:*}; i=${pair##*:}
  cid=$(printf '%s' "$out" | python3 -c 'import json,sys; print(json.load(sys.stdin)["change"]["tree"]["'"$f"'.txt"])')
  got=$(zy "$R" cat "$cid" | python3 -c 'import json,sys; print(json.load(sys.stdin)["content"])')
  [ "$got" = "v$i" ] || fail "$f.txt holds $got, want v$i"
done

# 5. normal mutations still work
out=$(zy "$R" new --intent after-chaos)
jassert "$out" '"change" in d' || fail "new after chaos: $out"

pass
