class_name TestLimitsB5Creators
extends RefCounted
## LIMITS_AUDIT batch 5, the creators (policy: any part, any value; warn, never clamp or refuse). A capacitor, a soft
## mount, a strap and a plug are entered through their REAL forms (typed boxes, the real Save button), saved, fitted
## on a heavy-lift X8 and read back through the build. A typed chemistry is entered in the pack designer and a typed
## test prop on a custom motor. Every expected figure is written HERE from the numbers typed (the Gent law, the
## cells x volts rule, grams x count), not read back from the code under test. Each check fails on main: the form
## classes and stores do not exist there.

const SCRATCH := "user://test_limits_b5c_parts.json"
const CHARGE := "user://test_limits_b5c_charge.json"
const FULL_V := {"LiPo": 4.2, "LiPo HV": 4.35, "Li-ion": 4.2, "LiFePO4": 3.65}


static func _t(name: String, ok: bool, detail := "") -> TestResult:
	return TestResult.new(name, ok, detail)


static func _near(a: float, b: float, rel := 1e-6) -> bool:
	return absf(a - b) <= rel * maxf(1e-9, maxf(absf(a), absf(b)))


static func _type(box: SpinBox, text: String) -> void:
	box.get_line_edit().text = text
	box.apply()


static func _wipe() -> void:
	for p in [SCRATCH, CHARGE]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


static func _warn(w: Array, id: StringName) -> BuildWarning:
	for e in w:
		if (e as BuildWarning).id == id:
			return e
	return null


## Opens the Design Space form for `category`, fills the boxes with `fill`, presses the form's own Save button.
## Returns {form, id, problems}.
static func _enter(ds: DesignSpace, category: String, fill: Callable) -> Dictionary:
	var ok := ds.open_custom_part_form(category)
	var form := ds.custom_form as CustomFormBase
	var res := {"form": form, "id": "", "opened": ok}
	if form == null:
		return res
	form.part_saved.connect(func(pid: String): res["id"] = pid)
	fill.call(form)
	form.get_ok_button().pressed.emit()
	res["problems"] = form.problems()
	return res


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	await tree.process_frame
	_wipe()
	var ds := DesignSpace.new(DesignSession.default_for_class("heavy_lift_x8"), PartsCatalog.load_default())
	ds.size = Vector2(1280, 720)
	ds.custom_parts_path = SCRATCH
	ds.pack_charge_path = CHARGE
	tree.root.add_child(ds)
	out.append_array(_capacitor(ds))
	out.append_array(_connector(ds))
	out.append_array(_strap(ds))
	out.append_array(_mount(ds))
	out.append_array(_inspector(ds, tree))
	out.append_array(_typed_test_prop(ds))
	out.append_array(_chemistry(ds, tree))
	ds.queue_free()
	_wipe()
	return out


static func _fresh_build(ds: DesignSpace) -> Build:
	return ds.session.build(ds._catalog)


# ---------------------------------------------------------------------------
# Capacitor
# ---------------------------------------------------------------------------

static func _capacitor(ds: DesignSpace) -> Array:
	var out: Array = []
	var b0 := _fresh_build(ds)
	# The can the baseline build actually carries: a heavy class seeds its fitted harness (HarnessFit, 63 V), not the table default.
	var default_cap := b0.harness.capacitor_row(b0)
	var auw0 := b0.all_up_weight_g()

	# A refused form first: zero capacitance is no capacitor, and nothing is saved.
	var bad := _enter(ds, "capacitor", func(f: CustomCapacitorDialog) -> void:
		f.name_edit.text = "Zero cap"
		_type(f.uf_box, "0")
		_type(f.volt_box, "35")
		_type(f.mass_box, "3"))
	out.append(_t("capacitor form: opens from the Design Space", bool(bad["opened"]) and bad["form"] != null))
	out.append(_t("capacitor form: 0 uF is refused with a reason and saves nothing",
		String(bad["id"]) == "" and String(" ".join(bad["problems"])).contains("capacitance_uf") and CustomCapacitors.load_from(SCRATCH).records().is_empty()))

	var typed: Dictionary = _enter(ds, "capacitor", func(f: CustomCapacitorDialog) -> void:
		f.name_edit.text = "Test 4700uF 10V"
		_type(f.uf_box, "4700")
		_type(f.volt_box, "10")
		_type(f.mass_box, "120")
		_type(f.esr_box, "30")
		_type(f.diameter_box, "25")
		_type(f.height_box, "60"))
	var id := String(typed["id"])
	out.append(_t("capacitor form: 4700 uF, 10 V, 120 g are kept (every box past its usual range)", id != "" and (typed["problems"] as Array).is_empty(), str(typed["problems"])))
	var frm: CustomCapacitorDialog = typed["form"]
	out.append(_t("capacitor form: the boxes that passed the usual range are amber",
		SoftRange.is_unusual(frm.uf_box) and SoftRange.is_unusual(frm.mass_box) and not SoftRange.is_unusual(frm.volt_box)))
	var rec := CustomCapacitors.load_from(SCRATCH).get_record(id)
	var sp: Dictionary = rec.get("specs", {})
	out.append(_t("capacitor saved with the typed figures (ESR 30 mOhm is stored as 0.03 ohm)",
		not rec.is_empty() and float(sp.get("capacitance_uf", 0)) == 4700.0 and float(sp.get("voltage_v", 0)) == 10.0
		and float(rec.get("mass_g", 0)) == 120.0 and _near(float(sp.get("esr_ohm", 0)), 0.03) and float(sp.get("diameter_mm", 0)) == 25.0, str(rec)))
	out.append(_t("the Design Space catalogue picks the saved capacitor up", not ds._catalog.get_part(id).is_empty()))

	# Keep the project's fitted wire and plug (a heavy class seeds them): only the capacitor changes.
	var fitted: Dictionary = ds.session.harness_overrides.duplicate(true)
	fitted[Harness.CAPACITOR] = id
	ds.session.set_harness_overrides(fitted)
	var b := _fresh_build(ds)
	var row := b.harness.capacitor_row(b)
	out.append(_t("fitted on the X8: the harness reads 4700 uF / 10 V", float((row.get("specs", {}) as Dictionary).get("capacitance_uf", 0)) == 4700.0 and float((row.get("specs", {}) as Dictionary).get("voltage_v", 0)) == 10.0))
	out.append(_t("fitted on the X8: the capacitor weighs the typed 120 g", _near(b.harness.capacitor_mass_g(b), 120.0)))
	out.append(_t("fitted on the X8: the aircraft is heavier by 120 g less the can it replaces",
		_near(b.all_up_weight_g() - auw0, 120.0 - float(default_cap.get("mass_g", 0.0)), 1e-6), "%s vs %s" % [b.all_up_weight_g() - auw0, 120.0 - float(default_cap.get("mass_g", 0.0))]))
	var cells := int(float((b.battery["specs"] as Dictionary)["cells"]))
	var chem := String((b.battery["specs"] as Dictionary).get("chemistry", "LiPo"))
	var expected_full: float = float(cells) * float(FULL_V[chem])
	var w := _warn(b.warnings(), &"capacitor_voltage")
	out.append(_t("a 10 V can on this pack warns (a warning, the part is fitted) and names the pack's full charge",
		w != null and _near(float(w.values.get("pack_full_v", 0)), expected_full) and float(w.values.get("rated_v", 0)) == 10.0, "%s S %s: %s" % [cells, chem, str(w.values) if w != null else "none"]))
	var fin := true
	for v in [b.thrust_to_weight(), b.all_up_weight_g(), b.hover_throttle(), b.flight_time_min()]:
		fin = fin and is_finite(v)
	out.append(_t("the drone's figures stay finite with the 120 g can", fin))
	ds.session.set_harness_overrides({})
	return out


# ---------------------------------------------------------------------------
# Connector (plug)
# ---------------------------------------------------------------------------

static func _connector(ds: DesignSpace) -> Array:
	var out: Array = []
	var b0 := _fresh_build(ds)
	var family := HarnessChecks.pack_connector_family(b0)
	var default_row := b0.harness.connector_row(b0)
	var r0 := HarnessChecks.trunk_resistance_ohm(b0)

	var none: Dictionary = _enter(ds, "connector", func(f: CustomConnectorDialog) -> void:
		f.name_edit.text = "No family plug"
		_type(f.amps_box, "100"))
	out.append(_t("connector form: a plug with no family is refused with a reason", String(none["id"]) == "" and " ".join(none["problems"]).contains("family")))

	var res: Dictionary = _enter(ds, "connector", func(f: CustomConnectorDialog) -> void:
		f.name_edit.text = "Test QS10 plug"
		f.family_edit.text = family
		_type(f.amps_box, "250")
		_type(f.burst_box, "400")
		_type(f.contact_box, "0.2")
		_type(f.mass_box, "30"))
	var id := String(res["id"])
	out.append(_t("connector form: 250 A, 30 g saved", id != "" and (res["problems"] as Array).is_empty(), str(res["problems"])))
	var frm: CustomConnectorDialog = res["form"]
	out.append(_t("connector form: 250 A and 30 g are past the usual range, so those boxes are amber", SoftRange.is_unusual(frm.amps_box) and not SoftRange.is_unusual(frm.burst_box) and not SoftRange.is_unusual(frm.contact_box)))
	var rec := CustomConnectors.load_from(SCRATCH).get_record(id)
	var sp: Dictionary = rec.get("specs", {})
	out.append(_t("connector record: 250 A, burst 400, contact 0.2 mOhm -> 0.0002 ohm, pair 30 g",
		float(sp.get("continuous_a", 0)) == 250.0 and float(sp.get("burst_a", 0)) == 400.0 and _near(float(sp.get("contact_resistance_ohm", 0)), 0.0002) and float(rec.get("mass_g", 0)) == 30.0, str(rec)))

	ds.session.set_harness_overrides({Harness.CONNECTOR: id})
	var b := _fresh_build(ds)
	var row := b.harness.connector_row(b)
	out.append(_t("fitted: the harness reads 250 A", float((row.get("specs", {}) as Dictionary).get("continuous_a", 0)) == 250.0))
	out.append(_t("fitted: half the 30 g pair rides on the aircraft", _near(b.harness.connector_mass_g(b), 15.0)))
	var contact0 := float((default_row.get("specs", {}) as Dictionary).get("contact_resistance_ohm", 0.0))
	out.append(_t("fitted: the trunk resistance moves by (0.2 mOhm - default contact) x 2 contacts",
		_near(HarnessChecks.trunk_resistance_ohm(b) - r0, (0.0002 - contact0) * 2.0, 1e-5), "%s vs %s" % [HarnessChecks.trunk_resistance_ohm(b) - r0, (0.0002 - contact0) * 2.0]))
	out.append(_t("a 250 A plug raises no rating warning, and it mates with the pack (same family)", _warn(b.warnings(), &"connector_rating") == null and _warn(b.warnings(), &"connector_mismatch") == null))

	# Under-rated: a 5 A plug on a heavy lift warns (LIMITING), is still fitted.
	var weak: Dictionary = _enter(ds, "connector", func(g: CustomConnectorDialog) -> void:
		g.name_edit.text = "Test tiny plug"
		g.family_edit.text = family
		_type(g.amps_box, "5")
		_type(g.mass_box, "1"))
	ds.session.set_harness_overrides({Harness.CONNECTOR: String(weak["id"])})
	var bw := _fresh_build(ds)
	var rw := _warn(bw.warnings(), &"connector_rating")
	out.append(_t("a 5 A plug on the X8 warns about its rating, and stays fitted",
		rw != null and rw.severity != BuildWarning.Severity.IMPOSSIBLE and float((bw.harness.connector_row(bw).get("specs", {}) as Dictionary).get("continuous_a", 0)) == 5.0))
	ds.session.set_harness_overrides({})
	return out


# ---------------------------------------------------------------------------
# Strap
# ---------------------------------------------------------------------------

static func _strap(ds: DesignSpace) -> Array:
	var out: Array = []
	var b0 := _fresh_build(ds)
	var default_strap := ds._catalog.get_part(String(Harness.defaults(b0)[Harness.STRAP]))
	var res: Dictionary = _enter(ds, "strap", func(f: CustomStrapDialog) -> void:
		f.name_edit.text = "Test 40mm strap"
		_type(f.width_box, "40")
		_type(f.length_box, "600")
		_type(f.mass_box, "12")
		f.material_edit.text = "kevlar"
		)
	var id := String(res["id"])
	out.append(_t("strap form: 40 x 600 mm, 12 g saved (all past the usual range)", id != "" and (res["problems"] as Array).is_empty(), str(res["problems"])))
	var frm: CustomStrapDialog = res["form"]
	out.append(_t("strap form: width, length and mass boxes are amber", SoftRange.is_unusual(frm.width_box) and SoftRange.is_unusual(frm.length_box) and SoftRange.is_unusual(frm.mass_box)))
	var rec := CustomStraps.load_from(SCRATCH).get_record(id)
	out.append(_t("strap record carries the typed size and mass",
		float((rec.get("specs", {}) as Dictionary).get("width_mm", 0)) == 40.0 and float((rec.get("specs", {}) as Dictionary).get("length_mm", 0)) == 600.0 and float(rec.get("mass_g", 0)) == 12.0))
	var zero: Dictionary = _enter(ds, "strap", func(g: CustomStrapDialog) -> void:
		g.name_edit.text = "Zero strap"
		_type(g.width_box, "0")
		_type(g.length_box, "250")
		_type(g.mass_box, "2"))
	out.append(_t("a strap of 0 mm width is refused with a reason", String(zero["id"]) == "" and " ".join(zero["problems"]).contains("width_mm")))

	ds.session.set_harness_overrides({Harness.STRAP: id, Harness.STRAP_COUNT: 4})
	var b := _fresh_build(ds)
	out.append(_t("4 typed straps weigh 4 x 12 g (the count is not clamped to 2)", _near(b.harness.strap_mass_g(b), 48.0) and b.harness.strap_count(b) == 4, str(b.harness.strap_mass_g(b))))
	var b_def := _fresh_build_default(ds)
	out.append(_t("the aircraft is heavier by 48 g less the default 1 x strap",
		_near(b.all_up_weight_g() - b_def.all_up_weight_g(), 48.0 - float(default_strap.get("mass_g", 0.0)), 1e-6), "%s" % (b.all_up_weight_g() - b_def.all_up_weight_g())))
	ds.session.set_harness_overrides({})
	return out


static func _fresh_build_default(ds: DesignSpace) -> Build:
	var keep := ds.session.harness_overrides.duplicate(true)
	ds.session.set_harness_overrides({})
	var b := _fresh_build(ds)
	ds.session.set_harness_overrides(keep)
	return b


# ---------------------------------------------------------------------------
# Soft mount (grommets): entered from the parts shelf's own tile
# ---------------------------------------------------------------------------

static func _mount(ds: DesignSpace) -> Array:
	var out: Array = []
	out.append(_t("the parts shelf has a New mount tile", PartsShelf.DESIGN_TILES.has("mount") and String(PartsShelf.DESIGN_TILES["mount"][1]) == "New mount"))
	ds.shelf.set_open(true)
	ds.shelf.expanded["mount"] = true
	ds.refresh_shelf()
	var tile := ds.shelf.find_child("AddMount", true, false) as Button
	out.append(_t("an opened Soft mounts group ends in the New mount tile", tile != null))
	if tile != null:
		tile.pressed.emit()
	var form := ds.custom_form as CustomMountDialog
	out.append(_t("the tile opens the mount form", form != null))
	if form == null:
		return out
	var res := {"id": ""}
	form.part_saved.connect(func(pid: String): res["id"] = pid)
	form.name_edit.text = "Test 95A grommets"
	_type(form.shore_box, "95")
	_type(form.mass_box, "0.8")
	form.get_ok_button().pressed.emit()
	var id := String(res["id"])
	out.append(_t("mount form: Shore 95 A (past the usual 90) is kept, and the box is amber", id != "" and SoftRange.is_unusual(form.shore_box), str(form.problems())))
	var rec := CustomMounts.load_from(SCRATCH).get_record(id)
	var sp: Dictionary = rec.get("specs", {})
	# Independent: the typed set mass is honoured through the density: 0.8 g = rho x (4 mm2 x 1 mm x 4 grommets).
	var volume_m3 := 4.0e-6 * 1.0e-3 * 4.0
	out.append(_t("mount record: density makes the set weigh the typed 0.8 g", _near(float(sp.get("density_kg_m3", 0)) * volume_m3, 0.8e-3, 1e-9) and float(sp.get("shore_a", 0)) == 95.0 and float(rec.get("mass_g", 0)) == 0.8, str(sp)))

	var bad := _enter(ds, "mount", func(f: CustomMountDialog) -> void:
		f.name_edit.text = "Rock grommets"
		_type(f.shore_box, "100")
		_type(f.mass_box, "1"))
	out.append(_t("mount form: Shore 100 is refused with the reason that the scale ends there", String(bad["id"]) == "" and " ".join(bad["problems"]).contains("ends at 100")))

	var auw0 := _fresh_build(ds).all_up_weight_g()
	var verdict := ds.choose("mount", id)
	out.append(_t("the X8 takes the typed mount", bool(verdict.get("ok", false)), str(verdict)))
	var b := _fresh_build(ds)
	# Four motors, each carrying the typed 0.8 g set at its own 1 mm pad.
	out.append(_t("the build gains 4 motors x 0.8 g of grommets", _near(b.all_up_weight_g() - auw0, 3.2, 1e-6), str(b.all_up_weight_g() - auw0)))
	# The Gent law written here: E = 0.0981 (56 + 7.62336 S) / (0.137505 (254 - 2.54 S)) MPa.
	var shore := 95.0
	var e_pa := 0.0981 * (56.0 + 7.62336 * shore) / (0.137505 * (254.0 - 2.54 * shore)) * 1.0e6
	var tip_kg := 0.5
	var r := SoftMount.compute(0.001, tip_kg, SoftMount.spec_from_part(b.mount))
	var k_total := e_pa * 4.0e-6 / 0.001 * 4.0
	var f_n := sqrt(k_total / (tip_kg + 0.8e-3)) / TAU
	out.append(_t("the pad's stiffness and natural frequency follow the Gent law for 95 A",
		String(r.get("tier", "")) == "computed" and _near(float(r["stiffness_total_n_per_m"]), k_total, 1e-9) and _near(float(r["f_n_hz"]), f_n, 1e-9) and is_finite(float(r["f_n_hz"])), str(r)))
	var soft := SoftMount.compute(0.001, tip_kg, SoftMount.spec_from_part(ds._catalog.get_part("mount_grommet_60a")))
	out.append(_t("a 95 A pad is stiffer than the 60 A catalogue grommet (higher natural frequency)", float(r["f_n_hz"]) > float(soft["f_n_hz"])))
	return out


# ---------------------------------------------------------------------------
# The harness inspector: a typed capacitor and a typed plug, set in place
# ---------------------------------------------------------------------------

static func _inspector(ds: DesignSpace, tree: SceneTree) -> Array:
	var out: Array = []
	ds.session.set_harness_overrides({})
	var b := _fresh_build(ds)
	var insp := HarnessInspector.new()
	tree.root.add_child(insp)
	var got: Array = []
	insp.value_edited.connect(func(k: String, v: Variant):
		got.append([k, v])
		b.harness.set_value(k, v))
	var asked: Array = []
	insp.new_part_requested.connect(func(c: String): asked.append(c))

	insp.show_capacitor(b)
	out.append(_t("inspector: the capacitor view shows the typed row, pre-filled from the fitted part", insp.cap_typed_row.visible and insp.cap_uf_box.value > 0.0))
	_type(insp.cap_uf_box, "3300")
	_type(insp.cap_v_box, "50")
	_type(insp.cap_g_box, "70")
	out.append(_t("inspector: 70 g is past the usual and turns amber", SoftRange.is_unusual(insp.cap_g_box)))
	insp.cap_apply.pressed.emit()
	var row := b.harness.capacitor_row(b)
	var specs: Dictionary = row.get("specs", {})
	out.append(_t("inspector: Use typed emits capacitor_custom and the harness reads 3300 uF / 50 V / 70 g",
		got.size() > 0 and got[got.size() - 1][0] == Harness.CAPACITOR_CUSTOM and float(specs.get("capacitance_uf", 0)) == 3300.0
		and float(specs.get("voltage_v", 0)) == 50.0 and _near(b.harness.capacitor_mass_g(b), 70.0), str(got)))
	insp.cap_new.pressed.emit()
	out.append(_t("inspector: New part asks for a capacitor form", asked == ["capacitor"], str(asked)))

	# A catalogue pick after a typed part replaces it, and the typed part replaces a pick: one answer per question.
	b.harness.set_value(Harness.CAPACITOR, "cap_470uf_35v")
	out.append(_t("a catalogue pick after the typed capacitor wins", String(b.harness.capacitor_row(b).get("part_id", "")) == "cap_470uf_35v" and not b.harness.has_override(Harness.CAPACITOR_CUSTOM)))
	insp.show_capacitor(b)
	insp.cap_apply.pressed.emit()
	out.append(_t("then the typed capacitor wins again", String(b.harness.capacitor_row(b).get("part_id", "")) == "custom_capacitor" and not b.harness.has_override(Harness.CAPACITOR)))
	b.harness.clear(Harness.CAPACITOR)
	out.append(_t("Default forgets the typed capacitor", not b.harness.has_override(Harness.CAPACITOR_CUSTOM) and String(b.harness.capacitor_row(b).get("part_id", "")) != "custom_capacitor"))

	got.clear()
	insp.show_connector(b)
	out.append(_t("inspector: the plug view shows the typed row with the pack's family filled in", insp.conn_typed_row.visible and insp.conn_family_edit.text == HarnessChecks.pack_connector_family(b)))
	_type(insp.conn_a_box, "180")
	_type(insp.conn_mohm_box, "0.3")
	_type(insp.conn_g_box, "22")
	insp.conn_apply.pressed.emit()
	var crow := b.harness.connector_row(b)
	var cs: Dictionary = crow.get("specs", {})
	out.append(_t("inspector: the harness reads the typed 180 A plug, 0.3 mOhm, half of 22 g aboard",
		got.size() > 0 and got[got.size() - 1][0] == Harness.CONNECTOR_CUSTOM and float(cs.get("continuous_a", 0)) == 180.0
		and _near(float(cs.get("contact_resistance_ohm", 0)), 0.0003) and _near(b.harness.connector_mass_g(b), 11.0), str(crow)))
	out.append(_t("inspector: a typed plug of the pack's family mates with it", _warn(b.warnings(), &"connector_mismatch") == null))
	insp.conn_new.pressed.emit()
	out.append(_t("inspector: New part asks for a connector form", asked.back() == "connector"))
	insp.queue_free()

	var straps := HarnessStraps.new()
	tree.root.add_child(straps)
	var sasked: Array = []
	straps.new_part_requested.connect(func(c: String): sasked.append(c))
	straps.new_strap_button.pressed.emit()
	out.append(_t("straps block: New strap asks for a strap form", sasked == ["strap"]))
	straps.queue_free()
	ds.session.set_harness_overrides({})
	return out


# ---------------------------------------------------------------------------
# A typed test prop on a custom motor
# ---------------------------------------------------------------------------

static func _typed_test_prop(ds: DesignSpace) -> Array:
	var out: Array = []
	var doc := CustomMotors.load_from(SCRATCH)
	var typed := {"diameter_in": 28.0, "pitch_in": 9.2, "blades": 2}
	var rec := CustomMotors.make_record("Test typed-prop motor", 900.0, 81.0, 20.0, 100.0, 14000.0, 60.0, 24, "40x40",
		"", 44.4, "typed for the test", typed)
	out.append(_t("the typed test prop is filed under an id made from its three figures", String((rec["thrust_test"] as Dictionary)["prop_id"]) == "custom_testprop_28_9p2_2", String((rec["thrust_test"] as Dictionary)["prop_id"])))
	var problems := doc.add(rec)
	out.append(_t("a motor with a typed 28 x 9.2 x 2 test prop (no catalogue prop id) is accepted", problems.is_empty(), "; ".join(problems)))
	doc.save(SCRATCH)
	var bad := CustomMotors.make_record("Test bad prop motor", 900.0, 81.0, 20.0, 100.0, 14000.0, 60.0, 24, "40x40", "", 44.4, "x", {"diameter_in": 0.0, "pitch_in": 9.2, "blades": 2})
	var p2 := CustomMotors.load_from(SCRATCH).add(bad)
	out.append(_t("a typed test prop of 0 in diameter is refused with a reason", not p2.is_empty() and "; ".join(p2).contains("diameter_in")))
	var bad_blades := CustomMotors.make_record("Test no blade motor", 900.0, 81.0, 20.0, 100.0, 14000.0, 60.0, 24, "40x40", "", 44.4, "x", {"diameter_in": 20.0, "pitch_in": 9.2, "blades": 0})
	out.append(_t("a typed test prop with 0 blades is refused", not CustomMotors.load_from(SCRATCH).add(bad_blades).is_empty()))

	var reread := CustomMotors.load_from(SCRATCH)
	out.append(_t("the saved motor reloads without a refusal", reread.rejections().is_empty() and not reread.get_record(String(rec["part_id"])).is_empty(), "; ".join(reread.rejections())))
	var catalog := PartsCatalog.load_with_custom(SCRATCH)
	var pid := String((rec["thrust_test"] as Dictionary)["prop_id"])
	var prop := catalog.get_part(pid)
	var ps: Dictionary = prop.get("specs", {})
	out.append(_t("the catalogue resolves the typed test prop as a 28 x 9.2 in, 2-blade propeller",
		not prop.is_empty() and str(prop.get("category", "")) == "propeller" and float(ps.get("diameter_inches", 0)) == 28.0 and float(ps.get("pitch_inches", 0)) == 9.2 and int(ps.get("blades", 0)) == 2))
	var listed := false
	for p in catalog.list_category("propeller"):
		listed = listed or String(p.get("part_id", "")) == pid
	out.append(_t("the hidden test prop is not listed on the propeller shelf", not listed))
	out.append(_t("the motor itself is in the catalogue", not catalog.get_part(String(rec["part_id"])).is_empty()))

	ds.refresh_catalog()
	var verdict := ds.choose("motor", String(rec["part_id"]))
	out.append(_t("the X8 takes the motor", bool(verdict.get("ok", false)), str(verdict)))
	var b := _fresh_build(ds)
	var vals := [b.k_t, b.thrust_to_weight(), b.max_total_thrust_n(), b.hover_throttle()]
	var fin := true
	for v in vals:
		fin = fin and is_finite(v)
	out.append(_t("the build's k_t, thrust and hover throttle are finite and k_t is positive", fin and b.k_t > 0.0, str(vals)))
	# The same motor measured on a smaller typed prop: the fit follows the test prop, so k_t changes.
	var doc2 := CustomMotors.load_from(SCRATCH)
	var rec2 := CustomMotors.make_record("Test typed-prop motor small", 900.0, 81.0, 20.0, 100.0, 14000.0, 60.0, 24, "40x40",
		"", 44.4, "typed for the test", {"diameter_in": 18.0, "pitch_in": 9.2, "blades": 2})
	doc2.add(rec2)
	doc2.save(SCRATCH)
	ds.refresh_catalog()
	ds.choose("motor", String(rec2["part_id"]))
	var b2 := _fresh_build(ds)
	out.append(_t("the build with the second typed-prop motor is finite", is_finite(b2.k_t) and b2.k_t > 0.0))
	# The fit reads the typed test prop: at the rated point k_t x rpm^2 is the table's thrust (14 kgf), for each
	# test prop, and the two props turn at different rpm to give it.
	var cat2 := PartsCatalog.load_with_custom(SCRATCH)
	var fits: Array = []
	for r in [rec, rec2]:
		var fit := Build.fit_rated_point(cat2.get_part(String(r["part_id"])), cat2.get_part(String((r["thrust_test"] as Dictionary)["prop_id"])))
		fits.append(fit)
	var fits_ok := true
	for ft in fits:
		fits_ok = fits_ok and is_finite(float(ft["k_t"])) and float(ft["k_t"]) > 0.0 and is_finite(float(ft["rpm"])) and float(ft["rpm"]) > 0.0
	out.append(_t("the fit on each typed test prop is finite and positive", fits_ok, str(fits)))
	# Dimensional analysis: at similar rpm k_t goes as D^4, so the 28 in prop's k_t is well above the 18 in one's
	# ((28/18)^4 = 5.9; the fits sit at different loaded rpm, so allow a wide band around it).
	var ratio := float(fits[0]["k_t"]) / float(fits[1]["k_t"])
	out.append(_t("28 in vs 18 in test prop: the fitted k_t ratio is within a factor 2 of (28/18)^4 = 5.9", ratio > 5.9 / 2.0 and ratio < 5.9 * 2.0, str(ratio)))
	out.append(_t("the two typed props give different fits (the typed size is really read)", not _near(float(fits[0]["k_t"]), float(fits[1]["k_t"]), 1e-3), "%s vs %s" % [fits[0]["k_t"], fits[1]["k_t"]]))
	# Round trip: a saved typed prop reloads exactly.
	var back := CustomMotors.load_from(SCRATCH).get_record(String(rec["part_id"]))
	out.append(_t("the typed prop survives the save and reload", ((back.get("thrust_test", {}) as Dictionary).get("typed_prop", {}) as Dictionary).get("diameter_in", 0.0) == 28.0))
	return out


# ---------------------------------------------------------------------------
# A typed chemistry in the pack designer
# ---------------------------------------------------------------------------

static func _chemistry(ds: DesignSpace, tree: SceneTree) -> Array:
	var out: Array = []
	var d := PackDesigner.new(ds._catalog, CellLibrary.load_default(), DesignedPacks.load_from(SCRATCH), PackCharge.load_from(CHARGE), null)
	d.store_path = SCRATCH
	d.charge_path = CHARGE
	d.size = Vector2(1280, 720)
	tree.root.add_child(d)
	d.open_new()
	d.set_cell("custom_cell")
	var spins: Dictionary = d._custom_spins
	out.append(_t("pack designer: a custom cell has typed nominal, full and empty volts per cell", spins.has("nominal_v") and spins.has("full_v") and spins.has("empty_v")))
	if not (spins.has("nominal_v") and spins.has("full_v") and spins.has("empty_v")):
		d.queue_free()
		return out
	# A lithium-titanate-like cell: 2.3 nominal, 2.8 full, 1.8 empty. Nothing like LiPo's 3.7 / 4.2 / 3.3.
	_type(spins["nominal_v"], "2.3")
	_type(spins["full_v"], "2.8")
	_type(spins["empty_v"], "1.8")
	d.set_series(6)
	d.set_parallel(5)
	var fig := d.figures()
	out.append(_t("typed chemistry 6S: nominal = 6 x 2.3, full = 6 x 2.8, empty = 6 x 1.8",
		_near(float(fig["nominal_v"]), 13.8) and _near(float(fig["full_v"]), 16.8) and _near(float(fig["empty_v"]), 10.8), "%s %s %s" % [fig["nominal_v"], fig["full_v"], fig["empty_v"]]))
	out.append(_t("the designer says the curve shape is borrowed", d.design.curve_note().contains("curve shape")))
	d.set_custom_field("full_v", 0.0)
	out.append(_t("a full voltage of 0 V is refused and the pack is unchanged", _near(float(d.figures()["full_v"]), 16.8) and d.layout_note.contains("above 0")))
	d.set_pack_name("Test LTO 6S5P")
	var pid := d.save()
	var rec := DesignedPacks.load_from(SCRATCH).get_record(pid)
	var sp: Dictionary = rec.get("specs", {})
	out.append(_t("the saved pack carries the typed nominal V and the typed full / empty volts",
		pid != "" and _near(float(sp.get("nominal_v", 0)), 13.8) and _near(float(sp.get("full_cell_v", 0)), 2.8) and _near(float(sp.get("empty_cell_v", 0)), 1.8), str(sp)))
	d.queue_free()

	ds.refresh_catalog()
	var keep_cap := {Harness.CAPACITOR_CUSTOM: {"capacitance_uf": 1000.0, "voltage_v": 20.0, "mass_g": 5.0}}
	ds.session.set_harness_overrides(keep_cap)
	var verdict := ds.choose("battery", pid)
	out.append(_t("the X8 takes the typed-chemistry pack", bool(verdict.get("ok", false)), str(verdict)))
	var b := _fresh_build(ds)
	out.append(_t("the build's pack voltage is the typed 13.8 V", _near(float((b.battery["specs"] as Dictionary)["nominal_v"]), 13.8)))
	# 6S x 2.8 V = 16.8 V: a 20 V can is fine here. On LiPo's table (6 x 4.2 = 25.2 V) it would warn.
	out.append(_t("a 20 V capacitor on the 16.8 V pack raises no voltage warning (the typed full voltage is used)", _warn(b.warnings(), &"capacitor_voltage") == null))
	ds.session.set_harness_overrides({Harness.CAPACITOR_CUSTOM: {"capacitance_uf": 1000.0, "voltage_v": 15.0, "mass_g": 5.0}})
	var b15 := _fresh_build(ds)
	var w := _warn(b15.warnings(), &"capacitor_voltage")
	out.append(_t("a 15 V capacitor warns, naming the typed 16.8 V full charge", w != null and _near(float(w.values.get("pack_full_v", 0)), 16.8), str(str(w.values) if w != null else "none")))
	var model := b.battery_model()
	var fin := is_finite(model.resting_voltage_v()) and is_finite(model.voltage_live(40.0)) and is_finite(float(b.thrust_to_weight()))
	out.append(_t("the battery model on the typed pack is finite", fin))
	ds.session.set_harness_overrides({})
	return out
