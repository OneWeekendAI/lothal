class_name ArmBeam
extends RefCounted
## One arm of an airframe, as a beam (airframe.md §4.2-§4.5) — the slice that replaces a guessed
## number with a computed one.
##
## ---------------------------------------------------------------------------
## WHY THIS FILE EXISTS AT ALL
## ---------------------------------------------------------------------------
##
## `VibrationModel.REFERENCE_RESONANCE_HZ := 180.0` is a guess, and its own comment says so. Every
## frame's resonance in Lothal today is a ratio to that one number. Because it is a guess,
## `RateTune.kd_ceiling_for` was deliberately left uncoupled from vibration: the mechanism is
## written, measured and reportable, but it is not allowed to move a gain, because moving a gain on
## an unmeasured anchor is inventing physics.
##
## Two attempts to pin the anchor down failed. LTHL-18 went looking for the mode in public blackbox
## logs and hit a wall that is not about effort — in normal flying the 1x line sweeps 155-235 Hz
## inside a single analysis frame, so no peak survives to be measured. LTHL-49 built an impact test
## instead, and it was never run against a real airframe.
##
## This file takes the third route, which is the one the airframe document is about: stop trying to
## MEASURE the resonance of a frame we only know six numbers about, and start COMPUTING it from a
## frame whose geometry we actually have. A carbon arm is a flat plate of constant thickness with a
## width that varies along its length. That is a tapered rectangular-section cantilever, and a
## tapered rectangular-section cantilever is a solved problem — no FEA, no meshing, no fitting.
##
## ---------------------------------------------------------------------------
## WHAT IS AND IS NOT CLAIMED
## ---------------------------------------------------------------------------
##
## §8's honesty tiers apply per output, and this class labels them at each returning function:
##
##   ENGINEERING-GRADE  tip deflection, k_tip, first-mode resonance, bending / net-section /
##                      bearing stress. Standard closed forms, correct physics, honestly +/-20%.
##   CHARACTERISTIC     torsion (see torsion_deg), and the root-fixity factor multiplying k_tip.
##                      Ranking only. No error bar, ever, until something is measured.
##
## The honest limit, stated up front and not in a footnote: this is the FIRST BENDING MODE OF ONE
## ARM, treated as rooted at the centre plate. A real frame also has plate modes, torsional modes,
## and a root that is a bolted joint rather than a fixture. Nothing here claims to find those.
##
## ---------------------------------------------------------------------------
## SCOPE OF THIS SLICE (A5)
## ---------------------------------------------------------------------------
##
## ArmBeam is standalone and is not wired into anything. `REFERENCE_RESONANCE_HZ` is still there and
## `VibrationModel` still hangs off it. That is deliberate: tests/test_arm_beam.gd ends with a
## CALIBRATION FINDING comparing this model's answer for the reference 5" build against the guessed
## 180 Hz, and the rewiring is a later step that wants that finding in hand first. A constant moved
## to agree with a guess would be worse than either of them alone.


# ---------------------------------------------------------------------------
# The one free constant
# ---------------------------------------------------------------------------

## ROOT FIXITY — AN ASSUMPTION, NOT A MEASUREMENT (§5.4).
##
## Everything above assumes the textbook cantilever: the arm's root does not move and does not
## rotate (the ideal clamp, the standard boundary condition of Euler-Bernoulli cantilever theory).
## A unibody plate is that case by definition. A bolted arm is, in reality, a little softer, because
## the bolts let the root rotate. FRAME-100 batch A: the earlier 0.85 for that softening had no
## source (no datasheet, test rig or log gives an effective fixity for a bolted carbon plate) and
## was removed. The factor is now 1.0 for bolted arms too, and the UI says the root is assumed
## ideally clamped. The real bolted arm is softer, so the computed mode is an UPPER bound.
## Kept as a named constant so a sourced value can drop in at one place.
const ROOT_FIXITY_BOLTED := 1.0
## ROOT_FIXITY_UNIBODY now lives in rust/src/frame_law.rs.

## In-plane shear modulus for a carbon plate, as a fraction of its quoted Young's modulus.
## CHARACTERISTIC and nothing better (§4.4). For an ISOTROPIC solid G = E/(2(1+nu)) puts this near
## 0.38; for a 0/90 laminate loaded in shear it is nowhere near that, because in-plane shear is
## carried by the MATRIX rather than by the fibres, and published G12 for a standard-modulus 0/90
## laminate sits around 4-5 GPa against a 70 GPa tensile modulus. 0.065 lands in that band.
##
## This is used ONLY by torsion_deg(), which returns a CHARACTERISTIC result and says so in its
## own docstring and in its returned dictionary. It may rank two arms. It may not be quoted.
## CHARACTERISTIC_SHEAR_FRACTION now lives in rust/src/frame_law.rs.

## Rayleigh's effective mass of a cantilever deflecting in its static tip-loaded shape (§4.3). Not
## a tuned number and not adjustable — 33/140 falls out of integrating the static deflection shape
## against the mass distribution, and the bare-beam test in tests/test_arm_beam.gd is what proves
## it is the right one (it puts f1 ~1.5% above the exact Euler-Bernoulli answer, as §4.3 predicts).
## RAYLEIGH_MASS_FRACTION now lives in rust/src/frame_law.rs.

## Sub-intervals per taper segment for the compliance integral. §4.2 asks for "~100 stations"; this
## is per SEGMENT and even (Simpson needs pairs), so a single-segment arm integrates over 121
## stations and a taper with kinks gets at least that many.
## STATIONS_PER_SEGMENT now lives in rust/src/frame_law.rs.


# ---------------------------------------------------------------------------
# Geometry
# ---------------------------------------------------------------------------

## Metres, root to tip along the arm's declared centreline (§10, open question 1: the centreline is
## authored on the plate, not inferred from its outline).
var length_m := 0.0

## The taper, as a piecewise-linear width profile: two parallel arrays, stations in increasing s
## with the first at 0 and the last at length_m, and the width at each. A single sample means a
## constant-width arm. Kept as the AUTHORED breakpoints rather than resampled, so that the
## quadrature can put panel boundaries exactly on the kinks — see compliance_integral().
##
## WHY TWO FLOAT64 ARRAYS AND NOT AN Array[Vector2], WHICH IS THE OBVIOUS SHAPE: Godot's Vector2 is
## 32-BIT. A 12 mm width stored in one comes back as 0.012000000104308128, a relative error of about
## 9e-9. That is invisible in a drawing and fatal to the exactness this file's tests depend on — the
## untapered-collapse regression is asserted at 1e-12 precisely so it can catch a bad quadrature,
## and a float32 round-trip on the geometry would swamp it at 1e-8 and make that test unable to tell
## a quantisation artefact from a broken integrator. Geometry that physics integrates is kept in
## doubles all the way through.
var profile_s_m := PackedFloat64Array()
var profile_b_m := PackedFloat64Array()
## The width the arm would have with no holes cut, at the same stations (empty when not measured off a drawing). `profile_b_m` is
## the NET width: material left after slots, pockets and holes. Used only to say whether a station sits in a cut.
var profile_gross_b_m := PackedFloat64Array()

## Metres. Constant, because a plate is one sheet at one thickness — that is not a simplification
## imposed on the model, it is what the object is (§0).
var thickness_m := 0.0

## Kilograms at the tip: motor + prop + mount hardware. §4.3's point is that this is no longer
## unpublished; the build already knows all three.
var tip_mass_kg := 0.0

var material_id := ""
var materials: FrameMaterials = null

## Degrees between the arm's axis and the sheet's 0 degree weave direction. Feeds
## FrameMaterials.modulus_at_angle_gpa, which is CHARACTERISTIC for an anisotropic material and
## exact-by-construction (one modulus at every angle) for a quasi-isotropic one. Defaults to 0 —
## an arm cut along the weave, which is what a sane CNC nest does.
var cut_angle_deg := 0.0

## false when nothing says which way this arm lies on the sheet (a stored profile from before the angle was kept). The beam
## then judges both directions and answers the WORSE: the lower strength and the 45-degree stiffness.
var weave_known := true

## Below this many degrees off the nearest weave axis an arm is rated along the weave (the 0/90 figure); at or above it, at
## 45 degrees. The nearer of the two sourced directions, never a blend: the Cut tab warns from the same angle.
const OFF_WEAVE_DEG := 22.5
const DIR_ANY := "any"
const DIR_ALONG := "0/90"
const DIR_45 := "45"
const DIR_UNKNOWN := "unknown"
const NOT_SOURCED_45 := "strength at 45 deg not sourced"
const WEAVE_UNKNOWN := "weave direction unknown"
## PRINTED AND MOULDED ARMS (item 19). How the part lay on the printer bed, saved per plate ("print_orientation"), default flat.
## WHICH WAY THE BENDING STRESS RUNS TO THE LAYERS (item 19b). An arm bent by a vertical push carries its bending stress along its
## own axis (sigma = M y / I acts along the beam), so the question is only the angle between the ARM'S AXIS and the bed plane:
##   flat:     the plate lies on the bed, so every arm's axis lies in the bed plane at ANY in-plane angle (an X frame's +-45 deg
##             arms included). The stress runs along the layers: the X-Y record. Bambu prints one "X-Y" bar figure and does not
##             separate X from Y, so the raster direction inside the layer cannot be told apart and is not modelled.
##   on edge / upright: the plate stands, so its plane is vertical and an arm at angle a to the edge it stands on rises at a to
##             the bed. Its stress crosses the layers at a. Only a = 0 (along the layers, X-Y) and a = 90 (across them, Z) have
##             bars. Which edge the plate stands on is fixed by the orientation (item 19c): ON EDGE stands the plate on its edge
##             along the plan's 0-degree axis, so that axis lies on the bed; UPRIGHT stands it on its edge along the 90-degree axis.
##             The two plan axes are 90 deg apart, so when one lies level the other STANDS VERTICAL: the old rule (`off_axis_deg`,
##             a mod 90) read 0 and 90 as the same, rating an on-edge plus frame's 90-deg arm X-Y (PAHT-CF 140 MPa) when its
##             stress runs straight across the layers (Z, 68 MPa), twice too strong. Per in-plate arm angle a (mod 180), with the
##             edge on the bed at angle e (0 on edge, 90 upright) and d = the arm's angle to that edge, 0..90:
##               d = 0  -> arm lies along the bed edge, in the layers:            X-Y
##               d = 90 -> arm perpendicular to the bed edge, runs up through Z:  Z
##               else   -> crosses the layers at d; no bar covers it:             GREY (never a blend, never X-Y or Z)
##             Hand check, PAHT-CF on edge, L 60 b 12 t 5 (F = sigma x 0.8333 mm^2): 0-deg arm 140 MPa -> 116.67 N; 90-deg arm
##             68 MPa -> 56.67 N. An off-axis arm (an X frame's 45 deg arm) is grey at either standing orientation.
## THE BENDING FIGURE. Where the maker's sheet gives a flexural strength (ISO 178, a bar broken in bending) it is the figure for
## an arm in bending, and it is read; the tensile record is read only where no flexural one is sourced, and the answer says so.
## A pull (a bolt splitting a plate) passes `load` "tension" and always reads the tensile record.
const ORIENT_FLAT := "flat"
const ORIENT_ON_EDGE := "on edge"
const ORIENT_UPRIGHT := "upright"
const ORIENTATIONS := [ORIENT_FLAT, ORIENT_ON_EDGE, ORIENT_UPRIGHT]
const DIR_XY := "X-Y"
const DIR_Z := "Z"
const DIR_LAYER_ANGLE := "at an angle to the layers"
## The plate model draws one flat plate at one thickness. A printed part with ribs, bosses or a solid body is not that shape.
const SHAPE_PLATE := "flat plate"
const SHAPE_RIBBED := "ribbed or solid"
const RIBBED_REASON := "not calculated: a ribbed or solid printed shape, and the plate model draws only a flat plate of one thickness"
## Item 19d: the SAVED words stay "flat" / "on edge" / "upright" (old files load to the same plate on the bed); the screen says what
## touches the bed. The plan's x axis runs left-right (AirframeDocument: plate u -> world X, right), so ON EDGE (0-deg axis on the
## bed) is the left-right edge and UPRIGHT (90-deg axis) the front-back edge.
const ORIENT_LABEL := {ORIENT_FLAT: "Flat (face on bed)", ORIENT_ON_EDGE: "Standing, left-right edge on bed",
	ORIENT_UPRIGHT: "Standing, front-back edge on bed"}
const ORIENT_NOTE := {
	ORIENT_FLAT: "Flat: the plate's face is on the bed, so every arm lies in the layers (X-Y).",
	ORIENT_ON_EDGE: "Standing on its left-right edge: left-right arms lie along the layers (X-Y); front-back arms run up across them (Z).",
	ORIENT_UPRIGHT: "Standing on its front-back edge: front-back arms lie along the layers (X-Y); left-right arms run up across them (Z)."}
## The per-plate note and tooltip text for a choice (one reader, so a test reads what the screen shows).
static func orient_note(orientation: String) -> String:
	var o := orientation
	if FrameMaterials.plant == "orient_notes_swapped":
		o = ORIENT_UPRIGHT if o == ORIENT_ON_EDGE else (ORIENT_ON_EDGE if o == ORIENT_UPRIGHT else o)
	return str(ORIENT_NOTE[o]) if ORIENT_NOTE.has(o) else ""


const ON_EDGE_NOTE := "printed standing on its left-right edge: a left-right arm is rated along the layers (X-Y), a front-back arm across them (Z); an arm at any other angle crosses the layers at that angle, and no bar is published for it, so it is not rated"
const UPRIGHT_NOTE := "printed standing on its front-back edge: a front-back arm is rated along the layers (X-Y), a left-right arm across them (Z); an arm at any other angle crosses the layers at that angle, and no bar is published for it, so it is not rated"
## The grey rule, said on screen. No source gives a tolerance (the maker publishes bars at 0 and 90 deg only), so none is taken:
## only arms along or across the standing edge are rated; the 1 deg below is the drawing's own rounding, not a material allowance.
const TOLERANCE_NOTE := "Only arms along or across the standing edge are rated (within 1 deg, the drawing's rounding); the maker publishes no bar for any angle between, so every other arm is grey."
const ON_AXIS_DEG := 1.0
const LOAD_BENDING := "bending"
const LOAD_TENSION := "tension"
const BASIS_FLEX := "flexural strength (ISO 178, a bar broken in bending)"
const BASIS_TENSILE := "tensile strength, because no flexural figure is sourced"
var print_orientation := ORIENT_FLAT
## Degrees, 0..180: the arm's own direction in plan (grip to tip from the plan's x axis, left-right), which a standing plate is
## rated by (item 19d). `cut_angle_deg` is folded mod 90 for the weave and cannot tell a 0-deg arm from a 90-deg one; NAN = not
## given, read `cut_angle_deg` instead (a hand-built beam).
var print_angle_deg := NAN
## Percent. The maker's bars were printed at the infill its `print_specimen` states; a part printed at any other infill is not rated.
var print_infill_pct := 100.0
var print_shape := SHAPE_PLATE

## Mutation hook for the 45-degree tests (item 22): "" in the app. Each name plants one known error so a test can prove it is caught.
static var plant := ""

## true when the arm is cut from the same sheet as the centre plate. Selects between the two root
## fixity values above and nothing else.
var unibody := false

## Anything structurally refusing to be analysed. Populated by validate(); a beam with errors will
## still answer, but with zeros rather than infinities, so a caller that ignores this gets an
## obviously wrong number rather than a plausible one.
var errors: Array[String] = []


static func make(
	p_length_m: float,
	p_stations_m: PackedFloat64Array,
	p_widths_m: PackedFloat64Array,
	p_thickness_m: float,
	p_material_id: String,
	p_materials: FrameMaterials,
	p_tip_mass_kg: float = 0.0
) -> ArmBeam:
	var beam := ArmBeam.new()
	beam.length_m = p_length_m
	beam.profile_s_m = p_stations_m.duplicate()
	beam.profile_b_m = p_widths_m.duplicate()
	beam.thickness_m = p_thickness_m
	beam.material_id = p_material_id
	beam.materials = p_materials
	beam.tip_mass_kg = p_tip_mass_kg
	beam.validate()
	return beam


## The common case, spelled so a caller does not have to build a one-element array to say
## "this arm is the same width all the way along".
static func uniform(
	p_length_m: float,
	p_width_m: float,
	p_thickness_m: float,
	p_material_id: String,
	p_materials: FrameMaterials,
	p_tip_mass_kg: float = 0.0
) -> ArmBeam:
	return ArmBeam.make(
		p_length_m,
		PackedFloat64Array([0.0, p_length_m]),
		PackedFloat64Array([p_width_m, p_width_m]),
		p_thickness_m, p_material_id, p_materials, p_tip_mass_kg
	)


func validate() -> void:
	errors.clear()
	if length_m <= 0.0:
		errors.append("length_m must be positive")
	if thickness_m <= 0.0:
		errors.append("thickness_m must be positive")
	if profile_b_m.is_empty():
		errors.append("width profile is empty")
	if profile_s_m.size() != profile_b_m.size():
		errors.append("width profile stations and widths differ in length")
	for i in range(profile_b_m.size()):
		# A zero-width station is a division by zero in the compliance integral, and physically it
		# is an arm that has been cut through. Refused rather than clamped: a clamp would answer a
		# question about a different arm.
		if profile_b_m[i] <= 0.0:
			errors.append("width profile has a non-positive width at s = %.4f m" % profile_s_m[i])
	if materials == null or materials.get_material(material_id).is_empty():
		errors.append("unknown material: %s" % material_id)


func is_valid() -> bool:
	return errors.is_empty()


# ---------------------------------------------------------------------------
# Section properties
# ---------------------------------------------------------------------------

## Width b(s) at station s, by linear interpolation between authored breakpoints. Clamped outside
## the profile rather than extrapolated: extrapolating a taper past its last authored point is how
## you get a negative width at the tip and a nonsense stiffness that still looks like a number.
func width_at(s: float) -> float:
	return FrameLaw.beam_width_at(profile_s_m, profile_b_m, s)


## Second moment of area, m^4. I(s) = b(s)*t^3/12 for a rectangle bending about its own centroid.
##
## THIS ONE LINE IS THE USER-FACING LESSON OF §4.2: thickness is CUBED and width is LINEAR. Going
## from a 2 mm to a 3 mm plate is 1.5^3 = 3.375x stiffer for 1.5x the mass; doubling the arm width
## is exactly 2x stiffer for exactly 2x the mass. Almost every builder reaches for a wider arm and
## almost every builder is wrong. tests/test_arm_beam.gd asserts both ratios EXACTLY, because they
## are exact — they are the definition, not an approximation of it.
func second_moment_at(s: float) -> float:
	return FrameLaw.beam_second_moment_at(profile_s_m, profile_b_m, thickness_m, s)


## Pa. E(theta) for the material this arm is cut from, at the angle it is cut at.
func youngs_modulus_pa() -> float:
	if materials == null:
		return 0.0
	# An arm whose direction is unknown takes the stiffness of the worse direction (45 degrees, the low point of E(theta)).
	if materials.process(material_id) == FrameMaterials.PROCESS_PRINTED:
		var ez := materials.modulus_z_gpa(material_id)
		if print_direction(print_orientation, plan_angle_deg()) == DIR_Z and FrameMaterials.plant != "z_modulus_ignored":
			return ez * 1.0e9 if is_finite(ez) else 0.0
		return materials.modulus_gpa(material_id) * 1.0e9
	var ang := cut_angle_deg if weave_known or plant == "unknown_not_worst" else 45.0
	if plant.contains("modulus_not_swapped"):
		ang = 0.0
	return materials.modulus_at_angle_gpa(material_id, ang) * 1.0e9


## Which way the arm is rated: DIR_ANY (no weave), DIR_ALONG, DIR_45 or DIR_UNKNOWN (judged both ways, the worse kept).
func weave_direction() -> String:
	if materials != null and materials.process(material_id) == FrameMaterials.PROCESS_PRINTED:
		return print_direction(print_orientation, plan_angle_deg())
	return direction_of(materials, material_id, cut_angle_deg, weave_known)


## Which printed-bar record an arm printed `orientation` reads for bending along its axis: X-Y flat or on edge, Z upright.
static func print_direction(orientation: String, angle_deg := 0.0) -> String:
	var along_layers := true
	if orientation != ORIENT_FLAT:
		along_layers = edge_angle_deg(orientation, angle_deg) < 45.0
	if FrameMaterials.plant == "edge_90_as_0":
		along_layers = orientation != ORIENT_UPRIGHT
	if FrameMaterials.plant == "z_along_layers":
		along_layers = not along_layers if orientation == ORIENT_FLAT else along_layers
	if FrameMaterials.plant == "xy_across_layers":
		along_layers = true
	return DIR_XY if along_layers else DIR_Z


## Degrees, 0..90: the angle between an arm at in-plate `angle_deg` and the edge a standing plate rests on (0-deg plan axis on
## edge, 90-deg plan axis upright). 0 = in the layers, 90 = straight across them. Flat plates return 0.
static func edge_angle_deg(orientation: String, angle_deg: float) -> float:
	if orientation == ORIENT_FLAT:
		return 0.0
	var e := 90.0 if orientation == ORIENT_UPRIGHT else 0.0
	var a := fposmod(angle_deg - e, 180.0)
	return minf(a, 180.0 - a)


## Degrees, 0..45: how far an in-plane direction is from the nearer plan axis.
static func off_axis_deg(angle_deg: float) -> float:
	var a := fposmod(angle_deg, 90.0)
	return minf(a, 90.0 - a)


## The print settings this beam was printed at, for `strength_at`.
func print_settings() -> Dictionary:
	return {"orientation": print_orientation, "infill_pct": print_infill_pct, "shape": print_shape}


## The same, for any part cut from `mid` at `angle_deg` to the weave (a joint's arm plate as much as a beam).
static func direction_of(mats: FrameMaterials, mid: String, angle_deg: float, known_dir: bool) -> String:
	if mats == null or not mats.is_anisotropic(mid):
		return DIR_ANY
	if plant.contains("direction_ignored"):
		return DIR_ALONG
	if not known_dir and plant != "unknown_not_worst":
		return DIR_UNKNOWN
	if not known_dir:
		return DIR_ALONG
	var a := fposmod(angle_deg, 90.0)
	return DIR_45 if minf(a, 90.0 - a) >= OFF_WEAVE_DEG - 1.0e-6 else DIR_ALONG


## The bending limit for this arm's direction on the sheet: `{mpa, known, tier, direction, reason}`. Along the weave (and for a
## material with no weave) it is the sheet's `strength_mpa` at the material's `strength_tier`, exactly as before; at 45 degrees it
## is the 45-degree tensile record (the LOWEST one), never the 0/90 figure; with the direction unknown it is the lower of the two,
## and NOT SOURCED when either is. A figure that is not sourced is `mpa` 0.0 and `known` false (grey), with the reason.
func strength_answer() -> Dictionary:
	var printed := materials != null and materials.process(material_id) == FrameMaterials.PROCESS_PRINTED
	return strength_at(materials, material_id, plan_angle_deg() if printed else cut_angle_deg, weave_known, print_settings())


## Degrees: the plan angle a printed arm is rated by (see `print_angle_deg`).
func plan_angle_deg() -> float:
	if is_finite(print_angle_deg) and FrameMaterials.plant != "plan_angle_folded":
		return print_angle_deg
	return cut_angle_deg


## `strength_answer` for any part cut from `material_id` at `cut_angle_deg` to the weave. `printing` ({orientation, infill_pct,
## shape}) is read only for a printed material; it defaults to a flat plate printed flat at 100 % infill.
static func strength_at(mats: FrameMaterials, mid: String, angle_deg: float, known_dir: bool, printing: Dictionary = {}) -> Dictionary:
	var out := {"mpa": 0.0, "known": false, "tier": "", "direction": DIR_ANY, "reason": "", "process": "", "note": "", "basis": ""}
	if mats == null:
		out["reason"] = "no material"
		return out
	var proc := mats.process(mid)
	out["process"] = proc
	if proc == FrameMaterials.PROCESS_UNKNOWN:
		out["reason"] = "not calculated: %s is not in the materials table, so it has no strength (never read as carbon)" % mid
		return out
	if proc == FrameMaterials.PROCESS_PRINTED:
		return _printed_strength(mats, mid, printing, out, angle_deg)
	if proc == FrameMaterials.PROCESS_MOULDED:
		out["note"] = mats.moulded_caveat(mid)
		# Bending reads the moulded bar's flexural record where one is sourced (BASF B3EG6: 180 MPa conditioned, ISO 178).
		var mflex := mats.strength(mid, "bending_strength", DIR_ANY)
		if str(printing.get("load", LOAD_BENDING)) != LOAD_TENSION and is_finite(float(mflex["value"])) and float(mflex["value"]) > 0.0 \
				and FrameMaterials.plant != "flex_ignored":
			out["mpa"] = float(mflex["value"])
			out["known"] = true
			out["tier"] = str(mflex.get("tier", ""))
			out["basis"] = BASIS_FLEX
			out["source_url"] = str(mflex.get("source_url", ""))
			return out
		out["basis"] = BASIS_TENSILE
	var dir := direction_of(mats, mid, angle_deg, known_dir)
	out["direction"] = dir
	var sheet_tier := str((mats.get_material(mid).get("catalog", {}) as Dictionary).get("strength_tier", ""))
	var along := mats.strength_mpa(mid)
	if dir == DIR_ANY or dir == DIR_ALONG:
		out["mpa"] = along
		out["known"] = along > 0.0
		out["tier"] = sheet_tier
		out["reason"] = "" if along > 0.0 else "no strength figure"
		return out
	var rec := mats.strength(mid, "tensile_strength" if plant != "offset_as_limit" else "tensile_first_damage", DIR_45)
	var at45 := float(rec["value"])
	if plant == "borrow_0_90" and is_nan(at45):
		at45 = along
	if is_nan(at45) or at45 <= 0.0:
		out["reason"] = NOT_SOURCED_45 if dir == DIR_45 else "%s, and the %s" % [WEAVE_UNKNOWN, NOT_SOURCED_45]
		return out
	# The 45-degree figure is a record of its own; whatever uses it carries the weaker of its tier and the sheet's.
	out["tier"] = _weaker_tier(str(rec.get("tier", "")), sheet_tier) if plant != "tag_lost" else str(rec.get("tier", ""))
	if dir == DIR_45 or along <= 0.0 or at45 <= along:
		out["mpa"] = at45
	else:
		out["mpa"] = along
		out["tier"] = sheet_tier
	out["known"] = true
	out["reason"] = WEAVE_UNKNOWN if dir == DIR_UNKNOWN else ""
	return out


## The printed path of `strength_at`: the tensile record for the direction the layers lie in, never `strength_mpa`, and grey (known
## false, with the reason) where the part is not the shape or the infill the maker's bars were.
static func _printed_strength(mats: FrameMaterials, mid: String, printing: Dictionary, out: Dictionary, angle_deg := 0.0) -> Dictionary:
	var orientation := str(printing.get("orientation", ORIENT_FLAT))
	var dir := print_direction(orientation, angle_deg)
	out["direction"] = dir
	if orientation == ORIENT_ON_EDGE:
		out["note"] = ON_EDGE_NOTE
	elif orientation == ORIENT_UPRIGHT:
		out["note"] = UPRIGHT_NOTE
	if str(printing.get("shape", SHAPE_PLATE)) != SHAPE_PLATE and FrameMaterials.plant != "ribbed_rated":
		out["reason"] = RIBBED_REASON
		return out
	# A standing plate: an arm off the plan axes crosses the layers at its angle (see the header), and no bar covers that.
	var off := edge_angle_deg(orientation, angle_deg)
	var tol := ON_AXIS_DEG if FrameMaterials.plant != "tolerance_10" else 10.0
	if orientation != ORIENT_FLAT and off > tol and off < 90.0 - tol and FrameMaterials.plant != "edge_angle_ignored":
		out["direction"] = DIR_LAYER_ANGLE
		out["reason"] = "not calculated: printed %s, this arm runs %d deg off the edge the plate stands on, so its bending stress crosses the layers at that angle; the maker publishes bars only along the layers (X-Y) and across them (Z)" % [str(ORIENT_LABEL[orientation]).to_lower(), roundi(off)]
		return out
	var tension := str(printing.get("load", LOAD_BENDING)) == LOAD_TENSION
	var rec := mats.strength(mid, "tensile_strength", dir)
	out["basis"] = BASIS_TENSILE
	if not tension and FrameMaterials.plant != "flex_ignored":
		var flex := mats.strength(mid, "bending_strength", dir)
		if is_finite(float(flex["value"])) and float(flex["value"]) > 0.0:
			rec = flex
			out["basis"] = BASIS_FLEX
	if tension:
		out["basis"] = "tensile strength (a pull)"
	if FrameMaterials.plant == "printed_reads_strength_mpa" and mats.strength_mpa(mid) > 0.0:
		rec = {"value": mats.strength_mpa(mid), "tier": "engineering"}
	var v := float(rec["value"])
	if is_nan(v) or v <= 0.0:
		out["reason"] = "not calculated: tensile strength %s (%s) not sourced" % [dir, "along the layers" if dir == DIR_XY else "across the layers"]
		return out
	var bars := float(mats.print_specimen(mid).get("infill_pct", NAN))
	var infill := float(printing.get("infill_pct", 100.0))
	if FrameMaterials.plant != "infill_ignored" and not (is_finite(bars) and absf(infill - bars) < 0.5):
		out["reason"] = ("not calculated: printed at %d %% infill, and the maker's bars were printed at %d %%; no figure is sourced for %d %%" % [roundi(infill), roundi(bars), roundi(infill)]) \
			if is_finite(bars) else "not calculated: the datasheet does not say how its bars were printed"
		return out
	out["mpa"] = v
	out["known"] = true
	out["tier"] = str(rec.get("tier", ""))
	out["source_url"] = str(rec.get("source_url", ""))
	return out


## MPa where the arm is rated at 45 degrees (or its direction is unknown) and the sheet has a 45-degree FIRST-DAMAGE record (the 0.2 %
## offset, `tensile_first_damage`); NAN otherwise. Its own labelled row beside the margin ("first damage at 45 deg"); it decides nothing,
## because the 0/90 figure it would be compared with is an ultimate.
func first_damage_mpa() -> float:
	var dir := weave_direction()
	if materials == null or not (dir == DIR_45 or dir == DIR_UNKNOWN):
		return NAN
	var v := float(materials.strength(material_id, "tensile_first_damage", DIR_45)["value"])
	return v if is_finite(v) and v > 0.0 else NAN


## A copy of this beam rated at `angle_deg` to the weave, the direction now known: how a frame whose weave is not given is judged both ways.
func at_angle(angle_deg: float) -> ArmBeam:
	var b := ArmBeam.make(length_m, profile_s_m, profile_b_m, thickness_m, material_id, materials, tip_mass_kg)
	for p in get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			b.set(str(p["name"]), get(str(p["name"])))
	b.cut_angle_deg = angle_deg
	b.weave_known = true
	b.validate()
	return b


## Pa, 0.0 when not sourced for this arm's direction (callers already read 0.0 as "not answerable here").
func rated_strength_pa() -> float:
	return float(strength_answer()["mpa"]) * 1.0e6


static func _weaker_tier(a: String, b: String) -> String:
	for t in [a, b]:
		if t.to_lower().contains("character") or t.to_lower().contains("estimat"):
			return t
	return b if b != "" else a


func root_fixity() -> float:
	return FrameLaw.beam_root_fixity(unibody)


# ---------------------------------------------------------------------------
# §4.2 Bending
# ---------------------------------------------------------------------------

## The compliance integral of §4.2, in 1/m^3:
##
##     C = integral_0^L  (L - s)^2 / I(s)  ds
##
## from which delta = (F/E) * C. Split out because it is the whole numerical content of this file
## and it deserves its own name and its own regression test.
##
## ---------------------------------------------------------------------------
## THE QUADRATURE, AND WHY THIS ONE
## ---------------------------------------------------------------------------
##
## COMPOSITE SIMPSON, applied SEGMENT BY SEGMENT of the authored width profile, with an even number
## of sub-intervals in each. Two properties earned it the job, and one of them is not about
## accuracy:
##
## 1. WHEN THE ARM IS UNTAPERED THE ANSWER IS EXACT, to floating point. b constant makes the
##    integrand (L-s)^2 * 12/(b*t^3), a QUADRATIC polynomial, and Simpson integrates cubics exactly.
##    So the collapse to the textbook delta = F*L^3/(3*E*I) is not "close" — it is the same number.
##    That matters because that collapse is this slice's regression test, and a regression test that
##    passes at 1e-3 cannot tell a good quadrature from a subtly wrong integrand. At 1e-12 it can.
##
## 2. KINKS LAND ON PANEL BOUNDARIES. b(s) is piecewise linear, so the integrand has a derivative
##    discontinuity at every breakpoint. Simpson's error bound assumes a smooth fourth derivative,
##    and a panel straddling a kink quietly loses its order. Integrating each linear segment
##    separately means no panel ever spans one, and the order is kept on every piece.
##
## Inside a tapered segment the integrand is quadratic-over-linear rather than polynomial, so there
## the rule is an approximation like any other — but a fourth-order one over 120 sub-intervals per
## segment, which is deep in the noise against the +/-20% the physics itself is quoted at. Gauss
## quadrature would be more accurate per station and would give up property 1's exactness; adaptive
## refinement would cost determinism, which a test suite values more than the last digit.
func compliance_integral() -> float:
	if not is_valid():
		return 0.0
	# Simpson per profile segment over (L - s)^2 / I(s): FrameLaw.beam_compliance_integral.
	return FrameLaw.beam_compliance_integral(profile_s_m, profile_b_m, thickness_m, length_m)











## Metres of tip deflection under a tip load of `force_n`. ENGINEERING-GRADE.
##
## Linear in F by construction — this is small-deflection beam theory, and a carbon arm that is
## deflecting non-linearly has already failed §4.5 and is not a stiffness question any more.
func tip_deflection_m(force_n: float) -> float:
	var modulus := youngs_modulus_pa()
	if modulus <= 0.0:
		return 0.0
	return force_n * compliance_integral() / modulus


## N/m. The arm as a spring at the motor mount: k = F/delta. ENGINEERING-GRADE with a
## CHARACTERISTIC root-fixity factor on it (§10, open question 4 — this is the mixed tier the
## document flags, and the honest reading is "engineering-grade shape, characteristic scale").
##
## THE ROOT FIXITY FACTOR IS APPLIED HERE AND NOWHERE ELSE. One multiplication, one place, so that
## anyone auditing the free constants can grep it and find one hit.
func k_tip_n_per_m() -> float:
	return FrameLaw.beam_k_tip(compliance_integral(), youngs_modulus_pa(), unibody)


# ---------------------------------------------------------------------------
# Mass
# ---------------------------------------------------------------------------

## Kilograms of the arm itself. Integrated over the same taper the stiffness is integrated over,
## which is the point of §0's rule: widen the arm on screen and BOTH the mass and the resonance
## move, because they are integrals of the same polygon.
##
## The width profile is piecewise linear, so its area is exact by trapezoid — no quadrature error
## and no reason to reach for one.
func arm_mass_kg() -> float:
	if not is_valid():
		return 0.0
	return plan_area_m2() * thickness_m * materials.density(material_id)


func plan_area_m2() -> float:
	return FrameLaw.beam_plan_area(profile_s_m, profile_b_m, length_m)


# ---------------------------------------------------------------------------
# §4.3 Resonance
# ---------------------------------------------------------------------------

## Hz. The arm's first bending mode, by Rayleigh's method (§4.3):
##
##     f1 = (1/2pi) * sqrt( k_tip / (m_tip + (33/140)*m_arm) )
##
## THIS IS THE NUMBER THIS WHOLE SLICE EXISTS FOR. It is what `REFERENCE_RESONANCE_HZ := 180.0`
## guesses, computed instead.
##
## Rayleigh works by assuming the mode shape is the STATIC deflected shape and equating peak kinetic
## and strain energy. That assumption is always slightly stiff — a static shape is not the true mode
## shape, and any assumed shape overestimates the frequency — which is why tests/test_arm_beam.gd
## checks the bare-beam case against the exact Euler-Bernoulli eigenvalue and expects to be a bit
## HIGH rather than merely "close". Being high in a KNOWN direction by a KNOWN amount is a much
## stronger statement about a model than being close in an unknown one.
##
## Two facts make this the right formula rather than a new one, and both are asserted rather than
## asserted-about:
##
##   1. TIP MASS DOMINANT (m_tip >> m_arm): k goes as 1/L^3, so f goes as L^-1.5. That is EXACTLY
##      the exponent `VibrationModel.ARM_LENGTH_EXPONENT` already uses, and whose comment goes out
##      of its way to say it is 1.5 and NOT the commonly quoted 2. The new model reproduces the old
##      model in the old model's own regime, from different premises. That is agreement, not
##      coincidence.
##   2. TIP MASS VANISHING: it degenerates to the bare cantilever's L^-2. The old model could not
##      express that case at all — it had no term for the arm's own mass.
##
## Reproducing the old law AND explaining its limit is the entire argument that this is right.
func resonance_hz() -> float:
	return FrameLaw.beam_resonance_hz(k_tip_n_per_m(), tip_mass_kg, arm_mass_kg())


# ---------------------------------------------------------------------------
# §4.4 Torsion
# ---------------------------------------------------------------------------

## Degrees of twist at the tip under motor drag torque T. **CHARACTERISTIC — RANKING ONLY.**
##
##     J ~= (1/3)*b*t^3        theta = T*L/(G*J)
##
## Note t^3 again: the same lesson as bending, in the axis a builder never thinks about.
##
## WHY THIS MAY NOT BE QUOTED, stated here and repeated in the returned dictionary so it cannot be
## lost on the way to a legend: G for a carbon plate in this loading is MATRIX-DOMINATED. The fibres
## barely participate; the resin does the work, and the resin's contribution depends on the layup,
## the cure and the resin system, none of which a builder knows and none of which the material table
## has a source for. CHARACTERISTIC_SHEAR_FRACTION above is a plausible band, not a measurement.
## The RANKING this produces — thinner plate twists much more, longer arm twists more — is sound,
## because those dependencies are geometric and G only scales the whole column.
##
## The thin-strip J is itself an approximation valid for b >> t, which is exactly the regime a plate
## arm is in; `characteristic` in the result is true regardless, so there is no aspect-ratio branch
## that could make this look quotable in some corner.
func torsion_deg(torque_nm: float) -> Dictionary:
	var t := FrameLaw.beam_torsion(torque_nm, youngs_modulus_pa(), plan_area_m2(), length_m,
		thickness_m)
	var twist_rad: float = t[0]
	var torsion_constant: float = t[1]
	var shear_modulus: float = t[2]
	return {
		"twist_deg": rad_to_deg(twist_rad),
		"torsion_constant_m4": torsion_constant,
		"shear_modulus_pa": shear_modulus,
		"tier": "characteristic",
		"tier_note": "ranking only; G for a carbon plate in torsion is matrix-dominated and unsourced",
	}


# ---------------------------------------------------------------------------
# §4.5 Strength
# ---------------------------------------------------------------------------

## Pa. Bending stress at station s under a tip load, for a rectangular section:
##
##     sigma = M*c/I = 6*M/(b*t^2),   M = F*(L - s)
##
## ENGINEERING-GRADE. Rises toward the ROOT on a constant-width arm because the moment arm does —
## which is why an arm that fails, fails at the root, and why §4.5 puts the root first.
##
## A taper toward the tip flattens this: it removes material exactly where the moment is small. That
## is the real reason arms are tapered, and it is a stress argument rather than the mass argument
## builders usually give for it.
func bending_stress_pa(force_n: float, s: float) -> float:
	return FrameLaw.beam_bending_stress(profile_s_m, profile_b_m, thickness_m, length_m, force_n, s)


## Pa. The same bending stress raised by the net section at a bolt hole of diameter `hole_d_m`:
##
##     sigma_net = sigma * b / (b - d)
##
## EXACT ARITHMETIC on the geometry (the load has to go through less material, in the ratio of the
## widths) and ENGINEERING-GRADE as a failure prediction. A bolt hole through a narrow arm is a real
## and common failure point; a 4 mm hole in a 12 mm arm is a 1.5x stress riser, which is a sentence
## worth putting in front of someone about to drill one.
##
## Returns 0 for a hole that consumes the section: that is not a stress, it is a cut arm, and
## reporting a very large number would imply the beam model still applies.
func net_section_stress_pa(force_n: float, s: float, hole_d_m: float) -> float:
	return FrameLaw.beam_net_section_stress(profile_s_m, profile_b_m, thickness_m, length_m,
		force_n, s, hole_d_m)


## Pa. Bearing stress where a bolt presses on the hole wall: sigma = F/(d*t). Carbon crushes around
## under-sized bolts long before the plate itself breaks, which is why this is its own load case and
## not a footnote to the last one.
func bearing_stress_pa(force_n: float, hole_d_m: float) -> float:
	return FrameLaw.beam_bearing_stress(force_n, hole_d_m, thickness_m)


## The §4.5 report: every stress above as a FRACTION of the material's published strength, because
## "this arm root reaches 40% of the plate's flexural strength" is a sentence a builder can act on
## and "218 MPa" is not.
##
## NOT a pass/fail, deliberately. The strength figure carries its own uncertainty, the load case is
## an assumption, and a boolean would hide both behind a colour.
##
## A material whose table declines to quote a strength (TPU) yields fractions of 0.0 and
## `strength_known` false — "not answerable here", never "fine".
func strength_report(force_n: float, hole_d_m: float = 0.0, s: float = 0.0) -> Dictionary:
	var answer := strength_answer()
	var strength_pa := float(answer["mpa"]) * 1.0e6
	var bending := bending_stress_pa(force_n, s)
	var net := net_section_stress_pa(force_n, s, hole_d_m) if hole_d_m > 0.0 else bending
	var bearing := bearing_stress_pa(force_n, hole_d_m) if hole_d_m > 0.0 else 0.0
	var known := strength_pa > 0.0
	return {
		"bending_stress_pa": bending,
		"net_section_stress_pa": net,
		"bearing_stress_pa": bearing,
		"strength_pa": strength_pa,
		"strength_known": known,
		"bending_fraction": bending / strength_pa if known else 0.0,
		"net_section_fraction": net / strength_pa if known else 0.0,
		"bearing_fraction": bearing / strength_pa if known else 0.0,
		"tier": "engineering-grade",
		"strength_tier": str(answer["tier"]),
		"strength_reason": str(answer["reason"]),
		"weave_direction": str(answer["direction"]),
	}


# ---------------------------------------------------------------------------
# The whole answer, in one dictionary
# ---------------------------------------------------------------------------

## Everything a bench or an overlay wants, with its tiers attached. Assembled rather than computed
## piecemeal by the caller so that no consumer can pick up the resonance without also picking up the
## label saying what may be claimed for it.
func summary(force_n: float = 10.0) -> Dictionary:
	return {
		"valid": is_valid(),
		"errors": errors.duplicate(),
		"length_m": length_m,
		"thickness_m": thickness_m,
		"root_width_m": width_at(0.0),
		"tip_width_m": width_at(length_m),
		"arm_mass_kg": arm_mass_kg(),
		"tip_mass_kg": tip_mass_kg,
		"youngs_modulus_pa": youngs_modulus_pa(),
		"k_tip_n_per_m": k_tip_n_per_m(),
		"tip_deflection_m": tip_deflection_m(force_n),
		"resonance_hz": resonance_hz(),
		"root_fixity": root_fixity(),
		"root_fixity_is_a_guess": true,
		"tier_deflection": "engineering-grade",
		"tier_resonance": "engineering-grade shape, characteristic root-fixity scale",
		"tier_torsion": "characteristic",
	}
