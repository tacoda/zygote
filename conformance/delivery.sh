#!/usr/bin/env bash
# Delivery-layer checks beyond the 12 acceptance tests (PLAN.md Phase 4 + Gate E):
# structured intent record, conflict work items, content-anchored annotations,
# policy/ACL, landed-trace. Run: bash conformance/delivery.sh
set -uo pipefail
source "$(dirname "$0")/zy/lib.sh"

R=$(mktemp -d /tmp/zygo-delivery.XXXXXX); znew_repo "$R"

# --- structured intent record (C5) -------------------------------------------
A=$(jget "$(zy "$R" new --intent 'fix: fruit salad' --why 'tests fail on grape' --ref task-12 --ref url:example)" change)
out=$(zy "$R" query change "$A")
jassert "$out" 'd["change"]["intent"] == "fix: fruit salad"' || fail "intent summary: $out"
jassert "$out" 'd["change"]["why"] == "tests fail on grape"' || fail "why: $out"
jassert "$out" 'd["change"]["refs"] == ["task-12", "url:example"]' || fail "refs: $out"
out=$(zy "$R" describe "$A" --message 'fix: fruit salad v2' --why 'updated why' --ref issue-9)
jassert "$out" 'd["change"]["why"] == "updated why"' || fail "describe why: $out"
jassert "$out" 'd["change"]["refs"] == ["issue-9"]' || fail "describe refs: $out"

# --- conflict as a work item (C3) --------------------------------------------
B=$(jget "$(zy "$R" new --intent 'other fruit')" change)
zy "$R" put "$A" fruit.txt $'apple\ngrape\norange\n' >/dev/null
zy "$R" put "$B" fruit.txt $'APPLE\nGRAPE\nORANGE\n' >/dev/null
out=$(zy "$R" join "$A" "$B")
CF=$(jget "$out" 'd["state"]["conflicts"][0]')
out=$(zy "$R" conflict list)
jassert "$out" 'len(d["conflicts"]) == 1 and d["conflicts"][0]["status"] == "open" and d["conflicts"][0]["owner"] == ""' || fail "conflict list open: $out"
zy "$R" conflict assign "$CF" --owner agent:alice >/dev/null || fail "assign failed"
out=$(zy "$R" conflict list)
jassert "$out" 'd["conflicts"][0]["owner"] == "agent:alice"' || fail "assign owner: $out"
zy "$R" join "$A" "$B" >/dev/null
out=$(zy "$R" conflict list)
jassert "$out" 'd["conflicts"][0]["owner"] == "agent:alice"' || fail "owner lost on re-join: $out"
out=$(zy "$R" conflict close "$CF")
jassert "$out" 'd["code"] == "E_INVALID_ARG"' || fail "close before resolve: $out"
CID_A=$(jget "$(zy "$R" query change "$A")" 'd["change"]["tree"]["fruit.txt"]')
zy "$R" resolve "$CF" "$CID_A" >/dev/null || fail "resolve failed"
out=$(zy "$R" conflict list)
jassert "$out" 'd["conflicts"][0]["status"] == "resolved" and d["conflicts"][0]["resolved"] == True' || fail "resolved status: $out"
zy "$R" conflict close "$CF" >/dev/null || fail "close failed"
out=$(zy "$R" conflict list)
jassert "$out" 'd["conflicts"][0]["status"] == "closed"' || fail "closed status: $out"

# --- annotations anchored to (change, content), never a line ----------------
out=$(zy "$R" annotate "$A" fruit.txt --body 'this line is wrong')
jassert "$out" 'd["annotation"]["id"].startswith("an_") and d["annotation"]["content_id"] == "'"$CID_A"'"' || fail "annotate: $out"
out=$(zy "$R" query annotations "$A")
jassert "$out" 'len(d["annotations"]) == 1 and d["annotations"][0]["body"] == "this line is wrong"' || fail "query annotations: $out"
out=$(zy "$R" query annotations "$A" --path fruit.txt)
jassert "$out" 'len(d["annotations"]) == 1' || fail "annotations by path: $out"
out=$(zy "$R" query annotations "$A" --path nope.txt)
jassert "$out" 'd["code"] == "E_UNKNOWN_ID"' || fail "annotations unknown path: $out"
zy "$R" undo >/dev/null || fail "undo annotate failed"   # last op is annotate
out=$(zy "$R" query annotations "$A")
jassert "$out" 'len(d["annotations"]) == 1 and d["annotations"][0]["superseded"] == True' || fail "undo annotate: $out"

# --- landed-trace (Gate E) and policy/ACL (C12) -------------------------------
R2=$(mktemp -d /tmp/zygo-delivery2.XXXXXX); znew_repo "$R2"
C=$(jget "$(zy "$R2" new --intent 'change C')" change)
zy "$R2" put "$C" f.txt $'one\n' >/dev/null
out=$(zy "$R2" candidate new --base '' "$C")
CD=$(jget "$out" 'd["candidate"]["id"]')
ST=$(jget "$out" 'd["candidate"]["state_id"]')
zy "$R2" evidence record "$ST" --check tests --verdict pass --log log://1 >/dev/null || fail "evidence record failed"
out=$(zy "$R2" query landed-trace "$CD")
jassert "$out" 'd["landed"] == False and d["candidate"] == "'"$CD"'" and d["state_id"] == "'"$ST"'"' || fail "trace before land: $out"
jassert "$out" 'len(d["evidence"]) == 1 and d["evidence"][0]["verdict"] == "pass" and d["evidence"][0]["actor"] == "agent:conformance"' || fail "trace evidence: $out"
zy "$R2" land "$CD" >/dev/null || fail "land candidate failed"
out=$(zy "$R2" query landed-trace "$CD")
jassert "$out" 'd["landed"] == True and len(d["landings"]) == 1 and len(d["changes"]) == 1' || fail "trace after land: $out"
jassert "$out" 'd["landings"][0]["actor"] == "agent:conformance" and d["landings"][0]["op"].startswith("op_")' || fail "trace landings: $out"
# a change landed as part of a candidate is landed, fenced, and traces to that candidate
out=$(zy "$R2" query landed-trace "$C")
jassert "$out" 'd["landed"] == True and d["candidate"] == "'"$CD"'" and len(d["landings"]) == 1' || fail "trace of a candidate-landed change: $out"
out=$(zy "$R2" query unlanded)
jassert "$out" '"'"$C"'"' not in d["changes"]' || fail "unlanded still lists a candidate-landed change: $out"
out=$(zy "$R2" query not-landed)
jassert "$out" '"'"$C"'"' not in d["changes"]' || fail "not-landed still lists a candidate-landed change: $out"
out=$(zy "$R2" put "$C" f.txt nope)
jassert "$out" 'd["code"] == "E_IMMUTABLE"' || fail "candidate-landed change is not fenced: $out"
out=$(zy "$R2" query candidates)
jassert "$out" 'any(c["id"] == "'"$CD"'" and c["landed"] == True for c in d["candidates"])' || fail "candidates query: $out"
C2=$(jget "$(zy "$R2" new --intent 'change D')" change)
out=$(zy "$R2" candidate new --base "$CD" "$C2")
jassert "$out" 'd["code"] == "E_INVALID_ARG"' || fail "non-change --base accepted: $out"
out=$(zy "$R2" candidate new)
jassert "$out" 'd["code"] == "E_INVALID_ARG"' || fail "candidate new without changes: $out"
zy "$R2" land "$C2" >/dev/null || fail "land change failed"
out=$(zy "$R2" query landed-trace "$C2")
jassert "$out" 'd["landed"] == True and d["candidate"] == "" and d["state_id"].startswith("st_")' || fail "trace by change: $out"

out=$(zy "$R2" policy show)
jassert "$out" 'd["policy"]["default_role"] == "admin"' || fail "default policy: $out"
zy "$R2" policy set --default-role write --grant agent:admin=admin --grant agent:lander=land --protect secrets/ >/dev/null || fail "policy set failed"
C3=$(jget "$(zy "$R2" new --intent 'change E')" change)
out=$(ZYGO_REPO="$R2" ZYGO_ACTOR=agent:conformance "$ZYG" land "$C3")
jassert "$out" 'd["code"] == "E_POLICY_DENIED"' || fail "land denied: $out"
out=$(ZYGO_REPO="$R2" ZYGO_ACTOR=agent:lander "$ZYG" land "$C3")
jassert "$out" "\"$C3\" in d[\"landed\"]" || fail "granted land: $out"
out=$(ZYGO_REPO="$R2" ZYGO_ACTOR=agent:conformance "$ZYG" put "$C3" secrets/key.txt nope)
jassert "$out" 'd["code"] == "E_POLICY_DENIED"' || fail "protected write denied: $out"
C4=$(jget "$(zy "$R2" new --intent 'change F')" change)
out=$(ZYGO_REPO="$R2" ZYGO_ACTOR=agent:admin "$ZYG" put "$C4" secrets/key.txt ok)
jassert "$out" 'd["content_id"] != ""' || fail "admin protected write: $out"
out=$(ZYGO_REPO="$R2" ZYGO_ACTOR=agent:conformance "$ZYG" policy set --default-role admin)
jassert "$out" 'd["code"] == "E_POLICY_DENIED"' || fail "policy set denied for non-admin: $out"

# --- undo of a policy set restores the previous policy ------------------------
PSEQ=$(jget "$(zy "$R2" log)" 'next(o["seq"] for o in d["ops"] if o["command"] == "policy set")')
zy "$R2" undo "$PSEQ" >/dev/null || fail "undo policy set failed"
out=$(ZYGO_REPO="$R2" ZYGO_ACTOR=agent:conformance "$ZYG" policy show)
jassert "$out" 'd["policy"]["default_role"] == "admin"' || fail "undo policy set did not restore: $out"
out=$(ZYGO_REPO="$R2" ZYGO_ACTOR=agent:conformance "$ZYG" land "$C3")
jassert "$out" "\"$C3\" in d[\"landed\"]" || fail "default policy restored but land still denied: $out"

pass
