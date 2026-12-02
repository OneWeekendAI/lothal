class_name MotorConfigs
extends RefCounted
## The standard motor configuration grid (data/motors/standard_configs.json) and the formulas
## that turn one grid point (size, KV) into Rm, Io, Kt, mass, thermal masses and current limits.
## Every coefficient is an estimate and labelled so in the file; every figure here is an
## ideal / model figure, never a measurement. The electrical model that consumes them is
## MotorModel (Rust).

const DEFAULT_PATH := "res://data/motors/standard_configs.json"
## The two slot/pole configurations in the grid, by magnet pole count.
const POLE_CONFIGS := {12: "9N12P", 14: "12N14P", 42: "36N42P"}

var _sizes: Array = []
var _coef: Dictionary = {}
var _heavy: Dictionary = {}
var _magnets: Array = []


static func load_default() -> MotorConfigs:
	var cfg := MotorConfigs.new()
	var doc := JsonStore.read_document(DEFAULT_PATH)
	var raw: Variant = doc.get("sizes", [])
	if raw is Array:
		for s in (raw as Array):
			if s is Dictionary:
				cfg._sizes.append(s)
	var c: Variant = doc.get("coefficients", {})
	if c is Dictionary:
		cfg._coef = c
	var h: Variant = doc.get("heavy_coefficients", {})
	if h is Dictionary:
		cfg._heavy = h
	var mags: Variant = doc.get("magnets", [])
	if mags is Array:
		cfg._magnets = mags
	return cfg


func sizes() -> Array:
	return _sizes


func size_names() -> PackedStringArray:
	var out := PackedStringArray()
	for s in _sizes:
		out.append(String(s.get("size", "")))
	return out


func get_size(size: String) -> Dictionary:
	for s in _sizes:
		if String(s.get("size", "")) == size:
			return s
	# Limits policy: any stator Ø x height is a motor. A name "45x28" (mm) is built from the nearest
	# grid rows; the grid is the sold sizes, not the possible ones.
	var dh := parse_custom_size(size)
	if dh != Vector2.ZERO:
		return custom_row(dh.x, dh.y)
	return {}


## "45x28" -> Vector2(45, 28); ZERO for any other spelling.
static func parse_custom_size(size: String) -> Vector2:
	var parts := size.split("x")
	if parts.size() != 2 or not parts[0].is_valid_float() or not parts[1].is_valid_float():
		return Vector2.ZERO
	var d := float(parts[0])
	var h := float(parts[1])
	if not is_finite(d) or not is_finite(h) or d <= 0.0 or h <= 0.0:
		return Vector2.ZERO
	return Vector2(d, h)


static func custom_size_name(diameter_mm: float, height_mm: float) -> String:
	return "%sx%s" % [String.num(snappedf(diameter_mm, 0.01), 2).rstrip("0").rstrip("."), String.num(snappedf(height_mm, 0.01), 2).rstrip("0").rstrip(".")]


## The name a stator of this diameter and height goes by: the grid's own name when it is a grid size.
func size_name_for(diameter_mm: float, height_mm: float) -> String:
	for s in _sizes:
		if is_equal_approx(float(s.stator_diameter_mm), diameter_mm) and is_equal_approx(float(s.stator_height_mm), height_mm):
			return String(s.size)
	return custom_size_name(diameter_mm, height_mm)


## The grid row nearest a stator (diameter first, as the bell and mount follow it).
func nearest_row(diameter_mm: float, height_mm: float) -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for s in _sizes:
		var dist := absf(float(s.stator_diameter_mm) - diameter_mm) * 1000.0 + absf(float(s.stator_height_mm) - height_mm)
		if dist < best_d:
			best_d = dist
			best = s
	return best


## A row for an off-grid stator: the dimensions are the typed ones, and everything that is a choice
## (poles, io voltage, cell count, shaft and mount options) is the nearest grid row's. Any KV is open
## (kv_range 0..inf is spelled by an empty kv_options and kv_range [0.001, 1e9]). est.
func custom_row(diameter_mm: float, height_mm: float) -> Dictionary:
	var near := nearest_row(diameter_mm, height_mm)
	if near.is_empty():
		return {}
	var row := near.duplicate(true)
	row["size"] = custom_size_name(diameter_mm, height_mm)
	row["stator_diameter_mm"] = diameter_mm
	row["stator_height_mm"] = height_mm
	row["kv_options"] = []
	row["kv_range"] = [0.001, 1.0e9]
	row["custom"] = true
	row.erase("kv_note")
	row.erase("mount_note")
	row.erase("heavy_note")
	return row


## True for a stator that is not one of the grid's sold sizes.
func is_custom_size(size: String) -> bool:
	return bool(get_size(size).get("custom", false))


func kv_options(size: String) -> Array:
	return get_size(size).get("kv_options", [])


## The small-quad laws were fitted on stators up to BLEND_FROM_MM and the heavy ones start at
## `heavy_coefficients.min_diameter_mm`. A stator typed between them reads a geometric blend of the two
## (so a 45 mm motor is neither a 45 mm quad motor at 6x the idle current nor an 81 mm hollow giant).
## Every grid size is outside the blend: nothing already on the grid moves.
const BLEND_FROM_MM := 31.0


func coefficient(name: String, diameter_mm: float = 0.0) -> float:
	var small := float(_coef.get(name, {}).get("value", 0.0))
	if diameter_mm <= 0.0 or not _heavy.has(name):
		return small
	var heavy := float(_heavy[name].get("value", 0.0))
	if is_heavy(diameter_mm):
		return heavy
	var lim := float(_heavy.get("min_diameter_mm", {}).get("value", 0.0))
	if lim > BLEND_FROM_MM and diameter_mm > BLEND_FROM_MM and small > 0.0 and heavy > 0.0:
		var t := (diameter_mm - BLEND_FROM_MM) / (lim - BLEND_FROM_MM)
		return exp(lerpf(log(small), log(heavy), t))
	return small


## True for a stator the small-quad laws were never fitted on (80-100 mm heavy-lift outrunners): it reads
## the `heavy_coefficients` block. Nothing below `heavy_coefficients.min_diameter_mm` (60 mm) is touched.
func is_heavy(diameter_mm: float) -> bool:
	var lim := float(_heavy.get("min_diameter_mm", {}).get("value", 0.0))
	return lim > 0.0 and diameter_mm >= lim


## The KV span a size accepts when the builder types a KV that is not one of its listed options:
## Vector2(lo, hi), or ZERO for a size sold only in its listed KVs (every small size).
func kv_range(size: String) -> Vector2:
	var r: Variant = get_size(size).get("kv_range", null)
	if r is Array and (r as Array).size() == 2:
		return Vector2(float(r[0]), float(r[1]))
	return Vector2.ZERO


func pole_options(size: String) -> Array:
	var o: Variant = get_size(size).get("pole_options", null)
	if o is Array and not (o as Array).is_empty():
		return (o as Array).map(func(p): return int(p))
	return [12, 14]


## "9N12P" for the grid's counts; any other even pole count is spelled "<n>P" (the slot count is the
## winder's choice and the model only uses the poles).
static func config_for_poles(poles: int) -> String:
	return String(POLE_CONFIGS.get(poles, "%dP" % poles))


## Stator volume in cm3: pi/4 * D^2 * H (mm -> cm3).
static func stator_volume_cm3(diameter_mm: float, height_mm: float) -> float:
	return PI / 4.0 * diameter_mm * diameter_mm * height_mm / 1000.0


## Winding resistance (ohm) from stator volume and KV. The one place the law lives: the grid, and
## the shelf presets in data/parts/motors.json (M3), both read it.
func rm_for(volume_cm3: float, kv: float, diameter_mm: float = 0.0) -> float:
	return coefficient("rm_c", diameter_mm) / (pow(volume_cm3, 5.0 / 3.0) * kv * kv)


## No-load current (A) at `io_voltage_v` from stator volume and KV.
func io_for(volume_cm3: float, kv: float, io_voltage_v: float, diameter_mm: float = 0.0) -> float:
	return coefficient("io_k", diameter_mm) * volume_cm3 * (kv * io_voltage_v / 10000.0)


## Rm and Io for a stator that need not be on the grid (a shelf 2506, 2807, 1507...): the same
## laws, taken from the stator's own dimensions. est. like everything here.
func derive_stator(diameter_mm: float, height_mm: float, kv: float, io_voltage_v: float) -> Dictionary:
	if diameter_mm <= 0.0 or height_mm <= 0.0 or kv <= 0.0 or io_voltage_v <= 0.0:
		return {}
	var vol := stator_volume_cm3(diameter_mm, height_mm)
	return {
		"stator_volume_cm3": vol,
		"rm_ohm": rm_for(vol, kv, diameter_mm),
		"io_a": io_for(vol, kv, io_voltage_v, diameter_mm),
		"io_voltage_v": io_voltage_v,
		"basis": "est.",
	}


## The shaft diameters (mm) offered for a size; the first is the size's usual one.
func shaft_options(size: String) -> Array:
	return get_size(size).get("shaft_mm_options", [])


## The mount patterns offered for a size; the first is the size's usual one.
func mount_options(size: String) -> Array:
	return get_size(size).get("mount_options", [])


## The magnet grades on offer: [{grade, max_c, basis, note}].
func magnets() -> Array:
	return _magnets


## The highest working temperature (C) of a magnet grade; NAN for an unknown grade.
func magnet_max_c(grade: String) -> float:
	for m in _magnets:
		if String(m.get("grade", "")) == grade:
			return float(m.get("max_c", NAN))
	return NAN


## Grams a shaft of `shaft_mm` adds over the size's usual shaft (negative when thinner): steel,
## running the bell's height plus 8 mm. est. The usual shaft is already inside mass_base_g.
func shaft_mass_delta_g(size: String, shaft_mm: float) -> float:
	var opts := shaft_options(size)
	var s := get_size(size)
	if opts.is_empty() or s.is_empty() or shaft_mm <= 0.0:
		return 0.0
	var d0 := float(opts[0])
	var length_mm := float(s.stator_height_mm) * MotorMesh.bell_height_ratio({}) + 8.0
	var vol_cm3 := PI / 4.0 * (shaft_mm * shaft_mm - d0 * d0) * length_mm / 1000.0
	return coefficient("shaft_density_g_cm3") * vol_cm3


## Every derived figure for one grid point. Returns {} for a size not on the grid or a KV <= 0.
## All of rm/io/mass/limits carry basis "est." (the key `basis`). `poles` other than the size's
## usual count scales Io by (poles / usual)^io_pole_exponent (iron loss follows electrical
## frequency); 0 means the size's usual poles.
func derive(size: String, kv: float, poles: int = 0) -> Dictionary:
	var s := get_size(size)
	if s.is_empty() or kv <= 0.0:
		return {}
	var vol := stator_volume_cm3(float(s.stator_diameter_mm), float(s.stator_height_mm))
	var io_v := float(s.io_voltage_v)
	var dia := float(s.stator_diameter_mm)
	var rm := rm_for(vol, kv, dia)
	var usual_poles := int(s.poles)
	var p := poles if poles > 0 else usual_poles
	var io := io_for(vol, kv, io_v, dia) * pow(float(p) / float(usual_poles), coefficient("io_pole_exponent"))
	var mass := coefficient("mass_base_g", dia) + coefficient("mass_per_cm3_g", dia) * vol
	var loss_w := coefficient("loss_w_per_g23", dia) * pow(mass, 2.0 / 3.0)
	var i_max := sqrt(loss_w / rm)
	var cells := int(s.max_cells)
	return {
		"size": size,
		"kv": kv,
		"config": String(s.config) if p == usual_poles else config_for_poles(p),
		"poles": p,
		"stator_volume_cm3": vol,
		"kt": MotorModel.kt(kv),
		"rm_ohm": rm,
		"io_a": io,
		"io_voltage_v": io_v,
		"mass_g": mass,
		"copper_g": mass * coefficient("copper_mass_fraction"),
		"stator_g": mass * coefficient("stator_mass_fraction"),
		"bell_g": mass * coefficient("bell_mass_fraction"),
		"max_continuous_loss_w": loss_w,
		"max_current_a": i_max,
		"max_cells": cells,
		"max_power_w": i_max * cells * coefficient("nominal_cell_v"),
		"basis": "est.",
	}
