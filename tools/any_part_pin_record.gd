extends SceneTree
## Records tests/fixtures/any_part_catalogue_pin.json from the CURRENT code. Run once on the untouched baseline:
##   godot --headless --script res://tools/any_part_pin_record.gd
func _init() -> void:
	var out := {}
	for id in DroneClass.ids():
		if DroneClass.is_available(id):
			out[id] = TestAnyPartCore.snapshot(id)
	var f := FileAccess.open(TestAnyPartCore.FIXTURE, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "\t"))
	f.close()
	print("RECORDED %d classes" % out.size())
	quit(0)
