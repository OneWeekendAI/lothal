class_name OpsFrame
extends RefCounted
## The frame editor and the frame workbench (area A3). Registered like every area (see Ops for how to add one).
##
## TWO KINDS of frame, two families of op:
##   * THE FITTED FRAME of a project (the Design Space frame editor: drill, pocket, fill, plate thickness, arm width,
##     and the plan room's hand-over of its edited document): kind project ops on the DesignSession, so they sit on the
##     undo history and sync back like every project op. Read the plates (and their indexes) with get_frame.
##   * THE FRAME LIBRARY (the workbench: new from a layout / catalog frame / copy, add plate / arm / hardware / motor /
##     stack mount / camera cage, cutting bit, round corners, countersinks, import SVG / DXF, save, delete): kind store
##     ops on one drawn frame, named by `frame` (its library id). MCP loads the frame, edits it and saves it in one call.
##     The workbench holds its open document in memory and passes it as OpCtx.frame_doc (+ frame_persist = false): the op
##     then edits THAT object in place, and the room keeps its own undo and its own Save button (frame_save).
##
## Plate and hole numbers are indexes into the document (get_frame lists them).


const DEFAULT_SLOT_WIDTH_MM := 4.0
const NEW_PLATE_MM := 40.0
const NEW_ARM_LENGTH_MM := 110.0
const NEW_ARM_ROOT_MM := 16.0
const NEW_ARM_TIP_MM := 12.0
## The bearings a new arm is offered, in order, and how close to an existing arm counts as lying on top of it.
const COMPASS_SLOTS := [45.0, 135.0, 225.0, 315.0, 0.0, 90.0, 180.0, 270.0]
const ARM_OVERLAP_DEG := 10.0
const MOTOR_OVERLAP_MM := 1.0


static func _a(type: String, description: String, required := false) -> Dictionary:
	return {"type": type, "required": required, "description": description}


static func _frame_arg() -> Dictionary:
	return _a("string", "the drawn frame's library id (list_frames); the workbench passes its open document instead")


static func _edit_def(name: String, description: String, args: Dictionary, fn: Callable, example: Dictionary) -> void:
	var schema := {"frame": _frame_arg()}
	schema.merge(args)
	Ops.register({"name": name, "area": "frame", "kind": "store", "target": "none", "description": description,
		"args": schema, "apply": fn, "parity": {"fixture": "frames", "frame_ui": "live", "args": example}})


static func register() -> void:
	# --- the fitted frame of a project (Design Space) ---
	Ops.register({"name": "get_frame", "area": "frame", "kind": "read", "target": "project",
		"description": "The fitted frame's editable drawing: plates (index, role, thickness, holes and pockets by index), whether it can be edited, and the drill sizes. Use the indexes with frame_drill / frame_pocket / frame_fill.",
		"args": {}, "apply": OpsFrame._get_frame, "parity": {"fixture": "five", "args": {}}})
	Ops.register({"name": "frame_drill", "area": "frame", "kind": "project", "target": "project", "syncs": true,
		"description": "Drill a round hole in a plate of the fitted frame (Drill tool). Refused with a reason when it is too near an edge or another cut.",
		"args": {"plate": _a("integer", "plate index (get_frame)", true), "x_mm": _a("number", "plan x, mm", true), "y_mm": _a("number", "plan y, mm", true),
			"d_mm": _a("number", "hole diameter, mm (FrameTools.DRILL_SIZES or any)", true)},
		"apply": OpsFrame._drill, "parity": {"fixture": "five", "args": {"plate": "$FRAME_ARM", "x_mm": "$FRAME_ARM_X", "y_mm": "$FRAME_ARM_Y", "d_mm": 3.0}}})
	Ops.register({"name": "frame_pocket", "area": "frame", "kind": "project", "target": "project", "syncs": true,
		"description": "Cut a pocket in a plate of the fitted frame: shape rect (a and b are opposite corners; on an arm it runs along the arm) or slot (a to b, width slot_width_mm).",
		"args": {"plate": _a("integer", "plate index", true), "shape": {"type": "string", "required": true, "description": "rect or slot", "enum": ["rect", "slot"]},
			"a": _a("array", "[x, y] mm", true), "b": _a("array", "[x, y] mm", true), "slot_width_mm": _a("number", "slot width (default 4)")},
		"apply": OpsFrame._pocket, "parity": {"fixture": "five", "args": {"plate": "$FRAME_ARM", "shape": "rect", "a": "$FRAME_POCKET_A", "b": "$FRAME_POCKET_B"}}})
	Ops.register({"name": "frame_fill", "area": "frame", "kind": "project", "target": "project", "syncs": true,
		"description": "Fill a hole or pocket of a fitted-frame plate back in (Fill tool).",
		"args": {"plate": _a("integer", "plate index", true), "hole": _a("integer", "hole / pocket index on that plate", true)},
		"apply": OpsFrame._fill, "parity": {"fixture": "five", "pre": [{"op": "frame_drill", "args": {"plate": "$FRAME_ARM", "x_mm": "$FRAME_ARM_X", "y_mm": "$FRAME_ARM_Y", "d_mm": 3.0}}],
			"args": {"plate": "$FRAME_ARM", "hole": "$FRAME_HOLE"}}})
	Ops.register({"name": "frame_set_plate_thickness", "area": "frame", "kind": "project", "target": "project", "syncs": true,
		"description": "Set a fitted-frame plate's thickness, mm (refused outside what the plate can be).",
		"args": {"plate": _a("integer", "plate index", true), "thickness_mm": _a("number", "thickness, mm", true)},
		"apply": OpsFrame._thickness, "parity": {"fixture": "five", "args": {"plate": "$FRAME_ARM", "thickness_mm": 3.5}}})
	Ops.register({"name": "frame_set_arm_width", "area": "frame", "kind": "project", "target": "project", "syncs": true,
		"description": "Set a fitted-frame arm's width as a multiple of the arm as drawn (FrameTools.ARM_WIDTH_MIN..MAX).",
		"args": {"plate": _a("integer", "arm plate index", true), "scale": _a("number", "width multiple of the drawn arm", true)},
		"apply": OpsFrame._arm_width, "parity": {"fixture": "five", "args": {"plate": "$FRAME_ARM", "scale": 1.1}}})
	Ops.register({"name": "adopt_frame_document", "area": "frame", "kind": "project", "target": "project", "syncs": true,
		"description": "Make a whole edited frame document THE fitted frame (the Shape tab's plan editor does this as you draw). Refused if the frame is not the fitted one.",
		"args": {"frame": _a("object", "an AirframeDocument dictionary (get_frame / get_library_frame shape)", true), "push_undo": _a("boolean", "record one undo step first (default true)"), "step": _a("string", "what the edit was, in a few words, for the undo history (default \"frame edit\")")},
		"apply": OpsFrame._adopt, "parity": {"fixture": "five", "args": {"frame": "$FRAME_DOC_MOVED"}}})


	# --- tube arms of a custom class (tube-arm T3): the same ops the class editor's tube fields call ---
	Ops.register({"name": "set_arm_section", "area": "frame", "kind": "store", "target": "none",
		"description": "Set a custom class's arm to a tube (or back to a plate): round_tube (od_mm, wall_mm), rect_tube (width_mm, height_mm, wall_mm) or plate, a length (default the class arm length) and a material (a tube row id such as carbon_roll_wrapped_uni_tube, or material_custom {name, density_kg_m3, youngs_modulus_gpa, strength_mpa}). Joints and hub are kept. Mass, mode and strength are DERIVED; warn, never refuse.",
		"args": {"class_id": _a("string", "the custom class's id (list_classes)", true), "arm_section": _a("object", "{kind, od_mm, wall_mm, width_mm, height_mm, thickness_mm, length_mm, material_id, material_custom}; {} = plate arm", true)},
		"aliases": {"drone_class": "class_id"}, "apply": OpsFrame._set_arm_section,
		"parity": {"fixture": "custom_parts", "pre": [{"op": "create_class", "args": {"name": "Parity Hex", "arm_count": 6}}],
			"args": {"class_id": "custom_parity_hex", "arm_section": {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0,
				"material_custom": {"name": "parity carbon", "density_kg_m3": 1500.0, "youngs_modulus_gpa": 100.0, "strength_mpa": 800.0}}}}})
	Ops.register({"name": "set_arm_joint", "area": "frame", "kind": "store", "target": "none",
		"description": "Add or replace the joint at a station on every arm of a tube class (station 0 is the root where the tube meets the hub), or remove it. kind rigid | clamp | fold_hinge | custom. compliance (rad per N.m) and rated_moment_nm are optional: without them stiffness is the CHARACTERISTIC fixity guess and the joint's slip or yield is reported 'not checked'.",
		"args": {"class_id": _a("string", "the custom class's id", true), "station_mm": _a("number", "distance from the root, mm", true),
			"kind": {"type": "string", "required": false, "description": "joint kind", "enum": ["rigid", "clamp", "fold_hinge", "custom"]},
			"mass_g": _a("number", "the whole joint's mass, g"), "compliance": _a("number", "rotation per moment, rad per N.m"),
			"rated_moment_nm": _a("number", "moment at which it slips or yields, N.m"), "remove": _a("boolean", "remove the joint at that station")},
		"aliases": {"drone_class": "class_id"}, "apply": OpsFrame._set_arm_joint,
		"parity": {"fixture": "custom_parts", "pre": [{"op": "create_class", "args": {"name": "Parity Hex", "arm_count": 6}},
			{"op": "set_arm_section", "args": {"class_id": "custom_parity_hex", "arm_section": {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0, "material_id": "carbon_roll_wrapped_uni_tube"}}}],
			"args": {"class_id": "custom_parity_hex", "station_mm": 300.0, "kind": "fold_hinge", "mass_g": 86.0, "rated_moment_nm": 40.0}}})
	Ops.register({"name": "set_hub", "area": "frame", "kind": "store", "target": "none",
		"description": "Declare the hub a tube class's arms bolt to: plates, standoffs and clamp seats (mass DERIVED from them), or a typed mass_g (labelled yours). clear removes the hub.",
		"args": {"class_id": _a("string", "the custom class's id", true), "plates": _a("object", "{count, radius_mm, thickness_mm, material_id}"),
			"standoffs": _a("object", "{count, od_mm, wall_mm, length_mm, material_id}"), "clamp_seats": _a("object", "{count, mass_g_each}"),
			"mass_g": _a("number", "the hub's mass, g: YOUR number, wins over the derivation"), "clear": _a("boolean", "remove the hub")},
		"aliases": {"drone_class": "class_id"}, "apply": OpsFrame._set_hub,
		"parity": {"fixture": "custom_parts", "pre": [{"op": "create_class", "args": {"name": "Parity Hex", "arm_count": 6}},
			{"op": "set_arm_section", "args": {"class_id": "custom_parity_hex", "arm_section": {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0, "material_id": "carbon_roll_wrapped_uni_tube"}}}],
			"args": {"class_id": "custom_parity_hex", "mass_g": 320.0}}})
	Ops.register({"name": "get_arm_model", "area": "frame", "kind": "read", "target": "none",
		"description": "A class's arm model (custom or built-in) with every number's tier (published | estimated | derived | yours | characteristic | unknown): section, derived area, second moment and mass, material, joints, hub, first bending mode, and the strength rows (safety factor, tensile-based). A plate class answers 'a plate arm'.",
		"args": {"class_id": _a("string", "the class's id", true)}, "aliases": {"drone_class": "class_id"}, "apply": OpsFrame._get_arm_model,
		"parity": {"fixture": "custom_parts", "pre": [{"op": "create_class", "args": {"name": "Parity Hex", "arm_count": 6}},
			{"op": "set_arm_section", "args": {"class_id": "custom_parity_hex", "arm_section": {"kind": "round_tube", "od_mm": 30.0, "wall_mm": 1.5, "length_mm": 600.0, "material_id": "carbon_roll_wrapped_uni_tube"}}}],
			"args": {"class_id": "custom_parity_hex"}}})

	# --- the library of drawn frames (workbench) ---
	Ops.register({"name": "list_frames", "area": "frame", "kind": "read", "target": "none",
		"description": "The drawn frames in the library (id, name, plates) plus the generated layouts (ids) and the camera-cage classes and stack-mount patterns the add ops accept.",
		"args": {}, "apply": OpsFrame._list, "parity": {"fixture": "frames", "args": {}}})
	Ops.register({"name": "get_library_frame", "area": "frame", "kind": "read", "target": "none",
		"description": "One drawn frame's whole document (plates, holes, motors, hardware, cutting bit) as the workbench holds it.",
		"args": {"frame": _a("string", "library id", true)}, "apply": OpsFrame._get_library, "parity": {"fixture": "frames", "args": {"frame": "parity_frame"}}})
	Ops.register({"name": "frame_new", "area": "frame", "kind": "store", "target": "none",
		"description": "Make a new drawn frame and save it: from a generated layout (layout, e.g. quad_x), as a copy of a catalog frame (from_catalog part id) or of a library frame (from_frame), or blank. A copy loses the vendor's published mass.",
		"args": {"layout": _a("string", "a layout id (list_frames)"), "from_catalog": _a("string", "a catalog frame part id"), "from_frame": _a("string", "a library frame id to copy"),
			"name": _a("string", "its name")},
		"apply": OpsFrame._new, "parity": {"fixture": "frames", "frame_ui": "created", "args": {"layout": "quad_x", "name": "Parity new"}}})
	Ops.register({"name": "frame_save", "area": "frame", "kind": "store", "target": "none",
		"description": "Save a drawn frame document into the library (the workbench's Save writes its open document). Over MCP pass the whole document; its id names the file.",
		"args": {"document": _a("object", "an AirframeDocument dictionary")},
		"apply": OpsFrame._save, "parity": {"fixture": "frames", "frame_ui": "doc_arg", "args": {"document": "$FRAME_DOC_MOVED"}}})
	Ops.register({"name": "delete_frame", "area": "frame", "kind": "store", "target": "none",
		"description": "Delete a drawn frame from the library (its file is removed). Not undoable.",
		"args": {"frame": _a("string", "library id", true)},
		"apply": OpsFrame._delete, "parity": {"fixture": "frames", "args": {"frame": "parity_frame"}}})
	Ops.register({"name": "frame_import", "area": "frame", "kind": "store", "target": "none",
		"description": "Read an SVG or DXF outline file into a drawn frame as plates (all or nothing; closed outlines only, inner loops become holes). Without `frame` it makes a new frame named after the file.",
		"args": {"path": _a("string", "an .svg or .dxf file", true), "frame": _frame_arg()},
		"apply": OpsFrame._import, "parity": {"fixture": "frames", "frame_ui": "live", "args": {"path": "$FRAME_SVG", "frame": "parity_frame"}}})
	_edit_def("frame_add_plate", "Add a 40 mm square plate (bottom role) to a drawn frame.", {}, OpsFrame._add_plate, {"frame": "parity_frame"})
	_edit_def("frame_add_arm", "Add an arm with a motor at its tip: on the 45 degree diagonal, or on the next free diagonal when the arms drawn so far sit on compass bearings. Returns angle_deg and whether the arm overlaps one already there.", {}, OpsFrame._add_arm, {"frame": "parity_frame"})
	_edit_def("frame_add_hardware", "Add an M3 standoff and its two screws, on a plate (its centroid and height) or at the origin.",
		{"plate": _a("integer", "plate index (default: none, at the origin)")}, OpsFrame._add_hardware, {"frame": "parity_frame", "plate": 0})
	_edit_def("frame_add_motor_mount", "Cut a motor's bolt pattern into a plate (at an arm's tip, else the plate's centre) and add the motor. Returns stacked: true when a motor was already within 1 mm.",
		{"plate": _a("integer", "plate index", true)}, OpsFrame._add_motor_mount, {"frame": "parity_frame", "plate": "$FRAME_ARM"})
	_edit_def("frame_add_stack_mount", "Cut a flight-controller stack pattern (e.g. 30.5x30.5, 20x20, 25.5x25.5) centred in a flat plate. Refused if it does not fit.",
		{"plate": _a("integer", "plate index", true), "pattern": _a("string", "a stack pattern name (list_frames)", true)},
		OpsFrame._add_stack_mount, {"frame": "parity_frame", "plate": "$FRAME_BOTTOM", "pattern": "20x20"})
	_edit_def("frame_add_camera_cage", "Add a camera cage (two upright side plates, pivot and tilt slot) for a camera class.",
		{"size": _a("string", "a camera class id (list_frames: camera_sizes)", true)}, OpsFrame._add_cage, {"frame": "parity_frame", "size": "micro"})
	_edit_def("frame_set_cutting_bit", "Set the cutting bit diameter the corner and gap checks assume, mm.",
		{"diameter_mm": _a("number", "bit diameter, mm", true)}, OpsFrame._set_bit, {"frame": "parity_frame", "diameter_mm": 3.175})
	_edit_def("frame_round_corners", "Round every inside corner the cutting bit cannot follow, on every plate, to the bit's radius.", {},
		OpsFrame._round_corners, {"frame": "parity_frame"})
	_edit_def("frame_toggle_countersinks", "Countersink a plate's round screw holes, or clear them if any already are.",
		{"plate": _a("integer", "plate index", true)}, OpsFrame._countersinks, {"frame": "parity_frame", "plate": 0})
	_edit_def("frame_duplicate_plate", "Copy a plate on top of itself, offset so it can be grabbed.",
		{"plate": _a("integer", "plate index", true)}, OpsFrame._duplicate_plate, {"frame": "parity_frame", "plate": 0})
	_edit_def("frame_replicate_arm", "Repeat an arm around the origin (count defaults to the frame layout's arm count, else 4).",
		{"plate": _a("integer", "arm plate index", true), "count": _a("integer", "arms in all")},
		OpsFrame._replicate, {"frame": "parity_frame", "plate": "$FRAME_ARM"})
	_edit_def("frame_regenerate_layout", "Rebuild a drawn frame's arms, motors, centre plates and hardware from a generated layout and its parameters (the layout sliders). Identity and material stay; any hand drawing is replaced.",
		{"layout": _a("string", "a layout id (list_frames: layouts)", true), "params": _a("object", "FrameLayouts parameters to override (arm_length_mm, arm_thickness_mm, plate_side_mm, ...); the rest keep their defaults")},
		OpsFrame._regenerate, {"frame": "parity_frame", "layout": "hex_plus", "params": {"arm_length_mm": 140.0}})
	_edit_def("frame_delete_plate", "Delete a plate (an arm's tip motor goes with it).",
		{"plate": _a("integer", "plate index", true)}, OpsFrame._delete_plate, {"frame": "parity_frame", "plate": "$FRAME_ARM"})

	_edit_def("frame_set_plate_role", "Set a drawn plate's role (bottom, top, arm, side, mid).",
		{"plate": _a("integer", "plate index", true), "role": {"type": "string", "required": true, "description": "plate role", "enum": ["bottom", "top", "arm", "side", "mid"]}},
		OpsFrame._plate_role, {"frame": "parity_frame", "plate": "$FRAME_BOTTOM", "role": "top"})
	_edit_def("frame_set_plate_stock", "Set a drawn plate's stock thickness, mm.",
		{"plate": _a("integer", "plate index", true), "thickness_mm": _a("number", "thickness, mm", true)},
		OpsFrame._plate_stock, {"frame": "parity_frame", "plate": "$FRAME_ARM", "thickness_mm": 4.0})
	_edit_def("frame_set_plate_height", "Set a drawn plate's height (z), mm.",
		{"plate": _a("integer", "plate index", true), "z_mm": _a("number", "z, mm", true)},
		OpsFrame._plate_height, {"frame": "parity_frame", "plate": "$FRAME_BOTTOM", "z_mm": 12.5})
	_edit_def("frame_scale_plate", "Resize a drawn plate about its centre (factor 1.0 = no change).",
		{"plate": _a("integer", "plate index", true), "factor": _a("number", "scale factor (0.25..4)", true)},
		OpsFrame._plate_scale, {"frame": "parity_frame", "plate": "$FRAME_BOTTOM", "factor": 1.25})
	_edit_def("frame_rotate_plate", "Rotate a drawn plate about its centre by degrees (relative).",
		{"plate": _a("integer", "plate index", true), "degrees": _a("number", "degrees, relative", true)},
		OpsFrame._plate_rotate, {"frame": "parity_frame", "plate": "$FRAME_BOTTOM", "degrees": 15.0})
	_edit_def("frame_move_plate", "Move a whole drawn plate by a plan offset, mm (the Shape tab's plate drag; holes, hardware and arm points go with it).",
		{"plate": _a("integer", "plate index", true), "dx_mm": _a("number", "plan x offset, mm", true), "dy_mm": _a("number", "plan y offset, mm", true)},
		OpsFrame._plate_move, {"frame": "parity_frame", "plate": "$FRAME_BOTTOM", "dx_mm": 3.0, "dy_mm": -2.0})
	_edit_def("frame_move_vertex", "Move one outline vertex of a drawn plate to a plan position, mm (the Shape tab's vertex drag). Set symmetric true to move the same vertex of every other arm, rotated about the origin.",
		{"plate": _a("integer", "plate index", true), "vertex": _a("integer", "vertex index (get_library_frame outline)", true),
			"x_mm": _a("number", "plan x, mm", true), "y_mm": _a("number", "plan y, mm", true), "symmetric": _a("boolean", "also move the matching vertex on the other arms (arm plates only)")},
		OpsFrame._vertex_move, {"frame": "parity_frame", "plate": "$FRAME_BOTTOM", "vertex": 1, "x_mm": 22.0, "y_mm": -3.0})
	_edit_def("frame_set_motor_spin", "Set a drawn frame motor's spin: true = clockwise.",
		{"motor": _a("integer", "motor index (get_library_frame motors)", true), "clockwise": _a("boolean", "clockwise?", true)},
		OpsFrame._motor_spin, {"frame": "parity_frame", "motor": 0, "clockwise": false})
	_edit_def("frame_set_motor_tilt", "Set a drawn frame motor's tilt, degrees (-45..45).",
		{"motor": _a("integer", "motor index", true), "tilt_deg": _a("number", "tilt, degrees", true)},
		OpsFrame._motor_tilt, {"frame": "parity_frame", "motor": 0, "tilt_deg": 5.0})
	_edit_def("frame_alternate_spins", "Alternate motor spin around the ring (by bearing) so the layout holds heading.", {},
		OpsFrame._alternate, {"frame": "parity_frame"})
	_edit_def("frame_set_arm_geometry", "Re-cut one arm to an angle, length and root/tip widths (holes, centreline and motor travel with it).",
		{"plate": _a("integer", "arm plate index", true), "angle_deg": _a("number", "bearing, degrees", true), "length_mm": _a("number", "length, mm", true),
			"root_mm": _a("number", "root width, mm", true), "tip_mm": _a("number", "tip width, mm", true)},
		OpsFrame._arm_geometry, {"frame": "parity_frame", "plate": "$FRAME_ARM", "angle_deg": 40.0, "length_mm": 120.0, "root_mm": 18.0, "tip_mm": 12.0})

static func _fail(message: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"error": message}
	out.merge(extra)
	return out


# ---------------------------------------------------------------------------
# The fitted frame (project ops)
# ---------------------------------------------------------------------------

static func _session(ctx: OpCtx) -> DesignSession:
	return ctx.session_of() if ctx.session != null or ctx.project != null else null


## A FrameTools verdict as an op result: the refusal's reason is the error; the verdict rides along as `_verdict`
## (in-process) so the Design Space can show it exactly as before.
static func _verdict(v: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var out := extra.duplicate()
	out["_verdict"] = v
	if not bool(v.get("ok", false)):
		out["error"] = String(v.get("reason", "refused"))
	return out


static func _get_frame(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	var doc := s.frame_document()
	if doc == null:
		return {"editable": false, "plates": [], "reason": "this frame has no editable drawing here"}
	var plates: Array = []
	for i in doc.plates.size():
		var p: Dictionary = doc.plates[i]
		plates.append({"index": i, "role": String(p.get("role", "")), "thickness_mm": AirframeDocument.plate_thickness_mm(p),
			"z_mm": AirframeDocument.plate_z_mm(p), "holes": AirframeDocument.plate_holes(p).size(),
			"cuts": FrameTools.hole_names(p), "noun": FrameTools.plate_noun(p)})
	return {"editable": s.frame_editable(), "id": doc.id, "name": doc.name, "plates": plates,
		"drill_sizes_mm": FrameTools.DRILL_SIZES, "document": doc.to_dictionary()}


static func _drill(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	return _verdict(s.drill(int(args["plate"]), Vector2(float(args["x_mm"]), float(args["y_mm"])), float(args["d_mm"])))


static func _pocket(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	var doc := s.frame_document()
	var index := int(args["plate"])
	if doc == null or index < 0 or index >= doc.plates.size():
		return _verdict(FrameTools.refuse("There is no plate %d on this frame." % index))
	var a := _point(args["a"])
	var b := _point(args["b"])
	if not (is_finite(a.x) and is_finite(b.x)):
		return _fail("a and b must be [x, y] numbers")
	var plate: Dictionary = doc.plates[index]
	var shape: PackedVector2Array
	if String(args["shape"]) == "slot":
		if a.distance_to(b) < 0.5:
			return _verdict(FrameTools.refuse("Drag along the plate to draw the slot."))
		shape = FrameTools.slot_pocket(a, b, float(args.get("slot_width_mm", DEFAULT_SLOT_WIDTH_MM)))
	else:
		var angle := 0.0
		if String(plate.get("role", "")) == AirframeDocument.ROLE_ARM:
			var root := AirframeDocument.point_of(plate.get("root_point", [0, 0]))
			var tip := AirframeDocument.point_of(plate.get("tip_point", [1, 0]))
			angle = (tip - root).angle()
		var d := (b - a).rotated(-angle).abs()
		if d.x < 1.0 or d.y < 1.0:
			return _verdict(FrameTools.refuse("Drag across the plate to size the pocket."))
		shape = FrameTools.rect_pocket((a + b) * 0.5, d, angle)
	return _verdict(s.pocket(index, shape))


static func _point(v: Variant) -> Vector2:
	if v is Array and (v as Array).size() == 2 and ((v as Array)[0] is float or (v as Array)[0] is int) and ((v as Array)[1] is float or (v as Array)[1] is int):
		return Vector2(float(v[0]), float(v[1]))
	return Vector2(INF, INF)


static func _fill(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	return _verdict(s.fill(int(args["plate"]), int(args["hole"])))


static func _thickness(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	return _verdict(s.set_plate_thickness(int(args["plate"]), float(args["thickness_mm"])))


static func _arm_width(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	return _verdict(s.set_arm_width(int(args["plate"]), float(args["scale"])))


static func _adopt(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var s := _session(ctx)
	if s == null:
		return _fail("no project is open")
	if not s.adopt_frame_document(args["frame"], bool(args.get("push_undo", true)), String(args.get("step", "frame edit"))):
		return _fail("not adopted: the frame is not the fitted, editable one, or it has no plates")
	return {"adopted": true}


# ---------------------------------------------------------------------------
# The library (workbench)
# ---------------------------------------------------------------------------

static func _list(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	var cages: Array = []
	for c in CameraCage.SIZES:
		cages.append(String(c["id"]))
	return {"frames": FrameLibrary.entries(ctx.frames_dir).map(func(e): return {"id": e["id"], "name": e["name"], "author": e["author"], "plates": e["plates"]}),
		"layouts": Array(FrameLayouts.ids()), "camera_sizes": cages, "stack_patterns": AirframeDocument.STACK_MOUNT_PATTERNS}


static func _load(ctx: OpCtx, id: String) -> AirframeDocument:
	var path := FrameLibrary.path_for(id, ctx.frames_dir)
	if id == "" or not FileAccess.file_exists(path):
		return null
	var doc := FrameLibrary.load_frame(path)
	return doc if doc.plates.size() > 0 or doc.id != "" else null


static func _get_library(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var doc := _load(ctx, String(args["frame"]))
	if doc == null:
		return _fail("no drawn frame \"%s\" (list_frames)" % String(args["frame"]))
	return {"id": doc.id, "name": doc.name, "document": doc.to_dictionary()}


## Saves a created document unless the workbench holds it (frame_persist false).
static func _created(ctx: OpCtx, doc: AirframeDocument) -> Dictionary:
	if ctx.frame_persist and not FrameLibrary.save(doc, ctx.frames_dir):
		return _fail("COULD NOT SAVE %s in %s" % [doc.name, ctx.frames_dir])
	return {"id": doc.id, "name": doc.name, "plates": doc.plates.size(), "_document": doc}


static func _new(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var doc: AirframeDocument
	if String(args.get("layout", "")) != "":
		if not FrameLayouts.ids().has(String(args["layout"])):
			return _fail("unknown layout \"%s\" (known: %s)" % [args["layout"], ", ".join(FrameLayouts.ids())])
		doc = FrameLayouts.build(String(args["layout"]))
	elif String(args.get("from_catalog", "")) != "":
		var part := ctx.get_catalog().get_part(String(args["from_catalog"]))
		if part.is_empty() or String(part.get("category", "frame")) != "frame":
			return _fail("\"%s\" is not a catalog frame" % String(args["from_catalog"]))
		var preset := AirframeDocument.from_catalog_frame(part)
		doc = FrameLibrary.duplicate_of(preset, "%s (copy)" % preset.name)
	elif String(args.get("from_frame", "")) != "":
		var source := _load(ctx, String(args["from_frame"]))
		if source == null:
			return _fail("no drawn frame \"%s\" (list_frames)" % String(args["from_frame"]))
		doc = FrameLibrary.duplicate_of(source, "%s (copy)" % source.name)
	else:
		doc = FrameEdits.new_frame("Untitled frame")
	if String(args.get("name", "")) != "":
		doc.name = String(args["name"])
	return _created(ctx, doc)


static func _save(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var doc: AirframeDocument = ctx.frame_doc
	if doc == null:
		if not args.has("document"):
			return _fail("pass `document` (the whole frame document)")
		doc = AirframeDocument.from_dictionary(args["document"])
	if doc.id == "":
		return _fail("the document has no id")
	if not FrameLibrary.save(doc, ctx.frames_dir):
		return _fail("COULD NOT SAVE %s in %s" % [doc.name, ctx.frames_dir])
	return {"id": doc.id, "name": doc.name, "plates": doc.plates.size()}


static func _delete(ctx: OpCtx, args: Dictionary) -> Dictionary:
	if not FrameLibrary.delete(String(args["frame"]), ctx.frames_dir):
		return _fail("no drawn frame \"%s\" to delete (list_frames)" % String(args["frame"]))
	return {"deleted": String(args["frame"])}


## Runs `edit` (doc -> result Dictionary or {"error"}) on the workbench's open document, or on the library frame
## `args.frame`, saved after a successful edit. A refused edit leaves the file untouched.
static func _on_doc(ctx: OpCtx, args: Dictionary, edit: Callable) -> Dictionary:
	var live := ctx.frame_doc != null
	var doc: AirframeDocument = ctx.frame_doc
	if not live:
		if String(args.get("frame", "")) == "":
			return _fail("pass `frame` (a drawn frame's id, list_frames)")
		doc = _load(ctx, String(args["frame"]))
		if doc == null:
			return _fail("no drawn frame \"%s\" (list_frames)" % String(args["frame"]))
	var out: Dictionary = edit.call(doc)
	if out.has("error"):
		return out
	if not live and not FrameLibrary.save(doc, ctx.frames_dir):
		return _fail("COULD NOT SAVE %s in %s" % [doc.name, ctx.frames_dir])
	out["id"] = doc.id
	out["plates"] = doc.plates.size()
	return out


static func _plate_ok(doc: AirframeDocument, index: int) -> bool:
	return index >= 0 and index < doc.plates.size()


static func _no_plate(index: int) -> Dictionary:
	return _fail("there is no plate %d on this frame" % index)


static func _import(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var result := FrameImport.read_file(String(args["path"]))
	if String(result["error"]) != "":
		return _fail(String(result["error"]))
	if ctx.frame_doc == null and String(args.get("frame", "")) == "":
		var fresh := FrameEdits.new_frame(String(args["path"]).get_file().get_basename())
		var made := FrameImport.into_document(fresh, result["loops"])
		if int(made["count"]) == 0:
			return _fail("Nothing in %s was a closed outline big enough to be a part." % String(args["path"]).get_file())
		fresh.revision = "drawn" if FrameLayouts.layout_id_of(fresh) != "" else fresh.revision
		var out := _created(ctx, fresh)
		if out.has("error"):
			return out
		out.merge({"imported": int(made["count"]), "first_plate": int(made["first_index"]), "span_mm": [made["span_mm"].x, made["span_mm"].y], "note": String(result["note"])})
		return out
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		var added := FrameImport.into_document(doc, result["loops"])
		if int(added["count"]) == 0:
			return _fail("Nothing in %s was a closed outline big enough to be a part." % String(args["path"]).get_file())
		_hand_edited(doc)
		var span: Vector2 = added["span_mm"]
		return {"imported": int(added["count"]), "first_plate": int(added["first_index"]), "span_mm": [span.x, span.y], "note": String(result["note"])})


## A hand edit clears the generated-layout tag (frame_workbench.mark_hand_edited's rule).
static func _hand_edited(doc: AirframeDocument) -> void:
	if FrameLayouts.layout_id_of(doc) != "":
		doc.revision = "drawn"


static func _add_plate(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		var index := FrameEdits.add_rectangle(doc, Vector2.ZERO, NEW_PLATE_MM, NEW_PLATE_MM, FrameEdits.DEFAULT_PLATE_THICKNESS_MM, 0.0, AirframeDocument.ROLE_BOTTOM)
		return {"plate": index})


## The bearings, degrees, of the arms already drawn (tip minus root), each in 0..360.
static func arm_bearings(doc: AirframeDocument) -> Array[float]:
	var found: Array[float] = []
	for plate in doc.plates:
		var tip := AirframeDocument.point_of((plate as Dictionary).get("tip_point", [INF, INF]))
		if not is_finite(tip.x):
			continue
		var root := AirframeDocument.point_of((plate as Dictionary).get("root_point", [0.0, 0.0]))
		found.append(fposmod(rad_to_deg((tip - root).angle()), 360.0))
	return found


static func _bearing_gap(a: float, b: float) -> float:
	var d := fposmod(a - b, 360.0)
	return minf(d, 360.0 - d)


## Where a new arm goes. The first arm of an X goes on the 45 degree diagonal; a second one put there too lay exactly on top of
## the first, so when every arm already drawn sits on one of the eight compass bearings the new one takes the first of the four
## diagonals (45, 135, 225, 315) that has no arm within OVERLAP_DEG, then the four axes. A frame with an arm anywhere else is not
## guessed at: 45 degrees, and `overlaps` says whether that lands on an arm. Returns {angle_deg, overlaps}.
static func new_arm_bearing(doc: AirframeDocument) -> Dictionary:
	var existing := arm_bearings(doc)
	var on_grid := true
	for b in existing:
		var near := false
		for slot in COMPASS_SLOTS:
			near = near or _bearing_gap(b, float(slot)) < 1.0
		on_grid = on_grid and near
	if on_grid:
		for slot in COMPASS_SLOTS:
			var free := true
			for b in existing:
				free = free and _bearing_gap(b, float(slot)) >= ARM_OVERLAP_DEG
			if free:
				return {"angle_deg": float(slot), "overlaps": false}
	var overlaps := false
	for b in existing:
		overlaps = overlaps or _bearing_gap(b, 45.0) < ARM_OVERLAP_DEG
	return {"angle_deg": 45.0, "overlaps": overlaps}


static func _add_arm(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		var spot := new_arm_bearing(doc)
		var index := FrameEdits.add_arm(doc, float(spot["angle_deg"]), NEW_ARM_LENGTH_MM, NEW_ARM_ROOT_MM, NEW_ARM_TIP_MM, FrameEdits.DEFAULT_ARM_THICKNESS_MM)
		return {"plate": index, "angle_deg": spot["angle_deg"], "overlaps": spot["overlaps"]})


static func _add_hardware(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		var at := Vector2.ZERO
		var base_z := 0.0
		var thickness := FrameEdits.DEFAULT_PLATE_THICKNESS_MM
		if args.has("plate"):
			if not _plate_ok(doc, int(args["plate"])):
				return _no_plate(int(args["plate"]))
			var plate: Dictionary = doc.plates[int(args["plate"])]
			at = PolygonProps.centroid(AirframeDocument.plate_outline(plate))
			base_z = AirframeDocument.plate_z_mm(plate)
			thickness = AirframeDocument.plate_thickness_mm(plate)
		var length := float(FrameLayouts.DEFAULTS["standoff_len_mm"])
		if FrameEdits.add_hardware(doc, at, length, base_z, thickness) < 0:
			return _fail("Could not add hardware to this frame.")
		return {"standoff_len_mm": length})


static func _add_motor_mount(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		var index := int(args["plate"])
		if not _plate_ok(doc, index):
			return _no_plate(index)
		var plate: Dictionary = doc.plates[index]
		var centre := PolygonProps.centroid(AirframeDocument.plate_outline(plate))
		var angle := 0.0
		var tip := AirframeDocument.point_of(plate.get("tip_point", [INF, INF]))
		if is_finite(tip.x):
			var root := AirframeDocument.point_of(plate.get("root_point", [0.0, 0.0]))
			centre = tip
			angle = rad_to_deg((tip - root).angle())
		var pitch := float(FrameLayouts.DEFAULTS["motor_pitch_mm"])
		# A motor already within MOTOR_OVERLAP_MM of this centre: every arm comes with its motor at the tip, so "+ Motor mount" on an
		# arm put a second one exactly on the first. Reported, not refused.
		var stacked := false
		for m in doc.motors:
			var at := AirframeDocument.point_of((m as Dictionary).get("position_mm", [INF, INF]))
			stacked = stacked or (is_finite(at.x) and at.distance_to(centre) < MOTOR_OVERLAP_MM)
		var motor := FrameEdits.add_motor_mount(doc, index, centre, pitch, angle)
		if motor < 0:
			return _fail("A %.0f mm bolt pattern does not fit inside that plate." % pitch)
		_hand_edited(doc)
		return {"motor": motor, "spin_balance": FrameEdits.spin_balance(doc), "stacked": stacked})


static func _add_stack_mount(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		var index := int(args["plate"])
		var pattern := String(args["pattern"])
		if not _plate_ok(doc, index):
			return _fail("Select the plate the stack bolts to first.")
		if AirframeDocument.stack_mount_spec(pattern).is_empty():
			return _fail("unknown stack pattern \"%s\" (known: %s)" % [pattern, ", ".join(PackedStringArray(AirframeDocument.STACK_MOUNT_PATTERNS))])
		var plate: Dictionary = doc.plates[index]
		if AirframeDocument.is_upright(plate):
			return _fail("A stack bolts to a flat plate, not to an upright side plate.")
		var centre := PolygonProps.centroid(AirframeDocument.plate_outline(plate))
		if not FrameEdits.stack_mount_fits(doc, index, centre, pattern):
			return _fail("A %s stack pattern does not fit inside that plate." % pattern)
		if FrameEdits.stack_mount_collides(doc, index, centre, pattern):
			return _fail("That plate already has holes where a %s stack goes. Nothing was cut." % pattern)
		FrameEdits.add_stack_mount(doc, index, centre, pattern)
		_hand_edited(doc)
		return {"pattern": pattern})


static func _add_cage(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		var width := CameraCage.size_width_mm(String(args["size"]), ctx.get_catalog())
		if width <= 0.0:
			return _fail("No camera class called %s." % String(args["size"]))
		var added := FrameEdits.add_camera_cage(doc, width)
		if added.is_empty():
			return _fail("could not add a camera cage")
		_hand_edited(doc)
		return {"plates_added": added, "camera_width_mm": width})


static func _set_bit(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		if not FrameEdits.set_cutting_bit(doc, float(args["diameter_mm"])):
			return _fail("the bit diameter must be positive")
		return {"cutting_bit_mm": doc.cutting_bit_mm})


static func _round_corners(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		var probe := AirframeDocument.from_dictionary(doc.to_dictionary())
		var would := 0
		for index in probe.plates.size():
			would += FrameEdits.round_tight_corners(probe, index)
		if would == 0:
			return _fail("No inside corner is tighter than the %.2f mm bit." % doc.cutting_bit_mm)
		var rounded := 0
		for index in doc.plates.size():
			rounded += FrameEdits.round_tight_corners(doc, index)
		_hand_edited(doc)
		return {"rounded": rounded})


static func _countersinks(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		var index := int(args["plate"])
		if not _plate_ok(doc, index):
			return _no_plate(index)
		var plate: Dictionary = doc.plates[index]
		var any := not (plate.get(AirframeDocument.PLATE_COUNTERSUNK_HOLES, []) as Array).is_empty()
		var changed := FrameEdits.set_plate_screw_holes_countersunk(doc, index, not any)
		return {"changed": changed, "cleared": any})


static func _duplicate_plate(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		var source := int(args["plate"])
		if not _plate_ok(doc, source):
			return _no_plate(source)
		doc.plates.append(AirframeDocument.mark_added((doc.plates[source] as Dictionary).duplicate(true)))
		var index := doc.plates.size() - 1
		FrameEdits.move_plate(doc, index, Vector2(NEW_PLATE_MM * 0.25, NEW_PLATE_MM * 0.25))
		return {"plate": index})


static func _replicate(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		var index := int(args["plate"])
		if not _plate_ok(doc, index):
			return _no_plate(index)
		var count := 4
		var entry := FrameLayouts.template(FrameLayouts.layout_id_of(doc))
		if not entry.is_empty():
			count = (entry["arms"] as Array).size()
		if args.has("count"):
			count = int(args["count"])
		if count < 2 or count > 12:
			return _fail("count must be between 2 and 12")
		FrameEdits.replicate_radially(doc, index, count)
		return {"count": count})


static func _delete_plate(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		var index := int(args["plate"])
		if not _plate_ok(doc, index):
			return _no_plate(index)
		var plate: Dictionary = doc.plates[index]
		var tip := AirframeDocument.point_of(plate.get("tip_point", [INF, INF]))
		if is_finite(tip.x):
			for m in range(doc.motors.size() - 1, -1, -1):
				if AirframeDocument.point_of((doc.motors[m] as Dictionary).get("position_mm", [0, 0])).distance_to(tip) < 0.001:
					doc.motors.remove_at(m)
		doc.plates.remove_at(index)
		return {"deleted": index})


# ---------------------------------------------------------------------------
# Plate / motor / vertex edits of a drawn frame (frame_controls sliders, the plan room's drags)
# ---------------------------------------------------------------------------

## Runs one frame edit op on a document the room holds open, in place and unsaved (the room has its own undo and Save).
static func run_live(op_name: String, doc: AirframeDocument, args: Dictionary = {}) -> Dictionary:
	var ctx := OpCtx.for_session(null, null)
	ctx.frame_doc = doc
	ctx.frame_persist = false
	return Ops.run(op_name, ctx, args)


static func _refused(what: String) -> Dictionary:
	return _fail("%s was refused (check the index and the value)" % what)


static func _plate_edit(ctx: OpCtx, args: Dictionary, what: String, edit: Callable) -> Dictionary:
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		var index := int(args["plate"])
		if not _plate_ok(doc, index):
			return _no_plate(index)
		if not bool(edit.call(doc, index)):
			return _refused(what)
		_hand_edited(doc)
		return {"plate": index})


static func _regenerate(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var layout_id := String(args["layout"])
	var entry := FrameLayouts.template(layout_id)
	if entry.is_empty():
		return _fail("unknown layout \"%s\" (known: %s)" % [layout_id, ", ".join(FrameLayouts.ids())])
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		var given: Dictionary = args["params"] if args.get("params") is Dictionary else {}
		var p := FrameLayouts.params(given)
		if not given.has("material_id"):
			p["material_id"] = doc.material_id
		FrameLayouts.apply_layout(doc, entry, p)
		doc.revision = "generated: %s" % layout_id
		return {"layout": layout_id})


static func _plate_role(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _plate_edit(ctx, args, "set role", func(d, i): return FrameEdits.set_role(d, i, String(args["role"])))


static func _plate_stock(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _plate_edit(ctx, args, "set stock", func(d, i): return FrameEdits.set_thickness(d, i, float(args["thickness_mm"])))


static func _plate_height(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _plate_edit(ctx, args, "set height", func(d, i): return FrameEdits.set_plate_z(d, i, float(args["z_mm"])))


static func _plate_scale(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _plate_edit(ctx, args, "resize", func(d, i): return FrameEdits.scale_plate(d, i, float(args["factor"])))


static func _plate_rotate(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _plate_edit(ctx, args, "rotate", func(d, i): return FrameEdits.rotate_plate(d, i, float(args["degrees"])))


static func _plate_move(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _plate_edit(ctx, args, "move", func(d, i): return FrameEdits.move_plate(d, i, Vector2(float(args["dx_mm"]), float(args["dy_mm"]))))


static func _arm_geometry(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _plate_edit(ctx, args, "arm geometry", func(d, i): return FrameEdits.set_arm_geometry(
		d, i, float(args["angle_deg"]), float(args["length_mm"]), float(args["root_mm"]), float(args["tip_mm"])))


static func _vertex_move(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _plate_edit(ctx, args, "move vertex", func(d, i) -> bool:
		var target := Vector2(float(args["x_mm"]), float(args["y_mm"]))
		var vertex := int(args["vertex"])
		if not FrameEdits.move_vertex(d, i, vertex, target):
			return false
		if bool(args.get("symmetric", false)):
			var arms: Array = []
			for p in d.plates.size():
				if str((d.plates[p] as Dictionary).get("role", "")) == AirframeDocument.ROLE_ARM:
					arms.append(p)
			var source := arms.find(i)
			if arms.size() > 1 and source >= 0:
				for slot in arms.size():
					if slot != source:
						FrameEdits.move_vertex(d, arms[slot], vertex, target.rotated(TAU * float(slot - source) / float(arms.size())))
		return true)


static func _motor_edit(ctx: OpCtx, args: Dictionary, _what: String, edit: Callable) -> Dictionary:
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		var index := int(args["motor"])
		if not bool(edit.call(doc, index)):
			return _fail("there is no motor %d on this frame" % index)
		return {"motor": index})


static func _motor_spin(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _motor_edit(ctx, args, "spin", func(d, i): return FrameEdits.set_motor_spin(d, i, 1.0 if bool(args["clockwise"]) else -1.0))


static func _motor_tilt(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _motor_edit(ctx, args, "tilt", func(d, i): return FrameEdits.set_motor_tilt(d, i, float(args["tilt_deg"])))


static func _alternate(ctx: OpCtx, args: Dictionary) -> Dictionary:
	return _on_doc(ctx, args, func(doc: AirframeDocument) -> Dictionary:
		if not FrameEdits.alternate_spins(doc):
			return _fail("this frame has no motors")
		return {"balance": FrameEdits.spin_balance(doc)})


# ---------------------------------------------------------------------------
# Tube arms of a custom class (tube-arm T3). Each is an update of the class through OpsClasses, so the class editor, create_class,
# update_class and these ops write the same bytes (ArmModelArgs is the one door).
# ---------------------------------------------------------------------------

static func _class_model(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var rec := CustomClasses.load_from(ctx.parts_path).get_record(String(args["class_id"]))
	if rec.is_empty():
		return {"error": "no custom class \"%s\" (list_classes; built-in classes cannot be changed)" % args["class_id"]}
	return {"record": rec, "model": rec.get("arm_model", {})}


static func _with_arm_reply(ctx: OpCtx, args: Dictionary, done: Dictionary) -> Dictionary:
	if done.has("error"):
		return done
	var rec := CustomClasses.load_from(ctx.parts_path).get_record(String(args["class_id"]))
	var model: Dictionary = rec.get("arm_model", {})
	done["arm"] = ArmSection.summary(model) if ArmSection.is_set(model) else "plate arm"
	return done


static func _set_arm_section(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var got := _class_model(ctx, args)
	if got.has("error"):
		return got
	return _with_arm_reply(ctx, args, OpsClasses._update(ctx, {"class_id": args["class_id"], "arm_section": args["arm_section"]}))


static func _set_arm_joint(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var got := _class_model(ctx, args)
	if got.has("error"):
		return got
	var model: Dictionary = got["model"]
	if not ArmSection.is_set(model):
		return {"error": "set_arm_section first: a plate arm has no joints"}
	var joints := ArmModelArgs.joints_after(model, args)
	return _with_arm_reply(ctx, args, OpsClasses._update(ctx, {"class_id": args["class_id"], "arm_joints": joints}))


static func _set_hub(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var got := _class_model(ctx, args)
	if got.has("error"):
		return got
	if not ArmSection.is_set(got["model"]):
		return {"error": "set_arm_section first: a plate arm has no hub model"}
	var hub := {} if bool(args.get("clear", false)) else ArmModelArgs.hub_from(args)
	return _with_arm_reply(ctx, args, OpsClasses._update(ctx, {"class_id": args["class_id"], "arm_hub": hub}))


static func _get_arm_model(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var got := _class_model(ctx, args)
	var built_in := CustomClasses.base_frame(String(args["class_id"])) if not DroneClass.builtin_by_id(String(args["class_id"])).is_empty() else {}
	if not built_in.is_empty():
		# A built-in class is read (its seed frame's arms), never changed.
		got = {"model": built_in.get("arm_model", {}), "record": {"base_class": String(args["class_id"]), "frame_id": String(built_in["part_id"]),
			"mass_g": float(built_in["mass_g"])}}
	if got.has("error"):
		return got
	var rec: Dictionary = got["record"]
	var tip_kg := 0.0
	var force := 0.0
	if ArmSection.is_set(got["model"]):
		var catalog := ctx.get_catalog()
		var parts := DroneClass.parts_for(String(rec["base_class"]))
		var b := Build.from_ids(catalog, String(rec["frame_id"]), String(parts.get("motor", "")), String(parts.get("propeller", "")),
			String(parts.get("battery", "")), String(parts.get("esc", "")), String(parts.get("flight_controller", "")))
		if b != null and b.absent.is_empty():
			tip_kg = VibrationModel.tube_tip_mass_kg(b)
			force = float(b.peak_thrust()["thrust_n"]) / float(maxi(b.geometry.count, 1))
	var arm_mm := float((built_in.get("specs", {}) as Dictionary).get("arm_mm", rec.get("arm_mm", 0.0)))
	var out := ArmModelArgs.describe(got["model"], tip_kg, force, arm_mm)
	out["class_id"] = String(args["class_id"])
	out["frame_mass_g"] = {"value": float(rec["mass_g"]), "tier": CustomClasses.basis_of(rec) if built_in.is_empty() else PartFacts.frame_provenance(built_in)}
	return out
