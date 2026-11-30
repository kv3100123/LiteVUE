#!/bin/bash
# Builds and runs the verification suite: ./LiteVUE/compile_tests.sh
#
# Compiles the UI-free core (every .swift under Sources/ except Views/ and App/) plus Tests/.
# A new file in Engine/, Models/, ViewModels/ or Shared/ is picked up automatically.
set -euo pipefail

WORKSPACE="$(cd "$(dirname "$0")" && pwd)"
CACHE_DIR="$(cd "$WORKSPACE/.." && pwd)/.cache/clang"
mkdir -p "$CACHE_DIR"

CORE=()
while IFS= read -r f; do CORE+=("$f"); done < <(
    find "$WORKSPACE/Sources" -name '*.swift' -not -path '*/Views/*' -not -path '*/App/*' | sort
)

swiftc \
    -module-cache-path "$CACHE_DIR" \
    -O \
    -target "$(uname -m)-apple-macos14.0" \
    "${CORE[@]}" \
    "$WORKSPACE"/Tests/*.swift \
    -o "$WORKSPACE/run_verification"

chmod +x "$WORKSPACE/run_verification"
"$WORKSPACE/run_verification"
