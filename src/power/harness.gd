class_name Harness
extends RefCounted
## The build's current path, as data — plans/2026-09-10-power-room-design.md §4.2, slice PW2.
##
## Six values: which connector the pack plugs into, which capacitor sits across the ESC's pads,
## and a gauge and a length for each of the two wire runs (the main lead from the connector to the
## stack, and the four motor leads out to the arms). Nothing here is a part you buy except the two
## ids; wire is a gauge and a length, which is WireGauge's whole argument for not being a parts
## file.
##
## ---------------------------------------------------------------------------
## DERIVED DEFAULT, AUTHORED OVERRIDE — THE SHAPE `AssemblyTweaks` ALREADY USES
## ---------------------------------------------------------------------------
##
## Every one of the six has a default that comes OFF THE BUILD, and every one is overridable. The
## mechanism is `AssemblyTweaks.value_mm`'s exactly: a sparse override dictionary, a derived
## default table, and one reader that prefers the first and falls back to the second. Sparse is
## the load-bearing half — an absent key means "whatever the parts imply", not zero, which is what
## lets a default follow the frame you chose instead of freezing at the value the frame happened
## to have when the harness was first touched.
##
## `defaults()` is public for the same reason `AssemblyTweaks.limits()` is: PW4's inspector has to
## show a builder what the default WOULD be beside what they typed, and a panel that recomputed it
## itself would be a second opinion about the aircraft.
##
## ---------------------------------------------------------------------------
## WHAT IS ROUGH HERE, SAID OUT LOUD (design §0)
## ---------------------------------------------------------------------------
##
## Lead lengths are not published by anybody, for any frame, ever. Neither is the gauge a builder
## chose. So the tables below are CLASS-TYPICAL and say so on each line: a 5" freestyle harness is
## 14 AWG to the stack and 20 AWG out to the motors because that is what the 5" freestyle world
## solders, not because a number was measured. Design §0's relaxation is exactly this case — a
## labelled default with an editable field beside it is a starting point with its provenance on
## its face, and it is NOT an invented spec presented as measured.
##
## What that relaxation does NOT cover is where a mass lands, and see `Build.mass_parts()` for the
## axis trap that governs the four motor leads.

# ---------------------------------------------------------------------------
# The six keys
# ---------------------------------------------------------------------------

## Which connector pair the pack plugs into. A part id from connectors.json.
const CONNECTOR := "connector_id"
## The low-ESR electrolytic across the ESC's input pads. A part id from capacitors.json.
const CAPACITOR := "capacitor_id"
## The run from the connector to the ESC's pads. Two conductors — positive and negative — and
## `main_lead_mass_g` is what knows that, not the length.
const MAIN_LEAD_AWG := "main_lead_awg"
const MAIN_LEAD_LENGTH_MM := "main_lead_length_mm"
## The run from the ESC's pads out to ONE motor. Three conductors, because a brushless motor has
## three phases and all three run the length of the arm.
const MOTOR_LEAD_AWG := "motor_lead_awg"
const MOTOR_LEAD_LENGTH_MM := "motor_lead_length_mm"
## The battery strap's type: a part id from straps.json, or "" for none. THE FIRST HALF OF WHAT THE
## FLAT 5 G "REMAINDER" USED TO BE — see `REMAINDER_MASS_G`.
const STRAP := "strap_id"
## How many of that strap hold the pack: 1 or 2 (`STRAP_COUNT_MIN`/`MAX`). Read clamped, stored raw.
const STRAP_COUNT := "strap_count"
## The solder, heat-shrink, tape and zip ties: grams, an explicit labelled ESTIMATE (see
## `SUNDRIES_DEFAULT_G`), the other half of the old remainder.
const SUNDRIES_G := "sundries_mass_g"

## The part ids, held apart from the numbers because they are resolved through the catalog and
## clamped by nothing, where a gauge is checked against WireGauge's table.
const ID_KEYS := [CONNECTOR, CAPACITOR, STRAP]
## A part the builder typed in place of a catalogue row: a connector (any rating, resistance, mass) or
## a capacitor (any capacitance, voltage, mass). The value is a catalogue-shaped row, so everything that
## reads connector_row()/capacitor_row() reads it unchanged. Over-rating is a warning, never a refusal.
const CONNECTOR_CUSTOM := "connector_custom"
const CAPACITOR_CUSTOM := "capacitor_custom"
const CUSTOM_KEYS := [CONNECTOR_CUSTOM, CAPACITOR_CUSTOM]
## The builder's scale: measured grams per weigh-sheet line and free adjustment lines (WeighSheet). Not a harness
## value - it rides in this table only because this table is what a saved project, a twin and an undo step already
## carry, so old files (no key) load unchanged. Shape: {"measured": {line_id: grams}, "adjustments": [{"grams", "note"}]}.
const WEIGH_SHEET := "weigh_sheet"
const NUMBER_KEYS := [MAIN_LEAD_AWG, MAIN_LEAD_LENGTH_MM, MOTOR_LEAD_AWG, MOTOR_LEAD_LENGTH_MM,
	STRAP_COUNT, SUNDRIES_G]

const STRAP_COUNT_MIN := 1
const STRAP_COUNT_MAX := 2

## Conductors in each run. NOT authored per build and not a field: a DC supply is two wires and a
## three-phase motor is three, on every aircraft that has ever been built. Putting them in the
## override table would invite a build with two-phase motors.
const MAIN_LEAD_CONDUCTORS := 2
const MOTOR_LEAD_CONDUCTORS := 3

# ---------------------------------------------------------------------------
# The class-typical tables
# ---------------------------------------------------------------------------

## Main lead gauge and length, and the motor lead's gauge, by the frame's `max_prop_inches`.
##
## Keyed on `max_prop_inches` rather than on `catalog.size_class`, and that is not a preference.
## `size_class` is a browsing STRING that the shipped catalog spells inconsistently by hand —
## "65mm" for a 1.6" whoop, "3\"" for one 3.5" frame and "3.5\"" for another (CustomFrames.
## size_class_for spends a paragraph on why no formula reproduces it). A band table keyed on a
## string nobody normalises is a band table with a hole in it the day somebody adds a frame.
## `max_prop_inches` is a number, is in `specs`, and every frame in the catalog carries one.
##
## Rows are `[max_prop_inches ceiling, main lead AWG, main lead mm, motor lead AWG, the lead length
## the MOTOR ships with]`, ascending, and the LAST row is the catch-all — a 15" frame gets the
## cinelifter's harness rather than nothing. See MOTOR_SUPPLIED_LEAD_MM for what the fifth column
## is for and why it is a column rather than one constant.
##
## EVERY NUMBER IN THIS TABLE IS CLASS-TYPICAL AND NONE OF IT IS MEASURED. The gauges are what
## each class actually solders; the main lead lengths are what a pack sitting on the plate needs
## to reach the stack with enough slack to plug in, which grows with the frame and is not
## proportional to anything in particular.
const CLASS_ROWS := [
	# Whoops. 26 AWG to the stack on a 1S, 28 AWG phases: an 0802 ships with hair, and about
	# 25 mm of it.
	[2.0, 26, 60.0, 28, 25.0],
	# 2.5-3" micros on 2-4S.
	[3.0, 22, 70.0, 26, 40.0],
	# Toothpicks and 3.5" freestyle.
	[4.0, 20, 90.0, 24, 70.0],
	# THE REFERENCE CLASS. 14 AWG main lead is what an XT60 pigtail is made of, 20 AWG is what a
	# 2207 ships with, and it ships with about 100 mm of it.
	[5.5, 14, 120.0, 20, 100.0],
	# 6-7" long range.
	[7.5, 14, 150.0, 18, 150.0],
	# Cinelifters and 10" cruisers on 6S.
	[999.0, 12, 180.0, 16, 200.0],
]

## How much wire a motor lead needs BEYOND the arm it runs along: out of the ESC's pads, around
## the standoffs, along the arm and up into the motor's own leads. 30 mm, ROUGH, and flat rather
## than a fraction of the arm because the awkward part of that route is the middle of the
## aircraft, which does not get bigger as fast as the arm does.
const MOTOR_LEAD_ROUTING_ALLOWANCE_MM := 30.0

## THE STRETCH OF MOTOR LEAD THE MOTOR ALREADY CARRIES — the fifth column of CLASS_ROWS, read
## through `motor_supplied_lead_mm` below. The reason it exists is a double-count, not a refinement.
##
## `motors.json` masses are the motor AS SOLD, and a motor is sold with its phase wires attached —
## the XING2 2207 row says "included wire" in its own source string, and every other row is a
## vendor figure of the same kind. `Build.mass_parts()` puts that whole mass at the arm tip. So a
## harness that then weighed the FULL ESC-to-motor run would count the motor's own leads twice, on
## every build in the catalog, invisibly — the same defect `connectors.json`'s `pigtail_mass_g`
## note exists to prevent, arriving from the other direction.
##
## The resolution is the one that note prescribes: count it once. `motor_lead_length_mm` is the
## WHOLE run, because that is the length PW3's voltage drop and ampacity checks need and the length
## a builder would measure; `motor_lead_mass_g` weighs only the part of it the motor did not bring,
## which is that length less this stub.
##
## A COLUMN RATHER THAN ONE CONSTANT, and that was measured rather than assumed. It was a flat
## 100 mm, and a flat stub is a claim that a 2808 on a 215 mm arm ships with the same pigtail as an
## 0802 on a 32 mm one. It does not, and the flat version put FORTY-THREE GRAMS of "added" motor
## lead on the 10" long-range build — more than a third of its frame — because the run grew with the
## arm while the stub did not. Every figure in the column is ROUGH and class-typical, like every
## other number in this table; what it fixes is not the precision of any one of them but a shape
## that was wrong at both ends of the catalog.
##
## It is deliberately NOT a per-motor spec: no motor publishes its lead length, and adding a
## `lead_length_mm` column to motors.json would be seventeen invented numbers where one labelled
## band table does the same work and is visible in one place.
static func motor_supplied_lead_mm(build: Build) -> float:
	return float(_class_row(build)[4])

## WHAT THE FLAT 5 G WAS, AND WHAT IT IS NOW.
##
## Until item 5 this was one constant, 5 g at the origin, and `Build.mass_parts()` called it "straps,
## tape, solder and heat-shrink". git history (b4b1282, PW2) says it is what PW2 had left once the
## connector, the two wire runs and the capacitor became objects: it was authored as "a battery strap
## and a few centimetres of shrink on a 5-inch". It is NOT wire. Every conductor is already weighed by
## `main_lead_mass_g` and `motor_lead_mass_g` (gauge x length), so deriving any of it from the wire
## model would count that copper twice. It is two different things:
##
##   - the BATTERY STRAP, a real part with a real size, a catalog row (straps.json), a count of 1 or 2
##     and a position (the pack);
##   - the SUNDRIES, solder, heat-shrink, tape and zip ties, which nobody publishes and which scale with
##     nothing Lothal measures. Kept as one labelled ESTIMATE in grams (`SUNDRIES_G`), at the origin
##     where something that is everywhere belongs, and shown in the Harness tab as "est.".
##
## The two defaults (1 x `DEFAULT_STRAP_ID`, 2.5 g, plus `SUNDRIES_DEFAULT_G`, 2.5 g) sum to this
## constant, which is asserted by tests/test_straps_harness.gd against the catalog, so the split
## cannot drift off the 5 g every saved design was weighed with.
const REMAINDER_MASS_G := 5.0

## The strap a design carries when the builder has not chosen one: a common 5" size, 2.5 g, half the
## old remainder. See straps.json for how rough its mass is.
const DEFAULT_STRAP_ID := "strap_20x250_kevlar"

## The estimate for solder, shrink, tape and zip ties: the other half of the old 5 g. ROUGH, labelled
## "est." wherever it is shown, editable. Not derivable from anything on the build.
const SUNDRIES_DEFAULT_G := 2.5

## The ceiling on the sundries box. A sanity bound on a typed number; Lothal stores what it is given.
const SUNDRIES_MAX_G := 20.0

## What of a connector pair the AIRCRAFT carries: one half of it. See `connector_mass_g` for the
## double-count this prevents. Exactly a half rather than a measured split — the two halves of an
## XT60 are near enough the same object, and no vendor publishes them separately.
const AIRCRAFT_SIDE_SHARE := 0.5

## The capacitor's default, by pack cell count — the §3.4 rule's own variable, since the one thing
## that actually decides a capacitor is whether its voltage rating survives a full pack. A 6S rests
## at 22.2 V and charges to 25.2, so nothing below 35 V is admissible there; a 1S whoop cannot fit
## a 35 V can under the AIO. Rows are `[cell ceiling, capacitor id]`, ascending, last row catch-all.
const CAPACITOR_ROWS := [
	[2, "cap_220uf_16v"],
	[4, "cap_470uf_35v"],
	[99, "cap_1000uf_35v"],
]

## Only the values the builder has actually set. Sparse — see the header.
var _overrides: Dictionary = {}


## What the parts imply, for every one of the nine. Nothing here is authored per build: the two
## wire rows come off the frame's own `max_prop_inches`, the motor lead length off the arm, the
## connector off the PACK'S OWN `catalog.connector` — which is the join connectors.json's schema
## block exists to keep spelled one way — and the capacitor off the pack's cell count.
static func defaults(build: Build) -> Dictionary:
	var row := _class_row(build)
	return {
		CONNECTOR: _connector_for_pack(build),
		CAPACITOR: _capacitor_for_pack(build),
		MAIN_LEAD_AWG: int(row[1]),
		MAIN_LEAD_LENGTH_MM: float(row[2]),
		MOTOR_LEAD_AWG: int(row[3]),
		# The arm the lead runs along, plus what the route costs beyond it. The one default here
		# that is derived from a MEASURED number — the frame publishes its arm — rather than from a
		# class band.
		MOTOR_LEAD_LENGTH_MM: build.arm_m * 1000.0 + MOTOR_LEAD_ROUTING_ALLOWANCE_MM,
		STRAP: DEFAULT_STRAP_ID,
		STRAP_COUNT: STRAP_COUNT_MIN,
		SUNDRIES_G: SUNDRIES_DEFAULT_G,
	}


## Records a value. Stored UNCLAMPED, on AssemblyTweaks.set_mm's precedent and for its reason: a
## 12 AWG main lead authored for a cinelifter has to still be 12 AWG when the cinelifter goes back
## on, and silently rewriting the builder's number because a toothpick is currently fitted is the
## same mistake in a different place. A gauge the table does not carry is caught where it is READ
## (WireGauge refuses rather than interpolating), not here.
func set_value(key: String, authored: Variant) -> void:
	if not ID_KEYS.has(key) and not NUMBER_KEYS.has(key) and not CUSTOM_KEYS.has(key):
		push_error("unknown harness value: %s" % key)
		return
	_overrides[key] = authored
	# A catalogue pick and a typed part are two answers to the same question: the later one wins.
	if _PAIRED.has(key):
		_overrides.erase(_PAIRED[key])


## Each id key and the typed-part key that answers the same question.
const _PAIRED := {
	"connector_id": "connector_custom", "connector_custom": "connector_id",
	"capacitor_id": "capacitor_custom", "capacitor_custom": "capacitor_id",
}


func has_override(key: String) -> bool:
	return _overrides.has(key)


## Back to what the parts imply, for one value or for all of them.
func clear(key: String) -> void:
	_overrides.erase(key)
	# "Default" on the part also forgets a typed part of that kind.
	if key == CONNECTOR or key == CAPACITOR:
		_overrides.erase(_PAIRED[key])


func reset() -> void:
	# The scale readings are not harness choices: resetting the leads does not forget what the builder weighed.
	var kept: Variant = _overrides.get(WEIGH_SHEET)
	_overrides.clear()
	if kept != null:
		_overrides[WEIGH_SHEET] = kept


## The builder's weigh-sheet edits (see WEIGH_SHEET), always with both keys present. A copy.
func weigh_edits() -> Dictionary:
	var stored: Variant = _overrides.get(WEIGH_SHEET, {})
	var out := {"measured": {}, "adjustments": []}
	if stored is Dictionary:
		var m: Variant = (stored as Dictionary).get("measured", {})
		if m is Dictionary:
			out["measured"] = (m as Dictionary).duplicate(true)
		var a: Variant = (stored as Dictionary).get("adjustments", [])
		if a is Array:
			out["adjustments"] = (a as Array).duplicate(true)
	return out


## Stores the edits; an empty table removes the key so an untouched sheet saves exactly as before.
func set_weigh_edits(edits: Dictionary) -> void:
	if (edits.get("measured", {}) as Dictionary).is_empty() and (edits.get("adjustments", []) as Array).is_empty():
		_overrides.erase(WEIGH_SHEET)
	else:
		_overrides[WEIGH_SHEET] = edits.duplicate(true)


## The value in force: what was set, or the derived default. THE ONE READER, so a caller cannot
## invent a different default for a key it happens to know about.
func value(key: String, build: Build) -> Variant:
	if _overrides.has(key):
		return _overrides[key]
	return defaults(build)[key]


## Every value in force, in one dictionary — the shape `AssemblyTweaks.resolved_m` hands the
## geometry, and for the same reason: one crossing point rather than six.
func resolved(build: Build) -> Dictionary:
	var out := defaults(build)
	for key in _overrides:
		if key != WEIGH_SHEET:
			out[key] = _overrides[key]
	return out


## The overrides alone, for persistence and for `Build.at_air`'s twin. Sparse, so a saved harness
## carries only what was authored and picks up new defaults when the parts under it move.
func overrides() -> Dictionary:
	return _overrides.duplicate()


static func from_overrides(stored: Dictionary) -> Harness:
	var harness := Harness.new()
	for key in stored:
		if ID_KEYS.has(key) or NUMBER_KEYS.has(key) or CUSTOM_KEYS.has(key) or key == WEIGH_SHEET:
			harness._overrides[key] = stored[key]
	return harness


# ---------------------------------------------------------------------------
# Masses
# ---------------------------------------------------------------------------

## The main lead: both conductors, at the authored length and gauge.
func main_lead_mass_g(build: Build) -> float:
	return MAIN_LEAD_CONDUCTORS * WireGauge.mass_g(
		int(value(MAIN_LEAD_AWG, build)),
		float(value(MAIN_LEAD_LENGTH_MM, build)) / 1000.0)


## ONE motor lead: three conductors, over the part of the run the motor did not bring with it.
## See MOTOR_SUPPLIED_LEAD_MM for why that subtraction is here and not a fudge.
##
## Floored at zero rather than going negative: a run shorter than the leads the motor came with
## means those leads reach the board and the harness adds no wire, which is a real build and not an
## error. A builder in that position trims, and trimmings do not fly.
func motor_lead_mass_g(build: Build) -> float:
	var added_mm := maxf(
		float(value(MOTOR_LEAD_LENGTH_MM, build)) - motor_supplied_lead_mm(build), 0.0)
	return MOTOR_LEAD_CONDUCTORS * WireGauge.mass_g(
		int(value(MOTOR_LEAD_AWG, build)), added_mm / 1000.0)


## The connector pair, off its catalog row. Zero for a build whose connector id resolves to
## nothing, which is a pack-side family with no row rather than a build with no plug.
##
## HALF THE PAIR, AND THAT IS THE THIRD DOUBLE-COUNT THIS SLICE HAD TO SETTLE. connectors.json's
## `mass_g` is the mass of the PAIR, male and female together, and its schema block says that is
## "what a build actually carries". Wiring it up showed that it is not: the female half is soldered
## to the PACK, and `batteries.json`'s masses are published pack weights, which a manufacturer
## measures with the lead and the plug already on it. Counting the pair here puts the pack's own
## plug on the aircraft twice. So the aircraft carries its half — see AIRCRAFT_SIDE_SHARE — and the
## other half stays where it was already being weighed.
##
## `pigtail_mass_g` IS DELIBERATELY NOT READ HERE, and connectors.json's schema block names this
## as the choice PW2 had to make. A housed XT60H ships pre-soldered to a short lead pair, and that
## stretch of wire is ALREADY modelled — by `main_lead_mass_g` above, at the builder's own gauge
## and the builder's own length. Adding the row's figure to it would weigh the same copper twice.
## The modelled lead wins because it is the one the builder can change: counting the pigtail
## instead would make part of the length field inert, and a slider that moves a number less than it
## says it does is worse than one that does not exist.
func connector_mass_g(build: Build) -> float:
	return float(connector_row(build).get("mass_g", 0.0)) * AIRCRAFT_SIDE_SHARE


func capacitor_mass_g(build: Build) -> float:
	return float(capacitor_row(build).get("mass_g", 0.0))


## Everything the harness weighs. Four motor leads, not one — the count lives here so that
## `Build.mass_parts()` appending four `PartMass` entries and this function are the same claim,
## which is what makes the "mass equals the sum of its parts" check able to fail.
func total_mass_g(build: Build) -> float:
	return connector_mass_g(build) + main_lead_mass_g(build) \
		+ build.motor_count() * motor_lead_mass_g(build) \
		+ capacitor_mass_g(build) + (strap_mass_g(build) + sundries_mass_g(build))


## The straps the builder has chosen, or the default's mass when none has been. See `strap_mass_g`.
##
## A strap type of "" is a real choice (a velcro-only build, a printed clip) and weighs nothing; the
## count is read as 1 or more (the usual top is 2; more is kept and warned about).
func strap_row(build: Build) -> Dictionary:
	return _row_for(build, STRAP)


func strap_count(build: Build) -> int:
	return maxi(roundi(float(value(STRAP_COUNT, build))), STRAP_COUNT_MIN)


## The straps' total mass: one strap's catalog mass x the count. Zero with no strap fitted.
func strap_mass_g(build: Build) -> float:
	return float(strap_row(build).get("mass_g", 0.0)) * strap_count(build)


## The estimate for solder, shrink, tape and zip ties. Floored at zero: a negative box is a typo.
func sundries_mass_g(build: Build) -> float:
	return maxf(float(value(SUNDRIES_G, build)), 0.0)


## Whether the builder has chosen the straps (a type or a count). While not, the default strap is
## carried WITH the sundries as the one lump at the origin that every saved design was weighed with,
## so a design that never touched this keeps its weight AND its centre of mass to the last bit.
## Choosing a strap, even the default one, moves its mass to the pack, where a strap is.
func straps_authored() -> bool:
	return has_override(STRAP) or has_override(STRAP_COUNT)


## What is carried at the pack: the straps, once chosen.
func strap_pack_mass_g(build: Build) -> float:
	return strap_mass_g(build) if straps_authored() else 0.0


## What is carried at the origin: the sundries, plus the default strap while no strap is chosen.
func origin_mass_g(build: Build) -> float:
	return sundries_mass_g(build) + (0.0 if straps_authored() else strap_mass_g(build))


## The capacitor's can as a box in body axes: the diameter across X and Z, the height up Y, because
## an electrolytic stands on the ESC's pads. Falls back to a 10 mm cube for a row with no published
## dimensions, on `Build.component_size_of`'s precedent and for its reason.
func capacitor_size_m(build: Build) -> Vector3:
	var specs: Dictionary = capacitor_row(build).get("specs", {})
	var diameter := float(specs.get("diameter_mm", 0.0))
	var height := float(specs.get("height_mm", 0.0))
	if diameter > 0.0 and height > 0.0:
		return Vector3(diameter, height, diameter) / 1000.0
	return Vector3.ONE * 0.010


## A thin rod's own inertia about its own centre, as an axis-aligned diagonal.
##
##     I = m L^2 / 12 * (E - d (x) d)
##
## which for a unit axis `d` has diagonal entries `m L^2 / 12 * (1 - d_i^2)` — so a lead running
## along Z contributes nothing about Z and a lead running out along an arm at 45 degrees splits its
## transverse term between X and Z. The off-diagonal terms of that outer product are dropped, which
## is the same diagonal-only convention `InertiaPrimitives` states for every other primitive in the
## project; on a 40 mm lead the whole local tensor is three orders below the parallel-axis term
## that carries it out to the arm.
##
## THE CONDUCTOR'S OWN RADIUS IS IGNORED — a thin rod, not a cylinder. A 20 AWG bundle is under a
## millimetre across and its radial term is quadratic in that, which is smaller than the roughness
## already in the length.
static func rod_diag_kg_m2(mass_kg: float, length_m: float, axis: Vector3) -> Vector3:
	if mass_kg <= 0.0 or length_m <= 0.0 or axis.length_squared() <= 0.0:
		return Vector3.ZERO
	var d := axis.normalized()
	var scale := mass_kg * length_m * length_m / 12.0
	return Vector3(
		scale * (1.0 - d.x * d.x),
		scale * (1.0 - d.y * d.y),
		scale * (1.0 - d.z * d.z))


# ---------------------------------------------------------------------------
# Derivation internals
# ---------------------------------------------------------------------------

static func _class_row(build: Build) -> Array:
	var inches := 0.0
	if not build.frame.is_empty():
		inches = float((build.frame.get("specs", {}) as Dictionary).get("max_prop_inches", 0.0))
	for row in CLASS_ROWS:
		if inches <= float(row[0]):
			return row
	return CLASS_ROWS[CLASS_ROWS.size() - 1]


## The connector row whose family is the one the PACK terminates in. This is the join in the
## direction that matters for a default: a builder who chooses a 6S pack with an XT60 on it wants
## an XT60 on the aircraft, and nothing else is a sensible starting point.
##
## Empty when nothing matches — a pack in a family with no row, which `test_power_parts.gd` already
## makes impossible for the shipped catalog and which a custom pack could still produce. Empty
## means no connector fitted and therefore no connector mass, which is honest: the alternative is
## planting a default plug the builder never chose and charging them six grams for it.
static func _connector_for_pack(build: Build) -> String:
	if build.catalog == null or build.battery.is_empty():
		return ""
	var family := String((build.battery.get("catalog", {}) as Dictionary).get("connector", ""))
	if family == "":
		return ""
	for row in build.catalog.list_category("connector"):
		if String((row.get("catalog", {}) as Dictionary).get("family", "")) == family:
			return String(row.get("part_id", ""))
	return ""


static func _capacitor_for_pack(build: Build) -> String:
	var cells := 0
	if not build.battery.is_empty():
		cells = int(float((build.battery.get("specs", {}) as Dictionary).get("cells", 0)))
	for row in CAPACITOR_ROWS:
		if cells <= int(row[0]):
			return String(row[1])
	return String(CAPACITOR_ROWS[CAPACITOR_ROWS.size() - 1][1])


## The catalog rows the two fitted ids resolve to. Public because PW3's checks read the connector's
## rating, its family and its contact resistance, and PW5's inspector shows all three: a caller that
## did its own `catalog.get_part(harness.value(...))` would be a second place the override table is
## consulted, which is the one thing `value()` exists to prevent.
##
## Empty for nothing fitted, which is a real state and not an error — see `_connector_for_pack`.
func connector_row(build: Build) -> Dictionary:
	if _overrides.has(CONNECTOR_CUSTOM) and not _overrides.has(CONNECTOR):
		return custom_row(_overrides[CONNECTOR_CUSTOM], "connector")
	# A pack designed with its own plug (any rating) carries the row in its catalog block.
	if not _overrides.has(CONNECTOR) and build.battery != null:
		var spec: Variant = (build.battery.get("catalog", {}) as Dictionary).get("connector_spec", null)
		if spec is Dictionary and not (spec as Dictionary).is_empty():
			return custom_row(spec, "connector")
	return _row_for(build, CONNECTOR)


func capacitor_row(build: Build) -> Dictionary:
	if _overrides.has(CAPACITOR_CUSTOM) and not _overrides.has(CAPACITOR):
		return custom_row(_overrides[CAPACITOR_CUSTOM], "capacitor")
	return _row_for(build, CAPACITOR)


## A typed connector or capacitor as a catalogue-shaped row. Connector fields: family, continuous_a,
## burst_a, contact_resistance_ohm, mass_g. Capacitor fields: capacitance_uf, voltage_v, esr_ohm,
## diameter_mm, height_mm, mass_g. Anything missing is a plain zero (no figure typed), never a refusal.
static func custom_row(typed: Variant, category: String) -> Dictionary:
	var t: Dictionary = typed if typed is Dictionary else {}
	if category == "connector":
		var amps := float(t.get("continuous_a", 0.0))
		return {
			"part_id": "custom_connector", "name": String(t.get("name", "Custom connector")),
			"category": "connector", "mass_g": float(t.get("mass_g", 0.0)),
			"specs": {"continuous_a": amps, "burst_a": float(t.get("burst_a", amps)),
				"contact_resistance_ohm": float(t.get("contact_resistance_ohm", 0.0)),
				"pigtail_mass_g": 0.0},
			"catalog": {"family": String(t.get("family", "Custom")), "shipped_on_packs": false},
		}
	return {
		"part_id": "custom_capacitor", "name": String(t.get("name", "Custom capacitor")),
		"category": "capacitor", "mass_g": float(t.get("mass_g", 0.0)),
		"specs": {"capacitance_uf": float(t.get("capacitance_uf", 0.0)),
			"voltage_v": float(t.get("voltage_v", 0.0)), "esr_ohm": float(t.get("esr_ohm", 0.0)),
			"diameter_mm": float(t.get("diameter_mm", 10.0)), "height_mm": float(t.get("height_mm", 20.0))},
		"catalog": {},
	}


func _row_for(build: Build, key: String) -> Dictionary:
	if build.catalog == null:
		return {}
	var part_id := String(value(key, build))
	if part_id == "":
		return {}
	return build.catalog.get_part(part_id)
