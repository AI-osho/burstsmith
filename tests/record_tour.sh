#!/bin/bash
# Records the tour scenario as a video: tests/record_tour.sh <out.mp4>
set -u
APP="$(cd "$(dirname "$0")/.." && pwd)"
OUTMP4="$1"; WORK="$(mktemp -d)"
rsync -a --exclude out --exclude q0 "$APP/" "$WORK/app/"
printf '[application]\nconfig/use_custom_user_dir=true\nconfig/custom_user_dir_name="BurstSmith-QA-tour"\n' > "$WORK/app/override.cfg"
rm -rf "$HOME/Library/Application Support/BurstSmith-QA-tour"
cd "$WORK/app"
BS_E2E_MODE=tour perl -e 'alarm shift; exec @ARGV' 900 godot --path . --audio-driver Dummy --position 0,0 --write-movie "$WORK/tour.avi" --fixed-fps 60 -s res://tests/ui_e2e.gd -- --out="$WORK/shots" > "$WORK/tour.log" 2>&1
grep -E "E2E" "$WORK/tour.log"
ffmpeg -loglevel error -y -i "$WORK/tour.avi" -vf "scale=1440:-2" -c:v libx264 -crf 20 -pix_fmt yuv420p -movflags +faststart "$OUTMP4"
ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUTMP4"
rm -rf "$WORK"
