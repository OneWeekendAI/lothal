class_name TestBuildGuide
extends RefCounted
## Frame item 18, the backend: `BuildGuide` on the stock 5" (the five_inch class's starting session), hand-worked.
##   - torque: Freefly's M3 / clamped carbon cell is 1.0 N m (read off the page, written here).
##   - preload: F = T / (K d) = 1000 N mm / (0.203 x 3 mm) = 1642 N, K = 1.37 N m / (2250 N x 0.003 m) from TR Fastenings.
##   - stripping: 6061 internal thread, (1/3) pi (3 - 0.64952 x 0.5) x 6 mm = 16.81 mm2 x 207 MPa = 3479 N; 1642 N is 47% of it.
##   - under the head: 1642 N / (pi/4 (5.4^2 - 3.12^2) = 15.26 mm2) = 107.6 MPa, against 548 MPa bearing.
##   - square: motors at 110 mm on the X, so each diagonal is 2 x 110 = 220.0 mm.
##   - thread lock is never given where a printed or moulded part is in the joint, and is given into a metal standoff.
## One result per case; every planted error must turn at least one case red (and every case must still run).

const PLANTS := ["torque_doubled", "preload_no_k", "crush_area_full", "diagonal_radius", "lock_on_plastic", "plastic_thread_torque",
	"motor_torque_given", "key_from_thread", "tick_dropped", "unsafe_advised", "limit_no_k", "lock_243", "lock_no_why", "no_retighten", "no_activator"]
const CASES := 19


static func _r(label: String, ok: bool, got: Variant = "") -> Dictionary:
	return {"label": label, "ok": ok, "got": str(got)}


static func _step(g: Dictionary, id: String) -> Dictionary:
	for s in g["steps"]:
		if str(s["id"]) == id:
			return s
	return {}


static func cases(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var session := DesignSession.default_for_class("five_inch")
	var g := BuildGuide.guide(session, catalog)
	var top := _step(g, "top")
	var row: Dictionary = top["screws"][0] if not top.is_empty() and not (top["screws"] as Array).is_empty() else {}
	var j: Dictionary = row.get("joint", {})
	var t: Dictionary = j.get("torque", {})
	out.append(_r("top plate M3 x 8 into the 6061 standoff, clamping carbon: 1.0 N m, sourced to Freefly",
		row.get("label", "") == "M3 x 8 mm screw" and bool(t.get("known", false)) and absf(float(t.get("nm", 0.0)) - 1.0) < 1e-6
		and str(t.get("url", "")).contains("freeflysystems.com") and str(t.get("tag", "")) == SourceTag.SOURCED, t.get("text", t)))
	var lim: Dictionary = t.get("limits", {})
	out.append(_r("preload at 1.0 N m is 1642 N (K 0.203)", absf(float(lim.get("preload_n", 0.0)) - 1642.0) < 1.0, lim.get("preload_n", "")))
	var strip: Dictionary = lim.get("strip", {})
	out.append(_r("the standoff thread strips at 3479 N; the preload is under it (pass)",
		absf(float(strip.get("limit_n", 0.0)) - 3479.0) < 5.0 and str(strip.get("state", "")) == BuildGuide.PASS, strip.get("text", "")))
	var crush: Dictionary = lim.get("crush", {})
	out.append(_r("under the head 107.6 MPa against 548 MPa bearing (pass)",
		absf(float(crush.get("pressure_mpa", 0.0)) - 107.6) < 0.5 and absf(float(crush.get("limit_mpa", 0.0)) - 548.0) < 1.0 and str(crush.get("state", "")) == BuildGuide.PASS, crush.get("text", "")))
	var sq := _step(g, "check_square")
	var diag := BuildGuide.diagonals(FrameTestReport.inputs_of(session, catalog)["shape_doc"])
	var dok := diag.size() == 2
	for p in diag:
		dok = dok and absf(float(p["mm"]) - 220.0) < 0.05
	out.append(_r("square: both motor diagonals 220.0 mm, within +/-1 mm (sourced tolerance)", dok and str(sq.get("text", "")).contains("+/-1 mm"), diag))
	# Thread lock: into the metal standoff yes; with a printed top plate never.
	var lock: Dictionary = j.get("lock", {})
	var doc: AirframeDocument = AirframeDocument.from_dictionary(session.frame_document().to_dictionary())
	for p in doc.plates:
		if str(p.get("role", "")) == AirframeDocument.ROLE_TOP:
			p["material_id"] = "pa12_sls"
	var mats := ArmStrength.shared_materials()
	var top_screw := {}
	var tz := -INF
	for s in FrameHardware.items_of_kind(doc, "screw"):
		if float(s.get("z_mm", 0.0)) > tz:
			tz = float(s.get("z_mm", 0.0))
			top_screw = s
	var pj := BuildGuide.joint(doc, mats, top_screw)
	out.append(_r("thread lock: Loctite 222 (low strength, Freefly's standard) into the aluminium standoff, saying why not 243",
		bool(lock.get("use", false)) and str(lock.get("text", "")).begins_with("Loctite 222 (low strength") and str(lock.get("text", "")).contains("Freefly's standard thread lock")
		and str(lock.get("text", "")).contains("Not Loctite 243: medium strength") and str(lock.get("source", "")).contains("LOCTITE 222, May 2022, page 1"), lock.get("text", "")))
	out.append(_r("thread lock: never with a printed (PA12) top plate in the joint, citing Henkel's plastics warning",
		not bool(pj["lock"]["use"]) and bool(pj["lock"].get("never", false)) and str(pj["lock"]["text"]).contains("not normally recommended for use on plastics"), pj["lock"]["text"]))
	out.append(_r("a printed top plate takes Freefly's plastic column, 0.8 N m", bool(pj["torque"]["known"]) and absf(float(pj["torque"]["nm"]) - 0.8) < 1e-6, pj["torque"]["text"]))
	# A plastic standoff: no sourced torque (Freefly cover metallic threads only).
	var doc2: AirframeDocument = AirframeDocument.from_dictionary(session.frame_document().to_dictionary())
	for h in doc2.hardware:
		if str(h.get("kind", "")).begins_with("standoff"):
			h["material_id"] = "pa12_sls"
	var j2 := BuildGuide.joint(doc2, mats, top_screw)
	out.append(_r("a printed standoff: grey, no sourced torque, and no thread lock",
		not bool(j2["torque"]["known"]) and str(j2["torque"]["text"]) == BuildGuide.NO_TORQUE and str(j2["torque"]["reason"]).contains("metallic") and not bool(j2["lock"]["use"]), j2["torque"]))
	# M2 into carbon: Freefly's cell is blank.
	var m2 := top_screw.duplicate(true)
	m2["thread_d_mm"] = 2.0
	var j3 := BuildGuide.joint(session.frame_document(), mats, m2)
	out.append(_r("an M2 through carbon: grey (Freefly leave M2 carbon blank)", not bool(j3["torque"]["known"]) and str(j3["torque"]["reason"]).contains("blank"), j3["torque"]["reason"]))
	var mot := _step(g, "motors")
	var mj: Dictionary = mot["screws"][0]["joint"] if not mot.is_empty() and not (mot["screws"] as Array).is_empty() else {}
	out.append(_r("motor screws: grey, the motor's thread material is not in its data",
		not mj.is_empty() and not bool(mj["torque"]["known"]) and str(mj["torque"]["reason"]).contains("thread material"), mj.get("torque", "")))
	out.append(_r("tools: M3 button head takes the 2 mm key (ISO 7380-1); a head not drawn names both keys",
		str(j.get("tool", {}).get("text", "")) == "2 mm hex key for a button head (ISO 7380-1)" and str(BuildGuide.tool_for("", 3.0)["text"]).contains("2.5 mm hex key for a socket head"), j.get("tool", "")))
	# Ticks: saved in the design file and read back.
	var d := BuildGuide.with_tick(session.frame_document().to_dictionary(), "standoffs", true)
	var back := AirframeDocument.from_dictionary(JSON.parse_string(JSON.stringify(AirframeDocument.from_dictionary(d).to_dictionary())))
	var none := session.frame_document().to_dictionary()
	out.append(_r("a tick survives save and reopen; an unticked frame saves no tick key",
		bool(back.build_ticks.get("standoffs", false)) and not none.has("build_ticks") and not BuildGuide.with_tick(d, "standoffs", false).has("build_ticks"), back.build_ticks))
	# Steps follow the build sheet's order; five checks after.
	var ids: Array = g["steps"].map(func(s): return str(s["id"]))
	var sheet_ids: Array = BuildSheet.assembly_steps(session.frame_document()).map(func(s): return str(s["id"]))
	var steps_only := ids.filter(func(i): return not str(i).begins_with("check_") and i != "motors" and i != "retighten")
	out.append(_r("steps follow the build sheet's order (motors after the top plate), then square, flat, pinched, props, screw length",
		steps_only == sheet_ids and ids.find("motors") == ids.find("top") + 1
		and ids.find("retighten") == ids.size() - 6
		and ids.slice(ids.size() - 5) == ["check_square", "check_flat", "check_pinched", "check_props", "check_screw_length"], ids))
	# Carbon creep: the 5" clamps carbon, so a re-check after the first flights, citing NASA's laminate relaxation figures.
	var rt := _step(g, "retighten")
	var rl: Dictionary = rt["lines"][0] if not rt.is_empty() and not (rt["lines"] as Array).is_empty() else {}
	out.append(_r("carbon clamped: a 're-check tightness after the first flights' step, why (resin creeps, preload drops), sourced to NASA NTRS 19820011446",
		str(rt.get("title", "")).begins_with("After the first flights, re-check the tightness") and str(rl.get("text", "")).contains("preload drops over time")
		and str(rl.get("source", "")).contains("ntrs.nasa.gov/citations/19820011446") and str(rl.get("source", "")).contains("8, 13, 20, and 30 percent"), rt.get("title", "none")))
	# Safety: a sourced torque whose own preload breaks a limit is not advised. The X8's top plate: 1.0 N m gives 1642 N against
	# a thread that strips at 1160 N; the limit is 1160 x 0.203 x 3 mm = 0.71 N m, derived, not a recommendation.
	var gx := BuildGuide.guide(DesignSession.default_for_class("heavy_lift_x8"), catalog)
	var xt: Dictionary = {}
	for r in _step(gx, "top").get("screws", []):
		if bool(r["joint"]["torque"].get("unsafe", false)):
			xt = r["joint"]["torque"]
	out.append(_r("X8 top plate: 1.0 N m is not advised: 'would strip this thread (1642 N vs 1160 N); no safe sourced torque'",
		not xt.is_empty() and str(xt["warning"]) == "the sourced 1.0 N m would strip this thread (1642 N vs 1160 N); no safe sourced torque"
		and str(xt["text"]) != "1.0 N m" and str(xt["tag"]) == SourceTag.DERIVED, xt.get("warning", xt)))
	out.append(_r("X8 limit: 0.71 N m (1160 N x 0.203 x 3 mm), labelled a limit and not a recommendation",
		not xt.is_empty() and absf(float(xt["limit_nm"]) - 1160.0 * 0.203 * 3.0 / 1000.0) < 0.01 and str(xt["limit_text"]).contains("not a recommendation")
		and str(xt["limit_text"]).contains("No safety factor is sourced"), xt.get("limit_text", "")))
	# Near the limit, both sides: 1642 N against 1640 N is refused; against 1650 N the sourced figure stands.
	var base := {"known": true, "nm": 1.0, "text": "1.0 N m", "tag": SourceTag.SOURCED, "source": ""}
	var mk := func(limit: float) -> Dictionary:
		var b: Dictionary = base.duplicate(true)
		b["limits"] = {"preload_n": 1642.0, "k": 0.203, "text": "",
			"strip": {"state": BuildGuide.PASS if 1642.0 < limit else BuildGuide.FAIL, "limit_n": limit, "text": ""},
			"crush": {"state": BuildGuide.GREY, "pressure_mpa": NAN, "limit_mpa": NAN, "text": ""}}
		return BuildGuide.safe_advice(b, 3.0)
	var over: Dictionary = mk.call(1640.0)
	var under: Dictionary = mk.call(1650.0)
	out.append(_r("near the limit: 1642 N vs 1640 N refused (limit 1.00 N m); vs 1650 N, 1.0 N m stands",
		bool(over["unsafe"]) and str(over["warning"]).contains("(1642 N vs 1640 N)") and absf(float(over["limit_nm"]) - 0.99892) < 0.001
		and not bool(under["unsafe"]) and str(under["text"]) == "1.0 N m", "%s / %s" % [over.get("warning", ""), under.get("text", "")]))
	# Loctite 222 into the 6061 standoff: Henkel's inactive-metal activator step, with its TDS page.
	out.append(_r("into the 6061 standoff: thread lock names Activator SF 7471 / SF 7649 for inactive metal, sourced to TDS p.2",
		str(lock.get("text", "")).contains("Activator SF 7471 or SF 7649") and str(lock.get("source", "")).contains("page 2, Directions for use"), lock.get("text", "")))
	return out


## Every stock frame x every joint (slow: run once, and once under its plant, not under every plant).
static func scan(catalog: PartsCatalog) -> Dictionary:
	# Every stock frame, every joint: a torque advised has both limits worked out and its preload under both.
	var bad: Array = []
	var advised := 0
	var refused: Array = []
	for cls in DroneClass.CLASSES:
		var cg := BuildGuide.guide(DesignSession.default_for_class(str(cls["id"])), catalog)
		for st in cg["steps"]:
			for r in st.get("screws", []):
				var tq: Dictionary = r["joint"]["torque"]
				if not bool(tq["known"]):
					continue
				if not bool(tq.get("advised", false)):
					if bool(tq.get("uncomputable", false)) or bool(tq.get("unsafe", false)):
						refused.append("%s/%s" % [cls["id"], st["id"]])
					continue
				advised += 1
				var lm: Dictionary = tq.get("limits", {})
				var ok := not lm.is_empty() and bool(tq.get("unsafe", true)) == false
				if ok:
					ok = str(lm["strip"]["state"]) == BuildGuide.PASS and str(lm["crush"]["state"]) == BuildGuide.PASS \
						and float(lm["preload_n"]) < float(lm["strip"]["limit_n"]) and float(lm["crush"]["pressure_mpa"]) < float(lm["crush"]["limit_mpa"])
				if not ok:
					bad.append("%s/%s %s" % [cls["id"], st["id"], r["label"]])
	return _r("every stock frame x every joint: no advised torque over a limit or with an unknown limit (%d advised)" % advised,
		bad.is_empty() and advised > 0, "bad: %s; refused: %s" % [bad, refused])


static func run() -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	BuildGuide.plant = ""
	var real := cases(catalog)
	for c in real:
		results.append(TestResult.new("build guide: " + str(c["label"]), bool(c["ok"]), str(c["got"])))
	results.append(TestResult.new("build guide: all %d cases ran" % CASES, real.size() == CASES, str(real.size())))
	var sc := scan(catalog)
	results.append(TestResult.new("build guide: " + str(sc["label"]), bool(sc["ok"]), str(sc["got"])))
	BuildGuide.plant = "skip_check_standoff"
	var sp := scan(catalog)
	BuildGuide.plant = ""
	results.append(TestResult.new("build guide: planted error 'skip_check_standoff' is caught by the all-frames scan", not bool(sp["ok"]), str(sp["got"]).left(300)))
	for p in PLANTS:
		BuildGuide.plant = p
		var got := cases(catalog)
		BuildGuide.plant = ""
		var broken: Array = []
		for c in got:
			if not bool(c["ok"]):
				broken.append(str(c["label"]).left(50))
		results.append(TestResult.new("build guide: planted error '%s' is caught (all %d cases ran)" % [p, real.size()],
			got.size() == real.size() and not broken.is_empty(), "; ".join(PackedStringArray(broken))))
	return results
