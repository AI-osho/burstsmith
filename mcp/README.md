# BurstSmith MCP server

Lets an AI agent (Claude Code, Codex, Cursor, Hermes, …) make effects for a Godot 4 game with BurstSmith: write a
set, look at each effect's candidates as a picture, pick, and build the effects into the game as plain scenes.
[日本語](README.ja.md)

## Requirements

- Godot 4.7 (`brew install --cask godot`, or from godotengine.org). The server finds it on `PATH`, in
  `/Applications/Godot.app`, or where `--godot` / `BURSTSMITH_GODOT` points.
- Node.js 22 or later.
- Only for `bs_measure`: python3 with Pillow (`python3 -m pip install --user pillow`); ffmpeg for videos.

The package contains BurstSmith itself. On the first call it is copied into your cache folder and imported by Godot
once (up to a minute). Nothing is downloaded and no app has to be installed, so macOS shows no security prompt:
your own Godot runs it.

## Register

Pick a work folder: the AI may read and write only inside it, so keep your game projects there (or point it at the
folder that holds them).

```bash
# Claude Code (from your game's folder)
claude mcp add burstsmith -- npx -y burstsmith@1.0.1 --work ~/games

# Codex: ~/.codex/config.toml
[mcp_servers.burstsmith]
command = "npx"
args = ["-y", "burstsmith@1.0.1", "--work", "/Users/you/games"]

# Hermes
hermes mcp add burstsmith --command npx --args -y burstsmith@1.0.1 --work /Users/you/games

# Cursor / Claude Desktop
{"mcpServers": {"burstsmith": {"command": "npx", "args": ["-y", "burstsmith@1.0.1", "--work", "/Users/you/games"]}}}
```

Options: `--work <folder>` (default `~/burstsmith-work`), `--godot <path>`, `--timeout <seconds>` (default 180),
`--python <path>` (a python3 with Pillow for `bs_measure`; found automatically on `PATH`, in Homebrew or the
python.org install), `--app <folder>` (run a BurstSmith checkout instead of the bundled copy). Set your client's tool timeout to at least
300 s: building and previewing take seconds, measuring a whole set a few minutes.

## Tools

| Tool | What it does |
|---|---|
| `bs_status` | Server version, work folder, the Godot used (must be 4.7), python/Pillow for measuring, warnings |
| `bs_info` | Every kind (what it is for, where its origin goes, options with default/min/max for 2D and 3D), styles, limits |
| `bs_new_set` | A new set file (preset, 2D/3D, empty or the 8-effect action starter); never overwrites |
| `bs_edit` | Operations on a set (add_effect, set, remove, rename, duplicate, pick, set_style, set_target); all or nothing, `dry_run` |
| `bs_check` | Per effect: layers, duration, hit stop, shake, picked candidate, origin |
| `bs_preview` | One picture: a row per candidate, a column per moment; plus how long each stays visible and how much it covers |
| `bs_build` | Builds the set into a `res://` folder of a game project (scenes, preview scene, README with spawn code) |
| `bs_measure` | Full report and contact sheets of a build on several backgrounds (in a private copy: the game's code never runs) |
| `bs_open_in_app` | Opens the set in the BurstSmith app so a person can fine-tune it |

A typical session: `bs_info` → `bs_new_set` → `bs_edit` (add effects) → `bs_preview` each effect → `bs_edit` (pick)
→ `bs_build` → spawn the scenes from the game code as the generated README shows.

## Safety

- Every path must be inside the work folder (checked after following links and ignoring letter case, as macOS
  does). Set files are never overwritten by `bs_new_set`; `bs_measure` writes only into a new folder; `bs_build`
  replaces only the files of an earlier BurstSmith build in that folder.
- The server starts Godot with a fixed argument list (no shell), and BurstSmith's own scripts only. `bs_measure`
  copies the build into a temporary project, so the game's scripts never run.
- No network access, no AI services, no telemetry.
- `bs_preview` and `bs_measure` open a small Godot window for a few seconds (Godot cannot draw without one); the
  previously active app is brought back afterwards.

## License

MIT © OSHO. The package contains BurstSmith's Godot project; its pixel font (PixelMplus12) is under the M+ FONT
LICENSE (`godot/app/fonts/LICENSE.txt`).

## Develop

```bash
npm ci && npm run build && npm test        # unit tests (fake Godot)
npm run test:e2e                           # real Godot 4.7 with this repository's BurstSmith
npm run bundle-app && E2E_APP=bundled npm run test:e2e   # the copy that ships in the package
```
