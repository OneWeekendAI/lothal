class_name TestCustomClass
extends RefCounted
## Custom classes (heavy-lift item 4), the model and ops half. The UI half is test_custom_class_ui.gd.
## Spec: CUSTOM_CLASS_SPEC.md. Mutation proofs: CUSTOM_CLASS_TRACKER.md.
##
## EXPECTED VALUES ARE DERIVED, never read off the code under test:
##  - a class with N arms has N thrusters (motor_total = N, or 2N coaxial) and one motor-out line per motor;
##  - a hex loses a motor and survives (6 spare-able rotors), a 3-arm tri cannot hold level: every motor-out line says so;
##  - a derived mass is base frame mass x arms/base arms x arm/base arm, worked below with the 5" frame (110 g, 110 mm, 4 arms).

const DIR := "user://test_custom_class"
const HEX := {"name": "Test Hex", "arm_count": 6, "arm_mm": 150.0, "max_prop_inches": 5.1, "mass_g": 140.0}
const COAX := {"name": "Test Coax", "arm_count": 4, "coaxial": true, "arm_mm": 160.0, "max_prop_inches": 5.1}
const UNEVEN := {"name": "Test Uneven", "arm_count": 5, "arm_angles_deg": [0.0, 70.0, 150.0, 210.0, 300.0], "arm_mm": 130.0,
	"max_prop_inches": 4.0, "mass_g": 95.5}
const TRI := {"name": "Test Tri", "arm_count": 3, "arm_mm": 140.0, "max_prop_inches": 5.0}


static func run() -> Array:
	var r: Array = []
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var saved_path := DroneClass.custom_file()
	r.append_array(_ops_basics())
	r.append_array(_ui_equals_mcp())
	r.append_array(_reopen())
	r.append_array(_picker())
	r.append_array(_hover())
	r.append_array(_motor_out())
	r.append_array(_delete())
	r.append_array(_base_inheritance())
	r.append_array(_read_sees_classes())
	r.append_array(_refusals_and_no_limits())
	DroneClass.use_file(saved_path)
	return r


# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------

static func _fresh(tag: String) -> String:
	var path := "%s/%s.json" % [DIR, tag]
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DroneClass.use_file(path)
	return path


static func _ctx(path: String) -> OpCtx:
	return OpCtx.for_file("", DIR, path, null, false)


static func _make(path: String, args: Dictionary) -> Dictionary:
	return Ops.run("create_class", _ctx(path), args)


static func _build_of(path: String, class_id: String) -> Build:
	var project := DroneClass.starting_project(class_id, "t")
	return project.to_build(PartsCatalog.load_with_custom(path))


static func _bytes(path: String) -> String:
	return FileAccess.get_file_as_string(path)


static func _motor_lines(b: Build) -> Array:
	var out: Array = []
	for t in TestArmMatrix._texts(b):
		if String(t).begins_with("Motor ") and " out: " in String(t):
			out.append(String(t))
	return out


# ---------------------------------------------------------------------------
# ops
# ---------------------------------------------------------------------------

static func _ops_basics() -> Array:
	var r: Array = []
	var path := _fresh("basics")
	var made := _make(path, {"name": "Derived Hex", "arm_count": 6, "arm_mm": 220.0, "max_prop_inches": 5.0})
	# Derived: 110 g x (6 / 4) x (220 / 110) = 330 g, labelled as derived with its formula.
	r.append(TestResult.new("derived mass is base 110 g x 6/4 x 220/110 = 330 g", bool(made["ok"]) and is_equal_approx(float(made["mass_g"]), 330.0), str(made)))
	r.append(TestResult.new("derived mass is labelled derived, with the formula and its inputs",
		made["mass_basis"] == "derived" and "base frame 110 g" in String(made["mass_note"]) and "6 arms / 4 arms" in String(made["mass_note"]), str(made.get("mass_note"))))
	var typed := _make(path, {"name": "Typed Hex", "arm_count": 6, "mass_g": 71.5})
	r.append(TestResult.new("typed mass is kept exactly and labelled yours",
		is_equal_approx(float(typed["mass_g"]), 71.5) and typed["mass_basis"] == "yours" and "you entered" in String(typed["mass_note"]), str(typed)))
	var frame := PartsCatalog.load_with_custom(path).get_part(String(made["frame_id"]))
	r.append(TestResult.new("the class made ONE frame part, a custom frame carrying arm_count 6",
		not frame.is_empty() and int(frame["specs"].get("arm_count", 0)) == 6 and float(frame["mass_g"]) == 330.0, str(frame.get("specs"))))
	var quad := _make(path, {"name": "Plain Quad", "arm_count": 4})
	var qframe := PartsCatalog.load_with_custom(path).get_part(String(quad["frame_id"]))
	r.append(TestResult.new("a plain even quad keeps the standard quad (no arm_count on its frame)", not (qframe["specs"] as Dictionary).has("arm_count"), str(qframe.get("specs"))))
	var upd := Ops.run("update_class", _ctx(path), {"class_id": made["class_id"], "arm_mm": 100.0})
	# 110 x 1.5 x 100/110 = 150 g: a derived mass follows the edit.
	r.append(TestResult.new("update_class: a derived mass follows the arm length (150 g)", bool(upd["ok"]) and is_equal_approx(float(upd["mass_g"]), 150.0), str(upd)))
	var after := PartsCatalog.load_with_custom(path).get_part(String(made["frame_id"]))
	r.append(TestResult.new("update_class rewrote the SAME frame id with the new arm", float(after["specs"]["arm_mm"]) == 100.0, str(after.get("specs"))))
	var user_kept := Ops.run("update_class", _ctx(path), {"class_id": typed["class_id"], "arm_mm": 300.0})
	r.append(TestResult.new("update_class: a typed mass is not overwritten by an edit", is_equal_approx(float(user_kept["mass_g"]), 71.5), str(user_kept)))
	var dup := Ops.run("duplicate_class", _ctx(path), {"class_id": typed["class_id"]})
	var dframe := PartsCatalog.load_with_custom(path).get_part(String(dup["frame_id"]))
	r.append(TestResult.new("duplicate_class: a new class with its OWN frame, same numbers",
		bool(dup["ok"]) and dup["class_id"] != typed["class_id"] and dup["frame_id"] != typed["frame_id"] and float(dframe["mass_g"]) == 71.5, str(dup)))
	var names: Array = []
	for row in Ops.run("list_classes", _ctx(path), {})["classes"]:
		names.append(String(row["name"]))
	r.append(TestResult.new("list_classes shows the built-ins and the custom ones", names.has("5\"") and names.has("Typed Hex copy") and names.has("Derived Hex"), str(names)))
	var del_builtin := Ops.run("delete_class", _ctx(path), {"class_id": "five_inch"})
	r.append(TestResult.new("a built-in class cannot be deleted (refused with a reason)", not bool(del_builtin["ok"]) and "built-in" in String(del_builtin["error"]), str(del_builtin)))
	var restore_before := PartsTrash.list(path).size()
	Ops.run("delete_class", _ctx(path), {"class_id": made["class_id"]})
	var trash := PartsTrash.list(path)
	r.append(TestResult.new("delete_class moves the class into the parts trash", trash.size() == restore_before + 1 and trash[0]["array_key"] == "classes", str(trash)))
	var back := Ops.run("restore_trashed_part", _ctx(path), {"index": trash[0]["index"]})
	r.append(TestResult.new("restore_trashed_part brings a deleted class back", bool(back["ok"]) and not DroneClass.by_id(String(made["class_id"])).is_empty(), str(back)))
	return r


## The editor's Save and an agent's create_class write the same bytes (the UI half of the dialog is here without a window).
static func _ui_equals_mcp() -> Array:
	var r: Array = []
	for case in [HEX, COAX, UNEVEN]:
		var spec: Dictionary = case
		var a_path := _fresh("ui_" + String(spec["name"]).replace(" ", "_"))
		var ed := ClassEditor.new(a_path)
		ed.name_edit.text = String(spec["name"])
		ed.arms_spin.value = int(spec["arm_count"])
		ed.prop_spin.value = float(spec["max_prop_inches"])
		ed._fill_from_prop()   # a SpinBox outside the tree emits no value_changed; the in-tree path is checked in the UI suite
		ed.arm_spin.value = float(spec["arm_mm"])
		ed.coaxial_check.button_pressed = bool(spec.get("coaxial", false))
		if spec.has("arm_angles_deg"):
			ed.angles_edit.text = ", ".join(PackedStringArray((spec["arm_angles_deg"] as Array).map(func(a): return str(int(a)))))
		if spec.has("mass_g"):
			ed.mass_edit.text = str(spec["mass_g"])
		var saved := ed.save()
		var b_path := "%s/mcp_%s.json" % [DIR, String(spec["name"]).replace(" ", "_")]
		if FileAccess.file_exists(b_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(b_path))
		var core := McpCore.new(DIR, b_path)
		var reply: Dictionary = JSON.parse_string(JSON.stringify(core.handle({"id": 1, "tool": "run_operation",
			"args": {"name": "create_class", "args": spec}})))
		var same := _bytes(a_path) == _bytes(b_path) and _bytes(a_path) != ""
		r.append(TestResult.new("%s: the editor and the MCP write identical files" % spec["name"], saved and bool(reply["ok"]) and same,
			"ui:\n%s\nmcp:\n%s" % [_bytes(a_path).left(300), _bytes(b_path).left(300)]))
		ed.free()
	# The comparison can see a difference: a different arm length on the MCP side.
	var p1 := _fresh("cmp_a")
	_make(p1, HEX)
	var p2 := "%s/cmp_b.json" % DIR
	if FileAccess.file_exists(p2):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p2))
	var other := HEX.duplicate()
	other["arm_mm"] = 151.0
	Ops.run("create_class", _ctx(p2), other)
	r.append(TestResult.new("files comparison can fail: a 151 mm arm differs from 150 mm", _bytes(p1) != _bytes(p2), ""))
	return r


## Saved, reopened, identical.
static func _reopen() -> Array:
	var r: Array = []
	var path := _fresh("reopen")
	var ids: Array = []
	var specs: Array = [HEX, COAX, UNEVEN]
	for case in specs:
		ids.append(String(_make(path, case)["class_id"]))
	var before := {}
	for id in ids:
		before[id] = _summary(path, String(id))
	var bytes_before := _bytes(path)
	# Reopen: drop every cache, read the file fresh, and write it back unchanged.
	DroneClass.use_file("%s/elsewhere.json" % DIR)
	DroneClass.use_file(path)
	var doc := CustomClasses.load_from(path)
	var frames := CustomFrames.load_from(path)
	var rewritten := "%s/reopen_copy.json" % DIR
	doc.save(rewritten)
	frames.save(rewritten)
	# What the builder typed is what comes back, by value (not just "the same as before the reopen").
	for i in ids.size():
		var spec: Dictionary = specs[i]
		var built := _build_of(path, String(ids[i]))
		var frame := PartsCatalog.load_with_custom(path).get_part("%s_frame" % ids[i])
		var fs: Dictionary = frame.get("specs", {})
		var coax := bool(spec.get("coaxial", false))
		var angles_ok := (not spec.has("arm_angles_deg")) or JSON.stringify(fs.get("arm_angles_deg", [])) == JSON.stringify(spec["arm_angles_deg"])
		var mass_ok := (not spec.has("mass_g")) or is_equal_approx(float(frame.get("mass_g", 0.0)), float(spec["mass_g"]))
		r.append(TestResult.new("%s: reopened it is the layout that was typed (%d arms%s, arm %s mm, angles, mass)" % [spec["name"], spec["arm_count"], ", coaxial" if coax else "", spec["arm_mm"]],
			built != null and built.geometry.count == int(spec["arm_count"]) and built.motor_count() == int(spec["arm_count"]) * (2 if coax else 1)
			and is_equal_approx(float(fs.get("arm_mm", 0.0)), float(spec["arm_mm"])) and angles_ok and mass_ok
			and String(DroneClass.by_id(String(ids[i])).get("name", "")) == String(spec["name"]), str(fs)))
	for id in ids:
		var after := _summary(path, String(id))
		r.append(TestResult.new("%s: reopened class and aircraft are identical" % id, JSON.stringify(after) == JSON.stringify(before[id]),
			"%s\nvs\n%s" % [JSON.stringify(before[id]).left(300), JSON.stringify(after).left(300)]))
	r.append(TestResult.new("reopen then save writes the same document (numbers compared as numbers)",
		_canon(JSON.parse_string(_bytes(rewritten))) == _canon(JSON.parse_string(bytes_before)), "len %d vs %d" % [_bytes(rewritten).length(), bytes_before.length()]))
	# Through a project file: write the container, open it, build again.
	var project := DroneClass.starting_project(String(ids[0]), "Reopen Hex")
	var file := "%s/reopen.lothal" % DIR
	ProjectContainer.make(project).write(file, path)
	var opened := ProjectContainer.open(file)
	var b := opened.project.to_build(PartsCatalog.load_with_custom(path)) if opened != null else null
	r.append(TestResult.new("a project of the class, written and opened, builds the same hex",
		b != null and b.geometry.count == 6 and opened.project.drone_class == String(ids[0]), str(opened.project.drone_class if opened != null else "no file")))
	return r


## JSON text with every whole number written as an integer: the parser reads 6 as 6.0, and that is not a change.
static func _canon(v: Variant) -> String:
	if v is Dictionary:
		var keys: Array = (v as Dictionary).keys()
		keys.sort()
		return "{" + ",".join(PackedStringArray(keys.map(func(k): return "%s:%s" % [k, _canon(v[k])]))) + "}"
	if v is Array:
		return "[" + ",".join(PackedStringArray((v as Array).map(func(x): return _canon(x)))) + "]"
	if v is float and is_finite(v) and v == floorf(v) and absf(v) < 1.0e15:
		return str(int(v))
	return str(v)


static func _summary(path: String, class_id: String) -> Dictionary:
	var b := _build_of(path, class_id)
	var entry := DroneClass.by_id(class_id)
	return {"record": CustomClasses.load_from(path).get_record(class_id), "name": entry.get("name"), "wheelbase": entry.get("wheelbase_mm"),
		"arms": b.geometry.count if b != null else -1, "motors": b.motor_count() if b != null else -1,
		"auw": snappedf(b.all_up_weight_g(), 0.001) if b != null else -1.0, "frame": b.frame.get("part_id") if b != null else ""}


static func _picker() -> Array:
	var r: Array = []
	var path := _fresh("picker")
	var before := DroneClass.ids().size()
	var made := _make(path, HEX)
	var id := String(made["class_id"])
	var picker := ClassPicker.new()
	var in_order := DroneClass.ids()
	r.append(TestResult.new("the custom class is in DroneClass.ids(), after the built-ins", in_order.size() == before + 1 and in_order[in_order.size() - 1] == id, str(in_order)))
	r.append(TestResult.new("the picker can show the custom class", picker.show_class(id) and picker.current_id == id, ""))
	r.append(TestResult.new("the picker draws it (a model with a real radius)", picker.radius_m(id) > 0.05, "%.3f" % picker.radius_m(id)))
	var row_ids: Array = picker.size_row().map(func(e): return e["id"])
	r.append(TestResult.new("the size row carries a disc for it", row_ids.has(id), str(row_ids)))
	picker.show_class("heavy_lift_x8")
	r.append(TestResult.new("the arrow steps from the last built-in onto the custom class", picker.step(1) and picker.current_id == id, picker.current_id))
	var chosen: Array = []
	picker.class_chosen.connect(func(c: String) -> void: chosen.append(c))
	r.append(TestResult.new("Choose on it emits class_chosen with its id", picker.choose() and chosen == [id], str(chosen)))
	r.append(TestResult.new("Edit / Duplicate / Delete show only on a custom class",
		picker.edit_button.visible and picker.delete_button.visible, ""))
	picker.show_class("five_inch")
	r.append(TestResult.new("... and are hidden on a built-in class", not picker.edit_button.visible and not picker.duplicate_button.visible and not picker.delete_button.visible, ""))
	picker.show_class(id)
	r.append(TestResult.new("the details line says these are yours, not typical",
		picker.details_label.text.begins_with("Yours: 6 arms") and "(yours)" in picker.details_label.text, picker.details_label.text))
	r.append(TestResult.new("the picker's own Duplicate makes a copy", picker.duplicate_current() and picker.current_id != id and DroneClass.is_custom(picker.current_id), picker.current_id))
	var copy_id := picker.current_id
	r.append(TestResult.new("the picker's own Delete moves it to the trash and steps to its neighbour",
		picker.delete_current() and DroneClass.by_id(copy_id).is_empty() and PartsTrash.list(path).size() == 1, picker.current_id))
	picker.free()
	return r


static func _hover() -> Array:
	var r: Array = []
	var path := _fresh("hover")
	var cases := [HEX, UNEVEN, COAX, {"name": "Test Octo", "arm_count": 8, "arm_mm": 180.0, "max_prop_inches": 5.0}]
	for case in cases:
		var spec: Dictionary = case
		var id := String(_make(path, spec)["class_id"])
		var b := _build_of(path, id)
		var coax := bool(spec.get("coaxial", false))
		var motors := int(spec["arm_count"]) * (2 if coax else 1)
		r.append(TestResult.new("%s: the build has %d motors" % [spec["name"], motors], b != null and b.motor_count() == motors, str(b.motor_count() if b != null else -1)))
		if b == null:
			continue
		var f := TestArmCountHold.fly(b, 10.0)
		var detail := "tilt %.3f deg, drift %.3f m" % [f["max_tilt_deg"], f["drift_m"]]
		var is_uneven := spec.has("arm_angles_deg")
		r.append(TestResult.new("%s: hover 10 s is finite" % spec["name"], not f["nan"], detail))
		if not is_uneven:
			# Evenly spaced layouts hold, exactly as the arm-matrix cases do.
			r.append(TestResult.new("%s: hover 10 s holds: tilt under 2 deg" % spec["name"], not f["nan"] and f["max_tilt_deg"] < 2.0, detail))
			r.append(TestResult.new("%s: hover 10 s holds: altitude within 0.2 m" % spec["name"], absf(f["drift_m"]) < 0.2 and absf(f["min_y"]) < 0.2, detail))
		else:
			r.append(TestResult.new("%s: an uneven layout carries an arm warning or holds" % spec["name"], TestArmMatrix._warned(b) or f["max_tilt_deg"] < 2.0, detail))
	return r


static func _motor_out() -> Array:
	var r: Array = []
	var path := _fresh("motor_out")
	for case in [HEX, TRI, COAX]:
		var spec: Dictionary = case
		var id := String(_make(path, spec)["class_id"])
		var b := _build_of(path, id)
		var n := int(spec["arm_count"])   # a coaxial arm's one line names both its rotors
		var lines := _motor_lines(b)
		r.append(TestResult.new("%s: one motor-out line per arm (%d)" % [spec["name"], n], lines.size() == n, "%d lines: %s" % [lines.size(), str(lines).left(200)]))
		var cannot := 0
		var survives := 0
		for l in lines:
			if "cannot hold level flight." in l:
				cannot += 1
			if "survives at " in l:
				survives += 1
		# A hex keeps level flight on five rotors; a 3-arm tri has nothing to spare. A coaxial quad (X8 layout) survives one rotor.
		if String(spec["name"]) == "Test Tri":
			r.append(TestResult.new("Test Tri: every motor-out line says cannot hold", cannot == n and survives == 0, "cannot %d survives %d" % [cannot, survives]))
		else:
			r.append(TestResult.new("%s: every motor-out line says survives" % spec["name"], survives == n and cannot == 0, "cannot %d survives %d" % [cannot, survives]))
		var named := true
		for nm in b.geometry.names:
			var who := "%s upper or lower" % nm if bool(spec.get("coaxial", false)) else String(nm)
			named = named and lines.filter(func(l): return String(l).begins_with("Motor %s out:" % who)).size() == 1
		r.append(TestResult.new("%s: each motor in the class's own geometry has its line" % spec["name"], named, str(b.geometry.names)))
	return r


static func _delete() -> Array:
	var r: Array = []
	var path := _fresh("delete")
	var made := _make(path, HEX)
	var id := String(made["class_id"])
	var project := DroneClass.starting_project(id, "Uses the class")
	var file := "%s/delete.lothal" % DIR
	ProjectContainer.make(project).write(file, path)
	var live := _build_of(path, id)
	var live_texts := TestArmMatrix._texts(live)
	r.append(TestResult.new("with the class present there is no 'class missing' warning", not live_texts.any(func(t): return "is missing, geometry kept" in String(t)), ""))
	Ops.run("delete_class", _ctx(path), {"class_id": id})
	var opened := ProjectContainer.open(file)
	var b := opened.project.to_build(PartsCatalog.load_with_custom(path)) if opened != null else null
	r.append(TestResult.new("after the class is deleted, the project still opens and builds", opened != null and b != null, ""))
	if b == null:
		return r
	r.append(TestResult.new("... with its six arms, its frame and its mass", b.geometry.count == 6 and b.frame.get("part_id") == made["frame_id"]
		and is_equal_approx(float(b.frame["mass_g"]), 140.0), "%d arms %s" % [b.geometry.count, b.frame.get("part_id")]))
	var want := ClassPlausibility.CLASS_MISSING % id
	var texts := TestArmMatrix._texts(b)
	r.append(TestResult.new("... and says exactly 'class missing, geometry kept'", texts.has(want) and "missing, geometry kept" in want, str(texts.filter(func(t): return "missing" in String(t)))))
	var f := TestArmCountHold.fly(b, 3.0)
	r.append(TestResult.new("... and still flies (finite, level)", not f["nan"] and f["max_tilt_deg"] < 2.0, "tilt %.3f" % f["max_tilt_deg"]))
	r.append(TestResult.new("the Design Space can still open its session (stand-in model, no crash)",
		DesignSession.from_project(opened.project) != null and DroneClass.model_path(id).ends_with("five_inch.glb"), DroneClass.model_path(id)))
	# Restoring the class from the trash clears the warning.
	var trash := PartsTrash.list(path)
	Ops.run("restore_trashed_part", _ctx(path), {"index": trash[0]["index"]})
	var again := opened.project.to_build(PartsCatalog.load_with_custom(path))
	r.append(TestResult.new("restoring the class from the trash clears the warning", not TestArmMatrix._texts(again).has(want), ""))
	return r


static func _refusals_and_no_limits() -> Array:
	var r: Array = []
	var path := _fresh("limits")
	var before := _bytes(path)
	for bad in [{"name": "Zero Arms", "arm_count": 0}, {"name": "Bad Angles", "arm_count": 4, "arm_angles_deg": [0.0, 90.0]},
			{"name": "No Length", "arm_count": 4, "arm_mm": 0.0}, {"name": "Neg Mass", "arm_count": 4, "mass_g": -3.0}, {"name": "", "arm_count": 4}]:
		var out := _make(path, bad)
		r.append(TestResult.new("refused with a reason: %s" % str(bad), not bool(out["ok"]) and String(out["error"]).begins_with("not saved: ") and _bytes(path) == before, str(out)))
	# Anything else is accepted and warned on, however odd.
	for odd in [{"name": "One Arm", "arm_count": 1}, {"name": "Giant", "arm_count": 4, "arm_mm": 5000.0, "max_prop_inches": 80.0, "mass_g": 900000.0},
			{"name": "Twelve", "arm_count": 12, "arm_mm": 300.0}, {"name": "Props Clash", "arm_count": 8, "arm_mm": 60.0, "max_prop_inches": 9.0}]:
		var out := _make(path, odd)
		var b := _build_of(path, String(out.get("class_id", "")))
		r.append(TestResult.new("accepted, not blocked: %s" % odd["name"], bool(out["ok"]) and b != null, str(out)))
	var clash := _build_of(path, "custom_props_clash")
	var warned := clash != null and TestArmMatrix._texts(clash).any(func(t): return "prop" in String(t).to_lower() and ("clear" in String(t).to_lower() or "overlap" in String(t).to_lower() or "gap" in String(t).to_lower()))
	r.append(TestResult.new("props that clash are warned on, not refused", warned, str(TestArmMatrix._texts(clash).filter(func(t): return "prop" in String(t).to_lower())) if clash != null else "no build"))
	return r


## A class made from a base inherits that base's size fields unless the caller states them (the e2e bug: heavy_lift_x4 + 6
## arms came out at the 5" defaults, arm_mm 110, so 30" props struck the frame and the electronics budget was 8 g).
## Expected values are the base frame record's own figures (heavy_lift_frame_x4_1200: arm 600 mm, 32" props, 50x50 motor mount).
static func _base_inheritance() -> Array:
	var r: Array = []
	var path := _fresh("base_inherit")
	var made := _make(path, {"name": "Inherit Hex", "arm_count": 6, "base_class": "heavy_lift_x4"})
	var rec := CustomClasses.load_from(path).get_record(String(made["class_id"]))
	var frame := PartsCatalog.load_default().get_part("heavy_lift_frame_x4_1200")["specs"] as Dictionary
	r.append(TestResult.new("base heavy_lift_x4: max_prop_inches is the base frame's %s" % frame["max_prop_inches"], is_equal_approx(float(rec["max_prop_inches"]), float(frame["max_prop_inches"])), str(rec["max_prop_inches"])))
	r.append(TestResult.new("base heavy_lift_x4: arm_mm is the base frame's %s" % frame["arm_mm"], is_equal_approx(float(rec["arm_mm"]), float(frame["arm_mm"])), str(rec["arm_mm"])))
	r.append(TestResult.new("base heavy_lift_x4: motor mount is the base frame's", String(rec["motor_mount"]) == String(frame["motor_mount"]), String(rec["motor_mount"])))
	# A quad on the base's arm: the seeded 30x11 prop clears. (Six 600 mm arms put neighbours 600 mm apart, under a 30" prop:
	# that clearance warning is true geometry, not the defect, so the hex is not asked to be clear.)
	var quad := _make(path, {"name": "Inherit Quad", "base_class": "heavy_lift_x4"})
	var b := _build_of(path, String(quad["class_id"]))
	var texts := TestArmMatrix._texts(b)
	r.append(TestResult.new("base heavy_lift_x4: the seeded 30x11 prop does not strike the frame", not texts.any(func(t): return "exceed" in String(t) and "clearance" in String(t)), str(texts.filter(func(t): return "clearance" in String(t)))))
	r.append(TestResult.new("base heavy_lift_x4: the Cube Orange is inside the electronics budget (76 g)", b.fc_budget_g() >= 76.0, "%s g" % b.fc_budget_g()))
	# The caller's own numbers still win.
	var own := _make(path, {"name": "Own Hex", "arm_count": 6, "base_class": "heavy_lift_x4", "arm_mm": 700.0, "max_prop_inches": 30.0})
	var orec := CustomClasses.load_from(path).get_record(String(own["class_id"]))
	r.append(TestResult.new("explicit arm_mm / max_prop_inches override the base", float(orec["arm_mm"]) == 700.0 and float(orec["max_prop_inches"]) == 30.0, str(orec["arm_mm"])))
	# No base given: the old behaviour (5" defaults) is unchanged.
	var plain := _make(path, {"name": "Plain Quad"})
	var prec := CustomClasses.load_from(path).get_record(String(plain["class_id"]))
	r.append(TestResult.new("no base_class: still the 5 inch defaults", float(prec["max_prop_inches"]) == 5.0 and String(prec["base_class"]) == "five_inch", str(prec["base_class"])))
	# The editor form (the UI path) fills the same fields when the base is picked.
	var ed := ClassEditor.new(path)
	ed.load_defaults()
	if ed.has_method("select_base"):
		ed.call("select_base", "heavy_lift_x4")
	r.append(TestResult.new("editor: picking heavy_lift_x4 fills prop, arm and mount from the base", is_equal_approx(ed.prop_spin.value, float(frame["max_prop_inches"])) and is_equal_approx(ed.arm_spin.value, float(frame["arm_mm"])) and ed.motor_mount_edit.text == String(frame["motor_mount"]), "%s %s %s" % [ed.prop_spin.value, ed.arm_spin.value, ed.motor_mount_edit.text]))
	ed.free()
	return r


## The MCP read path (get_sheet / get_room_results -> Ops.read) must see the same custom classes as Ops.run: it had no
## DroneClass.use_file, so in a fresh process the class read as missing and the FC budget fell to the 8 g default.
static func _read_sees_classes() -> Array:
	var r: Array = []
	var path := _fresh("read_sees")
	var made := _make(path, {"name": "Read Quad", "base_class": "heavy_lift_x4"})
	var id := String(made["class_id"])
	var file := "%s/read_sees.lothal" % DIR
	ProjectContainer.make(DroneClass.starting_project(id, "reads")).write(file, path)
	DroneClass.use_file("user://nowhere_%s.json" % id)   # what a fresh MCP process has: the default file, not ours
	var ctx := OpCtx.for_file(file, DIR, path, null, true)
	var out := Ops.read("room", "warnings", ctx, {})
	var missing := JSON.stringify(out).contains("is missing, geometry kept")
	r.append(TestResult.new("Ops.read: a custom class in the given parts file is not reported missing", not missing, JSON.stringify(out).left(200)))
	return r
