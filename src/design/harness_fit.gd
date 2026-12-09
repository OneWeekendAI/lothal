class_name HarnessFit
extends RefCounted
## Seeds a harness that fits the aircraft's current and the pack's voltage, for heavy-lift builds. The class-typical
## tables in Harness (12 AWG main lead, 35 V capacitor, the pack's single plug) are right for 5-10 inch craft and
## wrong at 12S and 90 A: a 12 AWG lead carries 41 A and a 35 V can sits under a 50.4 V pack.
##
## EVERYTHING is chosen from the build's own numbers and SHIPPED catalogue parts, never invented:
##   main lead AWG   = HarnessChecks.gauge_that_clears(sustained draw, peak)     (the thinnest that carries it and its burst)
##   motor lead AWG  = gauge_that_clears(sustained draw x MOTOR_LEAD_CURRENT_SHARE)
##   plug            = the lowest-rated catalogue connector of the PACK's own family whose continuous rating covers the draw
##   capacitor       = lowest voltage rating above the pack's full-charge voltage, then the largest capacitance
## A choice with no answer (a draw past the thickest wire, no plug rated high enough, no capacitor above the voltage) is
## left at the default, so the build's own warning still says so. Only heavy classes (a "heavy lift" frame, or a custom class on a heavy base) are fitted.

const HEAVY_FRAME_TYPE := "heavy lift"


static func applies(frame: Dictionary) -> bool:
	return String((frame.get("catalog", {}) as Dictionary).get("frame_type", "")) == HEAVY_FRAME_TYPE


## A heavy frame, or a custom class whose base class is a heavy one (its own frame is typed "custom class").
static func applies_to_project(project: Project, frame: Dictionary) -> bool:
	if applies(frame):
		return true
	var base_id := String(DroneClass.by_id(project.drone_class).get("base_class", ""))
	return base_id != "" and applies(CustomClasses.base_frame(base_id))


## -> {overrides: {key: value}, notes: [String]} for a build (Harness defaults left out where nothing fits).
static func plan(build: Build, catalog: PartsCatalog) -> Dictionary:
	var out := {"overrides": {}, "notes": []}
	if build == null or build.battery.is_empty():
		return out
	var ov: Dictionary = out["overrides"]
	var reading := HarnessChecks.draw(build)
	var current := float(reading["sustained_a"])
	# The main lead must also clear the burst limit HarnessChecks._ampacity holds it to (peak draw), or the fit seeds
	# a lead its own check then warns about (F10: full-throttle peaks rose as unloaded props spin up).
	var main_awg := HarnessChecks.gauge_that_clears(current, float(reading.get("peak_a", 0.0)))
	if main_awg > 0:
		ov[Harness.MAIN_LEAD_AWG] = main_awg
	var motor_awg := HarnessChecks.gauge_that_clears(current * HarnessChecks.MOTOR_LEAD_CURRENT_SHARE)
	if motor_awg > 0:
		ov[Harness.MOTOR_LEAD_AWG] = motor_awg
	var family := HarnessChecks.pack_connector_family(build)
	var best_plug := {}
	for row in catalog.list_category("connector"):
		if String((row.get("catalog", {}) as Dictionary).get("family", "")) != family:
			continue
		var rating := float((row["specs"] as Dictionary).get("continuous_a", 0.0))
		if rating < current:
			continue
		if best_plug.is_empty() or rating < float(best_plug["specs"]["continuous_a"]):
			best_plug = row
	if not best_plug.is_empty():
		ov[Harness.CONNECTOR] = String(best_plug["part_id"])
	var cells := HarnessChecks.pack_cells(build)
	var specs: Dictionary = build.battery.get("specs", {})
	var full_cell := float(specs.get("full_cell_v", 0.0))
	if full_cell <= 0.0:
		full_cell = BatteryModel.max_cell_v(String(specs.get("chemistry", "LiPo")))
	var full_v := float(cells) * full_cell
	var best_cap := {}
	for row in catalog.list_category("capacitor"):
		var rs: Dictionary = row["specs"]
		if float(rs.get("voltage_v", 0.0)) <= full_v:
			continue
		if best_cap.is_empty() or float(rs["voltage_v"]) < float(best_cap["specs"]["voltage_v"]) \
				or (float(rs["voltage_v"]) == float(best_cap["specs"]["voltage_v"]) and float(rs["capacitance_uf"]) > float(best_cap["specs"]["capacitance_uf"])):
			best_cap = row
	if not best_cap.is_empty():
		ov[Harness.CAPACITOR] = String(best_cap["part_id"])
	out["notes"] = ["harness fitted to %.0f A sustained and %.1f V full pack: %s" % [current, full_v, JSON.stringify(ov)]]
	return out


## Writes the plan into project.harness. `overwrite` false keeps any key the builder already set.
static func fit_project(project: Project, catalog: PartsCatalog, overwrite: bool) -> Dictionary:
	var frame := catalog.get_part(String(project.parts.get("frame", "")))
	if frame.is_empty() or not applies_to_project(project, frame):
		return {"overrides": {}, "notes": []}
	var made := plan(project.to_build(catalog), catalog)
	for key in made["overrides"]:
		if overwrite or not project.harness.has(key):
			project.harness[key] = made["overrides"][key]
	return made
