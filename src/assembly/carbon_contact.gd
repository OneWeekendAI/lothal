class_name CarbonContact
extends RefCounted
## FRAME-100 B1: electronics with bare pads or leads touching a carbon plate.
##
## SOURCE: carbon fibre conducts electricity ("Despite being known for their electrical conductivity", and a carbon-fibre
## laminate in contact with metal forms a galvanic cell), https://en.wikipedia.org/wiki/Carbon_fibers, opened 2026-12-18.
## Bare solder pads or leads resting on a conductive plate can therefore short. That is DERIVED from the cited property.
##
## WHAT IS NOT SOURCED: which catalogue boards have exposed pads. No manufacturer page in this catalogue's sources says so for a
## specific part, and a flag guessed per part would be a fabricated spec. So the check reads an optional part field,
## `catalog.exposed_pads` (true = bare pads or leads on the side facing the plate), which NO catalogue part carries today:
## it stays silent until a part (a builder's own, or a sourced one) says so. Silence here means "not known", never "safe".
## `catalog.insulated_mount` (true = the part carries its own insulating layer, as a sourced spacer or sleeve) silences it.
##
## Warn, never block: CHARACTERISTIC, plain English.

const CATEGORIES := ["camera", "vtx", "antenna", "receiver", "gps", "buzzer"]


## True when the frame's material text names carbon fibre (frames.json `catalog.material`, e.g. "carbon fibre 3K").
static func frame_is_carbon(frame: Dictionary) -> bool:
	var material := str((frame.get("catalog", {}) as Dictionary).get("material", "")).to_lower()
	return material.contains("carbon") or material.contains("cf plate")


static func warnings_for(build: Build) -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	if not frame_is_carbon(build.frame):
		return out
	var names: Array = []
	for category in CATEGORIES:
		if not build.components.has(category):
			continue
		var part: Dictionary = build.components[category]
		var cat: Dictionary = part.get("catalog", {})
		if bool(cat.get("exposed_pads", false)) and not bool(cat.get("insulated_mount", false)):
			names.append(str(part.get("name", category)))
	if names.is_empty():
		return out
	out.append(BuildWarning.characteristic(&"carbon_contact",
		"%s has bare pads or leads and sits on a carbon plate with no insulating layer. Carbon fibre conducts electricity, so the pads can short against the plate: put a layer of insulation (tape, a spacer or a sleeve) between them." % ", ".join(PackedStringArray(names)),
		{"parts": names, "frame_material": str((build.frame.get("catalog", {}) as Dictionary).get("material", ""))}))
	return out
