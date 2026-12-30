#!/usr/bin/env bash
# Shared helpers for the zygote-native conformance suite (conformance/zy/).
# Adapter: the zygo binary itself. Set ZYG=/path/to/zygo to point elsewhere.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ZYG=${ZYG:-"$HERE/../../zygo"}
export ZYGO_ACTOR=${ZYGO_ACTOR:-agent:conformance}

# znew_repo DIR — fresh zygote repo rooted at DIR
znew_repo() {
  rm -rf "$1"; mkdir -p "$1"
  ZYGO_REPO="$1" "$ZYG" init >/dev/null
}

# zy DIR ARGS... — run the zygo CLI in repo DIR
zy() { local d="$1"; shift; ZYGO_REPO="$d" "$ZYG" "$@"; }

# jget JSON FIELD_OR_EXPR — extract from a JSON string via python (test-local);
# a bare name like change is read as d["change"], anything starting with d is
# evaluated as-is
jget() {
  python3 -c 'import json,sys; d=json.loads(sys.argv[1]); e=sys.argv[2]; print(eval(e if (not e.isidentifier()) else "d[%r]" % e))' "$1" "$2"
}

# jassert JSON EXPR — assert a python expression over the parsed JSON is truthy
jassert() {
  python3 -c 'import json,sys; d=json.loads(sys.argv[1]); assert eval(sys.argv[2]), sys.argv[2]' "$1" "$2"
}

pass() { echo "PASS"; exit 0; }
fail() { echo "FAIL: $*"; exit 1; }
