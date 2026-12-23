class_name StrengthColours3D
extends RefCounted
## The strength map painted on the 3D frame (frame work item 4). No calculation here: the colours are the flat map's own, read from the
## same stored values (`StrengthMapCanvas.value_at_s` and `colour_of`) and sampled into one strip of colours per arm; a small shader
## looks the strip up by how far along the arm each point of the mesh is, so the top, the bottom and the sides of an arm all take it.
## Anything outside the arm's free length (the part held in the centre plate, the motor pad) is the grey of "not calculated".
##
## `of_block` makes what the Design Space is handed: `{arms: [{origin, dir, free_mm, lut, arm}], first, legend, scale, off}`; empty means "off".

const LUT_N := 129
const SHADER := "shader_type spatial;
render_mode unshaded;
uniform vec3 origin;
uniform vec3 axis;
uniform float free_len;
uniform sampler2D lut : source_color, filter_linear, repeat_disable;
uniform vec4 unchecked : source_color;
varying float along;
void vertex() { along = dot(VERTEX - origin, axis); }
void fragment() {
	vec4 c = unchecked;
	if (along >= 0.0 && along <= free_len) { c = texture(lut, vec2(along / free_len, 0.5)); }
	ALBEDO = c.rgb;
}
"
static var _shader: Shader


static func of_block(block: StrengthMapBlock, off: Callable = Callable()) -> Dictionary:
	var map := block.map()
	var shapes := block.shapes()
	var canvas := block.canvas
	if not bool(map.get("known", false)) or (shapes.get("insts", []) as Array).is_empty():
		return {}
	var arms: Array = []
	for ii in (shapes["insts"] as Array).size():
		var inst: Dictionary = shapes["insts"][ii]
		var ai := int(inst["arm"])
		var prof: Dictionary = map["arms"][ai]["profile"]
		var free := float(prof["free_mm"]) if bool(prof["known"]) else 0.0
		var lut := PackedColorArray()
		for i in LUT_N:
			if not bool(prof["known"]):
				lut.append(StrengthMapCanvas.UNCHECKED_FILL)
			elif not canvas.is_pushed(ii):
				lut.append(StrengthMapCanvas.NOT_PUSHED_FILL)
			else:
				lut.append(canvas.colour_of(canvas.value_at_s(ai, free * float(i) / float(LUT_N - 1))))
		arms.append({"origin": inst["origin"], "dir": inst["dir"], "free_mm": free, "lut": lut, "arm": ai, "inst": ii, "name": str(inst.get("name", ""))})
	# The bolted joints' rings: the same stored rows the flat map rings, the same colour function (no second calculation).
	var rings: Array = []
	var sc := canvas.scale_mode
	var ref := canvas.places_ref
	for row in block.joint_rows():
		rings.append({"id": str(row["joint"]), "at": row["position_mm"], "bolts": row.get("bolt_centres", []), "hole_r_mm": float((row.get("bolt_hole_d_mm", [3.2]) as Array)[0]) * 0.5, "col": JointRings.colour_of(row, sc, ref), "over": JointRings.is_over(row, sc, ref),
			"value": JointRings.shown(JointRings.value_of(row), sc, ref), "state": str(row["state"]), "title": JointRings.title_of(row)})
	# The body plates (item 7): each body plate's colour and each weak spot's ring, the stored answer through `BodyRings` (no second calculation).
	var body := block.body()
	var bdoc := block.body_document()
	var plates: Array = []
	var spots: Array = []
	if bdoc != null and bool(map.get("known", false)):
		for idx in (body.get("plates", {}) as Dictionary):
			var entry: Dictionary = body["plates"][idx]
			plates.append({"index": int(idx), "mesh": str((bdoc.plates[int(idx)] as Dictionary).get("mesh", "")), "col": BodyRings.colour_of(entry, sc, ref), "over": BodyRings.is_over(entry, sc, ref),
				"value": BodyRings.value_of(entry, sc, ref), "state": str(entry["state"])})
		for sp in body.get("spots", []):
			spots.append({"id": str(sp["id"]), "plate": int(sp["plate"]), "at": sp["at"], "col": BodyRings.spot_colour(sp, sc, ref), "over": BodyRings.spot_is_over(sp, sc, ref),
				"flagged": str(sp["state"]) == BodyPlates.FLAGGED, "value": BodyRings.spot_value(sp, sc, ref), "label": BodyRings.spot_label(sp), "state": str(sp["state"])})
	# The standoffs (item 8 fix): the flat map's own marks and colour function (no second calculation).
	var standoffs: Array = []
	if bool(map.get("known", false)):
		for so in canvas.standoffs:
			var t := float(so["times"])
			standoffs.append({"at": so["at"], "times": t, "col": StrengthMapCanvas.standoff_colour(t, sc, ref), "value": JointRings.shown(StrengthMapCanvas.standoff_share(t), sc, ref),
				"over": StrengthMapCanvas.standoff_is_over(t, sc, ref)})
	var out := {"arms": arms, "joints": rings, "plates": plates, "spots": spots, "standoffs": standoffs, "scale": canvas.scale_mode, "first": {}, "legend": block.legend_text(), "off": off, "block": block}
	# What breaks first: the block's one stored answer (the weakest of the arms AND the joints); the marker stands on it.
	var first := block.first_break()
	if not first.is_empty():
		out["first"] = first
	return out


## The colour the strip gives at `s_mm` along arm `i` of a spec, as the shader's linear filter reads it (grey outside the free length).
static func colour_at(spec: Dictionary, i: int, s_mm: float) -> Color:
	var a: Dictionary = spec["arms"][i]
	var free := float(a["free_mm"])
	if free <= 0.0 or s_mm < 0.0 or s_mm > free:
		return StrengthMapCanvas.UNCHECKED_FILL
	var x := s_mm / free * float(LUT_N - 1)
	var lo := mini(int(x), LUT_N - 2)
	return (a["lut"][lo] as Color).lerp(a["lut"][lo + 1], x - float(lo))


## The material for one arm's mesh: `to_local` takes a point or direction in the root the plan is drawn in to the mesh's own space.
static func material(a: Dictionary, to_local: Transform3D) -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	var img := Image.create(LUT_N, 1, false, Image.FORMAT_RGBA8)
	for i in LUT_N:
		img.set_pixel(i, 0, (a["lut"] as PackedColorArray)[i])
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("lut", ImageTexture.create_from_image(img))
	var o: Vector2 = a["origin"]
	var d: Vector2 = a["dir"]
	mat.set_shader_parameter("origin", to_local * AirframeDocument.world_m(o, 0.0))
	mat.set_shader_parameter("axis", (to_local.basis * Vector3(d.x, 0.0, d.y)).normalized())
	mat.set_shader_parameter("free_len", float(a["free_mm"]) * 0.001)
	mat.set_shader_parameter("unchecked", StrengthMapCanvas.UNCHECKED_FILL)
	return mat


## The arm drawing, of those that tie, whose weak spot reads best from the default camera: the one lying most nearly across the view
## (its whole length and its root are side-on, not end-on or hidden behind the body), and of those the one on the right, clear of the
## panel on the left. Pure geometry on the arms' directions and the camera's home yaw, so it is the same every time.
static func best_seen(tied: Array, _s_mm: float) -> Dictionary:
	var toward := Vector2(sin(CameraRig.HOME_YAW), cos(CameraRig.HOME_YAW))
	var right := Vector2(cos(CameraRig.HOME_YAW), -sin(CameraRig.HOME_YAW))
	var best: Dictionary = tied[0]
	var best_end := INF
	var best_right := -INF
	for a in tied:
		var d: Vector2 = a["dir"]
		var end_on := snappedf(absf(d.dot(toward)), 0.001)
		var r := snappedf(d.dot(right), 0.001)
		if end_on < best_end or (end_on == best_end and r > best_right):
			best = a
			best_end = end_on
			best_right = r
	return best


## The legend's sentence: "Weakest place: ..., holds 25.6 times over" while nothing breaks, "Breaks first: ..." when something does.
static func first_text(arm_name: String, s_mm: float, kind: String, word: String, times: float, tied: int) -> String:
	var where := "%s, %.0f mm from the grip (%s)" % [arm_name, s_mm, kind]
	var alike := "" if tied < 2 else "; all %d arms alike" % tied
	match word:
		PushCases.VERDICT_HOLDS:
			return "Weakest place: %s, holds %s times over%s" % [where, PushCases.times_number(times), alike]
		PushCases.VERDICT_BREAKS, PushCases.VERDICT_COULD_BREAK, PushCases.VERDICT_LIMIT:
			return "Breaks first: %s, %s%s" % [where, word, alike]
	return "Weakest place: %s, %s%s" % [where, word, alike]
