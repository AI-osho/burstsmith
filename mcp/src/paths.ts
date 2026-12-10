import { lstatSync, realpathSync } from "node:fs";
import { dirname, isAbsolute, normalize, relative, resolve, sep } from "node:path";
import { ToolError } from "./errors.js";

export type PathKind = "file" | "dir" | "new" | "any";

/**
 * Checks that `p` is an absolute path inside the work folder after resolving symbolic links
 * (case-insensitively, as on macOS) and returns the real path to pass to the app.
 *  - file: an existing regular file
 *  - dir:  an existing folder
 *  - new:  does not exist yet; its parent folder exists
 */
export function guardPath(workReal: string, name: string, p: unknown, kind: PathKind): string {
  const hint = `Use an absolute path inside the work folder ${workReal}.`;
  if (typeof p !== "string" || p.length === 0 || !isAbsolute(p)) {
    throw new ToolError("PATH_INVALID", `${name} must be an absolute path`, hint);
  }
  if (p.includes("\0")) throw new ToolError("PATH_INVALID", `${name} contains a NUL character`, hint);
  const full = normalize(resolve(p));
  const real = realOfDeepest(full);
  if (real === null || !inside(workReal, real)) {
    throw new ToolError("PATH_OUTSIDE", `${name} is outside the work folder: ${p}`, hint);
  }
  let st: ReturnType<typeof lstatSync> | undefined;
  try {
    st = lstatSync(real);
  } catch {
    st = undefined;
  }
  switch (kind) {
    case "file":
      if (!st?.isFile()) throw new ToolError("NOT_FOUND", `${name} is not an existing file: ${p}`, hint);
      break;
    case "dir":
      if (!st?.isDirectory()) throw new ToolError("NOT_FOUND", `${name} is not an existing folder: ${p}`, hint);
      break;
    case "new": {
      if (st) throw new ToolError("ALREADY_EXISTS", `${name} already exists: ${p}`, "Choose a new file name; nothing is overwritten.");
      let parent: ReturnType<typeof lstatSync> | undefined;
      try {
        parent = lstatSync(dirname(real));
      } catch {
        parent = undefined;
      }
      if (!parent?.isDirectory()) throw new ToolError("NOT_FOUND", `the folder for ${name} does not exist: ${dirname(p)}`, hint);
      break;
    }
    case "any":
      break;
  }
  if (real === workReal && kind !== "dir") throw new ToolError("PATH_INVALID", `${name} cannot be the work folder itself`, hint);
  return real;
}

/** Real path of `full`: realpath of the deepest existing part plus the rest, or null (dangling link). */
function realOfDeepest(full: string): string | null {
  let existing = full;
  const rest: string[] = [];
  for (;;) {
    try {
      lstatSync(existing);
      break;
    } catch {
      const parent = dirname(existing);
      if (parent === existing) return null;
      rest.unshift(existing.slice(parent.length).replace(/^[/\\]/, ""));
      existing = parent;
    }
  }
  let base: string;
  try {
    base = realpathSync(existing);
  } catch {
    return null;
  }
  return rest.length ? resolve(base, ...rest) : base;
}

function inside(root: string, p: string): boolean {
  const rel = relative(root.toLowerCase(), p.toLowerCase());
  return rel === "" || (!rel.startsWith("..") && !isAbsolute(rel) && !rel.split(sep).includes(".."));
}
