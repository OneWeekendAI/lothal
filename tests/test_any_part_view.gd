class_name TestAnyPartView
extends RefCounted
## Any-part step 2: the drawn-only categories (gear, gimbal, pod), the class-model node mapping, and the edit path
## the Design Space shares with the MCP server (PartEdit).

const DRAWS := {"cinelifter": true, "heavy_lift_x4": true, "heavy_lift_x8": true, "mapper": true, "x_class": true}


static func _cat() -> PartsCatalog:
	return TestAnyPartCore._cat()


static func run() -> Array:
	var out: Array = []
	out.append_array(_glb_table_cases())
	out.append_array(_swap_look_cases())
	out.append_array(_edit_cases())
	out.append_array(_persistence_cases())
	out.append_array(_space_cases())
	out.append_array(_single_click_fits())
	return out


## The DRAWN_ONLY table is read off the shipped GLBs, one generated test per class.
static func _glb_table_cases() -> Array:
	var out: Array = []
	for id in DroneClass.ids():
		if not DroneClass.is_available(id):
			continue
		var scene := load(DroneClass.model_path(id)) as PackedScene
		if scene == null:
			out.append(TestResult.new("glb table: %s model loads" % id, false, DroneClass.model_path(id)))
			continue
		var root := scene.instantiate()
		var has := {}
		for pair in [["gear", "gear"], ["gimbal", "cine_camera"], ["pod", "payload"]]:
			has[pair[0]] = root.find_child(pair[1], true, false) != null
		root.free()
		for cat in ProjectSchema.VISUAL_CATEGORIES:
			out.append(TestResult.new("glb table: %s %s node iff DRAWN_ONLY says so" % [id, cat],
				bool(has[cat]) == SwapLook.class_draws(id, cat), "glb %s, table %s" % [has[cat], SwapLook.class_draws(id, cat)]))
	return out


static func _swap_look_cases() -> Array:
	var out: Array = []
	var catalog := _cat()
	var base := {}
	for n in ["gear", "cine_camera", "payload", "ducts", "aio"]:
		base[n] = {"xf": Transform3D.IDENTITY}
	var sel := {"guard": "g", "flight_controller": "fc"}
	var t := SwapLook.transforms(base, sel, sel, catalog)
	out.append(TestResult.new("swap look: absent gear/gimbal/pod are drawn as the class draws them",
		t["gear"]["visible"] and t["cine_camera"]["visible"] and t["payload"]["visible"], str(t.keys())))
	var gone := {"gear": "", "gimbal": "", "pod": "", "guard": "", "flight_controller": ""}
	t = SwapLook.transforms(base, sel, gone, catalog)
	var all_hidden := true
	for n in base:
		all_hidden = all_hidden and not t[n]["visible"]
	out.append(TestResult.new("swap look: \"\" hides gear, cine camera, pod, ducts (guard) and aio (flight controller)", all_hidden, str(t)))
	var put := {"gear": "gear_class_drawn", "gimbal": "gimbal_class_drawn", "pod": "pod_class_drawn", "guard": "g", "flight_controller": "fc"}
	t = SwapLook.transforms(base, sel, put, catalog)
	out.append(TestResult.new("swap look: a fitted id draws the node", t["gear"]["visible"] and t["payload"]["visible"], ""))
	return out


static func _edit_cases() -> Array:
	var out: Array = []
	var catalog := _cat()
	var s := DesignSession.default_for_class("cinelifter")
	var mass0 := s.build(catalog).all_up_weight_g()
	var r := PartEdit.remove(s, catalog, "gear")
	out.append(TestResult.new("gear: removing the drawn gear works and says \"\"", r["ok"] and s.selection.get("gear", "x") == "", str(r)))
	out.append(TestResult.new("gear: its mass is inside the frame's, so AUW does not move",
		is_equal_approx(s.build(catalog).all_up_weight_g(), mass0), "%s vs %s" % [s.build(catalog).all_up_weight_g(), mass0]))
	out.append(TestResult.new("gear: removing it again is refused (nothing fitted)", not PartEdit.remove(s, catalog, "gear")["ok"], ""))
	var a := PartEdit.add(s, catalog, "gear", "gear_class_drawn")
	out.append(TestResult.new("gear: add puts it back in the primary slot", a["ok"] and a["slot"] == "gear" and s.selection["gear"] == "gear_class_drawn", str(a)))
	out.append(TestResult.new("gear: a second add is refused (swap instead)", not PartEdit.add(s, catalog, "gear", "gear_class_drawn")["ok"], ""))
	out.append(TestResult.new("gear: undo restores the removal step by step", s.undo() and s.selection["gear"] == "", str(s.selection.get("gear"))))
	var drawn_absent := DesignSession.default_for_class("cinelifter")
	out.append(TestResult.new("gear: add on a class that draws it, key absent, is refused (already fitted as drawn)",
		not PartEdit.add(drawn_absent, catalog, "gear", "gear_class_drawn")["ok"], ""))
	var five := DesignSession.default_for_class("five_inch")
	out.append(TestResult.new("gear: remove on a 5\" (nothing drawn) is refused", not PartEdit.remove(five, catalog, "gear")["ok"], ""))
	out.append(TestResult.new("gear: a 5\" can ADD gear (any part on any drone)", PartEdit.add(five, catalog, "gear", "gear_class_drawn")["ok"], ""))
	out.append(TestResult.new("gear: the wrong category's part is refused",
		not PartEdit.add(five, catalog, "pod", "gear_class_drawn")["ok"], ""))
	return out


static func _persistence_cases() -> Array:
	var out: Array = []
	var catalog := _cat()
	var s := DesignSession.default_for_class("cinelifter")
	PartEdit.remove(s, catalog, "pod")
	var back := DesignFile.from_dict(DesignFile.to_dict(s), catalog)
	var ok := bool(back.get("ok", false))
	var sel: Dictionary = (back["session"] as DesignSession).selection if ok else {}
	out.append(TestResult.new("file: a removed pod survives save and reopen", ok and sel.get("pod", "x") == "" and not sel.has("gear"), str(back.get("reason", ""))))
	var p := Project.create("t")
	p.parts["gear"] = ""
	var p2 := Project.from_dict(p.to_dict())
	out.append(TestResult.new("project: gear \"\" round-trips and absent pod stays absent", p2.parts.get("gear", "x") == "" and not p2.parts.has("pod"), str(p2.parts.keys())))
	return out


static func _space_cases() -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("cinelifter"))
	var before := ds.picks.addresses()
	var gear := ds._doc_root.find_child("gear", true, false) as MeshInstance3D if ds._doc_root != null else null
	out.append(TestResult.new("space: the cinelifter's gear is drawn and pickable", gear != null and gear.visible and before.has("part/gear"), str(gear != null)))
	var r := ds.remove_slot("gear")
	var after := ds.picks.addresses()
	out.append(TestResult.new("space: removing gear hides its node and its pick shape", r["ok"] and gear != null and not gear.visible and not after.has("part/gear"), str(r)))
	var r2 := ds.remove_slot("gimbal")
	out.append(TestResult.new("space: removing the gimbal hides cine_camera", r2["ok"] and not (ds._doc_root.find_child("cine_camera", true, false) as MeshInstance3D).visible, str(r2)))
	var bat := ds.session.build(_cat()).battery
	var other := TestAnyPartCore._other_pack(bat)
	var r3 := ds.add_part("battery", String(other["part_id"]))
	var copy := ds._doc_root.find_child("battery#2", true, false) as MeshInstance3D
	out.append(TestResult.new("space: a second battery is drawn as battery#2, seat ESTIMATED, pickable",
		r3["ok"] and copy != null and String(copy.get_meta("seat", "")) == "ESTIMATED" and ds.picks.addresses().has("part/battery#2"), str(r3)))
	var primary := ds._doc_root.find_child("battery", true, false) as MeshInstance3D
	out.append(TestResult.new("space: the second pack sits above the first", copy != null and copy.position.y > primary.position.y, ""))
	var r4 := ds.remove_slot("battery#2")
	out.append(TestResult.new("space: removing battery#2 frees its node", r4["ok"] and ds._doc_root.find_child("battery#2", true, false) == null, str(r4)))
	ds.free()
	return out


# Item 8e: a single click on a part card fits it, with nothing selected in 3D (the documented tile behaviour: the tile selects its own
# slot, then swaps). The press starts a shelf drag, and DesignSpace._input marks the release handled, so the card's own `pressed`
# never fires: the release, through end_drag on the same card, IS the click. It used to count only while a part was selected.
static func _single_click_fits() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.select("part/battery")   # fills the shelf, as a first look at the drone does
	ds.select("")
	if not ds.shelf.expanded.get("battery", false):
		ds.shelf.toggle_category("battery")
	var before := String(ds.session.selection["battery"])
	var target := ""
	for p in catalog.list_category("battery"):
		var id := String(p["part_id"])
		if id != before and PartSwap.judge(ds.session, catalog, "battery", id, false)["ok"] and not ds.shelf.row_of(id).is_empty():
			target = id
			break
	var b := ds.shelf.row_of(target).get("button") as Button if target != "" else null
	if b != null:
		b.position = Vector2(10, 10)
		b.size = Vector2(60, 60)
		ds.begin_shelf_drag(target)
		ds.end_drag(b.get_global_rect().get_center())
	out.append(TestResult.new("8e single click: with nothing selected, press and release on a battery card fits it (one undo step) and selects its slot",
		b != null and String(ds.session.selection["battery"]) == target and ds.session.can_undo() and ds.swap_slot == "battery",
		"%s -> %s (target %s), slot %s" % [before, ds.session.selection.get("battery", ""), target, ds.swap_slot]))
	ds.free()
	return out
