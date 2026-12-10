import { mkdirSync, mkdtempSync, realpathSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { Client } from "@modelcontextprotocol/sdk/client/index.js";
import { InMemoryTransport } from "@modelcontextprotocol/sdk/inMemory.js";
import type { CallToolResult } from "@modelcontextprotocol/sdk/types.js";
import type { AppSource } from "../src/app.js";
import { parseConfig, type Config } from "../src/config.js";
import type { MeasureRequest } from "../src/measure.js";
import type { Mode, Reply, RunResult, Runner } from "../src/runner.js";
import { createServer } from "../src/server.js";

export interface Call {
  op: string;
  args: Record<string, unknown>;
  mode: Mode;
  timeoutMs: number;
}

/** A temporary work folder (real path). */
export function tempWork(): { work: string; base: string } {
  const base = realpathSync(mkdtempSync(join(tmpdir(), "bsmcp-test-")));
  const work = join(base, "work");
  mkdirSync(work);
  return { work, base };
}

export const fakeApp = (path = "/fake/burstsmith"): AppSource => ({
  describe: () => ({ path, mode: "folder", prepared: true }),
  get: async () => path,
});

export async function connect(options: {
  work: string;
  config?: Config;
  reply?: (call: Call) => Reply | Promise<Reply>;
  launch?: (command: string, args: string[]) => void;
  measure?: (req: MeasureRequest) => Promise<Reply>;
  run?: (command: string, argv: string[]) => RunResult;
}): Promise<{ client: Client; calls: Call[]; measured: MeasureRequest[] }> {
  const calls: Call[] = [];
  const measured: MeasureRequest[] = [];
  const config = options.config ?? parseConfig(["--work", options.work, "--godot", "/fake/godot"], {});
  const runner: Runner = async (op, args, mode, timeoutMs) => {
    const call = { op, args, mode, timeoutMs };
    calls.push(call);
    return options.reply ? options.reply(call) : { result: { ok_from_fake: true }, pictures: [] };
  };
  const server = createServer({
    config,
    workReal: options.work,
    runner,
    app: fakeApp(),
    launch: options.launch,
    measureFn: async (req) => {
      measured.push(req);
      return options.measure ? options.measure(req) : { result: { measured: true }, pictures: [] };
    },
    run: async (command, argv) =>
      options.run ? options.run(command, argv) : { code: 0, log: command.endsWith("godot") ? "4.7.2.stable.official.ed1daf0bf\n" : "12.3.0\n", timedOut: false, spawnError: "" },
  });
  const [clientSide, serverSide] = InMemoryTransport.createLinkedPair();
  await server.connect(serverSide);
  const client = new Client({ name: "test", version: "1.0.0" });
  await client.connect(clientSide);
  return { client, calls, measured };
}

export function text(result: unknown): string {
  const r = result as CallToolResult;
  const first = r.content[0];
  return first && first.type === "text" ? first.text : "";
}

export function body(result: unknown): Record<string, unknown> {
  const r = result as CallToolResult;
  if (r.isError) throw new Error(`tool error: ${text(r)}`);
  return JSON.parse(text(r)) as Record<string, unknown>;
}

export const PNG_1PX =
  "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==";
