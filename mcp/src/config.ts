import { accessSync, constants, existsSync } from "node:fs";
import { homedir } from "node:os";
import { delimiter, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

export interface Config {
  /** Folder the AI may read and write (absolute, may not exist yet). */
  work: string;
  /** BurstSmith Godot project to run: a folder given with --app, or "" for the copy bundled in this package. */
  app: string;
  /** The Godot 4.7 executable. */
  godot: string;
  /** Where the Godot path came from (for bs_status). */
  godotFrom: string;
  /** Seconds one ordinary call may take. */
  timeoutSeconds: number;
  /** python3 for bs_measure's analysis ("" = search PATH and the usual places for one with Pillow). */
  python: string;
}

export const USAGE = `burstsmith-mcp — MCP server for BurstSmith (effects for Godot 4 games)

Usage: burstsmith-mcp [--work <folder>] [--godot <path>] [--app <folder>] [--timeout <seconds>] [--python <path>]

  --work     Folder the AI may read and write: set files, the Godot game projects it builds into, measure output
             (default ~/burstsmith-work; created if missing). Put your game projects inside it.
  --godot    Godot 4.7 executable (default: $BURSTSMITH_GODOT, then godot on PATH, then
             /Applications/Godot.app/Contents/MacOS/Godot).
  --app      A BurstSmith project folder to run instead of the copy in this package (for development).
  --timeout  Seconds one call may take (default 180; measuring adds its own time).
  --python   python3 with Pillow for bs_measure (default: $BURSTSMITH_PYTHON, then the first python3 with Pillow on
             PATH, in /opt/homebrew/bin, /usr/local/bin or the python.org install).

Environment: BURSTSMITH_WORK, BURSTSMITH_GODOT, BURSTSMITH_APP, BURSTSMITH_PYTHON, BURSTSMITH_CACHE (where the bundled project is
prepared; default ~/Library/Caches/burstsmith-mcp on macOS, ~/.cache/burstsmith-mcp elsewhere).`;

export function expandHome(p: string): string {
  return p === "~" ? homedir() : p.startsWith("~/") ? join(homedir(), p.slice(2)) : p;
}

/** The bundled BurstSmith project inside this package (copied there at pack time). */
export function bundledApp(): string {
  return fileURLToPath(new URL("../godot", import.meta.url));
}

export function executable(p: string): boolean {
  try {
    accessSync(p, constants.X_OK);
    return true;
  } catch {
    return false;
  }
}

/** Finds Godot: the explicit value, $BURSTSMITH_GODOT, `godot` on PATH, then the usual macOS app location. */
export function findGodot(explicit: string | undefined, env: NodeJS.ProcessEnv): { path: string; from: string } {
  if (explicit) return { path: expandHome(explicit), from: "--godot" };
  if (env.BURSTSMITH_GODOT) return { path: expandHome(env.BURSTSMITH_GODOT), from: "BURSTSMITH_GODOT" };
  for (const dir of (env.PATH ?? "").split(delimiter)) {
    if (!dir) continue;
    for (const name of ["godot", "godot4"]) {
      const p = join(dir, name);
      if (executable(p)) return { path: p, from: "PATH" };
    }
  }
  const mac = "/Applications/Godot.app/Contents/MacOS/Godot";
  if (existsSync(mac)) return { path: mac, from: "/Applications" };
  return { path: "godot", from: "not found" };
}

/** Parses command-line options and environment. Throws Error with a readable message. */
export function parseConfig(argv: string[], env: NodeJS.ProcessEnv = process.env): Config {
  let work = env.BURSTSMITH_WORK || "~/burstsmith-work";
  let app = env.BURSTSMITH_APP || "";
  let godot: string | undefined;
  let python = env.BURSTSMITH_PYTHON || "";
  let timeout = 180;
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    const value = (): string => {
      const v = argv[++i];
      if (v === undefined || v.startsWith("--")) throw new Error(`${a} needs a value`);
      return v;
    };
    switch (a) {
      case "--work":
        work = value();
        break;
      case "--app":
        app = value();
        break;
      case "--godot":
        godot = value();
        break;
      case "--python":
        python = value();
        break;
      case "--timeout": {
        timeout = Number(value());
        if (!Number.isFinite(timeout) || timeout < 10 || timeout > 3600) throw new Error("--timeout must be 10-3600 seconds");
        break;
      }
      default:
        throw new Error(`unknown option ${a}\n\n${USAGE}`);
    }
  }
  const g = findGodot(godot, env);
  return {
    work: resolve(expandHome(work)),
    app: app ? resolve(expandHome(app)) : "",
    godot: g.path,
    godotFrom: g.from,
    timeoutSeconds: timeout,
    python: python ? resolve(expandHome(python)) : "",
  };
}
