# BurstSmith

High-quality one-shot effects for 2D and 3D Godot 4 games — hits, explosions, slashes, heals, level-ups and more —
with HDR glow, screen distortion and lit smoke, built into your game as plain scenes from one JSON set file.
Made for people (an app to pick and fine-tune) and for AI agents (an MCP server).

[日本語](README.ja.md)

![The BurstSmith app: four candidates of a 3D explosion side by side](docs/images/app-3d.png)

## What you get

- **14 kinds**: hit, guard, explosion, pickup, landing, sword slash, defeat, muzzle flash, dash / jump, heal,
  level up, charge, teleport, ground slam. Each has light / medium / heavy strengths, a direction where it matters,
  and up to four candidate layouts to choose from.
- **One style for the whole set**: five presets (ember, arcane, life, holy, volt) with editable colours, size,
  brightness and distortion, so every effect of a game belongs together.
- **Looks that hold up**: HDR glow, shock rings and heat haze that bend the picture, lit smoke with normal maps,
  painted flame and flare shapes, short-lived lights, camera shake and hit stop (as signals your game connects to).
- **Plain output**: one `.tscn` per effect, a preview scene, and a README with the project settings and the code to
  spawn each effect. No addon, nothing to install in your game. Rebuilding replaces only BurstSmith's own files.
- **2D and 3D**: the same set builds `Node2D` scenes in pixels or `Node3D` scenes in metres.

![The 2D editor: picking a sword slash](docs/images/app-2d.png)

## Requirements

- [Godot 4.7](https://godotengine.org/download) (macOS: `brew install --cask godot`, or the app from godotengine.org).
  BurstSmith is a Godot project: your Godot runs it, so there is no separate app to install or approve.
- For `measure` and the MCP server's `bs_measure`: python3 with Pillow (`python3 -m pip install --user pillow`).
- For the MCP server: Node.js 22 or later.

## Use it

```bash
git clone https://github.com/AI-osho/burstsmith.git
cd burstsmith
bin/burstsmith app          # or: open project.godot in Godot and press Play
```

In the app: **New set** (or start from the 8-effect action starter) → add effects → click the candidate you like
for each → **Export…** into your game project (for example `res://fx`). The app is in English and Japanese and has
four themes (Crystal, Console, Night, Clean).

Then in your game:

```gdscript
const HIT := preload("res://fx/hit_heavy.tscn")

func _on_hit(pos: Vector2) -> void:
	var fx := HIT.instantiate()
	fx.position = pos
	fx.shake_requested.connect(_on_shake)        # (amplitude, duration): shake your camera
	fx.hitstop_requested.connect(_on_hitstop)    # (duration): freeze attacker and target
	add_child(fx)                                # plays at once, then frees itself
```

The exported `README.md` lists the project settings the effects need (HDR 2D, glow) and where each effect's origin
goes (the contact point, the feet, the swing pivot, …).

## For AI agents (MCP)

The npm package `burstsmith` is an MCP server with nine tools: the agent reads the kinds and options, writes a set,
**looks at each effect's candidates as a picture**, picks, and builds the effects into the game. Paths are limited to
a work folder.

```bash
claude mcp add burstsmith -- npx -y burstsmith@1.0.0 --work ~/games
```

Other clients (Codex, Cursor, Claude Desktop, Hermes) and the tool list: [mcp/README.md](mcp/README.md).
Agents without MCP can use the command line; [docs/AI-GUIDE.md](docs/AI-GUIDE.md) covers both.

## Command line

```bash
bin/burstsmith check   my_set.json                      # check a set, list what each effect contains
bin/burstsmith build   my_set.json ../my_game res://fx  # build into a game project
bin/burstsmith measure ../my_game res://fx --out=report # visibility, size, brightness, frame cost, contact sheets
```

Example sets: [examples/action_set.json](examples/action_set.json) (2D) and
[examples/action_set_3d.json](examples/action_set_3d.json) (3D). The set file format, every option and its range:
[docs/AI-GUIDE.md](docs/AI-GUIDE.md).

![Contact sheet: defeat, muzzle flash, dash, heal, level up, charge, teleport and ground slam over time](docs/images/kinds-2d.png)

## Develop

```bash
godot --headless --path . -s res://tests/godot/run_tests.gd   # unit tests
tests/run_e2e.sh /tmp/bs-e2e                                   # the app driven end to end (opens a window)
cd mcp && npm ci && npm run build && npm test                  # MCP server
```

## Credits and license

MIT © OSHO, see [LICENSE](LICENSE). The painted textures and the showcase stage were generated for this project
(provenance in [sources/README.md](sources/README.md) and [stage/README.md](stage/README.md)). The app's pixel font
is PixelMplus12 under the M+ FONT LICENSE ([app/fonts/LICENSE.txt](app/fonts/LICENSE.txt)).
Security: [SECURITY.md](SECURITY.md). Changes: [CHANGELOG.md](CHANGELOG.md).
