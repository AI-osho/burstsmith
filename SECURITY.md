# Security

## Reporting a problem

Please report security problems privately through GitHub: **Security › Report a vulnerability** on
https://github.com/AI-osho/burstsmith. Do not open a public issue for them. You will get an answer within a week.

## What BurstSmith does and does not do

- **The app and the command line** (`bin/burstsmith`) run inside Godot with your user's permissions. They read the
  set files you open and write only where you export or build. They make no network connections.
- **Built effects** are plain Godot scenes, shaders and small GDScript files written by BurstSmith (no addon). They
  run in your game like any other scene.
- **The MCP server** (`mcp/`, npm package `burstsmith`) lets an AI agent use BurstSmith:
  - every path must be inside the work folder given with `--work` (checked after following links, ignoring letter
    case as macOS does); the Godot side checks the paths again;
  - it starts Godot with a fixed argument list (no shell) and runs only BurstSmith's own scripts, never code from
    a set file or from the game project; `bs_measure` copies the build into a temporary project, so the game's
    scripts never run;
  - `bs_new_set` never overwrites; `bs_measure` writes only into a new folder; `bs_build` replaces only the files
    an earlier BurstSmith build listed in that folder's `burstsmith.json` (paths with `..`, absolute paths and
    links are skipped);
  - requests, replies, logs and pictures have size limits, and every Godot run has a time limit;
  - no network access, no telemetry, no AI service of its own.

## Limits

- Anything running as your user (including the AI client that starts the server) can do more than these tools allow.
  The work folder limits what the agent can do **through BurstSmith**, not what the client itself may do.
- Choose a work folder that holds only what the agent should change. A game project inside it can be built into.
- `bs_measure` plays the scenes of a build folder (in a temporary copy). They hold the small scripts BurstSmith wrote;
  if someone has edited those files, their code runs while measuring, as it would in the game.
- Set files only hold data: names are limited to lower-case letters, digits, `_` and `-`, colours to `#RRGGBB`,
  numbers to their ranges, so nothing from a set file ends up as code in the built scenes.
- `bs_preview` and `bs_measure` open a small Godot window for a few seconds (Godot cannot draw without one).
- Tested on macOS (Apple silicon) with Godot 4.7.2. The CI runs the unit tests on Linux; Windows is not tested.
