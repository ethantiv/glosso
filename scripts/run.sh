#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "$SCRIPT_DIR/.."

DD=".build/dd"
APP="$DD/Build/Products/Debug/Glosso.app"

"$SCRIPT_DIR/build.sh"

pkill -f "Debug/Glosso.app/Contents/MacOS/Glosso" 2>/dev/null || true
sleep 1
open -n "$APP"
echo "🚀 Uruchomiono. Szukaj ikony dymka w pasku menu (prawy górny róg)."
