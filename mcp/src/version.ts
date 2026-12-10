import { readFileSync } from "node:fs";

/** Server version, read from package.json (works from src/ and dist/). */
export const SERVER_VERSION: string = (
  JSON.parse(readFileSync(new URL("../package.json", import.meta.url), "utf8")) as { version: string }
).version;

/** The Godot version BurstSmith is made for (major.minor). */
export const GODOT_SERIES = "4.7";
