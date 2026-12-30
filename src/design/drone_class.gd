class_name DroneClass
extends RefCounted
## The drone classes a new project can start from, and the catalog parts each one seeds.
##
## Two kinds of number live here and they must never be confused:
##
## - **Typical figures** (prop size, wheelbase, battery, all-up weight, use) are what a class
##   usually looks like in the hobby. They are DISPLAY TEXT ONLY, always labelled "typical, estimated" (no source backs
##   them), and nothing reads them as physics. Each weight band holds its own stock build
##   (tests/test_class_picker.gd). The aircraft the builder gets is weighed by `Build`, and may
##   sit outside its class's typical range. The gap is shown, not hidden.
## - **Seed parts** are catalog ids, the closest sourced preset to each class. Every class has
##   one. Where the catalog had no honest part, a class-typical one was added to data/parts with
##   its own "source" (X-Class is the least sourced); the rationale is in the comment on each seed.
##
## The order of `CLASSES` is the DRAWN size order the picker shows (the ducted 3" cinewhoop, at 160 mm
## wheelbase with its ducts, is physically bigger than a bare Sub-250, so it follows it), and the order the "relative model
## sizes are monotonic" check walks.

const DEFAULT_ID := "five_inch"

## The custom classes (CustomClasses records as class entries), read from `_custom_path`; see `use_file`.
static var _custom: Array[Dictionary] = []
static var _custom_path := CustomParts.SAVE_PATH
static var _custom_stamp := ""
static var _custom_loaded := false
static var _custom_cheap := ""

## Each entry: id, name, use, and the typical figures as display strings. `wheelbase_mm` is the
## wheelbase of the class's Blender model (tools/blender/build_drone.py CFGS), shown as the size cue.
## `cells` (series count) and `prop_in` (inches) are the same typical line as numbers, read ONLY to
## decide which catalog parts the shelf offers first (ClassFit); they are never physics. `seed` is
## {project category: catalog id}.
const CLASSES: Array[Dictionary] = [
	{
		"id": "tiny_whoop", "name": "Tiny Whoop", "use": "Indoor",
		"props": "31–40 mm", "wheelbase": "65–75 mm", "battery": "1S", "auw": "20–50 g",
		"wheelbase_mm": 65.0,
		"cells": Vector2i(1,1), "prop_in": Vector2(1.22,1.57),
		# MAIN LEAD (2026-12-09): 22 AWG, ESTIMATED. 1S whoop packs and their BT2.0 / PH2.0 pigtails are
		# 22 AWG on the class's common whoops; the 26 AWG band default is a motor-lead size, not a pack lead.
		"main_lead_awg": 22,
		"seed": {
			"frame": "frame_65mm_whoop_lite", "motor": "motor_0802_19000kv",
			"propeller": "prop_16x12x4", "battery": "battery_1s_300",
			"esc": "esc_aio_5a_whoop", "flight_controller": "fc_f411_25x25_whoop",
			"camera": "cam_nano_analog", "vtx": "vtx_analog_25mw_whoop",
			"antenna": "antenna_dipole_ufl_nano", "receiver": "rx_elrs_2400_nano",
		},
	},
	{
		"id": "toothpick", "name": "Toothpick", "use": "Light outdoor",
		"props": "2–2.5\"", "wheelbase": "90–120 mm", "battery": "1–2S", "auw": "40–120 g",
		"wheelbase_mm": 110.0,
		"cells": Vector2i(1,2), "prop_in": Vector2(2.0,2.5),
		"seed": {
			"frame": "frame_25in_whoop", "motor": "motor_1103_8000kv",
			"propeller": "prop_25x25x4", "battery": "battery_2s_450",
			"esc": "esc_aio_5a_whoop", "flight_controller": "fc_f411_25x25_whoop",
			"camera": "cam_nano_analog", "vtx": "vtx_analog_25mw_whoop",
			"antenna": "antenna_dipole_ufl_nano", "receiver": "rx_elrs_2400_nano",
		},
	},
	{
		"id": "sub250_35", "name": "Sub-250", "use": "Under 250 g",
		"props": "3.5\"", "wheelbase": "150–160 mm", "battery": "4S", "auw": "≤ 249 g",
		"wheelbase_mm": 155.0,
		"cells": Vector2i(4,4), "prop_in": Vector2(3.5,3.5),
		# MAIN LEAD (2026-12-09): 18 AWG, ESTIMATED. A 4S 650 sub-250 pack is XT30, and an XT30 pigtail is
		# 18 AWG by convention. It STILL warns on the full-throttle burst (the model says 16 AWG); kept honest.
		"main_lead_awg": 18,
		"seed": {
			"frame": "frame_35in_freestyle", "motor": "motor_1404_4600kv",
			"propeller": "prop_35x28x3", "battery": "battery_4s_650",
			"esc": "esc_4in1_20a_20x20", "flight_controller": "fc_f405_20x20",
			"camera": "cam_nano_analog", "vtx": "vtx_analog_400mw",
			"antenna": "antenna_dipole_ufl_nano", "receiver": "rx_elrs_2400_nano",
		},
	},
	{
		"id": "cinewhoop_3", "name": "3\" Cinewhoop", "use": "Smooth video",
		"props": "3\"", "wheelbase": "130–160 mm", "battery": "4S", "auw": "150–260 g",
		"wheelbase_mm": 160.0,
		"cells": Vector2i(4,4), "prop_in": Vector2(3.0,3.0),
		# AUW band 150–250 -> 150–260 g on 2026-12-30: the stock build is 250.8 g since the 4S 650 pack took the maker's 82 g,
		# so it is over the 250 g line and the band must not read as under it.
		# Sources are on each catalog part (data/parts/*.json "source"). The frame is the new
		# class-typical 3" cinewhoop (70 mm arm, 20x20 stack for the 4S 4-in-1); the 1404 3800KV
		# and 3x3x3 are the catalog's own 3" pair; 4S 650 is the pack the catalog sources to a 3"
		# build (Tattu R-Line 4S 650 mAh, 61 x 31 x 25 mm); the duct is the catalog's 3" TPU shroud.
		# MAIN LEAD (2026-12-09): 18 AWG, ESTIMATED — the XT30 pigtail convention, as on the Sub-250. Still
		# warns on the burst (16 AWG clears it); kept honest rather than picked to silence the warning.
		"main_lead_awg": 18,
		"seed": {
			"frame": "frame_3in_cinewhoop", "motor": "motor_1404_3800kv",
			"propeller": "prop_3x3x3", "battery": "battery_4s_650",
			"esc": "esc_4in1_20a_20x20", "flight_controller": "fc_f405_20x20",
			"camera": "cam_nano_analog", "vtx": "vtx_analog_400mw",
			"antenna": "antenna_dipole_ufl_nano", "receiver": "rx_elrs_2400_nano",
			"guard": "guard_duct_3in_tpu",
		},
	},
	{
		"id": "four_inch", "name": "4\"", "use": "Light freestyle",
		"props": "4\"", "wheelbase": "170–180 mm", "battery": "4–6S", "auw": "300–450 g",
		"wheelbase_mm": 175.0,
		"cells": Vector2i(4,6), "prop_in": Vector2(4.0,4.0),
		# New class-typical 4" frame and 4x2.5x3 prop (sources on the parts). 1507 3600KV is the
		# catalog's 4S freestyle motor; 4S 1300 is its 4S pack (166 g); 20 A 4-in-1 and F405 20x20
		# match the frame's 20x20 stack.
		# MAIN LEAD (2026-12-09): 14 AWG, ESTIMATED. The 4S 1300 pack is XT60, and an XT60 pigtail is
		# 14 AWG by convention (the same lead as the 5" reference class).
		"main_lead_awg": 14,
		"seed": {
			"frame": "frame_4in_freestyle", "motor": "motor_1507_3600kv",
			"propeller": "prop_4x25x3", "battery": "battery_4s_1300",
			"esc": "esc_4in1_20a_20x20", "flight_controller": "fc_f405_20x20",
			"camera": "cam_nano_analog", "vtx": "vtx_analog_400mw",
			"antenna": "antenna_dipole_ufl_nano", "receiver": "rx_elrs_2400_nano",
		},
	},
	{
		"id": "five_inch", "name": "5\"", "use": "Freestyle and racing",
		"props": "5\"", "wheelbase": "210–230 mm", "battery": "4–6S", "auw": "500–750 g",
		"wheelbase_mm": 220.0,
		"cells": Vector2i(4,6), "prop_in": Vector2(5.0,5.0),
		# The reference build. Read from ReferenceBuild rather than copied, so the default class
		# can never drift from the oracle every other suite pins.
		"seed": {
			"frame": ReferenceBuild.FRAME_ID, "motor": ReferenceBuild.MOTOR_ID,
			"propeller": ReferenceBuild.PROPELLER_ID, "battery": ReferenceBuild.BATTERY_ID,
			"esc": ReferenceBuild.ESC_ID, "flight_controller": ReferenceBuild.FC_ID,
		},
	},
	{
		"id": "six_inch", "name": "6\"", "use": "Longer flights",
		"props": "6\"", "wheelbase": "250 mm", "battery": "6S", "auw": "600–900 g",
		"wheelbase_mm": 250.0,
		"cells": Vector2i(6,6), "prop_in": Vector2(6.0,6.0),
		"seed": {
			"frame": "frame_6in_long_range", "motor": "motor_2506_1500kv",
			"propeller": "prop_6x45x3", "battery": "battery_6s_1300",
			"esc": "esc_4in1_45a_30x30", "flight_controller": "fc_f405_30x30",
		},
	},
	{
		"id": "seven_lr", "name": "7\" Long Range", "use": "Long range",
		"props": "7\"", "wheelbase": "280–300 mm", "battery": "6S", "auw": "0.6–1.2 kg",
		"wheelbase_mm": 290.0,
		"cells": Vector2i(6,6), "prop_in": Vector2(7.0,7.0),
		"seed": {
			"frame": "frame_7in_long_range", "motor": "motor_2807_1300kv",
			"propeller": "prop_7x35x2", "battery": "battery_6s_1300",
			"esc": "esc_4in1_45a_30x30", "flight_controller": "fc_f405_30x30",
			"antenna": "antenna_rhcp_sma_long_range", "receiver": "rx_elrs_900",
		},
	},
	{
		"id": "cinelifter", "name": "Cinelifter", "use": "Cinema cameras",
		"props": "8–10\"", "wheelbase": "350–450 mm", "battery": "6–8S", "auw": "2–4 kg",
		"wheelbase_mm": 400.0,
		"cells": Vector2i(6,8), "prop_in": Vector2(8.0,10.0),
		# SOURCED to one real aircraft: the iFlight Taurus X8 V3 (O4, 6S), a COAXIAL X8 like the
		# Blender model — 400 mm wheelbase, eight XING2 3110 1250KV on HQ 8043 (8x4.3x3) props, a
		# BLITZ E80 80 A stack, DJI O4 Pro, the iFlight Fullsend 6S 5600mAh 95C pack, takeoff weight
		# ~2492 g with that pack and no cinema camera (iflight-rc.eu/en/products/
		# taurus-x8-v3-o4-6s-hd-cinelifter; rcdrone.top lists the same figures). Catalog stand-ins
		# where the exact part is not stocked: the 2808 1300KV (thrust-tested on exactly this 8x4.5x3
		# on 6S) for the 3110 1250KV, the 8x4.5x3 for the HQ 8043, and two 80 A 4-in-1 boards
		# (esc_x8_2x80a, 8 channels) for the E80 stack. The pack IS the Fullsend (battery_6s_5600).
		# The frame says motors_per_arm 2, so Build weighs and drives eight motors.
		# MAIN LEAD (2026-12-09): 10 AWG, ESTIMATED. The pack is XT90, and an XT90 pigtail is 10 AWG by
		# convention. Still warns: the model's 532 A full-throttle punch (eight motors at the ESC ceiling) asks
		# for 6 AWG, which no cinelifter ships; the gap is the current estimate, not the wire.
		"main_lead_awg": 10,
		"seed": {
			"frame": "frame_8in_cinelifter", "motor": "motor_2808_1300kv",
			"propeller": "prop_8x45x3", "battery": "battery_6s_5600",
			"esc": "esc_x8_2x80a", "flight_controller": "fc_f405_30x30",
			"camera": "cam_dji_o4_pro", "vtx": "vtx_dji_o4_pro",
		},
	},
	{
		"id": "mapper", "name": "Mapper", "use": "Multispectral survey",
		"props": "9.4\"", "wheelbase": "380–400 mm", "battery": "4S", "auw": "1.0–1.8 kg",
		"wheelbase_mm": 400.0,
		"cells": Vector2i(4,4), "prop_in": Vector2(9.4,9.4),
		# MODEL: a labelled STAND-IN. mapper.glb is a byte copy of cinelifter.glb (a 400 mm coaxial-X8 body); a
		# survey quad has no model of its own yet. The size cue (400 mm) matches that model, so it ties the
		# Cinelifter and is placed right after it. SEED: the mapper_* catalog parts (SR9 L4.1, Mavic 3M-like
		# survey airframe, ESTIMATED), the 10 Ah (144 Wh) Li-ion survey pack (4S; the id still says 6S), the 45 A 4-in-1 and F405 30x30 stack (the frame is drilled 30.5x30.5; the 20x20 boards are refused),
		# the RedEdge-class multispectral camera and the RTK GPS. PAYLOAD: 20 W ESTIMATED (sunlight sensor +
		# RTK, over the camera and GPS already in the parts list) and 40 g for the sunlight sensor.
		"seed": {
			# MOTOR 2026-11-10: the 2008 (mapper_motor_2008, sized for the 951 g Mavic 3M) gave T:W 1.07 at 14 V on this 1.66 kg class and lost control after 3 min; the 2807 gives 1.5.
			"frame": "mapper_frame_380", "motor": "motor_2807_1300kv", "propeller": "mapper_prop_94x53",
			"battery": "mapper_battery_4s_10000_liion", "esc": "esc_4in1_45a_30x30", "flight_controller": "fc_f405_30x30",
			"camera": "mapper_cam_multispectral_rededge", "gps": "mapper_gps_rtk",
		},
		"payload": {"w": 20.0, "mass_g": 40.0, "note": "ESTIMATED: sunlight sensor + RTK link; 40 g is the sunlight sensor"},
	},
	{
		"id": "x_class", "name": "X-Class", "use": "Giant racing",
		"props": "10–13\"", "wheelbase": "600–800 mm", "battery": "8–12S", "auw": "3–6 kg",
		# The stock build is far lighter than the class: the marker makes the class screen say so, with its weight.
		"stand_in": true,
		"wheelbase_mm": 700.0,
		"cells": Vector2i(8,12), "prop_in": Vector2(10.0,13.0),
		# No new parts: the catalog has no 8S+ pack and no 13" prop that its BEMT solver converges on
		# (a trial 13x4.4x2 diverged in four suites). The closest existing preset is the 10" long-range
		# frame (the top of the class's 10-13" props) on the 10x5x2 bi-blade, the 2808 1300KV and the
		# 6S 4000 Li-ion pack. It is an X-Class by prop size only; the class screen's typical line
		# says what the real class is, and Build weighs this aircraft.
		"seed": {
			"frame": "frame_10in_long_range", "motor": "motor_2808_1300kv",
			"propeller": "prop_10x5x2", "battery": "battery_6s_4000_liion",
			"esc": "esc_4in1_80a_30x30", "flight_controller": "fc_f405_30x30",
			"camera": "cam_digital_hd", "vtx": "vtx_digital_hd",
		},
	},
	{
		"id": "heavy_lift_x4", "name": "Heavy Lift X4", "use": "Cargo and industrial",
		"props": "28–32\"", "wheelbase": "1100–1300 mm", "battery": "12–14S", "auw": "20–40 kg",
		"wheelbase_mm": 1200.0,
		"cells": Vector2i(12,14), "prop_in": Vector2(28.0,32.0),
		# A civil heavy-lift X4: ONE prop per arm, on top, so no coaxial loss (the Freefly Alta X layout, quad). Same 1200 mm
		# wheelbase, 12S, 30" props and 32 Ah pack as the X8 (kept unchanged beside it). Seed: four Hobbywing X8 G2 100KV motors
		# (integrated ESC, carried as one 4-channel part) on the Hobbywing MFP 30x11 prop, whose mass is published and whose
		# C_T is DERIVED from the X8 G2 load table (see the prop's source). Frame = the X8 frame minus four lower motor mounts
		# (7120 g, audited 2026-12-05). A quad has no motor-out margin: lose one motor and it cannot hold attitude (4 rotors, no spare).
		# MODEL: heavy_lift_x4.glb is built by tools/blender/build_drone.py.
		# PAYLOAD: 10 kg generic cargo, ESTIMATED; set it to 0 for the light case.
		"plate_frame": "heavy_lift_frame_x4_1200",
		"seed": {
			"frame": "heavy_lift_frame_x4_1200_tube", "motor": "motor_hobbywing_x8g2_kv100", "propeller": "prop_hobbywing_30x11",
			"battery": "battery_12s_32000_heavy", "esc": "esc_x8g2_integrated_4ch", "flight_controller": "fc_heavy_cube_orange",
			"gps": "gps_heavy_cangnss", "receiver": "rx_diversity_900",
		},
		"payload": {"w": 0.0, "mass_g": 10000.0, "note": "ESTIMATED generic cargo block, 10 kg; no catalog part carries a payload figure"},
	},
	{
		"id": "heavy_lift_x8", "name": "Heavy Lift X8", "use": "Cargo and industrial",
		"props": "28–32\"", "wheelbase": "1100–1300 mm", "battery": "12–14S", "auw": "20–45 kg",
		"wheelbase_mm": 1200.0,
		"cells": Vector2i(12,14), "prop_in": Vector2(28.0,32.0),
		# A civil heavy-lift COAXIAL X8, sized from landingpage/docs/lothal/heavy-lift-research.md (Freefly Alta X,
		# Foxtech D130 X8, Tarot X8 as size anchors). Seed: the T-Motor U12 II KV120 (778 g) on the G30x10.5, 12S,
		# one 32 Ah pack standing for two Tattu Plus 16 Ah in parallel (8.5 kg, 1421 Wh), eight 80 A ESCs as one
		# 8-channel part, a Cube-class FC, a CAN GNSS and a diversity 900 MHz link. Every part is class-typical or
		# ESTIMATED where its source says so; the landing gear and the research's 2.2 kg margin are folded into the frame's 9.7 kg. The frame
		# says motors_per_arm 2, so Build weighs and drives eight motors.
		# MODEL: heavy_lift_x8.glb is built by tools/blender/build_drone.py at the REAL 1200 mm wheelbase with 30"
		# props (its own arm length, motor plates and pack), not a scaled stand-in.
		# PAYLOAD: 10 kg generic cargo, ESTIMATED (the research's 40 kg MTOW build); set it to 0 for the ~30 kg case.
		"plate_frame": "heavy_lift_frame_x8_1200",
		"seed": {
			"frame": "heavy_lift_frame_x8_1200_tube", "motor": "motor_u12ii_kv120", "propeller": "prop_30x105x2",
			"battery": "battery_12s_32000_heavy", "esc": "esc_x8_8x80a_heavy", "flight_controller": "fc_heavy_cube_orange",
			"gps": "gps_heavy_cangnss", "receiver": "rx_diversity_900",
		},
		"payload": {"w": 0.0, "mass_g": 10000.0, "note": "ESTIMATED generic cargo block, the research's 10 kg payload (40 kg MTOW case); no catalog part carries a payload figure"},
	},
]


## Default payload of a class (L4.3): {"w", "mass_g", "tag", "note"}. Zero for every class without a `payload` key
## on its CLASSES entry. ESTIMATED always: no catalog part carries a payload figure.
static func payload_for(id: String) -> Dictionary:
	return payload_from_entry(by_id(id))


static func payload_from_entry(entry: Dictionary) -> Dictionary:
	var src: Dictionary = entry.get("payload", {})
	return {"w": float(src.get("w", 0.0)), "mass_g": float(src.get("mass_g", 0.0)), "tag": "estimated", "note": String(src.get("note", ""))}


static func ids() -> Array[String]:
	var out: Array[String] = []
	for entry in all():
		out.append(String(entry["id"]))
	return out


## The built-in class record, or {} (custom classes are not looked at).
static func builtin_by_id(id: String) -> Dictionary:
	for entry in CLASSES:
		if String(entry["id"]) == id:
			return entry
	return {}


## The class record (built-in, else one the builder defined), or {} for an unknown id.
static func by_id(id: String) -> Dictionary:
	var built := builtin_by_id(id)
	if not built.is_empty() or not PartsCatalog.is_custom(id):
		return built
	_ensure_custom()
	for entry in _custom:
		if String(entry["id"]) == id:
			return entry
	return {}


## Every class in picker order: the built-ins in size order, then the builder's own, oldest first.
static func all() -> Array[Dictionary]:
	_ensure_custom()
	var out: Array[Dictionary] = []
	out.append_array(CLASSES)
	out.append_array(_custom)
	return out


## True for an id the builder defined (whether or not its record still exists).
static func is_custom(id: String) -> bool:
	return PartsCatalog.is_custom(id)


## Points the custom classes at `path` (the custom-parts file) and re-reads them when the file or the path changed.
## Cheap (one stat) so every Ops.run can call it; `refresh_custom` forces a read (NOT named reload: Script.reload() exists and would reset these statics).
static func use_file(path: String) -> void:
	var stamp := _stamp(path)
	if path != _custom_path or stamp != _custom_stamp:
		_custom_path = path
		_load_custom(stamp)


## The custom-parts file the custom classes are read from.
static func custom_file() -> String:
	return _custom_path


static func refresh_custom() -> void:
	_load_custom(_stamp(_custom_path))


static func _ensure_custom() -> void:
	# Re-read when the file moved under us (another process, the MCP server, wrote a class): the app sees it live.
	var cheap := _cheap_stamp(_custom_path)
	if not _custom_loaded or cheap != _custom_cheap:
		_load_custom(_stamp(_custom_path))


static func _cheap_stamp(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "none"
	var f := FileAccess.open(path, FileAccess.READ)
	var n := f.get_length() if f != null else -1
	return "%d:%d" % [FileAccess.get_modified_time(path), n]


static func _stamp(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "none"
	return "%d:%d" % [FileAccess.get_modified_time(path), FileAccess.get_file_as_bytes(path).size()]


static func _load_custom(stamp: String) -> void:
	_custom_loaded = true
	_custom_cheap = _cheap_stamp(_custom_path)
	_custom_stamp = stamp
	_custom = []
	if stamp == "none":
		return
	for rec in CustomClasses.load_from(_custom_path).classes():
		_custom.append(CustomClasses.entry_of(rec))


## Path of the class's Blender model.
##
## A custom class has no model of its own: it stands in with its base class's (and the sim draws the airframe from the
## geometry instead). A custom id whose record is gone stands in with the default class's, so a project that used it
## still opens.
static func model_path(id: String) -> String:
	if is_custom(id):
		var base_id := String(by_id(id).get("base_class", DEFAULT_ID))
		return "res://assets/models/classes/%s.glb" % base_id
	return "res://assets/models/classes/%s.glb" % id


static func is_available(id: String) -> bool:
	return not (by_id(id).get("seed", {}) as Dictionary).is_empty()


## The one line under a class: its typical figures, labelled as typical estimates (no source backs them).
static func typical_line(id: String) -> String:
	var c := by_id(id)
	if c.is_empty():
		return ""
	if bool(c.get("custom", false)):
		return "Yours: %s · %s props · %s wheelbase · %s · %s" % [c["layout"], c["props"], c["wheelbase"], c["auw"], String(c["use"]).to_lower()]
	return "Typical, estimated: %s props · %s wheelbase · %s · %s · %s" % [
		c["props"], c["wheelbase"], c["battery"], c["auw"], String(c["use"]).to_lower()]


## Every project category this class decides, resolved: the seed's ids, the carved payload
## defaults where the seed names none, and "" (not fitted) for every other optional category.
## Empty for an unknown class.
static func parts_for(id: String) -> Dictionary:
	var seeded: Dictionary = by_id(id).get("seed", {})
	if seeded.is_empty():
		return {}
	var out: Dictionary = {}
	for category in ProjectSchema.all_categories():
		out[category] = ""
	for category in Build.carved_components():
		out[category] = String(Build.DEFAULT_COMPONENT_IDS[category])
	for category in seeded:
		out[category] = String(seeded[category])
	return out


## Is `frame_id` this class's own frame: the one it seeds, or the plate-arm one it seeded before its arms became tubes (F5).
## A project saved on the plate frame keeps it, and still reads as an unedited drone of its class.
static func is_own_frame(id: String, frame_id: String) -> bool:
	var entry := by_id(id)
	return frame_id != "" and (frame_id == String((entry.get("seed", {}) as Dictionary).get("frame", "")) or frame_id == String(entry.get("plate_frame", "")))


## Writes the class and its seed parts into `project`. Returns false (and changes nothing) for an
## unknown class.
##
## Only the parts and the class change. The project's name, id, history and every other decision
## block stay; a class picked on a project that had a drawn frame drops the drawing, because a
## drawing belongs to the frame it was drawn on.
static func apply_to(project: Project, id: String) -> bool:
	var parts := parts_for(id)
	if parts.is_empty():
		return false
	if String(project.parts.get("frame", "")) != String(parts["frame"]):
		project.airframe = {}
	# A class change is a new design built on the same file: what the previous class seeded or the builder tuned for it
	# (the heavy-lift harness, a tune, a payload, printing and config choices) must not ride along. A whoop that kept the
	# X8's 63 V capacitor and AS150 connector weighed 114 g and could not hover; a fresh one is 49 g. The conditions
	# (`air`), the goals (`mission`) and the notes are the builder's, not the class's, and stay.
	if project.drone_class != "":
		project.assembly = {}
		project.tune = {}
		project.printing = {}
		project.config = {}
		project.payload = {}
		project.harness = {}
	for category in parts:
		project.parts[category] = parts[category]
	var previous_class := project.drone_class
	project.drone_class = id
	fit_esc(project)
	seed_main_lead(project, previous_class)
	fit_harness(project)
	return true


## Writes the class's real-world main lead (`main_lead_awg` on the class entry) as an authored harness
## value, so it is saved with the project: a project saved before a class had one keeps the gauge it was
## saved with. A gauge the previous class seeded is dropped when the new class names none, so a whoop
## does not inherit a cinelifter's 10 AWG.
static func seed_main_lead(project: Project, previous_class: String) -> void:
	var awg := int(by_id(project.drone_class).get("main_lead_awg", 0))
	if awg != 0:
		project.harness[Harness.MAIN_LEAD_AWG] = awg
		return
	var old := int(by_id(previous_class).get("main_lead_awg", 0))
	if old != 0 and int(project.harness.get(Harness.MAIN_LEAD_AWG, 0)) == old:
		project.harness.erase(Harness.MAIN_LEAD_AWG)


## Keeps the class's ESC covering every motor of its frame (a custom class can have any arm count; the
## built-in seeds already match, and tests/test_esc_fit.gd asserts it, so they skip the lookup). Uses the custom
## store the classes are read from. See EscFit.
static func fit_esc(project: Project) -> Dictionary:
	var frame_id := String(project.parts.get("frame", ""))
	if not PartsCatalog.is_custom(frame_id):
		return {"changed": false, "how": "kept"}
	return EscFit.fit_project(project, EscFit.catalog_for(frame_id, String(project.parts.get("esc", "")), custom_file()), custom_file())


## Heavy classes seed a harness that fits their current and pack voltage (HarnessFit); other classes keep the defaults.
static func fit_harness(project: Project) -> Dictionary:
	var frame_id := String(project.parts.get("frame", ""))
	var catalog := EscFit.catalog_for(frame_id, String(project.parts.get("esc", "")), custom_file())
	return HarnessFit.fit_project(project, catalog, true)


## A new project of this class. Named like every other new drone.
static func starting_project(id: String, p_name: String = "") -> Project:
	var project := ProjectLibrary.starting_project(p_name)
	apply_to(project, id)
	return project
