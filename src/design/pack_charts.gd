class_name PackCharts
extends Control
## The bench's charts: a short stack of plain line charts that draw themselves in over `reveal`
## (0 to 1, tweened over about three seconds by the pop-up) and then stay on screen, static.
## Calm on purpose: one hairline frame, one line each, the range on the left and the end value on
## the right. Nothing animates once reveal is 1.

const MAX_POINTS := 240
const PAD_L := 40.0
const PAD_R := 68.0
const PAD_T := 16.0
const PAD_B := 4.0
const GAP := 6.0
## Below this fraction of charge left a capacity chart is "past the knee" and draws red.
const KNEE_LEFT := 0.2

## Each chart: {title, x: PackedFloat64Array (seconds), y: PackedFloat64Array, y_min, y_max,
## unit, color, x_max (optional, seconds), x_end_text (optional: the axis-end label when x is not
## time, e.g. "100 %" for the motor bench's throttle sweep), y2 (optional: a second line on the
## same x and scale, drawn in color2 (muted by default), for the motor bench's two-motor compare),
## legend (optional: [{name, color}, ...] drawn on the chart's title row), limit (optional: a level drawn as a faint
## warning line)}.
var charts: Array = []
var reveal := 1.0:
	set(v):
		reveal = clampf(v, 0.0, 1.0)
		queue_redraw()


func _init() -> void:
	name = "PackCharts"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0, 150)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func set_charts(p_charts: Array) -> void:
	charts = p_charts
	queue_redraw()


## The fraction of each chart's points that are drawn now, for tests (1 once the reveal is done).
func visible_fraction() -> float:
	return reveal


func _draw() -> void:
	var n := charts.size()
	if n == 0 or size.x < 10.0 or size.y < 10.0:
		return
	var h := (size.y - GAP * float(n - 1)) / float(n)
	for k in n:
		_draw_chart(charts[k], Rect2(0.0, (h + GAP) * float(k), size.x, h))


func _draw_chart(c: Dictionary, area: Rect2) -> void:
	var font := LothalTheme.draw_font()
	var small := LothalTheme.FONT_SIZE_SMALL - 1
	draw_rect(area, LothalTheme.PANEL_SUNKEN)
	draw_rect(area, LothalTheme.BORDER, false, 1.0)
	var plot := Rect2(area.position + Vector2(PAD_L, PAD_T), area.size - Vector2(PAD_L + PAD_R, PAD_T + PAD_B))
	draw_string(font, area.position + Vector2(8.0, 12.0), String(c.get("title", "")),
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, small, LothalTheme.TEXT_MUTED)
	var xs: PackedFloat64Array = c.get("x", PackedFloat64Array())
	var ys: PackedFloat64Array = c.get("y", PackedFloat64Array())
	if xs.size() < 2 or plot.size.x < 4.0 or plot.size.y < 4.0:
		return
	var y_min := float(c.get("y_min", 0.0))
	var y_max := float(c.get("y_max", 1.0))
	var span_y := maxf(y_max - y_min, 1e-9)
	var x_max := maxf(float(c.get("x_max", xs[xs.size() - 1])), 1e-9)
	var unit := String(c.get("unit", ""))
	# The range, on the left; the faint baseline.
	draw_string(font, Vector2(area.position.x + 4.0, plot.position.y + 8.0), _num(y_max),
		HORIZONTAL_ALIGNMENT_RIGHT, PAD_L - 8.0, small, LothalTheme.TEXT_FAINT)
	draw_string(font, Vector2(area.position.x + 4.0, plot.end.y), _num(y_min),
		HORIZONTAL_ALIGNMENT_RIGHT, PAD_L - 8.0, small, LothalTheme.TEXT_FAINT)
	draw_line(Vector2(plot.position.x, plot.end.y), plot.end, LothalTheme.BORDER_STRONG, 1.0)
	# The time axis end, so "how long" is readable without a legend.
	draw_string(font, Vector2(plot.end.x - 60.0, area.position.y + 12.0), String(c.get("x_end_text", _time(x_max))),
		HORIZONTAL_ALIGNMENT_RIGHT, 64.0, small, LothalTheme.TEXT_FAINT)

	if c.has("limit"):
		var ly := _to_plot(plot, 0.0, float(c["limit"]), x_max, y_min, span_y).y
		draw_line(Vector2(plot.position.x, ly), Vector2(plot.end.x, ly), LothalTheme.WARNING.darkened(0.4), 1.0)
		draw_string(font, Vector2(plot.end.x + 6.0, ly + 4.0), "%s%s" % [_num(float(c["limit"])), unit],
			HORIZONTAL_ALIGNMENT_LEFT, PAD_R - 6.0, small, LothalTheme.WARNING)

	var stride := maxi(1, int(ceil(float(xs.size()) / float(MAX_POINTS))))
	var upto := int(floor(reveal * float(xs.size() - 1)))
	var pts := PackedVector2Array()
	var i := 0
	while i <= upto:
		pts.append(_to_plot(plot, xs[i], ys[i], x_max, y_min, span_y))
		i += stride
	if (upto % stride) != 0 or pts.size() == 0:
		pts.append(_to_plot(plot, xs[upto], ys[upto], x_max, y_min, span_y))
	var col: Color = c.get("color", LothalTheme.ACCENT)
	var has_knee := c.has("red_above")
	if has_knee:
		# The knee: a faint line where 20 % is left, and the trace red past it.
		var ky := _to_plot(plot, 0.0, float(c.get("red_above")), x_max, y_min, span_y).y
		draw_line(Vector2(plot.position.x, ky), Vector2(plot.end.x, ky), LothalTheme.WARNING.darkened(0.4), 1.0)
		var prev := _to_plot(plot, xs[0], ys[0], x_max, y_min, span_y)
		var j := stride
		while j <= upto or j - stride < upto:
			var jj := mini(j, upto)
			var here := _to_plot(plot, xs[jj], ys[jj], x_max, y_min, span_y)
			draw_line(prev, here, LothalTheme.WARNING if is_red(c, jj) else col, 1.6, true)
			prev = here
			if jj == upto:
				break
			j += stride
	elif pts.size() >= 2:
		draw_polyline(pts, col, 1.6, true)
	var ys2: PackedFloat64Array = c.get("y2", PackedFloat64Array())
	if ys2.size() == xs.size():
		var pts2 := PackedVector2Array()
		var k := 0
		while k <= upto:
			pts2.append(_to_plot(plot, xs[k], ys2[k], x_max, y_min, span_y))
			k += stride
		if (upto % stride) != 0 or pts2.size() == 0:
			pts2.append(_to_plot(plot, xs[upto], ys2[upto], x_max, y_min, span_y))
		var col2: Color = c.get("color2", LothalTheme.TEXT_MUTED)
		if pts2.size() >= 2:
			draw_polyline(pts2, col2, 1.6, true)
		var tip2 := pts2[pts2.size() - 1]
		draw_circle(tip2, 2.5, col2)
		var tip1y := pts[pts.size() - 1].y
		var ty2 := clampf(tip2.y + 4.0, plot.position.y + 8.0, plot.end.y)
		if absf(ty2 - clampf(tip1y + 4.0, plot.position.y + 8.0, plot.end.y)) < 11.0:
			ty2 = ty2 + 11.0 if tip2.y >= tip1y else ty2 - 11.0
		draw_string(font, Vector2(plot.end.x + 6.0, ty2), "%s%s" % [_num(ys2[upto]), unit],
			HORIZONTAL_ALIGNMENT_LEFT, PAD_R - 6.0, small, col2)
	var legend: Array = c.get("legend", [])
	var lx := area.position.x + 8.0 + font.get_string_size(String(c.get("title", "")), HORIZONTAL_ALIGNMENT_LEFT, -1.0, small).x + 16.0
	for item in legend:
		var ic: Color = item.get("color", LothalTheme.TEXT_MAIN)
		draw_line(Vector2(lx, area.position.y + 8.0), Vector2(lx + 14.0, area.position.y + 8.0), ic, 2.0)
		var nm := String(item.get("name", ""))
		draw_string(font, Vector2(lx + 19.0, area.position.y + 12.0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1.0, small, LothalTheme.TEXT_MUTED)
		lx += 19.0 + font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1.0, small).x + 14.0
	var tip := pts[pts.size() - 1]
	var tip_col := col
	var label_col: Color = LothalTheme.TEXT_MAIN
	if has_knee and is_red(c, upto):
		tip_col = LothalTheme.WARNING
		label_col = LothalTheme.WARNING
	draw_circle(tip, 2.5, tip_col)
	var ty := clampf(tip.y + 4.0, plot.position.y + 8.0, plot.end.y - (11.0 if has_knee else 0.0))
	draw_string(font, Vector2(plot.end.x + 6.0, ty),
		"%s%s" % [_num(ys[upto]), unit], HORIZONTAL_ALIGNMENT_LEFT, PAD_R - 6.0, small, label_col)
	if has_knee:
		draw_string(font, Vector2(plot.end.x + 6.0, ty + 11.0),
			"%.0f%% left" % left_pct(c, upto), HORIZONTAL_ALIGNMENT_LEFT, PAD_R - 6.0, small, label_col)


## Percent of the pack left at sample `i` of a capacity-used chart (needs the chart's "total").
static func left_pct(c: Dictionary, i: int) -> float:
	var ys: PackedFloat64Array = c.get("y", PackedFloat64Array())
	var total := float(c.get("total", 0.0))
	if ys.size() == 0 or total <= 0.0:
		return 100.0
	return clampf(100.0 * (1.0 - ys[clampi(i, 0, ys.size() - 1)] / total), 0.0, 100.0)


## True when sample `i` of a chart that has a "red_above" level is past it.
static func is_red(c: Dictionary, i: int) -> bool:
	var ys: PackedFloat64Array = c.get("y", PackedFloat64Array())
	if not c.has("red_above") or ys.size() == 0:
		return false
	return ys[clampi(i, 0, ys.size() - 1)] > float(c.get("red_above"))


static func _to_plot(plot: Rect2, x: float, y: float, x_max: float, y_min: float, span_y: float) -> Vector2:
	return Vector2(plot.position.x + plot.size.x * clampf(x / x_max, 0.0, 1.0),
		plot.end.y - plot.size.y * clampf((y - y_min) / span_y, 0.0, 1.0))


static func _num(v: float) -> String:
	if absf(v) < 0.005:
		return "0"
	if absf(v) >= 100.0:
		return "%.0f" % v
	if absf(v) >= 10.0:
		return "%.1f" % v
	return "%.2f" % v


static func _time(s: float) -> String:
	if s >= 5400.0:
		return "%.1f h" % (s / 3600.0)
	if s >= 120.0:
		return "%.0f min" % (s / 60.0)
	return "%.0f s" % s
