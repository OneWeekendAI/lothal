class_name TestHarnessTab
extends RefCounted
## M7 (MERGE_TRACKER): the Power room's harness designer is the ESC sheet's Harness tab, editing the
## DESIGN's harness.
##   - The ESC sheet has a Harness tab holding the room, on this design's aircraft.
##   - A gauge edit reaches the session (`harness_overrides`), the aircraft the design builds (lead
##     mass moves), the undo history, and the design file (round-trip).
##   - The battery offset slider writes the session's assembly tweak, which the built aircraft carries.
## MUTATION: disconnect `document_changed` in HarnessTab and the session checks fail.


static func run(tree: SceneTree) -> Array:
	var out: Array = []
	await tree.process_frame
	var catalog := PartsCatalog.load_default()
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.size = Vector2(1280, 720)
	tree.root.add_child(ds)
	out.append(TestResult.new("the ESC sheet has a Harness tab", ds.open_part_sheet("esc", "harness"), ""))
	var tab := ds.part_sheet.tab("harness") as HarnessTab if ds.part_sheet != null else null
	out.append(TestResult.new("the room is up on this design's aircraft", tab != null and tab.room.build != null, ""))
	if tab == null or tab.room.build == null:
		ds.free()
		return out
	# Nothing in the tab is squeezed: the room keeps its full size, the Mass sheet sits wholly below it, and the room's
	# right-hand column ends inside the room (it used to run past the edge: cut prose, "Defa").
	await tree.process_frame
	await tree.process_frame
	var scroll := tab.get_node_or_null("HarnessScroll") as ScrollContainer
	var sheet := tab.find_child("WeighSheetPanel", true, false) as Control
	out.append(TestResult.new("harness tab: the room and the Mass sheet sit in one scrolling page", scroll != null and sheet != null and sheet.get_parent() == tab.room.get_parent(), ""))
	if scroll != null and sheet != null:
		out.append(TestResult.new("harness tab: the room has its full height and the Mass sheet starts below it (no overlap)",
			tab.room.size.y >= HarnessTab.ROOM_MIN_H - 0.5 and sheet.global_position.y >= tab.room.global_position.y + tab.room.size.y - 0.5,
			"room %s sheet y %.0f room end %.0f" % [tab.room.size, sheet.global_position.y, tab.room.global_position.y + tab.room.size.y]))
		# The room's three columns at their MINIMUM widths must fit the sheet at the 1280 window (1180 px of it, measured live):
		# at 420 + 360 + 405 they did not, and the right column ran past the room's edge.
		var need: float = tab.room.schematic.get_combined_minimum_size().x + tab.room.pack_view.get_combined_minimum_size().x \
			+ tab.room.straps.get_combined_minimum_size().x + 2.0 * PowerWorkbench.GUTTER
		out.append(TestResult.new("harness tab: the room's three columns fit the 1280 window's sheet at their minimum widths (%.0f of 1180 px)" % need,
			need <= 1180.0, "need %.0f" % need))
	var session := ds.session
	var before := session.build(catalog).harness.total_mass_g(session.build(catalog))
	out.append(TestResult.new("a design starts with an as-built harness", session.harness_overrides.is_empty(), ""))
	tab.room._on_value_edited(Harness.MAIN_LEAD_LENGTH_MM, 400.0)
	out.append(TestResult.new("a lead edit reaches the session", session.harness_overrides.get(Harness.MAIN_LEAD_LENGTH_MM, 0.0) == 400.0,
		str(session.harness_overrides)))
	out.append(TestResult.new("and the room keeps its own undo step (it does not reload after its own edit)", tab.room.history.can_undo(), ""))
	var b := session.build(catalog)
	var after := b.harness.total_mass_g(b)
	out.append(TestResult.new("and the aircraft the design builds is heavier", after > before + 1.0, "%.1f -> %.1f g" % [before, after]))
	# Design file round trip.
	var d := DesignFile.to_dict(session, "t")
	var back := DesignFile.from_dict(d, catalog)
	out.append(TestResult.new("the design file carries the harness",
		back.get("ok", false) and (back["session"] as DesignSession).harness_overrides == session.harness_overrides, str(back.get("reason", ""))))
	# Undo: the session's history steps back over the edit.
	out.append(TestResult.new("the session undoes the edit", session.undo() and session.harness_overrides.is_empty(), ""))
	# Battery offset.
	tab.room._offset_slider.value = 7.0
	tab.room._on_offset_moved(7.0)
	out.append(TestResult.new("the offset slider writes the session's tweak",
		session.tweaks.has_override(AssemblyTweaks.BATTERY_OFFSET), str(session.tweaks.to_dict())))
	var rebuilt := session.build(catalog)
	out.append(TestResult.new("the built aircraft carries it", absf(session.tweaks.value_mm(AssemblyTweaks.BATTERY_OFFSET, rebuilt) - 7.0) < 0.5, ""))
	ds.free()
	return out
