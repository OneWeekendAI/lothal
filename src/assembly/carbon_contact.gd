class_name CarbonContact
extends RefCounted
## FRAME-100 B1: electronics with bare pads or leads touching a carbon plate.
##
## SOURCES (all opened 2026-12-18):
##  - Carbon fibre conducts electricity, https://en.wikipedia.org/wiki/Carbon_fibers.
##  - Flite Test forum, "Exposing electronics to carbon fiber", reply dated Nov 1 2014: "Yes, they must be insulated. And it's not just
##    KISS - any ESC that's not shrink wrapped needs to be protected from shorting out against carbon fiber."
##    https://forum.flitetest.com/index.php?threads/exposing-electronics-to-carbon-fiber.13310/  (a forum post, not a manufacturer manual).
##  - Oscar Liang, FPV drone frame guide: "Carbon fiber is electrically conductive: If you have live wires touching the frame it could
##    cause a short circuit and burn out components." https://oscarliang.com/fpv-drone-frame/
## NOT FOUND: a manufacturer manual that says so for a named board (searched, none opened). The ESC statement is sourced to the forum
## post. For flight controllers, receivers and analog VTXs the flag rests on the same property (a bare PCB with solder pads) and is
## DERIVED, not quoted: no source opened says those boards specifically.
##
## THE FLAG: `catalog.exposed_pads` (true = bare PCB with solder pads or leads) is set in data/parts for the bare boards: whoop AIO and
## 4-in-1 ESCs, the five open-board flight controllers, the receivers and the analog VTXs. NOT set (no source, enclosed or unknown):
## the heavy ESCs and flight controllers, the digital VTXs, cameras, GPS, antennas, buzzers.
## An insulator silences it: the part's own `catalog.insulated_mount`, or the BUILD's `board_insulator` (standoffs, grommets, tape;
## any non-empty text) which covers every board on the frame.

const CATEGORIES := ["esc", "fc", "camera", "vtx", "antenna", "receiver", "gps", "buzzer"]
const INSULATORS := ["standoffs", "grommets", "tape"]


## True when the frame's material text names carbon fibre (frames.json `catalog.material`, e.g. "carbon fibre 3K").
static func frame_is_carbon(frame: Dictionary) -> bool:
	var material := str((frame.get("catalog", {}) as Dictionary).get("material", "")).to_lower()
	return material.contains("carbon") or material.contains("cf plate")


static func _part_of(build: Build, category: String) -> Dictionary:
	if category == "esc":
		return build.esc
	if category == "fc":
		return build.fc
	return build.components.get(category, {})


static func warnings_for(build: Build) -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	if not frame_is_carbon(build.frame) or build.board_insulator != "":
		return out
	var names: Array = []
	for category in CATEGORIES:
		var part: Dictionary = _part_of(build, category)
		if part.is_empty():
			continue
		var cat: Dictionary = part.get("catalog", {})
		if bool(cat.get("exposed_pads", false)) and not bool(cat.get("insulated_mount", false)):
			names.append(str(part.get("name", category)))
	if names.is_empty():
		return out
	out.append(BuildWarning.characteristic(&"carbon_contact",
		"%s has bare pads or leads and sits on a carbon plate with no insulating layer. Carbon fibre conducts electricity, so the pads can short against the plate: put a layer of insulation (tape, a spacer or a sleeve) between them, then say so under board insulation." % ", ".join(PackedStringArray(names)),
		{"parts": names, "frame_material": str((build.frame.get("catalog", {}) as Dictionary).get("material", ""))}))
	return out
