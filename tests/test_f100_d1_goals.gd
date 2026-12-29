class_name TestF100D1Goals
extends RefCounted
## FRAME-100 D1: mission goals steer warning order and suggestions, add no limit. Fails without the fix when:
##   - the goal ranking is dropped (the relevant warning would stay behind an unrelated one of its severity);
##   - severity stops being the first key (a goal could lift a characteristic note over an impossible/limiting fact);
##   - the goals are not saved/restored/undone, or an empty set is written (old files would change);
##   - the header chip does not name the goal;
##   - the suggestions ignore the goal (a lighter swap is not offered on "light"; the order does not change on "freestyle");
##   - a goal table row names a warning id that no source file emits (a typo would silently rank nothing).

static func _w(sev: BuildWarning.Severity, id: String) -> BuildWarning:
	return BuildWarning.new(sev, StringName(id), "m", {})


static func _ids(list: Array) -> Array:
	var out: Array = []
	for w in list:
		out.append(String(w.id))
	return out


static func _scan_sources(dir: String, texts: Array) -> void:
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") and f != "mission_goals.gd":
			texts.append(FileAccess.get_file_as_string(dir.path_join(f)))
	for d in DirAccess.get_directories_at(dir):
		_scan_sources(dir.path_join(d), texts)


static func run() -> Array:
	var r: Array = []
	var catalog := PartsCatalog.load_default()

	# --- Ranking rule on synthetic warnings.
	var list: Array[BuildWarning] = [
		_w(BuildWarning.Severity.CHARACTERISTIC, "serial_peripherals"),
		_w(BuildWarning.Severity.CHARACTERISTIC, "carbon_contact"),
		_w(BuildWarning.Severity.LIMITING, "prop_clearance"),
		_w(BuildWarning.Severity.LIMITING, "current_limit"),
		_w(BuildWarning.Severity.IMPOSSIBLE, "stack_mount"),
	]
	r.append(TestResult.new("f100 d1: no goals leaves the order exactly by severity",
		_ids(MissionGoals.rank(list, [])) == _ids(BuildWarning.by_severity(list)) \
		and _ids(MissionGoals.rank(list, [])) == ["stack_mount", "prop_clearance", "current_limit", "serial_peripherals", "carbon_contact"],
		str(_ids(MissionGoals.rank(list, [])))))
	var freestyle := _ids(MissionGoals.rank(list, ["freestyle"]))
	r.append(TestResult.new("f100 d1: freestyle puts its warning (current_limit) first within limiting, never above an impossible one",
		freestyle == ["stack_mount", "current_limit", "prop_clearance", "serial_peripherals", "carbon_contact"], str(freestyle)))
	var tough := _ids(MissionGoals.rank(list, ["tough"]))
	r.append(TestResult.new("f100 d1: tough lifts carbon_contact above an unrelated characteristic note but not above a limiting fact",
		tough == ["stack_mount", "prop_clearance", "current_limit", "carbon_contact", "serial_peripherals"], str(tough)))
	r.append(TestResult.new("f100 d1: unknown goal ids are dropped, known ones keep the table's order and no repeats",
		MissionGoals.normalise(["tough", "nonsense", "light", "light"]) == ["light", "tough"] and MissionGoals.unknown(["tough", "nonsense"]) == ["nonsense"], ""))

	# --- Every warning id a goal names is emitted by some source file.
	var texts: Array = []
	_scan_sources("res://src", texts)
	var missing: Array = []
	for goal in MissionGoals.ORDER:
		for id in MissionGoals.TABLE[goal]["warnings"]:
			var found := false
			for t in texts:
				if (t as String).contains("\"%s\"" % id) or (t as String).contains("&\"%s\"" % id):
					found = true
					break
			if not found:
				missing.append("%s:%s" % [goal, id])
	r.append(TestResult.new("f100 d1: every warning id in the goal table is used by a source file (%d files read)" % texts.size(),
		texts.size() > 100 and missing.is_empty(), str(missing)))

	# --- A design carries goals: session, build, header, file, undo, project.
	var s := DesignSession.default_for_class("five_inch")
	var plain := s.build(catalog)
	var plain_order := _ids(plain.ranked_warnings())
	var plain_chip := String(DsIdentity.describe(s, catalog, "T", "class seed")["chip"])
	r.append(TestResult.new("f100 d1: a design with no goals orders its warnings by severity and shows no goal in the header",
		_ids(plain.ranked_warnings()) == _ids(BuildWarning.by_severity(plain.warnings())) and not plain_chip.contains("Goal"), plain_chip))
	r.append(TestResult.new("f100 d1: setting goals is one undo step; setting the same again is none", 
		s.set_goals(["freestyle", "light"]) and not s.set_goals(["light", "freestyle"]) and s.goals() == ["light", "freestyle"], str(s.goals())))
	var filming := DesignSession.default_for_class("five_inch")
	filming.set_goals(["filming"])
	var b := filming.build(catalog)
	var first_char_plain := ""
	for w in BuildWarning.by_severity(b.warnings()):
		if w.severity == BuildWarning.Severity.CHARACTERISTIC:
			first_char_plain = String(w.id)
			break
	var first_char := ""
	for w in b.ranked_warnings():
		if w.severity == BuildWarning.Severity.CHARACTERISTIC:
			first_char = String(w.id)
			break
	r.append(TestResult.new("f100 d1: the build carries the goals and its first characteristic warning is one of the goals' (it was not before)",
		s.build(catalog).goals == ["light", "freestyle"] and b.goals == ["filming"] and MissionGoals.relevant(first_char, b.goals) and not MissionGoals.relevant(first_char_plain, b.goals) \
		and _ids(b.ranked_warnings()).size() == plain_order.size(), "%s -> %s" % [first_char_plain, first_char]))
	var chip := String(DsIdentity.describe(s, catalog, "T", "class seed")["chip"])
	r.append(TestResult.new("f100 d1: the design header chip names the goals", chip.ends_with("Goal: Light, Freestyle"), chip))
	var d := DesignFile.to_dict(s, "g")
	var loaded := DesignFile.from_dict(d, catalog)
	r.append(TestResult.new("f100 d1: the goals are saved in the design file and come back",
		d.get("goals", []) == ["light", "freestyle"] and bool(loaded["ok"]) and (loaded["session"] as DesignSession).goals() == ["light", "freestyle"], str(d.get("goals"))))
	var empty := DesignSession.default_for_class("five_inch")
	r.append(TestResult.new("f100 d1: a design with no goals writes no goals key (old files are unchanged)", not DesignFile.to_dict(empty, "g").has("goals"), ""))
	s.undo()
	r.append(TestResult.new("f100 d1: undo takes the goals back off", s.goals().is_empty(), str(s.goals())))
	var project := Project.new()
	project.mission = {"goals": ["tough", "bogus"]}
	var again := Project.from_dict(project.to_dict())
	r.append(TestResult.new("f100 d1: a project keeps its goals and says it ignored an unknown one",
		again.mission == {"goals": ["tough", "bogus"]} and again.load_warnings.any(func(m): return str(m).contains("bogus")) \
		and not Project.new().to_dict()["decisions"].has("mission"), str(again.load_warnings)))

	# --- Warning pins follow the ranking (the design space's list).
	var pins_session := DesignSession.default_for_class("five_inch")
	pins_session.selection["propeller"] = "prop_7x4x3"
	var pins_before: Array = WarningPins.of_build(pins_session.build(catalog)).map(func(p): return String(p["id"]))
	pins_session.set_goals(["freestyle"])
	var pins_after: Array = WarningPins.of_build(pins_session.build(catalog)).map(func(p): return String(p["id"]))
	r.append(TestResult.new("f100 d1: the Design Space pins list the goal's warning first within a severity",
		pins_before == ["w:prop_overlap:propellers", "w:prop_clearance:propellers", "w:current_limit:motors"] \
			and pins_after == ["w:prop_overlap:propellers", "w:current_limit:motors", "w:prop_clearance:propellers"],
		"%s -> %s" % [pins_before, pins_after]))

	# --- Suggestions.
	var four := DesignSession.default_for_class("four_inch")
	var none_items: Array = Suggestions.suggest(four, catalog, {"limit": 0})["items"]
	var light_result := Suggestions.suggest(four, catalog, {"goals": ["light"], "limit": 0})
	var light_items: Array = light_result["items"]
	var none_ids: Array = none_items.map(func(i): return String(i["id"]))
	var light_ids: Array = light_items.map(func(i): return String(i["id"]))
	const LIGHTER := "swap:battery:battery_4s_650"
	var offered_light: Dictionary = {}
	for it in light_items:
		if it["id"] == LIGHTER:
			offered_light = it
	r.append(TestResult.new("f100 d1: on a light goal a lighter pack is offered that the default rule does not offer",
		not none_ids.has(LIGHTER) and light_ids.has(LIGHTER) and float(offered_light["delta"]["auw_g"]) <= -MissionGoals.MIN_MASS_GAIN_G, "%s | %s" % [none_ids, light_ids]))
	r.append(TestResult.new("f100 d1: the light goal ranks a lighter motor first where the default put an ESC (ties on class and warnings go to the goal's measure)",
		none_ids[0] != light_ids[0] and float(light_items[0]["delta"]["auw_g"]) <= -MissionGoals.MIN_MASS_GAIN_G, "%s vs %s" % [none_ids[0], light_ids[0]]))
	var never_adds := true
	for it in light_items:
		if int(it["score"]["warnings"]) < 0:
			never_adds = false
	r.append(TestResult.new("f100 d1: a goal never offers an edit that adds serious warnings", never_adds, ""))
	var free_items: Array = Suggestions.suggest(four, catalog, {"goals": ["freestyle"], "limit": 0})["items"]
	r.append(TestResult.new("f100 d1: a goal-relevant warning cleared ranks first (freestyle: the motor that clears the current cap goes above the ESC swap)",
		int(free_items[0]["score"]["goal_warnings"]) >= 1 and none_ids[0] != String(free_items[0]["id"]), String(free_items[0]["id"])))
	four.set_goals(["light"])
	var from_session: Array = Suggestions.suggest(four, catalog, {"limit": 0})["items"].map(func(i): return String(i["id"]))
	r.append(TestResult.new("f100 d1: the session's own goals steer the suggestions with no option passed", from_session == light_ids, str(from_session)))
	return r
