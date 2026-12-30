class_name PackSheet
extends RefCounted
## The buy-and-build sheet for a designed pack: what cells to buy, how many, how to join them, what
## wire and plug to put on it, the balance lead, and the figures to expect. Plain text, to copy or to
## save, in the spirit of the Airframe build sheet (BuildSheet).
##
## A pure function of the design. Every number is read from PackDesign.derive() or the cell; the only
## words typed here are instructions. Figures are ideal / datasheet (a legacy pack's are "typed
## figures", and the sheet says so instead): nothing here is a measurement of a real pack.

const BALANCE_CONNECTOR := "JST-XH"


## The sheet as data. Keys: name, label, arrangement, cells {model, chemistry, count, mah_each, form,
## source, basis, typed}, wiring_order (strings), busbar_note, lead {awg, length_mm, conductors,
## mass_g}, connector {family, note}, balance_lead {pins, connector, text}, expected (derive()), safety.
static func compose(design: PackDesign) -> Dictionary:
	var f := design.derive()
	var legacy := design.is_legacy()
	var s := _series(design)
	var p := 1 if legacy else design.parallel_count()
	var chem := design.chemistry()
	var cell := design.cell
	var cs: Dictionary = cell.get("specs", {})
	var count := s * p
	var cylindrical := String(cell.get("form", "pouch")) == "cylindrical" and not legacy
	var lead_mass := float((f.get("mass_parts", {}) as Dictionary).get("lead", 0.0))
	var custom := not legacy and String(cell.get("basis", "")) == "custom"
	return {
		"name": design.name,
		"label": String(f.get("basis", PackDesign.BASIS)),
		"arrangement": "%dS%dP" % [s, p],
		"cells": {
			"model": "typed figures (no cell datasheet)" if legacy else String(cell.get("name", "custom cell")),
			"chemistry": chem,
			"count": count,
			"mah_each": float(f.get("mah", 0.0)) / float(p) if legacy else float(cs.get("mah", 0.0)),
			"form": "pouch" if legacy else String(cell.get("form", "pouch")),
			"source": "figures typed by hand" if legacy else (custom_source(cell) if custom else String(cell.get("source", ""))),
			"basis": "typed" if legacy else String(cell.get("basis", "")),
			"typed": legacy or String(cell.get("basis", "")) == "custom",
		},
		"wiring_order": _wiring_order(s, p),
		"busbar_note": _busbar_note(cylindrical, float(f.get("cont_a", 0.0)), bool((f.get("estimated", {}) as Dictionary).get("cont_a", false))),
		"lead": {
			"awg": design.lead_awg,
			"length_mm": design.lead_length_mm,
			"conductors": PackDesign.PIGTAIL_CONDUCTORS,
			"mass_g": lead_mass,
		},
		"connector": {
			"family": design.connector_family,
			"note": "Fit the pack half of the %s connector (the aircraft half is on the drone)." % design.connector_family,
		},
		"balance_lead": {
			"pins": s + 1,
			"connector": BALANCE_CONNECTOR,
			"text": "%d-pin %s balance lead: one wire on the pack's negative, %sand one on the positive." % [s + 1, BALANCE_CONNECTOR,
				"" if s == 1 else "one on each of the %d junction%s between cells in order, " % [s - 1, "" if s == 2 else "s"]],
		},
		"expected": f,
		"safety": _safety(chem, legacy, String(f.get("basis", PackDesign.BASIS)), design.full_cell_v(), design.empty_cell_v(), design.curve_note(), custom),
	}


static func to_text(design: PackDesign) -> String:
	var d := compose(design)
	var c: Dictionary = d["cells"]
	var f: Dictionary = d["expected"]
	var dims: Vector3 = f.get("dims_mm", Vector3.ZERO)
	var guessed: Dictionary = f.get("estimated", {})
	var est := func(key: String) -> String: return " (est.)" if bool(guessed.get(key, false)) else ""
	var lines: PackedStringArray = []
	lines.append("PACK BUILD SHEET: %s" % String(d["name"]))
	lines.append("Figures are %s, not measured." % String(d["label"]))
	lines.append("")
	lines.append("CELLS TO BUY")
	lines.append("  %d x %s (%s, %s, %.0f mAh%s each)" % [int(c["count"]), String(c["model"]),
		String(c["chemistry"]), String(c["form"]), float(c["mah_each"]), est.call("mah")])
	lines.append("  Layout: %s" % String(d["arrangement"]))
	if String(c["source"]) != "":
		lines.append("  Source: %s" % String(c["source"]))
	lines.append("")
	lines.append("ARRANGEMENT AND WIRING ORDER")
	for step in d["wiring_order"]:
		lines.append("  %s" % String(step))
	lines.append("  %s" % String(d["busbar_note"]))
	lines.append("")
	lines.append("LEAD AND CONNECTOR")
	var lead: Dictionary = d["lead"]
	lines.append("  Lead: %d AWG silicone wire, %.0f mm, %d conductors (red positive, black negative), about %.1f g." % [
		int(lead["awg"]), float(lead["length_mm"]), int(lead["conductors"]), float(lead["mass_g"])])
	lines.append("  Connector: %s. %s" % [String((d["connector"] as Dictionary)["family"]), String((d["connector"] as Dictionary)["note"])])
	lines.append("")
	lines.append("BALANCE LEAD")
	lines.append("  %s" % String((d["balance_lead"] as Dictionary)["text"]))
	lines.append("")
	lines.append("EXPECTED FIGURES (%s)" % String(d["label"]))
	lines.append("  Voltage: %.1f V nominal%s, %.1f V full, %.1f V empty" % [
		float(f["nominal_v"]), est.call("nominal_v"), float(f["full_v"]), float(f["empty_v"])])
	lines.append("  Capacity: %.0f mAh%s, %.1f Wh%s" % [float(f["mah"]), est.call("mah"), float(f["wh"]), est.call("wh")])
	lines.append("  Mass: about %.0f g%s" % [float(f["mass_g"]),
		est.call("mass_g") if design.is_legacy() else " (the wrap and solder allowance is an estimate)"])
	lines.append("  Size: %.0f x %.0f x %.0f mm%s" % [dims.x, dims.y, dims.z, " (an estimate)" if bool(guessed.get("dims_mm", false)) else ""])
	lines.append("  Current: %.0f A steady%s, %.0f A burst%s" % [float(f["cont_a"]), est.call("cont_a"),
		float(f["burst_a"]), est.call("burst_a")])
	lines.append("  Internal resistance: %.0f mOhm%s" % [float(f["internal_r_ohm"]) * 1000.0, est.call("internal_r_ohm")])
	lines.append("")
	lines.append("SAFETY")
	for line in d["safety"]:
		lines.append("  - %s" % String(line))
	return "\n".join(lines) + "\n"


static func _series(design: PackDesign) -> int:
	if design.is_legacy():
		return maxi(int(design.legacy_specs.get("cells", design.series)), 1)
	return design.series_count()


## "1 cell", "4 cells".
static func _cells(n: int) -> String:
	return "%d cell%s" % [n, "" if n == 1 else "s"]


## Which cell a custom cell's starting values came from, and which figures the builder changed.
static func custom_source(cell: Dictionary) -> String:
	if PackDesign.saved_without_source(cell):
		return "your own cell, saved without a source"
	var from: Array = []
	var changed: Array = []
	for row in BatteryCard.CELL_FIGURES:
		if not (cell.get("specs", {}) as Dictionary).has(row[0]):
			continue
		var mark := CellLibrary.start_of(cell, row[0])
		if mark.is_empty():
			changed.append(String(row[1]).to_lower())
			continue
		var name := String(mark.get("from", ""))
		name = name if name != "" else "the app's own values"
		if not name in from:
			from.append(name)
	if from.is_empty():
		return "your own cell; you changed every figure"
	return "your own cell, started from %s; you changed %s" % [" and ".join(PackedStringArray(from)),
		", ".join(PackedStringArray(changed)) if not changed.is_empty() else "nothing"]


static func _wiring_order(s: int, p: int) -> Array:
	var out: Array = []
	if p == 1:
		out.append("%dS1P: %s in series" % [s, _cells(s)])
		out.append("1. Check every cell reads the same voltage (within 0.05 V) before joining anything.")
		out.append("2. Only one cell: there are no cells to join." if s == 1
			else "2. Join the cells one after another, positive of one to negative of the next, %d joint%s in all." % [s - 1, "" if s == 2 else "s"])
	else:
		out.append("%dS%dP: %s in series, %d in parallel at each step (%s)" % [s, p, _cells(s), p, _cells(s * p)])
		out.append("1. Check every cell reads the same voltage (within 0.05 V) before joining anything.")
		out.append("2. Join the %d cells of each step in parallel first (all positives together, all negatives together)." % p)
		if s > 1:
			out.append("3. Join the %d steps in series, positive of one step to negative of the next." % s)
	out.append("%d. Solder the balance lead, then the main lead, then wrap the pack." % (out.size()))
	return out


static func _busbar_note(cylindrical: bool, cont_a: float, guessed := false) -> String:
	if cylindrical:
		return "Busbar: join round cells with pure nickel strip, spot-welded; size and stack the strip for the pack's %.0f A steady current%s, and use more layers if unsure." % [cont_a, " (est.)" if guessed else ""]
	return "Busbar: pouch cells are joined tab to tab with short, thick solder joints or copper strip, kept brief so the tabs do not overheat; most builders buy ready-made pouch packs instead."


static func _safety(chem: String, typed: bool, basis: String = PackDesign.BASIS, full_v := -1.0, empty_v := -1.0, curve_note := "", custom := false) -> Array:
	return [
		"Lithium cells can start a fire. Build and charge on a fireproof surface, away from anything that burns, and never leave a charging pack alone.",
		"Check polarity at every joint before connecting; a short circuit can ignite a cell.",
		"Charge only with a charger set for %s, at no more than %.1fC, and stop at %.2f V per cell." % [
			chem if curve_note == "" else chem + " (typed voltages)", BatteryModel.max_charge_c(chem),
			full_v if full_v > 0.0 else BatteryModel.max_cell_v(chem)],
		"Never discharge below %.2f V per cell, and stop using a puffed, dented or hot cell." % (empty_v if empty_v > 0.0 else BatteryModel.min_cell_v(chem)),
		"These figures were typed by hand, not taken from a cell datasheet; check them against the real pack." if typed
			else "These figures come from your own cell, not a cell datasheet; check them against the real pack." if custom
			else "These figures are %s values for the cells named; a real pack built by hand will differ." % basis,
	]
