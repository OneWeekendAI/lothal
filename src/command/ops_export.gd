class_name OpsExport
extends RefCounted
## Every file the UI's export buttons write (area A7), as kind "export" operations that write to a path the agent gives.
## Each calls the SAME function the button called (DesignBuildSheet.write, ConfigSheet.write, FrameExport.write /
## write_parts, PropExport.write, PropSheet / MotorSheet / PackSheet.to_text, PropulsionExport.write_mount_stack,
## StlWriter via PrintedParts.solid_for, PrintedExport.export_part); the UI handlers now pick a path and run these.
##
## Parent folders of the path are created. An export that cannot be made answers `error` with the writer's own words.
## The reply names what was written: `path` (absolute), and the figures each writer returns.
##
## Live objects (UI only, all optional in OpCtx): ctx.build (the room's own Build), ctx.motor_mesh (the open aircraft's
## motor), ctx.prop_shell (the open prop designer), ctx.frame_doc (the workbench's open document). MCP leaves them null
## and every op builds the same thing from the project / the arguments.
##
## Two project ops here also write into the design: export_printed_parts (every part, one record each, the STL kept
## under printed/ in the container) and the existing export_printed_part (OpsDesign) share `print_one`.


static func _a(type: String, description: String, required := false) -> Dictionary:
	return {"type": type, "required": required, "description": description}


static func _fail(message: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"error": message}
	out.merge(extra)
	return out


static func register() -> void:
	var path_arg := {"path": _a("string", "file to write (folders are created)", true)}
	Ops.register({"name": "export_build_sheet", "area": "export", "kind": "export", "target": "project",
		"description": "Write the Design Space's build sheet (markdown: parts, masses, harness, warnings) to `path`.",
		"args": path_arg, "apply": OpsExport._build_sheet, "parity": {"fixture": "quad", "args": {"path": "$OUT/build.md"}}})
	Ops.register({"name": "export_config_sheet", "area": "export", "kind": "export", "target": "project",
		"description": "Write the configurator sheet (motors, ports, failsafe, rates, tune, arming; markdown) to `path`.",
		"args": {"path": path_arg["path"], "name": _a("string", "the drone's name on the sheet (default: the project's)")}, "apply": OpsExport._config_sheet, "parity": {"fixture": "quad", "args": {"path": "$OUT/config.md"}}})
	Ops.register({"name": "export_frame", "area": "export", "kind": "export", "target": "none",
		"description": "Write a drawn frame (library id) as SVG (print sheet / cut sheet), DXF (cut file), STL (assembly), STEP (solids) or HTML (build sheet); the extension of `path` picks the format. layout: assembly (1:1, plates where drawn) or nest (cut sheet grid).",
		"args": {"path": _a("string", "file to write: .svg .dxf .stl .step or .html", true), "frame": _a("string", "the drawn frame's library id (list_frames)"),
			"layout": {"type": "string", "required": false, "description": "assembly (default) or nest", "enum": ["assembly", "nest"]}},
		"apply": OpsExport._frame, "parity": {"fixture": "frames", "frame_ui": "live_nosave", "args": {"frame": "parity_frame", "path": "$OUT/frame.svg", "layout": "nest"}}})
	Ops.register({"name": "export_fitted_frame", "area": "export", "kind": "export", "target": "project",
		"description": "Write the OPEN project's fitted frame (its own editable drawing, get_frame) as SVG, DXF, STL, STEP or HTML like export_frame; the extension of `path` picks the format. Refused for a class whose frame has no drawing.",
		"args": {"path": _a("string", "file to write: .svg .dxf .stl .step or .html", true),
			"layout": {"type": "string", "required": false, "description": "assembly (default) or nest", "enum": ["assembly", "nest"]}},
		"apply": OpsExport._fitted_frame, "parity": {"fixture": "five", "args": {"path": "$OUT/fitted.svg", "layout": "nest"}}})
	Ops.register({"name": "export_frame_parts", "area": "export", "kind": "export", "target": "none",
		"description": "Write every printable part of a drawn frame as its own STL into `dir` (a part that is not a closed solid is refused by name, the rest still write).",
		"args": {"dir": _a("string", "folder to write into", true), "base_name": _a("string", "file name prefix (default: the frame's name)"), "frame": _a("string", "the drawn frame's library id")},
		"apply": OpsExport._frame_parts, "parity": {"fixture": "frames", "frame_ui": "live_nosave", "args": {"frame": "parity_frame", "dir": "$OUT/parts", "base_name": "parity"}}})
	Ops.register({"name": "export_prop_stl", "area": "export", "kind": "export", "target": "none",
		"description": "Write a drawn prop as a printable STL with its bore (the prop designer's Make it tab).",
		"args": {"document": _a("object", "the drawn blade's PropellerDocument dictionary", true), "shaft_mm": _a("number", "motor shaft the bore fits, mm (default 5)"), "path": path_arg["path"]},
		"apply": OpsExport._prop_stl, "parity": {"fixture": "quad", "args": {"document": "$MAKEABLE_PROP", "shaft_mm": 5.0, "path": "$OUT/prop.stl"}}})
	Ops.register({"name": "export_prop_specs", "area": "export", "kind": "export", "target": "none",
		"description": "Write the prop's making sheet (text) to `path`.",
		"args": {"document": _a("object", "the drawn blade's PropellerDocument dictionary", true), "hub_g": _a("number", "hub grams"), "heavy_mg": _a("number", "heavy-blade structure input, mg"),
			"shaft_mm": _a("number", "shaft the bore fits, mm (0 / absent: the motor's, else assumed)"), "rpm": _a("number", "design rpm (default: the five-inch motor's design fraction)"), "path": path_arg["path"]},
		"apply": OpsExport._prop_specs, "parity": {"fixture": "quad", "args": {"document": "$PROP_DOC", "hub_g": 1.5, "heavy_mg": 12.0, "shaft_mm": 5.0, "path": "$OUT/prop.txt"}}})
	Ops.register({"name": "export_motor_specs", "area": "export", "kind": "export", "target": "none",
		"description": "Write the motor designer's buy-and-build sheet (text) for a motor design on a chosen prop and pack.",
		"args": {"design": _a("object", "{name, size, kv, poles, magnet, shaft_mm, mount, overrides} (save_motor's design)", true),
			"parts": _a("object", "{propeller, battery, frame?...}: part ids the sheet is flown on (default the reference build's)"), "path": path_arg["path"]},
		"apply": OpsExport._motor_specs, "parity": {"fixture": "quad", "args": {"design": {"name": "Parity designed", "size": "2306", "kv": 2400}, "path": "$OUT/motor.txt"}}})
	Ops.register({"name": "export_pack_specs", "area": "export", "kind": "export", "target": "none",
		"description": "Write the pack designer's buy-and-build sheet (text) for a pack design.",
		"args": {"design": _a("object", "save_pack's design: {name, series, parallel, cell_id | cell, ...}", true), "path": path_arg["path"]},
		"apply": OpsExport._pack_specs, "parity": {"fixture": "quad", "args": {"design": {"name": "Parity pack", "series": 6, "parallel": 2, "cell_id": "$CELL_ID"}, "path": "$OUT/pack.txt"}}})
	Ops.register({"name": "export_mount_stl", "area": "export", "kind": "export", "target": "project",
		"description": "Write the motor's mount stack (base, bell, adapter, shaft, nut) as an STL, on the aircraft's own assembly tweaks.",
		"args": path_arg, "apply": OpsExport._mount_stl, "parity": {"fixture": "quad", "args": {"path": "$OUT/mount.stl"}}})
	Ops.register({"name": "export_printed_stl", "area": "export", "kind": "export", "target": "project",
		"description": "Write one printed part's STL to `path` WITHOUT noting a print record (the Print tab's per-part button). part_id prop_guard needs `guard_id`, the guard fitted.",
		"args": {"part_id": _a("string", "a printed part id (get_decisions / Print tab: camera_mount, battery_pad, arm_guard, frame, prop_guard ...)", true),
			"guard_id": _a("string", "the guard part id, for part_id prop_guard"), "path": path_arg["path"]},
		"apply": OpsExport._printed_stl, "parity": {"fixture": "quad", "args": {"part_id": "$PRINTED_PART", "path": "$OUT/printed.stl"}}})
	Ops.register({"name": "export_printed_parts", "area": "export", "kind": "project", "target": "project", "syncs": true,
		"description": "Export every part this drone prints into `dir` and keep each in the design (printed/ in the file) with a print record (the project menu's Export printed parts). A refused part is named and refuses only itself.",
		"args": {"dir": _a("string", "folder to write the STLs into", true)},
		"apply": OpsExport._printed_parts, "parity": {"fixture": "quad", "args": {"dir": "$OUT"}}})


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

static func _session(ctx: OpCtx) -> DesignSession:
	return ctx.session_of() if ctx.session != null or ctx.project != null else null


## The Build the room shows: the UI's live one, or this design's own.
static func _build(ctx: OpCtx) -> Build:
	if ctx.build != null:
		return ctx.build
	var s := _session(ctx)
	return s.build(ctx.get_catalog()) if s != null else null


static func _prepare(path: String) -> String:
	if path.strip_edges() == "":
		return "give a file path"
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	return ""


static func _wrote(path: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"path": ProjectSettings.globalize_path(path)}
	out.merge(extra)
	return out


static func _write_text(path: String, text: String) -> Dictionary:
	var bad := _prepare(path)
	if bad != "":
		return _fail(bad)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return _fail("NOT EXPORTED: could not write %s" % path)
	f.store_string(text)
	f.close()
	return _wrote(path)


## `StlWriter`'s report as an op reply: the refusal's own words are the error.
static func _stl_reply(result: Dictionary, path: String) -> Dictionary:
	if not bool(result["ok"]):
		return _fail("NOT EXPORTED: %s" % String(result["reason"]))
	return _wrote(path, {"volume_mm3": float(result.get("volume_mm3", 0.0))})


static func _project_name(ctx: OpCtx) -> String:
	return ctx.project.name if ctx.project != null else "Design"


# ---------------------------------------------------------------------------
# Sheets
# ---------------------------------------------------------------------------

static func _build_sheet(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no design is open")
	var bad := _prepare(String(args["path"]))
	if bad != "":
		return _fail(bad)
	if not DesignBuildSheet.write(s, ctx.get_catalog(), _project_name(ctx), String(args["path"]), Time.get_date_string_from_system()):
		return _fail("NOT EXPORTED: the build sheet could not be written to %s" % args["path"])
	return _wrote(String(args["path"]))


static func _config_sheet(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var build := _build(ctx)
	if build == null:
		return _fail("this design does not build")
	var bad := _prepare(String(args["path"]))
	if bad != "":
		return _fail(bad)
	var date := Time.get_date_string_from_system()
	if not ConfigSheet.write(build, String(args.get("name", _project_name(ctx))), String(args["path"]), date):
		return _fail("NOT EXPORTED: the config sheet could not be written to %s" % args["path"])
	return _wrote(String(args["path"]))


# ---------------------------------------------------------------------------
# Frame
# ---------------------------------------------------------------------------

static func _frame_document(ctx: OpCtx, args: Dictionary) -> Variant:
	if ctx.frame_doc != null:
		return ctx.frame_doc
	if String(args.get("frame", "")) == "":
		return _fail("pass `frame` (a drawn frame's id, list_frames)")
	var doc := OpsFrame._load(ctx, String(args["frame"]))
	if doc == null:
		return _fail("no drawn frame \"%s\" (list_frames)" % String(args["frame"]))
	return doc


static func _fitted_frame(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var session := ctx.session_of()
	var doc := session.frame_document() if session != null else null
	if doc == null:
		return _fail("this project's frame has no drawing to export (get_frame says why)")
	var b: Build = ctx.build if ctx.build != null else session.build(ctx.get_catalog())
	var motor: Variant = null
	if b != null:
		motor = HardwareStrength.motor_screw_spec(b)
	return _write_frame(doc, args, motor)


static func _frame(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var doc: Variant = _frame_document(ctx, args)
	if doc is Dictionary:
		return doc
	# The room's live build (UI) prices the motor's screws like the Hardware tab; a frame exported by id has no build.
	var motor: Variant = null
	if ctx.build != null:
		motor = HardwareStrength.motor_screw_spec(ctx.build)
	return _write_frame(doc, args, motor)


## The build sheet's motor screws, as the Hardware tab reads them: `motor_screw_spec` of the build, null when none is known.
static func _write_frame(doc: AirframeDocument, args: Dictionary, motor: Variant = null) -> Dictionary:
	var path := String(args["path"])
	if not path.get_extension().to_lower() in ["svg", "dxf", "stl", "step", "stp", "html"]:
		return _fail("the path must end in .svg, .dxf, .stl, .step or .html (it picks the format)")
	var bad := _prepare(path)
	if bad != "":
		return _fail(bad)
	if not FrameExport.write(doc, path, String(args.get("layout", FrameExport.LAYOUT_ASSEMBLY)), motor):
		return _fail("COULD NOT WRITE %s." % path)
	return _wrote(path, {"format": path.get_extension().to_lower(), "frame": doc.name})


static func _frame_parts(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var doc: Variant = _frame_document(ctx, args)
	if doc is Dictionary:
		return doc
	var base := String(args.get("base_name", ""))
	if base == "":
		base = (doc as AirframeDocument).name.to_snake_case()
	var results := FrameExport.write_parts(doc, String(args["dir"]), base)
	var refused: Array = []
	var written: Array = []
	for entry in results:
		if bool(entry["ok"]):
			written.append(ProjectSettings.globalize_path(String(entry["path"])))
		else:
			refused.append(str(entry["reason"]))
	if written.is_empty() and not refused.is_empty():
		return _fail("REFUSED %d of %d parts: %s" % [refused.size(), results.size(), "; ".join(PackedStringArray(refused))])
	return {"dir": ProjectSettings.globalize_path(String(args["dir"])), "written": written, "refused": refused, "parts": results.size()}


# ---------------------------------------------------------------------------
# Prop, motor, pack
# ---------------------------------------------------------------------------

static func _prop_stl(_ctx: OpCtx, args: Dictionary) -> Dictionary:
	var doc := PropellerDocument.from_dictionary(args["document"])
	var bore := float(args.get("shaft_mm", 5.0)) + 2.0 * PrintSettings.DEFAULT_CLEARANCE_MM   # PropDesigner.bore_mm
	var bad := _prepare(String(args["path"]))
	if bad != "":
		return _fail(bad)
	var done := PropExport.write(doc, bore, String(args["path"]))
	if not bool(done["ok"]):
		return _fail(String(done["reason"]))
	return _wrote(String(args["path"]), {"bore_mm": bore})


## The three spec sheets' text (what the designers' Copy button and the exports write; get_sheet returns it too).
## -> the text, or {"error"}.
static func prop_specs_text(ctx: OpCtx, args: Dictionary) -> Variant:
	var shell: PropDesigner = ctx.prop_shell
	var made := false
	if shell == null:
		shell = PropDesigner.new(ctx.get_catalog(), ctx.materials)
		made = true
		shell.doc = PropellerDocument.from_dictionary(args["document"])
		shell.hub_g = float(args.get("hub_g", shell.hub_g))
		shell.structure.heavy_mg = float(args.get("heavy_mg", CustomPropellers.DEFAULT_HEAVY_MG))
		shell.shaft_set_mm = float(args.get("shaft_mm", 0.0))
		if args.has("rpm"):
			shell.rpm = float(args["rpm"])
	var text := PropSheet.to_text(shell)
	if made:
		shell.free()
	return text


static func motor_specs_text(ctx: OpCtx, args: Dictionary) -> Variant:
	var cfg := ctx.motor_cfg if ctx.motor_cfg != null else MotorConfigs.load_default()
	var design: Variant = OpsParts._motor_design(args["design"], cfg)
	if design is String:
		return {"error": String(design)}
	var parts: Dictionary = args.get("parts", {})
	if parts.is_empty():
		parts = {"propeller": ReferenceBuild.PROPELLER_ID, "battery": ReferenceBuild.BATTERY_ID}
	return MotorSheet.to_text(design, cfg, parts, ctx.get_catalog())


static func pack_specs_text(_ctx: OpCtx, args: Dictionary) -> Variant:
	var design: Variant = OpsParts._pack_design(args["design"])
	if design is String:
		return {"error": String(design)}
	return PackSheet.to_text(design)


static func _spec_file(text: Variant, path: String) -> Dictionary:
	if text is Dictionary:
		return _fail(String((text as Dictionary)["error"]))
	return _write_text(path, String(text))


static func _prop_specs(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _spec_file(prop_specs_text(ctx, args), String(args["path"]))


static func _motor_specs(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _spec_file(motor_specs_text(ctx, args), String(args["path"]))


static func _pack_specs(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _spec_file(pack_specs_text(ctx, args), String(args["path"]))


static func _mount_stl(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var build := _build(ctx)
	if build == null:
		return _fail("this design does not build")
	var mesh: MotorMesh = ctx.motor_mesh
	var pair := {}
	if mesh == null:
		var tweak_m := ctx.session_of().tweaks.resolved_m(build) if ctx.session_of() != null else Build.DEFAULT_ASSEMBLY.duplicate()
		var spin_map := MotorLayout.spin_map(build.config, build.geometry)
		pair = AirframeModel.make_motor_pair(build, MotorLayout.MOTOR_NAMES[0], float(spin_map[MotorLayout.MOTOR_NAMES[0]]), tweak_m)
		mesh = pair["motor"]
	var solid_name := PrintedExport.safe_name(String(build.motor.get("part_id", "motor")) + "-mount")
	var bad := _prepare(String(args["path"]))
	var result: Dictionary
	if bad == "":
		result = PropulsionExport.write_mount_stack(mesh, solid_name, String(args["path"]))
	if not pair.is_empty():
		(pair["motor"] as Node).free()
		(pair["propeller"] as Node).free()
	if bad != "":
		return _fail(bad)
	return _stl_reply(result, String(args["path"]))


static func _printed_stl(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var build := _build(ctx)
	if build == null:
		return _fail("this design does not build")
	var path := String(args["path"])
	var bad := _prepare(path)
	if bad != "":
		return _fail(bad)
	var part_id := String(args["part_id"])
	if part_id == PrintedParts.PROP_GUARD:
		# PG1: the ring is sized to the open drone's prop, so this and the Printed room write the same bytes.
		var guard_id := String(args.get("guard_id", ""))
		if guard_id == "":
			return _fail("prop_guard needs `guard_id`, the guard part fitted")
		var tip_m := float(build.prop_geometry()["diameter_m"]) * 0.5
		return _stl_reply(PropulsionExport.write_guard(ctx.get_catalog().get_part(guard_id), tip_m, path), path)
	var solid := PrintedParts.solid_for(build, part_id)
	if not bool(solid["ok"]):
		return _fail("NOT EXPORTED: %s" % String(solid["reason"]))
	var solid_name := PrintedExport.safe_name(String(solid["solid_name"]))
	return _stl_reply(StlWriter.write_bodies(solid_name, solid["bodies"], path) if solid.has("bodies")
		else StlWriter.write(solid_name, solid["triangles"], path), path)


# ---------------------------------------------------------------------------
# Printed parts that note a record (shared with OpsDesign.export_printed_part)
# ---------------------------------------------------------------------------

## One part: the STL into `dir`, its bytes kept under printed/ in the container when there is one, the record on the session.
static func print_one(ctx: OpCtx, s: DesignSession, build: Build, part_id: String, dir: String) -> Dictionary:
	var result := PrintedExport.export_part(build, part_id, dir, ctx.container, false)
	if bool(result["ok"]):
		s.add_print_record(result["record"])
	return result


static func _printed_parts(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	var build := _build(ctx)
	if build == null:
		return _fail("this design does not build")
	var written: Array = []
	var refused: Array = []
	for row in PrintedParts.for_build(build):
		var one := print_one(ctx, s, build, String(row["id"]), String(args["dir"]))
		if bool(one["ok"]):
			written.append(one["record"])
		else:
			refused.append(String(one["reason"]))
	return {"written": written.size(), "records": written, "refused": refused, "summary": PrintedExport.summary_text(written, refused)}
