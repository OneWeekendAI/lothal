class_name WeighSheet
extends RefCounted
## THE SCALE: one sheet that lists every gram of a build, so the total includes the small stuff nobody weighs and the
## builder can correct any line with what their real scale says.
##
## It does not keep a second mass model. `lines()` itemises the SAME masses `Build.mass_parts()` places (motors, props,
## frame, packs, boards, optional components, harness, payload, guards, mounts, printed parts), plus the lines this slice
## added to both (motor screws from data/parts/hardware.json, and 0 g "not sourced" lines), and `Build.mass_parts()` adds the builder's corrections on top. So
## `total_g(build)` equals `build.all_up_weight_g()` and a test holds the two to each other.
##
## Source tags: catalog (a figure whose part record carries a real source; SourceTag.truth decides, not the category), derived (physics from a geometry or count), estimate (a labelled guess),
## measured (the builder's own scale; replaces the model figure for that line).
##
## Builder liberty: a measured value replaces a line, an adjustment adds +/- grams with a note. Neither is clamped; a
## measured value more than WARN_FRACTION off the model is WARNED about. Only a negative or non-finite measured value
## is refused (a mass below zero is not a mass). Edits persist in `Harness.WEIGH_SHEET` (see there).

const GROUPS := ["frame", "propulsion", "electronics", "power", "wiring", "hardware", "payload", "sundries"]
const SOURCES := ["catalog", "derived", "estimate", "measured", "not sourced"]
## A measured line this far from the model figure draws a warning (never a refusal).
const WARN_FRACTION := 0.25

# ---------------------------------------------------------------------------
# Constants for the lines the mass model did not count before. One place, with units.
# ---------------------------------------------------------------------------

## Every small-hardware number lives in data/parts/hardware.json with its URL and access date. Nothing is guessed here:
## an item without a published source is a visible "not sourced" line at 0 g, so it never moves the total.
const HARDWARE_PATH := "res://data/parts/hardware.json"
static var _hardware := {}


static func hardware() -> Dictionary:
	if _hardware.is_empty():
		var f := FileAccess.open(HARDWARE_PATH, FileAccess.READ)
		_hardware = JSON.parse_string(f.get_as_text())
	return _hardware


# ---------------------------------------------------------------------------
# The lines
# ---------------------------------------------------------------------------

## The tag a catalogue part's mass really has: "catalog" only when its record carries a real source for it, "estimate" when
## the record calls itself representative / class-typical / ROUGH / estimated or names no source (SourceTag.truth).
static func part_source(record: Dictionary) -> String:
	return "catalog" if SourceTag.truth("catalog", record) == SourceTag.SOURCED else "estimate"


## [source, basis] of a pack's mass, from the tag its battery card shows.
static func pack_mass_line(record: Dictionary) -> Array:
	var tag := BatteryCard.mass_tag(record)
	if tag == SourceTag.UNTAGGED:
		return ["estimate", "your own figure for the pack mass"]
	if BatteryCard.is_designed(record):
		return ["derived" if tag == SourceTag.DERIVED else "estimate",
			"worked out by the app from the cells, lead and plug; the wrap allowance is an estimate"]
	if tag == SourceTag.SOURCED:
		return ["catalog", "published pack mass (lead and plug included by the maker)"]
	if tag == SourceTag.DERIVED:
		return ["derived", "pack mass worked out from published figures, lead and plug included"]
	if tag == SourceTag.MEASURED:
		return ["measured", "measured pack mass, lead and plug included"]
	return ["estimate", "estimated pack mass, lead and plug included"]


static func _line(id: String, group: String, name: String, mass_g: float, source: String, basis: String) -> Dictionary:
	return {"id": id, "group": group, "name": name, "mass_g": mass_g, "model_g": mass_g, "source": source, "basis": basis}


## The model's lines, no builder edits applied. Every line has id, group, name, mass_g (== model_g here), source, basis.
static func model_lines(b: Build) -> Array:
	var out: Array = []
	var n_motors := b.motor_count()
	out.append(_line("frame", "frame", str(b.frame.get("name", "Frame")), float(b.frame["mass_g"]), part_source(b.frame),
		"published frame mass (any arm joints included)"))
	if not (b.absent.has("motor") and b.absent.has("propeller")):
		out.append(_line("motors", "propulsion", "Motors", float(b.motor["mass_g"]) * n_motors, part_source(b.motor),
			"%d x %.1f g" % [n_motors, float(b.motor["mass_g"])]))
		out.append(_line("props", "propulsion", "Propellers", float(b.propeller["mass_g"]) * n_motors, part_source(b.propeller),
			"%d x %.1f g" % [n_motors, float(b.propeller["mass_g"])]))
	if not b.guard.is_empty():
		var g_total := 0.0
		for gi in b.geometry.count:
			var pm := PropGuard.as_part_mass(b.guard.get("specs", {}), b.geometry.position_at(gi, b.arm_m))
			if pm != null:
				g_total += pm.mass_kg * 1000.0
		if g_total > 0.0:
			out.append(_line("guards", "propulsion", "Prop guards", g_total, part_source(b.guard), "guard part, one per motor position"))
	if not b.mount.is_empty():
		var mount_kg := SoftMount.mount_mass_kg(float(b.assembly_value("soft_mount_m")), SoftMount.spec_from_part(b.mount))
		if mount_kg > 0.0:
			out.append(_line("soft_mounts", "propulsion", "Soft mounts", mount_kg * 1000.0 * b.geometry.count, SourceTag.truth("derived", {}, [part_source(b.mount)]),
				"grommet set from its thickness, one per motor position"))
	var printed_g := 0.0
	for pm in ArmGuard.part_masses(b, b.printing) + GpsMast.part_masses(b, b.printing) + BatteryPad.part_masses(b, b.printing):
		printed_g += (pm as PartMass).mass_kg * 1000.0
	if printed_g > 0.0:
		out.append(_line("printed", "frame", "Printed parts", printed_g, "derived", "fitted on the Print tab, from their geometry"))

	var primary := b._primary_pack()
	var pack_line := pack_mass_line(primary)
	out.append(_line("pack", "power", str(primary.get("name", "Battery")), 0.0 if b.absent.has("battery") else float(primary["mass_g"]),
		pack_line[0], pack_line[1]))
	for k in b.battery_extras.size():
		var extra: Dictionary = b.battery_extras[k]
		out.append(_line("pack_%d" % (k + 2), "power", str(extra.get("name", "Battery %d" % (k + 2))), float(extra["mass_g"]), pack_mass_line(extra)[0],
			"second/extra pack: " + pack_mass_line(extra)[1]))
	if not b.absent.has("flight_controller"):
		out.append(_line("fc", "electronics", str(b.fc.get("name", "Flight controller")), b.fc_mass_g(), part_source(b.fc), "published board mass"))
	if not b.absent.has("esc"):
		out.append(_line("esc", "electronics", str(b.esc.get("name", "ESC")), b.esc_mass_g(), part_source(b.esc), "published board mass"))
	for category in Build.OPTIONAL_COMPONENTS:
		if b.components.has(category):
			var c: Dictionary = b.components[category]
			out.append(_line(category, "electronics", str(c.get("name", category)), float(c.get("mass_g", 0.0)), part_source(c), "published mass"))
		var extras: Array = b.extra_components.get(category, [])
		for j in extras.size():
			var e: Dictionary = extras[j]
			out.append(_line("%s_%d" % [category, j + 2], "electronics", "%s %d" % [str(e.get("name", category)), j + 2],
				float(e.get("mass_g", 0.0)), part_source(e), "published mass"))

	var h := b.harness
	var has_pack := not b.absent.has("battery")
	var awg_main := int(h.value(Harness.MAIN_LEAD_AWG, b))
	var awg_motor := int(h.value(Harness.MOTOR_LEAD_AWG, b))
	out.append(_line("connector", "power", "Connector", h.connector_mass_g(b) if has_pack else 0.0, part_source(h.connector_row(b)),
		"aircraft-side half of the pair"))
	# Wire mass rests on a class-typical gauge and length and an ASSUMED silicone jacket: an estimate, by the weakest-input rule.
	var wire_tag := SourceTag.ESTIMATE
	out.append(_line("main_lead", "wiring", "Main lead", h.main_lead_mass_g(b) if has_pack else 0.0,
		SourceTag.field("Main lead", SourceTag.DERIVED, {}, [wire_tag]),
		"%d AWG x %.0f mm x %d conductors, copper+silicone" % [awg_main, float(h.value(Harness.MAIN_LEAD_LENGTH_MM, b)), Harness.MAIN_LEAD_CONDUCTORS]))
	out.append(_line("motor_leads", "wiring", "Motor leads", h.motor_lead_mass_g(b) * n_motors,
		SourceTag.field("Motor leads", SourceTag.DERIVED, {}, [wire_tag]),
		"%d AWG, %d x %d conductors, wire the motor did not bring" % [awg_motor, n_motors, Harness.MOTOR_LEAD_CONDUCTORS]))
	out.append(_line("capacitor", "power", "Capacitor", h.capacitor_mass_g(b), part_source(h.capacitor_row(b)), "published mass"))
	var straps := h.strap_mass_g(b)
	if h.straps_authored() and not has_pack:
		straps = 0.0
	out.append(_line("straps", "hardware", "Battery straps", straps, part_source(h.strap_row(b)), "%d x strap" % h.strap_count(b)))
	out.append(_line("sundries", "sundries", "Solder, shrink, tape, ties", h.sundries_mass_g(b), "estimate",
		"labelled estimate; nobody weighs it"))

	for d in derived_lines(b):
		var l: Dictionary = d.duplicate()
		l.erase("position")
		out.append(l)

	if b.payload_mass_g > 0.0:
		out.append(_line("payload", "payload", "Payload", b.payload_mass_g, "estimate", "class/survey payload lump"))
	if b.payload_part_mass_g() > 0.0:
		out.append(_line("payload_part", "payload", "Payload (%s)" % String(b.payload_part["name"]), b.payload_part_mass_g(), part_source(b.payload_part),
			"fitted payload part"))
	return out


## The lines this slice added to the mass model (signal wires, frame hardware), each with the `position` Build.mass_parts()
## places it at. Kept apart so mass_parts and the sheet read ONE list.
static func derived_lines(b: Build) -> Array:
	var out: Array = []
	var hw := hardware()
	# A screw spec applies only to a motor whose own listing states it, matched by name. The line's grams are the Hardware tab's motor
	# group (`HardwareStrength.motor_group` of `motor_screw_spec`): the heaviest listed head of the listed thread and length, an upper
	# bound, tagged estimate. No listing (or no catalogue row): 0 g "not sourced", as the tab leaves them out of its sum.
	var motor_name := str(b.motor.get("name", ""))
	var ml := _line("hw_motor_screws", "hardware", "Motor screws (not sourced)", 0.0, "not sourced",
		"no listing for this motor states its screws")
	for row in hw["motor_screws"]:
		if motor_name.contains(str(row["motor_name_contains"])):
			ml["basis"] = "%d x %s per motor (%s, accessed %s); %s" % [int(row["per_motor"]), row["screw"], row["source"],
				row["accessed"], row["reason"]]
			break
	var mg := HardwareStrength.motor_group(HardwareStrength.motor_screw_spec(b))
	if is_finite(float(mg["g"])) and float(mg["g"]) > 0.0:
		# Item 8e: that upper bound is a figure from a rule, not a listing, so it is KEPT OUT of the AUW: 0 g in the total (and in
		# Build.mass_parts), the bound shown beside it on its own labelled line. Weighing the screws puts the measured grams in.
		ml["name"] = motor_screw_estimate_text(float(mg["g"]))
		ml["mass_g"] = 0.0
		ml["model_g"] = 0.0
		ml["estimate_g"] = float(mg["g"])
		ml["in_total"] = false
		ml["source"] = "estimate"
		ml["basis"] = "not in the total: the Hardware tab's figure: %d x %s g = %s g; %s" % [int(mg["count"]), str(mg["g_each"]), str(snappedf(float(mg["g"]), 0.01)), str(mg["source"])]
	ml["position"] = Vector3.ZERO
	out.append(ml)
	for id in hw["not_sourced"]:
		var ns: Dictionary = hw["not_sourced"][id]
		var nl := _line(id, "hardware" if id.begins_with("hw_") else "wiring", "%s (not sourced)" % ns["name"], 0.0, "not sourced", ns["reason"])
		nl["position"] = Vector3.ZERO
		out.append(nl)
	return out


## The motor screws' separate line (item 8e): "+ 12.8 g motor screws (estimate: head type not listed)". Never part of the total.
static func motor_screw_estimate_text(grams: float) -> String:
	return "+ %.1f g motor screws (estimate: head type not listed)" % grams


## True when a line's grams are counted in the total (every line but an estimate held out of it, item 8e).
static func in_total(l: Dictionary) -> bool:
	return bool(l.get("in_total", true))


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
			l["in_total"] = true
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
		var model := float(known[id].get("estimate_g", known[id]["model_g"]))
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
		var row := {"id": l["id"], "group": l["group"], "name": l["name"], "mass_g": l["mass_g"], "source": l["source"], "basis": l["basis"], "in_total": in_total(l)}
		if l.has("estimate_g"):
			row["estimate_g"] = l["estimate_g"]
		rows.append(row)
		model_total += float(l["model_g"])
	return {"lines": rows, "total_g": total_g(b), "model_total_g": model_total, "warnings": warnings(b)}
