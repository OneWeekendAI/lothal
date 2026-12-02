class_name TestLimitsB2
extends RefCounted
## LIMITS_AUDIT batch 2 (policy: any part, any value; warn, never clamp or refuse). Out-of-old-range numbers go in
## through the real controls (SpinBox/DsStepper line edits typed and submitted, dialog set_fields on the real boxes),
## and each is checked to be KEPT, SAVED where it is saved, and WARNED about (amber cue + tooltip, or a build warning).
## Each check fails on main (see the batch-2 commit message).


## Types `text` into a SpinBox exactly as a builder does: into its line edit, then Enter.
static func _type(box: SpinBox, text: String) -> void:
	var edit := box.get_line_edit()
	edit.text = text
	box.apply()


static func _t(name: String, ok: bool, detail := "") -> TestResult:
	return TestResult.new(name, ok, detail)


static func _wipe(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func _stash(path: String) -> String:
	var previous := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	_wipe(path)
	return previous


static func _unstash(path: String, previous: String) -> void:
	_wipe(path)
	if previous != "":
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(previous)
		f.close()


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	await tree.process_frame
	out.append_array(_dialogs())
	out.append_array(_panels())
	out.append_array(await _payload(tree))
	out.append_array(_severities())
	return out


static func _dialogs() -> Array:
	var out: Array = []

	# Frame: 9700 g (the heavy frame), a 1500 mm arm, a 45" prop.
	var prev_f := _stash(CustomFrames.SAVE_PATH)
	var fd := CustomFrameDialog.new()
	fd.set_fields("Heavy 9700", 9700.0, 1500.0, 45.0, "40x40", "60x60", "carbon fibre", "my scale")
	out.append(_t("frame dialog keeps 9700 g / 1500 mm / 45 in in its boxes",
		fd._mass.value == 9700.0 and fd._arm.value == 1500.0 and fd._prop.value == 45.0,
		"%s %s %s" % [fd._mass.value, fd._arm.value, fd._prop.value]))
	out.append(_t("frame dialog: 9700 g turns the mass box amber with a note",
		SoftRange.is_unusual(fd._mass) and SoftRange.note(fd._mass) != "" and fd._mass.tooltip_text.contains("usual"), fd._mass.tooltip_text))
	_type(fd._mass, "12000")
	out.append(_t("frame dialog: typing 12000 into the mass box keeps 12000", fd._mass.value == 12000.0, str(fd._mass.value)))
	_type(fd._mass, "9700")
	var refused := fd.submit()
	var rec := CustomFrames.load_from(CustomFrames.SAVE_PATH).get_frame("custom_heavy_9700")
	out.append(_t("frame dialog saves 9700 g / 1500 mm", refused.is_empty() and not rec.is_empty()
		and absf(float(rec.get("mass_g", rec["specs"].get("mass_g", 0.0))) - 9700.0) < 0.01 and absf(float(rec["specs"].get("arm_mm", 0.0)) - 1500.0) < 0.01,
		"%s %s" % [refused, rec.get("specs", {})]))
	fd.free()
	_unstash(CustomFrames.SAVE_PATH, prev_f)

	# ESC: 12 channels, 800 A, 400 g board.
	var prev_e := _stash(CustomEscs.SAVE_PATH)
	var ed := CustomEscDialog.new()
	ed.set_fields("Octo 12ch", 800.0, 900.0, 12, 400.0, "30.5x30.5", CustomEscDialog.CELL_RANGES[0],
		CustomEscDialog.PROTOCOLS[0], "datasheet")
	out.append(_t("ESC dialog keeps 12 channels, 800 A, 400 g",
		ed._channels.value == 12.0 and ed._continuous.value == 800.0 and ed._mass.value == 400.0,
		"%s %s %s" % [ed._channels.value, ed._continuous.value, ed._mass.value]))
	out.append(_t("ESC dialog: 12 channels is flagged amber with a note", SoftRange.is_unusual(ed._channels), ed._channels.tooltip_text))
	out.append(_t("ESC dialog: the implied line reads 12 channels", ed.implied_text().contains("12"), ed.implied_text()))
	var er := ed.submit()
	var saved := CustomEscs.load_from(CustomEscs.SAVE_PATH).escs()
	var ok_saved := false
	for r in saved:
		var s: Dictionary = (r as Dictionary).get("specs", {})
		if int(s.get("channels", 0)) == 12:
			ok_saved = true
	out.append(_t("ESC dialog saves a 12-channel board", er.is_empty() and ok_saved, "%s %s" % [er, saved.size()]))
	ed.free()
	_unstash(CustomEscs.SAVE_PATH, prev_e)

	# Propeller, component, guard, FC: values kept.
	var pd := CustomPropellerDialog.new()
	pd.store_path = "user://test_limits_b2_props.json"
	pd.set_fields("Big prop", 900.0, 55.0, 30.0, 10, "carbon", "test")
	out.append(_t("propeller dialog keeps 55 in, 900 g, 10 blades",
		pd._diameter.value == 55.0 and pd._mass.value == 900.0 and pd._blades.value == 10.0,
		"%s %s %s" % [pd._diameter.value, pd._mass.value, pd._blades.value]))
	pd.free()
	var cd := CustomComponentDialog.new("camera")
	cd.set_fields("Gimbal cam", 1800.0, 500.0, 400.0, 350.0, {}, "test")
	out.append(_t("component dialog keeps 1800 g, 500x400x350 mm",
		cd._mass.value == 1800.0 and cd._length.value == 500.0 and cd._height.value == 350.0
		and SoftRange.is_unusual(cd._mass), "%s %s" % [cd._mass.value, cd._length.value]))
	cd.free()
	var gd := CustomGuardDialog.new()
	gd.set_fields("Steel ring", CustomGuardDialog.KINDS[0], 3.0, 40.0, 150.0, 7800.0, 700.0, "steel", "test")
	out.append(_t("guard dialog keeps wall 40, height 150, density 7800, mount 700",
		gd._wall.value == 40.0 and gd._height.value == 150.0 and gd._density.value == 7800.0 and gd._mount.value == 700.0,
		"%s %s %s %s" % [gd._wall.value, gd._height.value, gd._density.value, gd._mount.value]))
	gd.free()
	var fcd := CustomFcDialog.new()
	fcd.set_fields("Big autopilot", fcd._imus[0], 8000.0, 250.0, "30.5x30.5", "f7", 8000, "test")
	out.append(_t("FC dialog keeps a 250 g board and flags it amber",
		fcd._mass.value == 250.0 and SoftRange.is_unusual(fcd._mass), str(fcd._mass.value)))
	fcd.free()
	return out


static func _panels() -> Array:
	var out: Array = []

	# DsStepper: typed past the usual top is kept when allow_greater, amber note shown.
	var st := DsStepper.new(0.0, 40.0, 0.5)
	st.allow_greater = true
	st.edit.text_submitted.emit("55")
	out.append(_t("DsStepper (open top): typed 55 past 40 is kept", st.value == 55.0 and st.is_unusual() and st.edit.tooltip_text != "",
		"%s %s" % [st.value, st.edit.tooltip_text]))
	st.edit.text_submitted.emit("nan")
	out.append(_t("DsStepper: NaN is refused", is_finite(st.value) and st.value == 55.0, str(st.value)))
	st.edit.text_submitted.emit("-3")
	out.append(_t("DsStepper: below the physical min still holds at the min", st.value == 0.0, str(st.value)))
	st.free()

	# Sim conditions: wind 60 m/s, turbulence 15, wander 90 deg, speed variation 60%.
	var sc := DsSimConditions.new(Node.new())
	sc.wind_speed_field.edit.text_submitted.emit("60")
	sc.gust_field.edit.text_submitted.emit("15")
	sc.wander_field.edit.text_submitted.emit("90")
	sc.speed_var_field.edit.text_submitted.emit("60")
	var e := sc.edit()
	out.append(_t("sim conditions keep wind 60, turbulence 15, wander 90, variation 60%",
		e["wind_speed_mps"] == 60.0 and e["gustiness_mps"] == 15.0 and e["dir_sigma_deg"] == 90.0 and absf(e["speed_sigma_frac"] - 0.6) < 1e-6, str(e)))
	out.append(_t("sim conditions: 60 m/s wind shows an amber note", sc.wind_speed_field.is_unusual(), ""))
	sc.free()

	# Harness inspector: a 1500 mm lead.
	var catalog := PartsCatalog.load_default()
	var build := DesignSession.default_for_class("five_inch").build(catalog)
	var hi := HarnessInspector.new()
	hi.show_segment(build, HarnessChecks.segments(build)[0])
	var got: Array = []
	hi.value_edited.connect(func(k: String, v: Variant) -> void: got.append([k, v]))
	_type(hi._length_spin, "1500")
	hi._length_spin.value_changed.emit(hi._length_spin.value)
	out.append(_t("harness inspector: a 1500 mm lead is kept and emitted",
		hi._length_spin.value == 1500.0 and got.size() > 0 and float(got[got.size() - 1][1]) == 1500.0, "%s %s" % [hi._length_spin.value, got]))
	out.append(_t("harness inspector: 1500 mm lead is flagged amber", SoftRange.is_unusual(hi._length_spin), hi._length_spin.tooltip_text))
	hi.free()

	# Straps: 5 straps, 60 g sundries.
	var hs := HarnessStraps.new()
	hs.show_build(build)
	var sgot: Array = []
	hs.value_edited.connect(func(k: String, v: Variant) -> void: sgot.append([k, v]))
	_type(hs._count_spin, "5")
	_type(hs._sundries_spin, "60")
	out.append(_t("harness straps: 5 straps and 60 g sundries are kept",
		hs._count_spin.value == 5.0 and hs._sundries_spin.value == 60.0, "%s %s" % [hs._count_spin.value, hs._sundries_spin.value]))
	var h := Harness.new()
	h.set_value(Harness.STRAP_COUNT, 5)
	out.append(_t("Harness reads 5 straps back as 5", h.strap_count(build) == 5, str(h.strap_count(build))))
	hs.free()

	# Tune panel: P 900.
	var tp := TunePanel.new()
	var tb := DesignSession.default_for_class("five_inch").build(catalog)
	var tune := RateTune.derive(tb)
	tp.render(tb, tune)
	var fields: Dictionary = tp._fields[0]
	_type(fields["p"], "900")
	out.append(_t("tune panel: P 900 is kept (old box top 400) and flagged", fields["p"].value == 900.0 and SoftRange.is_unusual(fields["p"]), str(fields["p"].value)))
	tp.free()

	# Rates: 3000 deg/s.
	var rp := ConfigRatesPanel.new()
	var rgot: Array = []
	rp.max_rate_edited.connect(func(d: float) -> void: rgot.append(d))
	rp.render(tb)
	_type(rp.rate_field(), "3000")
	rp.rate_field().value_changed.emit(rp.rate_field().value)
	out.append(_t("rates panel: 3000 deg/s is kept and emitted",
		rp.rate_field().value == 3000.0 and rgot.size() > 0 and rgot[rgot.size() - 1] == 3000.0, "%s %s" % [rp.rate_field().value, rgot]))
	var cfg := {}
	RateSettings.set_max_rate_deg_s(cfg, 3000.0)
	out.append(_t("RateSettings stores 3000 deg/s", RateSettings.intended_max_rate_deg_s(cfg) == 3000.0, str(cfg)))
	rp.free()

	# Ports: 24.
	var pp := ConfigPortsPanel.new()
	var pgot: Array = []
	pp.uart_count_edited.connect(func(c: int) -> void: pgot.append(c))
	pp.render(tb)
	_type(pp.port_field(), "24")
	pp.port_field().value_changed.emit(pp.port_field().value)
	out.append(_t("ports panel: 24 ports is kept and emitted",
		pp.port_field().value == 24.0 and pgot.size() > 0 and pgot[pgot.size() - 1] == 24, "%s %s" % [pp.port_field().value, pgot]))
	pp.free()

	# Frame controls: a 900 mm arm and a 60 mm motor pattern.
	var fc := FrameControls.new()
	fc.show_document(FrameLayouts.build("quad_x"), 0, 0)
	_type(fc.field_box("arm_length_mm"), "900")
	_type(fc.field_box("motor_pitch_mm"), "60")
	out.append(_t("frame controls keep a 900 mm arm and a 60 mm motor pattern",
		fc.field_box("arm_length_mm").value == 900.0 and fc.field_box("motor_pitch_mm").value == 60.0,
		"%s %s" % [fc.field_box("arm_length_mm").value, fc.field_box("motor_pitch_mm").value]))
	fc.free()
	return out


static func _payload(tree: SceneTree) -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	tree.root.add_child(ds)
	await tree.process_frame
	ds.session.set_payload({"kind": "payload_custom"})
	var panel := PayloadPanel.new(ds)
	tree.root.add_child(panel)
	panel.refresh()
	panel.mass_stepper.edit.text_submitted.emit("40000")
	var saved := ds.session.payload()
	out.append(_t("payload: 40 kg is kept in the box and saved on the design",
		panel.mass_stepper.value == 40000.0 and float(saved.get("mass_g", 0.0)) == 40000.0, "%s %s" % [panel.mass_stepper.value, saved]))
	out.append(_t("payload: 40 kg shows the amber note", panel.mass_stepper.is_unusual() and panel.mass_stepper.edit.tooltip_text != "", ""))
	panel.dim_fields[0].text = "2500"
	panel._on_edit()
	out.append(_t("payload: a 2500 mm length is kept", float(ds.session.payload().get("size_mm", [0])[0]) == 2500.0, str(ds.session.payload())))
	var b := ds.session.build(catalog)
	var ids: Array = []
	if b != null:
		ids = b.warnings().map(func(w): return w.id)
	out.append(_t("payload: a 40 kg load on a 5in says so (lift verdict not empty, build has a warning)",
		b != null and not str(LiftVerdict.of(b).get("text", "")).is_empty() and ids.has(&"cannot_hover"), str(ids)))
	panel.queue_free()
	ds.queue_free()
	return out


static func _severities() -> Array:
	var out: Array = []
	var catalog := TestLimitsB1._catalog_with_13in()
	var s := DesignSession.default_for_class("five_inch")
	s.swap(catalog, "propeller", String(CustomPropellers.id_for("Test 13 inch")))
	var b := s.build(catalog)
	var w: BuildWarning = null
	for x in b.warnings():
		if x.id == &"prop_clearance":
			w = x
	out.append(_t("prop_clearance is LIMITING, not IMPOSSIBLE", w != null and w.severity == BuildWarning.Severity.LIMITING, ("none" if w == null else str(int(w.severity)))))
	var pins := WarningPins.of_build(b)
	var pin_ok := false
	for p in pins:
		if str(p["warning"]) == "prop_clearance":
			pin_ok = String(p["severity"]) == WarningPins.CAUTION
	out.append(_t("the prop_clearance pin is a caution, not blocking", pin_ok, ""))

	var doc := FrameLayouts.build("quad_x")
	for plate in doc.plates:
		if str(plate.get("role", "")) == AirframeDocument.ROLE_ARM:
			plate.erase("root_point")
			break
	var fw := FrameWarnings.of(doc, AirframeProperties.compute(doc, FrameMaterials.load_default()))
	var fw_ok := false
	var impossible := 0
	for x in fw:
		if x.id == &"arm_has_no_centreline":
			fw_ok = x.severity == BuildWarning.Severity.LIMITING
		if x.severity == BuildWarning.Severity.IMPOSSIBLE:
			impossible += 1
	out.append(_t("frame warning arm_has_no_centreline is LIMITING; nothing here is IMPOSSIBLE", fw_ok and impossible == 0, "%d impossible" % impossible))
	var empty := AirframeDocument.new()
	var ew := FrameWarnings.of(empty, AirframeProperties.compute(empty, FrameMaterials.load_default()))
	var has_imp := false
	for x in ew:
		if x.id == &"frame_has_no_plates":
			has_imp = x.severity == BuildWarning.Severity.IMPOSSIBLE
	out.append(_t("a frame with no plates (no mass) stays IMPOSSIBLE", has_imp, ""))
	return out
