#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ZANC="${ZANC:-/Users/qq/Desktop/zan-lang/build/zanc}"
PKG_DIR="${ZAN_PKG_DIR:-/Users/qq/Desktop/zan-packages-split}"
VERSION="${VERSION:-0.1.0}"
DIST="$ROOT/dist"

# Auto-detect LLVM shared library directory on macOS if not already set
if [[ -z "${DYLD_LIBRARY_PATH:-}" ]]; then
  for cand in \
    "${LLVM_LIB_DIR:-}" \
    "/Users/qq/.homebrew/opt/llvm/lib" \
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

# Auto-detect lld/lld-link directory on macOS for cross-linking (Windows / Linux)
if ! command -v lld-link >/dev/null 2>&1; then
  for lld_cand in \
    "${LLD_BIN_DIR:-}" \
    "/Users/qq/.homebrew/opt/lld/bin" \
    "/Users/qq/.homebrew/opt/lld@23/bin" \
    "/opt/homebrew/opt/lld/bin" \
    "/usr/local/opt/lld/bin"; do
    if [[ -n "$lld_cand" && -x "$lld_cand/lld-link" ]]; then
      export PATH="$lld_cand:$PATH"
      break
    fi
  done
fi

CORE_SRCS=(
  "$ROOT/src/core/GitPlatform.zan"
  "$ROOT/src/core/GitOid.zan"
  "$ROOT/src/core/GitModels.zan"
  "$ROOT/src/core/GitZlib.zan"
  "$ROOT/src/core/GitPackReader.zan"
  "$ROOT/src/core/GitObjectStore.zan"
  "$ROOT/src/core/GitIndex.zan"
  "$ROOT/src/core/GitIgnore.zan"
  "$ROOT/src/core/GitHunkPatcher.zan"
  "$ROOT/src/core/GitDiffEngine.zan"
  "$ROOT/src/core/GitConfig.zan"
  "$ROOT/src/core/GitGraph.zan"
  "$ROOT/src/core/GitRepository.zan"
  "$ROOT/src/core/GitRepository.Ops.zan"
  "$ROOT/src/core/GitRepository.Hunk.zan"
  "$ROOT/src/core/GitAuthManager.zan"
  "$ROOT/src/core/GitAdvanced.zan"
  "$ROOT/src/core/GitResourceGuard.zan"
  "$ROOT/src/core/GitWorkspaceStore.zan"
)

GUI_SRCS=(
  "${CORE_SRCS[@]}"
  "$ROOT/src/app/GitFileTreeBuilder.zan"
  "$ROOT/src/app/ZanGitRows.zan"
  "$ROOT/src/app/ZanGitApp.zan"
  "$ROOT/src/app/ZanGitApp.RepoOps.zan"
  "$ROOT/src/app/ZanGitApp.Batch.zan"
  "$ROOT/src/app/ZanGitApp.Menus.zan"
  "$ROOT/src/app/ZanGitApp.Modals.zan"
  "$ROOT/src/app/ZanGitApp.ConfigModal.zan"
  "$ROOT/src/app/ZanGitApp.AuthModal.zan"
)

TARGETS="${1:-all}"
mkdir -p "$DIST"

build_macos_arm64() {
  local out_dir="$DIST/ZanGIT-macos-arm64"
  local app_dir="$out_dir/ZanGIT.app"
  rm -rf "$out_dir"
  mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"

  echo "[publish] macOS arm64 — zangit-cli..."
  "$ZANC" \
    "${CORE_SRCS[@]}" \
    "$ROOT/src/cli/ZanGitCli.zan" \
    --entry "$ROOT/src/cli/ZanGitCli.zan" \
    --target macos-arm64 \
    --auto-stdlib \
    --pkg-dir "$PKG_DIR" \
    -O2 \
    --strip \
    -o "$out_dir/zangit-cli"

  echo "[publish] macOS arm64 — ZanGIT.app..."
  "$ZANC" \
    "${GUI_SRCS[@]}" \
    --entry "$ROOT/src/app/ZanGitApp.zan" \
    --embed "$ROOT/src/app/ZanGitApp.html=ZanGitApp.html" \
    --target macos-arm64 \
    --auto-stdlib \
    --pkg-dir "$PKG_DIR" \
    -O2 \
    --strip \
    -o "$app_dir/Contents/MacOS/ZanGIT"

  cp "$ROOT/assets/zangit.icns" "$app_dir/Contents/Resources/zangit.icns"
  cat > "$app_dir/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>ZanGIT</string>
  <key>CFBundleDisplayName</key>
  <string>ZanGIT</string>
  <key>CFBundleIdentifier</key>
  <string>dev.zan.zangit</string>
  <key>CFBundleVersion</key>
  <string>${VERSION}</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleExecutable</key>
  <string>ZanGIT</string>
  <key>CFBundleIconFile</key>
  <string>zangit.icns</string>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>LSMinimumSystemVersion</key>
  <string>11.0</string>
</dict>
</plist>
EOF

  (cd "$DIST" && rm -f "ZanGIT-v${VERSION}-macos-arm64.zip" && zip -qry "ZanGIT-v${VERSION}-macos-arm64.zip" "ZanGIT-macos-arm64")
  echo "[publish] Ready: $DIST/ZanGIT-v${VERSION}-macos-arm64.zip"
}

ensure_win_crt_shim() {
  local crt_shim="$ROOT/build/win_crt_shim.obj"
  mkdir -p "$ROOT/build"
  if [[ -f "$crt_shim" ]]; then return 0; fi
  local cc_bin=""
  for c_cand in \
    "/Users/qq/.homebrew/opt/llvm/bin/clang" \
    "/Users/qq/.homebrew/opt/llvm@23/bin/clang" \
    "/opt/homebrew/opt/llvm/bin/clang" \
    "$(command -v clang || true)"; do
    if [[ -n "$c_cand" && -x "$c_cand" ]]; then cc_bin="$c_cand"; break; fi
  done
  if [[ -z "$cc_bin" ]]; then return 0; fi
  local tmp_c="/tmp/zangit_win_crt_shim_$$.c"
  cat > "$tmp_c" <<'CEOF'
int _fltused = 0x9875;
#if defined(_M_X64) || defined(__x86_64__)
__asm__(
    ".globl __chkstk\n"
    "__chkstk:\n"
    "  subq $16, %rsp\n"
    "  movq %r10, (%rsp)\n"
    "  movq %r11, 8(%rsp)\n"
    "  leaq 24(%rsp), %r10\n"
    "  subq %rax, %r10\n"
    "  cmovbq %rsp, %r10\n"
    "  andq $-4096, %r10\n"
    "  leaq 24(%rsp), %r11\n"
    "  andq $-4096, %r11\n"
    "  cmpq %r10, %r11\n"
    "  jbe .Lchkstk_done\n"
    ".Lchkstk_loop:\n"
    "  subq $4096, %r11\n"
    "  testq %r11, (%r11)\n"
    "  cmpq %r10, %r11\n"
    "  ja .Lchkstk_loop\n"
    ".Lchkstk_done:\n"
    "  movq (%rsp), %r10\n"
    "  movq 8(%rsp), %r11\n"
    "  addq $16, %rsp\n"
    "  ret\n"
);
#endif
CEOF
  "$cc_bin" --target=x86_64-pc-windows-msvc -O2 -fno-stack-protector -c "$tmp_c" -o "$crt_shim"
  rm -f "$tmp_c"
}

build_win_x64() {
  local out_dir="$DIST/ZanGIT-win-x64"
  rm -rf "$out_dir"
  mkdir -p "$out_dir"
  ensure_win_crt_shim

  local extra_link=()
  if [[ -f "$ROOT/build/win_crt_shim.obj" ]]; then
    extra_link=(--link-obj "$ROOT/build/win_crt_shim.obj")
  fi

  echo "[publish] Windows x64 — zangit-cli.exe..."
  "$ZANC" \
    "${CORE_SRCS[@]}" \
    "$ROOT/src/cli/ZanGitCli.zan" \
    --entry "$ROOT/src/cli/ZanGitCli.zan" \
    --target win-x64 \
    --subsystem console \
    --icon "$ROOT/assets/zangit.ico" \
    "${extra_link[@]}" \
    --auto-stdlib \
    --pkg-dir "$PKG_DIR" \
    -O2 \
    --strip \
    -o "$out_dir/zangit-cli.exe"

  echo "[publish] Windows x64 — ZanGIT.exe..."
  "$ZANC" \
    "${GUI_SRCS[@]}" \
    --entry "$ROOT/src/app/ZanGitApp.zan" \
    --embed "$ROOT/src/app/ZanGitApp.html=ZanGitApp.html" \
    --target win-x64 \
    --subsystem windows \
    --icon "$ROOT/assets/zangit.ico" \
    "${extra_link[@]}" \
    --auto-stdlib \
    --pkg-dir "$PKG_DIR" \
    -O2 \
    --strip \
    -o "$out_dir/ZanGIT.exe"

  (cd "$DIST" && rm -f "ZanGIT-v${VERSION}-win-x64.zip" && zip -qry "ZanGIT-v${VERSION}-win-x64.zip" "ZanGIT-win-x64")
  echo "[publish] Ready: $DIST/ZanGIT-v${VERSION}-win-x64.zip"
}

if [[ "$TARGETS" == "mac" || "$TARGETS" == "macos" || "$TARGETS" == "all" ]]; then
  build_macos_arm64
fi

if [[ "$TARGETS" == "win" || "$TARGETS" == "windows" || "$TARGETS" == "all" ]]; then
  build_win_x64
fi
