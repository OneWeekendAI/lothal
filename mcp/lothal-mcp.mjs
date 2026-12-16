#!/usr/bin/env node
// Lothal MCP server: dependency-free stdio JSON-RPC 2.0 (initialize, tools/list, tools/call, ping).
// Every tool call is forwarded as one JSON line to a persistent headless Godot process
// (tools/mcp_bridge.gd) that runs the app's real code. Env: LOTHAL_GODOT, LOTHAL_PROJECT_DIR, LOTHAL_PARTS_FILE.
import { spawn } from "node:child_process";
import { createInterface } from "node:readline";
import { fileURLToPath } from "node:url";
import { dirname, resolve } from "node:path";

const repo = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const godotBin = process.env.LOTHAL_GODOT || "godot";

const obj = (properties, required = []) => ({ type: "object", properties, required, additionalProperties: false });
const S = { type: "string" }, N = { type: "number" };
const project = { type: "string", description: "project id (file stem from list_projects) or its exact name" };
const revision = { type: "string", description: "revision from open_project/get_results/the last write; refused with 'changed by app, re-read' if the file moved on" };
const TOOLS = [
  ["list_projects", "List the .lothal projects in the app's folder with id, name, AUW, revision.", obj({})],
  ["open_project", "Full state of a project (document, results incl. warnings) plus its revision.", obj({ project }, ["project"])],
  ["create_project", "Create a project, optionally from a drone class (`class_id`, canonical; `drone_class` is the same argument), with part overrides and/or an arm count (e.g. 6 for a hex).", obj({ name: S, class_id: S, drone_class: S, parts: { type: "object", description: "category -> part_id" }, arm_count: N }, [])],
  ["rename_project", "Rename a project (needs revision).", obj({ project, revision, name: S }, ["project", "revision", "name"])],
  ["delete_project", "Move a project to the app's trash (needs revision). Returns the trash path.", obj({ project, revision }, ["project", "revision"])],
  ["list_parts", "Search the parts catalog (shipped + custom). filters: {\"specs.kv\": {\"min\":2000,\"max\":2600}, \"name\": {\"contains\":\"T-Motor\"}, \"specs.x\": value}.", obj({ category: S, query: S, filters: { type: "object" }, limit: N })],
  ["get_part", "One catalog part's full record.", obj({ part_id: S }, ["part_id"])],
  ["swap_part", "Fit a part in a slot (a category, or \"battery#2\"; never refused for fit; warnings say what is wrong). Needs revision.", obj({ project, revision, category: S, part_id: S }, ["project", "revision", "category", "part_id"])],
  ["add_part", "Fit one MORE part of a category (a second battery is wired in parallel; extra camera/antenna/gps...), or put a removed part back. Never refused for fit. Needs revision.", obj({ project, revision, category: S, part_id: S }, ["project", "revision", "category", "part_id"])],
  ["remove_part", "Take a part off by slot (\"battery\", \"battery#2\", \"camera\"...). A required part (motor, prop, battery, ESC, FC) may be removed: the drone still builds and warns it cannot fly. Not the frame. Needs revision.", obj({ project, revision, slot: S }, ["project", "revision", "slot"])],
  ["create_part", "Create a custom part (saved to the app's custom parts file). Only true impossibilities are refused.", obj({ category: S, record: { type: "object" } }, ["category", "record"])],
  ["set_payload", "Set the payload, e.g. {\"kind\":\"payload_custom\",\"mass_g\":500}; {} clears. Needs revision.", obj({ project, revision, payload: { type: "object" } }, ["project", "revision", "payload"])],
  ["suggest", "Ranked, explained suggestions for the project (swap a part, or add one more battery): each is a real Build of the edit with a one-line reason, before/after figures and the exact edit. Optional focus: slot (\"battery\", \"esc\"...), category, or warning (a warning id from get_results). Pass suggestion (an id) for one candidate's preview. Writes nothing.", obj({ project, slot: S, category: S, warning: S, limit: N, suggestion: S }, ["project"])],
  ["apply_suggestion", "Make a suggestion (its id from suggest) through the same undoable PartEdit path as the app's Make it work. Needs the revision the list was made at; result.applied.matches_preview confirms the preview was what happened.", obj({ project, revision, suggestion: S }, ["project", "revision", "suggestion"])],
  ["predict_snapshot", "The numbers Lothal predicts for the project before it is flown (mass, hover throttle/current, flight time, top speed, static thrust per motor) with app version and date; for grading against real measurements.", obj({ project }, ["project"])],
  ["get_results", "AUW, thrust:weight, hover, flight time, top speed, can_hover and the warnings exactly as the app shows them.", obj({ project }, ["project"])],
  ["run_check", "Check a copy of the project at a payload mass and/or altitude, optionally with a short hover sim (hover_seconds). Writes nothing.", obj({ project, payload_mass_g: N, altitude_m: N, temperature_c: N, hover_seconds: N }, ["project"])],
  // ---- the command layer: every operation in one registry (src/command/), the same one the app's UI runs ----
  ["list_operations", "List every registered operation (name, area, kind, description) and the available room/sheet/curve readers. area filters. Operations not wrapped as a named tool are run with run_operation.", obj({ area: S })],
  ["describe_operation", "One operation's argument schema (types, required, enums) and what the envelope needs: `project` for ones that act on a project, `revision` for ones that change it.", obj({ name: S }, ["name"])],
  ["run_operation", "Run ANY registered operation by name with its args. A project-changing op needs project + revision (as for the named write tools); the reply carries the new revision, the project summary and results. Args are checked against the op's schema.", obj({ name: S, args: { type: "object", description: "the operation's own arguments (see describe_operation)" }, project, revision }, ["name"])],
  ["get_room_results", "The figures a room shows for a project (same function the room reads). Unknown rooms list the known ones.", obj({ project, room: S, args: { type: "object" } }, ["project", "room"])],
  ["get_sheet", "A text sheet the app shows or exports (build sheet, specs...) for a project.", obj({ project, kind: S, args: { type: "object" } }, ["project", "kind"])],
  ["get_curves", "Curve data a room plots (e.g. thrust, aero) for a project.", obj({ project, kind: S, args: { type: "object" } }, ["project", "kind"])],
].map(([name, description, inputSchema]) => ({ name, description, inputSchema }));

// ---- bridge ----
let child = null, nextId = 1, ready = null;
const pending = new Map();
function startBridge() {
  child = spawn(godotBin, ["--headless", "--path", repo, "--script", "res://tools/mcp_bridge.gd"], { stdio: ["pipe", "pipe", "pipe"], env: process.env });
  let readyResolve, readyReject;
  ready = new Promise((a, b) => { readyResolve = a; readyReject = b; });
  child.on("error", (e) => { readyReject(e); failAll(`cannot start Godot (${godotBin}): ${e.message}. Set LOTHAL_GODOT.`); child = null; });
  child.on("exit", (code) => { failAll(`Godot bridge exited (${code})`); child = null; });
  child.stderr.on("data", (d) => process.stderr.write(d));
  createInterface({ input: child.stdout }).on("line", (line) => {
    if (!line.startsWith("{")) return; // engine banner etc.
    let m; try { m = JSON.parse(line); } catch { return; }
    if (!m.mcp_bridge) return;
    if (m.ready) return readyResolve();
    const p = pending.get(m.id);
    if (p) { pending.delete(m.id); p(m); }
  });
}
function failAll(msg) { for (const [id, p] of pending) p({ ok: false, error: msg }); pending.clear(); }
async function callBridge(tool, args) {
  if (!child) startBridge();
  await ready;
  const id = nextId++;
  return new Promise((res) => { pending.set(id, res); child.stdin.write(JSON.stringify({ id, tool, args }) + "\n"); });
}

// ---- JSON-RPC ----
const send = (m) => process.stdout.write(JSON.stringify({ jsonrpc: "2.0", ...m }) + "\n");
async function handle(req) {
  const { id, method, params } = req;
  const isNote = id === undefined || id === null;
  try {
    switch (method) {
      case "initialize":
        return send({ id, result: { protocolVersion: params?.protocolVersion || "2024-11-05", capabilities: { tools: {} }, serverInfo: { name: "lothal", version: "0.1.0" } } });
      case "ping": return send({ id, result: {} });
      case "tools/list": return send({ id, result: { tools: TOOLS } });
      case "tools/call": {
        const name = params?.name;
        if (!TOOLS.some((t) => t.name === name)) return send({ id, error: { code: -32602, message: `unknown tool ${name}` } });
        const r = await callBridge(name, params.arguments || {});
        if (r.ok) return send({ id, result: { content: [{ type: "text", text: JSON.stringify(r.result) }] } });
        const body = { error: r.error, ...(r.revision ? { revision: r.revision } : {}), ...(r.details ? { details: r.details } : {}) };
        return send({ id, result: { isError: true, content: [{ type: "text", text: JSON.stringify(body) }] } });
      }
      default:
        if (!isNote) send({ id, error: { code: -32601, message: `method not found: ${method}` } });
    }
  } catch (e) { if (!isNote) send({ id, error: { code: -32603, message: String(e) } }); }
}
let chain = Promise.resolve();
createInterface({ input: process.stdin }).on("line", (line) => {
  if (!line.trim()) return;
  let req; try { req = JSON.parse(line); } catch { return send({ id: null, error: { code: -32700, message: "parse error" } }); }
  chain = chain.then(() => handle(req)); // in order: a write must finish before the next call reads
}).on("close", () => { chain.then(() => { child?.stdin.end(); setTimeout(() => process.exit(0), 200); }); });
