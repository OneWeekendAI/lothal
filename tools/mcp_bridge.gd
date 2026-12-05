extends SceneTree
## Persistent headless process behind the MCP server: one JSON request per stdin line, one JSON response
## per stdout line (tagged "mcp_bridge":1 so Node can tell it from the engine banner). Logs go to stderr.
## Env: LOTHAL_PROJECT_DIR (where .lothal files live; default the app's user://builds),
##      LOTHAL_PARTS_FILE (custom parts json; default the app's user://custom_parts.json).
##      LOTHAL_DATA_DIR (optional: keep EVERY other store - PID tunes, assembly tweaks, drawn frames, pack charge,
##      blade library, courses/sites/conditions, worlds, flight logs - inside this folder instead of the app's user:// data).
## Run: godot --headless --path <repo> --script res://tools/mcp_bridge.gd

func _init() -> void:
	var dir := OS.get_environment("LOTHAL_PROJECT_DIR")
	var parts := OS.get_environment("LOTHAL_PARTS_FILE")
	# Loaded at run time, not named: the native core must be registered before scripts that reach it compile.
	var core: RefCounted = load("res://src/mcp/mcp_core.gd").new(dir if dir != "" else "user://builds", parts if parts != "" else "user://custom_parts.json")
	var data := OS.get_environment("LOTHAL_DATA_DIR")
	if data != "":
		core.tunes_path = data + "/pid_tunes.json"
		core.tweaks_path = data + "/assembly_tweaks.json"
		core.frames_dir = data + "/frames"
		core.charge_path = data + "/pack_charge.json"
		core.blades_dir = data + "/blades"
		core.field_path = data + "/courses.json"
		core.worlds_dir = data + "/worlds"
		core.logs_dir = data + "/logs"
		DirAccess.make_dir_recursive_absolute(data)
	printerr("lothal mcp bridge ready, projects in ", ProjectSettings.globalize_path(core.root))
	print(JSON.stringify({"mcp_bridge": 1, "ready": true}))
	while true:
		var line := OS.read_string_from_stdin(16777216)
		if line == "":
			break
		line = line.strip_edges()
		if line == "":
			continue
		var parsed: Variant = JSON.parse_string(line)
		var reply: Dictionary
		if parsed is Dictionary:
			reply = core.handle(parsed)
		else:
			reply = {"ok": false, "error": "request is not a JSON object"}
		reply["mcp_bridge"] = 1
		print(JSON.stringify(reply))
	quit()
