class_name PackBench
extends RefCounted
## The bench behind the pack designer: pure, headless time series on BatteryModel and its
## display-only thermal step. Every figure is ideal / datasheet. Cooling is PackRatingCheck's still-air figure over the
## pack's outer surface, shared evenly between its cells.
##
## THERMAL IS DISPLAY-ONLY. cell_temp_c is computed beside the electrical run and never read back
## into resistance or voltage (tests rerun with the heat switched off and compare v_live exactly).
##
## RECHARGE is a standard CC/CV profile. During constant current the terminal voltage is the
## resting voltage plus I x (pack R + a charge polarisation term); when it reaches the chemistry's
## maximum the charger holds that voltage and the current tapers until it falls under C/20. The
## polarisation term (CHARGE_POLARISATION_OHM_AH_PER_CELL / capacity) is an ideal guess, labelled
## as one: it is what puts the CC/CV hand-over below 100 % the way real chargers do.

const AMBIENT_C := 25.0
const TAPER_END_C := 1.0 / 20.0
const MAX_STEPS := 400000
## battery.rs COOLING_W_PER_K_PER_G, its step's own per-gram figure; a test holds the two together.
const STEP_W_PER_K_PER_G := 0.002
## Room above the limit (or the peak) on the temperature chart.
const TEMP_AXIS_MARGIN_C := 5.0

## Ohm x Ah per cell; a guess, not a measurement.
const CHARGE_POLARISATION_OHM_AH_PER_CELL := 0.04


## Constant-current discharge from full to the voltage floor (or empty).
static func discharge(design: PackDesign, current_a: float, dt_s: float = 1.0) -> Dictionary:
	return _run_discharge(design, current_a, dt_s, true)


static func _run_discharge(design: PackDesign, current_a: float, dt_s: float, thermal: bool) -> Dictionary:
	var f := design.derive()
	var lay := _layout(design, f)
	var chem := design.chemistry()
	var pack := BatteryModel.create(float(f.nominal_v), float(f.internal_r_ohm), float(f.mah),
		int(lay.s), chem)
	var floor_v := design.empty_cell_v()
	var t := PackedFloat64Array()
	var v_live := PackedFloat64Array()
	var v_rest := PackedFloat64Array()
	var temp := PackedFloat64Array()
	var used := PackedFloat64Array()
	var temp_c := AMBIENT_C
	var clock := 0.0
	var wh := 0.0
	var sag := 0.0
	var stopped := "empty"
	var cell_a := current_a / float(lay.p)
	var dims: Vector3 = f.dims_mm
	var ha_cell := PackRatingCheck.cooling_w_per_k(PackRatingCheck.outer_area_m2(
		{"length_mm": dims.x, "width_mm": dims.y, "height_mm": dims.z})) / float(int(lay.s) * int(lay.p))
	var steps := 0
	while steps < MAX_STEPS:
		steps += 1
		var rest := pack.resting_voltage_v()
		var live := pack.voltage_live(current_a)
		t.append(clock)
		v_rest.append(rest)
		v_live.append(live)
		temp.append(temp_c)
		# The last step can overshoot the capacity by up to one step's charge; the chart never shows that.
		used.append(minf(pack.used_mah, float(f.mah)))
		sag = maxf(sag, rest - live)
		if live / float(lay.s) <= floor_v:
			stopped = "cutoff"
			break
		if pack.used_mah >= pack.capacity_mah:
			break
		wh += live * current_a * dt_s / 3600.0
		pack.drain(current_a, dt_s)
		if thermal:
			temp_c = cell_step(temp_c, cell_a, float(lay.r_cell), float(lay.m_cell), ha_cell, dt_s)
		else:
			temp_c = AMBIENT_C
		clock += dt_s
	return {
		"t": t, "v_live": v_live, "v_rest": v_rest, "cell_temp_c": temp, "used_mah": used,
		"run_time_s": clock, "wh_delivered": wh, "peak_sag_v": sag, "stopped_by": stopped,
		"current_a": current_a,
		# A7: the voltage one series cell sits at under the load, at the start of the run.
		"cell_v_load": (v_live[0] / float(lay.s)) if v_live.size() > 0 else 0.0,
	}


## The Rust step cools a cell by its own per-gram figure. To cool it by `ha_w_per_k` instead, without touching the physics
## library, give it the mass that has that conductance and scale the time by the same ratio: the sum is then exactly
## (I^2 R - hA dT) / (m cp) * dt for the real mass.
## A pack with no sizes has no surface and so does not cool; one with no mass does not warm.
static func cell_step(temp_c: float, amps: float, r_cell: float, mass_g: float, ha_w_per_k: float, dt_s: float) -> float:
	if not mass_g > 0.0:
		return temp_c
	var as_if_g := maxf(ha_w_per_k / STEP_W_PER_K_PER_G, mass_g * 1e-9)
	return BatteryModel.cell_temp_step(temp_c, amps, r_cell, as_if_g, dt_s * as_if_g / mass_g)


## The pack chart's two runs, as the designer draws them: the step is sized so a run is about 600 points.
static func discharge_chart(design: PackDesign, current_a: float) -> Dictionary:
	var est_s := float(design.derive().get("mah", 1000.0)) / 1000.0 / maxf(current_a, 0.1) * 3600.0
	return discharge(design, current_a, maxf(1.0, ceilf(est_s / 600.0)))


## `used_mah` is the charge taken out; a full pack (0) is charted from empty.
static func recharge_chart(design: PackDesign, used_mah: float, c_rate: float) -> Dictionary:
	var mah := float(design.derive().get("mah", 1000.0))
	var est_s := mah / 1000.0 / maxf(c_rate, 0.1) * 3600.0 * 1.4
	return recharge(design, used_mah if used_mah > 0.0 else mah, c_rate, maxf(1.0, ceilf(est_s / 600.0)))


## CC to the chemistry's maximum cell voltage, then CV until the current falls under C/20.
## `from_used_mah` is the charge already taken out of the pack; 0 means already full.
static func recharge(design: PackDesign, from_used_mah: float, c_rate: float, dt_s: float = 1.0) -> Dictionary:
	var f := design.derive()
	var lay := _layout(design, f)
	var chem := design.chemistry()
	var cap_mah := float(f.mah)
	var ah := cap_mah / 1000.0
	var r_total := float(f.internal_r_ohm) + float(lay.s) * CHARGE_POLARISATION_OHM_AH_PER_CELL / maxf(ah, 1e-9)
	var v_max := float(lay.s) * design.full_cell_v()
	var i_cc := c_rate * ah
	var i_end := ah * TAPER_END_C
	var pack := BatteryModel.create(float(f.nominal_v), float(f.internal_r_ohm), cap_mah, int(lay.s), chem)
	pack.used_mah = clampf(from_used_mah, 0.0, cap_mah)
	var t := PackedFloat64Array()
	var v := PackedFloat64Array()
	var i := PackedFloat64Array()
	var clock := 0.0
	var cv_start := 0.0
	var in_cv := false
	if pack.used_mah <= 0.0 or i_cc <= 0.0:
		return {"t": t, "v": v, "i": i, "time_to_full_s": 0.0, "cv_start_s": 0.0}
	var steps := 0
	while steps < MAX_STEPS:
		steps += 1
		var rest := pack.resting_voltage_v()
		var cur := i_cc
		var volts := rest + cur * r_total
		if not in_cv and volts >= v_max:
			in_cv = true
			cv_start = clock
		if in_cv:
			volts = v_max
			cur = minf(i_cc, maxf(v_max - rest, 0.0) / r_total)
		t.append(clock)
		v.append(volts)
		i.append(cur)
		if in_cv and cur < i_end:
			break
		if pack.used_mah <= 0.0:
			break
		pack.used_mah = maxf(pack.used_mah - cur * dt_s / 3.6, 0.0)
		clock += dt_s
	return {"t": t, "v": v, "i": i, "time_to_full_s": clock, "cv_start_s": cv_start}


## The aircraft the Discharge run loads the pack with: `build` as it is when `motor_id` is "" (this
## drone's own motors), else the same aircraft with that catalog motor fitted instead (the real
## fit, k_t and DC law included). With no drone at all, the reference build wears the motor. Null
## when there is neither a drone nor a motor, or the motor is not in the catalog.
static func build_with_motor(catalog: PartsCatalog, build: Build, motor_id: String) -> Build:
	if motor_id == "":
		return build
	if catalog.get_part(motor_id).is_empty():
		return build
	var base: Build = build if build != null else ReferenceBuild.build()
	var ids := {}
	for category in Build.OPTIONAL_COMPONENTS:
		ids[category] = str((base.components[category] as Dictionary)["part_id"]) \
			if base.components.has(category) else ""
	var twin := Build.from_ids(catalog, str(base.frame["part_id"]), motor_id,
		str(base.propeller["part_id"]), str(base.battery["part_id"]), str(base.esc["part_id"]),
		str(base.fc["part_id"]), ids, base.air, str(base.guard.get("part_id", "")) if not base.guard.is_empty() else "",
		base.harness.overrides(), str(base.mount.get("part_id", "")) if not base.mount.is_empty() else "")
	twin.set_frame_edit(base.frame_edit())
	twin.set_assembly(base.assembly)
	twin.set_printing(base.printing)
	return twin


static func this_drone_current_a(build: Build) -> float:
	return build.average_flight_current_a()


static func peak_drone_current_a(build: Build) -> float:
	return build.fresh_draw_at_a(build.max_throttle_fraction())


## Plain words for each limit the run crossed. `build` adds the drone's peak-current check;
## `charge_c` (NAN to skip) the charge-rate check.
static func warnings(design: PackDesign, run: Dictionary, build: Build = null,
		charge_c: float = NAN) -> Array[String]:
	var out: Array[String] = []
	var f := design.derive()
	var chem := design.chemistry()
	var mah := float(f.mah)
	var cur := float(run.get("current_a", 0.0))

	if String(run.get("stopped_by", "")) == "cutoff":
		var used: PackedFloat64Array = run.used_mah
		if used.size() > 0 and used[used.size() - 1] < Build.USABLE_CAPACITY_FRACTION * mah:
			out.append("A cell fell below its minimum voltage (%.1f V) after only %.0f%% of the pack was used. The pack cannot hold this load." % [
				design.empty_cell_v(),
				100.0 * used[used.size() - 1] / maxf(mah, 1e-9)])
	if cur > float(f.cont_a) and float(f.cont_a) > 0.0:
		out.append("The load is %.0f A, over the pack's continuous rating of %.0f A." % [cur, float(f.cont_a)])
	var temps: PackedFloat64Array = run.get("cell_temp_c", PackedFloat64Array())
	var peak_t := -1e30
	for x in temps:
		peak_t = maxf(peak_t, x)
	if peak_t > BatteryModel.max_temp_c(chem):
		out.append("Cell temperature reaches %.0f C, over the %.0f C limit for %s." % [
			peak_t, BatteryModel.max_temp_c(chem), chem])
	if not is_nan(charge_c) and charge_c > BatteryModel.max_charge_c(chem):
		out.append("A charge rate of %.1fC is over the %.1fC maximum for %s." % [
			charge_c, BatteryModel.max_charge_c(chem), chem])
	# The pack's own pigtail and plug, against the load the pack carries. Ratings are CONTINUOUS, so
	# they are read against the sustained draw (the drone's average flight current, or the steady
	# load of the run), as HarnessChecks does; the punch-out peak is quoted, never the limit.
	var lead_a := cur
	if build != null:
		lead_a = this_drone_current_a(build)
	var rating := WireGauge.ampacity_a(design.lead_awg)
	if not design.is_legacy() and lead_a > rating:
		out.append("The pigtail is %d AWG, rated %.0f A, and carries %.0f A. Use a thicker wire or the lead will run hot and sag." % [
			design.lead_awg, rating, lead_a])
	var plug := design.connector_continuous_a()
	# A custom plug nobody rated cannot be checked: said outright, never passed over in silence.
	if plug <= 0.0 and design.connector_family == PackDesign.CUSTOM_PLUG:
		out.append("The custom plug's current rating is not set, so it cannot be checked. Type it in Plug rating.")
	elif plug > 0.0 and lead_a > plug:
		out.append("The %s connector is rated %.0f A continuous and carries %.0f A. Use a larger connector." % [
			design.connector_family, plug, lead_a])
	if build != null:
		var peak := peak_drone_current_a(build)
		if peak > float(f.burst_a) and float(f.burst_a) > 0.0:
			out.append("This drone can draw a peak of %.0f A, more than the pack's burst rating of %.0f A." % [
				peak, float(f.burst_a)])
	return out


## The chart's voltage range: the pack's own empty and full resting voltage, rounded outward to
## whole volts so the lines never touch the frame (and so a Vector2's float32 cannot clip them).
static func voltage_axis(design: PackDesign) -> Vector2:
	var f := design.derive()
	return Vector2(floorf(float(f.empty_v)), ceilf(float(f.full_v)))


## The cell-temperature chart's range: from just under ambient to the chemistry's limit or the run's
## peak, whichever is higher, plus a margin, rounded up to whole tens so the limit never sits on
## the frame.
static func temp_axis(design: PackDesign, run: Dictionary) -> Vector2:
	var peak_t := AMBIENT_C
	for x in run.get("cell_temp_c", PackedFloat64Array()):
		peak_t = maxf(peak_t, x)
	var top := maxf(BatteryModel.max_temp_c(design.chemistry()), peak_t) + TEMP_AXIS_MARGIN_C
	return Vector2(20.0, ceilf(top / 10.0) * 10.0)


## Series count, parallel count and per-cell figures for the thermal step. A legacy pack has no
## cell data of its own, so it is one string of series cells sharing its typed mass and resistance.
static func _layout(design: PackDesign, f: Dictionary) -> Dictionary:
	if design.is_legacy():
		var s := maxi(int(design.legacy_specs.get("cells", 1)), 1)
		return {"s": s, "p": 1, "r_cell": float(f.internal_r_ohm) / float(s),
			"m_cell": float(f.mass_g) / float(s)}
	var s2 := design.series_count()
	var p2 := design.parallel_count()
	var cs: Dictionary = design.cell.get("specs", {})
	return {"s": s2, "p": p2, "r_cell": float(cs.get("r_mohm", 0.0)) / 1000.0,
		"m_cell": float(cs.get("mass_g", 0.0))}
