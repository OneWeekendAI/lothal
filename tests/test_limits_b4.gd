class_name TestLimitsB4
extends RefCounted
## LIMITS_AUDIT batch 4 (policy: any part, any value; warn, never clamp or refuse): the motor and prop designers.
## A 45x28 mm stator motor and a 40 in, 3-blade prop are built through the designers' own typed boxes, saved,
## put on a build, and every figure is checked against a law written HERE from the data file's coefficients and
## from dimensional analysis (thrust ~ rpm^2 D^4), not read back from the code under test. Each check fails on main.

const SCRATCH := "user://test_limits_b4_parts.json"
const CHARGE := "user://test_limits_b4_charge.json"


static func _t(name: String, ok: bool, detail := "") -> TestResult:
	return TestResult.new(name, ok, detail)


static func _near(a: float, b: float, rel := 1e-6) -> bool:
	return absf(a - b) <= rel * maxf(1e-12, maxf(absf(a), absf(b)))


static func _type(box: SpinBox, text: String) -> void:
	box.get_line_edit().text = text
	box.apply()


static func _wipe() -> void:
	for p in [SCRATCH, CHARGE]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


static func _finite(v: Variant) -> bool:
	return typeof(v) == TYPE_FLOAT and is_finite(float(v))


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	await tree.process_frame
	_wipe()
	out.append_array(_motor_laws())
	out.append_array(_motor_policy())
	out.append_array(_big_prop_bemt())
	var ds := DesignSpace.new(DesignSession.default_for_class("heavy_lift_x8"), PartsCatalog.load_default())
	ds.size = Vector2(1280, 720)
	ds.custom_parts_path = SCRATCH
	ds.pack_charge_path = CHARGE
	tree.root.add_child(ds)
	var ids := _designers(ds, out)
	out.append_array(_prop_physics(ds))
	out.append_array(_on_a_build(ds, ids))
	ds.queue_free()
	_wipe()
	return out


## The coefficients as the data file states them, so the expected figures come from numbers and not from the code.
static func _coef(name: String, heavy := false) -> float:
	var doc := JsonStore.read_document(MotorConfigs.DEFAULT_PATH)
	var src: Dictionary = doc["heavy_coefficients"] if heavy else doc["coefficients"]
	return float(src[name]["value"])


static func _motor_laws() -> Array:
	var out: Array = []
	var cfg := MotorConfigs.load_default()
	var blend := (45.0 - 31.0) / (60.0 - 31.0)
	var vol := PI / 4.0 * 45.0 * 45.0 * 28.0 / 1000.0
	var kv := 500.0
	var rm_c := exp(lerpf(log(_coef("rm_c")), log(_coef("rm_c", true)), blend))
	var per_cm3 := exp(lerpf(log(_coef("mass_per_cm3_g")), log(_coef("mass_per_cm3_g", true)), blend))
	var io_k := exp(lerpf(log(_coef("io_k")), log(_coef("io_k", true)), blend))
	var d := MotorDesign.default_design(cfg)
	out.append(_t("a 45 x 28 stator is accepted", d.set_stator(cfg, 45.0, 28.0) and d.size == "45x28", d.size))
	out.append(_t("any KV (500) is accepted on it", d.set_kv(cfg, kv) and d.kv == kv))
	var f := d.derive(cfg)
	out.append(_t("45 x 28: stator volume is pi/4 D^2 H", _near(float(f["stator_volume_cm3"]), vol)))
	out.append(_t("45 x 28: Rm = blended rm_c / (V^(5/3) KV^2)", _near(float(f["rm_ohm"]), rm_c / (pow(vol, 5.0 / 3.0) * kv * kv)), str(f["rm_ohm"])))
	out.append(_t("45 x 28: mass = base + blended grams per cm3 x V", _near(float(f["mass_g"]), _coef("mass_base_g") + per_cm3 * vol), str(f["mass_g"])))
	out.append(_t("45 x 28: Io = blended io_k x V x KV x Vio / 10000", _near(float(f["io_a"]), io_k * vol * kv * float(f["io_voltage_v"]) / 10000.0), str(f["io_a"])))
	# Scaling laws at one stator.
	d.set_kv(cfg, 1000.0)
	var f2 := d.derive(cfg)
	out.append(_t("doubling KV quarters Rm", _near(float(f2["rm_ohm"]) * 4.0, float(f["rm_ohm"]))))
	out.append(_t("doubling KV doubles Io", _near(float(f2["io_a"]), 2.0 * float(f["io_a"]))))
	out.append(_t("doubling KV leaves the mass alone", _near(float(f2["mass_g"]), float(f["mass_g"]))))
	# Along diameter at a fixed height: heavier, lower Rm, never a jump at either end of the blend.
	var last_mass := 0.0
	var last_rm := INF
	var mono := true
	var detail := ""
	for dia in [12.0, 20.0, 30.0, 31.0, 32.0, 45.0, 59.0, 60.0, 61.0, 81.0, 100.0, 150.0, 220.0]:
		var x := MotorDesign.new()
		x.set_stator(cfg, dia, 20.0)
		x.set_kv(cfg, 200.0)
		var fx := x.derive(cfg)
		if not (_finite(fx["mass_g"]) and _finite(fx["rm_ohm"]) and _finite(fx["io_a"]) and _finite(fx["max_current_a"])):
			mono = false
			detail += " nonfinite@%s" % dia
		if float(fx["mass_g"]) <= last_mass or float(fx["rm_ohm"]) >= last_rm:
			mono = false
			detail += " %s: m %s rm %s" % [dia, fx["mass_g"], fx["rm_ohm"]]
		last_mass = float(fx["mass_g"])
		last_rm = float(fx["rm_ohm"])
	out.append(_t("diameter 12 to 220 mm: mass rises, Rm falls, all finite (no step at 31 or 60 mm)", mono, detail))
	# The grid is exactly as before: 2207 small laws, 8120 heavy laws.
	var g := MotorDesign.new()
	g.set_size(cfg, "2207")
	g.set_kv(cfg, 1960.0)
	var gf := g.derive(cfg)
	var v2207 := PI / 4.0 * 22.0 * 22.0 * 7.0 / 1000.0
	out.append(_t("2207 1960KV still follows the small-quad laws",
		_near(float(gf["rm_ohm"]), _coef("rm_c") / (pow(v2207, 5.0 / 3.0) * 1960.0 * 1960.0)) and _near(float(gf["mass_g"]), _coef("mass_base_g") + _coef("mass_per_cm3_g") * v2207)))
	var h := MotorDesign.new()
	h.set_size(cfg, "8120")
	h.set_kv(cfg, 100.0)
	var v8120 := PI / 4.0 * 81.0 * 81.0 * 20.0 / 1000.0
	out.append(_t("8120 100KV still follows the heavy laws",
		_near(float(h.derive(cfg)["rm_ohm"]), _coef("rm_c", true) / (pow(v8120, 5.0 / 3.0) * 100.0 * 100.0))))
	return out


static func _motor_policy() -> Array:
	var out: Array = []
	var cfg := MotorConfigs.load_default()
	var d := MotorDesign.default_design(cfg)
	out.append(_t("a stator of 0 mm, a negative height and NaN are impossible and refused",
		not d.set_stator(cfg, 0.0, 10.0) and not d.set_stator(cfg, 20.0, -1.0) and not d.set_stator(cfg, NAN, 5.0) and d.size == "2207"))
	out.append(_t("KV 0 and a negative KV are refused, KV 90000 is kept",
		not d.set_kv(cfg, 0.0) and not d.set_kv(cfg, -5.0) and d.set_kv(cfg, 90000.0) and d.kv == 90000.0))
	out.append(_t("a KV the size is not sold in is reported, not refused", not d.kv_is_usual(cfg) and d.warnings(cfg).size() > 0))
	out.append(_t("odd poles and 0 poles are impossible, 20 and 54 poles are kept",
		not d.set_poles(13) and not d.set_poles(0) and d.set_poles(20) and d.config() == "20P" and d.set_poles(54) and d.poles == 54))
	out.append(_t("a shaft of 0 mm is refused, 14 mm is kept", not d.set_shaft(cfg, 0.0) and d.set_shaft(cfg, 14.0) and d.shaft_mm == 14.0))
	out.append(_t("a mount with no number is refused, '35 x 35 mm, M4' is kept and read as 35x35",
		not d.set_mount(cfg, "round") and d.set_mount(cfg, "35 x 35 mm, M4") and MotorDesign.catalog_mount(d.mount) == "35x35"))
	out.append(_t("typed mass, Rm, Io and current past the old OVERRIDE caps are kept",
		d.set_override("mass_g", 12000.0) and d.set_override("rm_ohm", 12.0) and d.set_override("io_a", 120.0) and d.set_override("max_current_a", 900.0)
		and float(d.derive(cfg)["max_current_a"]) == 900.0 and float(d.derive(cfg)["mass_g"]) == 12000.0))
	out.append(_t("a typed figure of -1 or NaN is refused", not d.set_override("mass_g", -1.0) and not d.set_override("io_a", NAN)))
	# Saved designs reopen exactly, off-grid and all.
	var rec := d.to_record(cfg)
	out.append(_t("an off-grid motor's record carries its stator", float(rec["specs"]["stator_diameter_mm"]) == 22.0))
	var d2 := MotorDesign.new()
	d2.set_stator(cfg, 45.5, 28.25)
	d2.set_kv(cfg, 321.0)
	var back := MotorDesign.from_record({"name": "x", "design": {"size": d2.size, "kv": 321.0, "poles": 18, "shaft_mm": 9.0, "mount": "30 x 30 mm, M4", "magnet": "N52"}}, cfg)
	out.append(_t("a typed stator name reopens: 45.5 x 28.25", back.size == d2.size and _near(float(back.derive(cfg)["stator_diameter_mm"]), 45.5) and back.poles == 18, back.size))
	return out


## The blade-element solver on a 30 in prop at 20000 rpm leaves a huge residual (the inflow fixed point swings between
## zero and a large value). It is NOT fixed here: a bisection rescue fixes it, but the heavy-lift x4 and X8 sheets and
## pins were calibrated on the unconverged values and 9 of them move (T:W 2.12 -> 2.42), so that is its own batch.
## What must hold now: the solve never returns NaN or infinity, and the thrust and torque stay positive.
static func _big_prop_bemt() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var prop := catalog.get_part("prop_hobbywing_30x11")
	var doc := PropellerDocument.from_catalog_prop(prop)
	var d_m := doc.diameter_mm * 0.001
	var p_m := doc.pitch_mm * 0.001
	var bad := ""
	for rpm in [900.0, 3000.0, 20000.0]:
		for v in [Vector2(0, 0), Vector2(0, 0.001), Vector2(1, 0), Vector2(5, 2), Vector2(0, 10)]:
			var r: PackedFloat64Array = BemtModel.solve_forward(1.225, d_m, p_m, float(doc.blades), rpm, doc.chord, 5.5, 0.03, 0.02, 1.0, v.x, v.y)
			for i in 4:
				if not is_finite(r[i]):
					bad += " nonfinite[%d]@%s,%s" % [i, rpm, v]
	out.append(_t("30 in prop: hover and forward solves return finite thrust, torque and power (no NaN)", bad == "", bad))
	var hover: PackedFloat64Array = BemtModel.solve(1.225, d_m, p_m, float(doc.blades), 20000.0, doc.chord, 5.5, 0.03, 0.02, 1.0)
	out.append(_t("30 in prop at 20000 rpm: thrust and torque positive", hover[0] > 0.0 and hover[1] > 0.0, str(hover)))
	return out


## The real designer controls: the typed boxes, then Save.
static func _designers(ds: DesignSpace, out: Array) -> Dictionary:
	ds.open_motor_designer()
	var m := ds.motor_designer
	m.open_new()
	_type(m.stator_d_box, "45")
	_type(m.stator_h_box, "28")
	_type(m.kv_spin, "300")
	_type(m.poles_spin, "20")
	_type(m.shaft_spin, "8")
	m.mount_edit.text = "30 x 30 mm, M4"
	m.mount_edit.text_submitted.emit(m.mount_edit.text)
	_type(m.typed_spins["mass_g"], "9000")
	var f := m.figures()
	out.append(_t("motor designer: typed 45 x 28 stator, 300 KV, 20 poles, 8 mm shaft, 30x30 mount are all kept",
		m.design.size == "45x28" and m.design.kv == 300.0 and m.design.poles == 20 and m.design.shaft_mm == 8.0
		and MotorDesign.catalog_mount(m.design.mount) == "30x30" and float(f["stator_diameter_mm"]) == 45.0 and float(f["stator_height_mm"]) == 28.0,
		"%s %s %s %s %s" % [m.design.size, m.design.kv, m.design.poles, m.design.shaft_mm, m.design.mount]))
	out.append(_t("motor designer: 9000 g is kept (past the old 5000 g cap) and the box turns amber", float(f["mass_g"]) == 9000.0 and SoftRange.is_unusual(m.typed_spins["mass_g"])))
	out.append(_t("motor designer: the off-grid note names the stator and the pole count", m.warn_label.visible and m.warn_label.text.contains("45") and m.warn_label.text.contains("20 poles"), m.warn_label.text))
	_type(m.typed_spins["mass_g"], "0")
	m.name_field.text = "Test 4528"
	var mid := m.save()
	var saved := PartsCatalog.load_with_custom(SCRATCH).get_part(mid)
	var sp: Dictionary = saved.get("specs", {})
	out.append(_t("motor saves with its 45 x 28 stator and 300 KV", mid != "" and not saved.is_empty() and float(sp.get("stator_diameter_mm", 0.0)) == 45.0
		and float(sp.get("stator_height_mm", 0.0)) == 28.0 and float(sp.get("kv", 0.0)) == 300.0 and str(saved.get("mount_pattern", "")) == "30x30", str(sp)))
	out.append(_t("the saved motor's mass is the model's, finite", _finite(saved.get("mass_g", NAN)) and float(saved["mass_g"]) > 100.0 and float(saved["mass_g"]) < 2000.0, str(saved.get("mass_g"))))

	ds.open_prop_designer()
	var p := ds.prop_designer
	_type(p.diameter_box, "40")
	_type(p.pitch_box, "14")
	_type(p.blades_box, "3")
	out.append(_t("prop designer: typed 40 in, 14 in pitch, 3 blades are kept (old caps 13 / 12 in)",
		_near(p.doc.diameter_mm, 40.0 * PropellerDocument.INCH_TO_MM) and _near(p.doc.pitch_mm, 14.0 * PropellerDocument.INCH_TO_MM) and p.doc.blades == 3))
	out.append(_t("diameter and pitch boxes turn amber", SoftRange.is_unusual(p.diameter_box) and SoftRange.is_unusual(p.pitch_box)))
	out.append(_t("the assumed hub grew with the prop (not a whoop's boss on a 40 in blade)", p.hub_g > 20.0 and p.hub_assumed, str(p.hub_g)))
	_type(p.blades_box, "9")
	out.append(_t("9 blades are kept; 0 blades are refused and change nothing", p.doc.blades == 9 and (func() -> bool:
		p.set_blades(0)
		return p.doc.blades == 9).call()))
	_type(p.blades_box, "3")
	out.append(_t("a diameter of 0 or NaN is refused", not p.set_diameter_in(0.0) and not p.set_diameter_in(NAN) and _near(p.doc.diameter_mm, 40.0 * PropellerDocument.INCH_TO_MM)))
	p.set_prop_name("Test 40in")
	var pid := p.save()
	var prop := PartsCatalog.load_with_custom(SCRATCH).get_part(pid)
	out.append(_t("the 40 in prop saves", pid != "" and not prop.is_empty() and float(prop.get("specs", {}).get("diameter_inches", 0.0)) == 40.0, str(prop.get("specs", {}))))
	return {"motor": mid, "prop": pid}


## Physics at every size is finite, and bigger moves the way dimensional analysis says.
static func _prop_physics(ds: DesignSpace) -> Array:
	var out: Array = []
	var p := ds.prop_designer
	p.set_blades(3)
	var last_t := 0.0
	var last_m := 0.0
	var ok := true
	var detail := ""
	var thrust := {}
	var mass := {}
	for dia in [0.5, 1.0, 2.5, 5.0, 10.0, 20.0, 40.0, 60.0]:
		p.set_diameter_in(dia)
		p.set_pitch_in(dia * 0.5)
		p.set_rpm(1000.0)
		var f := p.figures()
		var all_finite := true
		for k in ["thrust_g", "power_w", "mass_g", "cg_mm", "inertia_gcm2", "tip_speed_mps", "tip_mach", "blade_pass_hz"]:
			all_finite = all_finite and _finite(f[k])
		if not all_finite or String(f["refusal"]) != "":
			ok = false
			detail += " %s in not finite or refused (%s)" % [dia, f["refusal"]]
		if float(f["thrust_g"]) <= last_t or float(f["mass_g"]) <= last_m:
			ok = false
			detail += " %s in not above the smaller one" % dia
		last_t = float(f["thrust_g"])
		last_m = float(f["mass_g"])
		thrust[dia] = last_t
		mass[dia] = last_m
	out.append(_t("0.5 in to 60 in at the same rpm: every figure finite, thrust and mass strictly rising", ok, detail))
	# Dimensional analysis: T ~ rho n^2 D^4 C_T. At fixed rpm and fixed pitch/D, doubling D is x16 (C_T is dimensionless).
	out.append(_t("thrust at the same rpm goes as D^4 (20 -> 40 in is x16)", _near(float(thrust[40.0]) / float(thrust[20.0]), 16.0, 0.05), str(float(thrust[40.0]) / float(thrust[20.0]))))
	out.append(_t("and 5 -> 10 in is x16 too", _near(float(thrust[10.0]) / float(thrust[5.0]), 16.0, 0.05), str(float(thrust[10.0]) / float(thrust[5.0]))))
	out.append(_t("a 0.5 in prop turns out a thrust above zero and below a gram", float(thrust[0.5]) > 0.0 and float(thrust[0.5]) < 1.0, str(thrust[0.5])))
	# Mass of a solid blade of constant shape scales as D^3.
	out.append(_t("blade mass goes roughly as D^3 (20 -> 40 in x6 to x9, hub included)", float(mass[40.0]) / float(mass[20.0]) > 6.0 and float(mass[40.0]) / float(mass[20.0]) < 9.0, str(float(mass[40.0]) / float(mass[20.0]))))
	# Same rpm: the tip speed is proportional to D, the power at fixed rpm to D^5 (C_P constant).
	p.set_diameter_in(20.0)
	p.set_pitch_in(10.0)
	var f20 := p.figures()
	p.set_diameter_in(40.0)
	p.set_pitch_in(20.0)
	var f40 := p.figures()
	out.append(_t("tip speed at the same rpm doubles with D", _near(float(f40["tip_speed_mps"]) / float(f20["tip_speed_mps"]), 2.0, 1e-3)))
	# x32 is the dimensionless-similarity ratio (constant C_P). The section drag is a function of Reynolds number and the 40 inch blade
	# runs at twice the Re, so its C_P is LOWER and the ratio sits below 32: 28.2 since the heavy-prop turbulent law (bemt.rs
	# TURBULENT_RE, 2026-12-04; it was within 10 percent of 32 before, when only the laminar-regime law existed). So: never above 32
	# (a ratio over 32 would be a Reynolds effect the wrong way round) and within 15 percent of it; D^4 or D^6 scaling (x16, x64) fails both.
	var p_ratio := float(f40["power_w"]) / float(f20["power_w"])
	out.append(_t("power at the same rpm goes as D^5 (x32), less the Reynolds-number fall of C_P: 27.2-32.1", p_ratio < 32.1 and p_ratio > 32.0 * 0.85, str(p_ratio)))
	# Blades: more blades, more thrust and mass, for any count from 1.
	var bt := []
	for b in [1, 2, 3, 6, 12]:
		p.set_blades(b)
		bt.append(float(p.figures()["thrust_g"]))
	var rising := true
	for i in range(1, bt.size()):
		rising = rising and float(bt[i]) > float(bt[i - 1])
	out.append(_t("1, 2, 3, 6, 12 blades: thrust rises with the count", rising and float(bt[0]) > 0.0, str(bt)))
	p.set_blades(3)
	p.set_rpm(900000.0)
	out.append(_t("an rpm of 900000 is kept and its Mach is large but finite", p.rpm == 900000.0 and _finite(p.figures()["tip_mach"]) and float(p.figures()["tip_mach"]) > 1.0, str(p.figures()["tip_mach"])))
	p.set_rpm(1000.0)
	return out


## Put both parts on a heavy-lift build and read the drone's own numbers; then the same with a 0.5 in prop.
static func _on_a_build(ds: DesignSpace, ids: Dictionary) -> Array:
	var out: Array = []
	if String(ids["motor"]) == "" or String(ids["prop"]) == "":
		out.append(_t("both parts saved before the build", false, str(ids)))
		return out
	ds._catalog = PartsCatalog.load_with_custom(SCRATCH)
	var pm := ds.choose("motor", String(ids["motor"]))
	var pp := ds.choose("propeller", String(ids["prop"]))
	out.append(_t("the build takes the 45x28 motor and the 40 in prop (warnings, not refusals)", bool(pm.get("ok", false)) and bool(pp.get("ok", false)), "%s | %s" % [pm.get("reason", ""), pp.get("reason", "")]))
	var b := ds.session.build(ds._catalog)
	var read := {
		"thrust_to_weight": b.thrust_to_weight(), "max_thrust_n": b.max_total_thrust_n(), "hover_throttle": b.hover_throttle(),
		"all_up_g": b.all_up_weight_g(), "k_t": b.k_t,
	}
	var finite := true
	for k in read:
		finite = finite and _finite(read[k])
	out.append(_t("the drone's thrust, hover throttle, mass and k_t are finite with them", finite, str(read)))
	out.append(_t("the build's k_t is positive", float(read["k_t"]) > 0.0))
	# Same motor, small prop: the build's k_t follows the prop (k_t ~ D^4 at the same blade shape).
	var big_kt := float(read["k_t"])
	var small_id := _save_prop(ds, 10.0, 5.0, 3, "Test 10in")
	var tiny_id := _save_prop(ds, 0.5, 0.25, 2, "Test half inch")
	for pair in [[small_id, "10 in"], [tiny_id, "0.5 in"]]:
		ds._catalog = PartsCatalog.load_with_custom(SCRATCH)
		ds.choose("propeller", String(pair[0]))
		var bb := ds.session.build(ds._catalog)
		var vals := [bb.thrust_to_weight(), bb.max_total_thrust_n(), bb.hover_throttle(), bb.k_t, bb.flight_time_min()]
		var fin := true
		for v in vals:
			fin = fin and _finite(v)
		out.append(_t("a %s prop on the same build gives finite figures" % pair[1], fin, str(vals)))
		if pair[1] == "10 in":
			out.append(_t("k_t at the same rpm: the 40 in prop is far above the 10 in one (D^4 is x256 at equal shape)",
				big_kt > 50.0 * bb.k_t, str(big_kt / bb.k_t)))
	return out


static func _save_prop(ds: DesignSpace, dia: float, pitch: float, blades: int, name: String) -> String:
	ds.open_prop_designer()
	var p := ds.prop_designer
	p.set_diameter_in(dia)
	p.set_pitch_in(pitch)
	p.set_blades(blades)
	p.part_id = ""
	p.set_prop_name(name)
	return p.save()
