#!/usr/bin/env bash
# Optional signing (PLAN.md §8): ed25519 evidence signatures, verify, tamper
# detection, actor binding, key storage. Run: bash conformance/signing.sh
set -uo pipefail
source "$(dirname "$0")/zy/lib.sh"
R=$(mktemp -d /tmp/zygo-signing.XXXXXX); znew_repo "$R"
KEY="$R/actor.key"
other() { ZYGO_REPO="$R" ZYGO_ACTOR=agent:other "$ZYG" "$@"; }

# --- key gen: public key in the repo, private seed only in --out ------------
out=$(zy "$R" key gen --out "$KEY")
KID=$(jget "$out" 'd["key"]["id"]')
jassert "$out" 'd["key"]["id"].startswith("key_") and len(d["key"]["public_key"]) == 64 and d["key"]["actor"] == "agent:conformance"' || fail "key gen: $out"
[ "$(wc -c < "$KEY" | tr -d ' ')" = "65" ] || fail "key file should hold a 64-hex seed plus newline"
jassert "$(zy "$R" key list)" 'len(d["keys"]) == 1 and d["keys"][0]["id"] == "'"$KID"'"' || fail "key list"
out=$(zy "$R" key gen --out "$KEY")
jassert "$out" 'd["code"] == "E_INVALID_ARG"' || fail "key file overwrite accepted: $out"
out=$(zy "$R" key gen)
jassert "$out" 'd["code"] == "E_INVALID_ARG"' || fail "key gen without --out: $out"

# --- a state to attest ------------------------------------------------------
C=$(jget "$(zy "$R" new --intent c)" change)
ST=$(jget "$(zy "$R" join "$C")" 'd["state"]["id"]')

# unsigned evidence verifies as signed=false
EVU=$(jget "$(zy "$R" evidence record "$ST" --check lint --verdict pass --log log://u)" 'd["evidence"]["id"]')
out=$(zy "$R" verify evidence "$EVU")
jassert "$out" 'd["signed"] == False and d["valid"] == False and d["reason"] == "unsigned"' || fail "unsigned verify: $out"

# --- signed evidence --------------------------------------------------------
out=$(zy "$R" evidence record "$ST" --check tests --verdict pass --log log://s --sign "$KID" --key-file "$KEY")
EV=$(jget "$out" 'd["evidence"]["id"]')
jassert "$out" 'd["evidence"]["signer"] == "'"$KID"'" and len(d["evidence"]["signature"]) == 128' || fail "signed evidence: $out"
out=$(zy "$R" verify evidence "$EV")
jassert "$out" 'd["signed"] == True and d["valid"] == True and d["signer"] == "'"$KID"'" and d["reason"] == ""' || fail "verify signed: $out"
jassert "$(zy "$R" query evidence "$ST")" 'len(d["evidence"]) == 2' || fail "signed and unsigned evidence ids collide: $out"

# --- actor binding ----------------------------------------------------------
OTHER="$R/other.key"
OKID=$(jget "$(other key gen --out "$OTHER")" 'd["key"]["id"]')
out=$(zy "$R" evidence record "$ST" --check t2 --verdict pass --log x --sign "$OKID" --key-file "$OTHER")
jassert "$out" 'd["code"] == "E_POLICY_DENIED"' || fail "another actor's key accepted: $out"
out=$(other evidence record "$ST" --check t2 --verdict pass --log x --sign "$OKID" --key-file "$KEY")
jassert "$out" 'd["code"] == "E_POLICY_DENIED"' || fail "mismatched key file accepted: $out"
out=$(zy "$R" evidence record "$ST" --check t --verdict pass --log x --sign "$KID")
jassert "$out" 'd["code"] == "E_INVALID_ARG"' || fail "--sign without --key-file: $out"
out=$(zy "$R" evidence record "$ST" --check t --verdict pass --log x --sign key_000000000000 --key-file "$KEY")
jassert "$out" 'd["code"] == "E_UNKNOWN_ID"' || fail "unknown key: $out"
out=$(zy "$R" verify evidence ev_000000000000)
jassert "$out" 'd["code"] == "E_UNKNOWN_ID"' || fail "verify unknown evidence: $out"

# --- tamper: change the stored verdict; the signature no longer matches -----
python3 - "$R/.zygote/objects/$EV.json" <<'EOF'
import sys
p = sys.argv[1]
s = open(p).read()
assert '"verdict":"pass"' in s
open(p, "w").write(s.replace('"verdict":"pass"', '"verdict":"fail"'))
EOF
out=$(zy "$R" verify evidence "$EV")
jassert "$out" 'd["signed"] == True and d["valid"] == False and d["reason"] == "signature does not match"' || fail "tampered evidence verified: $out"

# --- gc keeps keys and evidence ----------------------------------------------
zy "$R" gc >/dev/null || fail "gc"
jassert "$(zy "$R" key list)" 'len(d["keys"]) == 2' || fail "gc dropped keys"

pass
