import { cpSync, existsSync, lstatSync, mkdirSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { delimiter, dirname, join } from "node:path";
import { executable } from "./config.js";
import { ToolError } from "./errors.js";
import { MAX_PICTURE, runProcess, withFocusKept, type Picture, type RunResult } from "./runner.js";

export interface MeasureRequest {
  /** Real path of the game project (holds project.godot). */
  project: string;
  /** res:// folder of the BurstSmith build inside it. */
  folder: string;
  /** Real path of a new folder for the report and pictures (created here). */
  out: string;
  candidates: boolean;
  video: boolean;
  only: string[];
  background: string;
  images: number;
}

export type ProcessRunner = (command: string, argv: string[], timeoutMs: number, env?: NodeJS.ProcessEnv) => Promise<RunResult>;

/** Where to look for python3: the explicit one, else PATH and the usual install places (MCP clients often start
 * servers with a short PATH that misses Homebrew and python.org installs). */
export function pythonCandidates(explicit: string, env: NodeJS.ProcessEnv = process.env): string[] {
  if (explicit) return [explicit];
  const list: string[] = [];
  for (const dir of (env.PATH ?? "").split(delimiter)) if (dir) list.push(join(dir, "python3"));
  list.push(
    "/opt/homebrew/bin/python3",
    "/usr/local/bin/python3",
    "/Library/Frameworks/Python.framework/Versions/Current/bin/python3",
    "/usr/bin/python3",
  );
  return [...new Set(list)].filter(executable);
}

/** The first python3 with Pillow (measure's analysis needs it). */
export async function pythonStatus(
  run: ProcessRunner = runProcess,
  explicit = "",
  env: NodeJS.ProcessEnv = process.env,
): Promise<{ found: boolean; pillow: string; path: string }> {
  let first = "";
  for (const p of pythonCandidates(explicit, env)) {
    const r = await run(p, ["-c", "import PIL; print(PIL.__version__)"], 15_000);
    if (r.spawnError) continue;
    if (!first) first = p;
    if (r.code === 0) return { found: true, pillow: r.log.trim().split("\n").pop() ?? "", path: p };
  }
  return { found: first !== "", pillow: "", path: first };
}

/**
 * Measures a BurstSmith build without running the game's own code: the build folder is copied into a private
 * temporary Godot project, imported there, then played by BurstSmith's measure tool (tools/measure.gd, as `bin/burstsmith measure` does) in a
 * small window. The report, contact sheets and (optionally) videos go into the new `out` folder.
 */
export async function measure(
  req: MeasureRequest,
  ctx: { godot: string; app: string; python?: string; run?: ProcessRunner },
): Promise<{ result: Record<string, unknown>; pictures: Picture[] }> {
  const run = ctx.run ?? runProcess;
  const rel = req.folder.replace(/^res:\/\//, "").replace(/\/+$/, "");
  const src = join(req.project, rel);
  if (!existsSync(join(src, "burstsmith.json"))) {
    throw new ToolError("NOT_BUILT", `${req.folder} in ${req.project} is not a BurstSmith build (no burstsmith.json)`, "Build it first with bs_build.");
  }
  const py = await pythonStatus(run, ctx.python ?? "");
  if (!py.found || !py.pillow) {
    throw new ToolError(
      "PYTHON_MISSING",
      py.found ? `measuring needs Pillow for ${py.path}` : "measuring needs python3 with Pillow",
      "Install it with: python3 -m pip install --user pillow, or start the server with --python <python3 that has it> (bs_preview needs no Python).",
    );
  }
  const tmp = mkdtempSync(join(tmpdir(), "burstsmith-measure-"));
  try {
    writeFileSync(
      join(tmp, "project.godot"),
      'config_version=5\n\n[application]\nconfig/name="BurstSmith measure"\n\n[rendering]\nrenderer/rendering_method="forward_plus"\nviewport/hdr_2d=true\n',
    );
    // copy the build only (no links: nothing outside the work folder is read through it)
    cpSync(src, join(tmp, rel), {
      recursive: true,
      filter: (p) => !lstatSync(p).isSymbolicLink(),
    });
    const imp = await run(ctx.godot, ["--headless", "--path", tmp, "--import"], 300_000);
    if (imp.spawnError) throw new ToolError("GODOT_NOT_FOUND", `Godot could not be started (${imp.spawnError})`, "Call bs_status.");
    if (imp.timedOut) throw new ToolError("TIMEOUT", "importing the build took longer than 300 s");
    // 3D builds (style target "3d" in the manifest) are measured in a 3D arena
    const is3d = readFileSync(join(src, "burstsmith.json"), "utf8").includes('"target": "3d"');
    if (is3d && req.background) {
      throw new ToolError("INVALID_VALUE", "background is for 2D builds; 3D builds are measured at night and in daylight");
    }
    mkdirSync(req.out);
    // the same steps as `bin/burstsmith measure`, with Godot and python started directly (no shell)
    const argv = [
      "--path", tmp, "--position", "0,0", "--resolution", "64x64", "--fixed-fps", "60", "--disable-vsync",
      "-s", join(ctx.app, "tools", is3d ? "measure3d.gd" : "measure.gd"),
      "--", `--manifest=res://${rel}/burstsmith.json`, `--out=${req.out}`, `--app=${ctx.app}`,
    ];
    if (req.candidates) argv.push("--candidates");
    if (req.video) argv.push("--video");
    if (req.only.length > 0) argv.push(`--only=${req.only.join(",")}`);
    if (req.background) argv.push(`--background=${req.background}`);
    const path = [dirname(py.path), process.env.PATH ?? "", "/opt/homebrew/bin", "/usr/local/bin"].filter(Boolean).join(delimiter);
    const env = { ...process.env, PATH: path };
    const g = await withFocusKept(() => run(ctx.godot, argv, 1_800_000, env));
    if (g.spawnError) throw new ToolError("GODOT_NOT_FOUND", `Godot could not be started (${g.spawnError})`, "Call bs_status.");
    if (g.timedOut) throw new ToolError("TIMEOUT", "measuring took longer than 30 minutes", "Measure fewer effects with only.");
    const refused = g.log.split("\n").find((l) => l.startsWith('BURSTSMITH {"ok":false') || l.startsWith('BURSTSMITH {"ok": false'));
    if (refused) throw new ToolError("MEASURE_FAILED", String((JSON.parse(refused.slice(11)) as { error?: string }).error ?? "measuring failed"));
    if (g.code !== 0 || !existsSync(join(req.out, is3d ? "measure3d.json" : "measure.json"))) {
      const errors = g.log.split("\n").filter((l) => /SCRIPT ERROR|ERROR/.test(l)).slice(0, 3).join("\n");
      throw new ToolError("MEASURE_FAILED", `measuring failed (exit ${g.code})${errors ? `:\n${errors}` : ""}`);
    }
    const a = await run(py.path, [join(ctx.app, "tools", is3d ? "analyze3d.py" : "analyze.py"), req.out], 600_000, env);
    const line = a.log.split("\n").reverse().find((l) => l.startsWith("BURSTSMITH "));
    if (!line) {
      throw new ToolError("MEASURE_FAILED", `the analysis stopped without a report:\n${a.log.trim().split("\n").slice(-6).join("\n")}`);
    }
    const report = JSON.parse(line.slice("BURSTSMITH ".length)) as Record<string, unknown>;
    if (report.ok === false) throw new ToolError("MEASURE_FAILED", String(report.error ?? "measuring failed"));
    delete report.ok;
    // pictures: the contact sheets, as many as asked for
    const sheets: string[] = [];
    if (Array.isArray(report.items)) {
      for (const it of report.items as Array<Record<string, unknown>>) {
        if (typeof it.contact_sheet === "string" && (it.picked !== false || req.candidates)) sheets.push(it.contact_sheet);
      }
    }
    if (Array.isArray(report.sheets)) for (const s of report.sheets) if (typeof s === "string") sheets.push(s);
    const pictures: Picture[] = [];
    for (const s of sheets.slice(0, req.images)) {
      try {
        if (statSync(s).size <= MAX_PICTURE) pictures.push({ name: s, data: readFileSync(s).toString("base64") });
      } catch {
        // a missing sheet is listed in the report anyway
      }
    }
    report.pictures_attached = pictures.map((p) => p.name);
    return { result: report, pictures };
  } finally {
    rmSync(tmp, { recursive: true, force: true });
  }
}
