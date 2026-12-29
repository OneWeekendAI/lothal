class_name TestF100B4Placement
extends RefCounted
## FRAME-100 B4: camera-cage widths are tied to manufacturer pages (or say "not sourced"); the antenna-in-prop-disc check is the
## existing component_in_prop_disc (it lists the antenna category); VTX cooling and antenna-against-carbon are NOT computed.
##   - fails if a SIZES row loses its source, or if the nano/micro widths drift from the RunCam pages (14 / 19);
##   - fails if the "full" row claims a source it does not have.

static func run() -> Array:
	var r: Array = []
	var by_id := {}
	for size in CameraCage.SIZES:
		by_id[str(size["id"])] = size
	r.append(TestResult.new("f100 b4: nano and micro cage widths are the RunCam page figures, each with its URL and date",
		float(by_id["nano"]["width_mm"]) == 14.0 and str(by_id["nano"]["source"]).contains("https://shop.runcam.com/products/runcam-racer-nano-4") \
		and float(by_id["micro"]["width_mm"]) == 19.0 and str(by_id["micro"]["source"]).contains("https://shop.runcam.com/products/runcam-phoenix-2") \
		and str(by_id["nano"]["source"]).contains("2026-12-18"), ""))
	r.append(TestResult.new("f100 b4: the full-size cage width says it is not sourced",
		str(by_id["full"]["source"]).begins_with("not sourced"), str(by_id["full"]["source"])))
	r.append(TestResult.new("f100 b4: the profile proportions are labelled NOT SOURCED in the source file",
		FileAccess.get_file_as_string("res://src/airframe/camera_cage.gd").contains("NOT SOURCED"), ""))
	r.append(TestResult.new("f100 b4: antennas are in the set of components the prop-disc check walks",
		Build.OPTIONAL_COMPONENTS.has("antenna") and FileAccess.get_file_as_string("res://src/lab/airframe_model.gd").contains("component_in_prop_disc"), ""))
	return r
