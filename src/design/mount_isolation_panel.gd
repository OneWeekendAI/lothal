class_name MountIsolationPanel
extends VBoxContainer
## Soft mounts in the Vibration tab (frame work item 11): choose a mount for the flight controller and one for the camera from the
## sourced list (MountIsolation), or the hard mount, and see before/after: the transmissibility over the throttle range (MountChart)
## and the vibration map's crossings, each with the hard mount's 0 dB beside the mount's figure. Parts without sourced data are in
## the list, greyed and unpickable, and named again below with the reason. The choice is saved with the design (DesignSession.mount_choice: the project file and the design file); a file without it opens hard.

const CHART_H := 170
const PLACES := [MountIsolation.PLACE_FC, MountIsolation.PLACE_CAMERA]
const PLACE_LABEL := {MountIsolation.PLACE_FC: "Flight controller", MountIsolation.PLACE_CAMERA: "Camera"}

var build: Build
## The session the choice is saved in (the Vibration tab binds it); null keeps the choice in the panel only.
var session: DesignSession
var map: Dictionary = {}
var _chosen := {MountIsolation.PLACE_FC: MountIsolation.HARD, MountIsolation.PLACE_CAMERA: MountIsolation.HARD}
var pickers := {}
var boxes := {}
var charts := {}
var results := {}
var greys_box: VBoxContainer


func _init() -> void:
	name = "SoftMounts"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	add_child(Tpl.text("Soft mounts", LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MAIN))
	var intro := _label("Choose rubber grommets under the flight controller or the camera. Before is the hard mount (0 dB, everything passes); after is what the grommets pass on, from the maker's spring rate and the rubber's damping. Only parts with both sourced are offered.", LothalTheme.TEXT_MUTED, "Intro", LothalTheme.FONT_SIZE_SMALL)
	add_child(intro)
	for place in PLACES:
		var row := HBoxContainer.new()
		row.name = "Row_%s" % place
		row.add_theme_constant_override("separation", LothalTheme.SPACE_2)
		row.add_child(Tpl.text(str(PLACE_LABEL[place]), LothalTheme.FONT_SIZE_BODY, LothalTheme.TEXT_MUTED))
		var ob := OptionButton.new()
		ob.name = "Pick_%s" % place
		_fill(ob)
		ob.item_selected.connect(func(i: int) -> void: choose(place, str(ob.get_item_metadata(i))))
		row.add_child(ob)
		add_child(row)
		pickers[place] = ob
		var chart := MountChart.new()
		chart.name = "Chart_%s" % place
		chart.custom_minimum_size = Vector2(320, CHART_H)
		chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		add_child(chart)
		charts[place] = chart
		var box := VBoxContainer.new()
		box.name = "Result_%s" % place
		box.add_theme_constant_override("separation", 2)
		add_child(box)
		boxes[place] = box
	greys_box = VBoxContainer.new()
	greys_box.name = "NotSourced"
	greys_box.add_theme_constant_override("separation", 2)
	add_child(greys_box)
	for e in MountIsolation.catalogue():
		if not bool(e["offered"]):
			greys_box.add_child(_label("%s: not sourced, %s." % [e["name"], e.get("why_not", "")], LothalTheme.TEXT_FAINT, "Grey_%s" % str(e["id"]).replace("_", "")))
	greys_box.add_child(_label(MountIsolation.LEFT_OUT, LothalTheme.TEXT_FAINT, "LeftOut", LothalTheme.FONT_SIZE_SMALL))


func _fill(ob: OptionButton) -> void:
	ob.add_item("Hard mount")
	ob.set_item_metadata(0, MountIsolation.HARD)
	for e in MountIsolation.catalogue():
		var i := ob.item_count
		ob.add_item(str(e["name"]) + ("" if bool(e["offered"]) else " (not sourced)"))
		ob.set_item_metadata(i, str(e["id"]))
		ob.set_item_disabled(i, not bool(e["offered"]))


## The ids in a place's list, in order.
func item_ids(place: String) -> Array:
	var ob: OptionButton = pickers[place]
	var out: Array = []
	for i in ob.item_count:
		out.append(str(ob.get_item_metadata(i)))
	return out


func disabled_ids(place: String) -> Array:
	var ob: OptionButton = pickers[place]
	var out: Array = []
	for i in ob.item_count:
		if ob.is_item_disabled(i):
			out.append(str(ob.get_item_metadata(i)))
	return out


func chosen(place: String) -> String:
	return str(_chosen[place])


## Pick a mount (the OptionButton's handler calls this; tests call it directly). A not-sourced part is refused.
func choose(place: String, mount_id: String) -> void:
	if mount_id != MountIsolation.HARD and not bool(MountIsolation.by_id(mount_id).get("offered", false)):
		_select(place)
		return
	_chosen[place] = mount_id
	if session != null:
		session.set_mount_choice(place, mount_id)
	_select(place)
	_show(place)


func _select(place: String) -> void:
	var ob: OptionButton = pickers[place]
	var ids := item_ids(place)
	var i := ids.find(chosen(place))
	if i >= 0 and ob.selected != i:
		ob.select(i)


func set_build(p_build: Build, p_map: Dictionary) -> void:
	build = p_build
	map = p_map
	for place in PLACES:
		if session != null:
			_chosen[place] = session.mount_choice(place)
			_select(place)
		_show(place)


func _show(place: String) -> void:
	var box: VBoxContainer = boxes[place]
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	if build == null:
		return
	var a := MountIsolation.against_map(build, map, place, chosen(place))
	results[place] = a
	var f: Dictionary = a["fit"]
	var peak := NAN
	if not bool(f["hard"]) and bool(f["known"]):
		peak = MountIsolation.db(MountIsolation.transmissibility(1.0, float(f["zeta"])))
	(charts[place] as MountChart).set_lines(a["lines"], float(map.get("hover_throttle", 0.0)), peak)
	var sup: Dictionary = f["supported"]
	if bool(f["hard"]):
		box.add_child(_label("Hard mount: T = 1 (0 dB) at every frequency; the frame's vibration reaches the %s unchanged." % sup["what"], LothalTheme.TEXT_MUTED, "Head"))
		(charts[place] as MountChart).visible = not (a["lines"] as Array).is_empty()
		return
	if not bool(f["known"]):
		box.add_child(_label("%s: not computed, %s." % [f["name"], f["reason"]], LothalTheme.TEXT_FAINT, "Head"))
		return
	box.add_child(_label("%s on %d x %s, %s: spring rate %.1f N/mm each (%s), natural frequency %s Hz (%s), damping ratio %.3f (%s). %s at hover blade pass (%s Hz): %s, %s (%s)." % [
		PLACE_LABEL[place], int(f["count"]), f["name"], f["direction"], float(f["k_each"]) * 1.0e-3, _tag_text(f["stiffness_tag"], f["stiffness_note"]),
		VibrationChart.hz_text(float(f["f_n"])), f["fn_tag"], float(f["zeta"]), _tag_text(f["damping_tag"], f["damping_note"]),
		"T %.3f" % float(a["hover_bp"].get("t", 0.0)), VibrationChart.hz_text(float(a["hover_bp"].get("hz", 0.0))),
		_db_text(float(a["hover_bp"].get("db", 0.0))), a["hover_bp"].get("verdict", ""), a["hover_bp"].get("tag", f["t_tag"])], LothalTheme.TEXT_MAIN, "Head"))
	var what := str(sup.get("name", sup["what"]))
	if place == MountIsolation.PLACE_CAMERA:
		what += ", " + MountIsolation.CAMERA_MASS_NOTE
	box.add_child(_label("Supported: %s, %.1f g (%s). Spring rate (%s). %s" % [what, float(sup["mass_g"]), sup["tag"],
		_tag_text(f["stiffness_tag"], f["stiffness_note"]), f.get("formula", "")], LothalTheme.TEXT_MUTED, "Figures", LothalTheme.FONT_SIZE_SMALL))
	var warns: Array = a["warnings"]
	for i in warns.size():
		box.add_child(_label(str(warns[i]), LothalTheme.WARNING, "Warn%d" % i, LothalTheme.FONT_SIZE_SMALL))
	var crs: Array = a["crossings"]
	for i in crs.size():
		var c: Dictionary = crs[i]
		var t := str(c["text"])
		box.add_child(_label("%s (%s Hz): hard 0 dB, now %s, %s (%s)." % [t.substr(0, 1).to_upper() + t.substr(1), VibrationChart.hz_text(float(c["hz"])),
			_db_text(float(c["after_db"])), c["verdict"], c.get("tag", f["t_tag"])], LothalTheme.SUCCESS if str(c["verdict"]) == "isolates" else LothalTheme.DANGER, "Crossing%d" % i))
	box.add_child(_label("Spring rate: %s. Damping: %s. Model: %s." % [f["stiffness_source"], f["damping_source"], MountIsolation.SRC_MODEL],
		LothalTheme.TEXT_FAINT, "Sources", LothalTheme.FONT_SIZE_SMALL))


## "estimate: why" or the bare tag.
static func _tag_text(tag: Variant, note: Variant) -> String:
	return str(tag) if str(note) == "" else "%s; %s" % [tag, note]


static func _db_text(d: float) -> String:
	if not is_finite(d):
		return "unbounded"
	return "%+.1f dB" % d


func _label(s: String, ink: Color, node_name: String, font_size := LothalTheme.FONT_SIZE_BODY) -> Label:
	var l := Tpl.text(s, font_size, ink)
	l.name = node_name
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(80, 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## Every text the panel shows, for the tests.
func shown_texts() -> Array:
	var out: Array = []
	for n in find_children("*", "Label", true, false):
		out.append((n as Label).text)
	return out
