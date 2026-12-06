class_name TestExportLeaks
extends RefCounted
## v0.6.0 hotfix: the exported app must not need anything the export leaves out.
##
## v0.6.0 shipped with src/autopilot/mission_runner.gd calling SimRealityHarness, a class that lives in
## tests/. export_presets.cfg excludes tests/*, so the downloaded app printed "Identifier SimRealityHarness
## not declared" and design_app.gd failed to compile. Every editor-side run passed, because the editor sees
## the whole project. This suite reads the project the way the exporter does.
##
## The excluded set is NOT a list kept here: it is every preset's exclude_filter in export_presets.cfg,
## matched the way Godot matches them (the res-relative path or the bare file name, case-insensitive, `*`
## crossing folders). A file that matches is "excluded"; every other file is "exported".
##
## A leak is any of these in an exported text file (.gd, .tscn, .tres, .gdshader, project.godot):
##   - an identifier naming a class_name declared in an excluded .gd (code only: comments and strings are
##     stripped first, so a comment that mentions a test class is not a leak);
##   - a res:// path (in a string, preload, load, ext_resource or setting) that an exclude filter matches;
##   - the uid:// of an excluded script.
## *.gdextension files are not scanned: they name the native library under build/, which the exporter
## ships through the extension, not through the resource filter.

const PRESETS_PATH := "res://export_presets.cfg"
const SCANNED_EXT := ["gd", "tscn", "tres", "gdshader", "godot"]
const SKIP_DIRS := [".godot", ".git"]
## Leaks that are deliberate, each with its reason. An entry that no longer occurs FAILS (stale), so this
## list cannot quietly outlive what it excuses.
const ALLOWED := {
	"project.godot: path res://icon.icns": "the exporter reads the native icon at export time to build the bundle; the running app never loads it",
	"project.godot: path res://icon.ico": "the exporter reads the native icon at export time to build the exe; the running app never loads it",
	"src/autopilot/run_record.gd: path res://rust/Cargo.toml": "the Rust model version for a run record; read with a fallback to 'unknown', so the exported app records 'unknown' instead of failing. Closing it needs a version call exported from the Rust core",
}


static func run() -> Array:
	var results: Array = []

	# --- self-checks: the detector must see a leak it is shown, and ignore a comment / string mention.
	var probe_classes := {"ProbeHarness": "res://tests/probe.gd"}
	var probe_filters := PackedStringArray(["tests/*", "*ref_*.gd"])
	var hit := _leaks_in_gd("var r := ProbeHarness.find(1)\n", probe_classes, probe_filters, {})
	results.append(TestResult.new("self-check: a class_name from an excluded file is caught", hit.size() == 1, str(hit)))
	var quiet := _leaks_in_gd("## uses ProbeHarness\nvar s := \"ProbeHarness\" # ProbeHarness\n", probe_classes, probe_filters, {})
	results.append(TestResult.new("self-check: comments and string text are not class uses", quiet.is_empty(), str(quiet)))
	var path_hit := _leaks_in_gd("const P := \"res://tests/x/refs.json\"\n", probe_classes, probe_filters, {})
	results.append(TestResult.new("self-check: a res:// path under an excluded folder is caught", path_hit.size() == 1, str(path_hit)))
	var name_hit := _leaks_in_gd("const S := preload(\"res://tools/sub/ref_motor.gd\")\n", {}, probe_filters, {})
	results.append(TestResult.new("self-check: a file-name filter (*ref_*.gd) is matched too", name_hit.size() == 1, str(name_hit)))

	# --- the real project.
	var filters := exclude_filters()
	results.append(TestResult.new("export_presets.cfg: exclude filters read (tests/* among them)",
		"tests/*" in filters and "tools/*" in filters, ", ".join(filters)))

	var all_files: Array[String] = []
	_walk("res://", all_files)
	var excluded_classes := {}
	var excluded_uids := {}
	var exported: Array[String] = []
	for f in all_files:
		var rel := f.trim_prefix("res://")
		if is_excluded(rel, filters):
			if f.ends_with(".gd"):
				var cname := _class_name_of(FileAccess.get_file_as_string(f))
				if cname != "":
					excluded_classes[cname] = rel
				var uid := FileAccess.get_file_as_string(f + ".uid").strip_edges()
				if uid.begins_with("uid://"):
					excluded_uids[uid] = rel
		elif f.get_extension() in SCANNED_EXT:
			exported.append(f)

	var src_count := 0
	for f in exported:
		if f.begins_with("res://src/"):
			src_count += 1
	results.append(TestResult.new("scan saw the exported sources (> 300 files under src/)", src_count > 300, "%d" % src_count))
	results.append(TestResult.new("scan saw excluded classes (TestResult is one)",
		excluded_classes.has("TestResult") and excluded_classes.size() > 50, "%d classes" % excluded_classes.size()))

	var leaks := []
	for f in exported:
		var text := FileAccess.get_file_as_string(f)
		var found: Array
		if f.ends_with(".gd"):
			found = _leaks_in_gd(text, excluded_classes, filters, excluded_uids)
		else:
			found = _leaks_in_resource(text, filters, excluded_uids)
		for l in found:
			leaks.append("%s: %s" % [f.trim_prefix("res://"), l])
	var allowed_seen := []
	for l in leaks.duplicate():
		if ALLOWED.has(l):
			leaks.erase(l)
			allowed_seen.append(l)
	for key in ALLOWED:
		results.append(TestResult.new("allowed leak still present (else remove it from ALLOWED): %s" % key,
			key in allowed_seen, String(ALLOWED[key])))
	results.append(TestResult.new("no exported file needs a class, path or uid the export excludes",
		leaks.is_empty(), "%d leaks: %s" % [leaks.size(), "; ".join(leaks)]))
	return results


## Union of every preset's exclude_filter.
static func exclude_filters() -> PackedStringArray:
	var cfg := ConfigFile.new()
	if cfg.load(PRESETS_PATH) != OK:
		return PackedStringArray()
	var out := PackedStringArray()
	for section in cfg.get_sections():
		if not cfg.has_section_key(section, "exclude_filter"):
			continue
		for part in String(cfg.get_value(section, "exclude_filter")).split(",", false):
			var p := part.strip_edges().trim_prefix("res://")
			if p != "" and not (p in out):
				out.append(p)
	return out


## Godot's rule (EditorExportPlatform): a filter matches the res-relative path or the bare file name.
static func is_excluded(rel: String, filters: PackedStringArray) -> bool:
	var file := rel.get_file()
	for flt in filters:
		if rel.matchn(flt) or file.matchn(flt):
			return true
	return false


static func _walk(dir: String, out: Array[String]) -> void:
	if FileAccess.file_exists(dir.path_join(".gdignore")):
		return
	for f in DirAccess.get_files_at(dir):
		out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if d in SKIP_DIRS:
			continue
		_walk(dir.path_join(d), out)


static func _class_name_of(text: String) -> String:
	var re := RegEx.create_from_string("(?m)^class_name\\s+([A-Za-z_][A-Za-z0-9_]*)")
	var m := re.search(text)
	return m.get_string(1) if m else ""


## Splits GDScript into code (strings blanked, comments dropped) and the list of string literals.
static func _split_gd(text: String) -> Dictionary:
	var code := ""
	var strings: Array[String] = []
	var i := 0
	var n := text.length()
	while i < n:
		var c := text[i]
		if c == "#":
			while i < n and text[i] != "\n":
				i += 1
			continue
		if c == "\"" or c == "'":
			var triple := text.substr(i, 3) == c + c + c
			var close := c + c + c if triple else c
			var j := i + close.length()
			var lit := ""
			while j < n and text.substr(j, close.length()) != close:
				if text[j] == "\\" and j + 1 < n:
					lit += text.substr(j, 2)
					j += 2
					continue
				lit += text[j]
				j += 1
			strings.append(lit)
			code += "\"\""
			i = j + close.length()
			continue
		code += c
		i += 1
	return {"code": code, "strings": strings}


static func _leaks_in_gd(text: String, classes: Dictionary, filters: PackedStringArray, uids: Dictionary) -> Array:
	var out := []
	var parts := _split_gd(text)
	for cname in classes:
		var re := RegEx.create_from_string("\\b%s\\b" % cname)
		if re.search(parts["code"]):
			out.append("class %s (declared in %s)" % [cname, classes[cname]])
	for s in parts["strings"]:
		out.append_array(_path_leaks(s, filters, uids))
	return out


static func _leaks_in_resource(text: String, filters: PackedStringArray, uids: Dictionary) -> Array:
	return _path_leaks(text, filters, uids)


static func _path_leaks(text: String, filters: PackedStringArray, uids: Dictionary) -> Array:
	var out := []
	var re := RegEx.create_from_string("res://([^\"'\\s,\\)\\]]+)")
	for m in re.search_all(text):
		var rel := m.get_string(1)
		if is_excluded(rel, filters) or is_excluded(rel.trim_suffix("/") + "/", filters):
			out.append("path res://%s" % rel)
	for uid in uids:
		if uid in text:
			out.append("uid %s (%s)" % [uid, uids[uid]])
	return out
