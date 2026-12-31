class_name TestPresetPackPin
extends RefCounted
## Pins how every shelf battery preset flies on the reference airframe, so the pack designer
## (which adds a second source of battery records) cannot move a preset figure unnoticed.
## Columns 3 and 4 RE-PINNED at F10 (2026-12-09): top speed is full throttle with the lean free, the props unloading the
## motors (F10 second pass, +3 to +6 percent); flight time moves where the pack's own size changes the body's projected
## drag area (6S 5600 -1.6 percent, 6S 4000 Li-ion -3.6, 2S packs -1 to +7). AUW, T:W, hover throttle, R, mass unchanged.
## Order of each row: AUW g, T:W, hover throttle, flight time min, top speed km/h, R ohm, mass g.

const REL_TOL := 1e-9
## RE-PINNED at F10 (2026-12-10): flight time (col 3) only, 12 rows: the forward-flight current reads the loaded motor's duty (props unloaded at airspeed). LiPo packs +0.2 to +1.1 %
## (4S 1500 9.027 -> 9.116, 6S 1300 11.273 -> 11.388), Li-ion and the 2S 300 lose 0.7 to 1.1 % (4S 3000 12.881 -> 12.741, 6S 4000 15.658 -> 15.541, 2S 300 1.457 -> 1.441). Other columns bit-identical.
## Column 3 (flight time) RE-PINNED a third time (2026-11-09, kappa decision): induced-power factor 1.15 in hover and forward
## flight, so the 1.045 forward penalty is gone and every pack with a forward leg flies 0.4 to 1.1 percent longer (hover col 2, top
## speed and the rest unchanged to 1e-9).
## Column 3 (flight time) RE-PINNED at SR1 (2026-11-09) for the uncapped forward-flight thrust ratio and directional
## drag, and AGAIN the same day for the bucket-depth terms (induced-power factor 1.15/1.10, profile 1+4.65 mu^2, rear-rotor
## interference): every freestyle-profile pack draws 8 to 13 percent more in forward flight, hover (col 2) unchanged. Earlier note:
## drag; every other column is unchanged to 1e-9, which is the check that hover physics did not move.

## Column 4 (top speed) RE-PINNED at SR1.3 (2026-11-10) for the four thrust-limited packs (1S x2, 2S x2) only; the other
## ten (lean-capped at 45 degrees, where the top-area drag cancels) are unchanged to 1e-9. top_speed_kmh() now trims the lean
## with directional drag (top area included) and asks whether the rotors, evaluated at that lean and speed, can make the thrust
## it needs. 1S packs (T:W 0.9, cannot hover): 46.9 -> 0.0, the old figure came from a 45 degree lean the aircraft could not hold
## (flight time col 3 is already 0 for them). 2S 300: 88.09 -> 80.85; 2S 450: 89.35 -> 80.67 (the real lean is shallower than the
## fixed 45, so more of the airflow is edgewise, which costs these builds thrust).

## Columns 3 and 4 RE-PINNED at B1 (2026-11-17): per-rotor H-force + flapping with the TPP power path deepen the forward-flight
## bucket (min near 10-12 m/s), so every freestyle-profile pack flies longer (4S 1500 7.73 -> 9.03 min, +17 %; +4 to +27 % across the
## shelf, Li-ion least), and the body Cd*A recalibration (body + rotor drag reproduce the 108.2 km/h calibration) moves top speed by
## under 1.5 %. AUW, T:W, hover throttle, R and mass are unchanged to 1e-9: hover physics did not move.
## battery_6s_4000_liion RE-PINNED at battery item 1a (2026-12-30): mass 590 -> 434 g, the published net weight of the GNB
## 6S 21700 4000 mAh pack (GNB40006S10L listing, data/parts/batteries.json provenance) whose size the row already used.
## R and every other pack unchanged.
## RE-PINNED at battery item 1a round 2 (2026-12-30), seven rows, each pack now a named product (urls in data/parts/batteries.json):
## 2S 300 Lumenier 19 -> 18 g; 3S 650 Tattu 62 -> 59 g; 4S 650 Tattu R-Line 78 -> 82 g; 4S 1300 Acehe Formula 155 -> 166 g and
## measured 11 -> 22.3 mOhm; 6S 1100 GNB 178 -> 190 g; 6S 1300 CNHL 205 -> 230 g, 75x38x38 -> 76x47x35 mm; 4S 3000 Li-ion GEPRC 320 -> 201 g.
## RE-PINNED at battery item 2a (2026-12-30): LiPo pack resistances now come from published per-cell readings (data/parts/batteries.json
## provenance). R moves on every LiPo row but 4S 1300 (own reading), and hover throttle, flight time and top speed follow where the pack
## flies the reference airframe. AUW, T:W and mass are unchanged; Li-ion rows are unchanged.
# Re-pinned 2026-12-31 (battery item 4), flight time only, the weak packs on this airframe (2S 300 and 450, both Li-ion):
# a leg the pack cannot fly counts at the current its thrust needs (FlightLegs), not at the pack's ceiling. Before item 4
# these read 1.411, 1.805, 15.845 and 19.718 min.
const GOLDEN := {
	"battery_1s_300": [325.530708465516, 0.91703059984253, 0.96931861176236, 0.0, 0.0, 0.0293, 8.0],
	"battery_1s_550": [330.530708465516, 0.90315850601954, 1.0, 0.0, 0.0, 0.016, 13.0],
	"battery_2s_300": [335.48070846551599, 3.37805799929268, 0.55481811706639, 1.20258144672539, 75.9841144993901, 0.0587, 18.0],
	"battery_2s_450": [346.180708465516, 3.27364657569647, 0.55603191991014, 1.78533603265927, 81.4174386262894, 0.0391, 28.0],
	"battery_3s_650": [379.48070846551593, 6.40068669586841, 0.38303755221068, 3.79314796564452, 104.861545367539, 0.0406, 59.0],
	"battery_4s_1300": [488.48070846551599, 8.44727733711581, 0.32448281232851, 8.1583897775576, 142.89242342859507, 0.0223, 166.0],
	"battery_4s_1500": [507.480708465516, 8.13101256738593, 0.33121661233162, 9.05732572874342, 142.765843118727, 0.0235, 185.0],
	"battery_4s_3000_liion": [523.48070846551582, 7.49786649297237, 0.363622410999, 14.4780057917074, 98.24633444398641, 0.15, 201.0],
	"battery_4s_650": [402.48070846551599, 10.25224794989787, 0.29528079167917, 4.83778045219524, 121.698678785563, 0.0542, 82.0],
	"battery_5s_1200": [497.480708465516, 12.4184756581285, 0.26219808135681, 9.26429583839582, 154.086476558447, 0.0367, 172.0],
	"battery_6s_1100": [515.48070846551593, 16.57671312347954, 0.22248637810139, 9.81220569614335, 163.196877917647, 0.048, 190.0],
	"battery_6s_1300": [555.48070846551593, 15.38302895977407, 0.23118289435956, 10.6363218959012, 163.019415593147, 0.0406, 230.0],
	"battery_6s_4000_liion": [759.480708465516, 10.719320298785, 0.29450741390096, 17.4504120019101, 117.106169785559, 0.2, 434.0],
	"battery_6s_5600": [1224.48070846552, 6.97844871368302, 0.34889951298685, 16.1036612036912, 166.057829019427, 0.0094, 892.0],
	# Added 2026-12-04 with the heavy-lift catalogue. An 8.5 kg 12S pack on the 5" reference airframe is far outside any real
	# pairing (flight time reads 0 min, i.e. over its current limit; its top speed is the model's number, not a claim). Pinned as a
	# REGRESSION figure only, so the shelf-wide "every preset is pinned" rule holds; it asserts no real-world value.
	"battery_12s_32000_heavy": [8842.48070846552, 3.15217431306942, 0.46051099945767, 0.0, 0.0, 0.0033, 8500.0],
}

static func run() -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()
	var ids: Array = []
	for part in catalog.list_category("battery"):
		var pid := String(part.get("part_id", ""))
		if pid.begins_with("battery_"):
			ids.append(pid)
	ids.sort()
	# Every shelf preset has a golden row and every golden row is a shelf preset: a battery added without
	# its pin, or a pin left behind for a removed battery, fails here by name.
	var golden_ids: Array = GOLDEN.keys()
	golden_ids.sort()
	results.append(TestResult.new("every shelf preset battery is pinned, and every pin is a shelf preset",
		ids.size() >= 14 and ids == golden_ids, "%d ids: %s; pinned %d" % [ids.size(), ids, golden_ids.size()]))
	for id in ids:
		var b := Build.from_ids(catalog, ReferenceBuild.FRAME_ID, ReferenceBuild.MOTOR_ID,
			ReferenceBuild.PROPELLER_ID, id)
		var got: Array = [b.all_up_weight_g(), b.thrust_to_weight(), b.hover_throttle(),
			b.flight_time_min(), b.top_speed_kmh(),
			float(b.battery.specs.internal_r_ohm), float(b.battery.mass_g)]
		var want: Array = GOLDEN.get(id, [])
		var ok := want.size() == got.size()
		var detail := ""
		if ok:
			for i in got.size():
				if absf(got[i] - want[i]) > REL_TOL * maxf(absf(want[i]), 1e-12):
					ok = false
					detail += " [%d] got %s want %s" % [i, got[i], want[i]]
		results.append(TestResult.new("%s flies exactly as before the pack designer" % id,
			ok, detail if detail != "" else "matches golden"))
	return results
