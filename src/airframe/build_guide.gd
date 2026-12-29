class_name BuildGuide
extends RefCounted
## The build guide (frame item 18): the build sheet's assembly order as steps a builder ticks, each with its screws (size, length,
## count), the tool that fits them, how tight they go and whether they take thread lock; then the checks to make during the build
## (square, flat, nothing pinched, props clear, screws long enough), with the figures the drawing gives.
##
## Every torque is a row of `data/build_guide_sources.json` (Freefly's torque standard: standard bolts into METALLIC threads, by the
## CLAMPED material). A joint that table does not cover gets no number: "tighten by hand-feel; no sourced torque", with the reason.
## Where a torque is given, its preload F = T / (K d) (K from TR Fastenings' own torque and preload at friction 0.14) is held against
## the standoff's thread stripping (item 8's method) and the plate's bearing under the head (item 6's bearing strength).
## Thread lock (Loctite 222, Freefly's standard; low strength for small screws) only on metal threads; never where a printed or
## moulded part is in the joint (Henkel TDS p.2). Clamped carbon creeps, so a re-check step follows the first flights.

const DATA_PATH := "res://data/build_guide_sources.json"
const PASS := "pass"
const FAIL := "fail"
const LOOK := "look"
const GREY := "grey"
const GROUP_STEP := "step"
const GROUP_CHECK := "check"
## What the screw threads into.
const INTO_STANDOFF := "standoff"
const INTO_MOTOR := "motor"
const INTO_NONE := "none"
const NO_TORQUE := "tighten by hand-feel; no sourced torque"
const PLASTIC_FORMS := ["printed solid", "moulded part"]
## Test hook ("" in the app): a named way of being wrong, so the suite can prove each check catches it.
static var plant := ""
static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_data = parsed
	return _data


static func is_plastic(materials: FrameMaterials, material_id: String) -> bool:
	if materials == null or material_id.is_empty():
		return false
	var form := str((materials.get_material(material_id).get("catalog", {}) as Dictionary).get("form", ""))
	return form in PLASTIC_FORMS


static func _n(v: float, digits := 1) -> String:
	if not is_finite(v):
		return "-"
	var s := ("%." + str(digits) + "f") % v
	if s.contains("."):
		s = s.rstrip("0").rstrip(".")
	return s


# ---------------------------------------------------------------------------
# One screw joint
# ---------------------------------------------------------------------------

## The standoff a screw threads into (same place within 0.5 mm), or {}.
static func standoff_at(doc: AirframeDocument, at: Vector2) -> Dictionary:
	for post in FrameHardware.standoffs(doc):
		var p := Vector2(float(post["position_mm"][0]), float(post["position_mm"][1]))
		if p.distance_to(at) < 0.5:
			return post
	return {}


## The drawn hole a screw at `at` passes through on `plate`: its size across, mm (NAN when none is drawn there).
static func hole_d_at(plate: Dictionary, at: Vector2) -> float:
	for loop in AirframeDocument.plate_holes(plate):
		var lo := Vector2(INF, INF)
		var hi := -lo
		for p in loop:
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
		if ((lo + hi) * 0.5).distance_to(at) < 0.5:
			return minf(hi.x - lo.x, hi.y - lo.y)
	return NAN


## Everything about one screw: what it clamps and threads into, its torque (or the reason there is none), thread lock and tool.
## `motor`: the build's motor screw spec (HardwareStrength.motor_screw_spec), for motor screws.
static func joint(doc: AirframeDocument, mats: FrameMaterials, screw: Dictionary, motor: Dictionary = {}) -> Dictionary:
	var at := Vector2(float(screw["position_mm"][0]), float(screw["position_mm"][1])) if screw.has("position_mm") else Vector2.INF
	var d := float(screw.get("thread_d_mm", 0.0))
	var plate := HardwareStrength.plate_at(doc, at, float(screw.get("z_mm", 0.0))) if at != Vector2.INF else {}
	var clamped_id := doc.plate_material_id(plate) if not plate.is_empty() else ""
	var out := {"thread_d_mm": d, "length_mm": float(screw.get("shank_len_mm", 0.0)), "head": str(screw.get("head", "")),
		"clamped_id": clamped_id, "clamped_plastic": is_plastic(mats, clamped_id), "into": INTO_NONE, "into_id": "", "into_plastic": false}
	var post := {}
	if bool(screw.get("motor_screw", false)):
		out["into"] = INTO_MOTOR
		out["into_id"] = str(motor.get("thread_material_id", ""))
		if motor.has("length_mm") and is_finite(float(motor["length_mm"])):
			out["length_mm"] = float(motor["length_mm"])
	else:
		post = standoff_at(doc, at)
		if not post.is_empty():
			out["into"] = INTO_STANDOFF
			out["into_id"] = str(post.get("material_id", ""))
	out["into_plastic"] = is_plastic(mats, str(out["into_id"]))
	out["torque"] = torque_for(out, mats)
	if bool(out["torque"]["known"]):
		# The one path a torque reaches the screen by: every known torque gets its limits checked here, and only safe_advice may
		# set `advised` (the build tab shows a number as advice on `advised` alone).
		out["torque"]["limits"] = preload_limits(doc, mats, out, plate, post, screw, at)
		if plant == "skip_check_standoff" and str(out["into"]) == INTO_STANDOFF:
			out["torque"]["advised"] = true
			out["torque"]["unsafe"] = false
		else:
			out["torque"] = safe_advice(out["torque"], d)
	out["lock"] = threadlock_for(out)
	out["tool"] = tool_for(str(screw.get("head", "")), d)
	return out


## The clamped column of Freefly's table for this joint, or "" with the reason.
static func _column(j: Dictionary, mats: FrameMaterials) -> Array:
	var cid := str(j["clamped_id"])
	if bool(j["clamped_plastic"]):
		return ["plastic", "plastic"]
	if cid.begins_with("carbon"):
		return ["carbon", "carbon"]
	if cid.begins_with("aluminium"):
		var head := str(j["head"])
		if head == "socket":
			return ["aluminium_socket", "aluminium, socket head"]
		if head == "button":
			return ["aluminium_button", "aluminium, button head"]
		return ["", "the head is not drawn, and Freefly give aluminium a different torque for each head"]
	return ["", "Freefly's table has no column for %s" % (str(mats.get_material(cid).get("name", cid)) if mats != null and cid != "" else "an unknown plate")]


## `{known, nm, text, tag, source, url}`, or `{known: false, text: NO_TORQUE, reason}`.
static func torque_for(j: Dictionary, mats: FrameMaterials) -> Dictionary:
	var t: Dictionary = data().get("torque", {})
	var no := func(reason: String) -> Dictionary:
		return {"known": false, "text": NO_TORQUE, "reason": reason, "tag": SourceTag.NOT_SOURCED}
	match str(j["into"]):
		INTO_NONE:
			return no.call("the drawing shows no standoff or motor for this screw to thread into")
		INTO_MOTOR:
			var mid := str(j["into_id"])
			if mid.is_empty() and plant != "motor_torque_given":
				return no.call("the motor's thread material is not in its data, and Freefly's table covers metallic threads only; no motor maker opened gives a motor-screw torque")
			elif is_plastic(mats, mid):
				return no.call("the motor's thread is plastic; Freefly's standard-fastener table covers metallic threads only")
	if bool(j["into_plastic"]) and plant != "plastic_thread_torque":
		return no.call("the standoff is plastic; Freefly's standard-fastener table covers metallic threads only")
	var col: Array = _column(j, mats)
	if str(col[0]).is_empty():
		return no.call(str(col[1]))
	var row: Dictionary = (t.get("rows", {}) as Dictionary).get(_n(float(j["thread_d_mm"]), 2), {})
	if not row.has(col[0]):
		return no.call("Freefly's table leaves M%s into %s blank" % [_n(float(j["thread_d_mm"]), 2), str(col[1])])
	var nm := float(row[col[0]])
	if plant == "torque_doubled":
		nm *= 2.0
	return {"known": true, "nm": nm, "tag": SourceTag.SOURCED, "column": str(col[1]),
		"text": "%.1f N m" % nm, "url": str(t.get("source_url", "")),
		"source": "%s, M%s, clamped %s: %s N m. %s %s Opened %s." % [str(t.get("source", "")), _n(float(j["thread_d_mm"]), 2), str(col[1]), _n(nm, 2),
			str(t.get("covers", "")), str(t.get("assumptions", "")), str(t.get("opened", ""))]}


## A sourced torque whose own preload breaks a limit is not advised (never advise a torque the app's figures say would strip or
## crush). `t` gains `{unsafe, warning, limit_nm, limit_text}`: the warning names the sourced figure and the limit it breaks; the
## limit is the largest torque the checked limits allow, T = F_limit x K x d, a DERIVED figure and not a recommendation (no safety
## factor is sourced, so none is applied and no torque is advised).
static func safe_advice(t: Dictionary, d: float) -> Dictionary:
	var out := t.duplicate(true)
	out["unsafe"] = false
	out["advised"] = false
	out["uncomputable"] = false
	var lim: Dictionary = out.get("limits", {})
	if plant == "unsafe_advised":
		out["advised"] = true
		return out
	if lim.is_empty():
		out["uncomputable"] = true
		out["limit_text"] = "limit not computable: no limits were worked for this joint"
		return out
	var k := float(lim["k"])
	var f := float(lim["preload_n"])
	var broken: Array = []
	var allow := INF
	var which := ""
	var st: Dictionary = lim["strip"]
	if str(st["state"]) != GREY:
		var fl := float(st["limit_n"])
		if fl < allow:
			allow = fl
			which = "the standoff thread strips"
		if str(st["state"]) == FAIL:
			broken.append("strip this thread (%s N vs %s N)" % [_n(f, 0), _n(fl, 0)])
	var cr: Dictionary = lim["crush"]
	if str(cr["state"]) != GREY:
		var area := f / float(cr["pressure_mpa"])
		var fl := float(cr["limit_mpa"]) * area
		if fl < allow:
			allow = fl
			which = "the plate under the head reaches its bearing strength"
		if str(cr["state"]) == FAIL:
			broken.append("crush the plate under the head (%s MPa vs %s MPa)" % [_n(float(cr["pressure_mpa"]), 0), _n(float(cr["limit_mpa"]), 0)])
	if broken.is_empty():
		# A limit that cannot be worked out is not a pass: the sourced figure is shown greyed, never as advice.
		var unknown: Array = []
		if str(st["state"]) == GREY:
			unknown.append("thread stripping (%s)" % str(st["text"]))
		if str(cr["state"]) == GREY:
			unknown.append("under the head (%s)" % str(cr["text"]))
		if not unknown.is_empty():
			out["uncomputable"] = true
			out["limit_text"] = "limit not computable: %s" % "; ".join(PackedStringArray(unknown))
			return out
		out["advised"] = true
		return out
	var lnm := allow * k * d / 1000.0
	if plant == "limit_no_k":
		lnm = allow * d / 1000.0
	out["unsafe"] = true
	out["tag"] = SourceTag.DERIVED
	out["warning"] = "the sourced %s would %s; no safe sourced torque" % [str(t["text"]), " and ".join(PackedStringArray(broken))]
	out["limit_nm"] = lnm
	out["limit_text"] = "not a recommendation: %s at about %s N m (T = F x K x d = %s N x %s x %s mm). No safety factor is sourced, so none is applied and no torque is advised: tighten by hand-feel, well under this." % [
		which, _n(lnm, 2), _n(allow, 0), _n(k, 3), _n(d, 2)]
	out["text"] = "not advised"
	return out


## The preload at the torque, and the two limits it must stay under: the standoff's thread stripping and the plate under the head.
## `{preload_n, k, strip: {state, limit_n, text, tag}, crush: {state, pressure_mpa, limit_mpa, text, tag}}`.
static func preload_limits(doc: AirframeDocument, mats: FrameMaterials, j: Dictionary, plate: Dictionary, post: Dictionary, screw: Dictionary, at: Vector2) -> Dictionary:
	var nf: Dictionary = data().get("nut_factor", {})
	var k := float(nf.get("k", NAN))
	var d := float(j["thread_d_mm"])
	var nm := float(j["torque"]["nm"])
	var f := nm * 1000.0 / (k * d)  # N m -> N mm, over mm
	if plant == "preload_no_k":
		f = nm * 1000.0 / d
	var out := {"preload_n": f, "k": k, "tag": SourceTag.ESTIMATE,
		"text": "Preload at %s N m about %s N: F = T / (K d), K %s (%s; %s)." % [_n(nm, 2), _n(f, 0), _n(k, 3), str(nf.get("worked", "")), str(nf.get("note", ""))]}
	# Stripping: the internal thread only (the weaker side), by item 8's method.
	if str(j["into"]) == INTO_STANDOFF and not post.is_empty():
		var le := HardwareStrength.engagement_mm(doc, post, screw)
		var sh := HardwareStrength.shear_of(mats, str(j["into_id"]))
		var c: Array = HardwareStrength.stripping_checks(d, le, f, sh, JointStrength.DEFAULT_CLASS, ["strip_in", "strip_out"], "standoff")
		var cin: Dictionary = c[0] if not c.is_empty() else {}
		var lim := float(cin.get("limit", NAN))
		if is_finite(lim):
			out["strip"] = {"state": PASS if f < lim else FAIL, "limit_n": lim, "tag": str(cin.get("tag", SourceTag.DERIVED)),
				"text": "The standoff's thread strips at %s N (%s mm engaged): the preload is %s of it." % [_n(lim, 0), _n(le, 2), "%d%%" % roundi(f / lim * 100.0)]}
		else:
			out["strip"] = {"state": GREY, "limit_n": NAN, "tag": SourceTag.NOT_SOURCED, "text": str(cin.get("reason", "no stripping figure for this standoff"))}
	else:
		out["strip"] = {"state": GREY, "limit_n": NAN, "tag": SourceTag.NOT_SOURCED, "text": "no thread to check: %s" % ("the motor's thread depth is not sourced" if str(j["into"]) == INTO_MOTOR else "nothing drawn")}
	# Under the head: the preload over the head's ring, against the plate's bearing strength (the nearest sourced figure).
	var head_d := float(screw.get("head_d_mm", NAN))
	var hole := hole_d_at(plate, at) if not plate.is_empty() else NAN
	var cid := str(j["clamped_id"])
	var br := JointStrength.bearing_of(mats, cid, NAN, NAN) if mats != null and cid != "" else {"value": NAN, "reason": "no plate under the head"}
	if is_finite(head_d) and is_finite(hole) and head_d > hole and is_finite(float(br["value"])):
		var area := PI / 4.0 * (head_d * head_d - hole * hole)
		if plant == "crush_area_full":
			area = PI / 4.0 * head_d * head_d
		var p := f / area
		out["crush"] = {"state": PASS if p < float(br["value"]) else FAIL, "pressure_mpa": p, "limit_mpa": float(br["value"]), "tag": SourceTag.ESTIMATE,
			"text": "Under the head %s MPa (%s N over a %s mm head on a %s mm hole) against %s MPa, the plate's bearing strength (%s). Through-thickness crushing strength is not sourced; bearing is the nearest figure." % [
				_n(p, 0), _n(f, 0), _n(head_d, 2), _n(hole, 2), _n(float(br["value"]), 0), str(br.get("source", ""))]}
	else:
		out["crush"] = {"state": GREY, "pressure_mpa": NAN, "limit_mpa": NAN, "tag": SourceTag.NOT_SOURCED,
			"text": "not checked: %s" % ("no hole drawn under the head" if not is_finite(hole) else ("no head size drawn" if not is_finite(head_d) else str(br.get("reason", ""))))}
	return out


## `{use, text, tag, source}`. Never on a joint with a printed or moulded part in it.
static func threadlock_for(j: Dictionary) -> Dictionary:
	var tl: Dictionary = data().get("threadlock", {})
	var src := "%s; %s (%s). %s" % [str(tl.get("source", "")), str(tl.get("plastics", "")), str(tl.get("plastics_page", "")), str(tl.get("polycarbonate", ""))]
	var product := str(tl.get("product", ""))
	var grade := str(tl.get("grade", ""))
	if plant == "lock_243":
		product = "Loctite 243"
		grade = "medium strength"
	var why := " Why %s: %s" % [product, str(tl.get("why", ""))] if plant != "lock_no_why" else ""
	var plastic := bool(j["clamped_plastic"]) or bool(j["into_plastic"])
	if plant == "lock_on_plastic":
		plastic = false
	if plastic:
		return {"use": false, "never": true, "tag": SourceTag.SOURCED, "source": src,
			"text": "Never: a plastic part is in this joint. Henkel: \"%s\"" % str(tl.get("plastics", ""))}
	match str(j["into"]):
		INTO_STANDOFF:
			# Anodised aluminium is usually an inactive surface: Henkel's own activator step (TDS p.2) goes with it.
			var act := ""
			if str(j["into_id"]).begins_with("aluminium") and plant != "no_activator":
				act = " Into an anodised aluminium standoff it may cure slowly: Henkel's TDS (p.2) says to spray inactive metal threads with Activator SF 7471 or SF 7649 and let them dry."
			return {"use": true, "never": false, "tag": SourceTag.SOURCED, "source": "%s %s %s" % [str(tl.get("where", "")), src, str(tl.get("activator", ""))],
				"text": "%s (%s), one drop on the thread: steel into a metal standoff.%s%s" % [product, grade, act, why]}
		INTO_MOTOR:
			return {"use": true, "never": false, "tag": SourceTag.SOURCED, "source": "%s %s" % [str(tl.get("motor", "")), src],
				"text": "%s (%s), one drop: the motor maker recommends thread lock on motor screws. Not on a plastic motor base.%s" % [product, grade, why]}
	return {"use": false, "never": false, "tag": SourceTag.NOT_SOURCED, "source": "", "text": "Not known: nothing drawn for this screw to thread into."}


## The hex key a head takes, `{text, tag, source}`; when the head is not drawn, both heads' keys from their standards.
static func tool_for(head: String, d: float) -> Dictionary:
	var parts := PackedStringArray()
	var urls := PackedStringArray()
	var heads := [head] if head != "" else ["socket", "button"]
	for h in heads:
		var k := FitSpace.key_for(str(h), d)
		if plant == "key_from_thread":
			k = {"known": true, "s": d, "standard": "", "url": ""}
		if bool(k.get("known", false)):
			parts.append("%s mm hex key for a %s head (%s)" % [_n(float(k["s"]), 2), str(h), str(k["standard"])])
			urls.append(str(k["url"]))
		else:
			parts.append("no standard row gives the key for an M%s %s head" % [_n(d, 2), str(h)])
	var text := " or ".join(parts) if head == "" else parts[0]
	if head == "":
		text = "Head not drawn: " + text
	return {"text": text, "tag": SourceTag.SOURCED if not urls.is_empty() else SourceTag.NOT_SOURCED, "source": ", ".join(urls)}


## The tool for a standoff: across flats as drawn for a hex standoff; none for a round one.
static func standoff_tool(post: Dictionary) -> Dictionary:
	if str(post.get("kind", "")) == "standoff_hex" and float(post.get("across_flats_mm", 0.0)) > 0.0:
		return {"text": "%s mm nut driver or spanner (across flats, as drawn)" % _n(float(post["across_flats_mm"]), 2), "tag": SourceTag.DERIVED}
	return {"text": "Round standoff: no flats, so no driver size; hold it by hand while the screw goes in.", "tag": SourceTag.DERIVED}


# ---------------------------------------------------------------------------
# Build checks
# ---------------------------------------------------------------------------

## Motor-to-motor diagonals as drawn: each motor and the one farthest from it, once per pair. `[{a, b, mm}]`.
static func diagonals(doc: AirframeDocument) -> Array:
	var out: Array = []
	var seen := {}
	var pts: Array = []
	for m in doc.motors:
		pts.append(Vector2(float(m["position_mm"][0]), float(m["position_mm"][1])))
	for i in pts.size():
		var best := -1
		var far := -1.0
		for k in pts.size():
			var dd: float = (pts[i] as Vector2).distance_to(pts[k])
			if k != i and dd > far:
				far = dd
				best = k
		var key := "%d-%d" % [mini(i, best), maxi(i, best)]
		if best >= 0 and not seen.has(key):
			seen[key] = true
			var mm := far
			if plant == "diagonal_radius":
				mm = far * 0.5
			out.append({"a": str(doc.motors[mini(i, best)].get("name", i)), "b": str(doc.motors[maxi(i, best)].get("name", best)), "mm": mm})
	return out


static func _check(id: String, title: String, text: String, state: String, tag: String, source: String, expected := "") -> Dictionary:
	return {"id": "check_" + id, "group": GROUP_CHECK, "title": title, "text": text, "state": state, "tag": tag, "source": source,
		"expected": expected, "screws": [], "lines": []}


static func checks(session: DesignSession, catalog: PartsCatalog, doc: AirframeDocument) -> Array:
	var c: Dictionary = data().get("checks", {})
	var out: Array = []
	var sq: Dictionary = c.get("square", {})
	var diag := diagonals(doc)
	var tol := float(sq.get("tolerance_mm", NAN))
	if diag.size() >= 2:
		var names := PackedStringArray()
		for p in diag:
			names.append("%s to %s %s mm" % [str(p["a"]), str(p["b"]), _n(float(p["mm"]), 1)])
		out.append(_check("square", "Square", "Measure motor shaft to motor shaft across the frame: %s, each within +/-%s mm and equal to each other (%s). Loosen the arm screws, push the arms true, tighten again." % [
			"; ".join(names), _n(tol, 1), str(sq.get("source", ""))], LOOK, SourceTag.DERIVED, str(sq.get("source_url", "")), ", ".join(names)))
		out[-1]["tolerance"] = "each within +/-%s mm (%s)" % [_n(tol, 1), str(sq.get("standing", ""))] if str(sq.get("standing", "")) != "" else "each within +/-%s mm" % _n(tol, 1)
	else:
		out.append(_check("square", "Square", "Fewer than four motors: no diagonals to compare.", GREY, SourceTag.NOT_SOURCED, ""))
	var fl: Dictionary = c.get("flat", {})
	out.append(_check("flat", "Flat", "%s (%s)" % [str(fl.get("text", "")), str(fl.get("source", ""))], LOOK, SourceTag.SOURCED, str(fl.get("source_url", ""))))
	# Nothing pinched: the protection checklist's wire rows (item 13).
	var rep := ElectronicsProtection.report(session, catalog)
	var crossing := 0
	var checked := 0
	for r in rep.get("rows", []):
		if str(r.get("group", "")) != ElectronicsProtection.GROUP_WIRES or str(r.get("kind", "")) == ElectronicsProtection.KIND_ITEM:
			continue
		checked += 1
		if str(r["state"]) in [ElectronicsProtection.STATE_FAIL, ElectronicsProtection.STATE_LOOK]:
			crossing += 1
	var pinch := "Before closing the top plate, look for any wire between a plate and a standoff, or under a screw head: none may be." + \
		(" %d of %d motor leads cross a carbon edge on the protection checklist (Harness tab): sleeve them there." % [crossing, checked] if crossing > 0 else (" No motor lead crosses a carbon edge (%d checked)." % checked if checked > 0 else ""))
	out.append(_check("pinched", "Nothing pinched", pinch, LOOK, SourceTag.DERIVED, ""))
	# Props clear (item 12's prop gaps).
	var fit := FitSpace.report(session, catalog)
	var clash := 0
	var close := 0
	var props := 0
	for it in fit.get("items", []):
		if str(it.get("group", "")) == FitSpace.GROUP_PROP:
			props += 1
			if str(it["state"]) == FitSpace.STATE_CLASH:
				clash += 1
			elif str(it["state"]) == FitSpace.STATE_CLOSE:
				close += 1
	if props == 0:
		out.append(_check("props", "Props clear", "No prop gaps to check: %s." % str(fit.get("reason", "no props fitted")), GREY, SourceTag.NOT_SOURCED, ""))
	else:
		out.append(_check("props", "Props clear", "Turn each prop by hand: it must touch nothing. The Fit tab finds %d clash and %d close of %d prop gaps." % [clash, close, props],
			FAIL if clash > 0 else (LOOK if close > 0 else PASS), SourceTag.DERIVED, ""))
	# Screws long enough (the Tests tab's row).
	var row := {}
	for r in FrameTestReport.collect(session, catalog):
		if str(r.get("id", "")) == "screws_long_enough":
			row = r
	if row.is_empty():
		out.append(_check("screw_length", "Screws long enough", "The Tests tab has no screw-length result for this frame.", GREY, SourceTag.NOT_SOURCED, ""))
	else:
		var st := str(row.get("result", ""))
		out.append(_check("screw_length", "Screws long enough", "Each screw takes at least one diameter of thread and none bottoms out (Tests tab: %s)." % str(row.get("value", st)),
			PASS if st == FrameTestReport.PASS else (FAIL if st == FrameTestReport.FAIL else LOOK), SourceTag.DERIVED, ""))
	return out


# ---------------------------------------------------------------------------
# Steps
# ---------------------------------------------------------------------------

## The guide: `{ok, reason, steps: [{id, group, title, text, screws: [row], lines: [{text, tag}], state, tag, expected}]}`.
## A screw row: {label, count, joint (see `joint`)}. Ticks are read from `doc.build_ticks`.
static func guide(session: DesignSession, catalog: PartsCatalog) -> Dictionary:
	var inp := FrameTestReport.inputs_of(session, catalog)
	var doc: AirframeDocument = inp.get("shape_doc")
	if doc == null:
		return {"ok": false, "reason": "no frame drawing", "steps": []}
	var mats: FrameMaterials = inp.get("materials")
	var motor := HardwareStrength.for_doc(HardwareStrength.motor_screw_spec(inp.get("build")), doc)
	var top_z := -INF
	for p in doc.plates:
		if str(p.get("role", "")) == AirframeDocument.ROLE_TOP:
			top_z = maxf(top_z, AirframeDocument.plate_z_mm(p))
	var by_step := {}
	for s in FrameHardware.items_of_kind(doc, "screw"):
		var sid := "motors" if bool(s.get("motor_screw", false)) else ("top" if is_finite(top_z) and float(s.get("z_mm", 0.0)) >= top_z - 0.01 else "standoffs")
		var list: Array = by_step.get(sid, [])
		list.append(s)
		by_step[sid] = list
	# A drawing with no motor screws of its own: the motor's listing gives them (thread, length, per motor), one set at each motor.
	if not by_step.has("motors") and int(motor.get("per_motor", 0)) > 0 and is_finite(float(motor.get("thread_d_mm", NAN))):
		var list: Array = []
		for m in doc.motors:
			for i in int(motor["per_motor"]):
				list.append({"kind": "screw", "thread_d_mm": float(motor["thread_d_mm"]), "shank_len_mm": float(motor.get("length_mm", NAN)),
					"position_mm": m["position_mm"], "z_mm": float(m.get("z_mm", 0.0)), "motor_screw": true})
		by_step["motors"] = list
	var steps: Array = []
	for st in BuildSheet.assembly_steps(doc):
		steps.append(_step(str(st["id"]), str(st["text"]), doc, mats, by_step.get(str(st["id"]), []), motor))
		if str(st["id"]) == "top" and by_step.has("motors"):
			steps.append(_step("motors", "Mount the motors on the arms. %s" % str((data().get("checks", {}) as Dictionary).get("motor_order", {}).get("text", "")), doc, mats, by_step["motors"], motor))
	if by_step.has("motors") and not steps.any(func(s): return s["id"] == "motors"):
		steps.append(_step("motors", "Mount the motors on the arms.", doc, mats, by_step["motors"], motor))
	# Clamped carbon creeps: when any screw clamps carbon, a re-check after the first flights (sourced to NASA's laminate analysis).
	var carbon := false
	for st in steps:
		for r in st["screws"]:
			carbon = carbon or str(r["joint"]["clamped_id"]).begins_with("carbon")
	if carbon and plant != "no_retighten":
		var cr: Dictionary = data().get("creep", {})
		var rs := _step("retighten", str(cr.get("step", "")), doc, mats, [], motor)
		rs["lines"] = [{"what": "Why", "text": str(cr.get("why", "")), "tag": SourceTag.SOURCED,
			"source": "%s %s Opened %s." % [str(cr.get("source", "")), str(cr.get("source_url", "")), str(cr.get("opened", ""))]}]
		steps.append(rs)
	steps.append_array(checks(session, catalog, doc))
	for s in steps:
		s["ticked"] = bool(doc.build_ticks.get(s["id"], false))
	return {"ok": true, "reason": "", "steps": steps}


static func _step(id: String, text: String, doc: AirframeDocument, mats: FrameMaterials, screws: Array, motor: Dictionary) -> Dictionary:
	var rows: Array = []
	var key_of := {}
	for s in screws:
		var j := joint(doc, mats, s, motor)
		var key := "%s|%s|%s|%s" % [_n(float(j["thread_d_mm"]), 2), _n(float(j["length_mm"]), 2), str(j["clamped_id"]), str(j["into_id"])]
		if not key_of.has(key):
			key_of[key] = rows.size()
			var label := "M%s x %s screw" % [_n(float(j["thread_d_mm"]), 2), ("%s mm" % _n(float(j["length_mm"]), 2)) if float(j["length_mm"]) > 0.0 and is_finite(float(j["length_mm"])) else "(length not sourced)"]
			rows.append({"label": label, "count": 0, "joint": j})
		rows[key_of[key]]["count"] = int(rows[key_of[key]]["count"]) + 1
	var lines: Array = []
	if id == "standoffs":
		var seen := {}
		for post in FrameHardware.standoffs(doc):
			var t := standoff_tool(post)
			if not seen.has(t["text"]):
				seen[t["text"]] = true
				lines.append(t)
	return {"id": id, "group": GROUP_STEP, "title": text, "text": "", "screws": rows, "lines": lines, "state": "", "tag": "", "expected": ""}


static func counts(steps: Array) -> Dictionary:
	var n := {"steps": 0, "ticked": 0}
	for s in steps:
		n["steps"] = int(n["steps"]) + 1
		if bool(s.get("ticked", false)):
			n["ticked"] = int(n["ticked"]) + 1
	return n


## The frame document's dictionary with one step ticked or unticked (what the Build tab adopts as one undo step).
static func with_tick(doc_dict: Dictionary, id: String, on: bool) -> Dictionary:
	var out := doc_dict.duplicate(true)
	var ticks: Dictionary = (out.get("build_ticks", {}) as Dictionary).duplicate()
	if on and plant != "tick_dropped":
		ticks[id] = true
	else:
		ticks.erase(id)
	if ticks.is_empty():
		out.erase("build_ticks")
	else:
		out["build_ticks"] = ticks
	return out
