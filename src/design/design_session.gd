class_name DesignSession
extends RefCounted
## The Design Space's drone: the selection of part ids it opens on, and the one method that turns
## that selection into a `Build` (PLAN §3). No Node, no drawing.
##
## It holds the selection, builds it, and keeps ONE undo/redo history of swaps (Section 3) and frame
## edits (Section 4): each entry restores both the selection and the frame document.
##
## THE FRAME DOCUMENT (Section 4) is the frame on screen, not a generated preset: the 5" GLB's own
## plates, written by tools/blender/build_drone.py as `FRAME_DOCUMENTS[class]`. A class without one
## (tiny_whoop, cinewhoop_3, cinelifter, mapper, x_class: moulded, ducted or tube frames) has `frame_document() == null` and every frame edit says why it cannot apply, but the frame itself can still be swapped. The
## edit flies through `FittedFrame.edit_of` against the document as loaded, so the flown frame is
## the catalog's weighed mass plus what the edits removed or added.
##
## The build goes through `Project.to_build`, the same path a saved drone flies by, so the Design
## Space can never open on a different aircraft from the one the project file describes.

## Fired after EVERY change to the selection or the frame document, by whatever path made it. Everything that
## shows the design (stats, chip, identity sheet, shelf) listens to this one signal, so none of them can show a
## build the session no longer holds. `revision` counts the changes.
signal changed
## A target margin moved, and nothing else: no figure of the design changes, so only verdicts are read again.
signal rejudged
var revision := 0

var drone_class: String = ""
## category -> part id, dense over ProjectSchema.all_categories().
var selection: Dictionary = {}
var _project: Project
## The authored harness (`Harness.overrides()`, sparse) and the assembly tweaks (shims, battery offset,
## camera uptilt ...) of this design. Both are part of what the design IS: built into `build()`, in the
## undo history and in the design file. Empty means "as the parts imply", which builds exactly as before.
var harness_overrides: Dictionary = {}
var tweaks := AssemblyTweaks.new()
## Undo and redo stacks of whole selections (Section 3). A swap pushes the selection it replaced.
var _undo: Array = []
var _redo: Array = []

## Class -> the frame document its GLB was built with (Section 4). The document's id is the class's
## frame part id, so an edit is an EDIT of that frame and not a replacement.
const FRAME_DOCUMENTS := {
	"toothpick": "res://assets/models/classes/toothpick_frame.json",
	"sub250_35": "res://assets/models/classes/sub250_35_frame.json",
	"four_inch": "res://assets/models/classes/four_inch_frame.json",
	"five_inch": "res://assets/models/classes/five_inch_frame.json",
	"six_inch": "res://assets/models/classes/six_inch_frame.json",
	"seven_lr": "res://assets/models/classes/seven_lr_frame.json",
}
## Extra frame id -> document path, empty in the shipped game: every class has ONE document (its own frame), so
## no other catalog frame can be drawn truthfully yet (FrameSwap). A test registers a second one here.
static var extra_documents: Dictionary = {}
static var _doc_ids: Dictionary = {}
## The frame as edited, or null when this drone has no editable frame drawing.
var _frame_doc: AirframeDocument
## `FittedFrame.drawn` of the document as loaded: the baseline every edit is measured against.
var _frame_baseline: Dictionary = {}


## The session a project opens into. Reads the project's parts; the project is not kept live, so
## an edit in the session never writes the file behind the builder's back.
static func from_project(project: Project) -> DesignSession:
	var session := DesignSession.new()
	session._project = Project.from_dict(project.to_dict())
	session.drone_class = project.drone_class
	session.selection = project.parts.duplicate(true)
	session.tweaks = AssemblyTweaks.from_dict(project.assembly)
	session.harness_overrides = project.harness.duplicate(true)
	session._load_frame_document()
	session._adopt_saved_frame()
	return session


## The Arms tab's chosen push case and typed numbers (`PushCases.saved`), kept in the mission block beside the goals so they ride the
## file. Not an undo step and not a rebuild: choosing a case changes no design.
func push_state() -> Dictionary:
	return (_project.mission.get("push", {}) as Dictionary).duplicate(true)


## The crash block's typed crush distance (`CrashCases.crash_saved`), in the mission block beside the push choice: {} is the default.
func crash_state() -> Dictionary:
	return (_project.mission.get("crash", {}) as Dictionary).duplicate(true)


func set_crash_state(state: Dictionary) -> void:
	if state == _project.mission.get("crash", {}):
		return
	if state.is_empty():
		_project.mission.erase("crash")
	else:
		_project.mission["crash"] = state.duplicate(true)
	revision += 1


func set_push_state(state: Dictionary) -> void:
	if state == _project.mission.get("push", {}):
		return
	if state.is_empty():
		_project.mission.erase("push")
	else:
		_project.mission["push"] = state.duplicate(true)
	revision += 1


## The Tests tab's own target margin (`FrameTestReport`), kept in the mission block beside the push choice so it rides the file. The
## user's number: not a design change, so no undo step and no rebuild.
func target_margin() -> float:
	return FrameTestReport.normalise_target((_project.mission.get("tests", {}) as Dictionary).get("target_margin", FrameTestReport.DEFAULT_TARGET))


## Sets the target margin (made safe by `FrameTestReport.normalise_target`); the default is not stored.
func set_target_margin(value: float) -> void:
	var target := FrameTestReport.normalise_target(value)
	if is_equal_approx(target, target_margin()):
		return
	if is_equal_approx(target, FrameTestReport.DEFAULT_TARGET):
		_project.mission.erase("tests")
	else:
		_project.mission["tests"] = {"target_margin": target}
	revision += 1


## The battery Tests tab's target margin (`PackTestReport`), in the mission block so it rides the file. The user's number.
func battery_target() -> float:
	return PackTestReport.normalise_target((_project.mission.get("battery_tests", {}) as Dictionary).get("target_margin", PackTestReport.DEFAULT_TARGET))


## Sets it (made safe) as one undo step; the default is not stored. False when nothing changes.
func set_battery_target(value: float, push_undo := true) -> bool:
	var target := PackTestReport.normalise_target(value)
	if is_equal_approx(target, battery_target()):
		return false
	if push_undo:
		_push_undo("change the battery target")
	if is_equal_approx(target, PackTestReport.DEFAULT_TARGET):
		_project.mission.erase("battery_tests")
	else:
		_project.mission["battery_tests"] = {"target_margin": target}
	revision += 1
	rejudged.emit()
	return true


## The frame goals (frame work item 16, `FrameGoals`): the builder's own targets and the frame's purpose, kept in the mission block
## beside the target margin so they ride the project file and the design file. Not a design change: no undo step, no rebuild, and
## nothing the Build reads. `{}` (every file before it) is no goals.
func frame_targets() -> Dictionary:
	return FrameGoals.normalise(_project.mission.get("targets", {}))


## Sets the goals (made clean by `FrameGoals.normalise`); an empty record is not stored. False when nothing changes.
func set_frame_targets(record: Dictionary) -> bool:
	var clean := FrameGoals.normalise(record)
	if clean == frame_targets():
		return false
	if clean.is_empty():
		_project.mission.erase("targets")
	else:
		_project.mission["targets"] = clean
	revision += 1
	return true


## The real tests (frame item 20, `RealTests`): the builder's bench and flight records, kept in the mission block so they ride the
## project file and the design file. Nothing the Build reads: a measurement never replaces a prediction. `[]` is no records.
func real_tests() -> Array:
	return RealTests.normalise_list(_project.mission.get("real_tests", []))


## Sets the records (made clean by `RealTests.normalise_list`); an empty list is not stored. False when nothing changes.
func set_real_tests(records: Array) -> bool:
	var clean := RealTests.normalise_list(records)
	if clean == real_tests():
		return false
	if clean.is_empty():
		_project.mission.erase("real_tests")
	elif RealTests.plant != "record_not_kept":
		_project.mission["real_tests"] = clean
	revision += 1
	return true


## Adds one record (replacing one with the same id). False when it is not a record.
func add_real_test(record: Dictionary) -> bool:
	var clean := RealTests.normalise_record(record)
	if clean.is_empty():
		return false
	var list := real_tests().filter(func(r: Dictionary) -> bool: return str(r["id"]) != str(clean["id"]))
	list.append(clean)
	return set_real_tests(list)


func remove_real_test(id: String) -> bool:
	return set_real_tests(real_tests().filter(func(r: Dictionary) -> bool: return str(r["id"]) != id))


## Care and repair (frame item 21, `CareLog`): the frame's flights, crashes and inspection ticks, kept in the mission block so they
## ride the project file and the design file. Nothing the Build reads.
func care() -> Dictionary:
	return CareLog.normalise(_project.mission.get("care", {}))


## Sets the care block (made clean by `CareLog.normalise`); an empty one is not stored. False when nothing changes.
func set_care(c: Dictionary) -> bool:
	var clean := CareLog.normalise(c)
	if CareLog.plant == "crash_not_saved":
		clean["crashes"] = care()["crashes"]
	if clean == care():
		return false
	if CareLog.is_empty(clean):
		_project.mission.erase("care")
	else:
		_project.mission["care"] = clean
	revision += 1
	return true


## Adds a flight or crash record to `list` ("flights" or "crashes"), replacing one with the same id.
func add_care_record(list: String, record: Dictionary) -> bool:
	var c := care()
	var kept := (c[list] as Array).filter(func(r: Dictionary) -> bool: return str(r["id"]) != str(record.get("id", "")))
	kept.append(record)
	c[list] = kept
	return set_care(c)


func remove_care_record(list: String, id: String) -> bool:
	var c := care()
	c[list] = (c[list] as Array).filter(func(r: Dictionary) -> bool: return str(r["id"]) != id)
	return set_care(c)


## The build guide's ticks for a frame with no editable drawing (a catalogue frame such as the X8; frame item 18): step id -> true,
## kept in the mission block so they ride the project file and the design file. A drawn frame keeps its ticks on its document instead.
func build_ticks() -> Dictionary:
	var out := {}
	var raw: Variant = _project.mission.get("build_ticks", [])
	if raw is Array:
		for id in raw:
			out[str(id)] = true
	return out


func set_build_ticks(ticks: Dictionary) -> void:
	var ids: Array = []
	for k in ticks:
		if bool(ticks[k]):
			ids.append(str(k))
	ids.sort()
	if ids.is_empty():
		_project.mission.erase("build_ticks")
	else:
		_project.mission["build_ticks"] = ids
	revision += 1


## The protection checklist's ticks (frame work item 13): item id -> true, kept in the mission block so they ride the project file and the
## design file. Not a design change: no undo step, no rebuild. Absent (every file before it) is nothing ticked.
func protection_ticks() -> Dictionary:
	var out := {}
	for id in ((_project.mission.get("protection", {}) as Dictionary).get("ticked", []) as Array):
		out[str(id)] = true
	return out


## Ticks or unticks checklist item `id`; an empty list is not stored.
func set_protection_tick(id: String, ticked: bool) -> void:
	var now := protection_ticks()
	if bool(now.get(id, false)) == ticked:
		return
	if ticked:
		now[id] = true
	else:
		now.erase(id)
	set_protection_ticks(now)


func set_protection_ticks(ticks: Dictionary) -> void:
	var ids: Array = []
	for k in ticks:
		if bool(ticks[k]):
			ids.append(str(k))
	ids.sort()
	_write_protection(ids, protection_offsets())


## Where the builder has moved the antenna and the VTX on the layout (frame work item 13): part ("antenna" or "vtx") -> Vector2(aft mm,
## up mm), aft along the drawing's v (world +Z, the nose is -Z), up in height. Only moved parts are listed; absent is where the class
## model draws it. Kept in the mission block beside the ticks, so it rides the project file and the design file. Not a design change.
const PROTECTION_PARTS := ["antenna", "vtx"]

func protection_offsets() -> Dictionary:
	var out := {}
	var raw: Variant = (_project.mission.get("protection", {}) as Dictionary).get("offsets", {})
	if raw is Dictionary:
		for k in PROTECTION_PARTS:
			var v: Variant = (raw as Dictionary).get(k, null)
			if v is Array and (v as Array).size() == 2:
				var o := Vector2(float(v[0]), float(v[1]))
				if o != Vector2.ZERO and o.is_finite():
					out[k] = o
	return out


## Moves `part` to `offset` (aft mm, up mm) from where the class model draws it; Vector2.ZERO puts it back.
func set_protection_offset(part: String, offset: Vector2) -> void:
	if not PROTECTION_PARTS.has(part):
		return
	var now := protection_offsets()
	if offset == Vector2.ZERO or not offset.is_finite():
		now.erase(part)
	else:
		now[part] = offset
	var ids: Array = (protection_ticks().keys() as Array)
	ids.sort()
	_write_protection(ids, now)


func _write_protection(ids: Array, offsets: Dictionary) -> void:
	var block := {}
	if not ids.is_empty():
		block["ticked"] = ids
	if not offsets.is_empty():
		var o := {}
		for k in offsets:
			o[k] = [(offsets[k] as Vector2).x, (offsets[k] as Vector2).y]
		block["offsets"] = o
	if block.is_empty():
		_project.mission.erase("protection")
	else:
		_project.mission["protection"] = block
	revision += 1


## The Vibration tab's problem band (a fraction), kept in the mission block beside the target margin so it rides the project file and
## the design file. Not a design change: no undo step, no rebuild. Absent (every file before it) is VibrationMap.BAND_DEFAULT.
func vibration_band() -> float:
	if VibrationMap.plant == "band_not_loaded":
		return VibrationMap.BAND_DEFAULT
	return VibrationMap.normalise_band((_project.mission.get("vibration", {}) as Dictionary).get("band", VibrationMap.BAND_DEFAULT))


## Sets the band (made safe by VibrationMap.normalise_band); the default is not stored.
func set_vibration_band(value: float) -> void:
	var b := VibrationMap.normalise_band(value)
	if VibrationMap.plant == "band_not_saved" or is_equal_approx(b, vibration_band()):
		return
	if is_equal_approx(b, VibrationMap.BAND_DEFAULT):
		_project.mission.erase("vibration")
	else:
		_project.mission["vibration"] = {"band": b}
	revision += 1


## The soft mount chosen under the flight controller and the camera (Vibration tab, item 11), kept in the mission block so it rides
## the project file and the design file: {"fc": id, "camera": id}, sparse. Absent (every file before it), or an id that is not an
## offered mount, opens as the hard mount (MountIsolation.normalise_mount). Not a design change: no undo step, no rebuild.
func mount_choice(place: String) -> String:
	if MountIsolation.plant == "mount_not_loaded":
		return MountIsolation.HARD
	return MountIsolation.normalise_mount((_project.mission.get("mounts", {}) as Dictionary).get(place, null))


func mount_choices() -> Dictionary:
	return {MountIsolation.PLACE_FC: mount_choice(MountIsolation.PLACE_FC), MountIsolation.PLACE_CAMERA: mount_choice(MountIsolation.PLACE_CAMERA)}


## Sets the mount under `place` (made safe by MountIsolation.normalise_mount); the hard mount is not stored.
func set_mount_choice(place: String, mount_id: String) -> void:
	var id := MountIsolation.normalise_mount(mount_id)
	if MountIsolation.plant == "mount_not_saved" or id == mount_choice(place):
		return
	var m: Dictionary = (_project.mission.get("mounts", {}) as Dictionary).duplicate()
	if id == MountIsolation.HARD:
		m.erase(place)
	else:
		m[place] = id
	if m.is_empty():
		_project.mission.erase("mounts")
	else:
		_project.mission["mounts"] = m
	revision += 1


## A project the Design Space saved holds its edited frame document in `Project.airframe` (the shell's
## `_sync_design_space`). When that document is the class's own frame (same id) it is the session's
## editable document again, with the GLB's baseline; `_project.airframe` is cleared so `build` applies the
## edit once (`frame_edit`), not twice. A drawing of any other frame stays the Airframe room's.
func _adopt_saved_frame() -> void:
	if _frame_doc == null or _project.airframe.is_empty():
		return
	if String(_project.airframe.get("id", "")) != _frame_doc.id:
		return
	var saved := AirframeDocument.from_dictionary(_project.airframe)
	if saved.plates.is_empty():
		return
	_frame_doc = saved
	_project.airframe = {}


## A project that already flies a drawn frame (Project.airframe) keeps it, so the GLB's document is
## not loaded over it: the frame ops refuse and the plan editor stays the place to edit that drawing.
func _load_frame_document() -> void:
	_frame_doc = null
	_frame_baseline = {}
	if not FRAME_DOCUMENTS.has(drone_class):
		return
	# A drawing of ANOTHER frame (the Airframe room's) keeps the document out; `_adopt_saved_frame` takes the rest.
	if not _project.airframe.is_empty() and String(_project.airframe.get("id", "")) != String(selection.get("frame", _class_frame_id())) \
			and String(_project.airframe.get("id", "")) != _class_frame_id():
		return
	# The drawing of the frame that is FITTED when one exists (a swapped-in frame), else the class's own.
	var path := frame_document_path(String(selection.get("frame", "")))
	if path == "":
		path = String(FRAME_DOCUMENTS[drone_class])
	var doc := AirframeDocument.load_from(path)
	if doc.plates.is_empty() or doc.id == "":
		return
	_frame_doc = doc
	_frame_baseline = FittedFrame.drawn(doc)


## The document path that draws frame `frame_id`, "" when no frame document describes it.
static func frame_document_path(frame_id: String) -> String:
	if frame_id == "":
		return ""
	var paths: Array = FRAME_DOCUMENTS.values()
	paths.append_array(extra_documents.values())
	for path in paths:
		if not _doc_ids.has(path):
			_doc_ids[path] = AirframeDocument.load_from(String(path)).id
		if _doc_ids[path] == frame_id:
			return String(path)
	return ""


## How many plates the drawing had when it opened: what an edit's plates are counted against.
func frame_baseline_plates() -> int:
	return int(_frame_baseline.get("plates", 0))


## The baseline a frame's edits are measured against: the drawing the Design Space opens on when one ships
## for that frame (`frame_document_path`), else the document generated from its catalogue entry. The
## two differ (a shipped drawing is not the generated one), so every reader of a SAVED edit (this session,
## `Project.to_build`, the Lab) must take the same one or save and reopen weigh a different frame.
static func frame_baseline(frame: Dictionary) -> Dictionary:
	var path := frame_document_path(String(frame.get("part_id", "")))
	if path == "":
		return FittedFrame.baseline(frame)
	return FittedFrame.drawn(AirframeDocument.load_from(path))


func _class_frame_id() -> String:
	return AirframeDocument.load_from(String(FRAME_DOCUMENTS[drone_class])).id


## The default drone of a class: what a new project of that class opens on. Null for a
## coming-soon or unknown class.
static func default_for_class(class_id: String) -> DesignSession:
	if not DroneClass.is_available(class_id):
		return null
	return from_project(DroneClass.starting_project(class_id, "Design session"))


## A copy of `session` with one part changed: what a swap WOULD build, without touching `session`.
static func from_selection(session: DesignSession, category: String, part_id: String) -> DesignSession:
	var trial := DesignSession.new()
	trial._project = session._project
	trial.drone_class = session.drone_class
	trial.selection = session.selection.duplicate(true)
	trial.selection[category] = part_id
	# The edited frame comes along (read only), so a previewed swap is measured on the frame on screen.
	trial._frame_doc = session._frame_doc
	trial._frame_baseline = session._frame_baseline
	trial.harness_overrides = session.harness_overrides
	trial.tweaks = session.tweaks
	return trial


## The selection as physics. Null if a required part is missing from `catalog`.
func build(catalog: PartsCatalog) -> Build:
	_project.parts = selection.duplicate(true)
	var b := _project.to_build(catalog)
	if b != null:
		var edit := frame_edit(catalog)
		if not edit.is_empty():
			b.set_frame_edit(edit)
		# The drawing the Frame Tests tab reads (`FrameTestReport.inputs_of`): the held one, else the one the catalogue frame generates.
		var own := frame_document()
		b.drawn_frame = own if own != null and frame_editable() else (AirframeDocument.from_catalog_frame(b.frame) if not b.frame.is_empty() else null)
	if b != null:
		var reweigh := false
		# The project's own harness already flew in through `Project.to_build`; the session's table wins
		# whenever it differs (an edit, or a reset to {}), and only then is a re-weigh needed.
		if harness_overrides != _project.harness:
			b.harness = Harness.from_overrides(harness_overrides)
			reweigh = true
		if not tweaks.is_default():
			b.set_assembly(tweaks.resolved_m(b))
			reweigh = false
		elif not b.mount.is_empty():
			# A fitted soft mount is a pad only once the assembly carries its thickness: `Build.mount` alone
			# leaves `soft_mount_m` at 0 (no pad: no mass, `mount_tier` "no_mount"), so a grommet chosen on a
			# design with no other tweak would change nothing. Only the pad is resolved, at the fitted part's
			# own nominal thickness (AssemblyTweaks' default for it), so every other assembly value stays as
			# a design with no mount builds it. No mount fitted leaves this whole branch unrun.
			b.set_assembly({"soft_mount_m": tweaks.value_mm(AssemblyTweaks.SOFT_MOUNT, b) / 1000.0})
			reweigh = false
		if not _project.printing.is_empty():
			b.set_printing(_project.printing.duplicate(true))
			reweigh = false
		# Assigning the harness does not re-weigh the aircraft, so a build with authored harness values
		# and nothing else to recompute would carry the DEFAULT harness's mass in its AUW and centre of
		# mass (found choosing a capacitor: the part changed, the weight did not).
		if reweigh:
			b.set_assembly(b.assembly)
	# A test seam (tests/test_frame_goals.gd, goals never change physics): a payload goal adding a gram. Never on in the app.
	if b != null and FrameGoals.plant == "goal_adds_mass" and frame_targets().has(FrameGoals.PAYLOAD):
		b.payload_mass_g += 1.0
	# A test seam (tests/test_real_tests.gd, a measurement never replaces a prediction): a frame mass record overwriting the model's.
	if b != null and RealTests.plant == "measured_overwrites":
		for r in real_tests():
			if str(r["kind"]) == RealTests.KIND_FRAME_MASS:
				b.frame = b.frame.duplicate(true)
				b.frame["mass_g"] = float(r["inputs"]["mass"]["value"])
	return b


## The edit the frame document makes to the fitted frame (`FittedFrame.edit_of`), `{}` when there is
## none: no document, a different frame fitted (the drawing belongs to the frame it was drawn on),
## or a document still as loaded.
func frame_edit(catalog: PartsCatalog) -> Dictionary:
	if _frame_doc == null or String(selection.get("frame", "")) != _frame_doc.id:
		return {}
	return FittedFrame.edit_of(catalog.get_part(_frame_doc.id), _frame_doc, _frame_baseline)


## What `document` would change about the fitted `frame`, measured from the drawing this design opened on.
func frame_edit_of(frame: Dictionary, document: AirframeDocument) -> Dictionary:
	return FittedFrame.edit_of(frame, document, _frame_baseline)


## True when the fitted frame is not the class's own and no document draws it: the 3D view then still
## shows the class model, and the design says so (a callout) instead of drawing a frame it does not have.
func frame_has_no_drawing() -> bool:
	var id := String(selection.get("frame", ""))
	if id == "" or DroneClass.is_own_frame(drone_class, id):
		return false
	return frame_document_path(id) == ""


## Swaps one part of the selection (the session's only edit so far). False for an unknown category.
func set_part(category: String, part_id: String) -> bool:
	if not selection.has(category):
		return false
	selection[category] = part_id
	_changed()
	return true


## The vital signs, read straight off the selection's `Build`: nothing is computed here, and nothing
## is cached, so a changed selection can never show last build's figures. Empty if it cannot build.
## Keys: auw_g, thrust_to_weight, hover_throttle (0..1), flight_time_min, top_speed_kmh.
func readouts(catalog: PartsCatalog) -> Dictionary:
	return readouts_of(build(catalog))


## The five readouts of one `Build`, read straight off it. Empty for null, and for a build with a required part
## taken off (`Build.absent`): the panel shows dashes, as it did when such a selection did not build at all.
static func readouts_of(b: Build) -> Dictionary:
	if b == null or not b.is_flyable():
		return {}
	return {
		"auw_g": b.all_up_weight_g(),
		"thrust_to_weight": b.thrust_to_weight(),
		"hover_throttle": b.hover_throttle(),
		"flight_time_min": b.flight_time_min(),
		"top_speed_kmh": b.top_speed_kmh(),
	}


## Click to swap: fits `part_id` as `category` unless `PartSwap.judge` refuses it. Returns the
## verdict ({ok, reason, ...}); a refused swap leaves the selection and both stacks untouched.
func swap(catalog: PartsCatalog, category: String, part_id: String) -> Dictionary:
	var verdict := PartSwap.judge(self, catalog, category, part_id, false)
	if not verdict["ok"]:
		return verdict
	if String(selection.get(category, "")) == part_id:
		return verdict
	_push_undo("swap %s" % category)
	selection[category] = part_id
	_changed()
	return verdict


## Swaps the frame for the catalog frame `frame_id`, drawn from ITS document (never the old frame's plates
## under a new name), or, for a frame nothing draws, with the class model left as it was. One undo
## step restores the selection AND the document that was on screen (edits included). The verdict carries
## `dropped_edits`: whether the frame being left had edits, which the swap discards.
func swap_frame(catalog: PartsCatalog, frame_id: String) -> Dictionary:
	# A frame with no drawing is still fitted (any part on any drone): the class model stays on screen
	# and `frame_has_no_drawing` says so as a callout; only a drawing makes it editable.
	if catalog.get_part(frame_id).is_empty():
		return FrameTools.refuse("%s is not in the catalog." % frame_id)
	var verdict := PartSwap.judge(self, catalog, "frame", frame_id, false)
	verdict["dropped_edits"] = false
	if not verdict["ok"] or String(selection.get("frame", "")) == frame_id:
		return verdict
	verdict["dropped_edits"] = not frame_edit(catalog).is_empty()
	_push_undo("swap the frame")
	selection["frame"] = frame_id
	_load_frame_document()
	_changed()
	return verdict


# ---------------------------------------------------------------------------
# Shelf, drop and remove (Section 5)
# ---------------------------------------------------------------------------

## Drops `part_id` at `point` (the class GLB's root frame, metres; `map` from PartSnap.mount_map).
## Returns PartSnap.resolve's verdict, plus `replaced` (the id taken off, now back on the shelf) on a
## snap. Only a "snap" changes the selection, with one undo step; dropping the part already fitted
## is a snap that changes nothing and adds no step.
func drop(catalog: PartsCatalog, part_id: String, point: Vector3, map: Dictionary) -> Dictionary:
	var verdict := PartSnap.resolve(self, catalog, part_id, point, map)
	verdict["replaced"] = ""
	if verdict["kind"] != "snap":
		return verdict
	var category := String(verdict["category"])
	if String(selection.get(category, "")) == part_id:
		return verdict
	verdict["replaced"] = String(selection.get(category, ""))
	_push_undo("add a part")
	selection[category] = part_id
	_changed()
	return verdict


## Takes the part of slot `category` (a category, or "category#N" for an extra instance) off the drone, with one
## undo step. A required part may be removed (any-part): the drone still builds, with that part absent, its
## flight numbers read zero and its warnings say "cannot fly"; `flight_state` says what is missing. An EXTRA
## instance is deleted from the selection; a primary slot is set to "". The frame cannot be removed. {ok, reason}.
## (`PartEdit.remove` is the edit path callers use; it adds the warnings.)
func remove(category: String) -> Dictionary:
	if category == "frame":
		return FrameTools.refuse("The frame is the drone; swap it instead of removing it.")
	if ProjectSchema.is_visual(category):
		if String(selection.get(category, "")) == "" and (selection.has(category) or not SwapLook.class_draws(drone_class, category)):
			return FrameTools.refuse("Nothing is fitted there.")
		_push_undo("remove %s" % category)
		selection[category] = ""   # present and empty: taken off (absent would mean "as the class model draws it")
		_changed()
		return {"ok": true, "reason": ""}
	if not selection.has(category):
		return FrameTools.refuse("%s is not a part of this drone." % category)
	if String(selection[category]) == "":
		return FrameTools.refuse("Nothing is fitted there.")
	_push_undo("remove %s" % category)
	if ProjectSchema.is_extra_slot(category):
		selection.erase(category)
	else:
		selection[category] = ""
	_changed()
	return {"ok": true, "reason": ""}


## Fits `part_id` in a NEW slot (an extra instance "battery#2", or a primary that was removed), one undo step.
## No judging here: `PartEdit.add` is the caller that does.
func add_slot(slot: String, part_id: String) -> void:
	_push_undo("add a part")
	selection[slot] = part_id
	_changed()


## Fills several slots at once (PartEdit.many), as one undo step.
func set_slots(parts: Dictionary) -> void:
	_push_undo("change parts")
	selection.merge(parts, true)
	_changed()


## Removes whatever is drawn on a mount address ("part/battery", "part/motor/FL").
func remove_at(address: String) -> Dictionary:
	var category := PartSnap.category_at(address)
	if category == "":
		return FrameTools.refuse("Nothing removable is there.")
	return remove(category)


## {flies: bool, missing: [required categories], line: "no battery: cannot fly" or ""}.
func flight_state(catalog: PartsCatalog) -> Dictionary:
	var missing := PartSnap.missing_required(self, catalog)
	var b := build(catalog)
	var flies := missing.is_empty() and b != null and b.is_flyable()
	var line := PartSnap.cannot_fly_line(missing)
	if not flies and line == "":
		line = "does not build: cannot fly"
	return {"flies": flies, "missing": missing, "line": line}


## The shelf beside the drone: catalog parts by category, minus what is fitted (PartSnap.shelf).
func shelf(catalog: PartsCatalog) -> Array:
	return PartSnap.shelf(self, catalog)


# ---------------------------------------------------------------------------
# Frame edits (Section 4)
# ---------------------------------------------------------------------------

## The frame as edited, or null when this drone has no editable frame drawing. The caller reads it
## and must not write it: every write goes through the ops below, which keep the history.
func frame_document() -> AirframeDocument:
	return _frame_doc


## Whether the frame ops apply: a document is loaded and the frame it describes is fitted.
func frame_editable() -> bool:
	return _frame_doc != null and String(selection.get("frame", "")) == _frame_doc.id


## Which document plate a GLB mesh (frame_arm_FL, frame_plate_top) is; -1 if none.
func plate_of_mesh(mesh_name: String) -> int:
	return FrameTools.plate_of_mesh(_frame_doc, mesh_name)


## Which (plate, hole) a pick proxy (pick_hole_arm_FL_2) is; Vector2i(-1, -1) if none.
func hole_of_proxy(proxy_name: String) -> Vector2i:
	return FrameTools.hole_of_proxy(_frame_doc, proxy_name)


## Drills a `d_mm` hole at `point_mm` (the plate's plan mm). `d_mm` from FrameTools.DRILL_SIZES or
## free. Returns {ok, reason}; a refusal changes nothing, history included.
func drill(plate_index: int, point_mm: Vector2, d_mm: float) -> Dictionary:
	return _frame_op(func(doc: AirframeDocument) -> Dictionary:
		return FrameTools.drill(doc, plate_index, point_mm, d_mm), "drill a hole")


## Cuts a pocket: `shape` is a closed polygon from FrameTools.rect_pocket or FrameTools.slot_pocket.
func pocket(plate_index: int, shape: PackedVector2Array) -> Dictionary:
	return _frame_op(func(doc: AirframeDocument) -> Dictionary:
		return FrameTools.pocket(doc, plate_index, shape), "cut a pocket")


## Fills hole (or pocket) `hole_index` of a plate back in.
func fill(plate_index: int, hole_index: int) -> Dictionary:
	return _frame_op(func(doc: AirframeDocument) -> Dictionary:
		return FrameTools.fill(doc, plate_index, hole_index), "fill a hole")


## "Add arm bolts" (frame work item 6): draws the bolts `JointStrength.propose_arm_bolts` places, as real matching holes in each arm and the plate
## that holds it, with a screw each. One undo step; a refusal changes nothing. Only ever on the user's asking.
func add_arm_bolts() -> Dictionary:
	return _frame_op(func(doc: AirframeDocument) -> Dictionary:
		var done := JointStrength.add_arm_bolts(doc)
		return done if bool(done["ok"]) else FrameTools.refuse(str(done["reason"])), "add arm bolts")


func set_plate_thickness(plate_index: int, thickness_mm: float) -> Dictionary:
	return _frame_op(func(doc: AirframeDocument) -> Dictionary:
		return FrameTools.set_thickness(doc, plate_index, thickness_mm), "set plate thickness")


## Sets an arm's width, as a multiple of the arm as drawn (FrameTools.ARM_WIDTH_MIN..MAX).
func set_arm_width(plate_index: int, scale: float) -> Dictionary:
	return _frame_op(func(doc: AirframeDocument) -> Dictionary:
		return FrameTools.set_arm_width(doc, plate_index, scale), "set arm width")


## Runs one op on a COPY of the document, and adopts the copy (with one undo step) only on `ok`, so a
## refusal can leave nothing behind even if an op wrote before it refused.
func _frame_op(op: Callable, step_name := "frame edit") -> Dictionary:
	if _frame_doc == null:
		return FrameTools.refuse("This frame has no drawing here, so it cannot be edited; the class model stands in for it." if frame_has_no_drawing()
			else "This class's frame is moulded or ducted and has no editable drawing.")
	if not frame_editable():
		if frame_has_no_drawing():
			return FrameTools.refuse("This frame has no drawing yet, so it cannot be edited here; the class model is shown in its place.")
		return FrameTools.refuse("Frame edits are for the frame the drawing was made from; swap it back to edit.")
	var trial := AirframeDocument.from_dictionary(_frame_doc.to_dictionary())
	var verdict: Dictionary = op.call(trial)
	if not verdict.get("ok", false):
		return verdict
	JointStrength.sync_arm_bolt_screws(trial)
	_push_undo(step_name)
	_frame_doc = trial
	_changed()
	return verdict


## Takes a frame document the plan editor has been editing (as a dictionary) as THE frame document:
## the room edits a copy, and this is how the copy reaches the design. Refused (false) when the frame
## is not editable or the dictionary describes another frame. `push_undo` records one undo step first.
func adopt_frame_document(frame_dict: Dictionary, push_undo := true, step_name := "frame edit") -> bool:
	if not frame_editable() or String(frame_dict.get("id", "")) != _frame_doc.id:
		return false
	var doc := AirframeDocument.from_dictionary(frame_dict)
	if doc.plates.is_empty():
		return false
	if push_undo:
		_push_undo(step_name)
	_frame_doc = doc
	_changed()
	return true


## Puts a saved selection and frame document ({} = leave the document as drawn) into this session
## and clears the history. DesignFile has already checked both; this does not.
func restore_state(p_selection: Dictionary, frame_dict: Dictionary, p_harness := {}, p_tweaks := {}, p_config := {}, p_printing := {}, p_records := [], p_payload := {}, p_goals := []) -> void:
	selection = p_selection.duplicate(true)
	_project.payload = (p_payload as Dictionary).duplicate(true)
	_project.mission = _keep_push(_mission_of(p_goals))
	_project.config = (p_config as Dictionary).duplicate(true)
	_project.printing = (p_printing as Dictionary).duplicate(true)
	_project.print_records = (p_records as Array).duplicate(true)
	harness_overrides = (p_harness as Dictionary).duplicate(true)
	tweaks = AssemblyTweaks.from_dict(p_tweaks)
	if not frame_dict.is_empty() and _frame_doc != null:
		if String(frame_dict.get("id", "")) != _frame_doc.id and frame_document_path(String(frame_dict.get("id", ""))) != "":
			# A saved swap: the baseline is the swapped-in frame's own drawing, not the class's.
			_frame_baseline = FittedFrame.drawn(AirframeDocument.load_from(frame_document_path(String(frame_dict.get("id", "")))))
		_frame_doc = AirframeDocument.from_dictionary(frame_dict)
	_undo.clear()
	_redo.clear()
	_changed()


## The Config decisions of this design (motor spin, ports, failsafe, rates: `Project.config`, sparse). They
## build into the aircraft (`Project.to_build` -> `Build.set_config`), so the sim flies them.
func config() -> Dictionary:
	return _project.config.duplicate(true)


## Sets the Config decisions as one undo step. False when nothing changes.
func set_config(p_config: Dictionary, push_undo := true) -> bool:
	if p_config == _project.config:
		return false
	if push_undo:
		_push_undo("change the config")
	_project.config = p_config.duplicate(true)
	_changed()
	return true


## The payload part of this design (`Project.payload`, PayloadPart's saved form), `{}` for none.
func payload() -> Dictionary:
	return _project.payload.duplicate(true)


## Sets the payload as one undo step; `{}` removes it. False when nothing changes.
func set_payload(p_payload: Dictionary, push_undo := true) -> bool:
	if p_payload == _project.payload:
		return false
	if push_undo:
		_push_undo("change the payload")
	_project.payload = p_payload.duplicate(true)
	_changed()
	return true


## The air and pack temperature, C (`Project.air.pack_temp_c`).
func pack_temp_c() -> float:
	return _project.pack_temp_c()


## Sets it as one undo step. False when nothing changes.
func set_pack_temp_c(temp_c: float, push_undo := true) -> bool:
	if temp_c == pack_temp_c():
		return false
	if push_undo:
		_push_undo("change the temperature")
	_project.set_pack_temp_c(temp_c)
	_changed()
	return true


## The builder's own figures for single cells (`PackCells`).
func cell_entries() -> Dictionary:
	return _project.cells.duplicate(true)


## Sets them as one undo step. False when nothing changes.
func set_cell_entries(block: Dictionary, push_undo := true) -> bool:
	if block == _project.cells:
		return false
	if push_undo:
		_push_undo("change a cell")
	_project.cells = block.duplicate(true)
	_changed()
	return true


## What this design is for (MissionGoals ids, in the table's order), `[]` for none. Goals order the warnings and steer the suggestions
## (MissionGoals); they change no physics.
## The project's mission block as the session holds it (goals), a copy; `OpCtx.sync_back` writes it into the saved project.
func mission_block() -> Dictionary:
	return _project.mission.duplicate(true)


func goals() -> Array:
	return MissionGoals.normalise(_project.mission.get("goals", []))


## Sets the goals as one undo step (unknown ids dropped). False when nothing changes.
func set_goals(p_goals: Array, push_undo := true) -> bool:
	var next := _keep_push(_mission_of(p_goals))
	if next == _project.mission:
		return false
	if push_undo:
		_push_undo("change the goals")
	_project.mission = next
	_changed()
	return true


func _keep_push(mission: Dictionary) -> Dictionary:
	if _project.mission.has("push"):
		mission["push"] = (_project.mission["push"] as Dictionary).duplicate(true)
	if _project.mission.has("tests"):
		mission["tests"] = (_project.mission["tests"] as Dictionary).duplicate(true)
	if _project.mission.has("crash"):
		mission["crash"] = (_project.mission["crash"] as Dictionary).duplicate(true)
	if _project.mission.has("real_tests"):
		mission["real_tests"] = (_project.mission["real_tests"] as Array).duplicate(true)
	if _project.mission.has("care"):
		mission["care"] = (_project.mission["care"] as Dictionary).duplicate(true)
	if _project.mission.has("targets") and FrameGoals.plant != "goals_wipe_targets":
		mission["targets"] = (_project.mission["targets"] as Dictionary).duplicate(true)
	return mission


static func _mission_of(p_goals: Variant) -> Dictionary:
	var clean := MissionGoals.normalise(p_goals)
	return {} if clean.is_empty() else {"goals": clean}


## The printing decisions of this design (clearance, mounts, the kept findings: `Project.printing`, sparse)
## and the record of what was printed (`Project.print_records`, newest last). Settings build into the
## aircraft (`Build.set_printing`); the records are what a later divergence check compares against.
func printing() -> Dictionary:
	return _project.printing.duplicate(true)


## Sets the printing decisions as one undo step. False when nothing changes.
func set_printing(p_printing: Dictionary, push_undo := true) -> bool:
	if p_printing == _project.printing:
		return false
	if push_undo:
		_push_undo("change print settings")
	_project.printing = p_printing.duplicate(true)
	_changed()
	return true


func print_records() -> Array:
	return _project.print_records.duplicate(true)


## Notes that a part was printed. Not an undoable edit (a print is a thing that happened).
func add_print_record(record: Dictionary) -> void:
	_project.print_records.append(record.duplicate(true))
	_changed()


## What differs from what was printed: `PrintedDivergence.check` on this design's records, no container.
func print_divergence(catalog: PartsCatalog) -> Array:
	var b := build(catalog)
	return PrintedDivergence.check(_project, null, b) if b != null else []


## Sets the authored harness (a sparse override table) as one undo step. False when nothing changes.
func set_harness_overrides(overrides: Dictionary, push_undo := true) -> bool:
	if overrides == harness_overrides:
		return false
	if push_undo:
		_push_undo("change the harness")
	harness_overrides = overrides.duplicate(true)
	_changed()
	return true


## Sets the assembly tweaks as one undo step. False when nothing changes.
func set_tweaks(p_tweaks: AssemblyTweaks, push_undo := true) -> bool:
	if p_tweaks.to_dict() == tweaks.to_dict():
		return false
	if push_undo:
		_push_undo("move a part")
	tweaks = AssemblyTweaks.from_dict(p_tweaks.to_dict())
	_changed()
	return true


func _snapshot() -> Dictionary:
	return {"pack_temp_c": pack_temp_c(), "cells": _project.cells.duplicate(true), "mission": _project.mission.duplicate(true), "payload": _project.payload.duplicate(true), "printing": _project.printing.duplicate(true), "config": _project.config.duplicate(true), "harness": harness_overrides.duplicate(true), "tweaks": tweaks.to_dict(),
		"selection": selection.duplicate(true),
		"document": _frame_doc.to_dictionary() if _frame_doc != null else {}, "baseline": _frame_baseline.duplicate(true)}


func _restore(entry: Dictionary) -> void:
	selection = (entry["selection"] as Dictionary).duplicate(true)
	harness_overrides = (entry.get("harness", {}) as Dictionary).duplicate(true)
	_project.config = (entry.get("config", {}) as Dictionary).duplicate(true)
	_project.printing = (entry.get("printing", {}) as Dictionary).duplicate(true)
	_project.payload = (entry.get("payload", {}) as Dictionary).duplicate(true)
	_project.mission = (entry.get("mission", {}) as Dictionary).duplicate(true)
	_project.set_pack_temp_c(float(entry.get("pack_temp_c", pack_temp_c())))
	_project.cells = (entry.get("cells", {}) as Dictionary).duplicate(true)
	tweaks = AssemblyTweaks.from_dict(entry.get("tweaks", {}))
	var doc: Dictionary = entry["document"]
	_frame_doc = AirframeDocument.from_dictionary(doc) if not doc.is_empty() else null
	_frame_baseline = (entry.get("baseline", _frame_baseline) as Dictionary).duplicate(true)


## Puts an undo or redo step back. One that only moves the battery target touches nothing else, so nothing is rebuilt.
func _take(entry: Dictionary, now: Dictionary) -> void:
	var a := _bare(entry).duplicate(true)
	var b := _bare(now).duplicate(true)
	(a.get("mission", {}) as Dictionary).erase("battery_tests")
	(b.get("mission", {}) as Dictionary).erase("battery_tests")
	if a == b:
		_project.mission = (entry.get("mission", {}) as Dictionary).duplicate(true)
		revision += 1
		rejudged.emit()
		return
	_restore(entry)
	_changed()


func _changed() -> void:
	revision += 1
	changed.emit()


## `step_name` is what the edit after this snapshot was, in a few plain words ("nudge bolt (Shape)"): Undo and Redo report it
## (`last_step_name`), so an Undo pressed on one tab that takes back an edit made on another says what it took back.
func _push_undo(step_name := "edit") -> void:
	var entry := _snapshot()
	entry[STEP_KEY] = step_name
	_undo.append(entry)
	_redo.clear()
	last_move = "edit"


func can_undo() -> bool:
	return _has_step(_undo)


func can_redo() -> bool:
	return _has_step(_redo)


## Whether `stack` holds a step that would change the design (see `_drop_unchanging`).
func _has_step(stack: Array) -> bool:
	if stack.is_empty():
		return false
	var now := _snapshot().hash()
	for i in range(stack.size() - 1, -1, -1):
		if _bare(stack[i] as Dictionary).hash() != now:
			return true
	return false


## Steps back one swap or frame edit. False if there is nothing to undo.
func undo() -> bool:
	_drop_unchanging(_undo)
	if _undo.is_empty():
		return false
	var entry: Dictionary = _undo.pop_back()
	last_step_name = String(entry.get(STEP_KEY, "edit"))
	var now := _snapshot()
	now[STEP_KEY] = last_step_name
	_redo.append(now)
	last_move = "undo"
	_take(entry, now)
	return true


## Re-applies the last undone swap or frame edit. False if there is nothing to redo.
func redo() -> bool:
	_drop_unchanging(_redo)
	if _redo.is_empty():
		return false
	var entry: Dictionary = _redo.pop_back()
	last_step_name = String(entry.get(STEP_KEY, "edit"))
	var now := _snapshot()
	now[STEP_KEY] = last_step_name
	_undo.append(now)
	last_move = "redo"
	_take(entry, now)
	return true


## What the history last did: "edit" (a step was recorded), "undo" or "redo". The Shape canvas reads it to know whether what it had undone is still ahead.
var last_move := ""
## The name of the step the last Undo or Redo took (see `_push_undo`).
var last_step_name := ""
## Where a history entry keeps the name of the edit that followed it. Not part of the design: `_bare` drops it before two states are compared.
const STEP_KEY := "_step"


## A history entry as a design state (its step name dropped), for comparing with `_snapshot()`.
static func _bare(entry: Dictionary) -> Dictionary:
	if not entry.has(STEP_KEY):
		return entry
	var d := entry.duplicate()
	d.erase(STEP_KEY)
	return d


## A step that would leave the design exactly as it is, is not a step: it is dropped from the top of `stack` so an Undo or Redo always changes something
## (the Shape canvas hands its edits over as one step of the design, which the canvas has already undone one by one).
func _drop_unchanging(stack: Array) -> void:
	if stack.is_empty():
		return
	var now := _snapshot().hash()
	while not stack.is_empty() and _bare(stack.back() as Dictionary).hash() == now:
		stack.pop_back()
