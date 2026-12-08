class_name MotorOut
extends RefCounted
## Failing a motor in flight: the names a user picks from, and the one call that fails it in the physics and tells the FC.
## A coaxial arm offers its upper rotor, its lower rotor, or both; every other aircraft offers its motors by name.


## `g` is the AIRCRAFT's geometry (Build.geometry), not a split core's.
static func choices(g: MotorGeometry) -> Array:
	if g.levels_per_position != 2:
		return g.names.duplicate()
	var out: Array = []
	for n in g.names:
		out.append_array(["%s upper" % n, "%s lower" % n, "%s both" % n])
	return out


## -> [arm index, levels] (levels empty for a single motor), or [] when `name` is not one of `choices`.
static func parse(g: MotorGeometry, name: String) -> Array:
	if not choices(g).has(name):
		return []
	if g.levels_per_position != 2:
		return [g.index_of(name), []]
	var cut := name.rfind(" ")
	var levels: Array = {"upper": [0], "lower": [1], "both": [0, 1]}[name.substr(cut + 1)]
	return [g.index_of(name.left(cut)), levels]


## Stops the named motor(s) on `core` and re-solves `fc`'s mixer without them. `g` as in `choices`. "" or the reason not.
static func apply(core: DroneCore, fc: FlightController, g: MotorGeometry, name: String) -> String:
	var what := parse(g, name)
	if what.is_empty():
		return "motor_out must be one of: %s" % ", ".join(PackedStringArray(choices(g)))
	if (what[1] as Array).is_empty():
		core.stop_motor(what[0])
	for level in what[1]:
		core.stop_rotor(what[0], level)
	sync_fc(core, fc)
	return ""


## The FC's view made to match the core's stopped motors.
static func sync_fc(core: DroneCore, fc: FlightController) -> void:
	fc.set_geometry(core.geometry)
	fc.clear_motors_out()
	for i in core.stopped:
		fc.set_motor_out(i)
