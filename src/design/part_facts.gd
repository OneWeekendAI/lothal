class_name PartFacts
extends RefCounted
## The inspector's rows for one picked address: what it is, what it weighs, where the number comes
## from and how far to trust it. Every number is read from somewhere that already exists: the
## catalog part the session has fitted (mass_g, source), the session's `Build` (wiring), the frame's
## generated `AirframeDocument` through `FrameHardware` (standoff and screw grams), or the drawn
## model's own pick shape (hole and pocket sizes, labelled as drawn). Nothing here invents a figure.
##
## Rows are [label, value] pairs; the first row is always the name.

const SLOT_CATEGORIES := {"battery": ["battery"], "camera": ["camera"],
	"stack": ["flight_controller", "esc"], "antennas": ["antenna", "vtx"], "motor": ["motor"],
	"prop": ["propeller"], "gps": ["gps"], "aio": ["flight_controller"]}
## Words in a catalog `source` that mean "a class-typical figure, not one product's".
const TYPICAL_WORDS := ["representative", "class-typical", "typical", "assumed", "estimate", "placeholder"]


## How far to trust a catalog part's numbers, from its own source line.
static func confidence(source: String) -> String:
	var s := source.to_lower()
	if s.strip_edges() == "":
		return "unknown"
	for w in TYPICAL_WORDS:
		if s.contains(w):
			return "typical (not one product)"
	return "published"


## Confidence of any catalog part record. A frame answers from its provenance (so a typed class mass is "yours",
## not "published"); every other part reads its source line as it always did.
static func part_confidence(part: Dictionary) -> String:
	if String(part.get("category", "")) == "frame":
		return provenance_label(frame_provenance(part))
	# A battery answers from its per-figure tags too: a named product with an estimated resistance is still that product.
	if String(part.get("category", "")) == "battery" and part.has("provenance"):
		for key in ["mah", "c_rating", "mass_g"]:
			var p: Variant = (part["provenance"] as Dictionary).get(key)
			if p is Dictionary and String((p as Dictionary).get("tag", "")) == SourceTag.SOURCED:
				return "published"
		return "typical (not one product)"
	return confidence(String(part.get("source", "")))


## The text a person reads for a part's source: the record's plain `source_display` when it has one, else its `source` with the
## maintainer references filtered out. The original `source` is never altered (the confidence reading is taken from it).
static func shown_source(part: Dictionary) -> String:
	var shown := String(part.get("source_display", "")).strip_edges()
	return shown if shown != "" else Tpl.user_text(String(part.get("source", "")))


static func _short(source: String) -> String:
	var s := source.strip_edges()
	var cut := s.find(";")
	if cut > 0:
		s = s.substr(0, cut)
	return s if s.length() <= 90 else s.substr(0, 87) + "..."


## The rows for `address`. `box` is the address's model-space box (holes and pockets are sized by it).
static func rows(address: String, session: DesignSession, catalog: PartsCatalog,
		box: AABB = AABB()) -> Array:
	var out: Array = [["", PickRegistry.display_name(address)]]
	var p := address.split("/")
	if p.size() < 2:
		return out
	if p[0] == "part":
		if p[1] == "wires":
			var b := session.build(catalog)
			if b != null:
				out.append(["Mass", "%.1f g" % b.harness_mass_g()])
			out.append(["Source", "harness weight from wire gauge and length"])
			out.append(["Confidence", "computed"])
			return out
		for cat in SLOT_CATEGORIES.get(p[1], []):
			_part_rows(out, cat, session, catalog)
		return out
	var frame := catalog.get_part(String(session.selection.get("frame", "")))
	var specs: Dictionary = frame.get("specs", {})
	# The mass that flies: the edited frame's when the drawing has been changed (the label on the drone reads the same
	# build), the catalogue's otherwise. The catalogue record alone read 110 g under a 113 g label after an arm was lengthened.
	var flying_build := session.build(catalog)
	if flying_build != null and not flying_build.frame.is_empty():
		frame = frame.duplicate()
		frame["mass_g"] = flying_build.frame_mass_g()
	match p[1]:
		"plate", "body":
			out.append(["Thickness", "%.1f mm" % float(specs.get("plate_thickness_mm", 0.0))])
			_frame_rows(out, frame)
		"arm", "arms":
			out.append_array(arm_rows(frame))
			out.append_array(tube_rows(frame, session.build(catalog)))
			_frame_rows(out, frame)
		"joint":
			out.append_array(tube_rows(frame, session.build(catalog), "joint"))
			_frame_rows(out, frame)
		"hub":
			out.append_array(tube_rows(frame, null, "hub"))
			_frame_rows(out, frame)
		"pad":
			out.append(["Motor mount", String(specs.get("motor_mount", "n/a"))])
			_frame_rows(out, frame)
		"standoff", "screw":
			var doc := AirframeDocument.from_catalog_frame(frame)
			var kind := "standoff_round" if p[1] == "standoff" else "screw"
			var items := FrameHardware.standoffs(doc) if p[1] == "standoff" else FrameHardware.items_of_kind(doc, kind)
			if items.is_empty():
				out.append(["Mass", "n/a (no bolted joint in the frame document)"])
			else:
				var item: Dictionary = items[items.size() - 1]
				var g := FrameHardware.item_mass_g(item, FrameMaterials.load_default())
				out.append(["Mass", "%.2f g each" % g])
				out.append(["Material", String(item.get("material_id", "")).replace("_", " ")])
			out.append(["Source", "frame document hardware, geometry x density (FrameHardware)"])
			out.append(["Confidence", "computed"])
		"tail_mount":
			out.append(["Material", "TPU (printed)"])
			out.append(["Source", "drawn model; not in the frame's mass"])
			out.append(["Confidence", "drawn model"])
		"hole", "pocket":
			var mm := box.size * 1000.0
			var across := maxf(mm.x, mm.z)
			var narrow := minf(mm.x, mm.z)
			if p[1] == "hole":
				out.append(["Diameter", "%.1f mm" % across])
			else:
				out.append(["Size", "%.1f x %.1f mm" % [across, narrow]])
			out.append(["Through", "%.1f mm" % mm.y])
			out.append(["Source", "drawn model (tools/blender/build_drone.py)"])
			out.append(["Confidence", "drawn model, not the frame document"])
	return out


static func _part_rows(out: Array, cat: String, session: DesignSession, catalog: PartsCatalog) -> void:
	var id := String(session.selection.get(cat, ""))
	if id == "":
		return
	var part := catalog.get_part(id)
	if part.is_empty():
		return
	var src := String(part.get("source", ""))
	if out.size() > 1:
		out.append(["", ""])
	out.append(["Part", String(part.get("name", id))])
	out.append(["Mass", "%.1f g" % float(part.get("mass_g", 0.0))])
	out.append(["Source", _short(src)])
	out.append(["Confidence", battery_confidence(part) if cat == "battery" else confidence(src)])


## A pack's confidence line, read from the tags its own battery card shows, so the two cannot disagree.
static func battery_confidence(part: Dictionary) -> String:
	var card := BatteryCard.for_pack(part)
	var tags: Array = []
	for f in card.table.facts():
		if String(f["label"]) != "Cells in series":
			tags.append(String(f["tag"]))
	card.free()
	if tags.has("") or tags.has(SourceTag.UNTAGGED):
		return "yours"
	var soft := tags.has(SourceTag.ESTIMATE) or tags.has(SourceTag.NOT_SOURCED)
	if tags.has(SourceTag.SOURCED) or tags.has(SourceTag.MEASURED):
		return "published, with some estimates" if soft else "published"
	if not BatteryCard.is_designed(part):
		return "typical (not one product)"
	if not tags.has(SourceTag.DERIVED):
		return "estimated"
	return "worked out, with some estimates" if soft else "worked out"


## The arm's rows. A tube model reads "Arm: round tube 30.0 OD x 1.5 wall x 620 mm, <material>"; a plate arm with
## both catalog dimensions reads width x thickness; anything else says "Arm section: not set". Never a zero.
static func arm_rows(frame: Dictionary) -> Array:
	var model: Dictionary = frame.get("arm_model", {})
	if ArmSection.is_set(model) and ArmSection.problems(model).is_empty():
		var mat := ArmSection.resolve_material(model, FrameMaterials.load_default())
		var text := ArmSection.summary(model)
		if String(mat["name"]) != "":
			text += ", %s" % mat["name"]
		if ArmSection.owner_tier(model) == "estimated":
			text += " (estimated)"
		return [["Arm", text]]
	var specs: Dictionary = frame.get("specs", {})
	var w := float(specs.get("arm_width_mm", 0.0))
	var t := float(specs.get("arm_thickness_mm", 0.0))
	if w > 0.0 and t > 0.0:
		return [["Arm", "%.0f x %.1f mm (width x thickness, the catalogue's; the drawing may differ)" % [w, t]]]
	if t > 0.0:
		return [["Arm", "%.1f mm thick (the catalogue's; width not set)" % t]]
	return [["Arm section", "not set"]]


## Where a frame's numbers come from: published | typical | yours | derived | unknown. A frame carrying a
## `provenance` field says so itself. An older record (written before the field) is migrated here, not rewritten:
## a custom class frame names its mass basis in its own source line, a hand-made custom frame is the builder's,
## and a catalog frame is read from its source prose as it always was.
static func frame_provenance(frame: Dictionary) -> String:
	var explicit := String(frame.get("provenance", ""))
	if explicit in ["published", "typical", "yours", "derived", "unknown"]:
		return explicit
	var kind := String((frame.get("catalog", {}) as Dictionary).get("frame_type", ""))
	var src := String(frame.get("source", ""))
	if kind == "custom class":
		return "yours" if src.contains("the mass you entered") else "derived"
	if kind == "custom":
		return "yours"
	var c := confidence(src)
	return "typical" if c.begins_with("typical") else c


static func provenance_label(provenance: String) -> String:
	match provenance:
		"typical": return "typical (not one product)"
		"yours": return "yours (you entered it)"
		"derived": return "derived from geometry"
	return provenance


## Tube-arm rows with each number's tier (tube-arm spec section 8): joints, hub, first mode, strength. `only` limits them to
## "joint" or "hub". Empty for a plate arm. `build` gives the tip mass and the load; null leaves the mode and strength out.
static func tube_rows(frame: Dictionary, build: Build, only := "") -> Array:
	var model: Dictionary = frame.get("arm_model", {})
	var out: Array = []
	if not (ArmSection.is_set(model) and ArmSection.problems(model).is_empty()):
		return out
	var mats := FrameMaterials.load_default()
	if only in ["", "joint"]:
		for j in ArmJoint.joints_of(model):
			var where := "root" if float(j["station_mm"]) == 0.0 else "%.0f mm" % float(j["station_mm"])
			var text := "%s, %.0f g (%s)" % [String(j["kind"]).replace("_", " "), float(j.get("mass_g", 0.0)), ArmSection.owner_tier(model)]
			text += ", stiffness %s" % ("%s rad per N.m (yours)" % String.num(float(j["compliance"]), 6) if ArmJoint.has_compliance(j) else "not given (characteristic guess)")
			text += ", rated %s" % ("%.1f N.m (yours)" % float(j["rated_moment_nm"]) if j.has("rated_moment_nm") else "not given: not checked")
			out.append(["Joint, " + where, text])
	if only in ["", "hub"]:
		var hub: Variant = model.get("hub", null)
		if hub is Dictionary and not (hub as Dictionary).is_empty():
			var h := ArmHub.mass(model, mats)
			var basis := "yours (you entered it)" if String(h["basis"]) == "yours" else "derived from plates, standoffs and clamp seats"
			if ArmSection.owner_tier(model) == "estimated":
				basis = "estimated, inside the frame mass"
			var miss := "" if ArmSection.owner_tier(model) == "estimated" or (h["missing"] as Array).is_empty() else " (not counted: %s)" % ", ".join(h["missing"])
			out.append(["Hub", "%.0f g, %s%s" % [float(h["mass_g"]), basis, miss]])
	if only == "" and build != null and build.absent.is_empty() and bool(ArmSection.resolve_material(model, mats)["ok"]):
		var free := ArmSection.free_of_frame(frame)
		var a := TubeBeam.analyse(free, mats, VibrationModel.tube_tip_mass_kg(build))
		out.append(["Mode", "%.0f Hz first bending mode, %s%s" % [float(a["resonance_hz"]), a["tier"], " (assumes an ideally clamped root)" if bool(a["root_fixity_guess"]) else ""]])
		# The load is stated in the row: this drone's own peak thrust shared by its arms, every motor on the arm counted.
		var per_arm_n := float(build.peak_thrust()["thrust_n"]) / float(maxi(build.geometry.count, 1))
		var srows := TubeBeam.strength(free, mats, per_arm_n)
		if not srows.is_empty() and bool(srows[0]["strength_known"]):
			out.append(["Strength", "at this drone's full throttle, %.0f N per arm: safety factor %.1f at the root (%s), tensile-based: no flexural data exists" % [per_arm_n, float(srows[0]["safety_factor"]), srows[0]["tier"]]])
	return out


## The two lines that say where the tube is held: the hub plates' reach and the length the bending figures use. When the hub does not
## state its radius the present length is kept and the first line says it is not sourced.
static func held_rows(frame: Dictionary) -> Array:
	var model: Dictionary = frame.get("arm_model", {})
	var hold := ArmSection.hold_of_frame(frame)
	var tier := "estimate" if ArmSection.owner_tier(model) == "estimated" else "yours"
	if not bool(hold["known"]):
		return [["Held by the centre plates", "where the arm is held is not sourced"],
			["Free length used for bending", "%.0f mm (the whole tube, from the centre)" % float(hold["tube_mm"])]]
	if bool(hold["inside_hub"]):
		return [["Held by the centre plates", "%.0f mm (%s)" % [float(hold["hub_mm"]), tier]],
			["Free length used for bending", "none: the hub covers the whole tube"]]
	return [["Held by the centre plates", "%.0f mm (%s)" % [float(hold["bend_root_mm"]), tier]],
		["Free length used for bending", "%.0f mm" % float(hold["free_mm"])]]


## The Arms tab's tube block: [label, value] rows for section, segments, joints, hub, first mode and strength, each number with
## its tier. [] for a plate arm. Never a zero: what cannot be computed says "not computed" or "not checked" and why.
static func tube_panel_rows(frame: Dictionary, build: Build) -> Array:
	var model: Dictionary = frame.get("arm_model", {})
	if not (ArmSection.is_set(model) and ArmSection.problems(model).is_empty()):
		return []
	var mats := FrameMaterials.load_default()
	var mat := ArmSection.resolve_material(model, mats)
	var segs := ArmSection.segments_of(model)
	var out: Array = []
	var mat_text := "%s (%s)" % [String(mat["name"]), String(mat["provenance"])] if bool(mat["ok"]) else "material not set"
	out.append(["Section", "%s, %.0f mm, %s" % [ArmSection.section_text(segs[0]["section"]), ArmSection.length_mm(model), mat_text]])
	var tapered := false
	for sg in segs:
		tapered = tapered or (sg as Dictionary).has("section_end")
	var seg_text := "1 uniform segment"
	if segs.size() > 1 or tapered:
		var lens: Array[String] = []
		for sg in segs:
			lens.append("%.0f" % float(sg["length_mm"]))
		seg_text = "%d %s segments (%s mm)" % [segs.size(), "tapered" if tapered else "stepped", ", ".join(lens)]
	out.append(["Segments", seg_text])
	var joints := tube_rows(frame, null, "joint")
	var jt: Array[String] = []
	for j in joints:
		jt.append("%s: %s" % [String(j[0]).trim_prefix("Joint, "), j[1]])
	out.append(["Joints", "none" if jt.is_empty() else "; ".join(jt)])
	var hub := tube_rows(frame, null, "hub")
	out.append(["Hub", String(hub[0][1]) if not hub.is_empty() else "not set"])
	out.append_array(held_rows(frame))
	if build == null or not build.absent.is_empty() or not bool(mat["ok"]):
		out.append(["1st mode", "not computed (no complete build to hang on the arm)"])
		out.append(["Strength", "not computed (no complete build to load the arm)"])
		return out
	var free := ArmSection.free_of_frame(frame)
	var a := TubeBeam.analyse(free, mats, VibrationModel.tube_tip_mass_kg(build))
	out.append(["1st mode", "%.0f Hz, %s%s" % [float(a["resonance_hz"]), a["tier"], " (assumes an ideally clamped root)" if bool(a["root_fixity_guess"]) else ""]])
	var per_arm_n := float(build.peak_thrust()["thrust_n"]) / float(maxi(build.geometry.count, 1))
	var srows := TubeBeam.strength(free, mats, per_arm_n)
	if srows.is_empty() or not bool(srows[0]["strength_known"]):
		out.append(["Strength", "not checked (this material has no strength figure) (%s)" % String(mat["provenance"])])
	else:
		out.append(["Strength", "at this drone's full throttle, %.0f N per arm: safety factor %.1f at the root (%s), tensile-based: no flexural data exists" % [per_arm_n, float(srows[0]["safety_factor"]), srows[0]["tier"]]])
	return out


static func _frame_rows(out: Array, frame: Dictionary) -> void:
	out.append(["Frame", String(frame.get("name", ""))])
	out.append(["Frame mass", "%.1f g (whole frame)" % float(frame.get("mass_g", 0.0))])
	out.append(["Source", _short(shown_source(frame))])
	out.append(["Confidence", provenance_label(frame_provenance(frame))])
