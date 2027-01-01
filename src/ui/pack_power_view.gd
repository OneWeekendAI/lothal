class_name PackPowerView
extends VBoxContainer
## The battery sheet's Power tab: this drone's hover, cruise and full-throttle current against the pack's printed rating and
## against what it can hold, and which one limits it. Templates only; every figure is PackCanHold's.

const ROWS := [["hover", "Hover"], ["cruise", "Cruise"], ["full", "Full throttle"]]
## A landing temperature this close under the pack's limit is called close. A resistance 15% out (the shelf readings lie
## further than that either side of the 8.8 used) moves a 30 K rise by about 5 °C, so a smaller gap cannot be relied on.
const CLOSE_MARGIN_C := 5.0
const ABSENT_NAMES := {"motor": "motors", "propeller": "propellers", "esc": "ESC", "flight_controller": "flight controller"}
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
	if ds != null and ds.session != null:
		ds.session.changed.connect(refresh)
		refresh()


## The sheet stays built while the design changes under it (undo, a swapped pack).
func refresh() -> void:
	var build := ds.session.build(ds._catalog)
	if build != null:
		show_build(build)


func show_build(build: Build) -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	# A stand-in pack has no figure worth showing.
	if build.absent.has("battery"):
		data = {}
		add_child(_line("Missing", "No battery is fitted.", LothalTheme.TEXT_MAIN))
		return
	if build.pack_cells_mismatch:
		data = {}
		add_child(_line("Missing", PackCells.MISMATCH_LINE, LothalTheme.TEXT_MAIN))
		return
	if ds != null and ds.session != null:
		add_child(PackTempBlock.new(ds))
	data = PackCanHold.drone(build)
	var pack: Dictionary = data["pack"]
	var strip := FigureStrip.new()
	strip.name = "RatingStrip"
	strip.set_figures(BatteryCard.rating_figures(pack, build.battery, false))
	add_child(strip)
	var flying := in_flight_line(build, pack) if build.absent.is_empty() else ""
	if flying != "":
		add_child(_line("InFlight", flying, LothalTheme.TEXT_MAIN))
	# With a part off there is no drone to fly: only the pack's own figures are shown.
	if not PackCells.entries(build).is_empty():
		add_child(_line("CellsNote", "These figures treat all cells alike. Your single-cell entries are on the Cells tab.", LothalTheme.TEXT_MAIN))
	var whole := build.absent.is_empty()
	if whole:
		add_child(_line("Limit", limit_line(data), LothalTheme.TEXT_MAIN))
	else:
		var off: Array = build.absent.keys().map(func(c: String) -> String: return ABSENT_NAMES.get(c, c))
		add_child(_line("NotFitted", "No %s fitted, so there is no hover, cruise or full throttle current." % \
			" or ".join(PackedStringArray(off)), LothalTheme.TEXT_MAIN))
	if not pack["ok"]:
		add_child(_line("Missing", BatteryCard.can_hold_line(pack, false), LothalTheme.TEXT_MUTED))
		return
	for row in (ROWS if whole else []):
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
	if whole:
		add_child(PackFlightBlock.new(build))
	add_child(_line("Basis", "Can hold and Most for are from %.0f °C in still air; cruise is cooled by its airspeed. Heat is the hottest cell's. All estimates." % [
		build.pack_temp_c], LothalTheme.TEXT_MUTED))
	var doc := DocSection.new()
	doc.name = "HeatBasis"
	doc.add_prose("Heat made is current times the whole voltage drop, the slow part included, and resistance falls as the pack warms. " \
		+ "Heat stored: LiPo 1050 J/(kg K) (880 to 1200), Li-ion 910. Lost: 10 W/(m² K) standing; in moving air 13 × speed^0.6 " \
		+ "over 0.65 of the surface (0.4 to 0.85). With three or more cells side by side the middle one is up to 0.8 °C hotter. " \
		+ "The limit is the cell's own data sheet where the app has it, else 60 °C (LiFePO4 55 °C).", 2)
	add_child(doc)


## The same "can hold" with the cruise's air past the pack; "" when it is within 5% of the still-air figure.
static func in_flight_line(build: Build, pack: Dictionary) -> String:
	if not pack["ok"]:
		return ""
	var air := PackCanHold.air_mps(build, "cruise")
	var moving := PackCanHold.in_air(pack, air)
	if float(moving["amps"]) <= 1.05 * float(pack["steady_a"]):
		return ""
	return "That is in still air. In cruise, with %.0f m/s past the pack, it can hold %s A." % [air,
		PowerFigures.amps_text(float(moving["amps"]))]


func _line(line_name: String, words: String, colour: Color) -> Label:
	var label := Tpl.text(words, LothalTheme.FONT_SIZE_BODY, colour)
	label.name = line_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return label


## Which of the short figures is the printed rating itself, said plainly, and whether that holds over the resistance range.
static func short_note(pack: Dictionary) -> String:
	var high := PackCanHold.at_high(pack)
	var firm: Array = []
	var may: Array = []
	var instead: Array = []
	var words: Array = []
	for i in (pack["short"] as Array).size():
		var one: Dictionary = pack["short"][i]
		if String(one["by"]) != PackCanHold.PRINTED:
			continue
		var at := "%.0f s" % float(one["seconds"])
		if high.is_empty() or String(high["short"][i]["by"]) == PackCanHold.PRINTED:
			firm.append(at)
			continue
		var top: Dictionary = high["short"][i]
		may.append(at)
		instead.append("%s A for %s" % [PowerFigures.amps_text(float(top["amps"])), at])
		var word := "Heat" if String(top["by"]) == PackCanHold.HEAT else "Low voltage"
		if not word in words:
			words.append(word if words.is_empty() else word.to_lower())
	var print_a := BatteryCard.number(snappedf(float(pack["printed_a"]), 0.1))
	var out: Array = []
	if not firm.is_empty():
		out.append("For %s the most is its printed %s A; %sheat is not the limit." % [
			" and ".join(PackedStringArray(firm)), print_a, "" if PackCanHold.has_range(pack) else "by estimate, "])
	if not may.is_empty():
		out.append("For %s the most is its printed %s A. %s may be the limit: at %s it would hold %s." % [
			" and ".join(PackedStringArray(may)), print_a, " or ".join(PackedStringArray(words)), PackCanHold.ohm_words(high),
			" and ".join(PackedStringArray(instead))])
	return " ".join(PackedStringArray(out))


## "25% of the printed rating, 60% of what it can hold. The pack can hold this."
static func against_line(pack: Dictionary, state: Dictionary) -> String:
	var amps := float(state["amps"])
	var held: Dictionary = state["hold"]
	var air := float(state.get("air_mps", 0.0))
	var high := PackCanHold.at_high(pack)
	var flips: bool = not high.is_empty() and not PackCanHold.hold(high, amps, air)["within"]
	var verdict := "The pack can hold this." if PackCanHold.has_range(pack) else "The pack can hold this (estimate)."
	if held.get("lands", false):
		var limit_c := float(pack["inputs"]["limit_c"])
		var land_c := float(held["land_c"])
		var left := 100.0 * (1.0 - Build.USABLE_CAPACITY_FRACTION)
		if limit_c - land_c <= CLOSE_MARGIN_C:
			verdict = "Close to its %.0f °C limit: about %.0f °C when you land with %.0f%% left." % [limit_c, land_c, left]
		else:
			verdict = "Warm: about %.0f °C when you land with %.0f%% left, under its %.0f °C limit." % [land_c, left, limit_c]
		if flips and not PackCanHold.hold(high, amps, air).get("lands", false):
			verdict += " " + PackCanHold.may_words(high, air)
	elif not held["within"]:
		verdict = "More than it can hold: %s." % PackCanHold.time_words(pack, held)
	elif flips:
		verdict = PackCanHold.may_words(high, air)
	# Against what it can hold in the air this state flies in.
	var share := "%.0f" % (100.0 * amps / float(PackCanHold.in_air(pack, air)["amps"]))
	var low := PackCanHold.low_end(pack)
	if not low.is_empty():
		share += " to %.0f" % (100.0 * amps / float(PackCanHold.in_air(low, air)["amps"]))   # the figure above is a range, so its share is one
	return "%.0f%% of the printed rating, %s%% of what it can hold. %s" % [100.0 * amps / float(pack["printed_a"]), share, verdict]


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
	var high := PackCanHold.at_high(pack)
	if high.is_empty():
		return "%s The pack can hold all three%s." % [out, "" if PackCanHold.has_range(pack) else " (estimate)"]
	for key in states:
		var air := float(states[key].get("air_mps", 0.0))
		if float(states[key]["amps"]) > 0.0 and not PackCanHold.hold(high, float(states[key]["amps"]), air)["within"]:
			return "%s %s" % [out, PackCanHold.may_words(high, air)]
	return "%s The pack can hold all three." % out


static func _limit_word(by: String) -> String:
	return {PackCanHold.HEAT: "Heat", PackCanHold.VOLTAGE: "Low voltage", PackCanHold.PRINTED: "The printed rating"}[by]
