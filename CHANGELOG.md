# Changelog

## 1.0.0 — 2026-12-10

First public release.

- **Effects**: 14 one-shot kinds for 2D and 3D Godot 4 games: hit, guard, explosion, pickup, landing, sword slash,
  defeat, muzzle flash, dash / jump, heal, level up, charge, teleport, ground slam. Up to four candidate layouts
  per effect, strengths light / medium / heavy, direction and per-kind options, fine-tuning multipliers.
- **Looks**: HDR glow, screen distortion (shock rings, heat haze, colour split), lit smoke with normal maps, painted
  flame, smoke and flare shapes, short-lived lights, camera shake and hit stop signals. Five style presets (ember,
  arcane, life, holy, volt) with editable palettes, size, brightness and distortion for the whole set.
- **Output**: plain scenes (no addon) with a preview scene, a README with the project settings and spawn code, and a
  manifest; rebuilding replaces only the files of the earlier build.
- **App**: pick candidates side by side, fine-tune, try effects over your game's picture, export. English and
  Japanese. Four themes: Crystal (default), Console, Night and Clean.
- **Command line**: `bin/burstsmith check | build | measure | app`; `measure` reports visibility, size, brightness,
  frame cost and overdraw on several backgrounds with contact sheets and optional videos.
- **MCP server** (npm `burstsmith`): nine tools for AI agents (`bs_status`, `bs_info`, `bs_new_set`, `bs_edit`,
  `bs_check`, `bs_preview`, `bs_build`, `bs_measure`, `bs_open_in_app`), limited to a work folder. The package
  contains BurstSmith and runs it with your own Godot 4.7, so there is no app to install.
