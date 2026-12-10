#!/usr/bin/env python3
"""BurstSmith analysis: turns the frames written by tools/measure.gd into numbers, contact sheets and videos.

python3 tools/analyze.py <measure out dir> [--keep-frames]

Writes <dir>/report.json and <dir>/report.md, one contact sheet per measured item (rows: dark, bright, busy
background; columns: 8 moments), one candidate sheet per effect with candidates, and <item>.mp4 when the dark
view was saved for every frame (measure --video). Prints one line "BURSTSMITH <json>" with the summary.
Needs Pillow; ffmpeg is optional (videos are skipped without it).
"""
import json
import math
import os
import shutil
import statistics
import subprocess
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

VISIBLE = 4           # raw B channel (linear luminance, 8 bit): change from the background frame > ~0.016
OVER_UNIT = 255 / 64  # one overlapping quad in the overdraw view
CELL_W = 200


def load(path):
    return Image.open(path)


def count(img_l, thresh):
    h = img_l.histogram()
    return sum(h[thresh + 1:])


def raw_frame_stats(path, ref_b):
    r, g, b = load(path).convert("RGB").split()
    mask = ImageChops.difference(b, ref_b).point(lambda v: 255 if v > VISIBLE else 0)
    area = count(mask, 127)
    peak = 0.0
    if area >= 20:
        hist = Image.composite(r, Image.new("L", r.size, 0), mask).histogram()
        need = max(20, area // 1000)  # brightest 0.1% of the effect's pixels (ignores a few overlapping sparks)
        acc = 0
        for v in range(255, -1, -1):
            acc += hist[v]
            if acc >= need:
                peak = v * 32.0 / 255.0
                break
    core = mask.filter(ImageFilter.MinFilter(5)) if area else None
    return {
        "area": area,
        "bbox": mask.getbbox(),
        "core_bbox": core.getbbox() if core else None,
        # pixel mass per column / row (for a crop that holds most of the effect, not its farthest spark)
        "proj_x": list(mask.resize((mask.size[0], 1), Image.BOX).tobytes()) if area else None,
        "proj_y": list(mask.resize((1, mask.size[1]), Image.BOX).tobytes()) if area else None,
        "peak": peak,
        "over1": count(g, 127),
        "mask": mask if area else None,
    }


def complexity(mask):
    area = count(mask, 127)
    if area < 50:
        return None
    eroded = mask.filter(ImageFilter.MinFilter(3))
    perim = area - count(eroded, 127)
    return perim * perim / (4 * math.pi * area)


def legibility(item_dir, view, samples, masks):
    ref_path = os.path.join(item_dir, view, "ref.png")
    if not os.path.exists(ref_path):
        return None
    ref = load(ref_path).convert("L")
    diffs, shares = [], []
    for s in samples:
        p = os.path.join(item_dir, view, "f_%04d.png" % s)
        m = masks.get(s)
        if m is None or not os.path.exists(p) or count(m, 127) < 50:
            continue
        d = ImageChops.difference(load(p).convert("L"), ref)
        black = Image.new("L", d.size, 0)
        dm = Image.composite(d, black, m)
        n = count(m, 127)
        hist = dm.histogram()
        total = sum(i * c for i, c in enumerate(hist))
        diffs.append(total / n)
        shares.append(sum(hist[16:]) / n)
    if not diffs:
        return None
    return {"mean_change": round(statistics.mean(diffs), 1), "visible_share": round(statistics.mean(shares), 3)}


def analyze_item(it, fps, out_dir):
    d = it["dir"]
    frames = it["frames"]
    stats = []
    masks = {}
    ref_raw = load(os.path.join(d, "raw", "ref.png")).convert("RGB")
    ref_b = ref_raw.split()[2]
    ref_peak = ref_raw.split()[0].getextrema()[1] * 32.0 / 255.0
    for i in range(frames):
        p = os.path.join(d, "raw", "f_%04d.png" % i)
        st = raw_frame_stats(p, ref_b)
        stats.append(st)
        if i in it["samples"]:
            masks[i] = st["mask"]
    areas = [s["area"] for s in stats]
    max_area = max(areas) if areas else 0
    last = max((i for i, a in enumerate(areas) if a > 12), default=-1)
    visible_until = (last + 1) / fps
    dur = it["duration"]
    end_i = min(frames - 1, max(0, int(dur * fps) - 2))
    end_ratio = areas[end_i] / max_area if max_area else 0.0
    boxes = [s["bbox"] for s in stats if s["bbox"]]
    union = None
    if boxes:
        union = (min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), max(b[3] for b in boxes))
    widest = max(((b[2] - b[0]), (b[3] - b[1])) for b in boxes) if boxes else (0, 0)
    cores = [s["core_bbox"] for s in stats if s["core_bbox"]]
    crop_union = (min(b[0] for b in cores), min(b[1] for b in cores), max(b[2] for b in cores), max(b[3] for b in cores)) if cores else union
    mass = mass_box([s for s in stats if s["proj_x"]])
    if mass and crop_union:
        crop_union = (max(crop_union[0], mass[0]), max(crop_union[1], mass[1]), min(crop_union[2], mass[2]), min(crop_union[3], mass[3]))
        if crop_union[2] <= crop_union[0] or crop_union[3] <= crop_union[1]:
            crop_union = mass
    peak_i = max(range(frames), key=lambda i: areas[i]) if frames else 0
    peak_mask = stats[peak_i]["mask"]
    comp = complexity(peak_mask) if peak_mask is not None else None
    peak_brightness = max(0.0, max(s["peak"] for s in stats) - ref_peak) if stats else 0.0
    glow_area = max(s["over1"] for s in stats) if stats else 0
    # distortion: pixels moved by distortion layers (checkerboard)
    dist_area = 0
    dref = os.path.join(d, "dist", "ref.png")
    if os.path.exists(dref):
        ref = load(dref).convert("L")
        for f in sorted(os.listdir(os.path.join(d, "dist"))):
            if f.startswith("f_"):
                diff = ImageChops.difference(load(os.path.join(d, "dist", f)).convert("L"), ref)
                dist_area = max(dist_area, count(diff, 12))
    # overdraw
    worst_fill, worst_layers, fills = 0.0, 0, []
    for f in sorted(os.listdir(os.path.join(d, "over"))):
        if not f.startswith("f_"):
            continue
        r = load(os.path.join(d, "over", f)).convert("RGB").split()[0]
        hist = r.histogram()
        layers_sum = sum(round(v / OVER_UNIT) * c for v, c in enumerate(hist))
        fill = layers_sum / (r.size[0] * r.size[1])
        fills.append(fill)
        if fill > worst_fill:
            worst_fill = fill
        mx = max((v for v, c in enumerate(hist) if c > 30), default=0)
        worst_layers = max(worst_layers, round(mx / OVER_UNIT))
    perf = it.get("perf", {})
    copies = max(1, perf.get("copies", 1))
    # wall-clock frames are capped by the display (e.g. 8.3 ms at 120 Hz); differences under 0.3 ms are noise
    diff = perf.get("frame_ms_median", 0.0) - perf.get("frame_ms_base", 0.0)
    measurable = diff >= 0.3
    frame_extra = max(diff, 0.3) / copies
    frame_extra_p90 = max(0.0, (perf.get("frame_ms_p90", 0.0) - perf.get("frame_ms_base", 0.0)) / copies)
    looks = it.get("looks", ["dark", "bright", "busy"])
    leg = {v: legibility(d, v, it["samples"], masks) for v in looks}
    warnings = []
    if visible_until > dur + 1.0 / fps:
        warnings.append("still visible after its duration (%.3f s > %.3f s)" % (visible_until, dur))
    if end_ratio > 0.05:
        warnings.append("does not fade out: %.0f%% of its peak area is still drawn just before it ends" % (end_ratio * 100))
    # with the game's own background measured, only that one decides legibility
    for v, l in leg.items():
        if "game" in leg and v != "game":
            continue
        if l is None or l["visible_share"] < 0.25:
            if l is None:
                warnings.append("not visible at all on the %s background" % v)
                continue
            warnings.append("hard to see on the %s background (only %.0f%% of it stands out)" % (v, l["visible_share"] * 100))
    if worst_fill > 3.0:
        warnings.append("heavy overdraw: shades %.1f screens of pixels at its worst frame" % worst_fill)
    m = {
        "name": it["name"], "effect": it["effect"], "candidate": it["candidate"], "picked": it["picked"],
        "kind": it["kind"], "strength": it["strength"], "scene": it["scene"],
        "duration_s": round(dur, 3), "visible_until_s": round(visible_until, 3),
        "ends_in_time": visible_until <= dur + 1.0 / fps, "end_area_ratio": round(end_ratio, 3),
        "size_px": [union[2] - union[0], union[3] - union[1]] if union else [0, 0],
        "largest_frame_px": list(widest),
        "peak_brightness": round(peak_brightness, 2), "glow_area_px": glow_area,
        "distortion_area_px": dist_area, "shape_complexity": round(comp, 2) if comp else None,
        "overdraw_peak_screens": round(worst_fill, 2), "overdraw_mean_screens": round(statistics.mean(fills), 2) if fills else 0.0,
        "overdraw_max_layers": worst_layers,
        "frame_ms_added": round(frame_extra, 3), "frame_ms_added_is_upper_bound": not measurable,
        "frame_ms_added_p90": round(frame_extra_p90, 3), "peak_brightness_saturated": peak_brightness >= 31.0,
        "draw_calls": perf.get("draw_calls_peak", 0),
        "particles": it["particles"], "layers": it["layers"], "legibility": leg, "warnings": warnings,
    }
    m["contact_sheet"] = contact_sheet(it, crop_union, out_dir, fps, tuple(looks))
    if os.path.exists(os.path.join(d, "dark", "f_%04d.png" % (frames - 1))):
        m["video"] = video(it, out_dir)
    return m, crop_union


def mass_box(stats, keep=0.96):
    """Smallest box per axis holding `keep` of the effect's pixel mass over all frames."""
    if not stats:
        return None
    def bounds(key):
        tot = [0.0] * len(stats[0][key])
        for st in stats:
            for i, v in enumerate(st[key]):
                tot[i] += v
        total = sum(tot)
        if total <= 0:
            return None
        cut = total * (1 - keep) / 2
        acc, lo = 0.0, 0
        for i, v in enumerate(tot):
            acc += v
            if acc > cut:
                lo = i
                break
        acc, hi = 0.0, len(tot)
        for i in range(len(tot) - 1, -1, -1):
            acc += tot[i]
            if acc > cut:
                hi = i + 1
                break
        return lo, hi
    bx, by = bounds("proj_x"), bounds("proj_y")
    if not bx or not by:
        return None
    return (bx[0], by[0], bx[1], by[1])


def crop_box(union, w, h, min_side=48):
    if not union:
        return (0, 0, w, h)
    x0, y0, x1, y1 = union
    cw, ch = x1 - x0, y1 - y0
    pad = max(cw, ch) * 0.12 + 8
    x0, y0, x1, y1 = x0 - pad, y0 - pad, x1 + pad, y1 + pad
    side_w = max(x1 - x0, min_side)
    side_h = max(y1 - y0, min_side)
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    x0, x1 = cx - side_w / 2, cx + side_w / 2
    y0, y1 = cy - side_h / 2, cy + side_h / 2
    dx = -x0 if x0 < 0 else (w - x1 if x1 > w else 0)
    dy = -y0 if y0 < 0 else (h - y1 if y1 > h else 0)
    x0, x1, y0, y1 = x0 + dx, x1 + dx, y0 + dy, y1 + dy
    return (int(max(0, x0)), int(max(0, y0)), int(min(w, x1)), int(min(h, y1)))


def contact_sheet(it, union, out_dir, fps, views=("dark", "bright", "busy")):
    d = it["dir"]
    ref = load(os.path.join(d, "dark", "ref.png"))
    box = crop_box(union, ref.size[0], ref.size[1])
    cw = CELL_W
    chh = int((box[3] - box[1]) * cw / (box[2] - box[0]))
    sheet = Image.new("RGB", (len(it["samples"]) * cw, len(views) * (chh + 16)), (0, 0, 0))
    dr = ImageDraw.Draw(sheet)
    for r, v in enumerate(views):
        for c, s in enumerate(it["samples"]):
            p = os.path.join(d, v, "f_%04d.png" % s)
            if not os.path.exists(p):
                continue
            im = zoom(load(p).crop(box), cw, chh)
            sheet.paste(im, (c * cw, r * (chh + 16) + 16))
            dr.text((c * cw + 4, r * (chh + 16) + 2), "%s  %.2fs  x%.1f" % (v, (s + 1) / fps, cw / (box[2] - box[0])), fill=(255, 255, 255))
    path = os.path.join(out_dir, it["name"] + ".png")
    sheet.save(path)
    return path


def zoom(im, w, h):
    """Small effects are enlarged with square pixels (they are judged at the game's pixel scale)."""
    return im.resize((w, h), Image.NEAREST if w >= im.size[0] * 2 else Image.LANCZOS)


def candidate_sheet(effect, items, unions, out_dir, fps, view=None):
    items = sorted(items, key=lambda x: x["candidate"])
    if view is None:
        view = "game" if "game" in items[0].get("looks", []) else "busy"
    boxes = [u for u in unions if u]
    union = (min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), max(b[3] for b in boxes)) if boxes else None
    ref = load(os.path.join(items[0]["dir"], view, "ref.png"))
    box = crop_box(union, ref.size[0], ref.size[1])
    cw = CELL_W
    chh = int((box[3] - box[1]) * cw / (box[2] - box[0]))
    cols = items[0]["samples"][:7]
    sheet = Image.new("RGB", (len(cols) * cw, len(items) * (chh + 16)), (0, 0, 0))
    dr = ImageDraw.Draw(sheet)
    for r, it in enumerate(items):
        for c, s in enumerate(cols):
            p = os.path.join(it["dir"], view, "f_%04d.png" % s)
            if os.path.exists(p):
                sheet.paste(zoom(load(p).crop(box), cw, chh), (c * cw, r * (chh + 16) + 16))
        label = "candidate %d%s  (%s background, x%.1f)" % (it["candidate"], " (picked)" if it["picked"] else "", view, cw / (box[2] - box[0]))
        dr.text((4, r * (chh + 16) + 2), label, fill=(255, 230, 120) if it["picked"] else (255, 255, 255))
    path = os.path.join(out_dir, effect + "_candidates.png")
    sheet.save(path)
    return path


def video(it, out_dir):
    if not shutil.which("ffmpeg"):
        return None
    path = os.path.join(out_dir, it["name"] + ".mp4")
    cmd = ["ffmpeg", "-loglevel", "error", "-y", "-framerate", "60", "-i", os.path.join(it["dir"], "dark", "f_%04d.png"),
           "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18", "-movflags", "+faststart", path]
    return path if subprocess.run(cmd).returncode == 0 else None


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(2)
    out_dir = sys.argv[1]
    keep = "--keep-frames" in sys.argv
    with open(os.path.join(out_dir, "measure.json")) as f:
        rep = json.load(f)
    fps = rep["fps"]
    results, unions = [], {}
    for it in rep["items"]:
        m, u = analyze_item(it, fps, out_dir)
        results.append(m)
        unions[it["name"]] = u
    by_effect = {}
    for it in rep["items"]:
        by_effect.setdefault(it["effect"], []).append(it)
    cand_sheets = {}
    for eff, its in by_effect.items():
        if len(its) > 1:
            cand_sheets[eff] = candidate_sheet(eff, its, [unions[i["name"]] for i in its], out_dir, fps)
    report = {"ok": True, "renderer": rep["renderer"], "gpu": rep.get("gpu", ""), "fps": fps,
              "view_px": [rep["width"], rep["height"]], "items": results, "candidate_sheets": cand_sheets}
    with open(os.path.join(out_dir, "report.json"), "w") as f:
        json.dump(report, f, indent=2)
    write_md(report, os.path.join(out_dir, "report.md"))
    if not keep:
        for it in rep["items"]:
            for sub in ("raw", "dist", "over", "bright", "busy", "dark", "game"):
                shutil.rmtree(os.path.join(it["dir"], sub), ignore_errors=True)
            try:
                os.rmdir(it["dir"])
            except OSError:
                pass
    summary = {"ok": True, "report": os.path.join(out_dir, "report.md"), "items": [
        {"name": m["name"], "picked": m["picked"], "visible_until_s": m["visible_until_s"], "duration_s": m["duration_s"],
         "size_px": m["size_px"], "peak_brightness": m["peak_brightness"], "frame_ms_added": m["frame_ms_added"],
         "overdraw_peak_screens": m["overdraw_peak_screens"], "warnings": m["warnings"], "contact_sheet": m["contact_sheet"]}
        for m in results], "candidate_sheets": cand_sheets}
    print("BURSTSMITH " + json.dumps(summary))


def write_md(rep, path):
    looks = []
    for m in rep["items"]:
        for v in m["legibility"]:
            if v not in looks:
                looks.append(v)
    lines = ["# BurstSmith measurement", "",
             "Renderer: %s, GPU: %s, view %dx%d at %d fps." % (rep["renderer"], rep["gpu"], rep["view_px"][0], rep["view_px"][1], rep["fps"]), "",
             "| Item | Lasts / visible until (s) | Size (px) | Peak brightness | Glow px | Distortion px | Shape | Overdraw peak (screens) | Frame time added, median / p90 (ms) | Draw calls | Particles | Stands out %s |" % " / ".join(looks),
             "|---|---|---|---|---|---|---|---|---|---|---|---|"]
    for m in rep["items"]:
        leg = m["legibility"]
        def share(v):
            return "%.0f%%" % (leg[v]["visible_share"] * 100) if leg.get(v) else "none"
        lines.append("| %s%s | %.2f / %.2f | %dx%d | %.2f | %d | %d | %s | %.2f | %s | %d | %d | %s |" % (
            m["name"], " (picked)" if m["picked"] and m["candidate"] else "", m["duration_s"], m["visible_until_s"],
            m["size_px"][0], m["size_px"][1], m["peak_brightness"], m["glow_area_px"], m["distortion_area_px"],
            m["shape_complexity"] if m["shape_complexity"] is not None else "-", m["overdraw_peak_screens"],
            ("<%.3f" if m["frame_ms_added_is_upper_bound"] else "%.3f") % m["frame_ms_added"] + " / %.3f" % m["frame_ms_added_p90"],
            m["draw_calls"], m["particles"], " / ".join(share(v) for v in looks)))
    lines += ["", "Size: the area the effect covered over its whole life, sparks and debris included, in pixels at the effect's own scale.",
              "Peak brightness: the brightest 0.1% of the effect's pixels, above the background (1.0 = white; above 1.0 glows).",
              "Shape: perimeter^2 / (4 pi area) of the largest frame (1 = a round blob; higher = more detailed outline).",
              "Overdraw: pixels shaded at the worst frame, in screens of %dx%d." % tuple(rep["view_px"]),
              "Frame time added: extra wall-clock frame time per copy of the effect over its life (median) and in its busiest frames (p90), with 32 overlapping copies in the finished look; \"<\" = too small to measure (the display caps frame time). A rough guide: GPU timers are not available on every driver.",
              "Particles: particles plus debris pieces, as in burstsmith.json.",
              "Stands out: share of the effect's pixels that visibly change each background (\"none\" = nothing visible). \"game\" is the background given with --background; when it is present, only it raises warnings.", ""]
    warn = [(m["name"], w) for m in rep["items"] for w in m["warnings"]]
    lines.append("## Warnings")
    lines.append("")
    lines += ["- %s: %s" % w for w in warn] or ["None."]
    with open(path, "w") as f:
        f.write("\n".join(lines) + "\n")


if __name__ == "__main__":
    main()
