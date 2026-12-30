#!/usr/bin/env bash
# zygod HTTP/JSON smoke test (PLAN.md §5): version, exec, token -> actor,
# 401/404/400, policy gate over HTTP, and parity with the CLI command surface.
# Run: bash conformance/zygod.sh     (ZYGD override: path to the zygod binary)
set -uo pipefail
source "$(dirname "$0")/zy/lib.sh"
ZYGD=${ZYGD:-"$(cd "$(dirname "$0")/.." && pwd)/zygod"}
R=$(mktemp -d /tmp/zygo-zygod.XXXXXX)
AUTH="$R/auth.json"
printf '%s\n' '{"tokens":[{"token":"t-admin","actor":"agent:admin"},{"token":"t-worker","actor":"agent:worker"}]}' > "$AUTH"
PORT=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1]); s.close()')
ZYGOD_REPO="$R" ZYGOD_AUTH="$AUTH" ZYGOD_PORT="$PORT" ZYGOD_ACTOR="agent:should-not-be-used" "$ZYGD" > "$R/zygod.log" 2>&1 &
PID=$!
trap 'kill $PID 2>/dev/null; wait $PID 2>/dev/null || true' EXIT
for _ in $(seq 1 50); do grep -q "listening" "$R/zygod.log" 2>/dev/null && break; sleep 0.1; done
grep -q "listening" "$R/zygod.log" || { echo "FAIL: zygod did not start: $(cat "$R/zygod.log")"; exit 1; }

# req METHOD PATH [BODY] [TOKEN] — prints the response body (HTTP errors too)
req() {
  python3 - "$PORT" "$@" <<'EOF'
import sys, urllib.request, urllib.error
port, method, path = int(sys.argv[1]), sys.argv[2], sys.argv[3]
body = sys.argv[4].encode() if len(sys.argv) > 4 and sys.argv[4] != "" else None
token = sys.argv[5] if len(sys.argv) > 5 else ""
session = sys.argv[6] if len(sys.argv) > 6 else ""
r = urllib.request.Request(f"http://127.0.0.1:{port}{path}", data=body, method=method)
if body is not None:
    r.add_header("Content-Type", "application/json")
if token:
    r.add_header("Authorization", "Bearer " + token)
if session:
    r.add_header("X-Zygo-Session", session)
try:
    with urllib.request.urlopen(r, timeout=5) as resp:
        sys.stdout.write(resp.read().decode())
        sys.stdout.write("\n" + str(resp.status))
except urllib.error.HTTPError as e:
    sys.stdout.write(e.read().decode())
    sys.stdout.write("\n" + str(e.code))
EOF
}
body_of() { printf '%s\n' "$1" | sed '$d'; }
status_of() { printf '%s\n' "$1" | tail -n 1; }

out=$(req GET /v1/version)
[ "$(status_of "$out")" = "200" ] || fail "version status: $out"
jassert "$(body_of "$out")" 'd["wire"] == "v1"' || fail "version body: $out"

# exec: init + create a change as agent:admin (from the token, not the client)
out=$(req POST /v1/exec '{"args":["init"]}' t-admin)
[ "$(status_of "$out")" = "200" ] || fail "init status: $out"
jassert "$(body_of "$out")" 'd["ok"] == True' || fail "init body: $out"
out=$(req POST /v1/exec '{"args":["new","--intent","via http"]}' t-admin)
C=$(jget "$(body_of "$out")" change)
case "$C" in ????????????????????????????????) ;; *) fail "new over http: $out";; esac

# the actor is the token's actor; ZYGOD_ACTOR (dev fallback) must not leak in
out=$(req POST /v1/exec '{"args":["describe","'"$C"'","--message","via http v2"]}' t-worker)
jassert "$(body_of "$out")" 'd["change"]["id"] == "'"$C"'"' || fail "describe as worker: $out"
out=$(req POST /v1/exec '{"args":["log"]}' t-admin)
jassert "$(body_of "$out")" 'any(o["actor"] == "agent:worker" and o["command"] == "describe" for o in d["ops"])' || fail "worker actor not recorded: $out"
jassert "$(body_of "$out")" 'not any(o["actor"] == "agent:should-not-be-used" for o in d["ops"])' || fail "dev actor leaked: $out"

# auth: missing or unknown token -> 401 structured error
out=$(req POST /v1/exec '{"args":["status"]}')
[ "$(status_of "$out")" = "401" ] || fail "no token status: $out"
jassert "$(body_of "$out")" 'd["code"] == "E_POLICY_DENIED"' || fail "no token body: $out"
out=$(req POST /v1/exec '{"args":["status"]}' t-nope)
[ "$(status_of "$out")" = "401" ] || fail "bad token status: $out"

# policy gate works over HTTP too (C12): worker cannot land, admin can
out=$(req POST /v1/exec '{"args":["policy","set","--default-role","write","--grant","agent:admin=admin","--grant","agent:worker=write"]}' t-admin)
jassert "$(body_of "$out")" 'd["policy"]["default_role"] == "write"' || fail "policy set: $out"
out=$(req POST /v1/exec '{"args":["land","'"$C"'"]}' t-worker)
jassert "$(body_of "$out")" 'd["code"] == "E_POLICY_DENIED"' || fail "worker land over http: $out"
out=$(req POST /v1/exec '{"args":["land","'"$C"'"]}' t-admin)
jassert "$(body_of "$out")" '"'"$C"'" in d["landed"]' || fail "admin land over http: $out"

# context: a session id travels as a header (never as auth) and attributes ops
out=$(req POST /v1/exec '{"args":["session","start","--intent","http work","--model","m1"]}' t-worker)
SS=$(jget "$(body_of "$out")" 'd["session"]["id"]')
case "$SS" in ss_*) ;; *) fail "session start over http: $out";; esac
out=$(req POST /v1/exec '{"args":["new","--intent","via session header"]}' t-worker "$SS")
jassert "$(body_of "$out")" 'len(d["change"]) == 32' || fail "new with session header: $out"
out=$(req POST /v1/exec '{"args":["log"]}' t-admin)
jassert "$(body_of "$out")" 'any(o["session"] == "'"$SS"'" and o["command"] == "new" for o in d["ops"])' || fail "session header not attributed: $out"
out=$(req POST /v1/exec '{"args":["session","append","'"$SS"'","--kind","output","--body","over http"]}' t-worker "$SS")
jassert "$(body_of "$out")" 'd["log"]["session"] == "'"$SS"'" and d["log"]["kind"] == "output"' || fail "append over http: $out"

# routing and malformed bodies are structured
out=$(req GET /v1/nope)
[ "$(status_of "$out")" = "404" ] || fail "404 status: $out"
jassert "$(body_of "$out")" 'd["code"] == "E_INVALID_ARG"' || fail "404 body: $out"
out=$(req POST /v1/exec 'not json' t-admin)
[ "$(status_of "$out")" = "400" ] || fail "400 status: $out"
jassert "$(body_of "$out")" 'd["code"] == "E_INVALID_ARG"' || fail "400 body: $out"

pass
