class_name OpsField
extends RefCounted
## The Field room's world (area A6): courses and their gates, sites (elevation, size), weather (conditions sets), worlds,
## the Sim's conditions panel, and the Studio's flight logs. All are kind store ops, or reads.
##
## WHERE THEY ACT. The courses file is OpCtx.field_path; the sites and conditions files pair with it
## (SiteLibrary / ConditionsLibrary.path_beside, unless the ctx names them); the worlds live in OpCtx.worlds_dir. The Field
## room and the Sim pass their OPEN libraries (ctx.courses / sites / conditions / worlds), so their in-memory copies stay in
## step; MCP passes nothing and each call loads the files (running SiteLibrary.migrate_courses first, as RoomHost does).
## Either way the op ends by writing exactly the files the room's own `_changed` wrote: courses + sites, and conditions
## only when the edit touched the weather (a gate drag must not materialise a conditions.json nobody authored).
##
## SELECTION IS PERSISTED. The selected course / site / conditions set are saved in their files, so MCP calls compose:
## select_course, then add_gate / set_gate act on it. Gate ops take the gate's INDEX (the UI passes its selected gate)
## and answer `selected_gate`, which the room adopts.


static func _a(type: String, description: String, required := false) -> Dictionary:
	return {"type": type, "required": required, "description": description}


static func _fail(message: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"error": message}
	out.merge(extra)
	return out


static func register() -> void:
	Ops.register({"name": "list_field", "area": "field", "kind": "read", "target": "none",
		"description": "The Field room's world: sites, courses (gate counts, which site each is at), weather sets and worlds, with what is selected.",
		"args": {}, "apply": OpsField._list_field, "parity": {"fixture": "field", "args": {}}})
	Ops.register({"name": "get_course", "area": "field", "kind": "read", "target": "none",
		"description": "A course's gates (position, heading, radius, clearance above the ground) and its site. Default: the selected course.",
		"args": {"course": _a("string", "course id (default: the selected one)")},
		"apply": OpsField._get_course, "parity": {"fixture": "field", "args": {}}})
	Ops.register({"name": "select_course", "area": "field", "kind": "store", "target": "none",
		"description": "Open a course (and select its site), as clicking it in the Field room's rail does. Saved.",
		"args": {"course": _a("string", "course id", true)},
		"apply": OpsField._select_course, "parity": {"fixture": "field", "args": {"course": "second"}}})
	Ops.register({"name": "select_site", "area": "field", "kind": "store", "target": "none",
		"description": "Choose a site and open its first course. Saved.",
		"args": {"site": _a("string", "site id", true)},
		"apply": OpsField._select_site, "parity": {"fixture": "field", "args": {"site": "second"}}})
	Ops.register({"name": "new_course", "area": "field", "kind": "store", "target": "none",
		"description": "A new course (a copy of the default circuit) at a new site of its own, both selected.",
		"args": {"name": _a("string", "the course's name", true)},
		"apply": OpsField._new_course, "parity": {"fixture": "field", "args": {"name": "Parity course"}}})
	Ops.register({"name": "rename_course", "area": "field", "kind": "store", "target": "none",
		"description": "Rename a course (the id never changes). Default: the selected course.",
		"args": {"name": _a("string", "the new name", true), "course": _a("string", "course id (default: the selected one)")},
		"apply": OpsField._rename_course, "parity": {"fixture": "field", "args": {"name": "Renamed"}}})
	Ops.register({"name": "delete_course", "area": "field", "kind": "store", "target": "none",
		"description": "Delete a course (the last one cannot be deleted). Default: the selected course.",
		"args": {"course": _a("string", "course id (default: the selected one)")},
		"apply": OpsField._delete_course, "parity": {"fixture": "field", "args": {}}})
	Ops.register({"name": "add_gate", "area": "field", "kind": "store", "target": "none",
		"description": "Add a gate on the selected course, halfway along the leg after gate `after`, facing the way the leg runs.",
		"args": {"after": _a("integer", "index of the gate the new one follows (default 0)")},
		"apply": OpsField._add_gate, "parity": {"fixture": "field", "args": {"after": 1}}})
	Ops.register({"name": "remove_gate", "area": "field", "kind": "store", "target": "none",
		"description": "Remove a gate from the selected course (the last gate cannot be removed).",
		"args": {"gate": _a("integer", "gate index", true)},
		"apply": OpsField._remove_gate, "parity": {"fixture": "field", "args": {"gate": 1}}})
	Ops.register({"name": "reorder_gate", "area": "field", "kind": "store", "target": "none",
		"description": "Move a gate earlier (-1) or later (+1) in the running order of the selected course.",
		"args": {"gate": _a("integer", "gate index", true), "delta": _a("integer", "places to move it (negative = earlier)", true)},
		"apply": OpsField._reorder_gate, "parity": {"fixture": "field", "args": {"gate": 1, "delta": 1}}})
	Ops.register({"name": "set_gate", "area": "field", "kind": "store", "target": "none",
		"description": "Edit one gate of the selected course. x and z (together) move it on the ground, keeping its clearance above the terrain; height_m sets the clearance; heading_deg and radius_m turn and size the ring. Warns, never clamps to the site.",
		"args": {"gate": _a("integer", "gate index", true), "x": _a("number", "ground position x (with z)"), "z": _a("number", "ground position z (with x)"),
			"height_m": _a("number", "clearance above the ground, m"), "heading_deg": _a("number", "heading, degrees"), "radius_m": _a("number", "ring radius, m")},
		"apply": OpsField._set_gate, "parity": {"fixture": "field", "args": {"gate": 1, "x": 12.0, "z": -7.0, "height_m": 3.0, "heading_deg": 30.0, "radius_m": 1.25}}})
	Ops.register({"name": "set_site", "area": "field", "kind": "store", "target": "none",
		"description": "Edit the selected course's site: elevation above sea level and the field's width and length.",
		"args": {"elevation_m": _a("number", "metres above sea level"), "width_m": _a("number", "field width, m (5 to 1000)"), "length_m": _a("number", "field length, m (5 to 1000)")},
		"apply": OpsField._set_site, "parity": {"fixture": "field", "args": {"elevation_m": 1500.0, "width_m": 80.0, "length_m": 120.0}}})
	Ops.register({"name": "set_weather", "area": "field", "kind": "store", "target": "none",
		"description": "Edit the weather the Field room flies in. temperature_c selects (or makes) the calm set at that temperature first; the rest edit the selected conditions set in place.",
		"args": {"temperature_c": _a("number", "air temperature, C"), "gust_tau_s": _a("number", "gust settling time, s"), "wind_speed_mps": _a("number", "steady wind, m/s"),
			"wind_from_deg": _a("number", "bearing the wind comes from, 0 = north"), "gustiness_mps": _a("number", "gust amplitude, m/s"), "humidity_pct": _a("number", "relative humidity, %"),
			"roughness_z0_m": _a("number", "surface roughness, m"), "wind_ref_height_m": _a("number", "wind reference height, m")},
		"apply": OpsField._set_weather, "parity": {"fixture": "field", "args": {"temperature_c": 30.0, "wind_speed_mps": 6.0, "wind_from_deg": 400.0, "gustiness_mps": 2.0, "gust_tau_s": 3.0, "humidity_pct": 40.0, "roughness_z0_m": 0.1, "wind_ref_height_m": 12.0}}})
	Ops.register({"name": "list_worlds", "area": "field", "kind": "read", "target": "none",
		"description": "The worlds in the worlds folder (id, name, elevation, wind, temperature).",
		"args": {}, "apply": OpsField._list_worlds, "parity": {"fixture": "field", "args": {}}})
	Ops.register({"name": "apply_world_to_field", "area": "field", "kind": "store", "target": "none",
		"description": "Load a world into the Field room: its weather onto the selected conditions set, its ground (elevation, terrain, obstacles) onto the selected site. Saved.",
		"args": {"world": _a("string", "world id (list_worlds)", true)},
		"apply": OpsField._apply_world_to_field, "parity": {"fixture": "field", "args": {"world": "parity_world"}}})
	Ops.register({"name": "save_world", "area": "field", "kind": "store", "target": "none",
		"description": "Save a world (the World Editor's whole document, World.to_data shape) into the worlds folder, replacing one with the same id.",
		"args": {"document": _a("object", "the world document", true)},
		"apply": OpsField._save_world, "parity": {"fixture": "field", "args": {"document": "$WORLD_DOC"}}})
	Ops.register({"name": "import_world_elevation", "area": "field", "kind": "store", "target": "none",
		"description": "Replace a world's ground with a heightfield built from GeoTIFF bytes (the Field room's Re-import elevation, after its fetch), and, when `apply` is true, load the world into the selected site. A tile that does not parse changes nothing.",
		"args": {"world": _a("string", "world id", true), "tile_base64": _a("string", "the GeoTIFF bytes, base64", true), "apply": _a("boolean", "also load the world into the Field room (default true)")},
		"apply": OpsField._import_world_elevation, "parity": {"fixture": "field", "args": {"world": "parity_world", "tile_base64": "$WORLD_TILE"}}})
	Ops.register({"name": "apply_conditions_edit", "area": "field", "kind": "store", "target": "none",
		"description": "The Sim's conditions panel Apply: the typed numbers onto the selected weather set (Standard is forked to \"Custom\" first) and the elevation onto the open course's site. Keys: wind_speed_mps, wind_from_deg, gustiness_mps, temperature_c, humidity_pct, dir_sigma_deg, speed_sigma_frac, elevation_m.",
		"args": {"edit": _a("object", "the typed numbers (any subset)", true)},
		"apply": OpsField._apply_conditions_edit, "parity": {"fixture": "field", "args": {"edit": {"wind_speed_mps": 5.0, "wind_from_deg": -90.0, "gustiness_mps": 1.5, "temperature_c": 25.0, "humidity_pct": 50.0, "elevation_m": 800.0, "speed_sigma_frac": 0.2}}}})
	Ops.register({"name": "select_conditions", "area": "field", "kind": "store", "target": "none",
		"description": "Select a saved weather set. Saved.",
		"args": {"conditions": _a("string", "conditions set id (list_field)", true)},
		"apply": OpsField._select_conditions, "parity": {"fixture": "field", "args": {"conditions": "$CALM_SET"}}})
	Ops.register({"name": "absorb_parked_temperatures", "area": "field", "kind": "store", "target": "none",
		"description": "What the app does when it opens: move every temperature an old course left parked on its site into a weather set (the calm set at that temperature, made if there is none), clear it from the site, and select the set of the open course's site. CHANGES USER DATA: writes the sites and conditions files, and can change the selected weather; cannot be undone. With nothing parked it writes nothing (`moved` false).",
		"args": {}, "apply": OpsField._absorb_parked_temperatures, "parity": {"fixture": "field_parked", "args": {}}})
	Ops.register({"name": "apply_world_to_conditions", "area": "field", "kind": "store", "target": "none",
		"description": "The Sim's World chips: the world's weather onto a set of its own (never Standard, id world_<id>), its ground onto the open course's site, both saved.",
		"args": {"world": _a("string", "world id", true)},
		"apply": OpsField._apply_world_to_conditions, "parity": {"fixture": "field", "args": {"world": "parity_world"}}})
	Ops.register({"name": "list_flight_logs", "area": "field", "kind": "read", "target": "none",
		"description": "The recorded flights in the Studio, newest first: id, when, duration, aircraft, whether the trace has a respawn teleport, and whether the header was readable.",
		"args": {}, "apply": OpsField._list_flight_logs, "parity": {"fixture": "field", "args": {}}})
	Ops.register({"name": "delete_flight_log", "area": "field", "kind": "store", "target": "none",
		"description": "Delete a recorded flight (the Studio's Delete flight). The file is removed for good.",
		"args": {"id": _a("string", "the log's id, its file name (list_flight_logs)", true)},
		"apply": OpsField._delete_flight_log, "parity": {"fixture": "field", "args": {"id": "flight-20260101-000001.csv"}}})


# ---------------------------------------------------------------------------
# Loading and saving the three libraries
# ---------------------------------------------------------------------------

static func sites_path_of(ctx: OpCtx) -> String:
	return ctx.sites_path if ctx.sites_path != "" else SiteLibrary.path_beside(ctx.field_path)


static func conditions_path_of(ctx: OpCtx) -> String:
	return ctx.conditions_path if ctx.conditions_path != "" else ConditionsLibrary.path_beside(ctx.field_path)


## The open libraries, or the files' (sites migrated first, as RoomHost does so a v1 course keeps its elevation).
static func _libs(ctx: OpCtx) -> Dictionary:
	var c := ctx.courses
	var s := ctx.sites
	var w := ctx.conditions
	if s == null:
		s = SiteLibrary.migrate_courses(ctx.field_path, sites_path_of(ctx))
	if c == null:
		c = CourseLibrary.load_from(ctx.field_path)
	if w == null:
		w = ConditionsLibrary.load_from(conditions_path_of(ctx))
	return {"courses": c, "sites": s, "conditions": w}


static func _worlds(ctx: OpCtx) -> WorldLibrary:
	if ctx.worlds != null:
		return ctx.worlds
	return WorldLibrary.load_dir(ctx.worlds_dir)


## The room's `_changed`: courses and sites always, conditions only for a weather edit. "" or the file that would not write.
static func _persist(ctx: OpCtx, libs: Dictionary, weather: bool) -> String:
	var courses: CourseLibrary = libs["courses"]
	var selected := courses.selected()
	if selected != null:
		courses.put(selected)
	if not courses.save(ctx.field_path):
		return ctx.field_path
	if not (libs["sites"] as SiteLibrary).save(sites_path_of(ctx)):
		return sites_path_of(ctx)
	if weather and not (libs["conditions"] as ConditionsLibrary).save(conditions_path_of(ctx)):
		return conditions_path_of(ctx)
	return ""


static func _done(ctx: OpCtx, libs: Dictionary, weather: bool, data: Dictionary = {}) -> Dictionary:
	var bad := _persist(ctx, libs, weather)
	if bad != "":
		return _fail("could not write %s" % bad)
	return data


static func _site_of(libs: Dictionary) -> Site:
	var sites: SiteLibrary = libs["sites"]
	var course := (libs["courses"] as CourseLibrary).selected()
	if course != null and sites.has(course.site_id):
		return sites.site(course.site_id)
	return sites.selected()


static func _ground(libs: Dictionary, x: float, z: float) -> float:
	var here := _site_of(libs)
	return here.terrain.height_at(x, z) if here != null and here.terrain != null else 0.0


static func _clearance(libs: Dictionary, gate: Dictionary) -> float:
	var at: Vector3 = gate["position"]
	return at.y - _ground(libs, at.x, at.z)


static func _gate_view(libs: Dictionary, gate: Dictionary) -> Dictionary:
	var at: Vector3 = gate["position"]
	return {"x": at.x, "y": at.y, "z": at.z, "heading_deg": rad_to_deg(GateCourse.gate_heading_rad(gate)),
		"radius_m": float(gate["radius"]), "height_above_ground_m": _clearance(libs, gate)}


static func _bad_gate(course: GateCourse, index: int) -> String:
	if course == null or index < 0 or index >= course.gates.size():
		return "no gate %d (the selected course has %d)" % [index, course.gates.size() if course != null else 0]
	return ""


# ---------------------------------------------------------------------------
# Reads
# ---------------------------------------------------------------------------

static func _list_field(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	var libs := _libs(ctx)
	var courses: CourseLibrary = libs["courses"]
	var sites: SiteLibrary = libs["sites"]
	var conditions: ConditionsLibrary = libs["conditions"]
	var site_rows: Array = []
	for id in sites.ids():
		var s := sites.site(id)
		site_rows.append({"id": id, "name": s.site_name, "elevation_m": s.elevation_m, "width_m": s.extent().x, "length_m": s.extent().y})
	var course_rows: Array = []
	for id in courses.ids():
		var c := courses.course(id)
		course_rows.append({"id": id, "name": c.course_name, "site_id": c.site_id, "gates": c.gates.size()})
	var set_rows: Array = []
	for id in conditions.ids():
		var w := conditions.conditions(id)
		set_rows.append({"id": id, "name": w.conditions_name, "wind_speed_mps": w.wind_speed_mps, "wind_from_deg": w.wind_from_deg,
			"gustiness_mps": w.gustiness_mps, "temperature_c": w.temperature_c, "humidity_pct": w.humidity_pct})
	return {"selected_course": courses.selected_id, "selected_site": sites.selected_id if sites.selected() != null else "",
		"selected_conditions": conditions.selected_id, "sites": site_rows, "courses": course_rows, "conditions": set_rows,
		"worlds": Array(_worlds(ctx).ids())}


static func _get_course(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var libs := _libs(ctx)
	var courses: CourseLibrary = libs["courses"]
	var id := String(args.get("course", courses.selected_id))
	var course := courses.course(id)
	if course == null:
		return _fail("no course \"%s\" (list_field)" % id)
	var gates: Array = []
	for g in course.gates:
		gates.append(_gate_view(libs, g))
	return {"id": id, "name": course.course_name, "site_id": course.site_id, "gates": gates}


static func _list_worlds(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	var lib := _worlds(ctx)
	var rows: Array = []
	for id in lib.ids():
		var w := lib.world(id)
		rows.append({"id": id, "name": w.world_name, "elevation_m": w.origin_elevation_m, "wind_speed_mps": w.wind_speed_mps, "temperature_c": w.temperature_c})
	return {"worlds": rows}


static func _list_flight_logs(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	var lib := _logs(ctx)
	var rows: Array = []
	for id in lib.ids():
		var row := lib.row(id)
		row["id"] = id
		rows.append(row)
	return {"logs": rows}


static func _logs(ctx: OpCtx) -> FlightLogLibrary:
	return ctx.flight_logs if ctx.flight_logs != null else FlightLogLibrary.load_from(ctx.logs_dir)


static func _delete_flight_log(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var lib := _logs(ctx)
	var id := String(args["id"])
	if not lib.has(id):
		return _fail("no flight log \"%s\" (list_flight_logs)" % id)
	if not lib.remove(id):
		return _fail("could not delete %s" % id)
	return {"deleted": id}


# ---------------------------------------------------------------------------
# Selecting, creating, deleting courses
# ---------------------------------------------------------------------------

static func _select_course(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var libs := _libs(ctx)
	var courses: CourseLibrary = libs["courses"]
	if not courses.select(String(args["course"])):
		return _fail("no course \"%s\" (list_field)" % String(args["course"]))
	var where := courses.selected().site_id
	if (libs["sites"] as SiteLibrary).has(where):
		(libs["sites"] as SiteLibrary).select(where)
	return _done(ctx, libs, false, {"selected_course": courses.selected_id, "selected_gate": 0})


static func _select_site(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var libs := _libs(ctx)
	var sites: SiteLibrary = libs["sites"]
	var courses: CourseLibrary = libs["courses"]
	if not sites.select(String(args["site"])):
		return _fail("no site \"%s\" (list_field)" % String(args["site"]))
	for id in courses.ids():   # the first course laid out at this site, in the library's order
		if courses.course(id).site_id == sites.selected_id:
			courses.select(id)
			break
	return _done(ctx, libs, false, {"selected_site": sites.selected_id, "selected_course": courses.selected_id, "selected_gate": 0})


static func _new_course(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var libs := _libs(ctx)
	var courses: CourseLibrary = libs["courses"]
	var sites: SiteLibrary = libs["sites"]
	var created := courses.create(String(args["name"]))
	created.site_id = sites.create(String(args["name"])).site_id
	courses.select(created.course_id)
	sites.select(created.site_id)
	return _done(ctx, libs, false, {"course_id": created.course_id, "site_id": created.site_id, "selected_gate": 0})


static func _rename_course(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var name := String(args["name"]).strip_edges()
	if name == "":
		return _fail("a course needs a name")
	var libs := _libs(ctx)
	var courses: CourseLibrary = libs["courses"]
	var id := String(args.get("course", courses.selected_id))
	if not courses.rename(id, name):
		return _fail("no course \"%s\" (list_field)" % id)
	return _done(ctx, libs, false, {"course_id": id, "name": name})


static func _delete_course(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var libs := _libs(ctx)
	var courses: CourseLibrary = libs["courses"]
	var id := String(args.get("course", courses.selected_id))
	if not courses.remove(id):
		return _fail("could not delete \"%s\": no such course, or it is the last one" % id)
	return _done(ctx, libs, false, {"deleted": id, "selected_course": courses.selected_id, "selected_gate": 0})


# ---------------------------------------------------------------------------
# Gates
# ---------------------------------------------------------------------------

static func _add_gate(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var libs := _libs(ctx)
	var course := (libs["courses"] as CourseLibrary).selected()
	var gates := course.gates
	var at := 0
	if gates.is_empty():
		gates.append(GateCourse.make_gate(Vector3(0.0, GateCourse.GATE_LOW_M, 0.0), 0.0, GateCourse.GATE_INNER_RADIUS_M))
		return _done(ctx, libs, false, {"selected_gate": 0, "gates": 1})
	at = int(args.get("after", 0))
	if at < 0 or at >= gates.size():
		return _fail("no gate %d (the selected course has %d)" % [at, gates.size()])
	var here: Dictionary = gates[at]
	var next: Dictionary = gates[(at + 1) % gates.size()]
	var midpoint: Vector3 = (here["position"] + next["position"]) * 0.5
	var along: Vector3 = next["position"] - here["position"]
	var heading := GateCourse.gate_heading_rad(here) if along.length() < 0.01 else atan2(along.x, -along.z)
	gates.insert(at + 1, GateCourse.make_gate(midpoint, heading, float(here["radius"])))
	return _done(ctx, libs, false, {"selected_gate": at + 1, "gates": gates.size()})


static func _remove_gate(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var libs := _libs(ctx)
	var course := (libs["courses"] as CourseLibrary).selected()
	var index := int(args["gate"])
	var bad := _bad_gate(course, index)
	if bad != "":
		return _fail(bad)
	if course.gates.size() <= 1:
		return _fail("the last gate cannot be removed")
	course.gates.remove_at(index)
	return _done(ctx, libs, false, {"selected_gate": clampi(index, 0, course.gates.size() - 1), "gates": course.gates.size()})


static func _reorder_gate(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var libs := _libs(ctx)
	var course := (libs["courses"] as CourseLibrary).selected()
	var index := int(args["gate"])
	var bad := _bad_gate(course, index)
	if bad != "":
		return _fail(bad)
	var target := index + int(args["delta"])
	if target < 0 or target >= course.gates.size():
		return _fail("gate %d cannot move by %d (the course has %d gates)" % [index, int(args["delta"]), course.gates.size()])
	var gate: Dictionary = course.gates[index]
	course.gates.remove_at(index)
	course.gates.insert(target, gate)
	return _done(ctx, libs, false, {"selected_gate": target})


static func _set_gate(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var libs := _libs(ctx)
	var course := (libs["courses"] as CourseLibrary).selected()
	var index := int(args["gate"])
	var bad := _bad_gate(course, index)
	if bad != "":
		return _fail(bad)
	if args.has("x") != args.has("z"):
		return _fail("x and z move a gate together: give both")
	var gate: Dictionary = course.gates[index]
	if args.has("x"):   # the y of a position is ignored: the clearance above the ground is kept
		var above := _clearance(libs, gate)
		var x := float(args["x"])
		var z := float(args["z"])
		gate["position"] = Vector3(x, _ground(libs, x, z) + above, z)
	if args.has("height_m"):
		var at: Vector3 = gate["position"]
		gate["position"] = Vector3(at.x, _ground(libs, at.x, at.z) + float(args["height_m"]), at.z)
	if args.has("heading_deg"):
		gate["normal"] = GateCourse.make_gate(gate["position"], deg_to_rad(float(args["heading_deg"])), float(gate["radius"]))["normal"]
	if args.has("radius_m"):
		gate["radius"] = float(args["radius_m"])
	return _done(ctx, libs, false, {"selected_gate": index, "gate": _gate_view(libs, gate)})


# ---------------------------------------------------------------------------
# Site and weather
# ---------------------------------------------------------------------------

static func _set_site(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var libs := _libs(ctx)
	var here := _site_of(libs)
	if here == null:
		return _fail("there is no site to edit")
	if args.has("elevation_m"):
		here.elevation_m = AirDensity.new(float(args["elevation_m"]), 0.0).elevation_m
	if args.has("width_m") or args.has("length_m"):
		var was := here.terrain
		var width := clampf(float(args["width_m"]), FieldSystem.MIN_SITE_DIM_M, FieldSystem.MAX_SITE_DIM_M) if args.has("width_m") else was.width_m
		var length := clampf(float(args["length_m"]), FieldSystem.MIN_SITE_DIM_M, FieldSystem.MAX_SITE_DIM_M) if args.has("length_m") else was.length_m
		here.terrain = Terrain.shaped(was.shape, width, length, was.dims.duplicate(true), was.center_x_m, was.center_z_m)
	return _done(ctx, libs, false, {"site_id": here.site_id, "elevation_m": here.elevation_m, "width_m": here.extent().x, "length_m": here.extent().y})


static func _set_weather(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var libs := _libs(ctx)
	var conditions: ConditionsLibrary = libs["conditions"]
	if args.has("temperature_c"):
		var chosen := conditions.at_temperature(AirDensity.new(0.0, float(args["temperature_c"])).temperature_c)
		conditions.select(chosen.conditions_id)
	var now := conditions.selected()
	if now == null:
		return _fail("there is no weather set selected")
	if args.has("gust_tau_s"):
		now.gust_tau_s = clampf(float(args["gust_tau_s"]), FieldSystem.MIN_GUST_TAU_S, FieldSystem.MAX_GUST_TAU_S)
	if args.has("wind_speed_mps"):
		now.wind_speed_mps = clampf(float(args["wind_speed_mps"]), 0.0, FieldSystem.MAX_WIND_SPEED_MPS)
	if args.has("wind_from_deg"):
		now.wind_from_deg = fposmod(float(args["wind_from_deg"]), 360.0)
	if args.has("gustiness_mps"):
		now.gustiness_mps = clampf(float(args["gustiness_mps"]), 0.0, FieldSystem.MAX_GUSTINESS_MPS)
	if args.has("humidity_pct"):
		now.humidity_pct = clampf(float(args["humidity_pct"]), 0.0, 100.0)
	if args.has("roughness_z0_m"):
		now.roughness_z0_m = clampf(float(args["roughness_z0_m"]), FieldSystem.MIN_ROUGHNESS_M, FieldSystem.MAX_ROUGHNESS_M)
	if args.has("wind_ref_height_m"):
		now.wind_ref_height_m = clampf(float(args["wind_ref_height_m"]), FieldSystem.MIN_REF_HEIGHT_M, FieldSystem.MAX_REF_HEIGHT_M)
	return _done(ctx, libs, true, {"conditions_id": now.conditions_id, "conditions_name": now.conditions_name})


# ---------------------------------------------------------------------------
# Worlds
# ---------------------------------------------------------------------------

static func _world_or_fail(ctx: OpCtx, id: String) -> Variant:
	var lib := _worlds(ctx)
	if lib.count() == 0:
		lib.ensure_presets()
	var w := lib.world(id)
	if w == null:
		return _fail("no world \"%s\" (list_worlds)" % id)
	return w


static func _apply_world_to_field(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var found: Variant = _world_or_fail(ctx, String(args["world"]))
	if found is Dictionary:
		return found
	return _apply_field(ctx, found as World)


static func _apply_field(ctx: OpCtx, w: World) -> Dictionary:
	var libs := _libs(ctx)
	var here := _site_of(libs)
	var now := (libs["conditions"] as ConditionsLibrary).selected()
	if here == null or now == null:
		return _fail("there is no site or weather set selected to load the world into")
	var c := w.to_conditions()
	now.wind_speed_mps = c.wind_speed_mps
	now.wind_from_deg = c.wind_from_deg
	now.gustiness_mps = c.gustiness_mps
	now.gust_tau_s = c.gust_tau_s
	now.temperature_c = c.temperature_c
	now.humidity_pct = c.humidity_pct
	now.roughness_z0_m = c.roughness_z0_m
	now.wind_ref_height_m = c.wind_ref_height_m
	here.elevation_m = w.origin_elevation_m
	here.terrain = w.terrain
	here.obstacles = w.obstacles
	return _done(ctx, libs, true, {"applied_world": w.world_id})


static func _save_world(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var w := World.from_data(args["document"])
	if w.world_id.strip_edges() == "":
		return _fail("a world needs an id")
	if not _worlds(ctx).put(w):
		return _fail("could not write the world %s" % w.world_id)
	return {"world": w.world_id}


static func _import_world_elevation(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var found: Variant = _world_or_fail(ctx, String(args["world"]))
	if found is Dictionary:
		return found
	var w: World = found
	var res := ElevationImport.apply_bytes(w, Marshalls.base64_to_raw(String(args["tile_base64"])), ElevationImport.DEFAULT_STEP_M,
		ElevationImport.DEFAULT_PAD_M, "re-imported from the Field room")
	if not bool(res["ok"]):
		return _fail(String(res["error"]))
	if not _worlds(ctx).put(w):
		return _fail("could not write the world %s" % w.world_id)
	var out := {"world": w.world_id, "missing_nodes": int(res["missing_nodes"]), "home_elevation_m": float(res["home_elevation_m"])}
	if bool(args.get("apply", true)):
		var applied := _apply_field(ctx, w)
		if applied.has("error"):
			return applied
	return out


# ---------------------------------------------------------------------------
# The Sim's conditions panel
# ---------------------------------------------------------------------------

static func _apply_conditions_edit(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var libs := _libs(ctx)
	var conditions: ConditionsLibrary = libs["conditions"]
	var edit: Dictionary = args["edit"]
	var now := conditions.selected()
	if now == null:
		return _fail("there is no weather set selected")
	if now.conditions_id == Conditions.STANDARD_ID:
		var forked := conditions.create("Custom")
		forked.wind_speed_mps = now.wind_speed_mps
		now = forked
		conditions.select(forked.conditions_id)
	now.wind_speed_mps = maxf(float(edit.get("wind_speed_mps", now.wind_speed_mps)), 0.0)
	now.wind_from_deg = fposmod(float(edit.get("wind_from_deg", now.wind_from_deg)), 360.0)
	now.gustiness_mps = maxf(float(edit.get("gustiness_mps", now.gustiness_mps)), 0.0)
	now.temperature_c = AirDensity.new(0.0, float(edit.get("temperature_c", now.temperature_c))).temperature_c
	now.humidity_pct = clampf(float(edit.get("humidity_pct", now.humidity_pct)), 0.0, 100.0)
	now.dir_sigma_deg = maxf(float(edit.get("dir_sigma_deg", now.dir_sigma_deg)), Conditions.DIR_SIGMA_AUTO)
	now.speed_sigma_frac = maxf(float(edit.get("speed_sigma_frac", now.speed_sigma_frac)), 0.0)
	var here := _site_of(libs)
	var site_edited := false
	if here != null and edit.has("elevation_m"):
		here.elevation_m = AirDensity.new(float(edit["elevation_m"]), 0.0).elevation_m
		site_edited = true
	if site_edited and not (libs["sites"] as SiteLibrary).save(sites_path_of(ctx)):
		return _fail("could not write %s" % sites_path_of(ctx))
	if not conditions.save(conditions_path_of(ctx)):
		return _fail("could not write %s" % conditions_path_of(ctx))
	return {"conditions_id": now.conditions_id, "conditions_name": now.conditions_name}


static func _select_conditions(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var libs := _libs(ctx)
	var conditions: ConditionsLibrary = libs["conditions"]
	if not conditions.select(String(args["conditions"])):
		return _fail("no weather set \"%s\" (list_field)" % String(args["conditions"]))
	if not conditions.save(conditions_path_of(ctx)):
		return _fail("could not write %s" % conditions_path_of(ctx))
	return {"selected_conditions": conditions.selected_id}


static func _absorb_parked_temperatures(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	var libs := _libs(ctx)
	var sites: SiteLibrary = libs["sites"]
	var conditions: ConditionsLibrary = libs["conditions"]
	var parked := {}
	for id in sites.ids():
		if sites.site(id).parked_temperature_c != null:
			parked[id] = sites.site(id).parked_temperature_c
	var moved := conditions.absorb_parked_temperatures(sites, _site_of(libs))
	if moved:
		# The weather first: if a write fails, the temperature is still parked on its site and a retry finds its set.
		if not conditions.save(conditions_path_of(ctx)):
			return _fail("could not write %s" % conditions_path_of(ctx))
		if not sites.save(sites_path_of(ctx)):
			return _fail("could not write %s" % sites_path_of(ctx))
	return {"moved": moved, "temperatures_c": parked, "selected_conditions": conditions.selected_id}


static func _apply_world_to_conditions(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var found: Variant = _world_or_fail(ctx, String(args["world"]))
	if found is Dictionary:
		return found
	var w: World = found
	var libs := _libs(ctx)
	var here := _site_of(libs)
	if here == null:
		return _fail("there is no site to load the world's ground into")
	var conditions: ConditionsLibrary = libs["conditions"]
	var c := w.to_conditions()
	c.conditions_id = "world_%s" % w.world_id
	c.conditions_name = w.world_name
	conditions.put(c)
	conditions.select(c.conditions_id)
	here.elevation_m = w.origin_elevation_m
	here.terrain = w.terrain
	here.obstacles = w.obstacles
	if not (libs["sites"] as SiteLibrary).save(sites_path_of(ctx)):
		return _fail("could not write %s" % sites_path_of(ctx))
	if not conditions.save(conditions_path_of(ctx)):
		return _fail("could not write %s" % conditions_path_of(ctx))
	return {"applied_world": w.world_id, "conditions_id": c.conditions_id}
