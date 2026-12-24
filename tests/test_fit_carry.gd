class_name TestFitCarry
extends RefCounted
## Item 12c part 1: a new 5" or 3.5" made after an X8 project must not inherit the X8's battery plug (AS150). The XT60 row is checked from the
## new build's own data: clear, 10.5 mm free on the 5" (hand figure in the item 12 retest report).


static func _plug(shell: DesignApp, catalog: PartsCatalog) -> Dictionary:
	if shell.design_space == null:
		return {}
	var rep := FitSpace.report(shell.design_space.session, catalog)
	for it in rep["items"]:
		if str(it["id"]) == "plug_battery":
			return it
	return {}


static func _new(shell: DesignApp, class_id: String, made: Array) -> void:
	shell.new_project()
	shell.class_picker.show_class(class_id)
	shell.class_picker.choose()
	made.append(shell.container.path)


## 12d: the X8 is disturbed on every carried field (mounts, crush distance, band, uptilt) before the new build is made.
static func _disturb(x8: DesignSession) -> void:
	for m in MountIsolation.catalogue():
		var id := str((m as Dictionary).get("id", ""))
		if id != "" and id != MountIsolation.HARD and MountIsolation.offered(m):
			x8.set_mount_choice(MountIsolation.PLACE_FC, id)
			x8.set_mount_choice(MountIsolation.PLACE_CAMERA, id)
			break
	x8.set_crash_state({"crush_mm": 42.0})
	x8.set_vibration_band(x8.vibration_band() + 0.11)
	var t := AssemblyTweaks.from_dict(x8.tweaks.to_dict())
	t.set_mm(AssemblyTweaks.CAMERA_TILT, 7.0)
	x8.set_tweaks(t, false)


static func _picks(sel: Dictionary, word: String) -> String:
	var keys: Array = sel.keys().filter(func(k: Variant) -> bool: return str(k).contains(word))
	keys.sort()
	return ", ".join(PackedStringArray(keys.map(func(k: Variant) -> String: return "%s=%s" % [k, sel[k]])))


## One test per carried field: the new build's value equals a fresh session of its own class.
static func _same_as_default(s: DesignSession, cid: String, catalog: PartsCatalog) -> Array:
	var d := DesignSession.default_for_class(cid)
	var b := s.build(catalog)
	var db := d.build(catalog)
	var rows := [
		["props", _picks(s.selection, "prop"), _picks(d.selection, "prop")],
		["motors", _picks(s.selection, "motor"), _picks(d.selection, "motor")],
		["mounts", str(s.mount_choices()), str(d.mount_choices())],
		["crush distance", str(s.crash_state()), str(d.crash_state())],
		["band", "%.4f" % s.vibration_band(), "%.4f" % d.vibration_band()],
		["uptilt", "%.2f" % s.tweaks.value_mm(AssemblyTweaks.CAMERA_TILT, b), "%.2f" % d.tweaks.value_mm(AssemblyTweaks.CAMERA_TILT, db)],
	]
	var out: Array = []
	for r in rows:
		out.append(TestResult.new("after a disturbed X8, a new %s's %s are its class's own" % [cid, r[0]], str(r[1]) != "" and r[1] == r[2], "%s vs %s" % [r[1], r[2]]))
	return out


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	for cid in ["five_inch", "sub250_35"]:
		var shell := DesignApp.new()
		var made: Array = []
		_new(shell, "heavy_lift_x8", made)
		var x8 := _plug(shell, catalog)
		_disturb(shell.design_space.session)
		_new(shell, cid, made)
		out.append_array(_same_as_default(shell.design_space.session, cid, catalog))
		var p := _plug(shell, catalog)
		var v: Dictionary = p.get("values", {})
		# The class's own plug, read from a fresh session of that class (5": XT60; 3.5": XT30), never the X8's.
		var own := ""
		for it in FitSpace.report(DesignSession.default_for_class(cid), catalog)["items"]:
			if str(it["id"]) == "plug_battery":
				own = str((it.get("values", {}) as Dictionary).get("family", ""))
		out.append(TestResult.new("after an X8 (%s), a new %s's battery plug is its own %s and checked" % [str(x8.get("title", "")), cid, own],
			own != "" and own != "AS150" and str(p.get("state", "")) == "clear" and str(v.get("family", "")) == own and (cid != "five_inch" or own == "XT60"), str(p.get("title", ""))))
		if cid == "five_inch":
			out.append(TestResult.new("after an X8, the new 5\" XT60 has 10.5 mm free", absf(float(v.get("free_mm", -99.0)) - 10.5) < 0.05, str(v.get("free_mm", ""))))
		for path in made:
			if str(path) != "":
				DirAccess.remove_absolute(ProjectSettings.globalize_path(str(path)))
		shell.free()
	return out
