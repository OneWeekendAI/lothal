class_name TestOverlap3d
extends RefCounted
## No drawn part passes through another, on the model the Design Space really draws, for every built-in class, an X6 and a coaxial
## X6. A test only: nothing in the app reads this. DrawnSolids measures it off the drawn triangles.

const TOL_MM := 0.5
## A part's nearest support may be this far from it before the part floats.
const FLOAT_MM := 2.0
## A listed overlap or gap may not grow past this, and one that has shrunk by more must be listed at its new depth.
const RATCHET_MM := 0.25
const FILE := "user://test_overlap_3d.json"
const DIR := "user://test_overlap_3d"

## Parts that must not share space: rule -> [[kinds], [kinds]]. Every propeller is the disc it sweeps.
const RULES := {
	"prop disc": [["prop"], ["prop", "motor", "arm", "plate", "post", "deck", "battery", "camera", "stack", "gear", "belly", "duct", "loose"]],
	"battery": [["battery"], ["arm", "plate", "post", "deck", "stack", "camera", "motor", "duct"]],
	"motor": [["motor"], ["arm", "plate", "motor", "gear", "duct"]],
	"hub": [["arm"], ["plate", "post", "stack"]],
	"gear": [["gear"], ["arm", "plate", "battery", "belly", "camera"]],
	"camera": [["camera"], ["plate", "arm", "stack"]],
	"belly": [["belly"], ["plate", "arm", "camera"]],
	"deck": [["deck"], ["stack", "arm", "plate"]],
}
## Contacts by design, in RULES' reach but not faults:
##  prop / its own motor        the prop sits on the bell and its swept body fills its own bore
##  "strap", "lead", "screw"    the strap goes round the pack and through the plates, leads and plugs bend, screws sit in holes;
##                              they are "loose": only a propeller may not touch them
##  arm / its joint, its pad    a sleeve over its own tube, a pad clamped round its tip (kind "fitting", in no rule but the disc's)
##  arm / arm                   tubes run to the frame's centre, inside the hub; in no rule
##  stack / the frame's posts   the boards are screwed onto them; in no rule
##  a motor's own mount screws  the clamp on the cinelifter's and X-Class's arm ends is drawn with the motor's base in it (KNOWN)

## Overlaps that are really there: "kind|kind" -> [mm deep at the worst, how many pairs of solids]. Neither may get worse, and one
## that gets better is listed again at what it is (or leaves the list).
## camera|plate    the class models draw a camera taller than the gap it is in: its body and mount run through the plates
## camera|prop     and its mount's cheeks reach into the front discs (the 4"'s screws with them, its loose|prop)
## arm|motor       the cinelifter's and X-Class's arm-end clamp has the motors' bases in it
## belly|camera    the belly rail's posts and the camera's mount cross
## gear|prop       HEAVY "belly|camera": [3.04, 2], "camera|plate": [3.97, 12] X8: the legs stand in the lower propeller discs
const KNOWN := {
	"tiny_whoop": {"battery|plate": [1.17, 6], "camera|plate": [1.60, 2]},   # one-piece printed frame: the pack's rails and the canopy seat
	"toothpick": {"camera|plate": [0.90, 10], "camera|prop": [1.60, 2]},
	"sub250_35": {"camera|plate": [1.68, 8], "camera|prop": [2.30, 2]},
	"cinewhoop_3": {"camera|plate": [2.46, 12]},
	# The discs overlap the top plate's and the pack's plan, at the plate's height.
	"four_inch": {"battery|prop": [1.03, 4], "camera|plate": [1.76, 8], "camera|prop": [3.20, 2], "loose|prop": [1.31, 6], "plate|prop": [0.58, 4]},
	"five_inch": {"camera|plate": [2.00, 8]},
	"six_inch": {"camera|plate": [2.16, 9], "camera|prop": [1.51, 2]},
	"seven_lr": {"arm|post": [0.52, 4], "camera|plate": [2.30, 10]},
	"cinelifter": {"arm|motor": [2.16, 16], "belly|camera": [3.04, 2], "camera|plate": [3.97, 12]},
	"mapper": {"arm|motor": [2.16, 16], "belly|camera": [3.04, 2], "camera|plate": [3.97, 12]},
	"x_class": {"arm|motor": [4.08, 8], "belly|camera": [1.31, 2], "camera|plate": [4.00, 12], "gear|plate": [0.83, 4]},
	"heavy_lift_x4": {"belly|camera": [8.27, 2]},
	"heavy_lift_x8": {"belly|camera": [8.27, 2], "gear|prop": [18.60, 4]},
	# A wider hub than the base model's body reaches the rail's posts and the camera, which the base model draws clear of it.
	"custom X6": {"belly|camera": [8.27, 2], "belly|plate": [3.00, 4], "camera|plate": [3.00, 4]},
	"custom coaxial X6": {"belly|camera": [8.27, 2], "belly|plate": [3.00, 4], "camera|plate": [3.00, 4]},
}
## Parts drawn touching nothing.
## The cinewhoop's motors stand 2.9 mm over their ducts' mounts. The heavy lifters' hub is smaller than the body their model was
## drawn on, so its camera, legs and belly rail hang beside it.
const KNOWN_FLOATING := {
	"cinewhoop_3": ["motor_BL", "motor_BR", "motor_FL", "motor_FR"],
	"heavy_lift_x4": ["camera", "gear", "payload"],
	"heavy_lift_x8": ["camera", "gear", "payload"],
	"custom X6": ["gear"],
	"custom coaxial X6": ["gear"],
}


static func kind(s: DrawnSolids) -> String:
	var n := s.node
	if n.begins_with("prop_"):
		return "prop"
	if n == "wires" or n == "antennas" or n.begins_with("frame_screw") or n.begins_with("Label"):
		return "loose"
	for w in ["wire_", "strap", "xt60", "connector", "screw", "label", "lead"]:
		if s.mats.contains(w):
			return "loose"
	if n.begins_with("motor_"):
		return "motor"
	if n.begins_with("frame_arm"):
		return "arm"
	if n.begins_with("frame_joint") or n.begins_with("Pad_"):
		return "fitting"
	if n == "frame_hub_standoffs" or n.begins_with("frame_standoff"):
		return "post"
	if n.begins_with("frame") or n.begins_with("Plate"):
		return "plate"
	if n == "PackDeck" or n.begins_with("@") or n.begins_with("PackTray"):
		return "deck"
	if n.begins_with("battery"):
		return "battery"
	return {"aio": "stack", "stack": "stack", "camera": "camera", "gear": "gear", "cine_camera": "belly", "payload": "belly", "ducts": "duct"}.get(n, "other")


static func ruled(ka: String, kb: String) -> bool:
	for r in RULES:
		if (ka in RULES[r][0] and kb in RULES[r][1]) or (kb in RULES[r][0] and ka in RULES[r][1]):
			return true
	return false


## "kind|kind" -> [depth mm of the worst, how many pairs, "node / node" of the worst].
static func overlaps(solids: Array[DrawnSolids]) -> Dictionary:
	var by := {}
	for s in solids:
		var k := kind(s)
		if not by.has(k):
			by[k] = []
		by[k].append(s)
	var names: Array = by.keys()
	names.sort()
	var out := {}
	for i in names.size():
		for j in range(i, names.size()):
			if not ruled(names[i], names[j]):
				continue
			var key := "%s|%s" % [names[i], names[j]]
			for a in by[names[i]]:
				for b in by[names[j]]:
					if a.node == b.node or (i == j and a.node > b.node):
						continue
					if a.node.trim_prefix("motor_") == b.node.trim_prefix("prop_") and key == "motor|prop":
						continue
					var d := DrawnSolids.depth(a, b, TOL_MM)
					if d > TOL_MM:
						var was: Array = out.get(key, [0.0, 0, ""])
						var text := "%s [%s] / %s [%s]" % [a.node, a.mats, b.node, b.mats]
						out[key] = [maxf(d, was[0]), int(was[1]) + 1, text if d > float(was[0]) else was[2]]
	return out


const SUPPORTED := {
	"motor": ["arm", "plate", "fitting", "duct"],
	"battery": ["plate", "deck", "loose"],
	"stack": ["plate", "post", "loose"],
	"camera": ["plate", "post"],
	"gear": ["plate", "arm"],
	"payload": ["plate", "arm"],
	"cine_camera": ["belly"],
}


## The nodes drawn touching none of the parts that carry them.
static func floating(solids: Array[DrawnSolids]) -> Array[String]:
	var nodes := {}
	for s in solids:
		var k := kind(s)
		if k == "loose":
			continue
		if not nodes.has(s.node):
			nodes[s.node] = []
		nodes[s.node].append(s)
	var out: Array[String] = []
	for n in nodes:
		var what := kind(nodes[n][0]) if not n in ["payload", "cine_camera"] else String(n)
		if not SUPPORTED.has(what):
			continue
		var near := solids.filter(func(s): return s.node != n and kind(s) in SUPPORTED[what] and (kind(s) != "loose" or s.node.begins_with("frame")))
		if not DrawnSolids.touches(nodes[n], near, FLOAT_MM):
			out.append(n)
	out.sort()
	return out


static func verdict(label: String, solids: Array[DrawnSolids]) -> Array:
	var known: Dictionary = KNOWN.get(label, {})
	var found := overlaps(solids)
	var bad: Array[String] = []
	for key in found:
		var f: Array = found[key]
		var text := "%s %.2f mm x%d (%s)" % [key, f[0], f[1], f[2]]
		if not known.has(key):
			bad.append(text)
		elif f[0] > known[key][0] + RATCHET_MM or f[1] > known[key][1]:
			bad.append("worse than listed: " + text)
		elif f[0] < known[key][0] - RATCHET_MM or f[1] < known[key][1]:
			bad.append("better than listed, list it as: " + text)
	for key in known:
		if not found.has(key):
			bad.append("gone, unlist it: " + key)
	var air := floating(solids)
	var listed: Array = KNOWN_FLOATING.get(label, [])
	var loose := air.filter(func(n): return not n in listed) + listed.filter(func(n): return not n in air).map(func(n): return "%s no longer floats: unlist it" % n)
	return [TestResult.new("overlap 3d: %s: no part passes through another" % label, bad.is_empty() and solids.size() > 100, "; ".join(PackedStringArray(bad)) + " (%d solids)" % solids.size()),
		TestResult.new("overlap 3d: %s: no part floats" % label, loose.is_empty(), ", ".join(PackedStringArray(loose)))]


static func solids_of(class_id: String) -> Array[DrawnSolids]:
	var ds := DesignSpace.new(DesignSession.default_for_class(class_id), PartsCatalog.load_default())
	var out := DrawnSolids.collect(ds.model)
	ds.free()
	return out


const TUBE := {"kind": "round_tube", "od_mm": 40.0, "wall_mm": 2.0, "length_mm": 800.0, "material_id": "carbon_roll_wrapped_uni_tube"}
const HUB := {"plates": {"count": 2, "radius_mm": 200.0, "thickness_mm": 3.0, "material_id": "carbon_3k_twill_0_90"},
	"standoffs": {"count": 12, "od_mm": 12.0, "wall_mm": 0.0, "length_mm": 100.0, "material_id": "carbon_3k_twill_0_90"}}


static func custom_solids(coaxial: bool) -> Array[DrawnSolids]:
	var saved := DroneClass.custom_file()
	if FileAccess.file_exists(FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	DroneClass.use_file(FILE)
	var made := Ops.run("create_class", OpCtx.for_file("", DIR, FILE, null, false), {"name": "Overlap X6", "arm_count": 6, "arm_mm": 800.0,
		"base_class": "heavy_lift_x4", "max_prop_inches": 30.0, "motor_mount": "50x50", "coaxial": coaxial, "arm_section": TUBE, "arm_hub": HUB})
	var out: Array[DrawnSolids] = []
	var session := DesignSession.default_for_class(String(made.get("class_id", "")))
	if session != null:
		var ds := DesignSpace.new(session, PartsCatalog.load_with_custom(FILE))
		out = DrawnSolids.collect(ds.model)
		ds.free()
	DroneClass.use_file(saved)
	return out


## Moves a node of a class into another part: the pair that was clear must now be found, and named by its kinds.
static func _caught(title: String, solids: Array[DrawnSolids], node: String, by: Vector3, into: String, key: String) -> TestResult:
	var still: Array[DrawnSolids] = []
	var pushed: Array[DrawnSolids] = []
	for s in solids:
		if s.node == into or s.node == node:
			still.append(s)
			pushed.append(s.moved(by) if s.node == node else s)
	var before := overlaps(still)
	var after := overlaps(pushed)
	return TestResult.new("overlap 3d can fail: " + title, not before.has(key) and after.has(key), "before %s, after %s" % [before, after])


static func _floats(title: String, solids: Array[DrawnSolids], node: String, by: Vector3) -> TestResult:
	var pushed: Array[DrawnSolids] = []
	for s in solids:
		pushed.append(s.moved(by) if s.node == node else s)
	var after := floating(pushed)
	return TestResult.new("overlap 3d can fail: " + title, not node in floating(solids) and node in after, str(after))


static func _can_fail(five: Array[DrawnSolids], x8: Array[DrawnSolids]) -> Array:
	# Model space, mm: y up, the nose at -z, "FL" at -x -z.
	return [
		_caught("a prop disc into its neighbour's", five, "prop_FL", Vector3(40, 0, 0), "prop_FR", "prop|prop"),
		_caught("a prop disc into the pack", five, "prop_FL", Vector3(30, 8, 30), "battery", "battery|prop"),
		_caught("a prop disc into the top plate", five, "prop_FL", Vector3(20, -5, 20), "frame_plate_top", "plate|prop"),
		_caught("a prop disc into the camera", five, "prop_FL", Vector3(30, 0, 0), "camera", "camera|prop"),
		_caught("a prop disc into its own arm", five, "prop_FL", Vector3(0, -22, 0), "frame_arm_FL", "arm|prop"),
		_caught("a prop disc into another's motor", five, "prop_FL", Vector3(0, 0, 110), "motor_BL", "motor|prop"),
		_caught("a prop disc into an antenna", five, "prop_BL", Vector3(50, 10, 10), "antennas", "loose|prop"),
		_caught("a leg up into an upper prop disc", x8, "gear", Vector3(60, 100, 40), "prop_M1", "gear|prop"),
		_caught("the pack 1 mm into the top plate", five, "battery", Vector3(0, -4, 0), "frame_plate_top", "battery|plate"),
		_caught("the pack into the stack", five, "battery", Vector3(0, -15, 0), "stack", "battery|stack"),
		_caught("a motor 1 mm into its arm", five, "motor_FL", Vector3(0, -1, 0), "frame_arm_FL", "arm|motor"),
		_caught("a tube 1 mm up through the hub plate", x8, "frame_arm_M1", Vector3(0, 1, 0), "frame_hub_top", "arm|plate"),
		_caught("a tube into a hub standoff", x8, "frame_hub_standoffs", Vector3(30, 0, 0), "frame_arm_M1", "arm|post"),
		_caught("a leg into a tube", x8, "gear", Vector3(80, 20, -40), "frame_arm_M1", "arm|gear"),
		_caught("the camera into the stack", five, "camera", Vector3(0, 0, 45), "stack", "camera|stack"),
		_caught("the slung camera into the hub", x8, "cine_camera", Vector3(0, 70, 0), "frame_hub_bottom", "belly|plate"),
		_caught("the pack deck into the stack", x8, "PackDeck", Vector3(0, -50, 0), "stack", "deck|stack"),
		_floats("a motor 4 mm off its arm", five, "motor_FL", Vector3(0, 4, 0)),
		_floats("a motor sunk clean through its arm", five, "motor_FL", Vector3(0, -60, 0)),
		_floats("the pack 12 mm up", five, "battery", Vector3(0, 12, 0)),
	]


static func run() -> Array:
	var r: Array = []
	var five: Array[DrawnSolids] = []
	var x8: Array[DrawnSolids] = []
	for id in DroneClass.ids():
		if DroneClass.is_custom(id):
			continue
		var s := solids_of(id)
		r.append_array(verdict(id, s))
		if id == "five_inch":
			five = s
		elif id == "heavy_lift_x8":
			x8 = s
	r.append_array(verdict("custom X6", custom_solids(false)))
	r.append_array(verdict("custom coaxial X6", custom_solids(true)))
	r.append_array(_can_fail(five, x8))
	DrawnSolids.forget()
	return r
