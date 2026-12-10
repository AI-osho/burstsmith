#!/usr/bin/env node
import { mkdirSync, realpathSync } from "node:fs";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import { AppHolder } from "./app.js";
import { parseConfig, USAGE } from "./config.js";
import { makeRunner } from "./runner.js";
import { createServer } from "./server.js";
import { SERVER_VERSION } from "./version.js";

async function main(): Promise<void> {
  const argv = process.argv.slice(2);
  if (argv.includes("--help") || argv.includes("-h")) {
    process.stderr.write(`${USAGE}\n`);
    return;
  }
  if (argv.includes("--version")) {
    process.stderr.write(`${SERVER_VERSION}\n`);
    return;
  }
  const config = parseConfig(argv);
  mkdirSync(config.work, { recursive: true });
  const workReal = realpathSync(config.work);
  const app = new AppHolder(config);
  const server = createServer({ config, workReal, runner: makeRunner(config.godot, workReal, () => app.get()), app });
  await server.connect(new StdioServerTransport());
  process.stderr.write(`burstsmith-mcp ${SERVER_VERSION}: work folder ${workReal}, Godot ${config.godot}\n`);
}

main().catch((e: unknown) => {
  process.stderr.write(`burstsmith-mcp: ${e instanceof Error ? e.message : String(e)}\n`);
  process.exit(1);
});
