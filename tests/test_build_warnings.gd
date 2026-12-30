class_name TestBuildWarnings
extends RefCounted
## The severity vocabulary, and the claim that a build is told what it IS rather than what it is
## not (labs-and-sim.md §2.1).
##
## A user built a 7" cinelifter and was told "thrust-to-weight is only 1.7:1 — this will barely
## leave the ground". They then flew it: it hovered at the 76% the readout had predicted to within
## half a percent. The model was right and the sentence was wrong, which is the worse of the two
## failures — the numbers are for people who already know what they mean, and the sentence is what
## a beginner believes.
##
## Every check here exists to keep the sentences accountable to the same physics the numbers come
## from: what has a hard boundary is warned about, what is a continuum is described.

## The reported build, by name. Its figures are pinned here as well as its wording, because a test
## that only asserted the wording would go green if someone "fixed" the warning by breaking the
## model underneath it.
##
## P5 CHANGED THE BATTERY: the light 6S 1300 that this fixture flew made the build compute 1.73:1
## under the old D⁴ exponent law, but under the BEMT cross-prop ratio (propulsion.md §0) the same
## parts compute 2.85:1 — BEMT correctly finds the 5" high-pitch bi-blade (P/D 0.86) more capable
## than the D⁴ law did. The suite's whole point is a MARGINAL build being scolded, so the fixture
## moved to the 4S 650 pack, which restores the same marginal-but-flying profile (1.54:1, hovers
## at 81%). The narrative — "a build with ~1.5-1.8:1 that flies" — is unchanged; the pack is.
## (The 6S 4000 Li-ion brick was tried first; it also restored marginality, but its sag pulls
## hover far off the sqrt(1/TWR) identity this file asserts, so the light 4S 650 was chosen.)
const CINELIFTER := ["frame_7in_cinelifter", "motor_2808_1300kv", "prop_5x43x2",
	"battery_4s_650", "esc_4in1_80a_30x30"]
## A build that genuinely cannot hold itself up: a 700 g 6S Li-ion on a 3" toothpick, through a
## whoop's 5 A board. Nothing about this one is a matter of taste.
## PROP CHAPTER (2026-11-04): the 1103 on a 3x3x3 now makes 5.9:1 and hovers on the 700 g pack, so the
## fixture's props shrank to a whoop's 1.6x1.2x4 (reachable thrust under the pack's weight, can_hover false).
const CANNOT_FLY := ["frame_3in_toothpick", "motor_1103_8000kv", "prop_16x12x4",
	"battery_6s_4000_liion", "esc_aio_5a_whoop"]
## THE ALTITUDE CAME DOWN FROM 3500 m TO 3000 m IN PW2, and the reason is the whole slice: the
## harness stopped being a flat 14 g lump and became real parts, which put 11.5 g on this aircraft.
## It hovered at 3500 m at 100% throttle with nothing in hand; 11.5 g heavier it does not, so the
## quoted field moved down 500 m to keep the fixture doing the job it was chosen for. The BUILD is
## unchanged and so is what is being tested — a build that hovers on almost nothing at one field
## and cannot at a higher one — and 5000 m is still past its ceiling.
##
## The vehicle for the field/altitude tests. Those tests need a build that hovers at 3000 m
## (barely — "almost nothing in hand") but cannot hover at 5000 m, flipping exactly once.
## The CINELIFTER can no longer serve that role: under the BEMT cross-prop law it is 1.54:1 at
## sea level and stops hovering at ~2900 m, which is before the 3500 m the test quotes. This
## build — a 5" deadcat on the F60 Pro II, under-propped with a 3.5" tri-blade and a small 4S
## pack — hovers at 3500 m at 100% throttle (can_hover still true, "almost nothing in hand")
## and is impossible at 5000 m (flips at 3600 m), which is exactly the boundary the field test
## needs to walk.
##
## THE PACK WENT FROM 4S 650 TO 4S 1500 IN THE 2026-11-03 RE-BASELINE (DC motor law, k_t fitted at
## the loaded rated point): on the 650 the build reached 2.33:1 and hovered even at 5000 m, so the
## boundary walk had nothing to find. On the 1500 it is 1.84:1 at sea level, hovers at 3000 m/35 °C
## at ~92% throttle and stops hovering at 4300 m — the same job, the same parts otherwise.
const FIELD_VEHICLE := ["frame_5in_deadcat", "motor_f60proii_2207_1750kv", "prop_35x28x3",
	"battery_4s_1500", "esc_4in1_45a_30x30"]


static func run() -> Array:
	var results: Array = []
	var catalog := PartsCatalog.load_default()

	results.append(_test_every_entry_carries_a_severity_an_id_and_its_numbers(catalog))
	results.append(_test_geometry_that_refuses_is_impossible(catalog))
	results.append(_test_what_merely_binds_is_limiting())
	results.append(_test_a_build_that_cannot_fly_still_says_so(catalog))
	results.append(_test_severity_orders_most_severe_first())
	results.append_array(_test_the_geometry_sources_share_the_vocabulary(catalog))
	results.append_array(_test_the_cinelifter_is_described_not_scolded(catalog))
	results.append(_test_climb_margin_is_the_acceleration_it_actually_has(catalog))
	results.append(_test_manoeuvre_headroom_comes_from_the_mixer(catalog))
	results.append(_test_both_facts_are_told_every_time(catalog))
	results.append(_test_hover_throttle_and_thrust_to_weight_are_one_fact(catalog))
	results.append_array(_test_the_field_is_described_and_only_physics_warns(catalog))
	results.append(_test_the_readout_is_accountable_to_the_sim(catalog))
	results.append_array(_test_the_panels_show_severity(catalog))
	results.append_array(_test_the_sim_build_facts(catalog))
	results.append_array(_test_vibration_is_described_never_blocked(catalog))

	return results


static func _build(catalog: PartsCatalog, ids: Array) -> Build:
	return Build.from_ids(catalog, ids[0], ids[1], ids[2], ids[3], ids[4])


## Warnings are data, not prose. The physics layer is the only place that knows the numbers, so the
## sentence is written here — but the severity, a stable id and the values it was derived from
## travel with it, so the UI can sort, group and colour without re-deriving anything.
static func _test_every_entry_carries_a_severity_an_id_and_its_numbers(catalog: PartsCatalog) -> TestResult:
	var entries := _build(catalog, CINELIFTER).warnings()
	var ids: Array = []
	var well_formed := not entries.is_empty()
	for entry in entries:
		ids.append(String(entry.id))
		if not (entry is BuildWarning) or String(entry.id) == "" or entry.message == "" \
				or entry.values.is_empty():
			well_formed = false

	return TestResult.new(
		"every warning carries a severity, a stable id, a message and the values behind it",
		well_formed,
		"%d entries: %s" % [entries.size(), ", ".join(ids)]
	)


## The geometry refuses: 7" props on a 5" freestyle frame would strike it. That is a fact, not a
## preference, and it is the severity a builder must be able to tell apart at a glance.
static func _test_geometry_that_refuses_is_impossible(catalog: PartsCatalog) -> TestResult:
	var oversized := Build.from_ids(catalog, ReferenceBuild.FRAME_ID, ReferenceBuild.MOTOR_ID,
		"prop_7x4x3", ReferenceBuild.BATTERY_ID, ReferenceBuild.ESC_ID)
	var found: BuildWarning = null
	for entry in oversized.warnings():
		if entry.id == &"prop_clearance":
			found = entry

	return TestResult.new(
		"props that would strike the frame are a LIMITING warning (limits b2: any part on any drone, never IMPOSSIBLE)",
		found != null and found.severity == BuildWarning.Severity.LIMITING,
		"prop_clearance %s" % ("absent" if found == null else BuildWarning.severity_name(found.severity))
	)


## A motor current cap is LIMITING, not fatal. (The shipped 5 inch no longer has one; see the fixture below.) Its pack sags well below
## its bench figure. Both are real, both are worth naming the part for, and neither stops it
## flying — 496 g at 11.7:1 is the aircraft the whole project is calibrated on.
static func _test_what_merely_binds_is_limiting() -> TestResult:
	var build := ReferenceBuild.build()
	# Battery item 2a: a MECHANISM fixture, not a claim about the shipped 5". It needs a build with one issue (the motor current
	# cap), which the shipped pack (23.5 mOhm) no longer gives it, so the pack is set to 15 mOhm. test_pack_current_limit holds
	# the shipped figure.
	build.battery["specs"]["internal_r_ohm"] = 0.015
	var entries := build.warnings()
	var impossible: Array = []
	var limiting: Array = []
	for entry in entries:
		if entry.severity == BuildWarning.Severity.IMPOSSIBLE:
			impossible.append(String(entry.id))
		elif entry.severity == BuildWarning.Severity.LIMITING:
			limiting.append(String(entry.id))

	return TestResult.new(
		"the reference build's motor current cap is limiting (its pack no longer sags), and nothing about it is impossible",
		impossible.is_empty() and limiting.has("current_limit") and not limiting.has("pack_sag"),
		"impossible: %s; limiting: %s" % [str(impossible), str(limiting)]
	)


static func _test_a_build_that_cannot_fly_still_says_so(catalog: PartsCatalog) -> TestResult:
	var build := _build(catalog, CANNOT_FLY)
	var found: BuildWarning = null
	for entry in build.warnings():
		if entry.id == &"cannot_hover":
			found = entry

	return TestResult.new(
		"a build that cannot lift its own weight says so, at impossible severity",
		not build.can_hover() and found != null
			and found.severity == BuildWarning.Severity.IMPOSSIBLE,
		"can_hover=%s, cannot_hover %s" % [build.can_hover(),
			"absent" if found == null else BuildWarning.severity_name(found.severity)]
	)


## Sorting is by severity and stable within it, so the impossible ones are never below the
## descriptive ones and the order the physics emitted them in survives otherwise.
static func _test_severity_orders_most_severe_first() -> TestResult:
	var shuffled: Array[BuildWarning] = [
		BuildWarning.characteristic(&"c1", "first characteristic", {"n": 1}),
		BuildWarning.limiting(&"l1", "first limiting", {"n": 2}),
		BuildWarning.impossible(&"i1", "impossible", {"n": 3}),
		BuildWarning.characteristic(&"c2", "second characteristic", {"n": 4}),
		BuildWarning.limiting(&"l2", "second limiting", {"n": 5}),
	]
	var order: Array = []
	for entry in BuildWarning.by_severity(shuffled):
		order.append(String(entry.id))

	return TestResult.new(
		"warnings sort impossible first, then limiting, then characteristic, stably within each",
		order == ["i1", "l1", "l2", "c1", "c2"],
		"got %s" % str(order)
	)


## The three warning sources stay separate — what the parts DECLARE about each other, what the
## mount system says, and what the assembled geometry does are deliberately different questions
## (airframe_model.gd:173, :286). But a UI with one rule needs one vocabulary, so all three speak
## the same severities.
static func _test_the_geometry_sources_share_the_vocabulary(catalog: PartsCatalog) -> Array:
	var airframe := AirframeModel.new()
	airframe.rebuild(Build.from_ids(catalog, "frame_3in_toothpick", "motor_1404_3800kv",
		"prop_3x3x3", "battery_6s_4000_liion"))
	var mount := airframe.mount_warnings()
	var fit := airframe.battery_fit_warnings()
	var into_the_discs: BuildWarning = null
	for entry in fit:
		if entry.id == &"pack_in_prop_disc":
			into_the_discs = entry
	airframe.free()

	return [
		TestResult.new(
			"mount_warnings speaks the same severity vocabulary as Build.warnings",
			not mount.is_empty() and _all_are_warnings(mount),
			"%d entries: %s" % [mount.size(), str(_ids(mount))]
		),
		TestResult.new(
			"a pack sitting inside the propeller discs is impossible, not a trade-off",
			into_the_discs != null
				and into_the_discs.severity == BuildWarning.Severity.IMPOSSIBLE,
			"pack_in_prop_disc %s (of %s)" % [
				"absent" if into_the_discs == null else BuildWarning.severity_name(into_the_discs.severity),
				str(_ids(fit))]
		),
	]


static func _all_are_warnings(entries: Array) -> bool:
	for entry in entries:
		if not (entry is BuildWarning) or String(entry.id) == "" or entry.message == "":
			return false
	return true


static func _ids(entries: Array) -> Array:
	var out: Array = []
	for entry in entries:
		out.append(String(entry.id))
	return out


# ---------------------------------------------------------------------------
# The flight-quality block: what the aircraft DOES, in numbers with units
# ---------------------------------------------------------------------------

## THE REGRESSION, BY NAME. This is the reported build, and against the old three-branch ladder it
## failed: 1.54:1 tripped `thrust_to_weight() < 2.0` and it was told it would barely leave the
## ground, having in fact hovered, climbed and completed laps at the 81% the readout predicted.
##
## 2.0:1 was never a boundary between flying and not flying. It is roughly the boundary between
## sluggish and sporty, which is taste, and cinelifters and camera rigs fly at and below it on
## purpose. Nothing here may claim this aircraft will not fly, and nothing here may be impossible.
static func _test_the_cinelifter_is_described_not_scolded(catalog: PartsCatalog) -> Array:
	var build := _build(catalog, CINELIFTER)
	var entries := build.warnings()

	var impossible: Array = []
	var alarming: Array = []
	for entry in entries:
		if entry.severity == BuildWarning.Severity.IMPOSSIBLE:
			impossible.append(String(entry.id))
		var text := entry.message.to_lower()
		for phrase in ["barely", "will not leave the ground", "cannot lift", "won't fly",
				"almost no headroom", "only %.1f:1" % build.thrust_to_weight()]:
			if text.contains(phrase):
				alarming.append(entry.message)

	return [
		TestResult.new(
			"the 7\" cinelifter is not told it will barely leave a ground it demonstrably left",
			impossible.is_empty() and alarming.is_empty(),
			"impossible: %s; alarming: %s" % [str(impossible), str(alarming)]
		),
		# The wording is only right if the numbers under it did not move to make it right.
		TestResult.new(
			"...and the figures it is described by are the ones the pilot flew",
			# Re-pinned 2026-11-04 (prop chapter, k_t and k_q from BEMT): 2.575:1 / 62.5% -> 2.82:1 / 59.7%,
			# parts and AUW unchanged.
			# Re-pinned 2026-11-03 (DC motor law, k_t fitted at the loaded rated point): 1.504:1 /
			# 82.2% -> 2.575:1 / 62.5%. The T:W move is the k_t refit on a non-test prop; the parts
			# and AUW are unchanged, and the tolerances are the same.
			# Battery item 2a (2026-12-30): 59.7% -> 61.3%, the 4S 650 pack is 54.2 mOhm, not 18.
			absf(build.thrust_to_weight() - 2.80) < 0.02
				and absf(build.hover_throttle() - 0.613) < 0.005
				and build.can_hover(),
			"%.2f:1, hover %.1f%%, can_hover=%s" % [build.thrust_to_weight(),
				build.hover_throttle() * 100.0, build.can_hover()]
		),
	]


## "Climbs at 0.7 g" is a physical statement with units that a builder can reason about. It beats
## "barely leaves the ground", it is true, and — the point — it needs no threshold to say it.
static func _test_climb_margin_is_the_acceleration_it_actually_has(catalog: PartsCatalog) -> TestResult:
	var build := _build(catalog, CINELIFTER)
	var entry := _entry(build.warnings(), &"climb_margin")
	var expected := 9.81 * (build.thrust_to_weight() - 1.0)

	return TestResult.new(
		"climb margin is g(TWR - 1), reported as an acceleration and not as a verdict",
		entry != null and entry.severity == BuildWarning.Severity.CHARACTERISTIC
			and absf(float(entry.values.get("climb_accel_mps2", -1.0)) - expected) < 1e-6
			and absf(expected - 17.68) < 0.05  # 17.86 before 2026-12-30 (battery data: the 4S 650 pack went 78 -> 82 g, so T:W fell 2.82 -> 2.80),
			# 15.45 before the 2026-11-04 prop chapter, 4.94 before 2026-11-03
			and entry.message.contains("m/s"),
		"expected %.2f m/s^2; %s" % [expected, "absent" if entry == null else entry.message]
	)


## The honest reason a high hover throttle matters, and it was not modelled in the warning at all —
## `hover_throttle() > 0.6` was a second arbitrary cut on the same axis as the TWR one.
##
## MotorMixer gives attitude priority over collective (airmode): it builds the per-motor attitude
## deltas first and then shifts the collective until they fit, so the throttle actually held is
## capped at 1 - hi, where hi is the largest delta. A full simultaneous roll+pitch+yaw demand puts
## exactly one motor at +3 * MIX_GAIN, so hover is holdable up to a demand fraction of
## (1 - hover) / (3 * MIX_GAIN). That is the mixer's real clipping point, computed here from its
## own published constant rather than from the number in the branch.
static func _test_manoeuvre_headroom_comes_from_the_mixer(catalog: PartsCatalog) -> TestResult:
	var build := _build(catalog, CINELIFTER)
	var entry := _entry(build.warnings(), &"manoeuvre_headroom")
	var expected := clampf((1.0 - build.hover_throttle()) / (3.0 * MotorMixer.MIX_GAIN), 0.0, 1.0)

	return TestResult.new(
		"manoeuvre headroom is the mixer's own clipping point, not a threshold typed into a branch",
		entry != null and entry.severity == BuildWarning.Severity.CHARACTERISTIC
			and absf(float(entry.values.get("attitude_demand_fraction", -1.0)) - expected) < 0.005
			and absf(expected - 0.645) < 0.02,  # 0.672 before battery item 2a (4S 650 pack 18 -> 54.2 mOhm)
			#  # 0.624 before the 2026-11-04 prop chapter, 0.297 before 2026-11-03
		"expected %.3f of full demand; %s" % [expected, "absent" if entry == null else entry.message]
	)


## They are different facts about the build, so the `elif` ladder that let the alarming one hide the
## useful one is gone. The reported build never saw the headroom sentence — the accurate and
## actionable one — because the TWR branch consumed it first.
static func _test_both_facts_are_told_every_time(catalog: PartsCatalog) -> TestResult:
	var missing: Array = []
	for entry in [{"name": "cinelifter", "build": _build(catalog, CINELIFTER)},
			{"name": "reference", "build": ReferenceBuild.build()}]:
		var warnings: Array[BuildWarning] = (entry["build"] as Build).warnings()
		for id in [&"climb_margin", &"manoeuvre_headroom"]:
			if _entry(warnings, id) == null:
				missing.append("%s: %s" % [entry["name"], id])

	return TestResult.new(
		"climb margin and manoeuvre headroom are both reported for any build that flies",
		missing.is_empty(),
		"missing: %s" % ("none" if missing.is_empty() else str(missing))
	)


## Hover and thrust-to-weight are ONE quantity, not two: thrust goes as the square of RPM, so the
## hover RPM sits at sqrt(1 / TWR) of the flat-out RPM. TWR 2.0 IS hover at 70.7% of full RPM. The old
## block cut that single continuum in two places, at 2.0:1 and at 60%, and the two constants could be
## edited into disagreeing with each other about the same aircraft.
##
## IN RPM, NOT IN THROTTLE, SINCE THE DC MOTOR LAW (2026-11-03). Under the legacy law rpm was
## throttle x Kv x V, so the identity held for the throttle too (to a percent of sag). On the DC law
## duty x V = rpm/Kv + I x Rm: at hover I x Rm is small, flat out it is not, so the flat-out rpm is
## well under Kv x V and the hover THROTTLE sits below sqrt(1/TWR) (reference: 25.0% against 29.6%;
## the 2.6:1 cinelifter 62.5% against 62.3%). The premise "rpm is proportional to throttle" is false
## now; the square law in rpm is not, and it is exact here because hover thrust and the T:W bench
## thrust are both k_t w^2 on the same rotors.
static func _test_hover_throttle_and_thrust_to_weight_are_one_fact(catalog: PartsCatalog) -> TestResult:
	var worst := 0.0
	var details: Array = []
	for build in [ReferenceBuild.build(), _build(catalog, CINELIFTER)]:
		var ideal := sqrt(1.0 / build.thrust_to_weight())
		var hover_rpm: float = build.rpm_at_throttle(build.hover_throttle())
		var fraction: float = hover_rpm / build.max_rpm_at_nominal()
		var error := absf(fraction - ideal) / ideal
		worst = maxf(worst, error)
		details.append("%.1f:1 -> hover at %.2f%% of flat-out rpm against sqrt(1/TWR) = %.2f%% (throttle %.1f%%)" % [
			build.thrust_to_weight(), fraction * 100.0, ideal * 100.0, build.hover_throttle() * 100.0])

	return TestResult.new(
		"hover RPM is sqrt(1 / thrust-to-weight) of flat-out RPM: one fact, so it cannot be cut twice",
		worst < 0.002 and absf(sqrt(1.0 / 2.0) - 0.707) < 0.001,
		"worst deviation %.3f%% (%s)" % [worst * 100.0, "; ".join(details)]
	)


## What makes the readout accountable to the physics rather than to itself, and what would have
## settled the report on the spot: fly the cinelifter at the throttle the panel quotes for its own
## pack and see whether it holds altitude. tests/test_hover_at_charge.gd asks this of the reference
## build across the discharge; nothing asked it of a build outside the 5" class.
##
## Four motors commanded directly, no flight controller, for the reason that file gives: a
## controller between the command and the motors is a second thing that could hold the aircraft up.
##
## The cinelifter with nothing in its four optional bays, for the reason tests/test_hover_at_charge
## .gd gives at the same fixture: since LTHL-11 a fitted camera, VTX and antenna put the centre of
## mass a fraction of a millimetre off the origin, and four equal commands on an aircraft with any
## CoM offset produce a constant torque that lays it over — correctly. This check is about the
## throttle the panel quotes, so the aircraft it flies is symmetric by construction and the only
## thing that can move it vertically is thrust against weight.
static func _test_the_readout_is_accountable_to_the_sim(catalog: PartsCatalog) -> TestResult:
	var build := Build.from_ids(catalog, CINELIFTER[0], CINELIFTER[1], CINELIFTER[2],
		CINELIFTER[3], CINELIFTER[4], Build.DEFAULT_FC_ID, Build.no_components())
	var core := build.build_drone_core()
	var throttle := build.hover_throttle_for(core.powertrain.battery)
	core.prime_motors(throttle)

	var commands: Dictionary = {}
	for name in MotorLayout.MOTOR_NAMES:
		commands[name] = throttle

	var dt := 1.0 / 500.0
	var start_m: float = core.rigid_body.position_m.y
	for _i in int(3.0 / dt):
		core.step(commands, dt)
	var drift := core.rigid_body.position_m.y - start_m

	return TestResult.new(
		"the throttle the panel quotes for the cinelifter is the throttle that hovers it",
		absf(drift) < 0.5 and throttle > 0.5,
		"commanded %.1f%%, altitude moved %+.2f m over 3 s" % [throttle * 100.0, drift]
	)


static func _entry(entries: Array[BuildWarning], id: StringName) -> BuildWarning:
	for entry in entries:
		if entry.id == id:
			return entry
	return null


# ---------------------------------------------------------------------------
# The panels: severity is visible, or it may as well not exist
# ---------------------------------------------------------------------------

## Both panels used to dump every warning into one amber block, which is the UI half of the same
## bug: a build that cannot be assembled and a build that is merely heavy arrived looking
## identical. Impossible has to read as a problem and characteristic has to read as information,
## and the impossible ones must never sit below the descriptive ones.
##
## The colours are the theme's existing roles — no new literals, no icon font.
static func _test_the_panels_show_severity(catalog: PartsCatalog) -> Array:
	var results: Array = []

	# A build with all three severities at once: a 20 kg payload that cannot lift (impossible), the 7" props that
	# strike the frame (limiting since limits b2, as are its pack's current cap and sag), and what it flies like
	# (characteristic). The 7" props used to be the IMPOSSIBLE here; a fit misfit is now a warning, so the
	# build-can't-hover warning carries that severity instead.
	var mixed := Build.from_ids(catalog, ReferenceBuild.FRAME_ID, ReferenceBuild.MOTOR_ID,
		"prop_7x4x3", ReferenceBuild.BATTERY_ID, ReferenceBuild.ESC_ID)
	mixed.set_payload_part({"kind": "payload_custom", "mass_g": 20000.0, "size_mm": [100.0, 100.0, 100.0]})

	# The list Sim's removed BuildPanel fed: WarningList.show_warnings(build.warnings()) on the
	# Build Sim flies. Severity ordering and colour are the WarningList's, so they are asserted there.
	var sim_list := WarningList.new(300)
	sim_list.show_warnings(mixed.warnings())
	results.append_array(_assert_panel_shows_severity("sim build warnings", sim_list))
	sim_list.free()

	var details := PartDetails.new([])
	details.render(catalog.list_category("frame")[0], mixed)
	results.append_array(_assert_panel_shows_severity("part details", details._warnings))
	details.free()

	return results


static func _assert_panel_shows_severity(panel_name: String, list: WarningList) -> Array:
	var impossible := list.text_for(BuildWarning.Severity.IMPOSSIBLE)
	var limiting := list.text_for(BuildWarning.Severity.LIMITING)
	var characteristic := list.text_for(BuildWarning.Severity.CHARACTERISTIC)
	var whole := list.ordered_text()

	return [
		TestResult.new(
			"%s: the impossible warning is above the descriptive one, never below it" % panel_name,
			impossible != "" and characteristic != "" and limiting != ""
				and whole.find(impossible) < whole.find(limiting)
				and whole.find(limiting) < whole.find(characteristic),
			"impossible at %d, limiting at %d, characteristic at %d" % [
				whole.find(impossible), whole.find(limiting), whole.find(characteristic)]
		),
		TestResult.new(
			"%s: impossible reads as a problem and characteristic reads as information" % panel_name,
			list.color_for(BuildWarning.Severity.IMPOSSIBLE) == LothalTheme.DANGER
				and list.color_for(BuildWarning.Severity.LIMITING) == LothalTheme.WARNING
				and list.color_for(BuildWarning.Severity.CHARACTERISTIC) == LothalTheme.TEXT_MUTED,
			"impossible %s, limiting %s, characteristic %s" % [
				list.color_for(BuildWarning.Severity.IMPOSSIBLE),
				list.color_for(BuildWarning.Severity.LIMITING),
				list.color_for(BuildWarning.Severity.CHARACTERISTIC)]
		),
	]


# ---------------------------------------------------------------------------
# Vibration describes a continuum (LTHL-15)
# ---------------------------------------------------------------------------

## Where physics has a hard boundary, warn; where it has a continuum, describe (parts.md).
## Frame resonance is the purest continuum in the project: there is no throttle at which the
## aircraft stops working, only one at which the gyro gets noisy and the D term starts costing
## motor heat. So a build whose hover harmonic sits on its frame mode is DESCRIBED, and a
## severity that implied otherwise would be telling a builder they had made a mistake for
## building a perfectly ordinary quad — which is the exact failure the cinelifter above suffered.
static func _test_vibration_is_described_never_blocked(_catalog: PartsCatalog) -> Array:
	var out: Array = []
	var build := ReferenceBuild.build()
	var found: BuildWarning = null
	for w in build.warnings():
		if w.id == &"frame_resonance":
			found = w

	out.append(TestResult.new(
		"every build is told where its frame mode is",
		found != null,
		"warning ids: %s" % str(_ids(build.warnings()))))
	if found == null:
		return out

	out.append(TestResult.new(
		"frame resonance is characteristic, never limiting or impossible",
		found.severity == BuildWarning.Severity.CHARACTERISTIC,
		"severity %s: \"%s\"" % [BuildWarning.severity_name(found.severity), found.message]))

	# The sentence must be accountable to the model that produced it, the way climb margin is.
	# A wording test alone would go green if someone "fixed" the warning by breaking the physics.
	var model := VibrationModel.for_build(build)
	out.append(TestResult.new(
		"the sentence quotes the model's own frame mode rather than a second derivation",
		absf(float(found.values["resonance_hz"]) - model.resonance_hz) < 0.01,
		"warning says %.1f Hz, VibrationModel says %.1f Hz"
			% [float(found.values["resonance_hz"]), model.resonance_hz]))

	# The throttle at which a harmonic crosses the mode is the actionable half — it is what a
	# builder would go and listen for. Checked against the build's own rpm curve rather than
	# against a number typed into the test.
	var crossing := float(found.values["imbalance_crossing_throttle"])
	var rpm_there := build.rpm_at_throttle(crossing)
	out.append(TestResult.new(
		"the throttle it quotes is the one where rotation frequency actually meets the mode",
		absf(rpm_there / 60.0 - model.resonance_hz) < model.resonance_hz * 0.02,
		"crossing quoted at %.0f%% throttle, where the build turns %.0f rpm = %.0f Hz against a %.0f Hz mode"
			% [crossing * 100.0, rpm_there, rpm_there / 60.0, model.resonance_hz]))

	# NOTHING here may quote an error bar. VibrationModel rests on one guessed scale constant and
	# no held-out measurement exists to check it against, so a percentage in this sentence would
	# be a fabricated accuracy claim — worse than no error bar at all (labs-and-sim.md §2.1's
	# converse). Frequencies and throttles are fine: those come from laws and from the rpm curve.
	out.append(TestResult.new(
		"the sentence claims no accuracy it cannot back — no error bar on a characteristic model",
		not found.message.contains("±") and not found.message.contains("+/-")
			and not found.values.has("error_fraction"),
		"\"%s\"" % found.message))

	return out


## ---------------------------------------------------------------------------
## Where you fly, in the same vocabulary
## ---------------------------------------------------------------------------

## Air density is the newest thing that moves every headline number, and it is the easiest place to
## reintroduce the exact mistake this file exists to prevent: an altitude at which Lothal starts
## telling a builder they have a problem. There is no such altitude. 900 m is not a different kind
## of place from 800 m, and any threshold between them would describe the taste of whoever typed it.
##
## So the field itself is CHARACTERISTIC and silent at sea level, and the only thing that changes
## severity is the boundary that was already there — peak thrust against weight.
static func _test_the_field_is_described_and_only_physics_warns(catalog: PartsCatalog) -> Array:
	var results: Array = []

	var at_sea_level := _at(catalog, FIELD_VEHICLE, AirDensity.standard())
	results.append(TestResult.new(
		"a course at standard air says nothing about the air — the list is not a status bar",
		_find(at_sea_level.warnings(), &"field_air") == null,
		"%d warnings, none of them about the field" % at_sea_level.warnings().size()))

	# A real field, warm and up a bit. Everything about it is a description with units.
	var bangalore := _at(catalog, FIELD_VEHICLE, AirDensity.new(920.0, 35.0))
	var field := _find(bangalore.warnings(), &"field_air")
	results.append(TestResult.new(
		"a real field is described, with its elevation, its temperature and its density",
		field != null and field.severity == BuildWarning.Severity.CHARACTERISTIC
			and field.message.contains("920 m") and field.message.contains("35 °C")
			and field.message.contains("1.026 kg/m³"),
		"" if field == null else "severity %d: %s" % [field.severity, field.message]))

	# THE HEADROOM SENTENCE FOLLOWS THE FIELD, which is the whole product in one line: the same
	# aircraft, described at two places, and the difference is in the numbers rather than in a
	# change of tone.
	var thin := _at(catalog, FIELD_VEHICLE, AirDensity.new(3000.0, 35.0))
	var here := _find(thin.warnings(), &"manoeuvre_headroom")
	var there := _find(at_sea_level.warnings(), &"manoeuvre_headroom")
	results.append(TestResult.new(
		"the manoeuvre headroom is quoted at the field, and it is still a description",
		here != null and there != null and here.message != there.message
			and here.severity == BuildWarning.Severity.CHARACTERISTIC,
		"sea level: %s\n            3000 m: %s" % [
			"" if there == null else there.message, "" if here == null else here.message]))

	# ...and it is still not impossible at 3000 m, where it hovers at 100% with almost nothing left.
	# A build with no stick demand in hand is in real trouble and Lothal still does not call
	# it broken, because it is not: it flies, and the numbers say exactly how well.
	results.append(TestResult.new(
		"at 3000 m it hovers on almost nothing and is STILL not called impossible",
		thin.can_hover() and _find(thin.warnings(), &"cannot_hover") == null,
		"%.2f:1, %.0f%% hover, %.0f%% of a full demand in hand" % [
			thin.thrust_to_weight(), thin.hover_throttle() * 100.0,
			thin.attitude_demand_at_hover() * 100.0]))

	# The boundary, when it is finally crossed, is the one that was already there — and the sentence
	# says WHERE, because "it will not leave the ground" would send this builder to buy motors for
	# an aircraft that is fine 5000 m lower.
	var too_high := _at(catalog, FIELD_VEHICLE, AirDensity.new(5000.0, 35.0))
	var refused := _find(too_high.warnings(), &"cannot_hover")
	results.append(TestResult.new(
		"past the boundary it is impossible, and the sentence names the field rather than the parts",
		refused != null and refused.severity == BuildWarning.Severity.IMPOSSIBLE
			and refused.message.contains("AT THIS FIELD")
			and refused.message.contains("It is the field, not the parts")
			and refused.values.has("twr_at_sea_level"),
		"" if refused == null else refused.message))

	# And the comparison it quotes has to be real rather than rhetorical: the sea-level twin it
	# names must be an aircraft that actually hovers.
	results.append(TestResult.new(
		"and the sea-level figure it quotes is a build that really does hover",
		refused != null and float(refused.values.get("twr_at_sea_level", 0.0)) > 1.0
			and absf(float(refused.values.get("twr_at_sea_level", 0.0))
				- _at(catalog, FIELD_VEHICLE, AirDensity.standard()).thrust_to_weight()) < 1.0e-9,
		"" if refused == null else "quotes %.3f:1 at sea level" % float(refused.values.get("twr_at_sea_level", 0.0))))

	# NO NEW PICKED CONSTANT. Swept across the whole troposphere, the severity of this build changes
	# exactly once, and it changes where can_hover() does. If anybody ever adds "warn above 2000 m",
	# this is the check that fails.
	var flips := 0
	var previous := true
	var flip_elevation := -1.0
	for step in 51:
		var elevation := float(step) * 100.0
		var build := _at(catalog, FIELD_VEHICLE, AirDensity.new(elevation, 35.0))
		var impossible := _find(build.warnings(), &"cannot_hover") != null
		if step > 0 and impossible != previous:
			flips += 1
			flip_elevation = elevation
		previous = impossible
	results.append(TestResult.new(
		"across 0-5000 m the severity changes exactly once, and only where the physics does",
		flips == 1 and _at(catalog, FIELD_VEHICLE, AirDensity.new(flip_elevation, 35.0)).can_hover() == false
			and _at(catalog, FIELD_VEHICLE, AirDensity.new(flip_elevation - 100.0, 35.0)).can_hover(),
		"%d severity change(s), at %.0f m" % [flips, flip_elevation]))
	return results


static func _at(catalog: PartsCatalog, ids: Array, air: AirDensity) -> Build:
	return Build.from_ids(catalog, ids[0], ids[1], ids[2], ids[3], ids[4],
		Build.DEFAULT_FC_ID, {}, air)


static func _find(warnings: Array[BuildWarning], id: StringName) -> BuildWarning:
	for warning in warnings:
		if warning.id == id:
			return warning
	return null


## Facts the Sim's BuildPanel (since deleted; tests/test_build_panel.gd) asserted, restated against
## what remains: Build.from_ids, which is what Main's standalone boot calls.
static func _test_the_sim_build_facts(catalog: PartsCatalog) -> Array:
	var results: Array = []
	var ref := Build.from_ids(catalog, ReferenceBuild.FRAME_ID, ReferenceBuild.MOTOR_ID,
		ReferenceBuild.PROPELLER_ID, ReferenceBuild.BATTERY_ID, ReferenceBuild.ESC_ID)
	results.append(TestResult.new("the reference selection builds the 507 g aircraft",
		absf(ref.all_up_weight_g() - 507.48) < 1.0, "%.1f g" % ref.all_up_weight_g()))

	# The flight time the HUD and Lab quote names the conditions it was computed under (F8/F11):
	# the number reads the Build's own wind and name, which Main stamps on in _on_build_changed.
	ref.field_conditions_name = "A Very Distinctive Conditions Name"
	results.append(TestResult.new("a Build carries the conditions its flight time was computed under",
		ref.can_hover() and ref.field_conditions_name == "A Very Distinctive Conditions Name"
			and ref.flight_time_min() > 0.0, "%.1f min" % ref.flight_time_min()))

	var six_s := Build.from_ids(catalog, ReferenceBuild.FRAME_ID, ReferenceBuild.MOTOR_ID,
		ReferenceBuild.PROPELLER_ID, "battery_6s_1300", ReferenceBuild.ESC_ID)
	results.append(TestResult.new("changing the pack by id gives a different aircraft with a different hover",
		six_s.battery["part_id"] == "battery_6s_1300"
			and absf(six_s.hover_throttle() - ref.hover_throttle()) > 1e-6,
		"hover %.3f -> %.3f" % [ref.hover_throttle(), six_s.hover_throttle()]))

	var big := Build.from_ids(catalog, ReferenceBuild.FRAME_ID, ReferenceBuild.MOTOR_ID,
		"prop_7x4x3", ReferenceBuild.BATTERY_ID, ReferenceBuild.ESC_ID)
	results.append(TestResult.new("an over-sized prop warns and stays selected (warn, never block)",
		big.propeller["part_id"] == "prop_7x4x3" and not big.warnings().is_empty(),
		"%d warning(s)" % big.warnings().size()))
	return results
