class_name TestSurveyKitParts
extends RefCounted
## Survey-kit catalog parts and delivery builds (2026-11-12). Masses are the published figures named in each part's source.
## FAIL-PROOF (observed, see the results file): with the five part entries and the Sentera preset removed from data/, every part,
## pack, preset and build case FAILS; with SurveyKitBuilds.make's payload line removed the payload-load case FAILS; with the
## round-up removed from batteries_per_farm the packs case FAILS.

const PARTS := {"cam_micasense_rededge_p_kit": [315.0, "camera"], "cam_sentera_6x_multispectral": [290.0, "camera"], "cam_sony_rx0_ii": [132.0, "camera"],
	"gps_here3plus_rtk": [51.8, "gps"], "mapper_battery_4s3p_15000_liion": [870.0, "battery"]}


static func run() -> Array:
	var out: Array = []
	var cat := PartsCatalog.load_default()
	for id in PARTS:
		out.append(_part(cat, id))
	out.append(_pack(cat))
	out.append(_presets())
	out.append_array(_builds(cat))
	out.append_array(_farm())
	out.append_array(_remote_id(cat))
	out.append_array(_big_packs(cat))
	return out


static func _part(cat: PartsCatalog, id: String) -> TestResult:
	var p: Dictionary = cat.get_part(id)
	var want: Array = PARTS[id]
	# The screen line is short; the address and the working are in the maintainer's `research` field.
	var src := "%s %s" % [p.get("source", ""), p.get("research", "")]
	var ok := not p.is_empty() and absf(float(p.get("mass_g", 0.0)) - float(want[0])) < 1e-6 and String(p.get("category", "")) == String(want[1])
	ok = ok and src.contains("https://") and (src.contains("PUBLISHED") or src.contains("ESTIMATED")) and not src.to_lower().contains("price")
	return TestResult.new("survey kit parts: %s is in the catalog at %s g with a URL and a PUBLISHED/ESTIMATED tag in its source" % [id, str(want[0])], ok, "mass %s" % str(p.get("mass_g")))


static func _pack(cat: PartsCatalog) -> TestResult:
	var p: Dictionary = cat.get_part("mapper_battery_4s3p_15000_liion")
	if p.is_empty():
		return TestResult.new("survey kit parts: the 4S3P 15 Ah pack is 216 Wh, in the Li-ion density band, 60 A", false, "missing")
	var s: Dictionary = p["specs"]
	var wh := float(s["nominal_v"]) * float(s["mah"]) / 1000.0
	var why := TestBatteryDensity.check(String(s["chemistry"]), float(s["nominal_v"]), float(s["mah"]), float(p["mass_g"]))
	return TestResult.new("survey kit parts: the 4S3P 15 Ah pack is 216 Wh, in the Li-ion density band, 60 A (4C), 4 series cells",
		absf(wh - 216.0) < 0.5 and why == "" and absf(float(s["c_rating"]) * float(s["mah"]) / 1000.0 - 60.0) < 0.5 and int(s["cells"]) == 4, "%.0f Wh %s" % [wh, why])


static func _presets() -> TestResult:
	var s := CameraParams.from_preset("sentera_6x_multispectral")
	var r := CameraParams.from_preset("micasense_rededge_p")
	if s == null or r == null:
		return TestResult.new("survey kit parts: Sentera 6X preset loads and its footprint at 60 m is the published 47 deg HFOV", false, "preset missing")
	var width := 2.0 * 60.0 * tan(deg_to_rad(23.5))
	var fp := s.sensor_w_mm / s.focal_mm * 60.0
	return TestResult.new("survey kit parts: Sentera 6X preset (2048 px, 47 deg HFOV, 0.2 s) and RedEdge-P pixel/focal fields tagged published",
		s.px_w == 2048 and absf(fp - width) < 0.05 and absf(s.min_shot_interval_s - 0.2) < 1e-6
		and String(r.field_tags["focal_mm"]["tag"]) == "published" and String(r.field_tags["px_w"]["tag"]) == "published",
		"footprint %.2f vs %.2f, interval %.2f" % [fp, width, s.min_shot_interval_s])


static func _builds(cat: PartsCatalog) -> Array:
	var out: Array = []
	var m := SurveyKitBuilds.make({"sensor": "rededge_p", "pack": "15"}, cat)
	var bad := SurveyKitBuilds.make({"sensor": "nope"}, cat)
	out.append(TestResult.new("survey kit builds: an unknown sensor is refused with an error, not a build", String(bad.get("error", "")) != "" and not bad.has("build"), str(bad.get("error"))))
	if String(m.get("error", "x")) != "":
		out.append(TestResult.new("survey kit builds: the RedEdge-P 15 Ah build carries the kit, Here3+ and 12 W", false, str(m)))
		return out
	var b: Build = m["build"]
	out.append(TestResult.new("survey kit builds: the RedEdge-P 15 Ah build carries 12 W of payload load (10 W sensor peak + 2 W RTK) and the RedEdge-P camera preset",
		absf(b.payload_w - 12.0) < 1e-6 and (m["camera"] as CameraParams).preset_id == "micasense_rededge_p", "payload_w %.1f" % b.payload_w))
	var small := SurveyKitBuilds.make({"sensor": "rededge_p", "pack": "10"}, cat)["build"] as Build
	var dm := (b.mass_properties.total_mass_kg - small.mass_properties.total_mass_kg) * 1000.0
	out.append(TestResult.new("survey kit builds: the 15 Ah pack adds exactly the pack mass difference (870 - 580 g)", absf(dm - 290.0) < 1.0, "dm %.1f g" % dm))
	var no_rtk := SurveyKitBuilds.make({"sensor": "rededge_p", "pack": "15", "rtk": false}, cat)["build"] as Build
	out.append(TestResult.new("survey kit builds: RTK on adds the Here3+ 51.8 g over the stand-in 30 g and 2 W", absf((b.mass_properties.total_mass_kg - no_rtk.mass_properties.total_mass_kg) * 1000.0 - 21.8) < 0.5 and absf(b.payload_w - no_rtk.payload_w - 2.0) < 1e-6, ""))
	var rgb := SurveyKitBuilds.make({"sensor": "rededge_p", "pack": "15", "rgb_addon": true}, cat)["build"] as Build
	out.append(TestResult.new("survey kit builds: the RGB add-on adds 132 g and 2 W", absf((rgb.mass_properties.total_mass_kg - b.mass_properties.total_mass_kg) * 1000.0 - 132.0) < 1.0 and absf(rgb.payload_w - b.payload_w - 2.0) < 1e-6, ""))
	return out


static func _farm() -> Array:
	var out: Array = []
	var r := SurveyKitBuilds.batteries_per_farm(300.0, 100.0, 80.0, 125.0)
	out.append(TestResult.new("survey kit farm: 300 acres at 100 (80-125) acres per battery is 3.0 (2.4-3.75) batteries, 3 to 4 whole packs",
		absf(r["value"] - 3.0) < 1e-9 and absf(r["low"] - 2.4) < 1e-9 and absf(r["high"] - 3.75) < 1e-9 and r["packs_low"] == 3 and r["packs_high"] == 4 and r["packs_value"] == 3, str(r)))
	var z := SurveyKitBuilds.batteries_per_farm(300.0, 0.0, 0.0, 0.0)
	out.append(TestResult.new("survey kit farm: a zero acres-per-battery figure reports unknown (-1), not infinity", z["value"] == -1.0 and z["packs_value"] == -1, str(z)))
	return out


## Phase C (2026-11-13): the Dronetag Beacon broadcast Remote ID module, 16 g PUBLISHED (dronetag.com product page), and the
## remote_id build option that really carries its mass and a 0.37 W load (100 mA peak x 3.7 V, computed from published figures).
## FAIL-PROOF (seen red): with the part absent from gps.json the part case FAILS; before SurveyKitBuilds read remote_id the
## build case FAILS (mass delta 0) and the payload-items case FAILS (key missing).
static func _remote_id(cat: PartsCatalog) -> Array:
	var out: Array = []
	var p: Dictionary = cat.get_part("rid_dronetag_beacon")
	out.append(TestResult.new("survey kit parts: rid_dronetag_beacon is in the catalog at 16 g, PUBLISHED, with the maker URL", not p.is_empty() and absf(float(p.get("mass_g", 0)) - 16.0) < 1e-6
		and String(p.get("source", "")).contains("https://dronetag.com") and String(p.get("source", "")).contains("PUBLISHED"), str(p.get("mass_g"))))
	var off := SurveyKitBuilds.make({"sensor": "rededge_p", "pack": "15"}, cat)
	var on := SurveyKitBuilds.make({"sensor": "rededge_p", "pack": "15", "remote_id": true}, cat)
	if String(on.get("error", "x")) != "" or String(off.get("error", "x")) != "":
		out.append(TestResult.new("survey kit builds: remote_id adds 16 g and 0.37 W", false, str(on.get("error"))))
		return out
	var dm := ((on["build"] as Build).mass_properties.total_mass_kg - (off["build"] as Build).mass_properties.total_mass_kg) * 1000.0
	var dw := (on["build"] as Build).payload_w - (off["build"] as Build).payload_w
	out.append(TestResult.new("survey kit builds: remote_id adds the Beacon's 16 g and 0.37 W to the flown build", absf(dm - 16.0) < 0.01 and absf(dw - 0.37) < 1e-6, "dm %.2f g dw %.3f W" % [dm, dw]))
	var items: Array = on.get("payload_items", [])
	var names := []
	var g := 0.0
	for it in items:
		names.append(String(it["part_id"]))
		g += float(it["mass_g"])
	out.append(TestResult.new("survey kit builds: payload_items list the add-ons by part id and sum to the build's payload mass", names.has("rid_dronetag_beacon") and absf(g - (on["build"] as Build).payload_mass_g) < 1e-6, str(names)))
	return out


## Phase C: larger packs derived like the 4S3P (21700 cells x 69 g + 5 %, 4C of 5 Ah cells: 20 A a cell, re-pinned from 5C on 2026-12-30). FAIL-PROOF (seen red): with the four
## entries absent every pack case FAILS; before PACKS listed them the build cases FAIL ("unknown sensor or pack").
const BIG := {"20": ["mapper_battery_4s4p_20000_liion", 1160.0, 288.0, 80.0, 4], "25": ["mapper_battery_4s5p_25000_liion", 1450.0, 360.0, 100.0, 4],
	"6s10": ["mapper_battery_6s2p_10000_liion", 870.0, 216.0, 40.0, 6], "6s15": ["mapper_battery_6s3p_15000_liion", 1305.0, 324.0, 60.0, 6]}


static func _big_packs(cat: PartsCatalog) -> Array:
	var out: Array = []
	var base := SurveyKitBuilds.make({"sensor": "rededge_p", "pack": "15"}, cat)["build"] as Build
	for key in BIG:
		var want: Array = BIG[key]
		var p: Dictionary = cat.get_part(String(want[0]))
		var ok := not p.is_empty()
		var detail := "missing"
		if ok:
			var s: Dictionary = p["specs"]
			var wh := float(s["nominal_v"]) * float(s["mah"]) / 1000.0
			var why := TestBatteryDensity.check(String(s["chemistry"]), float(s["nominal_v"]), float(s["mah"]), float(p["mass_g"]))
			ok = absf(float(p["mass_g"]) - float(want[1])) < 1e-6 and absf(wh - float(want[2])) < 0.5 and why == "" and int(s["cells"]) == int(want[4]) \
				and absf(float(s["c_rating"]) * float(s["mah"]) / 1000.0 - float(want[3])) < 0.5 and String(p["source"]).contains("ESTIMATED") and String(p.get("research", "")).contains("https://")
			detail = "%.0f g %.0f Wh %s" % [float(p["mass_g"]), wh, why]
		out.append(TestResult.new("survey kit parts: pack %s is %s g, %s Wh, %s A, %dS, tagged ESTIMATED with the cell source" % [key, str(want[1]), str(want[2]), str(want[3]), int(want[4])], ok, detail))
		var m := SurveyKitBuilds.make({"sensor": "rededge_p", "pack": key}, cat)
		var bok := String(m.get("error", "x")) == ""
		var dm := ((m["build"] as Build).mass_properties.total_mass_kg - base.mass_properties.total_mass_kg) * 1000.0 if bok else 0.0
		var dh := ((m["build"] as Build).harness_mass_g() - base.harness_mass_g()) if bok else 0.0
		out.append(TestResult.new("survey kit builds: pack %s builds and adds exactly its mass over the 870 g pack (plus the harness's own change: %.1f g)" % [key, dh],
			bok and absf(dm - (float(want[1]) - 870.0) - dh) < 0.5, "%s dm %.1f" % [str(m.get("error")), dm]))
	return out
