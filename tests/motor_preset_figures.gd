class_name MotorPresetFigures
extends RefCounted
## The flight figures of every shelf motor, computed live, for the Motor Designer M3/M4 guard
## (tests/test_motor_presets.gd compares them with tests/fixtures/motor_preset_figures.json, which
## was snapshotted BEFORE the presets gained Rm/Io and before the drone read the new motor model).
##
## Two sets: (1) each of the 16 shelf motors on the reference airframe with its own thrust-test
## prop and a pack of the same cell count as its test voltage; (2) every drone-class seed build.

## RE-PINNED 2026-12-05 (frame audit, #3): class/heavy_lift_x4 only; the frame fell 9300 -> 7120 g (the research margin is not frame), so auw_g 22432.3 -> 20252.3 g; the other figures follow from that mass alone.
## RE-PINNED 2026-11-11 (SR9 mapper class change, commits 477e2dc, 9bbea87): class/mapper only. The class now flies motor_2807_1300kv on a 4S2P 10Ah 580 g pack
## at c_rating 5, so AUW 1145.9 -> 1261.9 g, T:W 2.07 -> 4.59, hover 0.652 -> 0.329, flight 67.8 -> 33.0 min, top speed 97.8 -> 127.1 km/h. Every other entry unmoved.
## RE-PINNED at SR1.3 (2026-11-10): top_speed_kmh for class/tiny_whoop (111.646 -> 111.209) and motor/motor_2807_1300kv
## (118.173 -> 116.642) only. Both are thrust-limited builds (the tiny whoop's reachable T:W is 1.2), so the new top speed,
## trimmed at the real lean with directional drag, is lower than the old fixed-45-degree figure. Every other figure unmoved.
## RE-PINNED 2026-12-04 (blade-torque, bemt.rs TURBULENT_RE): class/heavy_lift_x4, class/heavy_lift_x8, motor/motor_hobbywing_x8g2_kv100 and
## motor/motor_u12ii_kv120 only (the four builds on a 30 inch prop); auw_g unmoved. Their prop torque fell ~28 percent, so the same pack flies longer
## and cooler: flight_time_min 14.789 -> 20.822, 12.421 -> 17.054, 2.096 -> 2.645, 2.569 -> 3.714; hover_throttle 0.634 -> 0.615, 0.501 -> 0.491,
## 0.778 -> 0.764, 0.755 -> 0.744; thrust_to_weight 2.334 -> 2.505, 3.763 -> 3.957, 1.677 -> 1.730, 1.794 -> 1.833; top_speed_kmh +2.1, +1.5, +0.9, +0.4 km/h.
## RE-PINNED 2026-12-30 (battery item 2a): LiPo and LiPo HV pack resistance is now 8.8 mOhm x Ah / capacity (LipoResistance), so hover
## throttle, flight time and top speed move on every build with such a pack. class/mapper NOT re-pinned: it was already failing before item 2a.
const FIXTURE := "res://tests/fixtures/motor_preset_figures.json"
## RE-PINNED at F10 (2026-12-09): top_speed_kmh every row (full throttle with the lean free, props unloading the motors,
## ESC path and avionics in the balance; 5" 108.4 -> 145.3). flight_time_min moved on the classes whose body drag is now
## their own projected area rather than the 5"'s scaled by arm (toothpick -33%, cinewhoop_3 -11%, seven_lr +16%,
## heavy_lift_x4 +13%; reference 5" unmoved) and on the motor rows within +-6%. auw_g, hover_throttle, thrust_to_weight unmoved.
## RE-PINNED at F10 (2026-12-10): flight_time_min only, all 32 rows (13 classes, 19 motors); the forward-flight current reads the loaded motor's duty and props fly
## airspeed-unloaded torque, so ceiling (full-throttle) segments draw more and the rest less. Biggest: motor/mapper_motor_2008 10.057 -> 8.210 (-18.4 %), tiny_whoop
## 2.330 -> 2.225, toothpick 3.105 -> 2.982, motor_1103_8000kv 5.812 -> 5.672, mapper 32.060 -> 31.606; the rest within +-1.4 %. Every other field bit-identical.
## RE-PINNED 2026-12-31 (battery items 3 and 4), flight_time_min only, where a leg of the flight profile is one the pack
## cannot fly (FlightLegs) and is now left out: class/tiny_whoop, class/mapper (its top speed was already off and is left),
## class/x_class, motor/motor_1103_8000kv, motor/motor_hobbywing_x8g2_kv100.
const FIELDS := ["auw_g", "thrust_to_weight", "hover_throttle", "flight_time_min", "top_speed_kmh"]


static func _figures(b: Build) -> Dictionary:
	return {
		"auw_g": b.all_up_weight_g(),
		"thrust_to_weight": b.thrust_to_weight(),
		"hover_throttle": b.hover_throttle(),
		"flight_time_min": b.flight_time_min(),
		"top_speed_kmh": b.top_speed_kmh(),
	}


static func snapshot() -> Dictionary:
	var catalog := PartsCatalog.load_default()
	var out := {}
	for raw in JsonStore.read_document("res://data/parts/motors.json").get("parts", []):
		var mid := String(raw["part_id"])
		var m: Dictionary = catalog.get_part(mid)
		var b := Build.from_ids(catalog, ReferenceBuild.FRAME_ID, mid,
			String(m["thrust_test"]["prop_id"]), ReferenceBuild.BATTERY_ID)
		out["motor/" + mid] = _figures(b)
	for cid in DroneClass.ids():
		var p := DroneClass.parts_for(cid)
		if p.is_empty():
			continue
		var b2 := Build.from_ids(catalog, String(p["frame"]), String(p["motor"]),
			String(p["propeller"]), String(p["battery"]), String(p["esc"]), String(p["flight_controller"]))
		out["class/" + cid] = _figures(b2)
	return out
