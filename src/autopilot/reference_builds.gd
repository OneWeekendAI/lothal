class_name ReferenceBuilds
extends RefCounted
## Published reference aircraft (DJI Mavic 3M and friends) as flyable Builds. The missions fly them by id, so
## this ships with the app; the Sim Reality harness (tests/sim_reality/sim_reality_harness.gd) delegates here.
##
## The data lives in data/reference_builds.json. Its parts are injected into an in-memory copy of the
## catalog, never into data/parts/, so nothing here reaches a player's catalog.
##
## Moved out of SimRealityHarness for the v0.6.0 hotfix: that class lives in tests/, which the export
## excludes, so the shipped app could not compile the missions (tests/test_export_leaks.gd guards this).

const REFERENCES_PATH := "res://data/reference_builds.json"


static func load_references(path: String = REFERENCES_PATH) -> Array:
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(parsed is Dictionary, "reference_builds.json did not parse")
	return parsed["aircraft"]


static func find_reference(id: String) -> Dictionary:
	for r in load_references():
		if String(r["id"]) == id:
			return r
	return {}


## The shipped catalog plus this reference's own parts, in memory only. Parts are deep-copied so
## a test copy (capacity cut) can never leak into the next caller.
static func catalog_for(ref: Dictionary, capacity_scale: float = 1.0, frame_mass_g: float = -1.0) -> PartsCatalog:
	var catalog := PartsCatalog.load_default()
	for part in ref.get("parts", []):
		var copy: Dictionary = (part as Dictionary).duplicate(true)
		var category := String(copy["category"])
		if category == "battery":
			copy["specs"]["mah"] = float(copy["specs"]["mah"]) * capacity_scale
		if category == "frame" and frame_mass_g >= 0.0:
			copy["mass_g"] = frame_mass_g
		catalog.by_category[category].append(copy)
		catalog.by_id[copy["part_id"]] = copy
	return catalog


static func _build_with(ref: Dictionary, catalog: PartsCatalog) -> Build:
	var b: Dictionary = ref["build"]
	var built := Build.from_ids(catalog, b["frame"], b["motor"], b["propeller"], b["battery"],
		b.get("esc", Build.DEFAULT_ESC_ID), b.get("fc", Build.DEFAULT_FC_ID), b.get("components", {}))
	if ref.has("payload_w"):
		built.payload_w = float(ref["payload_w"]["w"])
	return built


## The Build for a reference. When the entry has `solve_frame_mass_to_g`, the (lumped) frame mass
## is the balancing item, solved so the whole aircraft weighs the published all-up mass. The solve
## ignores `capacity_scale`, so a capacity-cut test copy is the same aircraft with a smaller pack
## rating and not a lighter one.
static func build_for(ref: Dictionary, capacity_scale: float = 1.0) -> Build:
	if not ref.has("solve_frame_mass_to_g"):
		return _build_with(ref, catalog_for(ref, capacity_scale))
	var target := float(ref["solve_frame_mass_to_g"])
	var mass := 0.0
	for _i in 3:
		var probe := _build_with(ref, catalog_for(ref, 1.0, mass))
		mass += target - probe.all_up_weight_g()
	return _build_with(ref, catalog_for(ref, capacity_scale, mass))
