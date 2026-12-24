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


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	for cid in ["five_inch", "sub250_35"]:
		var shell := DesignApp.new()
		var made: Array = []
		_new(shell, "heavy_lift_x8", made)
		var x8 := _plug(shell, catalog)
		_new(shell, cid, made)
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
