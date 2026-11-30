#!/bin/bash
set -euo pipefail

WORKSPACE="$(cd "$(dirname "$0")" && pwd)"
APP_PATH="$WORKSPACE/dist/LiteVUE.app"

if [ ! -d "$APP_PATH" ]; then
    echo "LiteVUE.app not found. Building now..."
    "$WORKSPACE/LiteVUE/build_app.sh"
fi

if [ "${1:-}" = "--foreground" ]; then
    echo "Launching LiteVUE in foreground mode..."
    "$APP_PATH/Contents/MacOS/LiteVUE"
else
    echo "Opening LiteVUE.app on macOS..."
    open "$APP_PATH"
fi
