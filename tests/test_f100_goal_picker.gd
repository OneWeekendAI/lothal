class_name TestF100GoalPicker
extends RefCounted
## FRAME-100 D1b: the goals are picked in the design header's sheet. Fails without the fix when the chips are missing, a
## click does not reach the session, a chip does not show the saved state, a pick is not one undo step, or an old project
## (no mission block) loads with goals.

static func _chips(ds: DesignSpace) -> Dictionary:
	var out := {}
	for goal in MissionGoals.ORDER:
		var n := ds.identity_sheet.find_child("Goal_" + String(goal), true, false)
		if n != null:
			out[goal] = n
	return out


static func run() -> Array:
	var r: Array = []
	var catalog := PartsCatalog.load_default()
	var ds := DesignSpace.new(DesignSession.default_for_class("five_inch"), catalog)
	ds.toggle_identity()
	var chips := _chips(ds)
	r.append(TestResult.new("f100 goal picker: the sheet has one chip per goal, none pressed on a fresh design",
		chips.size() == MissionGoals.ORDER.size() and chips.values().all(func(c): return not (c as Button).button_pressed), str(chips.keys())))
	(chips["freestyle"] as Button).button_pressed = true
	(_chips(ds)["light"] as Button).button_pressed = true
	r.append(TestResult.new("f100 goal picker: pressing chips sets the session goals in the table's order",
		ds.session.goals() == ["light", "freestyle"], str(ds.session.goals())))
	chips = _chips(ds)
	r.append(TestResult.new("f100 goal picker: the redrawn chips show the saved goals and the header chip names them",
		(chips["light"] as Button).button_pressed and (chips["freestyle"] as Button).button_pressed and not (chips["tough"] as Button).button_pressed \
		and ds.file_bar.identity_button.text.ends_with("Goal: Light, Freestyle"), ds.file_bar.identity_button.text))
	(chips["light"] as Button).button_pressed = false
	r.append(TestResult.new("f100 goal picker: un-pressing removes only that goal", ds.session.goals() == ["freestyle"], str(ds.session.goals())))
	ds.session.undo()
	ds.session.undo()
	ds.session.undo()
	r.append(TestResult.new("f100 goal picker: three clicks are three undo steps", ds.session.goals().is_empty(), str(ds.session.goals())))
	ds.free()
	var old := Project.from_dict(Project.new().to_dict())
	r.append(TestResult.new("f100 goal picker: an old project (no mission block) loads with no goals",
		DesignSession.from_project(old).goals().is_empty(), ""))
	var p := Project.new()
	p.mission = {"goals": ["tough"]}
	r.append(TestResult.new("f100 goal picker: a project's goals come back into the session",
		DesignSession.from_project(Project.from_dict(p.to_dict())).goals() == ["tough"], ""))
	return r
