#!/usr/bin/env bash
# GC by reachability (I5): unreachable derived state caches and orphan content
# are collected; changes, conflicts, resolutions, candidates, evidence,
# annotations, operations, and reachable states/contents are kept.
# Run: bash conformance/gc.sh
set -uo pipefail
source "$(dirname "$0")/zy/lib.sh"
R=$(mktemp -d /tmp/zygo-gc.XXXXXX); znew_repo "$R"

A=$(jget "$(zy "$R" new --intent a)" change)
B=$(jget "$(zy "$R" new --intent b)" change)
zy "$R" put "$A" f.txt aaa >/dev/null
zy "$R" put "$B" f.txt bbb >/dev/null
out=$(zy "$R" join "$A" "$B")
ST1=$(jget "$out" 'd["state"]["id"]')
CF1=$(jget "$out" 'd["state"]["conflicts"][0]')
C=$(jget "$(zy "$R" new --intent c)" change)
zy "$R" put "$C" g.txt ccc >/dev/null
out=$(zy "$R" candidate new "$C")
CD=$(jget "$out" 'd["candidate"]["id"]')
ST2=$(jget "$out" 'd["candidate"]["state_id"]')
zy "$R" evidence record "$ST2" --check tests --verdict pass --log log://g >/dev/null || fail "evidence"
zy "$R" annotate "$C" g.txt --body "keep me" >/dev/null || fail "annotate"
CID_C=$(jget "$(zy "$R" query change "$C")" 'd["change"]["tree"]["g.txt"]')

# an orphan content blob (e.g. left by a crash between write and record)
ORPHAN=0000000000000000000000000000000000000000000000000000000000000000
printf 'orphan' > "$R/.zygote/contents/$ORPHAN"
OPS_BEFORE=$(jget "$(zy "$R" log)" 'len(d["ops"])')

# dry run: reports the same removals, changes nothing
out=$(zy "$R" gc --dry-run)
jassert "$out" 'd["dry_run"] == True' || fail "dry-run flag: $out"
jassert "$out" 'd["removed_objects"] == ["'"$ST1"'"]' || fail "dry-run objects: $out"
jassert "$out" 'd["removed_contents"] == ["'"$ORPHAN"'"]' || fail "dry-run contents: $out"
[ -f "$R/.zygote/objects/$ST1.json" ] || fail "dry-run removed a state object"
[ -f "$R/.zygote/contents/$ORPHAN" ] || fail "dry-run removed content"
jassert "$(zy "$R" log)" 'len(d["ops"]) == '"$OPS_BEFORE" || fail "dry-run recorded an op"

# real run
out=$(zy "$R" gc)
jassert "$out" 'd["dry_run"] == False' || fail "gc flag: $out"
jassert "$out" 'd["removed_objects"] == ["'"$ST1"'"]' || fail "gc objects: $out"
jassert "$out" 'd["removed_contents"] == ["'"$ORPHAN"'"]' || fail "gc contents: $out"
[ ! -f "$R/.zygote/objects/$ST1.json" ] || fail "gc kept the unreachable state $ST1"
[ ! -f "$R/.zygote/contents/$ORPHAN" ] || fail "gc kept the orphan content"
[ -f "$R/.zygote/objects/$ST2.json" ] || fail "gc removed the state referenced by a candidate"
[ -f "$R/.zygote/objects/$CF1.json" ] || fail "gc removed a conflict"
for id in "$A" "$B" "$C" "$CD"; do [ -f "$R/.zygote/objects/$id.json" ] || fail "gc removed $id"; done
jassert "$(zy "$R" log)" 'len(d["ops"]) == '"(($OPS_BEFORE + 1))" || fail "gc did not record an op"
jassert "$(zy "$R" log)" 'd["ops"][-1]["command"] == "gc"' || fail "gc op not last"

# reachable things still resolve; collected cache does not
jassert "$(zy "$R" query state "$ST2")" 'd["state"]["id"] == "'"$ST2"'"' || fail "kept state unreadable"
jassert "$(zy "$R" query state "$ST1")" 'd["code"] == "E_UNKNOWN_ID"' || fail "collected state still present"
jassert "$(zy "$R" cat "$CID_C")" 'd["content"] == "ccc"' || fail "reachable content unreadable"
jassert "$(zy "$R" query annotations "$C")" 'len(d["annotations"]) == 1' || fail "annotation lost"
jassert "$(zy "$R" query evidence "$ST2")" 'len(d["evidence"]) == 1' || fail "evidence lost"
jassert "$(zy "$R" query landed-trace "$CD")" 'd["state_id"] == "'"$ST2"'"' || fail "candidate trace lost"

# idempotent: a second run finds nothing to remove
out=$(zy "$R" gc)
jassert "$out" 'd["removed_objects"] == [] and d["removed_contents"] == []' || fail "second gc: $out"

# gc is not undoable; earlier operations still are (undo restores, never destroys)
jassert "$(zy "$R" undo)" 'd["code"] == "E_INVALID_ARG"' || fail "undo of gc should be refused"
PSEQ=$(jget "$(zy "$R" log)" 'next(o["seq"] for o in d["ops"] if o["command"] == "annotate")')
zy "$R" undo "$PSEQ" >/dev/null || fail "undo annotate after gc failed"
jassert "$(zy "$R" query annotations "$C")" 'd["annotations"][0]["superseded"] == True' || fail "undo after gc broken"

pass
