class_name TestLimitsB5
extends RefCounted
## LIMITS_AUDIT batch 5, parts A and C (policy: any part, any value; warn, never clamp). The heavy-lift catalogue
## additions load, resolve on a Heavy Lift X4 and X8 and give finite physics; the slider-only controls (camera tilt,
## assembly rows, print clearance and plate spacing, payload fore-aft) take a typed value past their usual range, keep
## it, and go amber. Part B (the creators) is in TestLimitsB5Creators. Each check fails on main.

const NEW_ESCS := ["esc_hw_h200a_14s_4x", "esc_hw_h200a_14s_8x", "esc_hw_h200a_24s_4x", "esc_hw_h200a_24s_8x"]
const NEW_PROPS := ["prop_tmotor_g30x105", "prop_tmotor_g32x11", "prop_tmotor_hepl_36x12"]
const NEW_FC := "fc_heavy_pixhawk_6x"
const NEW_GPS := "gps_here4_rtk"


static func _t(name: String, ok: bool, detail := "") -> TestResult:
	return TestResult.new(name, ok, detail)


static func _finite(v: Variant) -> bool:
	return typeof(v) == TYPE_FLOAT and is_finite(float(v))


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	await tree.process_frame
	out.append_array(_catalogue())
	out.append_array(await _controls(tree))
	return out


static func _json_part(file: String, id: String) -> Dictionary:
	var doc := JsonStore.read_document("res://data/parts/%s.json" % file)
	for p in doc.get("parts", []):
		if String(p.get("part_id", "")) == id:
			return p
	return {}


static func _catalogue() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var cases := []
	for id in NEW_ESCS:
		cases.append(["esc", "escs", id])
	for id in NEW_PROPS:
		cases.append(["propeller", "propellers", id])
	cases.append(["flight_controller", "flight_controllers", NEW_FC])
	cases.append(["gps", "gps", NEW_GPS])
	for c in cases:
		var raw := _json_part(c[1], c[2])
		var src := String(raw.get("source", ""))
		out.append(_t("%s is in the data file with a mass and a source naming PUBLISHED or ESTIMATED" % c[2],
			not raw.is_empty() and float(raw.get("mass_g", 0.0)) > 0.0 and (src.contains("PUBLISHED") or src.contains("ESTIMATED")) and src.contains("http"), src.left(40)))
		out.append(_t("%s loads in the catalogue" % c[2], not catalog.get_part(c[2]).is_empty(), ""))
	# Ratings the sources print, written here from the manufacturer pages (not read back from the file under test).
	var esc14: Dictionary = _json_part("escs", "esc_hw_h200a_14s_8x")
	out.append(_t("H200A 14S x8: 100 A continuous, 200 A burst, 8 channels, 8 x 270 g", float(esc14["specs"]["continuous_a"]) == 100.0
		and float(esc14["specs"]["burst_a"]) == 200.0 and int(esc14["specs"]["channels"]) == 8 and is_equal_approx(float(esc14["mass_g"]), 2160.0), str(esc14.get("specs"))))
	var esc24: Dictionary = _json_part("escs", "esc_hw_h200a_24s_4x")
	out.append(_t("H200A 24S x4: 85 A continuous, 4 x 420 g", float(esc24["specs"]["continuous_a"]) == 85.0 and is_equal_approx(float(esc24["mass_g"]), 1680.0), ""))
	out.append(_t("T-Motor 36x12 is 36 in by 12 in", is_equal_approx(float(_json_part("propellers", "prop_tmotor_hepl_36x12")["specs"]["diameter_inches"]), 36.0), ""))
	for klass in ["heavy_lift_x4", "heavy_lift_x8"]:
		var n_motors := 4 if klass == "heavy_lift_x4" else 8
		for esc_id in NEW_ESCS:
			if not esc_id.ends_with("%dx" % n_motors):
				continue
			for prop_id in NEW_PROPS:
				var s := DesignSession.default_for_class(klass)
				var ok := true
				for pair in [["esc", esc_id], ["propeller", prop_id], ["flight_controller", NEW_FC], ["gps", NEW_GPS]]:
					ok = bool(s.swap(catalog, pair[0], pair[1]).get("ok", false)) and ok
				var b := s.build(catalog)
				var vals: Array = []
				if b != null:
					vals = [b.all_up_weight_g(), b.thrust_to_weight(), b.max_total_thrust_n(), b.hover_throttle(), b.k_t, b.flight_time_min()]
				var fin := b != null
				for v in vals:
					fin = fin and _finite(v)
				out.append(_t("%s with %s and %s, the 6X and the Here4: swaps resolve, physics finite" % [klass, esc_id, prop_id], ok and fin, str(vals)))
				if b != null:
					var id_in: bool = String(b.esc.get("part_id", "")) == esc_id and String(b.propeller.get("part_id", "")) == prop_id
					out.append(_t("%s: the build holds the parts that were chosen (%s)" % [klass, prop_id], id_in, ""))
	return out


static func _controls(tree: SceneTree) -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var build := DesignSession.default_for_class("five_inch").build(catalog)
	# Assembly rows: a typed value past the usual top is kept, drives value_mm and is flagged.
	var tw := AssemblyTweaks.new()
	var panel := AssemblyPanel.new(tw)
	tree.root.add_child(panel)
	panel.render(build)
	var usual_max: float = AssemblyTweaks.limits(build)[AssemblyTweaks.MAST_HEIGHT]["max"]
	var typed: DsStepper = panel._typed[AssemblyTweaks.MAST_HEIGHT]
	typed.edit.text_submitted.emit("900")
	panel.render(build)
	out.append(_t("assembly: a 900 mm mast typed past the usual %.0f mm is kept" % usual_max, is_equal_approx(tw.value_mm(AssemblyTweaks.MAST_HEIGHT, build), 900.0), str(tw.value_mm(AssemblyTweaks.MAST_HEIGHT, build))))
	out.append(_t("assembly: it is flagged past the usual range, the typed box turns amber",
		tw.past_usual(AssemblyTweaks.MAST_HEIGHT, build) and typed.is_unusual() and tw.usual_note(AssemblyTweaks.MAST_HEIGHT, build) != "", ""))
	typed.edit.text_submitted.emit("-30")
	out.append(_t("assembly: the floor holds (a negative mast is 0)", tw.value_mm(AssemblyTweaks.MAST_HEIGHT, build) == 0.0, ""))
	var travel := AssemblyTweaks.battery_travel_mm(build)
	tw.set_mm(AssemblyTweaks.BATTERY_OFFSET, -(travel + 40.0))
	out.append(_t("assembly: a battery slid 40 mm past the travel the other way is kept", is_equal_approx(tw.value_mm(AssemblyTweaks.BATTERY_OFFSET, build), -(travel + 40.0)), ""))
	panel.queue_free()
	# Camera tilt: any angle.
	var cam := CameraPanel.new()
	tree.root.add_child(cam)
	var ctw := AssemblyTweaks.new()
	var got: Array = []
	cam.tilt_edited.connect(func(d: float) -> void: got.append(d))
	cam.render(build, ctw)
	cam._typed.edit.text_submitted.emit("85")
	ctw.set_mm(AssemblyTweaks.CAMERA_TILT, 85.0)
	cam.render(build, ctw)
	out.append(_t("camera: a typed 85 degrees reaches the tilt signal", got.size() > 0 and is_equal_approx(float(got[-1]), 85.0), str(got)))
	out.append(_t("camera: 85 degrees is kept in force and amber (usual 0-60)", is_equal_approx(ctw.value_mm(AssemblyTweaks.CAMERA_TILT, build), 85.0) and cam._typed.is_unusual(), ""))
	ctw.set_mm(AssemblyTweaks.CAMERA_TILT, -10.0)
	out.append(_t("camera: a downtilt of -10 is kept", is_equal_approx(ctw.value_mm(AssemblyTweaks.CAMERA_TILT, build), -10.0), ""))
	cam.queue_free()
	# Print: clearance and plate spacing past the usual top.
	var pr := {}
	PrintSettings.set_clearance_mm(pr, 1.5)
	out.append(_t("print: a 1.5 mm clearance is kept (usual top 0.6)", is_equal_approx(PrintSettings.clearance_mm(pr), 1.5), ""))
	CameraMount.set_value(pr, CameraMount.PLATE_SPACING, 80.0)
	out.append(_t("print: an 80 mm plate spacing is kept (usual top 45)", is_equal_approx(float(CameraMount.settings(pr)[CameraMount.PLATE_SPACING]), 80.0), ""))
	out.append(_t("print: the floors hold", PrintSettings.clearance_mm({"fit_clearance_mm": -1.0}) == 0.0, ""))
	var pp := PrintPanel.new()
	tree.root.add_child(pp)
	var emitted: Array = []
	pp.clearance_edited.connect(func(mm: float) -> void: emitted.append(mm))
	pp.render(build, pr)
	pp._typed.edit.text_submitted.emit("1.8")
	out.append(_t("print: the typed clearance box reaches clearance_edited past the slider top", emitted.size() > 0 and is_equal_approx(float(emitted[-1]), 1.8) and pp._typed.is_unusual(), str(emitted)))
	pp.queue_free()
	# Payload fore-aft: a typed figure past the frame's span is kept and applied.
	var ds := DesignSpace.new(DesignSession.default_for_class("heavy_lift_x4"), catalog)
	ds.size = Vector2(1280, 720)
	tree.root.add_child(ds)
	await tree.process_frame
	ds.session.set_payload({"kind": "payload_custom"})
	var pl := PayloadPanel.new(ds)
	tree.root.add_child(pl)
	pl.refresh()
	var b := ds.session.build(catalog)
	var lim_mm := b.payload_fore_limit_m() * 1000.0
	var ask := lim_mm + 700.0
	pl.fore_edit.text_submitted.emit(str(ask))
	b = ds.session.build(catalog)
	out.append(_t("payload: a typed fore-aft %.0f mm (frame span %.0f) is saved on the design" % [ask, lim_mm], is_equal_approx(float(ds.session.payload().get("fore_mm", 0.0)), roundf(ask)), str(ds.session.payload())))
	out.append(_t("payload: the build seats it %.0f mm forward, past the span" % ask, is_equal_approx(b.payload_fore_m() * 1000.0, roundf(ask)), str(b.payload_fore_m())))
	pl.refresh()
	out.append(_t("payload: the box is amber with a note", pl.fore_edit.tooltip_text != "" and pl.fore_edit.has_theme_color_override("font_color"), ""))
	var fin := _finite(b.thrust_to_weight()) and _finite(b.hover_throttle()) and _finite(b.all_up_weight_g())
	out.append(_t("payload: physics stay finite with the overhang", fin, ""))
	pl.queue_free()
	ds.queue_free()
	out.append_array(await _panel_reach(tree, catalog))
	return out


## The right-hand panel at 1280x720 (Heavy Lift X4, Custom payload): every control reachable by scrolling, and the fore-aft
## position is ONE control (slider + typed value), not a slider with a stepper under it.
static func _panel_reach(tree: SceneTree, catalog: PartsCatalog) -> Array:
	var out: Array = []
	var ds := DesignSpace.new(DesignSession.default_for_class("heavy_lift_x4"), catalog)
	# The headless root is far bigger than a window: pin the room to a real 1280x720.
	ds.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tree.root.add_child(ds)
	ds.size = Vector2(1280, 720)
	await tree.process_frame
	ds.session.set_payload({"kind": "payload_custom"})
	await tree.process_frame
	await tree.process_frame
	var pp := ds.payload_panel
	var scroll := ds.get("panel_scroll") as ScrollContainer
	var win := Rect2(Vector2.ZERO, Vector2(1280, 720))
	var ctrls: Array = [pp.kind_option, pp.mass_stepper.edit, pp.fore_slider.slider]
	ctrls.append_array(pp.dim_fields)
	var typed: Control = pp.get("fore_edit")
	if typed != null:
		ctrls.append(typed)
	var unreachable: Array = []
	for c: Control in ctrls:
		if scroll != null:
			scroll.ensure_control_visible(c)
			await tree.process_frame
		var r := c.get_global_rect()
		if not (c.is_visible_in_tree() and win.encloses(r) and r.size.y > 0.0):
			unreachable.append("%s %s" % [c.name, str(r)])
	out.append(_t("panel: at 1280x720 every payload control is within the window after scrolling to it", unreachable.is_empty() and scroll != null, str(unreachable)))
	var bottom := ds.panel.get_global_rect().end.y
	out.append(_t("panel: the readouts column ends inside the window", ds.size == Vector2(1280, 720) and bottom <= 720.0 - DesignSpace.PANEL_EDGE + 0.5, "bottom %s, panel %s" % [bottom, ds.panel.get_global_rect()]))
	var fore_count := 0
	for n in pp.find_children("*", "", true, false):
		var nm := String(n.name).to_lower()
		if n is DsStepper and nm.contains("fore"):
			fore_count += 1
		elif n is HSlider and (n.get_parent() == pp.fore_slider):
			fore_count += 1
	# one slider + the one typed field; no stepper
	var steppers := pp.find_children("*", "DsStepper", true, false).size()
	out.append(_t("panel: fore-aft is one control (a slider and its typed value, no second stepper)", fore_count == 1 and steppers == 1 and typed != null, "fore=%d steppers=%d" % [fore_count, steppers]))
	if typed != null:
		typed.text_submitted.emit("1500")
		out.append(_t("panel: the one fore-aft field accepts 1500 mm", is_equal_approx(float(ds.session.payload().get("fore_mm", 0.0)), 1500.0), str(ds.session.payload())))
	else:
		out.append(_t("panel: the one fore-aft field accepts 1500 mm", false, "no field"))
	ds.queue_free()
	return out
