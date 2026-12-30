#!/usr/bin/env bash
# Scale and latency bench for zygo (PLAN.md §9).
# Usage: bash bench/zygo-scale.sh [changes N=200] [concurrent agents C=50]
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
ZYG=${ZYG:-"$HERE/zygo"}
N=${1:-200}; C=${2:-50}
python3 - "$ZYG" "$N" "$C" <<'PY'
import json, os, subprocess, sys, tempfile, time, statistics, concurrent.futures
zyg, n, c = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
repo = tempfile.mkdtemp(prefix="zygo-scale-")
env = dict(os.environ, ZYGO_REPO=repo, ZYGO_ACTOR="agent:bench")
def call(*args):
    t0 = time.perf_counter()
    p = subprocess.run([zyg, *args], env=env, capture_output=True, text=True)
    dt = (time.perf_counter() - t0) * 1000
    if p.returncode != 0:
        raise SystemExit(f"FAIL {args}: {p.stderr}")
    return json.loads(p.stdout), dt
call("init")
ids = []
t0 = time.perf_counter()
for i in range(n):
    d, _ = call("new", "--intent", f"c{i}")
    cid = d["change"]; ids.append(cid)
    call("put", cid, f"f{i % 10}.txt", f"value {i}")
create_s = time.perf_counter() - t0
samples = {"status": [], "log": [], "query unlanded": [], "diff": [], "join8": []}
for _ in range(5):
    _, dt = call("status"); samples["status"].append(dt)
    _, dt = call("log"); samples["log"].append(dt)
    _, dt = call("query", "unlanded"); samples["query unlanded"].append(dt)
    _, dt = call("diff", ids[0], ids[-1]); samples["diff"].append(dt)
    _, dt = call("join", *ids[:8]); samples["join8"].append(dt)
def agent(i):
    e = dict(env, ZYGO_ACTOR=f"agent:p{i}", ZYGO_REPO=repo)
    out = subprocess.run([zyg, "new", "--intent", f"par {i}", "--key", f"scale-{i}"], env=e, capture_output=True, text=True)
    d = json.loads(out.stdout)
    cid = d["change"]
    out2 = subprocess.run([zyg, "put", cid, "p.txt", f"p{i}"], env=e, capture_output=True, text=True)
    assert "content_id" in json.loads(out2.stdout), out2.stdout
    return cid
t0 = time.perf_counter()
with concurrent.futures.ThreadPoolExecutor(max_workers=c) as ex:
    list(ex.map(agent, range(c)))
conc_s = time.perf_counter() - t0
st, _ = call("status")
assert len(st["changes"]) == n + c, (len(st["changes"]), n + c)
print(f"zygo scale: {n} changes in {create_s:.1f}s ({create_s*1000/n:.1f} ms/change: new+put)")
print(f"concurrency: {c} agents x (new+put) in {conc_s:.2f}s, all succeeded (agents={c}, total changes={len(st['changes'])}, ops={st['head']})")
for k, v in samples.items():
    print(f"  {k}: median {statistics.median(v):.1f} ms, max {max(v):.1f} ms (n=5)")
PY
