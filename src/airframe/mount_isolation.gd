class_name MountIsolation
extends RefCounted
## Soft mounts under the flight controller or the camera (frame work item 11): what a rubber grommet set does to the vibration the
## frame passes on, at every excitation of the vibration map (VibrationMap, item 10). Only sourced parts are offered
## (data/isolation_mounts.json): a part needs its spring rate AND its damping from an openable source, or it is listed grey with the
## reason and computes nothing. Nothing is clamped; what the mount does badly is a warning.
##
## ## The model: one degree of freedom, base isolation
##
## The board (or camera) is a rigid mass m on N grommets in parallel, its base shaken by the frame:
##     k_total = N k                                   k the maker's spring rate per grommet (axial along the screw, radial across it)
##     f_n     = (1 / 2 pi) sqrt(k_total / m)
##     r       = f / f_n
##     T(f)    = sqrt((1 + (2 zeta r)^2) / ((1 - r^2)^2 + (2 zeta r)^2)),      zeta = eta / 2
## (Masterson, The Basics of Vibration Isolation Using Elastomeric Materials, page 3: the transmissibility, eta = 2 zeta and the
## static-deflection form of f_n; page 4: T = 1 at r = sqrt 2, isolation above it.) T in dB is 20 log10 T. A hard mount is T = 1, 0 dB.
##
## ## The verdict at a frequency
##   isolates       r > sqrt 2 (T < 1 for every zeta)
##   at resonance   |r - 1| <= zeta, the half-power band of the peak
##   amplifies      otherwise (T > 1)
##
## ## What the supported mass is
## The FC: the board alone (its catalogue mass), on the four holes of its mount pattern, loading the grommets axially (vertical
## shake along the screws). The camera: the camera alone (its catalogue mass; no bracket is counted, none has a sourced mass) on its
## two side screws, loading the grommets radially (vertical shake across the screws).
##
## ## Tags
## Every figure carries the weakest tag of its inputs (SourceTag.truth):
##   damping    estimate: Masterson's loss factor is a generic, approximate value for the neoprene class, not LORD's compound
##   stiffness  estimate, "extrapolated": LORD prints a static rate near the rated load; here each grommet carries ~1 % of it
##   f_n        derived from stiffness and mass, so never stronger than either
##   T, dB      derived from f_n and the damping, so never stronger than either

const PATH := "res://data/isolation_mounts.json"
const HARD := "hard"
const PLACE_FC := "fc"
const PLACE_CAMERA := "camera"
const FC_GROMMETS := 4
const CAMERA_GROMMETS := 2
const G := 9.80665
const LEFT_OUT := "Left out: the board moves as one rigid mass on its grommets, one direction at a time (no rocking). Rubber's damping is taken as a viscous damping ratio, the form the source gives; NBS Handbook 128 (report page 28) warns a dashpot poorly represents rubber, so read the figures near resonance as indicative of size. The grommets' carrier plate is not counted."
const SRC_MODEL := "single-degree-of-freedom base isolation, T = sqrt((1 + (2 zeta r)^2) / ((1 - r^2)^2 + (2 zeta r)^2)), r = f / fn, fn = (1 / 2 pi) sqrt(k / m): Masterson, The Basics of Vibration Isolation Using Elastomeric Materials, page 3 (https://www.vibrationdata.com/tutorials_alt/vib_iso.pdf)"
const WHY_NO_FC := "no flight controller is fitted"
const WHY_NO_CAMERA := "no camera is fitted"
const WHY_NO_MASS := "its mass is not known"
const DAMPING_NOTE := "generic neoprene loss factor, Masterson p.3, called approximate there; not LORD's own compound"
## No load range in the data: the catalogue states its rate at rated load only, so any other load is an extrapolation.
const STIFFNESS_NOTE := "extrapolated: the catalogue states its rate at rated load only"
## A load range in the data (`load_range_n` [lo, hi]) and this load outside it.
const STIFFNESS_NOTE_RANGE := "extrapolated: this load is outside the catalogue's stated load range"
## The panel's intro: true of every offered part (each has a sourced spring rate and a damping value, tagged as it is).
const INTRO := "Choose rubber grommets under the flight controller or the camera. Before is the hard mount (0 dB, everything passes); after is what the grommets pass on, from the maker's spring rate and the rubber's damping. A part is offered when its spring rate is sourced and a damping value exists; each figure carries its own tag (estimate where the damping is a generic value or the rate is used away from its stated load)."
const CAMERA_MASS_NOTE := "the camera alone; no bracket mass is counted"

## Planted errors for the mutation run (tests/mutate_mount_isolation.gd): "" in the app.
static var plant := ""
const PLANTS := ["fn_no_2pi", "k_one_grommet", "zeta_is_eta", "t_no_numerator", "r_inverted", "db_10log", "hard_not_one",
	"grey_offered", "camera_axial", "mass_in_grams", "no_inside_warning", "isolate_above_one", "crossing_hard_hz", "no_hover_amplify_warning",
	"mount_not_saved", "mount_not_loaded",
	"damping_sourced", "stiffness_not_extrapolated", "t_tag_from_fn_only",
	"chart_no_headroom", "chart_key_on_line",
	"damping_default_sourced", "extrapolated_below_cap", "chart_labels_overlap", "intro_both_sourced"]

static var _cache: Dictionary = {}


## The whole data file: {sources, mounts}.
static func data() -> Dictionary:
	if _cache.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		_cache = parsed if parsed is Dictionary else {"sources": {}, "mounts": []}
	return _cache


## Every catalogued mount, offered and not: [{id, name, ..., offered, why_not}].
static func catalogue() -> Array:
	var out: Array = []
	for m in data().get("mounts", []):
		var e: Dictionary = (m as Dictionary).duplicate()
		e["offered"] = offered(e)
		out.append(e)
	return out


static func by_id(id: String) -> Dictionary:
	for m in catalogue():
		if str(m["id"]) == id:
			return m
	return {}


## A saved mount id made safe: an offered mount's id, else HARD (a file written before the choice was saved has none: the migration is
## this default, so every older project and design opens on the hard mount as it did).
static func normalise_mount(value: Variant) -> String:
	if not (value is String or value is StringName):
		return HARD
	var id := str(value)
	if id == HARD or not bool(by_id(id).get("offered", false)):
		return HARD
	return id


## Offered: both the spring rate and the damping come from a source.
static func offered(m: Dictionary) -> bool:
	if plant == "grey_offered":
		return true
	return str(m.get("stiffness_source", "")) != "" and str(m.get("damping_source", "")) != "" \
		and float(m.get("axial_n_per_mm", 0.0)) > 0.0 and float(m.get("loss_factor", 0.0)) > 0.0


## The source record {title, url, page} for a key in the data file.
static func source(key: String) -> Dictionary:
	return (data().get("sources", {}) as Dictionary).get(key, {})


static func source_text(key: String) -> String:
	var s := source(key)
	if s.is_empty():
		return ""
	return "%s, %s (%s)" % [s.get("title", ""), s.get("page", ""), s.get("url", "")]


static func zeta_of(loss_factor: float) -> float:
	return loss_factor if plant == "zeta_is_eta" else loss_factor * 0.5


## f_n, Hz, of `k_total` N/m carrying `m_kg`. 0 when either is not positive.
static func natural_hz(k_total: float, m_kg: float) -> float:
	if k_total <= 0.0 or m_kg <= 0.0:
		return 0.0
	var w := sqrt(k_total / m_kg)
	return w if plant == "fn_no_2pi" else w / TAU


## Transmissibility at frequency ratio r with damping ratio zeta.
static func transmissibility(r: float, zeta: float) -> float:
	var c := 2.0 * zeta * r
	var num := 1.0 + c * c
	if plant == "t_no_numerator":
		num = 1.0
	var den := pow(1.0 - r * r, 2.0) + c * c
	if den <= 0.0:
		return INF
	return sqrt(num / den)


static func db(t: float) -> float:
	if t <= 0.0:
		return -INF
	if not is_finite(t):
		return INF
	return (10.0 if plant == "db_10log" else 20.0) * log(t) / log(10.0)


## "isolates", "at resonance" or "amplifies", at ratio r.
static func verdict(r: float, zeta: float) -> String:
	var cross := 1.0 if plant == "isolate_above_one" else sqrt(2.0)
	if r > cross:
		return "isolates"
	if absf(r - 1.0) <= zeta:
		return "at resonance"
	return "amplifies"


## What a place carries: {known, reason, mass_kg, mass_g, tag, what, count, direction}.
static func supported(build: Build, place: String) -> Dictionary:
	var out := {"known": false, "reason": "", "mass_kg": 0.0, "mass_g": 0.0, "tag": SourceTag.NOT_SOURCED, "what": "", "count": 0, "direction": ""}
	var rec: Dictionary = {}
	if place == PLACE_FC:
		out.merge({"what": "flight controller", "count": FC_GROMMETS, "direction": "axial"}, true)
		if build == null or build.absent.has("flight_controller"):
			out["reason"] = WHY_NO_FC
			return out
		rec = build.fc
	else:
		out.merge({"what": "camera", "count": CAMERA_GROMMETS, "direction": "radial"}, true)
		if build == null or not build.components.has("camera") or (build.components["camera"] as Dictionary).is_empty():
			out["reason"] = WHY_NO_CAMERA
			return out
		rec = build.components["camera"]
	var g := float(rec.get("mass_g", 0.0))
	if g <= 0.0:
		out["reason"] = WHY_NO_MASS
		return out
	out["mass_g"] = g
	out["mass_kg"] = g if plant == "mass_in_grams" else g * 1.0e-3
	out["tag"] = SourceTag.truth(SourceTag.SOURCED, rec)
	out["name"] = str(rec.get("name", ""))
	out["known"] = true
	return out


## The tags of the two figures: f_n from the stiffness and the mass, T (and dB) from f_n and the damping; each the weakest input.
static func figure_tags(stiffness_tag: String, mass_tag: String, damping_tag: String) -> Dictionary:
	var fn_tag := SourceTag.truth(SourceTag.DERIVED, {}, [stiffness_tag, mass_tag])
	var t_tag := fn_tag if plant == "t_tag_from_fn_only" else SourceTag.truth(SourceTag.DERIVED, {}, [fn_tag, damping_tag])
	return {"fn": fn_tag, "t": t_tag}


## The mount `mount_id` under `place`: {known, hard, offered, reason, name, f_n, k_total, k_each, zeta, eta, tag, warnings, ...}.
## `entry`, when given, is used in place of the data file's row, and `mass_tag`, when given, in place of the supported mass's tag
## (tests isolate one input's tag; every stock mass is an estimate).
static func fit(build: Build, place: String, mount_id: String, entry := {}, mass_tag := "") -> Dictionary:
	var sup := supported(build, place)
	var out := {"known": false, "hard": mount_id == HARD, "offered": true, "reason": "", "place": place, "mount_id": mount_id,
		"name": "Hard mount", "f_n": 0.0, "k_total": 0.0, "k_each": 0.0, "zeta": 0.0, "eta": 0.0, "tag": SourceTag.DERIVED,
		"warnings": [], "supported": sup, "count": int(sup["count"]), "direction": str(sup["direction"])}
	if mount_id == HARD:
		out["known"] = true
		return out
	var m := entry if not entry.is_empty() else by_id(mount_id)
	if m.is_empty():
		out.merge({"offered": false, "reason": "no such mount"}, true)
		return out
	out["name"] = str(m["name"])
	if not offered(m):
		out.merge({"offered": false, "reason": str(m.get("why_not", "not sourced"))}, true)
		return out
	if not bool(sup["known"]):
		out["reason"] = str(sup["reason"])
		return out
	var dir := str(sup["direction"])
	if plant == "camera_axial":
		dir = "axial"
	var k_each := float(m.get("%s_n_per_mm" % dir, 0.0)) * 1000.0
	var n := 1 if plant == "k_one_grommet" else int(sup["count"])
	var k_total := k_each * float(n)
	var eta := float(m.get("loss_factor", 0.0))
	var f_n := natural_hz(k_total, float(sup["mass_kg"]))
	var per := float(sup["mass_kg"]) * G / float(int(sup["count"]))
	var cap := float(m.get("max_axial_load_n", 0.0))
	# The damping: as the data file tags it (generic class value: estimate). The stiffness: LORD's rate is printed for loads near the
	# rating, so used below it the rate is extrapolated, an estimate.
	# A row with no damping_tag is NOT taken as sourced (fail closed): only an explicit "sourced" is.
	var damping_tag := SourceTag.normalize(str(m.get("damping_tag", SourceTag.SOURCED if plant == "damping_default_sourced" else SourceTag.ESTIMATE)))
	if plant == "damping_sourced":
		damping_tag = SourceTag.SOURCED
	var rng: Variant = m.get("load_range_n", [])
	var has_range := rng is Array and (rng as Array).size() == 2 and plant != "extrapolated_below_cap"
	var extrapolated := false
	if has_range:
		extrapolated = per < float(rng[0]) or per > float(rng[1])
	elif plant == "extrapolated_below_cap":
		extrapolated = cap > 0.0 and per < cap
	else:
		extrapolated = cap > 0.0
	extrapolated = extrapolated and plant != "stiffness_not_extrapolated"
	var stiffness_note := (STIFFNESS_NOTE_RANGE if has_range else STIFFNESS_NOTE) if extrapolated else ""
	var stiffness_tag := SourceTag.ESTIMATE if extrapolated else SourceTag.SOURCED
	var tags := figure_tags(stiffness_tag, mass_tag if mass_tag != "" else str(sup["tag"]), damping_tag)
	var fn_tag := str(tags["fn"])
	var t_tag := str(tags["t"])
	out.merge({"known": f_n > 0.0, "k_each": k_each, "k_total": k_total, "eta": eta, "zeta": zeta_of(eta), "f_n": f_n,
		"tag": fn_tag, "fn_tag": fn_tag, "t_tag": t_tag, "damping_tag": damping_tag, "stiffness_tag": stiffness_tag,
		"damping_note": DAMPING_NOTE if damping_tag != SourceTag.SOURCED else "", "stiffness_note": stiffness_note,
		"load_fraction": per / cap if cap > 0.0 else 0.0,
		"elastomer": str(m.get("elastomer", "")), "stiffness_source": source_text(str(m.get("stiffness_source", ""))),
		"damping_source": source_text(str(m.get("damping_source", ""))),
		"formula": "fn = (1 / 2 pi) sqrt(%d x %.1f N/mm / %.1f g) = %.1f Hz, zeta = %.2f / 2 = %.3f" % [n, k_each * 1.0e-3,
			float(sup["mass_g"]), f_n, eta, zeta_of(eta)]}, true)
	var warn: Array = out["warnings"]
	if cap > 0.0 and per > cap:
		warn.append("Each grommet carries %.2f N, over LORD's %.1f N maximum." % [per, cap])
	elif cap > 0.0 and extrapolated:
		warn.append("Each grommet carries %.3f N at rest, %.1f %% of its %.1f N rating: the catalogue rate is taken as printed at this load (%s)." % [per, 100.0 * per / cap, cap, stiffness_note])
	if dir == "radial" and not bool(m.get("radial_static_ok", true)):
		warn.append("LORD: not recommended for a radial static load, which a side-mounted camera puts on it.")
	if float(m.get("plate_hole_mm", 0.0)) > 0.0:
		warn.append("Fits a %.1f mm plate with a %.1f mm hole, not the board's own screw holes: it needs a carrier plate, whose mass is not counted." % [
			float(m["plate_thickness_mm"]), float(m["plate_hole_mm"])])
	return out


## The mount at frequency f (Hz): {t, db, r, verdict}. A hard mount is T = 1.
static func at_hz(f: Dictionary, hz: float) -> Dictionary:
	if bool(f.get("hard", false)):
		if plant == "hard_not_one":
			return {"t": transmissibility(hz / 200.0, 0.05), "db": db(transmissibility(hz / 200.0, 0.05)), "r": 0.0, "verdict": "hard"}
		return {"t": 1.0, "db": 0.0, "r": 0.0, "verdict": "hard"}
	var fn := float(f.get("f_n", 0.0))
	var r := fn / hz if plant == "r_inverted" else hz / fn
	var t := transmissibility(r, float(f["zeta"]))
	return {"t": t, "db": db(t), "r": r, "verdict": verdict(r, float(f["zeta"]))}


## The mount against the vibration map `map` (VibrationMap.for_build): {fit, lines, crossings, warnings, hover_bp}.
##   lines      one per excitation: {id, label, order, points: [[throttle, hz, t, db]]} over the map's rpm curve
##   crossings  one per map crossing: {text, hz, before_db, after_db, after_t, verdict}
##   inside     the throttles where an excitation passes through the mount's own f_n: {id, label, throttle, rpm}
static func against_map(build: Build, map: Dictionary, place: String, mount_id: String) -> Dictionary:
	var f := fit(build, place, mount_id)
	var out := {"fit": f, "lines": [], "crossings": [], "inside": [], "warnings": (f["warnings"] as Array).duplicate(), "hover_bp": {}}
	if not bool(f["known"]) or not bool(map.get("known", false)):
		return out
	for e in map.get("excitations", []):
		var n := float(e["order"])
		var pts: Array = []
		for p in map.get("curve", []):
			var hz := n * float(p[1]) / 60.0
			var a := at_hz(f, hz)
			pts.append([float(p[0]), hz, float(a["t"]), float(a["db"])])
		out["lines"].append({"id": e["id"], "label": e["label"], "order": n, "points": pts})
		if str(e["id"]) == "bp":
			var hz_bp := n * float(map["hover_rpm"]) / 60.0
			out["hover_bp"] = at_hz(f, hz_bp).merged({"hz": hz_bp, "tag": f.get("t_tag", SourceTag.DERIVED)})
		if not bool(f["hard"]):
			var rpm := 60.0 * float(f["f_n"]) / n
			if rpm >= float(map["hover_rpm"]) and rpm <= float(map["full_rpm"]):
				out["inside"].append({"id": e["id"], "label": e["label"], "rpm": rpm, "throttle": build.throttle_at_rpm(rpm)})
	if not bool(f["hard"]) and plant != "no_inside_warning":
		for i in out["inside"]:
			out["warnings"].append("The mount's own natural frequency, %s Hz, meets %s at %d %% throttle: it amplifies there (T %.1f, %.1f dB, at resonance)." % [
				VibrationChart.hz_text(float(f["f_n"])), i["label"], roundi(float(i["throttle"]) * 100.0),
				transmissibility(1.0, float(f["zeta"])), db(transmissibility(1.0, float(f["zeta"])))])
	# An excitation already past f_n at hover but still under sqrt 2 f_n is amplified from hover up: the props crossed f_n on the way
	# up to hover, so it is not "inside" the range, and is still a warning.
	if not bool(f["hard"]):
		for l in out["lines"]:
			var inside_here := false
			for i in out["inside"]:
				inside_here = inside_here or str(i["id"]) == str(l["id"])
			var p0: Array = l["points"][0] if not (l["points"] as Array).is_empty() else []
			if inside_here or p0.is_empty() or float(p0[2]) <= 1.0 or plant == "no_hover_amplify_warning":
				continue
			var rpm_x := 60.0 * sqrt(2.0) * float(f["f_n"]) / float(l["order"])
			var thr_x := build.throttle_at_rpm(rpm_x)
			var upto := "full throttle" if thr_x >= 1.0 else "%d %% throttle" % roundi(thr_x * 100.0)
			out["warnings"].append("The mount's natural frequency, %s Hz, is just under %s at hover (%s Hz): it amplifies %s from hover to %s (%+.1f dB at hover)." % [
				VibrationChart.hz_text(float(f["f_n"])), l["label"], VibrationChart.hz_text(float(p0[1])), l["label"], upto, float(p0[3])])
	for c in map.get("crossings", []):
		var hz_c := float(c["hz"])
		if plant == "crossing_hard_hz":
			hz_c = float(c["rpm"]) / 60.0
		var a2 := at_hz(f, hz_c)
		out["crossings"].append({"text": c["text"], "mode_id": c["mode_id"], "excitation_id": c["excitation_id"], "hz": hz_c,
			"before_db": 0.0, "after_t": a2["t"], "after_db": a2["db"], "verdict": a2["verdict"], "r": a2["r"],
			"tag": f.get("t_tag", SourceTag.DERIVED)})
	return out
