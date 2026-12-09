class_name TestMcpCoverage
extends RefCounted
## COVERAGE of the command layer: no UI/library code outside src/command/ and src/mcp/ may call a banned mutator
## directly. Every way the app changes a project goes through Ops.run, or MCP could not do what the UI does.
##
## The scanner reads every .gd under res://src (comments and string literals stripped, so a doc mention is not a
## call) and flags any line matching a BANNED pattern in a file the pattern does not allow. The list GROWS: each
## area agent adds the direct calls it routed through Ops (see MCP_FULL_TRACKER.md).
## One TestResult per banned pattern, plus the scanner's own checks (it must catch a planted bypass, must not be
## fooled by comments, and must really have read the tree).
##
## PROOF THESE CAN FAIL: MCP_FULL_TRACKER.md, "Mutation proofs".

## {pattern (RegEx), what, allow: [path prefixes where it is legitimately defined / not yet routed (say why)]}
const BANNED := [
	{"pat": "ProjectLibrary\\.delete\\(", "what": "moving a project to the trash", "allow": []},
	{"pat": "ProjectLibrary\\.rename\\(", "what": "renaming a project file",
		"allow": ["src/project/project_trash.gd"]},   # restore appends "(restored)": inside the restore_project op's library
	{"pat": "\\bsession\\.set_payload\\(", "what": "setting the payload on a session", "allow": []},
	{"pat": "PartEdit\\.(swap|add|remove|many)\\(", "what": "a part edit",
		"allow": ["src/design/suggestions.gd"]},   # the library behind the apply_suggestion op
	{"pat": "\\bsession\\.swap\\(", "what": "a part swap on a session", "allow": ["src/design/part_edit.gd"]},
	{"pat": "\\bsession\\.set_slots\\(", "what": "several part edits on a session", "allow": ["src/design/part_edit.gd"]},
	{"pat": "Suggestions\\.apply\\(", "what": "applying a suggestion", "allow": []},
	{"pat": "ProjectLibrary\\.duplicate_of\\(", "what": "duplicating a project", "allow": []},
	{"pat": "ProjectTrash\\.(restore|empty|delete_forever)\\(", "what": "restoring, emptying or purging the project trash", "allow": []},
	{"pat": "\\.(add_version|restore_version)\\(", "what": "a named version", "allow": []},
	{"pat": "DesignFile\\.save\\(", "what": "saving a design file", "allow": []},
	{"pat": "\\bsession\\.(undo|redo)\\(", "what": "undo or redo on a session", "allow": []},
	{"pat": "\\bsession\\.swap_frame\\(", "what": "swapping the frame on a session", "allow": ["src/design/part_edit.gd"]},
	{"pat": "\\bsession\\.drop\\(", "what": "a shelf drop on a session", "allow": []},
	{"pat": "DroneClass\\.apply_to\\(", "what": "writing a drone class into a project", "allow": ["src/design/drone_class.gd"]},
	{"pat": "\\bsession\\.set_(config|printing|tweaks|harness_overrides)\\(", "what": "a config / printing / tweaks / harness edit on a session",
		"allow": ["src/design/suggestions.gd"]},   # the wire gauge of a suggestion: the library behind the apply_suggestion op
	{"pat": "\\.add_print_record\\(", "what": "a print record on a session", "allow": []},
	{"pat": "PrintedExport\\.export_(part|all)\\(", "what": "exporting a printed part", "allow": []},
	# A7: every file an export button writes goes through an export op (the writers' own files may call each other).
	{"pat": "DesignBuildSheet\\.write\\(", "what": "writing the build sheet", "allow": []},
	{"pat": "ConfigSheet\\.write\\(", "what": "writing the config sheet", "allow": []},
	{"pat": "FrameExport\\.write(_parts)?\\(", "what": "writing a frame file (SVG / DXF / STL / HTML / parts)", "allow": []},
	{"pat": "PropExport\\.write\\(", "what": "writing a prop STL", "allow": []},
	{"pat": "PropulsionExport\\.write_", "what": "writing the guard or mount-stack STL", "allow": []},
	{"pat": "\\bStlWriter\\.write(_bodies)?\\(", "what": "writing an STL", "allow": ["src/print/", "src/propulsion/", "src/airframe/frame_export.gd", "src/design/prop_export.gd", "src/lab/"]},
	{"pat": "(Prop|Motor|Pack)Sheet\\.to_text\\(", "what": "writing a specs sheet", "allow": ["src/design/prop_designer.gd", "src/design/motor_designer.gd", "src/design/pack_designer.gd"]},   # the clipboard Copy button; Save-to-file is export_*_specs
	{"pat": "\\b_?tunes\\.(remember|forget)\\(", "what": "saving or forgetting a PID tune",
		"allow": []},
	{"pat": "\\bsession\\.(drill|pocket|fill|set_plate_thickness|set_arm_width|adopt_frame_document)\\(", "what": "a frame-editor edit on a session", "allow": []},
	{"pat": "FrameLibrary\\.(save|delete)\\(", "what": "saving or deleting a drawn frame", "allow": []},
	{"pat": "FrameEdits\\.(add_|round_tight_corners|set_cutting_bit|set_plate_screw_holes_countersunk|replicate_radially)", "what": "a workbench frame edit",
		"allow": ["src/airframe/"]},   # the layouts / library build documents from these
	{"pat": "FrameEdits\\.(set_role|set_thickness|set_plate_z|scale_plate|rotate_plate|move_plate|move_vertex|set_motor_spin|set_motor_tilt|alternate_spins|set_arm_geometry)\\(", "what": "a frame slider / drag edit", "allow": ["src/airframe/"]},
	{"pat": "FrameImport\\.into_document\\(", "what": "importing an SVG / DXF outline into a frame", "allow": []},
	{"pat": "\\.(save_design|save_as|put_record)\\(", "what": "saving a designed prop / motor / pack into the parts file",
		"allow": ["src/lab/custom_motors.gd", "src/lab/designed_packs.gd", "src/lab/custom_propellers.gd", "src/lab/custom_parts.gd"]},
	{"pat": "\\.remove_or_refuse\\(", "what": "deleting a saved prop", "allow": ["src/lab/custom_propellers.gd"]},
	{"pat": "\\bstore\\.(delete|remove|save)\\(", "what": "a designer deleting / saving through its parts store", "allow": ["src/lab/"]},
	{"pat": "BladeLibrary\\.(save|delete|duplicate_of)\\(", "what": "writing the drawn-blade library", "allow": ["src/propulsion/blade_library.gd"]},
	{"pat": "\\.set_used_mah\\(", "what": "setting a pack's stored charge", "allow": ["src/lab/pack_charge.gd", "src/lab/designed_packs.gd"]},
	{"pat": "\\bcharge\\.save\\(", "what": "a designer / chip writing the pack charge file", "allow": []},
	{"pat": "\\bpid_tunes\\.(forget|save)\\(", "what": "the Lab bench saving or forgetting a PID tune", "allow": []},   # the Lab keeps its in-memory remember() for tune_for(); the file write is set_tune
	{"pat": "\\btweaks\\.save\\(", "what": "the Lab writing the global assembly tweaks file", "allow": []},
	{"pat": "\\.record_from\\(", "what": "a bench / flight run writing a pack's drain", "allow": ["src/lab/pack_charge.gd"]},
	{"pat": "\\bdocument\\.(add|remove)\\(", "what": "a creator form / picker editing a custom parts document", "allow": ["src/lab/"]},
	{"pat": "\\b(courses|sites|conditions|site_library|conditions_library|course_library)\\.(save|create|remove|rename|put|select)\\(", "what": "a Field room / Sim edit of the courses, sites or weather libraries",
		"allow": ["src/course/"]},   # the libraries themselves
	{"pat": "\\.absorb_parked_temperatures\\(", "what": "moving parked site temperatures into weather sets", "allow": []},
	{"pat": "\\bworlds\\.(put|import_from|ensure_presets)\\(", "what": "writing the worlds folder", "allow": ["src/world/", "src/ui/field_system.gd"]},   # the room seeds presets when its folder is empty (setup)
	{"pat": "\\blibrary\\.remove\\(", "what": "deleting a recorded flight log", "allow": ["src/sim/flight_log_library.gd"]},
	{"pat": "FrameLayouts\\.apply_layout\\(", "what": "regenerating a frame from its layout (the layout sliders)", "allow": ["src/airframe/"]},   # FrameLayouts.build uses it; the sliders go through frame_regenerate_layout
	{"pat": "PartsTrash\\.(restore|delete_forever|empty)\\(", "what": "restoring or forgetting trashed custom parts", "allow": ["src/lab/parts_trash.gd"]},
]
const EXCLUDED_DIRS := ["src/command/", "src/mcp/"]


static func run() -> Array:
	var r: Array = []
	var files := _read_tree("res://src")
	var hits_by_pattern := {}
	for entry in BANNED:
		hits_by_pattern[entry["pat"]] = []
	for hit in scan(files, BANNED):
		(hits_by_pattern[hit["pat"]] as Array).append("%s:%d" % [hit["file"], hit["line"]])
	for entry in BANNED:
		var hits: Array = hits_by_pattern[entry["pat"]]
		r.append(TestResult.new("coverage: no direct %s outside the command layer (%s)" % [entry["what"], entry["pat"]], hits.is_empty(),
			"call it through Ops.run: " + ", ".join(PackedStringArray(hits))))
	r.append(TestResult.new("coverage scanner: really read the source tree (not vacuous)", files.size() > 150, "%d files" % files.size()))
	r.append(TestResult.new("coverage scanner: reads the command layer and the UI files",
		files.has("src/command/ops_project.gd") and files.has("src/mcp/mcp_core.gd") and files.has("src/ui/design_app.gd"), ""))

	# The scanner must catch a planted bypass (a UI file deleting a project itself) ...
	var planted := {"src/ui/planted.gd": "func f(p):\n\tProjectLibrary.delete(p)\n"}
	var found := scan(planted, BANNED)
	r.append(TestResult.new("coverage scanner: flags a planted bypass with file and line",
		found.size() == 1 and found[0]["file"] == "src/ui/planted.gd" and found[0]["line"] == 2, str(found)))
	var spaced := scan({"src/ui/planted.gd": "func f(s):\n\tvar x := PartEdit.swap( s, c, 'a', 'b')\n"}, BANNED)
	r.append(TestResult.new("coverage scanner: flags a part-edit bypass inside an expression", spaced.size() == 1, str(spaced)))
	# ... and must not be fooled by prose, strings, or an allowed definition.
	var quiet := scan({"src/ui/notes.gd": "# ProjectLibrary.delete(p) is what the op does\nvar s := \"ProjectLibrary.delete(p)\"\nvar t := 1 ## session.set_payload(x)\n"}, BANNED)
	r.append(TestResult.new("coverage scanner: ignores comments and string literals", quiet.is_empty(), str(quiet)))
	var allowed := scan({"src/design/part_edit.gd": "\tsession.swap(catalog, slot, id)\n"}, BANNED)
	r.append(TestResult.new("coverage scanner: an allowed file is not flagged", allowed.is_empty(), str(allowed)))
	var layout_bypass := scan({"src/ui/frame_controls.gd": "func _regenerate(id):\n\tFrameLayouts.apply_layout(document, entry, _layout_params())\n"}, BANNED)
	r.append(TestResult.new("coverage scanner: flags a layout-slider bypass (FrameLayouts.apply_layout in a UI file)",
		layout_bypass.size() == 1 and layout_bypass[0]["line"] == 2, str(layout_bypass)))
	var skipped := scan({"src/command/ops_project.gd": "\tProjectLibrary.delete(p)\n", "src/mcp/mcp_core.gd": "\tProjectLibrary.delete(p)\n"}, BANNED)
	r.append(TestResult.new("coverage scanner: src/command and src/mcp may call the mutators", skipped.is_empty(), str(skipped)))
	return r


## `files` = {res-relative path ("src/ui/x.gd"): text}. -> [{file, line, pat}] for every banned call outside the
## excluded dirs and the pattern's allowed prefixes.
static func scan(files: Dictionary, banned: Array) -> Array:
	var out: Array = []
	for path in files:
		var skip := false
		for dir in EXCLUDED_DIRS:
			if String(path).begins_with(dir):
				skip = true
		if skip:
			continue
		var lines := String(files[path]).split("\n")
		for i in lines.size():
			var code := _code_of(lines[i])
			if code == "":
				continue
			for entry in banned:
				var allowed := false
				for prefix in entry["allow"]:
					if String(path).begins_with(prefix):
						allowed = true
				if allowed:
					continue
				var re := RegEx.create_from_string(entry["pat"])
				if re.search(code) != null:
					out.append({"file": path, "line": i + 1, "pat": entry["pat"]})
	return out


## One source line without its string literals and trailing comment.
static func _code_of(line: String) -> String:
	var out := ""
	var quote := ""
	for i in line.length():
		var c := line[i]
		if quote != "":
			if c == quote and (i == 0 or line[i - 1] != "\\"):
				quote = ""
			continue
		if c == "\"" or c == "'":
			quote = c
			continue
		if c == "#":
			break
		out += c
	return out


static func _read_tree(dir: String) -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out[dir.trim_prefix("res://").path_join(f)] = FileAccess.get_file_as_string(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.merge(_read_tree(dir.path_join(d)))
	return out
