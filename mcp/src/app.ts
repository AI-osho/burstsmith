import { cpSync, existsSync, mkdirSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join } from "node:path";
import { bundledApp, type Config } from "./config.js";
import { ToolError } from "./errors.js";
import { runProcess, type RunResult } from "./runner.js";
import { SERVER_VERSION } from "./version.js";

/** Where prepared copies of the bundled BurstSmith project live. */
export function cacheRoot(env: NodeJS.ProcessEnv = process.env): string {
  if (env.BURSTSMITH_CACHE) return env.BURSTSMITH_CACHE;
  if (process.platform === "darwin") return join(homedir(), "Library", "Caches", "burstsmith-mcp");
  return join(env.XDG_CACHE_HOME || join(homedir(), ".cache"), "burstsmith-mcp");
}

export type ProcessRunner = (command: string, argv: string[], timeoutMs: number) => Promise<RunResult>;

/** Provides the BurstSmith project folder to run (AppHolder; fakes in tests). */
export interface AppSource {
  describe(): { path: string; mode: "folder" | "bundled"; prepared: boolean };
  get(): Promise<string>;
}

/**
 * The BurstSmith project to run. With --app it is that folder. Otherwise the project bundled in this package is
 * copied once into the user's cache (the package folder may be read-only) and imported there by Godot, which takes
 * up to a minute the first time.
 */
export class AppHolder implements AppSource {
  private ready: Promise<string> | null = null;

  constructor(
    private readonly config: Config,
    private readonly run: ProcessRunner = runProcess,
    private readonly source: string = bundledApp(),
    private readonly cache: string = join(cacheRoot(), SERVER_VERSION),
  ) {}

  /** Folder of the project and how it is provided. */
  describe(): { path: string; mode: "folder" | "bundled"; prepared: boolean } {
    if (this.config.app) return { path: this.config.app, mode: "folder", prepared: existsSync(join(this.config.app, "project.godot")) };
    return { path: this.cache, mode: "bundled", prepared: existsSync(this.marker()) };
  }

  get(): Promise<string> {
    if (this.config.app) {
      if (!existsSync(join(this.config.app, "project.godot"))) {
        return Promise.reject(new ToolError("APP_NOT_FOUND", `no BurstSmith project at ${this.config.app}`, "Fix --app, or leave it out to use the bundled copy."));
      }
      return Promise.resolve(this.config.app);
    }
    if (!this.ready) {
      const attempt = this.prepare();
      this.ready = attempt;
      attempt.then(undefined, () => {
        if (this.ready === attempt) this.ready = null;
      });
    }
    return this.ready;
  }

  private marker(): string {
    return join(this.cache, ".burstsmith-ready");
  }

  private async prepare(): Promise<string> {
    if (existsSync(this.marker())) return this.cache;
    if (!existsSync(join(this.source, "project.godot"))) {
      throw new ToolError("APP_NOT_FOUND", `the bundled BurstSmith project is missing (${this.source})`, "Reinstall the package, or pass --app <BurstSmith folder>.");
    }
    const tmp = `${this.cache}.tmp-${process.pid}`;
    rmSync(tmp, { recursive: true, force: true });
    mkdirSync(dirname(tmp), { recursive: true });
    cpSync(this.source, tmp, { recursive: true });
    const r = await this.run(this.config.godot, ["--headless", "--path", tmp, "--import"], 600_000);
    if (r.spawnError) {
      rmSync(tmp, { recursive: true, force: true });
      throw new ToolError("GODOT_NOT_FOUND", `Godot could not be started (${r.spawnError})`, "Install Godot 4.7 or pass --godot <path>; see bs_status.");
    }
    if (r.timedOut || !existsSync(join(tmp, ".godot"))) {
      rmSync(tmp, { recursive: true, force: true });
      throw new ToolError("APP_PREPARE_FAILED", "Godot could not import the BurstSmith project", r.log.trim().split("\n").slice(-4).join("\n"));
    }
    rmSync(this.cache, { recursive: true, force: true });
    renameSync(tmp, this.cache);
    writeFileSync(this.marker(), `${SERVER_VERSION}\n`);
    return this.cache;
  }
}
