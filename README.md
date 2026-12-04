# Lothal

Build an FPV drone from real parts. Fly it. Feel the difference.

[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![Docs](https://img.shields.io/badge/Docs-lothal.meetdev.in-2ea44f.svg)](https://lothal.meetdev.in)
[![Roadmap](https://img.shields.io/badge/Roadmap-Kriya-7c3aed.svg)](https://kriya.meetdev.in/p/683ae810575172a0f270cd0b970d091e)
[![Sponsor](https://img.shields.io/badge/Sponsor-%E2%9D%A4-pink.svg)](https://github.com/sponsors/datasciritwik)

![Lothal v0.5.0: the projects list, a build opened in the Design Space, the motor thrust stand and the frame Shape editor, then Fly it and a run through the first gate](preview.gif)

[![Watch the Lothal demo on YouTube](https://img.youtube.com/vi/Ck5stAytwQQ/maxresdefault.jpg)](https://www.youtube.com/watch?v=Ck5stAytwQQ)

**[▶ Watch the demo on YouTube](https://www.youtube.com/watch?v=Ck5stAytwQQ)**

Lothal is a drone design workbench and flight simulator. You assemble a quadcopter from a
catalog of real components, and every choice changes the physics. Swap a 4S pack for 6S and
the thrust-to-weight, hover throttle and flight time all recompute. Then you fly it and feel
the difference.

## What it does

- **Design Space:** a 3D stage where the drone is the interface. Start from one of eleven
  classes (Tiny Whoop to X-Class), click a part to select it, and swap it in place from the
  parts shelf. Every readout (weight, thrust : weight, hover, flight time, top speed) recomputes
  as you change something, and the frame is drawn from real dimensions, so it doubles as a fit
  check: put 7" props on a 3" frame and you see them collide. Each part has a sheet with its
  numbers and its own tabs: frame designer, motor and ESC benches, prop designer, pack designer,
  flight controller setup, printed parts, camera uptilt and more.
- **Sim and Field:** press **Fly it** and fly exactly what you built through an eight-gate
  circuit, or open the Field for sites, courses and weather, and pick a mission. Your best lap
  is saved, and recorded flights can be read back in Flights.
- **Real physics:** a custom 1 kHz flight model driven by measured manufacturer thrust data.
  Packs sag under load, motors are current-limited, and inertia comes from where each part sits.
- **Open parts catalog:** plain JSON in `data/parts/`, every number with a source.

A gamepad is strongly recommended. The keyboard works (arrows, W/S/A/D, Space for
angle/acro, T for turtle mode) but only as a fallback.

## Documentation

The user manual lives at **[lothal.meetdev.in](https://lothal.meetdev.in)**. It covers
installing, a first flight, every screen of the Design Space, the concepts behind the physics, and a
reference for parts data, file formats and controls.

## Download

Get the latest build for **Windows, macOS and Linux** from
[Releases](https://github.com/OneWeekendAI/lothal/releases).

**First launch:** builds are not yet code-signed, so your OS will warn you once.

- **Windows:** on the SmartScreen prompt, click **More info**, then **Run anyway**.
- **macOS:** open **System Settings → Privacy & Security** and click **Open Anyway**.

## Build from source

You need [Godot 4.7+](https://godotengine.org/download) and a
[Rust toolchain](https://rustup.rs).

```bash
git clone https://github.com/OneWeekendAI/lothal.git
cd lothal/rust
cargo build --release
cd ..
mkdir -p build
cp rust/target/release/liblothal_core.dylib build/   # macOS
# cp rust/target/release/liblothal_core.so build/    # Linux
# copy rust\target\release\lothal_core.dll build\    # Windows
godot project.godot
```

The Rust core holds the physics, so the library must be in `build/` before Godot starts.
Press <kbd>F5</kbd> in the editor to run.

Run the tests headless (every check must pass):

```bash
tools/run_tests_safe.sh      # macOS / Linux
tools/run_tests_safe.ps1     # Windows
```

## MCP server (AI agents)

Lets an AI agent (Claude Code, any MCP client) list, create, edit and check Lothal projects and parts. It is a thin Node stdio server in front of a persistent headless Godot process that runs the app's real code (`Project`, `DesignSession`, `Build.warnings()`, the parts catalog), so there is zero reimplementation of the physics, and keeping the process alive avoids seconds of Godot startup on every call.

**Requirements:** Godot 4.7 (`godot` on `PATH`, or set `LOTHAL_GODOT` to the binary), Node 18+, and the native core built into `build/` (`liblothal_core.dylib` / `.so` / `.dll`; build it from `rust/` for your checkout, or the physics classes will not load). No `npm install`: the server has no dependencies.

**Register it** (use the absolute path to your checkout):

```
claude mcp add lothal -- node /abs/path/to/lothal/mcp/lothal-mcp.mjs
```

or in `.mcp.json`:

```json
{ "mcpServers": { "lothal": { "command": "node", "args": ["/abs/path/to/lothal/mcp/lothal-mcp.mjs"],
  "env": { "LOTHAL_GODOT": "/Applications/Godot.app/Contents/MacOS/Godot" } } } }
```

**Environment:** `LOTHAL_GODOT` (Godot binary, default `godot`), `LOTHAL_PROJECT_DIR` (folder of `.lothal` files; default is the app's own `user://builds`), `LOTHAL_PARTS_FILE` (custom parts file; default the app's `user://custom_parts.json`).

**Tools:** `list_projects`, `open_project`, `create_project` (optional `drone_class`, `parts`, `arm_count`), `rename_project`, `delete_project` (moves to the app's trash), `list_parts` (category, query, field filters), `get_part`, `swap_part`, `add_part`, `remove_part`, `create_part`, `set_payload`, `suggest` (ranked, explained part swaps or one more battery, each a real Build of the edit with before/after figures; optional slot, category or warning focus), `apply_suggestion` (makes one by id through the same undoable path as the app's Make it work; needs the revision), `get_results` (AUW, thrust:weight, hover throttle, flight time, top speed, `can_hover`, and the warnings exactly as the app shows them), `run_check` (a copy of the project at a payload mass and/or altitude, optionally a short hover sim; writes nothing).

**Concurrency.** Every project response carries a `revision` (the SHA-256 of the file, the same hash the app uses to notice outside edits). Every write tool requires it. If the app saved in the meantime, the write is refused with `changed by app, re-read ...` and the current revision, and nothing is touched. Writes are atomic (a temp file beside the project, then a rename), so the app never sees a half-written file, and its normal outside-change check reloads the new content.

**Things to know.** With no env vars the server edits the app's real data folder, so the open app sees the change (it picks it up on the next autosave tick or when the window regains focus; edits the app has unsaved are kept as a conflict copy, as for any outside edit). Close and reopen a project in the app if you want it reloaded right now. Part choices are never refused for fit (any part on any drone); the warnings say what is wrong. `create_part` fills in `source` ("entered through the MCP server; not measured") when the record has none.

## Contributing

Bug reports, fixes and new real-world parts are welcome. See
[CONTRIBUTING.md](CONTRIBUTING.md). Lothal is a one-person project, so replies may be slow.

What is planned, in progress and done is tracked publicly on
[Kriya](https://kriya.meetdev.in/p/683ae810575172a0f270cd0b970d091e).

## Support the project

Lothal is free and always will be. If it is useful to you, you can
[sponsor it on GitHub](https://github.com/sponsors/datasciritwik). Sponsorship pays for
development time: new features, better physics and more real-world parts.

Sponsors are listed here:

<!-- sponsors -->

Thank you.

## Code size

Counted with `cloc --vcs=git` (tracked files only, so build output is excluded):

<!-- CLOC-START -->
```
github.com/AlDanial/cloc v 2.10
-------------------------------------------------------------------------------
Language                     files          blank        comment           code
-------------------------------------------------------------------------------
GDScript                       497          19858          46787          85333
Text                             1              0              0           6000
JSON                            23              0              0           3697
Rust                            13            263           1130           2284
Python                          10            654           1610           2228
Bourne Shell                     7            109            366            626
Markdown                         3             82              3            234
YAML                             3             32             78            192
Godot Scene                      4             21             33             64
JavaScript                       1             14             47             57
SVG                              1              0              5             27
TOML                             2              6             26             21
PowerShell                       1              6             33             20
-------------------------------------------------------------------------------
SUM:                           566          21045          50118         100783
-------------------------------------------------------------------------------
```
<!-- CLOC-END -->

## License

Lothal is licensed under **GPL-3.0-or-later**. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
The name "Lothal" and its logo are not covered by the GPL.
