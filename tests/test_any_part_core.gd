class_name TestAnyPartCore
extends RefCounted
## Any-part core (PARTS_TRACKER.md). The catalogue pin lives here; see the rest of the file.

## RE-PINNED at F10 (2026-12-10): warnings only, for tiny_whoop (new harness_ampacity: 28 AWG motor lead rated 1.4 A now carries
## 1.5 A sustained as forward-flight current rose), sub250_35 (cruise 4.7 -> 4.8 A in the text), cinelifter (30.2 -> 30.3 A).
## RE-PINNED 2026-12-27: warnings only (ids + texts), eight classes. (1) Plate frames: 4239d06 (45 deg weave fix, item 22 part 2)
## gives a stock X frame's arms E(45) = 49 GPa not 70, so the first mode scales by sqrt(49/70) = 0.8367: 5" 208 -> 174 Hz,
## 2.5" 425 -> 356, 3.5" 356 -> 298, 4" 263 -> 220, 6" 199 -> 167, 7" 141 -> 118; crossings and filter passes follow, and the
## 4"/7" now sit below hover (in_motor_band -> hover wording) while the 5" gains hover_on_resonance (152 Hz on 174).
## (2) Heavy Lift X4/X8: 7c06d22 (tube arms bend from where the hub plates let go, free length 468 mm not 600) was never
## re-pinned: root safety factor x 600/468 = 1.282 (23.7 -> 30.3, 13.8 -> 17.7; the hinge's unchanged), tip-mass-led mode
## x 1.282^1.5 = 1.45 (24 -> 35, 17 -> 25 Hz); the X4 gains hover_on_resonance (40 Hz hover on 35 Hz). Mass, COM, inertia,
## hover pins unchanged.
const FIXTURE :="res://tests/fixtures/any_part_catalogue_pin.json"


static func _hex(values: Array) -> String:
	return PackedFloat64Array(values).to_byte_array().hex_encode()


## One class's default build as exact numbers: AUW, COM, inertia diagonal, hover throttle (raw IEEE hex) and every
## warning's id + text. Recorded on main BEFORE the any-part change by tools/any_part_pin_record.gd.
static func snapshot(class_id: String) -> Dictionary:
	var catalog := PartsCatalog.load_default()
	var session := DesignSession.default_for_class(class_id)
	var b := session.build(catalog)
	var mp := b.mass_properties
	var ids: Array = []
	var texts: Array = []
	for w in b.warnings():
		ids.append(String(w.id))
		texts.append(w.message)
	return {
		"auw_g": _hex([b.all_up_weight_g()]),
		"com": _hex([mp.com_m.x, mp.com_m.y, mp.com_m.z]),
		"inertia_diag": _hex([mp.inertia.x.x, mp.inertia.y.y, mp.inertia.z.z]),
		"hover": _hex([b.hover_throttle()]),
		"warning_ids": ids,
		"warning_texts": texts,
	}


const TOL := 1.0e-6

static var _catalog: PartsCatalog


static func _cat() -> PartsCatalog:
	if _catalog == null:
		_catalog = PartsCatalog.load_default()
	return _catalog


## The pins hold raw IEEE bytes recorded on an Apple Silicon Mac. On that machine they are compared byte for
## byte. Anywhere else (x86 Windows or Linux) libm and fused-multiply-add differ in the last bit, so the same
## code lands one ULP away and a byte compare reports a change nobody made. There the doubles are decoded and
## compared to a relative 1e-3 (plus 1e-4 absolute, for values that sit at zero): a real change to the mixer,
## the mass model or the controller moves these numbers by whole percents, far outside that.
## LOTHAL_PIN_TOLERANT=1 forces the tolerant path on a Mac, which is how its ability to fail is checked.
static func _pin_same(now, want) -> bool:
	if now == want:
		return true
	var exact := OS.get_name() == "macOS" and Engine.get_architecture_name() == "arm64" and OS.get_environment("LOTHAL_PIN_TOLERANT") != "1"
	if exact or not (now is String and want is String) or now.length() != want.length() or now.length() % 16 != 0:
		return false
	var a := (now as String).hex_decode().to_float64_array()
	var b := (want as String).hex_decode().to_float64_array()
	if a.size() != b.size():
		return false
	for i in a.size():
		if is_nan(a[i]) != is_nan(b[i]) or absf(a[i] - b[i]) > 1e-3 * maxf(absf(a[i]), absf(b[i])) + 1e-4:
			return false
	return true


static func _session(class_id: String) -> DesignSession:
	return DesignSession.default_for_class(class_id)


static func _classes() -> Array:
	var out: Array = []
	for id in DroneClass.ids():
		if DroneClass.is_available(id):
			out.append(id)
	return out


static func _has_warning(b: Build, id: String) -> bool:
	for w in b.warnings():
		if String(w.id) == id:
			return true
	return false


## A pack of the same cell count as `primary`, a DIFFERENT catalogue entry, for the mismatch-free pair.
static func _other_pack(primary: Dictionary) -> Dictionary:
	for p in _cat().list_category("battery"):
		if String(p["part_id"]) != String(primary["part_id"]) and int(p["specs"]["cells"]) == int(primary["specs"]["cells"]):
			return p
	return {}


## The same aircraft with ONE synthetic pack standing for the pair, specs written out here from the catalogue
## numbers (independent of PackCombine), so the combined-pack physics can be compared like for like.
static func _synthetic_catalog(specs_patch: Dictionary, mass_g: float, base: Dictionary) -> PartsCatalog:
	var c := PartsCatalog.load_default()
	var synth: Dictionary = base.duplicate(true)
	synth["part_id"] = "battery_synth_pair"
	synth["mass_g"] = mass_g
	for k in specs_patch:
		synth["specs"][k] = specs_patch[k]
	c.by_id["battery_synth_pair"] = synth
	return c


static func run() -> Array:
	var results: Array = []
	results.append_array(_pin_cases())
	results.append_array(_second_battery_cases())
	results.append_array(_remove_camera_cases())
	results.append_array(_absent_cases())
	results.append_array(_missing_key_cases())
	results.append_array(_any_instance_cases())
	results.append_array(_series_cases())
	results.append_array(_slot_key_cases())
	results.append_array(_generated_cases())
	return results


## A part list with no KEY for a category reads as that part taken off, exactly as an empty id does.
static func _missing_key_cases() -> Array:
	var r: Array = []
	var catalog := PartsCatalog.load_default()
	for category in ["motor", "propeller", "battery", "esc", "flight_controller"]:
		var emptied := DroneClass.starting_project("five_inch", "t")
		emptied.parts[category] = ""
		var erased := DroneClass.starting_project("five_inch", "t")
		erased.parts.erase(category)
		var want := emptied.to_build(catalog)
		var got := erased.to_build(catalog)
		r.append(TestResult.new("no %s key in the parts builds as a drone with the %s taken off" % [category, category],
			want != null and got != null and got.all_up_weight_g() == want.all_up_weight_g(),
			"got %s, want %s" % [str(got.all_up_weight_g()) if got != null else "null", str(want.all_up_weight_g()) if want != null else "null"]))
	return r


# ---------------------------------------------------------------------------
# (a) the catalogue pin: every class default build, bit for bit, as recorded on main before any-part
# ---------------------------------------------------------------------------

static func _pin_cases() -> Array:
	var out: Array = []
	var f := FileAccess.open(FIXTURE, FileAccess.READ)
	if f == null:
		return [TestResult.new("pin: fixture exists", false, FIXTURE)]
	var pin: Dictionary = JSON.parse_string(f.get_as_text())
	for id in _classes():
		if not pin.has(id):
			out.append(TestResult.new("pin: %s is in the fixture" % id, false, "class missing: re-record"))
			continue
		var now := snapshot(id)
		var want: Dictionary = pin[id]
		for key in ["auw_g", "com", "inertia_diag", "hover", "warning_ids", "warning_texts"]:
			var same: bool = _pin_same(now[key], want[key]) if key in ["auw_g", "com", "inertia_diag", "hover"] else now[key] == want[key]
			out.append(TestResult.new("pin: %s %s unchanged" % [id, key], same,
				"" if same else "now %s, pinned %s" % [str(now[key]).left(120), str(want[key]).left(120)]))
	return out


# ---------------------------------------------------------------------------
# (b) a second battery, PARALLEL: expected figures worked out here from the catalogue numbers
# ---------------------------------------------------------------------------

## Any fitted instance of a required category counts as fitted: primary battery off, battery#2 on, the drone
## flies, and `flight_state` agrees with `Build.can_hover`.
static func _any_instance_cases() -> Array:
	var out: Array = []
	var catalog := _cat()
	var s := _session("five_inch")
	var pack := String(s.selection["battery"])
	out.append(TestResult.new("any instance: primary battery removed", bool(s.remove("battery")["ok"]), ""))
	var none := s.flight_state(catalog)
	out.append(TestResult.new("any instance: no battery at all -> flies=false, missing battery", not none["flies"] and none["missing"] == ["battery"], str(none)))
	s.add_slot("battery#2", pack)
	var fs := s.flight_state(catalog)
	var b := s.build(catalog)
	out.append(TestResult.new("any instance: battery#2 alone -> can_hover", b != null and b.can_hover(), ""))
	out.append(TestResult.new("any instance: battery#2 alone -> flies, nothing missing", bool(fs["flies"]) and (fs["missing"] as Array).is_empty() and String(fs["line"]) == "", str(fs)))
	out.append(TestResult.new("any instance: flies and can_hover agree", b != null and bool(fs["flies"]) == b.can_hover(), ""))
	# The same rule for every required category, at the selection level.
	for cat in ["motor", "propeller", "battery", "esc", "flight_controller"]:
		var t := _session("five_inch")
		var id := String(t.selection[cat])
		t.selection[cat] = ""
		t.selection[cat + "#2"] = id
		out.append(TestResult.new("any instance: %s#2 alone is not missing" % cat, not PartSnap.missing_required(t, catalog).has(cat), str(PartSnap.missing_required(t, catalog))))
		t.selection.erase(cat + "#2")
		out.append(TestResult.new("any instance: %s with nothing fitted is missing" % cat, PartSnap.missing_required(t, catalog) == [cat], ""))
	return out


static func _second_battery_cases() -> Array:
	var out: Array = []
	var catalog := _cat()
	var s := _session("five_inch")
	var base := s.build(catalog)
	var p1: Dictionary = base.battery.duplicate(true)
	var p2 := _other_pack(p1)
	out.append(TestResult.new("2nd battery: a same-cell second pack exists in the catalogue", not p2.is_empty(), String(p1["part_id"])))
	if p2.is_empty():
		return out
	var verdict := PartEdit.add(s, catalog, "battery", String(p2["part_id"]))
	out.append(TestResult.new("2nd battery: add goes to slot battery#2", verdict["ok"] and verdict["slot"] == "battery#2", str(verdict["slot"])))
	var two := s.build(catalog)
	# Expected, from the catalogue (parallel): masses and capacities add, resistances combine as 1/(1/r1 + 1/r2),
	# max discharge adds (mah * C summed).
	var m1 := float(p1["mass_g"])
	var m2 := float(p2["mass_g"])
	var mah := float(p1["specs"]["mah"]) + float(p2["specs"]["mah"])
	var r := 1.0 / (1.0 / float(p1["specs"]["internal_r_ohm"]) + 1.0 / float(p2["specs"]["internal_r_ohm"]))
	var amps := float(p1["specs"]["mah"]) * float(p1["specs"]["c_rating"]) / 1000.0 + float(p2["specs"]["mah"]) * float(p2["specs"]["c_rating"]) / 1000.0
	out.append(TestResult.new("2nd battery: AUW rises by exactly the second pack's mass",
		absf((two.all_up_weight_g() - base.all_up_weight_g()) - m2) < TOL, "%.9f vs %.9f" % [two.all_up_weight_g() - base.all_up_weight_g(), m2]))
	out.append(TestResult.new("2nd battery: capacity is the sum", absf(float(two.battery["specs"]["mah"]) - mah) < TOL, str(two.battery["specs"]["mah"])))
	out.append(TestResult.new("2nd battery: pack mass is the sum", absf(two.battery_mass_g() - (m1 + m2)) < TOL, str(two.battery_mass_g())))
	out.append(TestResult.new("2nd battery: internal resistance is the parallel combination", absf(float(two.battery["specs"]["internal_r_ohm"]) - r) < 1e-12, str(two.battery["specs"]["internal_r_ohm"])))
	out.append(TestResult.new("2nd battery: max continuous discharge adds", absf(two.pack_max_amps() - amps) < 1e-9, "%f vs %f" % [two.pack_max_amps(), amps]))
	out.append(TestResult.new("2nd battery: cells and voltage unchanged", int(two.battery["specs"]["cells"]) == int(p1["specs"]["cells"])
		and float(two.battery["specs"]["nominal_v"]) == float(p1["specs"]["nominal_v"]), ""))
	var names: Array = []
	for pm in two.mass_parts():
		names.append(pm.label if "label" in pm else "")
	out.append(TestResult.new("2nd battery: mass_parts lists each pack as its own entry", names.has("Pack") and names.has("Pack 2"), str(names)))
	# Flight time: the same aircraft flown with ONE synthetic pack carrying the summed numbers must agree.
	var synth_cat := _synthetic_catalog({"mah": mah, "internal_r_ohm": r, "c_rating": amps / (mah / 1000.0)}, m1 + m2, p1)
	var parts := DroneClass.parts_for("five_inch")
	var one_big := Build.from_ids(synth_cat, String(parts["frame"]), String(parts["motor"]), String(parts["propeller"]),
		"battery_synth_pair", String(parts["esc"]), String(parts["flight_controller"]))
	out.append(TestResult.new("2nd battery: flight time equals one pack with the summed numbers",
		absf(two.flight_time_min() - one_big.flight_time_min()) < 1e-6 and two.flight_time_min() > base.flight_time_min(),
		"%f vs %f (single %f)" % [two.flight_time_min(), one_big.flight_time_min(), base.flight_time_min()]))
	# Provenance of the seat: a stacked estimate, never inside the first pack.
	var pm_pos := {}
	for pm in two.mass_parts():
		pm_pos[pm.label] = pm.position_m
	out.append(TestResult.new("2nd battery: the second pack is seated above the first (ESTIMATED stacking)",
		pm_pos.has("Pack 2") and pm_pos["Pack 2"].y > pm_pos["Pack"].y, str(pm_pos.get("Pack 2", ""))))
	# A cell-count mismatch is a WARNING, not a refusal.
	var s3 := _session("five_inch")
	var odd_id := ""
	for p in catalog.list_category("battery"):
		if int(p["specs"]["cells"]) != int(p1["specs"]["cells"]) and float(p["mass_g"]) < 300.0:
			odd_id = String(p["part_id"])
			break
	var mis := PartEdit.add(s3, catalog, "battery", odd_id)
	var mb := s3.build(catalog)
	out.append(TestResult.new("2nd battery: a cell-count mismatch still builds and warns", mis["ok"] and mb != null and _has_warning(mb, "pack_cells_mismatch"), odd_id))
	return out


# ---------------------------------------------------------------------------
# (c) remove the camera
# ---------------------------------------------------------------------------

static func _remove_camera_cases() -> Array:
	var out: Array = []
	var catalog := _cat()
	var s := _session("five_inch")
	var full := s.build(catalog)
	var cam_g := float(full.components["camera"]["mass_g"])
	var cam_pos := full.component_centre_m("camera")
	var verdict := PartEdit.remove(s, catalog, "camera")
	var less := s.build(catalog)
	out.append(TestResult.new("remove camera: ok and slot empty", verdict["ok"] and String(s.selection["camera"]) == "", str(verdict)))
	out.append(TestResult.new("remove camera: AUW falls by exactly the camera's mass",
		absf((full.all_up_weight_g() - less.all_up_weight_g()) - cam_g) < TOL, "%f vs %f" % [full.all_up_weight_g() - less.all_up_weight_g(), cam_g]))
	# COM: (M*com - m*pos) / (M - m), worked from the full build's own COM and the camera's seat.
	var big_m := full.mass_properties.total_mass_kg
	var m := cam_g / 1000.0
	var want_com := (full.mass_properties.com_m * big_m - cam_pos * m) / (big_m - m)
	out.append(TestResult.new("remove camera: COM moves by the derived amount",
		(less.mass_properties.com_m - want_com).length() < 1e-9 and (less.mass_properties.com_m - full.mass_properties.com_m).length() > 1e-7,
		"%s vs %s" % [less.mass_properties.com_m, want_com]))
	out.append(TestResult.new("remove camera: avionics draw falls by the camera's draw", less.avionics_w() < full.avionics_w(), "%f -> %f" % [full.avionics_w(), less.avionics_w()]))
	# Two cameras: mass, COM, inertia and power all count both.
	var s2 := _session("five_inch")
	var one := s2.build(catalog)
	var add := PartEdit.add(s2, catalog, "camera", String(s2.selection["camera"]))
	var pair := s2.build(catalog)
	out.append(TestResult.new("camera#2: slot, mass and avionics draw count the second camera",
		add["slot"] == "camera#2" and absf((pair.all_up_weight_g() - one.all_up_weight_g()) - cam_g) < TOL
		and absf((pair.avionics_w() - one.avionics_w()) - (one.avionics_w() - less.avionics_w())) < 1e-9,
		"%s %f" % [add["slot"], pair.avionics_w() - one.avionics_w()]))
	out.append(TestResult.new("camera#2: inertia and COM both move", (pair.mass_properties.com_m - one.mass_properties.com_m).length() > 1e-7
		and absf(pair.mass_properties.inertia.y.y - one.mass_properties.inertia.y.y) > 1e-12, ""))
	return out


# ---------------------------------------------------------------------------
# (d)(e) absent required parts
# ---------------------------------------------------------------------------

static func _absent_cases() -> Array:
	var out: Array = []
	var catalog := _cat()
	for pair in [["battery", "absent_battery", "no battery"], ["flight_controller", "absent_flight_controller", "no flight controller"],
			["motor", "absent_motor", "no motors"], ["propeller", "absent_propeller", "no props"], ["esc", "absent_esc", "no ESC"]]:
		var cat: String = pair[0]
		var s := _session("five_inch")
		var full := s.build(catalog)
		var verdict := PartEdit.remove(s, catalog, cat)
		var b := s.build(catalog)
		out.append(TestResult.new("absent %s: build is not null" % cat, verdict["ok"] and b != null, str(verdict["reason"])))
		if b == null:
			continue
		out.append(TestResult.new("absent %s: warning %s is raised" % [cat, pair[1]], _has_warning(b, pair[1]), str(b.warnings().size())))
		out.append(TestResult.new("absent %s: the warning rides in the edit result" % cat, str(verdict["warnings"]).contains(pair[1]), ""))
		out.append(TestResult.new("absent %s: cannot fly numbers" % cat,
			b.thrust_to_weight() == 0.0 and not b.can_hover() and b.flight_time_min() == 0.0 and b.top_speed_kmh() == 0.0
			and b.hover_throttle() == 0.0 and b.reachable_thrust_to_weight() == 0.0, ""))
		out.append(TestResult.new("absent %s: mass numbers stay finite and lower" % cat,
			is_finite(b.all_up_weight_g()) and b.all_up_weight_g() < full.all_up_weight_g() and is_finite(b.mass_properties.inertia.x.x), "%f" % b.all_up_weight_g()))
		var fs := s.flight_state(catalog)
		out.append(TestResult.new("absent %s: flight_state says flies=false, missing, and the line" % cat,
			not fs["flies"] and fs["missing"] == [cat] and String(fs["line"]).begins_with(pair[2]) and String(fs["line"]).ends_with("cannot fly"), str(fs)))
		out.append(TestResult.new("absent %s: build_drone_core refuses (null)" % cat, b.build_drone_core() == null, ""))
		# Putting it back restores the original aircraft exactly.
		PartEdit.add(s, catalog, cat, String(full._part_ids["fc" if cat == "flight_controller" else cat]))
		out.append(TestResult.new("absent %s: refitting restores the AUW exactly" % cat, absf(s.build(catalog).all_up_weight_g() - full.all_up_weight_g()) < 1e-9, ""))
	# Public numeric API never crashes on a stripped aircraft (everything off at once).
	var s2 := _session("five_inch")
	for cat in ["motor", "propeller", "battery", "esc", "flight_controller"]:
		PartEdit.remove(s2, catalog, cat)
	var bare := s2.build(catalog)
	var safe: bool = bare != null and is_finite(bare.all_up_weight_g()) and bare.warnings().size() >= 5 and bare.mass_properties != null
	out.append(TestResult.new("absent all five: still builds, five absent warnings", safe, ""))
	var ids := []
	if bare != null:
		for w in bare.warnings():
			ids.append(String(w.id))
	out.append(TestResult.new("absent all five: each absent id once", ids.count("absent_motor") == 1 and ids.count("absent_propeller") == 1
		and ids.count("absent_battery") == 1 and ids.count("absent_esc") == 1 and ids.count("absent_flight_controller") == 1, str(ids)))
	return out


# ---------------------------------------------------------------------------
# (f) series wiring
# ---------------------------------------------------------------------------

static func _series_cases() -> Array:
	var out: Array = []
	var catalog := _cat()
	var s := _session("five_inch")
	var p1: Dictionary = s.build(catalog).battery.duplicate(true)
	var p2 := _other_pack(p1)
	PartEdit.add(s, catalog, "battery", String(p2["part_id"]))
	s.set_config({PackCombine.WIRING_KEY: "series"})
	var b := s.build(catalog)
	var n1 := int(p1["specs"]["cells"])
	var mah := minf(float(p1["specs"]["mah"]), float(p2["specs"]["mah"]))
	var amps := minf(float(p1["specs"]["mah"]) * float(p1["specs"]["c_rating"]), float(p2["specs"]["mah"]) * float(p2["specs"]["c_rating"])) / 1000.0
	out.append(TestResult.new("series: cells and nominal voltage add", int(b.battery["specs"]["cells"]) == 2 * n1
		and absf(float(b.battery["specs"]["nominal_v"]) - (float(p1["specs"]["nominal_v"]) + float(p2["specs"]["nominal_v"]))) < 1e-12, str(b.battery["specs"]["cells"])))
	out.append(TestResult.new("series: capacity is the smaller pack's", absf(float(b.battery["specs"]["mah"]) - mah) < 1e-9, str(b.battery["specs"]["mah"])))
	out.append(TestResult.new("series: resistances add", absf(float(b.battery["specs"]["internal_r_ohm"]) - (float(p1["specs"]["internal_r_ohm"]) + float(p2["specs"]["internal_r_ohm"]))) < 1e-12, ""))
	out.append(TestResult.new("series: max discharge is the weaker pack's", absf(b.pack_max_amps() - amps) < 1e-9, "%f vs %f" % [b.pack_max_amps(), amps]))
	out.append(TestResult.new("series: mass is the sum", absf(b.battery_mass_g() - (float(p1["mass_g"]) + float(p2["mass_g"]))) < TOL, ""))
	var synth_cat := _synthetic_catalog({"cells": 2 * n1, "nominal_v": float(p1["specs"]["nominal_v"]) + float(p2["specs"]["nominal_v"]), "mah": mah,
		"internal_r_ohm": float(p1["specs"]["internal_r_ohm"]) + float(p2["specs"]["internal_r_ohm"]), "c_rating": amps / (mah / 1000.0)},
		float(p1["mass_g"]) + float(p2["mass_g"]), p1)
	var parts := DroneClass.parts_for("five_inch")
	var one_big := Build.from_ids(synth_cat, String(parts["frame"]), String(parts["motor"]), String(parts["propeller"]),
		"battery_synth_pair", String(parts["esc"]), String(parts["flight_controller"]))
	out.append(TestResult.new("series: hover throttle equals one pack with the series numbers",
		absf(b.hover_throttle() - one_big.hover_throttle()) < 1e-9 and absf(b.flight_time_min() - one_big.flight_time_min()) < 1e-6,
		"%f vs %f" % [b.hover_throttle(), one_big.hover_throttle()]))
	# Default (no pack_wiring key) is parallel.
	s.set_config({})
	out.append(TestResult.new("series: absent key means parallel", int(s.build(catalog).battery["specs"]["cells"]) == n1, ""))
	return out


# ---------------------------------------------------------------------------
# Slot keys through Project / DesignFile / PartEdit
# ---------------------------------------------------------------------------

static func _slot_key_cases() -> Array:
	var out: Array = []
	var catalog := _cat()
	var s := _session("five_inch")
	var p1 := String(s.selection["battery"])
	PartEdit.add(s, catalog, "battery", p1)
	PartEdit.add(s, catalog, "gps", String(catalog.list_category("gps")[0]["part_id"]))
	var gps_id := String(s.selection.get("gps", ""))
	out.append(TestResult.new("slots: gps goes to the empty primary first", gps_id != "" and not s.selection.has("gps#2"), str(s.selection.keys())))
	PartEdit.add(s, catalog, "gps", gps_id)
	out.append(TestResult.new("slots: next extra is gps#2, battery extra is battery#2", s.selection.has("gps#2") and s.selection.has("battery#2"), ""))
	# DesignFile round trip
	var doc := DesignFile.to_dict(s)
	var back := DesignFile.from_dict(doc, catalog)
	out.append(TestResult.new("slots: DesignFile save/load carries battery#2 and gps#2", back["ok"]
		and (back["session"] as DesignSession).selection.get("battery#2", "") == p1 and (back["session"] as DesignSession).selection.get("gps#2", "") == gps_id, str(back.get("reason", ""))))
	# Project round trip
	var project := Project.from_dict(DroneClass.starting_project("five_inch", "t").to_dict())
	project.parts["battery#2"] = p1
	project.parts["camera#3"] = String(project.parts["camera"])
	var again := Project.from_dict(project.to_dict())
	out.append(TestResult.new("slots: Project save/load keeps extra slots untouched", again.parts.get("battery#2", "") == p1
		and again.parts.get("camera#3", "") == String(project.parts["camera"]), str(again.parts.keys())))
	var dict_parts: Dictionary = again.to_dict()["decisions"]["parts"]
	out.append(TestResult.new("slots: extras are written exactly once", dict_parts.get("battery#2", "") == p1 and again._unknown.get("decisions.parts", {}).is_empty(), str(again._unknown)))
	out.append(TestResult.new("slots: Project builds with the extra pack", absf(again.to_build(catalog).battery_mass_g() - 2.0 * float(catalog.get_part(p1)["mass_g"])) < TOL, ""))
	# PartEdit refusals
	out.append(TestResult.new("PartEdit: frame cannot be removed, with a reason", not PartEdit.remove(s, catalog, "frame")["ok"] and String(PartEdit.remove(s, catalog, "frame")["reason"]).contains("frame"), ""))
	out.append(TestResult.new("PartEdit: motor has one slot, a second is refused", not PartEdit.add(s, catalog, "motor", String(s.selection["motor"]))["ok"], ""))
	out.append(TestResult.new("PartEdit: wrong-category part refused", not PartEdit.swap(s, catalog, "battery#2", String(s.selection["motor"]))["ok"], ""))
	var undo_count := 0
	while s.can_undo():
		s.undo()
		undo_count += 1
	out.append(TestResult.new("PartEdit: every edit is one undo step", undo_count == 3 and not s.selection.has("battery#2") and not s.selection.has("gps#2"), str(undo_count)))
	out.append(TestResult.new("PartSnap: address part/battery#2 resolves to the slot", PartSnap.category_at("part/battery#2") == "battery#2" and PartSnap.category_at("part/battery") == "battery", ""))
	var rm := _session("five_inch")
	PartEdit.add(rm, catalog, "battery", String(rm.selection["battery"]))
	out.append(TestResult.new("remove_at: extra address deletes the slot", rm.remove_at("part/battery#2")["ok"] and not rm.selection.has("battery#2"), ""))
	return out


# ---------------------------------------------------------------------------
# Generated: one case per class x removable category
# ---------------------------------------------------------------------------

const HARNESS_LABELS := ["Connector", "Main lead", "Battery straps", "Harness remainder", "Capacitor"]


static func _mass_without_harness(b: Build) -> float:
	var total := 0.0
	for pm in b.mass_parts():
		if not HARNESS_LABELS.has(pm.label) and not String(pm.label).begins_with("Motor lead"):
			total += pm.mass_kg * 1000.0
	return total


static func _generated_cases() -> Array:
	var out: Array = []
	var catalog := _cat()
	var categories: Array = []
	for c in ProjectSchema.REQUIRED_CATEGORIES:
		if c != "frame":
			categories.append(c)
	categories.append_array(ProjectSchema.OPTIONAL_CATEGORIES)
	for class_id in _classes():
		for category in categories:
			var s := _session(class_id)
			var full := s.build(catalog)
			var id := String(s.selection.get(category, ""))
			var label := "%s x remove %s" % [class_id, category]
			if id == "":
				# Not fitted by default: fit one (the first catalogue entry), then take it off again.
				var first: Array = catalog.list_category(category)
				var added := PartEdit.add(s, catalog, category, String(first[0]["part_id"]))
				var fitted_b := s.build(catalog)
				var removed := PartEdit.remove(s, catalog, category)
				var back := s.build(catalog)
				out.append(TestResult.new(label + " (empty by default: add then remove round-trips)", added["ok"] and removed["ok"] and fitted_b != null and back != null
					and absf(back.all_up_weight_g() - full.all_up_weight_g()) < 1e-9, "%s %s" % [added["reason"], removed["reason"]]))
				continue
			var mass := float(catalog.get_part(id)["mass_g"])
			var verdict := PartEdit.remove(s, catalog, category)
			var b := s.build(catalog)
			var ok: bool = verdict["ok"] and b != null
			var detail := String(verdict["reason"])
			if ok:
				var drop := full.all_up_weight_g() - b.all_up_weight_g()
				if ProjectSchema.REQUIRED_CATEGORIES.has(category):
					var wid: String = "absent_" + category
					ok = _has_warning(b, wid) and b.thrust_to_weight() == 0.0 and not b.can_hover()
					detail = "no %s warning or T:W not 0" % wid
				if category == "guard" or category == "mount" or category == "motor" or category == "propeller":
					# guard/mount weigh per motor; motor and prop lumps are per motor too: the drop is the part mass times the count.
					var count := float(b.geometry.count * b.motors_per_arm())
					if category == "propeller" and String(s.selection.get("guard", "")) != "":
						# A guard ring is fitted to ITS prop's tip radius, so taking the prop off also resizes the ring.
						ok = ok and drop >= mass * count - TOL
					elif category == "motor" or category == "propeller":
						ok = ok and absf(drop - mass * count) < TOL
					else:
						ok = ok and drop > 0.0
					detail += " drop %f vs %f x %d" % [drop, mass, int(count)]
				elif category == "battery":
					# The harness is DERIVED FROM the pack (connector family, lead gauge, straps), so it is excluded:
					# every OTHER entry must fall by exactly the pack's mass.
					var rest := _mass_without_harness(full) - _mass_without_harness(b)
					ok = ok and absf(rest - mass) < TOL
					detail += " non-harness drop %f vs mass %f" % [rest, mass]
				else:
					ok = ok and absf(drop - mass) < TOL
					detail += " drop %f vs mass %f" % [drop, mass]
			out.append(TestResult.new(label, ok, detail))
	return out
