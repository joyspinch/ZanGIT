#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ZAN_LANG_DIR="${ZAN_LANG_DIR:-$ROOT/../zan-lang}"
ZANC="${ZANC:-$ZAN_LANG_DIR/build/zanc}"
PKG_DIR="${ZAN_PKG_DIR:-$ROOT/../zan-packages-split}"
if [[ ! -d "$PKG_DIR" && -d "$ZAN_LANG_DIR/packages" ]]; then
  PKG_DIR="$ZAN_LANG_DIR/packages"
fi

MODE="${1:-all}"

echo "[test] 1/2 Legal, privacy & secret-leak compliance..."
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/verify_compliance.py"

echo "[test] 2/2 Engineering governance gates..."
PYTHONDONTWRITEBYTECODE=1 python3 "$ROOT/scripts/check_governance.py"

if [[ "$MODE" == "quick" ]]; then
  echo "[test] Quick governance checks PASSED."
  exit 0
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
TMP_BIN_DIR="$(mktemp -d "${TMPDIR:-/tmp}/zangit_tests.XXXXXX")"
cleanup() {
  if [[ -n "$CLEAN_PKG_SNAP" && -d "$CLEAN_PKG_SNAP" ]]; then
    rm -rf "$CLEAN_PKG_SNAP"
  fi
  if [[ -n "$TMP_BIN_DIR" && -d "$TMP_BIN_DIR" ]]; then
    rm -rf "$TMP_BIN_DIR"
  fi
}
trap cleanup EXIT

PKG_ARGS=()
if [[ -d "$PKG_DIR" ]]; then
  while IFS= read -r pkg_git; do
    pkg_sub="$(dirname "$pkg_git")"
    st="$(git -C "$pkg_sub" status --porcelain 2>/dev/null | grep -v '^??' || true)"
    if [[ -n "$st" ]]; then
      if [[ -z "$CLEAN_PKG_SNAP" ]]; then
        CLEAN_PKG_SNAP="$(mktemp -d "${TMPDIR:-/tmp}/zangit_test_pkgs.XXXXXX")"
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

CORE_NO_COMM=()
CORE_ALL=()
for f in "$ROOT"/src/core/*.zan; do
  CORE_ALL+=("$f")
  if [[ "$(basename "$f")" != "GitCommercialService.zan" ]]; then
    CORE_NO_COMM+=("$f")
  fi
done
DIAG_SRC="$ROOT/src/diagnostics/GitDiagnosticsService.zan"

run_zan_suite() {
  local name="$1"
  local entry="$2"
  local with_comm="$3"
  local out_bin="$TMP_BIN_DIR/$name"
  echo "[test] Compiling & running $name..."
  if [[ "$with_comm" == "yes" ]]; then
    "$ZANC" "${CORE_ALL[@]}" "$DIAG_SRC" "$entry" \
      --entry "$entry" --auto-stdlib ${PKG_ARGS[@]+"${PKG_ARGS[@]}"} -o "$out_bin"
  else
    "$ZANC" "${CORE_NO_COMM[@]}" "$DIAG_SRC" "$entry" \
      --entry "$entry" --auto-stdlib ${PKG_ARGS[@]+"${PKG_ARGS[@]}"} -o "$out_bin"
  fi
  "$out_bin"
}

run_zan_suite "test_governance_core" "$ROOT/tests/test_governance_core.zan" "no"
run_zan_suite "test_crash_diagnostics" "$ROOT/tests/test_crash_diagnostics.zan" "no"
run_zan_suite "test_security_commercial" "$ROOT/tests/test_security_commercial.zan" "yes"
run_zan_suite "test_perf_and_advanced" "$ROOT/tests/test_perf_and_advanced.zan" "no"

echo "[test] ALL ZANGIT COMPLIANCE, GOVERNANCE, CORE & PERF TEST SUITES PASSED!"
