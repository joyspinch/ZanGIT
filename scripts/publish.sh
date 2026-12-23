#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ZAN_LANG_DIR="${ZAN_LANG_DIR:-$ROOT/../zan-lang}"
ZANC="${ZANC:-$ZAN_LANG_DIR/build/zanc}"
PKG_DIR="${ZAN_PKG_DIR:-$ROOT/../zan-packages-split}"
PIPELINE="$ZAN_LANG_DIR/scripts/zan_release_pipeline.py"
VERSION="${VERSION:-0.1.0}"
DIST="$ROOT/dist"

if [[ -z "${DYLD_LIBRARY_PATH:-}" ]]; then
  for cand in \
    "${LLVM_LIB_DIR:-}" \
    "/Users/qq/.homebrew/opt/llvm/lib" \
    "$HOME/.homebrew/opt/llvm/lib" \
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
  "$ROOT/src/core/GitAiCommitService.zan"
  "$ROOT/src/core/GitCommercialService.zan"
  "$ROOT/src/core/GitAdvanced.zan"
  "$ROOT/src/core/GitResourceGuard.zan"
  "$ROOT/src/core/GitWorkspaceStore.zan"
  "$ROOT/src/diagnostics/GitDiagnosticsService.zan"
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
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/verify_compliance.py"
if [[ "$TARGETS" == "check" || "$TARGETS" == "--check-compliance" ]]; then
  exit 0
fi
mkdir -p "$DIST"

build_macos_arm64() {
  local out_dir="$DIST/ZanGIT-macos-arm64"
  local app_dir="$out_dir/ZanGIT.app"
  local cli_dir="$app_dir/Contents/Resources/bin"
  rm -rf "$out_dir"
  mkdir -p "$app_dir/Contents/MacOS" "$cli_dir"

  echo "[publish] macOS arm64 — zangit-cli (bundled inside ZanGIT.app/Contents/Resources/bin)..."
  "$ZANC" \
    "${CORE_SRCS[@]}" \
    "$ROOT/src/cli/ZanGitCli.zan" \
    --entry "$ROOT/src/cli/ZanGitCli.zan" \
    --target macos-arm64 \
    --auto-stdlib \
    --pkg-dir "$PKG_DIR" \
    -Oz \
    --runtime-from-source \
    --strip \
    -o "$cli_dir/zangit-cli"

  echo "[publish] macOS arm64 — ZanGIT.app..."
  "$ZANC" \
    "${GUI_SRCS[@]}" \
    --entry "$ROOT/src/app/ZanGitApp.zan" \
    --embed "$ROOT/src/app/ZanGitApp.html=ZanGitApp.html" \
    --target macos-arm64 \
    --auto-stdlib \
    --pkg-dir "$PKG_DIR" \
    -Os \
    --runtime-from-source \
    --strip \
    -o "$app_dir/Contents/MacOS/ZanGIT"

  cp "$ROOT/assets/zangit.icns" "$app_dir/Contents/Resources/zangit.icns"
  for doc in LICENSE EULA.md PRIVACY.md THIRD_PARTY_NOTICES.md; do
    cp "$ROOT/$doc" "$app_dir/Contents/Resources/$doc"
    cp "$ROOT/$doc" "$out_dir/$doc"
  done
  printf 'APPL????' > "$app_dir/Contents/PkgInfo"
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

  PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/verify_compliance.py" --stage-dir "$out_dir" --require-staged-legal --quiet
  python3 "$PIPELINE" verify-mac "$cli_dir/zangit-cli" --arch macos-arm64
  python3 "$PIPELINE" sign-mac "$cli_dir/zangit-cli" --identity "${ZAN_CODESIGN_IDENTITY:--}"
  python3 "$PIPELINE" verify-mac "$app_dir" --arch macos-arm64 --manifest-out "$out_dir/release-manifest.json"
  local sign_args=(--identity "${ZAN_CODESIGN_IDENTITY:--}")
  if [[ -n "${ZAN_ENTITLEMENTS:-}" ]]; then sign_args+=(--entitlements "$ZAN_ENTITLEMENTS"); fi
  if [[ "${ZAN_NOTARIZE:-0}" == "1" ]]; then sign_args+=(--notarize); fi
  if [[ -n "${ZAN_NOTARY_PROFILE:-}" ]]; then sign_args+=(--notary-profile "$ZAN_NOTARY_PROFILE"); fi
  python3 "$PIPELINE" sign-mac "$app_dir" "${sign_args[@]}"
  python3 "$PIPELINE" archive-zip "$out_dir" "$DIST/ZanGIT-v${VERSION}-macos-arm64.zip"
  echo "[publish] Ready: $DIST/ZanGIT-v${VERSION}-macos-arm64.zip"
}

build_win_x64() {
  local out_dir="$DIST/ZanGIT-win-x64"
  rm -rf "$out_dir"
  mkdir -p "$out_dir" "$ROOT/build"

  local shim_obj
  shim_obj="$(python3 "$PIPELINE" build-win-shim "$ROOT/build")"
  local extra_link=(--link-obj "$shim_obj")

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
    -Oz \
    --runtime-from-source \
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
    -Os \
    --runtime-from-source \
    --strip \
    -o "$out_dir/ZanGIT.exe"

  for doc in LICENSE EULA.md PRIVACY.md THIRD_PARTY_NOTICES.md; do
    cp "$ROOT/$doc" "$out_dir/$doc"
  done
  PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/verify_compliance.py" --stage-dir "$out_dir" --require-staged-legal --quiet
  python3 "$PIPELINE" verify-win "$out_dir" --arch win-x64 --allow-binary ZanGIT.exe --allow-binary zangit-cli.exe --manifest-out "$out_dir/release-manifest.json"
  if [[ -n "${ZAN_WIN_CERT_PFX:-}" || -n "${ZAN_WIN_CERT_THUMBPRINT:-}" ]]; then
    python3 "$PIPELINE" sign-win "$out_dir"
  fi
  python3 "$PIPELINE" archive-zip "$out_dir" "$DIST/ZanGIT-v${VERSION}-win-x64.zip"
  echo "[publish] Ready: $DIST/ZanGIT-v${VERSION}-win-x64.zip"
}

if [[ "$TARGETS" == "mac" || "$TARGETS" == "macos" || "$TARGETS" == "all" ]]; then
  build_macos_arm64
fi

if [[ "$TARGETS" == "win" || "$TARGETS" == "windows" || "$TARGETS" == "all" ]]; then
  build_win_x64
fi
