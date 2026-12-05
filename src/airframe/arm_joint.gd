class_name ArmJoint
extends RefCounted
## Joints along a tube arm (tube-arm spec section 3). A joint lives in the arm model dictionary under "joints":
##   {"station_mm", "kind", "mass_g", "compliance"?, "rated_moment_nm"?}
## station_mm is measured from the arm root (0 = the ROOT joint, where the tube meets the hub; 0 < x < length = a MID joint).
## Every arm of the aircraft carries the same joints.
## kind: rigid | clamp | fold_hinge | custom. The kind is a label and a drawing instruction; it asserts NOTHING about
## stiffness. Stiffness is the `compliance` field alone, rotation per moment in rad/(N.m), and when it is absent the
## stiffness of that joint is UNKNOWN (never zero): the bending model then falls back to today's root-fixity guess and says
## CHARACTERISTIC. rated_moment_nm is the moment at which a clamp slips or a hinge yields; absent = "not checked".
## mass_g is the whole joint (clamp body, pin, screws), and goes into frame mass and into inertia at its station.

const KIND_RIGID := "rigid"
const KIND_CLAMP := "clamp"
const KIND_FOLD := "fold_hinge"
const KIND_CUSTOM := "custom"
const KINDS := [KIND_RIGID, KIND_CLAMP, KIND_FOLD, KIND_CUSTOM]

## The only joint mass with a source I opened: the FlyingTech listing "Tube Size: 25mm Length: 80mm Weight: 86g" for its
## 25 mm horizontal folding arm joint (seller listing; no stiffness or rated moment is published by anyone, so those stay
## open). The HobbyKing 25 mm clamp (7.8 g) returned HTTP 403 when re-opened, and the RCDrone masses are not tied to an OD,
## so neither is here.
const SOURCED_FOLD_25_MM := {
	"kind": KIND_FOLD, "mass_g": 86.0, "od_mm": 25.0, "tier": "published",
	"source_url": "https://www.flyingtech.co.uk/product/horizontal-folding-arm-joint-for-multirotor-uav/",
}


static func joints_of(model: Dictionary) -> Array:
	var j: Variant = model.get("joints", [])
	return j if j is Array else []


static func make(station_mm: float, kind: String, mass_g: float, compliance: Variant = null, rated_moment_nm: Variant = null) -> Dictionary:
	var out := {"station_mm": station_mm, "kind": kind, "mass_g": mass_g}
	if compliance != null:
		out["compliance"] = float(compliance)
	if rated_moment_nm != null:
		out["rated_moment_nm"] = float(rated_moment_nm)
	return out


static func has_compliance(joint: Dictionary) -> bool:
	var c: Variant = joint.get("compliance", null)
	return (c is float or c is int) and is_finite(float(c)) and float(c) >= 0.0


## Mass of one arm's joints, kg.
static func mass_per_arm_kg(model: Dictionary) -> float:
	var g := 0.0
	for j in joints_of(model):
		g += maxf(float((j as Dictionary).get("mass_g", 0.0)), 0.0)
	return g / 1000.0


## The root joint (station 0), or {} when the arm has none declared.
static func root_of(model: Dictionary) -> Dictionary:
	for j in joints_of(model):
		if float((j as Dictionary).get("station_mm", -1.0)) == 0.0:
			return j
	return {}


static func problems(model: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var length := ArmSection.length_mm(model)
	var i := 0
	for j in joints_of(model):
		i += 1
		var where := "joint %d" % i
		if not (j is Dictionary):
			out.append("%s is not a record" % where)
			continue
		if not (String(j.get("kind", "")) in KINDS):
			out.append("%s: kind \"%s\" is not one of rigid, clamp, fold_hinge, custom" % [where, j.get("kind", "")])
		var st := float(j.get("station_mm", -1.0))
		if not is_finite(st) or st < 0.0 or (length > 0.0 and st >= length):
			out.append("%s: station_mm must be from 0 (the root) to under the arm length (%.0f mm)" % [where, length])
		var m := float(j.get("mass_g", 0.0))
		if not is_finite(m) or m < 0.0:
			out.append("%s: mass_g must be zero or more" % where)
		if j.has("compliance") and not has_compliance(j):
			out.append("%s: compliance must be zero or more (rad per N.m)" % where)
		if j.has("rated_moment_nm") and not (float(j["rated_moment_nm"]) > 0.0):
			out.append("%s: rated_moment_nm must be positive" % where)
	return out
