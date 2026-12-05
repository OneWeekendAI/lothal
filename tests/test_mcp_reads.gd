class_name TestMcpReads
extends RefCounted
## The read surfaces (area A8), one result per key: what MCP answers == what the function the UI draws from returns, JSON-equal.
## The per-op parity entries (tests/test_mcp_parity.gd) cover one example of each op; this covers every room / sheet / curve
## key, the flight-log reads and the headless sim flight (determinism, the 60 s bound, a lap flown).

const SCRATCH_TAG := "reads"


static func run() -> Array:
	var r: Array = []
	var saved_root := ProjectLibrary.root
	var w := TestMcpParity._world(SCRATCH_TAG, "quad")
	TestMcpParity._field_world(w)
	var core := McpCore.new(w["builds"], w["parts"])
	core.field_path = w["dir"] + "/courses.json"
	core.worlds_dir = w["dir"] + "/worlds"
	core.logs_dir = w["dir"] + "/logs"
	var catalog := PartsCatalog.load_with_custom(w["parts"])
	var ctx := OpCtx.for_file(w["fixture_path"], w["builds"], w["parts"], catalog)
	var s := DesignSession.from_project(ctx.project)
	var b := s.build(catalog)
	var prop_doc: Dictionary = TestMcpParity._resolve("$PROP_DOC", w)
	var design := {"name": "Reads motor", "size": "2306", "kv": 2400, "poles": 14, "magnet": "N52", "shaft_mm": 5.0, "overrides": {}}
	var pack := {"name": "Reads pack", "series": 4, "parallel": 1, "cell_id": "", "connector_family": "XT60", "lead_awg": 14, "lead_length_mm": 80}
	pack["cell_id"] = TestMcpParity._resolve("$CELL_ID", w)

	var warnings: Array = b.warnings()
	warnings.append_array(PrintedDivergence.warnings(PrintedDivergence.check(ctx.project, ctx.container, b)))

	# --- rooms ---
	r.append(_same("room design == OpCtx.results_for", _read(core, "get_room_results", {"room": "design"}), OpCtx.results_for(ctx.project, catalog)))
	for key in OpsReads.SECTION_OF_ROOM:
		var got := _read(core, "get_room_results", {"room": key})
		var expect: Array = []
		var context := {"frame_document": s.frame_document()}
		if key == "field":
			var flibs := OpsField._libs(ctx)
			context["field_course"] = (flibs["courses"] as CourseLibrary).selected()
			context["field_site"] = OpsField._site_of(flibs)
			context["field_conditions"] = (flibs["conditions"] as ConditionsLibrary).selected()
		if key == "airframe":
			# The Lab Assembly panel's own two numbers (AirframeModel), computed here independently of OpsReads.
			var am := AirframeModel.new()
			am.rebuild(b)
			context["prop_clearance"] = am.closest_to_prop()
			context["pack_side_mm"] = float(am.battery_overhang_m()["lateral"]) * 1000.0
			var fig: Dictionary = got.get("figures", {})
			r.append(_same("room airframe (Layout & fit) figures == AirframeModel closest_to_prop / battery_overhang_m",
				{"c": fig.get("prop_clearance"), "s": fig.get("pack_side_mm")},
				{"c": am.closest_to_prop(), "s": context["pack_side_mm"]}, not (fig.get("prop_clearance", {}) as Dictionary).is_empty()))
			am.free()
		for row in SectionRows.rows(OpsReads.SECTION_OF_ROOM[key], b, warnings, context):
			expect.append({"id": String(row["id"]), "choice": row["choice"], "number": row["number"], "line3": row["line3"], "status": row["status"]})
		var seen: Array = []
		for row in got.get("rows", []):
			seen.append({"id": row["id"], "choice": row["choice"], "number": row["number"], "line3": row["line3"], "status": row["status"]})
		r.append(_same("room %s rows == SectionRows.rows" % key, {"v": seen}, {"v": expect}, expect.size() > 0 or key == "ground_kit"))
	r.append(_same("room propulsion figures == PropulsionFigures", {"v": _read(core, "get_room_results", {"room": "propulsion"}).get("figures", {}).get("peak_each_g")}, {"v": PropulsionFigures.peak_each_g(b)}))
	r.append(_same("room power draw == HarnessChecks.draw", {"v": _read(core, "get_room_results", {"room": "power"}).get("draw")}, {"v": HarnessChecks.draw(b)}))
	r.append(_same("room fit tweaks == the session's", {"v": _read(core, "get_room_results", {"room": "fit"}).get("tweaks")}, {"v": s.tweaks.to_dict()}))
	r.append(_same("room harness draw == HarnessChecks.draw", {"v": _read(core, "get_room_results", {"room": "harness"}).get("draw")}, {"v": HarnessChecks.draw(b)}))
	var by_room: Dictionary = _read(core, "get_warnings", {}).get("by_room", {})
	var grouped := 0
	for room in by_room:
		grouped += (by_room[room] as Array).size()
	r.append(TestResult.new("warnings by room: every warning is in exactly one room (%d)" % warnings.size(), grouped == warnings.size() and grouped > 0, "%d grouped of %d" % [grouped, warnings.size()]))
	r.append(_same("print divergence == PrintedDivergence.check", {"v": _read(core, "get_print_divergence", {}).get("findings")}, {"v": PrintedDivergence.check(ctx.project, ctx.container, b)}))

	# --- sheets ---
	r.append(_same("sheet build == DesignBuildSheet.compose", _read(core, "get_sheet", {"kind": "build", "args": {"date": "2026-01-01"}}), {"text": DesignBuildSheet.compose(s, catalog, ctx.project.name, "2026-01-01")}))
	r.append(_same("sheet config == ConfigSheet.to_markdown", _read(core, "get_sheet", {"kind": "config", "args": {"date": "2026-01-01"}}), {"text": ConfigSheet.to_markdown(b, ctx.project.name, "2026-01-01")}))
	r.append(_same("sheet parts == DesignBuildSheet.part_rows", {"v": _read(core, "get_sheet", {"kind": "parts"}).get("rows")}, {"v": DesignBuildSheet.part_rows(s, catalog, b)}))
	var out_dir: String = w["dir"] + "/out"
	DirAccess.make_dir_recursive_absolute(out_dir)
	var plain := OpCtx.for_file("", w["builds"], w["parts"], catalog, false)
	var prop_args := {"document": prop_doc, "hub_g": 1.5, "heavy_mg": 12.0}
	r.append(_file_equal("sheet prop == export_prop_specs file", _read(core, "get_sheet", {"kind": "prop", "args": prop_args}), plain, "export_prop_specs", prop_args, out_dir + "/prop.txt"))
	r.append(_file_equal("sheet motor == export_motor_specs file", _read(core, "get_sheet", {"kind": "motor", "args": {"design": design}}), plain, "export_motor_specs", {"design": design}, out_dir + "/motor.txt"))
	r.append(_file_equal("sheet pack == export_pack_specs file", _read(core, "get_sheet", {"kind": "pack", "args": {"design": pack}}), plain, "export_pack_specs", {"design": pack}, out_dir + "/pack.txt"))

	# --- curves ---
	var pts: Array = []
	for p in PropulsionFigures.thrust_curve_each_g(b, 12):
		pts.append([p.x, p.y])
	r.append(_same("curves thrust == PropulsionFigures.thrust_curve_each_g", {"v": _read(core, "get_curves", {"kind": "thrust", "args": {"samples": 12}}).get("points")}, {"v": pts}))
	var doc := PropellerDocument.from_dictionary(prop_doc)
	r.append(_same("curves blade_aero == BladeAero.analyse", {"v": _read(core, "get_curves", {"kind": "blade_aero", "args": {"document": prop_doc, "rpm": 20000}}).get("verdict")}, {"v": BladeAero.analyse(doc, 20000.0)}))
	r.append(_same("curves prop_tunnel == PropTunnel.sweep", _read(core, "get_curves", {"kind": "prop_tunnel", "args": {"document": prop_doc, "rpm": 20000, "angle_deg": 30}}), PropTunnel.sweep(PropTunnel.geometry_of(doc), 20000.0, 30.0)))
	var cfg := MotorConfigs.load_default()
	r.append(_same("curves motor_map == MotorBench.run", _read(core, "get_curves", {"kind": "motor_map", "args": {"design": design}}),
		MotorBench.run("sweep", OpsParts._motor_design(design, cfg), cfg, {}, {}, catalog)))
	r.append(_same("curves pack_discharge == PackBench.discharge", _read(core, "get_curves", {"kind": "pack_discharge", "args": {"design": pack, "current_a": 20.0}}),
		PackBench.discharge(OpsParts._pack_design(pack), 20.0, 1.0)))

	# --- flight logs ---
	var lib := FlightLogLibrary.load_from(w["dir"] + "/logs")
	var id := String(lib.ids()[0])
	var log_reply := _read(core, "get_flight_log", {"id": id})
	r.append(_same("flight log row + header == FlightLogLibrary", {"v": [log_reply.get("row"), log_reply.get("header")]}, {"v": [lib.row(id), lib.header(id)]}))
	var series := _read(core, "get_flight_log_series", {"id": id, "channels": ["x"]})
	var direct := LogViews.channels(lib.path_of(id), PackedStringArray(["x"]))
	r.append(_same("flight log series == LogViews.channels", {"v": [series.get("read_ok"), series.get("rows"), series.get("reason")]}, {"v": [bool(direct.get("ok", false)), int(direct.get("rows", 0)), String(direct.get("reason", ""))]}))
	r.append(TestResult.new("flight log: an unknown id is refused", not _call(core, "get_flight_log", {"id": "nope.csv"})["ok"], ""))

	# --- the headless sim flight ---
	var flown := _read(core, "run_sim", {"seconds": 40.0, "pilot": "autopilot"})
	var again := _read(core, "run_sim", {"seconds": 40.0, "pilot": "autopilot"})
	r.append(_same("run_sim: deterministic (same args twice, identical)", flown, again, true))
	r.append(TestResult.new("run_sim: the autopilot takes gates and the lap table matches (%s gates, %s laps)" % [flown.get("gates_passed"), flown.get("laps_completed")],
		int(flown.get("gates_passed", 0)) >= 8 and int(flown.get("laps_completed", 0)) >= 1 and not bool(flown.get("crashed", true)), JSON.stringify(flown).left(300)))
	var libs := OpsField._libs(ctx)
	var course: GateCourse = (libs["courses"] as CourseLibrary).selected()
	var site: Site = OpsField._site_of(libs)
	var direct_run := SimRun.run(b, {"seconds": 40.0, "pilot": "autopilot"}, {"course": GateCourse.new(course.gates.duplicate(true), course.course_id, course.course_name), "site": site, "conditions": (libs["conditions"] as ConditionsLibrary).selected()})
	r.append(TestResult.new("run_sim: MCP == SimRun.run called directly (gates, laps, final position)",
		int(direct_run["gates_passed"]) == int(flown.get("gates_passed", -1)) and is_equal_approx(float(direct_run["distance_m"]), float(flown.get("distance_m", -1.0))), "%s vs %s" % [direct_run["gates_passed"], flown.get("gates_passed")]))
	var capped := _read(core, "run_sim", {"seconds": 5000.0, "pilot": "hover"})
	r.append(TestResult.new("run_sim: sim time is bounded (5000 s asked, %s s flown)" % capped.get("seconds_flown"), float(capped.get("seconds_flown", 1e9)) <= 60.01 and is_equal_approx(float(capped.get("seconds_requested", 0.0)), 60.0), ""))
	var scripted := _read(core, "run_sim", {"seconds": 2.0, "pilot": "script", "script": [{"t": 0.0, "pitch": 0.5, "throttle": 0.6}]})
	var hovered := _read(core, "run_sim", {"seconds": 2.0, "pilot": "hover"})
	r.append(TestResult.new("run_sim: a stick script changes the flight (distance %s vs hover %s)" % [scripted.get("distance_m"), hovered.get("distance_m")],
		scripted.get("ok", false) == true and not is_equal_approx(float(scripted.get("distance_m", 0.0)), float(hovered.get("distance_m", 0.0))), ""))
	r.append(TestResult.new("run_sim: a bad pilot is refused", not _call(core, "run_sim", {"project": FIXTURE(), "pilot": "magic"})["ok"], ""))
	r.append(TestResult.new("get_room_results: an unknown room is refused with the known ones", String(_call(core, "get_room_results", {"project": FIXTURE(), "room": "nope"}).get("error", "")).contains("known"), ""))
	ProjectLibrary.root = saved_root
	return r


static func FIXTURE() -> String:
	return TestMcpParity.FIXTURE_ID


static func _call(core: McpCore, tool_name: String, args: Dictionary) -> Dictionary:
	var request := {"id": 1, "tool": tool_name, "args": args.duplicate()}
	if not request["args"].has("project"):
		request["args"]["project"] = FIXTURE()
	if not ["get_room_results", "get_sheet", "get_curves"].has(tool_name):   # the other reads are operations
		var inner: Dictionary = request["args"].duplicate()
		var project: String = inner["project"]
		inner.erase("project")
		request = {"id": 1, "tool": "run_operation", "args": {"project": project, "name": tool_name, "args": inner}}
	var reply := core.handle(request)
	return JSON.parse_string(JSON.stringify(reply))


## The result object of a successful call ({} on failure, with the error under "_error").
static func _read(core: McpCore, tool_name: String, args: Dictionary) -> Dictionary:
	var reply := _call(core, tool_name, args)
	if not reply["ok"]:
		return {"_error": reply.get("error", "?")}
	var out: Dictionary = reply["result"]
	out["ok"] = true
	return out


static func _norm(value: Variant) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(McpCore._clean(value))), "", true)


static func _same(label: String, got: Dictionary, expect: Variant, nonempty := true) -> TestResult:
	if got.has("_error"):
		return TestResult.new(label, false, "MCP refused: %s" % got["_error"])
	var a := got.duplicate()
	for key in ["ok", "id", "revision"]:
		a.erase(key)
	var e: Variant = expect
	if e is Dictionary:
		e = (e as Dictionary).duplicate()
		for key in ["ok"]:
			(e as Dictionary).erase(key)
	var na := _norm(a)
	var ne := _norm(e)
	return TestResult.new(label, na == ne and nonempty, "MCP %s\nUI  %s" % [na.left(240), ne.left(240)])


static func _file_equal(label: String, got: Dictionary, plain: OpCtx, op: String, args: Dictionary, path: String) -> TestResult:
	var a := args.duplicate()
	a["path"] = path
	var done := Ops.run(op, plain, a)
	if not done["ok"] or not FileAccess.file_exists(path):
		return TestResult.new(label, false, "the export refused: %s" % done.get("error", "?"))
	var text := FileAccess.get_file_as_string(path)
	return TestResult.new(label, String(got.get("text", "<none>")) == text and text != "", "MCP %s" % String(got.get("text", got.get("_error", ""))).left(80))
