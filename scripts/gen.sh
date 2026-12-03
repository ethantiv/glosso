#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

xcodegen generate
echo "✅ Projekt wygenerowany: Glosso.xcodeproj"
