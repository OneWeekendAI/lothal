class_name FastenerLoads
extends RefCounted
## Minimum breaking and proof loads of metric screws (ISO 898-1), keyed by thread and property class, read from
## data/fastener_loads.json. The app must not assume which class a user's screw is, so there is no default class: a question
## needs the thread AND the class, and anything the sources did not print (M2, M2.5, an unlisted class) answers NAN and
## "not sourced", never a neighbour's number. Item 8 (bolt-hole checks) reads this.

const PATH := "res://data/fastener_loads.json"
const NOT_SOURCED_REASON := "not sourced"

var threads: Dictionary = {}
var sources: Array = []
var tier := ""
var standard := ""
var load_errors: Array[String] = []


static func load_default(path: String = PATH) -> FastenerLoads:
	var t := FastenerLoads.new()
	if not FileAccess.file_exists(path):
		t.load_errors.append("%s: file not found" % path)
		return t
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary) or not (parsed as Dictionary).has("threads"):
		t.load_errors.append("%s: not a JSON object with threads" % path)
		return t
	t.threads = parsed["threads"]
	t.sources = parsed.get("sources", [])
	t.tier = str(parsed.get("tier", ""))
	t.standard = str(parsed.get("standard", ""))
	if t.sources.is_empty() or t.tier == "" or t.standard == "":
		t.load_errors.append("%s: sources, tier and standard are required" % path)
	for s in t.sources:
		if not str((s as Dictionary).get("source_url", "")).begins_with("https://"):
			t.load_errors.append("%s: a source has no https source_url" % path)
	return t


func is_valid() -> bool:
	return load_errors.is_empty() and not threads.is_empty()


func thread_names() -> Array:
	return threads.keys()


## The classes a thread has figures for, in file order.
func classes_of(thread: String) -> Array:
	return ((threads.get(thread, {}) as Dictionary).get("classes", {}) as Dictionary).keys()


## Newtons, or NAN when the thread or class is not in the table.
func min_breaking_n(thread: String, property_class: String) -> float:
	return _load(thread, property_class, "min_breaking_n")


func proof_n(thread: String, property_class: String) -> float:
	return _load(thread, property_class, "proof_n")


func reason(thread: String, property_class: String) -> String:
	return "" if is_finite(min_breaking_n(thread, property_class)) else NOT_SOURCED_REASON


func _load(thread: String, property_class: String, key: String) -> float:
	var row: Dictionary = ((threads.get(thread, {}) as Dictionary).get("classes", {}) as Dictionary).get(property_class, {})
	if not row.has(key):
		return NAN
	return float(row[key])
