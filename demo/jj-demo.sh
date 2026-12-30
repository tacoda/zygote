#!/bin/bash
# reproducible: bash jj-demo.sh

echo; echo "=== 1. init ==="

set -e
rm -rf /tmp/jj-demo /tmp/jj-demo-ws-a /tmp/jj-demo-ws-b
mkdir -p /tmp/jj-demo && cd /tmp/jj-demo
jj git init >/dev/null 2>&1
jj config set --repo user.name agent    >/dev/null
jj config set --repo user.email agent@example.com >/dev/null
printf 'apple\ngrape\norange\n' > fruit.txt
jj describe -m 'base: fruit list' >/dev/null
BASE=$(jj log --no-graph -r @ -T 'change_id.short()')
jj workspace add ../jj-demo-ws-a -r $BASE >/dev/null 2>&1
jj workspace add ../jj-demo-ws-b -r $BASE >/dev/null 2>&1
jj workspace list


echo; echo "=== 2. agent A in its own workspace: edit + describe (no add, no stage) ==="

cd /tmp/jj-demo-ws-a
printf 'apple\ngrapefruit\norange\n' > fruit.txt
jj describe -m 'A: grape -> grapefruit' >/dev/null 2>&1
jj diff --stat | cat


echo; echo "=== 3. agent B: conflicting edit, same lines ==="

cd /tmp/jj-demo-ws-b
printf 'APPLE\nGRAPE\nORANGE\n' > fruit.txt
jj describe -m 'B: uppercase' >/dev/null 2>&1
echo ok


echo; echo "=== 4. merge A and B: command SUCCEEDS; conflict becomes data in the commit ==="

cd /tmp/jj-demo
A=$(jj log --no-graph -r 'description(substring:"grapefruit")' -T 'change_id.short()')
B=$(jj log --no-graph -r 'description(substring:"uppercase")'    -T 'change_id.short()')
jj new "$A" "$B" -m 'merge A+B'
echo "exit_code=$?"
jj status


echo; echo "=== 5. the working copy shows markers, but the repo is fine ==="

cd /tmp/jj-demo
cat fruit.txt
jj log --no-graph -r @ -T 'change_id.short() ++ " conflict=" ++ self.conflict() ++ " " ++ description.first_line() ++ "\n"'


echo; echo "=== 6. resolve by editing the file; nothing was blocked while unresolved ==="

cd /tmp/jj-demo
printf 'APPLE\nGRAPEFRUIT\nORANGE\n' > fruit.txt
jj describe -m 'merge A+B (resolved)' >/dev/null 2>&1
jj log --no-graph -r @ -T 'change_id.short() ++ " conflict=" ++ self.conflict() ++ " " ++ description.first_line() ++ "\n"'


echo; echo "=== 7. operation log: every command recorded; jj undo reverses ==="

cd /tmp/jj-demo
jj op log --no-graph -T 'id.short() ++ " " ++ description.first_line() ++ "\n"' | head -5
jj undo | cat


echo; echo "=== 8. absorb: a fix folds into the commit that introduced the line ==="

cd /tmp/jj-demo
jj new -m 'add kiwi' >/dev/null 2>&1
printf 'apple\ngrape\norange\nkiwi\n' > fruit.txt
jj describe -m 'add kiwi' >/dev/null 2>&1
jj new -m 'followup fix' >/dev/null 2>&1
printf 'apple\ngrape\norange\nKIWI\n' > fruit.txt
jj absorb 2>&1 | head -4
jj log --no-graph -r 'description(substring:"kiwi")' -T 'change_id.short() ++ " " ++ description.first_line() ++ "\n"'
jj log --no-graph -r 'description(substring:"followup")' -T 'change_id.short() ++ " " ++ description.first_line() ++ "\n"'


echo; echo "=== 9. machine-readable state (json template) ==="

cd /tmp/jj-demo
jj log --no-graph -r 'all()' -T 'json({"change" => change_id.short(), "desc" => description.first_line(), "conflict" => self.conflict()}) ++ "\n"' | tail -3


echo; echo "=== 10. fence: immutable_heads makes landed commits unrewritable ==="

cd /tmp/jj-demo
jj bookmark create landed -r 'description(substring:"base")' >/dev/null 2>&1
jj config set --repo 'revset-aliases."immutable_heads()"' 'landed'
jj rebase -r 'description(substring:"base")' -d 'root()' 2>&1 | head -3

