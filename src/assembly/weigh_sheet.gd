class_name WeighSheet
extends RefCounted
## THE SCALE: one sheet that lists every gram of a build, so the total includes the small stuff nobody weighs and the
## builder can correct any line with what their real scale says.
##
## It does not keep a second mass model. `lines()` itemises the SAME masses `Build.mass_parts()` places (motors, props,
## frame, packs, boards, optional components, harness, payload, guards, mounts, printed parts), plus the lines this slice
## added to both (signal wires, frame hardware), and `Build.mass_parts()` adds the builder's corrections on top. So
## `total_g(build)` equals `build.all_up_weight_g()` and a test holds the two to each other.
##
## Source tags: catalog (a published figure), derived (physics from a geometry or count), estimate (a labelled guess),
## measured (the builder's own scale; replaces the model figure for that line).
##
## Builder liberty: a measured value replaces a line, an adjustment adds +/- grams with a note. Neither is clamped; a
## measured value more than WARN_FRACTION off the model is WARNED about. Only a negative or non-finite measured value
## is refused (a mass below zero is not a mass). Edits persist in `Harness.WEIGH_SHEET` (see there).

const GROUPS := ["frame", "propulsion", "electronics", "power", "wiring", "hardware", "payload", "sundries"]
const SOURCES := ["catalog", "derived", "estimate", "measured"]
## A measured line this far from the model figure draws a warning (never a refusal).
const WARN_FRACTION := 0.25

# ---------------------------------------------------------------------------
# Constants for the lines the mass model did not count before. One place, with units.
# ---------------------------------------------------------------------------

## Signal wiring per optional component: [conductors, AWG, run length mm]. Class-typical for a 5" build (a camera
## harness is 4 conductors of 26 AWG about 80 mm; a GPS lead is 4 of 28 AWG about 100 mm; a buzzer is 2). The copper and
## jacket mass is WireGauge.mass_g (annealed copper 8.96 g/cm3 plus a silicone jacket, anchored to a published 18 AWG
## figure), so there is no second wire density here. The LENGTHS are estimates and say so in each line's basis.
## A component's own published mass may already include a short pigtail; the run here is the wire the BUILDER solders.
const SIGNAL_RUNS := {
	"camera": [4, 26, 80.0],
	"vtx": [4, 26, 70.0],
	"receiver": [4, 26, 80.0],
	"gps": [4, 28, 100.0],
	"buzzer": [2, 26, 60.0],
}

## Frame hardware (HardwareMass formulas; per-item mass from geometry and density, counts class-typical).
const STEEL_DENSITY_KG_M3 := 7850.0
const ALUMINIUM_DENSITY_KG_M3 := 2700.0
## Motor mounting screws per motor, and the fastener size by the frame's largest prop. [thread d, shank len, head d, head h] mm,
## ISO 7380 button heads (the low head hobby builds use). HardwareMass models the head as a plain cylinder, a slight over-estimate.
const MOTOR_SCREWS_PER_MOTOR := 4
const SCREW_M3_MOTOR := [3.0, 5.0, 5.7, 1.65]
const SCREW_M2_MOTOR := [2.0, 4.0, 3.8, 1.3]
## Stack: four standoffs (hex, across flats, bore, length mm) and a screw at each end of each.
const STACK_STANDOFFS := 4
const STACK_STANDOFF_M3 := [5.0, 3.0, 20.0]
const STACK_STANDOFF_M2 := [4.0, 2.0, 8.0]
const STACK_SCREW_M3 := [3.0, 6.0, 5.7, 1.65]
const STACK_SCREW_M2 := [2.0, 5.0, 3.8, 1.3]
const SMALL_FRAME_MAX_PROP_IN := 2.5


# ---------------------------------------------------------------------------
# The lines
# ---------------------------------------------------------------------------

static func _line(id: String, group: String, name: String, mass_g: float, source: String, basis: String) -> Dictionary:
	return {"id": id, "group": group, "name": name, "mass_g": mass_g, "model_g": mass_g, "source": source, "basis": basis}


## The model's lines, no builder edits applied. Every line has id, group, name, mass_g (== model_g here), source, basis.
static func model_lines(b: Build) -> Array:
	var out: Array = []
	var n_motors := b.motor_count()
	out.append(_line("frame", "frame", str(b.frame.get("name", "Frame")), float(b.frame["mass_g"]), "catalog",
		"published frame mass (any arm joints included)"))
	if not (b.absent.has("motor") and b.absent.has("propeller")):
		out.append(_line("motors", "propulsion", "Motors", float(b.motor["mass_g"]) * n_motors, "catalog",
			"%d x %.1f g" % [n_motors, float(b.motor["mass_g"])]))
		out.append(_line("props", "propulsion", "Propellers", float(b.propeller["mass_g"]) * n_motors, "catalog",
			"%d x %.1f g" % [n_motors, float(b.propeller["mass_g"])]))
	if not b.guard.is_empty():
		var g_total := 0.0
		for gi in b.geometry.count:
			var pm := PropGuard.as_part_mass(b.guard.get("specs", {}), b.geometry.position_at(gi, b.arm_m))
			if pm != null:
				g_total += pm.mass_kg * 1000.0
		if g_total > 0.0:
			out.append(_line("guards", "propulsion", "Prop guards", g_total, "catalog", "guard part, one per motor position"))
	if not b.mount.is_empty():
		var mount_kg := SoftMount.mount_mass_kg(float(b.assembly_value("soft_mount_m")), SoftMount.spec_from_part(b.mount))
		if mount_kg > 0.0:
			out.append(_line("soft_mounts", "propulsion", "Soft mounts", mount_kg * 1000.0 * b.geometry.count, "derived",
				"grommet set from its thickness, one per motor position"))
	var printed_g := 0.0
	for pm in ArmGuard.part_masses(b, b.printing) + GpsMast.part_masses(b, b.printing) + BatteryPad.part_masses(b, b.printing):
		printed_g += (pm as PartMass).mass_kg * 1000.0
	if printed_g > 0.0:
		out.append(_line("printed", "frame", "Printed parts", printed_g, "derived", "fitted in the Printed room, from their geometry"))

	var primary := b._primary_pack()
	out.append(_line("pack", "power", str(primary.get("name", "Battery")), 0.0 if b.absent.has("battery") else float(primary["mass_g"]),
		"catalog", "published pack mass (lead and plug included by the maker)"))
	for k in b.battery_extras.size():
		var extra: Dictionary = b.battery_extras[k]
		out.append(_line("pack_%d" % (k + 2), "power", str(extra.get("name", "Battery %d" % (k + 2))), float(extra["mass_g"]), "catalog",
			"second/extra pack"))
	if not b.absent.has("flight_controller"):
		out.append(_line("fc", "electronics", str(b.fc.get("name", "Flight controller")), b.fc_mass_g(), "catalog", "published board mass"))
	if not b.absent.has("esc"):
		out.append(_line("esc", "electronics", str(b.esc.get("name", "ESC")), b.esc_mass_g(), "catalog", "published board mass"))
	for category in Build.OPTIONAL_COMPONENTS:
		if b.components.has(category):
			var c: Dictionary = b.components[category]
			out.append(_line(category, "electronics", str(c.get("name", category)), float(c.get("mass_g", 0.0)), "catalog", "published mass"))
		var extras: Array = b.extra_components.get(category, [])
		for j in extras.size():
			var e: Dictionary = extras[j]
			out.append(_line("%s_%d" % [category, j + 2], "electronics", "%s %d" % [str(e.get("name", category)), j + 2],
				float(e.get("mass_g", 0.0)), "catalog", "published mass"))

	var h := b.harness
	var has_pack := not b.absent.has("battery")
	var awg_main := int(h.value(Harness.MAIN_LEAD_AWG, b))
	var awg_motor := int(h.value(Harness.MOTOR_LEAD_AWG, b))
	out.append(_line("connector", "power", "Connector", h.connector_mass_g(b) if has_pack else 0.0, "catalog",
		"aircraft-side half of the pair"))
	out.append(_line("main_lead", "wiring", "Main lead", h.main_lead_mass_g(b) if has_pack else 0.0, "derived",
		"%d AWG x %.0f mm x %d conductors, copper+silicone" % [awg_main, float(h.value(Harness.MAIN_LEAD_LENGTH_MM, b)), Harness.MAIN_LEAD_CONDUCTORS]))
	out.append(_line("motor_leads", "wiring", "Motor leads", h.motor_lead_mass_g(b) * n_motors, "derived",
		"%d AWG, %d x %d conductors, wire the motor did not bring" % [awg_motor, n_motors, Harness.MOTOR_LEAD_CONDUCTORS]))
	out.append(_line("capacitor", "power", "Capacitor", h.capacitor_mass_g(b), "catalog", "published mass"))
	var straps := h.strap_mass_g(b)
	if h.straps_authored() and not has_pack:
		straps = 0.0
	out.append(_line("straps", "hardware", "Battery straps", straps, "catalog", "%d x strap" % h.strap_count(b)))
	out.append(_line("sundries", "sundries", "Solder, shrink, tape, ties", h.sundries_mass_g(b), "estimate",
		"labelled estimate; nobody weighs it"))

	for d in derived_lines(b):
		var l: Dictionary = d.duplicate()
		l.erase("position")
		out.append(l)

	if b.payload_mass_g > 0.0:
		out.append(_line("payload", "payload", "Payload", b.payload_mass_g, "estimate", "class/survey payload lump"))
	if b.payload_part_mass_g() > 0.0:
		out.append(_line("payload_part", "payload", "Payload (%s)" % String(b.payload_part["name"]), b.payload_part_mass_g(), "catalog",
			"fitted payload part"))
	return out


## The lines this slice added to the mass model (signal wires, frame hardware), each with the `position` Build.mass_parts()
## places it at. Kept apart so mass_parts and the sheet read ONE list.
static func derived_lines(b: Build) -> Array:
	var out: Array = []
	var mounts := b.mount_points()
	for category in ["camera", "vtx", "receiver", "gps", "buzzer"]:
		if not b.components.has(category):
			continue
		var run: Array = SIGNAL_RUNS[category]
		var mass := int(run[0]) * WireGauge.mass_g(int(run[1]), float(run[2]) / 1000.0)
		var l := _line("wire_%s" % category, "wiring", "%s signal wire" % category.capitalize(), mass, "derived",
			"%d AWG x %.0f mm x %d conductors, copper+silicone (length is an estimate)" % [int(run[1]), float(run[2]), int(run[0])])
		l["position"] = b.component_centre_m(category, mounts)
		out.append(l)
	var small: bool = float(b.frame.get("specs", {}).get("max_prop_inches", 5.0)) <= SMALL_FRAME_MAX_PROP_IN
	var ms: Array = SCREW_M2_MOTOR if small else SCREW_M3_MOTOR
	var motor_screw := HardwareMass.screw_mass_g(ms[0], ms[1], ms[2], ms[3], STEEL_DENSITY_KG_M3)
	var n_screws := MOTOR_SCREWS_PER_MOTOR * b.motor_count()
	var ml := _line("hw_motor_screws", "hardware", "Motor screws", motor_screw * n_screws, "derived",
		"%d x M%d x %.0f mm steel screws, %.2f g each (count is class-typical)" % [n_screws, int(ms[0]), float(ms[1]), motor_screw])
	ml["position"] = Vector3.ZERO
	out.append(ml)
	var so: Array = STACK_STANDOFF_M2 if small else STACK_STANDOFF_M3
	var ss: Array = STACK_SCREW_M2 if small else STACK_SCREW_M3
	var standoff := HardwareMass.standoff_hex_mass_g(so[0], so[1], so[2], ALUMINIUM_DENSITY_KG_M3)
	var stack_screw := HardwareMass.screw_mass_g(ss[0], ss[1], ss[2], ss[3], STEEL_DENSITY_KG_M3)
	var stack_total := STACK_STANDOFFS * (standoff + 2.0 * stack_screw)
	var sl := _line("hw_stack", "hardware", "Stack standoffs and screws", stack_total, "derived",
		"%d x aluminium hex standoff %.0f mm (%.2f g) + %d x M%d screws (%.2f g)" % [
			STACK_STANDOFFS, float(so[2]), standoff, STACK_STANDOFFS * 2, int(ss[0]), stack_screw])
	var stack_seat := MountLayout.by_id(mounts, "stack")
	sl["position"] = stack_seat.position if stack_seat != null else Vector3.ZERO
	out.append(sl)
	return out


# ---------------------------------------------------------------------------
# Builder edits
# ---------------------------------------------------------------------------

## The sheet as the builder sees it: model lines with measured values applied, then the adjustment lines.
static func lines(b: Build) -> Array:
	var edits := b.harness.weigh_edits()
	var measured: Dictionary = edits["measured"]
	var out: Array = []
	for l in model_lines(b):
		if measured.has(l["id"]):
			l["mass_g"] = float(measured[l["id"]])
			l["source"] = "measured"
			l["basis"] = "your scale (model said %.2f g)" % float(l["model_g"])
		out.append(l)
	var i := 0
	for a in edits["adjustments"]:
		var g := float((a as Dictionary).get("grams", 0.0))
		var note := str((a as Dictionary).get("note", ""))
		var al := _line("adjustment_%d" % i, "sundries", "Adjustment: %s" % note if note != "" else "Adjustment", g, "measured",
			"builder's adjustment, +/- grams")
		al["model_g"] = 0.0
		out.append(al)
		i += 1
	return out


static func total_g(b: Build) -> float:
	var total := 0.0
	for l in lines(b):
		total += float(l["mass_g"])
	return total


## What the builder's edits add to the model: sum of (measured - model) over measured lines that exist, plus the
## adjustments. `Build.mass_parts()` places this as one labelled part at the origin. 0.0 with no edits.
static func correction_g(b: Build) -> float:
	var edits := b.harness.weigh_edits()
	if (edits["measured"] as Dictionary).is_empty() and (edits["adjustments"] as Array).is_empty():
		return 0.0
	var total := 0.0
	for l in lines(b):
		total += float(l["mass_g"]) - float(l["model_g"])
	return total


## Warnings: a measured line more than WARN_FRACTION off the model, a measured id that names no line, a total at or
## below zero. Strings, for the sheet and the op; nothing here changes a mass.
static func warnings(b: Build) -> Array[String]:
	var out: Array[String] = []
	var edits := b.harness.weigh_edits()
	var known := {}
	for l in model_lines(b):
		known[l["id"]] = l
	for id in edits["measured"]:
		if not known.has(id):
			out.append("measured value for '%s' matches no line on this build and is ignored" % id)
			continue
		var model := float(known[id]["model_g"])
		var got := float(edits["measured"][id])
		if absf(got - model) > WARN_FRACTION * maxf(absf(model), 1e-9):
			out.append("%s: your scale says %.2f g, the model says %.2f g (%+.0f%%): check the part, or the scale" % [
				known[id]["name"], got, model, (got - model) / maxf(absf(model), 1e-9) * 100.0])
	if total_g(b) <= 0.0:
		out.append("the sheet totals %.2f g: nothing can fly at zero mass" % total_g(b))
	return out


## Sets a measured value (grams) for a line id. Refuses only a negative or non-finite number. Returns {ok, error?}.
static func set_measured(edits: Dictionary, id: String, grams: float) -> Dictionary:
	if is_nan(grams) or is_inf(grams) or grams < 0.0:
		return {"ok": false, "error": "a measured mass must be a number of grams, zero or more"}
	(edits["measured"] as Dictionary)[id] = grams
	return {"ok": true}


static func clear_measured(edits: Dictionary, id: String) -> void:
	(edits["measured"] as Dictionary).erase(id)


## Appends or replaces adjustment `index` (-1 appends). Any finite grams, + or -.
static func set_adjustment(edits: Dictionary, grams: float, note: String, index := -1) -> Dictionary:
	if is_nan(grams) or is_inf(grams):
		return {"ok": false, "error": "an adjustment must be a finite number of grams"}
	var entry := {"grams": grams, "note": note}
	var list: Array = edits["adjustments"]
	if index >= 0 and index < list.size():
		list[index] = entry
	else:
		list.append(entry)
	return {"ok": true}


## {"lines": [...], "total_g", "model_total_g", "warnings": [...]} - what the op and the snapshot carry.
static func report(b: Build) -> Dictionary:
	var ls := lines(b)
	var rows: Array = []
	var model_total := 0.0
	for l in ls:
		rows.append({"id": l["id"], "group": l["group"], "name": l["name"], "mass_g": l["mass_g"], "source": l["source"], "basis": l["basis"]})
		model_total += float(l["model_g"])
	return {"lines": rows, "total_g": total_g(b), "model_total_g": model_total, "warnings": warnings(b)}
