class_name TestAnyPartMcp
extends RefCounted
## Any-part: MCP add_part / remove_part / swap_part(slot) go through PartEdit, the module the Design Space calls,
## so the project file an agent writes is byte-identical to the one a UI edit produces (parts, warnings).

const SCRATCH := "user://test_any_part_mcp"


static func run() -> Array:
	var r: Array = []
	var saved_root := ProjectLibrary.root
	_rm(ProjectSettings.globalize_path(SCRATCH))
	var core := McpCore.new(SCRATCH + "/builds", SCRATCH + "/parts.json")
	var catalog := PartsCatalog.load_default()
	var made := _call(core, "create_project", {"name": "Any A", "drone_class": "five_inch"})
	var id: String = made["result"]["id"]
	var path: String = made["result"]["path"]
	var rev := String(_call(core, "open_project", {"project": id})["result"]["revision"])

	# The UI side, on the same starting drone.
	var ui := DesignSession.default_for_class("five_inch")
	var battery := String(ui.selection["battery"])

	# add: a second battery (parallel by default)
	var add := _call(core, "add_part", {"project": id, "revision": rev, "category": "battery", "part_id": battery})
	var ui_add := PartEdit.add(ui, catalog, "battery", battery)
	r.append(TestResult.new("add_part: a second battery lands in battery#2, as PartEdit.add does",
		add["ok"] and ui_add["ok"] and String(add["result"]["edit"]["slot"]) == "battery#2" and String(ui_add["slot"]) == "battery#2",
		str(add.get("error", ""))))
	var proj := ProjectContainer.open(path).project
	r.append(TestResult.new("add_part: the file's parts equal the UI session's selection", proj.parts == ui.selection, "%s vs %s" % [proj.parts, ui.selection]))
	r.append(TestResult.new("add_part: the warnings equal PartEdit's (byte for byte)",
		JSON.stringify(add["result"]["edit"]["warnings"]) == JSON.stringify(ui_add["warnings"]), ""))
	rev = String(add["result"]["revision"])

	# remove: the camera, then a REQUIRED part (battery) - never refused
	var rm := _call(core, "remove_part", {"project": id, "revision": rev, "slot": "camera"})
	PartEdit.remove(ui, catalog, "camera")
	r.append(TestResult.new("remove_part: camera comes off, file equals the UI's selection",
		rm["ok"] and ProjectContainer.open(path).project.parts == ui.selection, str(rm.get("error", ""))))
	rev = String(rm["result"]["revision"])
	# the second pack goes first (its pack would keep the drone flying), then the primary
	var rm_2 := _call(core, "remove_part", {"project": id, "revision": rev, "slot": "battery#2"})
	PartEdit.remove(ui, catalog, "battery#2")
	rev = String(rm_2["result"]["revision"])
	var rm_b := _call(core, "remove_part", {"project": id, "revision": rev, "slot": "battery"})
	var ui_b := PartEdit.remove(ui, catalog, "battery")
	r.append(TestResult.new("remove_part: a required part (battery) is removable and warns it cannot fly, same as the UI",
		rm_b["ok"] and JSON.stringify(rm_b["result"]["edit"]["warnings"]) == JSON.stringify(ui_b["warnings"])
		and ProjectContainer.open(path).project.parts == ui.selection, str(rm_b.get("error", ""))))
	rev = String(rm_b["result"]["revision"])
	var res := _call(core, "get_results", {"project": id})
	r.append(TestResult.new("get_results: a drone with no battery still reports (never blocks), can_hover false",
		res["ok"] and res["result"]["results"]["can_hover"] == false, str(res.get("error", ""))))

	# refusals are the true impossibilities only
	var fr := _call(core, "remove_part", {"project": id, "revision": rev, "slot": "frame"})
	r.append(TestResult.new("remove_part: the frame is refused with a reason", not fr["ok"] and String(fr.get("error", "")).contains("frame"), str(fr.get("error", ""))))
	var nothing := _call(core, "remove_part", {"project": id, "revision": rev, "slot": "battery#7"})
	r.append(TestResult.new("remove_part: an unknown slot is refused", not nothing["ok"], ""))
	var rejects_stale := _call(core, "remove_part", {"project": id, "revision": "deadbeef", "slot": "camera"})
	r.append(TestResult.new("remove_part: a stale revision is refused like every write", not rejects_stale["ok"], ""))

	# swap on an extra slot
	var back := _call(core, "add_part", {"project": id, "revision": rev, "category": "battery", "part_id": battery})
	r.append(TestResult.new("add_part: a removed battery goes back into the primary slot",
		back["ok"] and String(back["result"]["edit"]["slot"]) == "battery", str(back.get("error", ""))))

	ProjectLibrary.root = saved_root
	_rm(ProjectSettings.globalize_path(SCRATCH))
	return r


static func _call(core: McpCore, tool_name: String, args: Dictionary = {}) -> Dictionary:
	return JSON.parse_string(JSON.stringify(core.handle({"id": 1, "tool": tool_name, "args": args})))


static func _rm(dir: String) -> void:
	OS.execute("rm", ["-rf", dir])
