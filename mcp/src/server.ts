import { spawn } from "node:child_process";
import { join } from "node:path";
import { McpServer } from "@modelcontextprotocol/sdk/server/mcp.js";
import type { CallToolResult } from "@modelcontextprotocol/sdk/types.js";
import { z } from "zod";
import type { AppSource } from "./app.js";
import type { Config } from "./config.js";
import { errorText, ToolError } from "./errors.js";
import { measure, pythonStatus, type MeasureRequest } from "./measure.js";
import { guardPath } from "./paths.js";
import { runProcess, type Reply, type Runner } from "./runner.js";
import { GODOT_SERIES, SERVER_VERSION } from "./version.js";

export const KINDS = [
  "hit", "guard", "explosion", "pickup", "land", "slash", "defeat", "muzzle", "dash", "heal", "levelup", "charge",
  "teleport", "slam",
] as const;
export const PRESETS = ["ember", "arcane", "life", "holy", "volt"] as const;

export const INSTRUCTIONS = `BurstSmith makes high-quality one-shot effects (hits, guards, explosions, pickups, landings, slashes, defeats,
muzzle flashes, dashes/jumps, heals, level-ups, charges, teleports, ground slams) for 2D and 3D Godot 4 games, and
builds them into the game as plain scenes (HDR glow, screen distortion, lit smoke).
Every path is absolute and inside the work folder (see bs_status); keep the game project inside it too.

Typical flow:
1. bs_info once: the kinds, what each is for, where its origin goes, options with ranges, style presets.
2. bs_new_set (a set file = one style + effects), then bs_edit to add effects (op add_effect with values) and tune.
3. bs_preview each effect: a picture with one row per candidate and one column per moment. Look at it, then
   bs_edit op pick (or change values and preview again). Candidate 1 is used when nothing is picked.
4. bs_build into the game project (res://fx by default): one .tscn per effect, plus README.md with the code to
   spawn them and the project settings they need.
5. Optional: bs_measure for a full report (needs python3 with Pillow); bs_open_in_app lets the person fine-tune.
bs_preview and bs_measure open a small Godot window for a few seconds (Godot cannot draw without one).`;

const path = (what: string) => z.string().min(1).max(4096).describe(what);
/** A res:// folder of a game project: letters, digits, _ and - only (no "..", no hidden folders). */
const FOLDER_RE = /^res:\/\/[A-Za-z0-9_-]+(\/[A-Za-z0-9_-]+)*\/?$/;
const scalar = z.union([z.number(), z.string(), z.boolean(), z.null()]);
const effectValues = z
  .record(z.string(), scalar)
  .describe(
    'option -> value, e.g. {"strength": "heavy", "direction_deg": 180, "sparks": 1.5, "candidates": 4}; null resets an ' +
      "option to its default. Options and ranges per kind: bs_info (options_2d / options_3d by the set's target).",
  );
const color = z.string().regex(/^#?[0-9A-Fa-f]{6}$/).describe('colour like "#FFB000"');
const palette = z.strictObject({
  core: color.optional(),
  hot: color.optional(),
  mid: color.optional(),
  dark: color.optional(),
  smoke: color.optional(),
});
const editOp = z.discriminatedUnion("op", [
  z
    .strictObject({
      op: z.literal("add_effect"),
      kind: z.enum(KINDS),
      name: z.string().max(48).optional().describe("file name: lower-case letters, digits, _ or - (default: the kind)"),
      values: effectValues.optional(),
    })
    .describe("add an effect at the end of the list"),
  z.strictObject({ op: z.literal("set"), effect: z.string().describe("effect name"), values: effectValues }),
  z.strictObject({ op: z.literal("remove"), effect: z.string() }),
  z.strictObject({ op: z.literal("rename"), effect: z.string(), to: z.string().max(48) }),
  z.strictObject({ op: z.literal("duplicate"), effect: z.string(), name: z.string().max(48).optional() }),
  z
    .strictObject({ op: z.literal("pick"), effect: z.string(), candidate: z.number().int().min(1).max(4) })
    .describe("choose which candidate becomes <name>.tscn (look at bs_preview first)"),
  z
    .strictObject({
      op: z.literal("set_style"),
      values: z.strictObject({
        preset: z.enum(PRESETS).optional().describe("changing the preset resets the palette (unless palette is given too)"),
        name: z.string().max(100).optional(),
        palette: z.union([palette, z.null()]).optional().describe("colours to change (merged); null: back to the preset's"),
        size: z.number().optional().describe("every effect's size and shake, 0.1-4"),
        brightness: z.number().optional().describe("how strongly bright parts glow, 0.25-2"),
        distortion: z.number().optional().describe("shock rings, heat haze and colour split, 0-2 (0 = none)"),
        lights: z.boolean().optional().describe("false: no short-lived lights"),
      }),
    })
    .describe("change the set's style"),
  z
    .strictObject({ op: z.literal("set_target"), target: z.enum(["2d", "3d"]) })
    .describe("switch the set between a 2D and a 3D game (pixel and metre distances are converted)"),
]);
const inlineSet = z
  .strictObject({
    style: z.record(z.string(), z.union([scalar, z.record(z.string(), z.string())])).optional(),
    effects: z.array(z.record(z.string(), scalar)).min(1).max(64),
  })
  .describe('a set object instead of a file, e.g. {"style": {"preset": "volt"}, "effects": [{"name": "zap", "kind": "hit"}]}');

type Handler = (args: Record<string, unknown>) => Promise<CallToolResult>;

export interface ServerOptions {
  config: Config;
  workReal: string;
  runner: Runner;
  app: AppSource;
  /** Starts a detached program (bs_open_in_app); replaceable in tests. */
  launch?: (command: string, args: string[]) => void;
  /** Runs measuring; replaceable in tests. */
  measureFn?: typeof measure;
  /** Runs short helper programs (versions); replaceable in tests. */
  run?: typeof runProcess;
}

export function createServer(options: ServerOptions): McpServer {
  const { config, workReal, runner, app } = options;
  const launch = options.launch ?? defaultLaunch;
  const measureFn = options.measureFn ?? measure;
  const run = options.run ?? runProcess;
  const server = new McpServer({ name: "burstsmith", version: SERVER_VERSION }, { instructions: INSTRUCTIONS });
  const t = config.timeoutSeconds * 1000;

  const guarded = (handler: Handler): Handler => async (args) => {
    try {
      return await handler(stripUndefined(args) as Record<string, unknown>);
    } catch (e) {
      if (e instanceof ToolError) return { isError: true, content: [{ type: "text", text: errorText(e.code, e.message, e.hint) }] };
      const message = e instanceof Error ? e.message : String(e);
      return { isError: true, content: [{ type: "text", text: errorText("INTERNAL", message) }] };
    }
  };
  const ro = { readOnlyHint: true, destructiveHint: false, idempotentHint: true, openWorldHint: false };
  const rw = { readOnlyHint: false, destructiveHint: false, idempotentHint: false, openWorldHint: false };

  server.registerTool(
    "bs_status",
    {
      title: "BurstSmith status",
      description:
        "Server version, the work folder every path must be inside, the Godot used (must be 4.7), the BurstSmith " +
        "project it runs, and whether python3 with Pillow is there (only bs_measure needs it). Warns about problems.",
      inputSchema: z.strictObject({}),
      annotations: ro,
    },
    guarded(async () => {
      const warnings: string[] = [];
      const v = await run(config.godot, ["--version"], 30_000);
      const version = v.spawnError ? "" : v.log.trim().split("\n").pop() ?? "";
      const godotOk = version.startsWith(`${GODOT_SERIES}.`);
      if (v.spawnError) warnings.push(`Godot not found (${config.godot}): install Godot ${GODOT_SERIES} or pass --godot <path>.`);
      else if (!godotOk) warnings.push(`Godot ${version} is not ${GODOT_SERIES}.x; BurstSmith is made for Godot ${GODOT_SERIES}.`);
      const a = app.describe();
      if (!a.prepared) {
        warnings.push(
          a.mode === "bundled"
            ? "The bundled BurstSmith project is prepared on the first call (Godot imports it once, up to a minute)."
            : `No BurstSmith project at ${a.path}.`,
        );
      }
      const py = await pythonStatus(run, config.python);
      if (!py.found || !py.pillow) warnings.push("python3 with Pillow not found: bs_measure will not work (everything else does).");
      return json({
        server_version: SERVER_VERSION,
        work_folder: workReal,
        godot: { path: config.godot, found_by: config.godotFrom, version, ok: godotOk },
        app: a,
        python: py,
        warnings,
      });
    }),
  );

  server.registerTool(
    "bs_info",
    {
      title: "Kinds, options and styles",
      description:
        "Everything needed to write a set: each kind (what it is for, its group, where its origin goes in the game, " +
        "its options with default/min/max for 2D and 3D sets, the tuning keys, what candidates 1-4 look like), the " +
        "style keys, presets with their palettes and the limits. Call it once before writing a set.",
      inputSchema: z.strictObject({}),
      annotations: ro,
    },
    guarded(async () => reply(await runner("info", {}, "headless", t))),
  );

  server.registerTool(
    "bs_new_set",
    {
      title: "New set file",
      description:
        "Creates a new set file (JSON: one style plus effects). Never overwrites: path must not exist yet. " +
        "starter true adds 8 action effects (light/heavy hit, guard, two explosions, gem pickup, heavy landing, slash); " +
        "otherwise the set starts empty. Then add and tune effects with bs_edit.",
      inputSchema: z.strictObject({
        path: path("new .json file inside the work folder"),
        name: z.string().max(100).optional().describe("label of the style (default: the file name)"),
        preset: z.enum(PRESETS).optional().describe("ember (fire, default), arcane (violet magic), life (green), holy (white and gold), volt (yellow and electric blue)"),
        target: z.enum(["2d", "3d"]).optional().describe('"2d" (default): Node2D scenes, pixels. "3d": Node3D scenes, metres'),
        starter: z.boolean().optional().describe("start with the 8-effect action starter (default false)"),
      }),
      annotations: rw,
    },
    guarded(async (args) => {
      args.path = guardPath(workReal, "path", args.path, "new");
      return reply(await runner("new_set", args, "headless", t));
    }),
  );

  server.registerTool(
    "bs_edit",
    {
      title: "Change a set",
      description:
        "Applies operations to a set file in order and saves once. If any operation is invalid nothing is saved and " +
        "the error names it (ops[n], 1-based). dry_run true checks and returns the result without saving. " +
        "Effects are named by their name. Returns the set's effects afterwards.",
      inputSchema: z.strictObject({
        path: path("set file inside the work folder"),
        ops: z.array(editOp).min(1).max(200),
        dry_run: z.boolean().optional().describe("true: check only, save nothing (default false)"),
      }),
      annotations: rw,
    },
    guarded(async (args) => {
      args.path = guardPath(workReal, "path", args.path, "file");
      return reply(await runner("edit", args, "headless", t));
    }),
  );

  server.registerTool(
    "bs_check",
    {
      title: "Check a set",
      description:
        "Checks a set file and lists, per effect, its layers, duration, hit stop, camera shake (px in 2D, m in 3D), " +
        "the picked candidate and where its origin goes. Errors name the effect and the option with its allowed range.",
      inputSchema: z.strictObject({ path: path("set file inside the work folder") }),
      annotations: ro,
    },
    guarded(async (args) => {
      args.path = guardPath(workReal, "path", args.path, "file");
      return reply(await runner("check", args, "headless", t));
    }),
  );

  server.registerTool(
    "bs_preview",
    {
      title: "Preview an effect's candidates",
      description:
        "Plays one effect's candidates side by side and returns ONE picture: a row per candidate (number on the left), " +
        "a column per moment (seconds in the header; chosen up to when the effect stops being visible). Also returns per " +
        "candidate: how long it stays visible, the largest share of its picture it covers, hit stop and shake. Needs no " +
        "game project. Give path (+ effect when the set has several) or an inline set. A small Godot window shows for " +
        "a few seconds.",
      inputSchema: z.strictObject({
        path: path("set file inside the work folder").optional(),
        set: inlineSet.optional(),
        effect: z.string().optional().describe("effect name (not needed when the set has one effect)"),
        candidates: z.array(z.number().int().min(1).max(4)).min(1).max(4).optional().describe("which candidates (default: all of the effect's)"),
        background: z
          .union([z.enum(["dark", "bright", "stage"]), z.string().regex(/^#[0-9A-Fa-f]{6}$/)])
          .optional()
          .describe('dark (default), bright, stage (a game-like scene), or in 2D the game\'s background colour like "#20301C"'),
        columns: z.number().int().min(3).max(8).optional().describe("moments to show (default 6)"),
        tile: z.tuple([z.number().int().min(120).max(480), z.number().int().min(80).max(320)]).optional().describe("[width, height] of each picture (default [240, 160])"),
      }),
      annotations: ro,
    },
    guarded(async (args) => {
      if ((args.path === undefined) === (args.set === undefined)) {
        throw new ToolError("INVALID_VALUE", "give either path or set", "path: a set file; set: an inline set object.");
      }
      if (args.path !== undefined) args.path = guardPath(workReal, "path", args.path, "file");
      return reply(await runner("preview", args, "window", t + 60_000));
    }),
  );

  server.registerTool(
    "bs_build",
    {
      title: "Build into a Godot project",
      description:
        "Builds every effect of a set into a folder of a Godot 4 game project: <name>.tscn (the picked candidate), the " +
        "other candidates, shared shaders/textures, environments, a preview scene, README.md (settings the project " +
        "needs, code to spawn each effect, where each origin goes) and burstsmith.json. The folder must be empty or an " +
        "earlier BurstSmith build (only files that build listed are replaced; nothing else is touched). The result " +
        "includes readme_text: the project settings the effects need and the code to spawn them. Open the game in " +
        "Godot afterwards so it imports the new files.",
      inputSchema: z.strictObject({
        path: path("set file inside the work folder"),
        project: path("Godot project folder (holds project.godot) inside the work folder"),
        folder: z.string().max(200).optional().describe('res:// folder for the effects (default "res://fx")'),
      }),
      annotations: { ...rw, destructiveHint: true },
    },
    guarded(async (args) => {
      args.path = guardPath(workReal, "path", args.path, "file");
      const project = guardPath(workReal, "project", args.project, "dir");
      args.project = project;
      const folder = String(args.folder ?? "res://fx");
      if (!FOLDER_RE.test(folder)) throw new ToolError("INVALID_VALUE", "folder must be a res:// folder such as res://fx (letters, digits, _ and -)");
      // the folder itself (or a part of it) must not lead out of the work folder through a link
      guardPath(workReal, "folder", join(project, folder.slice("res://".length)), "any");
      return reply(await runner("build", args, "headless", t));
    }),
  );

  server.registerTool(
    "bs_measure",
    {
      title: "Measure a build",
      description:
        "Plays every effect of a BurstSmith build (bs_build) on dark, bright and busy backgrounds (3D: night and day) " +
        "and writes a report, contact sheets and optional videos into a NEW folder out. Reports per effect: how long " +
        "it is visible, size, peak brightness, frame time it adds, overdraw and warnings (e.g. hard to see on bright " +
        "backgrounds). The game's own code never runs: the build is measured in a private copy. Needs python3 with " +
        "Pillow. A small Godot window shows for a while (about 2-3 s per effect). Returns up to `images` contact sheets.",
      inputSchema: z.strictObject({
        project: path("Godot project folder inside the work folder"),
        folder: z.string().max(200).optional().describe('res:// folder of the build (default "res://fx")'),
        out: path("new folder for the report and pictures (inside the work folder; must not exist)"),
        only: z.array(z.string()).max(64).optional().describe("effect names to measure (default all)"),
        candidates: z.boolean().optional().describe("also measure every candidate, not only the picked ones (2D)"),
        video: z.boolean().optional().describe("also write MP4s (needs ffmpeg)"),
        background: z.string().regex(/^#[0-9A-Fa-f]{6}$/).optional().describe("2D: the game's background colour as the third background"),
        images: z.number().int().min(0).max(12).optional().describe("contact sheets to attach (default 4)"),
      }),
      annotations: rw,
    },
    guarded(async (args) => {
      const project = guardPath(workReal, "project", args.project, "dir");
      const out = guardPath(workReal, "out", args.out, "new");
      const folder = String(args.folder ?? "res://fx");
      if (!FOLDER_RE.test(folder)) throw new ToolError("INVALID_VALUE", "folder must be a res:// folder such as res://fx");
      guardPath(workReal, "folder", join(project, folder.slice("res://".length)), "any");
      const req: MeasureRequest = {
        project,
        folder,
        out,
        candidates: args.candidates === true,
        video: args.video === true,
        only: (args.only as string[] | undefined) ?? [],
        background: (args.background as string | undefined) ?? "",
        images: (args.images as number | undefined) ?? 4,
      };
      const r = await measureFn(req, { godot: config.godot, app: await app.get(), python: config.python });
      return reply(r);
    }),
  );

  server.registerTool(
    "bs_open_in_app",
    {
      title: "Open a set in the BurstSmith app",
      description:
        "Opens a set file in the BurstSmith app (a new window) so the person can see the candidates play, pick, " +
        "fine-tune with sliders and export. Changes made there are saved from the app.",
      inputSchema: z.strictObject({ path: path("set file inside the work folder") }),
      annotations: { ...ro, idempotentHint: false },
    },
    guarded(async (args) => {
      const real = guardPath(workReal, "path", args.path, "file");
      const dir = await app.get();
      launch(config.godot, ["--path", dir, "--", `--open=${real}`]);
      return json({ opened: real, app: dir });
    }),
  );

  return server;
}

/** The reply as text (JSON) plus its pictures as images. */
export function reply(r: Reply): CallToolResult {
  const result = { ...r.result };
  if (typeof result.picture === "string") {
    if (r.pictures.length > 0) result.picture = "attached below as an image";
    else delete result.picture;
  }
  const content: CallToolResult["content"] = [{ type: "text", text: JSON.stringify(result, null, 1) }];
  for (const p of r.pictures) content.push({ type: "image", data: p.data, mimeType: "image/png" });
  return { content };
}

function json(value: unknown): CallToolResult {
  return { content: [{ type: "text", text: JSON.stringify(value, null, 1) }] };
}

export function stripUndefined(value: unknown): unknown {
  if (Array.isArray(value)) return value.map(stripUndefined);
  if (value && typeof value === "object") {
    const out: Record<string, unknown> = {};
    for (const [k, v] of Object.entries(value)) if (v !== undefined) out[k] = stripUndefined(v);
    return out;
  }
  return value;
}

function defaultLaunch(command: string, args: string[]): void {
  const child = spawn(command, args, { detached: true, stdio: "ignore" });
  child.on("error", () => undefined);
  child.unref();
}
