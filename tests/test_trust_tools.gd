class_name TestTrustTools
extends RefCounted
## trust-9 T1-T3: the prediction snapshot, the measured-file format and the accuracy report.
## The report tests are the ones that must be able to fail: a planted 20 percent mismatch must show
## as +20.0 percent, and an unmeasured number must read "not measured" and never a pass.
## MUTATION (2026-12-16): error computed against the prediction instead of the measurement -> the 20 percent
## case reads 16.7 -> red; a missing measurement defaulting to the prediction (error 0) -> red.

const SCRATCH := "user://test_trust_tools"


static func _pred(v: float) -> Dictionary:
	return {"predictions": {"total_mass_g": {"value": v, "unit": "g"},
		"flight_time_min": {"value": 5.0, "unit": "min"}}}


static func _meas(v: float) -> Dictionary:
	return {"measurements": {"total_mass_g": {"value": v, "unit": "g", "method": "scale",
		"instrument": "0.01 g scale", "date": "2026-12-16"}}}


static func _row(all: Array, key: String) -> Dictionary:
	for row in all:
		if row["key"] == key:
			return row
	return {}


static func run() -> Array:
	var r: Array = []
	# T3: a planted 20 percent mismatch (predicted 1200 vs measured 1000) is reported as +20.0 percent.
	var rows := AccuracyReport.compare(_pred(1200.0), _meas(1000.0))
	var mass: Dictionary = _row(rows, "total_mass_g")
	r.append(TestResult.new("accuracy: a planted 20% over-prediction reports +20.0%",
		mass.get("error_pct") != null and absf(float(mass["error_pct"]) - 20.0) < 1e-9, str(mass)))
	var txt := AccuracyReport.format("x", rows)
	r.append(TestResult.new("accuracy: the printed report shows the +20.0 error", txt.contains("+20.0"), txt))
	# The other direction: error is against the MEASUREMENT (800 measured, 1000 predicted is +25, not +20).
	var back: Dictionary = _row(AccuracyReport.compare(_pred(1000.0), _meas(800.0)), "total_mass_g")
	r.append(TestResult.new("accuracy: error is relative to the measurement (+25%)",
		back.get("error_pct") != null and absf(float(back["error_pct"]) - 25.0) < 1e-9, str(back)))
	# Missing measured value: "not measured", no error figure, never a pass.
	var missing: Dictionary = _row(rows, "flight_time_min")
	r.append(TestResult.new("accuracy: an unmeasured number reads \"not measured\" with no error",
		missing.get("status") == AccuracyReport.NOT_MEASURED and missing.get("error_pct") == null and missing.get("measured") == null,
		str(missing)))
	r.append(TestResult.new("accuracy: the printed report says \"not measured\"", txt.contains("not measured"), txt))
	# A null value in the file (the blank template) is also not measured.
	var blank := {"measurements": {"total_mass_g": {"value": null, "unit": "g"}}}
	var blank_row: Dictionary = _row(AccuracyReport.compare(_pred(1200.0), blank), "total_mass_g")
	r.append(TestResult.new("accuracy: a null value is not measured", blank_row.get("status") == AccuracyReport.NOT_MEASURED, str(blank_row)))
	var no_file := AccuracyReport.compare(_pred(1200.0), {})
	r.append(TestResult.new("accuracy: no measured file at all means every number is not measured",
		no_file.size() == 2 and no_file.all(func(x): return x["status"] == AccuracyReport.NOT_MEASURED), str(no_file)))

	# T1: the snapshot of the reference build carries every key, finite and positive, plus version and date.
	var b := ReferenceBuild.build()
	var snap := PredictionSnapshot.snapshot(b, "reference")
	var keys_ok := true
	for key in PredictionSnapshot.KEYS:
		var e: Variant = snap["predictions"].get(key, null)
		if not (e is Dictionary) or not is_finite(float(e["value"])) or float(e["value"]) <= 0.0 or String(e["unit"]) == "":
			keys_ok = false
	r.append(TestResult.new("snapshot: every key present, finite, positive, with a unit", keys_ok, str(snap["predictions"])))
	r.append(TestResult.new("snapshot: mass is the build's own AUW",
		absf(float(snap["predictions"]["total_mass_g"]["value"]) - b.all_up_weight_g()) < 1e-9, ""))
	r.append(TestResult.new("snapshot: carries the app version and a date",
		snap["app_version"] == LothalVersion.CURRENT and String(snap["date"]).length() == 10, str(snap.get("app_version"))))

	# T1 file round trip, then the report reads it back: unmeasured because no measured file exists.
	var dir := SCRATCH + "/predictions"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + "/reference.json"))
	var w := PredictionSnapshot.write(b, "reference", dir)
	var back_snap: Variant = JSON.parse_string(FileAccess.get_file_as_string(w["path"])) if w["ok"] else null
	r.append(TestResult.new("snapshot: write produces a file that parses back to the same mass",
		back_snap is Dictionary and absf(float(back_snap["predictions"]["total_mass_g"]["value"]) - b.all_up_weight_g()) < 1e-6, str(w)))
	var report := AccuracyReport.report_for("reference", SCRATCH)
	r.append(TestResult.new("report_for: prediction with no measured file is all \"not measured\"",
		report.contains("not measured") and not report.contains("+0.0"), report))
	r.append(TestResult.new("report_for: no prediction gives an empty report", AccuracyReport.report_for("nonexistent", SCRATCH) == "", ""))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir + "/reference.json"))

	# T2: the documented example carries the same keys, each with the five fields.
	var ex: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/validation/measured/example.json"))
	var ex_ok := ex is Dictionary and ex.get("measurements", {}) is Dictionary
	if ex_ok:
		for key in PredictionSnapshot.KEYS:
			var m: Variant = ex["measurements"].get(key, null)
			if not (m is Dictionary):
				ex_ok = false
				continue
			for field in ["value", "unit", "method", "instrument", "date"]:
				if not m.has(field):
					ex_ok = false
	r.append(TestResult.new("measured format: example.json has every predicted key with value/unit/method/instrument/date", ex_ok, str(ex)))
	# T1 over MCP: predict_snapshot answers for a created project with the same keys.
	var saved_root := ProjectLibrary.root
	var core := McpCore.new(SCRATCH + "/builds", SCRATCH + "/parts.json")
	var made: Dictionary = JSON.parse_string(JSON.stringify(core.handle({"id": 1, "tool": "create_project", "args": {"name": "Trust A"}})))
	var pid: String = made["result"]["id"] if made.get("ok", false) else ""
	var snap_reply: Dictionary = JSON.parse_string(JSON.stringify(core.handle({"id": 2, "tool": "predict_snapshot", "args": {"project": pid}})))
	var mcp_ok: bool = snap_reply.get("ok", false)
	if mcp_ok:
		for key in PredictionSnapshot.KEYS:
			if not snap_reply["result"]["snapshot"]["predictions"].has(key):
				mcp_ok = false
	r.append(TestResult.new("mcp: predict_snapshot returns every predicted key", mcp_ok, str(snap_reply).left(300)))
	ProjectLibrary.root = saved_root
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH + "/builds/" + pid + ".lothal"))
	return r
