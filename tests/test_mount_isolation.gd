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
## THE ARM BEND'S ONCE-PER-TURN CROSSING (207.867 Hz): r = 1.06640, T = 5.7871, +15.249 dB: amplifies.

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
	out.append(TestResult.new("arm bend x once per turn on the FC mount: +15.249 dB, amplifies", _near(float(bend.get("after_db", 0.0)), 15.249) and str(bend.get("verdict", "")) == "amplifies",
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
