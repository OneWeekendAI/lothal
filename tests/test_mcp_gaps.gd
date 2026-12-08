class_name TestMcpGaps
extends RefCounted
## A part's chart by id, and absorb_parked_temperatures, over McpCore. The charts are held against what the designer itself
## shows for that part (the designer is opened on it here); the absorption against the files it leaves on disk.


static func run() -> Array:
	var saved_root := ProjectLibrary.root
	var r: Array = [_catalogue_motor(), _catalogue_motor_soak(), _custom_motor(), _motor_on_other_parts(), _catalogue_pack(),
		_catalogue_pack_recharge(), _custom_pack(), _unknown_motor(), _unknown_pack(), _wrong_category(), _unknown_bench_part(),
		_absorbed_and_persisted(), _nothing_parked_writes_nothing()]
	ProjectLibrary.root = saved_root
	return r


static func _core(w: Dictionary) -> McpCore:
	var core := McpCore.new(w["builds"], w["parts"])
	core.charge_path = w["dir"] + "/charge.json"
	core.field_path = w["dir"] + "/courses.json"
	return core


static func _op(w: Dictionary, name: String, args: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(_core(w).handle({"id": 1, "tool": "run_operation", "args": {"name": name, "args": args}})))


static func _shows(label: String, reply: Dictionary, shown: Dictionary, extra := true) -> TestResult:
	var got: Dictionary = reply.get("result", {})
	var a := TestMcpReads._norm(got.get("run", {}))
	var b := TestMcpReads._norm(shown)
	return TestResult.new(label, bool(reply["ok"]) and not shown.is_empty() and a == b and extra,
		"%s\nMCP %s\nUI  %s" % [reply.get("error", ""), a.left(200), b.left(200)])


static func _refused(label: String, reply: Dictionary, expect: String) -> TestResult:
	return TestResult.new(label, not reply["ok"] and String(reply.get("error", "")).contains(expect), str(reply).left(200))


static func _motor_designer(w: Dictionary) -> MotorDesigner:
	return MotorDesigner.new(MotorConfigs.load_default(), PartsCatalog.load_with_custom(w["parts"]), CustomMotors.load_from(w["parts"]))


static func _pack_designer(w: Dictionary) -> PackDesigner:
	return PackDesigner.new(PartsCatalog.load_with_custom(w["parts"]), CellLibrary.load_default(),
		DesignedPacks.load_from(w["parts"]), PackCharge.load_from(w["dir"] + "/charge.json"))


## The saved part the "designs" fixture made in `category`.
static func _saved_id(w: Dictionary, category: String) -> String:
	for part in PartsCatalog.load_with_custom(w["parts"]).list_category(category):
		if PartsCatalog.is_custom(String(part["part_id"])):
			return String(part["part_id"])
	return ""


static func _catalogue_motor() -> TestResult:
	var w := TestMcpParity._world("gaps", "designs")
	var d := _motor_designer(w)
	d.compare_id = ReferenceBuild.MOTOR_ID
	d._run_bench()
	var out := _shows("motor map by id: a catalogue motor's sweep == the designer's compare line",
		_op(w, "get_part_motor_map", {"part_id": ReferenceBuild.MOTOR_ID}), d._compare)
	d.free()
	return out


static func _catalogue_motor_soak() -> TestResult:
	var w := TestMcpParity._world("gaps", "designs")
	var d := _motor_designer(w)
	d.bench_kind = "soak"
	d.start_like(d.catalog.get_part(ReferenceBuild.MOTOR_ID))
	var reply := _op(w, "get_part_motor_map", {"part_id": ReferenceBuild.MOTOR_ID, "bench": "soak"})
	var out := _shows("motor map by id: a catalogue motor's soak == the designer started like it, and says so", reply, d.bench_result(),
		String(reply.get("result", {}).get("basis", "")) == "nearest_design")
	d.free()
	return out


static func _custom_motor() -> TestResult:
	var w := TestMcpParity._world("gaps", "designs")
	var id := _saved_id(w, "motor")
	var d := _motor_designer(w)
	d.open_motor(id)
	var reply := _op(w, "get_part_motor_map", {"part_id": id})
	var out := _shows("motor map by id: a saved motor's sweep and limit == the designer opened on it", reply, d.bench_result(),
		TestMcpReads._norm(reply.get("result", {}).get("limited_by")) == TestMcpReads._norm(d._limited))
	d.free()
	return out


static func _motor_on_other_parts() -> TestResult:
	var w := TestMcpParity._world("gaps", "designs")
	var id := _saved_id(w, "motor")
	var pack := _saved_id(w, "battery")
	var d := _motor_designer(w)
	d.open_motor(id)
	var before := TestMcpReads._norm(d.bench_result())
	d.set_pack(pack)
	var out := _shows("motor map by id: `parts` runs it on another pack, as the designer's pack picker does",
		_op(w, "get_part_motor_map", {"part_id": id, "parts": {"battery": pack}}), d.bench_result(),
		before != TestMcpReads._norm(d.bench_result()))
	d.free()
	return out


static func _catalogue_pack() -> TestResult:
	var w := TestMcpParity._world("gaps", "designs")
	var d := _pack_designer(w)
	d.open_pack(ReferenceBuild.BATTERY_ID)
	var out := _shows("pack chart by id: a catalogue pack's discharge == the designer opened on it",
		_op(w, "get_part_pack_chart", {"part_id": ReferenceBuild.BATTERY_ID}), d.bench_result())
	d.free()
	return out


static func _catalogue_pack_recharge() -> TestResult:
	var w := TestMcpParity._world("gaps", "designs")
	var d := _pack_designer(w)
	d.open_pack(ReferenceBuild.BATTERY_ID)
	d.set_charge_c(2.0)
	var out := _shows("pack chart by id: a full catalogue pack's recharge at 2C == the designer's preview",
		_op(w, "get_part_pack_chart", {"part_id": ReferenceBuild.BATTERY_ID, "chart": "recharge", "charge_c": 2.0}), d.recharge_result())
	d.free()
	return out


## The fixture's saved pack has 100 mAh drained, so its recharge is from there.
static func _custom_pack() -> TestResult:
	var w := TestMcpParity._world("gaps", "designs")
	var id := _saved_id(w, "battery")
	var d := _pack_designer(w)
	d.open_pack(id)
	var recharge := _op(w, "get_part_pack_chart", {"part_id": id, "chart": "recharge"})
	var out := _shows("pack chart by id: a saved pack's discharge, and its recharge from its stored charge, == the designer opened on it",
		_op(w, "get_part_pack_chart", {"part_id": id}), d.bench_result(),
		d.charge.used_mah(id) > 0.0
			and TestMcpReads._norm(recharge.get("result", {}).get("run")) == TestMcpReads._norm(d.recharge_result()))
	d.free()
	return out


static func _unknown_motor() -> TestResult:
	return _refused("motor map by id: an unknown id is named", _op(TestMcpParity._world("gaps", "designs"),
		"get_part_motor_map", {"part_id": "no_such_motor"}), "no part \"no_such_motor\"")


static func _unknown_pack() -> TestResult:
	return _refused("pack chart by id: an unknown id is named", _op(TestMcpParity._world("gaps", "designs"),
		"get_part_pack_chart", {"part_id": "no_such_pack"}), "no part \"no_such_pack\"")


static func _wrong_category() -> TestResult:
	return _refused("motor map by id: a battery's id is named as not a motor", _op(TestMcpParity._world("gaps", "designs"),
		"get_part_motor_map", {"part_id": ReferenceBuild.BATTERY_ID}), "\"%s\" is not a motor" % ReferenceBuild.BATTERY_ID)


static func _unknown_bench_part() -> TestResult:
	return _refused("motor map by id: an unknown bench part is named", _op(TestMcpParity._world("gaps", "designs"),
		"get_part_motor_map", {"part_id": ReferenceBuild.MOTOR_ID, "parts": {"battery": "no_such_pack"}}), "no part \"no_such_pack\"")


static func _absorbed_and_persisted() -> TestResult:
	var w := TestMcpParity._world("gaps", "field_parked")
	var courses: String = w["dir"] + "/courses.json"
	var reply := _op(w, "absorb_parked_temperatures", {})
	var site := SiteLibrary.load_from(SiteLibrary.path_beside(courses)).site(Site.DEFAULT_ID)
	var weather := ConditionsLibrary.load_from(ConditionsLibrary.path_beside(courses)).selected()
	return TestResult.new("absorb_parked_temperatures: the open site's 35 C is the saved, selected weather and off the saved site",
		reply["ok"] and reply["result"]["moved"] and site.parked_temperature_c == null and absf(weather.temperature_c - 35.0) < 1e-9
			and String(reply["result"]["selected_conditions"]) == weather.conditions_id,
		"%s; parked %s, weather %.1f" % [str(reply).left(160), site.parked_temperature_c, weather.temperature_c])


static func _nothing_parked_writes_nothing() -> TestResult:
	var w := TestMcpParity._world("gaps", "field")
	var sites_file := SiteLibrary.path_beside(w["dir"] + "/courses.json")
	var conditions_file := ConditionsLibrary.path_beside(w["dir"] + "/courses.json")
	# Files as a builder might hold them: any save would rewrite the trailing blank line away.
	for path in [sites_file, conditions_file]:
		var f := FileAccess.open(path, FileAccess.READ_WRITE)
		f.seek_end()
		f.store_string("\n\n")
		f.close()
	var before := [FileAccess.get_sha256(sites_file), FileAccess.get_sha256(conditions_file)]
	var reply := _op(w, "absorb_parked_temperatures", {})
	return TestResult.new("absorb_parked_temperatures: with nothing parked, says so and writes neither file",
		reply["ok"] and not reply["result"]["moved"] and before == [FileAccess.get_sha256(sites_file), FileAccess.get_sha256(conditions_file)],
		str(reply).left(160))
