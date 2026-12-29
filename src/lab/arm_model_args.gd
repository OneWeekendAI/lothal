class_name ArmModelArgs
extends RefCounted
## The ONE door a tube arm model is edited through (tube-arm spec section 9). The class editor form and the MCP ops
## (set_arm_section, set_arm_joint, set_hub, create_class, update_class) all hand their arguments to these functions, so
## the two cannot write different bytes. Pure data in, data out; nothing here touches a file.
##
## Argument shapes (the same names on every op):
##   arm_section  {kind: round_tube|rect_tube|plate, od_mm | width_mm height_mm | thickness_mm, wall_mm, length_mm?,
##                 material_id?, material_custom? {name, density_kg_m3, youngs_modulus_gpa, strength_mpa?}}
##                or the stored form {segments: [...], material_id | material_custom, joints?, hub?}; {} = a plate arm.
##   arm_joints   [{station_mm, kind, mass_g, compliance?, rated_moment_nm?}]  (replaces every joint)
##   arm_hub      {plates?, standoffs?, clamp_seats?, mass_g?}  (replaces the hub; {} removes it)

const SECTION_KEYS := ["kind", "od_mm", "width_mm", "height_mm", "thickness_mm", "wall_mm"]


## The stored model for an `arm_section` argument, merged over `previous` (the model the class has now, or {}).
## `arm_mm` is the length a flat section runs when it names none. Joints and hub are kept from `previous` unless the argument
## carries its own.
static func section_model(raw: Dictionary, previous: Dictionary, arm_mm: float) -> Dictionary:
	if raw.is_empty():
		return {}
	var out: Dictionary = {}
	if raw.has("segments"):
		out = raw.duplicate(true)
	else:
		var section := {}
		for k in SECTION_KEYS:
			if raw.has(k):
				section[k] = raw[k] if k == "kind" else float(raw[k])
		var length := float(raw.get("length_mm", arm_mm))
		out = {"segments": [{"length_mm": length, "section": section}]}
		for k in ["material_id", "material_custom"]:
			if raw.has(k):
				out[k] = (raw[k] as Dictionary).duplicate(true) if raw[k] is Dictionary else raw[k]
	if not out.has("material_id") and not out.has("material_custom"):
		for k in ["material_id", "material_custom"]:
			if previous.has(k):
				out[k] = previous[k]
	if out.has("material_custom") and (out["material_custom"] as Dictionary).has("density_kg_m3") and not (out["material_custom"] as Dictionary).has("specs"):
		var c: Dictionary = out["material_custom"]
		out["material_custom"] = ArmSection.custom_material(String(c.get("name", "custom")), float(c["density_kg_m3"]),
			float(c.get("youngs_modulus_gpa", 0.0)), float(c.get("strength_mpa", 0.0)))
	for k in ["joints", "hub"]:
		if not out.has(k) and previous.has(k):
			out[k] = previous[k]
	return out


## `model` with its joints replaced by `joints` (an arm_joints argument). {} stays {} (a plate arm has no joints).
static func with_joints(model: Dictionary, joints: Array) -> Dictionary:
	var out := model.duplicate(true)
	var list: Array = []
	for j in joints:
		var d: Dictionary = j
		list.append(ArmJoint.make(float(d.get("station_mm", 0.0)), String(d.get("kind", "")), float(d.get("mass_g", 0.0)),
			d.get("compliance", null), d.get("rated_moment_nm", null)))
	list.sort_custom(func(a, b): return float(a["station_mm"]) < float(b["station_mm"]))
	if list.is_empty():
		out.erase("joints")
	else:
		out["joints"] = list
	return out


## One joint added or replaced at its station, or removed (`remove`). The joint list after the edit.
static func joints_after(model: Dictionary, args: Dictionary) -> Array:
	var station := float(args.get("station_mm", 0.0))
	var kept: Array = []
	for j in ArmJoint.joints_of(model):
		if absf(float(j["station_mm"]) - station) > 1.0e-9:
			kept.append(j.duplicate(true))
	if not bool(args.get("remove", false)):
		kept.append({"station_mm": station, "kind": String(args.get("kind", ArmJoint.KIND_RIGID)), "mass_g": float(args.get("mass_g", 0.0)),
			"compliance": args.get("compliance", null), "rated_moment_nm": args.get("rated_moment_nm", null)})
	return kept


## `model` with its hub replaced ({} removes it).
static func with_hub(model: Dictionary, hub: Dictionary) -> Dictionary:
	var out := model.duplicate(true)
	if hub.is_empty():
		out.erase("hub")
	else:
		out["hub"] = hub.duplicate(true)
	return out


## Hub from the flat arguments set_hub takes. Plates/standoffs/clamp_seats are passed through; a typed mass_g is the builder's.
static func hub_from(args: Dictionary) -> Dictionary:
	var hub := {}
	for k in ["plates", "standoffs", "clamp_seats"]:
		if args.get(k) is Dictionary and not (args[k] as Dictionary).is_empty():
			hub[k] = (args[k] as Dictionary).duplicate(true)
	if args.has("mass_g") and float(args["mass_g"]) > 0.0:
		hub["mass_g"] = float(args["mass_g"])
	return hub


## Everything about a class's arm model with each number's tier, for get_arm_model and the inspector.
## `tip_mass_kg` and `arm_force_n` come from the build (0 = no build: no mode and no strength rows). `arm_mm` is the motor's distance from the
## centre (0 = the tube's own length): the hub holds the tube's inner end, so the bending figures use the free part (ArmSection.free_model).
static func describe(model: Dictionary, tip_mass_kg: float, arm_force_n: float, arm_mm: float = 0.0) -> Dictionary:
	var mats := FrameMaterials.load_default()
	if not ArmSection.is_set(model):
		return {"arm": "plate", "note": "no tube section set: a plate arm"}
	var mat := ArmSection.resolve_material(model, mats)
	var out := {"arm": ArmSection.summary(model), "length_mm": _n(ArmSection.length_mm(model), "derived"), "problems": ArmSection.problems(model) + ArmJoint.problems(model)}
	var who := ArmSection.owner_tier(model)
	var segs: Array = []
	for seg in ArmSection.segments_of(model):
		var sec: Dictionary = seg["section"]
		segs.append({"length_mm": _n(float(seg["length_mm"]), who), "section": sec,
			"area_mm2": _n(ArmSection.area_m2(sec) * 1.0e6, "derived"), "second_moment_mm4": _n(ArmSection.second_moment_m4(sec) * 1.0e12, "derived")})
	out["segments"] = segs
	out["material"] = {"name": String(mat["name"]), "tier": String(mat["provenance"]), "ok": bool(mat["ok"]),
		"density_kg_m3": _n(float(mat["density_kg_m3"]), String(mat["provenance"])), "youngs_modulus_gpa": _n(float(mat["youngs_modulus_gpa"]), String(mat["provenance"])),
		"strength_mpa": _n(float(mat["strength_mpa"]), String(mat["provenance"])) if float(mat["strength_mpa"]) > 0.0 else {"value": null, "tier": "unknown"}}
	if bool(mat["ok"]):
		out["arm_mass_g"] = _n(ArmSection.mass_kg(model, float(mat["density_kg_m3"])) * 1000.0, "derived")
	var joints: Array = []
	for j in ArmJoint.joints_of(model):
		joints.append({"station_mm": _n(float(j["station_mm"]), who), "kind": String(j["kind"]), "mass_g": _n(float(j.get("mass_g", 0.0)), who),
			"compliance_rad_per_nm": _n(float(j["compliance"]), who) if ArmJoint.has_compliance(j) else {"value": null, "tier": "unknown"},
			"rated_moment_nm": _n(float(j["rated_moment_nm"]), who) if j.has("rated_moment_nm") else {"value": null, "tier": "unknown", "note": "not checked"}})
	out["joints"] = joints
	var hub := ArmHub.mass(model, mats)
	out["hub"] = {"mass_g": _n(float(hub["mass_g"]), who if who == "estimated" else String(hub["basis"])), "missing": hub["missing"]}
	var hold := ArmSection.hold_of(model, arm_mm * 1.0e-3)
	out["held"] = {"hub_radius_mm": _n(float(hold["hub_mm"]), who) if bool(hold["known"]) else {"value": null, "tier": "unknown", "note": "where the arm is held is not sourced"},
		"held_mm": _n(float(hold["held_mm"]), who), "free_length_mm": _n(float(hold["free_mm"]), who)}
	if bool(mat["ok"]) and tip_mass_kg > 0.0 and ArmSection.problems(model).is_empty() and ArmJoint.problems(model).is_empty():
		model = ArmSection.free_model(model, arm_mm * 1.0e-3)
		var a := TubeBeam.analyse(model, mats, tip_mass_kg)
		out["mode"] = {"resonance_hz": _n(float(a["resonance_hz"]), String(a["tier"])), "tier": String(a["tier"]), "root_fixity_guess": bool(a["root_fixity_guess"]),
			"unknown_compliance": a["unknown_compliance"], "tip_mass_g": _n(tip_mass_kg * 1000.0, "published")}
		var rows: Array = []
		for row in TubeBeam.strength(model, mats, arm_force_n):
			rows.append({"where": row["where"], "stress_mpa": _n(float(row["stress_mpa"]), "derived"),
				"safety_factor": _n(float(row["safety_factor"]), String(row["tier"])) if bool(row["strength_known"]) else {"value": null, "tier": "unknown"},
				"rated": row["rated"], "rated_factor": _n(float(row["rated_factor"]), who) if String(row["rated"]) == "checked" else {"value": null, "tier": "unknown", "note": "not checked"}})
		out["strength"] = {"basis": "tensile strength standing in for flexural (no source gives a tube's flexural strength)", "arm_force_n": _n(arm_force_n, "derived"), "rows": rows}
	return out


static func _n(value: float, tier: String) -> Dictionary:
	return {"value": value, "tier": tier}
