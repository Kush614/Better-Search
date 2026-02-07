#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

swift build

APP_BIN="$ROOT_DIR/.build/debug/BetterFinder"
LOG_FILE="/tmp/binder.log"

nohup "$APP_BIN" >"$LOG_FILE" 2>&1 &
APP_PID=$!

sleep 0.4
if command -v osascript >/dev/null 2>&1; then
  osascript -e "tell application \"System Events\" to set frontmost of first process whose unix id is $APP_PID to true" || true
fi

echo "Binder started (pid: $APP_PID). Logs: $LOG_FILE"
