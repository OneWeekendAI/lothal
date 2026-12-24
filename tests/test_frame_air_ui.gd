class_name TestFrameAirUi
extends RefCounted
## Frame work item 14 on screen: the "Air around the frame" block under the arm widths in the Arms editor (FrameControls, standard
## templates). The rows must be the backend's own figures (FrameAir.report_of, called independently here), a wider arm must cost more,
## every grey item must be listed, the cost must be quoted against the sim's flown drag, and the block must fit at 1280x800 and 1024x600.
## Planted errors (FrameControls.air_plant) must each break at least one case; the count of cases run is asserted.

const CASES := 11
## "air:" plants are FrameAir.plant (the backend constants the rows must still match by hand); the rest are FrameControls.air_plant.
const PLANTS := ["rows_from_zero_ref", "grey_dropped", "stale_on_width", "loss_as_fraction", "air_only_in_layout", "empty_on_open",
	"air:cd_1_10", "air:slope_0_6", "air:one_point_only", "air:limits_untagged", "air:pushers_charged", "cost_sign_flipped"]
const SIZES := [Vector2i(1280, 800), Vector2i(1024, 600)]


static func _fact(controls: FrameControls, label: String) -> Dictionary:
	for f in (controls._fields["air_table"] as FactTable).facts():
		if str(f["label"]).begins_with(label):
			return f
	return {}


static func _quad(width: float) -> AirframeDocument:
	return FrameLayouts.build("quad_x", {"arm_root_width_mm": width, "arm_tip_width_mm": width})


static func _type(controls: FrameControls, key: String, value: float) -> void:
	controls.set_field(key, value)
	var box := controls.field_box(key)
	if box != null and not box.is_inside_tree():
		box.value_changed.emit(box.value)


static func cases(tree: SceneTree, catalog: PartsCatalog) -> Array:
	var out: Array = []
	var session := DesignSession.default_for_class("five_inch")
	var make := func() -> Build: return session.build(catalog)
	var controls := FrameControls.new()
	controls.air_build_source = make
	controls.document_changed.connect(func(d: AirframeDocument) -> void: controls.show_document(d))
	controls.show_document(_quad(12.0))
	controls.refresh_air_now()
	var rep: Dictionary = FrameAir.report_of(_quad(12.0), make)
	# 1. rows = backend figures, in the strings the rows print
	var loss := _fact(controls, "Thrust lost")
	var top := _fact(controls, "Top speed cost")
	var time := _fact(controls, "Flight time cost")
	var want_loss := FrameControls._span(float(rep["blockage"]["loss"]) * 100.0, float(rep["blockage"]["loss_high"]) * 100.0, 1)
	# A cost prints positive (the drawn frame is slower than the flown one): the backend's cost_kmh = flown - drawn.
	var want_top := FrameControls._span(float(rep["cost_kmh"].x), float(rep["cost_kmh"].y), 1)
	var want_time := FrameControls._span(float(rep["cost_min"].x), float(rep["cost_min"].y), 2)
	out.append({"label": "12 mm quad X: thrust lost, top speed and flight time rows print the backend's figures",
		"ok": str(loss.get("value")) == want_loss and str(top.get("value")) == want_top and str(time.get("value")) == want_time
			and str(loss.get("unit")) == "%" and str(top.get("tag")) == SourceTag.ESTIMATE and float(str(top.get("value", "0"))) > 0.0,
		"got": "%s/%s %s/%s %s/%s" % [loss.get("value"), want_loss, top.get("value"), want_top, time.get("value"), want_time]})
	# 2. the reference is the flown drag, and the condition is said
	var notes := str((controls._fields["air_notes"] as Label).text)
	out.append({"label": "rows say what they are against (the sim's flown drag, freestyle mix); the note names the 0.002648 calibration",
		"ok": str(top.get("note")).contains("against the drag the sim flies") and str(time.get("note")).contains("freestyle")
			and notes.contains("0.002648") and str(_fact(controls, "vs. no frame drag").get("note", "")).contains("for comparison only"),
		"got": str(top.get("note")).left(80)})
	# 3. grey items listed, with reasons
	var greys := (controls._fields["air_table"] as FactTable).facts().filter(func(f: Dictionary) -> bool: return f["tag"] == SourceTag.ABSENT)
	var names := greys.map(func(f: Dictionary) -> String: return str(f["label"]))
	out.append({"label": "standoffs, motor bells and camera are listed as not calculable, with reasons in the note",
		"ok": names.size() >= 3 and str(names).contains("standoffs") and str(names).contains("motor bells") and str(names).contains("camera")
			and notes.contains("Not calculable") and notes.contains("no opened source"),
		"got": str(names)})
	# 4a. hand figures, not the backend's constants: drag row = 1.246 x silhouettes at the lean; thrust row = 0.8 to 1.04 x fraction
	var fr := float(rep["blockage"]["fraction"])
	var want_band := "%.1f to %.1f" % [0.8 * fr * 100.0, 1.04 * fr * 100.0]
	var th := float(rep["lean_rad"])
	var sil := FrameAir.silhouettes_mm2(_quad(12.0), make.call())
	var want_cda := 1.246 * (float(sil["front_mm2"]) * cos(th) * cos(th) + float(sil["top_mm2"]) * sin(th) * sin(th)) * 1e-2
	var dr := _fact(controls, "Drag area")
	out.append({"label": "12 mm quad X: thrust row 0.8 to 1.04 x blocked fraction; drag row low end 1.246 x silhouettes (cm2)",
		"ok": str(loss.get("value")) == want_band and str(dr.get("value")).begins_with("%.1f" % want_cda),
		"got": "%s/%s %s/%.1f" % [loss.get("value"), want_band, dr.get("value"), want_cda]})
	# 4b. limits tagged on the rows: estimate, outside the tested range (static bench at 22 m/s; Cd below its Re)
	out.append({"label": "thrust and drag rows tagged estimate and say outside the tested range (static, Re)",
		"ok": str(loss.get("tag")) == SourceTag.ESTIMATE and str(dr.get("tag")) == SourceTag.ESTIMATE and str(loss.get("note")).contains("outside the tested range")
			and str(loss.get("note")).contains("static") and str(dr.get("note")).contains("outside the tested range") and str(dr.get("note")).contains("Re 3e4-6e4"),
		"got": "%s %s" % [loss.get("tag"), dr.get("tag")]})
	# 4. wider arm (typed into the arm width boxes, the builder's path) => the rows show more cost
	var t12 := float(rep["cost_min"].x)
	_type(controls, "arm_root_width_mm", 24.0)
	_type(controls, "arm_tip_width_mm", 24.0)
	controls.refresh_air_now()
	var rep24: Dictionary = FrameAir.report_of(controls.document, make)
	var time24 := _fact(controls, "Flight time cost")
	var loss24 := _fact(controls, "Thrust lost")
	out.append({"label": "typing 24 mm arm widths: more thrust lost and more flight time cost, rows = the backend's 24 mm figures",
		"ok": float(rep24["cost_min"].x) > t12 and float(str(loss24.get("value", "0"))) > float(want_loss)
			and str(time24.get("value")) == FrameControls._span(float(rep24["cost_min"].x), float(rep24["cost_min"].y), 2),
		"got": "12 mm %s, 24 mm %s (backend %s)" % [want_time, time24.get("value"), rep24.get("cost_min")]})
	controls.free()
	# 5-6. fits at both sizes, in the tree, inside the real room (DesignSpace > part sheet > Shape tab > workbench controls)
	for sz in SIZES:
		out.append(await _fit(tree, sz, catalog))
	out.append(await _both_kinds(tree, catalog))
	out.append(await _on_open(tree, catalog))
	out.append(await _x8_pushers(tree, catalog))
	return out


## The stock X8 opened in the real room: the thrust row charges only the 4 upper (tractor) rotors, by hand from the per-motor
## fractions the block holds (the "(lower)" rotors left out of the sum, all 8 in the mean); the note says 4 pushers; the cost is positive.
static func _x8_pushers(tree: SceneTree, catalog: PartsCatalog) -> Dictionary:
	var ds := DesignSpace.new(DesignSession.default_for_class("heavy_lift_x8"), catalog)
	ds.set_anchors_preset(Control.PRESET_FULL_RECT)
	tree.root.add_child(ds)
	await tree.process_frame
	ds.open_part_sheet("frame", "sheet")
	await tree.process_frame
	ds.part_sheet.show_tab("shape")
	await tree.process_frame
	var controls: FrameControls = (ds.part_sheet.tab("shape") as FrameShapeTab).workbench.controls
	await tree.create_timer(FrameControls.AIR_SETTLE_S + 0.3).timeout
	await tree.process_frame
	var pm: Array = controls.air_report.get("blockage", {}).get("per_motor", [])
	var sum := 0.0
	var lower := 0
	for m in pm:
		if str(m["name"]).ends_with("(lower)"):
			lower += 1
		else:
			sum += float(m["fraction"])
	var mean := sum / maxf(float(pm.size()), 1.0)
	var want := "%.1f to %.1f" % [0.8 * mean * 100.0, 1.04 * mean * 100.0]
	var loss := _fact(controls, "Thrust lost")
	var top := _fact(controls, "Top speed cost")
	var ok := pm.size() == 8 and lower == 4 and str(loss.get("value")) == want and str(loss.get("note")).contains("4 pusher rotors below the arm not charged") \
		and float(str(top.get("value", "0")).split(" ")[0]) > 0.0
	var got := "%d motors, %d lower, row %s want %s, top %s" % [pm.size(), lower, loss.get("value"), want, top.get("value")]
	ds.queue_free()
	await tree.process_frame
	return {"label": "stock X8 on screen: the 4 lower (pusher) rotors are not charged in the thrust row; top speed cost positive", "ok": ok, "got": got}


## Opening the Shape tab with NO manual refresh: the block fills by itself once the settle timer runs.
static func _on_open(tree: SceneTree, catalog: PartsCatalog) -> Dictionary:
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.set_anchors_preset(Control.PRESET_FULL_RECT)
	tree.root.add_child(ds)
	await tree.process_frame
	ds.open_part_sheet("frame", "sheet")
	await tree.process_frame
	ds.part_sheet.show_tab("shape")
	await tree.process_frame
	var controls: FrameControls = (ds.part_sheet.tab("shape") as FrameShapeTab).workbench.controls
	await tree.create_timer(FrameControls.AIR_SETTLE_S + 0.3).timeout
	await tree.process_frame
	var n := (controls._fields["air_table"] as FactTable).facts().size()
	var filled := not controls.air_report.is_empty() and n >= 5
	var got := "%d rows, report %s" % [n, not controls.air_report.is_empty()]
	ds.queue_free()
	await tree.process_frame
	return {"label": "opening the Shape tab fills the air block with no manual refresh", "ok": filled, "got": got}


## The block shows on a drawn frame (the stock 5" as the class opens it, no Layout section) AND on a generated one.
static func _both_kinds(tree: SceneTree, catalog: PartsCatalog) -> Dictionary:
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.set_anchors_preset(Control.PRESET_FULL_RECT)
	tree.root.add_child(ds)
	await tree.process_frame
	ds.open_part_sheet("frame", "sheet")
	await tree.process_frame
	ds.part_sheet.show_tab("shape")
	await tree.process_frame
	var controls: FrameControls = (ds.part_sheet.tab("shape") as FrameShapeTab).workbench.controls
	var block := controls._fields["air_block"] as Control
	var drawn_layout := controls.section_visible("layout")
	controls.refresh_air_now()
	await tree.process_frame
	var drawn := block.is_visible_in_tree() and (controls._fields["air_table"] as FactTable).facts().size() >= 5
	controls.show_document(_quad(16.0))
	controls.refresh_air_now()
	await tree.process_frame
	var gen := block.is_visible_in_tree() and controls.section_visible("layout") and not controls.section_visible("air")
	ds.queue_free()
	await tree.process_frame
	return {"label": "the air block shows on the stock 5\" (drawn, no Layout section) and on a generated quad (inside Layout)",
		"ok": not drawn_layout and drawn and gen, "got": "stock layout shown %s, stock block %s, generated block %s" % [drawn_layout, drawn, gen]}


static func _fit(tree: SceneTree, sz: Vector2i, catalog: PartsCatalog) -> Dictionary:
	var saved := tree.root.size
	tree.root.size = sz
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.set_anchors_preset(Control.PRESET_FULL_RECT)
	tree.root.add_child(ds)
	await tree.process_frame
	ds.open_part_sheet("frame", "sheet")
	await tree.process_frame
	var ps := ds.part_sheet
	ps.show_tab("shape")
	await tree.process_frame
	var controls: FrameControls = (ps.tab("shape") as FrameShapeTab).workbench.controls
	controls.show_document(_quad(16.0))
	controls.refresh_air_now()
	await tree.process_frame
	await tree.process_frame
	var block := controls._fields["air_block"] as Control
	controls.ensure_control_visible(block.get_child(0) as Control)
	await tree.process_frame
	await tree.process_frame
	var view := tree.root.get_visible_rect()
	var col := controls.get_global_rect().intersection(view)
	var bad: Array = []
	for c in [block, controls._fields["air_table"], controls._fields["air_notes"]] + (controls._fields["air_table"] as FactTable).get_children():
		var r := (c as Control).get_global_rect()
		if r.position.x < col.position.x - 0.5 or r.end.x > col.end.x + 0.5:
			bad.append("%s %s outside column %s" % [(c as Control).name, r, col])
	var head := (block.get_child(0) as Control).get_global_rect()
	if not col.encloses(head) or head.size.y <= 0.0:
		bad.append("heading %s not in the visible column %s (view %s)" % [head, col, view])
	var shown := block.is_visible_in_tree() and (controls._fields["air_table"] as FactTable).facts().size() >= 5
	ds.queue_free()
	await tree.process_frame
	tree.root.size = saved
	return {"label": "%dx%d: the air block shows in the Shape tab's controls, every row inside the column, no sideways overflow" % [sz.x, sz.y],
		"ok": shown and bad.is_empty(), "got": "shown %s; %s" % [shown, "; ".join(PackedStringArray(bad))]}


static func run(tree: SceneTree) -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	FrameControls.air_plant = ""
	var real: Array = await cases(tree, catalog)
	for c in real:
		results.append(TestResult.new("frame air ui: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	results.append(TestResult.new("frame air ui: all %d cases ran" % CASES, real.size() == CASES, str(real.size())))
	for p in PLANTS:
		if p.begins_with("air:"):
			FrameAir.plant = p.substr(4)
		else:
			FrameControls.air_plant = p
		var got: Array = await cases(tree, catalog)
		FrameControls.air_plant = ""
		FrameAir.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		results.append(TestResult.new("frame air ui: planted error '%s' is caught (all %d cases ran)" % [p, real.size()], got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	return results
