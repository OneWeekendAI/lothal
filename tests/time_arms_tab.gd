extends SceneTree
## Dev tool: times the Arms tab's work for a class (build page, then a case change), median of 15, in ms.
##   godot --headless --path . --script res://tests/time_arms_tab.gd -- five_inch
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var class_id: String = args[0] if args.size() > 0 else "five_inch"
	var catalog := PartsCatalog.load_default()
	var b := DesignSession.default_for_class(class_id).build(catalog)
	var page: Array = []
	var change: Array = []
	for i in 15:
		PushCases.forget()
		var t0 := Time.get_ticks_usec()
		var panel := ArmsDetails.new()
		panel.render(AirframeDocument.from_catalog_frame(b.frame))
		panel.render_tube(b.frame, b)
		var view := panel.push_view()
		view.flush()
		view.answer()
		var t1 := Time.get_ticks_usec()
		for id in [PushCases.HOVER, PushCases.LANDING, PushCases.TWIST, PushCases.FULL]:
			view.select_case(id)
		var t2 := Time.get_ticks_usec()
		page.append((t1 - t0) / 1000.0)
		change.append((t2 - t1) / 4000.0)
		panel.free()
	page.sort()
	change.sort()
	print("TIMING %s page %.1f ms, case change %.1f ms" % [class_id, page[7], change[7]])
	quit()
