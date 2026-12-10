import { mkdirSync, symlinkSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import type { CallToolResult } from "@modelcontextprotocol/sdk/types.js";
import { describe, expect, it } from "vitest";
import { INSTRUCTIONS } from "../src/server.js";
import { SERVER_VERSION } from "../src/version.js";
import { body, connect, PNG_1PX, tempWork, text } from "./helpers.js";

const TOOLS = [
  "bs_status",
  "bs_info",
  "bs_new_set",
  "bs_edit",
  "bs_check",
  "bs_preview",
  "bs_build",
  "bs_measure",
  "bs_open_in_app",
];

describe("tool list", () => {
  it("lists the nine tools with descriptions, strict object schemas and annotations", async () => {
    const { work } = tempWork();
    const { client } = await connect({ work });
    const { tools } = await client.listTools();
    expect(tools.map((t) => t.name).sort()).toEqual([...TOOLS].sort());
    for (const t of tools) {
      expect(t.description?.length ?? 0, t.name).toBeGreaterThan(60);
      expect(t.inputSchema.type, t.name).toBe("object");
      expect(t.inputSchema.additionalProperties, `${t.name} refuses unknown keys`).toBe(false);
      expect(t.annotations?.openWorldHint, t.name).toBe(false);
    }
    expect(INSTRUCTIONS).toContain("bs_preview");
  });

  it("types option values so clients send numbers as numbers", async () => {
    const { work } = tempWork();
    const { client } = await connect({ work });
    const edit = (await client.listTools()).tools.find((t) => t.name === "bs_edit");
    expect(JSON.stringify(edit?.inputSchema)).toContain('"type":"number"');
  });
});

describe("paths and arguments are checked before Godot runs", () => {
  it("refuses unknown arguments", async () => {
    const { work } = tempWork();
    writeFileSync(join(work, "fx.json"), "{}");
    const { client, calls } = await connect({ work });
    const r = (await client.callTool({ name: "bs_check", arguments: { path: join(work, "fx.json"), pth: "x" } })) as CallToolResult;
    expect(r.isError).toBe(true);
    expect(calls).toHaveLength(0);
  });

  it("refuses paths outside the work folder, also through a link", async () => {
    const { work, base } = tempWork();
    mkdirSync(join(base, "outside"));
    writeFileSync(join(base, "outside", "fx.json"), "{}");
    symlinkSync(join(base, "outside"), join(work, "link"));
    const { client, calls } = await connect({ work });
    for (const p of [join(base, "outside", "fx.json"), join(work, "link", "fx.json"), join(work, "..", "outside", "fx.json"), "fx.json"]) {
      const r = (await client.callTool({ name: "bs_check", arguments: { path: p } })) as CallToolResult;
      expect(r.isError, p).toBe(true);
      expect(text(r)).toMatch(/PATH_(OUTSIDE|INVALID)/);
    }
    expect(calls).toHaveLength(0);
  });

  it("refuses a build or measure folder that leads out through a link", async () => {
    const { work, base } = tempWork();
    mkdirSync(join(base, "elsewhere"));
    mkdirSync(join(work, "game"));
    writeFileSync(join(work, "game", "project.godot"), "");
    writeFileSync(join(work, "fx.json"), "{}");
    symlinkSync(join(base, "elsewhere"), join(work, "game", "fx"));
    const { client, calls, measured } = await connect({ work });
    const b = (await client.callTool({ name: "bs_build", arguments: { path: join(work, "fx.json"), project: join(work, "game") } })) as CallToolResult;
    expect(text(b)).toContain("PATH_OUTSIDE");
    const m = (await client.callTool({ name: "bs_measure", arguments: { project: join(work, "game"), out: join(work, "m") } })) as CallToolResult;
    expect(text(m)).toContain("PATH_OUTSIDE");
    for (const folder of ["res://../x", "res://.godot", "res://fx/../..", "fx"]) {
      const r = (await client.callTool({ name: "bs_build", arguments: { path: join(work, "fx.json"), project: join(work, "game"), folder } })) as CallToolResult;
      expect(r.isError, folder).toBe(true);
    }
    expect(calls).toHaveLength(0);
    expect(measured).toHaveLength(0);
  });

  it("refuses every spelling of a path outside the work folder (generated)", async () => {
    const { work, base } = tempWork();
    mkdirSync(join(base, "secret"));
    writeFileSync(join(base, "secret", "fx.json"), "{}");
    writeFileSync(join(work, "fx.json"), "{}");
    const { client, calls } = await connect({ work });
    // positive control: spellings of a file inside are accepted
    for (const p of [join(work, "fx.json"), `${work}//fx.json`, `${work}/./fx.json`]) {
      const r = (await client.callTool({ name: "bs_check", arguments: { path: p } })) as CallToolResult;
      expect(r.isError, p).toBeFalsy();
    }
    const n0 = calls.length;
    let seed = 7;
    const rnd = () => (seed = (seed * 48271) % 2147483647) / 2147483647;
    const flip = (s: string) => [...s].map((c) => (rnd() < 0.5 ? c.toUpperCase() : c.toLowerCase())).join("");
    for (let i = 0; i < 40; i++) {
      const variants = [
        join(base, flip("secret"), "fx.json"),
        `${work}/..//${flip("secret")}/fx.json`,
        `${work}/./../secret/./fx.json`,
        `${flip(work)}/../secret/fx.json`,
      ];
      for (const p of variants) {
        const r = (await client.callTool({ name: "bs_check", arguments: { path: p } })) as CallToolResult;
        expect(r.isError, p).toBe(true);
      }
    }
    expect(calls.length).toBe(n0);
  });

  it("never overwrites: bs_new_set needs a new path, bs_measure a new folder", async () => {
    const { work } = tempWork();
    writeFileSync(join(work, "fx.json"), "{}");
    mkdirSync(join(work, "game"));
    const { client, calls, measured } = await connect({ work });
    const r1 = (await client.callTool({ name: "bs_new_set", arguments: { path: join(work, "fx.json") } })) as CallToolResult;
    expect(text(r1)).toContain("ALREADY_EXISTS");
    const r2 = (await client.callTool({ name: "bs_measure", arguments: { project: join(work, "game"), out: join(work, "game") } })) as CallToolResult;
    expect(text(r2)).toContain("ALREADY_EXISTS");
    expect(calls).toHaveLength(0);
    expect(measured).toHaveLength(0);
  });

  it("checks the edit operations' shape", async () => {
    const { work } = tempWork();
    writeFileSync(join(work, "fx.json"), "{}");
    const { client, calls } = await connect({ work });
    for (const op of [{ op: "set", effect: "a" }, { op: "explode" }, { op: "add_effect", kind: "laser" }, { op: "pick", effect: "a", candidate: 7 }]) {
      const r = (await client.callTool({ name: "bs_edit", arguments: { path: join(work, "fx.json"), ops: [op] } })) as CallToolResult;
      expect(r.isError, JSON.stringify(op)).toBe(true);
    }
    expect(calls).toHaveLength(0);
  });
});

describe("requests reach BurstSmith", () => {
  it("forwards edits with the real path, headless", async () => {
    const { work } = tempWork();
    writeFileSync(join(work, "fx.json"), "{}");
    const { client, calls } = await connect({ work, reply: () => ({ result: { saved: true }, pictures: [] }) });
    const ops = [{ op: "add_effect", kind: "heal", values: { strength: "heavy", candidates: 4 } }, { op: "pick", effect: "heal", candidate: 2 }];
    const b = body(await client.callTool({ name: "bs_edit", arguments: { path: join(work, "fx.json"), ops, dry_run: true } }));
    expect(b.saved).toBe(true);
    expect(calls[0]).toMatchObject({ op: "edit", mode: "headless", args: { path: join(work, "fx.json"), ops, dry_run: true } });
  });

  it("previews in a window and attaches the picture", async () => {
    const { work } = tempWork();
    writeFileSync(join(work, "fx.json"), "{}");
    const { client, calls } = await connect({
      work,
      reply: () => ({ result: { picture: "preview.png", candidates: [] }, pictures: [{ name: "preview.png", data: PNG_1PX }] }),
    });
    const both = (await client.callTool({ name: "bs_preview", arguments: {} })) as CallToolResult;
    expect(both.isError).toBe(true);
    const r = (await client.callTool({ name: "bs_preview", arguments: { path: join(work, "fx.json"), effect: "zap" } })) as CallToolResult;
    expect(r.isError).toBeFalsy();
    expect(r.content.filter((c) => c.type === "image")).toHaveLength(1);
    expect(JSON.parse(text(r)).picture).toBe("attached below as an image");
    expect(calls[0]?.mode).toBe("window");
    expect(calls[0]?.timeoutMs).toBeGreaterThan(180_000);
    const inline = (await client.callTool({
      name: "bs_preview",
      arguments: { set: { style: { preset: "volt" }, effects: [{ name: "zap", kind: "hit", strength: 3 }] } },
    })) as CallToolResult;
    expect(inline.isError).toBeFalsy();
    expect(calls[1]?.args.set).toBeDefined();
  });

  it("passes BurstSmith's refusals on with their code and hint", async () => {
    const { work } = tempWork();
    writeFileSync(join(work, "fx.json"), "{}");
    mkdirSync(join(work, "game"));
    const { ToolError } = await import("../src/errors.js");
    const { client } = await connect({
      work,
      reply: () => {
        throw new ToolError("BUILD_REFUSED", "the folder holds other files", "Build into an empty folder.");
      },
    });
    const r = (await client.callTool({ name: "bs_build", arguments: { path: join(work, "fx.json"), project: join(work, "game") } })) as CallToolResult;
    expect(r.isError).toBe(true);
    expect(text(r)).toBe("Error BUILD_REFUSED: the folder holds other files\nHint: Build into an empty folder.");
  });

  it("measures into a new folder and attaches the sheets", async () => {
    const { work } = tempWork();
    mkdirSync(join(work, "game"));
    const { client, measured } = await connect({
      work,
      measure: async () => ({ result: { report: "r.md" }, pictures: [{ name: "a.png", data: PNG_1PX }, { name: "b.png", data: PNG_1PX }] }),
    });
    const bad = (await client.callTool({ name: "bs_measure", arguments: { project: join(work, "game"), out: join(work, "m"), folder: "res://../x" } })) as CallToolResult;
    expect(bad.isError).toBe(true);
    const r = (await client.callTool({
      name: "bs_measure",
      arguments: { project: join(work, "game"), out: join(work, "m"), only: ["boom"], images: 2 },
    })) as CallToolResult;
    expect(r.isError).toBeFalsy();
    expect(r.content.filter((c) => c.type === "image")).toHaveLength(2);
    expect(measured[0]).toMatchObject({ project: join(work, "game"), out: join(work, "m"), folder: "res://fx", only: ["boom"], images: 2 });
  });

  it("opens a set in the app with Godot", async () => {
    const { work } = tempWork();
    writeFileSync(join(work, "fx.json"), "{}");
    const launched: string[][] = [];
    const { client } = await connect({ work, launch: (c, a) => launched.push([c, ...a]) });
    body(await client.callTool({ name: "bs_open_in_app", arguments: { path: join(work, "fx.json") } }));
    expect(launched[0]).toEqual(["/fake/godot", "--path", "/fake/burstsmith", "--", `--open=${join(work, "fx.json")}`]);
  });
});

describe("status", () => {
  it("reports versions and the work folder", async () => {
    const { work } = tempWork();
    const { client } = await connect({ work });
    const s = body(await client.callTool({ name: "bs_status", arguments: {} }));
    expect(s.server_version).toBe(SERVER_VERSION);
    expect(s.work_folder).toBe(work);
    expect(s.godot).toMatchObject({ ok: true, version: "4.7.2.stable.official.ed1daf0bf" });
    expect(s.warnings).toEqual([]);
  });

  it("warns when Godot or Pillow is missing", async () => {
    const { work } = tempWork();
    const { client } = await connect({
      work,
      run: (command) => (command.endsWith("godot") ? { code: null, log: "", timedOut: false, spawnError: "ENOENT" } : { code: 1, log: "ModuleNotFoundError", timedOut: false, spawnError: "" }),
    });
    const s = body(await client.callTool({ name: "bs_status", arguments: {} }));
    const w = (s.warnings as string[]).join("\n");
    expect(w).toContain("Godot not found");
    expect(w).toContain("Pillow");
  });
});
