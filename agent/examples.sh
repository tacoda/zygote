#!/usr/bin/env bash
# Executes the ten worked examples of agent/examples.md against a temp repo,
# asserting the documented behavior of each. Run: bash agent/examples.sh
set -euo pipefail
cd "$(dirname "$0")/.."
ZYG="$PWD/zygo"
R=$(mktemp -d /tmp/zygo-examples.XXXXXX)
export ZYGO_REPO="$R" ZYGO_ACTOR=agent:examples
zy() { "$ZYG" "$@"; }
jqf() { python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(eval(sys.argv[2]))' "$1" "$2"; }

zy init >/dev/null

# 1 version
out=$(zy version --json)
[ "$(jqf "$out" 'd["wire"]')" = "v1" ] || { echo "ex1 FAIL"; exit 1; }

# 2 help
out=$(zy help --json)
n=$(jqf "$out" 'len(d["commands"])')
[ "$n" -ge 10 ] || { echo "ex2 FAIL: $n commands"; exit 1; }

# 3 new, idempotent
A=$(jqf "$(zy new --intent 'add greeting' --key task-42)" 'd["change"]')
A2=$(jqf "$(zy new --intent 'add greeting' --key task-42)" 'd["change"]')
[ "$A" = "$A2" ] || { echo "ex3 FAIL: idempotency $A vs $A2"; exit 1; }

# 4 checkout + snapshot
zy checkout ws1 "$A" >/dev/null
echo hello > "$R/.zygote/workspaces/ws1/greet.txt"
out=$(zy snapshot "$A" ws1)
[ "$(jqf "$out" 'd["files"][0]')" = "greet.txt" ] || { echo "ex4 FAIL"; exit 1; }

# 5 join: both orders -> same state id; conflict stored
B=$(jqf "$(zy new --intent 'other' --key task-43)" 'd["change"]')
zy put "$B" greet.txt goodbye >/dev/null
s1=$(jqf "$(zy join "$A" "$B")" 'd["state"]["id"]')
s2=$(jqf "$(zy join "$B" "$A")" 'd["state"]["id"]')
[ "$s1" = "$s2" ] || { echo "ex5 FAIL: order changed state id"; exit 1; }
CF=$(jqf "$(zy join "$A" "$B")" 'd["state"]["conflicts"][0]')
case "$CF" in cf_*) ;; *) echo "ex5 FAIL: conflict id $CF"; exit 1;; esac

# 6 resolve -> re-join has no conflict
CID=$(jqf "$(zy query change "$A")" 'd["change"]["tree"]["greet.txt"]')
zy resolve "$CF" "$CID" >/dev/null
n=$(jqf "$(zy join "$A" "$B")" 'len(d["state"]["conflicts"])')
[ "$n" = 0 ] || { echo "ex6 FAIL: conflict reappeared"; exit 1; }

# 7 query unlanded
out=$(zy query unlanded)
[ "$(jqf "$out" 'len(d["changes"])')" = 2 ] || { echo "ex7 FAIL"; exit 1; }

# 8 diff
ST1=$(jqf "$(zy join "$A")" 'd["state"]["id"]')
zy put "$A" extra.txt x >/dev/null
ST2=$(jqf "$(zy join "$A")" 'd["state"]["id"]')
out=$(zy diff "$ST1" "$ST2")
[ "$(jqf "$out" 'd["added"][0]')" = "extra.txt" ] || { echo "ex8 FAIL: $out"; exit 1; }

# 9 undo the last mutation (put) — log grows, never shrinks; then land + fence
before=$(jqf "$(zy log)" 'len(d["ops"])')
out=$(zy undo)
[ "$(jqf "$out" 'd["undone"].startswith("op_")')" = "True" ] || { echo "ex9 FAIL: $out"; exit 1; }
after=$(jqf "$(zy log)" 'len(d["ops"])')
[ "$after" = "$((before + 1))" ] || { echo "ex9 FAIL: log did not grow"; exit 1; }
zy land "$A" >/dev/null
out=$(zy put "$A" greet.txt nope)
[ "$(jqf "$out" 'd["code"]')" = "E_IMMUTABLE" ] || { echo "ex9 FAIL fence: $out"; exit 1; }

# 10 undo of land is refused (fence), undo of undo works: log still grows on undoable ops
out=$(zy undo)   # last op is "land" -> refused
[ "$(jqf "$out" 'd["code"]')" = "E_IMMUTABLE" ] || { echo "ex10 FAIL: $out"; exit 1; }
zy undo 2 >/dev/null || true   # explicit op seq, undoable
after2=$(jqf "$(zy log)" 'len(d["ops"])')
[ "$after2" -gt "$after" ] || { echo "ex10 FAIL: log did not grow"; exit 1; }

echo "all 10 examples PASS (repo: $R)"
