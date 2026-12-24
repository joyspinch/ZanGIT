#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ZAN_LANG_DIR="${ZAN_LANG_DIR:-$ROOT/../zan-lang}"
ZANC="${ZANC:-$ZAN_LANG_DIR/build/zanc}"
PKG_DIR="${ZAN_PKG_DIR:-$ROOT/../zan-packages-split}"
if [[ ! -d "$PKG_DIR" && -d "$ZAN_LANG_DIR/packages" ]]; then
  PKG_DIR="$ZAN_LANG_DIR/packages"
fi
ZANGIT="/tmp/zangit_core_harness_$$"
TMP_REPO="/tmp/zangit_parity_test_$$"
AUTH_TMP="/tmp/zangit_auth_tls_$$"
TLS_SRV_PID=""
rm -rf "$ZANGIT" "$TMP_REPO" "$AUTH_TMP"

if [[ -z "${DYLD_LIBRARY_PATH:-}" ]]; then
  for cand in \
    "${LLVM_LIB_DIR:-}" \
    "$HOME/.homebrew/opt/llvm/lib" \
    "$(cd "$ROOT/../.." && pwd)/.homebrew/opt/llvm/lib" \
    "/opt/homebrew/opt/llvm/lib" \
    "/opt/homebrew/opt/llvm@20/lib" \
    "/usr/local/opt/llvm/lib"; do
    if [[ -n "$cand" && -f "$cand/libLLVM.dylib" ]]; then
      export DYLD_LIBRARY_PATH="$cand"
      llvm_bin="${cand%/lib}/bin"
      if [[ -d "$llvm_bin" ]]; then export PATH="$llvm_bin:$PATH"; fi
      break
    fi
  done
fi

cleanup() {
  if [[ -n "${TLS_SRV_PID:-}" ]]; then
    kill "$TLS_SRV_PID" >/dev/null 2>&1 || true
  fi
  rm -rf "$ZANGIT" "$TMP_REPO" "$AUTH_TMP"
}
trap cleanup EXIT

echo "=== [0] Compiling temporary ZanGitCoreHarness ==="
"$ZANC" \
  $(find "$ROOT/src/core" "$ROOT/src/diagnostics" -name "*.zan" ! -name "GitCommercialService.zan") \
  "$ROOT/tests/ZanGitCoreHarness.zan" \
  --entry "$ROOT/tests/ZanGitCoreHarness.zan" \
  --auto-stdlib \
  --pkg-dir "$PKG_DIR" \
  -O2 \
  -o "$ZANGIT"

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
"$ZANGIT" -C "$TMP_REPO" reset --hard HEAD

echo "=== [7] Pure-Zan Hunk Stage/Unstage/Discard, Rename [R], Conflict [U] Resolve & Multi-Parent Merge Commit ==="
# 7a. Multi-hunk file: stage hunk #1, unstage hunk #1, discard hunk #1 while preserving hunk #2
python3 - "$TMP_REPO/multi.txt" <<'PY'
import sys
lines = [f"line {i}\n" for i in range(1, 21)]
open(sys.argv[1], "w").writelines(lines)
PY
"$ZANGIT" -C "$TMP_REPO" add multi.txt
"$ZANGIT" -C "$TMP_REPO" commit -m "feat: add 20-line multi.txt"

python3 - "$TMP_REPO/multi.txt" <<'PY'
import sys
lines = [f"line {i}\n" for i in range(1, 21)]
lines[1] = "line 2 HUNK_ONE_EDIT\n"
lines[18] = "line 19 HUNK_TWO_EDIT\n"
open(sys.argv[1], "w").writelines(lines)
PY

"$ZANGIT" -C "$TMP_REPO" stage-hunk multi.txt 1
git -C "$TMP_REPO" diff --cached multi.txt | grep -q "+line 2 HUNK_ONE_EDIT"
if git -C "$TMP_REPO" diff --cached multi.txt | grep -q "HUNK_TWO_EDIT"; then
  echo "FAIL: hunk 2 should remain unstaged" >&2
  exit 1
fi
git -C "$TMP_REPO" diff multi.txt | grep -q "+line 19 HUNK_TWO_EDIT"

"$ZANGIT" -C "$TMP_REPO" unstage-hunk multi.txt 1
[[ -z "$(git -C "$TMP_REPO" diff --cached multi.txt)" ]]

"$ZANGIT" -C "$TMP_REPO" discard-hunk multi.txt 1
if grep -q "HUNK_ONE_EDIT" "$TMP_REPO/multi.txt"; then
  echo "FAIL: discard-hunk 1 did not revert hunk 1" >&2
  exit 1
fi
grep -q "HUNK_TWO_EDIT" "$TMP_REPO/multi.txt"
"$ZANGIT" -C "$TMP_REPO" reset --hard HEAD

# 7b. Pure-Zan Rename [R] detection & atomic unstage restoration
git -C "$TMP_REPO" mv src/main.zan src/entry.zan
REN_ST=$("$ZANGIT" -C "$TMP_REPO" status)
echo "$REN_ST"
echo "$REN_ST" | grep -q "R  src/main.zan -> src/entry.zan"

"$ZANGIT" -C "$TMP_REPO" unstage src/entry.zan
UNREN_ST=$(git -C "$TMP_REPO" status --porcelain)
echo "$UNREN_ST"
echo "$UNREN_ST" | grep -q "^ D src/main.zan"
echo "$UNREN_ST" | grep -q "^?? src/entry.zan"

"$ZANGIT" -C "$TMP_REPO" add .
"$ZANGIT" -C "$TMP_REPO" status | grep -q "R  src/main.zan -> src/entry.zan"
"$ZANGIT" -C "$TMP_REPO" commit -m "refactor: move main to entry"
git -C "$TMP_REPO" show --name-status --oneline HEAD | grep -q "^R100"

# 7c. Empty-commit guard, Amend commit message update & local timezone offset check
if "$ZANGIT" -C "$TMP_REPO" commit -m "should fail empty commit" >/dev/null 2>&1; then
  echo "FAIL: empty commit without staged changes should be rejected" >&2
  exit 1
fi
"$ZANGIT" -C "$TMP_REPO" commit --amend -m "refactor: rename main.zan to entry.zan (amended)"
[[ "$(git -C "$TMP_REPO" log -1 --format=%s)" == "refactor: rename main.zan to entry.zan (amended)" ]]
COMMIT_TZ=$(git -C "$TMP_REPO" log -1 --format=%ai | awk '{print $3}')
EXPECTED_TZ=$(date +%z)
echo "Commit timezone: $COMMIT_TZ (system: $EXPECTED_TZ)"
[[ "$COMMIT_TZ" == "$EXPECTED_TZ" ]]
git -C "$TMP_REPO" fsck --full --strict

# 7d. Real merge conflict [U] detection, Pure-Zan --theirs resolution, 2-parent merge commit & detached checkout
"$ZANGIT" -C "$TMP_REPO" branch conflict-side
printf "ours line on main\n" > "$TMP_REPO/conflict.txt"
"$ZANGIT" -C "$TMP_REPO" add conflict.txt
"$ZANGIT" -C "$TMP_REPO" commit -m "feat: ours conflict.txt"

"$ZANGIT" -C "$TMP_REPO" checkout conflict-side
printf "theirs line on branch\n" > "$TMP_REPO/conflict.txt"
"$ZANGIT" -C "$TMP_REPO" add conflict.txt
"$ZANGIT" -C "$TMP_REPO" commit -m "feat: theirs conflict.txt"

"$ZANGIT" -C "$TMP_REPO" checkout main
git -C "$TMP_REPO" merge conflict-side >/dev/null 2>&1 || true
CONF_ST=$("$ZANGIT" -C "$TMP_REPO" status)
echo "$CONF_ST"
echo "$CONF_ST" | grep -q "UU conflict.txt"

if "$ZANGIT" -C "$TMP_REPO" commit -m "blocked by conflict" >/dev/null 2>&1; then
  echo "FAIL: commit must be blocked while index has unmerged conflicts" >&2
  exit 1
fi

"$ZANGIT" -C "$TMP_REPO" resolve --theirs conflict.txt
[[ "$(cat "$TMP_REPO/conflict.txt")" == "theirs line on branch" ]]
"$ZANGIT" -C "$TMP_REPO" commit -m "Merge branch 'conflict-side' via Pure-Zan"
PARENT_CNT=$(git -C "$TMP_REPO" log -1 --format=%P | wc -w | tr -d ' ')
echo "Merge commit parent count: $PARENT_CNT"
[[ "$PARENT_CNT" == "2" ]]
[[ ! -e "$TMP_REPO/.git/MERGE_HEAD" ]]

# Detached commit/tag checkout
"$ZANGIT" -C "$TMP_REPO" checkout --detach v0.1.0
"$ZANGIT" -C "$TMP_REPO" status | grep -q "(detached"
git -C "$TMP_REPO" fsck --full --strict

# 7e. Governance core unit tests (Update SemVer/JSON/SHA256, UndoLastCommitSoft, SmartCheckoutWithAutoStash, WorkspaceStore)
GOV_BIN="/tmp/zangit_gov_core_$$"
"$ZANC" \
  $(find "$ROOT/src/core" "$ROOT/src/diagnostics" -name "*.zan" ! -name "GitCommercialService.zan") \
  "$ROOT/tests/test_governance_core.zan" \
  --entry "$ROOT/tests/test_governance_core.zan" \
  --auto-stdlib \
  --pkg-dir "$PKG_DIR" \
  -O2 \
  -o "$GOV_BIN"
"$GOV_BIN"
rm -f "$GOV_BIN"

echo "=== [8] Self-Signed TLS Cert + HTTP 401 Basic Auth + Scoped PAT Sync ==="
mkdir -p "$AUTH_TMP/home" "$AUTH_TMP/srv"
AUTH_HOME="$AUTH_TMP/home"

git init --bare "$AUTH_TMP/srv/secure.git" >/dev/null
git -C "$AUTH_TMP/srv/secure.git" config http.receivepack true

git clone "$AUTH_TMP/srv/secure.git" "$AUTH_TMP/seed" >/dev/null 2>&1
git -C "$AUTH_TMP/seed" config user.name "Seed Bot"
git -C "$AUTH_TMP/seed" config user.email "seed@zangit.local"
printf "secure payload v1\n" > "$AUTH_TMP/seed/hello.txt"
git -C "$AUTH_TMP/seed" add hello.txt
git -C "$AUTH_TMP/seed" commit -m "feat: seed secure repo" >/dev/null
git -C "$AUTH_TMP/seed" push origin HEAD:refs/heads/main >/dev/null 2>&1
git -C "$AUTH_TMP/srv/secure.git" symbolic-ref HEAD refs/heads/main

openssl req -x509 -newkey rsa:2048 -nodes \
  -keyout "$AUTH_TMP/key.pem" \
  -out "$AUTH_TMP/cert.pem" \
  -days 1 -subj "/CN=127.0.0.1" \
  -addext "subjectAltName=IP:127.0.0.1" >/dev/null 2>&1

python3 - "$AUTH_TMP/srv" "$AUTH_TMP/cert.pem" "$AUTH_TMP/key.pem" "$AUTH_TMP/port.txt" <<'PY' &
import base64, http.server, os, ssl, subprocess, sys

git_root, cert_file, key_file, port_file = sys.argv[1:5]
expected_auth = "Basic " + base64.b64encode(b"zanuser:zantoken-secret-999").decode("ascii")

class GitSmartHttpsHandler(http.server.BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def _handle_git(self):
        auth = self.headers.get("Authorization", "")
        if auth != expected_auth:
            self.send_response(401)
            self.send_header("WWW-Authenticate", 'Basic realm="ZanGIT Secure"')
            self.send_header("Content-Length", "12")
            self.end_headers()
            self.wfile.write(b"Unauthorized")
            return

        raw_path = self.path
        if "?" in raw_path:
            path_info, query = raw_path.split("?", 1)
        else:
            path_info, query = raw_path, ""

        length = int(self.headers.get("Content-Length", "0") or "0")
        body = self.rfile.read(length) if length > 0 else b""

        env = os.environ.copy()
        env["GIT_PROJECT_ROOT"] = git_root
        env["GIT_HTTP_EXPORT_ALL"] = "1"
        env["PATH_INFO"] = path_info
        env["QUERY_STRING"] = query
        env["REQUEST_METHOD"] = self.command
        env["CONTENT_TYPE"] = self.headers.get("Content-Type", "")
        env["CONTENT_LENGTH"] = str(len(body))
        env["REMOTE_USER"] = "zanuser"
        env["REMOTE_ADDR"] = "127.0.0.1"

        proc = subprocess.run(["git", "http-backend"], input=body, stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env)
        out = proc.stdout
        sep = b"\r\n\r\n" if b"\r\n\r\n" in out else b"\n\n"
        hdr_blob, payload = out.split(sep, 1)
        status_code = 200
        headers = []
        for line in hdr_blob.decode("latin1").splitlines():
            if not line.strip():
                continue
            k, v = line.split(":", 1)
            k_low = k.strip().lower()
            v_str = v.strip()
            if k_low == "status":
                status_code = int(v_str.split()[0])
            else:
                headers.append((k.strip(), v_str))

        self.send_response(status_code)
        for k, v in headers:
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(payload)

    def do_GET(self):
        self._handle_git()

    def do_POST(self):
        self._handle_git()

httpd = http.server.ThreadingHTTPServer(("127.0.0.1", 0), GitSmartHttpsHandler)
ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
ctx.load_cert_chain(certfile=cert_file, keyfile=key_file)
httpd.socket = ctx.wrap_socket(httpd.socket, server_side=True)
with open(port_file, "w") as f:
    f.write(str(httpd.server_address[1]))
httpd.serve_forever()
PY
TLS_SRV_PID=$!

for _ in $(seq 1 40); do
  [[ -s "$AUTH_TMP/port.txt" ]] && break
  sleep 0.05
done
TLS_PORT=$(cat "$AUTH_TMP/port.txt")
SCHEME="https"
DELIM="://"
SECURE_URL="${SCHEME}${DELIM}127.0.0.1:${TLS_PORT}/secure.git"

# 8a. Untrusted self-signed TLS cert must fail fast with SSL diagnosis (no hang)
set +e
SSL_ERR=$(HOME="$AUTH_HOME" "$ZANGIT" clone "$SECURE_URL" "$AUTH_TMP/wc1" 2>&1)
SSL_RC=$?
set -e
echo "$SSL_ERR"
[[ "$SSL_RC" -ne 0 ]]
echo "$SSL_ERR" | grep -q "SSL / TLS 证书校验失败"

# 8b. Trust self-signed origin -> next attempt must fail fast with 401 HTTPS Auth diagnosis
HOME="$AUTH_HOME" "$ZANGIT" auth trust-ssl "$SECURE_URL"
set +e
AUTH_ERR=$(HOME="$AUTH_HOME" "$ZANGIT" clone "$SECURE_URL" "$AUTH_TMP/wc1" 2>&1)
AUTH_RC=$?
set -e
echo "$AUTH_ERR"
[[ "$AUTH_RC" -ne 0 ]]
echo "$AUTH_ERR" | grep -q "远端仓库需要身份授权"

# 8c. Save PAT credential -> verify auth.json permission is 600 and clone/push/fetch succeed without leaking token into .git/config
HOME="$AUTH_HOME" "$ZANGIT" auth add-token "$SECURE_URL" zanuser zantoken-secret-999
AUTH_PERM=$(python3 -c 'import os,sys; print(oct(os.stat(sys.argv[1]).st_mode & 0o777))' "$AUTH_HOME/.zangit/auth.json")
echo "auth.json mode: $AUTH_PERM"
[[ "$AUTH_PERM" == "0o600" ]]

HOME="$AUTH_HOME" "$ZANGIT" clone "$SECURE_URL" "$AUTH_TMP/wc1"
grep -q "secure payload v1" "$AUTH_TMP/wc1/hello.txt"
ORIGIN_CFG=$(git -C "$AUTH_TMP/wc1" remote get-url origin)
if echo "$ORIGIN_CFG" | grep -q "zantoken-secret-999"; then
  echo "FAIL: PAT token leaked into .git/config remote URL" >&2
  exit 1
fi

HOME="$AUTH_HOME" "$ZANGIT" -C "$AUTH_TMP/wc1" config user.name "Secure Tester"
HOME="$AUTH_HOME" "$ZANGIT" -C "$AUTH_TMP/wc1" config user.email "secure@zangit.local"
printf "secure payload v2 pushed\n" >> "$AUTH_TMP/wc1/hello.txt"
HOME="$AUTH_HOME" "$ZANGIT" -C "$AUTH_TMP/wc1" add hello.txt
HOME="$AUTH_HOME" "$ZANGIT" -C "$AUTH_TMP/wc1" commit -m "feat: push over self-signed tls + pat"
HOME="$AUTH_HOME" "$ZANGIT" -C "$AUTH_TMP/wc1" push origin
HOME="$AUTH_HOME" "$ZANGIT" -C "$AUTH_TMP/wc1" fetch origin
HOME="$AUTH_HOME" "$ZANGIT" -C "$AUTH_TMP/wc1" auth test origin | grep -q "验证通过"
[[ "$(git -C "$AUTH_TMP/srv/secure.git" log -1 --format=%s)" == "feat: push over self-signed tls + pat" ]]

# 8d. HTTPS <-> SSH URL protocol conversion round-trip
CONV_HTTPS=$(HOME="$AUTH_HOME" "$ZANGIT" auth convert-url "git@git.corp.local:platform/engine.git")
[[ "$CONV_HTTPS" == "${SCHEME}${DELIM}git.corp.local/platform/engine.git" ]]
CONV_SSH=$(HOME="$AUTH_HOME" "$ZANGIT" auth convert-url "$CONV_HTTPS")
[[ "$CONV_SSH" == "git@git.corp.local:platform/engine.git" ]]

echo "=== [9] Governance & Release Version Consistency ==="
FILE_VER="$(tr -d '[:space:]' < "$ROOT/VERSION")"
CODE_VER="$(sed -n 's/.*AppVersion = "\([^"]*\)".*/\1/p' "$ROOT/src/core/GitUpdateService.zan" | head -n 1)"
echo "VERSION=$FILE_VER | GitUpdateService.AppVersion=$CODE_VER"
[[ -n "$FILE_VER" && "$FILE_VER" == "$CODE_VER" ]]
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/verify_compliance.py"

echo "ALL PARITY CHECKS PASSED!"
