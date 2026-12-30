#!/usr/bin/env bash
# Shared helpers for the Zygote conformance suite. Adapter: jj (0.48 pinned).
# Set JJ=/path/to/binary to point the suite at a different adapter.
set -euo pipefail
JJ=${JJ:-jj}

# new_repo DIR — fresh git-colocated jj repo with the landed() fence configured
new_repo() {
  rm -rf "$1"; mkdir -p "$1"; cd "$1"
  $JJ git init --colocate . >/dev/null 2>&1
  $JJ config set --repo user.name tester >/dev/null 2>&1
  $JJ config set --repo user.email tester@example.com >/dev/null 2>&1
  $JJ config set --repo 'revset-aliases."landed()"' 'bookmarks(exact:"landed")' >/dev/null 2>&1
  $JJ config set --repo 'revset-aliases."immutable_heads()"' 'landed()' >/dev/null 2>&1
}

# content_hash — sha256 over working-copy files (excludes .jj/.git); the jj
# proxy for a content-derived state id (MODEL.md: state_id = hash of content)
content_hash() {
  find . -type f -not -path './.jj/*' -not -path './.git/*' -print0 \
    | LC_ALL=C sort -z | xargs -0 sha256sum 2>/dev/null | sha256sum | cut -d' ' -f1
}

# setup_pair DIR — base + two NON-conflicting changes (line 2 vs line 3); sets A B
setup_pair() {
  new_repo "$1"; cd "$1"
  printf 'l1\nl2\nl3\nl4\nl5\nl6\nl7\nl8\nl9\n' > f.txt
  $JJ describe -m 'base' >/dev/null 2>&1
  local base; base=$($JJ log --no-graph -r @ -T 'change_id.short()')
  $JJ new -r "$base" -m 'change A' >/dev/null 2>&1
  printf 'l1\nl2-A\nl3\nl4\nl5\nl6\nl7\nl8\nl9\n' > f.txt
  $JJ describe -m 'change A' >/dev/null 2>&1
  A=$($JJ log --no-graph -r 'description(substring:"change A")' -T 'change_id.short()')
  $JJ new -r "$base" -m 'change B' >/dev/null 2>&1
  printf 'l1\nl2\nl3\nl4\nl5\nl6\nl7\nl8-B\nl9\n' > f.txt
  $JJ describe -m 'change B' >/dev/null 2>&1
  B=$($JJ log --no-graph -r 'description(substring:"change B")' -T 'change_id.short()')
}

# setup_conflict_pair DIR — base + two CONFLICTING changes (same line); sets A B
setup_conflict_pair() {
  new_repo "$1"; cd "$1"
  printf 'apple\ngrape\norange\n' > fruit.txt
  $JJ describe -m 'base' >/dev/null 2>&1
  local base; base=$($JJ log --no-graph -r @ -T 'change_id.short()')
  $JJ new -r "$base" -m 'change A' >/dev/null 2>&1
  printf 'apple\ngrapefruit\norange\n' > fruit.txt
  $JJ describe -m 'change A' >/dev/null 2>&1
  A=$($JJ log --no-graph -r 'description(substring:"change A")' -T 'change_id.short()')
  $JJ new -r "$base" -m 'change B' >/dev/null 2>&1
  printf 'APPLE\nGRAPE\nORANGE\n' > fruit.txt
  $JJ describe -m 'change B' >/dev/null 2>&1
  B=$($JJ log --no-graph -r 'description(substring:"change B")' -T 'change_id.short()')
}

pass() { echo "PASS"; exit 0; }
fail() { echo "FAIL: $*"; exit 1; }
