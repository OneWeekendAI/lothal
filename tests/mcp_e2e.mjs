// End to end: spawns the real Node MCP server (which spawns the real headless Godot bridge) against a
// scratch data dir, and speaks JSON-RPC to it. Exit 0 and a final line "E2E OK" when every check passes.
// usage: node tests/mcp_e2e.mjs <scratch dir> [godot binary]   (or env LOTHAL_GODOT)
import { spawn } from "node:child_process";
import { createInterface } from "node:readline";
import { fileURLToPath } from "node:url";
import { dirname, resolve } from "node:path";
import { writeFileSync } from "node:fs";
const here = dirname(fileURLToPath(import.meta.url));
const scratch = resolve(process.argv[2]);
const srv = spawn("node", [resolve(here, "../mcp/lothal-mcp.mjs")], {
  stdio: ["pipe", "pipe", "inherit"],
  env: { ...process.env, LOTHAL_GODOT: process.env.LOTHAL_GODOT || process.argv[3], LOTHAL_PROJECT_DIR: scratch + "/builds", LOTHAL_PARTS_FILE: scratch + "/parts.json", LOTHAL_DATA_DIR: scratch + "/data" } });
const waiting = new Map(); let id = 0;
createInterface({ input: srv.stdout }).on("line", (l) => { const m = JSON.parse(l); waiting.get(m.id)?.(m); });
const rpc = (method, params) => new Promise((res) => { const i = ++id; waiting.set(i, res); srv.stdin.write(JSON.stringify({ jsonrpc: "2.0", id: i, method, params }) + "\n"); });
const tool = async (name, args) => { const r = await rpc("tools/call", { name, arguments: args }); return { err: !!r.result.isError, body: JSON.parse(r.result.content[0].text) }; };
const fails = [];
const check = (name, ok, detail = "") => { console.log(`${ok ? "PASS" : "FAIL"} ${name} ${detail}`); if (!ok) fails.push(name); };

const init = await rpc("initialize", { protocolVersion: "2024-11-05", capabilities: {}, clientInfo: { name: "e2e", version: "0" } });
check("initialize", init.result.serverInfo.name === "lothal");
const list = await rpc("tools/list", {});
const names = list.result.tools.map((t) => t.name);
check("tools/list has all tools incl. the generic six", ["list_projects","open_project","create_project","rename_project","delete_project","list_parts","get_part","swap_part","add_part","remove_part","create_part","set_payload","get_results","run_check","list_operations","describe_operation","run_operation","get_room_results","get_sheet","get_curves"].every((n) => names.includes(n)), names.join(","));
check("ping", !(await rpc("ping", {})).error);
const hex = await tool("create_project", { name: "E2E hex", arm_count: 6 });
check("create_project hex", !hex.err && hex.body.results.motor_count === 6, JSON.stringify(hex.body).slice(0, 120));
const ids = hex.body.results.warnings.map((w) => w.id);
check("hex has a motor-out warning over the wire", ids.some((i) => i.startsWith("motor_out_")), ids.join(","));
const rev0 = hex.body.revision;
const a = await tool("rename_project", { project: hex.body.id, revision: rev0, name: "E2E renamed" });
check("rename with the held revision", !a.err && a.body.revision !== rev0);
const stale = await tool("rename_project", { project: hex.body.id, revision: rev0, name: "again" });
check("stale revision refused", stale.err && stale.body.error.startsWith("changed by app, re-read") && stale.body.revision === a.body.revision, stale.body.error);
const res = await tool("get_results", { project: "E2E renamed" });
check("get_results by name", !res.err && res.body.results.auw_g > 100);
const ops = await tool("list_operations", {});
check("list_operations over the wire lists the registry", !ops.err && ops.body.operations.some((o) => o.name === "swap_part") && ops.body.operations.length >= 16, JSON.stringify(ops.body).slice(0, 100));
const desc = await tool("describe_operation", { name: "rename_project" });
check("describe_operation gives the schema and envelope", !desc.err && desc.body.args.name.required === true && desc.body.envelope.includes("revision"));
const ren = await tool("run_operation", { name: "rename_project", args: { name: "Via run_operation" }, project: hex.body.id, revision: a.body.revision });
check("run_operation runs a registry op and returns a new revision", !ren.err && ren.body.revision !== a.body.revision && ren.body.project.name === "Via run_operation", JSON.stringify(ren.body).slice(0, 100));
const badArg = await tool("run_operation", { name: "rename_project", args: { nme: "x" }, project: hex.body.id, revision: ren.body.revision });
check("run_operation refuses an argument the schema does not know", badArg.err && badArg.body.error.includes("unknown argument"), badArg.body.error);
const room = await tool("get_room_results", { project: hex.body.id, room: "nope" });
check("get_room_results is wired (unknown room names the known ones)", room.err && room.body.error.includes("unknown room") && room.body.error.includes("power"), room.body.error);
const power = await tool("get_room_results", { project: hex.body.id, room: "power" });
check("get_room_results power answers rows over the wire", !power.err && power.body.rows.length === 3, JSON.stringify(power.body).slice(0, 200));
const sim = await tool("run_operation", { name: "run_sim", args: { seconds: 1, pilot: "hover" }, project: hex.body.id });
check("run_sim answers over the wire", !sim.err && sim.body.ended === "time" && sim.body.gates > 0, JSON.stringify(sim.body).slice(0, 200));
const op = (name, args) => tool("run_operation", { name, args });
const firstId = async (category) => (await tool("list_parts", { category })).body.parts[0].part_id;
const motorMap = await op("get_part_motor_map", { part_id: await firstId("motor") });
check("get_part_motor_map answers a sweep by id over the wire", !motorMap.err && motorMap.body.run.x.length > 10 && motorMap.body.run.max_thrust_g > 0, JSON.stringify(motorMap.body).slice(0, 200));
const packChart = await op("get_part_pack_chart", { part_id: await firstId("battery"), current_a: 3 });
check("get_part_pack_chart answers a discharge by id over the wire", !packChart.err && packChart.body.run.v_live.length > 10 && packChart.body.run.run_time_s > 0, JSON.stringify(packChart.body).slice(0, 200));
const noPart = await op("get_part_motor_map", { part_id: "no_such_motor" });
check("an unknown part id is named in the error", noPart.err && noPart.body.error.includes("no_such_motor"), noPart.body.error);
// A v1 courses file: the server migrates it (parking 35 C on the site), then absorbs it, then finds nothing left.
writeFileSync(scratch + "/data/courses.json", JSON.stringify({ schema: 1, selected: "old", courses: [{ id: "old", name: "Old", gates: [{ position: [0, 2, -10], normal: [0, 0, 1], radius: 1 }], air: { elevation_m: 500, temperature_c: 35 } }] }));
const absorbed = await op("absorb_parked_temperatures", {});
check("absorb_parked_temperatures moves an old course's 35 C over the wire", !absorbed.err && absorbed.body.moved === true && absorbed.body.temperatures_c.site_old === 35, JSON.stringify(absorbed.body).slice(0, 200));
const field = await op("list_field", {});
check("and it is the saved, selected weather", !field.err && field.body.conditions.find((c) => c.id === field.body.selected_conditions)?.temperature_c === 35, JSON.stringify(field.body).slice(0, 300));
const absorbedAgain = await op("absorb_parked_temperatures", {});
check("a second absorb moves nothing", !absorbedAgain.err && absorbedAgain.body.moved === false);
const bogus = await rpc("tools/call", { name: "nope", arguments: {} });
check("unknown tool is a JSON-RPC error", !!bogus.error);
srv.stdin.end();
console.log(fails.length ? `E2E FAILED: ${fails.join("; ")}` : "E2E OK");
process.exit(fails.length ? 1 : 0);
