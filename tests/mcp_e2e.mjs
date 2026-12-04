// End to end: spawns the real Node MCP server (which spawns the real headless Godot bridge) against a
// scratch data dir, and speaks JSON-RPC to it. Exit 0 and a final line "E2E OK" when every check passes.
// usage: node tests/mcp_e2e.mjs <scratch dir>   (env LOTHAL_GODOT = godot binary)
import { spawn } from "node:child_process";
import { createInterface } from "node:readline";
import { fileURLToPath } from "node:url";
import { dirname, resolve } from "node:path";
const here = dirname(fileURLToPath(import.meta.url));
const scratch = resolve(process.argv[2]);
const srv = spawn("node", [resolve(here, "../mcp/lothal-mcp.mjs")], {
  stdio: ["pipe", "pipe", "inherit"],
  env: { ...process.env, LOTHAL_PROJECT_DIR: scratch + "/builds", LOTHAL_PARTS_FILE: scratch + "/parts.json" } });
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
check("tools/list has all 14 tools", ["list_projects","open_project","create_project","rename_project","delete_project","list_parts","get_part","swap_part","add_part","remove_part","create_part","set_payload","get_results","run_check"].every((n) => names.includes(n)), names.join(","));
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
const bogus = await rpc("tools/call", { name: "nope", arguments: {} });
check("unknown tool is a JSON-RPC error", !!bogus.error);
srv.stdin.end();
console.log(fails.length ? `E2E FAILED: ${fails.join("; ")}` : "E2E OK");
process.exit(fails.length ? 1 : 0);
