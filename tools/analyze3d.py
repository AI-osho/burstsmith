#!/usr/bin/env python3
"""Turns the frames of tools/measure3d.gd into contact sheets, videos and a report.
usage: analyze3d.py <out dir> [--keep-frames]
Writes <out>/<effect>_candidates.png (rows: candidate x night/day, columns: moments of the effect's life) or
<out>/<effect>.png, <out>/<scene>.mp4 with --video, <out>/report.md and report.json, and prints one line
BURSTSMITH <json>."""
import json
import os
import re
import shutil
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont


def font(size):
    for f in ("/System/Library/Fonts/Helvetica.ttc", "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"):
        try:
            return ImageFont.truetype(f, size)
        except OSError:
            pass
    return ImageFont.load_default()


def sheet(out, rows, times, dst, title):
    """rows: [(label, [frame paths])]"""
    first = Image.open(rows[0][1][0])
    w, h = first.width // 2, first.height // 2
    label_w, head_h = 200, 54
    img = Image.new("RGB", (label_w + len(times) * (w + 4), head_h + len(rows) * (h + 4)), (18, 18, 22))
    d = ImageDraw.Draw(img)
    f16 = font(16)
    d.text((8, 6), title, fill=(235, 235, 235), font=font(18))
    for c, t in enumerate(times):
        d.text((label_w + c * (w + 4) + 6, head_h - 22), "%d%% of its life" % round(t * 100), fill=(190, 190, 190), font=f16)
    for r, (label, frames) in enumerate(rows):
        y = head_h + r * (h + 4)
        for i, line in enumerate(label.split("\n")):
            d.text((8, y + h // 2 - 18 + i * 20), line, fill=(230, 230, 230), font=f16)
        for c, p in enumerate(frames):
            if p and os.path.exists(p):
                img.paste(Image.open(p).convert("RGB").resize((w, h), Image.Resampling.LANCZOS), (label_w + c * (w + 4), y))
    img.save(dst)
    return dst


def main():
    out = sys.argv[1]
    keep = "--keep-frames" in sys.argv[2:]
    data = json.load(open(os.path.join(out, "measure3d.json")))
    times, lights = data["times"], data["lights"]
    by_effect = {}
    for it in data["items"]:
        by_effect.setdefault(it["effect"], []).append(it)
    sheets, videos = [], []
    for eff, items in by_effect.items():
        rows = []
        for it in items:
            for light in lights:
                frames = [os.path.join(out, "%s__%s__%d.png" % (it["name"], light, i)) for i in range(len(times))]
                tag = ("candidate %d%s" % (it["candidate"], " (picked)" if it["picked"] else "")) if len(items) > 1 else eff
                rows.append(("%s\n%s" % (tag, light), frames))
        many = len(items) > 1
        dst = os.path.join(out, "%s_candidates.png" % eff if many else "%s.png" % eff)
        sheets.append(sheet(out, rows, times, dst, "%s  (%s, strength %d, %.2f s)" % (
            eff, items[0]["kind"], int(items[0]["strength"]), items[0]["duration"])))
        for it in items:
            vdir = os.path.join(out, it["name"] + "__video")
            if os.path.isdir(vdir) and shutil.which("ffmpeg"):
                mp4 = os.path.join(out, it["name"] + ".mp4")
                subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-framerate", "60", "-i", os.path.join(vdir, "f%05d.jpg"),
                                "-c:v", "libx264", "-crf", "20", "-pix_fmt", "yuv420p", "-movflags", "+faststart", mp4], check=False)
                if os.path.exists(mp4):
                    videos.append(mp4)
            if not keep:
                shutil.rmtree(vdir, ignore_errors=True)
    if not keep:
        for f in os.listdir(out):
            if re.search(r"__(night|day)__\d+\.png$", f):
                os.remove(os.path.join(out, f))
    lines = ["# BurstSmith 3D measurement", "",
             "Each effect played in a small arena (stone floor, pillars, a 1.8 m mannequin) at night and in daylight;",
             "the sheets show it at %s of its life. Look at them: the numbers do not say whether an effect fits the game." %
             ", ".join("%d%%" % round(t * 100) for t in times), "",
             "| Scene | Kind | Strength | Lasts (s) | Hit stop (s) | Shake (m, s) | Layers | Particles | Frame time added per copy (median / busiest) |",
             "|---|---|---|---|---|---|---|---|---|"]
    for it in data["items"]:
        sh = ", ".join("%.3f, %.2f" % (s.get("m", 0.0), s.get("s", 0.0)) for s in it.get("shake", [])) or "-"
        p = it["perf"]
        cost = lambda v: ("< 0.1 ms" if v < 0.1 else "%.2f ms" % v)
        lines.append("| %s%s | %s | %s | %.2f | %.3f | %s | %s | %s | %s / %s |" % (
            it["name"], " (picked)" if it["picked"] and len(by_effect[it["effect"]]) > 1 else "", it["kind"], int(it["strength"]),
            it["duration"], float(it.get("hitstop", 0.0)), sh, int(it.get("layers", 0)), int(it.get("particles", 0)),
            cost(p["per_copy_median_ms"]), cost(p["per_copy_p90_ms"])))
    lines += ["", "Frame time: %d copies played at once at %dx%d against an empty frame (%.2f ms), divided by %d. A rough" % (
        data["copies"], data["size"][0], data["size"][1], data["items"][0]["perf"]["base_ms"] if data["items"] else 0.0, data["copies"]),
        "guide on this machine; the GPU may overlap work, so measure in the game too.", ""]
    open(os.path.join(out, "report.md"), "w").write("\n".join(lines))
    summary = {"ok": True, "report": os.path.join(out, "report.md"), "sheets": sheets, "videos": videos,
               "items": [{"name": it["name"], "duration": round(it["duration"], 3),
                          "frame_ms_per_copy": round(it["perf"]["per_copy_median_ms"], 3)} for it in data["items"]]}
    json.dump(summary, open(os.path.join(out, "report.json"), "w"), indent=2)
    print("BURSTSMITH " + json.dumps(summary))


if __name__ == "__main__":
    main()
