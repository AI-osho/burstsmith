import { spawn } from "node:child_process";
import { mkdtempSync, readdirSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { ToolError } from "./errors.js";

export interface RunResult {
  code: number | null;
  log: string;
  timedOut: boolean;
  spawnError: string;
}

export interface Picture {
  name: string;
  /** base64 PNG */
  data: string;
}

export interface Reply {
  result: Record<string, unknown>;
  pictures: Picture[];
}

/** "headless": cli.gd without a window. "window": tools/preview.gd, which has to draw (a small window shows briefly). */
export type Mode = "headless" | "window";

/** Runs one request in BurstSmith's command mode. Implemented by the real runner and by test fakes. */
export type Runner = (op: string, args: Record<string, unknown>, mode: Mode, timeoutMs: number) => Promise<Reply>;

const MAX_LOG = 64 * 1024;
const MAX_RESULT = 8 * 1024 * 1024;
export const MAX_PICTURE = 16 * 1024 * 1024;

/** Starts a program with a fixed argument list (no shell), keeps the last 64 KB of its output, kills it on timeout. */
export function runProcess(
  command: string,
  argv: string[],
  timeoutMs: number,
  env: NodeJS.ProcessEnv = process.env,
): Promise<RunResult> {
  return new Promise((resolvePromise) => {
    let log = "";
    let timedOut = false;
    let settled = false;
    const keep = (chunk: Buffer) => {
      log += chunk.toString("utf8");
      if (log.length > MAX_LOG) log = log.slice(-MAX_LOG);
    };
    const child = spawn(command, argv, { stdio: ["ignore", "pipe", "pipe"], env });
    child.stdout.on("data", keep);
    child.stderr.on("data", keep);
    const timer = setTimeout(() => {
      timedOut = true;
      child.kill("SIGKILL");
    }, timeoutMs);
    const finish = (code: number | null, spawnError = "") => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      resolvePromise({ code, log, timedOut, spawnError });
    };
    child.on("error", (e) => finish(null, e.message));
    child.on("close", (code) => finish(code));
    // a killed program may leave a grandchild holding the output open: do not wait for it
    child.on("exit", (code) => {
      if (timedOut) finish(code);
    });
  });
}

/** Lines that mean the Godot side failed internally (a result file next to them is not trusted). */
export function scriptErrors(log: string): string[] {
  return log.split("\n").filter((l) => l.includes("SCRIPT ERROR") || l.includes("Parse Error"));
}

/** Remembers the frontmost app before a window run and brings it back afterwards (macOS only). */
export async function withFocusKept<T>(fn: () => Promise<T>): Promise<T> {
  if (process.platform !== "darwin") return fn();
  const front = await runProcess(
    "osascript",
    ["-e", 'tell application "System Events" to get name of first application process whose frontmost is true'],
    5000,
  );
  try {
    return await fn();
  } finally {
    const name = front.code === 0 ? front.log.trim() : "";
    if (name) {
      await runProcess("osascript", ["-e", "on run argv", "-e", "tell application (item 1 of argv) to activate", "-e", "end run", name], 5000);
    }
  }
}

/**
 * The real runner: writes the request to a private temporary folder, runs Godot on the BurstSmith project
 * (`cli.gd` headless, or `tools/preview.gd` in a small window), reads the reply and any pictures, removes the folder.
 */
export function makeRunner(godot: string, workReal: string, appDir: () => Promise<string>): Runner {
  return async (op, args, mode, timeoutMs) => {
    const app = await appDir();
    const dir = mkdtempSync(join(tmpdir(), "burstsmith-mcp-"));
    try {
      const request = join(dir, "request.json");
      const out = join(dir, "reply.json");
      writeFileSync(request, JSON.stringify({ op, args }), { mode: 0o600 });
      const tail = [`--request=${request}`, `--out=${out}`, `--root=${workReal}`, `--scratch=${dir}`];
      const argv =
        mode === "headless"
          ? ["--headless", "--path", app, "-s", "res://cli.gd", "--", ...tail]
          : ["--path", app, "--resolution", "64x64", "--position", "0,0", "--fixed-fps", "60", "--disable-vsync",
             "-s", "res://tools/preview.gd", "--", ...tail];
      const run = () => runProcess(godot, argv, timeoutMs);
      const { code, log, timedOut, spawnError } = mode === "window" ? await withFocusKept(run) : await run();
      if (spawnError) {
        throw new ToolError("GODOT_NOT_FOUND", `Godot could not be started (${spawnError})`, "Call bs_status; pass --godot <path to Godot 4.7> to the server.");
      }
      if (timedOut) {
        throw new ToolError("TIMEOUT", `Godot did not finish within ${Math.round(timeoutMs / 1000)} s`, "Try again with a smaller request; check the set with bs_check first.");
      }
      const errors = scriptErrors(log);
      if (errors.length > 0) {
        throw new ToolError(
          "APP_SCRIPT_ERROR",
          `BurstSmith reported an internal error, so the result is not trusted:\n${errors.slice(0, 6).join("\n")}`,
          "This is a bug in BurstSmith; check the set with bs_check before continuing.",
        );
      }
      let text: string;
      try {
        if (statSync(out).size > MAX_RESULT) throw new Error("too big");
        text = readFileSync(out, "utf8");
      } catch {
        const last = log.trim().split("\n").slice(-6).join("\n");
        throw new ToolError("APP_FAILED", `Godot quit (code ${code}) without a reply${last ? `:\n${last}` : ""}`, "Call bs_status.");
      }
      let reply: { ok?: boolean; result?: Record<string, unknown>; error?: { code?: string; message?: string; hint?: string } };
      try {
        reply = JSON.parse(text);
      } catch {
        throw new ToolError("APP_FAILED", "BurstSmith wrote an unreadable reply");
      }
      if (reply.ok !== true) {
        throw new ToolError(reply.error?.code || "APP_FAILED", reply.error?.message || "the request was refused", reply.error?.hint || "");
      }
      const pictures: Picture[] = [];
      for (const name of readdirSync(dir).sort()) {
        if (!name.endsWith(".png")) continue;
        const p = join(dir, name);
        const st = statSync(p);
        if (!st.isFile() || st.size > MAX_PICTURE) continue;
        pictures.push({ name, data: readFileSync(p).toString("base64") });
      }
      return { result: reply.result ?? {}, pictures };
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  };
}
