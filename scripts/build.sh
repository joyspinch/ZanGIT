#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ZANC="${ZANC:-/Users/qq/Desktop/zan-lang/build/zanc}"
PKG_DIR="${ZAN_PKG_DIR:-/Users/qq/Desktop/zan-packages-split}"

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

mkdir -p "$ROOT/build"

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

TARGET="${1:-all}"

if [[ "$TARGET" == "cli" || "$TARGET" == "all" ]]; then
  echo "[build] Compiling zangit-cli..."
  "$ZANC" \
    "${CORE_SRCS[@]}" \
    "$ROOT/src/cli/ZanGitCli.zan" \
    --entry "$ROOT/src/cli/ZanGitCli.zan" \
    --auto-stdlib \
    --pkg-dir "$PKG_DIR" \
    -O2 \
    -o "$ROOT/build/zangit-cli"
  echo "[build] Built $ROOT/build/zangit-cli"
fi

if [[ "$TARGET" == "gui" || "$TARGET" == "all" ]]; then
  if [[ -f "$ROOT/src/app/ZanGitApp.zan" ]]; then
    echo "[build] Compiling ZanGIT GUI..."
    "$ZANC" \
      "${CORE_SRCS[@]}" \
      "$ROOT/src/app/GitFileTreeBuilder.zan" \
      "$ROOT/src/app/ZanGitRows.zan" \
      "$ROOT/src/app/ZanGitApp.zan" \
      "$ROOT/src/app/ZanGitApp.RepoOps.zan" \
      "$ROOT/src/app/ZanGitApp.Batch.zan" \
      "$ROOT/src/app/ZanGitApp.Menus.zan" \
      "$ROOT/src/app/ZanGitApp.Modals.zan" \
      "$ROOT/src/app/ZanGitApp.ConfigModal.zan" \
      "$ROOT/src/app/ZanGitApp.AuthModal.zan" \
      --entry "$ROOT/src/app/ZanGitApp.zan" \
      --embed "$ROOT/src/app/ZanGitApp.html=ZanGitApp.html" \
      --auto-stdlib \
      --pkg-dir "$PKG_DIR" \
      -O2 \
      -o "$ROOT/build/ZanGIT"
    echo "[build] Built $ROOT/build/ZanGIT"
  fi
fi
