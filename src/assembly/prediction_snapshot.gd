class_name PredictionSnapshot
extends RefCounted
## T1 (trust-9): freeze what Lothal PREDICTS for a build, before it is flown, so a real measurement can
## later grade it (AccuracyReport pairs this file with data/validation/measured/<build>.json).
## Every number comes from the existing Build computation the app itself shows; nothing is recomputed here.
## A build that cannot hover gets hover/flight figures of 0.0 exactly as Build reports them, and `can_hover`
## says so, so a zero is never mistaken for a prediction.

const DIR := "res://data/validation/predictions"
const KEYS := ["total_mass_g", "hover_throttle", "hover_current_a", "flight_time_min", "top_speed_kmh",
	"static_thrust_per_motor_g"]
const UNITS := {"total_mass_g": "g", "hover_throttle": "fraction", "hover_current_a": "A",
	"flight_time_min": "min", "top_speed_kmh": "km/h", "static_thrust_per_motor_g": "gf"}


## {build, app_version, date, can_hover, motor_count, predictions: {key: {value, unit}}}
static func snapshot(b: Build, build_name: String) -> Dictionary:
	var hover_t := b.hover_throttle()
	var rotors := maxf(b.thrust_rotor_equivalents(), 1e-9)
	var values := {
		"total_mass_g": b.all_up_weight_g(),
		"hover_throttle": hover_t,
		"hover_current_a": b.hover_current_a(hover_t),
		"flight_time_min": b.flight_time_min(),
		"top_speed_kmh": b.top_speed_kmh(),
		# Full throttle, static, nominal volts; per rotor = the total over the rotor-equivalents.
		"static_thrust_per_motor_g": b.thrust_at_throttle_n(1.0) / rotors / Build.GRAVITY_MPS2 * 1000.0,
	}
	var preds := {}
	for key in KEYS:
		preds[key] = {"value": float(values[key]), "unit": UNITS[key]}
	return {"build": build_name, "app_version": LothalVersion.CURRENT,
		"date": Time.get_date_string_from_system(), "can_hover": b.can_hover(),
		"motor_count": b.motor_count(), "predictions": preds, "weigh_sheet": WeighSheet.report(b)}


## Write <out_dir>/<build>.json. {ok, path, reason}.
static func write(b: Build, build_name: String, out_dir: String = DIR) -> Dictionary:
	var safe := build_name.strip_edges().validate_filename()
	if safe == "":
		return {"ok": false, "path": "", "reason": "build name is empty"}
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var path := "%s/%s.json" % [out_dir, safe]
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "path": path, "reason": "cannot write %s" % path}
	f.store_string(JSON.stringify(snapshot(b, safe), "  ") + "\n")
	f.close()
	return {"ok": true, "path": path, "reason": ""}


## Snapshot a saved .lothal project. {ok, path, reason, snapshot}.
static func write_from_file(project_path: String, catalog: PartsCatalog, out_dir: String = DIR) -> Dictionary:
	var container := ProjectContainer.open(project_path)
	if container == null or container.project == null:
		return {"ok": false, "path": "", "reason": "cannot open %s" % project_path}
	var b := DesignSession.from_project(container.project).build(catalog)
	if b == null:
		return {"ok": false, "path": "", "reason": "%s does not build (missing parts)" % project_path.get_file()}
	var name := project_path.get_file().get_basename()
	var out := write(b, name, out_dir)
	if out["ok"]:
		out["snapshot"] = snapshot(b, name)
	return out
