class_name TestMountIsolation
extends RefCounted
## Frame work item 11: soft mounts (MountIsolation) and their panel in the Vibration tab (MountIsolationPanel). Hand-worked on the
## stock 5", one test per case. tests/mutate_mount_isolation.gd plants each error in MountIsolation.PLANTS and proves this suite
## catches it (sentinel MUTATE11 OK).
##
## THE STOCK 5" FC ON FOUR LORD J-17736-1, by hand (LORD catalogue page 84: axial 17 lb/in = 3.0 N/mm; Masterson page 3: neoprene
## loss factor 0.1):
##   k_total = 4 x 3.0 N/mm = 12 000 N/m;  m = the F405 board, 8.0 g = 0.008 kg
##   f_n = (1 / 2 pi) sqrt(12 000 / 0.008) = sqrt(1.5e6) / 6.28319 = 1224.745 / 6.28319 = 194.924 Hz
##   zeta = 0.1 / 2 = 0.05
##   hover blade pass: 9132.54 rpm x 3 blades / 60 = 456.627 Hz;  r = 456.627 / 194.924 = 2.34259
##   r^2 = 5.48774; (1 - r^2)^2 = 20.1398; (2 zeta r)^2 = 0.234259^2 = 0.054877
##   T = sqrt(1.054877 / 20.1947) = sqrt(0.052236) = 0.228552;  20 log10 T = -12.820 dB: it isolates (r > sqrt 2).
## THE CAMERA ON TWO J-17736-1, radially (3.0 N/mm): f_n = (1 / 2 pi) sqrt(6000 / 0.008) = 866.025 / 6.28319 = 137.832 Hz.
## ON TWO J-3112-1-3, radially (35 lb/in... printed 17.5 N/mm; axial is 8.8): f_n = (1 / 2 pi) sqrt(35 000 / 0.008) = 332.896 Hz.
## THE TOP PLATE'S BLADE-PASS CROSSING (614.431 Hz) on the FC mount: r = 3.15216, T = 0.117261, -18.617 dB.
## THE ARM BEND'S ONCE-PER-TURN CROSSING (173.914 Hz): r = 0.892215, r^2 = 0.796048; (1 - r^2)^2 = 0.041597; (2 zeta r)^2 = 0.0079605;
##   T = sqrt(1.0079605 / 0.0495573) = 4.5099, +13.083 dB: amplifies. (Was 207.867 Hz, +15.249 dB: 4239d06 bends the 45-degree arm at
##   E(45) = 49 GPa, not the 70 GPa along the weave, so the mode is x sqrt(49 / 70) = 0.83666. Re-pinned 2026-12-29.)

const REL := 1.0e-3


static func _near(a: float, b: float, rel := REL) -> bool:
	return absf(a - b) <= rel * maxf(absf(b), 1.0e-12)


static func run() -> Array:
	var out: Array = []
	var catalog := PartsCatalog.load_default()
	var s5 := DesignSession.default_for_class("five_inch")
	var b5 := s5.build(catalog)
	var m5 := VibrationMap.for_build(b5, s5.frame_document())
	var sections := {
		"formula": _formula(),
		"fc": _fc(b5, m5),
		"camera": _camera(b5),
		"hard": _hard(b5, m5),
		"grey": _grey(b5, m5),
		"crossings": _crossings(b5, m5),
		"warnings": _warnings(b5, m5),
		"data": _data(),
		"panel": _panel(catalog),
		"tags": _tags(b5, m5),
		"saved": _saved(catalog),
		"camera mass": _camera_mass(b5, m5),
		"chart": _chart(b5, m5),
		"11c": _leftovers(b5, m5),
	}
	for k in sections:
		out.append(TestResult.new("mount isolation: section '%s' ran" % k, not (sections[k] as Array).is_empty(), ""))
		out.append_array(sections[k])
	return out


static func _formula() -> Array:
	var out: Array = []
	# r = 1, zeta 0.05: T = sqrt(1 + 0.01) / 0.1 = 10.0499.
	out.append(TestResult.new("transmissibility at resonance with zeta 0.05 is sqrt(1.01) / 0.1 = 10.0499",
		_near(MountIsolation.transmissibility(1.0, 0.05), 10.0499), "%.4f" % MountIsolation.transmissibility(1.0, 0.05)))
	# r = sqrt 2: T = 1 for any damping (the crossover).
	var t2 := MountIsolation.transmissibility(sqrt(2.0), 0.3)
	out.append(TestResult.new("transmissibility is 1 at r = sqrt 2 whatever the damping", _near(t2, 1.0, 1.0e-9), "%.6f" % t2))
	out.append(TestResult.new("T = 0.1 is -20 dB", _near(MountIsolation.db(0.1), -20.0, 1.0e-9), "%.4f" % MountIsolation.db(0.1)))
	out.append(TestResult.new("damping ratio is half the loss factor", _near(MountIsolation.zeta_of(0.1), 0.05, 1.0e-9), ""))
	out.append(TestResult.new("r 1.2 with zeta 0.05 amplifies (below sqrt 2, outside the half-power band)",
		MountIsolation.verdict(1.2, 0.05) == "amplifies", MountIsolation.verdict(1.2, 0.05)))
	out.append(TestResult.new("r 1.03 with zeta 0.05 is at resonance", MountIsolation.verdict(1.03, 0.05) == "at resonance", ""))
	out.append(TestResult.new("r 1.5 isolates", MountIsolation.verdict(1.5, 0.05) == "isolates", ""))
	return out


static func _fc(b: Build, m: Dictionary) -> Array:
	var out: Array = []
	var f := MountIsolation.fit(b, MountIsolation.PLACE_FC, "lord_j17736_1")
	out.append(TestResult.new("5in FC on four J-17736-1: f_n = 194.924 Hz by hand", _near(float(f["f_n"]), 194.924), "%.3f Hz" % float(f["f_n"])))
	out.append(TestResult.new("5in FC mount: zeta 0.05 from neoprene's loss factor 0.1", _near(float(f["zeta"]), 0.05, 1.0e-9), "%.3f" % float(f["zeta"])))
	out.append(TestResult.new("5in FC mount: f_n is an estimate, because the board's 8 g is class-typical", str(f["tag"]) == SourceTag.ESTIMATE, str(f["tag"])))
	var a := MountIsolation.against_map(b, m, MountIsolation.PLACE_FC, "lord_j17736_1")
	var hb: Dictionary = a["hover_bp"]
	out.append(TestResult.new("5in hover blade pass is 456.627 Hz", _near(float(hb.get("hz", 0.0)), 456.627), "%.3f" % float(hb.get("hz", 0.0))))
	out.append(TestResult.new("5in FC mount at hover blade pass: T = 0.22855 by hand", _near(float(hb.get("t", 0.0)), 0.228552), "%.5f" % float(hb.get("t", 0.0))))
	out.append(TestResult.new("5in FC mount at hover blade pass: -12.820 dB", _near(float(hb.get("db", 0.0)), -12.820), "%.3f dB" % float(hb.get("db", 0.0))))
	out.append(TestResult.new("5in FC mount at hover blade pass: isolates", str(hb.get("verdict", "")) == "isolates", str(hb.get("verdict", ""))))
	out.append(TestResult.new("5in FC mount: one curve per excitation of the map", (a["lines"] as Array).size() == (m["excitations"] as Array).size(), ""))
	return out


static func _camera(b: Build) -> Array:
	var out: Array = []
	var f := MountIsolation.fit(b, MountIsolation.PLACE_CAMERA, "lord_j17736_1")
	out.append(TestResult.new("5in camera on two J-17736-1, radially: f_n = 137.832 Hz", _near(float(f["f_n"]), 137.832), "%.3f" % float(f["f_n"])))
	var g := MountIsolation.fit(b, MountIsolation.PLACE_CAMERA, "lord_j3112_1_3")
	out.append(TestResult.new("5in camera on two J-3112-1-3 reads the RADIAL rate 17.5 N/mm: f_n = 332.896 Hz", _near(float(g["f_n"]), 332.896), "%.3f" % float(g["f_n"])))
	var warned := false
	for w in g["warnings"]:
		warned = warned or str(w).contains("radial static load")
	out.append(TestResult.new("J-3112-1-3 under a side-mounted camera warns LORD does not recommend a radial static load", warned, ""))
	return out


static func _hard(b: Build, m: Dictionary) -> Array:
	var out: Array = []
	var a := MountIsolation.against_map(b, m, MountIsolation.PLACE_FC, MountIsolation.HARD)
	var all_one := not (a["lines"] as Array).is_empty()
	for l in a["lines"]:
		for p in l["points"]:
			all_one = all_one and is_equal_approx(float(p[2]), 1.0) and is_equal_approx(float(p[3]), 0.0)
	out.append(TestResult.new("hard mount: T = 1 (0 dB) at every excitation, hover to full", all_one, ""))
	var cross_one := not (a["crossings"] as Array).is_empty()
	for c in a["crossings"]:
		cross_one = cross_one and is_equal_approx(float(c["after_t"]), 1.0)
	out.append(TestResult.new("hard mount: every crossing passes through unchanged", cross_one, ""))
	out.append(TestResult.new("hard mount: no warnings", (a["warnings"] as Array).is_empty(), str(a["warnings"])))
	return out


static func _grey(b: Build, m: Dictionary) -> Array:
	var out: Array = []
	for id in ["fpv_silicone_m3", "paulstra_slf_silicone", "lord_j3112_5_1", "fpv_tpu_camera"]:
		var f := MountIsolation.fit(b, MountIsolation.PLACE_FC, id)
		out.append(TestResult.new("%s is not offered, with its reason, and computes no f_n" % id,
			not bool(f["offered"]) and not bool(f["known"]) and str(f["reason"]) != "" and float(f["f_n"]) == 0.0, str(f["reason"])))
	var a := MountIsolation.against_map(b, m, MountIsolation.PLACE_FC, "fpv_silicone_m3")
	out.append(TestResult.new("a not-sourced mount draws no curve and lists no crossing", (a["lines"] as Array).is_empty() and (a["crossings"] as Array).is_empty(), ""))
	var none := Build.new()
	none.absent = {"flight_controller": true}
	out.append(TestResult.new("no FC fitted: the mount computes nothing and says why",
		str(MountIsolation.fit(none, MountIsolation.PLACE_FC, "lord_j17736_1")["reason"]) == MountIsolation.WHY_NO_FC, ""))
	return out


static func _find(a: Dictionary, mode: String, exc: String) -> Dictionary:
	for c in a["crossings"]:
		if str(c["mode_id"]) == mode and str(c["excitation_id"]) == exc:
			return c
	return {}


static func _crossings(b: Build, m: Dictionary) -> Array:
	var out: Array = []
	var a := MountIsolation.against_map(b, m, MountIsolation.PLACE_FC, "lord_j17736_1")
	out.append(TestResult.new("one mount row per crossing of the map", (a["crossings"] as Array).size() == (m["crossings"] as Array).size(), ""))
	var plate := {}
	for c in a["crossings"]:
		if str(c["excitation_id"]) == "bp" and str(c["mode_id"]).begins_with("plate"):
			plate = c
	out.append(TestResult.new("top plate x blade pass on the FC mount: -18.617 dB, isolates", _near(float(plate.get("after_db", 0.0)), -18.617) and str(plate.get("verdict", "")) == "isolates",
		"%.3f %s" % [float(plate.get("after_db", 0.0)), plate.get("verdict", "")]))
	var bend := _find(a, VibrationMap.ID_BEND, "1x")
	out.append(TestResult.new("arm bend x once per turn on the FC mount: +13.083 dB, amplifies", _near(float(bend.get("after_db", 0.0)), 13.083) and str(bend.get("verdict", "")) == "amplifies",
		"%.3f %s" % [float(bend.get("after_db", 0.0)), bend.get("verdict", "")]))
	return out


static func _warnings(b: Build, m: Dictionary) -> Array:
	var out: Array = []
	var a := MountIsolation.against_map(b, m, MountIsolation.PLACE_FC, "lord_j17736_1")
	var inside := false
	for w in a["warnings"]:
		inside = inside or (str(w).contains("194.9") or str(w).contains("195")) and str(w).contains("once per turn") and str(w).contains("amplifies")
	out.append(TestResult.new("the FC mount's own f_n (194.9 Hz) sits inside once per turn's range: warned", inside, str(a["warnings"])))
	var light := false
	for w in a["warnings"]:
		light = light or str(w).contains("% of its 4.0 N rating")
	out.append(TestResult.new("the light load per grommet is said, not hidden", light, ""))
	# The camera on two J-17736-1 (137.832 Hz): once per turn at hover is 9132.54 / 60 = 152.209 Hz, r = 1.10431, already past f_n, so
	# not "inside"; T = sqrt(1.012195 / (0.048180 + 0.012195)) = 4.0945, +12.24 dB; it amplifies until 1x = sqrt 2 f_n = 194.92 Hz.
	var cam := MountIsolation.against_map(b, m, MountIsolation.PLACE_CAMERA, "lord_j17736_1")
	var hover_amp := false
	for w in cam["warnings"]:
		hover_amp = hover_amp or (str(w).contains("just under once per turn at hover") and str(w).contains("+12.2 dB"))
	out.append(TestResult.new("camera mount just under 1x at hover: warned it amplifies from hover up (+12.2 dB)", hover_amp, str(cam["warnings"])))
	return out


static func _data() -> Array:
	var out: Array = []
	var offered := 0
	var all_sourced := true
	for e in MountIsolation.catalogue():
		if bool(e["offered"]):
			offered += 1
			var s := MountIsolation.source(str(e["stiffness_source"]))
			var d := MountIsolation.source(str(e["damping_source"]))
			all_sourced = all_sourced and str(s.get("url", "")).begins_with("https://") and str(d.get("url", "")).begins_with("https://") \
				and str(s.get("page", "")) != "" and str(d.get("page", "")) != ""
	out.append(TestResult.new("four LORD parts are offered", offered == 4, "%d" % offered))
	out.append(TestResult.new("every offered part cites a URL and a page for its stiffness and its damping", all_sourced, ""))
	return out


static func _panel(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var p := MountIsolationPanel.new()
	var s5 := DesignSession.default_for_class("five_inch")
	var b := s5.build(catalog)
	var m := VibrationMap.for_build(b, s5.frame_document())
	p.set_build(b, m)
	var ids := p.item_ids(MountIsolation.PLACE_FC)
	out.append(TestResult.new("panel: the FC list starts with the hard mount", not ids.is_empty() and ids[0] == MountIsolation.HARD, str(ids)))
	var greys := p.disabled_ids(MountIsolation.PLACE_FC)
	out.append(TestResult.new("panel: not-sourced mounts are listed but cannot be picked", greys.has("fpv_silicone_m3") and not greys.has("lord_j17736_1"), str(greys)))
	p.choose(MountIsolation.PLACE_FC, "lord_j17736_1")
	var txt := "\n".join(p.shown_texts())
	out.append(TestResult.new("panel: choosing J-17736-1 shows its f_n", txt.contains("194.9 Hz"), txt.substr(0, 300)))
	out.append(TestResult.new("panel: the before/after rows give the hard 0 dB and the mount's figure", txt.contains("0 dB") and txt.contains("-18.6 dB"), ""))
	out.append(TestResult.new("panel: the inside-the-range warning is on screen", txt.contains("it amplifies there"), ""))
	p.choose(MountIsolation.PLACE_FC, "fpv_silicone_m3")
	out.append(TestResult.new("panel: a not-sourced mount cannot be chosen", p.chosen(MountIsolation.PLACE_FC) == "lord_j17736_1", p.chosen(MountIsolation.PLACE_FC)))
	var leak := false
	for t in p.shown_texts():
		leak = leak or Tpl.leaks_internals(str(t))
	out.append(TestResult.new("panel: no shown text leaks internal names", not leak, ""))
	p.free()
	return out


## 11b: the damping is Masterson's generic neoprene value (estimate, not sourced); the stiffness is LORD's rate at rated load used at
## ~1 % of it (estimate, "extrapolated"); f_n and T inherit the weakest. Shown on the row (Head) and the figure line (Figures).
static func _tags(b: Build, m: Dictionary) -> Array:
	var out: Array = []
	var f := MountIsolation.fit(b, MountIsolation.PLACE_FC, "lord_j17736_1")
	out.append(TestResult.new("damping is tagged estimate (generic neoprene, Masterson calls it approximate), not sourced",
		str(f["damping_tag"]) == SourceTag.ESTIMATE and str(f["damping_note"]).contains("generic neoprene"), str(f["damping_tag"])))
	out.append(TestResult.new("the FC grommet carries 0.5 % of its rating (0.0196 N of 4 N)", _near(float(f["load_fraction"]), 0.0049033), "%.5f" % float(f["load_fraction"])))
	out.append(TestResult.new("stiffness used at 0.5 % of rated load is tagged estimate, extrapolated",
		str(f["stiffness_tag"]) == SourceTag.ESTIMATE and str(f["stiffness_note"]) == MountIsolation.STIFFNESS_NOTE, "%s %s" % [f["stiffness_tag"], f["stiffness_note"]]))
	var a := MountIsolation.against_map(b, m, MountIsolation.PLACE_FC, "lord_j17736_1")
	out.append(TestResult.new("T at hover blade pass carries the weakest tag (estimate)", str(a["hover_bp"].get("tag", "")) == SourceTag.ESTIMATE, str(a["hover_bp"].get("tag", ""))))
	var cr_ok := not (a["crossings"] as Array).is_empty()
	for c in a["crossings"]:
		cr_ok = cr_ok and str(c.get("tag", "")) == SourceTag.ESTIMATE
	out.append(TestResult.new("every crossing's dB carries the weakest tag (estimate)", cr_ok, ""))
	var t1 := MountIsolation.figure_tags(SourceTag.SOURCED, SourceTag.SOURCED, SourceTag.ESTIMATE)
	out.append(TestResult.new("sourced stiffness and mass with estimated damping: f_n derived, T estimate",
		str(t1["fn"]) == SourceTag.DERIVED and str(t1["t"]) == SourceTag.ESTIMATE, str(t1)))
	var t2 := MountIsolation.figure_tags(SourceTag.ESTIMATE, SourceTag.SOURCED, SourceTag.SOURCED)
	out.append(TestResult.new("an extrapolated stiffness alone makes f_n and T estimates", str(t2["fn"]) == SourceTag.ESTIMATE and str(t2["t"]) == SourceTag.ESTIMATE, str(t2)))
	var p := MountIsolationPanel.new()
	p.set_build(b, m)
	p.choose(MountIsolation.PLACE_FC, "lord_j17736_1")
	var head := _text_of(p, MountIsolation.PLACE_FC, "Head")
	var figs := _text_of(p, MountIsolation.PLACE_FC, "Figures")
	out.append(TestResult.new("panel row: the damping says estimate with the reason, never (sourced)",
		head.contains("damping ratio 0.050 (estimate; generic neoprene") and not head.contains("(sourced)"), head))
	out.append(TestResult.new("panel row: the stiffness says extrapolated", head.contains("(estimate; " + MountIsolation.STIFFNESS_NOTE + ")"), head))
	out.append(TestResult.new("panel figure line: the stiffness says extrapolated", figs.contains(MountIsolation.STIFFNESS_NOTE), figs))
	out.append(TestResult.new("panel row: the hover blade pass dB is tagged estimate", head.contains("dB, isolates (estimate)"), head))
	p.free()
	return out


static func _text_of(p: MountIsolationPanel, place: String, node: String) -> String:
	var box: Node = p.boxes[place]
	var n := box.get_node_or_null(node)
	return (n as Label).text if n is Label else ""


## 11b part 1: the choice is saved in the session (and so the project and design files); absent or unoffered is hard.
static func _saved(catalog: PartsCatalog) -> Array:
	var out: Array = []
	var s := DesignSession.default_for_class("five_inch")
	out.append(TestResult.new("a fresh design opens both mounts hard", s.mount_choices() == {"fc": MountIsolation.HARD, "camera": MountIsolation.HARD}, str(s.mount_choices())))
	var p := MountIsolationPanel.new()
	p.session = s
	p.set_build(s.build(catalog), {})
	p.choose(MountIsolation.PLACE_FC, "lord_j17736_8")
	out.append(TestResult.new("choosing a mount in the panel saves it in the session", s.mount_choice(MountIsolation.PLACE_FC) == "lord_j17736_8", str(s.mount_choices())))
	p.free()
	var q := MountIsolationPanel.new()
	q.session = s
	q.set_build(s.build(catalog), {})
	out.append(TestResult.new("a new panel on the session opens on the saved mount", q.chosen(MountIsolation.PLACE_FC) == "lord_j17736_8", q.chosen(MountIsolation.PLACE_FC)))
	q.free()
	out.append(TestResult.new("an unoffered id normalises to hard", MountIsolation.normalise_mount("fpv_silicone_m3") == MountIsolation.HARD and MountIsolation.normalise_mount(null) == MountIsolation.HARD, ""))
	return out


## 11b part 4: the camera mass is the camera alone (data), and the text says so; no bracket is claimed.
static func _camera_mass(b: Build, m: Dictionary) -> Array:
	var out: Array = []
	var sup := MountIsolation.supported(b, MountIsolation.PLACE_CAMERA)
	var cam: Dictionary = b.components.get("camera", {})
	out.append(TestResult.new("the camera's supported mass is the camera record's own mass, nothing added",
		float(sup["mass_g"]) == float(cam.get("mass_g", -1.0)), "%.1f vs %.1f" % [float(sup["mass_g"]), float(cam.get("mass_g", -1.0))]))
	var p := MountIsolationPanel.new()
	p.set_build(b, m)
	p.choose(MountIsolation.PLACE_CAMERA, "lord_j17736_1")
	var figs := _text_of(p, MountIsolation.PLACE_CAMERA, "Figures")
	out.append(TestResult.new("the camera's figure line says the camera alone, no bracket counted",
		figs.contains(MountIsolation.CAMERA_MASS_NOTE) and not figs.contains("with its bracket"), figs))
	p.free()
	return out


## 11b part 5: the 5" FC on J-17736-1 meets its own f_n inside the range, so the curve peaks at T(r = 1) = 10.05, +20.04 dB. The axis
## must reach past it (it stopped at +20) and the hard-mount key must sit clear of the curves (it sat on the 0 dB line, under them).
static func _chart(b: Build, m: Dictionary) -> Array:
	var out: Array = []
	var a := MountIsolation.against_map(b, m, MountIsolation.PLACE_FC, "lord_j17736_1")
	var f: Dictionary = a["fit"]
	var peak := MountIsolation.db(MountIsolation.transmissibility(1.0, float(f["zeta"])))
	out.append(TestResult.new("the FC mount's resonance peak is +20.04 dB by hand", _near(peak, 20.043), "%.3f" % peak))
	var sz := Vector2(640, MountIsolationPanel.CHART_H)
	var lay := MountChart.layout(a["lines"], float(m["hover_throttle"]), sz, peak)
	var plot: Rect2 = lay["plot"]
	var py := float(lay["peak_y"])
	out.append(TestResult.new("the resonance peak lies inside the plot rect, below its top edge (it clipped at +20 dB)",
		py > plot.position.y + 1.0 and py < plot.end.y, "peak y %.1f, plot %s, range %s" % [py, plot, lay["range"]]))
	var inside := true
	var top := INF
	for ln in lay["lines"]:
		for pt in ln["points"]:
			inside = inside and pt.y > plot.position.y and pt.y < plot.end.y
			top = minf(top, pt.y)
	out.append(TestResult.new("every drawn curve point lies inside the plot rect, none on its edge", inside, "highest point y %.1f, plot top %.1f" % [top, plot.position.y]))
	var key: Rect2 = lay["hard_key"]
	out.append(TestResult.new("the hard-mount key sits clear of the plot (no curve can run under it)", not key.intersects(plot) and key.position.y >= 0.0, "%s vs %s" % [key, plot]))
	var c := MountChart.new()
	c.set_lines(a["lines"], float(m["hover_throttle"]), peak)
	out.append(TestResult.new("the chart is handed the peak by the panel's path", is_equal_approx(c.peak_db, peak), ""))
	c.free()
	var p := MountIsolationPanel.new()
	p.set_build(b, m)
	p.choose(MountIsolation.PLACE_FC, "lord_j17736_1")
	out.append(TestResult.new("the panel hands its chart the mount's resonance peak", _near(float((p.charts[MountIsolation.PLACE_FC] as MountChart).peak_db), 20.043), ""))
	p.free()
	return out


## 11c: the leftovers of the 11b retest. A row is built from J-17736-1's and passed to fit(), so each rule is tested on its own.
static func _row(changes: Dictionary, drop := []) -> Dictionary:
	var r: Dictionary = MountIsolation.by_id("lord_j17736_1").duplicate()
	r.merge(changes, true)
	for k in drop:
		r.erase(k)
	return r


static func _leftovers(b: Build, m: Dictionary) -> Array:
	var out: Array = []
	var fc := MountIsolation.PLACE_FC
	# The intro and the data schema no longer claim "both sourced" (every offered part has estimate damping).
	var p := MountIsolationPanel.new()
	p.set_build(b, m)
	var intro := ""
	for t in p.shown_texts():
		if str(t).begins_with("Choose rubber grommets") or str(t).contains("offered"):
			intro += str(t)
	out.append(TestResult.new("panel intro does not claim both figures are sourced", intro != "" and not intro.contains("both sourced"), intro))
	out.append(TestResult.new("panel intro says the figures carry their own tag", intro.contains("own tag"), intro))
	p.free()
	var schema := str(MountIsolation.data().get("_schema", ""))
	out.append(TestResult.new("data schema does not say a part is offered only when both are sourced", not schema.contains("only when both"), ""))
	# A missing damping_tag is read as estimate, never sourced (fail closed).
	var nodt := MountIsolation.fit(b, fc, "test_row", _row({}, ["damping_tag"]))
	out.append(TestResult.new("a row with no damping_tag gives damping estimate, not sourced", str(nodt["damping_tag"]) == SourceTag.ESTIMATE, str(nodt["damping_tag"])))
	var expl := MountIsolation.fit(b, fc, "test_row", _row({"damping_tag": "sourced"}))
	out.append(TestResult.new("a row that says damping_tag sourced gives sourced", str(expl["damping_tag"]) == SourceTag.SOURCED, str(expl["damping_tag"])))
	# Extrapolated only outside the stated load range. The FC grommet carries 0.0196 N.
	var inr := MountIsolation.fit(b, fc, "test_row", _row({"load_range_n": [0.01, 0.05]}))
	out.append(TestResult.new("load inside the stated range (0.01-0.05 N): stiffness sourced, no extrapolated note",
		str(inr["stiffness_tag"]) == SourceTag.SOURCED and str(inr["stiffness_note"]) == "", "%s '%s'" % [inr["stiffness_tag"], inr["stiffness_note"]]))
	var lw := false
	for w in inr["warnings"]:
		lw = lw or str(w).contains("extrapolated")
	out.append(TestResult.new("load inside the stated range: no extrapolated warning", not lw, str(inr["warnings"])))
	var outr := MountIsolation.fit(b, fc, "test_row", _row({"load_range_n": [1.0, 4.0]}))
	out.append(TestResult.new("load below the stated range (1-4 N): stiffness estimate, outside-range note",
		str(outr["stiffness_tag"]) == SourceTag.ESTIMATE and str(outr["stiffness_note"]) == MountIsolation.STIFFNESS_NOTE_RANGE, "%s '%s'" % [outr["stiffness_tag"], outr["stiffness_note"]]))
	var over := MountIsolation.fit(b, fc, "test_row", _row({"load_range_n": [0.001, 0.01]}))
	out.append(TestResult.new("load above the stated range (0.001-0.01 N): stiffness estimate", str(over["stiffness_tag"]) == SourceTag.ESTIMATE, str(over["stiffness_tag"])))
	var norange := MountIsolation.fit(b, fc, "lord_j17736_1")
	out.append(TestResult.new("no stated range (LORD's table): still extrapolated, and says rated load only",
		str(norange["stiffness_tag"]) == SourceTag.ESTIMATE and str(norange["stiffness_note"]).contains("rated load only"), str(norange["stiffness_note"])))
	# T fails on damping alone: stiffness in range (sourced), mass given as sourced (every stock mass is an estimate), damping estimate.
	var only_d := MountIsolation.fit(b, fc, "test_row", _row({"load_range_n": [0.01, 0.05], "damping_tag": "estimate"}), SourceTag.SOURCED)
	out.append(TestResult.new("only damping is an estimate: f_n not estimate, T estimate",
		str(only_d["stiffness_tag"]) == SourceTag.SOURCED and str(only_d["fn_tag"]) != SourceTag.ESTIMATE and str(only_d["t_tag"]) == SourceTag.ESTIMATE,
		"k %s fn %s t %s" % [only_d["stiffness_tag"], only_d["fn_tag"], only_d["t_tag"]]))
	var all_s := MountIsolation.fit(b, fc, "test_row", _row({"load_range_n": [0.01, 0.05], "damping_tag": "sourced"}), SourceTag.SOURCED)
	out.append(TestResult.new("control: damping sourced too, T not estimate", str(all_s["t_tag"]) != SourceTag.ESTIMATE, str(all_s["t_tag"])))
	# Hard-mount line labels all end at 0 dB: laid out so no two rects intersect.
	var a := MountIsolation.against_map(b, m, fc, MountIsolation.HARD)
	var lay := MountChart.layout(a["lines"], float(m["hover_throttle"]), Vector2(640, MountIsolationPanel.CHART_H), NAN)
	var rects: Array = []
	for r in lay["labels"]:
		if (r as Rect2).has_area():
			rects.append(r)
	var clash := ""
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			if (rects[i] as Rect2).intersects(rects[j]):
				clash = "%s x %s" % [rects[i], rects[j]]
	out.append(TestResult.new("hard mount chart: %d line labels laid out, none overlapping" % rects.size(), rects.size() >= 2 and clash == "", clash))
	var inside := true
	for r in rects:
		inside = inside and (r as Rect2).position.y >= 0.0 and (r as Rect2).end.y <= float(MountIsolationPanel.CHART_H)
	out.append(TestResult.new("hard mount chart: every line label is inside the chart", inside, str(rects)))
	return out
