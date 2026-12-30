#!/usr/bin/env bash
# Scale and latency bench for zygo (PLAN.md §9).
# Usage: bash bench/zygo-scale.sh [changes N=200] [concurrent agents C=50] [puts per change P=1]
# Set NO_AGENTS=1 to skip the concurrent-agent phase.
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
ZYG=${ZYG:-"$HERE/zygo"}
N=${1:-200}; C=${2:-50}; P=${3:-1}
python3 - "$ZYG" "$N" "$C" "$P" <<'PY'
import json, os, subprocess, sys, tempfile, time, statistics, concurrent.futures
zyg, n, c, p = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
repo = tempfile.mkdtemp(prefix="zygo-scale-")
env = dict(os.environ, ZYGO_REPO=repo, ZYGO_ACTOR="agent:bench")
def call(*args):
    t0 = time.perf_counter()
    pr = subprocess.run([zyg, *args], env=env, capture_output=True, text=True)
    dt = (time.perf_counter() - t0) * 1000
    if pr.returncode != 0:
        raise SystemExit(f"FAIL {args}: {pr.stderr}")
    return json.loads(pr.stdout), dt
call("init")
ids = []
t0 = time.perf_counter()
for i in range(n):
    d, _ = call("new", "--intent", f"c{i}")
    cid = d["change"]; ids.append(cid)
    for k in range(p):
        call("put", cid, f"f{(i + k) % 10}.txt", f"value {i} {k}")
create_s = time.perf_counter() - t0
samples = {"status": [], "log": [], "query unlanded": [], "diff": [], "join2": [], "join8": []}
for _ in range(5):
    _, dt = call("status"); samples["status"].append(dt)
    _, dt = call("log"); samples["log"].append(dt)
    _, dt = call("query", "unlanded"); samples["query unlanded"].append(dt)
    _, dt = call("diff", ids[0], ids[-1]); samples["diff"].append(dt)
    _, dt = call("join", ids[0], ids[-1]); samples["join2"].append(dt)
    _, dt = call("join", *ids[:min(8, len(ids))]); samples["join8"].append(dt)
print(f"zygo scale: {n} changes ({p} put(s) each) in {create_s:.1f}s ({create_s*1000/n:.2f} ms/change)")
if os.environ.get("NO_AGENTS") != "1":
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
    print(f"concurrency: {c} agents x (new+put) in {conc_s:.2f}s, all succeeded (agents={c}, total changes={len(st['changes'])}, ops={st['head']})")
for k, v in samples.items():
    print(f"  {k}: median {statistics.median(v):.1f} ms, max {max(v):.1f} ms (n=5)")
size_kb = int(subprocess.run(["du", "-sk", os.path.join(repo, ".zygote")], capture_output=True, text=True).stdout.split()[0])
print(f"  storage: {size_kb} KB in .zygote ({len(os.listdir(os.path.join(repo, '.zygote', 'objects')))} objects, {len(os.listdir(os.path.join(repo, '.zygote', 'contents')))} contents)")
PY
