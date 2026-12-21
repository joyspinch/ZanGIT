#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ZANGIT="$ROOT/build/zangit-cli"
TMP_REPO="/tmp/zangit_parity_test_$$"
rm -rf "$TMP_REPO"

cleanup() {
  rm -rf "$TMP_REPO"
}
trap cleanup EXIT

echo "=== [1] Pure-Zan init, add, commit, branch, checkout, tag + git fsck ==="
"$ZANGIT" init "$TMP_REPO"

# Configure user in local git config
cat >> "$TMP_REPO/.git/config" <<'EOF'
[user]
	name = Zan Tester
	email = tester@zangit.local
EOF

mkdir -p "$TMP_REPO/src"
printf "hello zan\nline 2\nline 3\n" > "$TMP_REPO/README.md"
printf "func main() {\n    return 0;\n}\n" > "$TMP_REPO/src/main.zan"
printf "*.tmp\nignored_dir/\n" > "$TMP_REPO/.gitignore"
printf "skip me\n" > "$TMP_REPO/junk.tmp"
mkdir -p "$TMP_REPO/ignored_dir"
printf "skip dir\n" > "$TMP_REPO/ignored_dir/a.txt"

STATUS_OUT=$("$ZANGIT" -C "$TMP_REPO" status)
echo "$STATUS_OUT"
echo "$STATUS_OUT" | grep -q "?? README.md"
echo "$STATUS_OUT" | grep -q "?? src/main.zan"
if echo "$STATUS_OUT" | grep -q "junk.tmp"; then
  echo "FAIL: junk.tmp should be ignored" >&2
  exit 1
fi
if echo "$STATUS_OUT" | grep -q "ignored_dir"; then
  echo "FAIL: ignored_dir should be ignored" >&2
  exit 1
fi

"$ZANGIT" -C "$TMP_REPO" add .
"$ZANGIT" -C "$TMP_REPO" commit -m "feat: initial pure-zan commit"

# Verify with official git fsck & git log!
git -C "$TMP_REPO" fsck --full --strict
GIT_LOG1=$(git -C "$TMP_REPO" log -n 1 --pretty=format:"%s|%an")
echo "Official git log: $GIT_LOG1"
[[ "$GIT_LOG1" == "feat: initial pure-zan commit|Zan Tester" ]]

# Verify clean status in both zangit and official git
GIT_ST1=$(git -C "$TMP_REPO" status --porcelain)
[[ -z "$GIT_ST1" ]]

echo "=== [2] Modify file, verify Myers diff, branch & checkout ==="
"$ZANGIT" -C "$TMP_REPO" branch feature/fast-diff
"$ZANGIT" -C "$TMP_REPO" checkout feature/fast-diff

printf "hello zan\nline 2 modified\nline 3\nline 4 added\n" > "$TMP_REPO/README.md"
DIFF_OUT=$("$ZANGIT" -C "$TMP_REPO" diff README.md)
echo "$DIFF_OUT"
echo "$DIFF_OUT" | grep -q -- "-line 2"
echo "$DIFF_OUT" | grep -q -- "+line 2 modified"
echo "$DIFF_OUT" | grep -q -- "+line 4 added"

"$ZANGIT" -C "$TMP_REPO" add README.md
"$ZANGIT" -C "$TMP_REPO" commit -m "perf: update readme on feature branch"
"$ZANGIT" -C "$TMP_REPO" tag v0.1.0

# Official git fsck again!
git -C "$TMP_REPO" fsck --full --strict

# Checkout back to main and verify README.md restored
"$ZANGIT" -C "$TMP_REPO" checkout main
grep -q "^line 2$" "$TMP_REPO/README.md"
if grep -q "line 4 added" "$TMP_REPO/README.md"; then
  echo "FAIL: checkout main did not restore README.md" >&2
  exit 1
fi

echo "=== [3] Pure-Zan log & search parity ==="
LOG_OUT=$("$ZANGIT" -C "$TMP_REPO" log -n 10)
echo "$LOG_OUT"
echo "$LOG_OUT" | grep -q "feat: initial pure-zan commit"
echo "$LOG_OUT" | grep -q "perf: update readme on feature branch"
echo "$LOG_OUT" | grep -q "tag: v0.1.0"

echo "ALL PARITY CHECKS PASSED!"
