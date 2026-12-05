class_name EscFit
extends RefCounted
## Keeps the ESC's channels covering every motor when the arm count or the motors per arm change
## (a class pick, a custom class, create_project's arm_count, a frame swap).
##
## WHY: the ESC part carries `channels` and Build reads the aircraft's total ESC current as
## continuous_a x channels. A 4-channel board left on a 6-motor aircraft therefore caps throttle on
## current (92% on the heavy X4 board with six motors) while the cause - six motors on four channels
## - is nowhere on screen. Build now warns (esc_channels_short) about that state; this is the fix that
## runs when the count changes so the state is not entered silently.
##
## WHAT IT PICKS (never an invented part):
##   1. a SHIPPED catalogue ESC of the same family (same per-channel continuous and burst rating, cell
##      range and protocol) whose channel count equals the motor count, if the catalogue has one; else
##   2. the current board SCALED: the same per-channel ratings and the same per-channel mass (mass /
##      channels) times the motor count, saved as a custom ESC record whose source says exactly that.
##      Nothing about the per-channel figures is new; only the number of channels is.
## A board that already has enough channels is left alone (a builder's spare channels are theirs).

const SCALED_MARK := ", scaled to "


## Motors the frame record puts on the aircraft: arms (default four) x motors per arm.
static func motor_count_of(frame: Dictionary) -> int:
	var specs: Dictionary = frame.get("specs", {})
	return maxi(int(specs.get("arm_count", 4)), 1) * maxi(int(specs.get("motors_per_arm", 1)), 1)


## -> {changed, esc_id, motors, channels_before, channels_after, how, note}. `how` is "kept", "catalogue",
## "scaled" or "none" (no frame or no ESC to look at). Writes a custom ESC to `store_path` only when it
## scales. The caller applies `esc_id` and reloads its catalogue when `how` == "scaled".
static func plan(frame_id: String, esc_id: String, catalog: PartsCatalog, store_path: String) -> Dictionary:
	var frame := catalog.get_part(frame_id)
	var esc := catalog.get_part(esc_id)
	var out := {"changed": false, "esc_id": esc_id, "motors": 0, "channels_before": 0, "channels_after": 0, "how": "none", "note": ""}
	if frame.is_empty() or esc.is_empty():
		return out
	var motors := motor_count_of(frame)
	var specs: Dictionary = esc.get("specs", {})
	var channels := int(specs.get("channels", 4))
	out["motors"] = motors
	out["channels_before"] = channels
	out["channels_after"] = channels
	out["how"] = "kept"
	if channels >= motors:
		return out
	for candidate in catalog.list_category("esc"):
		if PartsCatalog.is_custom(String(candidate["part_id"])):
			continue
		if _same_family(candidate, esc) and int(candidate["specs"].get("channels", 0)) == motors:
			out.merge({"changed": true, "esc_id": String(candidate["part_id"]), "channels_after": motors, "how": "catalogue",
				"note": "%s: the catalogue board of the same per-channel rating with %d channels" % [candidate["name"], motors]}, true)
			return out
	var made := _scaled_record(esc, motors)
	var doc := CustomEscs.load_from(store_path)
	var id := String(made["part_id"])
	if doc.get_record(id).is_empty():
		var problems := doc.add(made.duplicate(true))
		if not problems.is_empty() or not doc.save(store_path):
			out["note"] = "could not save the scaled ESC: %s" % "; ".join(problems)
			return out
	out.merge({"changed": true, "esc_id": id, "channels_after": motors, "how": "scaled",
		"note": "%s: %s scaled from %d to %d channels (DERIVED, same per-channel ratings and per-channel mass)" % [
			made["name"], esc["name"], channels, motors]}, true)
	return out


## Applies `plan` to a project's parts (the project writers: class pick, create_project). `catalog` must hold
## the project's frame and ESC; call `catalog_for` for the right one.
static func fit_project(project: Project, catalog: PartsCatalog, store_path: String) -> Dictionary:
	var result := plan(String(project.parts.get("frame", "")), String(project.parts.get("esc", "")), catalog, store_path)
	if bool(result["changed"]):
		project.parts["esc"] = result["esc_id"]
	return result


## The catalogue that can resolve a project's frame and ESC: the shipped one, plus the custom store when either is custom.
static func catalog_for(frame_id: String, esc_id: String, store_path: String) -> PartsCatalog:
	if PartsCatalog.is_custom(frame_id) or PartsCatalog.is_custom(esc_id):
		return PartsCatalog.load_with_custom(store_path)
	return PartsCatalog.load_default()


static func _same_family(a: Dictionary, b: Dictionary) -> bool:
	var sa: Dictionary = a.get("specs", {})
	var sb: Dictionary = b.get("specs", {})
	var ca: Dictionary = a.get("catalog", {})
	var cb: Dictionary = b.get("catalog", {})
	return is_equal_approx(float(sa.get("continuous_a", -1.0)), float(sb.get("continuous_a", -2.0))) \
		and is_equal_approx(float(sa.get("burst_a", -1.0)), float(sb.get("burst_a", -2.0))) \
		and String(ca.get("cell_range", "")) == String(cb.get("cell_range", "")) \
		and String(ca.get("protocol", "")) == String(cb.get("protocol", "")) \
		and String(a.get("mounting", {}).get("pattern", "")) == String(b.get("mounting", {}).get("pattern", ""))


static func _scaled_record(esc: Dictionary, motors: int) -> Dictionary:
	var specs: Dictionary = esc["specs"]
	var channels := maxi(int(specs.get("channels", 4)), 1)
	var base_name := String(esc["name"])
	var cut := base_name.find(SCALED_MARK)
	if cut >= 0:
		base_name = base_name.substr(0, cut)
	var per_channel_g := float(esc.get("mass_g", 0.0)) / float(channels)
	var cat: Dictionary = esc.get("catalog", {})
	var name := "%s%s%d channels" % [base_name, SCALED_MARK, motors]
	var source := "DERIVED from %s (%s): the per-channel ratings (%.0f A continuous, %.0f A burst) and the per-channel mass (%.1f g = %.1f g / %d channels) of that part, times %d channels = %.1f g. Made because the aircraft has %d motors and that board had %d channels; no new product, only more of the same channel. Its own source: %s" % [
		esc["part_id"], esc["name"], float(specs.get("continuous_a", 0.0)), float(specs.get("burst_a", 0.0)), per_channel_g,
		float(esc.get("mass_g", 0.0)), channels, motors, per_channel_g * float(motors), motors, channels, String(esc.get("source", "")).left(300)]
	return CustomEscs.make_record(name, float(specs.get("continuous_a", 0.0)), float(specs.get("burst_a", 0.0)), motors,
		snappedf(per_channel_g * float(motors), 0.1), String(esc.get("mounting", {}).get("pattern", "30.5x30.5")),
		String(cat.get("cell_range", "")), String(cat.get("protocol", "")), source)
