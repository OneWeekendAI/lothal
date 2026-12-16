class_name AccuracyReport
extends RefCounted
## T3 (trust-9): pair a prediction snapshot with a measured file and say, per number, predicted vs measured
## vs error. A number with no measurement reads "not measured": absence is never a pass.
## measured files carry `measurements: {key: {value, unit, method, instrument, date}}`; a null or missing
## value, or a missing file, is "not measured".

const NOT_MEASURED := "not measured"


## One row per predicted key: {key, unit, predicted, measured (null if none), error_pct (null if none), status}.
static func compare(prediction: Dictionary, measured: Dictionary) -> Array:
	var rows: Array = []
	var meas: Dictionary = measured.get("measurements", {}) if measured.get("measurements", {}) is Dictionary else {}
	var preds: Dictionary = prediction.get("predictions", {})
	for key in preds:
		var p: float = float(preds[key]["value"])
		var row := {"key": key, "unit": String(preds[key].get("unit", "")), "predicted": p,
			"measured": null, "error_pct": null, "status": NOT_MEASURED}
		var m: Variant = meas.get(key, null)
		if m is Dictionary and (m.get("value", null) is float or m.get("value", null) is int):
			var mv := float(m["value"])
			row["measured"] = mv
			row["status"] = "measured"
			# Error against the measurement. A measured 0 has no relative error: say so, never divide.
			if absf(mv) > 1e-12:
				row["error_pct"] = (p - mv) / mv * 100.0
			else:
				row["status"] = "measured zero, no relative error"
		rows.append(row)
	return rows


static func format(build_name: String, rows: Array) -> String:
	var lines := PackedStringArray(["Accuracy report: %s" % build_name,
		"%-28s %12s %12s %10s" % ["number", "predicted", "measured", "error %"]])
	for r in rows:
		var m := NOT_MEASURED
		var e := "-"
		if r["measured"] != null:
			m = "%.3f" % r["measured"]
		if r["error_pct"] != null:
			e = "%+.1f" % r["error_pct"]
		elif r["measured"] != null:
			e = "n/a"
		lines.append("%-28s %12.3f %12s %10s  %s" % ["%s (%s)" % [r["key"], r["unit"]], r["predicted"], m, e, r["status"]])
	return "\n".join(lines)


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


## Report for data/validation/{predictions,measured}/<build>.json under `root`. A missing measured file
## reports every number "not measured". Empty string if there is no prediction.
static func report_for(build_name: String, root: String = "res://data/validation") -> String:
	var pred := _read("%s/predictions/%s.json" % [root, build_name])
	if pred.is_empty():
		return ""
	return format(build_name, compare(pred, _read("%s/measured/%s.json" % [root, build_name])))
