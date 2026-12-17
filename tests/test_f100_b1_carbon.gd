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


static func run() -> Array:
	var r: Array = []
	var catalog := PartsCatalog.load_default()
	var carbon := "frame_5in_cinewhoop"
	var plain := _build(catalog, carbon, {})
	r.append(TestResult.new("f100 b1: a carbon frame with parts that do not say they have bare pads stays silent (no noise on stock builds)",
		not _ids(plain).has(&"carbon_contact") and CarbonContact.frame_is_carbon(plain.frame), str(plain.frame.get("catalog", {}).get("material", ""))))
	var exposed := _build(catalog, carbon, {"exposed_pads": true})
	var hit: Array = []
	for w in exposed.warnings():
		if w.id == &"carbon_contact":
			hit.append(w)
	r.append(TestResult.new("f100 b1: bare pads on a carbon frame warn in plain English, naming the part and why",
		hit.size() == 1 and hit[0].severity == BuildWarning.Severity.CHARACTERISTIC and hit[0].message.contains("25 mW analog") \
		and hit[0].message.contains("conducts electricity") and hit[0].message.contains("insulation"), hit[0].message if hit.size() == 1 else "none"))
	r.append(TestResult.new("f100 b1: an insulated mount silences it",
		not _ids(_build(catalog, carbon, {"exposed_pads": true, "insulated_mount": true})).has(&"carbon_contact"), ""))
	var nylon := _build(catalog, "frame_65mm_whoop", {"exposed_pads": true})
	r.append(TestResult.new("f100 b1: a non-carbon (moulded nylon) frame does not warn",
		not CarbonContact.frame_is_carbon(nylon.frame) and not _ids(nylon).has(&"carbon_contact"), str(nylon.frame.get("catalog", {}).get("material", ""))))
	return r
