class_name TestFeedbackFixes
extends RefCounted
## The 2026-12-05 feedback items 2-8 (landingpage/docs/lothal/feedback-2026-12-05.md). One section per item, each with
## the mutation that turns it red noted beside it. EXPECTED VALUES ARE DERIVED here (arm count, motors per arm,
## channel arithmetic), never read off the code under test.

const DIR := "user://test_feedback_fixes"


static func run() -> Array:
	var r: Array = []
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var saved_path := DroneClass.custom_file()
	var sections := {}
	sections["esc"] = _esc_follows_motors()
	sections["arm wording"] = _arm_wording()
	sections["class id"] = _class_id_names()
	sections["mass"] = _derived_mass()
	sections["harness"] = _heavy_harness()
	sections["budget"] = _fc_budget()
	sections["resonance"] = _frame_mode_range()
	for k in sections:
		r.append_array(sections[k])
		r.append(TestResult.new("section %s ran (a section that dies is not green)" % k, (sections[k] as Array).size() > 0, ""))
	DroneClass.use_file(saved_path)
	return r


static func _fresh(tag: String) -> String:
	var path := "%s/%s.json" % [DIR, tag]
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DroneClass.use_file(path)
	return path


static func _ctx(path: String) -> OpCtx:
	return OpCtx.for_file("", DIR, path, null, false)


# ---------------------------------------------------------------------------
# #4 the ESC follows the motor count. Mutation: drop the DroneClass.fit_esc() call (or EscFit.plan's early return)
# -> every n above the seed's four channels goes red.
# ---------------------------------------------------------------------------

static func _esc_follows_motors() -> Array:
	var r: Array = []
	var path := _fresh("esc")
	# Built-in classes: the seed's ESC already has a channel per motor (so apply_to skips the lookup for them).
	var catalog := PartsCatalog.load_default()
	for entry in DroneClass.CLASSES:
		var seed_parts: Dictionary = entry["seed"]
		var frame := catalog.get_part(String(seed_parts["frame"]))
		var esc := catalog.get_part(String(seed_parts["esc"]))
		var motors := int(frame["specs"].get("arm_count", 4)) * int(frame["specs"].get("motors_per_arm", 1))
		r.append(TestResult.new("built-in class %s: %d ESC channels cover %d motors" % [entry["id"], int(esc["specs"]["channels"]), motors],
			int(esc["specs"]["channels"]) >= motors, ""))
	# Generated: arm counts 3..12, plain and coaxial, on the 4-channel heavy X4 base. One result per case.
	for coaxial in [false, true]:
		for n in range(3, 13):
			var made := Ops.run("create_class", _ctx(path), {"name": "Gen %d %s" % [n, "c" if coaxial else "p"], "arm_count": n,
				"coaxial": coaxial, "arm_mm": 600.0, "max_prop_inches": 30.0, "base_class": "heavy_lift_x4"})
			var motors := n * (2 if coaxial else 1)
			if not bool(made["ok"]):
				r.append(TestResult.new("gen %d %s: class made" % [n, coaxial], false, str(made)))
				continue
			var project := DroneClass.starting_project(String(made["class_id"]), "g")
			var b := project.to_build(PartsCatalog.load_with_custom(path))
			var tag := "%d arms%s" % [n, ", coaxial" if coaxial else ""]
			r.append(TestResult.new("%s: the build has %d motors" % [tag, motors], b.motor_count() == motors, str(b.motor_count())))
			r.append(TestResult.new("%s: ESC channels (%d) cover every motor (%d)" % [tag, b.esc_channels(), motors], b.esc_channels() >= motors, ""))
			var short := false
			var capped_by_esc := false
			for w in b.warnings():
				if w.id == &"esc_channels_short":
					short = true
				if w.id == &"current_limit" and String(w.values.get("limited_by", "")) == "esc":
					capped_by_esc = true
			r.append(TestResult.new("%s: no 'channels short' warning and no ESC-bound throttle cap" % tag, not short and not capped_by_esc, ""))
			# per-channel ratings and per-channel mass are the base board's (DERIVED, nothing invented)
			var base := PartsCatalog.load_default().get_part("esc_x8g2_integrated_4ch")
			var got := b.esc
			r.append(TestResult.new("%s: per-channel rating %.0f A and per-channel mass kept" % [tag, 75.0],
				is_equal_approx(float(got["specs"]["continuous_a"]), 75.0) and absf(float(got["mass_g"]) / float(got["specs"]["channels"]) - float(base["mass_g"]) / 4.0) < 0.06,
				"%s g / %s ch" % [got["mass_g"], got["specs"]["channels"]]))
	# The scaled board says what it is.
	var made6 := Ops.run("create_class", _ctx(path), {"name": "Src Hex", "arm_count": 6, "arm_mm": 600.0, "max_prop_inches": 30.0, "base_class": "heavy_lift_x4"})
	var p6 := DroneClass.starting_project(String(made6["class_id"]), "s")
	var esc6 := PartsCatalog.load_with_custom(path).get_part(String(p6.parts["esc"]))
	r.append(TestResult.new("the scaled ESC is a custom record whose source names its base part and says DERIVED",
		PartsCatalog.is_custom(String(esc6.get("part_id", ""))) and "DERIVED from esc_x8g2_integrated_4ch" in String(esc6.get("source", "")), str(esc6.get("source", "")).left(120)))
	# Same class twice reuses the one scaled record (no store spam).
	var count_before := CustomEscs.load_from(path).escs().size()
	DroneClass.starting_project(String(made6["class_id"]), "s2")
	r.append(TestResult.new("a second project of the same class reuses the scaled ESC", CustomEscs.load_from(path).escs().size() == count_before, ""))
	# A hand-built mismatch (4-channel board on the hex) warns, in words that name both numbers.
	var hex_frame := PartsCatalog.load_with_custom(path).get_part(String(p6.parts["frame"]))
	var mism := DroneClass.starting_project(String(made6["class_id"]), "m")
	mism.parts["esc"] = "esc_x8g2_integrated_4ch"
	var bm := mism.to_build(PartsCatalog.load_with_custom(path))
	var found := ""
	for w in bm.warnings():
		if w.id == &"esc_channels_short":
			found = w.message
	r.append(TestResult.new("a 4-channel ESC on six motors warns: names 4 channels and 6 motors", "4 ESC channels for 6 motors" in found, found))
	r.append(TestResult.new("the hex frame really is six motors (test premise)", int(hex_frame["specs"].get("arm_count", 0)) == 6, ""))
	# MCP: create_project with arm_count n on the heavy X4 re-picks the ESC; the result says so.
	var core := McpCore.new(DIR + "/builds", path)
	for n in [5, 6, 8, 12]:
		var reply := core.handle({"id": 1, "tool": "create_project", "args": {"name": "Heavy %d" % n, "drone_class": "heavy_lift_x4", "arm_count": n}})
		var res: Dictionary = JSON.parse_string(JSON.stringify(reply))
		var ok: bool = res.get("ok", false)
		var cnt := int(res["result"]["results"].get("motor_count", 0)) if ok else -1
		var chans := -1
		if ok:
			var esc_part := PartsCatalog.load_with_custom(path).get_part(String(res["result"]["project"]["decisions"]["parts"]["esc"]))
			chans = int(esc_part.get("specs", {}).get("channels", 0))
		r.append(TestResult.new("MCP create_project heavy_lift_x4 arm_count %d: %d motors, ESC has %d channels" % [n, cnt, chans], ok and cnt == n and chans >= n, str(res.get("error", ""))))
	return r


# ---------------------------------------------------------------------------
# #2 implausible_arm names the real motor count. Mutation: restore the literal "four-motor X" -> red for 6 and 8.
# ---------------------------------------------------------------------------

static func _arm_wording() -> Array:
	var r: Array = []
	var path := _fresh("arm")
	for case in [[4, false, 4], [6, false, 6], [3, false, 3], [4, true, 8], [8, false, 8]]:
		var n: int = case[0]
		var motors: int = case[2]
		var made := Ops.run("create_class", _ctx(path), {"name": "Arm %d %s" % [n, case[1]], "arm_count": n, "coaxial": case[1], "arm_mm": 600.0,
			"max_prop_inches": 30.0, "base_class": "heavy_lift_x4"})
		var wp := DroneClass.starting_project(String(made["class_id"]), "w")
		var missing: Array = []
		var b := wp.to_build(PartsCatalog.load_with_custom(path), missing)
		if b == null:
			r.append(TestResult.new("%d arms: build exists" % n, false, "%s %s" % [missing, wp.parts.get("esc")]))
			continue
		var msg := ""
		for w in b.warnings():
			if w.id == &"implausible_arm":
				msg = w.message
		r.append(TestResult.new("%d motors: the 600 mm arm warning says %d-motor and never 'four-motor' unless it is four" % [motors, motors],
			("%d-motor" % motors) in msg and (motors == 4 or not ("four-motor" in msg)) and int(w_values(b, &"implausible_arm").get("motors", -1)) == motors, msg.left(140)))
	return r


static func w_values(b: Build, id: StringName) -> Dictionary:
	for w in b.warnings():
		if w.id == id:
			return w.values
	return {}


# ---------------------------------------------------------------------------
# #7 class_id is canonical, drone_class is the same argument, everywhere. Mutation: drop the aliases entry of any op.
# ---------------------------------------------------------------------------

static func _class_id_names() -> Array:
	var r: Array = []
	var path := _fresh("ids")
	var made := Ops.run("create_class", _ctx(path), {"name": "Alias Hex", "arm_count": 6})
	var id := String(made["class_id"])
	var core := McpCore.new(DIR + "/ids_builds", path)
	for key in ["class_id", "drone_class"]:
		var reply: Dictionary = JSON.parse_string(JSON.stringify(core.handle({"id": 1, "tool": "create_project", "args": {"name": "P %s" % key, key: id}})))
		var ok: bool = reply.get("ok", false)
		r.append(TestResult.new("create_project accepts %s and makes the class's project" % key,
			ok and reply["result"]["project"]["drone_class"] == id, str(reply.get("error", ""))))
		var project_id := String(reply["result"]["id"]) if ok else ""
		var rev := String(reply["result"]["revision"]) if ok else ""
		var set_reply: Dictionary = JSON.parse_string(JSON.stringify(core.handle({"id": 2, "tool": "run_operation", "args": {"name": "set_drone_class", "project": project_id, "revision": rev, "args": {key: "heavy_lift_x8"}}})))
		r.append(TestResult.new("set_drone_class accepts %s" % key, bool(set_reply.get("ok", false)), str(set_reply.get("error", ""))))
		for op in ["update_class", "duplicate_class"]:
			var args := {key: id}
			if op == "update_class":
				args["arm_mm"] = 160.0
			var res := Ops.run(op, _ctx(path), args)
			r.append(TestResult.new("%s accepts %s" % [op, key], bool(res.get("ok", false)), str(res)))
	var both := Ops.run("update_class", _ctx(path), {"class_id": id, "drone_class": "five_inch"})
	r.append(TestResult.new("two different values for the same argument are refused, not guessed", not bool(both["ok"]) and "same argument" in String(both["error"]), str(both)))
	var same := Ops.run("update_class", _ctx(path), {"class_id": id, "drone_class": id})
	r.append(TestResult.new("the same value under both names is fine", bool(same["ok"]), str(same)))
	var gone := Ops.run("delete_class", _ctx(path), {"drone_class": id})
	r.append(TestResult.new("delete_class accepts drone_class", bool(gone["ok"]), str(gone)))
	var def := Ops.get_def("set_drone_class")
	r.append(TestResult.new("the schema names class_id as the canonical argument (documented)", (def["args"] as Dictionary).has("class_id") and "canonical" in String(def["args"]["class_id"]["description"]), ""))
	return r


# ---------------------------------------------------------------------------
# #3 a heavy custom class's derived frame mass comes from geometry, not from scaling the X4's frame. Expected values are
# worked by hand below. Mutation: restore the old `base_mass * n / base_arms * arm / base_arm` line for heavy bases (or
# change TUBE_OD_MM) and the hand-worked figures, the not-scaled and the note checks go red.
# ---------------------------------------------------------------------------

static func _derived_mass() -> Array:
	var r: Array = []
	var path := _fresh("mass")
	# By hand, 6 arms, 800 mm, plain: lambda = 1.54 g/cm3 x pi/4 x (35^2 - 32^2) mm2 / 100 = 2.4311 g/cm; tube 80 cm = 194.49 g;
	# joint 148 g; mounts 6 x 100 = 600 g; hub r = 0.22 x 80 cm = 17.6 cm, 2 plates x 1.54 x 0.6 cm x pi x 17.6^2 = 1798.5 g.
	# Total 6 x (194.49 + 148) + 600 + 1798.5 = 4453.4 g.
	var made := Ops.run("create_class", _ctx(path), {"name": "Mass Hex", "arm_count": 6, "arm_mm": 800.0, "max_prop_inches": 30.0, "base_class": "heavy_lift_x4"})
	var mass := float(made["mass_g"])
	r.append(TestResult.new("derived 6 x 800 mm tube frame is 4453 g by hand (got %.1f)" % mass, absf(mass - 4453.4) < 1.0, str(made)))
	# The old rule gave 9300 x 6/4 x 800/600 = 18600 g: not a frame, and four times this.
	r.append(TestResult.new("the derived mass is nowhere near the old linear scaling (18600 g)", mass < 6000.0, "%.1f" % mass))
	# Coaxial adds only motor mounts (100 g each), not a doubled frame: 6 arms coaxial = 600 g more.
	var coax := Ops.run("create_class", _ctx(path), {"name": "Mass Coax", "arm_count": 6, "arm_mm": 800.0, "coaxial": true, "max_prop_inches": 30.0, "base_class": "heavy_lift_x4"})
	r.append(TestResult.new("coaxial adds six more motor mounts (600 g) and nothing else", absf(float(coax["mass_g"]) - mass - 600.0) < 0.2, "%.1f vs %.1f" % [coax["mass_g"], mass]))
	# Physical scaling: the tube term is linear in arm, the plates quadratic. Doubling the arm must NOT double the mass.
	var long_arm := Ops.run("create_class", _ctx(path), {"name": "Mass Long", "arm_count": 6, "arm_mm": 1600.0, "max_prop_inches": 30.0, "base_class": "heavy_lift_x4"})
	var long_mass := float(long_arm["mass_g"])
	r.append(TestResult.new("doubling the arm gives tube x2 and plates x4, not x2 or x4 overall", long_mass > 2.0 * mass + 100.0 and long_mass < 4.0 * mass - 100.0,
		"%.1f vs %.1f" % [long_mass, mass]))
	var note := String(made["mass_note"])
	var labelled := true
	for word in ["PUBLISHED", "ESTIMATED", "pi/4", "OD 35", "Excludes landing gear"]:
		labelled = labelled and word in note
	r.append(TestResult.new("the note states the formula and labels each input", labelled and made["mass_basis"] == "derived", note))
	# A typed mass is still the user's own number; a light (5 inch) base keeps its old rule (110 g x 6/4 x 220/110 = 330 g).
	var typed := Ops.run("create_class", _ctx(path), {"name": "Mass Typed", "arm_count": 6, "arm_mm": 800.0, "base_class": "heavy_lift_x4", "mass_g": 3000.0})
	var light := Ops.run("create_class", _ctx(path), {"name": "Mass Light", "arm_count": 6, "arm_mm": 220.0, "max_prop_inches": 5.0})
	r.append(TestResult.new("a typed mass stays exact and a 5 inch base keeps its own rule (330 g)", is_equal_approx(float(typed["mass_g"]), 3000.0) and is_equal_approx(float(light["mass_g"]), 330.0), "%s %s" % [typed["mass_g"], light["mass_g"]]))
	return r


# ---------------------------------------------------------------------------
# #5 heavy classes seed a harness that fits their current and pack voltage. Mutation: delete DroneClass.fit_harness()
# (or HarnessFit.applies returning false) and the warnings come back (12 AWG, 70 A plug, 35 V can on a 50.4 V pack).
# ---------------------------------------------------------------------------

const _HARNESS_WARNINGS := ["harness_ampacity", "connector_rating", "connector_mismatch", "capacitor_voltage"]


static func _harness_problems(project: Project, catalog: PartsCatalog) -> Array:
	var b := DesignSession.from_project(project).build(catalog)
	var bad: Array = []
	for w in b.warnings():
		if _HARNESS_WARNINGS.has(String(w.id)):
			bad.append(String(w.id))
	return bad


static func _heavy_harness() -> Array:
	var r: Array = []
	var path := _fresh("harness")
	var made := Ops.run("create_class", _ctx(path), {"name": "Harness Hex", "arm_count": 6, "arm_mm": 800.0, "max_prop_inches": 30.0, "base_class": "heavy_lift_x4"})
	for id in ["heavy_lift_x4", "heavy_lift_x8", String(made["class_id"])]:
		var project := DroneClass.starting_project(id, "h")
		var cat := PartsCatalog.load_with_custom(path)  # after the project: a scaled ESC may have been saved
		var bad := _harness_problems(project, cat)
		r.append(TestResult.new("%s: no ampacity / plug rating / mismatch / capacitor-voltage warning (got %s)" % [id, str(bad)], bad.is_empty(), str(project.harness)))
		# Worked independently: the wire must carry the draw and the next thinner gauge must not; the can must exceed the full pack.
		var b := DesignSession.from_project(project).build(cat)
		var amps := float(HarnessChecks.draw(b)["sustained_a"])
		var peak := float(HarnessChecks.draw(b)["peak_a"])
		var awg := int(project.harness.get(Harness.MAIN_LEAD_AWG, 0))
		# F10: the main lead is held to its burst rating at the peak draw too (HarnessChecks._ampacity), so "carries" is both
		# limits and the next thinner gauge fails at least one of them.
		var carries := func(g: int) -> bool: return WireGauge.ampacity_a(g) >= amps and WireGauge.burst_a(g) >= peak
		r.append(TestResult.new("%s: main lead %d AWG carries %.1f A (peak %.1f A) and the next thinner gauge does not" % [id, awg, amps, peak],
			awg > 0 and carries.call(awg) and not carries.call(awg + 2), str(project.harness)))
		var cap := cat.get_part(String(project.harness.get(Harness.CAPACITOR, "")))
		var full_v := float(b.battery["specs"]["cells"]) * 4.2
		r.append(TestResult.new("%s: capacitor %s is rated above the %.1f V full pack" % [id, cap.get("part_id", "none"), full_v],
			not cap.is_empty() and float(cap["specs"]["voltage_v"]) > full_v, ""))
		var plug := cat.get_part(String(project.harness.get(Harness.CONNECTOR, "")))
		r.append(TestResult.new("%s: plug %s mates the pack's own connector family and carries %.1f A" % [id, plug.get("part_id", "none"), amps],
			not plug.is_empty() and plug["catalog"]["family"] == b.battery["catalog"]["connector"] and float(plug["specs"]["continuous_a"]) >= amps, ""))
	# A light class keeps the class-typical defaults untouched.
	r.append(TestResult.new("five_inch keeps the default harness (no overrides)", DroneClass.starting_project("five_inch", "l").harness.is_empty(), ""))
	# The MCP path: create_project with an arm count refits to the new motor count.
	var core := McpCore.new(DIR + "/harness_builds", path)
	var reply: Dictionary = JSON.parse_string(JSON.stringify(core.handle({"id": 1, "tool": "create_project", "args": {"name": "H6", "class_id": "heavy_lift_x4", "arm_count": 6}})))
	var proj_dict: Dictionary = reply.get("result", {}).get("project", {})
	r.append(TestResult.new("create_project class heavy_lift_x4 arm_count 6 carries a fitted harness", bool(reply.get("ok", false)) and ((proj_dict.get("decisions", {}) as Dictionary).get("harness", {}) as Dictionary).has("capacitor_id"), str(reply.get("error", proj_dict.keys()))))
	return r


# ---------------------------------------------------------------------------
# #6 the FC share of the electronics budget is the class's, not a fixed 8 g. Mutation: make fc_budget_g() return
# FC_BUDGET_MASS_G and the heavy classes say "Cube Orange is 76 g against 8 g" again.
# ---------------------------------------------------------------------------

static func _budget_warning(b: Build) -> Dictionary:
	for w in b.warnings():
		if w.id == &"fc_mass_budget":
			return w.values
	return {}


static func _fc_budget() -> Array:
	var r: Array = []
	_fresh("budget")
	var catalog := PartsCatalog.load_default()
	var cube := catalog.get_part("fc_heavy_cube_orange")
	var cube_g := float(cube["mass_g"])
	for id in ["heavy_lift_x4", "heavy_lift_x8"]:
		var b := DroneClass.starting_project(id, "b").to_build(catalog)
		r.append(TestResult.new("%s seeds the Cube Orange (%.0f g) and says nothing about the electronics budget" % [id, cube_g],
			float(b.fc["mass_g"]) == cube_g and _budget_warning(b).is_empty(), str(_budget_warning(b))))
		# A board heavier than the class's own is still described, against the class's figure (the Cube's catalogue mass).
		b.fc = b.fc.duplicate(true)
		b.fc["mass_g"] = cube_g + 30.0
		var over := _budget_warning(b)
		r.append(TestResult.new("%s: a board 30 g over the class's own is described as 30 g over a %.0f g share" % [id, cube_g],
			not over.is_empty() and is_equal_approx(float(over["excess_g"]), 30.0) and is_equal_approx(float(over["budget_mass_g"]), cube_g), str(over)))
	# A 5 inch with the same Cube still warns against the 5 inch 8 g (the budget follows the class, it is not removed).
	var small := DroneClass.starting_project("five_inch", "s")
	small.parts["flight_controller"] = "fc_heavy_cube_orange"
	var sb := small.to_build(catalog)
	var sw := _budget_warning(sb)
	r.append(TestResult.new("a 5 inch carrying the Cube is still %.0f g over the 8 g share" % (cube_g - 8.0), not sw.is_empty() and is_equal_approx(float(sw["budget_mass_g"]), 8.0), str(sw)))
	# The aircraft's mass is not touched: the heavy seed weighs what it did (carve and lump both grow).
	return r


# ---------------------------------------------------------------------------
# #8 the frame's first bending mode is shown only when computed. FRAME-100 A2 replaced the 400 mm scaling-law range with "not computed:
# <reason>" (a plate frame whose arm width is unpublished) — still no Hz figure for the heavy plate frames, now saying why.
# Mutation: let for_build fall back to resonance_hz_for and the heavy classes show "~3 Hz" again.
# ---------------------------------------------------------------------------

static func _ids_of(b: Build) -> Array:
	var ids: Array = []
	for w in b.warnings():
		ids.append(String(w.id))
	return ids


static func _frame_mode_range() -> Array:
	var r: Array = []
	_fresh("range")
	var catalog := PartsCatalog.load_default()
	for id in ["heavy_lift_x4", "heavy_lift_x8"]:
		# On the class's plate-arm frame: its tube arms (F5) have a real mode.
		var project := DroneClass.starting_project(id, "r")
		project.parts["frame"] = String(DroneClass.by_id(id)["plate_frame"])
		var b := project.to_build(catalog)
		var ids := _ids_of(b)
		r.append(TestResult.new("%s (600 mm arm): says the mode is not computed, shows no first-mode frequency" % id,
			ids.has("frame_mode_not_computed") and not ids.has("frame_resonance") and not ids.has("hover_on_resonance"), str(ids)))
		var text := ""
		for w in b.warnings():
			if w.id == &"frame_mode_not_computed":
				text = String(w.message)
		r.append(TestResult.new("%s: the message carries no Hz figure and says why" % id, text != "" and not (" Hz" in text) and "not computed" in text and "not published" in text, text))
		var page := str(SectionRows.page_numbers(&"arms", b))
		r.append(TestResult.new("%s: the Arms page row reads not computed, not a number" % id,
			"not computed" in page and not ("Hz" in page), page))
	# The 5 inch is unchanged.
	var small := DroneClass.starting_project("five_inch", "s").to_build(catalog)
	var small_ids := _ids_of(small)
	r.append(TestResult.new("5 inch still shows its first mode (~Hz) and no range warning", small_ids.has("frame_resonance") and not small_ids.has("frame_resonance_range")
		and "~" in str(SectionRows.page_numbers(&"arms", small)) and "Hz" in str(SectionRows.page_numbers(&"arms", small)), str(small_ids)))
	# FRAME-100: there is no 400 mm edge for a computed arm (that edge belonged to the scaling law); the mode follows the section.
	var edge := DroneClass.starting_project("five_inch", "e").to_build(catalog)
	# A frame that ships a drawing flies the drawing's own arm (its length is the drawing's, not a number a test can set), so the
	# length sweep is on a twin with no drawing, whose arm IS its published section at the length asked.
	edge.frame = edge.frame.duplicate(true)
	edge.frame["part_id"] = "frame_5in_freestyle_undrawn"
	edge.arm_m = 0.400
	var at_edge := VibrationModel.for_build(edge)
	edge.arm_m = 0.401
	var past_edge := VibrationModel.for_build(edge)
	r.append(TestResult.new("a computed plate arm has a mode at 400 and 401 mm alike, longer arm lower (no scaling-law edge)",
		at_edge.mode_computed and past_edge.mode_computed and past_edge.resonance_hz < at_edge.resonance_hz, "%s %s" % [at_edge.resonance_hz, past_edge.resonance_hz]))
	# A recorded log's header must not mark a spectrum with an out-of-range prediction.
	var analysis := FlightAnalysis.new()
	analysis._take_spectrum({}, {"vibration_model": {"resonance_hz": 2.8, "in_model_range": false}})
	r.append(TestResult.new("a log whose model was out of range marks no modelled resonance on the spectrum", analysis.modelled_resonance_hz == 0.0, str(analysis.modelled_resonance_hz)))
	return r
