#!/usr/bin/env bash
# Context as first-class objects (PLAN.md §4.4): sessions, append-only logs,
# operation attribution, evidence links, undo, GC. Run: bash conformance/context.sh
set -uo pipefail
source "$(dirname "$0")/zy/lib.sh"
R=$(mktemp -d /tmp/zygo-context.XXXXXX); znew_repo "$R"
ctx() { local ss="$1"; shift; ZYGO_REPO="$R" ZYGO_ACTOR=agent:ctx ZYGO_SESSION="$ss" "$ZYG" "$@"; }

# --- session start / unknown session refused --------------------------------
out=$(zy "$R" session start --intent "implement greeting" --model "demo-model" --workspace ws1)
SS=$(jget "$out" 'd["session"]["id"]')
jassert "$out" 'd["session"]["intent"] == "implement greeting" and d["session"]["model"] == "demo-model" and d["session"]["ended_ns"] == 0 and d["session"]["workspace"] == "ws1"' || fail "session start: $out"
case "$SS" in ss_*) ;; *) fail "session id: $SS";; esac
out=$(zy "$R" session start)
jassert "$out" 'd["code"] == "E_INVALID_ARG"' || fail "session start without --intent: $out"

# --- operation attribution: ZYGO_SESSION env and --session flag -------------
C=$(jget "$(ctx "$SS" new --intent "add greet")" change)
zy "$R" put "$C" greet.txt hello --session "$SS" >/dev/null || fail "put with --session"
out=$(zy "$R" log)
jassert "$out" 'sum(1 for o in d["ops"] if o["session"] == "'"$SS"'" and o["command"] in ("new", "put")) == 2' || fail "ops not attributed to the session: $out"
out=$(zy "$R" put "$C" greet.txt nope --session ss_doesnotexist)
jassert "$out" 'd["code"] == "E_UNKNOWN_ID"' || fail "unknown session accepted: $out"

# --- logs: inline body, file payload (content store), refs ------------------
L1=$(jget "$(ctx "$SS" session append "$SS" --kind note --body "starting work")" 'd["log"]["id"]')
jassert "$(ctx "$SS" query logs "$SS")" 'd["logs"][0]["id"] == "'"$L1"'" and d["logs"][0]["seq"] == 1 and d["logs"][0]["kind"] == "note" and d["logs"][0]["body"] == "starting work"' || fail "note log"
printf 'test output: 1 passed\n' > "$R/capture.txt"
out=$(ctx "$SS" session append "$SS" --kind output --file "$R/capture.txt" --ref "$C")
L2=$(jget "$out" 'd["log"]["id"]')
CID=$(jget "$out" 'd["log"]["content_id"]')
jassert "$out" 'd["log"]["seq"] == 2 and d["log"]["content_id"] != "" and d["log"]["refs"] == ["'"$C"'"] and d["log"]["body"] == ""' || fail "file log: $out"
jassert "$(zy "$R" cat "$CID")" 'd["content"] == "test output: 1 passed\n"' || fail "log content not in the content store"
jassert "$(ctx "$SS" query logs "$SS")" 'len(d["logs"]) == 2' || fail "query logs"
jassert "$(ctx "$SS" query logs "$SS" --kind note)" 'len(d["logs"]) == 1 and d["logs"][0]["id"] == "'"$L1"'"' || fail "filter --kind"
jassert "$(ctx "$SS" query logs "$SS" --ref "$C")" 'len(d["logs"]) == 1 and d["logs"][0]["id"] == "'"$L2"'"' || fail "filter --ref"
out=$(ctx "$SS" session append "$SS" --kind note)
jassert "$out" 'd["code"] == "E_INVALID_ARG"' || fail "append without body/file: $out"

# --- session show / list -----------------------------------------------------
out=$(zy "$R" session show "$SS")
jassert "$out" 'd["session"]["id"] == "'"$SS"'" and len(d["logs"]) == 2 and len(d["changes"]) == 1 and d["changes"][0] == "'"$C"'" and len(d["ops"]) >= 4' || fail "session show: $out"
out=$(zy "$R" session list)
jassert "$out" 'any(s["id"] == "'"$SS"'" and s["open"] == True and s["logs"] == 2 and s["ops"] >= 4 and s["changes"] == ["'"$C"'"] for s in d["sessions"])' || fail "session list: $out"
out=$(zy "$R" status)
jassert "$out" 'd["sessions"] == ["'"$SS"'"] and d["logs"] == 2' || fail "status context fields: $out"

# --- evidence --log links a captured log entry -------------------------------
ST=$(jget "$(zy "$R" join "$C")" 'd["state"]["id"]')
out=$(zy "$R" evidence record "$ST" --check tests --verdict pass --log "$L2")
jassert "$out" 'd["evidence"]["log_ref"] == "'"$L2"'"' || fail "evidence log link: $out"
jassert "$(zy "$R" query evidence "$ST")" 'd["evidence"][0]["log_ref"] == "'"$L2"'"' || fail "evidence readback"
out=$(zy "$R" evidence record "$ST" --check tests --verdict pass --log lg_000000000000)
jassert "$out" 'd["code"] == "E_UNKNOWN_ID"' || fail "missing log entry accepted: $out"

# --- undo: append supersedes, end restores, start tombstones -----------------
ASEQ=$(jget "$(zy "$R" log)" 'max(o["seq"] for o in d["ops"] if o["command"] == "session append")')
zy "$R" undo "$ASEQ" >/dev/null || fail "undo append"
out=$(ctx "$SS" query logs "$SS" --kind output)
jassert "$out" 'len(d["logs"]) == 1 and d["logs"][0]["id"] == "'"$L2"'" and d["logs"][0]["superseded"] == True' || fail "undo append: $out"

SS2=$(jget "$(zy "$R" session start --intent "second")" 'd["session"]["id"]')
zy "$R" session end "$SS2" >/dev/null || fail "session end"
jassert "$(zy "$R" session list)" 'any(s["id"] == "'"$SS2"'" and s["open"] == False and s["ended_ns"] > 0 for s in d["sessions"])' || fail "ended session still open"
ESEQ=$(jget "$(zy "$R" log)" 'max(o["seq"] for o in d["ops"] if o["command"] == "session end")')
zy "$R" undo "$ESEQ" >/dev/null || fail "undo end"
jassert "$(zy "$R" session list)" 'any(s["id"] == "'"$SS2"'" and s["open"] == True for s in d["sessions"])' || fail "undo end did not reopen"

start_seq=$(jget "$(zy "$R" log)" 'min(o["seq"] for o in d["ops"] if o["command"] == "session start" and o["session"] == "'"$SS"'")')
zy "$R" undo "$start_seq" >/dev/null || fail "undo start"
jassert "$(zy "$R" session list)" 'not any(s["id"] == "'"$SS"'" for s in d["sessions"])' || fail "abandoned session still listed"
jassert "$(zy "$R" session show "$SS")" 'd["session"]["abandoned"] == True and len(d["logs"]) == 2' || fail "abandoned session not addressable"

# --- GC keeps sessions, logs, and logged content -----------------------------
zy "$R" gc >/dev/null || fail "gc"
jassert "$(zy "$R" session list)" 'any(s["id"] == "'"$SS2"'" for s in d["sessions"])' || fail "gc dropped a session"
jassert "$(ctx "$SS" query logs "$SS")" 'len(d["logs"]) == 2' || fail "gc dropped logs"
jassert "$(zy "$R" cat "$CID")" 'd["content"] == "test output: 1 passed\n"' || fail "gc dropped logged content"

pass
