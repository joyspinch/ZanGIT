#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ZAN_LANG_DIR="${ZAN_LANG_DIR:-$ROOT/../zan-lang}"
ZANC="${ZANC:-$ZAN_LANG_DIR/build/zanc}"
PKG_DIR="${ZAN_PKG_DIR:-$ROOT/../zan-packages-split}"
if [[ ! -d "$PKG_DIR" && -d "$ZAN_LANG_DIR/packages" ]]; then
  PKG_DIR="$ZAN_LANG_DIR/packages"
fi
PIPELINE="$ZAN_LANG_DIR/scripts/zan_release_pipeline.py"
if [[ -z "${VERSION:-}" && -f "$ROOT/VERSION" ]]; then
  VERSION="$(tr -d '[:space:]' < "$ROOT/VERSION")"
fi
VERSION="${VERSION:-0.1.0}"
DIST="$ROOT/dist"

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

if ! command -v lld-link >/dev/null 2>&1; then
  for lld_cand in \
    "${LLD_BIN_DIR:-}" \
    "$HOME/.homebrew/opt/lld/bin" \
    "$HOME/.homebrew/opt/lld@23/bin" \
    "$(cd "$ROOT/../.." && pwd)/.homebrew/opt/lld/bin" \
    "$(cd "$ROOT/../.." && pwd)/.homebrew/opt/lld@23/bin" \
    "/opt/homebrew/opt/lld/bin" \
    "/opt/homebrew/opt/lld@20/bin" \
    "/usr/local/opt/lld/bin"; do
    if [[ -n "$lld_cand" && -x "$lld_cand/lld-link" ]]; then
      export PATH="$lld_cand:$PATH"
      break
    fi
  done
fi

CLEAN_PKG_SNAP=""
cleanup_pkg_snap() {
  if [[ -n "$CLEAN_PKG_SNAP" && -d "$CLEAN_PKG_SNAP" ]]; then
    rm -rf "$CLEAN_PKG_SNAP"
  fi
}
trap cleanup_pkg_snap EXIT

PKG_ARGS=()
if [[ -d "$PKG_DIR" ]]; then
  while IFS= read -r pkg_git; do
    pkg_sub="$(dirname "$pkg_git")"
    st="$(git -C "$pkg_sub" status --porcelain 2>/dev/null | grep -v '^??' || true)"
    if [[ -n "$st" ]]; then
      if [[ -z "$CLEAN_PKG_SNAP" ]]; then
        CLEAN_PKG_SNAP="$(mktemp -d "${TMPDIR:-/tmp}/zangit_publish_pkgs.XXXXXX")"
      fi
      pkg_name="$(basename "$pkg_sub")"
      mkdir -p "$CLEAN_PKG_SNAP/$pkg_name"
      git -C "$pkg_sub" archive HEAD | tar -x -C "$CLEAN_PKG_SNAP/$pkg_name"
    fi
  done < <(find "$PKG_DIR" -mindepth 2 -maxdepth 2 -name ".git" 2>/dev/null)
  if [[ -n "$CLEAN_PKG_SNAP" ]]; then
    PKG_ARGS+=(--pkg-dir "$CLEAN_PKG_SNAP")
  fi
  PKG_ARGS+=(--pkg-dir "$PKG_DIR")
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
  "$ROOT/src/core/GitRepository.DiffConfig.zan"
  "$ROOT/src/core/GitRepository.Ops.zan"
  "$ROOT/src/core/GitRepository.Workflow.zan"
  "$ROOT/src/core/GitRepository.Remote.zan"
  "$ROOT/src/core/GitRepository.Hunk.zan"
  "$ROOT/src/core/GitRepository.AdvancedOps.zan"
  "$ROOT/src/core/GitAuthManager.zan"
  "$ROOT/src/core/GitAuthManager.Diagnostics.zan"
  "$ROOT/src/core/GitAiCommitService.zan"
  "$ROOT/src/core/GitAdvanced.zan"
  "$ROOT/src/core/GitResourceGuard.zan"
  "$ROOT/src/core/GitWorkspaceStore.zan"
  "$ROOT/src/core/GitUpdateService.zan"
  "$ROOT/src/diagnostics/GitDiagnosticsService.zan"
)

GUI_SRCS=(
  "${CORE_SRCS[@]}"
  "$ROOT/src/app/GitFileTreeBuilder.zan"
  "$ROOT/src/app/ZanGitRows.zan"
  "$ROOT/src/app/ZanGitApp.Models.zan"
  "$ROOT/src/app/ZanGitApp.zan"
  "$ROOT/src/app/ZanGitApp.Session.zan"
  "$ROOT/src/app/ZanGitApp.RepoOps.zan"
  "$ROOT/src/app/ZanGitApp.HunkOps.zan"
  "$ROOT/src/app/ZanGitApp.RepoGrid.zan"
  "$ROOT/src/app/ZanGitApp.Batch.zan"
  "$ROOT/src/app/ZanGitApp.AutoFetch.zan"
  "$ROOT/src/app/ZanGitApp.QuickUx.zan"
  "$ROOT/src/app/ZanGitApp.Update.zan"
  "$ROOT/src/app/ZanGitApp.Menus.zan"
  "$ROOT/src/app/ZanGitApp.RepoActions.zan"
  "$ROOT/src/app/ZanGitApp.Modals.zan"
  "$ROOT/src/app/ZanGitApp.Inspectors.zan"
  "$ROOT/src/app/ZanGitApp.AdvancedModals.zan"
  "$ROOT/src/app/ZanGitApp.ConfigModal.zan"
  "$ROOT/src/app/ZanGitApp.ConfigPanes.zan"
  "$ROOT/src/app/ZanGitApp.AuthModal.zan"
  "$ROOT/src/app/ZanGitApp.AuthRecovery.zan"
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
  rm -rf "$out_dir"
  mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"

  echo "[publish] macOS arm64 — ZanGIT.app (-Oz whole-program stripped)..."
  "$ZANC" \
    "${GUI_SRCS[@]}" \
    --entry "$ROOT/src/app/ZanGitApp.zan" \
    --embed "$ROOT/src/app/ZanGitApp.html=ZanGitApp.html" \
    --target macos-arm64 \
    --auto-stdlib \
    ${PKG_ARGS[@]+"${PKG_ARGS[@]}"} \
    -Oz \
    --codegen-units 1 \
    --runtime-from-source \
    --strip \
    -o "$app_dir/Contents/MacOS/ZanGIT"

  cp "$ROOT/packaging/icons/zangit.icns" "$app_dir/Contents/Resources/zangit.icns"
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

  echo "[publish] Windows x64 — ZanGIT.exe (-Oz whole-program stripped)..."
  "$ZANC" \
    "${GUI_SRCS[@]}" \
    --entry "$ROOT/src/app/ZanGitApp.zan" \
    --embed "$ROOT/src/app/ZanGitApp.html=ZanGitApp.html" \
    --target win-x64 \
    --subsystem windows \
    --icon "$ROOT/packaging/icons/zangit.ico" \
    "${extra_link[@]}" \
    --auto-stdlib \
    ${PKG_ARGS[@]+"${PKG_ARGS[@]}"} \
    -Oz \
    --codegen-units 1 \
    --runtime-from-source \
    --strip \
    -o "$out_dir/ZanGIT.exe"

  for doc in LICENSE EULA.md PRIVACY.md THIRD_PARTY_NOTICES.md; do
    cp "$ROOT/$doc" "$out_dir/$doc"
  done
  PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/verify_compliance.py" --stage-dir "$out_dir" --require-staged-legal --quiet
  python3 "$PIPELINE" verify-win "$out_dir" --arch win-x64 --allow-binary ZanGIT.exe --manifest-out "$out_dir/release-manifest.json"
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

(
  cd "$DIST"
  shopt -s nullglob
  zips=( "ZanGIT-v${VERSION}-"*.zip )
  if (( ${#zips[@]} > 0 )); then
    if command -v sha256sum >/dev/null 2>&1; then
      sha256sum "${zips[@]}" > SHA256SUMS.txt
    else
      shasum -a 256 "${zips[@]}" > SHA256SUMS.txt
    fi
    echo "[publish] Checksums written to $DIST/SHA256SUMS.txt"
  fi
)
