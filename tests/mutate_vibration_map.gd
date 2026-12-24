extends SceneTree
## Dev tool: plants each error in VibrationMap.PLANTS and proves tests/test_vibration_map.gd catches it. Prints MUTATE10 OK when the clean
## run passes and every plant fails at least one test. godot --headless --path . --script res://tests/mutate_vibration_map.gd


static func _fails() -> Array:
	var out: Array = []
	for r in TestVibrationMap.run():
		if not r.passed:
			out.append(r.name)
	return out


func _init() -> void:
	VibrationMap.plant = ""
	var clean := _fails()
	print("clean: %d failing %s" % [clean.size(), str(clean)])
	var caught := 0
	for p in VibrationMap.PLANTS:
		VibrationMap.plant = p
		var f := _fails()
		print("plant %s: %d failing, first: %s" % [p, f.size(), f[0] if not f.is_empty() else "NOT CAUGHT"])
		if not f.is_empty():
			caught += 1
	VibrationMap.plant = ""
	print("caught %d of %d" % [caught, VibrationMap.PLANTS.size()])
	if clean.is_empty() and caught == VibrationMap.PLANTS.size():
		print("MUTATE10 OK")
	quit()
