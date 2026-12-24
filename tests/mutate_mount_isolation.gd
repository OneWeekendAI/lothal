extends SceneTree
## Dev tool: plants each error in MountIsolation.PLANTS and proves tests/test_mount_isolation.gd catches it. Prints MUTATE11 OK when the clean
## run passes and every plant fails at least one test. godot --headless --path . --script res://tests/mutate_mount_isolation.gd


static func _fails() -> Array:
	var out: Array = []
	for r in TestMountIsolation.run():
		if not r.passed:
			out.append(r.name)
	return out


func _init() -> void:
	MountIsolation.plant = ""
	var clean := _fails()
	print("clean: %d failing %s" % [clean.size(), str(clean)])
	var caught := 0
	for p in MountIsolation.PLANTS:
		MountIsolation.plant = p
		var f := _fails()
		print("plant %s: %d failing, first: %s" % [p, f.size(), f[0] if not f.is_empty() else "NOT CAUGHT"])
		if not f.is_empty():
			caught += 1
	MountIsolation.plant = ""
	print("caught %d of %d" % [caught, MountIsolation.PLANTS.size()])
	if clean.is_empty() and caught == MountIsolation.PLANTS.size():
		print("MUTATE11 OK")
	quit()
