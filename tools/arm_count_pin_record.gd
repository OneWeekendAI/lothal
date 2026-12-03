extends SceneTree
## Records tests/fixtures/arm_count_quad_pin.json from the CURRENT code. Run once on the untouched baseline:
##   godot --headless --script res://tools/arm_count_pin_record.gd
func _init() -> void:
	var out := {}
	for id in DroneClass.ids():
		out[id] = TestArmCountQuadPin.snapshot(id)
	var f := FileAccess.open(TestArmCountQuadPin.FIXTURE, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "\t"))
	f.close()
	print("RECORDED %d classes" % out.size())
	quit(0)
