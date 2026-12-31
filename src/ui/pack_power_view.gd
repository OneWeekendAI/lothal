class_name PackPowerView
extends VBoxContainer
## The battery sheet's Power tab: this drone's hover, cruise and full-throttle current against the pack's printed rating and
## against what it can hold, and which one limits it. Templates only; every figure is PackCanHold's.

const ROWS := [["hover", "Hover"], ["cruise", "Cruise"], ["full", "Full throttle"]]
const STOPS := {
	"battery": "The printed rating limits full throttle.",
	"motors": "The motors limit full throttle.",
	"esc": "The ESC limits full throttle.",
	"": "The motors limit full throttle.",
}

var ds: DesignSpace
var data := {}


func _init(p_ds: DesignSpace) -> void:
	ds = p_ds
	name = "PowerTab"
	add_theme_constant_override("separation", LothalTheme.SPACE_3)
	var build := ds.session.build(ds._catalog) if ds != null else null
	if build != null:
		show_build(build)


func show_build(build: Build) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	data = PackCanHold.drone(build)
	var pack: Dictionary = data["pack"]
	var strip := FigureStrip.new()
	strip.name = "RatingStrip"
	strip.set_figures(BatteryCard.rating_figures(pack, build.battery, false))
	add_child(strip)
	add_child(_line("Limit", limit_line(data), LothalTheme.TEXT_MAIN))
	if not pack["ok"]:
		add_child(_line("Missing", BatteryCard.can_hold_line(pack, false), LothalTheme.TEXT_MUTED))
		return
	for row in ROWS:
		var state: Dictionary = data["states"][row[0]]
		var group := VBoxContainer.new()
		group.name = String(row[0]).capitalize()
		group.add_theme_constant_override("separation", LothalTheme.SPACE_1)
		var table := FactTable.new()
		var amps := float(state["amps"])
		table.add_fact(String(row[1]), PowerFigures.amps_text(amps) if amps > 0.0 else "not calculated",
			"A" if amps > 0.0 else "", String(pack["tag"]) if amps > 0.0 else SourceTag.ABSENT)
		group.add_child(table)
		if amps > 0.0:
			group.add_child(_line("Against", against_line(pack, state), LothalTheme.TEXT_MUTED))
		add_child(group)
	var short := FactTable.new()
	short.name = "Short"
	for s in pack["short"]:
		# Where it is the printed rating, it reads as that rating does: rounding to whole amps could pass it.
		var most := BatteryCard.number(snappedf(float(s["amps"]), 0.1)) if String(s["by"]) == PackCanHold.PRINTED \
			else PowerFigures.amps_text(float(s["amps"]))
		short.add_fact("Most for %.0f s" % float(s["seconds"]), most, "A", String(pack["tag"]))
	add_child(short)
	var capped := short_note(pack)
	if capped != "":
		add_child(_line("ShortNote", capped, LothalTheme.TEXT_MAIN))
	add_child(_line("Basis", "Counted from %.0f °C in still air, no prop wind counted. Heat capacity, cooling and the voltage curve are estimates." % [
		PackRatingCheck.START_C], LothalTheme.TEXT_MUTED))


func _line(line_name: String, words: String, colour: Color) -> Label:
	var label := Tpl.text(words, LothalTheme.FONT_SIZE_BODY, colour)
	label.name = line_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return label


## Which of the short figures is the printed rating itself, said plainly.
static func short_note(pack: Dictionary) -> String:
	var at: Array = []
	for one in pack["short"]:
		if String(one["by"]) == PackCanHold.PRINTED:
			at.append("%.0f s" % float(one["seconds"]))
	if at.is_empty():
		return ""
	return "For %s the most is its printed %s A; heat is not the limit." % [
		" and ".join(PackedStringArray(at)), BatteryCard.number(snappedf(float(pack["printed_a"]), 0.1))]


## "25% of the printed rating, 60% of what it can hold. The pack can hold this."
static func against_line(pack: Dictionary, state: Dictionary) -> String:
	var amps := float(state["amps"])
	var held: Dictionary = state["hold"]
	var verdict := "The pack can hold this."
	if held.get("lands", false):
		verdict = "Warm but in time: about %.0f °C when you land with %.0f%% left." % [
			float(held["land_c"]), 100.0 * (1.0 - Build.USABLE_CAPACITY_FRACTION)]
	elif not held["within"]:
		verdict = "More than it can hold: %s." % PackCanHold.time_words(pack, held)
	return "%.0f%% of the printed rating, %.0f%% of what it can hold. %s" % [
		100.0 * amps / float(pack["printed_a"]), 100.0 * amps / float(pack["steady_a"]), verdict]


## What limits full throttle, then what the pack itself limits.
static func limit_line(d: Dictionary) -> String:
	var out: String = STOPS[d["stop"]]
	var pack: Dictionary = d["pack"]
	if not pack["ok"]:
		return out
	var states: Dictionary = d["states"]
	if float(states["full"]["amps"]) <= 0.0:
		return out
	for key in ["hover", "cruise"]:
		var held: Dictionary = states[key]["hold"]
		if not held.is_empty() and not held["within"] and not held.get("lands", false):
			return "%s %s limits normal flight." % [out, _limit_word(held["by"])]
	var full: Dictionary = states["full"]["hold"]
	if not full["within"]:
		return "%s %s limits how long full throttle lasts." % [out, _limit_word(full["by"])]
	if float(states["hover"]["amps"]) <= 0.0:
		return out
	return "%s The pack can hold all three." % out


static func _limit_word(by: String) -> String:
	return {PackCanHold.HEAT: "Heat", PackCanHold.VOLTAGE: "Low voltage", PackCanHold.PRINTED: "The printed rating"}[by]
