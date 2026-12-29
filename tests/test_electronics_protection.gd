class_name TestElectronicsProtection
extends RefCounted
## Frame work item 13, protecting electronics: hand-worked cases on the stock 5" (default "five_inch", layout = its own class model), one
## TestResult per case, and every planted error in `ElectronicsProtection.plant` / `ProtectionView.plant` must break at least one of the SAME
## cases (the count of cases run is asserted, so a plant that stops the file from running cannot read as caught).
##
## Hand numbers, stock 5" (drawing mm; the class model's own coordinates):
##   M4 (front left) motor at (-77.781767, -77.781722), 110.0000 mm out on the diagonal. The drawn stack board spans x -18..18, y -18..66,
##   so the lead leaves it at the corner (-18, -18): 18 x 1.41421 = 25.456 mm out. Bell radius 22 x 1.27 / 2 = 13.97 mm, so the route
##   ends at 110.000 - 13.970 = 96.030 mm. The arm (z 0, 5 thick: face 5.0) is the highest carbon face under it (the bottom plate's top is
##   0.0). Pocket FL 1's inner end vertex is (-23.334529, -23.334518), ON the diagonal: 23.33452 x 1.41421 = 33.000 mm out (first touch);
##   its outer end is at 55.000; pocket FL 2 runs 64.0 to 84.0. Four touches, all before 96.03. The bottom plate's outline (35.36 mm on the
##   diagonal) is under the bridged pocket, 5 mm below the wire: not a touch.
##   Antenna elements (heat-shrink surfaces of `antennas`): nearest point (-8.71, 87.31, 17.29); the top plate (z 21.5..23.5) ends at
##   y 74 there, so plan 87.31 - 74 = 13.31, height 21.5 - 17.29 = 4.21, distance sqrt(13.31^2 + 4.21^2) = 13.96 mm; no element over a plate.
##   O4 air unit 33.5 x 33.5 x 13 in the transmitter bay (0, 30.25): x -16.75..16.75, y 13.5..47.0, z 0..13. The nearest disc is BR's
##   (77.78, 77.78), radius 63.5: corner (16.75, 47.0) is sqrt(61.03^2 + 30.78^2) = 68.36 from its axis, 4.86 outside; disc underside
##   28.969 (PropHeight), 15.97 above the box; distance sqrt(4.86^2 + 15.97^2) = 16.69 mm > DJI's 10 mm.

const CASES := 23
const SCRATCH := "user://item13_scratch/"


static func _near(a: float, b: float, tol := 0.01) -> bool:
	return absf(a - b) <= tol


static func _row(rep: Dictionary, id: String) -> Dictionary:
	for r in rep.get("rows", []):
		if str(r["id"]) == id:
			return r
	return {}


static func _root() -> Node3D:
	return (load("res://assets/models/classes/five_inch.glb") as PackedScene).instantiate() as Node3D


static func _rep(s: DesignSession, catalog: PartsCatalog, root: Node3D, ticks := {}) -> Dictionary:
	return ElectronicsProtection.report_of(FrameTestReport.inputs_of(s, catalog), ElectronicsProtection.layout_of(root), ticks)


static func _plate_of(doc: AirframeDocument, owner: String) -> Dictionary:
	for p in doc.plates:
		if str(p.get("owner", "")) == owner:
			return p
	return {}


## Each case {label, ok, got}. The same list runs for the real code and for every plant.
static func cases(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var root := _root()
	var s := DesignSession.default_for_class("five_inch")
	var rep := _rep(s, catalog, root)
	# 1. one wire-edge crossing, hand-worked: M4's first touch is pocket FL 1's inner end, 33.000 mm out
	var m4 := _row(rep, "lead_M4")
	var v: Dictionary = m4.get("values", {})
	var first: Vector2 = m4.get("at_mm", Vector2.ZERO)
	out.append({"label": "5\": M4 lead first touches a carbon edge at pocket FL 1's inner end, 33.00 mm out on the arm (face 5.0 mm)",
		"ok": not m4.is_empty() and _near(first.length(), 33.0, 0.05) and _near(float(v.get("face_mm", 0.0)), 5.0) and str(m4["state"]) == ElectronicsProtection.STATE_LOOK
			and str(m4["text"]).contains("pocket arm FL 1") and str(m4["tag"]) == SourceTag.DERIVED,
		"got": "%s %s" % [first.length(), str(m4.get("title", ""))]})
	# 2. the whole route: from the board's corner (25.456) to the bell edge (96.030), four touches (33, 55, 64, 84), the lower outline bridged
	var to_r := (v.get("to", Vector2.ZERO) as Vector2).length()
	var from_r := (v.get("from", Vector2.ZERO) as Vector2).length()
	var radii: Array = [first.length()]
	for p in v.get("more_at", []):
		radii.append((p as Vector2).length())
	out.append({"label": "5\": M4 lead runs 25.46 to 96.03 mm out and touches 4 edges at 33, 55, 64 and 84 mm (the bottom plate's edge under a pocket is bridged)",
		"ok": int(v.get("touches", 0)) == 4 and _near(from_r, 25.456, 0.01) and _near(to_r, 96.030, 0.01) and radii.size() == 4
			and _near(radii[1], 55.0, 0.05) and _near(radii[2], 64.0, 0.05) and _near(radii[3], 84.0, 0.05),
		"got": "from %s to %s radii %s" % [from_r, to_r, radii]})
	# 3. all four leads, the same (the frame is symmetric)
	var all4 := true
	for nm in ["M1", "M2", "M3", "M4"]:
		var r := _row(rep, "lead_" + nm)
		all4 = all4 and int((r.get("values", {}) as Dictionary).get("touches", -1)) == 4
	out.append({"label": "5\": every motor lead touches 4 carbon edges", "ok": all4, "got": str(rep.get("counts", {}))})
	# 4. the clash clears when the part changes: the FL arm drawn without its two pockets, M4's lead crosses nothing
	var s2 := DesignSession.default_for_class("five_inch")
	var inp2 := FrameTestReport.inputs_of(s2, catalog)
	var arm: Dictionary = _plate_of(inp2["shape_doc"], "arm_FL")
	var holes: Array = arm.get("holes", [])
	var names: Array = arm.get("hole_names", [])
	for k in range(names.size() - 1, -1, -1):
		if str(names[k]).begins_with("pick_pocket_arm_FL"):
			holes.remove_at(k)
			names.remove_at(k)
	var rep2 := ElectronicsProtection.report_of(inp2, ElectronicsProtection.layout_of(root), {})
	var m4b := _row(rep2, "lead_M4")
	out.append({"label": "5\": FL arm without its pockets: M4's lead crosses no carbon edge (pass); the other leads still 4",
		"ok": str(m4b.get("state", "")) == ElectronicsProtection.STATE_PASS and int((m4b.get("values", {}) as Dictionary).get("touches", -1)) == 0
			and int((_row(rep2, "lead_M1").get("values", {}) as Dictionary).get("touches", -1)) == 4,
		"got": str(m4b.get("title", ""))})
	# 5. antenna, hand-worked: 13.96 mm from the top plate, clear of every outline: PASS, distance shown and NOT judged (no clearance sourced)
	var ant := _row(rep, "antenna_carbon")
	var av: Dictionary = ant.get("values", {})
	out.append({"label": "5\": antenna elements 13.96 mm from the top plate, clear of the outline: pass, tagged derived, distance not judged",
		"ok": str(ant.get("state", "")) == ElectronicsProtection.STATE_PASS and _near(float(av.get("mm", 0.0)), 13.96, 0.02) and str(av.get("plate", "")) == "top plate"
			and not bool(av.get("shadow", true)) and str(ant["text"]).contains("not judged") and str(ant["tag"]) == SourceTag.DERIVED and not av.has("need_mm"),
		"got": "%s %s" % [str(ant.get("state", "")), str(av)]})
	# 6. move the antenna 20 mm forward on the layout: its elements go over the top plate (look); back again: pass
	var node := root.find_child("antennas", true, false) as Node3D
	node.position.z -= 0.020
	var moved := _row(_rep(s, catalog, root), "antenna_carbon")
	node.position.z += 0.020
	var back := _row(_rep(s, catalog, root), "antenna_carbon")
	out.append({"label": "5\": antenna moved 20 mm forward is inside the carbon outline (look); moved back it is clear (pass)",
		"ok": str(moved.get("state", "")) == ElectronicsProtection.STATE_LOOK and bool((moved.get("values", {}) as Dictionary).get("shadow", false))
			and str(back.get("state", "")) == ElectronicsProtection.STATE_PASS,
		"got": "%s / %s" % [str(moved.get("title", "")), str(back.get("title", ""))]})
	# 7. DJI's own antenna: 5 cm from carbon is sourced, so 13.96 mm FAILS, cited to the manual's page 9
	var o4 := DesignSession.from_selection(s, "antenna", "antenna_dji_o4_pro")
	var o4a := _row(_rep(o4, catalog, root), "antenna_carbon")
	out.append({"label": "5\" with the O4 antenna: 13.96 mm is inside DJI's 50 mm: fail, sourced, page 9",
		"ok": str(o4a.get("state", "")) == ElectronicsProtection.STATE_FAIL and _near(float((o4a.get("values", {}) as Dictionary).get("need_mm", 0.0)), 50.0)
			and str(o4a["tag"]) == SourceTag.SOURCED and str(o4a["text"]).contains("p. 9") and str(o4a["text"]).contains("5 cm"),
		"got": str(o4a.get("title", ""))})
	# 8. ... and moved 40 mm aft it clears 50 mm (plan 53.3 from the plate's rear edge): pass
	node.position.z += 0.040
	var o4b := _row(_rep(o4, catalog, root), "antenna_carbon")
	node.position.z -= 0.040
	out.append({"label": "5\" with the O4 antenna moved 40 mm aft: past DJI's 50 mm, pass",
		"ok": str(o4b.get("state", "")) == ElectronicsProtection.STATE_PASS and float((o4b.get("values", {}) as Dictionary).get("mm", 0.0)) >= 50.0,
		"got": str(o4b.get("title", ""))})
	# 9. bare pads on carbon (CarbonContact): the stock 5" has four bare boards and no insulator: fail; with tape named: pass
	var bp := _row(rep, "bare_pads")
	var inp3 := FrameTestReport.inputs_of(s, catalog)
	(inp3["build"] as Build).board_insulator = "tape"
	var bp2 := _row(ElectronicsProtection.report_of(inp3, ElectronicsProtection.layout_of(root), {}), "bare_pads")
	out.append({"label": "5\": four bare boards on carbon with no insulator: fail; with tape under them: pass",
		"ok": str(bp.get("state", "")) == ElectronicsProtection.STATE_FAIL and ((bp.get("values", {}) as Dictionary).get("parts", []) as Array).size() == 4
			and str(bp2.get("state", "")) == ElectronicsProtection.STATE_PASS,
		"got": "%s / %s" % [str(bp.get("state", "")), str(bp2.get("state", ""))]})
	# 10. VTX heat: no efficiency, input power or thermal model is published: grey, not sourced, and counted as grey (not pass)
	var heat := _row(rep, "vtx_heat")
	var counts: Dictionary = rep.get("counts", {})
	out.append({"label": "5\": the VTX's heat is grey (no efficiency or thermal model sourced) and the counts say 1 grey, 1 pass, 5 look, 1 fail",
		"ok": str(heat.get("state", "")) == ElectronicsProtection.STATE_GREY and str(heat.get("tag", "")) == SourceTag.NOT_SOURCED
			and int(counts.get("grey", -1)) == 1 and int(counts.get("pass", -1)) == 1 and int(counts.get("look", -1)) == 4 and int(counts.get("fail", -1)) == 1,
		"got": str(counts)})
	# 11. the O4 air unit to the props, hand-worked 16.69 mm: further than DJI's 1 cm (look), estimate (prop heights), page 8
	var o4v := DesignSession.from_selection(s, "vtx", "vtx_dji_o4_pro")
	var o4rep := _rep(o4v, catalog, root)
	var wash := _row(o4rep, "o4_props")
	out.append({"label": "5\" with the O4 air unit: 16.69 mm from the nearest prop disc, further than DJI's 10 mm: look, estimate, page 8",
		"ok": str(wash.get("state", "")) == ElectronicsProtection.STATE_LOOK and _near(float((wash.get("values", {}) as Dictionary).get("mm", 0.0)), 16.69, 0.02)
			and str(wash.get("tag", "")) == SourceTag.ESTIMATE and str(wash.get("text", "")).contains("p. 8") and not _row(o4rep, "o4_enclosed").is_empty(),
		"got": str(wash.get("title", ""))})
	# 12. the checklist: sourced items cite a URL; dust, temperatures and (non-O4) VTX airflow are grey and say "Not sourced"
	var sourced_ok := true
	var grey_ids: Array = []
	for r in rep["rows"]:
		if str(r["kind"]) != ElectronicsProtection.KIND_ITEM:
			continue
		if str(r["state"]) == ElectronicsProtection.STATE_ITEM:
			sourced_ok = sourced_ok and str(r["text"]).contains("https://")
		else:
			grey_ids.append(str(r["id"]))
			sourced_ok = sourced_ok and str(r["text"]).contains("Not sourced") and str(r["tag"]) == SourceTag.NOT_SOURCED
	grey_ids.sort()
	out.append({"label": "5\": 10 checklist items; the sourced ones cite their page, dust / temperatures / VTX airflow are grey",
		"ok": sourced_ok and grey_ids == ["dust_ports", "temps_after_flight", "vtx_airflow"] and int(counts.get("items", 0)) == 10,
		"got": "%s %s" % [grey_ids, counts.get("items", 0)]})
	# 13. ticks save and reopen: two ticks through a real design file on disk, read back ticked
	var saved_dir := DesignFile.dir
	DesignFile.dir = SCRATCH
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SCRATCH))
	var st := DesignSession.default_for_class("five_inch")
	st.set_protection_tick("coating", true)
	st.set_protection_tick("dust_ports", true)
	var path := str(DesignFile.save(st, "item13 ticks").get("path", ""))
	var loaded := DesignFile.load_file(path, catalog)
	DesignFile.dir = saved_dir
	var back_s: DesignSession = loaded.get("session")
	var trep := _rep(back_s, catalog, root, back_s.protection_ticks()) if back_s != null else {}
	out.append({"label": "ticks on 'coating' and 'dust_ports' save in the design file and reopen ticked (2 of 10)",
		"ok": back_s != null and back_s.protection_ticks().keys().size() == 2 and bool(_row(trep, "coating").get("ticked", false))
			and bool(_row(trep, "dust_ports").get("ticked", false)) and int((trep.get("counts", {}) as Dictionary).get("ticked", 0)) == 2,
		"got": str(back_s.protection_ticks() if back_s != null else loaded)})
	# 14. unticking stores nothing (a file with no ticks has no protection block)
	st.set_protection_tick("coating", false)
	st.set_protection_tick("dust_ports", false)
	out.append({"label": "unticking every item leaves no protection block in the design file",
		"ok": st.protection_ticks().is_empty() and not DesignFile.to_dict(st, "x").has("protection"), "got": str(DesignFile.to_dict(st, "x").get("protection", {}))})
	# 15. no layout: the antenna row is grey (nothing guessed), the leads start at the frame's centre and say so
	var bare := ElectronicsProtection.report_of(FrameTestReport.inputs_of(s, catalog), {}, {})
	out.append({"label": "no layout: antenna place grey, leads routed from the frame's centre (said)",
		"ok": str(_row(bare, "antenna_carbon").get("state", "")) == ElectronicsProtection.STATE_GREY and str(_row(bare, "lead_M4").get("text", "")).contains("frame's centre"),
		"got": str(_row(bare, "antenna_carbon").get("title", ""))})
	# 16. a ceramic receiver: inside the stack under the top plate, look, ExpressLRS quoted
	var cer := _row(_rep(DesignSession.from_selection(s, "receiver", "rx_elrs_2400_nano"), catalog, root), "rx_ceramic")
	out.append({"label": "5\" with a ceramic-antenna receiver: buried under the top plate, look, ExpressLRS quoted",
		"ok": str(cer.get("state", "")) == ElectronicsProtection.STATE_LOOK and str(cer.get("text", "")).contains("expresslrs.org"), "got": str(cer.get("title", ""))})
	# 19. moving the antenna (item 13b): 30 mm fore puts the elements (nearest y 87.31) at y 57.3, under the top plate (it ends at y 74):
	# in carbon's shadow, so the row turns from pass to look; the move saves in the design file and reopens moved, the row still look
	var mv := DesignSession.default_for_class("five_inch")
	mv.set_protection_offset("antenna", Vector2(-30.0, 0.0))
	var mrep := ElectronicsProtection.report(mv, catalog, root)
	DesignFile.dir = SCRATCH
	var mpath := str(DesignFile.save(mv, "item13 moved").get("path", ""))
	var mload := DesignFile.load_file(mpath, catalog)
	DesignFile.dir = saved_dir
	var mback: DesignSession = mload.get("session")
	var mrep2 := ElectronicsProtection.report(mback, catalog, root) if mback != null else {}
	out.append({"label": "antenna moved 30 mm fore: pass -> look (under the top plate); saved, reopened 30 mm fore and still look",
		"ok": str(_row(rep, "antenna_carbon").get("state", "")) == ElectronicsProtection.STATE_PASS
			and str(_row(mrep, "antenna_carbon").get("state", "")) == ElectronicsProtection.STATE_LOOK
			and mback != null and (mback.protection_offsets().get("antenna", Vector2.ZERO) as Vector2).is_equal_approx(Vector2(-30.0, 0.0))
			and str(_row(mrep2, "antenna_carbon").get("state", "")) == ElectronicsProtection.STATE_LOOK,
		"got": "%s / %s / %s" % [_row(mrep, "antenna_carbon").get("title", ""), mback.protection_offsets() if mback != null else mload, _row(mrep2, "antenna_carbon").get("state", "")]})
	# 20. moving the O4 air unit 10 mm up: its box top rises from 13 to 23 mm, 10 mm nearer BR's disc underside (28.97): sqrt(4.86^2 + 5.97^2)
	# = 7.70 mm, inside DJI's 10 mm, so look -> pass; and it reopens moved
	var vx := DesignSession.from_selection(s, "vtx", "vtx_dji_o4_pro")
	var v0 := _row(ElectronicsProtection.report(vx, catalog, root), "o4_props")
	vx.set_protection_offset("vtx", Vector2(0.0, 10.0))
	var v1 := _row(ElectronicsProtection.report(vx, catalog, root), "o4_props")
	out.append({"label": "O4 air unit moved 10 mm up: 16.69 -> 7.70 mm from the props, look -> pass",
		"ok": str(v0.get("state", "")) == ElectronicsProtection.STATE_LOOK and str(v1.get("state", "")) == ElectronicsProtection.STATE_PASS
			and _near(float((v1.get("values", {}) as Dictionary).get("mm", 0.0)), 7.70, 0.02) and str(v1.get("text", "")).contains("10.0 mm up"),
		"got": "%s / %s" % [v0.get("title", ""), v1.get("title", "")]})
	# 21. one lead row per motor: 4 on the 5", 8 on both coaxial X8s (the cinelifter and the heavy lifter), named apart
	var lead_counts := {}
	var lead_ok := true
	for cid in ["five_inch", "cinelifter", "heavy_lift_x8"]:
		var cs := DesignSession.default_for_class(cid)
		var cinp := FrameTestReport.inputs_of(cs, catalog)
		var crep := ElectronicsProtection.report_of(cinp, {}, {})
		var ids := {}
		for r in crep.get("rows", []):
			if str(r["id"]).begins_with("lead_"):
				ids[str(r["id"])] = true
		lead_counts[cid] = "%d of %d" % [ids.size(), (cinp["build"] as Build).motor_count()]
		lead_ok = lead_ok and ids.size() == (cinp["build"] as Build).motor_count()
	out.append({"label": "one lead row per motor: 5\" 4 of 4, cinelifter 8 of 8, heavy lift X8 8 of 8",
		"ok": lead_ok and str(lead_counts.get("heavy_lift_x8", "")) == "8 of 8" and str(lead_counts.get("cinelifter", "")) == "8 of 8" and str(lead_counts.get("five_inch", "")) == "4 of 4",
		"got": str(lead_counts)})
	# 22. the frames guide says file or chamfer, never sleeve or grommet: no row advises either
	var sleeve := []
	for r in rep["rows"]:
		if not (str(r["id"]).begins_with("lead_") or str(r["id"]) == "sleeve_leads"):
			continue   # bare_pads quotes CarbonContact's own sources, not the frames guide
		var t := (str(r["title"]) + " " + str(r["text"])).to_lower()
		if t.contains("sleeve") or t.contains("grommet"):
			sleeve.append(str(r["id"]))
	out.append({"label": "no lead or edge row advises a sleeve or grommet (not on the cited page); the edge item quotes the filing advice",
		"ok": sleeve.is_empty() and str(_row(rep, "sleeve_leads").get("text", "")).contains("filing those rough and sharp edges"), "got": str(sleeve)})
	# 23. the coating keep-clear item carries the guide's air-unit row, with the page
	var cc := str(_row(rep, "coating_clear").get("text", ""))
	out.append({"label": "coating keep-clear item names the air unit's cooling openings and thermal interfaces, citing the coating page",
		"ok": cc.contains("cooling openings, connectors, camera and thermal interfaces") and cc.contains("oscarliang.com/waterproofing-drone-electronics"), "got": cc.left(80)})
	# 17. the screen: a modelled row shows its figure and tag in its state's colour; an unsourced item is grey, a sourced one is not
	var view := ProtectionView.new()
	view.show_report(rep)
	var ant_btn: Button = null
	for i in view.checks.size():
		if str(view.checks[i]["id"]) == "antenna_carbon":
			ant_btn = view.check_buttons[i]
	var dust: CheckBox = null
	var coat: CheckBox = null
	for cb in view.item_boxes:
		if str(cb.get_meta("item_id")) == "dust_ports":
			dust = cb
		elif str(cb.get_meta("item_id")) == "coating":
			coat = cb
	out.append({"label": "screen: the antenna row reads its 14.0 mm figure with [derived] in green; dust item grey, coating item not",
		"ok": ant_btn != null and ant_btn.text.contains("14.0 mm") and ant_btn.text.contains("[derived]") and ant_btn.get_meta("colour") == ProtectionView.PASS_COL
			and dust != null and dust.get_meta("colour") == ProtectionView.GREY_COL and coat != null and coat.get_meta("colour") != ProtectionView.GREY_COL
			and view.check_buttons.size() == 7 and view.item_boxes.size() == 10,
		"got": "%s | %s %s" % [ant_btn.text if ant_btn != null else "none", view.check_buttons.size(), view.item_boxes.size()]})
	# 18. the screen: ticking a box says which item
	var heard: Array = []
	view.tick_changed.connect(func(id: String, on: bool) -> void: heard.append([id, on]))
	if coat != null:
		coat.button_pressed = true
	out.append({"label": "screen: ticking 'coating' emits tick_changed(coating, true)", "ok": heard == [["coating", true]], "got": str(heard)})
	view.free()
	root.free()
	return out


const PLANTS := ["holes_ignored", "route_to_motor_centre", "bridging_ignored", "height_ignored", "shadow_ignored", "clearance_cm_as_mm",
	"o4_rule_on_all", "grey_counted_as_pass", "carbon_contact_ignored", "wash_plan_only", "heat_claimed", "ticks_not_saved"]
const VIEW_PLANTS := ["grey_item_coloured", "tag_dropped"]


static func run() -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	ElectronicsProtection.plant = ""
	ProtectionView.plant = ""
	var real := cases(catalog)
	for c in real:
		results.append(TestResult.new("protection: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	results.append(TestResult.new("protection: all %d hand-worked cases ran" % CASES, real.size() == CASES, str(real.size())))
	for p in PLANTS + VIEW_PLANTS:
		if p in VIEW_PLANTS:
			ProtectionView.plant = p
		else:
			ElectronicsProtection.plant = p
		var got := cases(catalog)
		ElectronicsProtection.plant = ""
		ProtectionView.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		results.append(TestResult.new("protection: planted error '%s' is caught (all %d cases ran)" % [p, real.size()], got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	results.append_array(cache_cases(catalog))
	results.append_array(screen(catalog))
	return results


## The cached `ElectronicsProtection.report`: the same design twice gives the identical report, and after each change the report reads
## (a plate, a part, a builder's move, a tick, the catalogue record of a fitted part edited in place) the report must change AND equal a
## freshly computed uncached `report_of`. A cache that is never invalidated keeps returning the first report and fails these.
static func cache_cases(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var root := _root()
	var s := DesignSession.default_for_class("five_inch")
	var fresh := func(sess: DesignSession, cat: PartsCatalog) -> Dictionary:
		return ElectronicsProtection.report_of(FrameTestReport.inputs_of(sess, cat), ElectronicsProtection.layout_of(root),
			sess.protection_ticks(), sess.protection_offsets())
	var r1 := ElectronicsProtection.report(s, catalog, root)
	var r2 := ElectronicsProtection.report(s, catalog, root)
	out.append(TestResult.new("protection cache: the same design twice gives the identical (cached) report, equal to an uncached one",
		bool(r1.get("ok", false)) and r1 == r2 and r1 == fresh.call(s, catalog), "rows %d" % (r1.get("rows", []) as Array).size()))
	r2["rows"] = []
	out.append(TestResult.new("protection cache: a caller editing its copy does not edit the cache",
		ElectronicsProtection.report(s, catalog, root) == r1, ""))
	var prev := r1
	var edits := [
		["a plate made 6 mm thick", func() -> void: s.set_plate_thickness(0, 6.0)],
		["the VTX moved 10 mm up", func() -> void: s.set_protection_offset("vtx", Vector2(0.0, 10.0))],
		["the antenna moved 30 mm forward", func() -> void: s.set_protection_offset("antenna", Vector2(-30.0, 0.0))],
		["a checklist item ticked", func() -> void: s.set_protection_tick(str(_first_item(prev)), true)],
	]
	for st in edits:
		var rev := s.revision
		(st[1] as Callable).call()
		var now := ElectronicsProtection.report(s, catalog, root)
		out.append(TestResult.new("protection cache: after %s the report changes and equals an uncached one" % st[0],
			s.revision != rev and now != prev and now == fresh.call(s, catalog), "revision %d -> %d" % [rev, s.revision]))
		prev = now
	# A fitted part's catalogue record edited in place (a bench or custom part re-entered under its id): no session revision moves.
	var own := PartsCatalog.load_default()
	var t := DesignSession.default_for_class("five_inch")
	var before := ElectronicsProtection.report(t, own, root)
	var motor: Dictionary = own.get_part(str(t.selection.get("motor", "")))
	var specs: Dictionary = motor.get("specs", {})
	specs["bell_diameter_ratio"] = float(specs.get("bell_diameter_ratio", 1.27)) * 1.5
	var after := ElectronicsProtection.report(t, own, root)
	out.append(TestResult.new("protection cache: the fitted motor's record edited in place changes the report, equal to an uncached one",
		after != before and after == fresh.call(t, own), str(motor.get("id", ""))))
	return out


static func _first_item(rep: Dictionary) -> String:
	for r in rep.get("rows", []):
		if str(r.get("kind", "")) == ElectronicsProtection.KIND_ITEM:
			return str(r["id"])
	return ""


## The panel in the Design Space, beside the 3D layout: it reads the layout ON SCREEN, rings every modelled spot, a press looks at that spot,
## and a tick goes into the session.
static func screen(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	var shown := ds.show_protection()
	var panel := ds.protection_panel()
	out.append(TestResult.new("protection screen: the checklist opens docked at the right, beside the 3D layout",
		bool(shown.get("ok", false)) and panel != null and is_equal_approx(panel.position.x + panel.size.x, 1280.0 - DesignSpace.SV_MARGIN) and panel.size.x < 640.0,
		"%s %s %s" % [shown, str(panel.position) if panel != null else "", str(panel.size) if panel != null else ""]))
	var ant := _row(ds.protection_report(), "antenna_carbon")
	out.append(TestResult.new("protection screen: it measures the antenna on the layout on screen (13.96 mm, as on the class model)",
		_near(float((ant.get("values", {}) as Dictionary).get("mm", 0.0)), 13.96, 0.02), str(ant.get("title", ""))))
	# 4 leads x 4 touches + the antenna's one = 17 rings
	out.append(TestResult.new("protection screen: 17 rings (16 lead touches, 1 antenna spot)", ds.protection_markers().size() == 17, str(ds.protection_markers().size())))
	var idx := -1
	if panel != null:
		for i in panel.checks.size():
			if str(panel.checks[i]["id"]) == "antenna_carbon":
				idx = i
	var focused := false
	if idx >= 0:
		panel.check_buttons[idx].pressed.emit()
		for m in ds.protection_markers():
			if int(m.get_meta("check")) == idx:
				var at := PickRegistry._xform_to(m as Node3D, ds._stage) * Vector3.ZERO
				focused = (m as Node3D).scale.x > 1.5 and ds.rig.goal_target.distance_to(at) < 1.0e-6
	out.append(TestResult.new("protection screen: pressing the antenna row grows its ring and the camera looks at it", focused, str(idx)))
	var ticked := false
	if panel != null:
		for cb in panel.item_boxes:
			if str(cb.get_meta("item_id")) == "sleeve_leads":
				cb.button_pressed = true
		ticked = bool(ds.session.protection_ticks().get("sleeve_leads", false)) and panel.counts_label.text.contains("1 of 10")
	out.append(TestResult.new("protection screen: ticking a box saves it in the session and the counts follow", ticked, panel.counts_label.text if panel != null else ""))
	ds.clear_protection()
	out.append(TestResult.new("protection screen: closing removes the rings", ds.protection_markers().is_empty(), ""))
	ds.free()
	return out


## In the TREE at 1280x800 and 1024x600 (the root's size set here): the docked panel fits inside the window, and every ring, projected
## through the camera on screen, is inside the view and outside the panel's rect.
static func fit(tree: SceneTree) -> Array:
	var out: Array = []
	var saved := tree.root.size
	for sz in [Vector2i(1280, 800), Vector2i(1024, 600)]:
		for _try in 5:
			tree.root.size = sz
			await tree.process_frame
			if tree.root.size == sz:
				break
		var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), PartsCatalog.load_default())
		ds.set_anchors_preset(Control.PRESET_FULL_RECT)
		tree.root.add_child(ds)
		await tree.process_frame
		ds.show_protection()
		ds.rig.snap()
		ds.apply_camera()
		await tree.process_frame
		await tree.process_frame
		var view := tree.root.get_visible_rect()
		var panel := ds.protection_panel()
		var pr := panel.get_global_rect() if panel != null else Rect2()
		out.append(TestResult.new("protection fit %dx%d: the window is that size and the panel lies inside it" % [sz.x, sz.y],
			tree.root.size == sz and panel != null and view.encloses(pr) and pr.size.x <= ProtectionView.WIDTH + 0.5,
			"%s panel %s" % [view, pr]))
		var hidden: Array = []
		var outside: Array = []
		var vs := Vector2(ds.viewport.size)
		for m in ds.protection_markers():
			var w := (m as Node3D).global_position
			var p := ds.camera.unproject_position(w) * ds.size / vs + ds.get_global_rect().position
			if ds.camera.is_position_behind(w) or not view.has_point(p):
				outside.append(str(m.name))
			elif pr.has_point(p):
				hidden.append(str(m.name))
		out.append(TestResult.new("protection fit %dx%d: all %d rings on screen, none under the panel" % [sz.x, sz.y, ds.protection_markers().size()],
			ds.protection_markers().size() == 17 and hidden.is_empty() and outside.is_empty(), "under %s, off %s" % [hidden, outside]))
		# the whole drawn frame (its bounds' eight corners, props included) stays in the strip left of the panel
		var corners_under: Array = []
		var bb: AABB = ds.fit_frame_bounds()
		for k in 8:
			var cw := ds._stage.global_transform * bb.get_endpoint(k)
			var cp := ds.camera.unproject_position(cw) * ds.size / vs + ds.get_global_rect().position
			if cp.x >= pr.position.x or not view.has_point(cp):
				corners_under.append(cp.round())
		out.append(TestResult.new("protection fit %dx%d: the whole frame is drawn left of the panel" % [sz.x, sz.y], corners_under.is_empty(), str(corners_under)))
		tree.root.remove_child(ds)
		ds.free()
	tree.root.size = saved
	out.append_array(await steps(tree))
	return out


const UI_PLANTS := {"rebuild_on_step": "view", "meshes_stay": "ds", "no_shift": "ds"}


static func _set_ui_plant(p: String) -> void:
	ProtectionView.plant = p if UI_PLANTS.get(p, "") == "view" else ""
	DesignSpace.prot_plant = p if UI_PLANTS.get(p, "") == "ds" else ""


static func _screen_of(ds: DesignSpace, w: Vector3) -> Vector2:
	return ds.camera.unproject_position(w) * ds.size / Vector2(ds.viewport.size) + ds.get_global_rect().position


static func _click(tree: SceneTree, at: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		ev.position = tree.root.get_final_transform() * at
		ev.global_position = ev.position
		tree.root.push_input(ev)
		await tree.process_frame


## The panel's steppers and the 3D picture in the TREE at 1024x600, for the real code and each planted error in UI_PLANTS: each
## case {label, ok, got}.
static func step_cases(tree: SceneTree) -> Array:
	var out: Array = []
	# the 5" with the O4 air unit: the one VTX the checks place, so the one drawn as a box that moves
	var o4 := DesignSession.from_selection(DesignSession.default_for_class("five_inch"), "vtx", "vtx_dji_o4_pro")
	var ds := DesignSpace.new(o4, PartsCatalog.load_default())
	ds.set_anchors_preset(Control.PRESET_FULL_RECT)
	tree.root.add_child(ds)
	await tree.process_frame
	ds.show_protection()
	ds.rig.snap()
	ds.apply_camera()
	await tree.process_frame
	await tree.process_frame
	var panel := ds.protection_panel()
	var pr := panel.get_global_rect()
	# a. the picture is shifted into the strip left of the panel: the frame's centre projects at the strip's centre, not the view's
	var cx := _screen_of(ds, ds._stage.global_transform * ds.rig.goal_target).x
	var strip_mid := (pr.position.x - DesignSpace.SV_MARGIN) * 0.5
	out.append({"label": "the frame's centre sits mid-strip left of the panel (the panel shift is applied), not mid-view",
		"ok": absf(cx - strip_mid) < 40.0 and ds.protection_view_shift_m() > 0.0, "got": "x %.0f strip mid %.0f" % [cx, strip_mid]})
	# b. a step keeps the panel: focus stays in the typed field, the list keeps its scroll, nothing is rebuilt
	var up: DsStepper = panel.offset_steppers["antenna_up"]
	panel.rows_scroll.scroll_vertical = 30
	await tree.process_frame
	var scroll0 := panel.rows_scroll.scroll_vertical
	up.edit.grab_focus()
	up.edit.text = "4"
	up.edit.text_submitted.emit("4")
	await tree.process_frame
	await tree.process_frame
	var focus := tree.root.gui_get_focus_owner()
	out.append({"label": "typing 4 + Enter keeps keyboard focus in the field and the list's scroll (%d px)" % scroll0,
		"ok": scroll0 > 0 and is_instance_valid(up) and focus == up.edit and panel.rows_scroll.scroll_vertical == scroll0 and panel.builds == 1,
		"got": "focus %s scroll %d builds %d" % [focus, panel.rows_scroll.scroll_vertical, panel.builds]})
	# c. 30 real clicks on "Antenna aft −", two frames apart, all land
	panel.rows_scroll.scroll_vertical = 0
	await tree.process_frame
	for _k in 30:
		var st: DsStepper = panel.offset_steppers["antenna_aft"]
		await _click(tree, st.minus_button.get_global_rect().get_center())
	var aft_now: DsStepper = panel.offset_steppers["antenna_aft"]
	out.append({"label": "30 synthetic clicks on Antenna aft − take it to -30 (none lost)",
		"ok": is_equal_approx(aft_now.value, -30.0) and is_equal_approx(float(ds.session.protection_offsets().get("antenna", Vector2.ZERO).x), -30.0),
		"got": "%s %s" % [aft_now.value, ds.session.protection_offsets()]})
	# d. the drawn antenna moved with the offset (-30 aft, 4 up), the drawn VTX box with its own; the antenna is measured once
	(panel.offset_steppers["vtx_aft"] as DsStepper)._apply(5.0)
	await tree.process_frame
	(panel.offset_steppers["vtx_up"] as DsStepper)._apply(2.0)
	await tree.process_frame
	await tree.process_frame
	var ant := ds._colour_root().find_child("antennas", true, false) as Node3D
	var base: Transform3D = ant.get_meta(ElectronicsProtection.BASE_META, ant.transform)
	var moved := (ant.transform.origin - base.origin) * 1000.0
	var vtx := ds.protection_vtx_mesh()
	var o4row := _row(ds.protection_report(), "o4_props")
	var vb: Dictionary = o4row.get("values", {})
	var fresh := _root()
	var want := ElectronicsProtection.report_of(FrameTestReport.inputs_of(ds.session, ds._catalog), ElectronicsProtection.layout_of(fresh), {}, ds.session.protection_offsets())
	fresh.free()
	var ant_mm := float((_row(ds.protection_report(), "antenna_carbon").get("values", {}) as Dictionary).get("mm", -1.0))
	var want_mm := float((_row(want, "antenna_carbon").get("values", {}) as Dictionary).get("mm", -2.0))
	var vtx_ok := vtx != null and vb.has("box_centre_mm") and _near(vtx.position.z * 1000.0, (vb["box_centre_mm"] as Vector2).y, 0.01) \
		and _near((vb["box_centre_mm"] as Vector2).y, 30.25 + 5.0, 0.01)
	out.append({"label": "the drawn antenna slides 30 mm fore and 4 mm up, the drawn VTX box 5 mm aft; the antenna row still measures as on a fresh model",
		"ok": moved.distance_to(Vector3(0.0, 4.0, -30.0)) < 0.01 and vtx_ok and _near(ant_mm, want_mm, 0.001),
		"got": "ant %s vtx %s box %s mm %.2f/%.2f" % [moved, str(vtx.position * 1000.0) if vtx != null else "none", vb.get("box_centre_mm"), ant_mm, want_mm]})
	# e. a row click zooms to the spot and keeps it, and every ring near it, in the strip left of the panel
	var idx := -1
	for i in panel.checks.size():
		if str(panel.checks[i]["id"]) == "lead_M4":
			idx = i
	panel.check_buttons[idx].pressed.emit()
	ds.rig.snap()
	ds.apply_camera()
	await tree.process_frame
	await tree.process_frame
	var fx := _screen_of(ds, ds._stage.global_transform * ds.rig.goal_target).x
	var hidden: Array = [] if absf(fx - strip_mid) < 40.0 else ["focus point at x %.0f, strip mid %.0f" % [fx, strip_mid]]
	for m in ds.protection_markers():
		if int(m.get_meta("check")) != idx:
			continue
		var w := (m as Node3D).global_position
		var p := _screen_of(ds, w)
		if ds.camera.is_position_behind(w) or not tree.root.get_visible_rect().has_point(p) or pr.has_point(p):
			hidden.append(str(m.name))
	out.append({"label": "after a row click (lead M4) the spot is mid-strip and all of that row's rings are on screen, none under the panel", "ok": idx >= 0 and hidden.is_empty(), "got": str(hidden)})
	ds.clear_protection()
	out.append({"label": "closing puts the drawn antenna back and removes the VTX box",
		"ok": ant.transform.origin.is_equal_approx(base.origin) and ds.protection_vtx_mesh() == null, "got": str(ant.transform.origin)})
	tree.root.remove_child(ds)
	ds.free()
	return out


static func steps(tree: SceneTree) -> Array:
	var out: Array = []
	var saved := tree.root.size
	for _try in 5:
		tree.root.size = Vector2i(1024, 600)
		await tree.process_frame
	_set_ui_plant("")
	var real: Array = await step_cases(tree)
	for c in real:
		out.append(TestResult.new("protection steps 1024x600: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	for p in UI_PLANTS:
		_set_ui_plant(p)
		var got: Array = await step_cases(tree)
		_set_ui_plant("")
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(40))
		out.append(TestResult.new("protection steps: planted error '%s' is caught (all %d cases ran)" % [p, real.size()], got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	# hold-repeat: holding + keeps stepping, letting go stops it
	var st := DsStepper.new(-200.0, 200.0, 1.0)
	st.hold_repeat = true
	tree.root.add_child(st)
	st.plus_button.button_down.emit()
	for _k in 3:
		st.hold_tick()
	st.plus_button.button_up.emit()
	st.hold_tick()
	var held := st.value
	var plain := DsStepper.new(-200.0, 200.0, 1.0)
	tree.root.add_child(plain)
	plain.plus_button.button_down.emit()
	plain.hold_tick()
	out.append(TestResult.new("protection steps: holding + repeats (3 ticks = 3), letting go stops; a stepper without hold_repeat does not repeat",
		is_equal_approx(held, 3.0) and is_equal_approx(plain.value, 0.0), "%s %s" % [held, plain.value]))
	st.free()
	plain.free()
	tree.root.size = saved
	return out
