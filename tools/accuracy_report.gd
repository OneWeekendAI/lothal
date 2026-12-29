extends SceneTree
## T3 CLI: godot --headless --script res://tools/accuracy_report.gd -- <build> [validation_root]
## Prints predicted / measured / error % per number; unmeasured numbers read "not measured".
func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		print("usage: accuracy_report.gd -- <build> [validation_root]")
		quit(2)
		return
	var text := AccuracyReport.report_for(args[0], args[1] if args.size() > 1 else "res://data/validation")
	if text == "":
		print("ACCURACY REPORT FAILED: no prediction for %s" % args[0])
		quit(1)
		return
	print(text)
	quit(0)
