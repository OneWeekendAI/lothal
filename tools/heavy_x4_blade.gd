extends SceneTree
## Scales the generated MFP 30x11 chord until the static C_T equals the datasheet-derived 0.0751 and prints the blade block.
func _init() -> void:
	var catalog := PartsCatalog.load_default()
	var prop := catalog.get_part("prop_hobbywing_30x11")
	var doc := PropellerDocument.from_catalog_prop(prop)
	var base := doc.chord.duplicate()
	var target := 0.0751
	var d := 0.762
	var lo := 0.5
	var hi := 2.5
	for _i in 40:
		var s := (lo + hi) * 0.5
		for i in range(1, base.size(), 2):
			doc.chord[i] = base[i] * s
		var ct := doc.static_k_t() * TAU * TAU / (1.225 * pow(d, 4.0))
		if ct < target: lo = s
		else: hi = s
	var sc := (lo + hi) * 0.5
	for i in range(1, base.size(), 2):
		doc.chord[i] = base[i] * sc
	print("scale ", sc, " Ct ", doc.static_k_t() * TAU * TAU / (1.225 * pow(d, 4.0)), " kq/kt ", doc.torque_to_thrust_m(), " chord_max_mm ", doc.chord[doc.chord.size()-1])
	var out := doc.to_dictionary()
	out.erase("chord_exact"); out.erase("twist_exact")
	var f := FileAccess.open("/tmp/blade.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	quit()
