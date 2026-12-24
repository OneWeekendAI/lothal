class_name TestFitSpace
extends RefCounted
## Frame work item 12, fit and space: hand-worked cases on the stock 5" (default "five_inch"), one TestResult per case, and every planted
## error in `FitSpace.plant` must break at least one of the SAME cases (the count of cases run is asserted, so a plant that stops the
## file from running cannot read as caught).
##
## Hand numbers, stock 5" (drawing heights, mm):
##   prop underside 5 + 23.96889 (PropHeight's mount) = 28.96889; top plate z 21.5, 2 thick -> top face 23.5; gap 5.46889
##   flat landing: the bottom plate (z -2) is 2.0 below the arms (z 0), so each arm end bends down through 2.0 mm (k x gap cap)
##   bent gap on landing = 5.46889 - 2.0 = 3.46889, under PropHeight's allowance 0.25 x 23.96889 = 5.99222 -> close
##   top screw M3 button head (ISO 7380-1: 2 mm key), ISO 2936 2 mm key short leg l2 = 18 mm; head top 23.5 + 1.815 = 25.315
##   micro camera 19 x 19 x 19 at 25 deg: stands 19 (sin 25 + cos 25) = 25.2496 in 21.5 - 0 = 21.5 between the plates -> blocked;
##   tipped it is 19 (cos 25 + sin 25) = 25.25 deep from the plate's front edge (-74) to -48.75, alongside the front standoffs (y -50,
##   x = +-16, hex 5.196 across flats = 6.0 across corners) -> 26.0 clear; level (0 deg) it stands 19 and ends at -55: fits


static func _near(a: float, b: float, tol := 0.01) -> bool:
	return absf(a - b) <= tol


static func _find(items: Array, id_prefix: String) -> Dictionary:
	for it in items:
		if str(it["id"]).begins_with(id_prefix):
			return it
	return {}


static func _session() -> DesignSession:
	return DesignSession.default_for_class("five_inch")


static func _with_tilt(s: DesignSession, deg: float) -> void:
	var t := AssemblyTweaks.from_dict(s.tweaks.to_dict())
	t.set_mm(AssemblyTweaks.CAMERA_TILT, deg)
	s.set_tweaks(t, false)


static func _plate(doc: AirframeDocument, role: String) -> Dictionary:
	for p in doc.plates:
		if str(p.get("role", "")) == role:
			return p
	return {}


## Each case {label, ok, got}. The same list runs for the real code and for every plant.
static func cases(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var s := _session()
	var inp := FrameTestReport.inputs_of(s, catalog)
	var doc: AirframeDocument = inp["shape_doc"]
	var rep := FitSpace.report_of(inp)
	var items: Array = rep["items"]
	# 1. prop gap under bend, hand-worked (flat landing)
	var land := _find(items, "bent_landing_m1_top_plate")
	out.append({"label": "5\": flat landing, props over the top plate: gap 5.47 mm unloaded, arm bends 2.0 mm down, bent gap 3.47 mm, close (under the 5.99 mm allowance)",
		"ok": not land.is_empty() and _near(float(land["values"]["gap_mm"]), 5.46889) and _near(float(land["values"]["move_mm"]), -2.0)
			and _near(float(land["values"]["bent_mm"]), 3.46889) and str(land["state"]) == FitSpace.STATE_CLOSE and (land["values"]["motors"] as Array).size() == 4,
		"got": str(land.get("values", {}))})
	# full throttle: the arm bends UP by PushCases' own tip movement, and the gap over the top plate opens by exactly that
	var full := _find(items, "bent_full_m1_top_plate")
	var ctx := PushCases.context_of_build(inp["build"])
	var arms := FitSpace._arms_of(inp)
	var fa := PushCases.evaluate(PushCases.FULL, ctx, arms, PushCases.default_inputs())
	var tip_mm := float(fa["arms"][0]["result"]["tip_m"]) * 1000.0
	out.append({"label": "5\": full throttle, the top-plate gap opens by the push case's tip movement (0.125 mm up)",
		"ok": not full.is_empty() and tip_mm > 0.1 and tip_mm < 0.15 and _near(float(full["values"]["gap_mm"]), 5.46889) and _near(float(full["values"]["bent_mm"]) - float(full["values"]["gap_mm"]), tip_mm, 1.0e-9),
		"got": "tip %s, %s" % [tip_mm, str(full.get("values", {}))]})
	# a clash appears and clears: the top plate lowered so the unloaded gap is 1.0 mm
	var top := _plate(doc, AirframeDocument.ROLE_TOP)
	var z0 := float(top["z_mm"])
	top["z_mm"] = 28.968889 - 1.0 - AirframeDocument.plate_thickness_mm(top)
	var low := _find(FitSpace.report_of(inp)["items"], "bent_landing_m1_top_plate")
	top["z_mm"] = z0
	var back := _find(FitSpace.report_of(inp)["items"], "bent_landing_m1_top_plate")
	out.append({"label": "top plate lowered to a 1.0 mm gap: the landing bend (2.0 mm) closes it, -1.0 mm, red; put back it is close again",
		"ok": not low.is_empty() and str(low["state"]) == FitSpace.STATE_CLASH and _near(float(low["values"]["bent_mm"]), -1.0) and str(low["title"]).contains("meets the top plate")
			and str(back.get("state", "")) == FitSpace.STATE_CLOSE,
		"got": "%s / %s" % [low.get("values", {}), back.get("state", "")]})
	# 2. tool access, hand-worked
	var tool := _find(items, "tool_screw_top_1")
	out.append({"label": "5\": top screw 1, M3 button head: a 2 mm key (ISO 7380-1), short leg 18 mm (ISO 2936), open above: fits",
		"ok": not tool.is_empty() and str(tool["state"]) == FitSpace.STATE_CLEAR and _near(float(tool["values"]["key_mm"]), 2.0) and _near(float(tool["values"]["need_mm"]), 18.0)
			and is_inf(float(tool["values"]["free_mm"])) and str(tool["tag"]) == SourceTag.SOURCED,
		"got": str(tool.get("values", {}))})
	var over := AirframeDocument.make_plate(PackedVector2Array([Vector2(-30, 0), Vector2(0, 0), Vector2(0, 30), Vector2(-30, 30)]), [], 2.0, 30.0, AirframeDocument.ROLE_MID)
	doc.plates.append(over)
	var blocked := _find(FitSpace.report_of(inp)["items"], "tool_screw_top_1")
	over["z_mm"] = 44.0
	var high := _find(FitSpace.report_of(inp)["items"], "tool_screw_top_1")
	doc.plates.erase(over)
	out.append({"label": "a plate at z 30 over top screw 1: 4.685 mm free above the head, under the 18 mm short leg: blocked",
		"ok": not blocked.is_empty() and str(blocked["state"]) == FitSpace.STATE_CLASH and _near(float(blocked["values"]["free_mm"]), 30.0 - 25.315),
		"got": str(blocked.get("values", {}))})
	out.append({"label": "the same plate raised to z 44: 18.685 mm free, the key fits (the clash clears)",
		"ok": not high.is_empty() and str(high["state"]) == FitSpace.STATE_CLEAR and _near(float(high["values"]["free_mm"]), 44.0 - 25.315),
		"got": str(high.get("values", {}))})
	# 3. camera fit, hand-worked
	var micro := _find(items, "camera_micro")
	out.append({"label": "5\": micro camera 19 mm cube at 25 deg stands 25.25 mm in 21.5 mm between the plates: blocked; 26.0 mm between the standoffs",
		"ok": not micro.is_empty() and str(micro["state"]) == FitSpace.STATE_CLASH and _near(float(micro["values"]["standing"]), 25.2496)
			and _near(float(micro["values"]["gap"]), 21.5) and _near(float(micro["values"]["width_clear"]), 26.0),
		"got": str(micro.get("values", {}))})
	_with_tilt(s, 0.0)
	var level := _find(FitSpace.report(s, catalog)["items"], "camera_micro")
	out.append({"label": "tilt set to 0: the micro camera stands 19 mm in 21.5, and level it is 19 deep (front edge -74 to -55), short of the front standoffs (-53): fits (the clash clears)",
		"ok": not level.is_empty() and str(level["state"]) == FitSpace.STATE_CLEAR and _near(float(level["values"]["standing"]), 19.0) and is_inf(float(level["values"]["width_clear"])),
		"got": str(level.get("values", {}))})
	# 4. not sourced is grey
	var full_cam := _find(items, "camera_full")
	out.append({"label": "full-size camera: no published box opened, grey and tagged not sourced", "ok": str(full_cam.get("state", "")) == FitSpace.STATE_GREY and str(full_cam.get("tag", "")) == SourceTag.NOT_SOURCED, "got": str(full_cam)})
	var nano := _find(items, "camera_nano")
	out.append({"label": "nano 14 x 14 x 20: fits one way round and not the other, and the depth is not published: grey", "ok": str(nano.get("state", "")) == FitSpace.STATE_GREY, "got": str(nano.get("text", ""))})
	var plugs := 0
	for it in items:
		if str(it["group"]) == FitSpace.GROUP_PLUG and str(it["state"]) == FitSpace.STATE_GREY:
			plugs += 1
	out.append({"label": "plugs: FC, ESC, VTX, camera, receiver and the battery plug, all grey (no plug size or bend radius published)", "ok": plugs == 6, "got": str(plugs)})
	out.append({"label": "motor screws are not in the drawing's hardware: grey", "ok": str(_find(items, "tool_motor_screws").get("state", "")) == FitSpace.STATE_GREY, "got": ""})
	var k := FitSpace.key_for("countersunk", 3.0)
	out.append({"label": "a head with no standard row has no key: not known", "ok": not bool(k["known"]), "got": str(k)})
	# warn, never change the design
	out.append({"label": "the report changes nothing in the design (top plate height and tilt as found)", "ok": _near(float(_plate(doc, AirframeDocument.ROLE_TOP)["z_mm"]), z0) and doc.plates.size() == 6, "got": str(doc.plates.size())})
	return out


const PLANTS := ["direction_ignored", "tip_in_metres", "sign_flipped", "move_added_twice", "allowance_ignored", "long_leg_used", "side_flipped", "tilt_ignored", "width_halved"]


static func run() -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	FitSpace.plant = ""
	var real := cases(catalog)
	for c in real:
		results.append(TestResult.new("fit space: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	results.append(TestResult.new("fit space: all 14 hand-worked cases ran", real.size() == 14, str(real.size())))
	for p in PLANTS:
		FitSpace.plant = p
		var got := cases(catalog)
		FitSpace.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		results.append(TestResult.new("fit space: planted error '%s' is caught (all %d cases ran)" % [p, real.size()], got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	return results
