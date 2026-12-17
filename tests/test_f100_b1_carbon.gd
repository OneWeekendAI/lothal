class_name TestF100B1Carbon
extends RefCounted
## FRAME-100 B1: bare pads on a carbon plate. Fails without the fix when:
##   - the material test is dropped (the nylon whoop would warn);
##   - the exposed_pads flag is ignored (the stock build would warn on every carbon frame, which is the noise this avoids);
##   - the insulated_mount flag is ignored (the insulated part would still warn).

static func _build(catalog: PartsCatalog, frame_id: String, flags: Dictionary) -> Build:
	var b := Build.from_ids(catalog, frame_id, "motor_2207_1960kv", "prop_5x43x3",
		ReferenceBuild.BATTERY_ID, Build.DEFAULT_ESC_ID, Build.DEFAULT_FC_ID, {"vtx": "vtx_analog_25mw_whoop"})
	if not flags.is_empty():
		var part: Dictionary = (b.components["vtx"] as Dictionary).duplicate(true)
		var cat: Dictionary = part.get("catalog", {})
		cat.merge(flags, true)
		part["catalog"] = cat
		b.components["vtx"] = part
	return b


static func _ids(b: Build) -> Array:
	var out: Array = []
	for w in b.warnings():
		out.append(w.id)
	return out


static func _hits(b: Build) -> Array:
	var hit: Array = []
	for w in b.warnings():
		if w.id == &"carbon_contact":
			hit.append(w)
	return hit


static func run() -> Array:
	var r: Array = []
	var catalog := PartsCatalog.load_default()
	var carbon := "frame_5in_cinewhoop"
	var stock := _build(catalog, carbon, {})
	var hit := _hits(stock)
	r.append(TestResult.new("f100 b1: a STOCK build on a carbon frame with no insulator warns, naming the ESC, FC and VTX and why",
		CarbonContact.frame_is_carbon(stock.frame) and hit.size() == 1 and hit[0].severity == BuildWarning.Severity.CHARACTERISTIC \
		and hit[0].message.contains(str(stock.esc.get("name"))) and hit[0].message.contains(str(stock.fc.get("name"))) \
		and hit[0].message.contains("25 mW analog") and hit[0].message.contains("conducts electricity"), hit[0].message if hit.size() == 1 else "none"))
	var bare_flags := true
	for part in [stock.esc, stock.fc, stock.components["vtx"]]:
		bare_flags = bare_flags and bool((part.get("catalog", {}) as Dictionary).get("exposed_pads", false))
	r.append(TestResult.new("f100 b1: the flag is in the catalogue data on the ESC, FC and VTX (not injected by the test)", bare_flags, ""))
	var insulated := _build(catalog, carbon, {})
	insulated.board_insulator = "standoffs"
	r.append(TestResult.new("f100 b1: declaring a build insulator (standoffs) clears the warning",
		_hits(insulated).is_empty(), ""))
	# Only a flag-less part set stays silent: strip the flag from every board and it must not warn.
	var bare_free := _build(catalog, carbon, {"exposed_pads": false})
	# Copies, so the catalogue's own shared dictionaries are never touched.
	bare_free.esc = bare_free.esc.duplicate(true)
	bare_free.fc = bare_free.fc.duplicate(true)
	(bare_free.esc["catalog"] as Dictionary)["exposed_pads"] = false
	(bare_free.fc["catalog"] as Dictionary)["exposed_pads"] = false
	for category in bare_free.components.keys():
		var copy: Dictionary = (bare_free.components[category] as Dictionary).duplicate(true)
		(copy["catalog"] as Dictionary)["exposed_pads"] = false
		bare_free.components[category] = copy
	r.append(TestResult.new("f100 b1: boards that do not carry the flag do not warn (the flag drives it)",
		_hits(bare_free).is_empty(), ""))
	var part_ins := _build(catalog, carbon, {"insulated_mount": true})
	var names_ok: bool = _hits(part_ins).size() == 1 and not _hits(part_ins)[0].message.contains("25 mW analog")
	r.append(TestResult.new("f100 b1: a part's own insulated_mount drops just that part from the warning", names_ok, ""))
	var nylon := _build(catalog, "frame_65mm_whoop", {})
	r.append(TestResult.new("f100 b1: a non-carbon (moulded nylon) frame does not warn",
		not CarbonContact.frame_is_carbon(nylon.frame) and _hits(nylon).is_empty(), str(nylon.frame.get("catalog", {}).get("material", ""))))
	return r
