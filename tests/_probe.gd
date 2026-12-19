extends SceneTree
func _init() -> void:
	var catalog := PartsCatalog.load_default()
	var b := DesignSession.default_for_class("five_inch").build(catalog)
	var panel := ArmsDetails.new()
	panel.render(AirframeDocument.from_catalog_frame(b.frame))
	panel.render_tube(b.frame, b)
	var v := panel.push_view()
	v.flush()
	print(v.map_block.rendered_text())
	quit()
