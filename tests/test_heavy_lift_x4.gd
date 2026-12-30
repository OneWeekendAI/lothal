class_name TestHeavyLiftX4
extends RefCounted
## The Heavy Lift X4 class (src/design/drone_class.gd), the quad beside the coaxial X8: one Hobbywing X8 G2 100KV (integrated
## ESC) and one Hobbywing MFP 30x11 per arm, on top. Published figures: the X8 G2 load table
## (https://www.hobbywing.com/uploads/file/20251224/b217aab2fcb0d46a50093e142e80afff.pdf): 12S (46 V) flat out 15006 g, 4132 rpm,
## 57.7 A; 14S (54 V) 17464 g (the datasheet's 17.5 kg). The research (landingpage/docs/lothal/heavy-lift-research.md) gives the
## X8's hover-time ranges and the Freefly Alta X QUAD payload curve, which is the comparison that fits a quad.
##
## MUTATIONS (each makes the named checks fail; run 2026-12-02, see X4_TRACKER.md):
##  - frame motors_per_arm 1 -> 2 (a coaxial X4): the four-motors, no-coaxial-loss, motor-out and GLB-count checks.
##  - the prop's authored blade removed (generated chord): the thrust-at-46 V and 54 V checks.
##  - motor rm_ohm back to 0.040: the rpm-within-3-percent check.
##  - (blade-torque, 2026-12-04) bemt.rs TURBULENT_RE raised above every heavy section (the old global polar): the 3 percent rpm check, the 15 percent Alta X check, both hover windows and the X8 pin.
##  - frame mass_g 7120 -> 12000: the dry-AUW window (and the 5600 + 1520 frame check).
##  - Build.COAXIAL_LOWER_ROTOR_THRUST 0.75 -> 0.70: the X8 pin (the X4 must not have moved it).
##  - the class model swapped for the X8's GLB: the model checks.

const ID := "heavy_lift_x4"
const X8 := "heavy_lift_x8"
## The X8 seed, pinned: the X4 must not move it. Re-pinned 2026-12-04 (blade-torque): the heavy props' profile drag is now the turbulent
## flat-plate law (bemt.rs TURBULENT_RE), so the G30x10.5's Q/T fell 0.0471 -> 0.0341 m (the sheet-consistent value) and its static k_t rose
## 0.3 percent (0.000584666 -> 0.000586356; a lower profile drag leaves a little more thrust at the same rpm). The figures follow from
## that: hover current falls 28 percent at 30 kg (105.339 -> 75.358 A) and 29 percent at 40 kg (164.574 -> 116.983 A), the minutes rise
## 14.581 -> 20.383 and 9.333 -> 13.130 (both now INSIDE the research's 17.1-23.1 and 11.1-15.0), throttle -2 percent (0.5161 -> 0.5055;
## 0.6067 -> 0.5913). History: bemt-converge (5cabb10) had k_t 0.000586845 -> 0.000584666; main 8f8383b before that.
## Battery item 2a (2026-12-30): re-recorded, the 12S 32000 is 3.3 mOhm, not 7.5 (less sag, longer hover). k_t unchanged.
const X8_PIN := {
	"k_t": 0.000586356,
	"30": {"thr": 0.5019, "amps": 74.815, "min": 20.531},
	"40": {"thr": 0.5846, "amps": 115.666, "min": 13.280},
}
## Freefly Alta X Gen1 (a quad, no coaxial loss): gross kg -> average hover power W (research section 1).
const ALTA_X := [[28.70, 3875.0], [30.97, 4736.0], [33.24, 6820.0], [35.51, 7930.0]]


static func _build(catalog: PartsCatalog, class_id: String, auw_kg: float) -> Build:
	var parts := DroneClass.parts_for(class_id)
	var b := Build.from_ids(catalog, String(parts["frame"]), String(parts["motor"]), String(parts["propeller"]),
		String(parts["battery"]), String(parts["esc"]), String(parts["flight_controller"]))
	b.apply_class_payload({"w": 0.0, "mass_g": 0.0})
	var dry := b.all_up_weight_g()
	if auw_kg > 0.0:
		b.apply_class_payload({"w": 0.0, "mass_g": auw_kg * 1000.0 - dry})
	return b


static func _hover(b: Build) -> Dictionary:
	var thr := b.hover_throttle()
	var amps := b.hover_current_a(thr)
	var usable_ah := float(b.battery["specs"]["mah"]) * Build.USABLE_CAPACITY_FRACTION / 1000.0
	return {"thr": thr, "amps": amps, "min": usable_ah / amps * 60.0, "w": amps * float(b.battery["specs"]["nominal_v"])}


static func _flat_out_kg(b: Build, volts: float) -> Dictionary:
	var a := b._dc_args()
	var op := MotorModel.operating_point(volts, a[0], a[1], a[2], a[3], a[4])
	return {"kg": PropellerModel.thrust_n(b.k_t, float(op["rpm"])) / 9.81, "rpm": float(op["rpm"]), "a": float(op["current_a"])}


static func _alta_w(kg: float) -> float:
	for i in range(ALTA_X.size() - 1):
		var p: Array = ALTA_X[i]
		var q: Array = ALTA_X[i + 1]
		if kg <= q[0]:
			return lerpf(p[1], q[1], (kg - p[0]) / (q[0] - p[0]))
	return ALTA_X[-1][1]


## Can the motors still alive hold level flight? Exists t >= 0, sum t = 1, roll = pitch = yaw = 0, with the failed motor at zero?
## A vertex of that polytope has at most four non-zero motors, so every subset of up to four is solved exactly.
static func can_hold_with_one_out(b: Build, failed: int) -> bool:
	var a := b.arm_m / sqrt(2.0)
	var kq := b.k_q / b.k_t
	var cols: Array = []
	var idx := 0
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for layer in b.motors_per_arm():
				var spin: float = sx * sy * (1.0 if layer == 0 else -1.0)
				if idx != failed:
					cols.append([sy * a, sx * a, spin * kq, 1.0])    # roll arm, pitch arm, yaw (reaction), thrust
				idx += 1
	var n := cols.size()
	for mask in range(1, 1 << n):
		var pick: Array = []
		for i in n:
			if mask & (1 << i):
				pick.append(i)
		if pick.size() > 4:
			continue
		var t := _solve(cols, pick)
		if t.size() == pick.size():
			var ok := true
			for v in t:
				if v < -1e-9:
					ok = false
			if ok:
				return true
	return false


## Solves sum_j t_j col_j = (0,0,0,1) for the picked columns; [] when inconsistent or singular.
static func _solve(cols: Array, pick: Array) -> Array:
	var rows := 4
	var m: Array = []
	for r in rows:
		var row: Array = []
		for j in pick:
			row.append(float(cols[j][r]))
		row.append(1.0 if r == 3 else 0.0)
		m.append(row)
	var k := pick.size()
	var piv_row := 0
	var pivots: Array = []
	for c in k:
		var best := piv_row
		for r in range(piv_row, rows):
			if absf(m[r][c]) > absf(m[best][c]):
				best = r
		if piv_row >= rows or absf(m[best][c]) < 1e-12:
			return []
		var tmp: Array = m[piv_row]
		m[piv_row] = m[best]
		m[best] = tmp
		var d: float = m[piv_row][c]
		for cc in range(c, k + 1):
			m[piv_row][cc] = m[piv_row][cc] / d
		for r in rows:
			if r != piv_row:
				var f: float = m[r][c]
				for cc in range(c, k + 1):
					m[r][cc] = m[r][cc] - f * m[piv_row][cc]
		pivots.append(piv_row)
		piv_row += 1
	for r in range(piv_row, rows):
		if absf(m[r][k]) > 1e-9:
			return []
	var out: Array = []
	for c in k:
		out.append(m[c][k])
	return out


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var parts := DroneClass.parts_for(ID)
	var bad := ""
	for c in ["frame", "motor", "propeller", "battery", "esc", "flight_controller", "gps", "receiver"]:
		if String(parts.get(c, "")) == "" or catalog.get_part(String(parts[c])).is_empty():
			bad += c + " "
	out.append(TestResult.new("heavy lift x4: the class is available, sits before the X8 (which stays last), and every seed part resolves",
		DroneClass.is_available(ID) and bad == "" and DroneClass.ids().back() == X8 and DroneClass.ids()[DroneClass.ids().size() - 2] == ID
		and float(DroneClass.by_id(ID)["wheelbase_mm"]) == 1200.0, "unresolved: " + bad + str(DroneClass.ids())))
	out.append(TestResult.new("heavy lift x4: the class payload is 10 kg tagged estimated",
		DroneClass.payload_for(ID)["mass_g"] == 10000.0 and DroneClass.payload_for(ID)["tag"] == "estimated", str(DroneClass.payload_for(ID))))

	# --- 1. four motors, no coaxial loss ------------------------------------------------------------------------------
	var b := _build(catalog, ID, 0.0)
	out.append(TestResult.new("heavy lift x4: four motors, one per arm, 4.0 rotor-equivalents (no coaxial loss), on a 1200 mm wheelbase",
		b.motors_per_arm() == 1 and b.motor_count() == 4 and is_equal_approx(b.thrust_rotor_equivalents(), 4.0) and is_equal_approx(2.0 * b.arm_m, 1.2),
		"mpa %d count %d eq %s wb %.3f" % [b.motors_per_arm(), b.motor_count(), str(b.thrust_rotor_equivalents()), 2.0 * b.arm_m]))
	out.append(TestResult.new("heavy lift x4: lumped k_t is exactly four whole rotors (rotor-equivalents / 4 = 1) (the 18 percent coaxial loss is not applied)",
		is_equal_approx(b.lumped_k_t(), b.k_t * b.thrust_rotor_equivalents() / 4.0) and is_equal_approx(b.lumped_k_t(), b.k_t), "%s vs k_t %s" % [str(b.lumped_k_t()), str(b.k_t)]))
	var dry := b.all_up_weight_g() / 1000.0
	# Re-pinned 2026-12-05 (frame audit): the frame lost the research's 2.2 kg margin (9300 -> 7120 g), so the old 22.45 kg dry is 20.27 kg.
	out.append(TestResult.new("heavy lift x4: dry AUW (no payload) is 19.5-21.5 kg (X8 seed 22.4 kg less its four lower motors and eight ESCs, plus the integrated ESCs, less the 2.18 kg the frame audit removed)",
		dry > 19.5 and dry < 21.5, "%.2f kg" % dry))
	out.append(TestResult.new("heavy lift x4: the frame is 5600 g (6.0 kg research frame less four 100 g mounts) plus the published 1520 g Alta X Cargo gear; the X8 record is untouched at 9700 g",
		is_equal_approx(float(b.frame["mass_g"]), 5600.0 + 1520.0) and is_equal_approx(float(catalog.get_part("heavy_lift_frame_x8_1200")["mass_g"]), 9700.0), str(b.frame["mass_g"])))

	# --- 2. X8 G2 + MFP 30x11 flat out ---------------------------------------------------------------------------------
	var f46 := _flat_out_kg(b, 46.0)
	var f54 := _flat_out_kg(b, 54.0)
	out.append(TestResult.new("heavy lift x4: X8 G2 + 30x11 flat out at 12S (46 V) is within 10 percent of the sheet's 15.0 kg",
		absf(float(f46["kg"]) / 15.006 - 1.0) < 0.10, "%.2f kg (%.0f%% of 15.006)" % [f46["kg"], float(f46["kg"]) / 15.006 * 100.0]))
	# 3 percent again (blade-torque, 2026-12-04). It sat at 4 for a day: the global section polar (C_d0 0.03, fitted to 5 inch props) gave the
	# 30x11 Q/T 0.0522 m against the sheet's 0.0364 m, so it turned 3984 rpm. The heavy-prop profile drag is now the turbulent flat-plate
	# law, Q/T is 0.0373 m (+2.5 percent), and it turns within 0.2 percent of the sheet.
	out.append(TestResult.new("heavy lift x4: and turns within 3 percent of the sheet's 4132 rpm",
		absf(float(f46["rpm"]) / 4132.0 - 1.0) < 0.03, "%.0f rpm, %.1f A (sheet 57.7 A)" % [f46["rpm"], f46["a"]]))
	out.append(TestResult.new("heavy lift x4: at 14S (54 V) it is within 15 percent of the datasheet's 17.5 kg",
		absf(float(f54["kg"]) / 17.5 - 1.0) < 0.15, "%.2f kg (%.0f%% of 17.5)" % [f54["kg"], float(f54["kg"]) / 17.5 * 100.0]))
	var ct := b.k_t * TAU * TAU / (1.225 * pow(0.762, 4.0))
	out.append(TestResult.new("heavy lift x4: the 30x11's C_T is the one derived from the sheet (0.0751 at the 12S row), not the generated blade's 0.0595",
		absf(ct / 0.0751 - 1.0) < 0.05, "C_T %.4f" % ct))
	var mfp := catalog.get_part("prop_hobbywing_30x11")
	out.append(TestResult.new("heavy lift x4: the prop's mass is Hobbywing's published 188 g (with adapter)", is_equal_approx(float(mfp["mass_g"]), 188.0), str(mfp["mass_g"])))

	# --- 3. hover, T:W and minutes at 30 and 40 kg --------------------------------------------------------------------
	var b30 := _build(catalog, ID, 30.0)
	var b40 := _build(catalog, ID, 40.0)
	var h30 := _hover(b30)
	var h40 := _hover(b40)
	out.append(TestResult.new("heavy lift x4: 30 kg hover is 65-80 percent throttle with bench T:W 1.6-2.0 and air T:W above 1.4",
		b30.can_hover() and h30["thr"] > 0.65 and h30["thr"] < 0.80 and b30.thrust_to_weight() > 1.6 and b30.thrust_to_weight() < 2.0 and b30.reachable_thrust_to_weight() > 1.4,
		"thr %.1f%% bench %.2f air %.2f" % [h30["thr"] * 100.0, b30.thrust_to_weight(), b30.reachable_thrust_to_weight()]))
	out.append(TestResult.new("heavy lift x4: 40 kg hovers, but only just: 80-92 percent throttle, bench T:W 1.2-1.5, air T:W under 1.3",
		b40.can_hover() and h40["thr"] > 0.80 and h40["thr"] < 0.92 and b40.thrust_to_weight() > 1.2 and b40.thrust_to_weight() < 1.5 and b40.reachable_thrust_to_weight() < 1.3,
		"thr %.1f%% bench %.2f air %.2f" % [h40["thr"] * 100.0, b40.thrust_to_weight(), b40.reachable_thrust_to_weight()]))
	# Research's X8 ranges (30 kg 17.1-23.1 min, 40 kg 11.1-15.0 min at 80 percent depth). Restored 2026-12-04 (blade-torque): with the prop's
	# torque in line with the sheet (Q/T 0.0373 against 0.0364 m) the quad lands INSIDE both ranges (17.9 min at 86 A, 11.4 min at 134 A),
	# which is what a quad with no coaxial loss and published-consistent prop torque on this pack should do. They had been 11-14 / 7-9 min
	# because the polar's torque was 44 percent high.
	out.append(TestResult.new("heavy lift x4: 30 kg hover time is inside the research's X8 range (17.1-23.1 min)",
		h30["min"] >= 17.1 and h30["min"] <= 23.1, "%.1f min at %.0f A" % [h30["min"], h30["amps"]]))
	out.append(TestResult.new("heavy lift x4: 40 kg hover time is inside the research's X8 range (11.1-15.0 min), and shorter than at 30 kg",
		h40["min"] >= 11.1 and h40["min"] <= 15.0 and h40["min"] < h30["min"], "%.1f min at %.0f A" % [h40["min"], h40["amps"]]))
	var alta := _alta_w(30.0)
	# 15 percent again (blade-torque, 2026-12-04); it sat at 30 for a day because the converged solve gave 5482 W (+25 percent) on a prop
	# whose torque was 44 percent high. Now 3811 W (-12.7 percent), the sign the quad's torque-consistent prop should give: the Alta X
	# curve is a different motor and prop, so the comparison stays loose.
	out.append(TestResult.new("heavy lift x4: 30 kg hover power is within 15 percent of the Freefly Alta X quad curve (same pack, no coaxial loss)",
		absf(h30["w"] / alta - 1.0) < 0.15, "%.0f W vs Alta X %.0f W" % [h30["w"], alta]))

	# --- 4. the X8 is unchanged -----------------------------------------------------------------------------------------
	var x8_30 := _build(catalog, X8, 30.0)
	var x8_40 := _build(catalog, X8, 40.0)
	var p30 := _hover(x8_30)
	var p40 := _hover(x8_40)
	var same := absf(x8_30.k_t / float(X8_PIN["k_t"]) - 1.0) < 1e-4
	var detail := "k_t %.9f" % x8_30.k_t
	for pair in [["30", p30], ["40", p40]]:
		var pin: Dictionary = X8_PIN[pair[0]]
		var got: Dictionary = pair[1]
		for key in ["thr", "amps", "min"]:
			if absf(float(got[key]) / float(pin[key]) - 1.0) > 1e-3:
				same = false
		detail += " | %s kg thr %.4f amps %.3f min %.3f" % [pair[0], got["thr"], got["amps"], got["min"]]
	out.append(TestResult.new("heavy lift x4: the X8 class figures are unchanged (k_t, hover throttle, current, minutes at 30 and 40 kg)", same and x8_30.motor_count() == 8
		and is_equal_approx(x8_30.thrust_rotor_equivalents(), 7.0) and String(DroneClass.parts_for(X8)["motor"]) == "motor_u12ii_kv120", detail))

	# --- 5. motor-out ---------------------------------------------------------------------------------------------------
	var survives_quad := false
	for failed in 4:
		survives_quad = survives_quad or can_hold_with_one_out(b, failed)
	out.append(TestResult.new("heavy lift x4: motor-out: a quad cannot hold level flight on three motors, whichever fails",
		not survives_quad and b.motor_count() == 4, "survives %s" % str(survives_quad)))
	var x8_survives := can_hold_with_one_out(x8_30, 0)
	out.append(TestResult.new("heavy lift x4: and the same check says the coaxial X8 can (so it is not a stuck-at-no)", x8_survives, "x8 survives %s" % str(x8_survives)))
	var claims := ""
	for w in b.warnings():
		var text: String = w.message if "message" in w else str(w)
		if text.to_lower().contains("redundan") or text.to_lower().contains("motor-out") or text.to_lower().contains("survive"):
			claims += text + " | "
	out.append(TestResult.new("heavy lift x4: no build warning claims motor redundancy or survival", claims == "", claims))

	# --- 6. the model ---------------------------------------------------------------------------------------------------
	var scene := load("res://assets/models/classes/%s.glb" % ID) as PackedScene
	var motors := 0
	var props := 0
	var span := 0.0
	var height := 0.0
	var centres: Array = []
	if scene != null:
		var root := scene.instantiate() as Node3D
		var re := RegEx.create_from_string("^motor_(FL|FR|BL|BR)(_lo)?$")
		var pre := RegEx.create_from_string("^prop_(FL|FR|BL|BR)(_lo)?$")
		for child in root.find_children("*", "", true, false):
			if re.search(String(child.name)) != null:
				motors += 1
				var inst := child as MeshInstance3D
				if inst != null and inst.mesh != null:
					var c := inst.transform * inst.mesh.get_aabb().get_center()
					centres.append(Vector2(c.x, c.z))
			if pre.search(String(child.name)) != null:
				props += 1
		var lo := Vector3(INF, INF, INF)
		var hi := Vector3(-INF, -INF, -INF)
		for mi in root.find_children("*", "MeshInstance3D", true, false):
			var inst := mi as MeshInstance3D
			if String(inst.name).begins_with("pick_") or inst.mesh == null:
				continue
			var box := inst.mesh.get_aabb()
			lo = lo.min(inst.transform * box.position)
			hi = hi.max(inst.transform * box.end)
		span = maxf(hi.x - lo.x, hi.z - lo.z)
		height = hi.y - lo.y
		root.free()
	out.append(TestResult.new("heavy lift x4: the model is its own GLB with four motors (one per arm, none below) and the build's motor count",
		scene != null and motors == 4 and motors == b.motor_count(), "%d motors, %d props" % [motors, props]))
	var min_gap := INF
	for i in centres.size():
		for j in range(i + 1, centres.size()):
			min_gap = minf(min_gap, (centres[i] as Vector2).distance_to(centres[j]))
	var prop_m := float(b.propeller["specs"]["diameter_inches"]) * 0.0254
	out.append(TestResult.new("heavy lift x4: neighbouring 30 inch props clear each other by at least 50 mm, and the model spans 1.5 m with them and stands over 0.5 m tall (tall gear, central pod)",
		centres.size() == 4 and min_gap - prop_m > 0.05 and span > 1.5 and height > 0.5,
		"gap %.0f mm span %.2f m height %.2f m" % [(min_gap - prop_m) * 1000.0, span, height]))
	return out
