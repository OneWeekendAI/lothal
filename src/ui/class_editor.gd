class_name ClassEditor
extends Control
## The custom class form: fields on the left, a LIVE 3D preview drawn from the geometry on the right (ClassPreview).
## Opens over the class picker. Save goes through the command registry (create_class / update_class), the same door an
## agent uses, so the form and the MCP write the same bytes. Nothing here is limited: every number is accepted, and the
## line under the preview says what the numbers imply (prop overlap, derived mass formula). Spec: CUSTOM_CLASS_SPEC.md.

signal saved(class_id: String)
signal cancelled

const INK := Color(0.93, 0.93, 0.93)
const INK_MUTED := Color(0.58, 0.58, 0.58)
const STAGE_BG := Color(0.035, 0.035, 0.038)
const FORM_WIDTH := 400.0
## The tube-arm column (arm section, joints, hub) beside the form; the preview starts after it.
const TUBE_WIDTH := 436.0
const SECTION_KINDS := ["plate", "round_tube", "rect_tube"]
const JOINT_KINDS := ["none", "rigid", "clamp", "fold_hinge", "custom"]
## Second tube column: segments, custom material, hub geometry.
const TUBE2_WIDTH := 300.0
const SEGMENT_KINDS := ["uniform", "stepped", "tapered", "as stored"]
## Metadata of the material picker's last item: the builder's own numbers, labelled "yours".
const CUSTOM_MATERIAL := "__custom__"

## "" = a new class; else the id being edited.
var class_id := ""
var parts_path := ""
var name_edit: LineEdit
var arms_spin: SpinBox
var angles_edit: LineEdit
var coaxial_check: CheckButton
var arm_spin: SpinBox
var prop_spin: SpinBox
var motor_mount_edit: LineEdit
var stack_mount_edit: LineEdit
var mass_edit: LineEdit
var base_option: OptionButton
var use_edit: LineEdit
var mass_label: Label
var layout_label: Label
var error_label: Label
var save_button: Button
var cancel_button: Button
var section_option: OptionButton
var size_spin: SpinBox
var wall_spin: SpinBox
var height_spin: SpinBox
var material_option: OptionButton
var root_joint_option: OptionButton
var root_joint_mass: SpinBox
var mid_station_spin: SpinBox
var mid_joint_option: OptionButton
var mid_joint_mass: SpinBox
var hub_mass_edit: LineEdit
var segments_option: OptionButton
var step_at_spin: SpinBox
var tip_size_spin: SpinBox
var tip_wall_spin: SpinBox
var tip_height_spin: SpinBox
var cm_density_spin: SpinBox
var cm_modulus_spin: SpinBox
var cm_strength_spin: SpinBox
var cm_note: Label
var plates_count_spin: SpinBox
var plates_radius_spin: SpinBox
var plates_thickness_spin: SpinBox
var standoffs_count_spin: SpinBox
var standoffs_od_spin: SpinBox
var standoffs_length_spin: SpinBox
var hub_material_option: OptionButton
## Segments of a stored arm the form cannot show (more than two): kept and sent back untouched.
var _stored_segments: Array = []
var viewport: SubViewport
var camera: Camera3D

var _stage: Node3D
var _preview: Node3D
var _tex: TextureRect
var _turn := 0.0
var _syncing := false
var _touched := {}
var _dirty := false


func _init(p_parts_path: String = "") -> void:
	parts_path = p_parts_path
	name = "ClassEditor"
	theme = LothalTheme.get_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_stage()
	_build_form()
	load_defaults()


func _path() -> String:
	return parts_path if parts_path != "" else DroneClass.custom_file()


# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------

## A new class: a quad on the 5" defaults.
func load_defaults() -> void:
	class_id = ""
	_touched.clear()
	_syncing = true
	name_edit.text = ""
	arms_spin.value = 4
	angles_edit.text = ""
	coaxial_check.button_pressed = false
	prop_spin.value = 5.0
	mass_edit.text = ""
	use_edit.text = "Custom"
	_load_tube({})
	_fill_from_prop()
	_syncing = false
	save_button.text = "Create class"
	_changed()


## Edit the stored class `id`. False when there is no such custom class.
func load_class(id: String) -> bool:
	var rec := CustomClasses.load_from(_path()).get_record(id)
	if rec.is_empty():
		return false
	class_id = id
	_syncing = true
	_touched = {"arm": true, "mounts": true, "base": true, "prop": true}
	var lay: Dictionary = rec["layout"]
	name_edit.text = String(rec["name"])
	arms_spin.value = int(lay["arm_count"])
	angles_edit.text = ", ".join(PackedStringArray((lay["arm_angles_deg"] as Array).map(func(a): return CustomClasses._g(float(a)))))
	coaxial_check.button_pressed = bool(lay["coaxial"])
	arm_spin.value = float(rec["arm_mm"])
	prop_spin.value = float(rec["max_prop_inches"])
	motor_mount_edit.text = String(rec["motor_mount"])
	stack_mount_edit.text = String(rec["stack_mount"])
	mass_edit.text = CustomClasses._g(float(rec["mass_g"])) if CustomClasses.basis_of(rec) == "yours" else ""
	use_edit.text = String(rec["use"])
	_select_base(String(rec["base_class"]))
	_load_tube(rec.get("arm_model", {}))
	_syncing = false
	save_button.text = "Save changes"
	_changed()
	return true


## The fields as the op's arguments. Mass is only sent when typed (blank = derived).
func args() -> Dictionary:
	var out := {
		"name": name_edit.text.strip_edges(), "arm_count": int(arms_spin.value),
		"coaxial": coaxial_check.button_pressed, "arm_mm": arm_spin.value, "max_prop_inches": prop_spin.value,
		"motor_mount": motor_mount_edit.text.strip_edges(), "stack_mount": stack_mount_edit.text.strip_edges(),
		"base_class": _base_id(), "use": use_edit.text.strip_edges(),
		"arm_angles_deg": parse_angles(angles_edit.text),
	}
	if mass_edit.text.strip_edges() != "":
		out["mass_g"] = mass_edit.text.strip_edges().to_float()
	elif class_id != "":
		out["derive_mass"] = true
	out.merge(tube_args())
	return out


## The tube fields as the ops' arguments (arm_section, arm_joints, arm_hub): exactly what an agent passes to create_class.
## A plate arm sends nothing for a new class and `arm_section: {}` when an edited class goes back to plate.
func tube_args() -> Dictionary:
	var kind := String(SECTION_KINDS[section_option.selected])
	if kind == "plate":
		return {"arm_section": {}} if class_id != "" else {}
	var section := {"kind": kind, "wall_mm": wall_spin.value, "length_mm": arm_spin.value}
	if kind == "round_tube":
		section["od_mm"] = size_spin.value
	else:
		section["width_mm"] = size_spin.value
		section["height_mm"] = height_spin.value
	var material_id := String(material_option.get_item_metadata(material_option.selected)) if material_option.selected >= 0 else ""
	var mat_args := {}
	if material_id == CUSTOM_MATERIAL:
		mat_args["material_custom"] = {"name": "yours", "density_kg_m3": cm_density_spin.value,
			"youngs_modulus_gpa": cm_modulus_spin.value, "strength_mpa": cm_strength_spin.value}
	elif material_id != "":
		mat_args["material_id"] = material_id
	var seg_kind := String(SEGMENT_KINDS[segments_option.selected])
	if seg_kind == "as stored" and not _stored_segments.is_empty():
		section = {"segments": _stored_segments.duplicate(true)}
	elif seg_kind == "stepped" or seg_kind == "tapered":
		var root_sec := _section_dict(kind, size_spin.value, wall_spin.value, height_spin.value)
		var tip_sec := _section_dict(kind, tip_size_spin.value, tip_wall_spin.value, tip_height_spin.value)
		if seg_kind == "stepped":
			section = {"segments": [{"length_mm": step_at_spin.value, "section": root_sec},
				{"length_mm": arm_spin.value - step_at_spin.value, "section": tip_sec}]}
		else:
			section = {"segments": [{"length_mm": arm_spin.value, "section": root_sec, "section_end": tip_sec}]}
	section.merge(mat_args)
	var joints: Array = []
	var root_kind := String(JOINT_KINDS[root_joint_option.selected])
	if root_kind != "none":
		joints.append({"station_mm": 0.0, "kind": root_kind, "mass_g": root_joint_mass.value})
	var mid_kind := String(JOINT_KINDS[mid_joint_option.selected])
	if mid_kind != "none" and mid_station_spin.value > 0.0:
		joints.append({"station_mm": mid_station_spin.value, "kind": mid_kind, "mass_g": mid_joint_mass.value})
	var out := {"arm_section": section, "arm_joints": joints}
	var hub := _hub_dict()
	if not hub.is_empty():
		out["arm_hub"] = hub
	return out


func _section_dict(kind: String, dim: float, wall: float, height: float) -> Dictionary:
	if kind == "round_tube":
		return {"kind": kind, "od_mm": dim, "wall_mm": wall}
	return {"kind": kind, "width_mm": dim, "height_mm": height, "wall_mm": wall}


## The hub as arm_hub: plates and standoffs when their counts are above zero, a typed total mass when given.
func _hub_dict() -> Dictionary:
	var hub := {}
	var hub_mat := String(hub_material_option.get_item_metadata(hub_material_option.selected)) if hub_material_option.selected >= 0 else ""
	if plates_count_spin.value > 0.0:
		hub["plates"] = {"count": int(plates_count_spin.value), "radius_mm": plates_radius_spin.value,
			"thickness_mm": plates_thickness_spin.value, "material_id": hub_mat}
	if standoffs_count_spin.value > 0.0:
		hub["standoffs"] = {"count": int(standoffs_count_spin.value), "od_mm": standoffs_od_spin.value, "wall_mm": 0.0,
			"length_mm": standoffs_length_spin.value, "material_id": hub_mat}
	if hub_mass_edit.text.strip_edges() != "":
		hub["mass_g"] = hub_mass_edit.text.strip_edges().to_float()
	return hub


## What the material picker says about a typed material (empty for a table row).
func material_label_text() -> String:
	return cm_note.text if cm_note != null and cm_note.visible else ""


## Fills the tube fields from a stored arm model ({} = a plate arm).
func _load_tube(model: Dictionary) -> void:
	section_option.select(0)
	root_joint_option.select(0)
	mid_joint_option.select(0)
	mid_station_spin.value = 0.0
	hub_mass_edit.text = ""
	segments_option.select(0)
	segments_option.set_item_disabled(3, true)
	_stored_segments = []
	plates_count_spin.value = 0.0
	standoffs_count_spin.value = 0.0
	if ArmSection.is_set(model):
		var segs := ArmSection.segments_of(model)
		var sec: Dictionary = (segs[0] as Dictionary)["section"]
		section_option.select(maxi(SECTION_KINDS.find(String(sec.get("kind", "plate"))), 0))
		size_spin.value = float(sec.get("od_mm", sec.get("width_mm", size_spin.value)))
		wall_spin.value = float(sec.get("wall_mm", wall_spin.value))
		height_spin.value = float(sec.get("height_mm", height_spin.value))
		if segs.size() == 1 and (segs[0] as Dictionary).has("section_end"):
			segments_option.select(2)
			_load_tip((segs[0] as Dictionary)["section_end"])
		elif segs.size() == 2:
			segments_option.select(1)
			step_at_spin.value = float((segs[0] as Dictionary)["length_mm"])
			_load_tip((segs[1] as Dictionary)["section"])
		elif segs.size() > 2:
			_stored_segments = segs.duplicate(true)
			segments_option.set_item_disabled(3, false)
			segments_option.select(3)
		if model.has("material_custom"):
			material_option.select(material_option.item_count - 1)
			var specs: Dictionary = (model["material_custom"] as Dictionary).get("specs", {})
			cm_density_spin.value = float(specs.get("density_kg_m3", 0.0))
			cm_modulus_spin.value = float(specs.get("youngs_modulus_gpa", 0.0))
			cm_strength_spin.value = float(specs.get("strength_mpa", 0.0))
		for i in material_option.item_count:
			if String(material_option.get_item_metadata(i)) == String(model.get("material_id", "")) and model.has("material_id"):
				material_option.select(i)
		for j in ArmJoint.joints_of(model):
			var k := maxi(JOINT_KINDS.find(String(j["kind"])), 0)
			if float(j["station_mm"]) == 0.0:
				root_joint_option.select(k)
				root_joint_mass.value = float(j.get("mass_g", 0.0))
			else:
				mid_joint_option.select(k)
				mid_station_spin.value = float(j["station_mm"])
				mid_joint_mass.value = float(j.get("mass_g", 0.0))
		var hub: Variant = model.get("hub", {})
		if hub is Dictionary and (hub as Dictionary).has("mass_g"):
			hub_mass_edit.text = CustomClasses._g(float(hub["mass_g"]))
		if hub is Dictionary and (hub as Dictionary).get("plates") is Dictionary:
			var pl: Dictionary = hub["plates"]
			plates_count_spin.value = float(pl.get("count", 0))
			plates_radius_spin.value = float(pl.get("radius_mm", 0.0))
			plates_thickness_spin.value = float(pl.get("thickness_mm", 0.0))
			_select_meta(hub_material_option, String(pl.get("material_id", "")))
		if hub is Dictionary and (hub as Dictionary).get("standoffs") is Dictionary:
			var so: Dictionary = hub["standoffs"]
			standoffs_count_spin.value = float(so.get("count", 0))
			standoffs_od_spin.value = float(so.get("od_mm", 0.0))
			standoffs_length_spin.value = float(so.get("length_mm", 0.0))
			_select_meta(hub_material_option, String(so.get("material_id", "")))
	_sync_tube_enabled()


func _load_tip(sec: Dictionary) -> void:
	tip_size_spin.value = float(sec.get("od_mm", sec.get("width_mm", tip_size_spin.value)))
	tip_wall_spin.value = float(sec.get("wall_mm", tip_wall_spin.value))
	tip_height_spin.value = float(sec.get("height_mm", tip_height_spin.value))


static func _select_meta(option: OptionButton, value: String) -> void:
	for i in option.item_count:
		if String(option.get_item_metadata(i)) == value:
			option.select(i)
			return


## The builder's own material numbers (labelled "yours"): picks the custom item and fills density, modulus and strength.
func use_custom_material(density_kg_m3: float, youngs_modulus_gpa: float, strength_mpa: float) -> void:
	material_option.select(material_option.item_count - 1)
	cm_density_spin.value = density_kg_m3
	cm_modulus_spin.value = youngs_modulus_gpa
	cm_strength_spin.value = strength_mpa
	_sync_tube_enabled()


func _sync_tube_enabled() -> void:
	var kind := String(SECTION_KINDS[section_option.selected])
	var tube := kind != "plate"
	for c in [size_spin, wall_spin, material_option, root_joint_option, root_joint_mass, mid_station_spin, mid_joint_option, mid_joint_mass, hub_mass_edit]:
		(c as Control).visible = tube
		(c.get_parent() as Control).visible = tube
	height_spin.get_parent().visible = kind == "rect_tube"
	var seg := String(SEGMENT_KINDS[segments_option.selected])
	var two := seg == "stepped" or seg == "tapered"
	segments_option.get_parent().visible = tube
	step_at_spin.get_parent().visible = tube and seg == "stepped"
	tip_size_spin.get_parent().visible = tube and two
	tip_wall_spin.get_parent().visible = tube and two
	tip_height_spin.get_parent().visible = tube and two and kind == "rect_tube"
	var custom := material_option.selected >= 0 and String(material_option.get_item_metadata(material_option.selected)) == CUSTOM_MATERIAL
	for c in [cm_density_spin, cm_modulus_spin, cm_strength_spin, cm_note]:
		(c as Control).visible = tube and custom
		if c.get_parent() != cm_note.get_parent() or c != cm_note:
			(c.get_parent() as Control).visible = tube and custom
	for c in [plates_count_spin, plates_radius_spin, plates_thickness_spin, standoffs_count_spin, standoffs_od_spin, standoffs_length_spin, hub_material_option]:
		(c.get_parent() as Control).visible = tube


## "10, 70, 150" -> [10.0, 70.0, 150.0]; blank -> [] (an even spread).
static func parse_angles(text: String) -> Array:
	var out: Array = []
	for piece in text.replace(";", ",").split(",", false):
		if piece.strip_edges() != "":
			out.append(piece.strip_edges().to_float())
	return out


## Runs the op. True when saved (and `saved` emitted); else the reason is on `error_label`.
func save() -> bool:
	var a := args()
	var ctx := OpCtx.for_file("", ProjectLibrary.root, _path(), null, false)
	var done: Dictionary
	if class_id == "":
		done = Ops.run("create_class", ctx, a)
	else:
		a["class_id"] = class_id
		done = Ops.run("update_class", ctx, a)
	if not bool(done["ok"]):
		error_label.text = "\n".join(PackedStringArray(done.get("details", [String(done.get("error", "not saved"))])))
		error_label.visible = true
		return false
	error_label.visible = false
	class_id = String(done["class_id"])
	saved.emit(class_id)
	return true


func _changed() -> void:
	if _syncing:
		return
	_dirty = true
	_refresh()


func _refresh() -> void:
	_dirty = false
	var a := args()
	var spec := CustomClasses.spec_from(a)
	var problems := CustomClasses.spec_problems(spec)
	for child in _stage.get_children():
		if child == _preview:
			_stage.remove_child(child)
			child.queue_free()
	_preview = null
	if problems.is_empty():
		_preview = ClassPreview.node_for_spec(spec)
		_stage.add_child(_preview)
		_fit_camera()
	var mass := CustomClasses.mass_of(spec) if problems.is_empty() else {"note": ""}
	mass_label.text = ("Mass %s" % mass["note"]) if problems.is_empty() else ""
	layout_label.text = _layout_text(spec, problems)
	save_button.disabled = false
	error_label.visible = false


## What the numbers imply, from geometry (the same adjacent-prop figure the Build warns on, worked out here for the form).
func _layout_text(spec: Dictionary, problems: Array[String]) -> String:
	if not problems.is_empty():
		return "Cannot be drawn yet: %s." % "; ".join(problems)
	var n := int(spec["arm_count"])
	var arm := float(spec["arm_mm"])
	var angles: Array = spec["arm_angles_deg"]
	var step := 360.0 / float(n)
	var gap_deg := step
	if not angles.is_empty() and angles.size() > 1:
		var sorted := angles.duplicate()
		sorted.sort()
		gap_deg = 360.0
		for i in sorted.size():
			var next := float(sorted[(i + 1) % sorted.size()]) + (360.0 if i == sorted.size() - 1 else 0.0)
			gap_deg = minf(gap_deg, next - float(sorted[i]))
	var lines: Array[String] = []
	if n >= 2:
		var neighbour_mm := 2.0 * arm * sin(deg_to_rad(minf(gap_deg, 180.0)) * 0.5)
		var prop_mm := float(spec["max_prop_inches"]) * 25.4
		var gap := neighbour_mm - prop_mm
		lines.append("%d arm%s, %s wheelbase. Nearest props: %s." % [n, "" if n == 1 else "s", "%d mm" % int(round(2.0 * arm)),
			("%d mm clear" % int(round(gap))) if gap >= 0.0 else ("overlap by %d mm (warned on, still allowed)" % int(round(-gap)))])
	else:
		lines.append("1 arm: it will not hold level flight (warned on, still allowed).")
	if n % 2 == 1:
		lines.append("An odd count spins in yaw.")
	return " ".join(PackedStringArray(lines))


func _fill_from_prop() -> void:
	var d := CustomClasses.defaults_for_prop(prop_spin.value)
	_syncing = true
	if not _touched.has("arm"):
		arm_spin.value = float(d["arm_mm"])
	if not _touched.has("mounts"):
		DsUi.set_line_text(motor_mount_edit, String(d["motor_mount"]))
		DsUi.set_line_text(stack_mount_edit, String(d["stack_mount"]))
	if not _touched.has("base"):
		_select_base(String(d["base_class"]))
	_syncing = false


## The builder picks a base: unless they already typed those fields, the prop size, arm and mounts become the base's own.
func select_base(id: String) -> void:
	_select_base(id)
	_on_base_picked()


func _on_base_picked() -> void:
	var d := CustomClasses.base_defaults(_base_id())
	if d.is_empty():
		return
	_syncing = true
	if not _touched.has("prop"):
		prop_spin.value = float(d["max_prop_inches"])
	if not _touched.has("arm"):
		arm_spin.value = float(d["arm_mm"])
	if not _touched.has("mounts"):
		DsUi.set_line_text(motor_mount_edit, String(d["motor_mount"]))
		DsUi.set_line_text(stack_mount_edit, String(d["stack_mount"]))
	_syncing = false


func _select_base(id: String) -> void:
	for i in base_option.item_count:
		if String(base_option.get_item_metadata(i)) == id:
			base_option.select(i)


func _base_id() -> String:
	return String(base_option.get_item_metadata(base_option.selected)) if base_option.selected >= 0 else CustomClasses.DEFAULT_BASE


# ---------------------------------------------------------------------------
# Input and drawing
# ---------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		cancelled.emit()
		if is_inside_tree():
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_turn = fmod(_turn + 0.35 * minf(delta, 0.1), TAU)
	if _preview != null:
		_preview.rotation.y = _turn
	if viewport != null and is_inside_tree() and _tex != null:
		var sc := get_viewport().get_final_transform().get_scale()
		var px := Vector2i(maxi(int(_tex.size.x * sc.x), 16), maxi(int(_tex.size.y * sc.y), 16))
		if viewport.size != px:
			viewport.size = px
			_fit_camera()


func _fit_camera() -> void:
	if camera == null or _preview == null:
		return
	var box := ClassPreview.bounds_of(_preview)
	if box.size == Vector3.ZERO:
		return
	var r := 0.5 * Vector2(box.size.x, box.size.z).length()
	var pitch := deg_to_rad(28.0)
	var fov := 30.0
	var vp := Vector2(maxf(viewport.size.x, 1), maxf(viewport.size.y, 1))
	var tan_half := tan(deg_to_rad(fov) * 0.5)
	# Seen from above-front the ground circle is foreshortened, so height is not the limit; width is, then a little height.
	var by_height := r * 0.8 / tan_half
	var by_width := r / (tan_half * vp.x / vp.y)
	var dist := maxf(by_height, by_width) * 1.1 + box.size.y
	camera.fov = fov
	var forward := Vector3(0.0, -sin(pitch), -cos(pitch))
	camera.position = Vector3(0.0, box.size.y * 0.5, 0.0) - forward * dist
	camera.near = maxf(dist - r * 3.0, 0.001)
	camera.far = dist + r * 4.0


func _build_stage() -> void:
	viewport = SubViewport.new()
	viewport.own_world_3d = true
	viewport.size = Vector2i(800, 600)
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(viewport)
	_stage = Node3D.new()
	_stage.name = "StageRoot"
	viewport.add_child(_stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = STAGE_BG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.57, 0.62)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	_stage.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.3
	key.rotation = Vector3(deg_to_rad(-50.0), deg_to_rad(-30.0), 0.0)
	_stage.add_child(key)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.rotation = Vector3(-deg_to_rad(28.0), 0.0, 0.0)
	camera.current = true
	_stage.add_child(camera)


func _build_form() -> void:
	var bg := ColorRect.new()
	bg.color = STAGE_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	bg.show_behind_parent = true
	add_child(bg)

	_tex = TextureRect.new()
	_tex.name = "Preview"
	_tex.texture = viewport.get_texture()
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tex.offset_left = FORM_WIDTH + TUBE_WIDTH + TUBE2_WIDTH + 80.0
	_tex.offset_top = 72.0
	_tex.offset_right = -32.0
	_tex.offset_bottom = -132.0
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tex)

	var title := Label.new()
	title.text = "Custom class"
	title.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_TITLE)
	title.add_theme_color_override("font_color", INK_MUTED)
	title.position = Vector2(32, 28)
	add_child(title)

	var form := VBoxContainer.new()
	form.name = "Form"
	form.position = Vector2(32, 72)
	form.size = Vector2(FORM_WIDTH, 520)
	form.add_theme_constant_override("separation", 7)
	add_child(form)
	name_edit = _line(form, "Name", "e.g. My hex")
	arms_spin = _spin(form, "Arms", 1, 1000, 1, 4)
	angles_edit = _line(form, "Arm angles, deg", "blank = even spread")
	coaxial_check = CheckButton.new()
	coaxial_check.text = "Coaxial (two motors per arm)"
	coaxial_check.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_BODY)
	coaxial_check.toggled.connect(func(_on: bool) -> void: _changed())
	form.add_child(coaxial_check)
	arm_spin = _spin(form, "Arm length, mm", 0, 100000, 0.1, 110)
	prop_spin = _spin(form, "Max prop, inches", 0, 1000, 0.1, 5.0)
	motor_mount_edit = _line(form, "Motor mount", "16x16")
	stack_mount_edit = _line(form, "Stack mount", "30.5x30.5")
	mass_edit = _line(form, "Frame mass, g", "blank = derived")
	base_option = OptionButton.new()
	for entry in DroneClass.CLASSES:
		base_option.add_item(String(entry["name"]))
		base_option.set_item_metadata(base_option.item_count - 1, String(entry["id"]))
	base_option.item_selected.connect(func(_i: int) -> void:
		if not _syncing:
			_touched["base"] = true
			_on_base_picked()
		_changed())
	_row(form, "Starts from", base_option)
	use_edit = _line(form, "Use", "Custom")
	_build_tube_form()

	arm_spin.value_changed.connect(func(_v: float) -> void:
		if not _syncing:
			_touched["arm"] = true)
	for e in [motor_mount_edit, stack_mount_edit]:
		(e as LineEdit).text_changed.connect(func(_t: String) -> void:
			if not _syncing:
				_touched["mounts"] = true)
	prop_spin.value_changed.connect(func(_v: float) -> void:
		if not _syncing:
			_touched["prop"] = true
			_fill_from_prop()
			_changed())

	var info := VBoxContainer.new()
	info.name = "Info"
	info.anchor_left = 0.0
	info.anchor_right = 1.0
	info.anchor_top = 1.0
	info.anchor_bottom = 1.0
	info.offset_left = 32.0
	info.offset_right = -32.0
	info.offset_top = -124.0
	info.offset_bottom = -20.0
	info.alignment = BoxContainer.ALIGNMENT_END
	info.add_theme_constant_override("separation", 4)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(info)
	layout_label = _text(info, INK_MUTED)
	mass_label = _text(info, INK_MUTED)
	error_label = _text(info, LothalTheme.WARNING)
	error_label.visible = false
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	info.add_child(buttons)
	save_button = Button.new()
	save_button.name = "Save"
	save_button.text = "Create class"
	save_button.custom_minimum_size = Vector2(160, 36)
	save_button.pressed.connect(func() -> void: save())
	buttons.add_child(save_button)
	cancel_button = Button.new()
	cancel_button.name = "Cancel"
	cancel_button.text = "Cancel"
	cancel_button.flat = true
	cancel_button.custom_minimum_size = Vector2(100, 36)
	cancel_button.pressed.connect(func() -> void: cancelled.emit())
	buttons.add_child(cancel_button)


func _build_tube_form() -> void:
	var col := VBoxContainer.new()
	col.name = "TubeForm"
	col.position = Vector2(32 + FORM_WIDTH + 16, 72)
	col.size = Vector2(TUBE_WIDTH, 520)
	col.custom_minimum_size = Vector2(TUBE_WIDTH, 0)
	col.add_theme_constant_override("separation", 7)
	add_child(col)
	section_option = OptionButton.new()
	for k in SECTION_KINDS:
		section_option.add_item(String(k).replace("_", " "))
	section_option.item_selected.connect(func(_i: int) -> void:
		_sync_tube_enabled()
		_changed())
	_row(col, "Arm section", section_option)
	size_spin = _spin(col, "OD / width, mm", 0, 1000, 0.1, 30)
	wall_spin = _spin(col, "Wall, mm", 0, 100, 0.1, 1.5)
	height_spin = _spin(col, "Height, mm", 0, 1000, 0.1, 20)
	material_option = OptionButton.new()
	for entry in FrameMaterials.load_default().ordered:
		if String((entry.get("catalog", {}) as Dictionary).get("form", "")) == "tube":
			material_option.add_item(String(entry.get("name", entry["material_id"])))
			material_option.set_item_metadata(material_option.item_count - 1, String(entry["material_id"]))
	material_option.add_item("custom (yours)")
	material_option.set_item_metadata(material_option.item_count - 1, CUSTOM_MATERIAL)
	material_option.item_selected.connect(func(_i: int) -> void:
		_sync_tube_enabled()
		_changed())
	_row(col, "Tube material", material_option)
	root_joint_option = _joint_option(col, "Root joint")
	root_joint_mass = _spin(col, "Root joint, g", 0, 100000, 0.1, 0)
	mid_station_spin = _spin(col, "Mid joint at, mm", 0, 100000, 1, 0)
	mid_joint_option = _joint_option(col, "Mid joint")
	mid_joint_mass = _spin(col, "Mid joint, g", 0, 100000, 0.1, 0)
	hub_mass_edit = _line(col, "Hub mass, g", "blank = derived")
	_build_tube_form2()
	_sync_tube_enabled()


## Segments, a typed material and the hub's geometry: the second tube column.
func _build_tube_form2() -> void:
	var col := VBoxContainer.new()
	col.name = "TubeForm2"
	col.position = Vector2(32 + FORM_WIDTH + 16 + TUBE_WIDTH + 16, 72)
	col.size = Vector2(TUBE2_WIDTH, 520)
	col.custom_minimum_size = Vector2(TUBE2_WIDTH, 0)
	col.add_theme_constant_override("separation", 7)
	add_child(col)
	segments_option = OptionButton.new()
	for k in SEGMENT_KINDS:
		segments_option.add_item(String(k))
	segments_option.set_item_disabled(3, true)
	segments_option.item_selected.connect(func(_i: int) -> void:
		_sync_tube_enabled()
		_changed())
	_row(col, "Segments", segments_option)
	step_at_spin = _spin(col, "Step at, mm", 0, 100000, 1, 300)
	tip_size_spin = _spin(col, "Tip OD / width, mm", 0, 1000, 0.1, 24)
	tip_wall_spin = _spin(col, "Tip wall, mm", 0, 100, 0.1, 1.2)
	tip_height_spin = _spin(col, "Tip height, mm", 0, 1000, 0.1, 20)
	cm_density_spin = _spin(col, "Density, kg/m3", 0, 30000, 1, 1500)
	cm_modulus_spin = _spin(col, "Modulus E, GPa", 0, 1000, 0.1, 100)
	cm_strength_spin = _spin(col, "Strength, MPa", 0, 10000, 1, 0)
	cm_note = _text(col, INK_MUTED)
	cm_note.text = "yours: numbers you typed, not a published value"
	plates_count_spin = _spin(col, "Hub plates, count", 0, 20, 1, 0)
	plates_radius_spin = _spin(col, "Plate radius, mm", 0, 1000, 0.5, 110)
	plates_thickness_spin = _spin(col, "Plate thickness, mm", 0, 100, 0.1, 4)
	standoffs_count_spin = _spin(col, "Standoffs, count", 0, 50, 1, 0)
	standoffs_od_spin = _spin(col, "Standoff OD, mm", 0, 200, 0.1, 12)
	standoffs_length_spin = _spin(col, "Standoff length, mm", 0, 1000, 0.5, 50)
	hub_material_option = OptionButton.new()
	for entry in FrameMaterials.load_default().ordered:
		if String((entry.get("catalog", {}) as Dictionary).get("form", "")) != "tube":
			hub_material_option.add_item(String(entry.get("name", entry["material_id"])))
			hub_material_option.set_item_metadata(hub_material_option.item_count - 1, String(entry["material_id"]))
	_select_meta(hub_material_option, "carbon_3k_twill_0_90")
	hub_material_option.item_selected.connect(func(_i: int) -> void: _changed())
	_row(col, "Hub material", hub_material_option)


func _joint_option(parent: Control, label: String) -> OptionButton:
	var o := OptionButton.new()
	for k in JOINT_KINDS:
		o.add_item(String(k).replace("_", " "))
	o.item_selected.connect(func(_i: int) -> void: _changed())
	_row(parent, label, o)
	return o


func _text(parent: Control, color: Color) -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
	l.add_theme_color_override("font_color", color)
	l.custom_minimum_size = Vector2(300, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(l)
	return l


func _row(parent: Control, label: String, field: Control) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(140, 0)
	l.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_BODY)
	l.add_theme_color_override("font_color", INK_MUTED)
	h.add_child(l)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(field)
	parent.add_child(h)


func _line(parent: Control, label: String, placeholder: String) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.text_changed.connect(func(_t: String) -> void: _changed())
	_row(parent, label, e)
	return e


func _spin(parent: Control, label: String, lo: float, hi: float, step: float, value: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.allow_greater = true
	s.value = value
	s.value_changed.connect(func(_v: float) -> void: _changed())
	_row(parent, label, s)
	return s
