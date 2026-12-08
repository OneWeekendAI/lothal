class_name TestMcpParity
extends RefCounted
## PARITY of the command layer: for EVERY registered operation (Ops.names()) one TestResult, named after the op.
##
## One op, two paths, two scratch dirs built from the same fixture, the clock frozen (Project.frozen_now_iso):
##   path A = what the UI handlers do: a live DesignSession + OpCtx.for_session, Ops.run (which copies the session
##            back with OpCtx.sync_back), then the container write; file-level ops use Ops.run_on_file;
##   path B = McpCore.handle({tool: "run_operation", ...}), JSON round trip, as an agent calls it.
## Compared: the op's reply (JSON, sorted keys, dir and new project id normalised) and the bytes of every
## project file's members + the custom-parts file. (Whole-file bytes would differ by the zip's own mtime stamps.)
## An op with no `parity` entry, or whose example call does not succeed, FAILS its own result: a parity run over a
## refusal would be green and say nothing.
##
## PROOF THESE CAN FAIL: MCP_FULL_TRACKER.md, "Mutation proofs".

const SCRATCH := "user://test_mcp_parity"
const FROZEN := "2026-01-01T00:00:00Z"
const FIXTURE_ID := "parity_fixture"


static func run() -> Array:
	var r: Array = []
	var saved_root := ProjectLibrary.root
	var saved_clock := Project.frozen_now_iso
	Project.frozen_now_iso = FROZEN
	var names := Ops.names()
	for op_name in names:
		var problem: Variant = _one(String(op_name), {})
		# A script error inside _one returns null, which must read as a FAILURE, never as "no difference".
		r.append(TestResult.new("parity: %s (UI path == MCP path)" % op_name, problem is String and problem == "", str(problem)))
	# The comparator itself must be able to see a difference: the same op with a different argument on the MCP side.
	var seen: Variant = _one("rename_project", {"name": "A different name"})
	r.append(TestResult.new("parity comparator: a differing MCP call is reported as a mismatch", seen is String and seen != "", "no mismatch was reported"))
	r.append(TestResult.new("parity: one result per registered op (%d)" % names.size(), r.size() - 1 == names.size() and names.size() >= 16, "%d results for %d ops" % [r.size() - 1, names.size()]))
	_rm(ProjectSettings.globalize_path(SCRATCH))
	Project.frozen_now_iso = saved_clock
	ProjectLibrary.root = saved_root
	return r


## "" when the two paths agree, else what differed. `b_args` replaces the example args on the MCP side (the comparator check).
static func _one(op_name: String, b_args: Dictionary) -> Variant:
	var def := Ops.get_def(op_name)
	if def.is_empty() or not (def.get("parity", null) is Dictionary) or (def["parity"] as Dictionary).is_empty():
		return "op %s has no `parity` entry (fixture + example args)" % op_name
	var parity: Dictionary = def["parity"]
	var a := _world("a", String(parity["fixture"]))
	var b := _world("b", String(parity["fixture"]))
	var args_a: Dictionary = _resolve(parity["args"], a)
	var args_b: Dictionary = b_args if not b_args.is_empty() else _resolve(parity["args"], b)

	# --- path A: the UI ---
	ProjectLibrary.root = a["builds"]
	var pre: Array = parity.get("pre", [])
	var reply_a := _ui_path(def, a, args_a, pre)
	if not reply_a.get("ok", false):
		return "path A (UI) refused its own example: %s" % reply_a.get("error", "?")

	# --- path B: MCP ---
	var core := McpCore.new(b["builds"], b["parts"])
	core.tunes_path = b["dir"] + "/tunes.json"
	core.tweaks_path = b["dir"] + "/tweaks.json"
	core.frames_dir = b["dir"] + "/frames"
	core.charge_path = b["dir"] + "/charge.json"
	core.blades_dir = b["dir"] + "/blades"
	core.field_path = b["dir"] + "/courses.json"
	core.worlds_dir = b["dir"] + "/worlds"
	core.logs_dir = b["dir"] + "/logs"
	# The steps that give the op something to act on (an undo needs a swap before it) run first through the same core,
	# one call each, as an agent would: this is also what proves the server keeps undo history between calls.
	for step in pre:
		var step_def := Ops.get_def(String(step["op"]))
		var step_reply: Dictionary = core.handle({"id": 0, "tool": "run_operation", "args": {"name": step["op"], "args": _resolve(step["args"], b),
			"project": FIXTURE_ID, "revision": OpCtx.revision_of(b["fixture_path"])}})
		if not step_reply["ok"] or step_def.is_empty():
			return "path B (MCP) refused its setup step %s: %s" % [step["op"], step_reply.get("error", "?")]
	var request := {"name": op_name, "args": args_b}
	if def["target"] != "none":
		request["project"] = FIXTURE_ID
	if def["kind"] == "project":
		request["revision"] = OpCtx.revision_of(b["fixture_path"])
	var reply_b: Dictionary = JSON.parse_string(JSON.stringify(core.handle({"id": 1, "tool": "run_operation", "args": request})))
	if not reply_b["ok"]:
		return "path B (MCP) refused: %s" % reply_b.get("error", "?")

	# --- compare the reply ---
	var public_a: Dictionary = JSON.parse_string(JSON.stringify(McpCore._clean(McpCore._public(reply_a))))
	var public_b: Dictionary = (reply_b["result"] as Dictionary).duplicate(true)
	if def["kind"] == "project" and def["target"] == "project":
		for key in ["id", "revision", "project", "results"]:   # the envelope's additions, derived from the file
			public_b.erase(key)
		var rev_b := String(reply_b["result"]["revision"])
		if rev_b != OpCtx.revision_of(_only_project_file(b)):
			return "MCP reply's revision is not the file's SHA-256"
	var sa := _normal(public_a, a, "")
	var sb := _normal(public_b, b, "")
	if sa != sb:
		return "replies differ:\nUI  %s\nMCP %s" % [sa.left(400), sb.left(400)]

	# --- compare the files ---
	var fa := _files(a)
	var fb := _files(b)
	if fa.keys() != fb.keys():
		return "different files written: UI %s vs MCP %s" % [str(fa.keys()), str(fb.keys())]
	if op_name.begins_with("export_") or def["kind"] == "export":   # an export that wrote nothing on both paths would compare equal
		var wrote := 0
		for key in fa:
			if String(key).begins_with("out/") and String(fa[key]).length() > 0:
				wrote += 1
		if wrote == 0:
			return "the export wrote no (or only empty) file under out/"
	for key in fa:
		if fa[key] != fb[key]:
			return "file %s differs between the UI path and the MCP path" % key
	return ""


# ---------------------------------------------------------------------------
# Path A
# ---------------------------------------------------------------------------

static func parity_mode(def: Dictionary) -> String:
	return String((def["parity"] as Dictionary).get("frame_ui", ""))


## The workbench's way: it holds the open document (OpCtx.frame_doc) and edits it in place, then Save writes it.
static func _frame_ui(def: Dictionary, ctx: OpCtx, args: Dictionary) -> Dictionary:
	ctx.frame_persist = false
	var out: Dictionary
	match parity_mode(def):
		"live":
			if args.has("frame"):
				ctx.frame_doc = FrameLibrary.load_frame(FrameLibrary.path_for(String(args["frame"]), ctx.frames_dir))
			out = Ops.run(def["name"], ctx, args)
		"created":
			out = Ops.run(def["name"], ctx, args)
			if out["ok"]:
				ctx.frame_doc = out["_document"]
		"live_nosave":   # an export reads the open document and leaves the library alone
			ctx.frame_doc = FrameLibrary.load_frame(FrameLibrary.path_for(String(args["frame"]), ctx.frames_dir))
			return Ops.run(def["name"], ctx, args)
		"doc_arg":
			ctx.frame_doc = AirframeDocument.from_dictionary(args["document"])
			out = Ops.run(def["name"], ctx, {})
	if out["ok"] and def["name"] != "frame_save":
		var saved := Ops.run("frame_save", ctx, {})
		if not saved["ok"]:
			return saved
	return out


## Where the Field room, its worlds and the Studio's logs live in a scratch world.
static func _field_paths(ctx: OpCtx, w: Dictionary) -> void:
	ctx.field_path = w["dir"] + "/courses.json"
	ctx.worlds_dir = w["dir"] + "/worlds"
	ctx.logs_dir = w["dir"] + "/logs"


static func _ui_path(def: Dictionary, w: Dictionary, args: Dictionary, pre: Array = []) -> Dictionary:
	var op_name: String = def["name"]
	var catalog := PartsCatalog.load_with_custom(w["parts"])
	match String(def["target"]):
		"none":
			var plain := OpCtx.for_file("", w["builds"], w["parts"], catalog, false)
			plain.frames_dir = w["dir"] + "/frames"
			plain.tweaks_path = w["dir"] + "/tweaks.json"
			plain.tunes_path = w["dir"] + "/tunes.json"
			plain.charge_path = w["dir"] + "/charge.json"
			plain.blades_dir = w["dir"] + "/blades"
			_field_paths(plain, w)
			for step in pre:
				var done: Dictionary = Ops.run(String(step["op"]), plain, _resolve(step["args"], w))
				if not done["ok"]:
					return {"ok": false, "error": "setup step %s refused: %s" % [step["op"], done.get("error", "?")]}
			if parity_mode(def) != "":
				return _frame_ui(def, plain, args)
			return Ops.run(op_name, plain, args)
		"file":
			return Ops.run_on_file(op_name, OpCtx.for_file(w["fixture_path"], w["builds"], w["parts"], catalog, false), args)
	# A project: the UI holds a live session over the project; Ops.run copies it back; the container is written.
	var ctx := OpCtx.for_file(w["fixture_path"], w["builds"], w["parts"], catalog)
	ctx.tunes_path = w["dir"] + "/tunes.json"
	ctx.tweaks_path = w["dir"] + "/tweaks.json"
	ctx.frames_dir = w["dir"] + "/frames"
	ctx.charge_path = w["dir"] + "/charge.json"
	ctx.blades_dir = w["dir"] + "/blades"
	_field_paths(ctx, w)
	ctx.session = DesignSession.from_project(ctx.project)
	for step in pre:
		var done: Dictionary = Ops.run(String(step["op"]), ctx, _resolve(step["args"], w))
		if not done["ok"]:
			return {"ok": false, "error": "setup step %s refused: %s" % [step["op"], done.get("error", "?")]}
	var out := Ops.run(op_name, ctx, args)
	if out["ok"] and def["kind"] == "project":
		ctx.container.write("", w["parts"])
	return out


# ---------------------------------------------------------------------------
# Worlds, fixtures, placeholders
# ---------------------------------------------------------------------------

## A scratch dir with the fixture project saved in it.
static func _world(tag: String, fixture: String) -> Dictionary:
	var dir := ProjectSettings.globalize_path("%s/%s" % [SCRATCH, tag])
	_rm(dir)
	DirAccess.make_dir_recursive_absolute(dir + "/builds")
	var w := {"dir": dir, "builds": dir + "/builds", "parts": dir + "/parts.json", "fixture_path": ""}
	if fixture == "designs":   # a saved prop, motor and pack in the parts file, a pack charge, and a blade in the blade folder
		_designs_world(w)
	if fixture == "field":   # two sites + courses, a calm 30 C set, a world, two flight logs
		_field_world(w)
	if fixture == "field_parked":   # the same, with a temperature an old course left on the open site
		_field_world(w)
		var sites_file := SiteLibrary.path_beside(w["dir"] + "/courses.json")
		var sites := SiteLibrary.load_from(sites_file)
		sites.site(Site.DEFAULT_ID).parked_temperature_c = 35.0
		assert(sites.save(sites_file))
	if fixture == "custom_parts":   # two saved ESCs, one of them already deleted into the parts trash
		_custom_parts_world(w)
	if fixture == "frames":   # one drawn frame in the library, under a fixed id
		var drawn := FrameLayouts.build("quad_x")
		drawn.id = "parity_frame"
		drawn.name = "Parity frame"
		drawn.cutting_bit_mm = 6.0   # a fat bit, and an L-shaped plate whose inside corner it cannot follow
		drawn.plates.append(AirframeDocument.make_plate(PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(40, 10), Vector2(10, 10), Vector2(10, 40), Vector2(0, 40)]), [], 2.0, 0.0, AirframeDocument.ROLE_BOTTOM))
		assert(FrameLibrary.save(drawn, dir + "/frames"))
		w["frame_doc"] = drawn
	if fixture == "quad" or fixture == "five" or fixture == "heavy_loaded" or fixture == "trashed" or fixture == "versioned":
		ProjectLibrary.root = w["builds"]
		var project := ProjectLibrary.starting_project("Parity quad") if fixture == "quad" \
			else (DroneClass.starting_project("five_inch", "Parity five") if fixture == "five" else DroneClass.starting_project("heavy_lift_x8", "Parity heavy"))
		project.project_id = FIXTURE_ID
		if fixture == "heavy_loaded":   # an overloaded heavy-lift, so there is something to suggest
			project.payload = {"kind": "payload_custom", "mass_g": 22000.0}
		if fixture == "versioned":
			project.add_version("fixture version")
		var path := ProjectLibrary.path_for(project)
		assert(ProjectContainer.make(project).write(path, w["parts"]))
		w["fixture_path"] = path
		if fixture == "trashed":   # the project is in the trash folder, with its sidecar
			ProjectLibrary.delete(path)
	return w


## One saved prop, motor and pack (through the ops that make them), a partly used pack, one library blade.
static func _designs_world(w: Dictionary) -> void:
	var ctx := OpCtx.for_file("", w["builds"], w["parts"], PartsCatalog.load_with_custom(w["parts"]), false)
	ctx.charge_path = w["dir"] + "/charge.json"
	ctx.blades_dir = w["dir"] + "/blades"
	var prop := PropellerDocument.from_catalog_prop(ctx.get_catalog().get_part(String(ctx.get_catalog().list_category("propeller")[0]["part_id"])))
	prop.name = "Fixture prop"
	assert(Ops.run("save_prop", ctx, {"document": prop.to_dictionary(), "hub_g": 1.0})["ok"])
	assert(Ops.run("save_motor", ctx, {"design": {"name": "Fixture motor", "size": "2207", "kv": 1960}})["ok"])
	var pack: Dictionary = {"name": "Fixture pack", "series": 4, "parallel": 1, "cell_id": String(CellLibrary.load_default().cells()[0].get("cell_id", ""))}
	var saved := Ops.run("save_pack", ctx, {"design": pack})
	assert(saved["ok"])
	assert(Ops.run("set_pack_charge", ctx, {"part_id": saved["part_id"], "used_mah": 100.0})["ok"])
	prop.id = "parity_blade"
	assert(BladeLibrary.save(prop, ctx.blades_dir))


static func _field_world(w: Dictionary) -> void:
	var courses_path: String = w["dir"] + "/courses.json"
	var courses := CourseLibrary.with_default()
	var sites := SiteLibrary.with_default()
	sites.select(Site.DEFAULT_ID)
	var second := courses.create("Second")
	second.site_id = sites.create("Second").site_id
	courses.select(GateCourse.DEFAULT_ID)
	sites.select(Site.DEFAULT_ID)
	var conditions := ConditionsLibrary.with_default()
	conditions.at_temperature(30.0)
	assert(courses.save(courses_path) and sites.save(SiteLibrary.path_beside(courses_path)) and conditions.save(ConditionsLibrary.path_beside(courses_path)))
	var worlds := WorldLibrary.load_dir(w["dir"] + "/worlds")
	var world := WorldPresets.illinois_corn_july()
	world.world_id = "parity_world"
	world.world_name = "Parity world"
	world.terrain = Terrain.flat(200.0, 300.0, 0.0, 0.0)
	world.origin_elevation_m = 120.0
	assert(worlds.put(world))
	DirAccess.make_dir_recursive_absolute(w["dir"] + "/logs")
	for stamp in ["000001", "000002"]:
		var f := FileAccess.open("%s/logs/flight-20260101-%s.csv" % [w["dir"], stamp], FileAccess.WRITE)
		f.store_line('#{"duration_s": 12.5, "discontinuities": 0, "aircraft": {"fingerprint": "frame/motor/prop/esc/fc/battery"}}')
		f.store_line("t,x")
		f.store_line("0,0")
		f.close()


static func _custom_parts_world(w: Dictionary) -> void:
	var ctx := OpCtx.for_file("", w["builds"], w["parts"], null, false)
	for name in ["Fixture esc kept", "Fixture esc gone"]:
		assert(Ops.run("save_custom_part", ctx, {"category": "esc", "record": _esc_record(name)})["ok"])
	assert(Ops.run("delete_custom_part", ctx, {"category": "esc", "part_id": CustomEscs.id_for("Fixture esc gone")})["ok"])


static func _esc_record(name: String) -> Dictionary:
	return CustomEscs.make_record(name, 35.0, 45.0, 4, 8.0, "30.5x30.5", "3-6S", "DShot", "parity fixture")


static func _only_project_file(w: Dictionary) -> String:
	for f in DirAccess.get_files_at(w["builds"]):
		if f.ends_with(".lothal"):
			return "%s/%s" % [w["builds"], f]
	return ""


## "$NAME" strings in the example args are filled from the world's own catalog / fixture.
static func _resolve(value: Variant, w: Dictionary) -> Variant:
	if value is Dictionary:
		var d := {}
		for k in value:
			d[k] = _resolve(value[k], w)
		return d
	if value is String and (value as String).begins_with("$OUT"):   # a file the op exports, inside this world
		return (value as String).replace("$OUT", "%s/out" % w["builds"])
	if value is String and (value as String).begins_with("$"):
		var catalog := PartsCatalog.load_with_custom(w["parts"])
		match String(value):
			"$ALT_MOTOR":
				for p in catalog.list_category("motor"):
					if String(p["part_id"]) != ReferenceBuild.MOTOR_ID:
						return String(p["part_id"])
			"$MOTOR_RECORD":
				var template: Dictionary = catalog.get_part(String(catalog.list_category("motor")[0]["part_id"])).duplicate(true)
				template.erase("part_id")
				template["name"] = "Parity motor"
				return template
			"$ALT_FRAME":
				for p in catalog.list_category("frame"):
					if String(p["part_id"]) != ReferenceBuild.FRAME_ID:
						return String(p["part_id"])
			"$PRINTED_PART":
				var build := DesignSession.from_project(ProjectContainer.open(w["fixture_path"]).project).build(catalog)
				return String(PrintedParts.for_build(build)[0]["id"])
			"$FRAME_ARM", "$FRAME_ARM_X", "$FRAME_ARM_Y", "$FRAME_HOLE", "$FRAME_POCKET_A", "$FRAME_POCKET_B", "$FRAME_BOTTOM", "$FRAME_DOC_MOVED", "$FRAME_SVG":
				return _frame_placeholder(String(value), w, catalog)
			"$PROP_DOC":
				var prop: Dictionary = catalog.get_part(String(catalog.list_category("propeller")[0]["part_id"]))
				var drawn := PropellerDocument.from_catalog_prop(prop)
				drawn.name = "Parity prop"
				return drawn.to_dictionary()
			"$MAKEABLE_PROP":   # a blade thick enough for the printer (the shelf's own is too thin to make)
				var thick := PropellerDocument.from_catalog_prop(catalog.get_part("prop_8x45x3"))
				thick.name = "Parity makeable"
				thick.thickness_ratio = 0.15
				return thick.to_dictionary()
			"$BLADE_DOC":
				var blade := PropellerDocument.from_catalog_prop(catalog.get_part(String(catalog.list_category("propeller")[0]["part_id"])))
				blade.id = "parity_new_blade"
				blade.name = "Parity new blade"
				return blade.to_dictionary()
			"$WORLD_DOC":
				var doc := WorldLibrary.load_dir(w["dir"] + "/worlds").world("parity_world").to_data()
				doc["name"] = "Parity world, edited"
				return doc
			"$CALM_SET":
				var sets := ConditionsLibrary.load_from(ConditionsLibrary.path_beside(w["dir"] + "/courses.json"))
				for id in sets.ids():
					if id != sets.selected_id:
						return id
			"$WORLD_TILE":
				return Marshalls.raw_to_base64(FileAccess.get_file_as_bytes("res://tests/fixtures/illinois_3dep.tif"))
			"$ESC_RECORD":
				return _esc_record("Parity esc")
			"$KEPT_ESC":
				return CustomEscs.id_for("Fixture esc kept")
			"$CELL_ID":
				return String(CellLibrary.load_default().cells()[0].get("cell_id", ""))
			"$SAVED_PROP":
				return String(CustomPropellers.load_from(w["parts"]).propellers()[0]["part_id"])
			"$SAVED_MOTOR":
				return String(CustomMotors.load_from(w["parts"]).motors()[0]["part_id"])
			"$SAVED_PACK":
				return String(DesignedPacks.load_from(w["parts"]).records()[0]["part_id"])
			"$SAVED_BLADE":
				return "parity_blade"
			"$VERSION_ID":
				return String(ProjectContainer.open(w["fixture_path"]).project.versions[0]["version_id"])
			"$FIRST_SUGGESTION":
				var session := DesignSession.from_project(ProjectContainer.open(w["fixture_path"]).project)
				return String(Suggestions.suggest(session, catalog, {})["items"][0]["id"])
		return value
	return value


## Frame placeholders: the world's frame document (a library frame, or the project's fitted frame) and a point on its first arm.
static func _frame_placeholder(key: String, w: Dictionary, _catalog: PartsCatalog) -> Variant:
	var doc: AirframeDocument = w.get("frame_doc", null)
	if doc == null and w["fixture_path"] != "":
		doc = DesignSession.from_project(ProjectContainer.open(w["fixture_path"]).project).frame_document()
	if doc == null:
		return -1
	var arm := -1
	var bottom := -1
	for i in doc.plates.size():
		var role := String((doc.plates[i] as Dictionary).get("role", ""))
		if role == AirframeDocument.ROLE_ARM and arm < 0:
			arm = i
		if role == AirframeDocument.ROLE_BOTTOM and bottom < 0:
			bottom = i
	var plate: Dictionary = doc.plates[maxi(arm, 0)]
	var root := AirframeDocument.point_of(plate.get("root_point", [0, 0]))
	var tip := AirframeDocument.point_of(plate.get("tip_point", [1, 0]))
	var mid := tip.normalized() * 91.0 if doc.id != "parity_frame" else root.lerp(tip, 0.55)
	var angle := (tip - root).angle()
	match key:
		"$FRAME_ARM": return arm
		"$FRAME_BOTTOM": return bottom
		"$FRAME_ARM_X": return mid.x
		"$FRAME_ARM_Y": return mid.y
		"$FRAME_HOLE": return AirframeDocument.plate_holes(plate).size()
		"$FRAME_POCKET_A": return [(mid + Vector2(-4, -2).rotated(angle)).x, (mid + Vector2(-4, -2).rotated(angle)).y]
		"$FRAME_POCKET_B": return [(mid + Vector2(4, 2).rotated(angle)).x, (mid + Vector2(4, 2).rotated(angle)).y]
		"$FRAME_DOC_MOVED":
			var moved := AirframeDocument.from_dictionary(doc.to_dictionary())
			moved.name = "Parity edited"
			FrameEdits.set_thickness(moved, maxi(arm, 0), AirframeDocument.plate_thickness_mm(plate) + 0.5)
			return moved.to_dictionary()
		"$FRAME_SVG":
			var svg: String = w["dir"] + "/in.svg"
			var f := FileAccess.open(svg, FileAccess.WRITE)
			f.store_string('<svg xmlns="http://www.w3.org/2000/svg" width="60mm" height="40mm" viewBox="0 0 60 40"><rect x="5" y="5" width="50" height="30"/></svg>')
			f.close()
			return svg
	return -1


# ---------------------------------------------------------------------------
# Comparison helpers
# ---------------------------------------------------------------------------

## JSON text with the two scratch dirs and the fresh project id unified.
static func _normal(value: Variant, w: Dictionary, _unused: String) -> String:
	var text := _frame_ids(_same_ids(JSON.stringify(_drop_clock(value), "", true)))
	text = text.replace(w["dir"], "<DIR>")
	for f in DirAccess.get_files_at(w["builds"]):
		if f.ends_with(".lothal") and f.get_basename() != FIXTURE_ID:
			text = text.replace(f.get_basename(), "<ID>")
	return text


static func _frame_ids(text: String) -> String:
	return RegEx.create_from_string("(frame|blade)_\\d+").sub(text, "$1_<N>", true)


## Version ids are random by design (ProjectSchema.new_id): two worlds saving "the same" version differ only there.
static func _same_ids(text: String) -> String:
	return RegEx.create_from_string("\"version_id\":\\s*\"[^\"]*\"").sub(text, "\"version_id\":\"<VID>\"", true)


## Fields that are wall-clock by nature.
static func _drop_clock(value: Variant) -> Variant:
	if value is Dictionary:
		var d := {}
		for k in value:
			if String(k) in ["elapsed_ms", "updated_unix", "revision", "deleted_at"]:
				continue
			d[k] = _drop_clock(value[k])
		return d
	if value is Array:
		return (value as Array).map(func(v): return _drop_clock(v))
	return value


## Every .lothal under the world (builds and trash), as {relative name: {member: text}}, plus the custom-parts file.
static func _files(w: Dictionary) -> Dictionary:
	var out := {}
	for sub in ["", "/trash"]:
		var dir: String = String(w["builds"]) + String(sub)
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".lothal"):
				var name: String = (String(sub) + "/" + f).replace(_new_id(w), "<ID>")
				out[name] = _members("%s/%s" % [dir, f], _new_id(w))
	for f in _all_files(String(w["builds"]) + "/out", ""):   # what an export op wrote at an agent-given path (one level of folders)
		out["out/" + f] = FileAccess.get_file_as_string("%s/out/%s" % [w["builds"], f])
	for f in DirAccess.get_files_at(String(w["dir"]) + "/frames"):   # the drawn-frame library (ids made from the clock are unified)
		out["frames/" + _frame_ids(f)] = _frame_ids(FileAccess.get_file_as_string("%s/frames/%s" % [w["dir"], f]))
	if FileAccess.file_exists(w["dir"] + "/tunes.json"):
		out["tunes.json"] = FileAccess.get_file_as_string(w["dir"] + "/tunes.json")
	if FileAccess.file_exists(w["dir"] + "/tweaks.json"):
		out["tweaks.json"] = FileAccess.get_file_as_string(w["dir"] + "/tweaks.json")
	if FileAccess.file_exists(w["dir"] + "/charge.json"):
		out["charge.json"] = FileAccess.get_file_as_string(w["dir"] + "/charge.json")
	for f in DirAccess.get_files_at(String(w["dir"]) + "/blades"):   # the blade library (copies get a clock id)
		out["blades/" + _frame_ids(f)] = _frame_ids(FileAccess.get_file_as_string("%s/blades/%s" % [w["dir"], f]))
	for name in ["courses.json", "courses_sites.json", "courses_conditions.json"]:   # the Field room's three files
		if FileAccess.file_exists("%s/%s" % [w["dir"], name]):
			out[name] = FileAccess.get_file_as_string("%s/%s" % [w["dir"], name])
	for sub in ["worlds", "logs"]:
		for f in DirAccess.get_files_at("%s/%s" % [w["dir"], sub]):
			out["%s/%s" % [sub, f]] = FileAccess.get_file_as_string("%s/%s/%s" % [w["dir"], sub, f])
	if FileAccess.file_exists(w["parts"]):
		out["parts.json"] = RegEx.create_from_string("\"deleted_at\":\\s*\\d+").sub(FileAccess.get_file_as_string(w["parts"]), "\"deleted_at\":0", true)   # the parts trash stamps the wall clock
	return out


static func _all_files(dir: String, prefix: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		out.append(prefix + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_all_files(dir + "/" + d, prefix + d + "/"))
	return out


static func _new_id(w: Dictionary) -> String:
	for f in DirAccess.get_files_at(w["builds"]):
		if f.ends_with(".lothal") and f.get_basename() != FIXTURE_ID:
			return f.get_basename()
	return "\u0001none"


static func _members(path: String, new_id: String) -> Dictionary:
	var zip := ZIPReader.new()
	var out := {}
	if zip.open(path) != OK:
		return {"unreadable": path}
	for member in zip.get_files():
		out[member] = _same_ids(zip.read_file(member).get_string_from_utf8().replace(new_id, "<ID>")).replace(String(path).get_base_dir().get_base_dir(), "<DIR>")
	zip.close()
	return out


static func _rm(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_rm(dir.path_join(d))
	DirAccess.remove_absolute(dir)
