class_name FrameDetails
extends PartDetails
## The frame panel. All the machinery is PartDetails' — read its header. This file is the
## frame's own published figures and the units they are quoted in.

## key -> label. The key is the path into the part dictionary, resolved in _read().
const SPEC_ROWS := [
	{"key": "frame_type", "label": "Type"},
	{"key": "size_class", "label": "Built around"},
	{"key": "material", "label": "Material"},
	{"key": "mass_g", "label": "Frame mass"},
	{"key": "arm_mm", "label": "Arm (centre→motor)"},
	{"key": "max_prop_inches", "label": "Max prop"},
	{"key": "motor_mount", "label": "Motor mount"},
	{"key": "provenance", "label": "Provenance"},
]

## EVERY COMPUTED FIGURE HAS MOVED OUT OF THIS PANEL, deliberately. Plate stock, mass from geometry,
## the arm's mode and its droop were briefly rows here; they are now the Airframe system's Structure
## and Arms tabs. Two reasons, and the second is the load-bearing one:
##
##   - This panel is reached from the DRONE entry, which is where you choose which aircraft you are
##     working on. Its job is the frame's own published figures — what the vendor claims — so that
##     the computed figures elsewhere have something to disagree WITH.
##   - PartDetails' header warns that giving several panels their own copy of a number invites
##     several renderers and eventually several answers. An arm resonance rendered both here and on
##     the Arms tab is exactly that, and the Arms tab can compute the loaded figure this one never
##     could, so the duplicate would also have been the worse of the two.

func _init() -> void:
	super(SPEC_ROWS)

func _read(frame: Dictionary, key: String) -> String:
	return published(frame, key)


## One published row of a frame, formatted — the panel's `_read`, static so the designer's
## Catalogue tab (FrameNumbersDrawer) renders the same text without a second formatter.
static func published(frame: Dictionary, key: String) -> String:
	var specs: Dictionary = frame.get("specs", {})

	match key:
		"mass_g":
			return "%.0f g" % float(frame.get("mass_g", 0.0))
		"arm_mm":
			return "%.0f mm" % float(specs.get("arm_mm", 0.0))
		"max_prop_inches":
			return "%.1f\"" % float(specs.get("max_prop_inches", 0.0))
		"motor_mount":
			return _or_dash(str(specs.get("motor_mount", "")))
		"provenance":
			# Two words, not the source prose. The prose is long — the shipped catalog's sources run
			# to a sentence and a builder's may too — and it already has a home in the build's
			# warnings, where WarningList wraps it properly. What this row is for is the binary a
			# builder needs at a glance: has anything checked this, or only me.
			if PartsCatalog.is_custom(str(frame.get("part_id", ""))):
				return "Custom (yours, unchecked)"
			return "Catalog"
		"size_class":
			# The catalogue spells it 5" or 65mm: said as what it is, the prop size the frame is built around.
			var klass := str(frame.get("catalog", {}).get("size_class", ""))
			if klass.ends_with("\""):
				return "%s-inch props" % klass.trim_suffix("\"")
			if klass.ends_with("mm") and klass.substr(0, klass.length() - 2).is_valid_int():
				return "%s mm props" % klass.trim_suffix("mm")
			return _or_dash(klass)
	# PartDetails' default: the `catalog` block.
	return _or_dash(str(frame.get("catalog", {}).get(key, "")))
