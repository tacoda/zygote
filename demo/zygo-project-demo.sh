#!/usr/bin/env bash
# End-to-end run of zygo on a fresh temporary project (nothing from this repo
# except the built binaries). Reproducible: bash demo/zygo-project-demo.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ZYGO="$ROOT/zygo"
ZYGOD="$ROOT/zygod"
PROJ=$(mktemp -d /tmp/zygo-demo-project.XXXXXX)
AUTH=$(mktemp /tmp/zygo-demo-auth.XXXXXX)
RUN=$(mktemp /tmp/zygo-demo-run.XXXXXX)
echo "project: $PROJ"
field() { python3 -c 'import json,sys; d=json.load(sys.stdin); print(eval(sys.argv[1]))' "$1"; }
as() { local actor="$1"; shift; ( cd "$PROJ" && env ZYGO_REPO="$PROJ" ZYGO_ACTOR="$actor" "$ZYGO" "$@" ); }
step() { echo; echo "=== $* ==="; }

step "1. init a project"
as agent:alice init | field 'd["ok"]'

step "2. agent:alice opens a session and works in a workspace: change A adds src/greet.txt"
SS=$(as agent:alice session start --intent "greet feature" --model "demo-model" --workspace ws-alice | field 'd["session"]["id"]')
echo "session = $SS"
A=$(as agent:alice new --intent "feat: greeting" --why "users need a greeting" --ref task-101 --session "$SS" | field 'd["change"]')
as agent:alice checkout ws-alice "$A" >/dev/null
mkdir -p "$PROJ/.zygote/workspaces/ws-alice/src"
printf 'hello\n' > "$PROJ/.zygote/workspaces/ws-alice/src/greet.txt"
as agent:alice snapshot "$A" ws-alice | field 'd["files"]'
as agent:alice session append "$SS" --kind note --body "greeting added in workspace ws-alice" --ref "$A" | field '{"log": d["log"]["id"], "seq": d["log"]["seq"]}'
echo "change A = $A"

step "3. agent:bob writes a conflicting version of the same file"
B=$(as agent:bob new --intent "feat: greeting (uppercase)" --ref task-102 | field 'd["change"]')
as agent:bob put "$B" src/greet.txt $'HELLO\n' >/dev/null
echo "change B = $B"

step "4. join A + B: the conflict is data, pair-keyed"
J=$(as agent:alice join "$A" "$B")
echo "$J" | field 'd["state"]["id"]'
CF=$(printf '%s' "$J" | field 'd["state"]["conflicts"][0]')
echo "conflict: $CF"

step "5. conflict as a work item: assign, close refused before resolve"
as agent:alice conflict assign "$CF" --owner agent:alice >/dev/null
as agent:alice conflict list | field '[(c["status"], c["owner"], c["path"]) for c in d["conflicts"]]'
echo "close before resolve ->" $(as agent:alice conflict close "$CF" | field 'd["code"]')
CID_A=$(as agent:alice query change "$A" | field 'd["change"]["tree"]["src/greet.txt"]')
as agent:alice resolve "$CF" "$CID_A" >/dev/null
as agent:alice conflict close "$CF" >/dev/null
as agent:alice conflict list | field '[(c["status"], c["resolved"]) for c in d["conflicts"]]'

step "6. annotations anchor to (change, content)"
as agent:bob annotate "$A" src/greet.txt --body "lowercase is preferred" | field 'd["annotation"]["id"]'
as agent:alice query annotations "$A" | field '[(a["body"], a["actor"]) for a in d["annotations"]]'

step "7. candidate + test output log + evidence + landing (integrator only, behind a policy)"
CD_J=$(as agent:alice candidate new "$A" "$B")
CD=$(printf '%s' "$CD_J" | field 'd["candidate"]["id"]')
ST=$(printf '%s' "$CD_J" | field 'd["candidate"]["state_id"]')
printf 'tests: 12 passed, 0 failed\n' > "$RUN.capture"
LG=$(as agent:ci session start --intent "ci run" --model "ci-bot" | field 'd["session"]["id"]')
LJ=$(as agent:ci session append "$LG" --kind output --file "$RUN.capture" --ref "$CD")
LGID=$(printf '%s' "$LJ" | field 'd["log"]["id"]')
echo "test output log = $LGID, content = $(as agent:ci cat "$(printf '%s' "$LJ" | field 'd["log"]["content_id"]')" | field 'd["content"].strip()')"
as agent:ci evidence record "$ST" --check tests --verdict pass --log "$LGID" | field '{"evidence": d["evidence"]["id"], "log_ref": d["evidence"]["log_ref"]}'
as agent:ci session end "$LG" >/dev/null
as agent:admin policy set --default-role write --grant agent:admin=admin --grant agent:integrator=land --protect secrets/ >/dev/null
echo "land as agent:alice ->" $(as agent:alice land "$CD" | field 'd["code"]')
as agent:integrator land "$CD" | field 'd["landed"]'

step "8. Gate E: one query tells what was tested, by whom, on which state"
T=$(as agent:integrator query landed-trace "$CD")
printf '%s' "$T" | field '{"landed": d["landed"], "state_id": d["state_id"], "changes": len(d["changes"]), "evidence": [(e["check"], e["verdict"], e["actor"]) for e in d["evidence"]], "landings": [(l["actor"], l["op"]) for l in d["landings"]]}'
as agent:integrator query landed-trace "$A" | field '{"landed": d["landed"], "candidate": d["candidate"]}'
echo "protected path write as agent:alice ->" $(as agent:alice put "$A" secrets/key.txt nope | field 'd["code"]')

step "9. zygod: the same command surface over HTTP/JSON (local-only, token -> actor)"
printf '{"tokens":[{"token":"t-int","actor":"agent:integrator"}]}\n' > "$AUTH"
PORT=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')
ZYGOD_REPO="$PROJ" ZYGOD_AUTH="$AUTH" ZYGOD_PORT="$PORT" "$ZYGOD" > "$RUN.zygod.log" 2>&1 &
ZPID=$!
trap 'kill $ZPID 2>/dev/null || true; wait $ZPID 2>/dev/null || true; rm -f "$AUTH" "$RUN" "$RUN.capture" "$RUN.zygod.log"' EXIT
for _ in $(seq 1 50); do grep -q listening "$RUN.zygod.log" 2>/dev/null && break; sleep 0.1; done
python3 - "$PORT" <<'PY'
import json, sys, urllib.request
port = int(sys.argv[1])
r = urllib.request.Request(f"http://127.0.0.1:{port}/v1/version")
with urllib.request.urlopen(r, timeout=5) as resp:
    print("GET /v1/version ->", resp.read().decode())
r = urllib.request.Request(f"http://127.0.0.1:{port}/v1/exec", data=json.dumps({"args": ["query", "candidates"]}).encode(), method="POST")
r.add_header("Content-Type", "application/json")
r.add_header("Authorization", "Bearer t-int")
with urllib.request.urlopen(r, timeout=5) as resp:
    d = json.loads(resp.read().decode())
    print("POST /v1/exec query candidates ->", [(c["id"], c["landed"]) for c in d["candidates"]])
PY
kill $ZPID 2>/dev/null || true; wait $ZPID 2>/dev/null || true

step "9b. session context: the whole session in one query"
as agent:alice session show "$SS" | field '{"session": d["session"]["id"], "model": d["session"]["model"], "logs": len(d["logs"]), "ops": len(d["ops"]), "changes": d["changes"]}'
as agent:alice session end "$SS" >/dev/null
as agent:alice session list | field '[(s["id"], s["open"], s["logs"], s["ops"]) for s in d["sessions"]]'

step "10. undo and gc"
D=$(as agent:alice new --intent "wip: notes" | field 'd["change"]')
as agent:alice put "$D" notes.txt "draft" >/dev/null
as agent:alice undo >/dev/null
as agent:alice query change "$D" | field '{"tree_after_undo": d["change"]["tree"]}'
as agent:admin gc --dry-run | field '{"removed_objects": len(d["removed_objects"]), "removed_contents": len(d["removed_contents"])}'
as agent:admin gc >/dev/null

step "PASS: full workflow on a temporary project"
as agent:admin status | field '{"head": d["head"], "changes": len(d["changes"]), "landed": d["landed"], "conflicts": d["conflicts"], "resolutions": len(d["resolutions"]), "sessions": len(d["sessions"]), "logs": d["logs"]}'
