import { chmodSync, existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";
import { AppHolder } from "../src/app.js";
import { findGodot, parseConfig } from "../src/config.js";
import { pythonCandidates, pythonStatus } from "../src/measure.js";
import { makeRunner } from "../src/runner.js";
import { SERVER_VERSION } from "../src/version.js";
import { tempWork } from "./helpers.js";

describe("config", () => {
  it("has safe defaults and checks values", () => {
    const c = parseConfig(["--godot", "/x/godot"], {});
    expect(c.work.endsWith("burstsmith-work")).toBe(true);
    expect(c.app).toBe("");
    expect(c.timeoutSeconds).toBe(180);
    expect(() => parseConfig(["--timeout", "2"], {})).toThrow(/10-3600/);
    expect(() => parseConfig(["--colour", "red"], {})).toThrow(/unknown option/);
  });

  it("finds Godot: explicit, then BURSTSMITH_GODOT, then PATH", () => {
    const { base } = tempWork();
    const bin = join(base, "bin");
    mkdirSync(bin);
    writeFileSync(join(bin, "godot"), "#!/bin/sh\n");
    chmodSync(join(bin, "godot"), 0o755);
    expect(findGodot("/a/godot", { BURSTSMITH_GODOT: "/b/godot", PATH: bin })).toEqual({ path: "/a/godot", from: "--godot" });
    expect(findGodot(undefined, { BURSTSMITH_GODOT: "/b/godot", PATH: bin })).toEqual({ path: "/b/godot", from: "BURSTSMITH_GODOT" });
    expect(findGodot(undefined, { PATH: bin })).toEqual({ path: join(bin, "godot"), from: "PATH" });
  });
});

/** A stand-in for Godot: a shell script that answers like cli.gd / preview.gd would. */
function fakeGodot(dir: string, behaviour: "ok" | "refuse" | "script-error" | "silent"): string {
  const p = join(dir, `fake-godot-${behaviour}`);
  const script = {
    ok: `out=""; scratch=""; for a in "$@"; do case "$a" in --out=*) out="\${a#--out=}";; --scratch=*) scratch="\${a#--scratch=}";; esac; done
printf '{"ok":true,"result":{"args":"%s","picture":"preview.png"}}' "$*" > "$out"
printf 'PNG' > "$scratch/preview.png"`,
    refuse: `for a in "$@"; do case "$a" in --out=*) out="\${a#--out=}";; esac; done
printf '{"ok":false,"error":{"code":"INVALID_SET","message":"effects[0]: bad","hint":"fix it"}}' > "$out"`,
    "script-error": `for a in "$@"; do case "$a" in --out=*) out="\${a#--out=}";; esac; done
echo "SCRIPT ERROR: Invalid access"; printf '{"ok":true,"result":{}}' > "$out"`,
    silent: "exec sleep 5",
  }[behaviour];
  writeFileSync(p, `#!/bin/sh\n${script}\n`);
  chmodSync(p, 0o755);
  return p;
}

describe("python for measuring", () => {
  it("looks on PATH first, then the usual places, and takes the first with Pillow", async () => {
    const { base } = tempWork();
    for (const d of ["a", "b"]) {
      mkdirSync(join(base, d));
      writeFileSync(join(base, d, "python3"), "#!/bin/sh\n");
      chmodSync(join(base, d, "python3"), 0o755);
    }
    const env = { PATH: [join(base, "a"), join(base, "nothing"), join(base, "b")].join(":") };
    const c = pythonCandidates("", env);
    expect(c.slice(0, 2)).toEqual([join(base, "a", "python3"), join(base, "b", "python3")]);
    expect(pythonCandidates("/x/python3", env)).toEqual(["/x/python3"]);
    const s = await pythonStatus(
      async (p) => (p === join(base, "b", "python3") ? { code: 0, log: "12.3.0\n", timedOut: false, spawnError: "" } : { code: 1, log: "No module named PIL", timedOut: false, spawnError: "" }),
      "",
      env,
    );
    expect(s).toEqual({ found: true, pillow: "12.3.0", path: join(base, "b", "python3") });
  });
});

describe("runner", () => {
  it("runs cli.gd headless and preview.gd in a window, with the request files", async () => {
    const { work, base } = tempWork();
    const run = makeRunner(fakeGodot(base, "ok"), work, async () => "/app");
    const h = await run("check", { path: "x" }, "headless", 10_000);
    expect(String(h.result.args)).toMatch(/^--headless --path \/app -s res:\/\/cli\.gd -- --request=\S+ --out=\S+ --root=/);
    expect(h.pictures).toHaveLength(1);
    const w = await run("preview", {}, "window", 10_000);
    expect(String(w.result.args)).toContain("--resolution 64x64 --position 0,0 --fixed-fps 60 --disable-vsync -s res://tools/preview.gd");
    expect(String(w.result.args)).not.toContain("--headless");
  });

  it("turns refusals, script errors and hangs into tool errors", async () => {
    const { work, base } = tempWork();
    await expect(makeRunner(fakeGodot(base, "refuse"), work, async () => "/app")("check", {}, "headless", 10_000)).rejects.toMatchObject({ code: "INVALID_SET", hint: "fix it" });
    await expect(makeRunner(fakeGodot(base, "script-error"), work, async () => "/app")("check", {}, "headless", 10_000)).rejects.toMatchObject({ code: "APP_SCRIPT_ERROR" });
    await expect(makeRunner(fakeGodot(base, "silent"), work, async () => "/app")("check", {}, "headless", 300)).rejects.toMatchObject({ code: "TIMEOUT" });
    await expect(makeRunner(join(base, "no-such-godot"), work, async () => "/app")("check", {}, "headless", 5000)).rejects.toMatchObject({ code: "GODOT_NOT_FOUND" });
  });
});

describe("bundled app", () => {
  it("copies the bundled project into the cache once and imports it there", async () => {
    const { base } = tempWork();
    const source = join(base, "src");
    mkdirSync(source);
    writeFileSync(join(source, "project.godot"), "config_version=5\n");
    const cache = join(base, "cache", "1.0.0");
    const runs: string[][] = [];
    const holder = new AppHolder(parseConfig(["--godot", "/g"], {}), async (cmd, argv) => {
      runs.push([cmd, ...argv]);
      mkdirSync(join(argv[2] ?? "", ".godot"));
      return { code: 0, log: "", timedOut: false, spawnError: "" };
    }, source, cache);
    expect(holder.describe().prepared).toBe(false);
    const [a, b] = await Promise.all([holder.get(), holder.get()]);
    expect(a).toBe(cache);
    expect(b).toBe(cache);
    expect(runs).toHaveLength(1);
    expect(runs[0]?.slice(0, 2)).toEqual(["/g", "--headless"]);
    expect(existsSync(join(cache, "project.godot"))).toBe(true);
    expect(readFileSync(join(cache, ".burstsmith-ready"), "utf8")).toContain(SERVER_VERSION);
    expect(holder.describe().prepared).toBe(true);
  });

  it("recovers after a failed preparation", async () => {
    const { base } = tempWork();
    const source = join(base, "src");
    mkdirSync(source);
    writeFileSync(join(source, "project.godot"), "config_version=5\n");
    let fail = true;
    const holder = new AppHolder(parseConfig(["--godot", "/g"], {}), async (_c, argv) => {
      if (fail) return { code: null, log: "", timedOut: false, spawnError: "ENOENT" };
      mkdirSync(join(argv[2] ?? "", ".godot"));
      return { code: 0, log: "", timedOut: false, spawnError: "" };
    }, source, join(base, "cache", "v"));
    await expect(holder.get()).rejects.toMatchObject({ code: "GODOT_NOT_FOUND" });
    fail = false;
    await expect(holder.get()).resolves.toBe(join(base, "cache", "v"));
  });

  it("uses an --app folder as it is", async () => {
    const { base } = tempWork();
    const holder = new AppHolder(parseConfig(["--app", base, "--godot", "/g"], {}));
    await expect(holder.get()).rejects.toMatchObject({ code: "APP_NOT_FOUND" });
    writeFileSync(join(base, "project.godot"), "");
    await expect(holder.get()).resolves.toBe(base);
  });
});
