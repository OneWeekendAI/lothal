class_name PackDesigner
extends DesignerShell
## The pack designer: a pop-up over the Design Space (opened only from the "+" tile at the end of
## the battery list). Three columns. Left: 1 Cell, 2 Layout, 3 Wiring. Middle: the pack in 3D.
## Right: the pack's figures, then the bench (Discharge and Recharge).
##
## It opens on a valid default pack (a 4S1P of 1500 mAh LiPo cells) with its bench result already
## showing, so a first-time visitor sees a working pack before they touch anything.
##
## DERIVED, NOT TYPED. Every figure comes from cell x layout x wiring (PackDesign.derive); the only
## typed numbers are the wiring, the bench settings and, for a custom cell, the cell's own fields.
## The figures column holds labels only. A pack that arrived as typed figures ("legacy") or a shelf
## preset is locked until "Rebuild from cells" / "Start from this".
##
## The backdrop, window, top bar start and column widgets are DesignerShell's (shared with the
## motor designer).
##
## Every setter ends in _rederive(): derive, run the bench, refresh the screen, replay the reveal.
## The reveal is a ~3 s draw-in that ends on static charts; with no scene tree (tests) it is skipped.

signal saved(part_id: String)

const REVEAL_S := 3.0
const LEFT_W := 300.0
const RIGHT_W := 440.0
const CHEMISTRIES := ["LiPo", "LiPo HV", "Li-ion", "LiFePO4"]
const STEADY_DEFAULT_A := 10.0
## The custom-cell fields a builder may type (and so the only typed numbers that reach the figures).
const CUSTOM_FIELDS := [
	["mah", "Capacity", "mAh", 50.0, 50000.0, 50.0],
	["max_cont_a", "Steady current", "A", 1.0, 1000.0, 1.0],
	["max_burst_a", "Burst current", "A", 1.0, 2000.0, 1.0],
	["r_mohm", "Resistance", "mΩ", 1.0, 200.0, 0.5],
	["mass_g", "Mass", "g", 1.0, 2000.0, 0.5],
	["length_mm", "Length", "mm", 5.0, 400.0, 0.5],
	["width_mm", "Width", "mm", 5.0, 250.0, 0.5],
	["thickness_mm", "Thickness", "mm", 2.0, 100.0, 0.1],
	["diameter_mm", "Diameter", "mm", 5.0, 40.0, 0.1],
	# A typed chemistry: the cell's own volts. The curve shape stays the chosen chemistry's (labelled below).
	["nominal_v", "Nominal volts per cell", "V", 0.1, 3.9, 0.01],
	["full_v", "Full volts per cell", "V", 0.1, 4.4, 0.01],
	["empty_v", "Empty volts per cell", "V", 0.1, 3.3, 0.01],
]
const FIGURE_ROWS := ["voltage", "capacity", "mass_g", "size", "current", "resistance"]

var catalog: PartsCatalog
var lib: CellLibrary
var store: DesignedPacks
var charge: PackCharge
var build: Build
## Where the shelf reloads the saved packs from, and where the charge state is written.
## The id armed for deletion by a first press (empty when none).
var pending_delete := ""
var store_path: String = CustomParts.SAVE_PATH
var charge_path: String = PackCharge.SAVE_PATH

var design: PackDesign
var part_id := ""
var read_only := false
var derive_count := 0
var chemistry_filter := ""
var discharge_mode := "constant"
## The motor the Discharge run's load comes from: "" is this drone's own motors, else a catalog
## motor id (shelf or saved) fitted on this drone's frame and prop (the reference build's with no drone).
var motor_id := ""
var discharge_amps := STEADY_DEFAULT_A
var charge_c := 1.0
var tab := "discharge"

var _figs: Dictionary = {}
var _run: Dictionary = {}
var _recharge: Dictionary = {}
var _warns: Array[String] = []
var _tween: Tween
var _recharge_pending := false
var _charged_now := false
var _charge_from_frac := 0.0
var _test_drained := false

# Controls.
var badge_label: Label
var rebuild_button: Button
var start_from_button: Button
var my_packs_button: Button
var save_as_button: Button
var copy_button: Button
var save_text_button: Button
var _specs_dialog: FileDialog
var save_button: Button
var my_packs_panel: PanelContainer
var my_packs_list: VBoxContainer
var chip_row: HFlowContainer
var cell_list: ItemList
var custom_button: Button
var custom_box: VBoxContainer
var series_label: Label
## Typed counts (the +/- buttons still step by one). Past the usual range they go amber and say so.
var series_spin: SpinBox
var parallel_spin: SpinBox
var layout_note := ""
var layout_note_label: Label
var match_label: Label
## The amber line under a box whose typed value was refused; null when none is showing.
var input_note: Label
var awg_spin: SpinBox
var plug_spins: Dictionary = {}
var parallel_label: Label
var connector_option: OptionButton
var awg_option: OptionButton
var length_spin: SpinBox
var pack_view: PackView3D
var summary_label: Label
var figures_box: GridContainer
var figures_header: Label
var _figure_values := {}
var _figure_tags := {}
var tab_discharge: Button
var tab_recharge: Button
var steady_button: Button
var drone_button: Button
var motor_option: OptionButton
var amps_spin: SpinBox
var run_button: Button
var charge_spin: SpinBox
var charge_button: Button
var discharge_row: HFlowContainer
var recharge_row: HBoxContainer
var charge_line: Label
var charge_bar: ProgressBar
var result_label: Label
var warning_label: Label
## "This test used the pack's charge": shown after a Discharge run drained a stored pack.
var test_note: Label
var charts: PackCharts
var card_button: Button
var card_panel: PanelContainer
var _card_scroll: ScrollContainer
## What the open card shows, so a re-derive that leaves the cell alone keeps the reader's place.
var _card_key := 0
var _custom_spins := {}
var _cell_ids: Array = []


func _init(p_catalog: PartsCatalog = null, p_lib: CellLibrary = null, p_store: DesignedPacks = null,
		p_charge: PackCharge = null, p_build: Build = null) -> void:
	catalog = p_catalog if p_catalog != null else PartsCatalog.load_default()
	lib = p_lib if p_lib != null else CellLibrary.load_default()
	store = p_store if p_store != null else DesignedPacks.new()
	charge = p_charge if p_charge != null else PackCharge.new()
	build = p_build
	_init_shell("PackDesigner")
	theme = MotorDesigner.mono_theme()
	design = PackDesign.default_design(lib)
	# The load a pack is judged on is the drone it would fly in, when there is one.
	discharge_mode = "this_drone" if build != null else "constant"
	_build_ui()


# ---------------------------------------------------------------------------
# Opening
# ---------------------------------------------------------------------------

## A fresh pack: sized like the pack on the drone it is opened from (PackDesign.default_for_pack),
## else the default (4S1P of 1500 mAh LiPo cells).
func open_new() -> void:
	design = PackDesign.default_for_pack(lib, build.battery) if build != null else PackDesign.default_design(lib)
	part_id = ""
	read_only = false
	chemistry_filter = ""
	_after_open()


## A shelf pack: a saved one (editable), or a preset (read-only: recharge, or start from it).
func open_pack(p_part_id: String) -> void:
	var opened := store.design_of(p_part_id, catalog, lib)
	if opened == null:
		open_new()
		return
	design = opened
	part_id = p_part_id
	read_only = store.get_record(p_part_id).is_empty()
	_after_open()


## An editable copy of the pack that is open (a preset, or any other), under a new name.
func start_from_this() -> void:
	design.rebuild_from_cells()
	design.name = "%s copy" % design.name
	design.part_id = ""
	part_id = ""
	read_only = false
	_after_open()


## A legacy (typed-figures) pack becomes a derived one. Its figures may change from here on.
func rebuild_from_cells() -> void:
	if not is_legacy_open():
		return
	design.rebuild_from_cells()
	_sync_widgets()
	_rederive()


func is_legacy_open() -> bool:
	return design.is_legacy() and not read_only


func _after_open() -> void:
	tab = "discharge"
	chemistry_filter = ""
	my_packs_panel.visible = false
	_sync_widgets()
	_rederive()


## A17: delete a saved pack. The first call for an id only arms it (returns false); the second call
## for the same id deletes it and returns true. Shelf presets are never deletable.
func request_delete(id: String) -> bool:
	if id == "" or not PartsCatalog.is_custom(id):
		pending_delete = ""
		return false
	if pending_delete != id:
		pending_delete = id
		return false
	pending_delete = ""
	if not Ops.run("delete_pack", _ctx(), {"part_id": id})["ok"]:
		return false
	if part_id == id:
		open_new()
	if my_packs_panel.visible:
		_fill_my_packs()
	return true


## Every pack on the shelf, presets included: [{id, name, kind: preset | saved | legacy}].
func my_packs() -> Array:
	var out: Array = []
	for rec in catalog.list_category("battery"):
		var id := String(rec.get("part_id", ""))
		if PartsCatalog.is_custom(id):
			continue
		out.append({"id": id, "name": String(rec.get("name", id)), "kind": "preset"})
	for rec in store.records():
		var block: Dictionary = rec.get("design", {})
		out.append({"id": String(rec.get("part_id", "")), "name": String(rec.get("name", "")),
			"kind": "legacy" if bool(block.get("legacy", false)) else "saved"})
	return out


# ---------------------------------------------------------------------------
# Setters: each one re-derives and reruns the bench
# ---------------------------------------------------------------------------

func _locked() -> bool:
	return read_only or design.is_legacy()


func set_pack_name(p_name: String) -> void:
	if read_only:
		return
	design.name = p_name
	if name_field != null and name_field.text != p_name:
		DsUi.set_line_text(name_field, p_name)


func set_chemistry_filter(c: String) -> void:
	if _locked():
		return
	chemistry_filter = c
	if c != "" and design.chemistry() != c:
		if String(design.cell.get("basis", "")) == "custom":
			_retype_custom(c)
		else:
			var group := lib.by_chemistry(c)
			if not group.is_empty():
				design.cell = group[0]
	_sync_widgets()
	_rederive()


func set_cell(cell_id: String) -> void:
	if _locked():
		return
	if cell_id == "custom_cell":
		if String(design.cell.get("basis", "")) != "custom":
			var from := design.cell
			design.cell = _custom_from(from, "Custom cell", design.chemistry())
			# The starting cell's own nominal volts too (the A123 is 3.3 V, its chemistry's table says 3.2 V).
			var cs: Dictionary = from.get("specs", {})
			if cs.has("nominal_v"):
				design.cell["specs"]["nominal_v"] = float(cs["nominal_v"])
			CellLibrary.mark_start(design.cell, from)
	else:
		var cell := lib.get_cell(cell_id)
		if cell.is_empty():
			return
		design.cell = cell
	_sync_widgets()
	_rederive()


## A custom cell's own field (key in CUSTOM_FIELDS). The only typed figure that reaches the pack.
func set_custom_field(field: String, value: float) -> void:
	if _locked() or String(design.cell.get("basis", "")) != "custom":
		return
	if not is_finite(value) or value <= 0.0:
		var voltage := field in ["nominal_v", "full_v", "empty_v"]
		layout_note = "A cell voltage must be above 0 V; the pack is unchanged." if voltage \
			else "%s must be above 0; the pack is unchanged." % _field_name(field)
		var box: SpinBox = _custom_spins.get(field)
		if box != null:
			_refuse(box, float((design.cell["specs"] as Dictionary).get(field, _table_v(field))), layout_note)
		return
	var specs: Dictionary = (design.cell["specs"] as Dictionary).duplicate()
	specs[field] = value
	var cell := design.cell.duplicate(true)
	cell["specs"] = specs
	(cell.get("start", {}) as Dictionary).erase(field)
	design.cell = cell
	_rederive()


func _retype_custom(chem: String) -> void:
	var from := design.cell
	var cs: Dictionary = from.get("specs", {})
	design.cell = _custom_from(from, String(from.get("name", "Custom cell")), chem)
	# A typed chemistry keeps its typed full and empty volts when the base curve is changed.
	for k in ["full_v", "empty_v"]:
		if float(cs.get(k, 0.0)) > 0.0:
			(design.cell["specs"] as Dictionary)[k] = float(cs[k])
	CellLibrary.mark_start(design.cell, from)


## A custom cell with the form and the sizes of `from`. A size `from` does not have stays 0: none is made up.
static func _custom_from(from: Dictionary, cell_name: String, chem: String) -> Dictionary:
	var cs: Dictionary = from.get("specs", {})
	var form := String(from.get("form", "pouch"))
	var out := CellLibrary.custom_cell(cell_name, chem, float(cs.get("mah", 1500.0)),
		float(cs.get("max_cont_a", 50.0)), float(cs.get("max_burst_a", 100.0)),
		float(cs.get("r_mohm", 5.0)), float(cs.get("mass_g", 30.0)), Vector3.ZERO, form)
	# Copied one by one: a Vector3 holds less than the numbers typed (21.4 came back 21.3999996).
	for k in ["diameter_mm", "length_mm", "width_mm", "thickness_mm"]:
		if (out["specs"] as Dictionary).has(k):
			out["specs"][k] = float(cs.get(k, 0.0))
	return out


func set_series(n: int) -> void:
	if _locked():
		return
	if n < 1:
		# The one true impossibility: a pack with no cells in a row is not a pack. Say why.
		layout_note = "A pack needs at least 1 cell in series."
		_refresh_layout_note()
		SoftRange.show_value(series_spin, design.series_count())
		return
	design.series = n
	_sync_layout_widgets()
	_rederive()


func set_parallel(n: int) -> void:
	if _locked():
		return
	if n < 1:
		layout_note = "A pack needs at least 1 cell in parallel."
		_refresh_layout_note()
		SoftRange.show_value(parallel_spin, design.parallel_count())
		return
	design.parallel = n
	_sync_layout_widgets()
	_rederive()


## A pack's own plug, rated however its builder says: continuous amps, contact resistance (mOhm per
## contact pair as typed here, stored in ohms) and mass. Switches the plug to Custom.
func set_custom_plug(amps: float, contact_mohm: float, mass_g: float) -> void:
	if _locked():
		return
	design.connector_family = PackDesign.CUSTOM_PLUG
	design.custom_connector = {"continuous_a": maxf(amps, 0.0), "burst_a": maxf(amps, 0.0),
		"contact_resistance_ohm": maxf(contact_mohm, 0.0) / 1000.0, "mass_g": maxf(mass_g, 0.0),
		"family": PackDesign.CUSTOM_PLUG, "name": "Custom plug"}
	if not _syncing:
		_sync_widgets()
	_rederive()


func set_wiring(connector_family: String, awg: int, length_mm: float) -> void:
	if _locked():
		return
	design.connector_family = connector_family
	design.lead_awg = awg
	# A negative length is not a wire; anything else is kept as typed.
	design.lead_length_mm = maxf(length_mm, 0.0)
	if not _syncing:
		_sync_widgets()
	_rederive()


func set_discharge_mode(mode: String, amps: float = NAN) -> void:
	discharge_mode = mode if mode == "this_drone" and _load_build() != null else "constant"
	if not is_nan(amps):
		if amps <= 0.0:
			_refuse(amps_spin, discharge_amps, "Current must be above 0; unchanged.")
			return
		discharge_amps = amps
	_rederive()


## Picks the motor the Discharge run loads the pack with ("" = this drone's own) and switches the
## run to that load.
func set_motor(id: String) -> void:
	motor_id = id if id == "" or not catalog.get_part(id).is_empty() else ""
	discharge_mode = "this_drone" if _load_build() != null else "constant"
	_rederive()


## The aircraft the motor load is read from: this drone with the picked motor, or null for none.
func _load_build() -> Build:
	if motor_id == "" and build == null:
		return null
	return PackBench.build_with_motor(catalog, build, motor_id)


func set_charge_c(c: float) -> void:
	if c <= 0.0:
		_refuse(charge_spin, charge_c, "Charge rate must be above 0; unchanged.")
		return
	charge_c = c
	_rederive()


func set_tab(which: String) -> void:
	tab = which if which == "recharge" else "discharge"
	_rederive()


# ---------------------------------------------------------------------------
# Refused input
# ---------------------------------------------------------------------------

## Puts `box` back on the value that stands and says why, in amber, under the box's row.
func _refuse(box: SpinBox, kept: float, why: String) -> void:
	if box == null:
		return
	SoftRange.show_value(box, kept)
	_clear_input_note()
	var row: Node = box
	while row.get_parent() != null and not row.get_parent() is VBoxContainer:
		row = row.get_parent()
	if row.get_parent() == null:
		return
	input_note = _faint(why)
	input_note.name = "InputNote"
	input_note.add_theme_color_override("font_color", SoftRange.AMBER)
	row.get_parent().add_child(input_note)
	row.get_parent().move_child(input_note, row.get_index() + 1)


func _clear_input_note() -> void:
	if input_note != null and is_instance_valid(input_note):
		input_note.get_parent().remove_child(input_note)
		input_note.queue_free()
	input_note = null


static func _field_name(field: String) -> String:
	for f in CUSTOM_FIELDS:
		if String(f[0]) == field:
			return String(f[1])
	return field


## The chemistry table's volts, what a box shows for a voltage the cell does not type.
func _table_v(field: String) -> float:
	match field:
		"full_v": return BatteryModel.max_cell_v(design.chemistry())
		"empty_v": return BatteryModel.min_cell_v(design.chemistry())
	return 0.0


# ---------------------------------------------------------------------------
# Derive, bench, refresh
# ---------------------------------------------------------------------------

func figures() -> Dictionary:
	return _figs


func warnings() -> Array[String]:
	return _warns


func bench_result() -> Dictionary:
	return _run


func recharge_result() -> Dictionary:
	return _recharge


## What a figure is: "ideal / datasheet", except the wrap allowance in the mass, an estimate.
func figure_tags() -> Dictionary:
	return _figure_tags


## The names of every number a builder can type here (tests: none of them is a derived figure).
func typed_fields() -> Array:
	var out: Array = ["name", "series", "parallel", "connector", "awg", "length_mm",
		"discharge_amps", "charge_c"]
	if String(design.cell.get("basis", "")) == "custom":
		for f in CUSTOM_FIELDS:
			out.append("custom_" + String(f[0]).trim_suffix("_a").trim_suffix("_g").trim_suffix("_mm").trim_suffix("_mohm"))
	return out


func _rederive() -> void:
	derive_count += 1
	_clear_input_note()
	_test_drained = false
	if not _recharge_pending:
		_charged_now = false
	_figs = design.derive()
	_run = _run_discharge()
	_recharge = _run_recharge_preview()
	_warns = PackBench.warnings(design, _run, _load_build() if discharge_mode == "this_drone" else null,
		charge_c if tab == "recharge" else NAN)
	_refresh()
	_play_reveal()


## The Discharge run, pressed: runs the bench and, for a pack that has an id (saved, or on the
## shelf), leaves its stored used_mah at the run's end. A new unsaved design has nothing stored, so
## it is untouched. Only this press drains; editing, reopening or the automatic first run never do.
func run_discharge_test() -> void:
	_rederive()
	if part_id == "":
		return
	var used: PackedFloat64Array = _run.get("used_mah", PackedFloat64Array())
	if used.is_empty():
		return
	Ops.run("set_pack_charge", _ctx(), {"part_id": part_id, "used_mah": float(used[used.size() - 1])})
	_test_drained = true
	_refresh()


func _discharge_current() -> float:
	if discharge_mode == "this_drone" and _load_build() != null:
		return maxf(PackBench.this_drone_current_a(_load_build()), 0.1)
	return discharge_amps


func _run_discharge() -> Dictionary:
	return PackBench.discharge_chart(design, _discharge_current())


## The recharge from where the pack stands now (from empty when it is full, as a preview).
func _run_recharge_preview() -> Dictionary:
	return PackBench.recharge_chart(design, charge.used_mah(part_id) if part_id != "" else 0.0, charge_c)


## Charges the pack: plays the recharge, and when it completes the stored state is back to full.
func run_recharge() -> void:
	tab = "recharge"
	_charge_from_frac = charge_fraction()
	_recharge_pending = true
	_rederive()
	if not is_inside_tree():
		_finish_recharge()


func _finish_recharge() -> void:
	if not _recharge_pending:
		return
	_recharge_pending = false
	_charged_now = true
	if part_id != "":
		Ops.run("set_pack_charge", _ctx(), {"part_id": part_id, "used_mah": 0.0})
	_recharge = _run_recharge_preview()
	_refresh()


## The stored charge of this pack as a fraction of its capacity (1.0 for a pack not yet saved).
func charge_fraction() -> float:
	var mah := float(_figs.get("mah", 0.0))
	if part_id == "" or mah <= 0.0:
		return 1.0
	return charge.remaining_fraction(part_id, mah)


## "Charge: 38% (930 of 1500 mAh used)", then "Charging 74%" during the reveal, then
## "Charged to 100% ✓".
func charge_line_text() -> String:
	var mah := float(_figs.get("mah", 0.0))
	if _recharge_pending and is_inside_tree():
		return "Charging %d%%" % roundi(_charge_shown() * 100.0)
	if _charged_now:
		return "Charged to 100% \u2713"
	var used := charge.used_mah(part_id) if part_id != "" else 0.0
	var pct := 100 if used <= 0.0 else clampi(roundi(charge_fraction() * 100.0), 0, 99)
	return "Charge: %d%% (%d of %d mAh used)" % [pct, roundi(used), roundi(mah)]


func _charge_shown() -> float:
	if _recharge_pending and is_inside_tree():
		return lerpf(_charge_from_frac, 1.0, charts.reveal)
	return 1.0 if _charged_now else charge_fraction()


func _process(_delta: float) -> void:
	if _recharge_pending and charge_line != null:
		charge_line.text = charge_line_text()
		charge_bar.value = _charge_shown() * 100.0


func _play_reveal() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	if not is_inside_tree():
		charts.reveal = 1.0
		return
	charts.reveal = 0.0
	_tween = create_tween()
	_tween.tween_property(charts, "reveal", 1.0, REVEAL_S).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.finished.connect(_finish_recharge)


# ---------------------------------------------------------------------------
# Saving
# ---------------------------------------------------------------------------

## The designer's own store and charge, handed to the command layer so its in-memory copies stay in step.
func _ctx() -> OpCtx:
	var ctx := OpCtx.for_file("", ProjectLibrary.root, store_path, catalog, false)
	ctx.pack_store = store
	ctx.charge = charge
	ctx.charge_path = charge_path
	return ctx


func _save_with(as_copy: bool) -> String:
	if read_only:
		return ""
	var typed := name_field.text.strip_edges()
	var fields := OpsParts.pack_design_args(design)
	if typed != "":
		fields["name"] = typed
	var done := Ops.run("save_pack", _ctx(), {"design": fields, "part_id": part_id, "as_copy": as_copy})
	if not done["ok"]:
		return ""
	var id := String(done["part_id"])
	part_id = id
	design.part_id = id
	if as_copy:
		set_pack_name(String(done["name"]))
	else:
		design.name = String(done["name"])
	saved.emit(id)
	_refresh()
	return id


## Saves under the current id (a new pack gets one). "" when refused or read-only.
func save() -> String:
	return _save_with(false)


## A new pack from this design at full charge, never touching the one it was opened from.
func save_as() -> String:
	return _save_with(true)


## The buy-and-build sheet for this pack (PackSheet), put on the clipboard. Returns the text.
func copy_specs() -> String:
	var text := PackSheet.to_text(design)
	DisplayServer.clipboard_set(text)
	return text


## Writes the same sheet to `path` as plain text. True when the file was written.
func save_specs(path: String) -> bool:
	return bool(Ops.run("export_pack_specs", OpCtx.for_file("", ProjectLibrary.root, CustomParts.SAVE_PATH, null, false),
		{"design": OpsParts.pack_design_args(design), "path": path})["ok"])


func _ask_specs_path() -> void:
	if _specs_dialog == null:
		_specs_dialog = FileDialog.new()
		_specs_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		_specs_dialog.access = FileDialog.ACCESS_FILESYSTEM
		_specs_dialog.use_native_dialog = true
		_specs_dialog.filters = PackedStringArray(["*.txt ; Text file"])
		_specs_dialog.file_selected.connect(func(path: String): save_specs(path))
		add_child(_specs_dialog)
	_specs_dialog.current_file = "%s.txt" % String(design.name).to_snake_case()
	_specs_dialog.popup_centered_ratio(0.6)


func _before_close() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()


# ---------------------------------------------------------------------------
# Screen
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	_build_shell(_build_top_bar(), _build_left(), _build_middle(), _build_right())
	_build_my_packs_panel()
	_build_card_panel()


func _build_top_bar() -> Control:
	var bar := _top_bar_start("Pack name", set_pack_name)
	badge_label = Label.new()
	badge_label.name = "Badge"
	badge_label.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
	badge_label.add_theme_color_override("font_color", LothalTheme.WARNING)
	badge_label.visible = false
	bar.add_child(badge_label)
	rebuild_button = Button.new()
	rebuild_button.name = "RebuildFromCells"
	rebuild_button.text = "Rebuild from cells"
	rebuild_button.visible = false
	rebuild_button.pressed.connect(rebuild_from_cells)
	bar.add_child(rebuild_button)
	start_from_button = Button.new()
	start_from_button.name = "StartFromThis"
	start_from_button.text = "Start from this"
	start_from_button.visible = false
	start_from_button.pressed.connect(start_from_this)
	bar.add_child(start_from_button)
	bar.add_child(_fill())
	my_packs_button = Button.new()
	my_packs_button.name = "MyPacks"
	my_packs_button.text = "My packs"
	my_packs_button.pressed.connect(_toggle_my_packs)
	bar.add_child(my_packs_button)
	copy_button = Button.new()
	copy_button.name = "CopySpecs"
	copy_button.text = "Copy specs"
	copy_button.tooltip_text = "Copy a buy-and-build sheet for this pack"
	copy_button.pressed.connect(func(): copy_specs())
	bar.add_child(copy_button)
	save_text_button = Button.new()
	save_text_button.name = "SaveSpecs"
	save_text_button.text = "Save as text…"
	save_text_button.pressed.connect(_ask_specs_path)
	bar.add_child(save_text_button)
	save_as_button = Button.new()
	save_as_button.name = "SaveAs"
	save_as_button.text = "Save as new"
	save_as_button.pressed.connect(func(): save_as())
	bar.add_child(save_as_button)
	save_button = Button.new()
	save_button.name = "Save"
	save_button.text = "Save to shelf"
	save_button.pressed.connect(func(): save())
	bar.add_child(save_button)
	return bar


func _build_left() -> Control:
	var out := []
	var scroll := _left_column(LEFT_W, out)
	var col: VBoxContainer = out[0]

	col.add_child(_section("1 · Cell"))
	chip_row = HFlowContainer.new()
	chip_row.name = "Chemistry"
	chip_row.add_theme_constant_override("h_separation", 4)
	chip_row.add_theme_constant_override("v_separation", 4)
	for c in CHEMISTRIES:
		var b := Button.new()
		b.name = "Chem_" + String(c).replace(" ", "")
		b.text = String(c)
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func(): set_chemistry_filter("" if chemistry_filter == c else c))
		chip_row.add_child(b)
	col.add_child(chip_row)
	cell_list = ItemList.new()
	cell_list.name = "Cells"
	cell_list.custom_minimum_size = Vector2(0, 132)
	cell_list.select_mode = ItemList.SELECT_SINGLE
	cell_list.item_selected.connect(_on_cell_picked)
	col.add_child(cell_list)
	card_button = Tpl.link_button("Cell card ▸")
	card_button.name = "CellCardLink"
	card_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	card_button.pressed.connect(toggle_card)
	col.add_child(card_button)
	custom_button = Button.new()
	custom_button.name = "CustomCell"
	custom_button.text = "Custom cell…"
	custom_button.toggle_mode = true
	custom_button.pressed.connect(_toggle_custom)
	col.add_child(custom_button)
	custom_box = VBoxContainer.new()
	custom_box.name = "CustomFields"
	custom_box.add_theme_constant_override("separation", 2)
	col.add_child(custom_box)

	col.add_child(_spacer(LothalTheme.SPACE_1))
	col.add_child(_section("2 · Layout"))
	series_label = _add_stepper(col, "Series", "Series  (voltage)", "cells in a row: sets the voltage",
		func(): set_series(design.series - 1), func(): set_series(design.series + 1))
	parallel_label = _add_stepper(col, "Parallel", "Parallel  (capacity)", "side by side: sets the capacity",
		func(): set_parallel(design.parallel - 1), func(): set_parallel(design.parallel + 1))
	series_spin = _count_spin("SeriesInput", PackDesign.S_RANGE.y, "This series count",
		func(v: float): if not _syncing: set_series(int(v)))
	col.add_child(_labelled("Type series", series_spin))
	parallel_spin = _count_spin("ParallelInput", PackDesign.P_RANGE.y, "This parallel count",
		func(v: float): if not _syncing: set_parallel(int(v)))
	col.add_child(_labelled("Type parallel", parallel_spin))
	layout_note_label = _faint("")
	layout_note_label.name = "LayoutNote"
	col.add_child(layout_note_label)
	match_label = _faint("")
	match_label.name = "MatchAdvice"
	col.add_child(match_label)

	col.add_child(_spacer(LothalTheme.SPACE_1))
	col.add_child(_section("3 · Wiring"))
	connector_option = OptionButton.new()
	connector_option.name = "Connector"
	for row in catalog.list_category("connector"):
		var fam := String((row.get("catalog", {}) as Dictionary).get("family", ""))
		if fam != "" and _connector_index(fam) < 0:
			connector_option.add_item(fam)
	connector_option.add_item(PackDesign.CUSTOM_PLUG)
	connector_option.item_selected.connect(func(_i: int): if not _syncing: _wiring_changed())
	col.add_child(_labelled("Plug", connector_option))
	awg_option = OptionButton.new()
	awg_option.name = "WireGauge"
	for g in WireGauge.gauges():
		awg_option.add_item("%d AWG" % int(g), int(g))
	awg_option.item_selected.connect(func(_i: int): if not _syncing: _wiring_changed())
	col.add_child(_labelled("Wire", awg_option))
	# Any integer gauge, not only the picker's: a heavier lead (0 AWG is 1/0, -1 is 2/0) or an odd size.
	awg_spin = SpinBox.new()
	awg_spin.name = "WireGaugeCustom"
	awg_spin.min_value = -3
	awg_spin.max_value = 28
	awg_spin.allow_greater = true
	awg_spin.allow_lesser = true
	awg_spin.step = 1
	awg_spin.suffix = "AWG"
	awg_spin.value_changed.connect(func(v: float): if not _syncing: set_wiring(_current_family(), int(v), maxf(SoftRange.typed(length_spin.value), 0.0)))
	col.add_child(_labelled("Any gauge", awg_spin))
	length_spin = SpinBox.new()
	length_spin.name = "LeadLength"
	length_spin.min_value = 0.0
	length_spin.allow_lesser = true
	SoftRange.soften(length_spin, 400.0, "This lead length")
	SoftRange.keep_typed(length_spin, 5.0)
	length_spin.suffix = "mm"
	length_spin.value_changed.connect(func(_v: float): if not _syncing: _wiring_changed())
	col.add_child(_labelled("Lead length", length_spin))
	# A plug of any rating: pick "Custom" and type it.
	for spec in [["PlugAmps", "Plug rating", "A", 1000.0, 1.0], ["PlugMohm", "Plug resistance", "mΩ", 50.0, 0.1],
			["PlugMass", "Plug mass", "g", 100.0, 0.1]]:
		var ps := SpinBox.new()
		ps.name = String(spec[0])
		ps.min_value = 0.0
		ps.allow_lesser = true
		SoftRange.soften(ps, float(spec[3]), "This plug figure")
		SoftRange.keep_typed(ps, float(spec[4]))
		ps.suffix = String(spec[2])
		ps.value_changed.connect(func(_v: float): if not _syncing: _plug_changed())
		plug_spins[String(spec[0])] = ps
		col.add_child(_labelled(String(spec[1]), ps))
	col.add_child(_faint("The plug's contact resistance is counted in the Power harness, not here."))
	return scroll


func _build_middle() -> Control:
	var col := _middle_column()
	pack_view = PackView3D.new()
	col.add_child(pack_view)
	summary_label = Label.new()
	summary_label.name = "Summary"
	summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Wraps, so a long line never widens the window.
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_label.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SUBTITLE)
	summary_label.add_theme_color_override("font_color", LothalTheme.TEXT_MAIN)
	col.add_child(summary_label)
	return col


func _build_right() -> Control:
	var col := _right_column(RIGHT_W)

	figures_header = Label.new()
	figures_header.name = "FiguresHeader"
	figures_header.text = "Pack figures   ·   %s" % design.basis_label()
	figures_header.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_BODY)
	figures_header.add_theme_color_override("font_color", LothalTheme.TEXT_MAIN)
	col.add_child(figures_header)
	figures_box = _figure_grid(FIGURE_ROWS, _figure_name, _figure_values)
	col.add_child(figures_box)

	col.add_child(_spacer(LothalTheme.SPACE_1))
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", LothalTheme.SPACE_1)
	tab_discharge = _tab_button("Discharge", "discharge")
	tab_recharge = _tab_button("Recharge", "recharge")
	tabs.add_child(tab_discharge)
	tabs.add_child(tab_recharge)
	col.add_child(tabs)

	# Wraps: in one line its five controls are wider than the column and push the window off centre.
	discharge_row = HFlowContainer.new()
	discharge_row.name = "DischargeRow"
	discharge_row.add_theme_constant_override("h_separation", LothalTheme.SPACE_2)
	discharge_row.add_theme_constant_override("v_separation", LothalTheme.SPACE_1)
	steady_button = Button.new()
	steady_button.name = "Steady"
	steady_button.text = "Steady load"
	steady_button.toggle_mode = true
	steady_button.pressed.connect(func(): set_discharge_mode("constant"))
	discharge_row.add_child(steady_button)
	drone_button = Button.new()
	drone_button.name = "ThisDrone"
	drone_button.text = "Motor load"
	drone_button.toggle_mode = true
	drone_button.disabled = build == null and motor_id == ""
	drone_button.pressed.connect(func(): set_discharge_mode("this_drone"))
	discharge_row.add_child(drone_button)
	motor_option = OptionButton.new()
	motor_option.name = "MotorPicker"
	motor_option.tooltip_text = "The motor whose current loads the pack"
	motor_option.fit_to_longest_item = false
	motor_option.clip_text = true
	motor_option.custom_minimum_size = Vector2(150, 0)
	motor_option.item_selected.connect(func(i: int): if not _syncing: set_motor(String(motor_option.get_item_metadata(i))))
	discharge_row.add_child(motor_option)
	_fill_motor_picker()
	amps_spin = SpinBox.new()
	amps_spin.name = "DischargeAmps"
	amps_spin.min_value = 0.0
	amps_spin.allow_lesser = true
	SoftRange.soften(amps_spin, 400.0, "This bench current")
	SoftRange.keep_typed(amps_spin, 0.5)
	amps_spin.suffix = "A"
	amps_spin.value_changed.connect(func(v: float): if not _syncing: set_discharge_mode("constant", SoftRange.typed(v)))
	discharge_row.add_child(amps_spin)
	run_button = Button.new()
	run_button.name = "RunAgain"
	run_button.text = "Run again"
	run_button.pressed.connect(run_discharge_test)
	discharge_row.add_child(run_button)
	col.add_child(discharge_row)

	recharge_row = HBoxContainer.new()
	recharge_row.name = "RechargeRow"
	recharge_row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	var rate := Label.new()
	rate.text = "Charge rate"
	rate.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
	rate.add_theme_color_override("font_color", LothalTheme.TEXT_MUTED)
	recharge_row.add_child(rate)
	charge_spin = SpinBox.new()
	charge_spin.name = "ChargeC"
	charge_spin.min_value = 0.0
	charge_spin.allow_lesser = true
	SoftRange.soften(charge_spin, 10.0, "This charge rate")
	SoftRange.keep_typed(charge_spin, 0.1)
	charge_spin.suffix = "C"
	charge_spin.value_changed.connect(func(v: float): if not _syncing: set_charge_c(SoftRange.typed(v)))
	recharge_row.add_child(charge_spin)
	charge_button = Button.new()
	charge_button.name = "ChargeNow"
	charge_button.text = "Charge now"
	charge_button.pressed.connect(run_recharge)
	recharge_row.add_child(charge_button)
	col.add_child(recharge_row)

	charge_line = Label.new()
	charge_line.name = "ChargeLine"
	charge_line.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_BODY)
	charge_line.add_theme_color_override("font_color", LothalTheme.TEXT_MAIN)
	col.add_child(charge_line)
	charge_bar = ProgressBar.new()
	charge_bar.name = "ChargeBar"
	charge_bar.show_percentage = false
	charge_bar.min_value = 0.0
	charge_bar.max_value = 100.0
	charge_bar.custom_minimum_size = Vector2(0, 6)
	col.add_child(charge_bar)

	result_label = Label.new()
	result_label.name = "Result"
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_label.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_BODY)
	result_label.add_theme_color_override("font_color", LothalTheme.TEXT_MAIN)
	col.add_child(result_label)
	test_note = Label.new()
	test_note.name = "TestNote"
	test_note.visible = false
	test_note.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
	test_note.add_theme_color_override("font_color", LothalTheme.TEXT_MUTED)
	col.add_child(test_note)
	charts = PackCharts.new()
	col.add_child(charts)
	warning_label = Label.new()
	warning_label.name = "Warnings"
	warning_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warning_label.add_theme_font_size_override("font_size", LothalTheme.FONT_SIZE_SMALL)
	warning_label.add_theme_color_override("font_color", LothalTheme.WARNING)
	col.add_child(warning_label)
	return col


func _tab_button(text: String, which: String) -> Button:
	var b := Button.new()
	b.name = "Tab_" + which
	b.text = text
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func(): set_tab(which))
	return b


static func _figure_name(key: String) -> String:
	match key:
		"voltage": return "Voltage"
		"capacity": return "Capacity"
		"mass_g": return "Mass"
		"size": return "Size"
		"current": return "Current"
		"resistance": return "Resistance"
	return key


func _build_my_packs_panel() -> void:
	my_packs_panel = PanelContainer.new()
	my_packs_panel.name = "MyPacksPanel"
	my_packs_panel.visible = false
	my_packs_panel.anchor_left = 1.0
	my_packs_panel.anchor_right = 1.0
	my_packs_panel.offset_right = -(MARGIN_X + LothalTheme.SPACE_4)
	my_packs_panel.offset_left = -(MARGIN_X + LothalTheme.SPACE_4 + 320)
	my_packs_panel.offset_top = MARGIN_Y + 56
	my_packs_panel.offset_bottom = MARGIN_Y + 56 + 380
	var panel_box := LothalTheme.plate(Color(0.105, 0.115, 0.14, 1.0))
	panel_box.set_content_margin_all(LothalTheme.SPACE_2)
	my_packs_panel.add_theme_stylebox_override("panel", panel_box)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	my_packs_panel.add_child(scroll)
	my_packs_list = VBoxContainer.new()
	my_packs_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	my_packs_list.add_theme_constant_override("separation", 2)
	scroll.add_child(my_packs_list)
	add_child(my_packs_panel)


## The card sits over the middle and right columns, so the cell list stays usable beside it.
func _build_card_panel() -> void:
	card_panel = PanelContainer.new()
	card_panel.name = "CardPanel"
	card_panel.visible = false
	card_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	card_panel.offset_left = MARGIN_X + LothalTheme.SPACE_4 * 2 + LEFT_W
	card_panel.offset_right = -(MARGIN_X + LothalTheme.SPACE_4)
	card_panel.offset_top = MARGIN_Y + 56
	card_panel.offset_bottom = -(MARGIN_Y + LothalTheme.SPACE_4)
	var panel_box := LothalTheme.plate(Color(0.105, 0.115, 0.14, 1.0))
	panel_box.set_content_margin_all(LothalTheme.SPACE_4)
	card_panel.add_theme_stylebox_override("panel", panel_box)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", LothalTheme.SPACE_2)
	card_panel.add_child(col)
	var close_card := Tpl.link_button("Close ✕")
	close_card.name = "CardClose"
	close_card.size_flags_horizontal = Control.SIZE_SHRINK_END
	close_card.pressed.connect(toggle_card)
	col.add_child(close_card)
	_card_scroll = ScrollContainer.new()
	_card_scroll.name = "CardScroll"
	_card_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_card_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_card_scroll)
	add_child(card_panel)


func toggle_card() -> void:
	card_panel.visible = not card_panel.visible
	my_packs_panel.visible = false
	_card_key = 0
	_refresh_card()


## The shelf or saved record behind a pack that is only typed figures; {} for a pack built from cells.
func _typed_pack_record() -> Dictionary:
	if not design.is_legacy() or part_id == "":
		return {}
	var rec := store.get_record(part_id)
	return rec if not rec.is_empty() else catalog.get_part(part_id)


func _refresh_card() -> void:
	var pack := _typed_pack_record()
	var title := "Cell card" if pack.is_empty() else "Battery card"
	card_button.text = title + (" ▾" if card_panel.visible else " ▸")
	if not card_panel.visible:
		return
	var key := (pack if not pack.is_empty() else design.cell).hash()
	if key == _card_key:
		return
	_card_key = key
	for c in _card_scroll.get_children():
		_card_scroll.remove_child(c)
		c.queue_free()
	var card := BatteryCard.for_pack(pack) if not pack.is_empty() else BatteryCard.for_cell(design.cell)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_scroll.add_child(card)


func _unhandled_key_input(event: InputEvent) -> void:
	if card_panel != null and card_panel.visible and event is InputEventKey and (event as InputEventKey).pressed \
			and (event as InputEventKey).keycode == KEY_ESCAPE:
		if is_inside_tree():
			get_viewport().set_input_as_handled()
		toggle_card()


func _toggle_my_packs() -> void:
	card_panel.visible = false
	_refresh_card()
	my_packs_panel.visible = not my_packs_panel.visible
	if my_packs_panel.visible:
		_fill_my_packs()


func _fill_my_packs() -> void:
	for c in my_packs_list.get_children():
		my_packs_list.remove_child(c)
		c.queue_free()
	var last := ""
	for r in my_packs():
		var kind := String(r["kind"])
		var group := "Shelf packs" if kind == "preset" else "My packs"
		if group != last:
			my_packs_list.add_child(_faint(group.to_upper()))
			last = group
		var b := Button.new()
		b.name = "Pack_" + String(r["id"])
		b.flat = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text = String(r["name"]) + ("   (typed)" if kind == "legacy" else "")
		b.clip_text = true
		var id := String(r["id"])
		b.pressed.connect(func(): open_pack(id))
		if kind == "preset":
			my_packs_list.add_child(b)
			continue
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := HBoxContainer.new()
		row.add_child(b)
		var del := Button.new()
		del.name = "Delete_" + id
		del.flat = true
		del.text = "Sure?" if pending_delete == id else "Delete"
		del.add_theme_color_override("font_color", LothalTheme.DANGER)
		del.pressed.connect(func(): request_delete(id); _fill_my_packs())
		row.add_child(del)
		my_packs_list.add_child(row)


func _toggle_custom() -> void:
	if String(design.cell.get("basis", "")) != "custom":
		set_cell("custom_cell")
	else:
		set_cell(_first_cell_id())


func _first_cell_id() -> String:
	var group := lib.by_chemistry(design.chemistry())
	return String(group[0].get("cell_id", "")) if not group.is_empty() else "cell_lipo_1500"


func _connector_index(family: String) -> int:
	for i in connector_option.item_count:
		if connector_option.get_item_text(i) == family:
			return i
	return -1


func _current_family() -> String:
	return connector_option.get_item_text(connector_option.selected) if connector_option.selected >= 0 else design.connector_family


func _wiring_changed() -> void:
	if length_spin.value < 0.0:
		_refuse(length_spin, design.lead_length_mm, "Lead length cannot be below 0; unchanged.")
		return
	var awg := awg_option.get_selected_id() if awg_option.selected >= 0 else design.lead_awg
	if _current_family() == PackDesign.CUSTOM_PLUG:
		if design.connector_family != PackDesign.CUSTOM_PLUG and design.custom_connector.is_empty():
			# Switching to a custom plug starts from the plug it replaces, as figures to edit.
			var row := design._connector_row()
			var sp: Dictionary = row.get("specs", {})
			design.custom_connector = {"continuous_a": float(sp.get("continuous_a", 0.0)),
				"burst_a": float(sp.get("burst_a", 0.0)),
				"contact_resistance_ohm": float(sp.get("contact_resistance_ohm", 0.0)),
				"mass_g": float(row.get("mass_g", 0.0)), "family": PackDesign.CUSTOM_PLUG, "name": "Custom plug"}
		elif design.connector_family == PackDesign.CUSTOM_PLUG:
			design.custom_connector = _typed_plug()
	set_wiring(_current_family(), awg, SoftRange.typed(length_spin.value))


func _typed_plug() -> Dictionary:
	var amps := SoftRange.typed((plug_spins["PlugAmps"] as SpinBox).value)
	return {"continuous_a": amps, "burst_a": amps,
		"contact_resistance_ohm": SoftRange.typed((plug_spins["PlugMohm"] as SpinBox).value) / 1000.0,
		"mass_g": SoftRange.typed((plug_spins["PlugMass"] as SpinBox).value), "family": PackDesign.CUSTOM_PLUG, "name": "Custom plug"}


func _plug_changed() -> void:
	var t := _typed_plug()
	var kept: Dictionary = design.custom_connector
	for w in [["PlugAmps", float(t["continuous_a"]) > 0.0, float(kept.get("continuous_a", 0.0)), "Plug rating must be above 0; unchanged."],
			["PlugMohm", float(t["contact_resistance_ohm"]) >= 0.0, float(kept.get("contact_resistance_ohm", 0.0)) * 1000.0, "Plug resistance cannot be below 0; unchanged."],
			["PlugMass", float(t["mass_g"]) >= 0.0, float(kept.get("mass_g", 0.0)), "Plug mass cannot be below 0; unchanged."]]:
		# A rating of 0 that was never typed (a blank plug) is left alone.
		var box: SpinBox = plug_spins[w[0]]
		if not bool(w[1]) and SoftRange.typed(box.value) != float(w[2]):
			_refuse(box, float(w[2]), String(w[3]))
			return
	set_custom_plug(float(t["continuous_a"]), float(t["contact_resistance_ohm"]) * 1000.0, float(t["mass_g"]))


func _count_spin(spin_name: String, usual: int, what: String, on_change: Callable) -> SpinBox:
	var sb := SpinBox.new()
	sb.name = spin_name
	sb.min_value = 1
	sb.allow_lesser = true
	sb.step = 1
	SoftRange.soften(sb, float(usual), what)
	sb.value_changed.connect(on_change)
	return sb


## The typed counts follow the model, and the amber note says when the layout is past the usual range.
func _sync_layout_widgets() -> void:
	if series_spin == null:
		return
	series_spin.set_value_no_signal(design.series_count())
	parallel_spin.set_value_no_signal(design.parallel_count())
	SoftRange.refresh(series_spin)
	SoftRange.refresh(parallel_spin)
	layout_note = design.unusual_layout_note()
	_refresh_layout_note()


func _refresh_layout_note() -> void:
	if match_label != null:
		match_label.text = PackCells.match_advice(design.parallel_count())
	if layout_note_label == null:
		return
	layout_note_label.text = layout_note
	layout_note_label.add_theme_color_override("font_color", SoftRange.AMBER if layout_note != "" else LothalTheme.TEXT_MUTED)


func _on_cell_picked(index: int) -> void:
	if _syncing or index < 0 or index >= _cell_ids.size():
		return
	set_cell(String(_cell_ids[index]))


## Puts the widgets where the model is, without echoing back into the setters.
func _sync_widgets() -> void:
	_syncing = true
	DsUi.set_line_text(name_field, design.name)
	name_field.editable = not read_only
	for b in chip_row.get_children():
		(b as Button).button_pressed = chemistry_filter == String((b as Button).text)
	_fill_cell_list()
	custom_button.button_pressed = String(design.cell.get("basis", "")) == "custom"
	_fill_custom_fields()
	var i := _connector_index(design.connector_family)
	if i >= 0:
		connector_option.select(i)
	var gi := awg_option.get_item_index(design.lead_awg)
	if gi >= 0:
		awg_option.select(gi)
	else:
		awg_option.select(-1)
	awg_spin.set_value_no_signal(design.lead_awg)
	_sync_layout_widgets()
	var cc: Dictionary = design.custom_connector
	SoftRange.show_value(plug_spins["PlugAmps"], float(cc.get("continuous_a", 0.0)))
	SoftRange.show_value(plug_spins["PlugMohm"], float(cc.get("contact_resistance_ohm", 0.0)) * 1000.0)
	SoftRange.show_value(plug_spins["PlugMass"], float(cc.get("mass_g", 0.0)))
	SoftRange.show_value(length_spin, design.lead_length_mm)
	SoftRange.show_value(amps_spin, discharge_amps)
	SoftRange.show_value(charge_spin, charge_c)
	_syncing = false


func _fill_cell_list() -> void:
	cell_list.clear()
	_cell_ids = []
	var pool: Array = []
	for chem in CHEMISTRIES:
		if chemistry_filter == "" or chemistry_filter == chem:
			pool.append_array(lib.by_chemistry(chem))
	var current := String(design.cell.get("cell_id", ""))
	var is_custom := String(design.cell.get("basis", "")) == "custom"
	for c in pool:
		var specs: Dictionary = c.get("specs", {})
		cell_list.add_item(String(c.get("name", "")).replace(" (class)", ""))
		_cell_ids.append(String(c.get("cell_id", "")))
		cell_list.set_item_tooltip(cell_list.item_count - 1, "%.0f mAh · %s" % [
			float(specs.get("mah", 0.0)), String(c.get("chemistry", ""))])
		if String(c.get("cell_id", "")) == current and not is_custom:
			cell_list.select(cell_list.item_count - 1)
			cell_list.ensure_current_is_visible()


func _fill_custom_fields() -> void:
	_clear_input_note()
	for c in custom_box.get_children():
		custom_box.remove_child(c)
		c.queue_free()
	_custom_spins.clear()
	if String(design.cell.get("basis", "")) != "custom" or _locked():
		return
	var cs: Dictionary = design.cell.get("specs", {})
	var cyl := String(design.cell.get("form", "pouch")) == "cylindrical"
	for f in CUSTOM_FIELDS:
		var key := String(f[0])
		if cyl and (key == "width_mm" or key == "thickness_mm"):
			continue
		if not cyl and key == "diameter_mm":
			continue
		var sp := SpinBox.new()
		sp.name = "Custom" + _camel(key)
		sp.min_value = 0.0
		sp.allow_lesser = true
		SoftRange.soften(sp, float(f[4]), "This cell figure")
		SoftRange.keep_typed(sp, float(f[5]))
		sp.suffix = String(f[2])
		var shown := float(cs.get(key, 0.0))
		if shown <= 0.0 and key == "full_v":
			shown = BatteryModel.max_cell_v(design.chemistry())
		elif shown <= 0.0 and key == "empty_v":
			shown = BatteryModel.min_cell_v(design.chemistry())
		SoftRange.show_value(sp, shown)
		sp.value_changed.connect(func(v: float): if not _syncing: set_custom_field(key, SoftRange.typed(v)))
		custom_box.add_child(_labelled(String(f[1]), sp))
		_custom_spins[key] = sp
	custom_box.add_child(_faint("Figures you change are yours. The rest are starting values."))
	custom_box.add_child(_faint("Typed volts offset the %s discharge curve (its shape is the nearest built-in chemistry's; pick the chip closest to yours)." % design.chemistry()))


static func _camel(key: String) -> String:
	match key:
		"max_cont_a": return "ContA"
		"max_burst_a": return "BurstA"
		"r_mohm": return "Rmohm"
		"mass_g": return "Mass"
		"mah": return "Mah"
		"length_mm": return "Length"
		"width_mm": return "Width"
		"thickness_mm": return "Thickness"
		"diameter_mm": return "Diameter"
	return key


func _refresh() -> void:
	var f := _figs
	var legacy := design.is_legacy()
	var basis := String(f.get("basis", PackDesign.BASIS))
	_figure_tags = {}
	for key in ["nominal_v", "full_v", "empty_v", "mah", "wh", "mass_g", "dims_mm", "cont_a", "burst_a", "internal_r_ohm"]:
		_figure_tags[key] = basis
	if not legacy or bool((f.get("estimated", {}) as Dictionary).get("mass_g", false)):
		_figure_tags["mass_g"] = "estimate"
	var dims: Vector3 = f.get("dims_mm", Vector3.ZERO)
	var guessed: Dictionary = f.get("estimated", {})
	var est := func(key: String) -> String: return " (est.)" if bool(guessed.get(key, false)) else ""
	(_figure_values["voltage"] as Label).text = "%.1f V   (%.1f – %.1f)%s" % [
		float(f.get("nominal_v", 0.0)), float(f.get("empty_v", 0.0)), float(f.get("full_v", 0.0)), est.call("nominal_v")]
	(_figure_values["capacity"] as Label).text = "%.0f mAh%s   ·   %.1f Wh%s" % [float(f.get("mah", 0.0)), est.call("mah"),
		float(f.get("wh", 0.0)), est.call("wh")]
	(_figure_values["mass_g"] as Label).text = "%.0f g" % float(f.get("mass_g", 0.0))
	(_figure_values["size"] as Label).text = "%.0f × %.0f × %.0f mm" % [dims.x, dims.y, dims.z]
	(_figure_values["current"] as Label).text = "%.0f A steady%s   ·   %.0f A burst%s" % [float(f.get("cont_a", 0.0)), est.call("cont_a"),
		float(f.get("burst_a", 0.0)), est.call("burst_a")]
	(_figure_values["resistance"] as Label).text = "%.0f mΩ%s" % [float(f.get("internal_r_ohm", 0.0)) * 1000.0,
		est.call("internal_r_ohm")]
	# The basis is in the header; a row repeats it only where it differs: the mass allowance.
	for key in FIGURE_ROWS:
		(_figure_values[key + "_tag"] as Label).text = ""
	(_figure_values["mass_g_tag"] as Label).text = String(_figure_tags["mass_g"]) if _figure_tags["mass_g"] == "estimate" else ""
	# The size is marked the way the mass beside it is.
	(_figure_values["size_tag"] as Label).text = "estimate" if bool(guessed.get("dims_mm", false)) else ""
	figures_header.text = "Pack figures   ·   %s" % ("as listed on the shelf" if read_only else basis)

	series_label.text = _layout_text().split("S")[0] + "S"
	parallel_label.text = "1P" if legacy else "%dP" % design.parallel
	var locked := _locked()
	for n in ["SeriesMinus", "SeriesPlus", "ParallelMinus", "ParallelPlus"]:
		var btn := find_child(n, true, false) as Button
		if btn != null:
			btn.disabled = locked
	custom_button.disabled = locked
	cell_list.mouse_filter = Control.MOUSE_FILTER_IGNORE if locked else Control.MOUSE_FILTER_STOP
	cell_list.modulate = Color(1, 1, 1, 0.45 if locked else 1.0)
	connector_option.disabled = locked
	awg_option.disabled = locked
	length_spin.editable = not locked
	for b in chip_row.get_children():
		(b as Button).disabled = locked

	summary_label.text = "%s   ·   %.1f V%s   ·   %.0f mAh%s" % [
		_layout_text(), float(f.get("nominal_v", 0.0)), est.call("nominal_v"), float(f.get("mah", 0.0)), est.call("mah")]
	pack_view.show_record(design.to_record())

	badge_label.visible = locked
	badge_label.text = ("shelf pack (typed figures)" if read_only else PackDesign.LEGACY_BASIS) if locked else ""
	rebuild_button.visible = is_legacy_open()
	start_from_button.visible = read_only
	save_button.disabled = read_only
	save_as_button.disabled = read_only

	tab_discharge.button_pressed = tab == "discharge"
	tab_recharge.button_pressed = tab == "recharge"
	discharge_row.visible = tab == "discharge"
	recharge_row.visible = tab == "recharge"
	charge_line.visible = tab == "recharge"
	charge_bar.visible = tab == "recharge"
	charge_line.text = charge_line_text()
	charge_bar.value = _charge_shown() * 100.0
	steady_button.button_pressed = discharge_mode == "constant"
	drone_button.button_pressed = discharge_mode == "this_drone"
	drone_button.disabled = _load_build() == null
	_sync_motor_picker()
	# A motor's worked-out current is shown to one decimal; a typed one exactly.
	SoftRange.show_value(amps_spin, _discharge_current() if discharge_mode == "constant" else snappedf(_discharge_current(), 0.1))
	amps_spin.editable = discharge_mode == "constant"
	_refresh_bench()
	_refresh_card()
	warning_label.text = "\n".join(_warns)
	warning_label.visible = not _warns.is_empty()
	test_note.visible = _test_drained and tab == "discharge"
	test_note.text = "This test used the pack's charge" if test_note.visible else ""


## This drone's motors (when there is a drone), then the shelf motors, then the builder's saved ones.
func _fill_motor_picker() -> void:
	motor_option.clear()
	if build != null:
		motor_option.add_item("This drone's motors")
		motor_option.set_item_metadata(0, "")
	for custom in [false, true]:
		for rec in catalog.list_category("motor"):
			var id := String(rec.get("part_id", ""))
			if PartsCatalog.is_custom(id) != custom:
				continue
			motor_option.add_item(String(rec.get("name", id)))
			motor_option.set_item_metadata(motor_option.item_count - 1, id)
	_sync_motor_picker()


func _sync_motor_picker() -> void:
	for i in motor_option.item_count:
		if String(motor_option.get_item_metadata(i)) == motor_id:
			motor_option.select(i)
			return
	motor_option.select(-1)


func _layout_text() -> String:
	if design.is_legacy():
		return "%dS" % int(design.legacy_specs.get("cells", design.series))
	return "%dS%dP" % [design.series, design.parallel]


## " (est.)" when any figure a bench run rests on is an estimate.
func _bench_mark(keys: Array) -> String:
	var guessed: Dictionary = _figs.get("estimated", {})
	return " (est.)" if keys.any(func(k: String) -> bool: return bool(guessed.get(k, false))) else ""


func _refresh_bench() -> void:
	if tab == "discharge":
		var t: PackedFloat64Array = _run.get("t", PackedFloat64Array())
		var vaxis := PackBench.voltage_axis(design)
		var taxis := PackBench.temp_axis(design, _run)
		result_label.text = "Runs %s to empty   ·   %.1f Wh   ·   sags %.1f V   ·   %.2f V/cell loaded" % [
			_duration(float(_run.get("run_time_s", 0.0))), float(_run.get("wh_delivered", 0.0)),
			float(_run.get("peak_sag_v", 0.0)), float(_run.get("cell_v_load", 0.0))] + _bench_mark(["nominal_v", "mah", "internal_r_ohm"])
		var mah := maxf(float(_figs.get("mah", 1.0)), 1.0)
		charts.set_charts([
			{"title": "Pack voltage", "x": t, "y": _run.get("v_live", PackedFloat64Array()),
				"y_min": vaxis.x, "y_max": vaxis.y, "unit": " V", "color": DesignSpace.SELECT_INK},
			{"title": "Cell temperature", "x": t, "y": _run.get("cell_temp_c", PackedFloat64Array()),
				"y_min": taxis.x, "y_max": taxis.y, "unit": " °C",
				"color": DesignSpace.SELECT_INK},
			{"title": "Capacity used", "x": t, "y": _run.get("used_mah", PackedFloat64Array()),
				"y_min": 0.0, "y_max": mah, "unit": " mAh", "color": LothalTheme.TEXT_MUTED,
				"red_above": mah * (1.0 - PackCharts.KNEE_LEFT), "total": mah},
		])
	else:
		var rt: PackedFloat64Array = _recharge.get("t", PackedFloat64Array())
		var from_empty := (charge.used_mah(part_id) if part_id != "" else 0.0) <= 0.0
		var full_s := float(_recharge.get("time_to_full_s", 0.0))
		if _recharge_pending:
			result_label.text = "Charging…"
		elif rt.size() == 0:
			result_label.text = "Already full."
		else:
			result_label.text = "%s in %s at %.1fC" % ["Empty to full" if from_empty else "Full", _duration(full_s), charge_c] + _bench_mark(["mah", "internal_r_ohm"])
		var vaxis2 := PackBench.voltage_axis(design)
		var imax := maxf(charge_c * float(_figs.get("mah", 1000.0)) / 1000.0, 0.1)
		charts.set_charts([
			{"title": "Pack voltage", "x": rt, "y": _recharge.get("v", PackedFloat64Array()),
				"y_min": vaxis2.x, "y_max": vaxis2.y, "unit": " V", "color": DesignSpace.SELECT_INK},
			{"title": "Charge current", "x": rt, "y": _recharge.get("i", PackedFloat64Array()),
				"y_min": 0.0, "y_max": imax, "unit": " A", "color": DesignSpace.SELECT_INK},
		])


static func _duration(s: float) -> String:
	if s >= 5400.0:
		return "%.1f h" % (s / 3600.0)
	if s >= 90.0:
		return "%.0f min" % (s / 60.0)
	return "%.0f s" % s
