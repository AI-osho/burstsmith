// Checks what `npm pack` would publish: the server, the bundled BurstSmith project and the licenses must be there;
// tests, editor caches and dependencies must not. Runs `npm pack --dry-run` (which runs prepack: build + bundle-app).
import { execFileSync } from "node:child_process";

const out = execFileSync("npm", ["pack", "--dry-run", "--json", "--ignore-scripts=false"], { encoding: "utf8", stdio: ["ignore", "pipe", "inherit"] });
const report = JSON.parse(out.slice(out.indexOf("[\n")))[0];
const files = report.files.map((f) => f.path);
const must = [
  "package.json",
  "LICENSE",
  "README.md",
  "README.ja.md",
  "dist/index.js",
  "dist/server.js",
  "godot/project.godot",
  "godot/cli.gd",
  "godot/cli_ops.gd",
  "godot/tools/preview.gd",
  "godot/tools/measure.gd",
  "godot/tools/analyze.py",
  "godot/bin/burstsmith",
  "godot/app/main.tscn",
  "godot/app/fonts/LICENSE.txt",
  "godot/fx/lib/exporter.gd",
  "godot/stage/background.png",
];
const missing = must.filter((m) => !files.includes(m));
const forbidden = files.filter((f) => /(^|\/)(\.godot|node_modules|tests?|__pycache__|\.DS_Store)(\/|$)/.test(f) || f.endsWith(".tgz"));
const big = report.unpackedSize;
console.log(`${files.length} files, ${(big / 1e6).toFixed(1)} MB unpacked`);
if (missing.length || forbidden.length) {
  if (missing.length) console.error(`missing: ${missing.join(", ")}`);
  if (forbidden.length) console.error(`must not ship: ${forbidden.slice(0, 20).join(", ")}`);
  process.exit(1);
}
console.log("package contents OK");
