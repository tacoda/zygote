#!/usr/bin/env bash
# Model-based test (PLAN.md §7): random operation sequences vs a reference
# model. Run: bash conformance/model.sh   (SEED, STEPS env; ZYG override)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ZYG=${ZYG:-"$HERE/../zygo"} exec python3 "$HERE/model.py"
