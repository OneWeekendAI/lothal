class_name ClassPlausibility
extends RefCounted
## The drone class a project names. A built-in class never goes missing. A custom class can be deleted (to the trash)
## while projects still use it: they keep flying, because the class only SEEDED their parts and the frame it made is
## an ordinary part. Said once, as a warning, never a block.

const CLASS_MISSING := "Class \"%s\" is missing, geometry kept: this aircraft still flies the frame it was made with."


static func warnings_for(build: Build) -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	var id := build.class_id
	if id != "" and DroneClass.is_custom(id) and DroneClass.by_id(id).is_empty():
		out.append(BuildWarning.limiting(&"class_missing", CLASS_MISSING % id, {"class_id": id}))
	return out
