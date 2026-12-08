class_name OpsReads
extends RefCounted
## The read surfaces (area A8): per-room figures, the warnings by room, the print divergence, sheet text, chart curves, flight
## logs and the headless sim flight. Every one calls the function the UI draws from (SectionRows + the *Figures classes,
## DesignBuildSheet / ConfigSheet / the spec sheets, PropulsionFigures / BladeAero / PropTunnel / MotorBench / PackBench,
## FlightLogLibrary + LogViews, SimRun + LapTimer.score) and answers its result as data. Nothing is computed a second time here.
##
## Three readers families (Ops.register_reader), each also an op of the same name so list_operations shows its schema:
##   get_room_results {room, args?}   rooms: design airframe propulsion power control video printed print config ground_kit field
##                                    fit harness warnings
##   get_sheet {kind, args?}          kinds: build config parts prop motor pack
##   get_curves {kind, args?}         kinds: thrust blade_aero prop_tunnel motor_map pack_discharge
## plus get_part_motor_map / get_part_pack_chart (a shelf or saved part's chart by id, no project), get_warnings, get_print_divergence, get_flight_log, get_flight_log_series and run_sim.

const SECTION_OF_ROOM := {"airframe": "Airframe", "propulsion": "Propulsion", "power": "Power", "control": "Control",
	"video": "Video", "printed": "Printed", "print": "Printed", "config": "Config", "ground_kit": "Ground kit", "field": "Field"}
const ROOM_KEYS := ["design", "airframe", "propulsion", "power", "control", "video", "printed", "print", "config", "ground_kit",
	"field", "fit", "harness", "warnings"]
const SHEET_KEYS := ["build", "config", "parts", "prop", "motor", "pack"]
const CURVE_KEYS := ["thrust", "blade_aero", "prop_tunnel", "motor_map", "pack_discharge"]
const SERIES_POINTS := 2000


static func _a(type: String, description: String, required := false) -> Dictionary:
	return {"type": type, "required": required, "description": description}


static func _fail(message: String) -> Dictionary:
	return {"error": message}


static func register() -> void:
	for key in ROOM_KEYS:
		Ops.register_reader("room", key, "Figures of the %s room, from the functions its screen draws from." % key, OpsReads._room.bind(key))
	for key in SHEET_KEYS:
		Ops.register_reader("sheet", key, "The %s sheet's text / rows." % key, OpsReads._sheet.bind(key))
	for key in CURVE_KEYS:
		Ops.register_reader("curves", key, "The %s chart's data." % key, OpsReads._curves.bind(key))
	Ops.register({"name": "get_room_results", "area": "reads", "kind": "read", "target": "project",
		"description": "One room's figures as the app's screens compute them: rows (choice, deciding number, status, warnings, page numbers) for the section rooms, plus the room's own extras. Rooms: %s." % ", ".join(PackedStringArray(ROOM_KEYS)),
		"args": {"room": {"type": "string", "required": true, "description": "the room", "enum": ROOM_KEYS},
			"args": _a("object", "room options (field: none yet)")},
		"apply": OpsReads._op.bind("room"), "parity": {"fixture": "quad", "args": {"room": "power"}}})
	Ops.register({"name": "get_sheet", "area": "reads", "kind": "read", "target": "project",
		"description": "A sheet as text (build / config: this project; prop / motor / pack: the designer's spec sheet for `args.document` / `args.design`) or rows (parts).",
		"args": {"kind": {"type": "string", "required": true, "description": "the sheet", "enum": SHEET_KEYS},
			"args": _a("object", "build, config: {name?, date?}; prop: {document, hub_g?, heavy_mg?, shaft_mm?, rpm?}; motor: {design, parts?}; pack: {design}")},
		"apply": OpsReads._op.bind("sheet"), "parity": {"fixture": "quad", "args": {"kind": "build", "args": {"date": "2026-01-01"}}}})
	Ops.register({"name": "get_curves", "area": "reads", "kind": "read", "target": "project",
		"description": "A chart's data: thrust (this build, per motor vs throttle), blade_aero (a propeller document at an rpm), prop_tunnel (airspeed / flow-angle sweep), motor_map (the designer bench: sweep | soak | punch), pack_discharge (constant-current discharge).",
		"args": {"kind": {"type": "string", "required": true, "description": "the chart", "enum": CURVE_KEYS},
			"args": _a("object", "thrust: {samples?}; blade_aero: {document, rpm}; prop_tunnel: {document, rpm, angle_deg?}; motor_map: {design, bench?, parts?}; pack_discharge: {design, current_a, dt_s?}")},
		"apply": OpsReads._op.bind("curves"), "parity": {"fixture": "quad", "args": {"kind": "thrust", "args": {"samples": 12}}}})
	Ops.register({"name": "get_part_motor_map", "area": "reads", "kind": "read", "target": "none",
		"description": "The motor bench (sweep | soak | punch) of a shelf or saved motor, by id; needs no project and writes nothing. `run` holds the chart's series and figures, `limited_by` the limit sentence, `parts` the frame, propeller and battery it ran on. `basis` says what was run: \"design\" (a motor you designed), \"record\" (a shelf or hand-typed motor's own figures: its sweep) or \"nearest_design\" (its soak / punch, which the app can only run on the nearest designable motor).",
		"args": {"part_id": _a("string", "a motor's id (list_parts category motor)", true),
			"bench": {"type": "string", "required": false, "description": "sweep (default) | soak | punch", "enum": Array(MotorBench.KINDS)},
			"parts": _a("object", "{frame?, propeller?, battery?} ids to run it on; the reference build's where left out")},
		"apply": OpsReads._part_motor_map, "parity": {"fixture": "quad", "args": {"part_id": ReferenceBuild.MOTOR_ID}}})
	Ops.register({"name": "get_part_pack_chart", "area": "reads", "kind": "read", "target": "none",
		"description": "The pack designer's chart of a shelf or saved battery, by id; needs no project and writes nothing (the stored charge is not drained). discharge: constant current from full to the floor; recharge: CC/CV from the pack's stored charge, or from empty when it is full. Answers `run` (the chart's series and figures), `figures` (the pack's derived numbers) and `warnings`.",
		"args": {"part_id": _a("string", "a battery's id (list_parts category battery)", true),
			"chart": {"type": "string", "required": false, "description": "discharge (default) | recharge", "enum": ["discharge", "recharge"]},
			"current_a": _a("number", "discharge: amps, above 0 (default %.0f)" % PackDesigner.STEADY_DEFAULT_A),
			"charge_c": _a("number", "recharge: C rate, above 0 (default 1)")},
		"apply": OpsReads._part_pack_chart, "parity": {"fixture": "quad", "args": {"part_id": ReferenceBuild.BATTERY_ID}}})
	Ops.register({"name": "get_warnings", "area": "reads", "kind": "read", "target": "project",
		"description": "Every warning of the design (the build's plus the print divergence), grouped by the room that owns it.",
		"args": {}, "apply": OpsReads._warnings_op, "parity": {"fixture": "quad", "args": {}}})
	Ops.register({"name": "get_print_divergence", "area": "reads", "kind": "read", "target": "project",
		"description": "What differs between each printed part's record and what the build now generates (differs / gone / missing_file), as the Printed tab's findings.",
		"args": {}, "apply": OpsReads._divergence_op, "parity": {"fixture": "quad", "args": {}}})
	Ops.register({"name": "get_flight_log", "area": "reads", "kind": "read", "target": "none",
		"description": "A recorded flight in the Studio: its row, the file's header, and the analysis the report pane shows (gap, D cost, harmonics, admissibility).",
		"args": {"id": _a("string", "the log's id (list_flight_logs)", true)},
		"apply": OpsReads._flight_log, "parity": {"fixture": "field", "args": {"id": "flight-20260101-000001.csv"}}})
	Ops.register({"name": "get_flight_log_series", "area": "reads", "kind": "read", "target": "none",
		"description": "Named channels of a recorded flight against time, as the Studio's chart reads them (decimated to max_points).",
		"args": {"id": _a("string", "the log's id", true), "channels": _a("array", "channel names (column names of the log)", true),
			"max_points": _a("integer", "decimate to at most this many points (default %d)" % SERIES_POINTS)},
		"apply": OpsReads._flight_series, "parity": {"fixture": "field", "args": {"id": "flight-20260101-000001.csv", "channels": ["x"]}}})
	Ops.register({"name": "run_sim", "area": "reads", "kind": "read", "target": "project",
		"description": "Fly this design headless in the free-flight sim (the scene's physics, collisions and lap timer) and answer what the HUD / lap table shows: gates, laps, best lap, crash. Deterministic for a seed; at most 60 s of sim time. Writes nothing (the best-lap file is not touched). pilot: autopilot (gates in order), hover, or script (stick rows {t, roll, pitch, yaw, throttle}).",
		"args": {"seconds": _a("number", "sim seconds (0.1..60, default 10)"), "seed": _a("integer", "wind / gyro seed (default 1)"),
			"pilot": {"type": "string", "required": false, "description": "autopilot | hover | script", "enum": SimRun.PILOTS},
			"script": _a("array", "[{t, roll, pitch, yaw, throttle}] held from t; for pilot script"),
			"speed_mps": _a("number", "autopilot cruise speed (default 8)"),
			"motor_out": _a("string", "fail one motor in flight: \"M1\"; on a coaxial aircraft \"M1 upper\", \"M1 lower\" or \"M1 both\""),
			"motor_out_at_s": _a("number", "when it fails, sim seconds (default 1)"),
			"course": _a("string", "course id (default: the selected course)"), "conditions": _a("string", "weather set id (default: the selected one)"),
			"wind_speed_mps": _a("number", "override the wind speed"), "wind_from_deg": _a("number", "override the wind bearing (from)"),
			"gust_mps": _a("number", "override the gust strength"), "temperature_c": _a("number", "override the air temperature")},
		"apply": OpsReads._run_sim, "parity": {"fixture": "quad", "args": {"seconds": 1.0, "pilot": "hover"}}})


## The op wrapper: the same reader the MCP get_room_results / get_sheet / get_curves tools call.
static func _op(ctx: OpCtx, args: Dictionary, family: String) -> Dictionary:
	var key := String(args.get("room" if family == "room" else "kind", ""))
	var inner: Variant = args.get("args", {})
	var out := Ops.read(family, key, ctx, inner if inner is Dictionary else {})
	if not bool(out.get("ok", false)):
		return _fail(String(out.get("error", "read failed")))
	out.erase("ok")
	return out


# ---------------------------------------------------------------------------
# Rooms
# ---------------------------------------------------------------------------

static func _warnings_op(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _room(ctx, args, "warnings")


static func _divergence_op(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	var b := OpsExport._build(ctx)
	if b == null:
		return _fail("this design does not build")
	return {"findings": divergence(ctx, b)}


static func divergence(ctx: OpCtx, b: Build) -> Array:
	return PrintedDivergence.check(ctx.project, ctx.container, b)


## The warnings every room list is given: the build's plus the print divergence (as DesignApp merges them).
static func all_warnings(ctx: OpCtx, b: Build) -> Array:
	var out: Array = b.warnings()
	out.append_array(PrintedDivergence.warnings(divergence(ctx, b)))
	return out


static func _room(ctx: OpCtx, _args: Dictionary, key: String) -> Dictionary:
	if ctx.project == null and ctx.session == null:
		return _fail("no project is open")
	if key == "design":
		return OpCtx.results_for(ctx.project, ctx.get_catalog()) if ctx.project != null else _fail("no project is open")
	var b := OpsExport._build(ctx)
	if b == null:
		return _fail("this design does not build (get_room_results design says why)")
	var warnings := all_warnings(ctx, b)
	var s := OpsExport._session(ctx)
	match key:
		"warnings":
			return {"by_room": warnings_by_room(warnings), "count": warnings.size()}
		"fit":
			return {"tweaks": s.tweaks.to_dict(), "camera_tilt_deg": VideoFigures.tilt_deg(b), "camera": VideoFigures.camera_choice(b),
				"standing_mm": VideoFigures.standing_mm(b), "vtx_antenna_mass_g": VideoFigures.vtx_antenna_mass_g(b)}
		"harness":
			return {"draw": HarnessChecks.draw(b), "segments": HarnessChecks.segments(b), "connector": HarnessChecks.connector_row(b),
				"trunk_resistance_ohm": HarnessChecks.trunk_resistance_ohm(b), "overrides": s.harness_overrides.duplicate(true),
				"warnings": _views(HarnessChecks.warnings_for(b))}
	var section: String = SECTION_OF_ROOM[key]
	var context := {"frame_document": s.frame_document()}
	if key == "field":
		var libs := OpsField._libs(ctx)
		context["field_course"] = (libs["courses"] as CourseLibrary).selected()
		context["field_site"] = OpsField._site_of(libs)
		context["field_conditions"] = (libs["conditions"] as ConditionsLibrary).selected()
	var layout_figs := {}
	if key == "airframe":
		layout_figs = layout_fit(b)
		if not layout_figs.is_empty():
			context["prop_clearance"] = layout_figs["prop_clearance"]
			context["pack_side_mm"] = layout_figs["pack_side_mm"]
	var rows := SectionRows.rows(section, b, warnings, context)
	var out_rows: Array = []
	for row in rows:
		out_rows.append(row_view(row, b, context))
	var out := {"room": key, "section": section, "rows": out_rows, "header": SectionRows.header_text(rows)}
	match key:
		"airframe":
			out["figures"] = layout_figs
		"propulsion":
			out["figures"] = {"peak_each_g": PropulsionFigures.peak_each_g(b), "throttle_ceiling": PropulsionFigures.throttle_ceiling(b),
				"hover_each_g": PropulsionFigures.hover_each_g(b), "hover_rpm": PropulsionFigures.hover_rpm(b)}
		"power":
			out["draw"] = HarnessChecks.draw(b)
		"printed", "print":
			out["divergence"] = divergence(ctx, b)
		"config":
			out["settings"] = ConfigFigures.sheet_settings(b)
	return out


## The Lab Assembly panel's two fit numbers, off the assembled airframe: `prop_clearance`
## ({part, mm}, the part closest to a prop disc; negative is inside) and `pack_side_mm` (the pack's
## lateral overhang past its plate; negative clears). `{}` when no pack is assembled.
static func layout_fit(b: Build) -> Dictionary:
	var airframe := AirframeModel.new()
	airframe.rebuild(b)
	var out := {}
	if airframe.battery_mesh != null:
		out = {"prop_clearance": airframe.closest_to_prop(),
			"pack_side_mm": float(airframe.battery_overhang_m()["lateral"]) * 1000.0,
			"pack_fore_aft_mm": float(airframe.battery_overhang_m()["fore_aft"]) * 1000.0}
	airframe.free()
	return out


static func row_view(row: Dictionary, b: Build, context: Dictionary) -> Dictionary:
	var out := {}
	for k in ["id", "name", "status", "choice", "number", "line3", "why"]:
		out[k] = row.get(k, "")
	out["warnings"] = _views(row.get("warnings", []))
	if not bool(row.get("soon", false)):
		out["page_numbers"] = SectionRows.page_numbers(row["id"], b, context)
	return out


static func _views(list: Array) -> Array:
	var out: Array = []
	for w in list:
		if w is BuildWarning:
			out.append(OpCtx.warning_view(w))
	return out


## Warnings grouped by the room that owns them (SectionRows' own item -> section map); "" holds the ones no row owns.
static func warnings_by_room(warnings: Array) -> Dictionary:
	var out := {}
	for w in warnings:
		if not (w is BuildWarning):
			continue
		var section := SectionRows.section_of((w as BuildWarning).item)
		var room := section.to_lower().replace(" ", "_") if section != "" else "unassigned"
		if not out.has(room):
			out[room] = []
		(out[room] as Array).append(OpCtx.warning_view(w))
	return out


# ---------------------------------------------------------------------------
# Sheets
# ---------------------------------------------------------------------------

static func _sheet(ctx: OpCtx, args: Dictionary, key: String) -> Dictionary:
	match key:
		"prop", "motor", "pack":
			var field := "document" if key == "prop" else "design"
			if not (args.get(field, null) is Dictionary):
				return _fail("the %s sheet needs `%s` (as the matching save_%s takes it)" % [key, field, key])
			match key:
				"prop": return _text(OpsExport.prop_specs_text(ctx, args))
				"motor": return _text(OpsExport.motor_specs_text(ctx, args))
				_: return _text(OpsExport.pack_specs_text(ctx, args))
	var s := OpsExport._session(ctx)
	if s == null:
		return _fail("no design is open")
	var name := String(args.get("name", OpsExport._project_name(ctx)))
	var date := String(args.get("date", Time.get_date_string_from_system()))
	match key:
		"build":
			var text := DesignBuildSheet.compose(s, ctx.get_catalog(), name, date)
			return {"text": text} if text != "" else _fail("this design does not build")
		"config":
			var b := OpsExport._build(ctx)
			return {"text": ConfigSheet.to_markdown(b, name, date)} if b != null else _fail("this design does not build")
		_:
			var b2 := OpsExport._build(ctx)
			if b2 == null:
				return _fail("this design does not build")
			return {"rows": DesignBuildSheet.part_rows(s, ctx.get_catalog(), b2)}


static func _text(text: Variant) -> Dictionary:
	return text if text is Dictionary else {"text": String(text)}


# ---------------------------------------------------------------------------
# Curves
# ---------------------------------------------------------------------------

static func _curves(ctx: OpCtx, args: Dictionary, key: String) -> Dictionary:
	match key:
		"thrust":
			var b := OpsExport._build(ctx)
			if b == null:
				return _fail("this design does not build")
			var points: Array = []
			for p in PropulsionFigures.thrust_curve_each_g(b, clampi(int(args.get("samples", 60)), 2, 400)):
				points.append([p.x, p.y])
			return {"unit": "throttle 0..1 vs grams per motor", "points": points, "ceiling": PropulsionFigures.throttle_ceiling(b),
				"hover_each_g": PropulsionFigures.hover_each_g(b), "peak_each_g": PropulsionFigures.peak_each_g(b),
				"catalogue_test": PropulsionFigures.catalogue_test(b)}
		"blade_aero", "prop_tunnel":
			if not (args.get("document", null) is Dictionary) or not args.has("rpm"):
				return _fail("%s needs `document` (a propeller document, as save_prop takes) and `rpm`" % key)
			var doc := PropellerDocument.from_dictionary(args["document"])
			if key == "blade_aero":
				return {"verdict": BladeAero.analyse(doc, float(args["rpm"])), "radius_m": doc.radius_mm() * 0.001}
			return PropTunnel.sweep(PropTunnel.geometry_of(doc), float(args["rpm"]), float(args.get("angle_deg", 0.0)))
		"motor_map":
			var cfg := ctx.motor_cfg if ctx.motor_cfg != null else MotorConfigs.load_default()
			if not (args.get("design", null) is Dictionary):
				return _fail("motor_map needs `design` (as save_motor takes)")
			var design: Variant = OpsParts._motor_design(args["design"], cfg)
			if design is String:
				return _fail(String(design))
			var parts: Dictionary = args.get("parts", {})
			var out := MotorBench.run(String(args.get("bench", "sweep")), design, cfg, parts, {}, ctx.get_catalog())
			return out if not out.is_empty() else _fail("this motor cannot be flown (off the grid)")
		_:
			if not (args.get("design", null) is Dictionary) or not args.has("current_a"):
				return _fail("pack_discharge needs `design` (as save_pack takes) and `current_a`")
			var pack: Variant = OpsParts._pack_design(args["design"])
			if pack is String:
				return _fail(String(pack))
			return PackBench.discharge(pack, float(args["current_a"]), float(args.get("dt_s", 1.0)))


# ---------------------------------------------------------------------------
# A part's own chart, by id
# ---------------------------------------------------------------------------

## "" when `id` is a `category` part of the catalog, else what is wrong with it.
static func _bad_part(catalog: PartsCatalog, id: String, category: String) -> String:
	for part in catalog.list_category(category):
		if String(part["part_id"]) == id:
			return ""
	if catalog.get_part(id).is_empty():
		return "no part \"%s\" in the catalog (list_parts)" % id
	return "\"%s\" is not a %s" % [id, category]


static func _part_motor_map(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var id := String(args["part_id"])
	var catalog := ctx.get_catalog()
	var bad := _bad_part(catalog, id, "motor")
	if bad != "":
		return _fail(bad)
	var parts := MotorBench.resolve_parts(args.get("parts", {}))
	for category in parts:
		bad = _bad_part(catalog, parts[category], category)
		if bad != "":
			return _fail("parts.%s: %s" % [category, bad])
	var cfg := ctx.motor_cfg if ctx.motor_cfg != null else MotorConfigs.load_default()
	var rec := OpsParts._motors_of(ctx).get_record(id)
	if rec.is_empty():
		rec = catalog.get_part(id)
	var bench := String(args.get("bench", "sweep"))
	var basis := "design"
	var run := {}
	var limited := {}
	if CustomMotors.is_legacy(rec):
		# Not a designer motor: its sweep is the designer's compare line, its soak / punch the design it starts as.
		basis = "record" if bench == "sweep" else "nearest_design"
		run = MotorBench.sweep_of_record(rec, parts, {}, catalog) if bench == "sweep" \
			else MotorBench.run(bench, MotorDesign.like(rec, cfg), cfg, parts, {}, catalog)
		limited = MotorBench.limited_of_record(rec, cfg, parts, {}, catalog)
	else:
		var design := MotorDesign.from_record(rec, cfg)
		run = MotorBench.run(bench, design, cfg, parts, {}, catalog)
		limited = MotorBench.limited_by(design, cfg, parts, {}, catalog)
	if run.is_empty():
		return _fail("motor \"%s\" cannot be flown on these parts" % id)
	return {"part_id": id, "name": String(rec.get("name", id)), "basis": basis, "parts": parts, "run": run, "limited_by": limited}


static func _part_pack_chart(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var id := String(args["part_id"])
	var catalog := ctx.get_catalog()
	var bad := _bad_part(catalog, id, "battery")
	if bad != "":
		return _fail(bad)
	for key in ["current_a", "charge_c"]:
		if args.has(key) and float(args[key]) <= 0.0:
			return _fail("%s must be above 0" % key)
	var design := OpsParts._packs_of(ctx).design_of(id, catalog, CellLibrary.load_default())
	var chart := String(args.get("chart", "discharge"))
	var c_rate := float(args.get("charge_c", 1.0))
	var run := PackBench.discharge_chart(design, float(args.get("current_a", PackDesigner.STEADY_DEFAULT_A)))
	var warnings := PackBench.warnings(design, run, null, c_rate if chart == "recharge" else NAN)
	if chart == "recharge":
		run = PackBench.recharge_chart(design, OpsParts._charge_of(ctx).used_mah(id), c_rate)
	return {"part_id": id, "name": design.name, "chart": chart, "run": run, "figures": design.derive(), "warnings": warnings}


# ---------------------------------------------------------------------------
# Flight logs
# ---------------------------------------------------------------------------

static func _flight_log(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var lib := OpsField._logs(ctx)
	var id := String(args["id"])
	if not lib.has(id):
		return _fail("no flight log \"%s\" (list_flight_logs)" % id)
	var head := lib.header(id)
	var out := {"id": id, "row": lib.row(id), "header": head}
	if not head.is_empty():
		out["analysis"] = LogViews.analysis_summary(FlightAnalysis.of(lib.path_of(id), head))
	return out


static func _flight_series(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var lib := OpsField._logs(ctx)
	var id := String(args["id"])
	if not lib.has(id):
		return _fail("no flight log \"%s\" (list_flight_logs)" % id)
	var picked := PackedStringArray()
	for c in args["channels"]:
		picked.append(String(c))
	var result := LogViews.channels(lib.path_of(id), picked)
	var out := {"id": id, "read_ok": bool(result.get("ok", false)), "reason": String(result.get("reason", "")),
		"rows": int(result.get("rows", 0)), "bad_cells": int(result.get("bad_cells", 0)), "columns": {}}
	var limit := maxi(2, int(args.get("max_points", SERIES_POINTS)))
	var columns: Dictionary = result.get("columns", {})
	for name in columns:
		var values: PackedFloat64Array = columns[name]
		var step := maxi(1, ceili(float(values.size()) / limit))
		var kept: Array = []
		for i in range(0, values.size(), step):
			kept.append(values[i])
		out["columns"][String(name)] = kept
		out["step"] = step
	return out


# ---------------------------------------------------------------------------
# The headless sim flight
# ---------------------------------------------------------------------------

static func _run_sim(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var b := OpsExport._build(ctx)
	if b == null:
		return _fail("this design does not build")
	var libs := OpsField._libs(ctx)
	var courses: CourseLibrary = libs["courses"]
	var course: GateCourse = courses.course(String(args["course"])) if args.has("course") else courses.selected()
	if course == null:
		return _fail("no course \"%s\" (list_field)" % args.get("course", ""))
	var sites: SiteLibrary = libs["sites"]
	var site: Site = sites.site(course.site_id) if sites.has(course.site_id) else sites.selected()
	var weather: ConditionsLibrary = libs["conditions"]
	if args.has("conditions") and not weather.has(String(args["conditions"])):
		return _fail("no weather set \"%s\" (list_field)" % args["conditions"])
	var conditions := Conditions.from_data(
		(weather.conditions(String(args["conditions"])) if args.has("conditions") else weather.selected()).to_data())
	for pair in [["wind_speed_mps", "wind_speed_mps"], ["wind_from_deg", "wind_from_deg"], ["gust_mps", "gustiness_mps"], ["temperature_c", "temperature_c"]]:
		if args.has(pair[0]):
			conditions.set(pair[1], float(args[pair[0]]))
	# the run mutates the course's progress; fly a copy so the library's course is left as it was
	var flown := GateCourse.new(course.gates.duplicate(true), course.course_id, course.course_name)
	flown.site_id = course.site_id
	var result := SimRun.run(b, args, {"course": flown, "site": site, "conditions": conditions})
	if result.has("error"):
		return result
	result["course"] = course.course_id
	return result
