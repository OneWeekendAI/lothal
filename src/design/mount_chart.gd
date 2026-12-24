class_name MountChart
extends Control
## The soft mount's before/after chart (frame work item 11, MountIsolationPanel): throttle across (hover to full), transmissibility up
## in dB. Before is the hard mount, a flat 0 dB line; after is one curve per excitation (MountIsolation.against_map). Below 0 dB the
## mount isolates, above it amplifies. A point with no finite figure (T unbounded exactly at an undamped resonance) is left out of
## the line, never pinned to the edge. `layout()` is pure so tests read what the drawing paints.

const PAD_L := 52
const PAD_R := 88
## The top margin holds the hard-mount key, clear of every curve (it sat on the 0 dB line, under them).
const PAD_T := 22
## Space kept above the highest figure (the sampled curve or the mount's own resonance peak), so a peak never meets the frame's top.
const HEAD_DB := 3.0
const HARD_KEY := "- - hard mount (before), 0 dB"
const PAD_B := 28
const INKS := [Color(0.36, 0.74, 1.0), Color(0.38, 0.85, 0.58), Color(1.0, 0.74, 0.32), Color(0.80, 0.58, 1.0)]
const SHORT := {"1x": "1x", "2x": "2x", "bp": "blade pass", "2bp": "2x blade"}

var lines: Array = []
var hover_throttle := 0.0
## The mount's resonance peak in dB (T at r = 1), or NAN: the sampled curve can step over it, so the range covers it too.
var peak_db := NAN


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_lines(p_lines: Array, p_hover_throttle: float, p_peak_db := NAN) -> void:
	lines = p_lines
	hover_throttle = p_hover_throttle
	peak_db = p_peak_db
	queue_redraw()


## The dB range shown: tens covering every finite point, 0 dB and `peak` (when finite), with at least HEAD_DB above the highest
## figure and below the lowest, so no peak sits on the frame.
static func db_range(p_lines: Array, peak := NAN) -> Array:
	var lo := 0.0
	var hi := 0.0
	for l in p_lines:
		for p in l["points"]:
			var d := float(p[3])
			if is_finite(d):
				lo = minf(lo, d)
				hi = maxf(hi, d)
	if is_finite(peak) and MountIsolation.plant != "chart_no_headroom":
		hi = maxf(hi, peak)
	if MountIsolation.plant == "chart_no_headroom":
		# the old range: the sampled points only, no headroom (the peak between samples went past the top)
		return [floorf(lo / 10.0) * 10.0 - (10.0 if lo == 0.0 else 0.0), ceilf(hi / 10.0) * 10.0 + (10.0 if hi == 0.0 else 0.0)]
	return [floorf((lo - HEAD_DB) / 10.0) * 10.0, ceilf((hi + HEAD_DB) / 10.0) * 10.0]


static func layout(p_lines: Array, t0: float, sz: Vector2, peak := NAN) -> Dictionary:
	var plot := Rect2(PAD_L, PAD_T, maxf(sz.x - PAD_L - PAD_R, 10.0), maxf(sz.y - PAD_T - PAD_B, 10.0))
	var r := db_range(p_lines, peak)
	var d0 := float(r[0])
	var d1 := float(r[1])
	var x_of := func(thr: float) -> float: return plot.position.x + (thr - t0) / maxf(1.0 - t0, 1.0e-6) * plot.size.x
	var y_of := func(d: float) -> float: return plot.end.y - (d - d0) / maxf(d1 - d0, 1.0e-6) * plot.size.y
	var out := {"plot": plot, "range": r, "zero_y": y_of.call(0.0), "lines": [], "ticks": [],
		"peak_y": y_of.call(peak) if is_finite(peak) else NAN}
	# The hard-mount key: in the top margin, above the plot, so no curve can run through it. (Plant: back on the 0 dB line.)
	var fs := float(LothalTheme.FONT_SIZE_SMALL)
	var key_w := fs * 0.6 * float(HARD_KEY.length())
	out["hard_key"] = Rect2(plot.position.x, y_of.call(0.0) - fs - 2.0, key_w, fs + 2.0) if MountIsolation.plant == "chart_key_on_line" \
		else Rect2(plot.position.x, 2.0, key_w, minf(fs + 2.0, PAD_T - 4.0))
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
	out["labels"] = _label_rects(out["lines"], plot, fs)
	return out


## The line-end labels in the right margin, one Rect2 per drawn line (Rect2() for a line too short to draw), laid out so no two
## overlap: each sits at its line's end, then any that would touch the one above is pushed down a row, and the stack is lifted
## back inside the plot if it runs off the bottom. (Hard-mount lines all end at 0 dB and printed on top of each other.)
static func _label_rects(p_lines: Array, plot: Rect2, fs: float) -> Array:
	var h := fs + 2.0
	var rects: Array = []
	var order: Array = []
	for i in p_lines.size():
		var pts: PackedVector2Array = p_lines[i]["points"]
		if pts.size() < 2:
			rects.append(Rect2())
			continue
		var y := clampf(pts[pts.size() - 1].y - h * 0.5, plot.position.y, plot.end.y - h)
		rects.append(Rect2(plot.end.x + 4.0, y, float(PAD_R - 6), h))
		order.append(i)
	if MountIsolation.plant == "chart_labels_overlap":
		return rects
	order.sort_custom(func(a: int, b: int) -> bool: return (rects[a] as Rect2).position.y < (rects[b] as Rect2).position.y or \
		((rects[a] as Rect2).position.y == (rects[b] as Rect2).position.y and a < b))
	for k in range(1, order.size()):
		var prev: Rect2 = rects[order[k - 1]]
		var cur: Rect2 = rects[order[k]]
		if cur.position.y < prev.end.y + 1.0:
			cur.position.y = prev.end.y + 1.0
			rects[order[k]] = cur
	if not order.is_empty():
		var over := (rects[order[order.size() - 1]] as Rect2).end.y - plot.end.y
		if over > 0.0:
			for i in order:
				var r: Rect2 = rects[i]
				r.position.y = maxf(r.position.y - over, 0.0)
				rects[i] = r
	return rects


func _draw() -> void:
	var font := get_theme_default_font()
	var fs := LothalTheme.FONT_SIZE_SMALL
	var lay := layout(lines, hover_throttle, size, peak_db)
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
	var key: Rect2 = lay["hard_key"]
	draw_string(font, Vector2(key.position.x, key.end.y - 2.0), HARD_KEY, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, LothalTheme.TEXT_MUTED)
	for k in 5:
		var thr := lerpf(hover_throttle, 1.0, float(k) / 4.0)
		var x := plot.position.x + float(k) / 4.0 * plot.size.x
		var s := "%d %%" % roundi(thr * 100.0) + (" hover" if k == 0 else "")
		draw_string(font, Vector2(x - (0.0 if k == 0 else 18.0), plot.end.y + 16), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, LothalTheme.TEXT_FAINT)
	var rects: Array = lay["labels"]
	for i in lay["lines"].size():
		var ln: Dictionary = lay["lines"][i]
		var pts: PackedVector2Array = ln["points"]
		if pts.size() >= 2:
			draw_polyline(pts, ln["ink"], 1.5, true)
			var r: Rect2 = rects[i]
			draw_string(font, Vector2(r.position.x, r.end.y - 2.0), str(ln["label"]), HORIZONTAL_ALIGNMENT_LEFT, PAD_R - 6, fs, ln["ink"])
