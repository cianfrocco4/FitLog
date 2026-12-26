#!/usr/bin/env bash
# Carbide design-token drift guard.
#
# Inspects added lines in FitLog app-target SwiftUI files so pre-existing
# legacy code is never flagged. Default comparison is the working tree (and
# untracked files) against the merge-base of HEAD and origin/main.
# Shallow clones deepen history with a non-interactive, time-bounded fetch,
# then fall back to a direct diff against the base ref.
# Pass --files to scan whole files.
# Widget and Live Activity targets are out of scope until they can import
# the FitLog token types.
#
# Usage:
#   scripts/check-design-drift.sh
#   scripts/check-design-drift.sh --base origin/main
#   scripts/check-design-drift.sh --files FitLog/HomeView.swift
#   scripts/check-design-drift.sh --strict
#   scripts/check-design-drift.sh --self-test
#
# Exit codes:
#   0  no violations (or --self-test passed)
#   1  violations found (or --self-test failed)
#   2  usage or environment error
#
# Default checks on added SwiftUI lines:
#   - Color(hex: / Color(red: / UIColor(red: outside token/theme files
#   - Color.gray / .foregroundStyle(.gray) / .foregroundColor(.gray)
#   - .foregroundColor( (deprecated; use .foregroundStyle()
#   - .cornerRadius( (use CarbideRadius + continuous RoundedRectangle)
#
# --strict also flags numeric RoundedRectangle(cornerRadius:) and
# .font(.system(size:)) on added SwiftUI lines.
#
# Zero external dependencies. Requires bash, git, and python3.
# Works on Linux CI / Cloud Agent VMs and macOS.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPT="$ROOT/scripts/check-design-drift.py"

if [[ ! -f "$SCRIPT" ]]; then
  echo "check-design-drift: missing $SCRIPT" >&2
  exit 2
fi

if ! command -v python3 >/dev/null 2>&1; then
  echo "check-design-drift: python3 is required" >&2
  exit 2
fi

exec python3 "$SCRIPT" "$@"
