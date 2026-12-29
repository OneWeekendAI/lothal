class_name TestSaveReopen
extends RefCounted
## "Save, quit, reopen through the real path gives identical figures and document." The path is the
## app's own: a DesignApp makes a project (new -> class picker -> choose), the builder edits in the
## Design Space (a part swap, a frame edit, an assembly tweak), the autosave tick writes it, the app is
## freed, and a FRESH DesignApp in the tree boots from the recent-projects list in app_settings.json
## (the resume path `_ready` takes) and opens the Design Space on what the file holds. ProjectLibrary.root
## and the held settings file keep it off the builder's own drones.
##
## MUTATION: dropping `tweaks` (or the frame document) from what the app writes at save fails the
## matching check, and the readout check with it.

const SCRATCH := "user://test_save_reopen"
const CLASS_ID := "five_inch"
const KEYS := ["auw_g", "thrust_to_weight", "hover_throttle", "flight_time_min", "top_speed_kmh"]


static func _figures(session: DesignSession, catalog: PartsCatalog) -> String:
	var b := session.build(catalog)
	if b == null:
		return "no build"
	var r := DesignSession.readouts_of(b)
	var parts: Array = []
	for k in KEYS:
		parts.append(var_to_str(r[k]))
	parts.append(var_to_str(float(b.frame["mass_g"])))
	return "|".join(parts)


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	var held := RealFiles.hold([AppSettings.SAVE_PATH, AssemblyTweaks.SAVE_PATH])
	var saved_root := ProjectLibrary.root
	ProjectLibrary.root = SCRATCH
	_clean()
	ProjectLibrary.ensure_dir()
	var catalog := PartsCatalog.load_default()

	# --- session 1: make, edit, autosave, quit
	var shell := DesignApp.new()
	tree.root.add_child(shell)
	await tree.process_frame
	shell._on_project_action("new")
	shell.class_picker.show_class(CLASS_ID)
	shell.class_picker.choose()
	var s1 := shell.design_space.session
	var swapped := false
	for opt in catalog.list_category("motor"):
		var mid := String(opt["part_id"])
		if mid != String(s1.selection["motor"]) and s1.swap(catalog, "motor", mid)["ok"]:
			swapped = true
			break
	# a buzzer is an optional part with no drawn node: it must ride the file like any other part
	var buzz_ids: Array = catalog.list_category("buzzer").map(func(x): return String(x["part_id"]))
	var buzz_id: String = buzz_ids[0] if not buzz_ids.is_empty() else ""
	var buzz_base := s1.build(catalog).all_up_weight_g()
	var buzz_ok: bool = buzz_id != "" and s1.swap(catalog, "buzzer", buzz_id)["ok"]
	var buzz_delta := s1.build(catalog).all_up_weight_g() - buzz_base
	out.append(TestResult.new("a buzzer was fitted and weighed (AUW up by its mass)",
		buzz_ok and absf(buzz_delta - float(catalog.get_part(buzz_id)["mass_g"])) < 1e-6, "%s %s" % [buzz_id, buzz_delta]))
	# a GPS is an optional part with no drawn node: it rides the file too, and the mast the builder set
	# (a tweak) and the centre of mass it produces must both come back
	var gps_id := "gps_masted_compact"
	var gps_base := s1.build(catalog).all_up_weight_g()
	var gps_ok: bool = s1.swap(catalog, "gps", gps_id)["ok"]
	var gps_delta := s1.build(catalog).all_up_weight_g() - gps_base
	out.append(TestResult.new("a GPS was fitted and weighed (AUW up by its mass)",
		gps_ok and absf(gps_delta - float(catalog.get_part(gps_id)["mass_g"])) < 1e-6, "%s %s" % [gps_id, gps_delta]))
	var thick: Dictionary = s1.set_plate_thickness(s1.plate_of_mesh("frame_plate_top"), 2.5)
	var tw := AssemblyTweaks.from_dict(s1.tweaks.to_dict())
	tw.set_mm(AssemblyTweaks.CAMERA_TILT, 40.0)
	tw.set_mm(AssemblyTweaks.MAST_HEIGHT, 30.0)
	s1.set_tweaks(tw)
	out.append(TestResult.new("the edits took (swap, frame, tweak)",
		swapped and thick.get("ok", false) and s1.tweaks.has_override(AssemblyTweaks.CAMERA_TILT), str(thick)))
	var cap_id := "cap_680uf_35v"
	var cap_default_auw := s1.build(catalog).all_up_weight_g()
	var hov := {Harness.MAIN_LEAD_AWG: 12.0, Harness.MAIN_LEAD_LENGTH_MM: 85.0, Harness.CAPACITOR: cap_id}
	out.append(TestResult.new("the harness override took", s1.set_harness_overrides(hov) and s1.harness_overrides == hov, str(s1.harness_overrides)))
	var cap_b1 := s1.build(catalog)
	out.append(TestResult.new("the chosen capacitor is the one weighed on the edited design",
		String(cap_b1.harness.capacitor_row(cap_b1).get("part_id", "")) == cap_id
		and absf(cap_b1.harness.capacitor_mass_g(cap_b1) - float(catalog.get_part(cap_id)["mass_g"])) < 1e-9
		and cap_default_auw != cap_b1.all_up_weight_g(), "%.4f -> %.4f g" % [cap_default_auw, cap_b1.all_up_weight_g()]))
	# a payload slid 20 mm toward the tail: the fore-aft seat rides the file and moves the centre of mass
	var pay_set := s1.set_payload({"kind": "payload_custom", "mass_g": 200.0, "size_mm": [60.0, 50.0, 40.0], "fore_mm": -20.0})
	var pay_b1 := s1.build(catalog)
	out.append(TestResult.new("a payload was fitted 20 mm aft of the thrust centroid",
		pay_set and absf(pay_b1.payload_fore_m() + 0.020) < 1e-9 and pay_b1.payload_centre_m().z > pay_b1.thrust_centroid_xz_m().y, str(s1.payload())))
	# by hand: the same payload re-seated on the centroid has its CG d*m/M further forward (nose is -Z)
	var pay_c := s1.payload().duplicate()
	pay_c.erase("fore_mm")
	var pay_centred := ReferenceBuild.build()
	pay_centred.set_payload_part(pay_c)
	var pay_aft := ReferenceBuild.build()
	pay_aft.set_payload_part(s1.payload())
	var pay_shift := pay_aft.mass_properties.com_m.z - pay_centred.mass_properties.com_m.z
	out.append(TestResult.new("sliding it 20 mm aft moves the CG by +m*d/M (%.4f mm)" % (0.200 * 0.020 / pay_aft.mass_properties.total_mass_kg * 1000.0),
		absf(pay_shift - 0.200 * 0.020 / pay_aft.mass_properties.total_mass_kg) < 5e-8, str(pay_shift)))
	# a goal (the Mission picker's), which rode the session only and was dropped by every save
	var goal_set := s1.set_goals([MissionGoals.LONG_FLIGHT])
	var want_goals := s1.goals()
	out.append(TestResult.new("a goal was set", goal_set and not want_goals.is_empty(), str(want_goals)))
	# the Arms tab's chosen push case and a typed number ride the file too; clearing the live choice proves the file is the source
	PushCases.remember("case", PushCases.LANDING)
	PushCases.remember("drop_cm", 33.0)
	out.append(TestResult.new("the chosen push case and drop height reached the session's project", s1.push_state().get("case", "") == PushCases.LANDING and absf(float(s1.push_state().get("drop_cm", 0.0)) - 33.0) < 1e-9, str(s1.push_state())))
	s1.set_vibration_band(0.25)   # the Vibration tab's problem band rides the file too (it reset to 10 % on reopen)
	out.append(TestResult.new("the vibration band reached the session's project", absf(s1.vibration_band() - 0.25) < 1e-9 and (s1.mission_block().get("vibration", {}) as Dictionary).has("band"), str(s1.mission_block())))
	s1.set_mount_choice(MountIsolation.PLACE_FC, "lord_j17736_8")   # the soft mounts (item 11) ride the file too (they reopened hard)
	s1.set_mount_choice(MountIsolation.PLACE_CAMERA, "lord_j17736_1")
	out.append(TestResult.new("the FC and camera mounts reached the session's project", s1.mission_block().get("mounts", {}) == {"fc": "lord_j17736_8", "camera": "lord_j17736_1"}, str(s1.mission_block())))
	s1.set_target_margin(3.5)   # the Tests tab's own target margin rides the file too
	out.append(TestResult.new("the target margin reached the session's project", absf(s1.target_margin() - 3.5) < 1e-9 and (s1.mission_block().get("tests", {}) as Dictionary).has("target_margin"), str(s1.mission_block())))
	CrashCases.remember_crush(12.5)   # a crush distance typed in the crash block (bound by the same Design Space)
	out.append(TestResult.new("the typed crush distance reached the session's project", float(s1.crash_state().get("crush_mm", -1.0)) == 12.5, str(s1.crash_state())))
	PushCases.forget()
	CrashCases.forget_crash()
	var want_payload := JSON.stringify(s1.payload())
	var path: String = shell.container.path
	var want_class := s1.drone_class
	var want_parts: Dictionary = s1.selection.duplicate(true)
	var want_doc := JSON.stringify(s1.frame_document().to_dictionary())
	var want_tweaks := JSON.stringify(s1.tweaks.to_dict())
	var want_harness := JSON.stringify(s1.harness_overrides)
	var want_figs := _figures(s1, catalog)
	var want_com := var_to_str(s1.build(catalog).mass_properties.com_m)
	var want_gps_y := s1.build(catalog).component_centre_m("gps").y
	var seed_figs := _figures(DesignSession.default_for_class(CLASS_ID), catalog)
	out.append(TestResult.new("the edited design's figures differ from the class seed", want_figs != seed_figs, want_figs))
	shell._on_autosave_tick()  # the real timer handler (and the "projects" action's save)
	shell.get_parent().remove_child(shell)
	shell.free()
	out.append(TestResult.new("the autosave wrote the project file", FileAccess.file_exists(path), path))

	# --- session 2: a fresh app resumes from disk
	var boot := DesignApp.new()
	tree.root.add_child(boot)
	await tree.process_frame
	out.append(TestResult.new("the fresh app resumed the saved project on its own",
		boot.container != null and boot.container.path == path, str(boot.container.path if boot.container != null else "none")))
	var ds := boot.show_design_space()
	var s2: DesignSession = ds.session if ds != null else DesignSession.default_for_class(CLASS_ID)
	out.append(TestResult.new("drone class identical", s2.drone_class == want_class, s2.drone_class))
	out.append(TestResult.new("parts identical", s2.selection == want_parts, str(s2.selection)))
	out.append(TestResult.new("the fitted buzzer is still fitted after reopen", String(s2.selection.get("buzzer", "")) == buzz_id and buzz_id != "", String(s2.selection.get("buzzer", ""))))
	out.append(TestResult.new("the fitted GPS is still fitted after reopen", String(s2.selection.get("gps", "")) == gps_id, String(s2.selection.get("gps", ""))))
	var b2 := s2.build(catalog)
	out.append(TestResult.new("the reopened GPS sits at the 30 mm mast the builder set, centre of mass bit-identical",
		b2 != null and var_to_str(b2.mass_properties.com_m) == want_com and absf(b2.component_centre_m("gps").y - want_gps_y) < 1e-9
		and absf(b2.rise_m_for(b2.components["gps"]) - 0.030) < 1e-9, want_com))
	out.append(TestResult.new("the chosen push case and its typed drop height survive close and reopen (the live choice was cleared before)",
		PushCases.remembered()["case"] == PushCases.LANDING and absf(float(PushCases.remembered()["drop_cm"]) - 33.0) < 1e-9 and s2.push_state().get("case", "") == PushCases.LANDING, str(PushCases.remembered())))
	var crash_after := CrashView.new()
	out.append(TestResult.new("the typed crush distance survives close and reopen: 12.5 mm in the session, and in a freshly opened crash block (the live value was cleared before)",
		float(s2.crash_state().get("crush_mm", -1.0)) == 12.5 and CrashCases.saved_crush_mm == 12.5 and crash_after.crush_mm() == 12.5 and crash_after.crush_box.value == 12.5,
		"%s %s" % [s2.crash_state(), CrashCases.saved_crush_mm]))
	crash_after.free()
	out.append(TestResult.new("the Vibration tab's band survives close and reopen (25 %)", absf(s2.vibration_band() - 0.25) < 1e-9, str(s2.vibration_band())))
	out.append(TestResult.new("the FC mount survives close and reopen (J-17736-8)", s2.mount_choice(MountIsolation.PLACE_FC) == "lord_j17736_8", str(s2.mount_choices())))
	out.append(TestResult.new("the camera mount survives close and reopen (J-17736-1)", s2.mount_choice(MountIsolation.PLACE_CAMERA) == "lord_j17736_1", str(s2.mount_choices())))
	var mp := MountIsolationPanel.new()
	mp.session = s2
	mp.set_build(s2.build(catalog), {})
	out.append(TestResult.new("a fresh mount panel on the reopened design shows both choices in its pickers",
		mp.chosen(MountIsolation.PLACE_FC) == "lord_j17736_8" and mp.chosen(MountIsolation.PLACE_CAMERA) == "lord_j17736_1"
		and str((mp.pickers[MountIsolation.PLACE_FC] as OptionButton).get_selected_metadata()) == "lord_j17736_8"
		and str((mp.pickers[MountIsolation.PLACE_CAMERA] as OptionButton).get_selected_metadata()) == "lord_j17736_1", "%s %s" % [mp.chosen("fc"), mp.chosen("camera")]))
	mp.free()
	out.append(TestResult.new("the Tests tab's target margin survives close and reopen (3.5 times)", absf(s2.target_margin() - 3.5) < 1e-9, str(s2.target_margin())))
	out.append(TestResult.new("the goal survives close and reopen", s2.goals() == want_goals and not want_goals.is_empty(), str(s2.goals())))
	out.append(TestResult.new("the payload is DRAWN on the reopened drone, before any click",
		ds != null and ds._payload_node != null and is_instance_valid(ds._payload_node) and ds._payload_node.is_inside_tree(), ""))
	out.append(TestResult.new("the payload and its 20 mm aft seat are identical after reopen",
		JSON.stringify(s2.payload()) == want_payload and s2.payload().get("fore_mm", null) == -20.0, JSON.stringify(s2.payload())))
	out.append(TestResult.new("the reopened payload still hangs 20 mm aft of the thrust centroid",
		b2 != null and absf(b2.payload_fore_m() + 0.020) < 1e-9 and absf(b2.payload_centre_m().z - b2.thrust_centroid_xz_m().y - 0.020) < 1e-7, ""))
	out.append(TestResult.new("frame document identical",
		s2.frame_document() != null and JSON.stringify(s2.frame_document().to_dictionary()) == want_doc, ""))
	out.append(TestResult.new("tweaks identical", JSON.stringify(s2.tweaks.to_dict()) == want_tweaks, JSON.stringify(s2.tweaks.to_dict())))
	var cap_b2 := s2.build(catalog)
	out.append(TestResult.new("the chosen capacitor is still fitted after reopen, weighed identically",
		cap_b2 != null and String(cap_b2.harness.capacitor_row(cap_b2).get("part_id", "")) == cap_id
		and cap_b2.all_up_weight_g() == s1.build(catalog).all_up_weight_g(), cap_id))
	out.append(TestResult.new("harness overrides identical", JSON.stringify(s2.harness_overrides) == want_harness, JSON.stringify(s2.harness_overrides)))
	var got_figs := _figures(s2, catalog)
	out.append(TestResult.new("readout figures bit-identical", got_figs == want_figs, got_figs + " vs " + want_figs))
	# an older file with no harness block still loads, with no overrides
	var old := Project.from_dict(boot.container.project.to_dict())
	var od := old.to_dict()
	(od["decisions"] as Dictionary).erase("harness")
	var legacy := Project.from_dict(od)
	out.append(TestResult.new("a project file without the harness field loads with none",
		DesignSession.from_project(legacy).harness_overrides.is_empty(), str((legacy.to_dict()["decisions"] as Dictionary).get("harness"))))
	# an older harness block with no capacitor key opens with today's default part for the pack
	var od3 := Project.from_dict(boot.container.project.to_dict()).to_dict()
	((od3["decisions"] as Dictionary)["harness"] as Dictionary).erase(Harness.CAPACITOR)
	var legacy3 := DesignSession.from_project(Project.from_dict(od3)).build(catalog)
	out.append(TestResult.new("a harness block without a capacitor key opens with the pack's default capacitor",
		legacy3 != null and String(legacy3.harness.capacitor_row(legacy3).get("part_id", "")) == String(Harness.defaults(legacy3)[Harness.CAPACITOR])
		and String(Harness.defaults(legacy3)[Harness.CAPACITOR]) != "", ""))
	# an older file whose payload block has no fore key opens at the default seat, on the thrust centroid
	var od2 := Project.from_dict(boot.container.project.to_dict()).to_dict()
	var pay_block: Dictionary = (od2["decisions"] as Dictionary)["payload"]
	pay_block.erase("fore_mm")
	var legacy2 := DesignSession.from_project(Project.from_dict(od2)).build(catalog)
	out.append(TestResult.new("a payload block without the fore key loads at the default seat (centroid, shift 0)",
		legacy2 != null and not legacy2.payload_part.is_empty() and legacy2.payload_fore_m() == 0.0
		and legacy2.payload_attach_m().z == legacy2.thrust_centroid_xz_m().y, str(pay_block)))
	# an older project file with no crash entry opens on the derived default crush distance
	var od4 := Project.from_dict(boot.container.project.to_dict()).to_dict()
	var had_crash := ((od4["decisions"] as Dictionary).get("mission", {}) as Dictionary).has("crash")
	((od4["decisions"] as Dictionary)["mission"] as Dictionary).erase("crash")
	var legacy4 := DesignSession.from_project(Project.from_dict(od4))
	out.append(TestResult.new("a project file without the crash entry loads on the default crush distance (21.8 mm)",
		had_crash and legacy4.crash_state().is_empty() and is_nan(CrashCases.crush_of(legacy4.crash_state())), str(legacy4.crash_state())))
	boot.get_parent().remove_child(boot)
	boot.free()

	out.append_array(await _test_cmd_s_saves_in_place(tree))

	CrashCases.store = Callable()
	CrashCases.forget_crash()
	held.restore()
	_clean()
	ProjectLibrary.root = saved_root
	out.append_array(_test_frame_classes(catalog))
	return out


## An edited frame of the 3.5-inch and 4-inch classes (and each class's swapped-in other frame) weighs the
## same after save and reopen as in the session: the edit is measured against the SAME baseline document.
## The save is the shell's own (`_sync_design_space`: parts + document when the frame is edited, to a
## project dictionary and back), the reopen `DesignSession.from_project`.
static func _test_frame_classes(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var cases := [["sub250_35", ""], ["four_inch", ""], ["sub250_35", "frame_4in_freestyle"], ["four_inch", "frame_35in_freestyle"], ["five_inch", ""]]
	for c in cases:
		var cls: String = c[0]
		var swap_to: String = c[1]
		var label := "%s%s" % [cls, " swapped to " + swap_to if swap_to != "" else ""]
		var s := DesignSession.default_for_class(cls)
		if swap_to != "":
			s.swap_frame(catalog, swap_to)
		var plate := s.plate_of_mesh("frame_arm_FL")
		var tip := AirframeDocument.point_of(s.frame_document().plates[plate]["tip_point"])
		var dr := {}
		for f in [0.95, 0.9, 0.7, 0.6, 0.5, 0.4, 0.3, 0.97]:   # the first spot clear of the pockets
			dr = s.drill(plate, tip * f, 3.0)
			if bool(dr.get("ok", false)):
				break
		var drilled: bool = bool(dr.get("ok", false))
		var auw := s.build(catalog).all_up_weight_g()
		var p := DroneClass.starting_project(cls, "t")
		p.parts = s.selection.duplicate(true)
		p.airframe = s.frame_document().to_dictionary() if not s.frame_edit(catalog).is_empty() else {}
		var back := DesignSession.from_project(Project.from_dict(p.to_dict()))
		var auw2 := back.build(catalog).all_up_weight_g()
		var flown := Project.from_dict(p.to_dict()).to_build(catalog)
		var auw3 := flown.all_up_weight_g() if flown != null else -1.0
		out.append(TestResult.new("%s: the saved project weighs the same through Project.to_build (sim, list): %s vs %s g" % [label, auw3, auw],
			flown != null and auw3 == auw, "%s vs %s" % [auw3, auw]))
		out.append(TestResult.new("%s: a drilled, saved and reopened frame weighs bit-identically (%s vs %s g)" % [label, auw, auw2],
			drilled and not s.frame_edit(catalog).is_empty() and auw == auw2, "%s vs %s %s" % [auw, auw2, dr]))
	return out


static func _clean() -> void:
	for sub in ["", "/trash"]:
		var dir := ProjectSettings.globalize_path(SCRATCH + sub)
		if DirAccess.dir_exists_absolute(dir):
			for f in DirAccess.get_files_at(dir):
				DirAccess.remove_absolute(dir + "/" + f)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH + "/trash"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCRATCH))


## Re-test: Cmd+S on a drone that already has its file opened Save as. A project made, bolts added (Arms tab) and one nudged on the Shape canvas,
## then Cmd+S as a real key press into the window: no dialog, "Saved", the file on disk holds the moved bolt (the frame op already writes
## through, so the file alone cannot tell Cmd+S from the op; the dialog and the status can), symmetry is not flipped on the way past the canvas, and a fresh app reopens the same frame.
static func _test_cmd_s_saves_in_place(tree: SceneTree) -> Array:
	var out: Array = []
	var shell := DesignApp.new()
	tree.root.add_child(shell)
	await tree.process_frame
	shell._autosave.stop()
	shell._on_project_action("new")
	shell.class_picker.show_class(CLASS_ID)
	shell.class_picker.choose()
	var ds := shell.show_design_space()
	await tree.process_frame
	var path: String = shell.container.path
	ds.open_part_sheet("frame", "shape")
	await tree.process_frame
	ds.part_sheet.show_tab("arms")
	((ds.part_sheet.tab("arms") as FrameFiguresTab).panels["arms"] as ArmsDetails).push_view()._on_add_arm_bolts()
	ds.part_sheet.show_tab("shape")
	await tree.process_frame
	var shape := ds.part_sheet.tab("shape") as FrameShapeTab
	var editor := shape.workbench.editor
	editor.size = Vector2(800, 600)
	editor.fit_to_document()
	TestFrameUndo._pick_first_bolt(shape.workbench, 0)
	editor.grab_focus()
	var bolts_added := JSON.stringify(ds.session.frame_document().to_dictionary())
	TestFrameUndo._arm_key(editor, KEY_RIGHT)
	editor.end_nudge_run()
	shape.flush()
	var want := JSON.stringify(ds.session.frame_document().to_dictionary())
	var symmetric := editor.symmetric_arms
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_S
		e.physical_keycode = KEY_S
		e.meta_pressed = true
		e.pressed = pressed
		tree.root.push_input(e)
	await tree.process_frame
	var opened := ProjectContainer.open(path)
	var disk_doc := JSON.stringify(AirframeDocument.from_dictionary(opened.project.airframe).to_dictionary(), "", true) if opened != null and not opened.project.airframe.is_empty() else ""
	out.append(_r_cmd("Cmd+S on a drone with a file opens no Save as dialog", not ds.file_bar.dialog_open(), ""))
	out.append(_r_cmd("after Cmd+S the drone's own file holds the nudged bolt", path != "" and want != bolts_added
		and disk_doc == JSON.stringify(ds.session.frame_document().to_dictionary(), "", true), path))
	out.append(_r_cmd("Cmd+S did not flip the canvas's symmetry on its way past", editor.symmetric_arms == symmetric, ""))
	out.append(_r_cmd("Cmd+S says Saved on the file bar", ds.file_bar.status_label.text == "Saved", ds.file_bar.status_label.text))
	shell.get_parent().remove_child(shell)
	shell.free()
	var boot := DesignApp.new()
	tree.root.add_child(boot)
	await tree.process_frame
	var ds2 := boot.show_design_space()
	var back := JSON.stringify(ds2.session.frame_document().to_dictionary()) if ds2 != null else ""
	out.append(_r_cmd("close and reopen: the same project, with the bolt where it was nudged", boot.container != null and boot.container.path == path and back == want, ""))
	boot.get_parent().remove_child(boot)
	boot.free()
	return out


static func _r_cmd(name: String, ok: bool, detail: String) -> TestResult:
	return TestResult.new("save reopen: " + name, ok, detail)

