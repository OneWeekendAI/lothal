extends SceneTree
## T1 CLI: godot --headless --script res://tools/predict_build.gd -- <path/to/build.lothal> [out_dir]
## Writes data/validation/predictions/<build>.json. Prints "PREDICT OK <path>" on success (gate on the
## sentinel, not the exit code: a parse error exits 0).
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("usage: predict_build.gd -- <build.lothal> [out_dir]")
		quit(2)
		return
	var catalog := PartsCatalog.load_with_custom(DroneClass.custom_file())
	var out := PredictionSnapshot.write_from_file(args[0], catalog, args[1] if args.size() > 1 else PredictionSnapshot.DIR)
	if out["ok"]:
		print("PREDICT OK %s" % out["path"])
		quit(0)
	else:
		print("PREDICT FAILED: %s" % out["reason"])
		quit(1)
