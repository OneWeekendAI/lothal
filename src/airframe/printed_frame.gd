class_name PrintedFrame
extends RefCounted
## Printed and moulded frames (frame item 19), the back end the tabs read. No UI here.
##
## A frame's process comes from its material (`FrameMaterials.process`): cut (carbon sheet, tube, bar), printed, moulded, or unknown.
## The strength and stiffness of each printed arm come from ArmBeam's printed path (the record for the direction its layers lie in);
## this class gathers, for every tab, what is NOT calculated for such a frame and why, so a tab greys that figure with the reason
## instead of showing a carbon-frame number. Nothing here invents a figure: every line is either a sourced record's caveat or a
## plain "not calculated" with the reason.

## Mutation hook for the item 19 checks: "" in the app.
static var plant := ""

const FIG_FATIGUE := "Fatigue life"
const FIG_WELD := "Strength at weld lines"
const FIG_LAYERS := "Layers splitting"
const FIG_CUT := "Cutting files"
const FIG_SPLIT_EDGE := "Plate splitting at bolts"
const FIG_RIBBED := "Strength of a ribbed or solid part"
const FIG_INFILL := "Strength at this infill"
const FIG_MATERIAL := "Every strength figure"
const FIG_AS_PRINTED := "Strength of a part that is not annealed"
const FIG_MOISTURE := "Strength after the part takes up moisture"
const MOISTURE_REASON := "dry bars; real parts absorb moisture and are weaker: not sourced how much. The figure shown is the dry bar's"


## `{process, material_id, material_name, infill_pct, bars, orientations: [{plate_index, name, orientation}], notes: [String],
## not_calculated: [{figure, reason}], cut_text}` for `doc`. `process` is FrameMaterials' word; a cut frame has no not-calculated
## lines from this class (its own tabs already say what they do not cover).
static func of(doc: AirframeDocument, mats: FrameMaterials) -> Dictionary:
	var mid := doc.material_id
	var proc := mats.process(mid) if mats != null else FrameMaterials.PROCESS_UNKNOWN
	var out := {"process": proc, "material_id": mid, "material_name": str(mats.get_material(mid).get("name", mid)) if mats != null else mid,
		"infill_pct": doc.print_infill_pct, "bars": mats.print_specimen(mid) if mats != null else {}, "orientations": [],
		"notes": [], "not_calculated": [], "cut_text": cut_text(proc)}
	var nc: Array = out["not_calculated"]
	if proc == FrameMaterials.PROCESS_UNKNOWN:
		nc.append({"figure": FIG_MATERIAL, "reason": "%s is not in the materials table, so no strength, stiffness or mass is read for it (never as carbon)" % mid})
		return out
	if proc == FrameMaterials.PROCESS_CUT:
		return out
	nc.append({"figure": FIG_FATIGUE, "reason": _not_sourced_reason(mats, mid, "fatigue_strength", "no fatigue figure is sourced for this material")})
	if proc == FrameMaterials.PROCESS_MOULDED:
		var caveat := mats.moulded_caveat(mid)
		if caveat != "" and plant != "caveat_lost":
			out["notes"].append(caveat)
		out["notes"].append(basis_note(mats, mid))
		nc.append({"figure": FIG_WELD, "reason": _not_sourced_reason(mats, mid, "weld_line_strength", "no weld-line figure is sourced, and where the weld lines fall is not published")})
		return out
	# Printed.
	var spec: Dictionary = out["bars"]
	if bool(spec.get("annealed", false)) and plant != "annealed_grey_missing":
		nc.append({"figure": FIG_AS_PRINTED, "reason": "not sourced: the maker's bars were %s before testing, and a part straight off the printer is not; how much weaker it is is not published. The figure shown is the annealed bar's" % str(spec.get("settings", "annealed")).get_slice("; ", 1).trim_prefix(" ")})
	if str(spec.get("tested_dry", "")) != "" and plant != "moisture_grey_missing":
		nc.append({"figure": FIG_MOISTURE, "reason": MOISTURE_REASON})
	out["notes"].append(basis_note(mats, mid))
	nc.append({"figure": FIG_LAYERS, "reason": "not predicted: the layer-to-layer bond of a part is not the maker's Z bar, and no peel figure is sourced"})
	var bars := float((out["bars"] as Dictionary).get("infill_pct", NAN))
	if not (is_finite(bars) and absf(doc.print_infill_pct - bars) < 0.5):
		nc.append({"figure": FIG_INFILL, "reason": ("printed at %d %% infill, and the maker's bars were printed at %d %%" % [roundi(doc.print_infill_pct), roundi(bars)]) if is_finite(bars) else "the datasheet does not say how its bars were printed"})
	var any_edge := false
	var any_ribbed := false
	for i in doc.plates.size():
		var plate: Dictionary = doc.plates[i]
		var o := AirframeDocument.plate_print_orientation(plate)
		out["orientations"].append({"plate_index": i, "name": str(plate.get("name", "plate %d" % (i + 1))), "orientation": o})
		any_edge = any_edge or o != ArmBeam.ORIENT_FLAT
		any_ribbed = any_ribbed or str(plate.get("print_shape", ArmBeam.SHAPE_PLATE)) != ArmBeam.SHAPE_PLATE
		if o == ArmBeam.ORIENT_ON_EDGE and not (out["notes"] as Array).has(ArmBeam.ON_EDGE_NOTE):
			out["notes"].append(ArmBeam.ON_EDGE_NOTE)
		if o == ArmBeam.ORIENT_UPRIGHT and not (out["notes"] as Array).has(ArmBeam.UPRIGHT_NOTE) and plant != "upright_note_lost":
			out["notes"].append(ArmBeam.UPRIGHT_NOTE)
	if any_edge_of(doc):
		out["notes"].append(ArmBeam.TOLERANCE_NOTE)
	if any_edge:
		nc.append({"figure": FIG_SPLIT_EDGE, "reason": "a plate printed standing on an edge: a bolt's pull crosses the layers at an angle no X-Y or Z figure covers"})
	if any_ribbed:
		nc.append({"figure": FIG_RIBBED, "reason": ArmBeam.RIBBED_REASON.trim_prefix("not calculated: ")})
	if plant == "grey_missing" and not nc.is_empty():
		nc.remove_at(0)
	return out


## The Build tab for a printed, moulded or unknown-material frame: what the build guide covers (`covers`, one sentence), and what it
## does not, as grey items `[{figure, reason}]`. Freefly's table is standard bolts into METALLIC threads by the clamped material, so
## a screw into a heat-set insert or straight into a printed or moulded hole gets no torque: no insert maker or printer maker opened
## gives one. Nothing here is a figure; an empty array for a cut frame.
const FIG_INSERT_TORQUE := "Screw torque into a heat-set insert"
const FIG_PLASTIC_THREAD := "Screw torque into a printed or moulded thread"
const FIG_INSERT_FIT := "Heat-set insert hole and setting heat"
const FIG_CARBON_STEPS := "Carbon cutting, sanding and edge sealing"


static func any_edge_of(doc: AirframeDocument) -> bool:
	for plate in doc.plates:
		if AirframeDocument.plate_print_orientation(plate) != ArmBeam.ORIENT_FLAT:
			return true
	return false


## `[{name, plate_index, angle_deg, direction, words}]`, one per measurable arm: the direction its bending stress runs to the layers
## (X-Y along, Z across, or at an angle and not rated), read from the arm's own beam as the strength figures are.
static func arm_directions(doc: AirframeDocument, mats: FrameMaterials) -> Array:
	var rows: Array = []
	for a in ArmStrength.arm_set(doc, mats)["arms"]:
		var beam := a["beam"] as ArmBeam
		var dir := str(beam.strength_answer().get("direction", ""))
		if plant == "arm_dir_folded":
			dir = ArmBeam.print_direction(beam.print_orientation, beam.cut_angle_deg)
		rows.append({"name": str(a["name"]), "plate_index": int(a["plate_index"]), "angle_deg": beam.plan_angle_deg(),
			"direction": dir, "words": direction_words(dir)})
	return rows


static func build_covers(proc: String) -> String:
	if proc == FrameMaterials.PROCESS_CUT:
		return ""
	return "The guide covers the assembly order, each screw's count, size, length and tool, the build checks, and a torque only where a screw threads into metal (Freefly's table). It gives no thread lock on a joint with a printed or moulded part."


static func build_not_covered(proc: String) -> Array:
	if proc == FrameMaterials.PROCESS_CUT:
		return []
	var out: Array = [
		{"figure": FIG_INSERT_TORQUE, "reason": "no sourced torque: Freefly's table covers metallic threads only, and no insert maker opened publishes a screw torque for an insert set in plastic"},
		{"figure": FIG_PLASTIC_THREAD, "reason": "no sourced torque: a screw cutting its own thread in a printed or moulded hole is not in any table opened; tighten by hand-feel"},
		{"figure": FIG_INSERT_FIT, "reason": "not given: the hole size and iron temperature depend on the insert and the plastic, and none is sourced here"},
		{"figure": FIG_CARBON_STEPS, "reason": "not part of this frame: nothing is cut, so the carbon steps do not apply"},
	]
	return out


## What the Cut tab says for a frame of this process ("" for a cut frame: the Cut tab is its own page).
static func cut_text(proc: String) -> String:
	match proc:
		FrameMaterials.PROCESS_PRINTED:
			return "This frame is printed, so nothing is cut. Its print files come from the Print tab." if plant != "cut_for_printed" else ""
		FrameMaterials.PROCESS_MOULDED:
			return "This frame is moulded, so nothing is cut. A moulded frame is made in the maker's tool; there are no cutting files."
		FrameMaterials.PROCESS_UNKNOWN:
			return "The frame's material is not in the materials table, so no cutting files are made for it."
	return ""


## The line that says which figure a bending arm is rated on: the flexural bar where the sheet gives one, else the tensile bar.
static func basis_note(mats: FrameMaterials, mid: String) -> String:
	var a := ArmBeam.strength_at(mats, mid, 0.0, true)
	if plant == "basis_missing":
		return ""
	if str(a["basis"]) == ArmBeam.BASIS_FLEX:
		return "Arm bending is rated on the maker's flexural strength (ISO 178, a bar broken in bending), not the tensile figure."
	return "Arm bending is rated on the maker's tensile strength: no flexural strength (ISO 178) is sourced for this material."


static func _not_sourced_reason(mats: FrameMaterials, mid: String, property: String, fallback: String) -> String:
	var note := mats.not_sourced_note(mid, property, "any")
	return "not sourced: " + (note if note != "" else fallback)


## "X-Y, along the layers" / "Z, across the layers": the direction a printed arm's figure was read in, in words.
static func direction_words(direction: String) -> String:
	match direction:
		ArmBeam.DIR_XY:
			return "X-Y, along the layers"
		ArmBeam.DIR_Z:
			return "Z, across the layers"
		ArmBeam.DIR_LAYER_ANGLE:
			return "at an angle to the layers, not rated"
	return ""


## The direction line for a set of beams: one phrase when they agree, each plate's phrase when not; "" for a carbon or unknown frame.
static func direction_line(beams: Array) -> String:
	var seen: Array = []
	for m in beams:
		var b = (m as Dictionary).get("beam", null) if m is Dictionary else m
		if not (b is ArmBeam):
			continue
		var beam := b as ArmBeam
		if beam.materials == null or beam.materials.process(beam.material_id) != FrameMaterials.PROCESS_PRINTED:
			continue
		var w := direction_words(str(beam.strength_answer().get("direction", "")))
		if w != "" and not seen.has(w):
			seen.append(w)
	return "" if seen.is_empty() else "Printed arms are rated " + " and ".join(seen) + "."
