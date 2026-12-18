class_name HarnessTab
extends Control
## The ESC sheet's Harness tab: the old Power room (`PowerWorkbench`: the wiring drawn as a schematic,
## each segment's gauge and length, the pack's place, undo) inside the Parts drawer, editing THIS
## design's harness. The authored values live in the session (`harness_overrides`), so they fly, save
## with the design and undo with it; the room's own history still steps its edits one at a time.
##
## The battery offset slider is the assembly tweak `battery_offset_mm`, written to the session's tweaks.

var ds: DesignSpace
var room: PowerWorkbench
var _tweaks: AssemblyTweaks


func _init(p_ds: DesignSpace) -> void:
	ds = p_ds
	name = "HarnessTab"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(column)
	room = PowerWorkbench.new()
	room.size_flags_vertical = Control.SIZE_EXPAND_FILL
	room.size_flags_stretch_ratio = 3.0
	# The room draws on its own rect and does not report a size: unclipped, its schematic and pages ran down
	# over the Mass sheet beneath it (rows drawn on top of rows, the total hidden under the wiring).
	room.clip_contents = true
	column.add_child(room)
	var sheet := WeighSheetPanel.new(ds)
	sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet.size_flags_stretch_ratio = 2.0
	sheet.clip_contents = true
	column.add_child(sheet)
	room.document_changed.connect(_on_document_changed)
	room.pack_offset_edited.connect(_on_offset)
	room.new_part_requested.connect(func(category: String) -> void: ds.open_custom_part_form(category))
	ds.session.changed.connect(_on_session_changed)
	tree_exiting.connect(func():
		if ds.session.changed.is_connected(_on_session_changed):
			ds.session.changed.disconnect(_on_session_changed))
	_load()


## Puts the design's aircraft on the room's bench.
func _load() -> void:
	_tweaks = AssemblyTweaks.from_dict(ds.session.tweaks.to_dict())
	var build := ds.session.build(ds._catalog)
	if build == null:
		return
	room.set_build(build, _tweaks, ds.session.frame_document())


func _on_document_changed(harness: Harness) -> void:
	Ops.run("set_harness", ds.op_ctx(), {"overrides": harness.overrides()})


func _on_offset(millimetres: float) -> void:
	_tweaks.set_mm(AssemblyTweaks.BATTERY_OFFSET, millimetres)
	Ops.run("set_tweaks", ds.op_ctx(), {"tweaks": _tweaks.to_dict()})


## Something else changed the design (an undo, a swap): re-read it unless the room already shows it.
func _on_session_changed() -> void:
	if room.build != null and room.build.harness.overrides() == ds.session.harness_overrides \
			and _tweaks.to_dict() == ds.session.tweaks.to_dict():
		return
	_load()
