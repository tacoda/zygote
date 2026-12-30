#!/usr/bin/env bash
# Storage overhead vs git (PLAN.md §9): the same 200-version history of 20
# files (5 files written per version) in a git repo and a Zygo repo.
# Usage: bash bench/storage-vs-git.sh [versions=200]
set -euo pipefail
HERE="$(cd "$(dirname "$0")/.." && pwd)"
ZYG=${ZYG:-"$HERE/zygo"}
V=${1:-200}
python3 - "$ZYG" "$V" <<'PY'
import os, subprocess, sys, tempfile
zyg, versions = sys.argv[1], int(sys.argv[2])
gitdir = tempfile.mkdtemp(prefix="zygo-store-git-")
zydir = tempfile.mkdtemp(prefix="zygo-store-zygo-")
paths = [f"src/file{i:02d}.txt" for i in range(20)]
def content(version, path):
    lines = [f"{path} version {version} line {j}" for j in range(20)]
    return "\n".join(lines) + "\n"

# git: 200 commits, 5 files changed per commit
def git(*args, cwd=gitdir):
    r = subprocess.run(["git", *args], cwd=cwd, capture_output=True, text=True)
    if r.returncode != 0:
        raise SystemExit(f"git {args} failed: {r.stderr.strip()}")
git("init", "-q")
git("config", "user.email", "bench@example.com")
git("config", "user.name", "bench")
for v in range(versions):
    for j in range(5):
        path = paths[(v * 3 + j) % 20]
        full = os.path.join(gitdir, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w") as f:
            f.write(content(v, path))
    git("add", "-A")
    git("commit", "-q", "-m", f"change {v}")
loose_kb = int(subprocess.run(["du", "-sk", os.path.join(gitdir, ".git")], capture_output=True, text=True).stdout.split()[0])
git("gc", "-q", "--aggressive", "--prune=now")
packed_kb = int(subprocess.run(["du", "-sk", os.path.join(gitdir, ".git")], capture_output=True, text=True).stdout.split()[0])

# zygo: 200 changes, 5 puts each
env = dict(os.environ, ZYGO_REPO=zydir, ZYGO_ACTOR="agent:bench")
def zy(*args):
    out = subprocess.run([zyg, *args], env=env, capture_output=True, text=True)
    if out.returncode != 0:
        raise SystemExit(f"zygo {args}: {out.stderr}")
    return out.stdout
zy("init")
for v in range(versions):
    cid = __import__("json").loads(zy("new", "--intent", f"change {v}"))["change"]
    for j in range(5):
        path = paths[(v * 3 + j) % 20]
        zy("put", cid, path, content(v, path))
zy("gc")
zy_kb = int(subprocess.run(["du", "-sk", os.path.join(zydir, ".zygote")], capture_output=True, text=True).stdout.split()[0])
objects = len(os.listdir(os.path.join(zydir, ".zygote", "objects")))
contents = len(os.listdir(os.path.join(zydir, ".zygote", "contents")))
print(f"history: {versions} versions x 5 file writes over {len(paths)} files, ~{versions * 5 * 20 * 28 // 1024} KB of text")
print(f"  git  loose {loose_kb} KB, packed {packed_kb} KB")
print(f"  zygo       {zy_kb} KB  ({objects} objects, {contents} contents)")
print(f"  ratio vs git packed: {zy_kb / packed_kb:.2f}x  (target <= 2x)")
PY
