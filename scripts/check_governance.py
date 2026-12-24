#!/usr/bin/env python3
"""ZanGIT Engineering Governance Gate Suite (single source of truth for CI & local tests)."""

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
MAX_ZAN_LINES = 700


def check_version_sync(errors: list[str]) -> None:
    file_ver = (ROOT / "VERSION").read_text(encoding="utf-8").strip()
    src = (ROOT / "src/core/GitUpdateService.zan").read_text(encoding="utf-8")
    m = re.search(r'AppVersion\s*=\s*"([^"]+)"', src)
    if not m:
        errors.append("GitUpdateService.AppVersion not found")
        return
    code_ver = m.group(1).strip()
    if file_ver != code_ver:
        errors.append(f"VERSION ({file_ver}) != GitUpdateService.AppVersion ({code_ver})")


def check_file_size_ceiling(errors: list[str]) -> list[tuple[int, str]]:
    sizes: list[tuple[int, str]] = []
    for folder in ("src/core", "src/app"):
        for p in sorted((ROOT / folder).glob("*.zan")):
            cnt = len(p.read_text(encoding="utf-8").splitlines())
            rel = str(p.relative_to(ROOT))
            sizes.append((cnt, rel))
            if cnt > MAX_ZAN_LINES:
                errors.append(f"File exceeds {MAX_ZAN_LINES}-line ceiling: {rel} ({cnt} lines)")
    sizes.sort(reverse=True)
    return sizes


def check_portability_and_runtime_safety(errors: list[str]) -> None:
    # 1. No hardcoded personal macOS home paths in scripts/ or tests/ shell/python files
    personal_prefix = "/" + "Users" + "/"
    for folder in ("scripts", "tests"):
        for p in sorted((ROOT / folder).rglob("*")):
            if p.is_file() and p.suffix in (".sh", ".py"):
                txt = p.read_text(encoding="utf-8", errors="ignore")
                if personal_prefix in txt:
                    errors.append(f"Hardcoded personal home path in {p.relative_to(ROOT)}")

    # 2. No unsafe Process.Capture( in src/
    for p in sorted((ROOT / "src").rglob("*.zan")):
        txt = p.read_text(encoding="utf-8", errors="ignore")
        if re.search(r"\bProcess\.Capture\s*\(", txt):
            errors.append(f"Unsafe Process.Capture( in {p.relative_to(ROOT)}")

    # 3. ZanGitApp.busy = true must only be set inside ZanGitApp.Models.zan (via RunBusyOp<T>)
    # 4. Every RunBackground< call in src/app/*.zan must supply an (Exception ...) onError handler
    for p in sorted((ROOT / "src/app").glob("*.zan")):
        txt = p.read_text(encoding="utf-8", errors="ignore")
        rel = str(p.relative_to(ROOT))
        if p.name != "ZanGitApp.Models.zan" and "ZanGitApp.busy = true" in txt:
            errors.append(f"Direct ZanGitApp.busy = true outside RunBusyOp in {rel}")
        for m in re.finditer(r"RunBackground<[^>]+>\s*\(", txt):
            start = m.end() - 1
            depth = 0
            pos = start
            while pos < len(txt):
                ch = txt[pos]
                if ch == "(":
                    depth += 1
                elif ch == ")":
                    depth -= 1
                    if depth == 0:
                        break
                pos += 1
            call_body = txt[start : pos + 1]
            if "(Exception" not in call_body:
                ln = txt[: m.start()].count("\n") + 1
                errors.append(f"Unhandled RunBackground without onError in {rel}:{ln}")

    # 5. All src/core/*.zan text & binary writes must use atomic primitives
    for p in sorted((ROOT / "src/core").glob("*.zan")):
        txt = p.read_text(encoding="utf-8", errors="ignore")
        rel = str(p.relative_to(ROOT))
        if p.name != "GitPlatform.zan" and "File.WriteAllText(" in txt:
            errors.append(f"Non-atomic File.WriteAllText( in {rel}")
        if p.name not in ("GitPlatform.zan", "GitObjectStore.zan", "GitIndex.zan") and "File.WriteAllBytes(" in txt:
            errors.append(f"Non-atomic File.WriteAllBytes( in {rel}")
        if p.name != "GitRepository.Ops.zan" and "File.AppendAllText(" in txt:
            errors.append(f"Non-atomic File.AppendAllText( in {rel}")


def check_build_publish_manifests(errors: list[str]) -> None:
    build_sh = (ROOT / "scripts/build.sh").read_text(encoding="utf-8")
    publish_sh = (ROOT / "scripts/publish.sh").read_text(encoding="utf-8")
    for p in sorted((ROOT / "src/app").glob("*.zan")):
        rel = f"src/app/{p.name}"
        if rel not in build_sh:
            errors.append(f"Missing {rel} in scripts/build.sh")
        if rel not in publish_sh:
            errors.append(f"Missing {rel} in scripts/publish.sh")
    for p in sorted((ROOT / "src/core").glob("*.zan")):
        if p.name == "GitCommercialService.zan":
            continue
        rel = f"src/core/{p.name}"
        if rel not in build_sh:
            errors.append(f"Missing {rel} in scripts/build.sh")
        if rel not in publish_sh:
            errors.append(f"Missing {rel} in scripts/publish.sh")


def check_workflows_yaml(errors: list[str]) -> None:
    try:
        import yaml  # type: ignore
    except ImportError:
        return
    for wf in sorted((ROOT / ".github/workflows").glob("*.yml")):
        try:
            yaml.safe_load(wf.read_text(encoding="utf-8"))
        except Exception as exc:
            errors.append(f"Invalid YAML in {wf.relative_to(ROOT)}: {exc}")


def main() -> int:
    errors: list[str] = []
    check_version_sync(errors)
    sizes = check_file_size_ceiling(errors)
    check_portability_and_runtime_safety(errors)
    check_build_publish_manifests(errors)
    check_workflows_yaml(errors)

    if errors:
        for err in errors:
            print(f"[GOVERNANCE_FAIL] {err}", file=sys.stderr)
        return 1

    top3 = ", ".join(f"{p} ({n})" for n, p in sizes[:3])
    print(f"[GOVERNANCE_OK] All gates passed (max {MAX_ZAN_LINES} lines; largest: {top3}).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
