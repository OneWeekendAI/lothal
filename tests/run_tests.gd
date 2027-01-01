extends SceneTree
## Headless test runner: godot --headless --script res://tests/run_tests.gd
## Orchestrates each test module and prints PASS/FAIL per week1.md's Day 2 gate:
## all seven checks must print PASS before Day 3 (wiring into 3D) may begin.
##
## Each suite's results print as that suite finishes rather than being collected and
## dumped at the end, so a suite that hangs or crashes names itself instead of leaving
## the runner silent.

const SUITES := ["trust tools", "material strengths", "any part core", "top speed", "any part view", "any part mcp", "prop page fit", "prop capability", "prop pin", "prop gap", "twist flies", "prop tunnel", "prop balance", "prop structure", "prop export", "class picker", "realistic parts", "asset ledger", "realistic props", "wire tubes", "bmp classes", "design space", "projects nav", "design picking", "design swap", "limits b1", "limits b2", "limits b3", "limits b4", "limits b5", "limits b5 creators", "side swap", "part colour", "frame edits design", "frame edits ui", "frame undo", "sheet fit", "frame added flies", "shape draft", "screen fixes", "part sheet", "part sheet tabs a", "part sheet tabs b", "part sheet tabs c", "shape walks a", "shape walks b", "frame shape", "frame sheet io", "frame figures", "frame text", "blade tab", "bench tab", "harness tab", "config tab", "fit tab", "print tab", "custom tiles", "flights sheet", "open projects", "design shelf", "design shelf ui", "ui overlap", "design buzzer", "design gps", "design guard", "mounts connector", "capacitor choice", "straps harness", "weigh sheet", "ui templates", "battery card", "pack can hold", "pack load", "pack temp", "pack cells", "pack map", "pack one answer", "pack fixes", "pack tests tab", "field provenance", "part filter", "frame gen", "frame docs", "frame constants", "frame swap", "frame look", "callouts", "warning pins", "callout look", "label toggle", "design file", "design file ui", "save reopen", "one door", "sim chrome", "sim drone model", "sim visual", "sim perf", "b4 live weather", "b5 camera debris", "sim math", "one build", "watch door", "watch card", "fly feedback", "button states", "identity", "coaxial build", "mass properties", "mass positions", "hover", "torque signs", "torque reference", "hover stability",
	"rate step response", "rate mode release", "translation", "parts system", "details footers",
	"gate course", "site", "fingerprint survival", "terrain", "terrain mesh", "obstacles", "collisions", "turtle mode", "ground authority", "real files", "conditions", "field room", "field ds", "studio ds", "no old ui", "course library", "course warnings", "hud", "keyboard throttle", "observables", "rotor synth",
	"frame model", "mount points", "stack mesh", "battery mount", "motor mesh", "propeller mesh", "airframe", "mounting",
	"assembly tweaks", "prop rotation", "lab", "powertrain", "bench", "validation", "build validation",
	"battery rail", "survey kit parts", "survey matrix", "survey bom", "battery model", "preset pack pin", "cell library", "battery data", "motor dc", "motor configs", "motor designer", "prop designer", "motor detail mesh", "motor bench", "motor pickers", "motor sheet", "designed motors", "motor presets", "motor current", "pack design", "designed packs", "pack bench", "pack designer", "battery audit", "battery density", "drag range", "designed pack flies", "heavy pack", "heavy motor", "heavy audit", "heavy data gaps", "blade torque", "pack sheet", "hover at charge", "pack current limit", "charge readouts", "esc", "esc bench", "frame bench", "pack charge", "battery mesh", "component mesh", "fpv view", "fpv lens",
	"yaw authority", "gyro", "attitude estimator", "vbat compensation", "wind", "wind numbers", "r16 wind", "r21 field look", "motor mixer", "control path", "stick release", "warnings", "build warnings", "warning rows", "section list",
	"flight controller", "rate tune", "catalog tuning", "pid tunes", "vibration", "frame mode", "forward flight", "vrs", "air density", "flight recorder", "studio", "spectrum",
	"custom frames", "custom motors", "custom propellers", "custom escs", "custom flight controllers", "electronics parts", "electronics ui", "custom parts ui", "update check", "rust constants", "room host", "project", "project menu", "project container", "project wiring", "projects delete", "project trash", "mcp", "mcp e2e", "mcp parity", "mcp coverage", "mcp reads", "mcp gaps", "suggestions",
	"polygon props", "control effectiveness", "frame materials", "hardware mass", "hardware strength",
	"airframe document", "airframe properties", "frame layouts", "frame export", "frame import", "airframe room", "arm beam", "arm section", "tube beam", "tube strength", "tube ops", "tube 3d", "arm seat", "heavy tube default", "overlap 3d", "tube facts", "tube ui", "tube arms tab", "tube ui full", "tube hub pins", "design labels", "arm profile", "frame edits", "fitted frame", "flown arm", "drawn frame persists", "frame plan editor", "frame workbench", "plate mesh", "airframe tabs", "frame tests tab", "fit spots view", "fit space", "electronics protection", "frame air", "frame air ui", "frame goals", "frame goals ui", "real tests", "care", "care ui", "real tests ui", "weight saver", "weight saver ui", "mount isolation", "vibration map", "field page",
	"propeller document", "blade geometry", "blade aero", "blade room", "bemt", "bemt converge", "calibration", "bemt forward", "propulsion panel", "motor spin up", "esc dynamics", "soft mount", "bemt ratios", "prop guard", "guard mesh", "planform edits", "authored blade", "stl writer", "propulsion export", "guard row", "mount row", "camera view",
	"wire gauge", "power parts", "harness", "harness checks", "class leads", "power room",
	"control parts", "control components", "component registration", "control persistence", "control warnings", "custom control components", "config motors", "config ports", "config failsafe", "config arming", "config rates", "config sheet",
	"camera tilt", "video warnings", "video panel",
	"arm guard", "camera mount", "antenna mount", "printed export", "printed divergence", "fabrication", "gps mast", "battery pad", "straps pads", "stack mount", "ready to cut", "arm strength", "arm clamp", "arm all", "push cases", "push more", "crash cases", "crash screen", "joint strength", "joints screen", "body plates", "body screen", "body live", "arm free length", "strength map", "stl bodies", "printed infill", "printed drawn", "camera cage", "build sheet", "design build sheet", "payload", "payload position", "r17 realism", "heavy lift", "heavy lift x4", "arm count pin", "arm count 3d", "arm count hold", "arm count motor out", "coax motor out", "coax motor out sim", "arm count warnings", "arm matrix", "custom class", "custom class ui", "custom class design", "sim parts", "ground contact", "hover start", "any motor count", "feedback fixes",
	"sim end states", "flight controls", "airframe page", "config page", "control page", "power page", "printed page", "propulsion page", "video page", "b5 damage shake", "video link", "export leaks", "f100 batch a", "f100 b3 camera", "f100 b1 carbon", "f100 b4 placement", "f100 c crash", "f100 d1 goals", "f100 goal picker", "f100 d2 clearance", "f100 d3 tolerances", "cut ready", "cut ready ui", "hardware look", "build guide", "build guide ui", "printed frames", "printed frames ui", "weight rules", "weight rules ui"]

const NO_SUITE_SENTINEL := "__none__"
const ScriptErrorWatch := preload("res://tests/script_error_watch.gd")
var _watch := ScriptErrorWatch.new()

## The suites read and write `user://` (custom_parts.json, courses, designs ...), which is the builder's real folder.
## `user://` is fixed when the engine starts, so isolating means starting the engine again with a scratch HOME. The
## first run re-launches itself that way, relays the child's output as it grows and exits with its code.
## LOTHAL_TEST_ISOLATED marks the child (and any wrapper script that already made its own scratch HOME).
const ISOLATED_ENV := "LOTHAL_TEST_ISOLATED"
const HOME_PREFIX := "lothal-test-home-"


static func _shell_quote(a: String) -> String:
	return "'" + a.replace("'", "'\\''") + "'"


## True when this process was only the parent: the child ran the suites and quit() has been called.
func _relaunch_isolated() -> bool:
	if OS.get_environment(ISOLATED_ENV) != "":
		return false
	var home := "/tmp/%s%d" % [HOME_PREFIX, OS.get_process_id()]
	DirAccess.make_dir_recursive_absolute(home + "/xdg")
	var args: Array[String] = []
	# get_cmdline_args() drops the engine's own flags: without these the child opened a window (and, being windowed,
	# never quit) and ran from whatever directory the shell was in.
	if DisplayServer.get_name() == "headless":
		args.append("--headless")
	args.append("--path")
	args.append(ProjectSettings.globalize_path("res://"))
	for a in OS.get_cmdline_args():
		args.append(a)
	args.append("--")
	for a in OS.get_cmdline_user_args():
		args.append(a)
	var quoted: Array[String] = []
	for a in args:
		quoted.append(_shell_quote(a))
	var log_path := home + "/run.log"
	var code_path := home + "/code"
	var cmd := "/usr/bin/env HOME=%s XDG_DATA_HOME=%s %s=1 %s %s > %s 2>&1; echo $? > %s" % [
		_shell_quote(home), _shell_quote(home + "/xdg"), ISOLATED_ENV, _shell_quote(OS.get_executable_path()),
		" ".join(quoted), _shell_quote(log_path), _shell_quote(code_path)]
	var pid := OS.create_process("/bin/sh", ["-c", cmd])
	if pid <= 0:
		print("[FAIL] could not start the isolated child run")
		quit(1)
		return true
	var offset := 0
	var done := false
	while true:
		var running := OS.is_process_running(pid)
		var f := FileAccess.open(log_path, FileAccess.READ)
		if f != null:
			var size := f.get_length()
			if size > offset:
				f.seek(offset)
				printraw(f.get_buffer(size - offset).get_string_from_utf8())
				offset = size
		if not running:
			if done:
				break
			done = true  # one more pass to drain what was written just before it exited
			continue
		OS.delay_msec(200)
	var code := int(FileAccess.get_file_as_string(code_path).strip_edges())
	# Scratch folder only (its name carries this prefix and this pid); the builder's real folder is never named here.
	if home.begins_with("/tmp/" + HOME_PREFIX):
		OS.execute("/bin/rm", ["-rf", home])
	print("[runner] ran in an isolated HOME; exit %d" % code)
	quit(code)
	return true


func _init() -> void:
	if _relaunch_isolated():
		return
	OS.add_logger(_watch)
	var total := 0
	var fail_count := 0
	# The child of _relaunch_isolated must really be on a scratch `user://`: if not, everything below would read the
	# builder's own custom_parts.json again, and say nothing.
	if OS.get_environment(ISOLATED_ENV) == "1":
		var user_dir := ProjectSettings.globalize_path("user://")
		var isolated := user_dir.contains(HOME_PREFIX) and not FileAccess.file_exists("user://custom_parts.json")
		total += 1
		print("[%s] runner: tests run on a scratch user:// (%s)" % ["PASS" if isolated else "FAIL", user_dir])
		if not isolated:
			fail_count += 1

	# `-- only=a|b|c` runs just those suites from SUITES (the tail runs below still follow): for bisecting
	# which earlier suite leaves state behind that stalls a later one.
	var only := PackedStringArray()
	# `-- notail` skips the tail runs below (tools/run_tests_parallel.sh runs them in exactly one worker).
	var no_tail := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5).split("|")
		elif a == "notail":
			no_tail = true
	# A filter that names no suite must FAIL, never print "ALL 0 TESTS PASSED": a typo (`material_strengths` for
	# `material strengths`) ran nothing and looked green. `__none__` is the one sentinel run_tests_parallel.sh sends to
	# a worker that owns only the tail; it is accepted only when the tail runs.
	var unknown: Array[String] = []
	for wanted in only:
		if wanted == NO_SUITE_SENTINEL and not no_tail:
			continue
		if not (wanted in SUITES):
			unknown.append(wanted)
	if not only.is_empty() and (not unknown.is_empty() or (only.size() == 1 and only[0] == NO_SUITE_SENTINEL and no_tail)):
		var shown := "|".join(only)
		print("[FAIL] only=%s matches no suite named %s (suite names have spaces, e.g. \"material strengths\")" % [shown, ", ".join(unknown) if not unknown.is_empty() else shown])
		print("[runner] 1 filter problem; exiting 1")
		quit(1)
		return
	for suite_name in SUITES:
		if not only.is_empty() and not (suite_name in only):
			continue
		# A start line, so a slow suite (tests/test_one_door.gd opens a whole DesignApp per drone class, ~30 s
		# each, minutes of silence) names itself instead of looking like a hang after the previous suite.
		print("[start] %s" % suite_name)
		var suite_t0 := Time.get_ticks_msec()
		var results: Array = await _run_suite(suite_name)
		# Wall time per suite, read by tools/run_tests_parallel.sh to balance shards next run.
		print("[time] %s | %.1f" % [suite_name, (Time.get_ticks_msec() - suite_t0) / 1000.0])
		print("[suite] %s" % suite_name)
		var script_errors := _script_errors("suite \"%s\"" % suite_name)
		fail_count += script_errors
		total += script_errors
		# A suite that returns nothing has crashed, or its class failed to register. Left
		# unchecked that reads as zero failures, and the runner cheerfully reports success
		# for tests it never ran — the one outcome a test runner must never produce.
		if results.is_empty():
			fail_count += 1
			total += 1
			print("[FAIL] suite \"%s\" produced no results (crashed, or class not registered)" % suite_name)
			continue

		for result in results:
			var status: String = "PASS" if result.passed else "FAIL"
			if not result.passed:
				fail_count += 1
			total += 1
			print("[%s] %s (%s)" % [status, result.name, result.detail])

	if no_tail:
		print("")
		print("ALL %d TESTS PASSED" % total if fail_count == 0 else "%d/%d TESTS FAILED" % [fail_count, total])
		print("[runner] run_tests.gd reached the end of _init(); exiting %d" % (1 if fail_count > 0 else 0))
		quit(1 if fail_count > 0 else 0)
		return

	var tail_t0 := Time.get_ticks_msec()
	print("[suite] @tail")  # so tools/run_tests_parallel.py counts the tail's checks as the tail's
	# The drawn-build open path, for the same reason and under the same Ruling-71 containment: it
	# needs a shell whose `_ready` has wired the rails, which takes a tree and frames.
	var disk_returned: Variant = await _call_disk_changes_run()
	var disk_results: Array = disk_returned if disk_returned is Array else []
	if disk_results.is_empty():
		fail_count += 1
		total += 1
		print("[FAIL] suite \"disk changes\" produced no results (crashed, or class not registered)")
	for result in disk_results:
		var status: String = "PASS" if result.passed else "FAIL"
		if not result.passed:
			fail_count += 1
		total += 1
		print("[%s] %s (%s)" % [status, result.name, result.detail])

	var pickers_returned: Variant = await _call_pickers_run()
	var pickers_results: Array = pickers_returned if pickers_returned is Array else []
	if pickers_results.is_empty():
		fail_count += 1
		total += 1
		print("[FAIL] suite \"shell pickers\" produced no results (crashed, or class not registered)")
	for result in pickers_results:
		var status: String = "PASS" if result.passed else "FAIL"
		if not result.passed:
			fail_count += 1
		total += 1
		print("[%s] %s (%s)" % [status, result.name, result.detail])

	var columns_returned: Variant = await _call_columns_run()
	var columns_results: Array = columns_returned if columns_returned is Array else []
	if columns_results.is_empty():
		fail_count += 1
		total += 1
		print("[FAIL] suite \"projects columns\" produced no results (crashed, or class not registered)")
	for result in columns_results:
		var status: String = "PASS" if result.passed else "FAIL"
		if not result.passed:
			fail_count += 1
		total += 1
		print("[%s] %s (%s)" % [status, result.name, result.detail])

	var app_returned: Variant = await _call_design_app_run()
	var app_results: Array = app_returned if app_returned is Array else []
	if app_results.is_empty():
		fail_count += 1
		total += 1
		print("[FAIL] suite \"design app\" produced no results (crashed, or class not registered)")
	for result in app_results:
		var status: String = "PASS" if result.passed else "FAIL"
		if not result.passed:
			fail_count += 1
		total += 1
		print("[%s] %s (%s)" % [status, result.name, result.detail])

	var tail_errors := _script_errors("the tail")
	fail_count += tail_errors
	total += tail_errors
	print("[time] @tail | %.1f" % ((Time.get_ticks_msec() - tail_t0) / 1000.0))
	print("")
	if fail_count == 0:
		print("ALL %d TESTS PASSED" % total)
	else:
		print("%d/%d TESTS FAILED" % [fail_count, total])

	# RULING 71. The last line the runner prints, on every path, pass or fail. A log that ends
	# WITHOUT it was cut off mid-run — the process hung, or was terminated by the watchdog in
	# `tools/run_tests_safe.sh`; a log that ends WITH it ran to completion and was merely truncated
	# afterwards (Godot's exit-time RID-leak warnings routinely bury the total, which is why the
	# count is grepped and not tailed). Without this marker those two cases look identical, and
	# telling them apart was costing a re-run every time.
	print("[runner] run_tests.gd reached the end of _init(); exiting %d" % (1 if fail_count > 0 else 0))
	quit(1 if fail_count > 0 else 0)

## Script errors heard since the last call, each printed as a failed check: the suite that raised one was cut short.
func _script_errors(where: String) -> int:
	var errors := _watch.drain()
	for e in errors:
		print("[FAIL] %s raised a script error, so its checks were cut short (%s)" % [where, e])
	return errors.size()


func _call_pickers_run() -> Variant:
	return await TestShellPickers.run(self)


func _call_design_app_run() -> Variant:
	return await TestDesignApp.run(self)


func _call_columns_run() -> Variant:
	return await TestProjectsColumns.run(self)


func _call_disk_changes_run() -> Variant:
	return await TestDiskChanges.run(self)


## EVERY SUITE IS DISPATCHED FROM HERE, AND THAT IS STRUCTURAL — NOT TIDINESS. Ruling 71.
##
## A GDScript runtime error aborts the function it is raised in and lets the CALLER resume with
## that function's return-type default. All ~160 `run()` calls below are therefore contained: an
## abort in any of them kills THIS function, `_init()` resumes with an empty `Array`, and
## `:34-39` reports a loud `[FAIL]` naming the suite. Inline the `match` into `_init()` — an
## obvious tidy-up, and it looks like one — and the same abort takes `_init()` with it, `quit()`
## is never reached, and the full suite hangs for ever. Nothing else in this file states that
## dependency, which is why it is stated here. Do not inline this dispatch.
## Frame undo: the headless cases, then the real-key cases in the tree (TestFrameUndoKeys).
func _frame_undo_all() -> Array:
	var all: Array = TestFrameUndo.run()
	all.append_array(await TestFrameUndoKeys.run(self))
	return all


func _run_suite(suite_name: String) -> Array:
	match suite_name:
		# F9 — terrain and wind in the lap fingerprint, and the pre-field best laps proved to survive it
		"fingerprint survival": return TestFingerprintSurvival.run()
		# F3 (plans/2026-09-21-field-room-plan.md). The shape vocabulary and height_at — pure, analytic, nothing drawn.
		"terrain": return TestTerrain.run()
		# F5 — the mesh and collider, drawn and rebuilt from one description (Terrain.height_at)
		"terrain mesh": return TestTerrainMesh.run()
		# F6 — obstacles: vocabulary, placement on the terrain, collision, the three new warnings
		"obstacles": return TestObstacles.run()
		# R1.1 — real collisions, impact speed, prop damage
		"collisions": return TestCollisions.run()
		# Owner report: stuck upside down. Turtle mode (Betaflight flip over after crash)
		"turtle mode": return TestTurtleMode.run()
		# F4 — terrain is the ground authority
		"ground authority": return TestGroundAuthority.run()
		# F4 review round 2 — the hold that puts a builder's files back after an abort
		"real files": return TestRealFiles.run()
		"airframe tabs": return TestAirframeTabs.run()
		# Lab dock, Airframe section: the item pages' plan drawing and their numbers + Why? view.
		# Lab dock, Propulsion section: the shared figures behind rows, page numbers and charts.
		# Lab dock, Power section: the shared figures behind rows, page numbers and charts.
		# Lab dock, Control section: the shared figures behind rows, page numbers and drawings.
		# Lab dock, Video section: the shared figures behind rows, page numbers and drawings.
		# Lab dock, Config section: the shared figures behind rows, page numbers and drawings.
		# Lab dock, Printed section: one row per printed part; the figures behind rows, numbers, drawings.
		# Lab dock, Field section: the shared figures behind rows, page numbers and course warnings.
		"camera view": return TestCameraView.run()
		# The Heavy Lift X8 class: seed resolves, eight motors hover it, the model is its own.
		"heavy lift": return TestHeavyLift.run()
		"heavy lift x4": return TestHeavyLiftX4.run()
		"arm count pin": return TestArmCountQuadPin.run()
		"arm count 3d": return TestArmCount3d.run()
		"arm count hold": return TestArmCountHold.run()
		"arm count motor out": return TestArmCountMotorOut.run()
		"coax motor out": return TestCoaxMotorOut.run()
		"coax motor out sim": return await TestCoaxMotorOutSim.run(self)
		"arm count warnings": return TestArmCountWarnings.run()
		"any part core": return TestAnyPartCore.run()
		"any part view": return TestAnyPartView.run()
		"any part mcp": return TestAnyPartMcp.run()
		"arm matrix": return TestArmMatrix.run()
		"custom class": return TestCustomClass.run()
		"custom class ui": return await TestCustomClassUi.run(self)
		"custom class design": return TestCustomClassDesign.run()
		"ground contact": return await TestGroundContact.run(self)
		"any motor count": return TestAnyMotorCount.run()
		"hover start": return await TestHoverStart.run(self)
		"sim parts": return TestSimParts.run()
		"feedback fixes": return TestFeedbackFixes.run()
		# QC3: the dock lost nothing — every action the three retired clusters offered, by name.
		# PW1 (plans/2026-09-10-power-room-plan.md). Pure data and pure code — no UI, no physics.
		"wire gauge": return TestWireGauge.run()
		"power parts": return TestPowerParts.run()
		# C1 (plans/2026-09-12-control-room-plan.md). Pure data — gps.json, buzzers.json and the
		# loader branch that refuses a row declaring the wrong category.
		# C4: the five registrations a new category touches, asserted together and per component.
		"component registration": return TestComponentRegistration.run()
		# C5: gps and buzzer across a save and a reopen, incl. the pre-existence fixture.
		"control persistence": return TestControlPersistence.run()
		"custom control components": return TestCustomControlComponents.run()
		# C6: ControlPlausibility, LinkDetails and the GPS mast field.
		"control warnings": return TestControlWarnings.run()
		# C2: spin direction from the build, one accessor, today's constants pinned as the default.
		"config motors": return TestConfigMotors.run()
		# C3: the motor map drawn on the aircraft, and the props-in/props-out control behind it.
		# C5: the supply side of the port budget — uart_range, the typed override, the provenance.
		"config ports": return TestConfigPorts.run()
		# C6: the failsafe panel and the three checks predictable from a build.
		"config failsafe": return TestConfigFailsafe.run()
		# C7: the teaching half of §4.4 — the arming list, in the firmware's own flag names.
		"config arming": return TestConfigArming.run()
		# C8: rates and modes, and the sim-versus-real max-rate statement.
		"config rates": return TestConfigRates.run()
		# C9: the config sheet — the artifact that leaves the room.
		"config sheet": return TestConfigSheet.run()
		"control parts": return TestControlParts.run()
		"control components": return TestControlComponents.run()
		"harness": return TestHarness.run()
		"harness checks": return TestHarnessChecks.run()
		"class leads": return TestClassLeads.run()
		"power room": return TestPowerRoom.run()
		# Printed-room PR0 (plans/2026-09-14-printed-room-plan.md).
		# PR1: the arm guard — geometry, refusal, clearance, opt-in mass, drawn = exported.
		"arm guard": return TestArmGuard.run()
		# PR2: the camera mount — a cheek at the tilt, a per-drone plate gap, refusal, no mass.
		"camera mount": return TestCameraMount.run()
		# PR3: the antenna mount — rings, bar, a tube at the whip's lean, labelled standoff guesses.
		"antenna mount": return TestAntennaMount.run()
		# PR4: every printed part into the drone's printed/ with a print record; refusals refuse only themselves.
		"printed export": return TestPrintedExport.run()
		# PR5: on open, a printed part that no longer matches what the build generates is said, with why.
		"printed divergence": return TestPrintedDivergence.run()
		# PR9: printable vs bought, per catalog entry (W1P.2) — no shipped value invented.
		"fabrication": return TestFabrication.run()
		# PR10: the GPS mast — post, flange, pad; mast height from the tweak; opt-in mass on the mast.
		"gps mast": return TestGpsMast.run()
		# PR11: the battery pad — bands and rails with open strap slots; opt-in mass under Build's own pack seat.
		"battery pad": return TestBatteryPad.run()
		# Airframe gaps G1: Straps & pads — the pad as a spring, strap slots as holes, the row and page.
		"straps pads": return TestStrapsPads.run()
		# Airframe gaps G2: standard stack mounts by name, one parser with the presets, edge check on them.
		"stack mount": return TestStackMount.run()
		# Airframe gaps G3: inside corners and gaps against the cutting bit, the fix, countersinks, notes.
		"ready to cut": return TestReadyToCut.run()
		"arm strength": return TestArmStrength.run()
		"arm clamp": return TestArmClamp.run()
		"arm all": return TestArmAll.run()
		"push cases": return TestPushCases.run()
		"push more": return TestPushMore.run()
		"crash cases": return TestCrashCases.run()
		"crash screen": return TestCrashScreen.run()
		"joint strength": return TestJointStrength.run()
		"joints screen": return TestJointsScreen.run()
		"body plates": return TestBodyPlates.run()
		"body screen": return TestBodyScreen.run()
		"arm free length": return TestArmFreeLength.run()
		"strength map": return TestStrengthMap.run()
		# PR13: StlWriter checks each body; touching plates are legal, a mis-wound face inside one is not.
		"stl bodies": return TestStlBodies.run()
		# PR15: one infill convention — every weighted printed part reads PrintSettings, and its row says so.
		"printed infill": return TestPrintedInfill.run()
		# Frame item 19: printed and moulded frames, strength by print direction, the greys, planted errors.
		"printed frames": return TestPrintedFrames.run()
		# PR16-PR18: fitted printed parts drawn from their exported triangles, where they are weighed or held.
		"printed drawn": return TestPrintedDrawn.run()
		"camera cage": return TestCameraCage.run()
		# Airframe gaps G6: the build sheet (parts, hardware, assembly order) and the cutting-cost range.
		"build sheet": return TestBuildSheet.run()
		"design build sheet": return TestDesignBuildSheet.run()
		"authored blade": return TestAuthoredBlade.run()
		"propeller document": return TestPropellerDocument.run()
		"blade geometry": return TestBladeGeometry.run()
		"blade aero": return TestBladeAero.run()
		"blade room": return TestBladeRoom.run()
		"bemt": return TestBemt.run()
		"bemt converge": return TestBemtConverge.run()
		"calibration": return TestCalibration.run()
		"bemt forward": return TestBemtForward.run()
		"propulsion panel": return TestPropulsionPanel.run()
		"motor spin up": return TestMotorSpinUp.run()
		"esc dynamics": return TestEscDynamics.run()
		"soft mount": return TestSoftMount.run()
		"bemt ratios": return TestBemtRatios.run()
		"stl writer": return TestStlWriter.run()
		"propulsion export": return TestPropulsionExport.run()
		"guard row": return TestGuardRow.run()
		"mount row": return TestMountRow.run()
		# QC1/QC2 (plans/2026-09-19-quiet-canvas-design.md §6): the summoned finder — browse mode
		# with nothing typed, and preview-and-restore across any number of previews.
		"prop guard": return TestPropGuard.run()
		"guard mesh": return TestGuardMesh.run()
		"planform edits": return TestPlanformEdits.run()
		"airframe document": return TestAirframeDocument.run()
		"frame layouts": return TestFrameLayouts.run()
		"frame export": return TestFrameExport.run()
		"frame import": return TestFrameImport.run()
		"airframe room": return TestAirframeRoom.run()
		"airframe properties": return TestAirframeProperties.run()
		"arm beam": return TestArmBeam.run()
		"arm section": return TestArmSection.run()
		"tube beam": return TestTubeBeam.run()
		"tube strength": return TestTubeStrength.run()
		"tube ops": return TestTubeOps.run()
		"tube 3d": return TestTube3d.run()
		"arm seat": return TestArmSeat.run()
		"heavy tube default": return TestHeavyTubeDefault.run()
		"overlap 3d": return TestOverlap3d.run()
		"tube facts": return TestTubeFacts.run()
		"tube ui": return TestTubeUi.run()
		"tube arms tab": return TestTubeArmsTab.run()
		"frame tests tab": return TestFrameTestsTab.run()
		"fit spots view": return await TestFitSpotsView.run(self)
		"fit space": return TestFitSpace.run()
		"electronics protection": return TestElectronicsProtection.run() + await TestElectronicsProtection.fit(self)
		"frame air": return TestFrameAir.run()
		"frame air ui": return await TestFrameAirUi.run(self)
		"frame goals": return TestFrameGoals.run()
		"frame goals ui": return await TestFrameGoalsUi.run(self)
		"real tests": return TestRealTests.run()
		"care": return TestCare.run()
		"weight rules": return TestWeightRules.run()
		"weight rules ui": return await TestWeightRulesUi.run(self)
		"real tests ui": return await TestRealTestsUi.run(self)
		"care ui": return await TestCareUi.run(self)
		"weight saver": return TestWeightSaver.run()
		"weight saver ui": return await TestWeightSaverUi.run(self)
		"vibration map": return TestVibrationMap.run()
		"mount isolation": return TestMountIsolation.run()
		"tube ui full": return TestTubeUiFull.run()
		"tube hub pins": return TestTubeHubPins.run()
		"design labels": return TestDesignLabels.run()
		"arm profile": return TestArmProfile.run()
		"frame edits": return TestFrameEdits.run()
		"frame plan editor": return TestFramePlanEditor.run()
		"frame workbench": return TestFrameWorkbench.run()
		"frame undo": return await _frame_undo_all()
		"body live": return await TestBodyLive.run(self)
		# The part sheet fits the window at UI zoom 1.0 / 1.25 / 1.5 on 1280x800 and 1024x600 (re-test 4, problem 1). In the tree.
		"sheet fit": return await TestSheetFit.run(self)
		"frame added flies": return TestFrameAddedFlies.run()
		"shape draft": return TestShapeDraft.run()
		"screen fixes": return TestScreenFixes.run()
		"plate mesh": return TestPlateMesh.run()
		"polygon props": return TestPolygonProps.run()
		"control effectiveness": return TestControlEffectiveness.run()
		"frame materials": return TestFrameMaterials.run()
		"material strengths": return await TestMaterialStrengths.run(self)
		"hardware mass": return TestHardwareMass.run()
		"hardware strength": return TestHardwareStrength.run()
		"fitted frame": return TestFittedFrame.run()
		"flown arm": return TestFlownArm.run()
		"drawn frame persists": return TestDrawnFramePersists.run()
		"mass properties": return TestMassProperties.run()
		"mass positions": return TestMassPositions.run()
		"hover": return TestHover.run()
		"torque signs": return TestTorqueSigns.run()
		"torque reference": return TestTorqueReference.run()
		"hover stability": return TestHoverStability.run()
		"rate step response": return TestRateStepResponse.run()
		"rate mode release": return TestRateModeRelease.run()
		"translation": return TestTranslation.run()
		"parts system": return TestPartsSystem.run()
		"details footers": return TestDetailsFooters.run()
		"gate course": return TestGateCourse.run()
		# F1 (plans/2026-09-21-field-room-plan.md). Pure model and persistence — no UI.
		"site": return TestSite.run()
		# F2 (plans/2026-09-21-field-room-plan.md). Conditions, and air composed from site + conditions.
		"conditions": return TestConditions.run()
		# F10 (plans/2026-09-21-field-room-plan.md). The Field room in the glass shell.
		"field room": return TestFieldRoom.run()
		"field page": return TestFieldPage.run()
		# R1: the Field room wears no old glass-shell look.
		"field ds": return await TestFieldDs.run(self)
		"ui overlap": return await TestUiOverlap.run(self)
		"studio ds": return await TestStudioDs.run(self)
		"no old ui": return await TestNoOldUi.run(self)
		"course library": return TestCourseLibrary.run()
		"course warnings": return TestCourseWarnings.run()
		"hud": return TestHud.run()
		"keyboard throttle": return TestKeyboardThrottle.run()
		"observables": return TestObservables.run()
		"rotor synth": return TestRotorSynth.run()
		"frame model": return TestFrameModel.run()
		"mount points": return TestMountPoints.run()
		"stack mesh": return TestStackMesh.run()
		"battery mount": return TestBatteryMount.run()
		"motor mesh": return TestMotorMesh.run()
		"hardware look": return TestHardwareLook.run()
		"propeller mesh": return TestPropellerMesh.run()
		"airframe": return TestAirframeModel.run()
		"mounting": return TestMounting.run()
		"assembly tweaks": return TestAssemblyTweaks.run()
		"prop rotation": return TestPropRotation.run()
		"lab": return TestLab.run()
		"powertrain": return TestPowertrain.run()
		"bench": return TestBench.run()
		"validation": return TestValidation.run()
		"build validation": return TestBuildValidation.run()
		"battery rail": return TestBatteryRail.run()
		"battery model": return TestBatteryModel.run()
		"preset pack pin": return TestPresetPackPin.run()
		"cell library": return TestCellLibrary.run()
		"battery data": return TestBatteryData.run()
		"motor dc": return TestMotorDc.run()
		"motor configs": return TestMotorConfigs.run()
		"motor designer": return TestMotorDesigner.run()
		"prop designer": return TestPropDesigner.run()
		"motor detail mesh": return TestMotorDetailMesh.run()
		"motor bench": return TestMotorBench.run()
		"motor pickers": return TestMotorPickers.run()
		"motor sheet": return TestMotorSheet.run()
		"designed motors": return TestDesignedMotors.run()
		"motor presets": return TestMotorPresets.run()
		# PD0: every shelf prop's figures, bit-exact (landingpage PROP_TRACKER.md).
		"prop pin": return TestPropPin.run()
		# PD1: the model against UIUC measurements, as tripwires.
		"prop gap": return TestPropGap.run()
		# PD2: authored twist reaches the solve.
		"twist flies": return TestTwistFlies.run()
		"prop tunnel": return TestPropTunnel.run()
		"prop balance": return TestPropBalance.run()
		"prop structure": return TestPropStructure.run()
		"prop capability": return TestPropCapability.run()
		"prop page fit": return TestPropPageFit.run()
		"prop export": return TestPropExport.run()
		"motor current": return TestMotorCurrent.run()
		"pack design": return TestPackDesign.run()
		"designed packs": return TestDesignedPacks.run()
		"pack bench": return TestPackBench.run()
		"battery card": return await TestBatteryCard.run(self)
		"pack can hold": return TestPackCanHold.run()
		"pack load": return await TestPackLoad.run(self)
		"pack temp": return await TestPackTemp.run(self)
		"pack cells": return await TestPackCells.run(self)
		"pack map": return await TestPackMap.run(self)
		"pack one answer": return TestPackOneAnswer.run()
		"pack fixes": return TestPackFixes.run()
		"pack tests tab": return await TestPackTestsTab.run(self)
		"pack designer": return TestPackDesigner.run()
		"battery audit": return TestBatteryAudit.run()
		"battery density": return TestBatteryDensity.run()
		"survey kit parts": return TestSurveyKitParts.run()
		"survey matrix": return TestSurveyMatrix.run()
		"survey bom": return TestSurveyBom.run()
		"drag range": return TestDragRange.run()
		"designed pack flies": return TestDesignedPackFlies.run()
		"heavy pack": return TestHeavyPack.run()
		"heavy motor": return TestHeavyMotor.run()
		"heavy audit": return TestHeavyAudit.run()
		"heavy data gaps": return TestHeavyDataGaps.run()
		"blade torque": return TestBladeTorque.run()
		"pack sheet": return TestPackSheet.run()
		"hover at charge": return TestHoverAtCharge.run()
		"pack current limit": return TestPackCurrentLimit.run()
		"charge readouts": return TestChargeReadouts.run()
		"esc": return TestEsc.run()
		"esc bench": return TestEscBench.run()
		"frame bench": return TestFrameBench.run()
		"pack charge": return TestPackCharge.run()
		"battery mesh": return TestBatteryMesh.run()
		"component mesh": return TestComponentMesh.run()
		"fpv view": return TestFpvView.run()
		"fpv lens": return TestFpvLens.run()
		"camera tilt": return TestCameraTilt.run()
		# The payload part: placement on every frame and class, mass into physics, persistence, the lift line
		"payload": return TestPayload.run() + TestPayload.design_space(PartsCatalog.load_default()) + await TestPayload.sim_path(self)
		# The payload's fore-aft seat: slider, CG and inertia by hand, the flown core, the drawn box, persistence
		"payload position": return TestPayloadPosition.run()
		# V4 (plans/2026-09-13-video-room-design.md §3): VideoPlausibility.
		"video warnings": return TestVideoWarnings.run()
		# V5: Video's Camera panel, driven on a real shell.
		"video panel": return TestVideoPanel.run()
		"yaw authority": return TestYawAuthority.run()
		"gyro": return TestGyro.run()
		"attitude estimator": return TestAttitudeEstimator.run()
		"vbat compensation": return TestVbatCompensation.run()
		# F7: wind in Sim.
		"wind": return TestWind.run()
		# F8: wind in Lab — the headline numbers under the selected conditions.
		"wind numbers": return TestWindNumbers.run()
		"r16 wind": return TestR16Wind.run()
		"r21 field look": return TestR21FieldLook.run()
		"r17 realism": return TestR17Realism.run()
		"vibration": return TestVibration.run()
		"frame mode": return TestFrameMode.run()
		"forward flight": return TestForwardFlight.run()
		"vrs": return TestVrs.run()
		"air density": return TestAirDensity.run()
		"flight recorder": return TestFlightRecorder.run()
		"studio": return TestStudio.run()
		"spectrum": return TestSpectrum.run()
		"motor mixer": return TestMotorMixer.run()
		"control path": return TestControlPath.run()
		"stick release": return TestStickRelease.run()
		"warnings": return TestWarnings.run()
		"build warnings": return TestBuildWarnings.run()
		"warning rows": return TestWarningRows.run()
		"section list": return TestSectionList.run()
		"flight controller": return TestFlightController.run()
		"rate tune": return TestRateTune.run()
		"catalog tuning": return TestCatalogTuning.run()
		"pid tunes": return TestPidTunes.run()
		"custom frames": return TestCustomFrames.run()
		"custom motors": return TestCustomMotors.run()
		"custom propellers": return TestCustomPropellers.run()
		"custom escs": return TestCustomEscs.run()
		"custom flight controllers": return TestCustomFlightControllers.run()
		"electronics parts": return TestElectronicsParts.run()
		"electronics ui": return TestElectronicsUi.run()
		"custom parts ui": return TestCustomPartsUi.run()
		"update check": return TestUpdateCheck.run()
		"rust constants": return TestRustConstants.run()
		"room host": return TestRoomHost.run()
		"project": return TestProject.run()
		"project menu": return TestProjectMenu.run()
		"project container": return TestProjectContainer.run()
		"project wiring": return TestProjectWiring.run()
		"projects delete": return TestProjectsDelete.run()
		"mcp": return TestMcp.run()
		"mcp e2e": return TestMcpE2e.run()
		"mcp parity": return TestMcpParity.run()
		"mcp coverage": return TestMcpCoverage.run()
		"mcp reads": return TestMcpReads.run()
		"mcp gaps": return TestMcpGaps.run()
		"f100 goal picker": return TestF100GoalPicker.run()
		"suggestions": return await TestSuggestions.run(self)
		"project trash": return TestProjectTrash.run()
		"class picker": return TestClassPicker.run()
		"realistic parts": return TestRealisticParts.run()
		"asset ledger": return TestAssetLedger.run()
		"realistic props": return TestRealisticProps.run()
		"wire tubes": return TestWireTubes.run()
		"bmp classes": return TestBmpClasses.run()
		"coaxial build": return TestCoaxialBuild.run()
		"design space": return TestDesignSpace.run()
		"projects nav": return TestProjectsNav.run()
		"design picking": return TestDesignPicking.run()
		"design swap": return TestDesignSwap.run()
		"limits b1": return TestLimitsB1.run()
		"limits b2": return await TestLimitsB2.run(self)
		"limits b3": return await TestLimitsB3.run(self)
		"limits b4": return await TestLimitsB4.run(self)
		"limits b5": return await TestLimitsB5.run(self)
		"limits b5 creators": return await TestLimitsB5Creators.run(self)
		"side swap": return TestSideSwap.run()
		"part colour": return TestPartColour.run()
		"frame edits design": return TestFrameEditsDesign.run()
		"design shelf": return TestDesignShelf.run()
		"design shelf ui": return TestDesignShelfUi.run()
		"design buzzer": return TestDesignBuzzer.run()
		"design gps": return TestDesignGps.run()
		"design guard": return TestDesignGuard.run()
		"mounts connector": return await TestMountsConnector.run(self)
		"capacitor choice": return await TestCapacitorChoice.run(self)
		"straps harness": return await TestStrapsHarness.run(self)
		"weigh sheet": return TestWeighSheet.run() + await TestWeighSheet.run_ui(self)
		"ui templates": return TestUiTemplates.run()
		"field provenance": return TestFieldProvenance.run()
		"trust tools": return TestTrustTools.run()
		"top speed": return TestTopSpeed.run()
		"part filter": return TestPartFilter.run()
		"frame gen": return TestFrameGen.run()
		"frame docs": return TestFrameDocs.run()
		"frame constants": return TestFrameConstants.run()
		"frame swap": return TestFrameSwap.run()
		"callouts": return TestCallouts.run()
		"design file": return TestDesignFile.run()
		"design file ui": return TestDesignFileUi.run()
		"one door": return TestOneDoor.run()
		"save reopen": return await TestSaveReopen.run(self)
		"sim chrome": return TestSimChrome.run()
		"sim drone model": return await TestSimDroneModel.run(self)
		"sim visual": return await TestSimVisual.run(self)
		"sim perf": return await TestSimPerf.run(self)
		"b4 live weather": return TestB4LiveWeather.run()
		"b5 camera debris": return TestB5CameraDebris.run()
		"sim math": return await TestSimMath.run(self)
		"one build": return TestOneBuild.run()
		"watch door": return TestWatchDoor.run()
		"watch card": return TestWatchCard.run()
		"fly feedback": return TestFlyFeedback.run()
		"button states": return TestButtonStates.run()
		"identity": return TestIdentity.run()
		"warning pins": return TestWarningPins.run()
		"callout look": return TestCalloutLook.run()
		"label toggle": return TestLabelToggle.run()
		"frame look": return TestFrameLook.run()
		"frame edits ui": return await TestFrameEditsUi.run(self)
		"part sheet": return TestPartSheet.run()
		"shape walks a": return [TestPartSheetTabs.random_walks(PartsCatalog.load_default(), 1000, 15)]
		"shape walks b": return [TestPartSheetTabs.random_walks(PartsCatalog.load_default(), 2000, 15)]
		"part sheet tabs a": return TestPartSheetTabs.run(0, 3)
		"part sheet tabs b": return TestPartSheetTabs.run(1, 3)
		"part sheet tabs c": return TestPartSheetTabs.run(2, 3)
		"open projects": return await TestOpenProjects.run(self)
		"flights sheet": return await TestFlightsSheet.run(self)
		"frame shape": return TestFrameShape.run()
		"frame sheet io": return TestFrameSheetIo.run()
		"frame figures": return TestFrameFigures.run()
		"frame text": return TestFrameText.run()
		"blade tab": return TestBladeTab.run()
		"bench tab": return await TestBenchTab.run(self)
		"harness tab": return await TestHarnessTab.run(self)
		"config tab": return await TestConfigTab.run(self)
		"fit tab": return await TestFitTab.run(self)
		"print tab": return await TestPrintTab.run(self)
		"custom tiles": return await TestCustomTiles.run(self)
		# Found unwired 2026-11-18 (B5 Part A): written, never listed, so never run. Now gated.
		"sim end states": return TestSimEndStates.run()
		"flight controls": return TestFlightControls.run()
		"airframe page": return TestAirframePage.run()
		"config page": return TestConfigPage.run()
		"control page": return TestControlPage.run()
		"power page": return TestPowerPage.run()
		"printed page": return TestPrintedPage.run()
		"propulsion page": return TestPropulsionPage.run()
		"video page": return TestVideoPage.run()
		"b5 damage shake": return TestB5DamageShake.run()
		"f100 batch a": return TestF100BatchA.run()
		"f100 b3 camera": return TestF100B3Camera.run()
		"f100 b1 carbon": return TestF100B1Carbon.run()
		"f100 b4 placement": return TestF100B4Placement.run()
		"f100 c crash": return TestF100CCrash.run()
		"f100 d1 goals": return TestF100D1Goals.run()
		"f100 d2 clearance": return TestF100D2Clearance.run()
		"f100 d3 tolerances": return TestF100D3Tolerances.run()
		"cut ready": return TestCutReady.run()
		"cut ready ui": return await TestCutReadyUi.run(self)
		"printed frames ui": return await TestPrintedFramesUi.run(self)
		"build guide": return TestBuildGuide.run()
		"build guide ui": return await TestBuildGuideUi.run(self)
		"video link": return TestVideoLink.run()
		# v0.6.0 hotfix: nothing exported may need a class, path or uid that export_presets.cfg excludes
		"export leaks": return TestExportLeaks.run()
	push_error("unknown suite: %s" % suite_name)
	return []
