import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { StdioClientTransport } from "@modelcontextprotocol/sdk/client/stdio.js";
import type { CallToolResult } from "@modelcontextprotocol/sdk/types.js";
import { afterAll, beforeAll, describe, expect, it } from "vitest";
import { tempWork } from "../helpers.js";

// The built server (npm run build) with real Godot 4.7 and the BurstSmith project.
//   E2E_APP=<folder> (default: this repository) runs that project; E2E_APP=bundled runs the copy in ../godot
//   (npm run bundle-app first), prepared in a temporary cache.
const SERVER = fileURLToPath(new URL("../../dist/index.js", import.meta.url));
const REPO = fileURLToPath(new URL("../../../", import.meta.url));
const APP = process.env.E2E_APP ?? REPO;

let client: Client;
let work = "";
let cache = "";

async function call(name: string, args: Record<string, unknown>): Promise<{ data: Record<string, unknown>; images: number }> {
  const r = (await client.callTool({ name, arguments: args }, undefined, { timeout: 900_000 })) as CallToolResult;
  const first = r.content[0];
  const textOut = first && first.type === "text" ? first.text : "";
  if (r.isError) throw new Error(`${name}: ${textOut}`);
  return { data: JSON.parse(textOut) as Record<string, unknown>, images: r.content.filter((c) => c.type === "image").length };
}

beforeAll(async () => {
  expect(existsSync(SERVER), "run npm run build first").toBe(true);
  const t = tempWork();
  work = t.work;
  cache = join(t.base, "cache");
  const args = [SERVER, "--work", work];
  if (APP !== "bundled") args.push("--app", APP);
  client = new Client({ name: "e2e", version: "1.0.0" });
  await client.connect(
    new StdioClientTransport({ command: process.execPath, args, env: { ...process.env, BURSTSMITH_CACHE: cache } as Record<string, string>, stderr: "ignore" }),
  );
}, 30_000);

afterAll(async () => {
  await client?.close();
});

describe(`a set from nothing to a built and measured game folder (${APP === "bundled" ? "bundled app" : "app folder"})`, () => {
  it("status: Godot 4.7 is there", async () => {
    const s = (await call("bs_status", {})).data;
    expect((s.godot as { ok: boolean }).ok, JSON.stringify(s)).toBe(true);
    expect(s.work_folder).toBe(work);
  });

  it("info lists the fourteen kinds", async () => {
    const started = Date.now();
    const info = (await call("bs_info", {})).data;
    expect((info.kinds as unknown[]).length).toBe(14);
    if (APP === "bundled") {
      expect(existsSync(join(cache, JSON.parse(readFileSync(join(REPO, "mcp", "package.json"), "utf8")).version, ".burstsmith-ready"))).toBe(true);
      console.log(`first call with preparation: ${((Date.now() - started) / 1000).toFixed(1)} s`);
    }
  }, 900_000);

  it("makes, edits, checks, previews, builds and measures", async () => {
    const set = join(work, "fx.json");
    await call("bs_new_set", { path: set, preset: "volt", name: "Test game" });
    const edited = (
      await call("bs_edit", {
        path: set,
        ops: [
          { op: "add_effect", kind: "heal", values: { candidates: 2 } },
          { op: "add_effect", kind: "muzzle", name: "shot", values: { direction_deg: 180, strength: "heavy" } },
          { op: "add_effect", kind: "slam" },
          { op: "set_style", values: { size: 1.2 } },
        ],
      })
    ).data;
    expect(((edited.set as { effects: unknown[] }).effects).length).toBe(3);
    const bad = (await client.callTool({ name: "bs_edit", arguments: { path: set, ops: [{ op: "set", effect: "shot", values: { direction_deg: 900 } }] } })) as CallToolResult;
    expect(bad.isError).toBe(true);
    const check = (await call("bs_check", { path: set })).data;
    expect((check.effects as Array<{ hitstop: number }>)[2]?.hitstop).toBeGreaterThan(0);

    const prev = await call("bs_preview", { path: set, effect: "heal", background: "#20301C" });
    expect(prev.images).toBe(1);
    const facts = prev.data.candidates as Array<{ visible_until_s: number; peak_cover: number }>;
    expect(facts).toHaveLength(2);
    for (const f of facts) {
      expect(f.visible_until_s).toBeGreaterThan(0.5);
      expect(f.peak_cover).toBeGreaterThan(0.02);
    }
    await call("bs_edit", { path: set, ops: [{ op: "pick", effect: "heal", candidate: 2 }] });

    const game = join(work, "game");
    mkdirSync(game);
    writeFileSync(join(game, "project.godot"), 'config_version=5\n\n[application]\nconfig/name="Game"\n');
    const built = (await call("bs_build", { path: set, project: game })).data;
    expect(existsSync(join(game, "fx", "heal.tscn"))).toBe(true);
    expect(existsSync(String(built.readme))).toBe(true);
    expect(String(built.readme_text)).toContain("instantiate()");
    expect(readFileSync(join(game, "fx", "burstsmith.json"), "utf8")).toContain('"pick": 2');

    const m = await call("bs_measure", { project: game, out: join(work, "measure"), only: ["heal", "slam"], images: 2 });
    expect(m.images).toBe(2);
    expect(existsSync(join(work, "measure", "report.md"))).toBe(true);
  }, 900_000);

  it("previews a 3D effect from an inline set, then builds and measures a 3D set", async () => {
    const prev = await call("bs_preview", {
      set: { style: { preset: "arcane", target: "3d" }, effects: [{ name: "c", kind: "charge", candidates: 1 }] },
      columns: 4,
    });
    expect(prev.images).toBe(1);
    expect(prev.data.target).toBe("3d");
    const set3d = join(work, "fx3d.json");
    await call("bs_new_set", { path: set3d, preset: "holy", target: "3d" });
    await call("bs_edit", { path: set3d, ops: [{ op: "add_effect", kind: "levelup", values: { candidates: 1 } }] });
    const game3d = join(work, "game3d");
    mkdirSync(game3d);
    writeFileSync(join(game3d, "project.godot"), 'config_version=5\n\n[application]\nconfig/name="Game 3D"\n');
    await call("bs_build", { path: set3d, project: game3d });
    const refused = (await client.callTool(
      { name: "bs_measure", arguments: { project: game3d, out: join(work, "m3d_bad"), background: "#203040" } },
      undefined,
      { timeout: 900_000 },
    )) as CallToolResult;
    expect(refused.isError).toBe(true);
    const m = await call("bs_measure", { project: game3d, out: join(work, "m3d"), images: 1 });
    expect(m.images).toBe(1);
    expect(existsSync(join(work, "m3d", "report.md"))).toBe(true);
  }, 900_000);
});
