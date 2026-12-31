class_name HarnessTab
extends Control
## The ESC sheet's Harness tab: the old Power room (`PowerWorkbench`: the wiring drawn as a schematic,
## each segment's gauge and length, the pack's place, undo) inside the Parts drawer, editing THIS
## design's harness. The authored values live in the session (`harness_overrides`), so they fly, save
## with the design and undo with it; the room's own history still steps its edits one at a time.
##
## The battery offset slider is the assembly tweak `battery_offset_mm`, written to the session's tweaks.

## The room's own height inside the scrolling tab, px, and the Mass sheet's: enough for the room's schematic and
## its right-hand column whole at the 1280x720 window.
const ROOM_MIN_H := 650.0
const SHEET_MIN_H := 360.0
const SCHEMATIC_MIN_W := 330.0
const PACK_MIN_W := 300.0

var ds: DesignSpace
var room: PowerWorkbench
var _tweaks: AssemblyTweaks
## The parts the room was last loaded with.
var _parts := {}


func _init(p_ds: DesignSpace) -> void:
	ds = p_ds
	name = "HarnessTab"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# The whole tab scrolls: the room at its own full size, the Mass sheet beneath it. Squeezing both into the
	# sheet's height clipped the schematic and the right-hand column (the room draws on its own rect and does not
	# report a size), so neither is squeezed any more; the page scrolls instead.
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.name = "HarnessScroll"
	add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	# Item 13: the protection checklist docks beside the 3D layout (the sheet closes so the layout shows).
	var protect := Button.new()
	protect.name = "ShowProtection"
	protect.text = "Protection checklist beside the layout"
	protect.tooltip_text = "Wire rubbing, antennas near carbon, cooling, water and dust: modelled checks marked on the 3D layout, and a checklist you tick."
	protect.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	protect.pressed.connect(func() -> void: ds.show_protection())
	column.add_child(protect)
	room = PowerWorkbench.new()
	room.custom_minimum_size = Vector2(0, ROOM_MIN_H)
	room.clip_contents = true
	column.add_child(room)
	# The sheet is about 1180 px wide at the 1280 window, and the room's three columns asked for 420 + 360 + 405 (the strap
	# block's own minimum) plus gutters, which ran the right column past the edge ("Defa", cut prose). The two drawings
	# yield: each still has room to draw, and the text column keeps the width it needs.
	room.schematic.custom_minimum_size.x = SCHEMATIC_MIN_W
	room.pack_view.custom_minimum_size.x = PACK_MIN_W
	var sheet := WeighSheetPanel.new(ds)
	sheet.custom_minimum_size = Vector2(0, SHEET_MIN_H)
	# The tab already scrolls, so the sheet's own list does not: it takes the height of its rows, and no row is
	# ever half-drawn at the bottom of a second, nested scroll.
	for child in sheet.get_children():
		if child is ScrollContainer:
			(child as ScrollContainer).vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			(child as ScrollContainer).size_flags_vertical = Control.SIZE_FILL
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
	_parts = ds.session.selection.duplicate()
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
	if room.build != null and _parts == ds.session.selection and room.build.harness.overrides() == ds.session.harness_overrides \
			and _tweaks.to_dict() == ds.session.tweaks.to_dict():
		return
	_load()
