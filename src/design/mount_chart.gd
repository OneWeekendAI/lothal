class_name MountChart
extends Control
## The soft mount's before/after chart (frame work item 11, MountIsolationPanel): throttle across (hover to full), transmissibility up
## in dB. Before is the hard mount, a flat 0 dB line; after is one curve per excitation (MountIsolation.against_map). Below 0 dB the
## mount isolates, above it amplifies. A point with no finite figure (T unbounded exactly at an undamped resonance) is left out of
## the line, never pinned to the edge. `layout()` is pure so tests read what the drawing paints.

const PAD_L := 52
const PAD_R := 88
const PAD_T := 8
const PAD_B := 28
const INKS := [Color(0.36, 0.74, 1.0), Color(0.38, 0.85, 0.58), Color(1.0, 0.74, 0.32), Color(0.80, 0.58, 1.0)]
const SHORT := {"1x": "1x", "2x": "2x", "bp": "blade pass", "2bp": "2x blade"}

var lines: Array = []
var hover_throttle := 0.0


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_lines(p_lines: Array, p_hover_throttle: float) -> void:
	lines = p_lines
	hover_throttle = p_hover_throttle
	queue_redraw()


## The dB range shown: tens covering every finite point and 0 dB.
static func db_range(p_lines: Array) -> Array:
	var lo := 0.0
	var hi := 0.0
	for l in p_lines:
		for p in l["points"]:
			var d := float(p[3])
			if is_finite(d):
				lo = minf(lo, d)
				hi = maxf(hi, d)
	return [floorf(lo / 10.0) * 10.0 - (10.0 if lo == 0.0 else 0.0), ceilf(hi / 10.0) * 10.0 + (10.0 if hi == 0.0 else 0.0)]


static func layout(p_lines: Array, t0: float, sz: Vector2) -> Dictionary:
	var plot := Rect2(PAD_L, PAD_T, maxf(sz.x - PAD_L - PAD_R, 10.0), maxf(sz.y - PAD_T - PAD_B, 10.0))
	var r := db_range(p_lines)
	var d0 := float(r[0])
	var d1 := float(r[1])
	var x_of := func(thr: float) -> float: return plot.position.x + (thr - t0) / maxf(1.0 - t0, 1.0e-6) * plot.size.x
	var y_of := func(d: float) -> float: return plot.end.y - (d - d0) / maxf(d1 - d0, 1.0e-6) * plot.size.y
	var out := {"plot": plot, "range": r, "zero_y": y_of.call(0.0), "lines": [], "ticks": []}
	var tick := d0
	while tick <= d1 + 1.0e-6:
		out["ticks"].append({"db": tick, "y": y_of.call(tick)})
		tick += 10.0
	for i in p_lines.size():
		var l: Dictionary = p_lines[i]
		var pts := PackedVector2Array()
		for p in l["points"]:
			if is_finite(float(p[3])):
				pts.append(Vector2(x_of.call(float(p[0])), y_of.call(float(p[3]))))
		var label := str(SHORT.get(l["id"], l["label"]))
		if str(l["label"]).contains(" and "):
			label = "%dx, blade pass" % roundi(float(l["order"]))
		out["lines"].append({"id": l["id"], "label": label, "points": pts, "ink": INKS[i % INKS.size()]})
	return out


func _draw() -> void:
	var font := get_theme_default_font()
	var fs := LothalTheme.FONT_SIZE_SMALL
	var lay := layout(lines, hover_throttle, size)
	var plot: Rect2 = lay["plot"]
	draw_rect(plot, LothalTheme.PANEL_SUNKEN)
	draw_rect(plot, LothalTheme.BORDER, false, 1.0)
	if lines.is_empty():
		return
	for t in lay["ticks"]:
		var y := float(t["y"])
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), LothalTheme.BORDER, 1.0)
		draw_string(font, Vector2(4, y + 4), "%+d dB" % roundi(float(t["db"])) if float(t["db"]) != 0.0 else "0 dB", HORIZONTAL_ALIGNMENT_LEFT, PAD_L - 6, fs, LothalTheme.TEXT_FAINT)
	var zy := float(lay["zero_y"])
	draw_dashed_line(Vector2(plot.position.x, zy), Vector2(plot.end.x, zy), LothalTheme.TEXT_MUTED, 1.5, 5.0)
	draw_string(font, Vector2(plot.position.x + 6, zy - 4), "hard mount (before), 0 dB", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, LothalTheme.TEXT_MUTED)
	for k in 5:
		var thr := lerpf(hover_throttle, 1.0, float(k) / 4.0)
		var x := plot.position.x + float(k) / 4.0 * plot.size.x
		var s := "%d %%" % roundi(thr * 100.0) + (" hover" if k == 0 else "")
		draw_string(font, Vector2(x - (0.0 if k == 0 else 18.0), plot.end.y + 16), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, LothalTheme.TEXT_FAINT)
	for ln in lay["lines"]:
		var pts: PackedVector2Array = ln["points"]
		if pts.size() >= 2:
			draw_polyline(pts, ln["ink"], 1.5, true)
			var end := pts[pts.size() - 1]
			draw_string(font, Vector2(plot.end.x + 4, clampf(end.y + 4, plot.position.y + 8, plot.end.y)), str(ln["label"]), HORIZONTAL_ALIGNMENT_LEFT, PAD_R - 6, fs, ln["ink"])
