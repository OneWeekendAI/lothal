class_name TestCustomClassDesign
extends RefCounted
## A custom class in the Design Space: the class's OWN geometry on screen, the frame-fit warnings from that geometry,
## and every figure from a Build of the class. Also the live pickup: an app that started before the class was made (or
## the MCP server made it) must still open the class's own frame, never swap in a catalog 5" frame.
##
## EXPECTED VALUES ARE DERIVED: positions from the class's angles and arm length (sin / -cos, as MotorGeometry places
## a hub), the prop limit from the neighbour spacing 2 r sin(dtheta / 2), the figures from a Build made here.

const DIR := "user://test_custom_class_design"
## The user's own class (the SIRIN-like heavy lift hex): flat hex, 1600 mm wheelbase, 30" props, 5200 g frame.
const X6 := {"name": "Test X6", "arm_count": 6, "arm_mm": 800.0, "max_prop_inches": 30.0, "mass_g": 5200.0, "base_class": "heavy_lift_x4"}
const OCTO := {"name": "Test Octo", "arm_count": 8, "arm_mm": 500.0, "max_prop_inches": 15.0, "mass_g": 2000.0, "base_class": "heavy_lift_x4"}
const TRI := {"name": "Test Tri", "arm_count": 3, "arm_mm": 400.0, "max_prop_inches": 12.0, "mass_g": 900.0, "base_class": "heavy_lift_x4"}


static func run() -> Array:
	var r: Array = []
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var saved_path := DroneClass.custom_file()
	var path := "%s/parts.json" % DIR
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DroneClass.use_file(path)
	var ctx := OpCtx.for_file("", DIR, path, null, false)
	var made := {}
	for spec in [X6, OCTO, TRI]:
		made[spec["name"]] = Ops.run("create_class", ctx, spec)
	# starting_project saves the class's scaled ESC to the store, so the catalogue is read after it.
	for spec in [X6, OCTO, TRI]:
		DroneClass.starting_project(String(made[spec["name"]]["class_id"]), "t")
	var catalog := PartsCatalog.load_with_custom(path)
	for spec in [X6, OCTO, TRI]:
		r.append_array(_geometry_on_screen(spec, String(made[spec["name"]]["class_id"]), catalog))
	r.append_array(_fit_warnings(catalog, String(made["Test X6"]["class_id"]), path, ctx))
	r.append_array(_figures(catalog, String(made["Test X6"]["class_id"])))
	r.append_array(_sim(catalog, String(made["Test X6"]["class_id"])))
	r.append_array(_external_class(path))
	r.append_array(_live_pickup(String(made["Test X6"]["class_id"])))
	DroneClass.use_file(saved_path)
	return r


static func _space(class_id: String, catalog: PartsCatalog) -> DesignSpace:
	var project := DroneClass.starting_project(class_id, "t")
	return DesignSpace.new(DesignSession.from_project(project), catalog)


## The Design Space's 3D has N motor nodes at the class's positions and none of the base GLB's arms.
static func _geometry_on_screen(spec: Dictionary, class_id: String, catalog: PartsCatalog) -> Array:
	var r: Array = []
	var n := int(spec["arm_count"])
	var arm_m := float(spec["arm_mm"]) / 1000.0
	var ds := _space(class_id, catalog)
	var root := ds._doc_root
	var tag := "%d arms" % n
	var motors := root.find_children("motor_*", "MeshInstance3D", true, false) if root != null else []
	var props := root.find_children("prop_*", "MeshInstance3D", true, false) if root != null else []
	r.append(TestResult.new("class 3D (%s): %d motor nodes and %d prop nodes" % [tag, n, n], motors.size() == n and props.size() == n,
		"motors %d props %d" % [motors.size(), props.size()]))
	r.append(TestResult.new("class 3D (%s): the base class GLB's four arms are gone" % tag,
		root.find_child("frame_arms", true, false) == null and root.find_child("motor_FL", true, false) == null
		and root.find_child("prop_BR", true, false) == null, ""))
	r.append(TestResult.new("class 3D (%s): the model is the generated class geometry" % tag, ds.class_drawn, ""))
	# Each motor sits at the position its angle and the arm length give (derived here, sin / -cos).
	var angles: Array = []
	for i in n:
		angles.append(180.0 / n + 360.0 * i / n)   # the default layout is X-like: the first arm half a step off the nose (a quad: 45 degrees)
	var want: Array = []
	for a in angles:
		want.append(Vector2(sin(deg_to_rad(a)) * arm_m, -cos(deg_to_rad(a)) * arm_m))
	var got: Array = []
	for m in motors:
		got.append(Vector2((m as Node3D).position.x, (m as Node3D).position.z))
	var all_at := true
	var misses := 0
	for w in want:
		var hit := false
		for g in got:
			if (g as Vector2).distance_to(w) < 0.002:
				hit = true
		if not hit:
			misses += 1
			all_at = false
	r.append(TestResult.new("class 3D (%s): every motor sits at a class position (arm %.0f mm)" % [tag, arm_m * 1000.0], all_at,
		"%d of %d missed; got %s" % [misses, n, str(got)]))
	var arms := root.find_children("frame_arm_*", "MeshInstance3D", true, false)
	r.append(TestResult.new("class 3D (%s): %d frame arms drawn from the geometry" % [tag, n], arms.size() == n, str(arms.size())))
	# The other parts stay: centre plates, stack, pack, and each is its own node.
	var kept := true
	for part in ["stack", "battery", "frame_plate_top"]:
		kept = kept and root.find_child(part, true, false) != null
	r.append(TestResult.new("class 3D (%s): centre plate, stack and pack are separate nodes" % tag, kept, ""))
	# Snap / pick see all N motors.
	var map := PartSnap.mount_map(root)
	r.append(TestResult.new("class 3D (%s): the drop map has %d motor mounts" % [tag, n], PartSnap.mounts_for(map, "motor").size() == n,
		str(PartSnap.mounts_for(map, "motor").size())))
	ds.free()
	return r


## The prop-clearance warning comes from the class geometry.
static func _fit_warnings(catalog: PartsCatalog, x6_id: String, path: String, ctx: OpCtx) -> Array:
	var r: Array = []
	var build := DroneClass.starting_project(x6_id, "t").to_build(catalog)
	var ids := _warning_ids(build)
	# 30" on a hex whose neighbours are 800 mm (31.5") apart clears.
	var spacing := 2.0 * 0.8 * sin(deg_to_rad(30.0)) / 0.0254
	r.append(TestResult.new("fit: the X6's neighbouring motors are %.1f\" apart (derived), 30\" props clear" % spacing, spacing > 30.0 and not ids.has(&"prop_clearance"), str(ids)))
	r.append(TestResult.new("fit: no 'props overlap' on the X6", not ids.has(&"prop_overlap"), str(ids)))
	r.append(TestResult.new("fit: no motor-mount warning on the X6 (the class's own pattern)", not ids.has(&"motor_mount"), str(ids)))
	r.append(TestResult.new("fit: the X6 reads a clearance of %.1f\" from its geometry, not a stand-in's 5.1\"" % FrameClearance.max_prop_inches(build.frame),
		is_equal_approx(FrameClearance.max_prop_inches(build.frame), minf(30.0, spacing)), ""))
	# Props that really overlap: a hex of 150 mm arms (neighbours 150 mm = 5.9" apart) declared "max 10 in", flying 7" props.
	var small := Ops.run("create_class", ctx, {"name": "Tight Hex", "arm_count": 6, "arm_mm": 150.0, "max_prop_inches": 10.0, "mass_g": 150.0})
	var project := DroneClass.starting_project(String(small["class_id"]), "t")
	var cat2 := PartsCatalog.load_with_custom(path)
	project.parts["propeller"] = "prop_7040_tri" if not cat2.get_part("prop_7040_tri").is_empty() else _prop_of(cat2, 7.0)
	var tight := project.to_build(cat2)
	var tight_ids := _warning_ids(tight) if tight != null else []
	var tight_spacing := 2.0 * 0.15 * sin(deg_to_rad(30.0)) / 0.0254
	r.append(TestResult.new("fit: a 7\" prop on neighbours %.1f\" apart IS warned (prop_clearance)" % tight_spacing,
		tight != null and tight_spacing < 7.0 and tight_ids.has(&"prop_clearance"), str(tight_ids)))
	return r


static func _prop_of(catalog: PartsCatalog, inches: float) -> String:
	for p in catalog.list_category("propeller"):
		if absf(float(p["specs"].get("diameter_inches", 0.0)) - inches) < 0.05:
			return String(p["part_id"])
	return ""


static func _warning_ids(build: Build) -> Array:
	var ids: Array = []
	for w in build.warnings():
		ids.append(w.id)
	for w in FramePlausibility.warnings_for(build):
		ids.append(w.id)
	return ids


## Every design figure equals a Build made from the class.
static func _figures(catalog: PartsCatalog, class_id: String) -> Array:
	var r: Array = []
	var ds := _space(class_id, catalog)
	var project := DroneClass.starting_project(class_id, "t")
	var build := project.to_build(catalog)
	# The class's own wiring and mounting are the project's decisions too; `Project.to_build` is the parts alone.
	build.harness = Harness.from_overrides(project.harness)
	build.set_assembly(AssemblyTweaks.from_dict(project.assembly).resolved_m(build))
	var fig := ds.session.readouts(catalog)
	r.append(TestResult.new("figures: the session builds from the class's own frame (%d motors)" % build.motor_count(), build.motor_count() == 6 and String(ds.session.selection["frame"]) == String(DroneClass.parts_for(class_id)["frame"]), ""))
	r.append(TestResult.new("figures: weight equals a Build of the class (%.0f g)" % build.all_up_weight_g(), is_equal_approx(float(fig["auw_g"]), build.all_up_weight_g()), str(fig.get("auw_g"))))
	r.append(TestResult.new("figures: the frame mass in the weight is the class's 5200 g, not a stand-in's", absf(float(build.frame.get("mass_g", 0.0)) - 5200.0) < 0.01, str(build.frame.get("mass_g"))))
	ds.free()
	return r


## The app built before the class existed still opens the class's own frame; a part the catalog truly lacks is kept and said.
## The class is made in the REAL store (CustomParts.SAVE_PATH, what the app and the MCP server share), so this test fails
## if the app only ever read its own copy; the file is put back as it was.
static func _live_pickup(_class_id: String) -> Array:
	var r: Array = []
	var real := CustomParts.SAVE_PATH
	var had := FileAccess.file_exists(real)
	var backup := FileAccess.get_file_as_bytes(real) if had else PackedByteArray()
	var shell := DesignApp.new()
	DroneClass.use_file(real)
	var made := Ops.run("create_class", OpCtx.for_file("", DIR, real, null, false), X6.merged({"name": "Live X6"}, true))
	var class_id := String(made["class_id"])
	var frame_id := String(DroneClass.parts_for(class_id)["frame"])
	# The class was made AFTER the app's lab was built (or by the MCP server): not on its rails yet.
	var stale := shell.lab.catalog.get_part(frame_id).is_empty()
	r.append(TestResult.new("live pickup: the lab was built without the class's frame (the stale rails)", stale, frame_id))
	var project := DroneClass.starting_project(class_id, "t")
	shell.container = ProjectContainer.make(project)
	shell.apply_project(project)
	r.append(TestResult.new("live pickup: opening the class keeps its own frame, not frame_5in_freestyle", String(project.parts["frame"]) == frame_id, String(project.parts["frame"])))
	r.append(TestResult.new("live pickup: the lab's rails now offer the class's frame (the store was re-read)", not shell.lab.catalog.get_part(frame_id).is_empty(), ""))
	r.append(TestResult.new("live pickup: the rail shows the class's frame too", String(shell.lab.selection().get("frame", "")) == frame_id, String(shell.lab.selection().get("frame", ""))))
	shell.free()
	var shell2 := DesignApp.new()
	var lost := DroneClass.starting_project(class_id, "t")
	lost.parts["frame"] = "custom_nowhere_frame"
	shell2.container = ProjectContainer.make(lost)   # the sync writes into the OPEN project: make it this one
	shell2.apply_project(lost)
	r.append(TestResult.new("no silent swap: a frame the catalog lacks stays in the project", String(lost.parts["frame"]) == "custom_nowhere_frame", String(lost.parts["frame"])))
	r.append(TestResult.new("no silent swap: and the app says so", shell2.missing_notice.contains("custom_nowhere_frame"), shell2.missing_notice))
	shell2._sync_project()
	r.append(TestResult.new("no silent swap: a later sync does not overwrite it", String(lost.parts["frame"]) == "custom_nowhere_frame", String(lost.parts["frame"])))
	shell2.free()
	# Put the store back as it was.
	if had:
		var f := FileAccess.open(real, FileAccess.WRITE)
		f.store_buffer(backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(real))
	DroneClass.refresh_custom()
	return r


## The sim (Fly) draws the same class geometry: six rotors on the Build's own frame, not the base class GLB.
static func _sim(_catalog: PartsCatalog, class_id: String) -> Array:
	var r: Array = []
	var project := DroneClass.starting_project(class_id, "t")
	# Starting the project may save a scaled ESC (EscFit) into the store: read the catalogue AFTER it, or the build has no ESC and is null.
	var fresh := PartsCatalog.load_with_custom(DroneClass.custom_file())
	var build := project.to_build(fresh)
	var m := SimDroneModel.new()
	m.rebuild(build, class_id, fresh)
	r.append(TestResult.new("sim: the X6 is drawn from its geometry, not the GLB", not m.uses_glb and m.fallback == null and m.content != null, str(m.uses_glb)))
	r.append(TestResult.new("sim: six rotors turn", m.prop_nodes.size() == 6 and m.part_nodes.keys().filter(func(n): return String(n).begins_with("motor_")).size() == 6, str(m.prop_nodes.keys())))
	m.free()
	return r


## A class another process wrote into the shared store is seen by the running app with no restart and no use_file call.
static func _external_class(path: String) -> Array:
	var r: Array = []
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var rec: Dictionary = (doc["classes"][0] as Dictionary).duplicate(true)
	rec["part_id"] = "custom_written_elsewhere"
	rec["name"] = "Written Elsewhere"
	var before := DroneClass.by_id("custom_written_elsewhere").is_empty()
	(doc["classes"] as Array).append(rec)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(doc))
	f.close()
	var seen := not DroneClass.by_id("custom_written_elsewhere").is_empty()
	r.append(TestResult.new("live store: a class written to the shared file by someone else is seen at once", before and seen, "before-empty %s, seen %s" % [before, seen]))
	return r
