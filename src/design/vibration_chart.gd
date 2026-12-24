class_name VibrationChart
extends Control
## The one chart of the Vibration tab (FrameVibrationTab): throttle across (hover to full), frequency up on a log scale. Flat lines are
## the computed modes (label, figure and tag at the left); rising lines are the excitations (named at the right); shaded boxes are the
## problem zones (the excitation within the band of a mode). All layout is worked out in `layout()`, a pure function of the map and the
## size, so tests read the same rectangles the drawing paints.

const PAD_L := 52
const PAD_R := 88
const PAD_T := 10
const PAD_B := 30
const LABEL_GAP := 15
const TICKS := [10.0, 20.0, 50.0, 100.0, 200.0, 500.0, 1000.0, 2000.0, 5000.0, 10000.0, 20000.0]
const MODE_INK := LothalTheme.ACCENT
const LINE_INK := Color(0.56, 0.60, 0.67, 0.75)
const ZONE_FILL := Color(1.0, 0.42, 0.36, 0.22)
const ZONE_EDGE := Color(1.0, 0.42, 0.36, 0.7)
const EXCITATION_SHORT := {"1x": "1x", "2x": "2x", "bp": "blade pass", "2bp": "2x blade"}

var map: Dictionary = {}


func _init() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_map(m: Dictionary) -> void:
	map = m
	queue_redraw()


## The frequency range shown, Hz: [lo, hi] on the tick ladder, covering every computed mode and every excitation at hover and full.
static func freq_range(m: Dictionary) -> Array:
	var lo := INF
	var hi := 0.0
	for md in m.get("modes", []):
		if bool(md.get("computed", false)):
			lo = minf(lo, float(md["hz"]))
			hi = maxf(hi, float(md["hz"]))
	for e in m.get("excitations", []):
		lo = minf(lo, float(e["order"]) * float(m.get("hover_rpm", 0.0)) / 60.0)
		hi = maxf(hi, float(e["order"]) * float(m.get("full_rpm", 0.0)) / 60.0)
	if not is_finite(lo) or hi <= 0.0:
		return [10.0, 1000.0]
	var a := 10.0
	for t in TICKS:
		if t <= lo * 0.8:
			a = t
	var b: float = TICKS[TICKS.size() - 1]
	for i in range(TICKS.size() - 1, -1, -1):
		if TICKS[i] >= hi * 1.15:
			b = TICKS[i]
	return [a, b]


## A frequency as the chart and list write it: one decimal under 100 Hz, whole hertz above.
static func hz_text(hz: float) -> String:
	return "%.1f" % hz if hz < 100.0 else "%d" % roundi(hz)


## Everything the chart paints, for a size: {plot, x_of, y_of, modes: [{label, y, label_y, hz, tag}], lines: [{id, label, points}],
## zones: [{rect, mode, excitation}], ticks: [{hz, y}], hover_x}.
static func layout(m: Dictionary, sz: Vector2) -> Dictionary:
	var plot := Rect2(PAD_L, PAD_T, maxf(sz.x - PAD_L - PAD_R, 10.0), maxf(sz.y - PAD_T - PAD_B, 10.0))
	var out := {"plot": plot, "modes": [], "lines": [], "zones": [], "ticks": [], "known": bool(m.get("known", false))}
	if not bool(out["known"]):
		return out
	var fr := freq_range(m)
	var l0 := log(float(fr[0]))
	var l1 := log(float(fr[1]))
	var t0 := float(m["hover_throttle"])
	var x_of := func(thr: float) -> float: return plot.position.x + (thr - t0) / maxf(1.0 - t0, 1.0e-6) * plot.size.x
	var y_of := func(hz: float) -> float: return plot.end.y - (log(maxf(hz, 1.0e-6)) - l0) / (l1 - l0) * plot.size.y
	for t in TICKS:
		if t >= float(fr[0]) and t <= float(fr[1]):
			out["ticks"].append({"hz": t, "y": y_of.call(t)})
	# Mode lines, lowest first; a label that would sit on the one below is lifted clear of it.
	var groups := FrameVibrationTab.grouped_modes(m.get("modes", []))
	groups.sort_custom(func(ga, gb): return float(ga["hz"]) < float(gb["hz"]))
	var last_label_y := INF
	for g in groups:
		var y: float = y_of.call(float(g["hz"]))
		var ly := minf(y - 3.0, last_label_y - LABEL_GAP)
		if VibrationMap.plant == "labels_not_lifted":
			ly = y - 3.0
		last_label_y = ly
		var fig := hz_text(float(g["hz"]))
		if bool(g.get("range", false)):
			fig = "%s to %s" % [hz_text(float(g["hz_lo"])), hz_text(float(g["hz_hi"]))]
		out["modes"].append({"label": "%s %s Hz, %s" % [g["label"], fig, g["tag"]], "y": y, "label_y": ly, "hz": g["hz"],
			"tag": g["tag"], "ids": g["ids"]})
	# Two modes within the band of each other can couple: said on the chart, top right inside the plot.
	out["notes"] = []
	var font := LothalTheme.draw_font()
	var ny := plot.position.y + 4.0
	for cp in m.get("close", []):
		var t := str(cp["text"])
		var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, LothalTheme.FONT_SIZE_SMALL).x
		out["notes"].append({"text": t, "rect": Rect2(plot.end.x - w - 6.0, ny, w, LABEL_GAP - 2.0)})
		ny += LABEL_GAP
	for e in m.get("excitations", []):
		var pts := PackedVector2Array()
		for p in m.get("curve", []):
			pts.append(Vector2(x_of.call(float(p[0])), y_of.call(float(e["order"]) * float(p[1]) / 60.0)))
		var short := str(EXCITATION_SHORT.get(e["id"], e["label"]))
		if str(e["label"]).contains(" and "):
			short = "%dx, blade pass" % roundi(float(e["order"]))
		out["lines"].append({"id": e["id"], "label": short, "points": pts})
	var band_f := float(m.get("band", 0.0))
	for c in m.get("crossings", []):
		var f := float(c["hz"])
		var xa: float = x_of.call(clampf(float(c["zone_lo_throttle"]), t0, 1.0))
		var xb: float = x_of.call(clampf(float(c["zone_hi_throttle"]), t0, 1.0))
		var ya: float = y_of.call(float(c.get("hz_hi", f)) * (1.0 + band_f))
		var yb: float = y_of.call(float(c.get("hz_lo", f)) * (1.0 - band_f))
		out["zones"].append({"rect": Rect2(xa, ya, maxf(xb - xa, 2.0), maxf(yb - ya, 2.0)), "mode": c["mode_id"], "excitation": c["excitation_id"],
			"point": Vector2(x_of.call(clampf(float(c["throttle"]), t0, 1.0)), y_of.call(f)), "in_range": c["in_range"]})
	return out


func _draw() -> void:
	var font := LothalTheme.draw_font()
	var fs := LothalTheme.FONT_SIZE_SMALL
	var lay := layout(map, size)
	var plot: Rect2 = lay["plot"]
	draw_rect(plot, LothalTheme.PANEL_SUNKEN)
	draw_rect(plot, LothalTheme.BORDER, false, 1.0)
	if not bool(lay["known"]):
		return
	for t in lay["ticks"]:
		var y := float(t["y"])
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), LothalTheme.BORDER, 1.0)
		var s := "%dk" % roundi(float(t["hz"]) / 1000.0) if float(t["hz"]) >= 1000.0 else "%d" % roundi(float(t["hz"]))
		draw_string(font, Vector2(4, y + 4), s + " Hz", HORIZONTAL_ALIGNMENT_LEFT, PAD_L - 6, fs, LothalTheme.TEXT_FAINT)
	var t0 := float(map["hover_throttle"])
	for k in 5:
		var thr := lerpf(t0, 1.0, float(k) / 4.0)
		var x := plot.position.x + float(k) / 4.0 * plot.size.x
		var s2 := "%d %%" % roundi(thr * 100.0)
		if k == 0:
			s2 += " hover"
		draw_string(font, Vector2(x - (0.0 if k == 0 else 18.0), plot.end.y + 16), s2, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, LothalTheme.TEXT_FAINT)
	draw_string(font, Vector2(plot.end.x - 40, plot.end.y + 28), "throttle", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, LothalTheme.TEXT_FAINT)
	for z in lay["zones"]:
		draw_rect(z["rect"], ZONE_FILL)
		draw_rect(z["rect"], ZONE_EDGE, false, 1.0)
	for ln in lay["lines"]:
		var pts: PackedVector2Array = ln["points"]
		if pts.size() >= 2:
			draw_polyline(pts, LINE_INK, 1.5, true)
			var end := pts[pts.size() - 1]
			if end.y >= plot.position.y and end.y <= plot.end.y:
				draw_string(font, Vector2(plot.end.x + 4, end.y + 4), str(ln["label"]), HORIZONTAL_ALIGNMENT_LEFT, PAD_R - 6, fs, LothalTheme.TEXT_MUTED)
	for md in lay["modes"]:
		var y := float(md["y"])
		draw_line(Vector2(plot.position.x, y), Vector2(plot.end.x, y), MODE_INK, 2.0)
		draw_string(font, Vector2(plot.position.x + 6, float(md["label_y"])), str(md["label"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, LothalTheme.TEXT_MAIN)
	for nt in lay.get("notes", []):
		var r: Rect2 = nt["rect"]
		draw_string(font, Vector2(r.position.x, r.end.y - 3.0), str(nt["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, LothalTheme.WARNING)
	for z in lay["zones"]:
		if bool(z["in_range"]):
			draw_circle(z["point"], 3.5, LothalTheme.DANGER)
