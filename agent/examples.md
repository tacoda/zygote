# Ten worked examples — the ten core commands

Every example is copy-pasteable against a fresh repo. Run them all with:

```bash
bash agent/examples.sh        # executes all ten against a temp repo
```

Setup for all examples: `export ZYGO_REPO=$(mktemp -d)` and `zygo init`.

## 1. `version` — the first call every agent makes (C8)

```bash
$ zygo version --json
{"name":"zygote","version":"0.1.0","wire":"v1"}
```

## 2. `help` — discoverable surface, no man pages (C9)

```bash
$ zygo help --json | jq '.commands[].name'
"version"
"help"
"init"
"new"
...
```

## 3. `new` — create a change, idempotently (C4)

```bash
$ zygo new --intent "add greeting" --key task-42
{"version":"v1","change":"78a307a8bbf379c357f4112d34b50e63"}
$ zygo new --intent "add greeting" --key task-42     # retry after timeout
{"version":"v1","change":"78a307a8bbf379c357f4112d34b50e63"}   # same id, not a duplicate
```

## 4. `checkout` / `snapshot` — a workspace is an argument, never ambient (C5)

```bash
$ zygo checkout ws1 78a307a8bbf379c357f4112d34b50e63
{"version":"v1","workspace":"ws_w1","files":[]}
$ echo 'hello' > .zygote/workspaces/ws1/greet.txt
$ zygo snapshot 78a307a8bbf379c357f4112d34b50e63 ws1
{"version":"v1","change":"78a307a8...","files":["greet.txt"]}
```

## 5. `join` — compute the state of a set of changes; conflicts are stored, pair-keyed

```bash
$ zygo join $A $B
{"version":"v1","state":{"id":"st_112c...","tree":{...},"conflicts":["cf_aeb2453773d60a84"]},
 "conflicts":[{"id":"cf_aeb2453773d60a84","change_a":"...","change_b":"...","path":"fruit.txt",...}]}
```

Joining in the other order gives the **same** state id (L1/L4):
`zygo join $B $A` → identical `state.id`.

## 6. `resolve` — settle a conflict for its pair, forever (L5)

```bash
$ zygo resolve cf_aeb2453773d60a84 <content_id_of_A>
{"version":"v1","resolution":{"id":"rs_f6d4...","conflict":"cf_aeb2...","result":"...","superseded":false}}
$ zygo join $A $B        # conflict gone, never reappears for this pair
{"version":"v1","state":{"id":"st_1722...","conflicts":[]},...}
```

## 7. `query unlanded` — the one query: not landed yet, and what conflicts with it

```bash
$ zygo query unlanded
{"version":"v1","changes":["78a3...","4077..."],"state":{"id":"st_9b00...",...},"conflicts":["cf_f8f2..."]}
```

## 8. `diff` — inspect any two states in the same JSON shapes (C11)

```bash
$ zygo diff st_78fc... st_1234...
{"version":"v1","added":[],"removed":[],"changed":[{"path":"f.txt","from":"d33f...","to":"235e..."}]}
```

## 9. `undo` — reverse via the operation log, never destructive (O3); the log only grows (I1)

```bash
$ zygo undo            # reverses the last undoable operation
{"version":"v1","undone":"op_7_ae6d28d6","op":"op_8_f0ee36cb"}
$ zygo land 78a307a8bbf379c357f4112d34b50e63   # integrator lands the change
$ zygo undo            # undo of a landing is refused — the fence holds (I4)
{"code":"E_IMMUTABLE","objects":["op_9_..."],"message":"the landed set cannot be rewritten, even by undo (I4)",...}
```

## 10. `land` — integrator-only; the fence refuses agent rewrites (I4)

```bash
$ zygo land 78a307a8bbf379c357f4112d34b50e63
{"version":"v1","landed":["78a307a8..."]}
$ zygo put 78a307a8bbf379c357f4112d34b50e63 f.txt nope
{"code":"E_IMMUTABLE","objects":["78a307a8..."],"message":"change is under the landed fence (I4)",...}
```
