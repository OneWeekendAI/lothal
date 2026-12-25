class_name FittedFrame
extends RefCounted
## The fitted frame as ONE object: the document the Airframe pages draw, and the frame the physics
## flies. Before this file they were two: the designer opened on a generated Quad X (77 g) while
## the Frame row and the mass model read the catalogue's weighed 110 g, the Screws & standoffs row
## flagged a hole on a frame nobody had fitted, and an edit in the designer never reached the
## aircraft. The builder's ruling was "whatever is closer to the real world" — so the fitted
## frame's document is the single source, and this file is the one place it turns into physics.
##
## ## What flies, and why it is a DELTA on the weighed figure
##
## The document is generated from the frame's published dimensions (`from_catalog_frame`), and for
## the reference 5" it weighs 107.9 g against the vendor's 110 g. The vendor's figure is a scale
## reading of the real part; the document's is plates times density with side details, chamfers and
## a guessed arm width left out. The scale is closer to the real world, so an UNEDITED frame flies
## exactly as it did before this file existed — its catalogue mass and arm, bit for bit.
##
## An edit moves the flown frame by what the edit changed: flown = weighed + (drawn now − drawn as
## fitted), and likewise for arm length. That keeps what the scale knows and the drawing does not
## (the 2 g the generator misses) and adds what the drawing knows and the scale cannot (you just
## took 12 g of carbon off the arms). The result is an estimate, so it carries `~` wherever shown.
##
## ## What does NOT cross, and why (the two reasons the designer was kept apart)
##
## 1. The Build-free rule. The designer's panels still never read a `Build`: nothing here hands one
##    to them. The flow is one-way — document to Build — through `edit_of` and `Build.set_frame_edit`,
##    and what the Frame page says about flying is computed from the frame DICTIONARY
##    (`flown_text`), not from an aircraft.
## 2. The datum debt. The document measures height from the frame's bottom and `MountLayout` from
##    its middle, with one authored plate thickness for every frame. So an edit carries only PLAN
##    quantities — mass and arm length, which both models agree about — and never a plate
##    thickness or standoff height, which would reach the mount table through a second datum.
##    Moving a plate up in the designer therefore changes the flown mass (if it changed the part)
##    but not where the stack seats; that stays the mount table's until its own slice.
##
## A document the sim cannot fly (not four motors: MotorLayout is a quad mixer) is NOT applied, and
## `unflown_warning` says so on the Frame row rather than letting the designer and the aircraft
## silently disagree.

## Below these the document is the frame as fitted, and the catalogue flies untouched. A
## milligram and a hundredth of a millimetre are far over the float32 noise a round trip through the
## document leaves (~1e-6 relative, ~1e-4 g on a 100 g frame) and under anything a builder can draw
## on purpose: the smallest Design Space edit, a 3 mm hole through 5 mm carbon, is ~0.05 g (it was
## 0.1 g until Section 4, which swallowed that hole whole).
const MASS_EPSILON_G := 0.001
const ARM_EPSILON_MM := 0.01
const QUAD_MOTORS := 4
## Nothing flies lighter than this: an edit that deleted every plate must not produce a massless
## (or negative-mass) frame, whose inertia would divide by zero downstream.
const MIN_FLOWN_MASS_G := 1.0


## What the document weighs and how long its arms are: `{mass_g, arm_mm, motors}`. Arm length is
## the mean motor distance from the centre — the same quantity `specs.arm_mm` is.
static func drawn(document: AirframeDocument) -> Dictionary:
	if document == null:
		return {"mass_g": 0.0, "arm_mm": 0.0, "motors": 0, "plates": 0}
	var props := AirframeProperties.compute(document, AirframePanel.materials())
	return {"mass_g": props.total_mass_g(), "arm_mm": arm_of(document),
		"motors": document.motors.size(), "plates": document.plates.size()}


## The mean centre-to-motor distance of a drawing, mm. The arm is read off the first four motors (the ones the sim flies): a motor
## added beyond them is drawn, not flown, so it must not move the arm the other four fly at.
static func arm_of(document: AirframeDocument) -> float:
	if document == null:
		return 0.0
	var arm := 0.0
	var counted := mini(document.motors.size(), QUAD_MOTORS)
	for i in counted:
		arm += AirframeDocument.point_of((document.motors[i] as Dictionary).get("position_mm", [0.0, 0.0])).length()
	return arm / counted if counted > 0 else 0.0


## THE ONE SOURCE OF A SHIPPED FRAME'S FLOWN ARM LENGTH: the arm measured off the frame's own drawing, to the thousandth of a
## millimetre (the drawing is stored as float32, which leaves ~1e-5 mm of noise on a round figure), or 0.0 when the frame ships
## no drawing. `PartsCatalog` writes it into `specs.arm_mm` when it loads a frame, so mass, inertia, strength and prop clearance
## all read the drawing's length and the catalogue's can no longer drift from it. The maker's published figure is kept as
## `specs.arm_published_mm` (see `published_arm_note`).
static func drawing_arm_mm(frame_id: String) -> float:
	var path := DesignSession.frame_document_path(frame_id)
	if path == "":
		return 0.0
	if not _arm_cache.has(path):
		var shipped := AirframeDocument.load_from(path)
		_arm_cache[path] = snappedf(arm_of(shipped), 0.001) if not shipped.plates.is_empty() else 0.0
	return float(_arm_cache[path])


static var _arm_cache: Dictionary = {}


## The note the catalogue's published figure is kept as when the drawing measures something else, or "" when they agree.
static func published_arm_note(frame: Dictionary) -> String:
	var specs: Dictionary = frame.get("specs", {})
	if not specs.has("arm_published_mm"):
		return ""
	return "The maker lists %s mm; the drawing measures %s mm; Lothal flies the drawing." % [
		_plain_mm(float(specs["arm_published_mm"])), _plain_mm(float(specs["arm_mm"]))]


static func _plain_mm(mm: float) -> String:
	return ("%.1f" % mm).trim_suffix(".0")


## The document the ARM figures of a catalogue frame are read from, everywhere: the Arms tab, the Shape drawer, the sim's frame
## mode, the crash speed, the warnings and the ranking. When the frame ships a drawing (`DesignSession.frame_document_path`)
## that drawing IS the answer, whole: plates, arms, slots and holes, so an unedited frame and the same frame after a negligible
## edit measure one geometry. Without one it is `from_catalog_frame` (generated arms and plates), and the plates say they are
## assumed (`AirframeDocument.PLATE_SIZE_ASSUMED`) so every figure that rests on them says so. Nothing here is ever weighed:
## the weighed figure the frame flies at is untouched.
static func arm_document(frame: Dictionary) -> AirframeDocument:
	var path := DesignSession.frame_document_path(str(frame.get("part_id", "")))
	if path != "":
		if not _drawing_cache.has(path):
			var d := AirframeDocument.load_from(path).to_dictionary()
			var raw = JSON.parse_string(FileAccess.get_file_as_string(path))
			d["weave_given"] = raw is Dictionary and bool((raw as Dictionary).get("weave_given", false))
			_drawing_cache[path] = d
		var shipped := AirframeDocument.from_dictionary(_drawing_cache[path])
		if not shipped.plates.is_empty():
			# A shipped drawing of a maker's frame: the weave is known only if the file says so.
			return shipped
	return AirframeDocument.from_catalog_frame(frame)


## Whether the frame ships a drawing of its own (so its arm figures are the drawing's, not a generated estimate).
static func has_drawing(frame: Dictionary) -> bool:
	return DesignSession.frame_document_path(str(frame.get("part_id", ""))) != ""


static var _drawing_cache: Dictionary = {}
static var _profile_cache: Dictionary = {}


## The free beam of the frame as fitted (`ArmStrength.profile_of` of `arm_document`), computed once per frame.
static func arm_profile(frame: Dictionary) -> Dictionary:
	var key := str(frame.get("part_id", ""))
	if not _profile_cache.has(key):
		_profile_cache[key] = ArmStrength.profile_of(arm_document(frame), ArmStrength.shared_materials())
	return _profile_cache[key]


## What an edited drawing tells the flown frame about its arm: where it is held, whether that is a guess, and the free beam
## itself (net widths), so the sim's mode and the crash speed use the drawing and not a stand-in.
static func arm_edit_specs(document: AirframeDocument) -> Dictionary:
	var hold := ArmClamp.hold_of(document)
	if not bool(hold["ok"]):
		return {}
	return {"arm_clamp_mm": float(hold["from_centre_mm"]), "arm_clamp_assumed": bool(hold["assumed"]),
		"arm_profile": ArmStrength.profile_of(document, ArmStrength.shared_materials())}


## Where the frame's arm is held, mm from the centre, for a catalogue frame as fitted: `{ok, from_centre_mm, assumed, why}`.
## An edit carries its own (`specs.arm_clamp_mm`), read by `FrameMode`; this is the unedited answer.
static func arm_hold(frame: Dictionary) -> Dictionary:
	var hold := ArmClamp.hold_of(arm_document(frame))
	return {"ok": bool(hold["ok"]), "from_centre_mm": float(hold["from_centre_mm"]),
		"assumed": bool(hold["assumed"]), "why": str(hold["why"])}


## The fitted frame's own document, as generated — what `drawn` is measured against.
static func baseline(frame: Dictionary) -> Dictionary:
	return drawn(AirframeDocument.from_catalog_frame(frame))


## What the designer's edits change about the frame that flies, or `{}` when nothing does (the
## document is the frame as fitted, or cannot be flown). `baseline` is `baseline(frame)`, passed in
## so a caller that asks every frame computes the generated document once per fitted frame.
static func edit_of(frame: Dictionary, document: AirframeDocument, p_baseline: Dictionary) -> Dictionary:
	if frame.is_empty() or document == null or p_baseline.is_empty():
		return {}
	var now := drawn(document)
	if is_replacement(frame, document):
		# A drawing of another frame flies only as a whole four-motor aircraft.
		return _replacement_edit(frame, document, now) if int(now["motors"]) == QUAD_MOTORS else {}
	if int(now["motors"]) == 0:
		return {}
	var delta_g := float(now["mass_g"]) - float(p_baseline["mass_g"])
	var delta_arm := float(now["arm_mm"]) - float(p_baseline["arm_mm"])
	var angles := arm_angles_of(document)
	if absf(delta_g) < MASS_EPSILON_G and absf(delta_arm) < ARM_EPSILON_MM and angles.is_empty():
		return {}
	var published := float(frame.get("mass_g", 0.0))
	var specs: Dictionary = frame.get("specs", {})
	# A frame nobody weighed (published 0) flies as drawn; one somebody weighed keeps the scale.
	var mass := published + delta_g if published > 0.0 else float(now["mass_g"])
	var edit_specs: Dictionary = {}
	# The centre plates' stock, but only when the designer MOVED it from what the frame was generated
	# with: an untouched drawing says nothing the catalogue did not, and the catalogue stays the source.
	var drawn_t := centre_plate_thickness_mm(document)
	var base_t := centre_plate_thickness_mm(AirframeDocument.from_catalog_frame(frame))
	if drawn_t > 0.0 and absf(drawn_t - base_t) > 1.0e-9:
		edit_specs["plate_thickness_mm"] = drawn_t
	edit_specs.merge(arm_edit_specs(document))
	if not angles.is_empty():
		edit_specs["arm_count"] = QUAD_MOTORS
		edit_specs["arm_angles_deg"] = angles
	var out := {
		"part_id": str(frame.get("part_id", "")),
		"mass_g": maxf(mass, MIN_FLOWN_MASS_G),
		"arm_mm": float(specs.get("arm_mm", now["arm_mm"])) + delta_arm,
		"published_mass_g": published,
		"drawn_delta_g": delta_g,
		"specs": edit_specs,
		# Motors drawn beyond (or short of) the four the sim flies: the mass of their arms flies, the motors do not.
		"motors_drawn": int(now["motors"]),
	}
	var added := added_parts(document, int(p_baseline.get("plates", document.plates.size())))
	if not added.is_empty():
		out["added_parts"] = added
	return out


## The arm layout the drawing's four flown motors make, as the sim's angles (degrees clockwise from the nose, `MotorGeometry`),
## or [] when it is the standard X (45/135/225/315), which every frame without angles already flies. Plan space has the nose at
## -v and measures from +u toward +v (`FrameLayouts`), so a sim angle is the plan angle + 90. A Quad I picked in the Shape tab
## used to fly as the X it replaced: only its mass and mean arm reached the build.
## How far a motor may sit from the X's diagonal and still fly as the X: wide, so a stretched or squashed X (the shipped drawings
## are not exact diagonals) keeps flying exactly as before, and only a different layout (a Quad I is 45 degrees off) carries angles.
const X_LAYOUT_TOLERANCE_DEG := 20.0


static func arm_angles_of(document: AirframeDocument) -> Array:
	if document == null or document.motors.size() != QUAD_MOTORS:
		return []
	var angles: Array = []
	for m in document.motors:
		var p := AirframeDocument.point_of((m as Dictionary).get("position_mm", [0.0, 0.0]))
		if p.length() < 1.0e-6:
			return []
		angles.append(snappedf(fposmod(rad_to_deg(atan2(p.y, p.x)) + 90.0, 360.0), 0.001))
	angles.sort()
	var x := [45.0, 135.0, 225.0, 315.0]
	for i in QUAD_MOTORS:
		if absf(float(angles[i]) - x[i]) > X_LAYOUT_TOLERANCE_DEG:
			return angles
	return []


static func _angle_specs(document: AirframeDocument) -> Dictionary:
	var angles := arm_angles_of(document)
	return {} if angles.is_empty() else {"arm_count": QUAD_MOTORS, "arm_angles_deg": angles}


## The plates drawn on top of the frame as fitted (every plate past the ones the drawing opened with), as the mass parts
## they are: `{label, mass_g, position_m [x, y, z], inertia_diag [x, y, z]}` about their own centre of mass, from the plate
## geometry itself (`AirframeProperties`). Build weighs each where it sits, so an added arm or plate moves the centre of
## mass and the inertia, not only the total.
static func added_parts(document: AirframeDocument, base_plates: int) -> Array:
	if document == null:
		return []
	# Added = drawn onto the frame (marked) OR past the drawing's own plate count (a saved document from before plates were marked).
	# The count alone is wrong once an original plate is deleted: the new plate then lands INSIDE the baseline number.
	var added_plates: Array = []
	for i in document.plates.size():
		if i >= base_plates or (document.plates[i] as Dictionary).has(AirframeDocument.PLATE_ADDED):
			added_plates.append(document.plates[i])
	if added_plates.is_empty():
		return []
	var only := AirframeDocument.from_dictionary(document.to_dictionary())
	only.plates = added_plates
	only.hardware = []
	only.pads = []
	only.straps = []
	only.motors = []
	var props := AirframeProperties.compute(only, AirframePanel.materials())
	if props.total_mass_kg <= 0.0:
		return []
	return [{
		"label": "Added to the frame",
		"mass_g": props.total_mass_g(),
		"position_m": [props.cg_m.x, props.cg_m.y, props.cg_m.z],
		"inertia_diag": [props.i_xx, props.i_yy, props.i_zz],
	}]


## What a drawing with a different number of motors than the four the sim flies means for the aircraft, in words: "" when it
## has four. The weight of everything drawn flies; a motor beyond the four is drawn only.
static func motor_note(motors: int) -> String:
	if motors == QUAD_MOTORS or motors <= 0:
		return ""
	if motors > QUAD_MOTORS:
		var extra := motors - QUAD_MOTORS
		var which := "motor %d" % motors if extra == 1 else "motors %d to %d" % [QUAD_MOTORS + 1, motors]
		return "The sim flies four motors, so %s %s drawn but not flown. The weight of everything you added does fly." \
			% [which, "is" if extra == 1 else "are"]
	return "The sim flies four motors and this drawing has %d, so the aircraft still flies four motors on the arm length shown." % motors


## The stock the drawing's centre plates (bottom and top) are cut from, mm: the thinnest, because the
## stack sandwich is only as tall as the thinnest plate that clamps it. 0 when the drawing has no
## such plate, which Build reads as "the frame states nothing" and answers with the lumped body box (no plate model).
static func centre_plate_thickness_mm(document: AirframeDocument) -> float:
	if document == null:
		return 0.0
	var thinnest := INF
	for plate in document.plates:
		var role := str(plate.get("role", ""))
		if role != AirframeDocument.ROLE_BOTTOM and role != AirframeDocument.ROLE_TOP:
			continue
		var t := AirframeDocument.plate_thickness_mm(plate)
		if t > 0.0:
			thinnest = minf(thinnest, t)
	return 0.0 if thinnest == INF else thinnest


## The frame the physics reads: `frame` with the edit's mass and arm, marked so every caller can
## tell a flown estimate from a weighed figure. `frame` itself is never mutated — it is the
## catalogue's dictionary, shared by every build in the process.
static func apply(frame: Dictionary, edit: Dictionary) -> Dictionary:
	if edit.is_empty() or frame.is_empty() or str(edit.get("part_id", "")) != str(frame.get("part_id", "")):
		return frame
	var out := frame.duplicate(true)
	out["mass_g"] = float(edit["mass_g"])
	if not (out.get("specs") is Dictionary):
		out["specs"] = {}
	(out["specs"] as Dictionary)["arm_mm"] = float(edit["arm_mm"])
	# A REPLACEMENT (another frame drawn in the designer) also carries the specs it can measure and
	# its own name, so no warning quotes the fitted catalogue frame's clearance or drilling about a
	# frame that is not on the bench. See `_replacement_edit`.
	if edit.has("name"):
		out["name"] = str(edit["name"])
	for key in (edit.get("specs", {}) as Dictionary):
		(out["specs"] as Dictionary)[key] = (edit["specs"] as Dictionary)[key]
	if edit.get("catalog") is Dictionary:
		out["catalog"] = (edit["catalog"] as Dictionary).duplicate(true)
	out["drawn_edit"] = edit.duplicate(true)
	return out


## The arm as DRAWN, for anything made to fit it (the printed arm guard): `{thickness_mm, tip_width_mm}` from the drawing's own free
## beam (an edit's, else the shipped drawing's), or `{}` for a frame nothing draws, whose arm is only the catalogue's figure.
## The catalogue's `arm_width_mm` is the width at the ROOT and its thickness is the generator's input; the drawing is what is cut.
static func drawn_arm_section(frame: Dictionary) -> Dictionary:
	var specs: Dictionary = frame.get("specs", {})
	var profile: Dictionary = specs.get("arm_profile", {}) if specs.get("arm_profile") is Dictionary else {}
	if profile.is_empty() and has_drawing(frame):
		profile = arm_profile(frame)
	if profile.is_empty():
		return {}
	# The NET width at the motor end, the figure the Arms tab quotes ("24.8 -> 21.5 mm"), so the page and the sleeve agree.
	var widths: Array = profile.get("b_m", [])
	if widths.is_empty() or float(profile.get("thickness_m", 0.0)) <= 0.0:
		return {}
	return {"thickness_mm": float(profile["thickness_m"]) * 1000.0, "tip_width_mm": float(widths[widths.size() - 1]) * 1000.0}


## A length in millimetres as whole millimetres, rounded half up after cutting the float noise (87.5 is 88 whether it arrived as
## 87.49999 or 87.50001), so every page that quotes the same arm says the same number.
static func round_mm(mm: float) -> String:
	return "%d" % int(floorf(mm + 0.5 + 1.0e-4))



## What a tube-arm frame's arms are, from the frame's own arm model: "round tube 30 mm OD x 1.5 mm wall, 600 mm, 122 g each
## and an 86 g joint on each". "" for a frame with no tube arm. The plan editor draws and weighs a frame as flat plates, so
## for a tube frame its plate figures (arms 3377 g on the X8) are not the arms'; this is the arm's own figure.
static func tube_arm_text(frame: Dictionary) -> String:
	var model: Dictionary = frame.get("arm_model", {})
	if not (ArmSection.is_set(model) and ArmSection.problems(model).is_empty()):
		return ""
	var first: Dictionary = ArmSection.segments_of(model)[0]["section"]
	if String(first.get("kind", "")) == ArmSection.KIND_PLATE:
		return ""
	var mat := ArmSection.resolve_material(model, FrameMaterials.load_default())
	var text := "%s, %.0f mm" % [ArmSection.section_text(first), ArmSection.length_mm(model)]
	if bool(mat["ok"]):
		text += ", %.0f g each" % (ArmSection.mass_kg(model, float(mat["density_kg_m3"])) * 1000.0)
	var joint_g := ArmJoint.mass_per_arm_kg(model) * 1000.0
	if joint_g > 0.0:
		text += " and %.0f g of joint on each" % joint_g
	return text


## What a tube-arm frame's arms weigh, from the frame's own arm model and nowhere else: `{count, each_g, joint_g, total_g}` with
## `each_g` the tube and `joint_g` the hinge or clamp on each arm, `total_g` all of them; `{}` for a plate frame. The plan editor
## draws and weighs a tube frame's arms as flat plates (on the X8 four plates of 3377 g against these 832 g), so every place that
## would quote the arms' mass or call them the largest part of a tube frame asks HERE.
static func tube_arm_figures(frame: Dictionary) -> Dictionary:
	if tube_arm_text(frame) == "":
		return {}
	var model: Dictionary = frame["arm_model"]
	var mat := ArmSection.resolve_material(model, FrameMaterials.load_default())
	if not bool(mat["ok"]):
		return {}
	var count := MotorLayout.geometry_from_specs(frame.get("specs", {})).count
	var each_g := ArmSection.mass_kg(model, float(mat["density_kg_m3"])) * 1000.0
	var joint_g := ArmJoint.mass_per_arm_kg(model) * 1000.0
	var hub: Dictionary = ArmHub.mass(model, FrameMaterials.load_default())
	return {"count": count, "each_g": each_g, "joint_g": joint_g, "mass_tag": tube_mass_tag(model, mat), # Summed from the figures as printed ("122 g each", "86 g on each") so a reader can check the total by hand.
		"total_g": float(count) * (roundf(each_g) + roundf(joint_g)),
		"hub_g": float(hub.get("mass_g", 0.0))}


## The tag on a tube's mass (item 9c): the weakest of its inputs, never stronger than "derived". Its inputs are the tube's sizes
## (outside diameter, wall: the model's own tier, "estimated" on a built-in frame whose tube nobody specified) and the material's
## density (its row's tier). A mass worked out from an assumed tube is an estimate, not a derived figure.
static func tube_mass_tag(model: Dictionary, mat: Dictionary) -> String:
	var tags: Array = [SourceTag.DERIVED, _tier_tag(ArmSection.owner_tier(model)), _tier_tag(str(mat.get("provenance", "")))]
	var weakest := SourceTag.MEASURED
	for t in tags:
		if SourceTag.STRENGTH.find(t) < SourceTag.STRENGTH.find(weakest):
			weakest = t
	return weakest


## A size or material tier as a tag: the builder's own numbers ("yours") are the inputs as given, so they do not weaken the calculation.
static func _tier_tag(tier: String) -> String:
	match tier:
		"measured":
			return SourceTag.MEASURED
		"published", "sourced":
			return SourceTag.SOURCED
		"yours", "derived":
			return SourceTag.DERIVED
		"estimated", "estimate":
			return SourceTag.ESTIMATE
	return SourceTag.NOT_SOURCED


static func is_edited(frame: Dictionary) -> bool:
	return frame.has("drawn_edit")


## The Frame row's number: the weighed figure as it stands, or the flown estimate with its `~`.
static func row_mass_text(frame: Dictionary) -> String:
	if frame.is_empty():
		return ""
	var grams := roundi(float(frame.get("mass_g", 0.0)))
	return "~%d g" % grams if is_edited(frame) else "%d g" % grams


## What the Frame page says flies, beside the drawn mass — the line that explains why the two
## numbers differ. "110 g, as weighed" / "~98 g: 110 weighed − 12 drawn".
static func flown_text(frame: Dictionary) -> String:
	if frame.is_empty():
		return "—"
	if not is_edited(frame):
		return "%d g, as weighed" % roundi(float(frame.get("mass_g", 0.0)))
	var edit: Dictionary = frame["drawn_edit"]
	var published := float(edit.get("published_mass_g", 0.0))
	if published <= 0.0:
		return "~%d g, as drawn" % roundi(float(frame["mass_g"]))
	var delta := roundi(float(edit.get("drawn_delta_g", 0.0)))
	return "~%d g: %d weighed %s %d drawn" % [roundi(float(frame["mass_g"])), roundi(published),
		"+" if delta >= 0 else "−", absi(delta)]


## The Frame row's warning when the document in the designer is not a frame the sim can fly, so it
## is NOT what the aircraft is flying. Null when it is (or when there is no document).
static func unflown_warning(document: AirframeDocument) -> BuildWarning:
	if document == null or document.motors.size() == QUAD_MOTORS or document.motors.is_empty():
		return null
	var w := BuildWarning.limiting(&"drawn_frame_not_flown",
		"The frame in the designer has %d motors. %s" % [document.motors.size(), motor_note(document.motors.size())],
		{"motors": document.motors.size()})
	return w


# ---------------------------------------------------------------------------
# A different frame drawn in the designer (a REPLACEMENT, not an edit)
# ---------------------------------------------------------------------------
##
## The delta rule above is right for an EDIT: a document generated from the fitted frame and then
## changed, where the scale's reading of the real part is still the best number and the drawing
## only says what moved. It is wrong for a frame drawn from scratch or opened off the shelf (a
## 3" printed quad on a build whose rail says 5" freestyle): "110 g weighed + (drawn − 5" generated)"
## is the catalogue frame's mass wearing the drawing's clothes. A saved build is where that stops
## being a session's curiosity — the projects list would weigh one frame and the room draw another.
##
## So a document whose id is not the fitted frame's flies AS DRAWN: its own mass, its own arm, and
## every spec the geometry states (prop clearance from the motor spacing, the motor and stack
## drilling from the holes). A spec the drawing does not state comes out "" rather than the
## catalogue's, and `Build.warnings` already reads an empty stack pattern as "nothing to compare".

## Whether `document` is a different frame from `frame` (drawn or opened, not generated from it).
static func is_replacement(frame: Dictionary, document: AirframeDocument) -> bool:
	return document != null and document.id != str(frame.get("part_id", ""))


static func _replacement_edit(frame: Dictionary, document: AirframeDocument,
		now: Dictionary) -> Dictionary:
	var mass := float(now["mass_g"])
	return {
		"part_id": str(frame.get("part_id", "")),
		"mass_g": maxf(mass, MIN_FLOWN_MASS_G),
		"arm_mm": float(now["arm_mm"]),
		# Nobody weighed it: `flown_text` says "as drawn", and the delta is the whole drawing.
		"published_mass_g": 0.0,
		"drawn_delta_g": mass,
		"drawn_id": document.id,
		"name": document.name if document.name != "" else "Drawn frame",
		"specs": {
			"max_prop_inches": max_prop_inches(document),
			"motor_mount": motor_mount_of(document),
			"stack_mount": stack_mount_of(document),
			# 0 when the drawing has no centre plate: stated as "nothing", so the fitted catalogue
			# frame's thickness is not inherited by a frame it does not describe.
			"plate_thickness_mm": centre_plate_thickness_mm(document),
		}.merged(arm_edit_specs(document)).merged(_angle_specs(document)),
		# And its own browsing block. Left as the fitted frame's, a 3" PA12 drawing was described as
		# "5\"" and "carbon fibre 3K" by the Frame and Arms rows and drawn in carbon. The material is
		# the drawing's; the size class is a published label nobody published for a drawing, so it is
		# "" and the Frame row names the frame instead of guessing a class off its clearance.
		"catalog": {
			"material": material_name_of(document),
			"size_class": "",
			"frame_type": "",
		},
	}


## The drawing's material by name ("PA12 (SLS nylon)"), or its id when the library does not know it.
static func material_name_of(document: AirframeDocument) -> String:
	var record := AirframePanel.materials().get_material(document.material_id)
	return str(record.get("name", document.material_id))


## The largest prop whose discs do not touch: the closest pair of motors, centre to centre, in
## inches. Tip-to-tip touching, with no margin and no plate in the way — the optimistic bound, so a
## prop over it certainly strikes; one under it may still clip a plate corner (FrameWarnings').
static func max_prop_inches(document: AirframeDocument) -> float:
	var closest := INF
	for i in document.motors.size():
		var a := AirframeDocument.point_of((document.motors[i] as Dictionary).get("position_mm", [0.0, 0.0]))
		for j in range(i + 1, document.motors.size()):
			var b := AirframeDocument.point_of((document.motors[j] as Dictionary).get("position_mm", [0.0, 0.0]))
			closest = minf(closest, a.distance_to(b))
	return closest / 25.4 if closest < INF else 0.0


## Hole centres on every flat plate (an upright plate's holes are not in plan), one per place —
## a unibody drawn as arms over a bottom plate cuts the same hole twice.
const HOLE_MATCH_MM := 0.2


static func _hole_centres(document: AirframeDocument) -> Array:
	var out: Array = []
	for plate in document.plates:
		if AirframeDocument.is_upright(plate):
			continue
		for hole in AirframeDocument.plate_holes(plate):
			var points := hole as PackedVector2Array
			if points.is_empty():
				continue
			var sum := Vector2.ZERO
			for point in points:
				sum += point
			var centre := sum / points.size()
			var seen := false
			for other in out:
				if (other as Vector2).distance_to(centre) < HOLE_MATCH_MM:
					seen = true
					break
			if not seen:
				out.append(centre)
	return out


## The motor bolt pattern as the catalogue names it ("12x12"): the four holes nearest each motor,
## on one circle and centred on it. "" when any motor's four disagree with the others' or do not
## form a pattern — a drawing that does not state its drilling plainly is not guessed at.
static func motor_mount_of(document: AirframeDocument) -> String:
	var holes := _hole_centres(document)
	var found := ""
	for motor in document.motors:
		var at := AirframeDocument.point_of((motor as Dictionary).get("position_mm", [0.0, 0.0]))
		var near: Array = []
		for centre in holes:
			var r := (centre as Vector2).distance_to(at)
			if r > 1.5 and r < 20.0:
				near.append(centre)
		if near.size() < 4:
			return ""
		near.sort_custom(func(a, b) -> bool: return (a as Vector2).distance_to(at) < (b as Vector2).distance_to(at))
		var four := near.slice(0, 4)
		var radius := (four[0] as Vector2).distance_to(at)
		var middle := Vector2.ZERO
		for centre in four:
			if absf((centre as Vector2).distance_to(at) - radius) > HOLE_MATCH_MM:
				return ""
			middle += centre
		if (middle / 4.0).distance_to(at) > HOLE_MATCH_MM:
			return ""
		var name := _pattern_name(radius * sqrt(2.0))
		if found != "" and name != found:
			return ""
		found = name
	return found


## The stack pattern on the stack mount's centre (the origin when the drawing marks none): the
## smallest square of four holes centred there. "" when there is none.
static func stack_mount_of(document: AirframeDocument) -> String:
	var at := Vector2.ZERO
	for mount in document.payload_mounts:
		if str((mount as Dictionary).get("id", "")) == "stack":
			at = AirframeDocument.point_of((mount as Dictionary).get("position_mm", [0.0, 0.0]))
	var holes := _hole_centres(document)
	var best := INF
	for centre in holes:
		var d := (centre as Vector2) - at
		var h := absf(d.x)
		if h < 1.0 or absf(absf(d.y) - h) > HOLE_MATCH_MM or 2.0 * h >= best:
			continue
		var corners := 0
		for corner in [Vector2(h, h), Vector2(-h, h), Vector2(h, -h), Vector2(-h, -h)]:
			for other in holes:
				if (other as Vector2).distance_to(at + (corner as Vector2)) < HOLE_MATCH_MM:
					corners += 1
					break
		if corners == 4:
			best = 2.0 * h
	return _pattern_name(best) if best < INF else ""


## 12.0 -> "12x12", 30.5 -> "30.5x30.5": the catalogue's spelling, to the tenth.
static func _pattern_name(pitch_mm: float) -> String:
	var tenths := roundi(pitch_mm * 10.0)
	var text := "%d" % roundi(tenths / 10.0) if tenths % 10 == 0 else "%.1f" % (tenths / 10.0)
	return "%sx%s" % [text, text]
