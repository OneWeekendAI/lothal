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
		arms.append({"origin": inst["origin"], "dir": inst["dir"], "free_mm": free, "lut": lut, "arm": ai, "inst": ii})
	var out := {"arms": arms, "scale": canvas.scale_mode, "first": {}, "legend": block.legend_text(), "off": off, "block": block}
	if not (map["points"] as Array).is_empty():
		var pt: Dictionary = map["points"][0]
		var prof2: Dictionary = map["arms"][int(pt["arm"])]["profile"]
		var word := PushCases.verdict(float(pt["times"]), bool(prof2["strength_known"]), bool(map.get("upper_limit", false)))
		var name := str((map["arms"][int(pt["arm"])]["arm"] as Dictionary).get("name", "arm"))
		for a in arms:
			if int(a["arm"]) == int(pt["arm"]) and canvas.is_pushed(int(a["inst"])):
				out["first"] = {"arm": int(pt["arm"]), "inst": int(a["inst"]), "s_mm": float(pt["s_mm"]),
					"text": "First to break: %s, %.0f mm from the grip (%s, %s)" % [name, float(pt["s_mm"]), str(pt["kind"]), word]}
				break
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
