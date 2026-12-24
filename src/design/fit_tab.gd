class_name FitTab
extends Control
## The panels that read and write the design's ASSEMBLY (shims, pad, mount, battery offset, camera
## uptilt) or report what the electronics weigh, as tabs of a Part sheet:
##   frame sheet "fit": the Fit panel (mount, battery offset, shims, reset; `AssemblyPanel`)
##   camera sheet "uptilt": the camera's uptilt and what it does to the picture (`CameraPanel`)
##   camera / vtx sheets "payload": what the video payload costs (`ElectronicsDetails`)
##   receiver / antenna sheets "link": what the receiver and its extras cost (`LinkDetails`)
##
## The old panels are unchanged. Assembly decisions live in the session (`DesignSession.set_tweaks`:
## undo, the design file, and the built aircraft carries them), not in the shared tweaks file. The
## panel edits a working copy; every edit hands the copy to the session, and any change the session
## makes (an undo, a swap) re-reads it.

const KINDS := ["fit", "uptilt", "payload", "link"]

var ds: DesignSpace
var kind := ""
var panel: Control
var tweaks: AssemblyTweaks
var _view_box: VBoxContainer
var _pack_view: PackView
var spots_button: Button


func _init(p_ds: DesignSpace, p_kind: String) -> void:
	ds = p_ds
	kind = p_kind
	name = "FitTab_" + kind
	set_anchors_preset(Control.PRESET_FULL_RECT)
	tweaks = AssemblyTweaks.from_dict(ds.session.tweaks.to_dict())
	panel = _make_panel()
	if panel == null:
		return
	if kind == "fit":
		# The fit beside its own live picture: the pack on the frame in plan and elevation, redrawn on every change, from the
		# width where the page has room for two columns.
		var row := HBoxContainer.new()
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.add_theme_constant_override("separation", LothalTheme.SPACE_6)
		add_child(row)
		var host := ConfigTab.host(panel)
		host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var left := VBoxContainer.new()
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		host.size_flags_vertical = Control.SIZE_EXPAND_FILL
		left.add_child(host)
		spots_button = Button.new()
		spots_button.name = "ShowSpots"
		spots_button.text = "Show blocked spots in 3D"
		spots_button.tooltip_text = "Marks every blocked, close and not-calculable spot on the 3D frame, with a list that takes the camera to each."
		spots_button.pressed.connect(func() -> void: ds.show_fit_spots_from_sheet())
		left.add_child(spots_button)
		row.add_child(left)
		_view_box = VBoxContainer.new()
		_view_box.name = "FitView"
		_view_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_view_box.visible = false
		_view_box.add_child(SectionHeading.new("Pack on the frame", "Redrawn as you change the mount, shims and offset.", false))
		_pack_view = PackView.new()
		_pack_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_pack_view.custom_minimum_size = Vector2(0, 360)
		_view_box.add_child(_pack_view)
		row.add_child(_view_box)
	else:
		add_child(ConfigTab.host(panel))
	ds.session.changed.connect(_on_session_changed)
	tree_exiting.connect(func():
		if ds.session.changed.is_connected(_on_session_changed):
			ds.session.changed.disconnect(_on_session_changed))
	refresh()


func _make_panel() -> Control:
	match kind:
		"fit":
			var a := AssemblyPanel.new(tweaks)
			a.tweaks_changed.connect(_on_tweaks_changed)
			return a
		"uptilt":
			var c := CameraPanel.new()
			c.tilt_edited.connect(func(degrees: float):
				tweaks.set_mm(AssemblyTweaks.CAMERA_TILT, degrees)
				_on_tweaks_changed())
			return c
		"payload":
			return ElectronicsDetails.new()
		"link":
			return LinkDetails.new()
	return null


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _view_box != null:
		_view_box.visible = ArmsDetails.two_columns_for(size.x)


## True while the live view of the fit is showing beside the form.
func view_shown() -> bool:
	return _view_box != null and _view_box.visible


## The panel changed the working copy: the design takes it (one undo step).
func _on_tweaks_changed() -> void:
	Ops.run("set_tweaks", ds.op_ctx(), {"tweaks": tweaks.to_dict()})


func _on_session_changed() -> void:
	if tweaks.to_dict() != ds.session.tweaks.to_dict():
		tweaks.reset()
		var fresh := ds.session.tweaks.to_dict()
		# The panel holds `tweaks` itself, so the values go in by key, not by replacing the object.
		for key in fresh:
			if AssemblyTweaks.CHOICE_KEYS.has(key):
				tweaks.set_choice(key, String(fresh[key]))
			else:
				tweaks.set_mm(key, float(fresh[key]))
	refresh()


## Re-reads the design and repaints the panel.
func refresh() -> void:
	var build := ds.session.build(ds._catalog)
	if build == null or panel == null:
		return
	match kind:
		"fit":
			(panel as AssemblyPanel).render(build, null)
			if _pack_view != null:
				_pack_view.show_pack(build, ds.session.frame_document())
		"uptilt":
			(panel as CameraPanel).render(build, tweaks, null)
		"payload":
			(panel as ElectronicsDetails).render_components(build)
		"link":
			(panel as LinkDetails).render_components(build)
