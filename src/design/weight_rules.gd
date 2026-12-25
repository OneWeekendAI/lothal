class_name WeightRules
extends RefCounted
## Frame item 22: weight classes and marking rules, read from data/weight_rules.json, where every limit and requirement quotes an
## official page with its section and the date it was opened. Nothing here is a Lothal estimate: a rule whose page was not opened is
## listed as not checked. Information, not legal advice; it warns and never blocks.
##
## THE MASS IS THE TAKE-OFF MASS: the whole aircraft as `Build` weighs it (frame, every fitted part, battery and payload), never the
## frame's own mass. When a required part is not fitted the figure is short of a real take-off mass, so the class is uncertain: by at
## least the lightest catalogue part of each missing kind (an upper bound cannot be known).
##
## A BAND HOLDS A MASS while "mass op limit" is true, op "<=" (India: "less than or equal to 250 grams") or "<" (EU: "less than 250 g").
## Exactly 250 g is Nano in India, over 0.55 lb in the US (0.55 lb is 249.48 g), and 250 g or more in the EU and the UK.

const PATH := "res://data/weight_rules.json"
const GRAMS_PER_LB := 453.59237  ## exact, by definition of the international pound
const ORDER := ["IN", "US", "EU", "UK"]
const DEFAULT_JURISDICTION := "IN"
## A rule older than this is shown as due a fresh check (the page may have changed).
const STALE_DAYS := 365
const NOT_CHECKED := "not checked"

## Test hook ("" in the app): a named way of being wrong, so the suites can prove each check catches it.
static var plant := ""
## Where the chosen jurisdiction is saved (tests point it at a scratch file).
static var settings_path := AppSettings.SAVE_PATH
## Today's date as "YYYY-MM-DD" ("" = the system date). Tests set it to prove the stale rule.
static var today_override := ""

static var _doc: Dictionary = {}


static func doc() -> Dictionary:
	if _doc.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_doc = d
	return _doc


static func jurisdiction(id: String) -> Dictionary:
	return (doc().get("jurisdictions", {}) as Dictionary).get(id, {})


static func name_of(id: String) -> String:
	return str(jurisdiction(id).get("name", id))


static func disclaimer() -> String:
	return str(doc().get("not_legal_advice", ""))


## A limit {value, unit, op} in grams. The pound is exact, so 0.55 lb is 249.476 g, not "250 g".
static func limit_g(limit: Dictionary) -> float:
	var v := float(limit.get("value", 0.0))
	match str(limit.get("unit", "g")):
		"kg":
			return v * 1000.0
		"lb":
			if plant == "lb_as_250":
				return 250.0 if is_equal_approx(v, 0.55) else v * GRAMS_PER_LB
			return v * GRAMS_PER_LB
	return v


## True while `mass_g` is inside a band whose upper limit is `limit` ({} = no upper limit).
static func within(mass_g: float, limit: Dictionary) -> bool:
	if limit.is_empty():
		return true
	var g := limit_g(limit)
	var op := str(limit.get("op", "<"))
	if plant == "le_as_lt" and op == "<=":
		op = "<"
	if plant == "lt_as_le" and op == "<":
		op = "<="
	return mass_g <= g if op == "<=" else mass_g < g


## How a limit reads: "250 g", "2 kg", "0.55 lb (249.48 g)".
static func limit_text(limit: Dictionary) -> String:
	var v := float(limit.get("value", 0.0))
	var unit := str(limit.get("unit", "g"))
	var shown := ("%d" % int(v) if is_equal_approx(v, roundf(v)) else str(v)) + " " + unit
	if unit == "lb":
		shown += " (%.2f g)" % limit_g(limit)
	return shown


## The class of `mass_g` in jurisdiction `id`: {ok, index, id, label, quote, source, where, needs (Array of rule dicts, camera rules
## included when `has_camera`), limit (this band's upper limit, {} for the top band), to_go_g (grams it can gain and stay in this band;
## for "<" the limit itself is outside), next_text, lower (the band below's limit, {} for the first), over_g (grams above it)}.
static func classify(id: String, mass_g: float, has_camera := false) -> Dictionary:
	var bands: Array = jurisdiction(id).get("bands", [])
	if bands.is_empty():
		return {"ok": false}
	var i := 0
	while i < bands.size() - 1 and not within(mass_g, (bands[i] as Dictionary).get("limit", {})):
		i += 1
	var band: Dictionary = bands[i]
	var needs: Array = (band.get("needs", []) as Array).duplicate()
	if has_camera and plant != "camera_ignored":
		needs.append_array(band.get("needs_if_camera", []))
	var out := {"ok": true, "index": i, "id": str(band["id"]), "label": str(band["label"]), "quote": str(band.get("quote", "")),
		"source": str(band.get("source", "")), "where": str(band.get("where", "")), "needs": needs, "limit": band.get("limit", {}),
		"lower": (bands[i - 1] as Dictionary).get("limit", {}) if i > 0 else {}, "to_go_g": -1.0, "over_g": -1.0, "next_text": ""}
	var lim: Dictionary = out["limit"]
	if not lim.is_empty():
		var g := limit_g(lim)
		out["to_go_g"] = g - mass_g
		var next_label := str((bands[i + 1] as Dictionary)["label"])
		if str(lim.get("op", "<")) == "<=":
			out["next_text"] = "%s g to go: over %s it is %s" % [_g(g - mass_g), limit_text(lim), next_label]
		else:
			out["next_text"] = "%s g to go: at %s it is %s" % [_g(g - mass_g), limit_text(lim), next_label]
	var low: Dictionary = out["lower"]
	if not low.is_empty():
		out["over_g"] = mass_g - limit_g(low)
	return out


static func _g(v: float) -> String:
	return "%.1f" % v


## The take-off mass of `b`: {mass_g, frame_g, battery_g, payload_g, complete, missing: [{category, text, min_g}], min_missing_g}.
## A missing required part (Build.absent) adds at least the lightest catalogue part of its kind, times the motor count for motors
## and propellers.
static func take_off(b: Build, catalog: PartsCatalog) -> Dictionary:
	if b == null:
		return {"mass_g": 0.0, "complete": false, "missing": [], "min_missing_g": 0.0, "frame_g": 0.0, "battery_g": 0.0, "payload_g": 0.0}
	var mass := b.all_up_weight_g()
	if plant == "frame_mass":
		mass = b.frame_mass_g()
	var missing: Array = []
	var min_total := 0.0
	for cat in Build.ABSENT_ORDER:
		if not b.absent.has(cat):
			continue
		var lightest := INF
		for p in catalog.list_category(cat):
			var m := float((p as Dictionary).get("mass_g", 0.0))
			if m > 0.0:
				lightest = minf(lightest, m)
		var count := b.motor_count() if cat in ["motor", "propeller"] else 1
		var add := 0.0 if lightest == INF else lightest * count
		min_total += add
		missing.append({"category": cat, "text": str(Build.ABSENT_TEXT[cat]).get_slice(":", 0), "min_g": add})
	return {"mass_g": mass, "frame_g": b.frame_mass_g(), "battery_g": 0.0 if b.absent.has("battery") else b.battery_mass_g(),
		"payload_g": b.total_payload_mass_g(),
		"complete": missing.is_empty() or plant == "missing_ignored", "missing": missing, "min_missing_g": min_total}


## Everything the Rules tab shows for one jurisdiction: the take-off mass, its class, and (when parts are missing) whether the
## lightest possible missing parts would move it to another class.
static func status(id: String, b: Build, catalog: PartsCatalog, has_camera: bool) -> Dictionary:
	var t := take_off(b, catalog)
	var c := classify(id, float(t["mass_g"]), has_camera)
	var out := {"jurisdiction": id, "take_off": t, "class": c, "uncertain": not bool(t["complete"]), "uncertain_text": ""}
	if not bool(t["complete"]):
		var low := classify(id, float(t["mass_g"]) + float(t["min_missing_g"]), has_camera)
		var names := PackedStringArray((t["missing"] as Array).map(func(m: Dictionary) -> String: return str(m["text"])))
		out["uncertain_text"] = "Class uncertain: %s, so the real take-off mass is at least %s g more (the lightest in the catalogue)%s." % [
			", ".join(names), _g(float(t["min_missing_g"])),
			"; that alone makes it %s" % str(low["label"]) if str(low.get("id", "")) != str(c.get("id", "")) else ""]
	return out


## The note for an edit that moved the drone from class `before` to class `after` ({} when none, or when nothing changed): the class
## changed, or the same class asks for different things (a camera fitted under 250 g in the UK or the EU).
static func crossing(id: String, before_g: float, after_g: float, camera_before: bool, camera_after: bool) -> String:
	var a := classify(id, before_g, camera_before)
	var z := classify(id, after_g, camera_after)
	if not bool(a.get("ok", false)) or not bool(z.get("ok", false)):
		return ""
	var same_needs := _texts(a["needs"]) == _texts(z["needs"])
	if str(a["id"]) == str(z["id"]) and (same_needs or plant == "camera_ignored"):
		return ""
	if str(a["id"]) == str(z["id"]):
		return "%s: still %s at %s g, but it now needs: %s" % [name_of(id), str(z["label"]), _g(after_g), "; ".join(_texts(z["needs"]))]
	return "Weight class changed (%s): %s g -> %s g, now %s (was %s). %s" % [name_of(id), _g(before_g), _g(after_g), str(z["label"]),
		str(a["label"]), ("It needs: " + "; ".join(_texts(z["needs"]))) if not (z["needs"] as Array).is_empty() else "What applies here was not checked."]


## The one-line form of a crossing for the file bar's toast (the full note is on the frame sheet's Rules tab).
static func short_note(id: String, after_g: float, camera: bool) -> String:
	var z := classify(id, after_g, camera)
	return "Weight rules (%s): now %s at %s g. See the frame's Rules tab." % [id, str(z.get("label", "")), _g(after_g)]


static func _texts(needs: Array) -> PackedStringArray:
	return PackedStringArray(needs.map(func(n: Dictionary) -> String: return str(n["text"])))


static func today() -> String:
	return today_override if today_override != "" else Time.get_date_string_from_system()


## True when a page was opened more than STALE_DAYS before today (or the date cannot be read).
static func is_stale(opened: String) -> bool:
	if plant == "stale_ignored":
		return false
	if opened.length() != 10:
		return true
	var a := Time.get_unix_time_from_datetime_string(opened + "T00:00:00")
	var b := Time.get_unix_time_from_datetime_string(today() + "T00:00:00")
	return (b - a) / 86400.0 > STALE_DAYS


## The sources of jurisdiction `id`, in file order: [{id, name, url, opened, page_updated, stale}].
static func sources(id: String) -> Array:
	var out: Array = []
	var s: Dictionary = jurisdiction(id).get("sources", {})
	for k in s:
		var e: Dictionary = (s[k] as Dictionary).duplicate()
		e["id"] = str(k)
		e["stale"] = is_stale(str(e.get("opened", "")))
		out.append(e)
	return out


static func saved_jurisdiction() -> String:
	var j := AppSettings.load_from(settings_path).rules_jurisdiction
	return j if j in ORDER else DEFAULT_JURISDICTION


static func save_jurisdiction(id: String) -> bool:
	if not id in ORDER:
		return false
	var s := AppSettings.load_from(settings_path)
	s.rules_jurisdiction = ORDER[0] if plant == "wrong_saved" else id
	return s.save(settings_path)
