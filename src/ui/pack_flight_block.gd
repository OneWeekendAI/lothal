class_name PackFlightBlock
extends VBoxContainer
## The pack's temperature over one flight (PackHeat.flight), as a small chart, and when it reaches its limit.

const CHART_SIZE := Vector2(520, 190)
const UNFLOWN := "Some legs of this flight ask more than the pack can give. They are counted as asked, so it reads hotter."
const HOT_SIDE := "Probably on the hot side: one Samsung 40T test read 39 °C where this sum gives 48."

var trace := {}


func _init(build: Build) -> void:
	name = "FlightHeat"
	add_theme_constant_override("separation", LothalTheme.SPACE_2)
	trace = PackHeat.flight(build)
	if trace.is_empty():
		return
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", LothalTheme.SPACE_3)
	head.add_child(SectionHeading.new("Temperature over one flight"))
	var tag := SourceTag.new(SourceTag.ESTIMATE)
	tag.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(tag)
	add_child(head)
	var side: bool = int(trace["side"]) >= PackHeat.SIDE_BY_SIDE
	var chart := PackCharts.new()
	chart.name = "FlightChart"
	chart.custom_minimum_size = CHART_SIZE
	chart.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chart.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var limit: float = trace["limit"]
	var one := {"title": "Hottest cell" if side else "Pack", "x": trace["t"], "y": trace["hottest"], "unit": " °C",
		"y_min": floorf(float(trace["air_c"]) / 10.0) * 10.0, "y_max": ceilf((maxf(limit, float(trace["peak"])) + 2.0) / 10.0) * 10.0,
		"limit": limit, "color": LothalTheme.ACCENT}
	if side:
		one["y2"] = trace["average"]
		one["legend"] = [{"name": "middle cell", "color": LothalTheme.ACCENT}, {"name": "average", "color": LothalTheme.TEXT_MUTED}]
		one["title"] = "Pack"
	chart.set_charts([one])
	add_child(chart)
	add_child(_line("FlightVerdict", verdict(trace), LothalTheme.TEXT_MAIN))
	if not FlightLegs.unflown(build).is_empty():
		add_child(_line("Unflown", UNFLOWN, LothalTheme.TEXT_MUTED))
	add_child(_line("HotSide", HOT_SIDE, LothalTheme.TEXT_MUTED))
	add_child(_line("FlightAir", air_words(build), LothalTheme.TEXT_MUTED))


## "Peaks near 43 °C in a 9.1 min flight; its 60 °C limit is not reached."
static func verdict(t: Dictionary) -> String:
	var flight := "%.1f min flight" % (float(t["seconds"]) / 60.0)
	if is_inf(float(t["to_limit_s"])):
		return "Peaks near %.0f °C in a %s; its %.0f °C limit is not reached." % [float(t["peak"]), flight, float(t["limit"])]
	return "Reaches its %.0f °C limit after about %s of a %s, then peaks near %.0f °C." % [float(t["limit"]),
		BatteryCard.duration(float(t["to_limit_s"])), flight, float(t["peak"])]


static func air_words(build: Build) -> String:
	var wind := build.field_wind_mps
	return "Air: the flight mix's own airspeeds past the pack; %s while hovering (the propellers' air at the pack is not worked out)." % (
		"%.0f m/s of wind" % wind if wind > 0.0 else "still")


func _line(line_name: String, words: String, colour: Color) -> Label:
	var label := Tpl.text(words, LothalTheme.FONT_SIZE_BODY, colour)
	label.name = line_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size = Vector2(Tpl.TEXT_MAX_W, 0)
	label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return label
