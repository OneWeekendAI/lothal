class_name FrameAir
extends RefCounted
## Frame work item 14, air around the frame: the drag of the DRAWN shape, the thrust the arms take out of the slipstream, and what
## the two cost in top speed and flight time.
##
## ## Drag from the drawn shape
##
## Every flat face of the drawing that meets the air is a flat plate normal to the flow: 1.246 for a finite plate (NACA Report 546,
## primary, an aspect-ratio-6 plate) and 1.98-2.05 for a long (2D) plate (Wikipedia's "Drag coefficient" table: a secondary source). A plate's
## or arm's EDGE seen from the front is a long thin plate, so its Cd lies between those two published ends and no opened source places
## it between them: the edges are charged 1.246 for the LOW figure and 1.98 for the HIGH one, and the screen shows both. The plan
## silhouette and the pack's face take 1.246 in both. The areas are SILHOUETTES, the projected area a Cd is quoted against: the union
## of the parts seen along the nose (plates and arms edge-on, the pack's box on top of the top plate) and seen from above (outlines
## less holes, the pack centred in plan). A part hidden behind another adds nothing; interference drag is not modelled (no source).
## Not counted, and said so (grey): standoffs and motor bells (cylinders: no opened source for their Cd), the camera (no size in the
## build), upright side plates (their edge-on silhouette is not computed here).
##
## The Build combines its per-axis Cd·A at a lean θ as front·cos²θ + top·sin²θ of horizontal drag (`Build._flat_out_forces`), so the
## drag area quoted at a lean is that same combination, and the cost below is flown through that same balance.
##
## ## Thrust lost over the arm
##
## Fabris, Kleber, Falanga, Scaramuzza, "Geometry-aware Compensation Scheme for Morphing Drones", ICRA 2021 (arXiv 2003.03929,
## https://arxiv.org/pdf/2003.03929, Sec. II-C/II-D and Fig. 3, p. 2): sectors of a 10 cm radius disc mounted under the motor of a 5"
## 3-blade prop; thrust falls LINEARLY with the occluded angle, "from almost 90% to 25%" of nominal at 45° and 270°. A 45° sector is
## 1/8 = 12.5% of the disc, so the slope there is 10% / 12.5% = 0.8 of the blocked disc fraction (1.0 at 270°). The arms' blocked
## fraction is the drawn plan area inside each prop disc over the disc area, so loss = 0.8-1.04 x fraction (one-point and two-point fits). Zero blockage is zero loss by
## definition, so a fraction under 12.5% is between two measured points, not past them; above 75% it is past the data and grey.
## The source's occlusion sat at the motor's height under the prop, as an arm does; a plate much closer to the prop is not tested.
##
## ## What the sim flies
##
## NOTHING HERE CHANGES THE FLOWN MODEL. The sim keeps `Build.drag_cda_m2` (the calibrated body Cd·A, ESTIMATED) and full thrust.
## The cost is computed on throwaway Builds: the drawn drag put in `drag_field_m2` and k_t scaled by (1 - loss), against a reference
## with the sim's own flown (calibrated) body drag and no blockage; a zero-drag reference is also given, labelled. The rotors' own
## H-force is in all of them.

## A test seam: names one deliberately wrong calculation (tests/test_frame_air.gd). Always "" in the app.
static var plant := ""

## PRIMARY: Schubauer & Dryden, "The Effect of Turbulence on the Drag of Flat Plates", NACA Report 546 (1935), p. 6, Fig. 4: a 2 x 12 in
## (aspect ratio 6) flat plate normal to the wind, Cd 1.246 extrapolated to zero turbulence (about 4% spread between tunnels).
const CD_FLAT_3D := 1.246
## SECONDARY SOURCE: no primary 2D (infinitely long) plate figure was opened; Wikipedia's "Drag coefficient" General table gives 1.98-2.05.
const CD_FLAT_2D := 1.98
const CD_SOURCE := "low: NACA Report 546 (Schubauer & Dryden 1935), p. 6, Fig. 4, 2 x 12 in plate normal to the wind, Cd 1.246 (https://ntrs.nasa.gov/citations/19930091621, opened 2026-12-24); high edges: long (2D) flat plate 1.98, Wikipedia \"Drag coefficient\" General table, secondary source (opened 2026-12-24)"
## What the flight time is quoted over, and what the cost is measured against (FrameAir.report_of).
const CONDITION := "flight time over the sim's freestyle mix (Build.FREESTYLE_FLIGHT_PROFILE: 15% hover at 2 m/s, 40% cruise 12 m/s, 25% fast 22 m/s, 15% turns 15 m/s at 2 g, 5% punch 10 m/s at 3 g; 80% of the pack), top speed level at full throttle; both calm air"
const FLOWN_NOTE := "The sim flies the calibrated body Cd·A (Build.REFERENCE_DRAG_AREA_M2 0.002648 m2 front on the reference 5\", fitted with the rotors' H-force to 108.2 km/h at a 62 deg lean, physics.md section 8's 100-130 km/h band; tools/b1_drag_cal.gd): one fitted Cd of 0.51 (0.56 on top) against its projected areas, where the drawing takes the measured flat-plate 1.246. The plan areas are close, so the drawn top Cd·A is about 2.4x the flown one. The flown model is not changed."
## The 45 deg point through the origin: 10% lost at 12.5% blocked. The two published points together, (12.5%, 90%) and (75%, 25%),
## give (90 - 25) / (75 - 12.5) = 65 / 62.5 = 1.04. Neither fit is preferred by the source, so the loss is the band 0.8-1.04 x fraction.
const BLOCK_SLOPE := 0.8
const BLOCK_SLOPE_HIGH := 1.04
## Tested-range limits (item 14b), said on the rows and tagged estimate: the source measured these, not the case they are applied to.
const BLOCK_LIMIT := "outside the tested range: a static (hover) bench measurement, applied here at every leg up to 22 m/s, and a disc sector, not an arm strip"
const CD_LIMIT := "outside the tested range: NACA 546 tested Re 3e4-6e4 at low turbulence; an FPV arm at 22 m/s is about Re 0.7-1.8e4 (5-12 mm, nu 1.5e-5 m2/s) in prop wash, so 1.246 is a lower figure"
## PRIMARY: Delany & Sorensen, "Low-Speed Drag of Cylinders of Various Shapes", NACA TN 3038 (1953), p. 5 (Results) and Fig. 5:
## 4 and 12 in circular cylinders, subcritical R = 1.3e4-2.5e5, Cd about 1.0 (end leakage through the tunnel-wall gaps), against the
## 1.2 of the earlier investigations it cites (its refs. 5, 6). The tube arms take 1.0 (low) to 1.2 (high) on their exposed silhouette.
const CD_TUBE_LOW := 1.0
const CD_TUBE_HIGH := 1.2
const TUBE_RE_LO := 1.3e4
const TUBE_RE_HI := 2.5e5
const NU_AIR := 1.5e-5
const TUBE_SOURCE := "round tube arms: circular cylinder Cd 1.0 (low) to 1.2 (high), NACA TN 3038 (Delany & Sorensen 1953), p. 5 and Fig. 5, R 1.3e4-2.5e5 (https://ntrs.nasa.gov/citations/19930083675, opened 2026-12-24)"
const TAG_ESTIMATE := "estimate"
const BLOCK_MAX_FRACTION := 0.75
const BLOCK_SOURCE := "Fabris et al., ICRA 2021, Sec. II-D, Fig. 3, p. 2: 45 deg sector (12.5% of the disc) under a 5\" 3-blade prop, almost 90% thrust (https://arxiv.org/pdf/2003.03929, opened 2026-12-24)"
## The reference build's body Cd·A: small enough to be no drag, positive so `drag_field_m2` takes it.
const NO_DRAG_M2 := 1e-12
const ROW_MM := 0.1

const TAG_SOURCED := "sourced"
const TAG_DERIVED := "derived"
const TAG_GREY := "not calculable"


static func _poly_area(pts: PackedVector2Array) -> float:
	var a := 0.0
	for i in pts.size():
		var p := pts[i]
		var q := pts[(i + 1) % pts.size()]
		a += p.x * q.y - q.x * p.y
	return absf(a) * 0.5


## The plates that meet the air (every plate; upright ones are greyed by the caller).
static func _flat_plates(doc: AirframeDocument) -> Array:
	var out: Array = []
	for p in doc.plates:
		if not AirframeDocument.is_upright(p):
			out.append(p)
	return out


static func _rect(x0: float, y0: float, x1: float, y1: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)])


## True when the build's frame record gives its arms a round-tube section (ArmSection): those are cylinders, not flat plates.
## The tube arms' outer diameter, mm (the largest round section of the arm model; 0 when not tubes).
static func tube_od_mm(build: Build) -> float:
	var od := 0.0
	if build == null:
		return od
	var model: Variant = build.frame.get("arm_model", {})
	if model is Dictionary:
		for seg in ArmSection.segments_of(model):
			var sec := (seg as Dictionary).get("section", {}) as Dictionary
			if str(sec.get("kind", "")) == ArmSection.KIND_ROUND:
				od = maxf(od, float(sec.get("od_mm", 0.0)))
	return od


## The tube arms' Reynolds number at `speed_ms` (od / nu).
static func tube_re(build: Build, speed_ms: float) -> float:
	return speed_ms * tube_od_mm(build) * 1e-3 / NU_AIR


static func is_tube_arm(build: Build) -> bool:
	if build == null or plant == "tube_as_plate":
		return false
	var model: Variant = build.frame.get("arm_model", {})
	if not (model is Dictionary):
		return false
	for seg in ArmSection.segments_of(model):
		if str(((seg as Dictionary).get("section", {}) as Dictionary).get("kind", "")) == ArmSection.KIND_ROUND:
			return true
	return false


## What is greyed (not counted), [{name, reason}].
static func grey_of(doc: AirframeDocument, build: Build) -> Array:
	var grey: Array = []
	for p in doc.plates:
		if AirframeDocument.is_upright(p):
			grey.append({"name": str(p.get("owner", "plate")), "reason": "an upright plate: its silhouette is not computed"})
	if build == null or build.absent.has("battery"):
		grey.append({"name": "battery", "reason": "no pack fitted"})
	var standoffs := 0
	for h in doc.hardware:
		if str(h.get("kind", "")).begins_with("standoff"):
			standoffs += 1
	if standoffs > 0:
		grey.append({"name": "%d standoffs" % standoffs, "reason": "cylinders: no opened source for their Cd"})
	grey.append({"name": "motor bells", "reason": "cylinders: no opened source for their Cd"})
	grey.append({"name": "camera", "reason": "no camera size in the build"})
	return grey


## The silhouettes the air sees, mm²: front (looking along the nose: x across, height up) of the plates' edges alone and of
## everything, and top (plan) of everything. Each is the UNION of the parts' outlines, the projected area a drag coefficient is
## quoted against, so a part hidden behind another adds nothing. The pack is its own box on top of the top plate, centred in plan.
static func silhouettes_mm2(doc: AirframeDocument, build: Build) -> Dictionary:
	var edge: Array = []
	var plan: Array = []
	var top_z := 0.0
	var reach := 0.0
	var tube := is_tube_arm(build)
	var od := tube_od_mm(build)
	var tube_edge: Array = []
	var tube_plan: Array = []
	for p in _flat_plates(doc):
		var o := AirframeDocument.plate_plan_outline(p)
		if tube and str(p.get("role", "")) == AirframeDocument.ROLE_ARM:
			# A tube: its front is the arm's span across the nose by the tube's diameter, centred on the arm plate's mid-depth.
			var tlo := INF
			var thi := -INF
			for q in o:
				tlo = minf(tlo, q.x)
				thi = maxf(thi, q.x)
				reach = maxf(reach, q.length())
			var zc := AirframeDocument.plate_z_mm(p) + AirframeDocument.plate_thickness_mm(p) * 0.5
			tube_edge.append([_rect(tlo, zc - od * 0.5, thi, zc + od * 0.5)])
			tube_plan.append([o])
			continue
		var lo := INF
		var hi := -INF
		for q in o:
			lo = minf(lo, q.y if plant == "front_along_wrong_axis" else q.x)
			hi = maxf(hi, q.y if plant == "front_along_wrong_axis" else q.x)
			reach = maxf(reach, q.length())
		var z := AirframeDocument.plate_z_mm(p)
		var t := AirframeDocument.plate_thickness_mm(p)
		top_z = maxf(top_z, z + t)
		edge.append([_rect(lo, z, hi, z + t)])
		var rings: Array = [o]
		if plant != "holes_kept":
			for h in AirframeDocument.plate_holes(p):
				rings.append(PackedVector2Array(h))
		plan.append(rings)
	var everything := edge.duplicate()
	if build != null and not build.absent.has("battery"):
		var s := build.battery_size_m() * 1000.0
		everything.append([_rect(-s.x * 0.5, top_z, s.x * 0.5, top_z + s.y)])
		plan.append([_rect(-s.x * 0.5, -s.z * 0.5, s.x * 0.5, s.z * 0.5)])
		reach = maxf(reach, s.length())
	var big := reach * 2.0 + 500.0
	var edge_a := union_mm2(edge, Vector2.ZERO, big, 0.0)
	var all_a := union_mm2(everything, Vector2.ZERO, big, 0.0)
	var plan_a := union_mm2(plan, Vector2.ZERO, big, 0.0)
	# The tubes' EXPOSED silhouette: what they add to the union of everything else (a tube hidden behind a plate adds nothing).
	var tube_front := 0.0
	var tube_top := 0.0
	if not tube_edge.is_empty():
		tube_front = union_mm2(everything + tube_edge, Vector2.ZERO, big, 0.0) - all_a
		tube_top = union_mm2(plan + tube_plan, Vector2.ZERO, big, 0.0) - plan_a
	if plant == "summed_not_union":
		edge_a = 0.0
		for e in edge:
			edge_a += union_mm2([e], Vector2.ZERO, big, 0.0)
		all_a = edge_a + (all_a - union_mm2(edge, Vector2.ZERO, big, 0.0))
	return {"front_edges_mm2": edge_a, "front_mm2": all_a, "top_mm2": plan_a, "tube_front_mm2": tube_front, "tube_top_mm2": tube_top}


## Cd·A per axis, m², LOW and HIGH ends (the plates' edges at 1.246 and at 1.98), plus the silhouettes, mm².
static func drag_of(doc: AirframeDocument, build: Build) -> Dictionary:
	var sil := silhouettes_mm2(doc, build)
	var edges := float(sil["front_edges_mm2"])
	var rest := float(sil["front_mm2"]) - edges
	var cd_high := CD_FLAT_3D if plant == "high_uses_3d" else CD_FLAT_2D
	var cd := 1.10 if plant == "cd_1_10" else CD_FLAT_3D
	var tf := float(sil["tube_front_mm2"])
	var tt := float(sil["tube_top_mm2"])
	var t_lo := CD_FLAT_3D if plant == "tube_flat_cd" else CD_TUBE_LOW
	var t_hi := CD_FLAT_2D if plant == "tube_flat_cd" else CD_TUBE_HIGH
	var limit := CD_LIMIT
	var source := CD_SOURCE
	if is_tube_arm(build):
		source += "; " + TUBE_SOURCE
		var re_hi := tube_re(build, 22.0)
		var re_lo := tube_re(build, 2.0)
		if re_lo < TUBE_RE_LO or re_hi > TUBE_RE_HI:
			limit += "; tubes outside the tested range: NACA TN 3038 tested R 1.3e4-2.5e5, the %.0f mm tube flies R %.0f-%.0f (2-22 m/s)" % [tube_od_mm(build), re_lo, re_hi]
	return {"front_mm2": sil["front_mm2"], "front_edges_mm2": edges, "top_mm2": sil["top_mm2"],
		"tube_front_mm2": tf, "tube_top_mm2": tt,
		"front_low_m2": (cd * float(sil["front_mm2"]) + t_lo * tf) * 1e-6,
		"front_high_m2": (cd_high * edges + cd * rest + t_hi * tf) * 1e-6,
		"top_m2": (cd * float(sil["top_mm2"]) + t_lo * tt) * 1e-6,
		"top_high_m2": (cd * float(sil["top_mm2"]) + t_hi * tt) * 1e-6,
		"grey": grey_of(doc, build), "tag": TAG_SOURCED if plant == "limits_untagged" else TAG_ESTIMATE, "limit": limit, "source": source}


## Cd·A along the flow at a lean: the Build's own combination of its axes (front cos² + top sin²).
static func cda_at_lean_m2(front_m2: float, top_m2: float, lean_rad: float) -> float:
	if plant == "lean_ignored":
		return front_m2
	return front_m2 * cos(lean_rad) * cos(lean_rad) + top_m2 * sin(lean_rad) * sin(lean_rad)


## Even-odd x intervals of one plate (outline and holes) on the line y.
static func _row_intervals(rings: Array, y: float) -> Array:
	var xs: Array = []
	for ring in rings:
		var pts: PackedVector2Array = ring
		for i in pts.size():
			var a := pts[i]
			var b := pts[(i + 1) % pts.size()]
			if (a.y <= y) != (b.y <= y):
				xs.append(a.x + (y - a.y) * (b.x - a.x) / (b.y - a.y))
	xs.sort()
	var out: Array = []
	for i in range(0, xs.size() - 1, 2):
		out.append(Vector2(xs[i], xs[i + 1]))
	return out


## Plan area (mm²) of the union of `plates` inside the prop disc (centre, r) and outside the motor (r_in).
static func blocked_mm2(plates: Array, centre: Vector2, r: float, r_in: float) -> float:
	var ringsets: Array = []
	for p in plates:
		var rings: Array = [AirframeDocument.plate_plan_outline(p)]
		if plant != "holes_kept":
			for h in AirframeDocument.plate_holes(p):
				rings.append(PackedVector2Array(h))
		ringsets.append(rings)
	return union_mm2(ringsets, centre, r, 0.0 if plant == "motor_counted" else r_in)


## Area (mm²) of the union of `ringsets` (each one shape: outline then holes, even-odd) inside the circle (centre, r) and outside
## the circle (centre, r_in), by rows ROW_MM apart (midpoint rule).
static func union_mm2(ringsets: Array, centre: Vector2, r: float, r_in: float) -> float:
	# Row breaks at every vertex and at the circles' ends: between two breaks every interval end is linear in y, so the midpoint
	# rule is exact there for straight edges; the circles' chords are curved, so the bands are also cut to ROW_MM.
	var breaks: Array = [centre.y - r, centre.y + r]
	if r_in > 0.0:
		breaks.append_array([centre.y - r_in, centre.y + r_in])
	var y_lo := INF
	var y_hi := -INF
	for rings in ringsets:
		for ring in rings:
			for q in ring:
				breaks.append(q.y)
				y_lo = minf(y_lo, q.y)
				y_hi = maxf(y_hi, q.y)
	y_lo = maxf(y_lo, centre.y - r)
	y_hi = minf(y_hi, centre.y + r)
	if y_hi <= y_lo:
		return 0.0
	breaks = breaks.filter(func(v: float) -> bool: return v >= y_lo and v <= y_hi)
	breaks.append_array([y_lo, y_hi])
	breaks.sort()
	var rows: Array = []
	for i in breaks.size() - 1:
		var h: float = breaks[i + 1] - breaks[i]
		if h <= 1e-9:
			continue
		var n := int(ceil(h / (ROW_MM * 10.0 if plant == "coarse_rows" else ROW_MM)))
		for k in n:
			rows.append(Vector2(breaks[i] + (float(k) + 0.5) * h / float(n), h / float(n)))
	var total := 0.0
	for row in rows:
		var y: float = row.x
		var dy: float = row.y
		var half := sqrt(maxf(r * r - (y - centre.y) * (y - centre.y), 0.0))
		var dyc := y - centre.y
		var hole := sqrt(r_in * r_in - dyc * dyc) if absf(dyc) < r_in else -1.0
		var windows: Array = [Vector2(centre.x - half, centre.x + half)]
		if hole > 0.0:
			windows = [Vector2(centre.x - half, centre.x - hole), Vector2(centre.x + hole, centre.x + half)]
		var spans: Array = []
		for rings in ringsets:
			for iv in _row_intervals(rings, y):
				for w in windows:
					var a := maxf(iv.x, w.x)
					var b := minf(iv.y, w.y)
					if b > a:
						spans.append(Vector2(a, b))
		if plant == "overlap_double_counted":
			for s in spans:
				total += (s.y - s.x) * dy
			continue
		spans.sort_custom(func(u: Vector2, v: Vector2) -> bool: return u.x < v.x)
		var cur_a := -INF
		var cur_b := -INF
		for s in spans:
			if s.x > cur_b:
				if cur_b > cur_a:
					total += (cur_b - cur_a) * dy
				cur_a = s.x
				cur_b = s.y
			else:
				cur_b = maxf(cur_b, s.y)
		if cur_b > cur_a:
			total += (cur_b - cur_a) * dy
	return total


## Thrust lost over the arms: {state, tag, reason, fraction, loss, per_motor: [{name, fraction}]}. The mean over the motors.
static func blockage_of(doc: AirframeDocument, build: Build) -> Dictionary:
	var out := {"tag": TAG_GREY, "reason": "", "fraction": NAN, "loss": NAN, "per_motor": [], "source": BLOCK_SOURCE}
	if build == null or build.absent.has("propeller") or build.absent.has("motor"):
		out["reason"] = "fit a motor and a propeller"
		return out
	if doc.motors.is_empty():
		out["reason"] = "no motors on the drawing"
		return out
	var r := float(build.propeller["specs"]["diameter_inches"]) * 25.4 * 0.5
	# The motor itself is in the source's nominal case too: what lies under the stator (the motor's smallest published size) is not the arm's.
	var r_in := float(build.motor.get("specs", {}).get("stator_diameter_mm", 0.0)) * 0.5
	out["motor_r_mm"] = r_in
	out["prop_r_mm"] = r
	var disc := PI * r * r
	var plates := _flat_plates(doc)
	# Fabris Sec. II-D: the loss is a TRACTOR rotor's, whose slipstream runs down onto the arm; a pusher (below the arm, e.g. the
	# lower rotor of a coaxial pair) loses nothing, so it is not charged. A rotor is below when it sits under every flat plate.
	var floor_z := INF
	for p in plates:
		floor_z = minf(floor_z, AirframeDocument.plate_z_mm(p))
	var sum := 0.0
	for m in doc.motors:
		var c := AirframeDocument.point_of(m.get("position_mm", [0, 0]))
		var f := blocked_mm2(plates, c, r, r_in) / disc
		var charged := plant == "pushers_charged" or float(m.get("z_mm", 0.0)) >= floor_z
		out["per_motor"].append({"name": str(m.get("name", "")), "fraction": f, "charged": charged})
		if charged:
			sum += f
	# A drawing that carries one point per tip on a coaxial frame (the catalogue's arm drawing) stands for a pair: the drawn point is
	# the upper (tractor) rotor and each tip has a lower (pusher) partner under the arm, which is listed and not charged.
	var stacked := doc.motors.any(func(m: Dictionary) -> bool: return float(m.get("z_mm", 0.0)) < floor_z)
	if build.motors_per_arm() > 1 and not stacked:
		for i in doc.motors.size():
			var e: Dictionary = out["per_motor"][i]
			for level in range(1, build.motors_per_arm()):
				out["per_motor"].append({"name": "%s (lower)" % str(e["name"]), "fraction": e["fraction"], "charged": plant == "pushers_charged"})
				if plant == "pushers_charged":
					sum += float(e["fraction"])
	var frac := sum / float((out["per_motor"] as Array).size())
	out["fraction"] = frac
	if frac > BLOCK_MAX_FRACTION and plant != "past_data_not_grey":
		out["reason"] = "%.0f%% of the disc is blocked, past the largest measured blockage (75%%)" % (frac * 100.0)
		return out
	out["loss"] = (1.0 if plant == "slope_one" else 0.6 if plant == "slope_0_6" else BLOCK_SLOPE) * frac
	out["loss_high"] = (BLOCK_SLOPE if plant == "one_point_only" else BLOCK_SLOPE_HIGH) * frac
	out["tag"] = TAG_SOURCED if plant == "limits_untagged" else TAG_ESTIMATE
	out["limit"] = BLOCK_LIMIT
	return out


## A throwaway Build flying the given body Cd·A (top, front; m²) and losing `loss` of its thrust. Never the flown one.
static func costed_build(make: Callable, top_m2: float, front_m2: float, loss: float) -> Build:
	var b: Build = make.call()
	if b == null:
		return null
	b.drag_field_m2 = Vector3(b.drag_cda_m2.x, top_m2, front_m2)
	b._recompute()
	if loss > 0.0 and plant != "loss_not_flown":
		b.k_t *= 1.0 - loss
		b._throttle_limits.clear()
		b._ceiling_rpm_cache = -1.0
		b._bench_limits.clear()
		b._h_coeffs_cache = []
		b._top_speed_cache = []
	return b


## The whole item: {ok, reason, drag, blockage, lean_rad, cda_lean_low_m2, cda_lean_high_m2, flown_front_m2, flown_top_m2,
## ref (zero body drag, no loss) / flown (the sim's calibrated drag, no loss) / low / high: {top_kmh, flight_min},
## cost_kmh, cost_min: Vector2(low, high) AGAINST FLOWN; cost_zero_kmh, cost_zero_min: the same against zero drag; condition, flown_note}.
## `make` returns a fresh Build of the aircraft each call (DesignSession.build).
static func report_of(doc: AirframeDocument, make: Callable) -> Dictionary:
	var out := {"ok": false, "reason": ""}
	if doc == null:
		out["reason"] = "no drawn frame"
		return out
	var flown: Build = make.call()
	if flown == null:
		out["reason"] = "no aircraft"
		return out
	var drag := drag_of(doc, flown)
	var block := blockage_of(doc, flown)
	out["drag"] = drag
	out["blockage"] = block
	out["flown_front_m2"] = flown.drag_cda_m2.z
	out["flown_top_m2"] = flown.drag_cda_m2.y
	var missing := ["motor", "propeller", "battery"].filter(func(c: String) -> bool: return flown.absent.has(c))
	if not missing.is_empty():
		out["reason"] = "fit a %s" % " and a ".join(missing)
		return out
	var loss: float = 0.0 if block["tag"] == TAG_GREY else float(block["loss"])
	var loss_high: float = 0.0 if block["tag"] == TAG_GREY else float(block["loss_high"])
	var ref := costed_build(make, NO_DRAG_M2, NO_DRAG_M2, 0.0)
	# The reference the cost is quoted against: the sim's own flown drag (calibrated body Cd·A, no blockage). The zero-drag
	# figures stay as "ref", labelled, for comparison only: a frame with no drag does not exist.
	var flown_ref := costed_build(make, flown.drag_cda_m2.y, flown.drag_cda_m2.z, 0.0)
	if plant == "cost_against_zero":
		flown_ref = ref
	var low := costed_build(make, float(drag["top_m2"]), float(drag["front_low_m2"]), loss)
	var high := costed_build(make, float(drag.get("top_high_m2", drag["top_m2"])), float(drag["front_high_m2"]), loss_high)
	var figs := {}
	for key in ["ref", "flown", "low", "high"]:
		var b: Build = {"ref": ref, "flown": flown_ref, "low": low, "high": high}[key]
		figs[key] = {"top_kmh": b.top_speed_kmh(), "flight_min": b.flight_time_min()}
	out.merge(figs)
	out["lean_rad"] = float(low.top_speed_point()["lean_rad"])
	out["cda_lean_low_m2"] = cda_at_lean_m2(float(drag["front_low_m2"]), float(drag["top_m2"]), out["lean_rad"])
	out["cda_lean_high_m2"] = cda_at_lean_m2(float(drag["front_high_m2"]), float(drag.get("top_high_m2", drag["top_m2"])), out["lean_rad"])
	for pair in [["cost_kmh", "flown", "top_kmh"], ["cost_min", "flown", "flight_min"], ["cost_zero_kmh", "ref", "top_kmh"], ["cost_zero_min", "ref", "flight_min"]]:
		var base := float(figs[pair[1]][pair[2]])
		out[pair[0]] = Vector2(base - float(figs["low"][pair[2]]), base - float(figs["high"][pair[2]]))
	out["condition"] = CONDITION
	out["flown_note"] = FLOWN_NOTE
	out["blockage_counted"] = block["tag"] != TAG_GREY
	out["ok"] = true
	return out


## The report for a session's drawing (`doc`, default: the frame as the Arms tab reads it).
static func report(session: DesignSession, catalog: PartsCatalog, doc: AirframeDocument = null) -> Dictionary:
	if session == null or catalog == null:
		return {"ok": false, "reason": "no aircraft"}
	if doc == null:
		var inp := FrameTestReport.inputs_of(session, catalog)
		doc = inp.get("arms_doc")
		var shape: AirframeDocument = inp.get("shape_doc")
		# The catalogue's arm drawing is a fresh copy and carries no hardware or motors: borrow the shape drawing's.
		if doc != null and shape != null and not bool(inp.get("drawn", false)):
			if doc.hardware.is_empty():
				doc.hardware = shape.hardware
			if doc.motors.is_empty():
				doc.motors = shape.motors
	return report_of(doc, func() -> Build: return session.build(catalog))
