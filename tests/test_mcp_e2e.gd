class_name TestMcpE2e
extends RefCounted
## The whole chain for real: node (mcp/lothal-mcp.mjs) -> a second headless Godot (tools/mcp_bridge.gd) ->
## McpCore, in a scratch data dir passed by env (LOTHAL_PROJECT_DIR / LOTHAL_PARTS_FILE), so the builder's
## real user://builds is never read or written. Skipped LOUDLY (a failing result) when node is missing.

const SCRATCH := "user://test_mcp_e2e"


static func run() -> Array:
	var scratch := ProjectSettings.globalize_path(SCRATCH)
	TestMcp._rm(scratch)
	DirAccess.make_dir_recursive_absolute(scratch)
	var output: Array = []
	# The godot binary travels as an argument, not through `env`: Windows has no /usr/bin/env.
	var code := OS.execute("node", [ProjectSettings.globalize_path("res://tests/mcp_e2e.mjs"), scratch,
		OS.get_executable_path()], output, true)
	TestMcp._rm(scratch)
	var text := "\n".join(PackedStringArray(output))
	var tail := text.substr(maxi(0, text.length() - 900))
	return [TestResult.new("MCP end to end: node server + real godot bridge, all checks pass", code == 0 and text.contains("E2E OK"), "exit %d: %s" % [code, tail])]
