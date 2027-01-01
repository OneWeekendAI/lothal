class_name DesignFile
extends RefCounted
## Save and load of a Design Space drone (PLAN Section 9, the logic half). No Node, no drawing.
##
## A design file is versioned JSON: the class, the part id of every category ("" = taken off), and
## the frame document as edited (when the class has one). Undo history is NOT saved. The shelf is
## not stored either: it is the catalog minus what is fitted, so the selection already carries it.
##
## Floats are written at full precision, so a reload is bit for bit. A load never crashes: it returns
## {ok: false, reason} with one line for a missing/unknown part, an unknown category, a malformed
## frame document, a newer version, or a file that is not a design at all.
##
## The payload part ("payload", sparse: absent is none, so every file written before it reopens unloaded) rides in the file too.
## The goals ("goals", sparse: MissionGoals ids; absent is none) ride in the file the same way.
## The real tests ("real_tests", sparse: `RealTests` records, measured figures beside the prediction they check) ride it the same way.
## The frame goals ("targets", sparse: `FrameGoals`, the builder's purpose and target figures; absent is no goals) ride it the same way.
## The crash block's typed crush distance ("crash": {"crush_mm": d}, sparse; absent, from any file written before it, is the derived
## default 21.8 mm, `CrashCases.default_crush_mm`) rides it too. The format VERSION is unchanged: the key is optional, so older Lothals
## that read the file ignore it and older files need no migration step beyond that default.
## The protection checklist's ticks ("protection": {"ticked": [item ids]}, sparse) ride it the same way: absent opens with nothing ticked.
## Beside them "offsets": {"antenna"|"vtx": [aft mm, up mm]} (only moved parts): absent opens with each part where the class model draws it.
## The Vibration tab's band ("vibration": {"band": fraction}, sparse) rides it the same way: absent opens at VibrationMap.BAND_DEFAULT.
## The soft mounts ("mounts": {"fc": id, "camera": id}, sparse) ride it too: absent, or a part no longer offered, opens as the hard mount.
## The authored harness ("harness"), the assembly tweaks ("assembly") and the Config decisions ("config"), the printing decisions and print records ("printing", "print_records") ride in the file when they are
## not the as-built defaults; a file without them opens as built. Not covered yet: a project that flies a
## drawn `Project.airframe`.

const FORMAT := "lothal-design"
const VERSION := 1
const EXTENSION := "lothaldesign"
## Where designs live by default. Tests point this at a scratch folder.
static var dir := "user://designs"


## The file's content for `session`.
static func to_dict(session: DesignSession, design_name: String = "") -> Dictionary:
	var out := {"format": FORMAT, "version": VERSION, "name": design_name,
		"class": session.drone_class, "parts": session.selection.duplicate(true)}
	var doc := session.frame_document()
	if doc != null:
		out["frame_document"] = doc.to_dictionary()
	if not session.harness_overrides.is_empty():
		out["harness"] = session.harness_overrides.duplicate(true)
	if not session.config().is_empty():
		out["config"] = session.config()
	if not session.printing().is_empty():
		out["printing"] = session.printing()
	if session.pack_temp_c() != PackCold.REFERENCE_C:
		out["pack_temp_c"] = session.pack_temp_c()
	if not session.cell_entries().is_empty():
		out["cells"] = session.cell_entries()
	if session.battery_target() != PackTestReport.DEFAULT_TARGET:
		out["battery_target"] = session.battery_target()
	if not session.payload().is_empty():
		out["payload"] = session.payload()
	if not session.goals().is_empty():
		out["goals"] = session.goals()
	if not session.crash_state().is_empty():
		out["crash"] = session.crash_state()
	if not session.real_tests().is_empty() and RealTests.plant != "records_not_saved":
		out["real_tests"] = session.real_tests()
	if not CareLog.is_empty(session.care()) and CareLog.plant != "file_drops_care":
		out["care"] = session.care()
	if not session.frame_targets().is_empty() and FrameGoals.plant != "targets_not_saved":
		out["targets"] = session.frame_targets()
	var prot_out := {}
	if not session.build_ticks().is_empty() and FrameBuildTab.plant != "session_ticks_not_saved":
		out["build_ticks"] = (session.build_ticks().keys() as Array)
	if not session.protection_ticks().is_empty() and ElectronicsProtection.plant != "ticks_not_saved":
		prot_out["ticked"] = (session.protection_ticks().keys() as Array)
	var offs := session.protection_offsets()
	if not offs.is_empty():
		var o := {}
		for k in offs:
			o[k] = [(offs[k] as Vector2).x, (offs[k] as Vector2).y]
		prot_out["offsets"] = o
	if not prot_out.is_empty():
		out["protection"] = prot_out
	if not is_equal_approx(session.vibration_band(), VibrationMap.BAND_DEFAULT):
		out["vibration"] = {"band": session.vibration_band()}
	var mounts := {}
	for place in [MountIsolation.PLACE_FC, MountIsolation.PLACE_CAMERA]:
		if session.mount_choice(place) != MountIsolation.HARD:
			mounts[place] = session.mount_choice(place)
	if not mounts.is_empty():
		out["mounts"] = mounts
	if not session.print_records().is_empty():
		out["print_records"] = session.print_records()
	if not session.tweaks.is_default():
		out["assembly"] = session.tweaks.to_dict()
	return out


## The design revision a real test is stamped with (frame item 20): a short fingerprint of what the aircraft IS (class, parts, frame
## drawing, harness, config, payload, mounts, assembly), not of the notes kept beside it (results, ticks, goals). Worked from the
## file's own text so a saved and reopened design keeps the same revision.
const REVISION_KEYS := ["class", "parts", "frame_document", "harness", "config", "payload", "mounts", "assembly"]


static func design_revision(session: DesignSession) -> String:
	if session == null:
		return ""
	var d := to_dict(session)
	var keep := {}
	for k in REVISION_KEYS:
		if d.has(k):
			keep[k] = d[k]
	return JSON.stringify(JSON.parse_string(JSON.stringify(keep)), "", true).md5_text().left(12)


## Writes the design to `path` (default: dir/<name>.lothaldesign), atomically. {ok, reason, path}.
static func save(session: DesignSession, design_name: String, path: String = "") -> Dictionary:
	if path == "":
		path = path_for(design_name)
	if not DirAccess.dir_exists_absolute(path.get_base_dir()):
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var text := JSON.stringify(to_dict(session, design_name), "  ", true, true)
	var temp := path + ".tmp"
	var handle := FileAccess.open(temp, FileAccess.WRITE)
	if handle == null:
		return _no("Could not write %s." % path.get_file())
	handle.store_string(text)
	handle.close()
	var d := DirAccess.open(path.get_base_dir())
	if d == null or d.rename(temp.get_file(), path.get_file()) != OK:
		if d != null:
			d.remove(temp.get_file())
		return _no("Could not replace %s." % path.get_file())
	return {"ok": true, "reason": "", "path": path}


static func path_for(design_name: String) -> String:
	var safe := design_name.strip_edges().validate_filename()
	if safe == "":
		safe = "design"
	return "%s/%s.%s" % [dir, safe, EXTENSION]


## Design file names in `dir`, sorted.
static func list() -> PackedStringArray:
	var out := PackedStringArray()
	var d := DirAccess.open(dir)
	if d == null:
		return out
	for f in d.get_files():
		if f.get_extension() == EXTENSION:
			out.append(f)
	out.sort()
	return out


## {ok, reason, session, name}. On refusal `session` is null.
static func load_file(path: String, catalog: PartsCatalog) -> Dictionary:
	if not FileAccess.file_exists(path):
		return _no("%s does not exist." % path.get_file())
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		return _no("%s is not a readable design file." % path.get_file())
	if not (parser.data is Dictionary):
		return _no("%s is not a design file." % path.get_file())
	return from_dict(parser.data, catalog)


static func from_dict(d: Dictionary, catalog: PartsCatalog) -> Dictionary:
	if d.get("format", null) != FORMAT:
		return _no("This is not a Lothal design file.")
	var v: Variant = d.get("version", null)
	if not (v is float or v is int) or float(v) != floorf(float(v)) or int(v) < 1:
		return _no("The design file has no usable version.")
	if int(v) > VERSION:
		return _no("This design was saved by a newer Lothal (version %d); this one reads up to %d." % [int(v), VERSION])
	var cls: Variant = d.get("class", null)
	if not (cls is String) or not DroneClass.is_available(cls):
		return _no("Unknown drone class \"%s\"." % str(cls))
	var parts: Variant = d.get("parts", null)
	if not (parts is Dictionary):
		return _no("The design lists no parts.")
	var categories := ProjectSchema.all_categories()
	var extras: Dictionary = {}
	for key in parts:
		if categories.has(key):
			continue
		if key is String and ProjectSchema.is_visual(key):
			var visual_id: Variant = parts[key]
			if not (visual_id is String):
				return _no("The %s entry is not a part id." % key)
			if visual_id != "" and not _in_category(catalog, key, visual_id):
				return _no("Unknown %s part \"%s\"." % [key, visual_id])
			extras[key] = visual_id   # sparse: present = a decision ("" is taken off), absent = as drawn
			continue
		# Extra instances ("battery#2", "gps#2"): carried untouched, judged by their base category.
		var base := ProjectSchema.base_category(String(key))
		if key is String and ProjectSchema.is_extra_slot(key) and ProjectSchema.is_slot_key(key) \
				and (base == "battery" or Build.OPTIONAL_COMPONENTS.has(base)):
			var extra_id: Variant = parts[key]
			if not (extra_id is String) or extra_id == "":
				return _no("The %s entry is not a part id." % key)
			if not _in_category(catalog, base, extra_id):
				return _no("Unknown %s part \"%s\"." % [base, extra_id])
			extras[key] = extra_id
			continue
		return _no("Unknown part category \"%s\"." % str(key))
	var selection := {}
	for category in categories:
		if not parts.has(category):
			return _no("The design does not say what %s is fitted." % category)
		var id: Variant = parts[category]
		if not (id is String):
			return _no("The %s entry is not a part id." % category)
		if id != "" and not _in_category(catalog, category, id):
			return _no("Unknown %s part \"%s\"." % [category, id])
		selection[category] = id
	selection.merge(extras)
	var session := DesignSession.default_for_class(cls)
	if session == null:
		return _no("Could not open a %s drone." % cls)
	var frame: Variant = d.get("frame_document", null)
	var fd: Dictionary = {}
	if session.frame_document() != null:
		if not (frame is Dictionary):
			return _no("The design has no frame document.")
		var why := _frame_problem(frame, session.frame_document())
		if why != "":
			return _no(why)
		fd = frame
	elif frame != null:
		return _no("This class has no editable frame, but the design carries one.")
	var harness: Variant = d.get("harness", {})
	var assembly: Variant = d.get("assembly", {})
	var config: Variant = d.get("config", {})
	session.restore_state(selection, fd, harness if harness is Dictionary else {}, assembly if assembly is Dictionary else {},
		config if config is Dictionary else {},
		(d.get("printing", {}) as Dictionary) if d.get("printing", {}) is Dictionary else {},
		(d.get("print_records", []) as Array) if d.get("print_records", []) is Array else [],
		(d.get("payload", {}) as Dictionary) if d.get("payload", {}) is Dictionary else {},
		(d.get("goals", []) as Array) if d.get("goals", []) is Array else [])
	# The frame goals (item 16): absent, from any file written before them, is no goals; a bad entry is dropped, never guessed.
	var temp_c: Variant = d.get("pack_temp_c", PackCold.REFERENCE_C)
	session.set_pack_temp_c(float(temp_c) if temp_c is float or temp_c is int else PackCold.REFERENCE_C, false)
	var cells: Variant = d.get("cells", {})
	session.set_cell_entries(cells if cells is Dictionary else {}, false)
	session.set_battery_target(PackTestReport.normalise_target(d.get("battery_target", PackTestReport.DEFAULT_TARGET)), false)
	session.set_frame_targets(FrameGoals.normalise(d.get("targets", {})))
	# The real tests (item 20): absent is no records; an unknown kind or malformed entry is dropped, a wrong unit is kept and warned about.
	session.set_real_tests(RealTests.normalise_list(d.get("real_tests", [])))
	# Care and repair (item 21): absent is no history; malformed entries are dropped.
	session.set_care(CareLog.normalise(d.get("care", {})))
	var crush := CrashCases.crush_of(d.get("crash", {}))
	session.set_crash_state({} if is_nan(crush) else {"crush_mm": crush})
	# The build guide's ticks on a frame with no drawing (item 18): absent is nothing ticked.
	var bt := {}
	if d.get("build_ticks", []) is Array:
		for id in d.get("build_ticks", []):
			bt[str(id)] = true
	session.set_build_ticks(bt)
	var prot: Variant = d.get("protection", {})
	var ticks := {}
	if prot is Dictionary and (prot as Dictionary).get("ticked", []) is Array:
		for id in (prot as Dictionary).get("ticked", []):
			ticks[str(id)] = true
	session.set_protection_ticks(ticks)
	for k in DesignSession.PROTECTION_PARTS:
		session.set_protection_offset(k, Vector2.ZERO)
		var ov: Variant = ((prot as Dictionary).get("offsets", {}) as Dictionary).get(k, null) if prot is Dictionary and (prot as Dictionary).get("offsets", {}) is Dictionary else null
		if ov is Array and (ov as Array).size() == 2:
			session.set_protection_offset(k, Vector2(float(ov[0]), float(ov[1])))
	var vib: Variant = d.get("vibration", {})
	session.set_vibration_band(VibrationMap.normalise_band((vib as Dictionary).get("band", null) if vib is Dictionary else null))
	var mts: Variant = d.get("mounts", {})
	for place in [MountIsolation.PLACE_FC, MountIsolation.PLACE_CAMERA]:
		session.set_mount_choice(place, MountIsolation.normalise_mount((mts as Dictionary).get(place, null) if mts is Dictionary else null))
	return {"ok": true, "reason": "", "session": session, "name": str(d.get("name", ""))}


static func _in_category(catalog: PartsCatalog, category: String, id: String) -> bool:
	for p in catalog.list_category(category):
		if p is Dictionary and String(p.get("part_id", "")) == id:
			return true
	return false


## One line on what is wrong with a saved frame document, "" when it is the drawn frame's own kind.
static func _frame_problem(saved: Dictionary, drawn: AirframeDocument) -> String:
	if str(saved.get("id", "")) != drawn.id:
		return "The frame document is for a different frame (\"%s\")." % str(saved.get("id", ""))
	var plates: Variant = saved.get("plates", null)
	if not (plates is Array) or (plates as Array).size() != drawn.plates.size():
		return "The frame document has the wrong plates."
	for p in plates:
		if not (p is Dictionary) or not (p as Dictionary).has("outline") or not ((p as Dictionary)["outline"] is Array):
			return "The frame document has a malformed plate."
		var holes: Variant = (p as Dictionary).get("holes", [])
		if not (holes is Array):
			return "The frame document has malformed holes."
	return ""


static func _no(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "session": null, "name": ""}
