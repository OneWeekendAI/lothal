class_name ForceText
extends RefCounted
## Thrust is a FORCE, so the screen says it in newtons. A bench or a vendor table quotes it as grams, which is
## grams-force: the weight of that mass, `g` times it. That figure may follow in brackets, labelled "gf" so it is
## never read as a mass, for the builder who thinks in grams.

const GRAVITY_MPS2 := 9.80665


## 8.0 N for 816 g of thrust: "8.0 N".
static func newtons(grams_force: float, decimals := -1) -> String:
	return "%s N" % (_n(grams_force) if decimals < 0 else ("%." + str(decimals) + "f") % to_n(grams_force))


## "8.0 N (≈ 816 gf)".
static func with_gf(grams_force: float) -> String:
	return "%s N (≈ %s gf)" % [_n(grams_force), _thousands(grams_force)]


## Newtons from a figure already in newtons, with its gf beside it.
static func from_newtons(force_n: float, show_gf := true) -> String:
	var g := force_n / GRAVITY_MPS2 * 1000.0
	return with_gf(g) if show_gf else newtons(g)


static func to_n(grams_force: float) -> float:
	return grams_force * GRAVITY_MPS2 / 1000.0


static func _n(grams_force: float) -> String:
	var n := to_n(grams_force)
	return "%.1f" % n if absf(n) < 100.0 else "%.0f" % n


static func _thousands(value: float) -> String:
	var s := str(roundi(value))
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		if s[i] == "-":
			out = s[i] + out
			continue
		if count > 0 and count % 3 == 0:
			out = "," + out
		out = s[i] + out
		count += 1
	return out
