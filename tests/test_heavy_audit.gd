class_name TestHeavyAudit
extends RefCounted
## Physics audit of the heavy-lift work, as checks that can fail. The Hobbywing X8 G2 100KV (typed in through the Motor
## designer) on the catalogue's G30x10.5 prop, the 12S2P 22 Ah pack (Pack designer) in the Heavy Lift X8.
## Published figures are those of landingpage/docs/lothal/heavy-lift-research.md (Freefly Alta X payload curve, the
## coaxial literature) and the user's X8 G2 sheet (17.5 kg on 30x11, 4130 rpm, ~3.5 kW).
##
## MUTATIONS (each makes at least one check below fail; run on 2026-12-01, see HEAVY_TRACKER.md): per-motor Io forced back to
## 9.5 A (hover-time and idle-current checks), COAXIAL_LOWER_ROTOR_THRUST 0.8 (loss 14.6 %: below the 16 % floor) or 0.5,
## air density left out of k_t (3000 m power ratio 1.0), pack cell resistance doubled (resistance and sag checks), the AS150
## continuous rating raised to 200 A (connector warning gone), the typed Io ignored (Io check).

const SCRATCH := "user://test_heavy_audit_parts.json"
const CHARGE := "user://test_heavy_audit_charge.json"
const HOVER_BOUNDS := {"30": Vector2(17.1, 23.1), "40": Vector2(11.1, 15.0)}
## The research's usable energy (heavy-lift-research.md, "Predicted hover time"): 1421 Wh x 0.8. Its minutes are that energy over the
## hover power it modelled at a NOMINAL 30 and 40 kg, so the check below compares like with like: this build's hover power, scaled by
## m^1.5 to the nominal mass, over THAT energy. (This audit's 12S2P pack is a different, larger one, so its own minutes are not the
## research's; they passed before the blade-torque fix only because a 44 percent torque excess in the prop cancelled the bigger pack.)
const RESEARCH_USABLE_WH := 1137.0
## The research's own hover power ranges for the coaxial X8 at the nominal 30 and 40 kg: calibrated to conservative (W).
const RESEARCH_POWER_W := {"30": Vector2(2955.0, 3990.0), "40": Vector2(4550.0, 6150.0)}


static func _wipe(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


static func _make(ds: DesignSpace) -> Dictionary:
	var md := TestHeavyMotor.build_x8_g2(ds)
	var motor_id := md.save()
	ds.motor_designer.free()
	ds.motor_designer = null
	ds.open_pack_designer()
	var d := ds.pack_designer
	d.open_new()
	d.set_cell("custom_cell")
	for kv in [["mah", 22000.0], ["mass_g", 500.0], ["r_mohm", 2.5], ["max_cont_a", 550.0], ["max_burst_a", 1100.0],
			["length_mm", 205.0], ["width_mm", 77.0], ["thickness_mm", 30.0]]:
		d.set_custom_field(String(kv[0]), float(kv[1]))
	d.set_series(12)
	d.set_parallel(2)
	d.set_wiring("AS150", 8, 150.0)
	d.name_field.text = "Heavy 12S2P 22Ah"
	return {"motor": motor_id, "pack": d.save()}


static func _build(catalog: PartsCatalog, ids: Dictionary, payload_g: float, elev_m: float = 0.0) -> Build:
	var parts := DroneClass.parts_for("heavy_lift_x8")
	var b := Build.from_ids(catalog, String(parts["frame"]), String(ids["motor"]), String(parts["propeller"]),
		String(ids["pack"]), String(parts["esc"]), String(parts["flight_controller"]), {}, AirDensity.new(elev_m))
	b.apply_class_payload({"w": 0.0, "mass_g": payload_g})
	return b


static func _hover(b: Build) -> Dictionary:
	var thr := b.hover_throttle()
	var amps := b.hover_current_a(thr)
	var usable_ah := float(b.battery["specs"]["mah"]) * Build.USABLE_CAPACITY_FRACTION / 1000.0
	var v := float(b.battery["specs"]["nominal_v"])
	return {"thr": thr, "amps": amps, "w": amps * v, "min": usable_ah / amps * 60.0, "kg": b.all_up_weight_g() / 1000.0}


static func _warning(b: Build, needle: String) -> String:
	for w in b.warnings():
		var t: String = w.message if "message" in w else str(w)
		if t.contains(needle):
			return t
	return ""


static func run() -> Array:
	var out: Array = []
	_wipe(SCRATCH)
	_wipe(CHARGE)
	var ds := DesignSpace.new(DesignSession.default_for_class("heavy_lift_x8"), PartsCatalog.load_default())
	ds.size = Vector2(1280, 720)
	ds.custom_parts_path = SCRATCH
	ds.pack_charge_path = CHARGE
	var ids := _make(ds)
	var catalog := PartsCatalog.load_with_custom(SCRATCH)
	var shipped := PartsCatalog.load_default()

	# --- 1. Io is per motor, not 9.5 A for everything ------------------------------------------------------------
	var b0 := _build(catalog, ids, 0.0)
	var a := b0._dc_args()
	var u12 := Build.dc_motor_params(shipped.get_part("motor_u12ii_kv120"))
	out.append(TestResult.new("Io is per motor: the typed 1.5 A reaches the powertrain and the shipped U12 II idles at 1-3 A, not 9.5 A",
		absf(float(a[2]) - 1.5) < 1e-9 and float(u12[2]) > 1.0 and float(u12[2]) < 3.0, "X8 G2 %.3f A, U12 II %.3f A" % [a[2], u12[2]]))
	# A grid motor with no typed Io keeps the small-quad law exactly (the 27 other pinned builds in test_motor_presets prove the rest).
	var cfg := MotorConfigs.load_default()
	var d2207 := cfg.derive("2207", 1960.0)
	out.append(TestResult.new("a 2207 1960 KV still derives the small-quad Io (0.215 * 5.7 cm3 coefficient law), untouched by the heavy block",
		absf(float(d2207["io_a"]) - 0.215 * MotorConfigs.stator_volume_cm3(22.0, 7.0) * (1960.0 * 10.0 / 10000.0)) < 1e-9, str(d2207["io_a"])))

	# --- 2. X8 G2 on the G30x10.5 at 12S -------------------------------------------------------------------------
	var op := MotorModel.operating_point(44.4, a[0], a[1], a[2], a[3], a[4])
	var rpm := float(op["rpm"])
	var thrust_kg := PropellerModel.thrust_n(b0.k_t, rpm) / 9.81
	out.append(TestResult.new("X8 G2 flat out at 12S nominal turns within 5 percent of its published 4130 rpm",
		absf(rpm - 4130.0) < 0.05 * 4130.0 and float(op["current_a"]) < 75.0, "%.0f rpm, %.1f A" % [rpm, op["current_a"]]))
	# The prop's thrust coefficient against T-Motor's own published G28x9.2 row (8716 g at 48 V, 29.3 A, KV100, Ri 170 mohm):
	# C_T = T / (rho n^2 D^4) with n from KV * (V - I Ri) = 4302 rpm -> 0.0531. The sim's G30x10.5 must sit within 15 percent.
	var ct_sim := b0.k_t * TAU * TAU / (1.225 * pow(30.0 * 0.0254, 4.0))
	var ct_pub := 8.716 * 9.81 / (1.225 * pow(100.0 * (48.0 - 29.3 * 0.17) / 60.0, 2.0) * pow(28.0 * 0.0254, 4.0))
	out.append(TestResult.new("the G30x10.5's thrust coefficient is within 15 percent of T-Motor's published G28x9.2 row",
		absf(ct_sim / ct_pub - 1.0) < 0.15, "C_T sim %.4f vs published %.4f" % [ct_sim, ct_pub]))
	# KNOWN GAP, pinned so it cannot move unseen: the datasheet's 17.5 kg needs C_T 0.088 (a Hobbywing 30x11 prop); the only 30 inch
	# prop in the catalogue is T-Motor's, so the sim gives about 11.6 kg (-34 percent) at 12S nominal.
	out.append(TestResult.new("KNOWN GAP: on the catalogue's 30x10.5 the X8 G2 makes 55-80 percent of its 17.5 kg datasheet thrust (no Hobbywing 30x11 prop in the catalogue)",
		thrust_kg / 17.5 > 0.55 and thrust_kg / 17.5 < 0.80, "%.2f kg, %.0f%% of 17.5" % [thrust_kg, thrust_kg / 17.5 * 100.0]))

	# --- 3. Coaxial loss ------------------------------------------------------------------------------------------
	var eq := b0.thrust_rotor_equivalents()
	var loss := 1.0 - pow(eq / float(b0.motor_count()), 1.5)
	out.append(TestResult.new("coaxial pair loses 16-27 percent thrust-per-watt at equal thrust (published range), near the research's 18 percent",
		b0.motor_count() == 8 and loss >= 0.16 and loss <= 0.27 and absf(loss - 0.18) < 0.02, "%.1f%% (7.0 of 8 rotor-equivalents)" % (loss * 100.0)))

	# --- 4. Hover and flight time at 30 and 40 kg, and at 3000 m ---------------------------------------------------
	var h30 := _hover(b0)
	var b40 := _build(catalog, ids, 10000.0)
	var h40 := _hover(b40)
	var p30n := float(h30["w"]) * pow(30.0 / float(h30["kg"]), 1.5)
	var p40n := float(h40["w"]) * pow(40.0 / float(h40["kg"]), 1.5)
	var min30 := RESEARCH_USABLE_WH / p30n * 60.0
	var min40 := RESEARCH_USABLE_WH / p40n * 60.0
	out.append(TestResult.new("30 kg class: hover time on the research's 1137 Wh usable is inside the research's 17.1-23.1 min",
		min30 >= HOVER_BOUNDS["30"].x and min30 <= HOVER_BOUNDS["30"].y, "%.1f min (%.0f W at 30 kg nominal; this build %.0f W, thr %.0f%%, AUW %.1f kg)" % [min30, p30n, h30["w"], h30["thr"] * 100.0, h30["kg"]]))
	out.append(TestResult.new("40 kg class: hover time on the research's 1137 Wh usable is inside the research's 11.1-15.0 min",
		min40 >= HOVER_BOUNDS["40"].x and min40 <= HOVER_BOUNDS["40"].y, "%.1f min (%.0f W at 40 kg nominal; this build %.0f W, thr %.0f%%, AUW %.1f kg)" % [min40, p40n, h40["w"], h40["thr"] * 100.0, h40["kg"]]))
	# The research's X8 power ranges (not the Alta X QUAD curve: a quad at 8.3 kg per rotor loads its disks twice as hard, and the
	# old check that held this X8 above that curve was passing on the prop's torque excess). 30 and 40 kg nominal, m^1.5 scaled.
	out.append(TestResult.new("hover power is inside the research's X8 ranges: 2955-3990 W at 30 kg, 4550-6150 W at 40 kg (nominal masses, m^1.5 scaled)",
		p30n >= RESEARCH_POWER_W["30"].x and p30n <= RESEARCH_POWER_W["30"].y and p40n >= RESEARCH_POWER_W["40"].x and p40n <= RESEARCH_POWER_W["40"].y,
		"%.0f W (30), %.0f W (40)" % [p30n, p40n]))
	out.append(TestResult.new("hover throttle leaves room to climb: 40-80 percent at both weights",
		h30["thr"] > 0.40 and h40["thr"] > 0.40 and h30["thr"] < 0.80 and h40["thr"] < 0.80 and h40["thr"] > h30["thr"], "%.0f%% / %.0f%%" % [h30["thr"] * 100.0, h40["thr"] * 100.0]))
	var air3 := AirDensity.new(3000.0)
	var isa_rho := 101325.0 * pow(1.0 - 2.25577e-5 * 3000.0, 5.25588) / (287.058 * 288.15)
	var hi := _hover(_build(catalog, ids, 0.0, 3000.0))
	var ratio := float(hi["w"]) / float(h30["w"])
	out.append(TestResult.new("3000 m: air is ISA pressure at 15 C (0.848 kg/m3) and hover power rises by sqrt(rho0/rho) = 1.20, within 4 percent",
		absf(air3.kgm3() - isa_rho) < 0.01 and absf(ratio / sqrt(1.225 / air3.kgm3()) - 1.0) < 0.04,
		"rho %.4f vs %.4f, power x%.3f vs x%.3f" % [air3.kgm3(), isa_rho, ratio, sqrt(1.225 / air3.kgm3())]))

	# --- 5. The heavy pack ---------------------------------------------------------------------------------------------
	var specs: Dictionary = b40.battery["specs"]
	var r_pack := float(specs["internal_r_ohm"])
	out.append(TestResult.new("12S2P of 2.5 mohm cells is 15 mohm (series x r / parallel), plus the short lead: within 8 percent",
		absf(r_pack / 0.015 - 1.0) < 0.08, "%.2f mohm" % (r_pack * 1000.0)))
	var sag := _warning(b40, "in its own cells")
	var sm := RegEx.create_from_string("At ([0-9.]+) A the pack.*sags ([0-9.]+) V in its own cells").search(sag)
	var sag_a := float(sm.get_string(1)) if sm != null else -1.0
	var sag_v := float(sm.get_string(2)) if sm != null else -1.0
	out.append(TestResult.new("the sag warning states I x R: its volts equal its amps times the pack's resistance, within 3 percent",
		sag != "" and sag_a > 100.0 and absf(sag_v / (sag_a * r_pack) - 1.0) < 0.03, "%s V at %s A, R %.2f mohm" % [sag_v, sag_a, r_pack * 1000.0]))
	var conn := _warning(b40, "AS150 pair")
	# The draw the warning quotes is the build's own flight-profile average, read back here rather than hard-coded: it was "~190 A" while
	# the prop's torque was 44 percent high and is whatever the model now gives (143.6 A), so a pinned digit would only ever test the old error.
	var avg_a := b40.average_flight_current_a()
	var conn_m := RegEx.create_from_string("draws ([0-9.]+) A sustained").search(conn)
	out.append(TestResult.new("the AS150 warning fires at its 70 A continuous rating against this build's own flight-average draw, quoted exactly",
		conn.contains("rated 70.0 A continuous") and conn_m != null and avg_a > 70.0 and absf(float(conn_m.get_string(1)) - avg_a) < 0.06,
		"%s vs average %.2f A" % [conn.left(160), avg_a]))
	var lead := _warning(b40, "main lead is 12 AWG")
	var lead_m := RegEx.create_from_string("carries ([0-9.]+) A of this build's ([0-9.]+) A sustained").search(lead)
	out.append(TestResult.new("the 12 AWG main lead is flagged at its 41 A chassis ampacity, against the same flight-average draw",
		lead.contains("rated 41.0 A") and lead_m != null and absf(float(lead_m.get_string(2)) - avg_a) < 0.6, lead.left(160)))
	_wipe(SCRATCH)
	_wipe(CHARGE)
	return out
