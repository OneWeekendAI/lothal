class_name VibrationMap
extends RefCounted
## The frame's vibration map (frame work item 10): its natural frequencies against what the motors and props drive, hover to full throttle.
## One Campbell-style chart reads it (`FrameVibrationTab`). Every mode is either computed, with its formula, figures and tag, or NOT
## computed with the reason, and then it is drawn grey and never makes a crossing. Nothing is clamped; a crossing only warns.
##
## ## The modes
##
##   arm bend    the arm's first bending mode with the motor and prop at its tip: VibrationModel.for_build's figure, the SAME number
##               the sim flies and the build warnings quote (ArmBeam / TubeBeam). Not recomputed here.
##   arm twist   the arm twisting about its own axis with the motor and prop at its tip, a torsional spring and a tip inertia
##               (Rayleigh's method with the arm's own twist taken linear root to tip, so a third of the arm's own inertia joins the tip's):
##                   f = (1 / 2 pi) sqrt(k / (I_tip + I_arm / 3)),    k = 1 / integral(ds / (G K(s)))
##               K is the section's torsion constant: a plate, Roark's solid rectangle K = a b^3 [16/3 - 3.36 (b/a)(1 - b^4 / 12 a^4)]
##               (half sides, BodyPlates.torsion_k_m4, the body plates' own); a round tube J = pi/32 (OD^4 - ID^4); a rectangular tube
##               Bredt's thin-walled closed section K = 4 A_m^2 wall / p_m (Roark Table 10.7). G is the material's sourced shear modulus
##               (materials.json, the NCAMP in-plane G12 for carbon, read through BodyPlates.shear_modulus as the body plates do).
##               I_tip is about the arm's own axis: the motor as a uniform solid cylinder, m (3 r^2 + h^2) / 12, plus m z^2 for its centre
##               above the arm's axis; the prop as a flat body about a diameter, half its spin inertia (perpendicular axis theorem; exact
##               for three or more blades, a two-blade prop's average over a turn), plus m z^2. The motor's bell size and height and the
##               prop's spread (k^2) and stack are the app's estimates (MotorMesh, PropHeight, BladeGeometry), so the figure is an ESTIMATE.
##               Left out, and said on screen: the spinning prop's gyroscopic stiffening (the modes are drawn at rest), the soft mount,
##               and tube joints in twist (taken rigid). The root is the same ideal clamp as the bending figure.
##   plate       each body plate's longest free span between two standoffs, as a strip of the plate pinned at both standoffs (Blevins,
##               Formulas for Natural Frequency and Mode Shape, Table 8-1, pinned-pinned beam, lambda_1 = pi):
##                   f = (pi / (2 L^2)) sqrt(E I / (rho A)) = (pi / (2 L^2)) t sqrt(E / (12 rho))
##               The strip's width cancels. L is the longest edge of the convex hull of the standoffs on that plate (adjacent standoffs
##               round its edge). Bare plate: nothing mounted on it (a stack or a pack on the plate lowers it). Pinned is the soft end of
##               a screwed standoff, clamped would be (4.730 / pi)^2 = 2.27 times higher. ESTIMATE (the support is an assumption).
##
## ## The excitations
##
## Once per turn (1x, prop and rotor imbalance), its second harmonic (2x), blade passage (blades x) and its second harmonic, each order
## x rpm / 60, over the build's own rpm curve (Build.rpm_at_throttle) from hover to full throttle.
##
## ## Problem zones
##
## Where an excitation is within the band of a mode: |n rpm / 60 - f| <= band f. No source gives a band for a drone frame, so it is the
## user's setting, labelled as such (BAND_SOURCE); default BAND_DEFAULT.

const ID_BEND := "arm_bend"
const ID_TWIST := "arm_twist"
const BAND_DEFAULT := 0.10
const BAND_MIN := 0.0
const BAND_MAX := 0.5
const BAND_SOURCE := "your setting: no source gives a band for a drone frame"
const SRC_TWIST := "torsional spring with a tip inertia, Rayleigh's method: f = (1 / 2 pi) sqrt(k / (I_tip + I_arm / 3)), k = 1 / integral(ds / (G K)); K from Roark's Formulas for Stress and Strain, Table 10.1 (solid rectangle; round tube) and Table 10.7 (thin-walled closed tube); G from the NCAMP in-plane shear modulus (https://www.wichita.edu/industry_and_defense/NIAR/Research/cytec-mtm45-1/3K-PW-G30-500-Fabric-2.pdf)"
const SRC_PLATE := "Blevins, Formulas for Natural Frequency and Mode Shape, Table 8-1, pinned-pinned beam (lambda_1 = pi): f = (pi / (2 L^2)) t sqrt(E / (12 rho)), the plate strip between two standoffs"
const SRC_BEND := "the arms' first bending mode with the motor and prop at the tip, the same figure the Arms tab's model and the sim use"
const LEFT_OUT := "Modes drawn at rest: the spinning prop's gyroscopic stiffening is not included. Arm twist leaves out the soft mount and takes tube joints as rigid; plates are bare (nothing mounted on them) and pinned at the standoffs."
const WHY_NO_G := "the arm material's shear modulus is not sourced"
const WHY_NO_PROP_MASS := "the propeller's mass is not published"
const WHY_NO_MOTOR := "the motor's mass or size is not known"
const WHY_NO_ARM := "the arm's section could not be read"
const WHY_FEW_STANDOFFS := "fewer than two standoffs stand on this plate"
const WHY_PLATE_MATERIAL := "the plate material's stiffness or density is not sourced"
const WHY_NO_DRAWING := "the frame has no drawing to read the plates from"
const WHY_NO_RPM := "the build has no rpm curve"
const STATIONS := 64
const CURVE_POINTS := 32

## Planted errors for the mutation run (tests/test_vibration_map.gd): "" in the app.
static var plant := ""
const PLANTS := ["twist_no_2pi", "twist_no_parallel_axis", "twist_g_from_e", "twist_arm_inertia_whole", "prop_full_spin_inertia", "plate_clamped",
	"plate_shortest_span", "blade_order_one", "grey_crosses", "band_ignored", "throttle_linear", "bend_bare_arm",
	"labels_not_lifted", "grey_not_listed", "formula_e"]


## The excitation orders, for a prop of `blades` blades: [{id, label, order}].
static func excitations(blades: float) -> Array:
	var b := maxf(blades, 1.0)
	if plant == "blade_order_one":
		b = 1.0
	var out: Array = [
		{"id": "1x", "label": "once per turn", "order": 1.0},
		{"id": "2x", "label": "twice per turn", "order": 2.0},
		{"id": "bp", "label": "blade pass", "order": b},
		{"id": "2bp", "label": "2 x blade pass", "order": 2.0 * b},
	]
	# One line per order: a two-blade prop's blade pass IS twice per turn (and a one-blade's is once), so the two are one line, named both ways.
	var merged: Array = []
	for e in out:
		var same := false
		for kept in merged:
			if is_equal_approx(float(kept["order"]), float(e["order"])):
				kept["label"] = "%s and %s" % [kept["label"], e["label"]]
				kept["id"] = e["id"] if str(e["id"]) == "bp" else kept["id"]
				same = true
		if not same:
			merged.append(e.duplicate())
	return merged


## The torsional mode, Hz, of a spring `k_nm_per_rad` with tip inertia `i_tip` and the arm's own `i_arm` (kg m^2). 0 when either is not positive.
static func twist_hz(k_nm_per_rad: float, i_tip: float, i_arm: float = 0.0) -> float:
	var i_eff := i_tip + i_arm / 3.0
	if plant == "twist_arm_inertia_whole":
		i_eff = i_tip + i_arm
	if k_nm_per_rad <= 0.0 or i_eff <= 0.0:
		return 0.0
	var w := sqrt(k_nm_per_rad / i_eff)
	return w if plant == "twist_no_2pi" else w / TAU


## The first mode, Hz, of a plate strip pinned at two standoffs `span_m` apart: t (m), E (Pa), rho (kg/m^3).
static func plate_hz(t_m: float, span_m: float, e_pa: float, rho: float) -> float:
	if t_m <= 0.0 or span_m <= 0.0 or e_pa <= 0.0 or rho <= 0.0:
		return 0.0
	var lam := 4.730 if plant == "plate_clamped" else PI
	return lam * lam / (TAU * span_m * span_m) * t_m * sqrt(e_pa / (12.0 * rho))


## A number in scientific notation, "1.520 x 10^-5": GDScript's String % has no %e (it printed an error and left the template raw).
static func sci(x: float, digits := 3) -> String:
	if plant == "formula_e":
		return "%.3e"
	if x == 0.0 or not is_finite(x):
		return ("%." + str(digits) + "f") % x
	var ex := floori(log(absf(x)) / log(10.0))
	var mant := x / pow(10.0, ex)
	if absf(mant) >= 10.0 - 0.5 * pow(10.0, -digits):
		mant /= 10.0
		ex += 1
	return ("%." + str(digits) + "f x 10^%d") % [mant, ex]


## Torsion constant, m^4, of an arm section (ArmSection dictionary). 0 when it cannot be measured.
static func torsion_k_m4(sec: Dictionary) -> float:
	match str(sec.get("kind", "")):
		ArmSection.KIND_PLATE:
			return BodyPlates.torsion_k_m4(float(sec.get("width_mm", 0.0)) * 1.0e-3, float(sec.get("thickness_mm", 0.0)) * 1.0e-3)
		ArmSection.KIND_ROUND:
			var od := float(sec.get("od_mm", 0.0)) * 1.0e-3
			var id_m := od - 2.0 * float(sec.get("wall_mm", 0.0)) * 1.0e-3
			if od <= 0.0 or id_m < 0.0:
				return 0.0
			return PI / 32.0 * (pow(od, 4.0) - pow(id_m, 4.0))
		ArmSection.KIND_RECT:
			var wall := float(sec.get("wall_mm", 0.0)) * 1.0e-3
			var wm := float(sec.get("width_mm", 0.0)) * 1.0e-3 - wall
			var hm := float(sec.get("height_mm", 0.0)) * 1.0e-3 - wall
			if wall <= 0.0 or wm <= 0.0 or hm <= 0.0:
				return 0.0
			return 4.0 * pow(wm * hm, 2.0) * wall / (2.0 * (wm + hm))
	return 0.0


## The section's polar second moment of area, m^4 (I_y + I_z): its own inertia about the arm's axis per unit length is rho times this.
static func polar_m4(sec: Dictionary) -> float:
	var kind := str(sec.get("kind", ""))
	if kind == ArmSection.KIND_ROUND:
		return 2.0 * ArmSection.second_moment_m4(sec)
	if kind == ArmSection.KIND_PLATE:
		var w := float(sec.get("width_mm", 0.0)) * 1.0e-3
		var t := float(sec.get("thickness_mm", 0.0)) * 1.0e-3
		return w * t * (w * w + t * t) / 12.0
	if kind == ArmSection.KIND_RECT:
		var turned := sec.duplicate()
		turned["width_mm"] = sec.get("height_mm", 0.0)
		turned["height_mm"] = sec.get("width_mm", 0.0)
		return ArmSection.second_moment_m4(sec) + ArmSection.second_moment_m4(turned)
	return 0.0


## The tip inertia about the arm's own axis, kg m^2, and its parts: {known, reason, i_tip, motor, prop, z_motor_m, z_prop_m, ...}.
## `half_depth_m` is how far the arm's top face sits above its axis.
static func tip_inertia(build: Build, half_depth_m: float) -> Dictionary:
	var out := {"known": false, "reason": "", "i_tip": 0.0}
	var m_motor := float(build.motor.get("mass_g", 0.0)) * 1.0e-3
	var d := MotorMesh.dimensions(build.motor)
	if m_motor <= 0.0 or float(d["bell_radius"]) <= 0.0:
		out["reason"] = WHY_NO_MOTOR
		return out
	var prop_doc := PropellerDocument.from_catalog_prop(build.propeller)
	var m_prop := float(build.propeller.get("mass_g", 0.0)) * 1.0e-3
	var j_prop := BladeGeometry.blade_inertia_from_published_kg_m2(prop_doc)
	if m_prop <= 0.0 or j_prop <= 0.0:
		out["reason"] = WHY_NO_PROP_MASS
		return out
	var h := PropHeight.figures(build)
	var r := float(d["bell_radius"])
	var motor_h := (float(h["base"]) + float(h["bell"])) * 1.0e-3
	var z_motor := half_depth_m + float(h["pad"]) * 1.0e-3 + motor_h * 0.5
	var z_prop := half_depth_m + float(h["mount"]) * 1.0e-3 + float(h["stack"]) * 0.5e-3
	var i_motor := m_motor * (3.0 * r * r + motor_h * motor_h) / 12.0
	var i_prop := j_prop * 0.5
	if plant == "prop_full_spin_inertia":
		i_prop = j_prop
	var shift := m_motor * z_motor * z_motor + m_prop * z_prop * z_prop
	if plant == "twist_no_parallel_axis":
		shift = 0.0
	var each := i_motor + i_prop + shift
	out["known"] = true
	out["i_tip"] = each * float(build.motors_per_arm())
	out.merge({"m_motor_kg": m_motor, "r_motor_m": r, "h_motor_m": motor_h, "z_motor_m": z_motor, "i_motor": i_motor,
		"m_prop_kg": m_prop, "j_prop": j_prop, "z_prop_m": z_prop, "i_prop": i_prop, "motors_per_arm": build.motors_per_arm()})
	return out


## The arm's torsional stiffness at the tip, N m / rad, and its own inertia about its axis: {known, reason, k, i_arm, g_pa, half_depth_m, ...}.
static func arm_torsion(build: Build) -> Dictionary:
	var out := {"known": false, "reason": WHY_NO_ARM, "k": 0.0, "i_arm": 0.0, "g_pa": 0.0, "half_depth_m": 0.0, "length_m": 0.0}
	var mats := ArmStrength.shared_materials()
	if TubeBeam.applies(build.frame):
		var model := ArmSection.free_of_frame(build.frame)
		var mat_id := str(model.get("material_id", ""))
		var g := BodyPlates.shear_modulus(mats, mat_id)
		if not is_finite(g):
			out["reason"] = WHY_NO_G
			return out
		var rho := mats.density(mat_id)
		var compliance := 0.0
		var polar_len := 0.0
		var length := 0.0
		for seg in ArmSection.segments_of(model):
			var seg_len := float((seg as Dictionary).get("length_mm", 0.0)) * 1.0e-3
			var a: Dictionary = seg["section"]
			var b: Dictionary = seg.get("section_end", a)
			var mid := ArmSection.lerp_section(a, b, 0.5)
			var ka := torsion_k_m4(a)
			var kb := torsion_k_m4(b)
			var km := torsion_k_m4(mid)
			if seg_len <= 0.0 or ka <= 0.0 or kb <= 0.0 or km <= 0.0:
				return out
			compliance += seg_len / 6.0 * (1.0 / ka + 4.0 / km + 1.0 / kb)
			polar_len += seg_len / 6.0 * (polar_m4(a) + 4.0 * polar_m4(mid) + polar_m4(b))
			length += seg_len
		if compliance <= 0.0:
			return out
		var first: Array = ArmSection.segments_of(model)
		var last: Dictionary = (first[first.size() - 1] as Dictionary)
		out["half_depth_m"] = ArmSection.half_depth_m(last.get("section_end", last["section"]))
		out["k"] = g * 1.0e9 / compliance
		out["i_arm"] = rho * polar_len
		out["g_pa"] = g * 1.0e9
		out["length_m"] = length
		out["section"] = "tube"
		out["known"] = true
		out["reason"] = ""
		return out
	var mode := FrameMode.for_frame(build.frame, build.arm_m, VibrationModel.tip_mass_kg_for(build))
	var beam: ArmBeam = mode.get("beam", null)
	if beam == null or not beam.is_valid():
		out["reason"] = str(mode.get("reason", WHY_NO_ARM)) if str(mode.get("reason", "")) != "" else WHY_NO_ARM
		return out
	out.merge(beam_torsion(beam, mats), true)
	if not bool(out["known"]):
		return out
	return out


## A plate arm's twist at its tip, from the beam the bending mode used: {known, reason, k (N m/rad), i_arm (kg m^2), g_pa, ...}.
## k = G / integral(ds / K(w(s), t)) and I_arm = rho integral(w t (w^2 + t^2) / 12 ds), both by Simpson over STATIONS intervals.
static func beam_torsion(beam: ArmBeam, mats: FrameMaterials) -> Dictionary:
	var out := {"known": false, "reason": WHY_NO_ARM, "k": 0.0, "i_arm": 0.0, "g_pa": 0.0}
	var g2 := BodyPlates.shear_modulus(mats, beam.material_id)
	if plant == "twist_g_from_e":
		g2 = beam.youngs_modulus_pa() * 1.0e-9
	if not is_finite(g2):
		out["reason"] = WHY_NO_G
		return out
	var t := beam.thickness_m
	var n := STATIONS
	var ds := beam.length_m / float(n)
	var c := 0.0
	var p := 0.0
	for i in n + 1:
		var w := beam.width_at(ds * float(i))
		var kk := BodyPlates.torsion_k_m4(w, t)
		if kk <= 0.0:
			out["reason"] = WHY_NO_ARM
			return out
		var wt := 1.0 if i == 0 or i == n else (4.0 if i % 2 == 1 else 2.0)
		c += wt / kk
		p += wt * w * t * (w * w + t * t) / 12.0
	c *= ds / 3.0
	p *= ds / 3.0
	out["k"] = g2 * 1.0e9 / c
	out["i_arm"] = beam.materials.density(beam.material_id) * p
	out["g_pa"] = g2 * 1.0e9
	out["half_depth_m"] = t * 0.5
	out["length_m"] = beam.length_m
	out["width_root_m"] = beam.width_at(0.0)
	out["thickness_m"] = t
	out["section"] = "plate"
	out["known"] = true
	out["reason"] = ""
	return out


## The plate modes of a frame drawing: one per body plate, [{id, label, computed, hz, reason, span_m, t_m, e_pa, rho}].
static func plate_modes(doc: AirframeDocument) -> Array:
	var out: Array = []
	if doc == null:
		return out
	var mats := ArmStrength.shared_materials()
	var posts := FrameHardware.standoffs(doc)
	var seen := {}
	for i in BodyPlates.body_indices(doc):
		var plate: Dictionary = doc.plates[int(i)]
		var role := str(plate.get("role", ""))
		var label := "%s plate" % role.capitalize()
		seen[role] = int(seen.get(role, 0)) + 1
		if int(seen[role]) > 1:
			label += " %d" % int(seen[role])
		var m := {"id": "plate_%d" % int(i), "label": label, "computed": false, "hz": 0.0, "reason": "", "tag": SourceTag.ESTIMATE,
			"source": SRC_PLATE}
		var outline := AirframeDocument.plate_outline(plate)
		var pts := PackedVector2Array()
		for s in posts:
			var pos: Array = s.get("position_mm", [0.0, 0.0])
			var q := Vector2(float(pos[0]), float(pos[1]))
			if Geometry2D.is_point_in_polygon(q, outline):
				pts.append(q)
		var mat_id := doc.plate_material_id(plate)
		var e := mats.modulus_gpa(mat_id) * 1.0e9
		var rho := mats.density(mat_id)
		var t := AirframeDocument.plate_thickness_mm(plate) * 1.0e-3
		if pts.size() < 2:
			m["reason"] = WHY_FEW_STANDOFFS
		elif not (e > 0.0 and rho > 0.0):
			m["reason"] = WHY_PLATE_MATERIAL
		else:
			var span := _span_mm(pts) * 1.0e-3
			var hz := plate_hz(t, span, e, rho)
			m.merge({"computed": hz > 0.0, "hz": hz, "span_m": span, "t_m": t, "e_pa": e, "rho": rho, "standoffs": pts.size(),
				"formula": "f = (pi / (2 L^2)) t sqrt(E / (12 rho)), L %.1f mm, t %.1f mm, E %.0f GPa, rho %.0f kg/m3" % [span * 1000.0, t * 1000.0, e * 1.0e-9, rho]}, true)
		out.append(m)
	return out


## The longest edge of the convex hull of the standoff positions (mm): the longest stretch of plate edge between two standoffs.
static func _span_mm(pts: PackedVector2Array) -> float:
	if pts.size() == 2:
		return pts[0].distance_to(pts[1])
	var hull := Geometry2D.convex_hull(pts)
	var best := 0.0 if plant != "plate_shortest_span" else INF
	for k in hull.size() - 1:
		var dd := hull[k].distance_to(hull[k + 1])
		if dd <= 1.0e-6:
			continue
		best = minf(best, dd) if plant == "plate_shortest_span" else maxf(best, dd)
	return best if is_finite(best) else 0.0


## Every mode of a build: [{id, label, computed, hz, reason, tag, source, ...}], arm bend, arm twist, then the plates.
static func modes(build: Build, doc: AirframeDocument) -> Array:
	var out: Array = []
	var vib := VibrationModel.for_build(build)
	var bend := {"id": ID_BEND, "label": "Arm bend", "computed": vib.mode_computed and vib.resonance_hz > 0.0, "hz": vib.resonance_hz,
		"reason": vib.mode_reason, "tag": SourceTag.ESTIMATE, "source": SRC_BEND}
	if plant == "bend_bare_arm" and bool(bend["computed"]):
		bend["hz"] = vib.resonance_hz * 4.0
	if not vib.in_model_range:
		bend["computed"] = false
		bend["reason"] = "the arm is past the length the model covers"
	if not bool(bend["computed"]):
		bend["hz"] = 0.0
		if str(bend["reason"]) == "":
			bend["reason"] = WHY_NO_ARM
	out.append(bend)
	var twist := {"id": ID_TWIST, "label": "Arm twist", "computed": false, "hz": 0.0, "reason": "", "tag": SourceTag.ESTIMATE, "source": SRC_TWIST}
	var tor := arm_torsion(build)
	if not bool(tor["known"]):
		twist["reason"] = tor["reason"]
	else:
		var tip := tip_inertia(build, float(tor["half_depth_m"]))
		if not bool(tip["known"]):
			twist["reason"] = tip["reason"]
		else:
			var hz := twist_hz(float(tor["k"]), float(tip["i_tip"]), float(tor["i_arm"]))
			twist.merge({"computed": hz > 0.0, "hz": hz, "k": tor["k"], "i_tip": tip["i_tip"], "i_arm": tor["i_arm"], "g_pa": tor["g_pa"],
				"torsion": tor, "tip": tip,
				"formula": "f = (1 / 2 pi) sqrt(k / (I_tip + I_arm / 3)), k %.3f N m/rad, I_tip %s kg m2, I_arm %s kg m2, G %.2f GPa" % [
					float(tor["k"]), sci(float(tip["i_tip"])), sci(float(tor["i_arm"])), float(tor["g_pa"]) * 1.0e-9]}, true)
	out.append(twist)
	if doc == null:
		out.append({"id": "plate", "label": "Plates", "computed": false, "hz": 0.0, "reason": WHY_NO_DRAWING, "tag": SourceTag.ESTIMATE, "source": SRC_PLATE})
	else:
		out.append_array(plate_modes(doc))
	return out


## The crossings of computed `mode_list` with `excitation_list` between `hover_rpm` and `full_rpm` within `band` (a fraction).
## `throttle_of` maps an rpm to throttle (0..1, above 1 when out of reach). Pure. Each:
## {mode_id, mode, excitation_id, excitation, order, hz, rpm, throttle, in_range, zone_lo_rpm, zone_hi_rpm, text}.
static func crossings(mode_list: Array, excitation_list: Array, hover_rpm: float, full_rpm: float, band: float, throttle_of: Callable) -> Array:
	var out: Array = []
	if full_rpm <= 0.0 or hover_rpm <= 0.0 or hover_rpm >= full_rpm:
		return out
	var b := clampf(band, BAND_MIN, BAND_MAX)
	if plant == "band_ignored":
		b = 0.0
	for m in mode_list:
		var f := float(m.get("hz", 0.0))
		if plant == "grey_crosses" and not bool(m.get("computed", false)):
			f = 180.0
		elif not bool(m.get("computed", false)):
			continue
		if f <= 0.0:
			continue
		for e in excitation_list:
			var n := float(e["order"])
			var rpm := 60.0 * f / n
			var lo := 60.0 * f * (1.0 - b) / n
			var hi := 60.0 * f * (1.0 + b) / n
			if hi < hover_rpm or lo > full_rpm:
				continue
			var zl := maxf(lo, hover_rpm)
			var zh := minf(hi, full_rpm)
			var inside := rpm >= hover_rpm and rpm <= full_rpm
			var thr := float(throttle_of.call(rpm))
			if plant == "throttle_linear":
				thr = rpm / full_rpm
			var where := ""
			if inside:
				where = "at %d %% throttle (%d rpm)" % [roundi(thr * 100.0), roundi(rpm)]
			else:
				where = "within the band from %d to %d %% throttle" % [roundi(float(throttle_of.call(zl)) * 100.0), roundi(float(throttle_of.call(zh)) * 100.0)]
			out.append({"mode_id": m["id"], "mode": m["label"], "excitation_id": e["id"], "excitation": e["label"], "order": n, "hz": f,
				"rpm": rpm, "throttle": thr, "in_range": inside, "zone_lo_rpm": zl, "zone_hi_rpm": zh,
				"zone_lo_throttle": float(throttle_of.call(zl)), "zone_hi_throttle": float(throttle_of.call(zh)),
				"text": "%s meets %s %s" % [m["label"], e["label"], where]})
	out.sort_custom(func(a, c): return float(a["zone_lo_rpm"]) < float(c["zone_lo_rpm"]))
	return out


## The whole map for a build: {known, reason, modes, excitations, hover_throttle, hover_rpm, full_rpm, band, band_source, crossings, left_out}.
static func for_build(build: Build, doc: AirframeDocument, band: float = BAND_DEFAULT) -> Dictionary:
	var out := {"known": false, "reason": "", "modes": [], "excitations": [], "crossings": [], "band": clampf(band, BAND_MIN, BAND_MAX),
		"band_source": BAND_SOURCE, "left_out": LEFT_OUT, "hover_throttle": 0.0, "hover_rpm": 0.0, "full_rpm": 0.0}
	if build == null:
		out["reason"] = WHY_NO_RPM
		return out
	out["modes"] = modes(build, doc)
	out["excitations"] = excitations(build.prop_geometry().blades)
	var full := build.rpm_at_throttle(1.0)
	var hover := build.hover_throttle()
	var hover_rpm := build.rpm_at_throttle(hover) if hover > 0.0 and hover < 1.0 else 0.0
	if full <= 0.0 or hover_rpm <= 0.0:
		out["reason"] = WHY_NO_RPM if full <= 0.0 else "the build cannot hover, so there is no hover-to-full range"
		return out
	out["known"] = true
	out["hover_throttle"] = hover
	out["hover_rpm"] = hover_rpm
	out["full_rpm"] = full
	out["crossings"] = crossings(out["modes"], out["excitations"], hover_rpm, full, float(out["band"]), build.throttle_at_rpm)
	# The rpm curve the rising lines are drawn on, hover to full: [throttle, rpm] pairs.
	var curve: Array = []
	for i in CURVE_POINTS + 1:
		var thr := lerpf(hover, 1.0, float(i) / float(CURVE_POINTS))
		curve.append([thr, build.rpm_at_throttle(thr)])
	out["curve"] = curve
	return out
