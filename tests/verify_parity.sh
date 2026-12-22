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

echo "=== [4] Pure-Zan Reset, Stash, Lock Cleanup & Multi-Repo Batch ==="
# Stash push/list/pop parity
printf "temporary stash change\n" >> "$TMP_REPO/README.md"
"$ZANGIT" -C "$TMP_REPO" stash push "wip-test"
STASH_LIST=$("$ZANGIT" -C "$TMP_REPO" stash list)
echo "$STASH_LIST"
echo "$STASH_LIST" | grep -q "stash@{0}"
"$ZANGIT" -C "$TMP_REPO" stash pop
grep -q "temporary stash change" "$TMP_REPO/README.md"

# Pure-Zan reset --hard parity
"$ZANGIT" -C "$TMP_REPO" reset --hard HEAD
if grep -q "temporary stash change" "$TMP_REPO/README.md"; then
  echo "FAIL: reset --hard did not restore README.md" >&2
  exit 1
fi
git -C "$TMP_REPO" fsck --full --strict

# Stale lock cleanup + multi-repo batch discovery & batch commit
BATCH_ROOT="/tmp/zangit_batch_test_$$"
rm -rf "$BATCH_ROOT"
mkdir -p "$BATCH_ROOT/repo_a" "$BATCH_ROOT/repo_b"
"$ZANGIT" init "$BATCH_ROOT/repo_a"
"$ZANGIT" init "$BATCH_ROOT/repo_b"
printf "[user]\n\tname = Batch Bot\n\temail = bot@zangit.local\n" >> "$BATCH_ROOT/repo_a/.git/config"
printf "[user]\n\tname = Batch Bot\n\temail = bot@zangit.local\n" >> "$BATCH_ROOT/repo_b/.git/config"
printf "alpha\n" > "$BATCH_ROOT/repo_a/a.txt"
touch "$BATCH_ROOT/repo_a/.git/index.lock"
LOCK_OUT=$("$ZANGIT" batch "$BATCH_ROOT" clean-locks)
echo "$LOCK_OUT"
echo "$LOCK_OUT" | grep -q "\[OK\] repo_a"
BATCH_COMMIT=$("$ZANGIT" batch "$BATCH_ROOT" commit "chore: batch commit dirty repos")
echo "$BATCH_COMMIT"
echo "$BATCH_COMMIT" | grep -q "\[OK\] repo_a"
echo "$BATCH_COMMIT" | grep -q "\[SKIP\] repo_b"
git -C "$BATCH_ROOT/repo_a" fsck --full --strict
rm -rf "$BATCH_ROOT"

echo "=== [5] Pure-Zan File History, Author Stats, Worktrees & Patch Export ==="
"$ZANGIT" -C "$TMP_REPO" checkout feature/fast-diff
FH_OUT=$("$ZANGIT" -C "$TMP_REPO" file-history README.md)
echo "$FH_OUT"
echo "$FH_OUT" | grep -q "perf: update readme on feature branch"
echo "$FH_OUT" | grep -q "feat: initial pure-zan commit"

STATS_OUT=$("$ZANGIT" -C "$TMP_REPO" stats)
echo "$STATS_OUT"
echo "$STATS_OUT" | grep -q "2 Zan Tester"

WT_OUT=$("$ZANGIT" -C "$TMP_REPO" worktrees)
echo "$WT_OUT"
echo "$WT_OUT" | grep -q "feature/fast-diff"

PATCH_FILE="$TMP_REPO/head.patch"
"$ZANGIT" -C "$TMP_REPO" export-patch HEAD "$PATCH_FILE"
test -s "$PATCH_FILE"
grep -q "Subject: \[PATCH\] perf: update readme on feature branch" "$PATCH_FILE"

echo "=== [6] Pure-Zan Config, Remotes CRUD, .gitignore & Dirty-Worktree Safety ==="
# 6a. Pure-Zan config get/set/unset/subsection cross-checked against official git config
"$ZANGIT" -C "$TMP_REPO" config user.name "Zan Config Master"
"$ZANGIT" -C "$TMP_REPO" config core.autocrlf input
"$ZANGIT" -C "$TMP_REPO" config pull.rebase true
[[ "$(git -C "$TMP_REPO" config --local --get user.name)" == "Zan Config Master" ]]
[[ "$(git -C "$TMP_REPO" config --local --get core.autocrlf)" == "input" ]]
[[ "$(git -C "$TMP_REPO" config --local --get pull.rebase)" == "true" ]]
"$ZANGIT" -C "$TMP_REPO" config --unset pull.rebase
if git -C "$TMP_REPO" config --local --get pull.rebase >/dev/null 2>&1; then
  echo "FAIL: pull.rebase should have been unset" >&2
  exit 1
fi

# 6b. Pure-Zan remote add / set-url / rename / remove cross-checked against official git remote -v
"$ZANGIT" -C "$TMP_REPO" remote add origin "git@git.zangit.local:team/core.git"
[[ "$(git -C "$TMP_REPO" remote get-url origin)" == "git@git.zangit.local:team/core.git" ]]
"$ZANGIT" -C "$TMP_REPO" remote set-url origin "git@git.zangit.local:team/core-v2.git"
[[ "$(git -C "$TMP_REPO" remote get-url origin)" == "git@git.zangit.local:team/core-v2.git" ]]
"$ZANGIT" -C "$TMP_REPO" config branch.main.remote origin
"$ZANGIT" -C "$TMP_REPO" config branch.main.merge refs/heads/main
"$ZANGIT" -C "$TMP_REPO" remote rename origin upstream
[[ "$(git -C "$TMP_REPO" remote get-url upstream)" == "git@git.zangit.local:team/core-v2.git" ]]
[[ "$(git -C "$TMP_REPO" config --local --get branch.main.remote)" == "upstream" ]]
"$ZANGIT" -C "$TMP_REPO" remote remove upstream
[[ -z "$(git -C "$TMP_REPO" remote)" ]]

# 6c. Pure-Zan .gitignore rule append
"$ZANGIT" -C "$TMP_REPO" ignore add "*.cache"
printf "cached\n" > "$TMP_REPO/build.cache"
if "$ZANGIT" -C "$TMP_REPO" status | grep -q "build.cache"; then
  echo "FAIL: build.cache should be ignored after ignore add" >&2
  exit 1
fi

# 6d. Dirty-worktree checkout safety gate (must block conflicting dirty README.md, carry over non-conflicting file)
printf "UNCOMMITTED USER WORK\n" >> "$TMP_REPO/README.md"
if "$ZANGIT" -C "$TMP_REPO" checkout main >/dev/null 2>&1; then
  echo "FAIL: checkout main should have blocked overwriting dirty README.md" >&2
  exit 1
fi
grep -q "UNCOMMITTED USER WORK" "$TMP_REPO/README.md"

"$ZANGIT" -C "$TMP_REPO" reset --hard HEAD
printf "// non-conflicting dirty edit\n" >> "$TMP_REPO/src/main.zan"
"$ZANGIT" -C "$TMP_REPO" checkout main
grep -q "non-conflicting dirty edit" "$TMP_REPO/src/main.zan"

echo "ALL PARITY CHECKS PASSED!"
