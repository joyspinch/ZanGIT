#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ZAN_LANG_DIR="${ZAN_LANG_DIR:-$ROOT/../zan-lang}"
ZANC="${ZANC:-$ZAN_LANG_DIR/build/zanc}"
PKG_DIR="${ZAN_PKG_DIR:-$ROOT/../zan-packages-split}"
if [[ ! -d "$PKG_DIR" && -d "$ZAN_LANG_DIR/packages" ]]; then
  PKG_DIR="$ZAN_LANG_DIR/packages"
fi

# Auto-detect LLVM shared library directory on macOS if not already set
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
        CLEAN_PKG_SNAP="$(mktemp -d "${TMPDIR:-/tmp}/zangit_clean_pkgs.XXXXXX")"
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

mkdir -p "$ROOT/build"
rm -f "$ROOT/build/zangit-cli"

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

TARGET="${1:-gui}"

GUI_APP_SRCS=(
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

if [[ "$TARGET" == "gui" || "$TARGET" == "release" || "$TARGET" == "all" ]]; then
  echo "[build] Compiling ZanGIT GUI (release -Oz whole-program stripped)..."
  "$ZANC" \
    "${CORE_SRCS[@]}" \
    "${GUI_APP_SRCS[@]}" \
    --entry "$ROOT/src/app/ZanGitApp.zan" \
    --embed "$ROOT/src/app/ZanGitApp.html=ZanGitApp.html" \
    --auto-stdlib \
    ${PKG_ARGS[@]+"${PKG_ARGS[@]}"} \
    -Oz \
    --codegen-units 1 \
    --runtime-from-source \
    --strip \
    -o "$ROOT/build/ZanGIT"
  echo "[build] Built $ROOT/build/ZanGIT"
elif [[ "$TARGET" == "dev" || "$TARGET" == "debug" ]]; then
  echo "[build] Compiling ZanGIT GUI (dev -O2 + ZANGIT_UI_TEST)..."
  "$ZANC" \
    "${CORE_SRCS[@]}" \
    "${GUI_APP_SRCS[@]}" \
    --entry "$ROOT/src/app/ZanGitApp.zan" \
    --embed "$ROOT/src/app/ZanGitApp.html=ZanGitApp.html" \
    -D ZANGIT_UI_TEST \
    --auto-stdlib \
    ${PKG_ARGS[@]+"${PKG_ARGS[@]}"} \
    -O2 \
    -o "$ROOT/build/ZanGIT"
  echo "[build] Built $ROOT/build/ZanGIT"
else
  echo "Usage: bash scripts/build.sh [gui|release|dev|all]" >&2
  exit 1
fi
