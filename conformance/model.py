#!/usr/bin/env python3
"""Model-based test (PLAN.md §7): random operation sequences against a simple
reference model (dicts and lists). After every step the repo's answers must
equal the model. Run via conformance/model.sh (env: ZYG, SEED, STEPS)."""
import json, os, random, subprocess, tempfile

ZYG = os.environ.get("ZYG") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "zygo")
SEED = int(os.environ.get("SEED", "42"))
STEPS = int(os.environ.get("STEPS", "70"))
ACTOR = "agent:model"

def call(repo, *args):
    env = dict(os.environ, ZYGO_REPO=repo, ZYGO_ACTOR=ACTOR)
    p = subprocess.run([ZYG, *args], env=env, capture_output=True, text=True)
    out = p.stdout.strip()
    try:
        return json.loads(out)
    except Exception:
        raise SystemExit(f"FAIL non-JSON for {args}: {out!r} / {p.stderr!r}")

def main():
    rng = random.Random(SEED)
    repo = tempfile.mkdtemp(prefix="zygo-model-")
    assert call(repo, "init")["ok"]

    changes = {}   # id -> {"intent": str, "tree": {path: text}}
    landed = []
    history = []   # command names in op-log order
    undoable = []  # parallel stack: (kind, payload) for new/put/describe
    nput = 0

    def live():
        return [c for c in changes if c not in landed]

    def check(step):
        st = call(repo, "status")
        assert set(st["changes"]) == set(changes), f"step {step}: changes mismatch"
        assert st["landed"] == landed, f"step {step}: landed {st['landed']} != {landed}"
        assert st["head"] == len(history), f"step {step}: head {st['head']} != ops {len(history)}"
        unlanded = call(repo, "query", "unlanded")
        assert set(unlanded["changes"]) == set(changes) - set(landed), f"step {step}: unlanded mismatch"
        log = call(repo, "log")
        assert len(log["ops"]) == len(history), f"step {step}: log len mismatch"
        if history:
            assert log["ops"][-1]["command"] == history[-1], f"step {step}: last op mismatch"

    def check_change(cid, step):
        got = call(repo, "query", "change", cid)["change"]
        model = changes[cid]
        assert got["intent"] == model["intent"], f"step {step}: intent mismatch"
        tree = got["tree"]
        assert set(tree) == set(model["tree"]), f"step {step}: tree keys mismatch"
        for path, text in model["tree"].items():
            content = call(repo, "cat", tree[path])["content"]
            assert content == text, f"step {step}: {path} content {content!r} != {text!r}"

    for step in range(STEPS):
        choice = rng.random()
        lv = live()
        if choice < 0.25 or not lv:
            out = call(repo, "new", "--intent", f"intent {step}")
            cid = out["change"]
            assert cid not in changes, "duplicate change id"
            changes[cid] = {"intent": f"intent {step}", "tree": {}}
            history.append("new")
            undoable.append(("new", cid))
            check_change(cid, step)
        elif choice < 0.60:
            cid = rng.choice(lv)
            path = rng.choice(["a.txt", "b.txt", "c.txt"])
            nput += 1
            text = f"value {nput}"
            out = call(repo, "put", cid, path, text)
            assert "content_id" in out, f"step {step}: put failed {out}"
            old = changes[cid]["tree"].get(path)
            changes[cid]["tree"][path] = text
            history.append("put")
            undoable.append(("put", (cid, path, old)))
            check_change(cid, step)
        elif choice < 0.70:
            cid = rng.choice(lv)
            text = f"intent {step} revised"
            out = call(repo, "describe", cid, "--message", text)
            assert out["change"]["intent"] == text, f"step {step}: describe failed {out}"
            old = changes[cid]["intent"]
            changes[cid]["intent"] = text
            history.append("describe")
            undoable.append(("describe", (cid, old)))
            check_change(cid, step)
        elif choice < 0.82:
            cid = rng.choice(lv)
            out = call(repo, "land", cid)
            assert cid in out.get("landed", []), f"step {step}: land failed {out}"
            landed.append(cid)
            history.append("land")
            denied = call(repo, "put", cid, "a.txt", "should not land")
            assert denied.get("code") == "E_IMMUTABLE", f"step {step}: landed change accepted a write: {denied}"
        elif choice < 0.92 and undoable and history and history[-1] in ('new', 'put', 'describe'):
            kind, payload = undoable.pop()
            out = call(repo, "undo")
            assert out.get("undone", "").startswith("op_"), f"step {step}: undo failed {out}"
            history.append("undo")
            if kind == "new":
                del changes[payload]
            elif kind == "put":
                cid, path, old = payload
                if old is None:
                    del changes[cid]["tree"][path]
                else:
                    changes[cid]["tree"][path] = old
                check_change(cid, step)
            else:
                cid, old = payload
                changes[cid]["intent"] = old
                check_change(cid, step)
        check(step)

    for cid in changes:
        check_change(cid, STEPS)
    print(f"model PASS seed={SEED} steps={STEPS} changes={len(changes)} landed={len(landed)} ops={len(history)}")

if __name__ == "__main__":
    main()
