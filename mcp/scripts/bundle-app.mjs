// Copies the BurstSmith Godot project (the parts the MCP server runs) into ./godot for the npm package.
// Runs at `npm pack` / `npm publish` (prepack). The source is the repository root (one folder up).
import { cpSync, existsSync, rmSync } from "node:fs";
import { basename, join } from "node:path";
import { fileURLToPath } from "node:url";

const repo = fileURLToPath(new URL("../../", import.meta.url));
const dest = fileURLToPath(new URL("../godot/", import.meta.url));

const INCLUDE = [
  "project.godot",
  "cli.gd",
  "cli.gd.uid",
  "cli_ops.gd",
  "cli_ops.gd.uid",
  "app",
  "fx",
  "stage",
  "bin/burstsmith",
  "tools/preview.gd",
  "tools/preview.gd.uid",
  "tools/measure.gd",
  "tools/measure.gd.uid",
  "tools/measure3d.gd",
  "tools/measure3d.gd.uid",
  "tools/analyze.py",
  "tools/analyze3d.py",
];
const SKIP = new Set([".godot", "__pycache__", ".DS_Store"]);

rmSync(dest, { recursive: true, force: true });
for (const item of INCLUDE) {
  const from = join(repo, item);
  if (!existsSync(from)) throw new Error(`bundle-app: missing ${item}`);
  cpSync(from, join(dest, item), {
    recursive: true,
    filter: (p) => !SKIP.has(basename(p)) && !p.endsWith(".tmp"),
  });
}
process.stderr.write(`bundle-app: copied ${INCLUDE.length} items into ${dest}\n`);
