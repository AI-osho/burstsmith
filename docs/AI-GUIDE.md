# BurstSmith guide for AI agents

BurstSmith builds a style-consistent set of one-shot effects (hits, guards, explosions, pickups, landings,
sword slashes, defeats, muzzle flashes, dashes and jumps, heals, level-ups, charges, teleports, ground slams) for a
2D or 3D Godot 4 game from one JSON file. Effects use HDR glow, screen distortion (shock
rings, heat haze), lit smoke and painted shapes. Each effect is a plain `.tscn` (no addon) that plays once, asks
the game for camera shake and hit stop through signals, and frees itself. 2D is the default; for a 3D game set
`"target": "3d"` in the style and read "3D games" below.

**If your client speaks MCP, use the BurstSmith MCP server** ([mcp/README.md](../mcp/README.md)): the same steps as
tools (`bs_info`, `bs_new_set`, `bs_edit`, `bs_preview`, `bs_build`, `bs_measure`), with each effect's candidates
returned as a picture you can look at, and paths limited to a work folder. The rest of this guide (set file,
project settings, using an effect, 3D) applies to both.

Commands (each prints one line `BURSTSMITH <json>`; `ok` is false with an `error` message on refusal):

```
<app>/bin/burstsmith check   <set.json>
<app>/bin/burstsmith build   <set.json> <godot project dir> <res://folder>
<app>/bin/burstsmith measure <godot project dir> <res://folder> [--candidates] [--video] [--only=a,b] [--out=<dir>] [--keep-frames]
```

`burstsmith app` opens the desktop app, where a person picks candidates side by side, fine-tunes them with a few
sliders and exports. It reads and writes the same set files, so an AI can prepare a set and a person can finish it
(or the other way round). `<app>` is the BurstSmith folder (the one holding `bin/`, `cli.gd`, `fx/`). Godot 4.4+ must be on PATH as
`godot` (or set `GODOT=/path/to/godot`). Tested with Godot 4.7.

## Workflow

1. **List the moments that need an effect** from the game's code and design: each kind of hit by strength, blocked
   hits, things that explode (and whether they sit on the floor), collectibles, landings, sword swings, defeated
   enemies, shots and spells, dashes and jumps, heals, level-ups, charged attacks, appearing/vanishing, ground slams.
2. **Measure the game's scale**: the height of the main character in pixels at the game's resolution (the
   viewport size in `project.godot`, not the window). The default sizes assume a character about 150 px tall; set
   `style.size` to `character_height / 150` (at least 0.1). Landing dust and pickups are deliberately small; in
   small games they often need their own `size` of 1.5-2 to read (check them on the game's background, step 5).
3. **Write the set file** (below) and run `check`. It lists each effect's layers, how long it lasts, the hit stop
   it requests and its camera shake. Fix any refusal; the message names the field and the allowed values.
4. **Build** into a folder of the game project, for example `res://fx`. The folder must be new, empty, or an
   earlier BurstSmith build. Then let Godot import the new files:
   `godot --headless --path <project> --import`.
5. **Measure with candidates**: take a screenshot of the game's play area (no HUD, at the game's own resolution)
   and run `measure <project> res://fx --candidates --background=<that png>`. The background is tiled at 1:1
   (game pixels) with one copy centred on the effect. Every effect is built in up to four variations (`candidates`,
   default 3). Open `<out>/<name>_candidates.png` (one row per candidate, on the game's background) and the contact
   sheets `<out>/<name>_c<k>.png` (rows: dark, bright, busy, game) and read `<out>/report.md`. Small effects are
   enlarged with square pixels; the label shows the zoom (`x3.2`). Look at the images: numbers alone do not say
   whether an effect fits the game. `--keep-frames` keeps every measured frame if you need a closer look.
6. **Pick**: set `"pick": k` on each effect in the set file and build again. The rebuild replaces only files of
   the previous build; every scene has a uid and a rebuild keeps it, so the game's references stay valid.
7. **Set up the project** (see "Project settings") and **wire the effects into the game** (see "Using an effect").
8. **Verify in the game**: run it, trigger each effect, take screenshots and look at them. With HDR 2D,
   `get_viewport().get_texture().get_image()` returns linear colours: call `img.linear_to_srgb()` before saving,
   or the screenshot looks too dark. `measure --video` writes an MP4 per effect if you need motion.

## Set file

```json
{
  "style": {"preset": "ember", "name": "my game", "size": 1.0,
            "palette": {"core": "#FFF3B0", "hot": "#FFB000", "mid": "#FF5A1F", "dark": "#8C1C13", "smoke": "#4A4A4A"},
            "brightness": 1.0, "distortion": 1.0},
  "effects": [
    {"name": "hit_light", "kind": "hit", "strength": "light", "direction_deg": 0},
    {"name": "hit_heavy", "kind": "hit", "strength": "heavy"},
    {"name": "block", "kind": "guard", "strength": 2, "direction_deg": 180},
    {"name": "barrel_blast", "kind": "explosion", "strength": 2, "ground_px": 40},
    {"name": "air_blast", "kind": "explosion", "strength": 1, "airborne": true},
    {"name": "coin", "kind": "pickup", "strength": 1, "size": 0.6},
    {"name": "land_hard", "kind": "land", "strength": 3},
    {"name": "sword_swing", "kind": "slash", "strength": 2, "swing_from_deg": -143, "swing_to_deg": -3, "radius_px": 120,
     "candidates": 4, "pick": 2}
  ]
}
```

Style (all optional):

| Key | Meaning | Default / range |
|---|---|---|
| `preset` | starting look: `ember` (fire), `arcane` (violet magic), `life` (green healing light), `holy` (white and gold light) or `volt` (yellow and electric blue) | `ember` |
| `name` | label in the manifest | the preset name |
| `palette` | any of `core` (white-hot centre), `hot`, `mid`, `dark` (embers, soot), `smoke`; colours like `"#FFB000"` | the preset's colours |
| `size` | multiplies every effect's size (and its camera shake); the glow spread in the environment files follows it | 1.0, 0.1-4 |
| `brightness` | how strongly bright parts glow | 1.0, 0.25-2 |
| `distortion` | strength of shock rings, heat haze and colour split (0 = none) | 1.0, 0-2 |
| `lights` | most effects carry a short-lived `PointLight2D` (3D: `OmniLight3D`) that lights nearby sprites and ground for a moment; `false` leaves them out | true |
| `target` | `"2d"`: Node2D scenes, distances in pixels. `"3d"`: Node3D scenes, distances in metres (see "3D games") | `"2d"` |

Effect (unknown keys, and options of another kind, are refused):

| Key | Kinds | Meaning | Default / range |
|---|---|---|---|
| `name` | all | file name: lower-case letters, digits, `_`, `-` | required |
| `kind` | all | `hit`, `guard`, `explosion`, `pickup`, `land`, `slash`, `defeat`, `muzzle`, `dash`, `heal`, `levelup`, `charge`, `teleport`, `slam` (see "Kinds" below) | required |
| `strength` | all | 1-3 or `light`/`medium`/`heavy`: size, brightness, shake and hit stop grow with it | 2 |
| `size` | all | multiplies this effect's size (on top of `style.size`) | 1.0, 0.25-4 |
| `candidates` | all | how many variations to build (1-4) | 3 |
| `pick` | all | which candidate becomes `<name>.tscn` | 1 |
| `seed` | all | another random layout of the same effect | 0 |
| `brightness` | all | how strongly this effect's bright parts glow | 1.0, 0.25-2 |
| `sparks` | all but land and dash | amount of glowing sparks, embers and motes of light | 1.0, 0.25-2 |
| `smoke` | hit, explosion, land, defeat, muzzle, dash, slam | amount of smoke or dust | 1.0, 0.25-2 |
| `fire` | explosion, muzzle | amount of fire | 1.0, 0.25-2 |
| `flash` | all but land | brightness of flashes, rings, beams and trails | 1.0, 0.25-2 |
| `direction_deg` | hit, guard, muzzle, dash | hit/guard: the way the blow travels; muzzle: the way the shot goes; dash: the way the character moves (-90 = a jump). 0 = right, 90 = down, 180 = left | 0 |
| `ground_px` | explosion | distance from the blast centre down to the floor (scorch mark, ground flames, dust, bouncing debris) | 36 / 62 / 96 by strength, 1-1000 |
| `airborne` | explosion | `true`: no floor (no scorch, ground flames or dust; debris falls away) | false |
| `swing_from_deg`, `swing_to_deg` | slash | swing angles around the pivot (0 = right, -90 = up); the trail ends at `swing_to_deg` | -143, -3 |
| `radius_px` | slash | distance from the pivot (shoulder) to the blade tip | 120, 20-600 |

Candidates: 1 is the base look; 2 has more sparks and less smoke; 3 a brighter flash and more fire; 4 more
smoke and fire, fewer sparks. All use different random layouts.

Kinds and where their origin goes (place the effect's position there):

| Kind | For | Origin |
|---|---|---|
| `hit` | a blow connects | the contact point |
| `guard` | a blow is blocked or parried | the contact point |
| `explosion` | a blast on the ground or in the air | the blast centre (`ground_px` above the floor) |
| `pickup` | an item, coin or gem is collected | the item's centre |
| `land` | landing from a fall | between the feet, on the floor |
| `slash` | a weapon swing trail | the swing pivot (shoulder) |
| `defeat` | an enemy is defeated (smoke puff, pop of light, rising wisps) | the body's centre |
| `muzzle` | a gun fires or a spell is cast from a hand (flash, flame tongues, puff) | the muzzle or hand |
| `dash` | a dash (dust kicked up behind) or a jump (`direction_deg: -90`, dust to both sides) | between the feet, on the floor |
| `heal` | health restored (floor ring, soft glow, rising light) | between the feet, on the floor |
| `levelup` | a level-up or power-up (pillar of light, rings, star, sparkles) | between the feet, on the floor |
| `charge` | power gathering for a charged attack, then a release flash (about 0.7 of its time in) | where the power gathers |
| `teleport` | appearing or vanishing (beam, floor ring, drifting motes); swap the character at the flash | between the feet, on the floor |
| `slam` | a heavy blow or fall into the floor (floor wave, dent, dust, rocks; big shake and hit stop) | the impact point on the floor |

`life`, `holy` and `volt` suit heal/levelup/teleport and electric hits; any kind works with any preset.

## Output

```
res://fx/
  <name>.tscn              the picked candidate of each effect (use these in the game)
  _candidates/<name>_c<k>.tscn   (the command line always writes them; the app only when asked)
  preview.tscn             plays every effect (F6 in the editor; Left/Right, Space, click)
  README.md                settings, effect list, code example
  burstsmith.json          manifest: style, effects (duration, hit stop, shake, layers, particles), files of this build
  burstsmith_set.json      the set file of this build, every value written out (open it in the app, or rebuild)
  _burstsmith/             shared shaders, scripts, textures (imported with mipmaps), environment.tres and
                           environment_keep_colors.tres
```

Do not edit generated files: the next build replaces them. Copy a scene first if you need a hand-made variant.
Other files you put in the folder are left alone.

## Project settings

- Renderer Forward+ or Mobile. Compatibility has no HDR 2D: effects lose their glow and look flat.
- `rendering/viewport/hdr_2d=true` in `project.godot` (`[rendering]` section).
- A `WorldEnvironment` in the main scene with one of the two environments in `res://fx/_burstsmith/`:
  - `environment_keep_colors.tres`: glow, Linear tone mapping. The game's own colours stay exactly as they were.
    Use it for pixel art, fixed palettes, or whenever the rest of the game must not change.
  - `environment.tres`: glow and Filmic tone mapping. Richer highlights, but it shifts every colour of the game
    (bright colours get duller); compare screenshots of the game before and after.
  - Or the game's own environment with glow enabled (HDR threshold 1.0). The files' glow levels follow
    `style.size` (glow blurs in screen pixels, so small effects need finer levels); copy them if you use your own.
- HDR 2D blends in linear light: half-transparent overlays (fade-to-black, dimming panels behind menus) look lighter
  than before. Check such screens and raise their alpha if needed.
- Effects set their own texture filter (linear with mipmaps), so a project default of Nearest for pixel art does
  not affect them, and the game's sprites keep their filter.

## Using an effect

```gdscript
const HIT_HEAVY := preload("res://fx/hit_heavy.tscn")

func spawn_hit(contact: Vector2) -> void:
	var fx := HIT_HEAVY.instantiate()
	fx.position = contact
	fx.shake_requested.connect(camera.shake)              # (amplitude_px: float, duration_s: float)
	fx.hitstop_requested.connect(_freeze_fighters)        # (duration_s: float)
	get_tree().current_scene.add_child(fx)                # plays at once, frees itself when done
```

- Origins: see the "Kinds" table above (hit and guard at the contact point, slash at the swing pivot, the floor
  kinds between the feet or at the impact point on the floor).
- Add effects to the world (not to the character) so they stay in place while the character moves.
- Facing left: build a second effect with mirrored angles instead of flipping the scene (particles move in world
  space). Slash: `swing_from_deg = 180 - from`, `swing_to_deg = 180 - to`, normalised to -180..180 (the default
  swing -143 -> -3 becomes -37 -> -177). Hit and guard: `direction_deg = 180 - direction`.
- Signals: `impact` (at the effect's impact moment), `shake_requested(amplitude, duration)`,
  `hitstop_requested(duration)`, `finished`. The game decides whether to honour shake and hit stop. For hit stop,
  pause the attacker's and target's animation/physics for `duration` seconds; keep the effect running.
- Spawn the slash on the frame the strike pose appears, and the hit on the contact frame.
- Shake amplitudes are in pixels of the game's viewport and already follow `size`; `check` and `burstsmith.json`
  list them. Effects too small to shake the screen send no shake.
- Lights: unless `style.lights` is false, most effects briefly light sprites and ground around them (a warm
  flash; with the `arcane` preset a violet one). To keep some nodes unlit, give them a light mask the effect's
  `Light` node does not use (`CanvasItem.light_mask` / `PointLight2D.range_item_cull_mask`).
- If the game moves the player away at once (for example a respawn on hurt), the effect stays where it was spawned;
  keep the camera there for a moment or spawn the effect where the player will be seen.

## 3D games

Set `"target": "3d"` in the style. The same recipes build Node3D scenes: particles fly in 3D (a cone or a
sphere instead of a fan), flashes and rings face the camera, slash trails lie in the swing plane, dust spreads
over the floor in a ring, the scorch mark is projected onto whatever ground lies under the blast (slopes and
steps too), rock debris bounces on the floor, and each effect lights its surroundings with an `OmniLight3D`.

- **Scale**: the sizes assume a character about 1.8 m tall; set `style.size` to `character_height_m / 1.8`.
- **Distances are metres**: `ground_m` (explosion: blast centre to floor; 0.43 / 0.74 / 1.15 by strength,
  0.01-12) and `radius_m` (slash: pivot to blade tip; 1.44, 0.24-7.2) replace `ground_px` and `radius_px`;
  the pixel keys are refused in a 3D set and the metre keys in a 2D set.
- **Orientation**: the effect's local +X is the way the blow travels, +Y is up, and the XY plane is the swing
  plane. `direction_deg` and the swing angles work in that plane as in 2D (0 = +X, 90 = down, -90 = up). Turn
  the node to match the attack; there is no need for mirrored copies:

  ```gdscript
  const HIT := preload("res://fx/hit_heavy.tscn")

  func spawn_hit(contact: Vector3, blow_dir: Vector3) -> void:
  	var fx := HIT.instantiate()
  	get_tree().current_scene.add_child(fx)       # plays at once, frees itself when done
  	fx.global_position = contact
  	var x := Vector3(blow_dir.x, 0.0, blow_dir.z).normalized()   # level blows; tilt with direction_deg
  	fx.global_basis = Basis(x, Vector3.UP, x.cross(Vector3.UP))
  	fx.shake_requested.connect(camera.shake)     # (amplitude_m: float, duration_s: float)
  	fx.hitstop_requested.connect(_freeze_fighters)
  ```

- **Project**: renderer Forward+ or Mobile (the effects read the depth and screen textures; Compatibility is not
  supported). Turn on Glow in the game's `WorldEnvironment` (intensity 0.5, strength 1.1, HDR threshold 1.0,
  additive, levels 2-5) or copy it from `res://fx/_burstsmith/environment.tres`. HDR 2D is not needed.
- **Output**: as in 2D, plus `_burstsmith/shaders3d/`; `preview.tscn` is a 3D scene (floor, mannequin; Left/Right,
  Space, click the floor, right-drag orbits).
- **Measure**: `measure` sees the 3D build and plays every scene in a small arena (stone floor, pillars, a 1.8 m
  mannequin) at night and in daylight. It writes `<name>_candidates.png` (rows: candidate x night/day; columns:
  moments of the effect's life), `report.md` with the frame time 8 copies add, and with `--video` an MP4 per scene.
  `--background` is 2D only. Then check the effects in the game itself: its camera distance, lighting and fog
  decide how they read.
- Smoke and dust are lit by the scene's lights (dark at night, bright in the sun, lit by the blast's own light);
  fire, sparks and flashes glow on their own.

## Reading the measurement

For 2D builds, `report.md` lists, per measured scene:

- **Lasts / visible until**: the scene frees itself at "lasts"; "visible until" must not be later.
- **Size**: the area the effect covered over its life (sparks and debris travel far).
- **Peak brightness**: above 1.0 glows. **Glow px**: how many pixels glowed at once.
- **Distortion px**: pixels moved by shock rings and haze.
- **Shape**: outline detail (1 = round blob).
- **Overdraw**: pixels shaded at the worst frame, in screens; above 3 is heavy.
- **Frame time added**: a rough per-copy cost; `<` means too small to measure on this machine.
- **Particles**: particles plus debris pieces, the same count as in `burstsmith.json`.
- **Stands out dark / bright / busy / game**: share of the effect's pixels that visibly change each background;
  `none` = nothing visible at all. `game` is the `--background` image. Low on the game's background means players
  may miss it: change the palette (lighter `smoke` on dark scenes, darker on bright ones), raise `strength` or
  `size`, or pick another candidate. Additive light (sparks, trails) never shows well on near-white backgrounds.

Warnings list effects that outlive their duration, stop without fading, are hard to see, or overdraw heavily.
With `--background`, only the game's background raises "hard to see" warnings.

## Notes

- `measure` opens a small window for a while (Godot cannot draw without one) and returns focus afterwards. It
  writes to `$TMPDIR/burstsmith-measure/<folder>` unless `--out` is given; frames are deleted after analysis
  unless `--keep-frames` is given. Measurements use the build's `environment.tres` (Filmic).
- Painted textures come from images generated for BurstSmith (see `sources/README.md`); no third-party art.
