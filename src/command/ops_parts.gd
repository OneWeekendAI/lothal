class_name OpsParts
extends RefCounted
## The part designers and their libraries (area A4): the prop, motor and pack designers' Save / Save as / Delete, the
## pack charge, and the drawn-blade library. Registered like every area (see Ops for how to add one). All are kind store
## ops (they write the custom-parts file, the pack-charge file or the blade folder; never the open project).
##
## A DESIGN is sent whole, as the designer holds it, so every parameter the room has is in the call:
##   * prop:  `document` (a PropellerDocument dictionary: diameter, pitch, blades, chord, twist, material ...) plus
##            hub_g / hub_assumed / heavy_mg, the three figures the designer keeps beside it;
##   * motor: `design` {name, size, kv, poles, magnet, shaft_mm, mount, overrides} (MotorDesign's fields);
##   * pack:  `design` {name, series, parallel, cell_id | cell, connector_family, custom_connector, lead_awg,
##            lead_length_mm, legacy_specs, legacy_mass_g} (PackDesign's fields; pack_design_args builds it).
## `part_id` names the saved part being edited ("" = a new one); `as_copy` is Save as (a new part, never touching the
## one opened; an unchanged name becomes "<name> copy"). The refusals are the documents' own, in their words.
##
## The UI's designers hold their open stores and charge and pass them in OpCtx (motor_store, pack_store, charge,
## materials, motor_cfg) so their in-memory copies stay in step; MCP leaves those null and loads from the paths.


static func _a(type: String, description: String, required := false) -> Dictionary:
	return {"type": type, "required": required, "description": description}


static func _fail(message: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"error": message}
	out.merge(extra)
	return out


static func register() -> void:
	# --- props ---
	Ops.register({"name": "save_prop", "area": "designers", "kind": "store", "target": "none",
		"description": "Save a drawn prop (the prop designer's Save / Save as) to the custom parts file. `document` is a PropellerDocument dictionary (get_library... / the designer's own); hub_g is the hub's grams. part_id edits a saved prop, as_copy saves a new one.",
		"args": {"document": _a("object", "the drawn blade's PropellerDocument dictionary", true), "hub_g": _a("number", "hub grams, added to the blades", true),
			"hub_assumed": _a("boolean", "the hub grams are still the estimate (default false)"), "heavy_mg": _a("number", "heavy-blade structure input, mg (default the document's own default)"),
			"part_id": _a("string", "the saved prop being edited (\"\" = new)"), "as_copy": _a("boolean", "Save as: a new prop; an unchanged name becomes \"<name> copy\"")},
		"apply": OpsParts._save_prop, "parity": {"fixture": "designs", "args": {"document": "$PROP_DOC", "hub_g": 1.5, "heavy_mg": 12.0}}})
	Ops.register({"name": "delete_prop", "area": "designers", "kind": "store", "target": "none",
		"description": "Delete a saved prop (to the parts trash). Refused with the reason when a saved motor was tested with it.",
		"args": {"part_id": _a("string", "a custom prop's id", true)},
		"apply": OpsParts._delete_prop, "parity": {"fixture": "designs", "args": {"part_id": "$SAVED_PROP"}}})
	# --- motors ---
	Ops.register({"name": "save_motor", "area": "designers", "kind": "store", "target": "none",
		"description": "Save a designed motor (the motor designer's Save / Save as). `design` carries every choice: name, size (a grid size such as 2207), kv, poles, magnet, shaft_mm, mount, overrides (typed mass_g / rm_ohm / io_a / max_current_a).",
		"args": {"design": _a("object", "{name, size, kv, poles, magnet, shaft_mm, mount, overrides}", true),
			"part_id": _a("string", "the saved motor being edited (\"\" = new)"), "as_copy": _a("boolean", "Save as: a new motor; an unchanged name becomes \"<name> copy\"")},
		"apply": OpsParts._save_motor, "parity": {"fixture": "designs", "args": {"design": {"name": "Parity designed", "size": "2306", "kv": 2400, "poles": 14, "magnet": "N52", "shaft_mm": 5.0, "overrides": {}}}}})
	Ops.register({"name": "delete_motor", "area": "designers", "kind": "store", "target": "none",
		"description": "Delete a saved motor (to the parts trash).",
		"args": {"part_id": _a("string", "a custom motor's id", true)},
		"apply": OpsParts._delete_motor, "parity": {"fixture": "designs", "args": {"part_id": "$SAVED_MOTOR"}}})
	# --- packs ---
	Ops.register({"name": "save_pack", "area": "designers", "kind": "store", "target": "none",
		"description": "Save a designed battery pack (the pack designer's Save / Save as). `design` carries every choice: name, series, parallel, cell_id (a cell library id) or cell (a custom cell), connector_family, custom_connector, lead_awg, lead_length_mm. A pack whose cells, S or P changed comes back full; Save as is full too.",
		"args": {"design": _a("object", "{name, series, parallel, cell_id | cell, connector_family, custom_connector, lead_awg, lead_length_mm}", true),
			"part_id": _a("string", "the saved pack being edited (\"\" = new)"), "as_copy": _a("boolean", "Save as: a new pack, at full charge")},
		"apply": OpsParts._save_pack, "parity": {"fixture": "designs", "args": {"design": {"name": "Parity pack", "series": 6, "parallel": 2, "cell_id": "$CELL_ID", "connector_family": "XT60", "lead_awg": 12, "lead_length_mm": 90}}}})
	Ops.register({"name": "delete_pack", "area": "designers", "kind": "store", "target": "none",
		"description": "Delete a saved pack (to the parts trash).",
		"args": {"part_id": _a("string", "a custom pack's id", true)},
		"apply": OpsParts._delete_pack, "parity": {"fixture": "designs", "args": {"part_id": "$SAVED_PACK"}}})
	# --- pack charge ---
	Ops.register({"name": "get_pack_charge", "area": "designers", "kind": "read", "target": "none",
		"description": "The stored charge of the packs: used mAh per pack id (an absent pack is full) and the charge compression.",
		"args": {"part_id": _a("string", "one pack's id (default: all)")},
		"apply": OpsParts._get_charge, "parity": {"fixture": "designs", "args": {}}})
	Ops.register({"name": "set_pack_charge", "area": "designers", "kind": "store", "target": "none",
		"description": "Set a pack's stored used charge: 0 is full (the charge chip's Charge, the pack designer's recharge), a number is what a discharge test leaves.",
		"args": {"part_id": _a("string", "the pack's id", true), "used_mah": _a("number", "mAh used so far (0 = full)", true)},
		"apply": OpsParts._set_charge, "parity": {"fixture": "designs", "args": {"part_id": "$SAVED_PACK", "used_mah": 420.0}}})
	# --- the drawn-blade library ---
	Ops.register({"name": "record_pack_run", "area": "designers", "kind": "store", "target": "none",
		"description": "Record what a bench or flight run took out of a pack: sets its stored used mAh to the run's final figure (the Lab benches and the flight scene do this when you leave). Like set_pack_charge; `persist` false only updates an open in-memory charge (the app saves it when the room closes).",
		"args": {"part_id": _a("string", "the pack's id", true), "used_mah": _a("number", "mAh the run had used when it ended", true),
			"persist": _a("boolean", "write the charge file now (default true)")},
		"apply": OpsParts._record_run, "parity": {"fixture": "designs", "args": {"part_id": "$SAVED_PACK", "used_mah": 250.0}}})
	Ops.register({"name": "list_blades", "area": "designers", "kind": "read", "target": "none",
		"description": "The drawn blades in the blade library (id, name, diameter, blades).",
		"args": {}, "apply": OpsParts._list_blades, "parity": {"fixture": "designs", "args": {}}})
	Ops.register({"name": "blade_save", "area": "designers", "kind": "store", "target": "none",
		"description": "Save a drawn blade (a PropellerDocument dictionary with an id) into the blade library.",
		"args": {"document": _a("object", "a PropellerDocument dictionary; its id names the file", true)},
		"apply": OpsParts._blade_save, "parity": {"fixture": "designs", "args": {"document": "$BLADE_DOC"}}})
	Ops.register({"name": "blade_duplicate", "area": "designers", "kind": "store", "target": "none",
		"description": "Copy a library blade under a new id and name (the vendor's mass and the assumed-chord flag do not come with the copy).",
		"args": {"blade": _a("string", "library blade id (list_blades)", true), "name": _a("string", "the copy's name", true)},
		"apply": OpsParts._blade_duplicate, "parity": {"fixture": "designs", "args": {"blade": "$SAVED_BLADE", "name": "Parity blade copy"}}})
	Ops.register({"name": "blade_delete", "area": "designers", "kind": "store", "target": "none",
		"description": "Delete a blade from the blade library.",
		"args": {"blade": _a("string", "library blade id", true)},
		"apply": OpsParts._blade_delete, "parity": {"fixture": "designs", "args": {"blade": "$SAVED_BLADE"}}})


# ---------------------------------------------------------------------------
# Props
# ---------------------------------------------------------------------------

## The catalog record a drawn prop flies as, hub grams on (the designer's flyable_record).
static func prop_record(document: PropellerDocument, materials: FrameMaterials, part_id: String, hub_g: float) -> Dictionary:
	var copy := PropellerDocument.from_dictionary(document.to_dictionary())
	var rec := CustomPropellers.record_from_document(copy, materials, "on the prop designer's stand")
	rec["part_id"] = part_id
	rec["mass_g"] = float(rec.get("mass_g", 0.0)) + hub_g
	return rec


static func _save_prop(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var store := CustomPropellers.load_from(ctx.parts_path)
	var document := PropellerDocument.from_dictionary((args["document"] as Dictionary).duplicate(true))
	var previous := String(args.get("part_id", ""))
	if bool(args.get("as_copy", false)):
		var opened := store.get_record(previous) if previous != "" else {}
		if not opened.is_empty() and document.name == String(opened.get("name", "")):
			document.name = "%s copy" % document.name
		previous = ""
	var materials := ctx.materials if ctx.materials != null else FrameMaterials.load_default()
	var hub_g := float(args["hub_g"])
	var assumed := bool(args.get("hub_assumed", false))
	var rec := prop_record(document, materials, previous, hub_g)
	rec["source"] = PropDesigner.SOURCE_DRAWN_HUB_EST if assumed else PropDesigner.SOURCE_DRAWN
	rec[CustomPropellers.DESIGN_KEY] = {"hub_g": hub_g, "hub_assumed": assumed,
		"heavy_mg": float(args.get("heavy_mg", CustomPropellers.DEFAULT_HEAVY_MG))}
	var id := store.put_record(rec, previous)
	if id == "":
		return _fail("Not saved: a prop needs a name." if document.name.strip_edges() == "" else "Not saved: this prop was refused.")
	if not store.save(ctx.parts_path):
		return _fail("Not saved: could not write your parts file.")
	ctx.catalog = null
	return {"part_id": id, "name": document.name}


static func _delete_prop(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var id := String(args["part_id"])
	if not PartsCatalog.is_custom(id):
		return _fail("\"%s\" is not a saved prop (shelf props cannot be deleted)" % id)
	var store := CustomPropellers.load_from(ctx.parts_path)
	var motors := PartsCatalog.saved_motors(ctx.parts_path)
	var blocked := store.removal_block_message(motors, id)
	if blocked != "":
		return _fail(blocked, {"blocked": true})
	if not store.remove_or_refuse(id, motors):
		return _fail("no saved prop \"%s\"" % id)
	if not store.save(ctx.parts_path):
		return _fail("Could not write your parts file")
	ctx.catalog = null
	return {"deleted": id}


# ---------------------------------------------------------------------------
# Motors
# ---------------------------------------------------------------------------

## What the motor designer sends: every choice of a MotorDesign.
static func motor_design_args(design: MotorDesign) -> Dictionary:
	return {"name": design.name, "size": design.size, "kv": design.kv, "poles": design.poles, "magnet": design.magnet,
		"shaft_mm": design.shaft_mm, "mount": design.mount, "overrides": design.overrides.duplicate(true)}


static func _motor_design(fields: Dictionary, cfg: MotorConfigs) -> Variant:
	var d := MotorDesign.default_design(cfg)
	d.name = String(fields.get("name", ""))
	if fields.has("size") and not d.set_size(cfg, String(fields["size"])):
		return "unknown motor size \"%s\" (the grid sizes: %s)" % [fields["size"], ", ".join(PackedStringArray(cfg.size_names()))]
	if fields.has("kv"):
		d.kv = float(fields["kv"])
	if fields.has("poles"):
		d.poles = int(fields["poles"])
	if fields.has("magnet"):
		d.magnet = String(fields["magnet"])
	if fields.has("shaft_mm"):
		d.shaft_mm = float(fields["shaft_mm"])
	if fields.has("mount"):
		d.mount = String(fields["mount"])
	var typed: Variant = fields.get("overrides", {})
	if typed is Dictionary:
		for k in (typed as Dictionary):
			if not d.set_override(String(k), float(typed[k])):
				return "override \"%s\" must be a number above 0 (keys: %s)" % [k, ", ".join(PackedStringArray(MotorDesign.OVERRIDE_LIMITS.keys()))]
	return d


static func _motors_of(ctx: OpCtx) -> CustomMotors:
	return ctx.motor_store if ctx.motor_store != null else CustomMotors.load_from(ctx.parts_path)


static func _save_motor(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var cfg := ctx.motor_cfg if ctx.motor_cfg != null else MotorConfigs.load_default()
	var made: Variant = _motor_design(args["design"], cfg)
	if made is String:
		return _fail(made)
	var design: MotorDesign = made
	var store := _motors_of(ctx)
	var previous := String(args.get("part_id", ""))
	var id := ""
	if bool(args.get("as_copy", false)):
		var copy_name := design.name.strip_edges()
		if previous != "" and (copy_name == "" or copy_name == String(store.get_record(previous).get("name", ""))):
			copy_name = "%s copy" % (design.display_name() if copy_name == "" else copy_name)
		if copy_name != "":
			design.name = copy_name
		id = store.save_as(design, cfg, ctx.get_catalog())
	else:
		id = store.save_design(design, cfg, ctx.get_catalog(), previous)
	if id == "":
		return _fail("Not saved: this motor was refused (it needs a name, or its figures are out of range).")
	ctx.catalog = null
	return {"part_id": id, "name": design.name}


static func _delete_motor(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var id := String(args["part_id"])
	if not PartsCatalog.is_custom(id):
		return _fail("\"%s\" is not a saved motor (shelf motors cannot be deleted)" % id)
	if not _motors_of(ctx).delete(id):
		return _fail("no saved motor \"%s\"" % id)
	ctx.catalog = null
	return {"deleted": id}


# ---------------------------------------------------------------------------
# Packs and their charge
# ---------------------------------------------------------------------------

## What the pack designer sends: every choice of a PackDesign (a library cell by id, a custom or legacy one whole).
static func pack_design_args(design: PackDesign) -> Dictionary:
	var out := {"name": design.name, "series": design.series, "parallel": design.parallel, "connector_family": design.connector_family,
		"lead_awg": design.lead_awg, "lead_length_mm": design.lead_length_mm}
	if not design.custom_connector.is_empty():
		out["custom_connector"] = design.custom_connector.duplicate(true)
	if String(design.cell.get("basis", "")) == "custom" or design.is_legacy():
		out["cell"] = design.cell.duplicate(true)
	else:
		out["cell_id"] = String(design.cell.get("cell_id", ""))
	if design.is_legacy():
		out["legacy_specs"] = design.legacy_specs.duplicate(true)
		out["legacy_mass_g"] = design.legacy_mass_g
	return out


static func _pack_design(fields: Dictionary) -> Variant:
	var lib := CellLibrary.load_default()
	var d := PackDesign.new()
	d.name = String(fields.get("name", ""))
	d.series = int(fields.get("series", d.series))
	d.parallel = int(fields.get("parallel", d.parallel))
	d.connector_family = String(fields.get("connector_family", d.connector_family))
	d.lead_awg = int(fields.get("lead_awg", d.lead_awg))
	d.lead_length_mm = float(fields.get("lead_length_mm", d.lead_length_mm))
	if fields.get("custom_connector", null) is Dictionary:
		d.custom_connector = (fields["custom_connector"] as Dictionary).duplicate(true)
	if fields.get("cell", null) is Dictionary:
		d.cell = (fields["cell"] as Dictionary).duplicate(true)
	else:
		d.cell = lib.get_cell(String(fields.get("cell_id", "")))
		if d.cell.is_empty():
			return "unknown cell \"%s\" (a cell library id, or send `cell`)" % String(fields.get("cell_id", ""))
	if fields.get("legacy_specs", null) is Dictionary:
		d.legacy_specs = (fields["legacy_specs"] as Dictionary).duplicate(true)
		d.legacy_mass_g = float(fields.get("legacy_mass_g", 0.0))
	return d


static func _packs_of(ctx: OpCtx) -> DesignedPacks:
	return ctx.pack_store if ctx.pack_store != null else DesignedPacks.load_from(ctx.parts_path)


static func _charge_of(ctx: OpCtx) -> PackCharge:
	return ctx.charge if ctx.charge != null else PackCharge.load_from(ctx.charge_path)


static func _save_pack(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var made: Variant = _pack_design(args["design"])
	if made is String:
		return _fail(made)
	var design: PackDesign = made
	var store := _packs_of(ctx)
	var charge := _charge_of(ctx)
	var previous := String(args.get("part_id", ""))
	var id := ""
	if bool(args.get("as_copy", false)):
		var copy_name := design.name.strip_edges()
		if previous != "" and (copy_name == "" or copy_name == String(store.get_record(previous).get("name", ""))):
			copy_name = "%s copy" % design.name
		design.name = copy_name if copy_name != "" else design.name
		id = store.save_as(design, charge)
	else:
		id = store.save_design(design, charge, previous)
	if id == "":
		return _fail("Not saved: this pack was refused (it needs a name and a layout the cell allows).")
	charge.save(ctx.charge_path)
	ctx.catalog = null
	return {"part_id": id, "name": design.name}


static func _delete_pack(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var id := String(args["part_id"])
	if not PartsCatalog.is_custom(id):
		return _fail("\"%s\" is not a saved pack (shelf packs cannot be deleted)" % id)
	var store := _packs_of(ctx)
	if not store.remove(id):
		return _fail("no saved pack \"%s\"" % id)
	store.save(ctx.parts_path)
	ctx.catalog = null
	return {"deleted": id}


static func _get_charge(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var charge := PackCharge.load_from(ctx.charge_path)
	var document := JsonStore.read_document(ctx.charge_path)
	var packs: Dictionary = document.get("packs", {}) if document.get("packs", {}) is Dictionary else {}
	var used := {}
	for id in packs:
		if String(args.get("part_id", "")) in ["", String(id)]:
			used[String(id)] = charge.used_mah(String(id))
	return {"used_mah": used, "charge_compression": charge.charge_compression}


static func _set_charge(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var mah := float(args["used_mah"])
	if mah < 0.0:
		return _fail("used_mah cannot be negative (0 = full)")
	var charge := _charge_of(ctx)
	charge.set_used_mah(String(args["part_id"]), mah)
	if not charge.save(ctx.charge_path):
		return _fail("could not write %s" % ctx.charge_path)
	return {"part_id": String(args["part_id"]), "used_mah": charge.used_mah(String(args["part_id"]))}


static func _record_run(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var mah := float(args["used_mah"])
	if mah < 0.0:
		return _fail("used_mah cannot be negative (0 = full)")
	var charge := _charge_of(ctx)
	charge.set_used_mah(String(args["part_id"]), mah)
	if bool(args.get("persist", true)) and not charge.save(ctx.charge_path):
		return _fail("could not write %s" % ctx.charge_path)
	return {"part_id": String(args["part_id"]), "used_mah": charge.used_mah(String(args["part_id"]))}


## What a bench or the flight scene calls when a run ends: its pack's final used charge goes into the open charge store
## (the room host saves the file when the room closes).
static func record_run(charge: PackCharge, part_id: String, battery: BatteryModel) -> void:
	var ctx := OpCtx.for_file("", ProjectLibrary.root, CustomParts.SAVE_PATH, null, false)
	ctx.charge = charge
	Ops.run("record_pack_run", ctx, {"part_id": part_id, "used_mah": battery.used_mah, "persist": false})


# ---------------------------------------------------------------------------
# The blade library
# ---------------------------------------------------------------------------

static func _list_blades(ctx: OpCtx, _args: Dictionary) -> Dictionary:
	return {"blades": BladeLibrary.entries(ctx.blades_dir).map(func(e): return {"id": e["id"], "name": e["name"], "author": e["author"],
		"diameter_mm": e["diameter_mm"], "blades": e["blades"], "chord_is_assumed": e["chord_is_assumed"]})}


static func _blade_save(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var document := PropellerDocument.from_dictionary((args["document"] as Dictionary).duplicate(true))
	if not BladeLibrary.save(document, ctx.blades_dir):
		return _fail("not saved: a blade needs an id and a writable folder")
	return {"id": document.id}


static func _blade_duplicate(ctx: OpCtx, args: Dictionary) -> Dictionary:
	var path := BladeLibrary.path_for(String(args["blade"]), ctx.blades_dir)
	if not FileAccess.file_exists(path):
		return _fail("no blade \"%s\" (list_blades)" % String(args["blade"]))
	var copy := BladeLibrary.duplicate_of(BladeLibrary.load_blade(path), String(args["name"]))
	if not BladeLibrary.save(copy, ctx.blades_dir):
		return _fail("not saved: could not write the blade folder")
	return {"id": copy.id}


static func _blade_delete(ctx: OpCtx, args: Dictionary) -> Dictionary:
	if not BladeLibrary.delete(String(args["blade"]), ctx.blades_dir):
		return _fail("no blade \"%s\" (list_blades)" % String(args["blade"]))
	return {"deleted": String(args["blade"])}
