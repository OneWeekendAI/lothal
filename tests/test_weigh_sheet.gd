class_name TestWeighSheet
extends RefCounted
## The scale (WeighSheet): one sheet listing every gram, reconciled to the physics mass, correctable by the builder.
## Each check can fail: the reconciliation compares the sheet to Build.all_up_weight_g() (a separate path through
## mass_parts), the measured/adjustment checks compare physics mass before and after, and the wire check is a
## hand calculation from the published screw masses in data/parts/hardware.json (not a call to the code under test).

const THE_END := "the weigh sheet checks ran to their last line"
const CLASS_ID := "five_inch"


static func _build() -> Build:
	return ReferenceBuild.build()


static func _line(lines: Array, id: String) -> Dictionary:
	for l in lines:
		if l["id"] == id:
			return l
	return {}


static func _project_with(harness: Dictionary) -> Project:
	var p := DroneClass.starting_project(CLASS_ID, "weigh")
	p.harness = harness
	return p


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()

	# 1. Reconciliation: the sheet total is the physics mass, with no edits, on three different builds.
	var b := _build()
	var total := WeighSheet.total_g(b)
	out.append(TestResult.new("sheet total equals all-up weight (reference build)",
		absf(total - b.all_up_weight_g()) < 1e-6, "%s vs %s" % [total, b.all_up_weight_g()]))
	var s := DesignSession.default_for_class(CLASS_ID)
	var sb := s.build(catalog)
	out.append(TestResult.new("sheet total equals all-up weight (class default, fitted components)",
		absf(WeighSheet.total_g(sb) - sb.all_up_weight_g()) < 1e-6, "%s vs %s" % [WeighSheet.total_g(sb), sb.all_up_weight_g()]))
	var gps_ok: bool = s.swap(catalog, "gps", "gps_masted_compact")["ok"]
	var gb := s.build(catalog)
	out.append(TestResult.new("sheet total equals all-up weight with a GPS fitted, ",
		gps_ok and absf(WeighSheet.total_g(gb) - gb.all_up_weight_g()) < 1e-6,
		"%s vs %s" % [WeighSheet.total_g(gb), gb.all_up_weight_g()]))
	var untouched := true
	for l in WeighSheet.lines(b):
		if l["source"] == "measured":
			untouched = false
	out.append(TestResult.new("no edits: no line is tagged measured, no warnings", untouched and WeighSheet.warnings(b).is_empty(), ""))
	out.append(TestResult.new("the sundries lump is its own labelled estimate line",
		_line(WeighSheet.lines(b), "sundries").get("source", "") == "estimate", str(_line(WeighSheet.lines(b), "sundries"))))

	# 2. Motor screws from the published figures (by hand, not by the code): 5" = 4 motors x 4 x M3x8 at 0.80 g
	# (ISO 4762 table) = 12.8 g; 3.5" = 4 x 4 x M2x5 at 0.195 g = 3.12 g; whoop and heavy lift are unsourced, 0 g.
	var ms := _line(WeighSheet.lines(b), "hw_motor_screws")
	out.append(TestResult.new("5 inch motor screws = 16 x 0.80 g = 12.8 g, catalog-sourced",
		absf(float(ms.get("mass_g", -1.0)) - 12.8) < 1e-9 and ms.get("source", "") == "catalog" and str(ms["basis"]).contains("iflight.com"), str(ms)))
	var sizes := {"sub250_35": 3.12, "tiny_whoop": 0.0, "heavy_lift_x4": 0.0}
	for cid in sizes:
		var cb := DesignSession.default_for_class(cid).build(catalog)
		var cl := _line(WeighSheet.lines(cb), "hw_motor_screws")
		var want_src := "catalog" if sizes[cid] > 0.0 else "not sourced"
		out.append(TestResult.new("%s motor screws = %.2f g (%s)" % [cid, sizes[cid], want_src],
			absf(float(cl.get("mass_g", -1.0)) - sizes[cid]) < 1e-9 and cl.get("source", "") == want_src, str(cl)))
	for id in ["hw_stack", "signal_wire"]:
		var nl := _line(WeighSheet.lines(b), id)
		out.append(TestResult.new("%s is a visible 0 g not-sourced line" % id,
			not nl.is_empty() and float(nl["mass_g"]) == 0.0 and nl["source"] == "not sourced", str(nl)))

	# 3. The gap fill's delta on the reference build is exactly the derived lines, and positive.
	var derived := 0.0
	for d in WeighSheet.derived_lines(b):
		derived += float(d["mass_g"])
	out.append(TestResult.new("reference build: derived lines add exactly the 12.8 g of motor screws",
		absf(derived - 12.8) < 1e-9, "%.3f g" % derived))
	# The pre-scale reference weight (captured before this change, test_straps_harness GOLD_AUW) plus the derived
	# lines is the new weight: the whole delta is itemised, nothing else moved.
	out.append(TestResult.new("reference build: old 507.4807 g + derived lines = new weight",
		absf(507.480708465516 + derived - b.all_up_weight_g()) < 1e-6, "%s + %s vs %s" % [507.480708465516, derived, b.all_up_weight_g()]))

	# 4. A measured value changes the total and the physics mass by exactly (measured - model).
	var base_auw := b.all_up_weight_g()
	var edits := b.harness.weigh_edits()
	var pack_model := float(_line(WeighSheet.lines(b), "pack")["model_g"])
	WeighSheet.set_measured(edits, "pack", pack_model + 10.0)
	b.harness.set_weigh_edits(edits)
	b.set_assembly(b.assembly)
	out.append(TestResult.new("measured pack +10 g: physics mass +10 g",
		absf(b.all_up_weight_g() - (base_auw + 10.0)) < 1e-6, "%s vs %s" % [b.all_up_weight_g(), base_auw + 10.0]))
	out.append(TestResult.new("measured pack: sheet still equals physics, line tagged measured",
		absf(WeighSheet.total_g(b) - b.all_up_weight_g()) < 1e-6 and _line(WeighSheet.lines(b), "pack")["source"] == "measured", ""))
	out.append(TestResult.new("measured pack 10 g over (a few percent) draws no warning", WeighSheet.warnings(b).is_empty(), str(WeighSheet.warnings(b))))
	WeighSheet.set_measured(edits, "pack", pack_model * 1.5)
	b.harness.set_weigh_edits(edits)
	out.append(TestResult.new("measured 50% off the model warns and is NOT clamped",
		WeighSheet.warnings(b).size() == 1 and absf(float(_line(WeighSheet.lines(b), "pack")["mass_g"]) - pack_model * 1.5) < 1e-9, str(WeighSheet.warnings(b))))
	out.append(TestResult.new("a negative measured value is refused",
		not bool(WeighSheet.set_measured(edits, "pack", -1.0)["ok"]), ""))
	WeighSheet.clear_measured(edits, "pack")
	b.harness.set_weigh_edits(edits)
	b.set_assembly(b.assembly)
	out.append(TestResult.new("clearing the measured value restores the model mass",
		absf(b.all_up_weight_g() - base_auw) < 1e-9, "%s vs %s" % [b.all_up_weight_g(), base_auw]))

	# 5. An adjustment line (+ and -), through a saved-and-reopened project.
	var adj_edits := {"measured": {"frame": 120.0}, "adjustments": []}
	WeighSheet.set_adjustment(adj_edits, 3.5, "zip ties and a blob of solder")
	var plain := _project_with({}).to_build(catalog)
	var frame_model := float(_line(WeighSheet.lines(plain), "frame")["model_g"])
	adj_edits["measured"]["frame"] = frame_model + 4.0
	var p := _project_with({Harness.WEIGH_SHEET: adj_edits})
	var reopened := Project.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	var rb := reopened.to_build(catalog)
	out.append(TestResult.new("measured frame + adjustment survive save and reopen: mass up by 4 + 3.5 g",
		absf(rb.all_up_weight_g() - (plain.all_up_weight_g() + 7.5)) < 1e-6, "%s vs %s" % [rb.all_up_weight_g(), plain.all_up_weight_g() + 7.5]))
	var adj_line := _line(WeighSheet.lines(rb), "adjustment_0")
	out.append(TestResult.new("the adjustment is a line with its note and grams",
		not adj_line.is_empty() and absf(float(adj_line["mass_g"]) - 3.5) < 1e-9 and str(adj_line["name"]).contains("zip ties"), str(adj_line)))
	var neg := {"measured": {}, "adjustments": []}
	WeighSheet.set_adjustment(neg, -2.0, "lighter than modelled")
	var nb := _project_with({Harness.WEIGH_SHEET: neg}).to_build(catalog)
	out.append(TestResult.new("a negative adjustment lowers the mass by exactly that",
		absf(nb.all_up_weight_g() - (plain.all_up_weight_g() - 2.0)) < 1e-6, ""))
	var twin := rb.at_air(AirDensity.new()) if rb.has_method("at_air") else rb
	out.append(TestResult.new("a twin build carries the scale readings",
		absf(twin.all_up_weight_g() - rb.all_up_weight_g()) < 1e-6, ""))

	# 6. An old project (no weigh key) loads with the same mass as a build that never heard of the scale.
	var old_doc: Dictionary = JSON.parse_string(JSON.stringify(_project_with({}).to_dict()))
	var old_harness: Dictionary = old_doc["decisions"]["harness"]
	out.append(TestResult.new("a project with no scale edits writes no weigh_sheet key", not old_harness.has(Harness.WEIGH_SHEET), str(old_harness)))
	var old_b := Project.from_dict(old_doc).to_build(catalog)
	out.append(TestResult.new("old project: same mass as the plain build", absf(old_b.all_up_weight_g() - plain.all_up_weight_g()) < 1e-9, ""))
	var h := Harness.new()
	h.set_weigh_edits(adj_edits)
	h.reset()
	out.append(TestResult.new("resetting the harness leaves the scale readings", not (h.weigh_edits()["adjustments"] as Array).is_empty(), ""))

	out.append(TestResult.new(THE_END, true, ""))
	return out


## The op and the panel, through a real DesignSpace (needs a tree, so it is its own entry point).
static func run_ui(tree: SceneTree) -> Array:
	var out: Array = []
	await tree.process_frame
	var catalog := PartsCatalog.load_default()
	var ds := DesignSpace.new(DesignSession.default_for_class(CLASS_ID), catalog)
	ds.size = Vector2(1280, 720)
	tree.root.add_child(ds)
	var base := ds.session.build(catalog).all_up_weight_g()
	var got: Dictionary = Ops.run("get_weigh_sheet", ds.op_ctx(), {})
	out.append(TestResult.new("get_weigh_sheet returns lines and a total equal to the weight",
		(got.get("lines", []) as Array).size() > 10 and absf(float(got.get("total_g", 0.0)) - base) < 1e-6, str(got.get("error", ""))))
	var setres: Dictionary = Ops.run("set_weigh", ds.op_ctx(), {"line_id": "frame", "grams": 130.0})
	var frame_model := float(_line(WeighSheet.lines(ds.session.build(catalog)), "frame")["model_g"])
	out.append(TestResult.new("set_weigh moves the physics mass by measured minus model",
		absf(ds.session.build(catalog).all_up_weight_g() - (base + 130.0 - frame_model)) < 1e-6, str(setres)))
	var bad: Dictionary = Ops.run("set_weigh", ds.op_ctx(), {"line_id": "frame", "grams": -5.0})
	out.append(TestResult.new("set_weigh refuses a negative mass", bad.has("error") or not bool(bad.get("ok", true)), str(bad)))
	Ops.run("set_weigh", ds.op_ctx(), {"adjust_grams": 2.0, "adjust_note": "tape"})
	out.append(TestResult.new("an adjustment through the op reaches the session",
		(ds.session.harness_overrides[Harness.WEIGH_SHEET]["adjustments"] as Array).size() == 1, str(ds.session.harness_overrides)))
	Ops.run("set_weigh", ds.op_ctx(), {"line_id": "frame", "clear": true, "remove_adjustment": 0})
	out.append(TestResult.new("clearing both returns the exact original mass and an empty table",
		absf(ds.session.build(catalog).all_up_weight_g() - base) < 1e-9 and ds.session.harness_overrides.is_empty(), str(ds.session.harness_overrides)))
	var panel := WeighSheetPanel.new(ds)
	ds.add_child(panel)
	panel.set_measured("pack", 200.0)
	out.append(TestResult.new("the panel's edit reaches the session",
		float(ds.session.harness_overrides[Harness.WEIGH_SHEET]["measured"]["pack"]) == 200.0, str(ds.session.harness_overrides)))
	panel.clear_measured("pack")
	out.append(TestResult.new("the panel's model button clears it", ds.session.harness_overrides.is_empty(), str(ds.session.harness_overrides)))
	ds.free()
	return out
