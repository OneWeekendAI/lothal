class_name RealTests
extends RefCounted
## Frame item 20, the back end: a record for each bench and flight test the builder does on the real aircraft, and its comparison
## with the figure Lothal predicts. A measurement NEVER replaces a prediction: nothing in the model reads a record, and every
## comparison shows both figures and the difference between them.
##
## A record (saved in the design file as "real_tests", a list, sparse):
##   {"id", "kind", "date" (YYYY-MM-DD), "conditions" (free text), "method", "inputs": {key: {"value", "unit"}},
##    "predicted_at_entry": {"value", "unit", "low", "high"}, "design_revision" (DesignFile.design_revision when saved)}
## `predicted_at_entry` is the prediction the test was taken against. When the design moves on, the record is "not comparable" and says
## both figures, so an old measurement is never quietly judged against a different frame.
##
## The agreement band is the MEASUREMENT's own uncertainty, worked from the resolution of the instruments the method names (a reading
## is good to half its step; a deflection is the difference of two readings, so it is good to one step), summed as a worst case. It
## is never a guessed tolerance. The prediction's own uncertainty is not in the band: where the prediction is a range (an arm whose weave
## direction is not given is worked both ways), agreement is the measured interval touching that range.

const KIND_TIP_STIFFNESS := "tip_stiffness"
const KIND_TAP_FREQUENCY := "tap_frequency"
const KIND_FRAME_MASS := "frame_mass"
const KIND_STATIC_THRUST := "static_thrust"
const KIND_HOVER_CURRENT := "hover_current"
const KIND_ORDER := [KIND_FRAME_MASS, KIND_TIP_STIFFNESS, KIND_TAP_FREQUENCY, KIND_STATIC_THRUST, KIND_HOVER_CURRENT]

const AGREES := "agrees"
const DISAGREES := "disagrees"
const NOT_COMPARABLE := "not comparable"

const GRAVITY_MPS2 := 9.80665
## Small-deflection beam law: past a tenth of the free length the straight-arm stiffness no longer describes the arm.
const LARGE_DEFLECTION_FRACTION := 0.1
## Two predictions are the same one when they agree to this relative amount (JSON keeps about fourteen digits).
const SAME_PREDICTION := 1.0e-9
## The Lothal tap-test analysis's stated agreement bound: tools/impact_analysis.py section 1, "THE BOUND: 20%, DERIVED FROM ITS OWN
## TERMS" (root fixity +-10 % the largest term). Its +-1.5 % peak-picking term is only one part of that bound and is NOT the band.
const TAP_TOOL_BAND := 0.20

## Mutation hook for the checks: "" in the app.
static var plant := ""

## Each kind: what it checks, its inputs (unit fixed), its methods (each naming the instrument whose step sets the band), and its guide.
const KINDS := {
	KIND_FRAME_MASS: {
		"title": "Frame mass on a scale", "where": "bench", "predicts": "Frame mass (no electronics, no screws beyond the frame's own)",
		"unit": "g",
		"inputs": [
			{"key": "mass", "label": "Frame mass", "unit": "g", "help": "The bare frame: plates, standoffs and the frame's own screws."},
			{"key": "scale_step", "label": "Scale step", "unit": "g", "help": "The smallest step the scale shows (1 g on a kitchen scale)."}],
		"methods": [{"id": "scale", "label": "Digital scale"}],
		"equipment": "A digital scale; its step is printed on it or is the last digit it shows.",
		"setup": ["Strip the frame to plates, standoffs and the frame's own screws.", "Zero the scale with nothing on it."],
		"read": ["Put the frame on the scale and read the mass once it settles."],
	},
	KIND_TIP_STIFFNESS: {
		"title": "Arm tip stiffness, hung mass", "where": "bench", "predicts": "Arm tip stiffness", "unit": "N/mm",
		"inputs": [
			{"key": "hang_mass", "label": "Hung mass", "unit": "g", "help": "The mass hung at the motor's centre, weighed on a scale."},
			{"key": "mass_step", "label": "Scale step", "unit": "g", "help": "The step of the scale the mass was weighed on."},
			{"key": "deflection", "label": "Tip drop", "unit": "mm", "help": "Tip reading loaded minus tip reading unloaded."},
			{"key": "deflection_step", "label": "Gauge step", "unit": "mm", "help": "The smallest marking of the ruler or dial gauge."}],
		"methods": [{"id": "dial_gauge", "label": "Dial gauge"}, {"id": "ruler", "label": "Steel rule"}],
		"equipment": "A known mass, a string loop, a clamp and a dial gauge or steel rule. A carbon arm is stiff: the guide works out how much mass this arm needs.",
		"setup": ["Clamp the body plates flat on the bench edge so one arm sticks out free.",
			"Hang nothing yet; set the gauge on the motor's centre and read it.", "Weigh the mass and hang it from the motor's centre."],
		"read": ["Read the gauge again once it is still. The tip drop is the difference of the two readings.",
			],
		"note": "The model holds the root rigidly, so a real clamp that gives a little reads less stiff than predicted.",
	},
	KIND_TAP_FREQUENCY: {
		"title": "Arm tap test, ring frequency", "where": "bench", "predicts": "First arm bending frequency", "unit": "Hz",
		"inputs": [
			{"key": "frequency", "label": "Ring frequency", "unit": "Hz", "help": "The first bending frequency the analysis names."},
			{"key": "frequency_step", "label": "Frequency step", "unit": "Hz", "help": "Spectrum app only: its frequency step (one over the recording length)."}],
		"methods": [{"id": "tap_tool", "label": "Lothal tap-test analysis"}, {"id": "spectrum", "label": "Spectrum app"}],
		"equipment": "The built frame with motors and props on, a phone or microphone, a pencil to tap with.",
		"setup": ["Hold the frame by its body, arms free, motors and props fitted.", "Record close to one arm."],
		"read": ["Tap the arm tip straight down and let it ring; repeat on every arm.",
			"Take the frequency the analysis names for the first bending mode, the one that shifts when the prop comes off."],
	},
	KIND_STATIC_THRUST: {
		"title": "Static thrust on a bench stand", "where": "bench", "predicts": "Full-throttle thrust of one motor and prop", "unit": "g",
		"inputs": [
			{"key": "thrust", "label": "Thrust", "unit": "g", "help": "Full throttle, steady reading."},
			{"key": "thrust_step", "label": "Stand step", "unit": "g", "help": "The step the thrust stand shows."},
			{"key": "pack_v", "label": "Pack at rest", "unit": "V", "help": "The pack's voltage just before the run, from a meter."}],
		"methods": [{"id": "thrust_stand", "label": "Thrust stand"}],
		"equipment": "A thrust stand with a load cell, the build's own pack and a voltmeter.",
		"setup": ["Fit one motor and prop to the stand, props on the right way.", "Read the pack at rest and write it down."],
		"read": ["Run to full throttle for a few seconds and read the steady thrust."],
	},
	KIND_HOVER_CURRENT: {
		"title": "Hover current in flight", "where": "flight", "predicts": "Pack current in a still-air hover", "unit": "A",
		"inputs": [
			{"key": "current", "label": "Hover current", "unit": "A", "help": "The steady current in a hover, from the OSD or the flight log."},
			{"key": "current_step", "label": "Reading step", "unit": "A", "help": "The step the current reading shows (0.1 A on most OSDs)."},
			{"key": "pack_v", "label": "Pack at rest", "unit": "V", "help": "The pack's voltage before take-off, from a meter."}],
		"methods": [{"id": "osd", "label": "OSD or flight log"}],
		"equipment": "The built drone with a current sensor, a voltmeter, and a calm day.",
		"setup": ["Read the pack at rest.", "Take off and hold a steady hover in still air."],
		"read": ["Read the current after it settles. The band covers the reading step only; a sensor's scale error is not in it."],
	},
}


static func kind_of(id: String) -> Dictionary:
	return KINDS.get(id, {})


## The prediction a record of `kind` checks, for `build`: {known, value, unit, low, high, reason, source}. `inputs` carry the conditions
## a prediction needs (the pack voltage of a thrust or hover test).
static func prediction(kind: String, build: Build, inputs: Dictionary = {}) -> Dictionary:
	var out := {"known": false, "value": NAN, "unit": str(kind_of(kind).get("unit", "")), "low": NAN, "high": NAN, "reason": "", "source": ""}
	if build == null:
		out["reason"] = "There is no build to predict from."
		return out
	match kind:
		KIND_FRAME_MASS:
			var g := build.frame_mass_g()
			if not (g > 0.0):
				out["reason"] = "The frame's mass is not known."
				return out
			_put(out, g, g, g)
			out["source"] = "The frame's mass as Lothal uses it: the maker's figure, or worked from the drawing and its material."
		KIND_TIP_STIFFNESS, KIND_TAP_FREQUENCY:
			var mode := FrameMode.for_frame(build.frame, build.arm_m, VibrationModel.tip_mass_kg_for(build))
			if not bool(mode.get("computed", false)):
				out["reason"] = "Lothal does not compute this arm: %s." % str(mode.get("reason", ""))
				return out
			var ratio := _weave_ratio(mode.get("beam", null))
			if kind == KIND_TIP_STIFFNESS:
				var k := float(mode["k_tip_n_per_m"]) / 1000.0
				if plant == "stiffness_in_n_per_m":
					k = float(mode["k_tip_n_per_m"])
				_put(out, k, k, k * ratio)
				out["source"] = "Lothal's arm model: the arm's section and material, root held rigidly (an upper bound on a real clamp)."
			else:
				var hz := float(mode["hz"])
				if plant == "tap_links_stiffness":
					hz = float(mode["k_tip_n_per_m"]) / 1000.0
				_put(out, hz, hz, hz * sqrt(ratio))
				out["source"] = "Lothal's arm model: first bending of the arm with its motor and prop at the tip, root held rigidly."
			if ratio > 1.0 + SAME_PREDICTION:
				out["source"] += " Weave direction not given: the range runs from 45 deg to the weave up to along it."
		KIND_STATIC_THRUST, KIND_HOVER_CURRENT:
			var v := _value(inputs, "pack_v")
			if not (v > 0.0):
				out["reason"] = "Needs the pack's resting voltage."
				return out
			if not build.is_flyable():
				out["reason"] = "Needs a complete build (motors, props, battery)."
				return out
			if kind == KIND_STATIC_THRUST:
				var rotors := build.thrust_rotor_equivalents()
				var n := build.thrust_at_throttle_n(1.0, v) / rotors if rotors > 0.0 else 0.0
				var g := n / GRAVITY_MPS2 * 1000.0
				if not (g > 0.0):
					out["reason"] = "The motor and prop give no thrust at this voltage."
					return out
				_put(out, g, g, g)
				out["source"] = "Lothal's motor and prop model at full throttle on this pack at %s V, the pack sagging under the load." % _num(v)
			else:
				var a := build.hover_current_a(build.hover_throttle(v), v)
				if not build.can_hover(v) or not (a > 0.0):
					out["reason"] = "The build cannot hover on this pack at %s V." % _num(v)
					return out
				_put(out, a, a, a)
				out["source"] = "Lothal's hover solve at %s V: the motors' current only, not the flight controller, camera or video." % _num(v)
		_:
			out["reason"] = "Unknown test."
			return out
	out["known"] = true
	return out


static func _put(out: Dictionary, value: float, low: float, high: float) -> void:
	out["value"] = value
	out["low"] = minf(low, high)
	out["high"] = maxf(low, high)


## Along-the-weave stiffness over the 45-degree figure the model rates an unknown-weave arm at; 1.0 when the weave is known.
static func _weave_ratio(beam: Variant) -> float:
	if not (beam is ArmBeam):
		return 1.0
	var b := beam as ArmBeam
	if b.weave_direction() != ArmBeam.DIR_UNKNOWN or b.materials == null:
		return 1.0
	var e45 := b.materials.modulus_at_angle_gpa(b.material_id, 45.0)
	var e0 := b.materials.modulus_at_angle_gpa(b.material_id, 0.0)
	return e0 / e45 if e45 > 0.0 and e0 > e45 else 1.0


static func _value(inputs: Dictionary, key: String) -> float:
	var e: Variant = inputs.get(key, null)
	if e is Dictionary and (e as Dictionary).has("value"):
		return float((e as Dictionary)["value"])
	return NAN


## The measured figure of a record and its band: {ok, value, unit, band, band_source, warnings}. A bad input is a warning and no
## figure, never a clamped one.
static func measured(record: Dictionary) -> Dictionary:
	var kind := str(record.get("kind", ""))
	var spec := kind_of(kind)
	var out := {"ok": false, "value": NAN, "unit": str(spec.get("unit", "")), "band": NAN, "band_source": "", "band_covers": "", "warnings": []}
	if spec.is_empty():
		out["warnings"].append("Unknown test.")
		return out
	var inputs: Dictionary = record.get("inputs", {}) if record.get("inputs", {}) is Dictionary else {}
	for inp in spec["inputs"]:
		var key := str(inp["key"])
		var e: Variant = inputs.get(key, null)
		if kind == KIND_TAP_FREQUENCY and key == "frequency_step" and str(record.get("method", "")) != "spectrum":
			continue
		if not (e is Dictionary):
			out["warnings"].append("%s is missing." % inp["label"])
			continue
		if str((e as Dictionary).get("unit", "")) != str(inp["unit"]) and plant != "units_unchecked":
			out["warnings"].append("%s is in %s; this test reads it in %s. It is not converted." % [inp["label"], str((e as Dictionary).get("unit", "")), inp["unit"]])
			continue
		var x := float((e as Dictionary).get("value", NAN))
		if not is_finite(x) or x <= 0.0:
			out["warnings"].append("%s must be a number above zero." % inp["label"])
	if not (out["warnings"] as Array).is_empty():
		return out
	var value := NAN
	var band := NAN
	var source := ""
	match kind:
		KIND_FRAME_MASS:
			var m := _value(inputs, "mass")
			var s := _value(inputs, "scale_step")
			value = m
			band = (s / 2.0) / m
			source = "One scale reading, good to half its %s g step." % _num(s)
		KIND_TIP_STIFFNESS:
			var m := _value(inputs, "hang_mass")
			var sm := _value(inputs, "mass_step")
			var d := _value(inputs, "deflection")
			var sd := _value(inputs, "deflection_step")
			if plant == "deflection_as_m":
				d *= 1000.0
			value = (m / 1000.0) * GRAVITY_MPS2 / d
			band = (sm / 2.0) / m + sd / d
			if plant == "band_from_nowhere":
				band = 0.10
			source = "Mass good to half its %s g step; the tip drop is two gauge readings, so good to one %s mm step." % [_num(sm), _num(sd)]
		KIND_TAP_FREQUENCY:
			value = _value(inputs, "frequency")
			if str(record.get("method", "")) == "spectrum":
				var st := _value(inputs, "frequency_step")
				band = (st / 2.0) / value
				source = "A spectrum app's peak, good to half its %s Hz step." % _num(st)
			else:
				band = TAP_TOOL_BAND
				if plant == "tap_band_peak_term":
					band = 0.015
				source = "Lothal's tap-test analysis states its own agreement bound as 20 % (its section 1, the bound): the clamp's root fixity alone is ±10 %, and reading the peak is only ±1.5 % of it."
		KIND_STATIC_THRUST:
			var t := _value(inputs, "thrust")
			var st := _value(inputs, "thrust_step")
			value = t
			band = (st / 2.0) / t
			source = "One thrust stand reading, good to half its %s g step." % _num(st)
		KIND_HOVER_CURRENT:
			var a := _value(inputs, "current")
			var st := _value(inputs, "current_step")
			value = a
			band = (st / 2.0) / a
			source = "One current reading, good to half its %s A step; the sensor's own scale error is not known, so not in the band." % _num(st)
	out["ok"] = true
	out["value"] = value
	out["band"] = band
	out["band_source"] = source
	out["band_covers"] = band_covers(kind, str(record.get("method", "")))
	return out


## What the band covers and what it does not, said on screen beside it. The band is the instruments' resolution (or, for the tap-test
## analysis, its own stated bound); calibration and mounting are not in it, and no figure is guessed for them.
static func band_covers(kind: String, method: String) -> String:
	if plant == "covers_unsaid":
		return ""
	match kind:
		KIND_FRAME_MASS:
			return "It covers the scale's step only, not the scale's calibration."
		KIND_TIP_STIFFNESS:
			return "It covers the scale's and the gauge's steps only. It does not cover the scale's calibration, how the gauge is mounted (square to the arm, on the motor's centre), or where the mass hangs."
		KIND_TAP_FREQUENCY:
			if method == "spectrum":
				return "It covers the spectrum's frequency step only, not how the frame is held or which peak is taken."
			return "It is the analysis's own stated bound; nothing is added to it."
		KIND_STATIC_THRUST:
			return "It covers the stand's step only, not the load cell's calibration or how the motor is mounted."
		KIND_HOVER_CURRENT:
			return "It covers the reading step only, not the current sensor's calibration."
	return ""


## A record checked against `build`: {verdict, predicted (prediction), measured, diff (fraction of the predicted figure), band, text,
## warnings, then (the prediction at entry when the design has moved since)}.
static func compare(record: Dictionary, build: Build, revision := "") -> Dictionary:
	var kind := str(record.get("kind", ""))
	var inputs: Dictionary = record.get("inputs", {}) if record.get("inputs", {}) is Dictionary else {}
	var pred := prediction(kind, build, inputs)
	var meas := measured(record)
	var out := {"verdict": NOT_COMPARABLE, "predicted": pred, "measured": meas, "diff": NAN, "off_by": NAN, "band": float(meas["band"]), "text": "",
		"warnings": (meas["warnings"] as Array).duplicate(), "then": {}}
	if not bool(meas["ok"]):
		out["text"] = "Not comparable: " + " ".join(PackedStringArray(out["warnings"]))
		return out
	if not bool(pred["known"]):
		out["text"] = "Not comparable: " + str(pred["reason"])
		return out
	var p := float(pred["value"])
	var m := float(meas["value"])
	out["diff"] = (m - p) / p
	var then: Variant = record.get("predicted_at_entry", {})
	if not (then is Dictionary and (then as Dictionary).has("value")) and plant != "unstamped_judged":
		out["text"] = "Not comparable: no prediction. Lothal had none for this design when the test was saved; it predicts %s %s now." % [
			_num(p), pred["unit"]]
		return out
	if then is Dictionary and (then as Dictionary).has("value") and plant != "design_change_ignored":
		var t := then as Dictionary
		var tv := float(t["value"])
		var moved := not _same(tv, p)
		if plant != "stale_value_only":
			moved = moved or not _same(float(t.get("low", tv)), float(pred["low"])) or not _same(float(t.get("high", tv)), float(pred["high"]))
		var rev_then := str(record.get("design_revision", ""))
		var edited := revision != "" and rev_then != "" and rev_then != revision and plant != "revision_ignored"
		if moved or edited:
			out["then"] = t.duplicate()
			out["text"] = "Not comparable: prediction changed since this test. Predicted then %s, now %s.%s" % [
				_range_text(t, str(pred["unit"])), _range_text(pred, str(pred["unit"])),
				"" if moved else " The design was edited since, so the same figure may not be the same arm."]
			return out
	var hint := unit_hint(m, p, str(pred["unit"]))
	if hint != "":
		out["warnings"].append(hint)
	if kind == KIND_TIP_STIFFNESS:
		var arm_mm := _free_length_mm(build)
		var d := _value(inputs, "deflection")
		if arm_mm > 0.0 and d > LARGE_DEFLECTION_FRACTION * arm_mm:
			out["warnings"].append("The tip dropped more than a tenth of the arm's free length; the straight-arm law does not hold that far.")
	var b := float(meas["band"])
	if b >= 1.0 and plant != "coarse_gauge_judged":
		out["text"] = "Not comparable: the measurement is only good to ±%s %%, so it cannot tell this from zero. %s" % [_num(b * 100.0),
			"Hang more mass or use a finer gauge." if kind == KIND_TIP_STIFFNESS else "Use a finer instrument."]
		if hint != "":
			out["text"] += " " + hint
		return out
	var lo := m * (1.0 - b)
	var hi := m * (1.0 + b)
	var touches := hi >= float(pred["low"]) and lo <= float(pred["high"])
	if plant == "verdict_ignores_band":
		touches = absf(m - p) <= 1.0e-12 * p
	out["verdict"] = AGREES if touches else DISAGREES
	# How far it misses, from the NEARER end of the predicted range: inside the range is no miss at all.
	var lo_p := float(pred["low"])
	var hi_p := float(pred["high"])
	var end := hi_p if m > hi_p else lo_p
	if plant == "off_by_from_point":
		end = p
	out["off_by"] = 0.0 if (m >= lo_p and m <= hi_p) else (m - end) / end
	var side := "above" if m > end else "below"
	if touches:
		out["text"] = "Agrees: measured %s %s against %s %s predicted (%s), inside the measurement's ±%s %%." % [
			_num(m), pred["unit"], _num(p), pred["unit"], pct_text(float(out["diff"])), _num(b * 100.0)]
	else:
		var ranged := hi_p > lo_p * (1.0 + SAME_PREDICTION)
		out["text"] = "Disagrees by %s %%: measured %s %s is %s the %s %s %s; the measurement is good to ±%s %%." % [
			_num(absf(float(out["off_by"])) * 100.0), _num(m), pred["unit"], side, _num(end), pred["unit"],
			("predicted at the range's " + ("top" if end == hi_p else "bottom")) if ranged else "predicted", _num(b * 100.0)]
	if hint != "":
		out["text"] += " " + hint
	return out


## A measured figure a thousand times off the prediction (or more) was most likely written in the wrong unit: 0.118 typed into a
## gram field for a 110 g frame. A hint only, worded as a question; the figure is NEVER converted.
const UNIT_SLIP_RATIO := 500.0
const BIGGER_UNIT := {"g": "kg", "mm": "m", "Hz": "kHz", "A": "kA"}
const SMALLER_UNIT := {"g": "mg", "mm": "um", "Hz": "mHz", "A": "mA", "N/mm": "N/m"}


static func unit_hint(measured_value: float, predicted_value: float, unit: String) -> String:
	if plant == "no_unit_hint" or not (measured_value > 0.0) or not (predicted_value > 0.0):
		return ""
	var r := measured_value / predicted_value
	var u := ""
	var how := ""
	if r <= 1.0 / UNIT_SLIP_RATIO:
		u = str(BIGGER_UNIT.get(unit, ""))
		how = "about %s times smaller" % _num(roundf(1.0 / r))
	elif r >= UNIT_SLIP_RATIO:
		u = str(SMALLER_UNIT.get(unit, ""))
		how = "about %s times larger" % _num(roundf(r))
	else:
		return ""
	var ask := ("Was it written in %s, not %s?" % [u, unit]) if u != "" else "Is a reading in the wrong unit?"
	return "This is %s than predicted. %s Lothal does not convert it." % [how, ask]


static func _same(a: float, b: float) -> bool:
	return absf(a - b) <= SAME_PREDICTION * maxf(absf(b), 1.0e-12)


## "46.4 N/mm", or "46.4 to 66.3 N/mm" for a range.
static func _range_text(p: Dictionary, unit: String) -> String:
	var lo := float(p.get("low", p["value"]))
	var hi := float(p.get("high", p["value"]))
	if hi > lo * (1.0 + SAME_PREDICTION):
		return "%s to %s %s" % [_num(lo), _num(hi), unit]
	return "%s %s" % [_num(float(p["value"])), unit]


## The tip stiffness guide's own figure: the mass to hang so the drop is ten gauge steps (the drop then good to 10 %), worked at the
## STIFFEST predicted arm so it holds over the whole range. NAN when the arm is not computed.
const GUIDE_STEPS := 10.0


static func hang_needed_g(build: Build, gauge_step_mm: float) -> float:
	var p := prediction(KIND_TIP_STIFFNESS, build)
	if not bool(p["known"]) or not (gauge_step_mm > 0.0):
		return NAN
	return GUIDE_STEPS * gauge_step_mm * float(p["high"]) / GRAVITY_MPS2 * 1000.0


static func _free_length_mm(build: Build) -> float:
	var mode := FrameMode.for_frame(build.frame, build.arm_m, VibrationModel.tip_mass_kg_for(build))
	return float(mode.get("free_length_m", 0.0)) * 1000.0


## A signed difference as the screen shows it: "+3.2 %", "−5.0 %".
static func pct_text(frac: float) -> String:
	if not is_finite(frac):
		return "—"
	return ("+" if frac >= 0.0 else "−") + _num(absf(frac) * 100.0) + " %"


## Three significant figures, no trailing zeros past them.
static func _num(x: float) -> String:
	if not is_finite(x):
		return "—"
	var a := absf(x)
	var dp := 0
	if a < 1.0:
		dp = 3
	elif a < 10.0:
		dp = 2
	elif a < 100.0:
		dp = 1
	var t := String.num(x, dp)
	if t.contains("."):
		t = t.rstrip("0").rstrip(".")
	return t


## A new record of `kind`, with the prediction it is taken against stamped in. `inputs` is {key: number} in the kind's own units.
static func make(kind: String, date: String, conditions: String, method: String, inputs: Dictionary, build: Build, id := "", revision := "") -> Dictionary:
	var spec := kind_of(kind)
	var ins := {}
	for inp in spec.get("inputs", []):
		var key := str(inp["key"])
		if inputs.has(key):
			ins[key] = {"value": float(inputs[key]), "unit": str(inp["unit"])}
	var rec := {"id": id if id != "" else "%s-%d" % [kind, Time.get_ticks_usec()], "kind": kind, "date": date, "conditions": conditions,
		"method": method, "inputs": ins}
	if revision != "":
		rec["design_revision"] = revision
	var pred := prediction(kind, build, ins)
	if bool(pred["known"]):
		rec["predicted_at_entry"] = {"value": pred["value"], "unit": pred["unit"], "low": pred["low"], "high": pred["high"]}
	return rec


## A saved record made clean: unknown kinds and malformed entries are dropped (returns {}); units are kept as written so a wrong one is
## warned about, never converted.
static func normalise_record(raw: Variant) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var r := raw as Dictionary
	var kind := str(r.get("kind", ""))
	if not KINDS.has(kind):
		return {}
	var ins := {}
	if r.get("inputs", {}) is Dictionary:
		for k in (r["inputs"] as Dictionary):
			var e: Variant = r["inputs"][k]
			if e is Dictionary and (e as Dictionary).has("value"):
				ins[str(k)] = {"value": float(e["value"]), "unit": str((e as Dictionary).get("unit", ""))}
	var out := {"id": str(r.get("id", "")), "kind": kind, "date": str(r.get("date", "")), "conditions": str(r.get("conditions", "")),
		"method": str(r.get("method", "")), "inputs": ins}
	if str(r.get("design_revision", "")) != "":
		out["design_revision"] = str(r["design_revision"])
	var then: Variant = r.get("predicted_at_entry", null)
	if then is Dictionary and (then as Dictionary).has("value"):
		out["predicted_at_entry"] = {"value": float(then["value"]), "unit": str((then as Dictionary).get("unit", "")),
			"low": float((then as Dictionary).get("low", then["value"])), "high": float((then as Dictionary).get("high", then["value"]))}
	return out


static func normalise_list(raw: Variant) -> Array:
	var out: Array = []
	if raw is Array:
		for r in raw:
			var c := normalise_record(r)
			if not c.is_empty():
				out.append(c)
	return out


## "YYYY-MM-DD" is the only date the form takes.
static func valid_date(s: String) -> bool:
	var re := RegEx.new()
	re.compile("^\\d{4}-(0[1-9]|1[0-2])-(0[1-9]|[12]\\d|3[01])$")
	return re.search(s) != null
