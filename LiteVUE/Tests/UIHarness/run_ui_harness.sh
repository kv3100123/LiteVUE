#!/bin/bash
# UI harness: real CanvasView + synthetic mouse events in an off-screen window, with screenshots.
#   ./LiteVUE/Tests/UIHarness/run_ui_harness.sh [label]
# Output: LiteVUE/build/ui-harness/<label>/ (report.md, one sheet per scenario, corner hit maps).
# Never opens LiteVUE.app and never writes the real autosave slot. Exit code 0 = all checks passed.
# HARNESS_ONLY="note box,L2" runs only matching scenarios ("levels" = the moves between levels,
# "loops" = dragging a loop, "handles" = link handles over a unit and lines that settle, "double click" = the double-click checks). Parts can run at the same time, each with its own label.
set -euo pipefail

WORKSPACE="$(cd "$(dirname "$0")/../.." && pwd)"
CACHE_DIR="$(cd "$WORKSPACE/.." && pwd)/.cache/clang"
OUT_DIR="$WORKSPACE/build/ui-harness"
LABEL="${1:-run}"
mkdir -p "$CACHE_DIR" "$OUT_DIR"

SOURCES=()
while IFS= read -r f; do SOURCES+=("$f"); done < <(
    find "$WORKSPACE/Sources" -name '*.swift' -not -path '*/App/*' | sort
)

swiftc \
    -module-cache-path "$CACHE_DIR" \
    -Onone \
    -target "$(uname -m)-apple-macos14.0" \
    "${SOURCES[@]}" \
    "$WORKSPACE/Tests/UIHarness/UIHarness.swift" \
    -o "$OUT_DIR/run_ui_harness"

[ "${HARNESS_BUILD_ONLY:-}" = 1 ] && exit 0
"$OUT_DIR/run_ui_harness" "$OUT_DIR" "$LABEL"
