# Security audit — 1.0.0 and 1.0.1 (first public release)

Date: 2026-12-10. Scope: this repository as first published and the npm package `burstsmith` built from it
(`npm pack` in `mcp/`): 1.0.0, and 1.0.1 which fixes the CodeQL finding below.

## What was checked

| Area | Result |
|---|---|
| History | New history with one commit; author `AI-osho <…@users.noreply.github.com>`. Earlier prototypes are not included. |
| Secrets | `gitleaks dir .`: no leaks. Grep for home paths, personal names and e-mail domains, `sk-`, `ghp_`, `github_pat_`, `AKIA`, `xox?-`, private keys, `password=`: no matches (only the placeholders `/Users/you` and the CI path `/home/runner`). PNG files contain no user paths. |
| Dependencies | `npm audit` and `npm audit --omit=dev`: 0 vulnerabilities. Production dependencies: MIT (85), ISC (7), BSD-3-Clause (2), BSD-2-Clause (1). |
| Assets | Painted textures and the showcase stage were generated for this project (provenance in `sources/README.md`, `stage/README.md`). Font PixelMplus12 under the M+ FONT LICENSE, licence text shipped. |
| Package | `npm run check-pack`: server, bundled Godot project and licences present; no tests, caches, `node_modules` or archives (199 files, 5.2 MB unpacked). |
| CI | `permissions: contents: read` by default; actions pinned to commit SHAs; `persist-credentials: false`; no `pull_request_target`; Godot download checked against the official SHA512 sums; job time limits. Release: npm trusted publishing (OIDC) with staged publishing, 2FA approval. |

## MCP server review

- **Paths**: every path goes through `guardPath` (absolute, no NUL, real path of the deepest existing part, inside the
  work folder compared without letter case). The `res://` folder of `bs_build` and `bs_measure` is checked the same way
  after joining it to the project, so a link inside the project cannot lead out. Godot checks the paths again
  (`cli_ops.gd` `inside()`). Tests: a case table plus generated spellings (case flips, doubled slashes, `./`, `..`) on
  both sides, a link escaping the work folder, and a mutation check (disabling the containment test makes the path
  test fail).
- **Overwrites**: `bs_new_set` needs a new path, `bs_measure` a new folder. `bs_build` removes only files listed in the
  folder's earlier `burstsmith.json`, skipping `..`, absolute paths and links.
- **Execution**: Godot and python are started with argument arrays (no shell). Only BurstSmith's scripts run
  (`cli.gd`, `tools/preview.gd`, `tools/measure*.gd`); set files are JSON data validated by `FxSet` (names
  `^[a-z0-9][a-z0-9_-]{0,47}$`, colours normalised to `#RRGGBB`, numbers clamped to ranges), so no set value is
  written into generated code. `bs_measure` copies the build (without links) into a temporary project; the game's own
  scripts and addons never run. A reply containing `SCRIPT ERROR` or `Parse Error` is refused.
- **Limits**: tool arguments are strict schemas (unknown keys refused; bounded strings, arrays and numbers); log
  64 KB, result 8 MB, picture 16 MB; every Godot run has a timeout (headless calls 180 s by default, previews +60 s,
  measuring 30 min) and is killed when it is exceeded.
- **No network**: the server uses stdio only and makes no outgoing connections.

## CodeQL finding fixed in 1.0.1

After the repository became public, CodeQL default setup reported `js/shell-command-injection-from-environment`
(warning) at `mcp/src/runner.ts`: in 1.0.0 `bs_measure` ran `bin/burstsmith measure` through `/bin/bash`, with
work-folder paths as arguments. The script used its arguments only in quoted form, so no path was evaluated as a
command, but a shell sat between the server and Godot. 1.0.1 starts Godot (`tools/measure*.gd`) and python
(`tools/analyze*.py`) directly with argument arrays, refuses a background for 3D builds up front, and the end-to-end
test now measures a 3D build as well.

## Residual risks (not fixed, documented in SECURITY.md)

- Processes running as the same user, including the MCP client, are not limited by the work folder.
- `bs_measure` runs the scripts inside the build folder (written by BurstSmith); if someone edited them, that code
  runs while measuring.
- Tested on macOS 27 (Apple silicon) with Godot 4.7.2; Linux runs the unit tests and the MCP end-to-end test in CI;
  Windows is not tested.

## Verification run for this release

- GDScript unit tests: 60 passed, 0 failed.
- App end-to-end (real window): `E2E PASS checks=178 failures=0 engine_errors=0`.
- MCP unit tests: 23 passed; MCP end-to-end with real Godot (2D and 3D building, previews, measuring): 4 passed
  with this repository and 4 passed with the bundled copy that ships in the package; the same on Linux in CI.
- The released tarball installed into an empty folder and started with `PATH=/usr/bin:/bin`: status, the first call
  (preparing the bundled project, 3.3 s) and a preview work.
- A trial by an AI agent using only the MCP tools: it built a 9-effect set for a 48 px platformer character, previewed
  every effect, picked candidates with reasons and built them; all 10 built scenes load without errors in a fresh
  project. The trial found three problems that were fixed before release (python with Pillow not found when the
  client starts the server with a short `PATH`; the build result did not include the README for agents without file
  access; the README's code example loaded a different effect than its name said).
