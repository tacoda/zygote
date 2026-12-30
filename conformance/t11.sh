#!/usr/bin/env bash
# Acceptance 11: every read has JSON output; nothing prompts.
source "$(dirname "$0")/lib.sh"
R=$(mktemp -d /tmp/zygo-conf-t11.XXXXXX)
new_repo "$R"; cd "$R"
printf 'x\n' > f.txt
$JJ describe -m 'base' >/dev/null 2>&1
$JJ --no-pager log --no-graph -r 'all()' \
  -T 'json({"change" => change_id.short(), "desc" => description.first_line(), "conflict" => self.conflict()}) ++ "\n"' 2>/dev/null \
  | python3 -c 'import sys, json
for line in sys.stdin:
    line = line.strip()
    if line:
        json.loads(line)' || fail "log JSON invalid"
$JJ --no-pager op log --no-graph \
  -T 'json({"op" => id.short(), "desc" => description.first_line()}) ++ "\n"' 2>/dev/null \
  | python3 -c 'import sys, json
for line in sys.stdin:
    line = line.strip()
    if line:
        json.loads(line)' || fail "op log JSON invalid"
pass
