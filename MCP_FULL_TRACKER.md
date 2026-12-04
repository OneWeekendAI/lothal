# MCP full coverage tracker (branch mcp-full, worktree .claude/worktrees/mcp-full)
Goal: every way the UI creates/modifies a project or its contents, and every result surface the UI shows, is reachable through MCP via the SAME code path with identical results. Audit: ~/Desktop/OneWeekendAI/landingpage/docs/lothal/mcp-coverage-audit.md. NEVER push. Never touch main's tools/suite_timings.tsv / .gitignore. No pkill. No `timeout` on this Mac. Foreground runs only.

## DESIGN (all agents obey)
- ONE command layer: `src/command/` . `Ops` (class_name Ops) = registry of named operations. Each op: name, area, kind ("project" mutates the open project via a DesignSession | "store" mutates a library/file store | "read" pure | "export" writes a file at an agent-given path), description, typed arg schema (name -> {type: string|number|integer|boolean|object|array, required, description, enum?, default?}), `apply(ctx, args) -> {ok:bool, error?:String, ...data}`, and `parity` = example args + fixture name for the generated parity test.
- `OpCtx` carries project, DesignSession, catalog, and store paths (custom parts file, blade lib, site/course/conditions libs, frame libs, trash dirs...). The UI builds an OpCtx from its live objects; McpCore builds one from the file (open container -> DesignSession.from_project -> Ops.run -> the SAME sync-back the UI uses (design_app `_sync_design_space` body moves into OpCtx.sync_back and BOTH call it) -> ProjectContainer.write, atomic, revision-checked).
- `Ops.run(name, ctx, args)` validates args against the schema (unknown/missing/wrong type -> {ok:false,error}) then applies. UI handlers must call Ops.run for every mutation; they keep only presentation (refresh, toast).
- MCP exposes generically: list_operations(area?), describe_operation(name), run_operation(name, args, project?, revision?), get_room_results(project, room), get_sheet(project, kind), get_curves(project, kind). Existing 15 tools stay (thin aliases that call the registry). Project-kind ops require `revision` (optimistic, "changed by app, re-read" on mismatch); writes stay atomic.
- Reads share the UI's own functions (refactor UI to call them; no reimplementation).
- Parity test (tests/test_mcp_parity.gd, suite "mcp parity"): ONE TestResult per registered op, named after it, generated from the registry (a registered op with no `parity` entry FAILS its own result). Procedure: two scratch dirs from the same fixture; path A = what UI handlers do (live DesignSession + Ops.run + OpCtx.sync_back + container write, clock frozen); path B = McpCore.handle run_operation. Compare project file bytes AND results JSON. A meta-result checks result count == op count.
- Coverage test (tests/test_mcp_coverage.gd, suite "mcp coverage"): scans src/ (excluding src/command/ and src/mcp/) for a banned list of mutator call patterns (session.set_config/set_printing/set_tweaks/set_harness_overrides/add_print_record/drill/pocket/fill/swap_frame/restore_state/adopt_frame_document, Custom*.save/delete, library write/delete/save fns, ProjectLibrary.delete/duplicate, etc. - list lives in the test, grows per area). Fails on any hit. Must prove it catches a planted bypass (test feeds the scanner a synthetic source text and asserts it is flagged; also a manual plant, recorded below).
- Mutation-prove every parity test family (break the op's shared code path so UI and MCP differ, or make MCP skip the op; see red; restore; record in this file).
- Rules: prove checks can fail (feedback_plans_that_cannot_fail); Godot headless: class registration/--check-only/never pkill broadly; one TestResult per case, no loops hiding coverage. New suites go in tests/run_tests.gd SUITES.
- Per area: add ops, route UI call sites, extend banned list, parity entries pass, `godot --headless --path . --check-only`-style parse check, run that area's existing suites (ONLY="a|b" tools/run_tests_parallel.sh) plus "mcp|mcp e2e|mcp parity|mcp coverage", commit on branch mcp-full, tick the box, add 1-line notes. Reply <=120 words. If nearing ~150k tokens: write HANDOVER.md and stop.

## AREAS (one agent at a time)
- [ ] A0 core: src/command/{ops,op_ctx}.gd, McpCore run_operation + list/describe, get_room_results/get_sheet/get_curves skeleton, parity+coverage test harness, move existing project ops (rename, delete, swap/add/remove, payload, create_project/part) into the registry, UI call sites for those routed
- [ ] A1 projects: duplicate, restore/empty trash, save, undo/redo, frame swap
- [ ] A2 config (rates/expo, ports, failsafe, spin), PID tune, fit (camera tilt, tweaks), harness (battery offset, overrides), printing settings/records
- [ ] A3 frame editor + frame workbench (drill/pocket/plate/arms/cutter/stack/cage/import)
- [ ] A4 prop/motor/pack designers (all params, save/delete), blade library, pack charge
- [ ] A5 custom part edit/delete/trash
- [ ] A6 field (gates, courses, weather, site), conditions, studio logs
- [ ] A7 exports (STL, DXF, build/config sheets, specs) to agent-given path
- [ ] A8 reads (room figures, warnings by room, sheet text, print divergence, aero/thrust curves, sim/lap results, flight logs) + headless sim flight run
- [ ] A9 verify audit's unconfirmed rows by tracing, README (tool list + end-to-end example), full mutation proofs, full suite 0 failures

## NOTES
