class_name TestFitSpace
extends RefCounted
## Frame work item 12, fit and space: hand-worked cases on the stock 5" (default "five_inch"), one TestResult per case, and every planted
## error in `FitSpace.plant` must break at least one of the SAME cases (the count of cases run is asserted, so a plant that stops the
## file from running cannot read as caught).
##
## Hand numbers, stock 5" (drawing heights, mm):
##   prop underside 5 + 23.96889 (PropHeight's mount) = 28.96889; top plate z 21.5, 2 thick -> top face 23.5; gap 5.46889
##   flat landing: the bottom plate (z -2) is 2.0 below the arms (z 0), so each arm end bends down through 2.0 mm (k x gap cap); the disc
##   tilts by the tip slope 1.5 x 2.0 / 74.6 = 0.040214 rad and the inboard blade tip (63.5 mm in) RISES 2.55362: net +0.55362
##   bent gap on landing = 5.46889 + 0.55362 = 6.02251, past PropHeight's allowance 0.25 x 23.96889 = 5.99222 -> clear
##   full throttle and hard turn: end +0.179, tilt -0.228 at the inboard tip, net -0.049 -> 5.420, close (the unloaded 5.47 is already close).
##   Re-pinned 2026-12-29: 4239d06 bends the 45-degree arm at E(45) = 49 GPa, not 70, so the +0.125, -0.160 and -0.035 before are / 0.7
##   battery XT60 (AMASS 15.5 x 8.1 face): flat 21.5 - 8.1 = 13.4, rear standoffs 26.0 - 15.5 = 10.5 -> 10.5 free; run 20.5 + 3 x 4.4 + 4.4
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
	# 1. prop gap under bend, hand-worked (flat landing), WITH the disc tilting: slope = 1.5 x (-2.0) / 74.6 = -0.040214 rad; the inboard
	# blade tip is 63.5 mm inboard (x = -63.5), so it rises 0.040214 x 63.5 = 2.55362; net +0.55362, bent gap 6.02251 > 5.99222: clear
	var land := _find(items, "bent_landing_m1_top_plate")
	out.append({"label": "5\": flat landing, props over the top plate: arm end 2.0 mm down, disc tilt lifts the inboard tip 2.554 mm, bent gap 6.02 mm, clear",
		"ok": not land.is_empty() and _near(float(land["values"]["gap_mm"]), 5.46889) and _near(float(land["values"]["move_mm"]), -2.0)
			and _near(float(land["values"]["tilt_mm"]), 2.55362, 0.002) and _near(float(land["values"]["bent_mm"]), 6.02251, 0.002)
			and str(land["state"]) == FitSpace.STATE_CLEAR and (land["values"]["motors"] as Array).size() == 4,
		"got": str(land.get("values", {}))})
	# full throttle: the arm end rises by the push case's tip movement d and the disc tilts, so the inboard tip moves d (1 - 1.5 x 63.5 / L)
	var full := _find(items, "bent_full_m1_top_plate")
	var ctx := PushCases.context_of_build(inp["build"])
	var arms := FitSpace._arms_of(inp)
	var fa := PushCases.evaluate(PushCases.FULL, ctx, arms, PushCases.default_inputs())
	var tip_mm := float(fa["arms"][0]["result"]["tip_m"]) * 1000.0
	var free_mm := float(fa["arms"][0]["result"]["free_length_m"]) * 1000.0
	var net := tip_mm * (1.0 - 1.5 * 63.5 / free_mm)
	out.append({"label": "5\": full throttle: end 0.179 mm up, the tilt lowers the inboard tip 0.23 mm, net -0.05 mm: bent gap 5.42 mm, close",
		"ok": not full.is_empty() and tip_mm > 0.1 / 0.7 and tip_mm < 0.15 / 0.7 and _near(free_mm, 74.6, 0.05) and net < -0.02 / 0.7 and net > -0.05 / 0.7
			and _near(float(full["values"]["bent_mm"]) - float(full["values"]["gap_mm"]), net, 1.0e-6) and str(full["state"]) == FitSpace.STATE_CLOSE,
		"got": "tip %s free %s net %s, %s" % [tip_mm, free_mm, net, str(full.get("values", {}))]})
	var turn := _find(items, "bent_pull_m1_top_plate")
	out.append({"label": "5\": hard turn: the same end movement and tilt as full throttle, bent gap 5.42 mm",
		"ok": not turn.is_empty() and _near(float(turn["values"]["bent_mm"]), float(full.get("values", {}).get("bent_mm", -1.0)), 0.005) and float(turn["values"]["tilt_mm"]) < -0.1,
		"got": str(turn.get("values", {}))})
	# the row shows its number, verbs agree with "props", and the allowance says whose figure it is
	out.append({"label": "landing row reads 'props 1, 2, 3, 4 clear the top plate on a flat landing: 6.02 mm' and names the allowance as the app's own 25 % of 23.97 mm, not sourced",
		"ok": str(land.get("title", "")) == "props 1, 2, 3, 4 clear the top plate on a flat landing: 6.02 mm"
			and str(land.get("text", "")).contains("the app's own allowance (PropHeight's 25 % of the 23.97 mm estimated mount height), not a sourced figure"),
		"got": "%s / %s" % [land.get("title", ""), land.get("text", "")]})
	# a clash appears and clears: the top plate raised so the prop just touches it unloaded (gap 0): full throttle closes it by the net
	# -0.035 mm (red); on landing the tilt opens it to +0.55 (close); put back it is close again
	var top := _plate(doc, AirframeDocument.ROLE_TOP)
	var z0 := float(top["z_mm"])
	top["z_mm"] = 28.968889 - AirframeDocument.plate_thickness_mm(top)
	var low_rep: Array = FitSpace.report_of(inp)["items"]
	var low := _find(low_rep, "bent_full_m1_top_plate")
	var low_land := _find(low_rep, "bent_landing_m1_top_plate")
	top["z_mm"] = z0
	var back := _find(FitSpace.report_of(inp)["items"], "bent_full_m1_top_plate")
	out.append({"label": "top plate at a 0 mm gap: full throttle meets it (net -0.03 mm, red), the landing does not (+0.55 mm, close); put back it is close again",
		"ok": not low.is_empty() and str(low["state"]) == FitSpace.STATE_CLASH and _near(float(low["values"]["bent_mm"]), net, 0.001) and str(low["title"]).contains("meet the top plate")
			and str(low_land.get("state", "")) == FitSpace.STATE_CLOSE and _near(float(low_land.get("values", {}).get("bent_mm", 0.0)), 0.55362, 0.002)
			and str(back.get("state", "")) == FitSpace.STATE_CLOSE,
		"got": "%s / %s / %s" % [low.get("values", {}), low_land.get("values", {}), back.get("state", "")]})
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
	# a non-cube box, so swapping sin and cos shows: 19 wide, 16 high, 22 long at 25 deg stands 22 sin 25 + 16 cos 25 = 23.7985 (not 26.70)
	var odd := FitSpace._fit_one(doc, 19.0, 16.0, 22.0, 25.0, -74.0, 21.5)
	out.append({"label": "a 19 x 16 x 22 box at 25 deg stands 22 sin 25 + 16 cos 25 = 23.80 mm (swapped it would be 26.70): blocked in 21.5",
		"ok": _near(float(odd["standing"]), 23.7985, 0.002) and str(odd["state"]) == FitSpace.STATE_CLASH, "got": str(odd)})
	# 4. not sourced is grey
	var full_cam := _find(items, "camera_full")
	out.append({"label": "full-size camera: no maker box with a depth opened; grey, not sourced, and the reason says full size is 28 mm wide",
		"ok": str(full_cam.get("state", "")) == FitSpace.STATE_GREY and str(full_cam.get("tag", "")) == SourceTag.NOT_SOURCED and str(full_cam.get("text", "")).contains("28 mm wide"), "got": str(full_cam)})
	var nano := _find(items, "camera_nano")
	out.append({"label": "nano 14 x 14 x 20: fits one way round and not the other, and the depth is not published: grey", "ok": str(nano.get("state", "")) == FitSpace.STATE_GREY, "got": str(nano.get("text", ""))})
	# 5. plugs: the stock board parts name no connector (grey); the pack's XT60 is checked
	var plugs := 0
	for it in items:
		if str(it["group"]) == FitSpace.GROUP_PLUG and str(it["state"]) == FitSpace.STATE_GREY and str(it["title"]).contains("part names no connector"):
			plugs += 1
	out.append({"label": "plugs: FC, ESC, VTX, camera and receiver name no connector in their part data: all five grey", "ok": plugs == 5, "got": str(plugs)})
	var bat := _find(items, "plug_battery")
	# XT60 face 15.5 x 8.1 flat: 21.5 - 8.1 = 13.4 high, 26.0 - 15.5 = 10.5 wide -> 10.5 free; run 20.5 + 3 x 4.4 + 4.4 = 38.1, open
	out.append({"label": "5\": XT60 battery plug (15.5 x 8.1, AMASS) flat between the plates past the rear standoffs: 10.5 mm free; 38.1 mm run behind (20.5 + 3 x 4.4 + 4.4), open",
		"ok": str(bat.get("state", "")) == FitSpace.STATE_CLEAR and _near(float(bat.get("values", {}).get("free_mm", 0.0)), 10.5) and _near(float(bat.get("values", {}).get("run_mm", 0.0)), 38.1)
			and str(bat.get("values", {}).get("family", "")) == "XT60", "got": str(bat)})
	var fc := Vector2(0.0, 21.5)
	var sh := FitSpace.board_plug("flight_controller", "test FC", "SH1.0", Vector2.ZERO, fc)
	var gh := FitSpace.board_plug("flight_controller", "test FC", "GH1.25", Vector2.ZERO, fc)
	var sh_low := FitSpace.board_plug("flight_controller", "test FC", "SH1.0", Vector2.ZERO, Vector2(0.0, 9.0))
	out.append({"label": "a part naming SH1.0: 6.3 mated + 3 x 0.8 + 0.8 bend = 9.5 mm in 21.5: 12.0 free; GH1.25: 7.3 + 4.0 = 11.3, 10.2 free; SH in 9.0 mm: 0.5 short, red",
		"ok": _near(float(sh["values"]["free_mm"]), 12.0) and _near(float(gh["values"]["free_mm"]), 10.2) and str(sh_low["state"]) == FitSpace.STATE_CLASH and _near(float(sh_low["values"]["free_mm"]), -0.5),
		"got": "%s / %s / %s" % [sh.get("values", {}), gh.get("values", {}), sh_low.get("values", {})]})
	# the totals line counts each state as the rows say (a grey row is never counted as blocked)
	var tally := {}
	for it in items:
		tally[str(it["state"])] = int(tally.get(str(it["state"]), 0)) + 1
	var counts: Dictionary = rep["counts"]
	var tally_ok := true
	for st in [FitSpace.STATE_CLASH, FitSpace.STATE_CLOSE, FitSpace.STATE_CLEAR, FitSpace.STATE_GREY]:
		tally_ok = tally_ok and int(counts.get(st, -1)) == int(tally.get(st, 0))
	out.append({"label": "the counts match the rows state by state (5\": 1 blocked, the micro camera)", "ok": tally_ok and int(counts.get(FitSpace.STATE_CLASH, 0)) == 1, "got": "%s vs %s" % [counts, tally]})
	out.append({"label": "motor screws are not in the drawing's hardware: grey", "ok": str(_find(items, "tool_motor_screws").get("state", "")) == FitSpace.STATE_GREY, "got": ""})
	var k := FitSpace.key_for("countersunk", 3.0)
	out.append({"label": "a head with no standard row has no key: not known", "ok": not bool(k["known"]), "got": str(k)})
	# warn, never change the design
	out.append({"label": "the report changes nothing in the design (top plate height and tilt as found)", "ok": _near(float(_plate(doc, AirframeDocument.ROLE_TOP)["z_mm"]), z0) and doc.plates.size() == 6, "got": str(doc.plates.size())})
	return out


const CASES := 20
const PLANTS := ["direction_ignored", "tip_in_metres", "sign_flipped", "move_added_twice", "allowance_ignored", "long_leg_used", "side_flipped", "tilt_ignored", "width_halved",
	"tilt_cos_sin_swapped", "grey_counted_as_clash", "tilt_left_out", "tilt_sign_flipped", "allowance_unlabelled", "bend_left_out", "xt60_face_shrunk"]


static func run() -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	FitSpace.plant = ""
	var real := cases(catalog)
	for c in real:
		results.append(TestResult.new("fit space: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	results.append(TestResult.new("fit space: all %d hand-worked cases ran" % CASES, real.size() == CASES, str(real.size())))
	for p in PLANTS:
		FitSpace.plant = p
		var got := cases(catalog)
		FitSpace.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		results.append(TestResult.new("fit space: planted error '%s' is caught (all %d cases ran)" % [p, real.size()], got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	results.append_array(TestFitCarry.run())
	# 12d: a coaxial pair's row names its two props by level, never "prop 1 clears the prop 1".
	var self_rows := 0
	var coax := 0
	var re := RegEx.create_from_string("props? ([0-9, ]+?) \\w+(?: to)? the prop \\1\\b")
	for it in FitSpace.report(DesignSession.default_for_class("heavy_lift_x8"), catalog)["items"]:
		var t := str(it["title"])
		if re.search(t) != null:
			self_rows += 1
		if t.begins_with("upper prop") and t.contains("the lower prop"):
			coax += 1
	results.append(TestResult.new("fit space: X8 coaxial rows read 'upper prop N ... the lower prop N', none names a prop against itself", self_rows == 0 and coax > 0, "%d self, %d coaxial" % [self_rows, coax]))
	# The review's miss: hiding the panel's Back passed this suite. The report is only useful through the panel's way back to the sheet, so the
	# panel built from this report must show Back; and the screen plant must fail it.
	for p in ["", "back_hidden"]:
		FitSpotsView.plant = p
		var view := FitSpotsView.new()
		view.show_report(FitSpace.report(_session(), catalog))
		var shown := view.back_button != null and view.back_button.visible and view.back_button.text != ""
		view.free()
		FitSpotsView.plant = ""
		if p == "":
			results.append(TestResult.new("fit space: the panel built from the report shows its Back button", shown, ""))
		else:
			results.append(TestResult.new("fit space: planted error 'back_hidden' is caught", not shown, ""))
	return results
