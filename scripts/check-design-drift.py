#!/usr/bin/env python3
"""Carbide design-token drift guard.

Inspects *added* lines in FitLog app-target SwiftUI files so pre-existing
legacy code is never flagged. Default comparison is the working tree (and
untracked files) against the merge-base of ``HEAD`` and ``origin/main``.
If the clone is shallow and the merge-base is missing, the scan deepens
history with a non-interactive, time-bounded fetch, then falls back to a
direct diff against the base ref.
Pass ``--files`` to scan whole files, which is the mode used by ``--self-test``.

Widget and Live Activity targets are out of scope: ``FitlogPalette`` and
``CarbideDesignTokens`` compile only in the FitLog app target.

Usage:
  scripts/check-design-drift.sh
  scripts/check-design-drift.sh --base origin/main
  scripts/check-design-drift.sh --files FitLog/HomeView.swift
  scripts/check-design-drift.sh --strict
  scripts/check-design-drift.sh --self-test

Exit codes:
  0  no violations (or --self-test passed)
  1  violations found (or --self-test failed)
  2  usage or environment error

Default checks on added SwiftUI lines:
  - Color(hex: / Color(red: / UIColor(red: outside token/theme files
  - Color.gray / .foregroundStyle(.gray) / .foregroundColor(.gray)
  - .foregroundColor( (deprecated; use .foregroundStyle()
  - .cornerRadius( (use CarbideRadius + continuous RoundedRectangle)

--strict also flags numeric RoundedRectangle(cornerRadius:) and
.font(.system(size:)) on added SwiftUI lines.

Token/theme files allowed to construct raw colors:
  CarbideDesignTokens.swift, CarbideChrome.swift, FitlogPalette.swift,
  Theme*.swift, AppTheme*.swift, *Colors*.swift, *Palette*.swift
"""

from __future__ import annotations

import argparse
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Iterable, Iterator, List, Optional, Sequence, Tuple

ROOT = Path(__file__).resolve().parent.parent

# Tokens live in the FitLog app target. Widget and Live Activity extensions
# cannot import FitlogPalette / CarbideDesignTokens without a later share step.
SWIFTUI_ROOTS = (
    "FitLog/",
)

TOKEN_FILE_NAMES = {
    "CarbideDesignTokens.swift",
    "CarbideChrome.swift",
    "FitlogPalette.swift",
}

TOKEN_FILE_GLOBS = (
    re.compile(r"^Theme.*\.swift$"),
    re.compile(r"^AppTheme.*\.swift$"),
    re.compile(r".*Colors.*\.swift$"),
    re.compile(r".*Palette.*\.swift$"),
)

HARDCODED_COLOR = re.compile(
    r"\b(?:Color|UIColor)\s*\(\s*(?:hex|red)\s*:",
)
RAW_GRAY = re.compile(
    r"(?:Color\.gray\b|\.foregroundStyle\(\s*\.gray\b|\.foregroundColor\(\s*\.gray\b)",
)
FOREGROUND_COLOR = re.compile(r"\.foregroundColor\s*\(")
CORNER_RADIUS = re.compile(r"\.cornerRadius\s*\(")
STRICT_ROUNDED_RECT = re.compile(
    r"RoundedRectangle\s*\(\s*cornerRadius\s*:\s*[0-9]",
)
STRICT_SYSTEM_SIZE = re.compile(r"\.font\(\s*\.system\(\s*size\s*:")

Violation = Tuple[str, int, str, str]


def is_token_file(path: str) -> bool:
    name = Path(path).name
    if name in TOKEN_FILE_NAMES:
        return True
    return any(pattern.match(name) for pattern in TOKEN_FILE_GLOBS)


def is_swiftui_candidate(path: str) -> bool:
    normalized = path.replace("\\", "/")
    if not normalized.endswith(".swift"):
        return False
    if normalized.startswith("FitLogTests/") or normalized.startswith("FitLogUITests/"):
        return False
    return any(normalized.startswith(root) or f"/{root}" in f"/{normalized}" for root in SWIFTUI_ROOTS)


def should_scan_added_swift_file(path: str, cwd: Path) -> bool:
    """Same root and SwiftUI filters for tracked diffs and untracked files."""
    if not is_swiftui_candidate(path):
        return False
    abs_path = cwd / path
    if abs_path.exists() and not file_imports_swiftui(abs_path) and not is_token_file(path):
        # Still scan token files even if a helper omitted import SwiftUI.
        if "View" not in Path(path).name and "/Views/" not in path.replace("\\", "/"):
            return False
    return True


def file_imports_swiftui(path: Path) -> bool:
    try:
        text = path.read_text(encoding="utf-8")
    except OSError:
        return False
    return "import SwiftUI" in text


def strip_line_comment(line: str) -> str:
    in_string = False
    escaped = False
    chars: List[str] = []
    i = 0
    while i < len(line):
        ch = line[i]
        if in_string:
            chars.append(ch)
            if escaped:
                escaped = False
            elif ch == "\\":
                escaped = True
            elif ch == '"':
                in_string = False
            i += 1
            continue
        if ch == '"':
            in_string = True
            chars.append(ch)
            i += 1
            continue
        if ch == "/" and i + 1 < len(line) and line[i + 1] == "/":
            break
        chars.append(ch)
        i += 1
    return "".join(chars)


def check_line(path: str, line_no: int, raw_line: str, strict: bool) -> List[Violation]:
    code = strip_line_comment(raw_line).strip()
    if not code:
        return []

    findings: List[Violation] = []
    token_file = is_token_file(path)

    if not token_file and HARDCODED_COLOR.search(code):
        findings.append(
            (
                path,
                line_no,
                "hardcoded-color",
                "Use FitlogPalette tokens instead of Color(hex:/Color(red:/UIColor(red:",
            )
        )
    if RAW_GRAY.search(code):
        findings.append(
            (
                path,
                line_no,
                "raw-gray",
                "Use FitlogPalette.primaryText or secondaryText instead of Color.gray on dark-glass UI",
            )
        )
    if FOREGROUND_COLOR.search(code):
        findings.append(
            (
                path,
                line_no,
                "foreground-color",
                "Use .foregroundStyle(...) instead of deprecated .foregroundColor(...)",
            )
        )
    if CORNER_RADIUS.search(code):
        findings.append(
            (
                path,
                line_no,
                "corner-radius",
                "Use CarbideRadius with RoundedRectangle(cornerRadius:style:.continuous)",
            )
        )
    if strict and STRICT_ROUNDED_RECT.search(code):
        findings.append(
            (
                path,
                line_no,
                "numeric-rounded-rect",
                "Use CarbideRadius instead of a numeric RoundedRectangle cornerRadius",
            )
        )
    if strict and STRICT_SYSTEM_SIZE.search(code):
        findings.append(
            (
                path,
                line_no,
                "hardcoded-font-size",
                "Use CarbideTypography Dynamic Type styles instead of .font(.system(size:))",
            )
        )
    return findings


FETCH_TIMEOUT_SECONDS = 20


def noninteractive_git_env() -> dict[str, str]:
    env = os.environ.copy()
    env["GIT_TERMINAL_PROMPT"] = "0"
    env["GIT_ASKPASS"] = "true"
    env["SSH_ASKPASS"] = "true"
    env["GCM_INTERACTIVE"] = "never"
    ssh_command = env.get("GIT_SSH_COMMAND", "ssh")
    if "BatchMode" not in ssh_command:
        env["GIT_SSH_COMMAND"] = f"{ssh_command} -o BatchMode=yes"
    return env


def git(
    args: Sequence[str],
    cwd: Path,
    timeout: Optional[float] = None,
    env: Optional[dict[str, str]] = None,
) -> subprocess.CompletedProcess[str]:
    try:
        return subprocess.run(
            ["git", *args],
            cwd=cwd,
            check=False,
            capture_output=True,
            text=True,
            timeout=timeout,
            env=env,
        )
    except subprocess.TimeoutExpired:
        return subprocess.CompletedProcess(
            args=["git", *args],
            returncode=124,
            stdout="",
            stderr=f"git {' '.join(args)} timed out after {timeout}s",
        )


def resolve_base(explicit: Optional[str], cwd: Path) -> str:
    candidates = [explicit] if explicit else ["origin/main", "main"]
    for candidate in candidates:
        if not candidate:
            continue
        probed = git(["rev-parse", "--verify", candidate], cwd)
        if probed.returncode == 0:
            return candidate
    raise RuntimeError(
        "Could not resolve a base ref. Pass --base <ref> or fetch origin/main."
    )


def parse_added_lines(diff_text: str) -> Iterator[Tuple[str, int, str]]:
    current_file: Optional[str] = None
    new_line = 0
    for raw in diff_text.splitlines():
        if raw.startswith("+++ "):
            target = raw[4:]
            if target == "/dev/null":
                current_file = None
                continue
            if target.startswith("b/"):
                target = target[2:]
            current_file = target
            continue
        if raw.startswith("@@"):
            match = re.search(r"\+(\d+)", raw)
            new_line = int(match.group(1)) if match else 0
            continue
        if current_file is None:
            continue
        if raw.startswith("+") and not raw.startswith("+++"):
            yield current_file, new_line, raw[1:]
            new_line += 1
        elif raw.startswith("-") and not raw.startswith("---"):
            continue
        else:
            if raw.startswith("\\"):
                continue
            new_line += 1


def is_shallow_repository(cwd: Path) -> bool:
    probed = git(["rev-parse", "--is-shallow-repository"], cwd)
    return probed.returncode == 0 and probed.stdout.strip() == "true"


def deepen_shallow_history(base: str, cwd: Path) -> None:
    remote_branch = base.split("/", 1)[1] if base.startswith("origin/") else base
    env = noninteractive_git_env()
    git(
        ["fetch", "--deepen=200", "origin", remote_branch],
        cwd,
        timeout=FETCH_TIMEOUT_SECONDS,
        env=env,
    )
    git(
        ["fetch", "--deepen=200", "origin"],
        cwd,
        timeout=FETCH_TIMEOUT_SECONDS,
        env=env,
    )


def resolve_merge_base(base: str, cwd: Path) -> str:
    merge = git(["merge-base", "HEAD", base], cwd)
    sha = merge.stdout.strip()
    if merge.returncode == 0 and sha:
        return sha

    if is_shallow_repository(cwd):
        deepen_shallow_history(base, cwd)
        merge = git(["merge-base", "HEAD", base], cwd)
        sha = merge.stdout.strip()
        if merge.returncode == 0 and sha:
            return sha
        print(
            "check-design-drift: shallow clone has no merge-base with "
            f"{base}; falling back to a direct diff against {base}.",
            file=sys.stderr,
        )
        return base

    raise RuntimeError(
        merge.stderr.strip() or f"Could not find merge base between HEAD and {base}."
    )


def collect_diff_violations(base: str, cwd: Path, strict: bool) -> List[Violation]:
    diff_base = resolve_merge_base(base, cwd)
    diff = git(["diff", "-U0", "--no-color", "--diff-filter=ACMR", diff_base, "--", "*.swift"], cwd)
    if diff.returncode not in (0, 1):
        raise RuntimeError(diff.stderr.strip() or "git diff failed")

    findings: List[Violation] = []
    seen_files = set()
    for path, line_no, line in parse_added_lines(diff.stdout):
        if not should_scan_added_swift_file(path, cwd):
            continue
        seen_files.add(path)
        findings.extend(check_line(path, line_no, line, strict))

    untracked = git(["ls-files", "--others", "--exclude-standard", "--", "*.swift"], cwd)
    if untracked.returncode != 0:
        raise RuntimeError(untracked.stderr.strip() or "git ls-files failed")
    for path in untracked.stdout.splitlines():
        if not path or path in seen_files:
            continue
        if not should_scan_added_swift_file(path, cwd):
            continue
        findings.extend(scan_file(cwd / path, path, strict, cwd))
    return findings


def scan_file(
    abs_path: Path,
    display_path: str,
    strict: bool,
    cwd: Path,
    enforce_roots: bool = False,
) -> List[Violation]:
    rel = display_path
    try:
        rel = str(abs_path.resolve().relative_to(cwd.resolve()))
    except ValueError:
        rel = display_path.replace("\\", "/")

    in_scope = is_swiftui_candidate(rel) or is_swiftui_candidate(display_path)
    if enforce_roots and not in_scope:
        return []
    if not in_scope:
        # --files mode still scans explicit Swift files used by the self-test,
        # even when they live in a temp directory.
        if not str(abs_path).endswith(".swift"):
            return []
        if abs_path.exists() and not file_imports_swiftui(abs_path):
            return []

    if not abs_path.exists():
        raise FileNotFoundError(display_path)

    findings: List[Violation] = []
    for index, line in enumerate(abs_path.read_text(encoding="utf-8").splitlines(), start=1):
        findings.extend(check_line(rel, index, line, strict))
    return findings


def print_findings(findings: Sequence[Violation]) -> None:
    if not findings:
        print("check-design-drift: no added-line violations")
        return
    print(f"check-design-drift: {len(findings)} violation(s)")
    for path, line_no, code, message in findings:
        print(f"  {path}:{line_no}: [{code}] {message}")


def run_self_test(cwd: Path) -> int:
    failures: List[str] = []

    with tempfile.TemporaryDirectory(prefix="carbide-drift-") as tmp:
        tmp_path = Path(tmp)
        violating = tmp_path / "SyntheticViolationView.swift"
        violating.write_text(
            "\n".join(
                [
                    "import SwiftUI",
                    "struct SyntheticViolationView: View {",
                    "    var body: some View {",
                    '        Text("Hi")',
                    '            .foregroundColor(.gray)',
                    "            .background(Color(hex: \"#FF0000\"))",
                    "            .overlay(Color(red: 1, green: 0, blue: 0))",
                    "            .cornerRadius(7)",
                    "    }",
                    "}",
                    "",
                ]
            ),
            encoding="utf-8",
        )
        clean = tmp_path / "SyntheticCleanView.swift"
        clean.write_text(
            "\n".join(
                [
                    "import SwiftUI",
                    "struct SyntheticCleanView: View {",
                    "    var body: some View {",
                    '        Text("Hi")',
                    "            .foregroundStyle(FitlogPalette.primaryText)",
                    "            .padding(CarbideSpacing.md)",
                    "            .background(",
                    "                RoundedRectangle(cornerRadius: CarbideRadius.card, style: .continuous)",
                    "                    .fill(FitlogPalette.card)",
                    "            )",
                    "            .carbideTapTarget()",
                    "    }",
                    "}",
                    "",
                ]
            ),
            encoding="utf-8",
        )
        token = tmp_path / "CarbideDesignTokens.swift"
        token.write_text(
            "\n".join(
                [
                    "import SwiftUI",
                    "enum TokenSample {",
                    "    static let sample = Color(red: 1, green: 0, blue: 0)",
                    "}",
                    "",
                ]
            ),
            encoding="utf-8",
        )

        violating_findings = scan_file(violating, str(violating), False, tmp_path)
        codes = {item[2] for item in violating_findings}
        expected = {"hardcoded-color", "raw-gray", "foreground-color", "corner-radius"}
        if not expected.issubset(codes):
            failures.append(
                f"synthetic violations missed {sorted(expected - codes)}; got {sorted(codes)}"
            )

        clean_findings = scan_file(clean, str(clean), False, tmp_path)
        if clean_findings:
            failures.append(f"clean synthetic view reported {clean_findings}")

        token_findings = scan_file(token, "CarbideDesignTokens.swift", False, tmp_path)
        if any(item[2] == "hardcoded-color" for item in token_findings):
            failures.append("token file Color(red:) was flagged")

        strict_findings = scan_file(clean, str(clean), True, tmp_path)
        if strict_findings:
            failures.append(f"clean synthetic view failed --strict: {strict_findings}")

        numeric_rect = tmp_path / "StrictRectView.swift"
        numeric_rect.write_text(
            "\n".join(
                [
                    "import SwiftUI",
                    "struct StrictRectView: View {",
                    "    var body: some View {",
                    "        Text(\"Hi\")",
                    "            .background(RoundedRectangle(cornerRadius: 16))",
                    "            .font(.system(size: 13))",
                    "    }",
                    "}",
                    "",
                ]
            ),
            encoding="utf-8",
        )
        default_numeric = scan_file(numeric_rect, str(numeric_rect), False, tmp_path)
        if default_numeric:
            failures.append("numeric RoundedRectangle should be allowed unless --strict")
        strict_numeric = {item[2] for item in scan_file(numeric_rect, str(numeric_rect), True, tmp_path)}
        if "numeric-rounded-rect" not in strict_numeric or "hardcoded-font-size" not in strict_numeric:
            failures.append(f"--strict missed numeric chrome/font violations: {sorted(strict_numeric)}")

        outside_root = tmp_path / "FitLogTests" / "SyntheticTokenTests.swift"
        outside_root.parent.mkdir(parents=True, exist_ok=True)
        outside_root.write_text(
            "\n".join(
                [
                    "import SwiftUI",
                    "struct SyntheticTokenTests {",
                    "    let color = Color.gray",
                    "}",
                    "",
                ]
            ),
            encoding="utf-8",
        )
        rooted = scan_file(
            outside_root,
            "FitLogTests/SyntheticTokenTests.swift",
            False,
            tmp_path,
            enforce_roots=True,
        )
        if rooted:
            failures.append("enforce_roots scanned a FitLogTests file")

    merge_base_failure = _self_test_merge_base()
    if merge_base_failure:
        failures.append(merge_base_failure)

    tokens_path = cwd / "FitLog" / "CarbideDesignTokens.swift"
    if tokens_path.exists():
        token_file_findings = scan_file(
            tokens_path, "FitLog/CarbideDesignTokens.swift", False, cwd
        )
        if token_file_findings:
            failures.append(
                "FitLog/CarbideDesignTokens.swift should pass the drift check: "
                + "; ".join(f"{item[2]}:{item[1]}" for item in token_file_findings)
            )
    else:
        failures.append("FitLog/CarbideDesignTokens.swift is missing")

    try:
        base = resolve_base(None, cwd)
        diff_findings = collect_diff_violations(base, cwd, False)
        if diff_findings:
            failures.append(
                "current diff against merge base of "
                + base
                + " reported violations: "
                + "; ".join(f"{item[0]}:{item[1]}:{item[2]}" for item in diff_findings)
            )
    except RuntimeError as error:
        failures.append(str(error))

    if failures:
        print("check-design-drift --self-test: FAIL")
        for failure in failures:
            print(f"  {failure}")
        return 1

    print("check-design-drift --self-test: PASS")
    return 0


def _self_test_merge_base() -> Optional[str]:
    """Prove a moved main tip does not flag untouched legacy lines."""
    with tempfile.TemporaryDirectory(prefix="carbide-drift-git-") as tmp:
        repo = Path(tmp)
        isolated_env = os.environ.copy()
        isolated_env["GIT_CONFIG_GLOBAL"] = os.devnull
        isolated_env["GIT_CONFIG_SYSTEM"] = os.devnull
        isolated_env["GIT_CONFIG_NOSYSTEM"] = "1"
        isolated_env["GIT_TERMINAL_PROMPT"] = "0"

        def run(args: Sequence[str]) -> subprocess.CompletedProcess[str]:
            return subprocess.run(
                [
                    "git",
                    "-c",
                    "commit.gpgsign=false",
                    "-c",
                    "tag.gpgSign=false",
                    "-c",
                    "core.hooksPath=/dev/null",
                    *args,
                ],
                cwd=repo,
                check=False,
                capture_output=True,
                text=True,
                env=isolated_env,
            )

        if run(["init", "-b", "main"]).returncode != 0:
            return "merge-base self-test could not git init"
        run(["config", "user.email", "drift-self-test@example.com"])
        run(["config", "user.name", "Drift Self Test"])
        run(["config", "commit.gpgsign", "false"])
        run(["config", "core.hooksPath", "/dev/null"])
        view = repo / "FitLog" / "LegacyView.swift"
        view.parent.mkdir(parents=True, exist_ok=True)
        view.write_text(
            "import SwiftUI\nstruct LegacyView: View {\n    var body: some View {\n        Text(\"Hi\").cornerRadius(8)\n    }\n}\n",
            encoding="utf-8",
        )
        run(["add", "FitLog/LegacyView.swift"])
        if run(["commit", "-m", "legacy"]).returncode != 0:
            return "merge-base self-test could not create the legacy commit"
        run(["branch", "-M", "main"])
        if run(["checkout", "-b", "feature"]).returncode != 0:
            return "merge-base self-test could not create the feature branch"
        feature_view = repo / "FitLog" / "FeatureView.swift"
        feature_view.write_text(
            "import SwiftUI\nstruct FeatureView: View {\n    var body: some View {\n        Text(\"Hi\").foregroundStyle(.primary)\n    }\n}\n",
            encoding="utf-8",
        )
        run(["add", "FitLog/FeatureView.swift"])
        if run(["commit", "-m", "feature"]).returncode != 0:
            return "merge-base self-test could not create the feature commit"
        if run(["checkout", "main"]).returncode != 0:
            return "merge-base self-test could not check out main"
        view.write_text(
            "import SwiftUI\nstruct LegacyView: View {\n    var body: some View {\n        Text(\"Hi\")\n    }\n}\n",
            encoding="utf-8",
        )
        run(["add", "FitLog/LegacyView.swift"])
        if run(["commit", "-m", "main moved"]).returncode != 0:
            return "merge-base self-test could not advance main"
        if run(["checkout", "feature"]).returncode != 0:
            return "merge-base self-test could not return to feature"

        tip_diff = git(["diff", "-U0", "--no-color", "main", "--", "*.swift"], repo)
        tip_added = [
            line
            for path, _line_no, line in parse_added_lines(tip_diff.stdout)
            if path.endswith("LegacyView.swift") and ".cornerRadius(" in line
        ]
        if not tip_added:
            return "merge-base self-test expected tip-of-main diff to resurface legacy cornerRadius"

        findings = collect_diff_violations("main", repo, False)
        if findings:
            return (
                "merge-base scan flagged untouched legacy lines: "
                + "; ".join(f"{item[0]}:{item[1]}:{item[2]}" for item in findings)
            )
    return None


def parse_args(argv: Optional[Sequence[str]] = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Flag new Carbide design-token drift on added SwiftUI lines."
    )
    parser.add_argument(
        "--base",
        help="Git ref to diff against (default: origin/main, then main).",
    )
    parser.add_argument(
        "--files",
        nargs="+",
        help="Scan these files in full instead of a git diff.",
    )
    parser.add_argument(
        "--strict",
        action="store_true",
        help="Also flag numeric RoundedRectangle radii and hardcoded system font sizes.",
    )
    parser.add_argument(
        "--self-test",
        action="store_true",
        help="Run synthetic fixtures, token-file scan, and the current PR diff.",
    )
    return parser.parse_args(argv)


def main(argv: Optional[Sequence[str]] = None) -> int:
    args = parse_args(argv)
    cwd = ROOT

    if args.self_test:
        return run_self_test(cwd)

    findings: List[Violation] = []
    try:
        if args.files:
            for file_arg in args.files:
                path = Path(file_arg)
                if not path.is_absolute():
                    path = (Path.cwd() / path).resolve()
                findings.extend(scan_file(path, file_arg, args.strict, cwd))
        else:
            base = resolve_base(args.base, cwd)
            findings = collect_diff_violations(base, cwd, args.strict)
    except (RuntimeError, FileNotFoundError, OSError) as error:
        print(f"check-design-drift: {error}", file=sys.stderr)
        return 2

    print_findings(findings)
    return 1 if findings else 0


if __name__ == "__main__":
    sys.exit(main())
