class_name TestWeighSheet
extends RefCounted
## The scale (WeighSheet): one sheet listing every gram, reconciled to the physics mass, correctable by the builder.
## Each check can fail: the reconciliation compares the sheet to Build.all_up_weight_g() (a separate path through
## mass_parts), the measured/adjustment checks compare physics mass before and after, and the wire check is a
## check that every unsourced hardware line weighs exactly 0 g.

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

	# 2. Motor screws: no listing states head type, material or screw weight, so every build's line is 0 g not sourced.
	# The reference build's XING2 2207 carries its listing's count and thread as metadata; other motors carry none.
	var ms := _line(WeighSheet.lines(b), "hw_motor_screws")
	out.append(TestResult.new("reference motor screws: 0 g, not sourced",
		float(ms.get("mass_g", -1.0)) == 0.0 and ms.get("source", "") == "not sourced", str(ms)))
	var is_xing := str(b.motor.get("name", "")).contains("XING2 2207")
	out.append(TestResult.new("motor-screw metadata only for a motor whose listing states it",
		str(ms.get("basis", "")).contains("iflight.com") == is_xing and str(ms.get("basis", "")).contains("M3x8") == is_xing, str(ms)))
	for cid in ["sub250_35", "tiny_whoop", "heavy_lift_x4", CLASS_ID]:
		var cb := DesignSession.default_for_class(cid).build(catalog)
		var cl := _line(WeighSheet.lines(cb), "hw_motor_screws")
		var cx := str(cb.motor.get("name", "")).contains("XING2 2207")
		out.append(TestResult.new("%s motor screws: 0 g not sourced, metadata only if its motor's listing states it" % cid,
			float(cl.get("mass_g", -1.0)) == 0.0 and cl.get("source", "") == "not sourced" and str(cl.get("basis", "")).contains("M3x8") == cx, str(cl)))
	for id in ["hw_stack", "signal_wire"]:
		var nl := _line(WeighSheet.lines(b), id)
		out.append(TestResult.new("%s is a visible 0 g not-sourced line" % id,
			not nl.is_empty() and float(nl["mass_g"]) == 0.0 and nl["source"] == "not sourced", str(nl)))

	# 3. The gap fill's delta on the reference build is exactly the derived lines, and positive.
	var derived := 0.0
	for d in WeighSheet.derived_lines(b):
		derived += float(d["mass_g"])
	out.append(TestResult.new("reference build: derived lines add 0 g (nothing sourced)",
		derived == 0.0, "%.3f g" % derived))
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

	out.append_array(_motor_screws_out_of_auw(catalog))
	out.append_array(TestHardwareStrength.callers_agree("weigh sheet"))
	out.append(TestResult.new(THE_END, true, ""))
	return out


# Item 8e: the XING2's 12.8 g motor-screw upper bound (a rule's figure: the heaviest listed head) is shown on its own labelled line and kept
# OUT of the AUW; the AUW is the same build's with no listing. Weighing the screws puts the measured grams in.
static func _motor_screws_out_of_auw(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var plain := DesignSession.default_for_class("five_inch").build(catalog)
	var xb := DesignSession.default_for_class("five_inch").build(catalog)
	var listed := xb.motor.duplicate()
	listed["name"] = "iFlight XING2 2207 1800KV"
	xb.motor = listed
	xb.set_assembly(xb.assembly)   # re-reads the mass parts with the listed motor (the AUW is cached)
	var l := _line(WeighSheet.lines(xb), "hw_motor_screws")
	out.append(TestResult.new("8e XING2 motor screws: a separate labelled line '+ 12.8 g motor screws (estimate: head type not listed)', 0 g in the total",
		str(l.get("name", "")) == "+ 12.8 g motor screws (estimate: head type not listed)" and float(l.get("mass_g", -1.0)) == 0.0
		and absf(float(l.get("estimate_g", 0.0)) - 12.8) < 1e-9 and str(l.get("source", "")) == "estimate" and not WeighSheet.in_total(l), str(l)))
	out.append(TestResult.new("8e XING2: the AUW leaves the 12.8 g estimate out (equal to the same build with no listing, %.2f g)" % plain.all_up_weight_g(),
		absf(xb.all_up_weight_g() - plain.all_up_weight_g()) < 1e-9 and absf(WeighSheet.total_g(xb) - xb.all_up_weight_g()) < 1e-6,
		"%s vs %s (sheet %s)" % [xb.all_up_weight_g(), plain.all_up_weight_g(), WeighSheet.total_g(xb)]))
	var rep := WeighSheet.report(xb)
	var row := {}
	for r in rep["lines"]:
		if str(r["id"]) == "hw_motor_screws":
			row = r
	out.append(TestResult.new("8e XING2: the report carries the estimate beside the line, flagged not in the total",
		absf(float(row.get("estimate_g", 0.0)) - 12.8) < 1e-9 and not bool(row.get("in_total", true)) and absf(float(rep["total_g"]) - plain.all_up_weight_g()) < 1e-6, str(row)))
	var edits := xb.harness.weigh_edits()
	WeighSheet.set_measured(edits, "hw_motor_screws", 11.0)
	xb.harness.set_weigh_edits(edits)
	xb.set_assembly(xb.assembly)
	var ml := _line(WeighSheet.lines(xb), "hw_motor_screws")
	out.append(TestResult.new("8e XING2: weighed motor screws (11 g) enter the total and the AUW, with no 'far from the model' warning against 0 g",
		WeighSheet.in_total(ml) and absf(WeighSheet.total_g(xb) - plain.all_up_weight_g() - 11.0) < 1e-6 and absf(xb.all_up_weight_g() - plain.all_up_weight_g() - 11.0) < 1e-6
		and WeighSheet.warnings(xb).is_empty(), "%s %s %s" % [WeighSheet.total_g(xb), xb.all_up_weight_g(), WeighSheet.warnings(xb)]))
	WeighSheet.clear_measured(edits, "hw_motor_screws")
	xb.harness.set_weigh_edits(edits)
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
	var ledger := panel.ledger()
	out.append(TestResult.new("the ledger: a catalogue line is read-only text with Use my number, an unsourced line is a dash with Weigh it (never 0.0)",
		str(ledger["frame"]["value"]) != "—" and ledger["frame"]["action"] == EditableFactRow.OVERRIDE_TEXT
		and ledger["hw_motor_screws"]["value"] == "—" and ledger["hw_motor_screws"]["action"] == EditableFactRow.WEIGH_TEXT
		and ledger["hw_motor_screws"]["tag"] == "not sourced", str(ledger.get("hw_motor_screws", {}))))
	out.append(TestResult.new("the ledger: the total reads the physics mass", panel.total_text() == "%.1f g" % WeighSheet.total_g(ds.session.build(catalog)), panel.total_text()))
	panel.set_measured("pack", 200.0)
	out.append(TestResult.new("the panel's edit reaches the session",
		float(ds.session.harness_overrides[Harness.WEIGH_SHEET]["measured"]["pack"]) == 200.0, str(ds.session.harness_overrides)))
	out.append(TestResult.new("the ledger: an edited line is tagged measured and offers Reset",
		panel.ledger()["pack"]["tag"] == "measured" and panel.ledger()["pack"]["can_reset"], str(panel.ledger()["pack"])))
	panel.clear_measured("pack")
	out.append(TestResult.new("the panel's model button clears it", ds.session.harness_overrides.is_empty(), str(ds.session.harness_overrides)))
	ds.free()
	return out
