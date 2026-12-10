#!/bin/bash
# Runs the real-window UI test on a copy of the app with its own user folder (never the real settings).
#   tests/run_e2e.sh <out dir> [shots]
set -u
APP="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$1"; MODE="${2:-full}"
RUN="$OUT/app_copy"
rm -rf "$RUN"; mkdir -p "$OUT"
rsync -a --exclude out --exclude q0 --exclude mcp "$APP/" "$RUN/"
printf '[application]\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="BurstSmith-QA-e2e"\n' > "$RUN/override.cfg"
QA_USER="$HOME/Library/Application Support/BurstSmith-QA-e2e"
rm -rf "$QA_USER"
cd "$RUN"
BS_E2E_MODE="$MODE" perl -e 'alarm shift; exec @ARGV' 600 godot --path . --audio-driver Dummy --position 0,0 -s res://tests/ui_e2e.gd -- --out="$OUT/shots" --work="$OUT/work" > "$OUT/e2e.log" 2>&1
rc=$?
grep -E "E2E|FAIL|ENGINE ERROR|SCRIPT ERROR" "$OUT/e2e.log" | head -40
exit $rc
