class_name Build
extends RefCounted
## A chosen set of parts turned into physics and into the five numbers the user reads.
## This is the layer that makes Lothal a design workbench rather than a flight sim: every
## selectable spec in data/parts/ reaches the dynamics through here, and nothing reaches
## the dynamics any other way.
##
## The five derived stats (parts.md) recompute on every part change:
##   all-up weight · thrust-to-weight · hover throttle % · est. flight time · top speed

const INCH_M := 0.0254
## Thrust of a coaxial pair's LOWER rotor relative to an isolated rotor at the same RPM, because it
## works in the upper rotor's accelerated wake (its torque and current are NOT reduced). The published
## loss in thrust-per-watt for coaxial pairs is 16-27 % (Soton aerospace-03-00032: 22 % at z/D > 0.25, 27 %
## at 0.05; preprints 202411.1275: 16 % for unequal props), and heavy-lift-research.md section 4 takes
## 18 % at z/D about 0.2. At equal total thrust the pair's efficiency is ((1 + x) / 2) ^ 1.5 (rpm rises
## by sqrt(2 / (1 + x)), power by its cube): 0.8 gave only 14.6 % loss, below the published range;
## 0.75 gives 18.1 %. APPROXIMATE, not measured for any motor in the catalog. Applies only where a
## frame's `motors_per_arm` exceeds 1.
const COAXIAL_LOWER_ROTOR_THRUST := 0.75
## Gap between the upper and lower rotor of a coaxial pair beyond the stator height (m).
const COAXIAL_EXTRA_GAP_M := 0.010
const GRAVITY_MPS2 := 9.81
## Standard sea-level air, and no longer "the air". It is the DEFAULT and the ORACLE's value —
## what a Build is flown in when nobody says where they fly, which is what keeps ReferenceBuild
## at 496.0 g / 11.69:1 / 29.6% for ever. Derived through AirDensity rather than written as 1.225
## so the two cannot drift; the Rust copy is pinned to this one by tests/test_rust_constants.gd.
const AIR_DENSITY_KGM3 := 1.225

## How far the reachable thrust may fall below the bench figure before warnings() names the pack.
##
## A PICKED CONSTANT, and flagged as one deliberately. It is not a boundary in the physics — sag is
## a continuum, and every pack is somewhere on it. What it marks is the point at which the bench
## figure stops being a useful prediction of the aircraft, which is a judgement about a reader
## rather than about a battery. It survives as a threshold only because what it gates is a
## LIMITING statement that names the binding part, and the two figures either side of it are both
## printed in the sentence — so a builder reading it can see the continuum the constant sits on.
const SAG_WORTH_NAMING := 0.75

## The same kind of constant, for the same kind of statement: the fraction of static thrust a prop
## must still be making at the build's own top speed before Lothal stops to mention the pitch.
##
## A PICKED CONSTANT, and a round one. Unloading is a continuum too — every prop is somewhere on it
## the moment the aircraft moves — and half is a reader's threshold, not a boundary in the physics.
## It is also the level at which the answer to "why is this thing slow?" changes: below it, the
## limit is the propeller rather than the airframe, and that is a different part to go and swap.
## Stated for the record because it is the sort of number that gets fitted after the fact: the
## reference build sits at 0.60 and therefore does not warn, and that is where it landed rather
## than where it was aimed.
const UNLOADING_WORTH_NAMING := 0.50

## THE 55 g ELECTRONICS BUDGET, AND WHAT PW2 DID TO IT.
##
## It was: a flat fixed electronics package — FC+ESC stack, camera, VTX, antenna, receiver, wiring
## — 55 g of real mass carried as a constant, with each component that grew a physical form taking
## its share OUT of it rather than being added beside it. That is what CARVED_SHARES below records,
## and the REMAINDER was `wiring_mass_g()`: 14 g standing for wiring, connector, capacitor, solder
## and straps, lumped at the origin.
##
## THE REMAINDER MECHANISM IS RETIRED (plans/2026-09-10-power-room-design.md §4.4). The harness is
## now real objects with real masses in real places — see `Harness` and `mass_parts()` — so there
## is nothing left for a budget to be the leftover of, and this aircraft's electronics no longer
## sum to 55 g. That is why this constant is no longer called ELECTRONICS_MASS_G: it stopped being
## the mass of anything, and a constant that keeps its name while changing its meaning is the
## quietest kind of wrong.
##
## WHAT IT STILL IS: the budget the six shares in CARVED_SHARES were cut from, which is exactly
## what makes "does the budget still balance" an arithmetic question rather than an inspection —
## a seventh share that grew past what the budget has left is still an error worth catching. It is
## also the figure FramePlausibility quotes at the builder when it says how much of a small
## aircraft is electronics; replacing that sentence with the build's own electronics mass is PW4's,
## not this slice's.
##
## WHAT IT IS NOT, ANY MORE: a bound on the aircraft. The reference build's all-up weight moved
## when the harness became real, and the whole point of PW2 being its own slice is that the figure
## follows the model rather than the other way round. See docs/lothal/parts.md for the new number.
const ELECTRONICS_BUDGET_G := 55.0
## The box the SURVIVING REMAINDER is carried in: straps, tape, solder and heat-shrink, at the
## origin, which is where a thing that genuinely is everywhere belongs. Its SIZE stayed as it was
## rather than shrinking with the mass — an inertia box is linear in mass, and every entry that has
## since come out of the lump carries the difference honestly in its own box.
##
## It used to hold camera, VTX, antenna, receiver and wiring; LTHL-11 took the first four out and
## PW2 took the wiring, the connector and the capacitor. What is left is the sundries estimate
## (`Harness.SUNDRIES_G`) and, until a strap is chosen, the default strap.
const ELECTRONICS_SIZE_M := Vector3(0.030, 0.015, 0.030)

## The FC/ESC stack's share of that budget, straight off parts.md's published breakdown of the
## fixed electronics package rather than re-estimated here. Taken OUT of ELECTRONICS_BUDGET_G, not
## added to it, which leaves 35 g of camera, VTX, antenna, receiver and wiring lumped at the origin.
## (This line read 43 g until build-level validation went looking for the number: 43 was the remainder
## when only the ESC had been carved out, and nothing updated it when the FC's 8 g followed. The code
## below has always computed 55 - 8 - 12; only the prose was stale.)
## The FLIGHT CONTROLLER's BUDGETED share, which is what the lump gives up rather than what any
## particular board weighs — the same shape ESC_BUDGET_MASS_G has, and for the same reason. Was
## 12 g of "FC/ESC stack" while the two were one lumped constant; unbundling the ESC into a
## catalog part forced honest figures for both, and a real F4 board is about 8 g against a real
## 45 A 4-in-1's 12 g.
##
## The reference board weighs exactly this, so the reference build's 496 g is unchanged to the
## gram; fit the H743 instead and the aircraft gets 4 g heavier, which is the right answer and the
## whole reason the flight controller stopped being a constant.
const FC_BUDGET_MASS_G := 8.0

## The ESC's BUDGETED share, which is what the lump gives up rather than what any particular board
## weighs. The reference build's 45 A 4-in-1 weighs exactly this, so its 496 g is unchanged to the
## gram; fit the 80 A board instead and the aircraft gets 6 g heavier, which is the right answer and
## the whole reason the ESC stopped being a constant.
const ESC_BUDGET_MASS_G := 12.0

## The flight controller share the CLASS budgets, for the "heavier than budgeted" description only (fc_mass_budget): the
## mass of the board the class seeds (DroneClass seed.flight_controller, a catalogue figure), never below the 5 inch
## FC_BUDGET_MASS_G. A heavy class budgets its own Cube Orange (76 g), so the Cube is not "68 g over" on a 24 kg
## aircraft; a lump-and-carve budget gives the same aircraft mass either way (total = lump - carved + parts, and a
## class's lump grows by what its carve grows), so this moves a message and no physics. Only the FC has a budget message.
static var _class_fc_cache := {}


func fc_budget_g() -> float:
	if class_id == "":
		return FC_BUDGET_MASS_G
	if not _class_fc_cache.has(class_id):
		var seeded_id := String((DroneClass.by_id(class_id).get("seed", {}) as Dictionary).get("flight_controller", ""))
		var seeded := PartsCatalog.load_default().get_part(seeded_id) if seeded_id != "" else {}
		_class_fc_cache[class_id] = maxf(FC_BUDGET_MASS_G, float(seeded.get("mass_g", 0.0)))
	return float(_class_fc_cache[class_id])

## Kept as the sum of the two, because several places still speak of "the stack" as one object —
## it is still one object on the aircraft, bolted through one pattern.
const STACK_MASS_G := FC_BUDGET_MASS_G + ESC_BUDGET_MASS_G

## The CAMERA's budgeted share, and the three that follow it: the same shape FC_BUDGET_MASS_G and
## ESC_BUDGET_MASS_G have, for the same reason, and taken OUT of ELECTRONICS_BUDGET_G rather than
## added beside it. The default part in each category weighs exactly its share, so the reference
## build is unchanged at 496.0 g to the gram; fit a heavier one and the aircraft gains exactly the
## excess, which is the pattern the H743's 4 g overage already established.
##
## The four numbers are a breakdown of the 35 g that was left after the stack came out, and they
## are the class-typical masses of the parts a 5" freestyle actually carries: an 8 g micro camera,
## a 6 g 400 mW transmitter, a 5 g u.FL antenna and a 2 g receiver. Each has a default entry in its
## own category file that weighs it, and each of those entries states its provenance.
const CAMERA_BUDGET_MASS_G := 8.0
const VTX_BUDGET_MASS_G := 6.0
const ANTENNA_BUDGET_MASS_G := 5.0
const RECEIVER_BUDGET_MASS_G := 2.0

## Every share carved out of the budget, by the category that carved it. ONE TABLE RATHER THAN SIX
## CONSTANTS READ SIX PLACES, so "does the budget still balance" is a question with an arithmetic
## answer instead of an inspection: budget_remainder_g() is the remainder, and a share that grew past
## what the budget has left makes it negative rather than making the aircraft heavier.
const CARVED_SHARES := {
	"flight_controller": FC_BUDGET_MASS_G,
	"esc": ESC_BUDGET_MASS_G,
	"camera": CAMERA_BUDGET_MASS_G,
	"vtx": VTX_BUDGET_MASS_G,
	"antenna": ANTENNA_BUDGET_MASS_G,
	"receiver": RECEIVER_BUDGET_MASS_G,
}

## The components that come out of the lump and MAY BE OMITTED, in the order they are weighed.
## The stack's two are not here: a quad without a flight controller is not a build with something
## missing, it is not an aircraft.
##
## SIX SINCE C2, AND THE LAST TWO ARE A DIFFERENT KIND OF MEMBER. Camera, VTX, antenna and receiver
## were CARVED out of ELECTRONICS_BUDGET_G — the 55 g lump stood for them, so unbundling them cost
## the aircraft nothing. GPS and buzzer are ADDED: the lump was never their mass, the reference
## build carries neither, and there is nothing to carve them out of. Fitting one therefore makes
## the aircraft heavier, which — with navigation unmodelled — is the single most useful thing
## Lothal can say about a GPS. `CARVED_SHARES` is what tells the two kinds apart, and
## `added_components()` below derives the second list from it rather than restating it.
const OPTIONAL_COMPONENTS := ["camera", "vtx", "antenna", "receiver", "gps", "buzzer"]

## Which mount each optional component sits on. The ids are MountLayout's, and this table is the
## only place a component is associated with a place — no component carries an offset of its own,
## and nothing here is a coordinate. A masted GPS is not an exception to that: the mast is the
## MODULE's own published dimension, read the same way its box is, and it reaches the seat through
## MountLayout.seated_centre_m's `rise_m`. See component_rise_m().
const COMPONENT_MOUNTS := {
	"camera": "camera_bay",
	"vtx": "vtx_bay",
	"antenna": "antenna_mount",
	"receiver": "rx_bay",
	"gps": "gps_mount",
	"buzzer": "buzzer_mount",
}

## Which SYSTEM owns each optional component — the single source for which rail a component is
## picked on, which panel describes it, and which system lights it on the model.
##
## THE TABLE EXISTS BECAUSE THE ALTERNATIVE IS TWO HAND-WRITTEN LISTS. Until C3, one
## `ElectronicsPicker` iterated OPTIONAL_COMPONENTS directly and rendered all of it on Video's
## rail, which is why `gps` and `buzzer` arrived there in C2 without anybody choosing that. The
## split could have been done with a list of three names per picker; that is exactly the shape
## P10f found — *the two lists were never the same list* — so the pickers are built by FILTERING
## OPTIONAL_COMPONENTS through this table instead, and a seventh component that is not named here
## does not land quietly on one rail or the other.
##
## The system names are `DesignApp.SYSTEMS`' own, and C4 asserts that rather than trusting it.
const COMPONENT_SYSTEM := {
	"camera": "Video",
	"vtx": "Video",
	"antenna": "Video",
	"receiver": "Control",
	"gps": "Control",
	"buzzer": "Control",
}

## The part each category gets when a selection does not name one. Every Build call site written
## before these categories existed still means what it meant, and the reference build still weighs
## 496 g — each of these weighs exactly its share above. An EMPTY string means "not fitted", which
## is what a whoop passes.
##
## GPS AND BUZZER ARE DELIBERATELY ABSENT, and the absence is the feature. A category with no entry
## here resolves to "" — not fitted — through the `.get(category, "")` the two readers below use,
## so every Build call site written before C2 builds the same aircraft it always did and every
## oracle in the project is bit-identical. Giving either one a default would retrofit a few grams
## and a centre-of-mass shift onto every build in the app, which is the same mistake
## `project_schema.gd:43` uses a GPS as its worked example of.
const DEFAULT_COMPONENT_IDS := {
	"camera": "cam_micro_analog",
	"vtx": "vtx_analog_400mw",
	"antenna": "antenna_rhcp_ufl",
	"receiver": "rx_elrs_2400",
}

## WHAT THE BUDGET HAS LEFT once every share above has been taken out of it: 14 g, and it is a
## FIGURE RATHER THAN A MASS NOW.
##
## It used to be `wiring_mass_g()` — the mass of the wiring, connectors, capacitor, solder,
## heat-shrink and straps, lumped at the origin because a harness is everywhere on the aircraft by
## definition. PW2 replaced every one of those with a real object at a real place (`Harness`,
## `harness_mass_g()`), so nothing reads this as a mass any more. It survives as the arithmetic
## that keeps CARVED_SHARES honest: a seventh share that grew past what the budget has left makes
## this negative rather than making the aircraft heavier, and the check that watches it is the
## reason the table exists.
##
## The 14 g it returns is NOT what the reference build's harness weighs. That number is on the
## harness now, and it is bigger — see the re-baseline in docs/lothal/parts.md.
static func budget_remainder_g() -> float:
	return ELECTRONICS_BUDGET_G - carved_total_g()


## Every optional component omitted, in the shape from_ids takes. What a whoop on an AIO passes,
## and what a fixture passes when it needs an aircraft that is FORE/AFT SYMMETRIC.
##
## That second use is not a test convenience and it is worth stating where the mechanism lives.
## The fitted components sit at real places, so a fitted build's centre of mass is 0.18 mm behind the
## origin — small, correct, and enough to tip an aircraft over in three seconds if it is flown with
## four equal motor commands and no flight controller, because a constant torque integrates twice.
## Two suites do exactly that on purpose, to ask a question about the PACK with no controller in
## the path to answer it for them, and one asks whether RateTune's scaling law equalises the
## response across frames. All three need the confound gone rather than compensated, and a build
## with nothing fitted is the honest way to say so: it is a real aircraft, it is symmetric by
## construction, and it needs no new machinery to express.
static func no_components() -> Dictionary:
	var out := {}
	for category in OPTIONAL_COMPONENTS:
		out[category] = ""
	return out


## The sum of every carved share. Computed rather than written down, which is the whole reason
## CARVED_SHARES is a table: a seventh component added to it cannot fail to appear here.
static func carved_total_g() -> float:
	var total := 0.0
	for category in CARVED_SHARES:
		total += float(CARVED_SHARES[category])
	return total


## The optional components the budget never stood for: everything in OPTIONAL_COMPONENTS that
## CARVED_SHARES does not name. GPS and buzzer today.
##
## DERIVED, NOT WRITTEN DOWN, and that is the whole point of it — P10f's finding was that the two
## lists were never the same list. A seventh component added to OPTIONAL_COMPONENTS and given a
## carved share appears here automatically as carved; one added without a share appears as added.
## There is no second table to forget to edit, and `electronics_mass_g()` splitting into carved and
## added terms means the identity `electronics = carved + harness + added` holds by construction
## rather than by two authors agreeing.
static func added_components() -> Array[String]:
	var out: Array[String] = []
	for category in OPTIONAL_COMPONENTS:
		if not CARVED_SHARES.has(category):
			out.append(String(category))
	return out


## The other half of the same partition: the optional components the 55 g lump DID stand for.
## Camera, VTX, antenna and receiver — CARVED_SHARES' other two entries are the stack's boards,
## which are not optional at all.
##
## Its existence is what lets a caller say "the carved four" without writing them down, which
## several checks needed the moment OPTIONAL_COMPONENTS stopped being four names: a loop that
## indexes CARVED_SHARES or DEFAULT_COMPONENT_IDS by category is asking about THIS list, and
## before C2 the two were accidentally the same.
static func carved_components() -> Array[String]:
	var out: Array[String] = []
	for category in OPTIONAL_COMPONENTS:
		if CARVED_SHARES.has(category):
			out.append(String(category))
	return out


## The optional components one system owns, in the order the mass model weighs them — what each
## payload rail is built from.
##
## **IT REFUSES RATHER THAN SHRUGS**, and that is the whole of why this is a function and not a
## dictionary comprehension at the call site. The failure mode of two lists is SILENCE: a category
## in OPTIONAL_COMPONENTS with no entry in COMPONENT_SYSTEM belongs to no system, so a filter that
## skipped it would leave it weighed by the mass model, saved by the schema, drawn on the aircraft
## — and pickable on no rail in the app. Nothing would be broken enough to notice. So an unclaimed
## category is not skipped: this answers NOTHING for anybody until the table is fixed, pushes an
## error naming the category, and leaves the rail that asked with no rows in it, which is the one
## thing a builder cannot miss. A blank rail with an error in the log is a bug report; a component
## that silently cannot be fitted is a mystery six months later.
##
## The two tables are parameters with the constants as defaults so the refusal itself can be
## tested: `COMPONENT_SYSTEM` is a const Dictionary and therefore read-only at runtime, so a test
## that could not pass its own seventh category in could only assert the happy path.
static func components_for_system(system: String, p_categories: Array = OPTIONAL_COMPONENTS,
		p_owner: Dictionary = COMPONENT_SYSTEM) -> Array[String]:
	var unclaimed := unclaimed_components(p_categories, p_owner)
	if not unclaimed.is_empty():
		push_error(("Build.COMPONENT_SYSTEM claims no system for %s; "
			+ "no component rail can be built until it does") % ", ".join(unclaimed))
		return [] as Array[String]

	var out: Array[String] = []
	for category in p_categories:
		if String(p_owner[category]) == system:
			out.append(String(category))
	return out


## Every optional component no system owns. Empty is the only correct answer; it is returned as a
## list rather than a bool so the error above can name what is missing, and so C4's coverage check
## can report the category rather than just the fact.
static func unclaimed_components(p_categories: Array = OPTIONAL_COMPONENTS,
		p_owner: Dictionary = COMPONENT_SYSTEM) -> Array[String]:
	var out: Array[String] = []
	for category in p_categories:
		if not p_owner.has(category):
			out.append(String(category))
	return out


## How many grams the fitted ADDED components put on this aircraft, and therefore how much heavier
## it is than the same build without them. Zero on every build that fits neither, which is every
## build the project had before C2.
func added_components_mass_g() -> float:
	var total := 0.0
	for category in added_components():
		if components.has(category):
			total += float((components[category] as Dictionary).get("mass_g", 0.0))
		for extra_part in extra_components.get(category, []):
			total += float((extra_part as Dictionary).get("mass_g", 0.0))
	return total


## How far a component's own centre stands off the face it mounts to, beyond half its own box: the
## mast. Read from `specs.mast_height_mm`, in metres, zero for a part that publishes none.
##
## GENERIC RATHER THAN A GPS BRANCH. Nothing here asks what category the part is, so a future
## masted antenna or a standoff-mounted receiver needs a spec field and no code. The one component
## that publishes the field today is the GPS, and design §2.3 is why it is worth a mechanism: a
## masted module puts several grams 45-70 mm above the top plate, which is the highest mass on the
## aircraft and the one that moves the centre of mass vertically more than anything else fitted.
##
## The HEIGHT is a labelled default with a field beside it (design §0). WHERE THE MASS GOES is not
## a default — it is wiring, and it is asserted.
static func component_rise_m(part: Dictionary) -> float:
	return float((part.get("specs", {}) as Dictionary).get("mast_height_mm", 0.0)) / 1000.0


## The same height with the BUILDER'S value preferred, which is what the mass model and the drawing
## both read. C6: the mast is a builder's choice — design §9 is explicit that nothing would sharpen
## the catalog's figure, because the stalk you actually fitted is the answer — so the field beside
## the row is the source and the catalog entry is only where it starts.
##
## GENERIC, and deliberately not keyed on "gps": the override applies to any part whose specs
## DECLARE a mast, so a masted antenna arriving later needs a spec field and no code here. Keying
## it on the category name would put a seventh hand-written list in a wave whose whole subject is
## that two were already one too many.
func rise_m_for(part: Dictionary) -> float:
	var override := float(assembly_value("mast_height_m"))
	if override >= 0.0 and (part.get("specs", {}) as Dictionary).has("mast_height_mm"):
		return override
	return component_rise_m(part)

## The FC/ESC stack's own bolt pattern. 30.5x30.5 is the full-size standard, and it is a property
## of the STACK rather than of the frame — which is the whole reason a fit check is worth having.
## Buy the wrong one and it does not bolt to your frame; frames.json drills the 3.5" freestyle
## 20x20 and the whoops 25.5x25.5, and none of those take this board.
##
## The flight controller is still not selectable; the ESC now is, and carries its own pattern in
## data/parts/escs.json. Both bolt through the same holes on a real stack, and warnings() checks
## the ESC's against the frame the same way it checks the motors'.
const STACK_MOUNT_PATTERN := "30.5x30.5"

## The board a selection that does not name one gets. Every Build call site written before ESCs
## existed still means what it meant, and the reference build still weighs 496 g.
const DEFAULT_ESC_ID := "esc_4in1_45a_30x30"

## The board a selection that does not name one gets. Every Build call site written before
## flight controllers existed still means what it meant, and the reference build still
## weighs 496 g — this board weighs exactly FC_BUDGET_MASS_G.
const DEFAULT_FC_ID := "fc_f405_30x30"

## Mirrors battery.rs DEFAULT_CHEMISTRY. Rust cannot export constants to GDScript, so an
## unrecognised chemistry name falls back to this; the value must agree with the Rust source
## of truth, which the golden cross-check enforces.
const BATTERY_DEFAULT_CHEMISTRY := "LiPo"


## How the FC/ESC stack attaches, in the same shape MountPoint.mounting_of() returns for a catalog
## part. Here rather than in the catalog because the stack is not a catalog part yet — and stating
## it in the one place the mesh and the mass both read keeps it from becoming two opinions the day
## it becomes one.
static func stack_mounting(pattern: String = STACK_MOUNT_PATTERN) -> Dictionary:
	return {"attachment": MountPoint.BOLT, "pattern": pattern}

## The frame's centre plate, as a box, derived from arm length rather than authored — a
## body dimension is not in parts.md's spec-field table, so it does not belong in the JSON.
const FRAME_PLATE_TO_ARM_RATIO := 1.364   # 110 mm arm -> 150 mm plate
## The lumped airframe box's HEIGHT: the y extent of the "Frame" inertia box (whose 150 mm side is
## likewise a lumped stand-in for the whole airframe, arms included) and the frame's share of the
## drag body height. This is what the old 10 mm FRAME_PLATE_THICKNESS_M actually was — a body
## height, not a plate — and it stays 10 mm so the inertia and the B1 drag calibration, both fitted
## with it, are unchanged. Plate stock lives in `plate_thickness_m()`.
## It is ALSO what a frame with no plate model sits on. The moulded frames (both 65 mm whoops, the 5"
## cinewhoop's ducted body) state no `plate_thickness_mm` BY CONSTRUCTION (frames.json, airframe.md
## section 0): there is no plate to be thick, so their mount faces are the faces of this same lumped body
## box the inertia already uses, not a guessed plate stock. That is the pre-item-10 geometry for them.
const FRAME_BODY_HEIGHT_M := 0.010

## Drag area (Cd*A) of the reference 5" build, scaled by frame size. Calibrated so the
## reference build's speed at DRAG_CAL_LEAN_DEG lands inside physics.md §8's real-world 100-130 km/h band;
## the previous hard-coded lumped coefficient capped it at ~56 km/h.
## B1 (2026-11-17): recalibrated from 0.009 (which assumed a 45 degree lean and no rotor drag) so that body drag PLUS the
## rotors H-force (RotorHForce: BET profile + induced + blade flapping) hold 108.2 km/h at DRAG_CAL_LEAN_DEG = 62. There the rotors carry
## 3.71 N of in-plane H-force (1.74 N of it horizontal) of 4.97 N total horizontal drag (0.005185 before flapping, with an
## rpm solve that under-read the unloaded rotor at speed). The sim, flown to terminal speed at 62 deg, agrees (r17).
## Reproduce with tools/b1_drag_cal.gd.
const REFERENCE_DRAG_AREA_M2 := 0.002648
const REFERENCE_ARM_M := 0.110
## F10: the body's Cd against its projected solid area (`drag_projected_areas_m2`), CALIBRATED, not measured: it is
## REFERENCE_DRAG_AREA_M2 over the reference build's frontal area, so the reference keeps its B1 anchor exactly and
## every other body is charged in proportion to the area it shows. tests/test_top_speed.gd pins the identity.
const DRAG_BODY_CD := REFERENCE_DRAG_AREA_M2 / REFERENCE_FRONT_AREA_M2
## The reference build's `drag_projected_areas_m2().z`, written down so DRAG_BODY_CD is a constant (pinned by the test).
const REFERENCE_FRONT_AREA_M2 := 0.00520234
const DUCT_RING_CD := 1.0
const DUCT_TIP_GAP_MM := 1.0
const DUCT_IMPLICIT_WALL_MM := 1.0
const DUCT_IMPLICIT_HEIGHT_RATIO := 0.4
## SR1 directional drag (all ESTIMATED): a shelled body presents 0.4 of an open frame's frontal Cd*A;
## the centre stack adds 30 mm of body height over pack + plate; the smallest body box is 40 mm; an arm
## is 16 mm wide seen from above; flat-ish top Cd is 1.1 against 1.0 for the front.
const DRAG_STREAMLINED_FRONT := 0.4
const DRAG_STACK_HEIGHT_M := 0.030
const DRAG_MIN_BODY_M := 0.040
const DRAG_ARM_WIDTH_M := 0.016
const DRAG_TOP_CD_RATIO := 1.1

## The lean REFERENCE_DRAG_AREA_M2 is calibrated at: the reference 5" held at 62 degrees settles at 108.2 km/h
## (`drag_cal_speed_kmh`). An ESTIMATE of the lean a fast FPV run sits at. It anchors the drag and nothing else: until F10
## (2026-12-09) the quoted top speed was capped at it, so the horizontal force was W tan 62 and weight bought speed.
const DRAG_CAL_LEAN_DEG := 62.0
const DRAG_CAL_LEAN_RAD := DRAG_CAL_LEAN_DEG * PI / 180.0
## Where `top_speed_point` gives up looking (m/s). Nothing in the catalogue comes near it.
const TOP_SPEED_SEARCH_MPS := 150.0

## Passed as `open_circuit_v` to mean "at the pack's NOMINAL voltage" — the datum every figure on
## the stats panel is quoted at, and the one the 11.7:1 and 29% oracles are defined at
## (physics.md §5). It is the default everywhere, so the analytic layer answers the spec-sheet
## question unless a caller explicitly asks a different one.
##
## A sentinel rather than an overload because the alternative is two near-identical solvers, and
## the project has already paid for one number having two expressions. Negative because no pack
## rests at a negative voltage, so it cannot collide with a real reading.
const AT_NOMINAL := -1.0

## How a freestyle pilot actually spends a pack, as fractions of flying time. Every current figure
## the app quotes for a FLIGHT rather than a hover is the model's own answer at each of these
## points, time-weighted — see average_flight_current_a().
##
## THIS REPLACED A SCALAR, AND IT IS STILL A GUESS. Until 2026-08-14 this was
## `FLIGHT_CURRENT_TO_HOVER_RATIO := 1.6`, a multiplier over hover current with no mechanism under
## it, which battery_plausibility.gd told builders to their face could only be settled with a
## stopwatch. It could not be validated because there was nothing to validate.
##
## What changed is not that the guessing stopped. It is WHERE the guess sits. The current at each
## row below is computed — trimmed by the forward-flight propeller model at that airspeed and load
## factor, through the same sag and the same current law the hover figure uses. What is assumed is
## only the MIX: how much of an evening is spent cruising versus punching. That is a claim about a
## pilot, stated in units a pilot can disagree with, and a builder who flies gentle cruise lines
## and one who flies bandos disagree about it out loud. The scalar could not express that
## disagreement, which is exactly why it could never be checked.
##
## Named FREESTYLE deliberately. A racer and a long-range cruiser fly different profiles, and the
## day either is offered this constant is the thing that grows a sibling rather than a fudge.
##
## Steady cruise ALONE was considered and rejected: it is cheaper than hovering (translational lift
## is real), so averaging over it predicts about eight minutes for the reference build and busts the
## 4-6 min band in physics.md §8. A model that is honest per-term and dishonest overall is worse
## than the scalar it replaced.
const FREESTYLE_FLIGHT_PROFILE: Array[Dictionary] = [
	{"name": "hover / slow", "fraction": 0.15, "airspeed_mps": 2.0, "load_factor": 1.0},
	{"name": "cruise", "fraction": 0.40, "airspeed_mps": 12.0, "load_factor": 1.0},
	{"name": "fast", "fraction": 0.25, "airspeed_mps": 22.0, "load_factor": 1.0},
	{"name": "manoeuvre", "fraction": 0.15, "airspeed_mps": 15.0, "load_factor": 2.0},
	{"name": "punch", "fraction": 0.05, "airspeed_mps": 10.0, "load_factor": 3.0},
]
const USABLE_CAPACITY_FRACTION := 0.80

var frame: Dictionary
## The designer's edit to the fitted frame (FittedFrame.edit_of) — `{}` flies the catalogue frame.
var _frame_edit: Dictionary = {}
## The frame drawing the designer holds (DesignSession.build), when there is one: the height rule (PropHeight) reads it so a prop that
## strikes a plate is a warning here as in the Frame Tests tab. Null for a build made without a session, which flies the catalogue frame.
var drawn_frame: AirframeDocument = null
## throttle_limit_for's memo, amps -> throttle. Cleared wherever what it is solved from changes.
var _throttle_limits: Dictionary = {}
var _ceiling_rpm_cache := -1.0
## The same memo for the bench form (`throttle_limit_for`), kept apart: a supply limit and a bench
## limit asked for the same amps are different numbers.
var _bench_limits: Dictionary = {}
var motor: Dictionary
var propeller: Dictionary
var battery: Dictionary
var esc: Dictionary
var fc: Dictionary
## The optional components, by category — camera, VTX, antenna, receiver, GPS, buzzer. A category
## ABSENT from this dictionary is a component not fitted, which is a real build rather than an
## incomplete one, and it costs the aircraft nothing. Held as one dictionary rather than a field
## each because everything that reads them reads them all the same way (mass_parts,
## electronics_mass_g), and near-identical fields are places a seventh component would have to be
## added — a prediction C2 collected on, twice.
var components: Dictionary = {}
## ANY-PART. Required categories taken off the aircraft ("motor", "propeller", "battery", "esc", "flight_controller"
## -> true). An absent part is a ZERO-MASS STAND-IN (the first catalogue part of its category, mass_g 0, part_id "",
## name "(none fitted)") so every formula keeps finite inputs; it contributes nothing to `mass_parts`, and the flight
## numbers read as cannot-fly (`thrust_to_weight` 0, `can_hover` false, `flight_time_min` 0, `top_speed_kmh` 0,
## `build_drone_core` null). `warnings()` says so, once per absent part.
var absent: Dictionary = {}
## EXTRA INSTANCES (slots "battery#2", "camera#2" ...). `_extra_ids` is slot -> part id as given; `battery_primary`
## and `battery_extras` are the resolved pack instances (`battery` is then the PackCombine of all of them, the pack
## the physics flies); `extra_components` is category -> Array of the extra instances' parts, in slot order.
var _extra_ids: Dictionary = {}
var battery_primary: Dictionary = {}
var battery_extras: Array = []
var pack_cells_mismatch := false
var extra_components: Dictionary = {}
## The prop guard, applied to every motor (v1: one guard for the whole build). Empty when nothing
## is fitted — the reference build's default, so its 496 g / 11.69:1 / 29.6% oracles are unmoved
## bit-identically. See guard_id below for the id that resolved to this dictionary.
##
## LANDED IN P10b (plans/2026-08-26-propulsion-room-design.md §3.4), which is the wiring P10a's
## `PropGuard.as_part_mass` was written for but the slice did not carry across. Without this
## field the closure the BEMT solve reads through `forward_ratios()` would have nothing to close
## against — a duct fitted on paper and forgotten in flight.
var guard: Dictionary = {}
## FRAME-100 B1: how the boards are kept off a carbon plate ("standoffs", "grommets" or "tape"; "" = nothing declared). Clears CarbonContact.
var board_insulator: String = ""
## Any-part: the DRAWN-ONLY categories (ProjectSchema.VISUAL_CATEGORIES) the design states, category -> part id
## ("" = taken off). Sparse: absent = as the class model draws it. They weigh nothing of their own (their mass is in
## the frame's) unless the id is a builder's custom part; this carries them to the 3D views only.
var visual: Dictionary = {}
## The motor soft mount, one grommet set per motor (slice SM2): a `data/parts/mounts.json` record, or
## empty when no mount id is fitted — every build written before SM2, and the reference build. Empty
## is the CURRENT DEFAULT, not a different answer: `VibrationModel.soft_mount_spec_for` hands
## `SoftMount` an empty spec for it, which is the class-typical 60A grommet every build has run
## since P8, so an unfitted mount is bit-identical to the aircraft before this field existed.
##
## The mount is the MATERIAL — hardness, contact area, count, density. How thick the pad is stays the
## Lab's "Motor soft mount" tweak; a fitted mount only moves that tweak's as-built DEFAULT to the
## part's own nominal thickness (`AssemblyTweaks.limits`), because a mount picked and then modelled
## at zero thickness would be a part that is fitted and absent at once. Its mass is not in
## `mass_parts()` yet — that is SM5.
var mount: Dictionary = {}
## THE CURRENT PATH, as data — plans/2026-09-10-power-room-design.md §4.2, slice PW2. Connector,
## capacitor, and a gauge and length for each of the two wire runs, every one of them a default
## DERIVED from this build with an authored override on top.
##
## An object rather than six fields, and a HARNESS rather than a resolved dictionary — which is the
## opposite of the call `assembly` makes above, so it is worth saying why they differ. `assembly`
## is resolved because AssemblyTweaks reads a user file and clamps against limits computed FROM a
## Build, so a Build holding one would be a cycle. `Harness` clamps against nothing and reads no
## file: it holds a sparse override table and asks the build for the rest, which means a Build can
## hold one without the cycle and without a second copy of the defaults living anywhere.
##
## Never null. A Build assembled field by field — several fixtures still do — gets the derived
## harness for the parts it was given, which is the same answer `from_ids` would have produced.
var harness := Harness.new()
var catalog: PartsCatalog

## THE IDS THIS BUILD IS AN AIRCRAFT MADE OF, kept beside the resolved dictionaries so the build can
## be re-resolved when the catalog under it moves — see `refit_from`, which is §4 of
## plans/2026-09-01-authored-blade-design.md. Written once by `from_ids` and never edited: a Build
## assembled field by field, which several fixtures still do, carries an empty table here and
## therefore has nothing to refit from, which is honest rather than wrong.
var _part_ids: Dictionary = {}

## THE AIR THIS BUILD IS FLOWN IN, and the line that makes a Build an aircraft AT A PLACE rather
## than an aircraft.
##
## That is a real change in what this object means, and it is the honest one. Thrust-to-weight was
## never a property of a parts list; it was a property of a parts list in air, and the old code got
## away with the elision only because there was exactly one atmosphere. Two identical parts lists
## at two different fields are now two different objects with different TWR, which is correct.
##
## Standard by DEFAULT, and that default is load-bearing rather than convenient: ReferenceBuild
## calls the defaulted constructor and therefore cannot see user state BY CONSTRUCTION rather than
## by remembering to. It is the same discipline as PartsCatalog's two constructors — there, a
## boolean defaulting to "no custom parts" would have put one forgettable flag between the oracle
## and a file in the user's writable directory; here the forgettable thing is an omitted argument,
## and omitting it lands on standard air, which is where the oracle must be.
var air := AirDensity.standard()

## The steady wind speed, m/s, that the selected conditions read at the moment this Build was last
## rendered (F8, design §4.3). NOT threaded through `from_ids` or `refit_from` — unlike `air`, no
## oracle or reference figure is ever quoted at a non-zero wind, so there is no "at construction"
## datum for a default to protect. Set by whoever renders this Build's stats (`lab_screen.gd`) and
## by whoever flies it (`main.gd`, so the HUD's countdown is quoted in the same weather).
##
## THE ONE SOURCE OF TRUTH FOR "THE WIND THESE NUMBERS ARE IN" (F8 fix round 1, review finding 6).
## It used to be one of two: this field, and a `wind_mps := 0.0` argument on each of the three
## functions below, so a caller that simply forgot the argument quoted a CALM number under a row
## labelled with a windy conditions name, and nothing could detect the forgetting. The argument is
## still there — a caller may still ask a hypothetical, "what would this build do in 12 m/s" —
## but its default is now `WIND_FROM_FIELD`, meaning "this Build's own wind", so forgetting it
## lands on the truth instead of on calm.
var field_wind_mps := 0.0

## Passed as a `wind_mps` argument (and its default) to mean "use this Build's own `field_wind_mps`"
## rather than a caller-supplied hypothetical. Negative because a headwind term added to a leg's
## airspeed is non-negative by construction, so no real wind can collide with the sentinel.
const WIND_FROM_FIELD := -1.0

## The name of the selected conditions, held beside `field_wind_mps` for the same reason and set
## the same way. Read by the stats panel (`part_details.gd`) so a conditional row can name its own
## conditions (check 7) without the panel reaching into a library this Build was never handed.
var field_conditions_name := Conditions.STANDARD_NAME

var arm_m: float
## The motor arrangement this frame describes (frame specs `arm_count` / `arm_angles_deg`; absent = the quad),
## resolved ONCE in _recompute() and handed to the sim, the FC, the mass model and the drawing.
var geometry: MotorGeometry = MotorGeometry.quad()
## "" when the frame's arm data builds, else why not (arm_count < 1, NaN, zero arm length). The Build then flies the quad.
var geometry_problem := ""
var mass_properties: MassProperties
## Lazily built by forward_ratios(). Never read directly. Cleared in _recompute so a Build that
## is reconfigured — different guard, different prop — pays the ~150 ms BEMT solve once for its
## new surface rather than flying the previous fit's, which would be a silent regression the
## Rust-side cache key alone cannot save.
var _forward_ratios: BemtRatios = null
var _h_coeffs_cache: Array = []
## The last `top_speed_point` and what it was solved from: [key, point]. The readouts, tooltip and warnings all ask.
var _top_speed_cache: Array = []

## SR1 (PUBLISHED, editable field): fraction of thrust the REAR rotors of an X quadcopter lose to the
## front rotors' wake in forward flight, 0.11 at 5-15 m/s and negligible in hover and at 25 m/s
## (CFD, Aerospace 8(11):349, 2021). Costs shaft power, not thrust: see BemtRatios.interference_power_factor.
## 0 turns it off. Applied when the aircraft has 4 or more rotors; read when forward_ratios() is built.
var rotor_interference_loss: float = 0.11
## SR1.5, OPT-IN (default false): fly the rear-rotor loss as a per-rotor thrust loss at equal rpm instead of the mean
## power factor. Off by default because turning it on moves the open-loop wind goldens (tests/test_wind.gd) and the
## DroneCore-vs-oracle current cross-check to 1.8 percent; see SR_TRACKER SR1.5 for what must be decided first.
var rear_thrust_loss_in_sim := false
## The tip-loss suppression the fitted guard earns (§4.0). 0.0 when no guard is fitted, positive
## when a duct's `tip_gap_mm` is small compared with the blade's tip chord. Derived once in
## `_recompute` from `PropellerDocument.chord_at(1.0)` — the physics's own length scale, per
## `PropGuard.tip_loss_closure`'s own refusal to keep the chord as a constant.
var guard_closure: float = 0.0
## What the closure does to STATIC thrust and to STATIC torque, from `BemtModel.
## static_closure_factors()`. Both are 1.0 when no guard is fitted.
##
## TWO NUMBERS, NOT ONE, AND THAT IS THE POINT. `k_q` is fit from `k_t` by a fixed multiple
## (`PropellerModel.fit_k_q`), so scaling `k_t` by the thrust factor and then fitting `k_q`
## from the scaled value would move torque the same way thrust moved. The solve says the
## opposite: closing the tip leak enlarges the momentum sink, the induced velocity drops, and
## induced drag drops with it. Measured on the reference 5x4.5x3 at the cinewhoop duct's
## closure of 0.5615 — thrust x1.0017, torque x0.9829. Fitting k_q from the scaled k_t would
## have reported a duct costing 0.17% MORE current where the model says it saves 1.71%, and
## `effective_max_amps` (which is a ratio of two k_q values) would have carried that the same
## wrong way. `tests/test_prop_guard.gd`'s `_a_duct_saves_current_rather_than_costing_it`
## asserts the direction so the shortcut cannot come back.
var _static_closure_factor: float = 1.0
var _static_closure_torque_factor: float = 1.0
var k_t: float
var k_q: float
## Motor max_amps adjusted for the selected prop: current tracks shaft torque, so a prop
## that demands more torque at a given RPM also draws more current than the one the
## motor's amp figure was measured with.
var effective_max_amps: float
## k_q of the motor's own THRUST-TEST prop, open rotor, standard air: the load its amp rating was
## measured on. `motor_rated_draw_a` reads it.
var _k_q_at_test_prop: float = 0.0
var drag_coefficient: float
## SR1 directional drag. 0.5 * rho * Cd * A per BODY axis, in m^2 * kg/m^3 (so F = k * |v| * v_axis):
## x = side-on (flow across the aircraft, along body X), y = top (flow along the rotor axis, body Y),
## z = frontal (flow along the nose, body Z). `drag_coefficient` is the frontal one, kept because
## level head-on flight (top-speed, wind, the harness trim) reads it.
var drag_axes: Vector3
## Cd*A per axis (m^2), x side, y top, z frontal: the same numbers before the 0.5*rho.
var drag_cda_m2: Vector3
## The FIELD: a component > 0 replaces the derived Cd*A on that axis (m^2); zero keeps the default.
## Labelled ESTIMATED until a wind-tunnel or coast-down number replaces it.
var drag_field_m2: Vector3 = Vector3.ZERO

## How this builder assembled the aircraft, in the same resolved form AssemblyTweaks hands the
## geometry (AssemblyTweaks.resolved_m) and AirframeModel draws from. Empty means "whatever the
## parts imply", which is what DEFAULT_ASSEMBLY below spells out.
##
## THIS IS THE LINE THAT MADE ASSEMBLY PHYSICS-BEARING, and it is a reversal of a decision this
## project made deliberately and wrote down at length (assembly_tweaks.gd). That decision was
## right for what it covered — a 2 mm prop shim genuinely changes clearance and nothing else — and
## it named this exact door: "when the mass model grows a real centre-of-gravity term, these values
## are already the single source for it; nothing has to be re-decided, a consumer is added." This
## is that consumer. What did NOT happen is the thing it forbade: there is no second copy of a
## mount position inside the physics. Build reads the same MountLayout table Lab draws from.
##
## A resolved DICTIONARY rather than an AssemblyTweaks object, deliberately: AssemblyTweaks reads
## a user file and clamps against limits that are themselves derived from a Build, so a Build
## holding one would be a cycle. Build takes the answer, not the thing that computes it.
var assembly: Dictionary = {}

## What the parts imply when nobody has tweaked anything: pack centred on the top plate, standoffs
## at whatever the frame implies. Here rather than in AirframeModel because BOTH the drawing and
## the mass model need the same fallbacks, and two lists of defaults is two things to get out of
## step.
## `prop_imbalance_g` is in GRAMS rather than metres, which is why this dictionary can no longer be
## described as "the tweaks in SI". It is here rather than as a spec on the propeller because
## residual imbalance is a property of the BUILD, not of the part: the same prop out of the same
## bag is balanced or not depending on what has happened to it since, and a catalog entry claiming
## a figure would be asserting something about an object nobody has weighed. See VibrationModel.
const DEFAULT_ASSEMBLY := {
	"prop_spacer_m": 0.0, "soft_mount_m": 0.0, "plate_gap_m": -1.0,
	"battery_mount": "strap_top", "battery_offset_m": 0.0,
	"prop_imbalance_g": VibrationModel.DEFAULT_IMBALANCE_KG * 1000.0,
	# The GPS mast, and -1.0 means "whatever the fitted module publishes" — the same sentinel
	# plate_gap_m uses, and for the same reason: zero is a LEGITIMATE mast height (a flat module),
	# so absence cannot be spelled 0.0 without making "flat" and "unset" the same answer.
	"mast_height_m": -1.0,
	# Camera uptilt in DEGREES (video-room design §2). A labelled guess: 25 is what most builds fly,
	# and at 0 Sim makes you pitch hard to see the gate. No sentinel is needed, unlike the mast —
	# nothing in the catalog publishes an angle for this to fall back to, so the default IS the
	# answer. Touches no physics: the reference oracles do not read it, and that is asserted.
	"camera_tilt_deg": 25.0,
}

## `component_ids` names the optional components — camera, VTX, antenna, receiver — and anything it
## leaves out gets DEFAULT_COMPONENT_IDS, so every call site written before these categories
## existed builds exactly the aircraft it used to. AN EMPTY STRING MEANS NOT FITTED, and it is the
## only way to say so: a whoop passes {"camera": "", "vtx": "", "receiver": ""} and gets an
## aircraft that is lighter by the whole of those three shares.
##
## A DICTIONARY rather than four more positional parameters, and the reason is the omission case:
## four trailing defaults would make "" and "left out" look identical at a call site, and the
## difference between them is 21 g.
static func from_ids(p_catalog: PartsCatalog, frame_id: String, motor_id: String, prop_id: String,
		battery_id: String, esc_id: String = DEFAULT_ESC_ID,
		fc_id: String = DEFAULT_FC_ID, component_ids: Dictionary = {},
		p_air: AirDensity = null, guard_id: String = "",
		harness_overrides: Dictionary = {}, mount_id: String = "", extra_ids: Dictionary = {}) -> Build:
	var b := Build.new()
	b._extra_ids = extra_ids.duplicate()
	# `null` rather than AirDensity.standard() as the default value, because a GDScript default
	# argument is evaluated once and shared: a literal object default would hand every Build in the
	# process the SAME AirDensity instance, and one caller mutating its elevation would move the
	# oracle. The null is the language's shape, not an admission that air is optional.
	b.air = p_air if p_air != null else AirDensity.standard()
	b._part_ids = {
		"frame": frame_id,
		"motor": motor_id,
		"propeller": prop_id,
		"battery": battery_id,
		"esc": esc_id,
		"fc": fc_id,
		"guard": guard_id,
		# SM2, on P10b's guard pattern: one more trailing argument, "" meaning not fitted.
		"mount": mount_id,
	}
	# The harness grows here the way the guard did in P10b — one more trailing argument, defaulting
	# to what the parts imply, so every call site written before Power existed builds exactly the
	# aircraft it used to except for the harness it was always carrying. SPARSE: only what the
	# caller authored is stored, and everything else follows the frame and the pack.
	b.harness = Harness.from_overrides(harness_overrides)
	for category in OPTIONAL_COMPONENTS:
		b._part_ids[category] = String(component_ids.get(category, DEFAULT_COMPONENT_IDS.get(category, "")))
	b.refit_from(p_catalog)
	return b


## Re-resolves every part from `p_catalog` by the id it was fitted under, and recomputes.
##
## THE RULE (plans/2026-09-01-authored-blade-design.md §4): a Build is rebuilt from its parts when
## the parts store changes. Publishing an edited blade re-writes a record a build may already be
## flying, and P10b's finding applies unchanged — `_forward_ratios` caches the ratio surface, and a
## build holding one solved from the old planform keeps flying the old planform. The stale set is
## larger than the surface: `_static_closure_factor` read the old tip chord, `k_t` was scaled
## against the old blade, and the spin-up τ was fitted to the old blade's inertia. Every one of
## them is derived in `_recompute`, so re-resolving the dictionaries and recomputing clears all
## four at once rather than clearing four handles by name and forgetting the fifth.
##
## IN PLACE rather than returning a twin, and that is the load-bearing half. A caller that rebuilt
## a fresh Build would trivially get a fresh `_forward_ratios` object whether or not the planform
## under it had moved — which is exactly why §4's assertion is a PAIR, and why the object-identity
## half of it only means something against a build that was asked to refit itself.
##
## `from_ids` is this function's first caller, so there is one resolution path rather than two: the
## constructor records the ids and then refits, and a category added to one is added to both by
## construction.
## The fitted prop's tip radius in mm, from the catalogue diameter — the radius `prop_geometry`
## and the drawn PropellerMesh both use. 0 with no prop, which `PropGuard.fitted_spec` reads as
## "no disc to wrap" and leaves the ring as sold.
func _prop_tip_radius_mm() -> float:
	if propeller.is_empty():
		return 0.0
	return float(propeller.get("specs", {}).get("diameter_inches", 0.0)) * INCH_M * 500.0


## A required part, or (id "" / unknown) its zero-mass stand-in with `absent[category]` set. See `absent`.
func _resolve_required(p_catalog: PartsCatalog, category: String, part_id: String) -> Dictionary:
	var part: Dictionary = p_catalog.get_part(part_id) if part_id != "" else {}
	if not part.is_empty():
		return part
	return _stand_in(p_catalog, category)


func _stand_in(p_catalog: PartsCatalog, category: String) -> Dictionary:
	var options: Array = p_catalog.list_category(category)
	if options.is_empty():
		return {}
	absent[category] = true
	var stand: Dictionary = (options[0] as Dictionary).duplicate(true)
	stand["mass_g"] = 0.0
	stand["part_id"] = ""
	stand["name"] = "(none fitted)"
	stand["absent"] = true
	return stand


## The battery slots ("battery", "battery#2", ...) resolved and combined into the ONE pack the physics flies.
## All absent -> a stand-in pack, like any required part.
func _resolve_pack(p_catalog: PartsCatalog) -> void:
	var slots: Array = [String(_part_ids.get("battery", ""))]
	for slot in _slots_of_extras("battery"):
		slots.append(String(_extra_ids[slot]))
	var instances: Array = []
	for id in slots:
		var part: Dictionary = p_catalog.get_part(String(id)) if String(id) != "" else {}
		if not part.is_empty():
			instances.append(part)
	battery_primary = {}
	battery_extras = []
	pack_cells_mismatch = false
	if instances.is_empty():
		battery = _stand_in(p_catalog, "battery")
		return
	var combined := PackCombine.combine(instances, PackCombine.wiring_of(config))
	battery = combined["pack"]
	pack_cells_mismatch = bool(combined["mismatch"])
	if instances.size() > 1:
		battery_primary = instances[0]
		battery_extras = instances.slice(1)


## The extra-slot keys of `category` in `_extra_ids`, by instance number.
func _slots_of_extras(category: String) -> Array:
	var numbered: Array = []
	for key in _extra_ids:
		var k := String(key)
		if ProjectSchema.base_category(k) == category and ProjectSchema.slot_index(k) >= 2:
			numbered.append(ProjectSchema.slot_index(k))
	numbered.sort()
	return numbered.map(func(n): return ProjectSchema.slot_name(category, int(n)))


func _resolve_extra_components(p_catalog: PartsCatalog) -> Dictionary:
	var out: Dictionary = {}
	for category in OPTIONAL_COMPONENTS:
		for slot in _slots_of_extras(category):
			var part: Dictionary = p_catalog.get_part(String(_extra_ids[slot]))
			if part.is_empty():
				continue
			if not out.has(category):
				out[category] = []
			(out[category] as Array).append(part)
	return out


## The pack instance that is seated on the battery mount and sizes its box: the primary one.
func _primary_pack() -> Dictionary:
	return battery_primary if not battery_primary.is_empty() else battery


func refit_from(p_catalog: PartsCatalog) -> void:
	catalog = p_catalog
	# The designer's edit to the fitted frame, if any (FittedFrame): its mass and arm replace the
	# catalogue's on a COPY, so every reader below — the mass model, MountLayout, the drawing, the
	# warnings — follows the one frame through the paths it already has. `{}` is the frame as
	# published, bit for bit.
	frame = FittedFrame.apply(p_catalog.get_part(String(_part_ids.get("frame", ""))), _frame_edit)
	absent = {}
	motor = _resolve_required(p_catalog, "motor", String(_part_ids.get("motor", "")))
	propeller = _resolve_required(p_catalog, "propeller", String(_part_ids.get("propeller", "")))
	_resolve_pack(p_catalog)
	esc = _resolve_required(p_catalog, "esc", String(_part_ids.get("esc", "")))
	fc = _resolve_required(p_catalog, "flight_controller", String(_part_ids.get("fc", "")))
	# Rebuilt rather than patched, so a component whose id no longer resolves is UNFITTED after a
	# refit instead of left behind as the part it used to be. A builder who deletes a custom camera
	# and finds the aircraft still 8 g heavier would be reading a part that is gone.
	components = {}
	extra_components = _resolve_extra_components(p_catalog)
	for category in OPTIONAL_COMPONENTS:
		var part_id := String(_part_ids.get(category, DEFAULT_COMPONENT_IDS.get(category, "")))
		if part_id == "":
			continue
		var part: Dictionary = p_catalog.get_part(part_id)
		# An id that resolves to nothing is a typo or a part removed from the catalog. It is left
		# UNFITTED rather than fitted as a massless ghost, which is the same answer the mass model
		# would have given and is at least visible in the details panel as a missing component.
		if part.is_empty():
			continue
		components[category] = part
	# The guard, one for the whole build. Same treatment as an optional component: an id that
	# resolves to nothing leaves the guard slot empty rather than filled with a massless ghost,
	# which is what keeps the reference build's 496 g oracle bit-identical at guard_id = "".
	guard = {}
	var fitted_guard_id := String(_part_ids.get("guard", ""))
	if fitted_guard_id != "":
		var guard_part: Dictionary = p_catalog.get_part(fitted_guard_id)
		if not guard_part.is_empty():
			# PG1: the ring is fitted to THIS build's prop, on a copy, so every reader of
			# `guard.specs` (mass, the R² bite, closure, the drawing, the exports, the camera
			# check) sees the ring that wraps the disc rather than the one sold for its class.
			guard = PropGuard.fitted_guard(guard_part, _prop_tip_radius_mm())
	# The soft mount, the guard's treatment exactly: an id that resolves to nothing leaves the slot
	# empty — the class-typical default — rather than fitting a part with no fields to read.
	mount = {}
	var fitted_mount_id := String(_part_ids.get("mount", ""))
	if fitted_mount_id != "":
		var mount_part: Dictionary = p_catalog.get_part(fitted_mount_id)
		if not mount_part.is_empty():
			mount = mount_part
	_recompute()

## The same aircraft, at a different field.
##
## This exists because "it cannot hover HERE" is a very different statement from "it cannot hover",
## and telling them apart needs the build's own sea-level twin to compare against. Rebuilt from the
## catalog rather than copied and rescaled: the density ratio moves k_t exactly, but it also moves
## k_q and therefore the current the pack is asked for, so the throttle a current limit binds at
## does NOT follow a clean ratio. Recomputing is the only way to get that right, and the warning
## path is the only caller — this is not on the per-frame road.
##
## The assembly comes with it. A twin that forgot where the pack was strapped would answer a
## question about a different aircraft.
func at_air(p_air: AirDensity) -> Build:
	var ids := {}
	for category in OPTIONAL_COMPONENTS:
		if components.has(category):
			ids[category] = str((components[category] as Dictionary)["part_id"])
		else:
			ids[category] = ""
	# A twin at a different air must carry the same guard — otherwise "would this fly at sea
	# level" answers about a different aircraft. Fits the guard by its id, same as every other
	# component, so the twin re-runs the closure derivation at the new density rather than
	# copying the old scalar (the closure IS density-invariant, but stating that here would
	# duplicate the property BemtRatios asserts and drift is exactly the failure mode).
	var g_id := str(guard.get("part_id", "")) if not guard.is_empty() else ""
	# And the mount, for the guard's reason: the same pad under the same motors.
	var m_id := str(mount.get("part_id", "")) if not mount.is_empty() else ""
	var twin := Build.from_ids(catalog, str(frame["part_id"]), str(motor["part_id"]),
		str(propeller["part_id"]), str(_part_ids["battery"]) if _part_ids.has("battery") and not _extra_ids.is_empty() else str(battery["part_id"]),
		str(esc["part_id"]), str(fc["part_id"]), ids, p_air, g_id, {}, m_id, _extra_ids)
	if not _extra_ids.is_empty():
		twin.set_config(config)
	# The harness comes with it, for the assembly's reason: a twin that forgot the builder's lead
	# lengths would answer a question about a different aircraft. The OVERRIDES travel, not the
	# resolved values — the twin re-derives its defaults from its own parts, which is the whole
	# point of a sparse table.
	twin.harness = Harness.from_overrides(harness.overrides())
	# And the designer's edit to the frame: a twin at another field is the same drawn frame.
	twin.set_frame_edit(_frame_edit)
	twin.set_assembly(assembly)
	twin.pack_temp_c = pack_temp_c
	twin.cell_entries = cell_entries.duplicate(true)
	# The payload part, for the twin's own reason: "would it lift at sea level" is about THIS aircraft,
	# and one without its payload would say yes to a drone that cannot.
	if not payload_part.is_empty():
		twin.payload_part = payload_part.duplicate()
		twin._recompute()
	return twin


## Flies the designer's edit to the fitted frame (`FittedFrame.edit_of`), or the frame as published
## for `{}`. Re-resolved from the catalogue and recomputed, the guard's reason: every derived figure
## that read the old arm or mass is in `_recompute`, so one refit clears them all. An edit made for
## a different frame is ignored by `FittedFrame.apply` — swapping the frame ends the edit.
func set_frame_edit(edit: Dictionary) -> void:
	_frame_edit = edit.duplicate()
	if catalog != null:
		refit_from(catalog)


func frame_edit() -> Dictionary:
	return _frame_edit.duplicate()


## Adopts an assembly configuration and recomputes. The mass properties are the only thing that
## changes: nothing here touches thrust, current or any collective figure, which is why the
## project's three fixed points survive a pack slid to the end of its travel.
##
## Partial dictionaries are fine — anything absent falls back to DEFAULT_ASSEMBLY, which is the
## same "an absent key means whatever the parts imply" rule the tweak FILE already follows.
func set_assembly(resolved: Dictionary) -> void:
	assembly = resolved
	_recompute()


## This drone's printing decisions (`Project.printing`) — printed-room PR1. Read by `mass_parts` for
## the printed parts a builder has FITTED, and by AirframeModel to draw them. Empty is every build
## written before the Printed room, and fits nothing: the reference build's 507.48 g is unmoved.
var printing: Dictionary = {}


## This drone's configuration decisions (`Project.config`) — Config room C1/C2. Only one key of it
## reaches the physics today, `motor_spin`, and it does so through `MotorLayout.spin_map()` alone.
## Empty is every build written before the Config room, and is today's constants exactly.
var config: Dictionary = {}


## No `_recompute()`: nothing in the config block changes a mass, a coefficient or a geometry, so
## the 507.48 g / 11.43:1 / 29.9 % oracles cannot move by setting it. It is read where it is used.
func set_config(p_config: Dictionary) -> void:
	var rewire := not battery_extras.is_empty() \
		and PackCombine.wiring_of(p_config) != PackCombine.wiring_of(config)
	config = p_config
	if rewire:
		# Series vs parallel changes the pack the physics flies (voltage, capacity, resistance).
		refit_from(catalog)


func set_printing(p_printing: Dictionary) -> void:
	printing = p_printing
	_recompute()


## Where the pack sits: `{"mount": MountPoint or null, "position": Vector3}`. THE ONE SEAT — `mass_parts`
## weighs the pack here and the printed battery pad (PR11) hangs beneath it, so the two cannot disagree.
##
## A fitted, readable pad lifts the pack off its mount by the pad's thickness (PR17, `battery_rise_m`): the
## pad sits on the plate and the pack on the pad. Before PR17 the pack stayed on the plate and the pad was
## weighed inside it — found by drawing the pad where it is weighed.
##
## A frame that does not offer the saved mount — a whoop whose bottom plate has no room for strap slots —
## falls back to the top plate rather than dropping the pack at the origin. Same rule as AirframeModel's
## drawing: the pack is somewhere on every real aircraft.
func battery_seat() -> Dictionary:
	var battery_mount := MountLayout.by_id(mount_points(), String(assembly_value("battery_mount")))
	if battery_mount == null:
		battery_mount = MountLayout.by_id(mount_points(), "strap_top")
	return {"mount": battery_mount, "position": MountLayout.seated_centre_m(battery_mount, battery_size_m(),
		float(assembly_value("battery_offset_m")), battery_rise_m())}


## How far the pack stands off its mount, metres: a fitted, readable battery pad's thickness, else zero.
## AirframeModel seats the drawn pack with the same number.
func battery_rise_m() -> float:
	if not BatteryPad.is_fitted(printing):
		return 0.0
	var dims := BatteryPad.dimensions(battery, printing)
	return float(dims["thickness_mm"]) / 1000.0 if bool(dims["ok"]) else 0.0


## One assembly value, with the parts-implied fallback applied. The single reader, so a caller
## cannot accidentally invent a different default for a key it happens to know about.
func assembly_value(key: String) -> Variant:
	return assembly.get(key, DEFAULT_ASSEMBLY[key])


## The frame's centre-plate thickness in metres: the fitted frame's own (a drawn document's, else the
## catalogue's `plate_thickness_mm`), else, for a frame with no plate model, FRAME_BODY_HEIGHT_M.
func plate_thickness_m() -> float:
	return MountLayout.plate_thickness_m(frame)


## The frame's mount table at the standoff height currently fitted. Both the mass model below and
## Lab's drawing resolve mounts through MountLayout; this is Build's way in.
func mount_points() -> Array[MountPoint]:
	return MountLayout.for_frame(frame, float(assembly_value("plate_gap_m")))


func _recompute() -> void:
	_throttle_limits.clear()
	flight_temps.clear()
	flight_legs.clear()
	_ceiling_rpm_cache = -1.0
	_bench_limits.clear()
	arm_m = float(frame["specs"]["arm_mm"]) / 1000.0
	geometry = MotorLayout.geometry_from_specs(frame["specs"], motors_per_arm())
	geometry_problem = geometry.validate(arm_m)
	if geometry_problem != "":
		geometry = MotorGeometry.quad(motors_per_arm())   # refused: the reason is published, the quad keeps the math finite

	# The guard's tip-loss closure and static thrust boost — computed first, before k_t, because
	# k_t scales by the static factor and everything downstream (peak thrust, hover throttle,
	# TWR) reads that scaled k_t. Zero-closure short-circuit is not an optimisation: it keeps
	# the reference build's 496 g / 11.69:1 / 29.6% oracles bit-identical at guard_id = "",
	# because `PropGuard.tip_loss_closure` returns 0.0 for a bumper AND for an unfitted guard,
	# and `BemtRatios.static_closure_factor` returns 1.0 at closure = 0.0. See P10a's row for
	# why the oracle-preservation check that guards this is a positive assertion.
	guard_closure = 0.0
	_static_closure_factor = 1.0
	_static_closure_torque_factor = 1.0
	if not guard.is_empty():
		# The blade's tip chord IS the length scale §0's rule names, and PropellerDocument's
		# `chord_at(1.0)` is the ONE place it lives — a constant here would be a second copy
		# `tip_loss_closure`'s own refusal exists to prevent. The three plumbing links §4.0
		# names run through here: this one (the length scale), the k_t scaling below (the
		# static path), and _forward_ratios clearance (the surface cache).
		#
		# READABLE FIRST, THEN THE CLAIM. `tip_loss_closure` asks only about `kind` and
		# `tip_gap_mm` — it never calls `compute()`, because P9 wrote it as a pure statement
		# about a gap and a length scale. `mass_parts()` DOES call `compute()`, through
		# `as_part_mass`, and drops a guard whose geometry is refused. Without this check the
		# two disagree: a duct with a mistyped `wall_mm` fits no mass, appears on no inspector
		# row, and still hands the aircraft its tip-loss suppression. One unreadable part, two
		# answers. So the closure is claimed only for a guard the geometry can read, which is
		# the same "an unreadable part models as no part" posture the refusal exists for.
		var guard_specs: Dictionary = guard.get("specs", {})
		if String(PropGuard.compute(guard_specs).get("tier", "")) == "computed":
			var guarded_prop_doc := PropellerDocument.from_catalog_prop(propeller)
			var chord_at_tip_mm := guarded_prop_doc.chord_at(1.0)
			guard_closure = PropGuard.tip_loss_closure(guard_specs, chord_at_tip_mm)
	# _forward_ratios cleared here even when nothing changed, so the check does not have to know
	# what changed — a stale surface is what §4.0's third bullet warns against.
	_forward_ratios = null
	_h_coeffs_cache = []
	_top_speed_cache = []

	# --- Thrust coefficient, fit from the manufacturer table, then moved to this prop ---
	# physics.md §4 is explicit that C_T must be fit from published thrust tables rather
	# than guessed. A motor's headline thrust figure is only meaningful together with the
	# prop and pack it was measured on, so motors.json names both. Fit k_t for that exact
	# pairing, then rescale it to whatever prop is actually fitted.
	#
	# THE MOVE IS NOW THE BEMT GEOMETRY RATIO (§0, P5): blade count and twist enter the
	# integral where they act, at the RPM the motor's k_t was fitted at, instead of the old
	# D⁴·blades^0.8·pitch^0.5 rules of thumb. When the fitted prop IS the motor's test prop
	# (the reference build), the ratio short-circuits to 1.0 bit-exact — the anchor the
	# 496 g / 11.69:1 / 29.6% oracles hang on.
	var test_prop: Dictionary = catalog.get_part(motor["thrust_test"]["prop_id"])
	# Fitted at the LOADED rated point (fit_rated_point), so flat out on the test prop at the test
	# voltage the DC model reproduces the datasheet thrust; the geometry move runs at that rpm.
	var rated_fit := fit_rated_point(motor, test_prop)
	var test_max_rpm: float = float(rated_fit["rpm"])
	var k_t_at_test_prop: float = float(rated_fit["k_t"])

	var test_doc := PropellerDocument.from_catalog_prop(test_prop)
	var prop_doc := PropellerDocument.from_catalog_prop(propeller)
	k_t = BemtModel.scale_k_t_to_prop(
		k_t_at_test_prop,
		test_doc.diameter_mm * 0.001, test_doc.pitch_mm * 0.001, float(test_doc.blades), test_doc.chord,
		prop_doc.diameter_mm * 0.001, prop_doc.pitch_mm * 0.001, float(prop_doc.blades), prop_doc.chord,
		test_max_rpm, test_doc.flown_twist(), prop_doc.flown_twist())
	# --- And then moved to the AIR THIS BUILD IS FLOWN IN ---
	# T = C_T * rho * n^2 * D^4, so k_t is linear in density. Without this line the whole air slice
	# is decoration: thrust_n is k_t * omega^2 with no rho in it, and fit_k_t has none either, so
	# density would reach flight time and top speed through drag and induced power and leave
	# thrust-to-weight at 11.69:1 in Leh. Lothal would ask a builder where they fly, appear to
	# account for it, and still tell a marginal cinelifter it was fine.
	#
	# THE DENOMINATOR IS AN ASSUMPTION, and it is stated rather than hidden: that the manufacturer's
	# thrust table was measured in standard air. It almost certainly was not — manufacturers publish
	# thrust and current at a stand and state no conditions, not the elevation, not the temperature,
	# not the day. A table measured at 300 m on a warm afternoon puts perhaps 5% into k_t.
	#
	# That is real, and it is worth sizing against the error it sits inside rather than worrying at
	# on its own: labs-and-sim.md §1 records that fifteen manufacturers' tables disagree with each
	# other by 1.79x on one shared prop. A 5% uncertainty about the air a published figure was
	# measured in is roughly a twentieth of the spread the catalog already concedes. It does not
	# make this ratio wrong; it makes it a correction applied to a number that was never precise.
	#
	# The alternative — leaving k_t alone and letting only power respond to air — is worse, and not
	# by a little. It would be a SILENT assumption that thrust does not depend on air density, which
	# is false as physics rather than merely uncertain as data.
	k_t *= air.kgm3() / AirDensity.standard_kgm3()

	# The guard's static thrust boost, from §4.0's "the closure reaches both". `k_t` reaches
	# `PropellerModel.thrust_n` at hover — the panel's own hover-throttle bisection — and the
	# forward-flight tick reads through `forward_ratios()`, whose closure-aware surface takes
	# the same closure into both numerator and denominator so the ratio is nearly closure-
	# invariant. Which means: without this line, a fitted duct would raise the flight-tick
	# thrust and NOT the hover-throttle the panel quotes, and a builder would see two answers.
	#
	# Solved once when the guard is fitted, cached on the build so hover_throttle's ~60 bisect
	# iterations do not each pay a fresh solve. Follows the k_t scaling for air density above
	# for the same reason: the panel quotes k_t already scaled by the field, and the closure
	# is another multiplicative correction to the same number.
	#
	# The torque half of the same pair is applied to k_q below rather than here, because k_q is
	# fit FROM k_t and the closure moves the two in opposite directions — see this file's
	# `_static_closure_torque_factor` for the measured numbers.
	var k_t_open_rotor := k_t
	if guard_closure > 0.0:
		var prop_g := prop_geometry()
		var closure_factors := BemtModel.static_closure_factors(
			prop_g.diameter_m, prop_g.pitch_m, prop_g.blades, blade_chord(), guard_closure, blade_twist())
		_static_closure_factor = closure_factors[0]
		_static_closure_torque_factor = closure_factors[1]
		k_t *= _static_closure_factor

	# k_q is fit from the OPEN-ROTOR k_t and then carries the closure's own torque factor. Both
	# steps are needed: fitting from the closed k_t would double the closure into torque with
	# the wrong sign, and skipping the torque factor would leave a duct's current draw — the
	# number a duct is actually fitted for — untouched by the duct.
	k_q = PropellerModel.fit_k_q(k_t_open_rotor, PropellerDocument.from_catalog_prop(propeller).torque_to_thrust_m()) \
		* _static_closure_torque_factor

	var k_q_at_test_prop: float = float(rated_fit["k_q"])
	_k_q_at_test_prop = k_q_at_test_prop
	effective_max_amps = float(motor["specs"]["max_amps"]) * (k_q / k_q_at_test_prop)
	# Every current limit is solved against effective_max_amps; one set before this line is stale.
	_throttle_limits.clear()
	_ceiling_rpm_cache = -1.0
	_bench_limits.clear()

	drag_cda_m2 = _derived_drag_cda_m2()
	# The frontal value is also kept as a plain double: a Vector3 holds single floats, and every figure
	# written before directional drag (flight time, wind numbers, preset pins) read this one at full precision.
	var front_cda: float = _derived_front_cda_m2()
	for axis in 3:
		if drag_field_m2[axis] > 0.0:
			drag_cda_m2[axis] = drag_field_m2[axis]
	if drag_field_m2.z > 0.0:
		front_cda = drag_field_m2.z
	drag_axes = 0.5 * air.kgm3() * drag_cda_m2
	drag_coefficient = 0.5 * air.kgm3() * front_cda

	mass_properties = MassProperties.compute(mass_parts())


## SR1 directional drag, DEFAULT. The frontal Cd*A is the legacy calibrated value (REFERENCE_DRAG_AREA_M2
## scaled by arm length squared, calibrated to physics.md section 8's top speed) for a bare frame,
## and DRAG_STREAMLINED_FRONT of it for a shelled airframe (frame_type "harness": a Mavic-style
## body, not an open quad). The side and top values scale that frontal one by the ratio of the
## PROJECTED SOLID AREAS of the build's own bounding geometry (pack box, centre stack, four arms and
## motors), so a longer pack or longer arms moves them. Every constant here is ESTIMATED.
func drag_projected_areas_m2() -> Vector3:
	var pack := battery_size_m()
	var motor_d := float(motor["specs"]["stator_diameter_mm"]) / 1000.0 * 1.15
	var motor_h := float(motor["specs"]["stator_height_mm"]) / 1000.0 * 1.6
	var arm_t := float(frame["specs"].get("arm_thickness_mm", 4.0)) / 1000.0
	var body_h := pack.y + FRAME_BODY_HEIGHT_M + DRAG_STACK_HEIGHT_M
	var body_w := maxf(pack.x, DRAG_MIN_BODY_M)
	var body_l := maxf(pack.z, DRAG_MIN_BODY_M)
	var arm_run := arm_m * 0.7071
	# front view (looking along -Z): body, four arms seen end-on at their thickness, two motor columns
	var n_arms := float(geometry.count)
	var a_front := body_w * body_h + n_arms * arm_run * arm_t + 2.0 * motor_d * motor_h
	var a_side := body_l * body_h + n_arms * arm_run * arm_t + 2.0 * motor_d * motor_h
	# top view (looking down the rotor axis): body footprint, four arms, four motor bells
	var a_top := body_w * body_l + n_arms * arm_m * DRAG_ARM_WIDTH_M + n_arms * PI * 0.25 * motor_d * motor_d
	return Vector3(a_side, a_top, a_front)


func drag_class() -> String:
	return "streamlined" if String(frame.get("catalog", {}).get("frame_type", "")) == "harness" else "open frame"


## Drag-area range for the frontal Cd*A (SR drag item, 2026-11-10). A streamlined (shelled) body has a SOURCED upper
## bound and an ESTIMATED lower one; an open frame has no range data and returns the single calibrated value.
## Upper bound: NASA Ames, Russell et al., AHS 72nd Forum 2016, paper 72-2016-374, Fig. 30: DJI Phantom 3 bare airframe
## (rotors off) drag/q about 0.21-0.22 ft2 = 0.020 m2 at 0 deg pitch, read off a plot, tunnel-mount drag not subtracted,
## and it includes legs, arms, motors and a gimbal that a Mavic 3-class body does not have. So it is a ceiling, not the body.
## Lower bound: half the nominal (ESTIMATED, no source). Nominal is unchanged (REFERENCE_DRAG_AREA_M2 scaled by arm^2 x 0.4).
const DRAG_FRONT_CEILING_M2 := 0.020
const DRAG_FRONT_FLOOR_RATIO := 0.5


func drag_front_range_m2() -> Dictionary:
	var nominal := _derived_front_cda_m2()
	if drag_class() != "streamlined":
		return {"low": nominal, "nominal": nominal, "high": nominal, "tag": "estimated", "source": "calibrated to physics.md section 8 top speed; no range data"}
	return {
		"low": nominal * DRAG_FRONT_FLOOR_RATIO, "nominal": nominal, "high": maxf(DRAG_FRONT_CEILING_M2, nominal), "tag": "estimated",
		"source": "high: NASA Ames AHS 72-2016-374 Fig. 30, Phantom 3 airframe 0.020 m2 (published plot, whole airframe, a ceiling); low: half nominal (estimated)",
	}


func _derived_front_cda_m2() -> float:
	return _derived_drag_cda_m2().z


## F10 (2026-12-09): Cd*A per axis = one body Cd x the build's OWN projected areas, plus its ducts. Until F10 the frontal
## value was REFERENCE_DRAG_AREA_M2 x (arm / 110 mm)^2 whatever sat on the frame, and only the side and top read the
## geometry (as ratios, clamped): a pack, a stack or four ducts added no drag, so a ducted 3" outran an open 5".
## DRAG_BODY_CD is REFERENCE_DRAG_AREA_M2 over the reference build's own frontal area, so the reference 5" keeps its
## calibrated 0.002648 m2 to the digit and every other build is charged for the area it actually shows the air.
func _derived_drag_cda_m2() -> Vector3:
	var a := drag_projected_areas_m2() * DRAG_BODY_CD
	a.y *= DRAG_TOP_CD_RATIO
	if drag_class() == "streamlined":
		a *= DRAG_STREAMLINED_FRONT
	return a + duct_cda_m2()


## F10: the Cd*A the rotor rings add, (side, top, front) m2. Zero for an open rotor and for a bumper-free build.
## A ring seen edge-on (front or side) is a short open cylinder, 2R x height; seen down the rotor axis it is its annulus.
## Every ring on the front or side counts: the rings are spread over the span, so the rear ones sit in little of the
## front ones' wake (ESTIMATED; no source measures quad-duct shielding). DUCT_RING_CD = 1.0 is ESTIMATED, unsourced: a bluff short
## ring across the flow, order one; no measured Cd for an FPV duct was found.
## A frame with moulded ducts and no guard part (frame_type "tinywhoop") is charged a ring at the prop tip + DUCT_TIP_GAP_MM,
## DUCT_IMPLICIT_HEIGHT_RATIO of the prop diameter tall (ESTIMATED from a 65 mm whoop's ~12 mm ducts on 31 mm props).
func duct_cda_m2() -> Vector3:
	var spec: Dictionary = guard.get("specs", {})
	var outer_r := 0.0
	var wall := 0.0
	var height := 0.0
	if not spec.is_empty():
		outer_r = float(spec.get("outer_radius_mm", 0.0)) / 1000.0
		wall = float(spec.get("wall_mm", 0.0)) / 1000.0
		height = float(spec.get("height_mm", 0.0)) / 1000.0
	elif String(frame.get("catalog", {}).get("frame_type", "")) == "tinywhoop":
		var tip := _prop_tip_radius_mm()
		outer_r = (tip + DUCT_TIP_GAP_MM + DUCT_IMPLICIT_WALL_MM) / 1000.0
		wall = DUCT_IMPLICIT_WALL_MM / 1000.0
		height = DUCT_IMPLICIT_HEIGHT_RATIO * 2.0 * tip / 1000.0
	if outer_r <= 0.0 or height <= 0.0:
		return Vector3.ZERO
	var n := float(geometry.count)
	var edge_on := n * 2.0 * outer_r * height * DUCT_RING_CD
	var annulus := n * PI * (outer_r * outer_r - pow(maxf(outer_r - wall, 0.0), 2.0)) * DUCT_RING_CD * DRAG_TOP_CD_RATIO
	return Vector3(edge_on, annulus, edge_on)


## The FITTED prop's geometry in SI. Public because anything assembling a powertrain needs
## the blade count and radius the audio and the rotor mesh are driven from, and recovering
## them from the raw catalog dictionary at each call site would be a second copy of the
## inch-to-metre conversion.
func prop_geometry() -> Dictionary:
	return _prop_geometry(propeller)


## The fitted propeller's planform, flat as `PropellerDocument.chord` stores it: r/R and chord in
## millimetres, alternating. The blade's own geometry, which §0's rule says must be the SAME
## geometry the mesh draws and the integral reads — this is the accessor that carries it out of the
## document and into the powertrain.
func blade_chord() -> PackedFloat64Array:
	return PropellerDocument.from_catalog_prop(propeller).chord


## The fitted blade's authored twist as `bemt.rs` reads it, or empty for the helix. Travels beside
## `blade_chord()` everywhere that one goes, so a drawn twist is a flown twist.
func blade_twist() -> PackedFloat64Array:
	return PropellerDocument.from_catalog_prop(propeller).flown_twist()


## The forward-flight ratio surface for the fitted prop (P6's closure). Cached on the build,
## because `BemtRatios.for_prop` costs ~150 ms of BEMT solves the first time a given planform is
## asked for and every panel refresh reconstructs a Build.
##
## This is the ONE place forward flight is decided for this aircraft. Both the flight tick (through
## `Powertrain`) and the panel figures below read the same surface, so the current the pack sees
## and the current the stats page quotes cannot disagree about what the rotor is doing — the same
## property `current_in_flight_at_rpm`'s "one factor rather than two" comment defends.
func forward_ratios() -> BemtRatios:
	if _forward_ratios == null:
		var prop_geo := prop_geometry()
		# `for_prop_with_guard` at closure = 0.0 reaches the SAME cache entry `for_prop` used
		# to, since the Rust key bit-encodes 0.0 verbatim — so a build with no guard fitted
		# pays no extra solve. A fitted guard keys a different table, which is the point of
		# threading the closure at all: two builds that differ only in their guard get two
		# different surfaces, one solve each, cached forever after.
		_forward_ratios = BemtRatios.for_prop_with_guard(
			prop_geo.diameter_m, prop_geo.pitch_m, prop_geo.blades, blade_chord(),
			guard_closure, blade_twist())
		# SR1: rotor-rotor interference applies to a multirotor with a rear rank (4 or more rotors).
		_forward_ratios.interference_loss = rotor_interference_loss if motor_count() >= 4 else 0.0
	return _forward_ratios


## Per-prop geometry in SI, since the catalog quotes props in inches like the real world.
func _prop_geometry(prop: Dictionary) -> Dictionary:
	return {
		"diameter_m": float(prop["specs"]["diameter_inches"]) * INCH_M,
		"pitch_m": float(prop["specs"]["pitch_inches"]) * INCH_M,
		"blades": float(prop["specs"]["blades"]),
	}


func mass_parts() -> Array:
	var parts: Array = []

	# Motor + prop are lumped at the arm tip. Their own local tensors are a rounding error
	# next to the m*d^2 parallel-axis term at a 110 mm arm (roughly 200x smaller), but they
	# cost nothing to carry and stay correct if someone authors a very short-armed frame.
	var motor_prop_mass_kg := (float(motor["mass_g"]) + float(propeller["mass_g"])) / 1000.0
	var skip_motors := absent.has("motor") and absent.has("propeller")
	var motor_inertia := InertiaPrimitives.cylinder_y_axis(
		motor_prop_mass_kg,
		float(motor["specs"]["stator_diameter_mm"]) / 2000.0,
		float(motor["specs"]["stator_height_mm"]) / 1000.0
	)
	for gi in (0 if skip_motors else geometry.count):
		var name: String = geometry.names[gi]
		var motor_pos := geometry.position_at(gi, arm_m)
		parts.append(PartMass.new(motor_prop_mass_kg, motor_pos,
			motor_inertia, "Motor + prop %s" % name))
		# Coaxial: each extra motor sits at the same plan position, lower by its stator height plus
		# COAXIAL_EXTRA_GAP_M (an approximation of the real mounting stack).
		for level in range(1, motors_per_arm()):
			var drop := Vector3(0.0, -float(level) * (
				float(motor["specs"]["stator_height_mm"]) / 1000.0 + COAXIAL_EXTRA_GAP_M), 0.0)
			parts.append(PartMass.new(motor_prop_mass_kg,
				motor_pos + drop,
				motor_inertia, "Motor + prop %s lower" % name))

	# THE FRAME STAYS ONE LUMPED BOX AT THE ORIGIN, and that is a decision rather than the
	# leftover it looks like next to the four entries below that just gained positions.
	#
	# A frame's mass is genuinely distributed — arms, plates and standoffs are in different places —
	# and modelling that is more honest than this. But this box was AUTHORED as a stand-in for the
	# distribution of the whole airframe, arms included: FRAME_PLATE_TO_ARM_RATIO makes it 150 mm
	# across on a 110 mm arm, wider than the arms reach, precisely so its m*r^2 stands for carbon
	# that is out at the tips (frame_model.gd says the same thing from the other side, explaining
	# why the DRAWN centre plate must not reuse this ratio). Splitting it into plates plus four arms
	# therefore means shrinking this box to the real 60 mm plate at the same time — a second and
	# larger inertia re-baseline, landing in the same commit as the one this slice is actually
	# about, with no way to attribute the two apart afterwards.
	#
	# It also costs nothing HERE: the frame is symmetric about the origin either way, so it
	# contributes exactly zero to the centre of mass, which is what this slice moves. What it would
	# sharpen is the arm-length exponent in the roll-inertia comparison — which is a question about
	# arms, and belongs in the slice whose subject is arms.
	var frame_mass_kg := float(frame["mass_g"]) / 1000.0
	# TUBE ARMS (tube-arm T2): a declared joint's mass is part of the frame mass, but it hangs at its station on every arm,
	# not at the centre. So it is carved out of the lumped box and weighed back at the station (zero local diagonal: the
	# parallel-axis step adds its m r^2 exactly once). Total mass is unchanged; only where it sits moves. A plate frame has
	# no arm_model, so this is skipped and the entry below is the one it always had.
	var tube_joint_parts: Array = []
	var arm_model: Variant = frame.get("arm_model", {})
	if arm_model is Dictionary and not ArmJoint.joints_of(arm_model).is_empty() and ArmJoint.problems(arm_model).is_empty():
		for ji in geometry.count:
			for joint in ArmJoint.joints_of(arm_model):
				var joint_kg := float(joint.get("mass_g", 0.0)) / 1000.0
				if joint_kg > 0.0:
					tube_joint_parts.append(PartMass.new(joint_kg,
						geometry.position_at(ji, float(joint["station_mm"]) * 1.0e-3), Vector3.ZERO,
						"Arm joint %s %s" % [geometry.names[ji], String(joint["kind"])]))
					frame_mass_kg = maxf(frame_mass_kg - joint_kg, 0.0)
	# PLATES AND ARMS DRAWN ON TOP OF THE FITTED FRAME (FittedFrame.added_parts): their mass is in the frame's total, but
	# they hang where they were drawn, with their own tensor, so they are carved out of the lump exactly as a joint is.
	var added_frame_parts: Array = []
	var drawn_edit: Variant = frame.get("drawn_edit", {})
	if drawn_edit is Dictionary:
		for item in (drawn_edit as Dictionary).get("added_parts", []):
			var added_kg := minf(float(item["mass_g"]) / 1000.0, frame_mass_kg)
			if added_kg <= 0.0:
				continue
			var at: Array = item["position_m"]
			var diag: Array = item["inertia_diag"]
			added_frame_parts.append(PartMass.new(added_kg, Vector3(float(at[0]), float(at[1]), float(at[2])),
				Vector3(float(diag[0]), float(diag[1]), float(diag[2])), str(item.get("label", "Added to the frame"))))
			frame_mass_kg -= added_kg
	var plate := arm_m * FRAME_PLATE_TO_ARM_RATIO
	var frame_size := Vector3(plate, FRAME_BODY_HEIGHT_M, plate)
	parts.append(PartMass.new(frame_mass_kg, Vector3.ZERO,
		InertiaPrimitives.box(frame_mass_kg, frame_size), "Frame"))
	parts.append_array(tube_joint_parts)
	parts.append_array(added_frame_parts)

	# The pack, where the builder actually strapped it. This is the entry the whole slice is for:
	# it is the one mass the user can move, so it is the one that proves the offset reached the
	# physics rather than only the picture.
	#
	# Nothing here decides where that is. MountLayout resolves the seat from the frame's own specs
	# and the standoffs currently fitted, and seats the pack on it — the SAME call AirframeModel
	# makes to draw it, which is what makes labs-and-sim.md §2.2's "the fit check and the picture
	# are the same geometry" true of mass and not just of clearance.
	var primary_pack := _primary_pack()
	var battery_mass_kg := float(primary_pack["mass_g"]) / 1000.0
	var battery_size := battery_size_m()
	var battery_position: Vector3 = battery_seat()["position"]
	if not absent.has("battery"):
		parts.append(PartMass.new(battery_mass_kg, battery_position,
			InertiaPrimitives.box(battery_mass_kg, battery_size), "Pack"))
	# EXTRA PACKS (slots battery#2 ...): each its own PartMass, STACKED ABOVE the primary pack, the nth one resting
	# on the (n-1)th, centred on the primary's plan position. The stacking is ESTIMATED (no catalogue datum says where
	# a second pack is strapped); mass and box size are PUBLISHED.
	var stack_y := battery_size.y * 0.5
	for k in battery_extras.size():
		var extra: Dictionary = battery_extras[k]
		var extra_kg := float(extra["mass_g"]) / 1000.0
		var extra_size := battery_size_of(extra)
		parts.append(PartMass.new(extra_kg, battery_position + Vector3(0.0, stack_y + extra_size.y * 0.5, 0.0),
			InertiaPrimitives.box(extra_kg, extra_size), "Pack %d" % (k + 2)))
		stack_y += extra_size.y

	# The electronics: the two stack boards, at their carved shares. They summed with the old lump
	# to ELECTRONICS_BUDGET_G exactly, and PW2 ended that — the harness below is weighed rather than
	# left over, so this aircraft's electronics no longer add to 55 g. The stack is separate from
	# the lump for the reason it always was: it is a real object with a real footprint, and its
	# 36.5 mm board has a different tensor from the 30 mm cube the remainder stands on.
	#
	# BOTH BOARDS NOW SIT WHERE THEY ARE DRAWN: on the standoff stack's seat — the bottom plate's
	# upper face — each raised by its own offset within the stack, ESC below and FC above it. Both
	# terms come from the parts: the seat is MountLayout's, and the two heights are StackMesh's own,
	# the same numbers it draws the boards at. So the standoff tweak now moves the stack's mass
	# along with its picture (labs-and-sim.md §2.5), and neither height is written twice.
	#
	# This is the term assembly_tweaks.gd said the mass model would grow one day: "when the mass
	# model grows a real centre-of-gravity term, these values are already the single source for it."
	# A consumer was added; nothing was re-decided.
	var stack_seat := MountLayout.by_id(mount_points(), "stack")
	var stack_position := stack_seat.position if stack_seat != null else Vector3.ZERO

	# The FC at its OWN catalog mass, on its own footprint — the line that makes fitting a
	# bigger board cost something. The budget below gives up FC_BUDGET_MASS_G, and whatever
	# this board actually weighs is what the aircraft carries.
	var fc_mass_kg := fc_mass_g() / 1000.0
	if not absent.has("flight_controller"):
		parts.append(PartMass.new(fc_mass_kg,
			stack_position + Vector3(0.0, StackMesh.fc_centre_height_m(), 0.0),
			InertiaPrimitives.box(fc_mass_kg, StackMesh.size_m(fc_mount_pattern())), "Flight controller"))

	# The ESC at its OWN catalog mass, on its own footprint. This is the line that makes fitting a
	# bigger board cost something: the budget below gave up ESC_BUDGET_MASS_G, and whatever this
	# board actually weighs is what the aircraft carries.
	var esc_mass_kg := esc_mass_g() / 1000.0
	if not absent.has("esc"):
		parts.append(PartMass.new(esc_mass_kg,
			stack_position + Vector3(0.0, StackMesh.esc_centre_height_m(), 0.0),
			InertiaPrimitives.box(esc_mass_kg, StackMesh.size_m(esc_mount_pattern())), "ESC"))

	# The optional components, each at its OWN catalog mass, in its OWN bay, and each omittable:
	# the four LTHL-11 took out of the lump (camera, VTX, antenna, receiver) and the two C2 ADDED
	# beside it (GPS, buzzer). The loop does not know which kind it is holding, and it should not —
	# the difference is in the budget's bookkeeping, not in how a part is weighed or placed.
	#
	# THIS IS THE LOOP THAT MOVES THE CENTRE OF MASS, and it is the reason the previous comment
	# here refused to do it. What changed is not the appetite for precision but where the positions
	# come from: every one of them is MountLayout's, resolved through the same seated_centre_m()
	# call the pack goes through, from the frame's own plate geometry. Nothing below carries an
	# offset of its own, and COMPONENT_MOUNTS is the whole of what this file knows about where a
	# camera lives — the name of a place, not a coordinate.
	#
	# A component not fitted contributes nothing and costs nothing. That is the entire point at the
	# small end: a whoop's AIO board has the camera and the receiver on it and carries no separate
	# transmitter, so the aircraft must be lighter by their whole share of the budget rather than
	# quietly keeping a default.
	var mounts := mount_points()
	for category in OPTIONAL_COMPONENTS:
		if not components.has(category):
			continue
		var component: Dictionary = components[category]
		var component_mass_kg := float(component.get("mass_g", 0.0)) / 1000.0
		var component_size := component_size_of(component)
		# The mast, and it is the part's own published dimension rather than an offset this file
		# carries — the same kind of read as component_size_of() on the line above. A part with no
		# mast rises zero, which is every component in the app but a masted GPS.
		parts.append(PartMass.new(component_mass_kg, component_centre_m(category, mounts),
			InertiaPrimitives.box(component_mass_kg, component_size),
			str(component.get("name", category))))

	# EXTRA INSTANCES of the optional components (slots camera#2, gps#2 ...): each at its OWN catalogue mass and box,
	# BESIDE the primary's seat along X, alternating sides (+X, -X, then further out), one box width plus a 2 mm gap
	# per step. The offsets are ESTIMATED (nothing published says where a second GPS goes); mass, size and the
	# primary seat are PUBLISHED / DERIVED as for the primary instance.
	for category in OPTIONAL_COMPONENTS:
		if not extra_components.has(category):
			continue
		var extra_list: Array = extra_components[category]
		for j in extra_list.size():
			var extra_part: Dictionary = extra_list[j]
			var extra_mass_kg := float(extra_part.get("mass_g", 0.0)) / 1000.0
			var extra_box := component_size_of(extra_part)
			parts.append(PartMass.new(extra_mass_kg, extra_component_centre_m(category, j, mounts),
				InertiaPrimitives.box(extra_mass_kg, extra_box),
				"%s %d" % [str(extra_part.get("name", category)), j + 2]))

	# The payload (SR1.4): a box at its own seat, omitted at 0 g so default builds are bit-for-bit unchanged.
	if payload_mass_g > 0.0:
		var payload_kg := payload_mass_g / 1000.0
		parts.append(PartMass.new(payload_kg, payload_seat_m(),
			InertiaPrimitives.box(payload_kg, PAYLOAD_SIZE_M), "Payload"))

	# The payload PART (PayloadPart): its own entry at its own seat under the belly, so it moves AUW, the
	# centre of mass and the inertia tensor by exactly what it weighs and where it hangs. Separate from the
	# lump above, which survey kits feed; a build that has both carries both.
	if payload_part_mass_g() > 0.0:
		var part_kg := PayloadPart.mass_kg(payload_part)
		parts.append(PartMass.new(part_kg, payload_centre_m(),
			InertiaPrimitives.box(part_kg, PayloadPart.size_m(payload_part)),
			"Payload (%s)" % String(payload_part["name"])))

	# THE HARNESS, and this is the block PW2 exists for. It was ONE 14 g lump at the origin — the
	# budget's remainder, standing for wiring, connector, capacitor, solder, heat-shrink and straps,
	# put at the origin because a harness is everywhere on the aircraft by definition. That was
	# honest about the mass and silent about the distribution, and the distribution is the half that
	# is actually knowable: the connector is at the pack, the trunk runs down the spine, four leads
	# run out to the motors, and the cap stands on the ESC.
	#
	# So it is now five entries and a remainder, each weighed off `Harness` (which is where the
	# gauges, lengths and part ids live) and each placed by the same geometry everything else on
	# this aircraft is placed by. What is left at the origin is straps, tape, solder and shrink,
	# which genuinely is everywhere.
	#
	# ---------------------------------------------------------------------------
	# THE TRAP, AND THIS CODEBASE HAS PAID FOR IT ONCE
	# ---------------------------------------------------------------------------
	#
	# Every entry below goes in as a `PartMass` at a position with a LOCAL DIAGONAL — the part's own
	# tensor about its own centre — so that `MassProperties.compute`'s parallel-axis step supplies
	# the m·d² term EXACTLY ONCE. Handing a local diagonal a term that already contains the offset
	# (a pre-shifted scalar, the way P10a's guard row nearly did) counts it twice, and the four
	# motor leads are precisely the geometry where that would happen and not be noticed.
	#
	# And the sharper half of P10b's review finding applies unchanged: ROLL IS I_ZZ. A double-count
	# wired into the X entry of a local diagonal lands in PITCH, and a roll check looks straight
	# past it. That is why tests/test_harness.gd asserts the zero-offset property and the tensor
	# term as a PAIR — neither is sufficient alone, and the pair is what makes the mutation visible
	# whichever axis it is misfiled under.
	var harness_connector_kg := harness.connector_mass_g(self) / 1000.0
	var harness_main_kg := harness.main_lead_mass_g(self) / 1000.0
	var harness_motor_lead_kg := harness.motor_lead_mass_g(self) / 1000.0
	var harness_cap_kg := harness.capacitor_mass_g(self) / 1000.0

	# The connector, at the pack's own position. A plug is bolted to nothing and hangs off the end
	# of the lead, so the pack is the only place on the aircraft it is definitely near. Point mass:
	# an XT60 pair is 16 mm long and its own tensor is four orders under the parallel-axis term.
	# ANY-PART: with the battery taken off, the three pack-side harness items (connector, main lead, straps) go
	# with it: they are derived FROM the pack (family, current, size), and a stand-in pack must not leave a phantom
	# plug and lead on the aircraft. (Sundries and the motor leads, which do not read the pack, stay.)
	if harness_connector_kg > 0.0 and not absent.has("battery"):
		parts.append(PartMass.new(harness_connector_kg, battery_position, Vector3.ZERO,
			"Connector"))

	# The main lead, as a ROD and not a point. It is dressed ALONG THE FRAME between the ESC's pads
	# and the connector at the pack: mid-way between the two in plan, and at the STACK'S OWN HEIGHT
	# rather than anywhere between the plates and the pack.
	#
	# THE HEIGHT IS THE PART THAT WAS GOT WRONG TWICE BEFORE IT WAS GOT RIGHT, so it is written down.
	# Running the rod out by half its own length towards the pack pointed it nearly straight up — a
	# lead is 120 mm and the pack sits about 20 mm above the plate — and put eight grams of copper
	# sixty millimetres in the air. Putting its centroid at the geometric midpoint of the stack and
	# the pack was better and still wrong in the same direction: it lifted the modelled centre of
	# mass and pushed the airframe's perpendicular-axis relation (I_yaw ≈ I_roll + I_pitch, which
	# tests/test_frame_bench.gd holds to the parts' own thickness) from 11.5% out to 12.0%.
	#
	# A battery lead does not fly through the air to meet the pack. It comes off the pads, lies on
	# the plate, and the slack is coiled there — so its mass is in the PLANE OF THE FRAME, which is
	# what the model now says. Length is mass and slack, not reach.
	#
	# Three properties this project asserts elsewhere survive because of that, and would each have
	# broken silently otherwise: a build with no components fitted is still FORE/AFT SYMMETRIC,
	# sliding the pack does not change how HIGH the centre of mass sits, and sliding it fore and aft
	# still leaves ROLL inertia alone.
	var main_length_m := float(harness.value(Harness.MAIN_LEAD_LENGTH_MM, self)) / 1000.0
	var run := battery_position - stack_position
	var main_position := Vector3(
		stack_position.x + run.x * 0.5, stack_position.y, stack_position.z + run.z * 0.5)
	# The rod lies along the spine: a lead is dressed fore and aft, never across the airframe.
	if harness_main_kg > 0.0 and not absent.has("battery"):
		parts.append(PartMass.new(harness_main_kg, main_position,
			Harness.rod_diag_kg_m2(harness_main_kg, main_length_m, Vector3(0.0, 0.0, 1.0)),
			"Main lead"))

	# FOUR MOTOR LEADS, one at each motor's plan position. This is the previously absent
	# contribution to roll and pitch inertia the re-baseline was expected to surface: four masses at
	# the arm ends, each carrying its own rod tensor about its own centre and NOTHING ELSE. The R²
	# bite is `MassProperties`'s to add.
	#
	# `motor_lead_mass_g` is the wire the HARNESS adds, not the whole run — see
	# `Harness.MOTOR_SUPPLIED_LEAD_MM` for why, and it is the same double-count argument that
	# governs `pigtail_mass_g`. Zero on a build whose arms are shorter than a motor's own leads,
	# which appends nothing rather than four zero-mass entries.
	if harness_motor_lead_kg > 0.0:
		var motor_lead_length_m := float(
			harness.value(Harness.MOTOR_LEAD_LENGTH_MM, self)) / 1000.0
		for gi in geometry.count:
			var motor_name: String = geometry.names[gi]
			var lead_position := geometry.position_at(gi, arm_m)
			parts.append(PartMass.new(harness_motor_lead_kg, lead_position,
				Harness.rod_diag_kg_m2(harness_motor_lead_kg, motor_lead_length_m,
					lead_position),
				"Motor lead %s" % motor_name))
			for level in range(1, motors_per_arm()):
				parts.append(PartMass.new(harness_motor_lead_kg, lead_position,
					Harness.rod_diag_kg_m2(harness_motor_lead_kg, motor_lead_length_m,
						lead_position),
					"Motor lead %s lower" % motor_name))

	# The capacitor, standing on the ESC's pads — the same seat and the same height StackMesh draws
	# the board at, so the can is where the picture puts it. A real object with published body
	# dimensions, so it gets a real box rather than a point.
	if harness_cap_kg > 0.0:
		var cap_size := harness.capacitor_size_m(self)
		parts.append(PartMass.new(harness_cap_kg,
			stack_position + Vector3(0.0, StackMesh.esc_centre_height_m(), 0.0),
			InertiaPrimitives.box(harness_cap_kg, cap_size), "Capacitor"))

	# The battery straps, once the builder has chosen them: at the pack, which is where a strap is. The
	# box is the pack's own (a strap wraps it); a hollow loop would differ by a rounding error at 2-5 g.
	# Until a strap is chosen the default strap rides in the origin lump below, unchanged.
	var strap_kg := harness.strap_pack_mass_g(self) / 1000.0
	if strap_kg > 0.0 and not absent.has("battery"):
		parts.append(PartMass.new(strap_kg, battery_position,
			InertiaPrimitives.box(strap_kg, battery_size_m()), "Battery straps"))

	# What is genuinely everywhere: the sundries (solder, heat-shrink, tape, zip ties), at the origin,
	# an explicit labelled estimate; plus the default strap while the builder has not chosen one. With
	# the defaults this is the 5 g it always was, one entry, so every golden is bit-identical.
	var remainder_kg := harness.origin_mass_g(self) / 1000.0
	if remainder_kg > 0.0:
		parts.append(PartMass.new(remainder_kg, Vector3.ZERO,
			InertiaPrimitives.box(remainder_kg, ELECTRONICS_SIZE_M), "Harness remainder"))

	# Prop guards, one ring at each motor — the P10a `as_part_mass` finally has a caller
	# (§3.4 shipped in P10b). PartMass carries the guard's mass at the motor's plan position
	# with `Vector3.ZERO` local diagonal, so `AirframeProperties.compute`'s parallel-axis shift
	# adds the R² roll-inertia bite exactly ONCE — the double-count trap this file's guard row
	# would fall into if anyone handed the local diagonal the scalar
	# `roll_inertia_contribution_kg_m2` instead. The `null` return from `as_part_mass` on an
	# unreadable guard is what stops a class-typical default masquerading as a real fit, so
	# nothing is appended when the guard's spec is one `compute()` refuses.
	#
	# One guard applied to every motor (v1: whole-build guard_id in from_ids). A per-motor
	# per-guard authoring is future work; the physics already accepts a heterogeneous fit
	# because `as_part_mass` takes the motor position as a separate arg.
	if not guard.is_empty():
		var guard_specs: Dictionary = guard.get("specs", {})
		for gi in geometry.count:
			var pm := PropGuard.as_part_mass(guard_specs,
				geometry.position_at(gi, arm_m))
			if pm != null:
				parts.append(pm)

	# THE SOFT MOUNT'S OWN MASS (slice SM5), one grommet set per motor at that motor's plan position,
	# with `Vector3.ZERO` local diagonal — the guard's P10a rule above, for the guard's reason: the
	# parallel-axis shift in `AirframeProperties.compute` adds its m·d² exactly once, and a local
	# tensor on top would count a body the size of a fingernail as if it spun about itself.
	#
	# Only a FITTED mount weighs anything. With none fitted `VibrationModel` still runs the class-
	# typical grommet for the mode (so a Lab pad without a part keeps isolating, as before SM2), but
	# no part was chosen and none is weighed: the reference build's 507.48 g stays bit-identical. A
	# fitted mount at zero thickness is no pad, and `SoftMount.mount_mass_kg` answers exactly 0.0 —
	# appended as nothing, not as a zero-mass part, so the part list is the list before SM5. The mass
	# is the same `mount_mass_kg` the frame mode adds at the arm tip, so mass and mode cannot disagree.
	if not mount.is_empty():
		var mount_kg := SoftMount.mount_mass_kg(float(assembly_value("soft_mount_m")),
			SoftMount.spec_from_part(mount))
		if mount_kg > 0.0:
			for gi in geometry.count:
				parts.append(PartMass.new(mount_kg, geometry.position_at(gi, arm_m),
					Vector3.ZERO, "Soft mount %s" % geometry.names[gi]))

	# Printed parts the builder FITTED in this drone's Printed room (printed-room PR1). Added on top,
	# not carved from a budget — nothing ever budgeted for them — and absent unless fitted, which is
	# what keeps the reference build at 507.48 g. The seats are ArmGuard's, the same ones ArmGuardMesh
	# is drawn at.
	parts.append_array(ArmGuard.part_masses(self, printing))
	# PR10: the printed GPS mast, on the same terms — only when fitted, over the GPS bay.
	parts.append_array(GpsMast.part_masses(self, printing))
	# PR11: the printed battery pad, only when fitted, beneath the pack's own seat.
	parts.append_array(BatteryPad.part_masses(self, printing))

	# THE WEIGH SHEET'S ADDITIONS (WeighSheet): signal wires and frame hardware, which the model did not count before,
	# each at its own seat; then the builder's own scale as ONE correction at the origin (measured minus model per
	# line, plus free adjustments). Zero edits -> no correction part. A single point mass cannot know where a
	# corrected gram really sits, which is the honest limit of "my pack weighs 6 g more than the catalogue".
	for d in WeighSheet.derived_lines(self):
		var d_kg := float(d["mass_g"]) / 1000.0
		if d_kg > 0.0:
			parts.append(PartMass.new(d_kg, d["position"], Vector3.ZERO, str(d["name"])))
	var correction_kg := WeighSheet.correction_g(self) / 1000.0
	if correction_kg != 0.0:
		parts.append(PartMass.new(correction_kg, Vector3.ZERO,
			InertiaPrimitives.box(correction_kg, ELECTRONICS_SIZE_M), "Weigh-sheet correction"))

	return parts


## A component's box in BODY axes: width across X, height up Y, length along Z — the same
## reordering Build.battery_size_of does, and for the same reason, because these category files
## publish dimensions in the part's own frame the way batteries.json does.
##
## The fallback is a 10 mm cube, for an entry whose contributor has not published dimensions yet.
## It is wrong in a small way rather than absent in a large one: an inertia box is linear in mass
## and quadratic in size, so a 15 g antenna with no dimensions is placed correctly and spun
## slightly wrong, where a zero size would make it a point mass and a mass-scaled guess would be a
## dimension this project computed instead of read. Every shipped entry carries real dimensions.
static func component_size_of(part: Dictionary) -> Vector3:
	var specs: Dictionary = part.get("specs", {})
	var length: float = float(specs.get("length_mm", 0.0))
	var width: float = float(specs.get("width_mm", 0.0))
	var height: float = float(specs.get("height_mm", 0.0))
	if length > 0.0 and width > 0.0 and height > 0.0:
		return Vector3(width, height, length) / 1000.0
	return Vector3.ONE * 0.010


## The camera's uptilt as a rotation about the camera's own centre: a positive rotation about +X,
## so forward (-Z) goes to (0, sin θ, -cos θ) and the lens looks above the horizon (video-room
## design §2). THE ONE PLACE THIS ROTATION IS WRITTEN — ComponentMesh tips the drawn camera with it
## and VideoPlausibility measures the published box with it, so the picture and the clearance
## warning cannot come to disagree about which way up is.
static func camera_tilt_transform(tilt_deg: float) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, deg_to_rad(tilt_deg)), Vector3.ZERO)


## How tall a camera stands when tipped up by `tilt_deg`, in metres: the vertical extent of its
## PUBLISHED box under `camera_tilt_transform`, which works out to l·sin θ + h·cos θ.
##
## Not written as that formula, and not read off the drawn mesh. Godot's AABB transform does the
## trigonometry, so there is no second copy of the rotation to drift; and the published box rather
## than the drawing, because the published box is what a builder can check against the part in
## their hand. The drawn silhouette is a little shorter — the lens barrel is narrower than the body
## — so a warning quoting this figure errs towards speaking, by 2.7 mm on a micro camera at 40°.
static func camera_standing_height_m(part: Dictionary, tilt_deg: float) -> float:
	var size := component_size_of(part)
	return (camera_tilt_transform(tilt_deg) * AABB(-size * 0.5, size)).size.y


## What this build's electronics actually weigh: the two stack boards at their own masses, every
## optional component that is fitted at its own mass, and the wiring remainder.
##
## What this build's harness weighs, all of it: connector, main lead, four motor leads, capacitor
## and the straps-and-tape remainder. THE SAME CLAIM `mass_parts()` MAKES, computed the same way —
## `Harness.total_mass_g` is the one place the five terms are added up, so an entry appended above
## and not counted here (or the reverse) is a discrepancy a check can see rather than a number two
## functions quietly disagree about.
func harness_mass_g() -> float:
	return harness.total_mass_g(self)


## NO LONGER PINNED TO THE BUDGET, and that is PW2's doing rather than a drift. It used to come out
## at exactly ELECTRONICS_BUDGET_G with the default part in every category, because the harness term
## in it was the budget's own remainder; the harness is weighed now, so this is the sum of what the
## build actually carries and the 55 g is a figure it happens to be near. It is still LOWER when
## something is omitted and HIGHER when a heavier-than-budget part is fitted, which was always the
## point — this is the number that replaced a flat 55 g in the one place that was quoting it at the
## builder (FramePlausibility._electronics_lump).
##
## It counts CARVED AND ADDED components alike, because it is the mass of the electronics this
## aircraft carries and a GPS is electronics. What tells the two apart is the identity test_esc.gd
## asserts — `electronics = carved shares + harness + added` — where the added term is what makes
## the two ways of accounting for the aircraft agree on a build that fits a GPS.
func electronics_mass_g() -> float:
	var total := fc_mass_g() + esc_mass_g() + harness_mass_g()
	for category in OPTIONAL_COMPONENTS:
		if components.has(category):
			total += float(components[category].get("mass_g", 0.0))
		for extra_part in extra_components.get(category, []):
			total += float((extra_part as Dictionary).get("mass_g", 0.0))
	return total


## Where a fitted optional component's box is centred, metres, in the airframe's frame — the
## position `mass_parts()` weighs it at and `AirframeModel` draws it at (both are this seat:
## `MountLayout.seated_centre_m` on the category's bay, with the part's mast). ZERO when the
## component is not fitted. `mounts` may be passed by a caller that already resolved them.
func component_centre_m(category: String, mounts: Array[MountPoint] = []) -> Vector3:
	if not components.has(category):
		return Vector3.ZERO
	if mounts.is_empty():
		mounts = mount_points()
	var component: Dictionary = components[category]
	var bay := MountLayout.by_id(mounts, String(COMPONENT_MOUNTS[category]))
	return MountLayout.seated_centre_m(bay, component_size_of(component), 0.0, rise_m_for(component))


## Where the j-th EXTRA instance (slot category#(j+2)) of an optional component sits: its bay's seat, then
## BESIDE along X, alternating sides (+X, -X, then one step further out), one box width plus 2 mm per step.
## ESTIMATED offsets (no published datum says where a second one goes); deterministic.
func extra_component_centre_m(category: String, j: int, mounts: Array[MountPoint] = []) -> Vector3:
	var list: Array = extra_components.get(category, [])
	if j < 0 or j >= list.size():
		return Vector3.ZERO
	if mounts.is_empty():
		mounts = mount_points()
	var part: Dictionary = list[j]
	var box := component_size_of(part)
	var bay := MountLayout.by_id(mounts, String(COMPONENT_MOUNTS[category]))
	var centre := MountLayout.seated_centre_m(bay, box, 0.0, rise_m_for(part))
	var side := 1.0 if j % 2 == 0 else -1.0
	return centre + Vector3(side * float(floori(float(j) * 0.5) + 1) * (box.x + 0.002), 0.0, 0.0)


## The fitted pack as a box in BODY axes: width across X, height up Y, length along Z — because
## nose is -Z (physics.md §1) and a pack is strapped down fore-and-aft. The catalog publishes it in
## its own frame (length, width, height), so the reordering happens here, once.
##
## This is the ONE answer to "how big is the pack". BatteryMesh draws these same three numbers, and
## the overhang measured on screen is measured off that drawing. The project already learned what
## two answers to one object's size costs — main.tscn hardcoding 0.0778 while the physics read
## MotorLayout — and the pack was the last component still carrying a private estimate.
func battery_size_m() -> Vector3:
	return battery_size_of(_primary_pack())


## How wide the assembled aircraft is, tip to tip across the propeller discs.
##
## Two motors face each other across the airframe at `arm_m` from the centre, and each carries a
## prop reaching another radius past its own hub — so the widest thing that has to fit through a
## gate is 2 * (arm + prop radius). Derived rather than measured off AirframeModel, because this is
## the same arithmetic LabScreen._camera_distance_m() uses to frame the catalog's biggest build,
## and it needs no meshes to exist: a course warning is asked at a point where nothing has been
## drawn yet.
##
## Used by CourseWarnings to say whether a ring is smaller than the aircraft that has to fly
## through it, which is a comparison of two known dimensions and therefore needs no threshold.
func airframe_span_m() -> float:
	return (arm_m + float(prop_geometry()["diameter_m"]) * 0.5) * 2.0


## Static so anything holding a catalog entry can ask its size without assembling a Build. The
## fallback is for an entry whose contributor has not published dimensions yet: the old estimate
## from mass at LiPo pack density, which is wrong in a small way rather than absent in a large one.
## Every entry in data/parts/batteries.json carries real dimensions, so nothing in the shipped
## catalog reaches it — it exists so a half-finished contribution renders and flies instead of
## collapsing to a point mass.
static func battery_size_of(pack: Dictionary) -> Vector3:
	var specs: Dictionary = pack.get("specs", {})
	var mass_kg: float = float(pack.get("mass_g", 0.0)) / 1000.0
	var length: float = float(specs.get("length_mm", 0.0))
	var width: float = float(specs.get("width_mm", 0.0))
	var height: float = float(specs.get("height_mm", 0.0))
	if length > 0.0 and width > 0.0 and height > 0.0:
		return Vector3(width, height, length) / 1000.0
	# A 70 x 35 x 30 mm pack at the reference build's mass, scaled by the cube root of this one's —
	# stated in BODY axes like the branch above, so an undimensioned entry is at least mounted the
	# right way round. (The estimate it replaces returned this in the catalog's own order, which
	# laid the pack ACROSS the airframe; no shipped entry reaches this line, so nothing moved.)
	return Vector3(0.035, 0.030, 0.070) * pow(maxf(mass_kg, 0.001) / 0.185, 1.0 / 3.0)


## How much of the RPM ceiling this motor can reach before its current limit stops it,
## given the prop fitted. Current tracks shaft torque, which climbs as D^5, so an
## oversized prop is current-limited long before it is voltage-limited. Exactly 1.0 when
## the fitted prop is the one the motor's amp rating was measured with.
## The throttle ceiling the aircraft is ACTUALLY flown at: whichever limit binds first. Everything
## dynamic goes through here — the motor model's ceiling, peak thrust, hover, top speed — so a
## build cannot be commanded past what its weakest link will pass.
##
## Deliberately NOT what max_total_thrust_n() is quoted at; see that function.
func max_throttle_fraction() -> float:
	return minf(motor_throttle_limit(), minf(pack_throttle_limit(), esc_throttle_limit()))


## How much of the RPM ceiling the MOTORS can reach before their own current limit stops them,
## given the prop fitted. Exactly 1.0 when the fitted prop is the one the motor's amp rating was
## measured with. This is the limit the project had before packs had a rating.
##
## SOLVED ON A FRESH PACK'S DRAW WITH SAG (2026-09-27), like the pack and ESC ceilings: one motor at
## this ceiling draws at most its rated max_amps. Priced at the test voltage without sag it let a
## 6S pack (25.2 V fresh) drive 1404s rated 12 A to 29.5 A each at a "100%" motor ceiling.
func motor_throttle_limit() -> float:
	return supply_limit_for(float(motor_count()) * motor_rated_draw_a())


## What ONE motor's amp rating means on this model: the DC draw of the motor on its own thrust-test
## prop at 100% throttle on the test voltage (no sag). A rating is "this motor, this prop, this
## voltage, flat out"; reading the catalog amps as a hard clamp instead made the ceiling bind
## BELOW 100% on the very prop the rating was measured with, because the prop's aero k_q (a fixed
## Q/T ratio) loads the est. Rm/Io motor 1.15-1.7x harder than the datasheet amps
## (MOTOR_REBASELINE.md). So the motors' ceiling is exactly 1.0 on the rated prop at the test
## voltage, as it was under the legacy law, and binds only on a prop that loads them harder.
func motor_rated_draw_a() -> float:
	var a := _dc_args()
	if a.is_empty() or _k_q_at_test_prop <= 0.0:
		return float(motor["specs"]["max_amps"])
	return Fitting.dc_pack_draw_a(1.0, a[0], a[1], a[2], a[3], _k_q_at_test_prop,
		float(motor["thrust_test"]["voltage_v"]), 0.0, 1.0)


## The motors' limit as their SPEC SHEET means it: max_amps at the motor's own test voltage, no sag
## (`throttle_limit_for`). What the bench figures are quoted at — the T:W oracle, the bench RPM and
## the per-channel demand the ESC bench sweeps to — which describe the motor-and-prop pairing, not
## the pack it happens to be flown on. Flight uses `motor_throttle_limit`.
func motor_bench_limit() -> float:
	return throttle_limit_for(float(motor_count()) * motor_rated_draw_a())


## The pack's maximum continuous discharge: capacity in amp-hours times its C-rating. The number
## on the wrapper, meaning what the wrapper means by it.
##
## This is why c_rating is a `specs` field rather than browsing metadata. Left in `catalog` and
## read by nothing, a 300 mAh 30C whoop pack would deliver 100 A on demand, and pack choice would
## be a question of capacity and mass alone — which is exactly the half of the lesson a battery
## bench exists to teach the other half of.
func pack_max_amps() -> float:
	return float(battery["specs"]["mah"]) / 1000.0 * float(battery["specs"].get("c_rating", 0.0))


func pack_throttle_limit() -> float:
	return supply_limit_for(pack_max_amps())


## The throttle at which every motor together draw `total_amps`. Current tracks shaft torque
## and torque goes as RPM^2, so the current at a throttle is quadratic in it — which is why this
## is a square root and not a ratio, and why an oversized prop or an undersized pack bites much
## harder than the headline numbers suggest.
##
## One expression, used by both limits, so the pack limit cannot end up meaning something subtly
## different from the motor limit that has been in the project since day one.
func throttle_limit_for(total_amps: float) -> float:
	# The BENCH form only (`motor_bench_limit`): a motor's max_amps at its own test voltage, which
	# the spec-sheet T:W is quoted at on purpose. Every flight ceiling uses `supply_limit_for`.
	# One motor law: the throttle at which ONE motor on the DC model, straight off a pack at the
	# thrust-test voltage with no sag, draws its share of `total_amps` (1.0 if it never gets there).
	var a := _dc_args()
	var n := float(motor_count())
	if a.is_empty() or total_amps <= 0.0 or n <= 0.0:
		return 1.0
	if _bench_limits.has(total_amps):
		return float(_bench_limits[total_amps])
	var each := total_amps / n
	var test_v := float(motor["thrust_test"]["voltage_v"])
	var limit := 1.0
	if Fitting.dc_pack_draw_a(1.0, a[0], a[1], a[2], a[3], a[4], test_v, 0.0, 1.0) > each:
		var low := 0.0
		var high := 1.0
		for _i in 50:
			var mid := (low + high) * 0.5
			if Fitting.dc_pack_draw_a(mid, a[0], a[1], a[2], a[3], a[4], test_v, 0.0, 1.0) > each:
				high = mid
			else:
				low = mid
		limit = low
	_bench_limits[total_amps] = limit
	return limit


## The throttle a SUPPLY-side rating (the pack's, the ESC's) allows: the highest throttle at which
## a FRESH (full) pack, sagging under its own current, delivers no more than `total_amps`.
##
## ONE MODEL WITH THE DRAW (2026-09-27). The pack and ESC limits used `throttle_limit_for` — current
## WITHOUT sag at the motor's test voltage — while every figure that quotes the draw at the ceiling
## (PowerFigures.worst_draw_a, the harness checks, the ESC channel) asks a fresh pack with sag. On
## the reference build the two disagreed: a 94% ceiling that drew 116 A from a 112.5 A pack. Now
## the ceiling is solved on that same draw (`fresh_draw_at_a`), so the draw at a binding supply
## limit IS the rating. A fresh pack is the worst case: it rests highest (16.8 V on a 4S).
##
## Memoised per recompute: `rpm_at_throttle` reads the ceiling on every call, and peak_thrust asks
## it 400 times.
func supply_limit_for(total_amps: float) -> float:
	if total_amps <= 0.0 or _dc_args().is_empty():
		return 1.0   # "no limit stated" — the unrated-part rule `limiting_component` relies on
	if _throttle_limits.has(total_amps):
		return float(_throttle_limits[total_amps])
	var limit := 1.0
	if fresh_draw_at_a(1.0) > total_amps:
		var low := 0.0
		var high := 1.0
		for _i in 50:
			var mid := (low + high) * 0.5
			if fresh_draw_at_a(mid) > total_amps:
				high = mid
			else:
				low = mid
		limit = low
	_throttle_limits[total_amps] = limit
	return limit


## Total pack current at `throttle` on a FRESH pack with sag, ignoring every ceiling — the draw a
## supply limit is solved against, and the draw PowerFigures quotes at the ceiling.
##
## Solved for the CURRENT by bisection, not by iterating the sag: I = 4·I_max·(t·kv·(V₀ − I·R) /
## rpm_rated)² has exactly one root in [0, V₀/R] (the right side falls as I rises), whereas the
## fixed-point loop in `rpm_at_throttle` oscillates on a high-resistance pack — the Li-ion reads
## anywhere in its cycle after twelve steps, which is the divergence `thrust_at_throttle_n` warns of.
func fresh_draw_at_a(throttle: float) -> float:
	return draw_at_a(throttle, battery_model().resting_voltage_v()) if not _dc_args().is_empty() else 0.0


## `fresh_draw_at_a` on a pack sitting at `open_circuit_v` with nothing drawn: what PackUnderLoad steps as it empties.
## `r_ohm` under 0 = the fitted pack's own resistance (a cold or nearly empty pack's is higher).
func draw_at_a(throttle: float, open_circuit_v: float, r_ohm := -1.0) -> float:
	var a := _dc_args()
	if a.is_empty() or throttle <= 0.0:
		return 0.0
	return Fitting.dc_pack_draw_a(throttle, a[0], a[1], a[2], a[3], a[4],
		open_circuit_v, r_ohm if r_ohm >= 0.0 else pack_r_ohm(),
		float(motor_count()))


## `work`'s answer with the pack's rating taken away and its resistance set to `r_ohm` (next to nothing by default), then
## both put back: FlightLegs asks it whether a thrust out of reach is out of reach because of the pack, and what it needs.
func with_unrated_pack(work: Callable, r_ohm := 1.0e-6) -> Variant:
	var fitted := battery
	battery = fitted.duplicate(true)
	battery["specs"]["internal_r_ohm"] = r_ohm
	battery["specs"]["c_rating"] = 0.0
	var answer: Variant = _with_own_limits(work)
	battery = fitted
	return answer


## `work`'s answer with the pack's resistance taken at `temp_c`; air, charge and heat stay the design's.
func at_r_temp(temp_c: float, work: Callable) -> Variant:
	var was := r_temp_c
	r_temp_c = temp_c
	var answer: Variant = _with_own_limits(work)
	r_temp_c = was
	return answer


## `work`'s answer with throttle limits of its own (it changes what they are solved against), and this build's own kept.
func _with_own_limits(work: Callable) -> Variant:
	var limits := _throttle_limits
	var ceiling := _ceiling_rpm_cache
	_throttle_limits = {}
	_ceiling_rpm_cache = -1.0
	var answer: Variant = work.call()
	_throttle_limits = limits
	_ceiling_rpm_cache = ceiling
	return answer


## WHICH component is holding this build back, by name, with the ceiling it imposes.
##
## The point of modelling two limits is not that a build is limited — it is that a builder can see
## which part to spend money on. "You are capped at 62% throttle" sends nobody anywhere; "your
## pack is capped at 62% and your motors would take 100%" sells a battery.
##
## Ties go to the motors, which is the pre-existing behaviour and the right default: an unrated
## pack (a contribution missing c_rating) yields a zero limit that throttle_limit_for reads as
## "no limit stated", so it must not be reported as the binding one.
func limiting_component() -> Dictionary:
	# Ordered so that ties go to the motors, then the pack, then the ESC. That is the pre-existing
	# behaviour extended rather than reshuffled, and it matters for an unrated part: a contribution
	# missing continuous_a yields a zero limit that throttle_limit_for() reads as "no limit
	# stated", and it must not then be reported as the thing holding the build back.
	var candidates := [
		{
			"name": "motors",
			"label": str(motor["name"]),
			"amps": float(motor_count()) * motor_rated_draw_a(),
			"throttle": motor_throttle_limit(),
		},
		{
			"name": "battery",
			"label": str(battery["name"]),
			"amps": pack_max_amps(),
			"throttle": pack_throttle_limit(),
		},
		{
			"name": "esc",
			"label": str(esc.get("name", "ESC")),
			"amps": esc_max_amps(),
			"throttle": esc_throttle_limit(),
		},
	]
	# The tie-break decision lives in Rust (rust/src/fitting.rs): strict minimum wins and ties
	# keep the earlier candidate, so an unrated part's zero limit is never reported as binding.
	return candidates[Fitting.limiting_index(
		candidates[0]["throttle"], candidates[1]["throttle"], candidates[2]["throttle"])]

func motor_model() -> MotorModel:
	# P7 (propulsion.md §3.4): tau is per-motor now, computed from J_rotor + J_blade and
	# the motor/prop torque slopes at the linearisation point. No caller path may hand out a
	# MotorModel without this — the pre-P7 shared 0.03 s constant is gone; MotorModel's own
	# fallback matches it identically so a probe that skips the derivation reproduces the
	# old numbers rather than a silent zero.
	var mm := MotorModel.create_with_tau(float(motor["specs"]["kv"]), max_throttle_fraction(),
		_tau_s())
	if uses_dc_motor():
		var a := _dc_args()
		mm.set_dc(a[1], a[2], a[3], a[4])
		# R1.4: the electromechanical response replaces the first-order lag on the DC model. J is the
		# same J_rotor + J_blades P7 divided into tau; the current limit and braking mode are the
		# ESC settings below. A build whose J cannot be computed keeps the P7 lag (identity).
		var j_total := float(spin_up().get("j_total_kg_m2", 0.0)) if esc_dynamics else 0.0
		if j_total > 0.0:
			mm.set_dynamics(j_total, esc_current_limit_a(), ESC_ACTIVE_BRAKING)
	return mm


## R1.4: fly the electromechanical ESC/motor model instead of P7's first-order lag. ON by default since 2026-11-16. Set false
## to get the lag back (identity: every pre-R1.4 golden reproduces bit for bit). Switching it on re-pinned the F7 trajectory
## goldens and the reference plant alpha, re-based the SR4 250-vs-500 Hz energy bound onto the command-variance law, and moved
## two catalog frames' yaw to a pilot trim. See REALISM_TRACKER.md R1.4.
var esc_dynamics := true

## R1.4 ESC setting: active braking (damped light). ESTIMATED default ON; the common FPV ESC default.
const ESC_ACTIVE_BRAKING := true
## R1.4 ESTIMATE, no data: the ESC's phase-current limit as a multiple of the motor's rated amps.
## Real ESCs are rated near the motor's burst figure; 2x is a class-typical guess (1.5x slows a 500 deg/s roll step past its 100 ms pin). The limit never
## clips below the commanded steady-state current (see MotorModel.esc_i_limit_a).
const ESC_LIMIT_PER_RATED_AMPS := 2.0


## ESC current limit per motor, A. 0 (no limit) when the motor lists no rated amps.
func esc_current_limit_a() -> float:
	return ESC_LIMIT_PER_RATED_AMPS * float(motor["specs"].get("max_amps", 0.0))


## The τ this build hands to MotorModel. Derived at the hover operating point when the build
## can hover — the case throttle-response feel is written about — and at rated_rpm otherwise,
## so an unflyable configuration still gets a meaningful spin-up rather than a zero. Public
## so the panel and the ESC bench can render every intermediate through
## `MotorSpinUp.compute()` without recomputing k_q or rebuilding the prop document.
func spin_up() -> Dictionary:
	var prop_doc := PropellerDocument.from_catalog_prop(propeller)
	var test_prop: Dictionary = catalog.get_part(motor["thrust_test"]["prop_id"])
	var fit := fit_rated_point(motor, test_prop)
	var k_q_at_test_prop: float = float(fit["k_q"])
	var omega_ref: float = _omega_hover_rad_s()
	# The loaded rated rpm the k_t fit solved: the recovery's Omega_loaded, so R comes from the
	# datasheet amps at the same rated point as k_t, not through the prop's aero k_q.
	var omega_rated := 0.0 if dc_motor_params(motor).is_empty() \
		else PropellerModel.rpm_to_rad_s(float(fit["rpm"]))
	return MotorSpinUp.compute(motor, prop_doc, _spin_up_materials(), k_q, k_q_at_test_prop,
		omega_ref, omega_rated, _model_rm_ohm())


## The winding resistance the flight model drives this motor with; 0 when it has no DC parameters.
func _model_rm_ohm() -> float:
	var p := dc_motor_params(motor)
	return 0.0 if p.is_empty() else float(p[1])


func _tau_s() -> float:
	var s := spin_up()
	var value: float = float(s.get("tau_s", 0.0))
	return value if value > 0.0 else MotorSpinUp.FALLBACK_TAU_S


func _omega_hover_rad_s() -> float:
	return PropellerModel.rpm_to_rad_s(operating_rpm())


## The RPM this aircraft is judged at: hover if it hovers, flat out if it does not.
##
## THE LOADED RPM ON THE DC MODEL (2026-11-03). It used to be rated_rpm() x hover_throttle(), which
## was exact while rpm was linear in throttle off Kv x V. Under the DC law it is not: rpm/Kv =
## duty x V - I x Rm, and k_t is now fitted at the LOADED rated rpm, so Kv x V x hover_throttle
## sat ~19% above the rpm whose thrust actually holds the aircraft up (reference: 7840 vs 6590 rpm).
## Now it is `rpm_at_throttle(hover_throttle())`, the rpm whose k_t w^2 IS the hover thrust; and,
## for a build that cannot hover, the rpm at its throttle ceiling (`reachable_rpm`), since 0.5 x
## anything is the wrong number when the aircraft cannot hover at all.
##
## Public and named because P10e's thrust-distribution overlay needs the SAME operating point the
## spin-up linearisation uses. Two definitions of "the RPM this drone sits at" would let the
## overlay draw a blade loading the tau nobody flies, and the disagreement would be invisible —
## both numbers are plausible and neither is labelled. Falls back to rated_rpm() only for a build
## with no DC model at all (no k_q), where there is no loaded rpm to solve.
func operating_rpm() -> float:
	if _dc_args().is_empty():
		return rated_rpm()
	if not can_hover():
		return reachable_rpm()
	return rpm_at_throttle(hover_throttle())


## The static thrust the fitted blade makes at each annulus of the solve, at `operating_rpm()`.
##
## `[r_m, dT_N]` interleaved, straight out of `BemtModel.thrust_distribution` — which taps the
## per-annulus addends of the very sum `solve()` returns. There is deliberately NO arithmetic here
## beyond assembling the call: the moment this method starts adjusting what Rust handed back, the
## overlay is drawing something the aircraft does not fly.
##
## Empty for a rotor the solve declines (P10e §3): a refusal and a blade that makes no thrust are
## different answers and must not render the same.
func thrust_distribution() -> PackedFloat64Array:
	var prop_geo := prop_geometry()
	return BemtModel.thrust_distribution(
		air.kgm3(), prop_geo.diameter_m, prop_geo.pitch_m, prop_geo.blades,
		operating_rpm(), blade_chord(), guard_closure, blade_twist())


## The per-rev orders the airframe is excited at, name → multiples of one revolution.
##
## Three, and they are three different physical mechanisms rather than three harmonics of one:
## an out-of-balance blade forces once per revolution, the blades force once each per revolution,
## and the motor's electrical drive forces once per POLE PAIR per revolution. P10e's Campbell
## overlay turns each into a line at `order · rpm / 60`.
##
## Assembled here rather than in the overlay for the reason `thrust_distribution` is: the
## multipliers are properties of the aircraft, and an overlay that recomputed one of them from
## `specs.poles` would be a second definition of a number that already has one — the P10d defect
## in a new file. `pole_pairs()` is that one definition, halving included.
##
## BLADE PASSING IS `blades × rpm/60` ONLY FOR EVENLY SPACED BLADES. That is every propeller
## Lothal can express today — blade count is a scalar on the record and the authored planform
## carries one chord table for all blades. If a future slice ever lets a builder space blades
## unequally, the forcing splits into a set of lines around this one and this method is where it
## stops being true; nothing downstream would notice on its own.
func excitation_orders() -> Dictionary:
	return {
		"1x rotation": 1.0,
		"blade passing": float(prop_geometry().blades),
		"motor electrical": pole_pairs(),
	}


## The highest RPM this aircraft can actually turn: full throttle as the weakest of the motor,
## pack and ESC limits allows it, sag included.
##
## A composition of two methods that already exist, named because P10e's Campbell diagram has to
## draw the difference between "an RPM on the axis" and "an RPM this build can reach". Marking a
## resonance crossing the aircraft cannot get to is the overlay telling a builder to avoid a
## throttle setting that does not exist.
func reachable_rpm() -> float:
	return rpm_at_throttle(max_throttle_fraction())


## FrameMaterials for the blade-density fallback in MotorSpinUp — used only when a
## propeller has no `published_mass_g` and the density-integral form has to be used instead.
## Loaded once and cached because there is exactly one materials table and this method may
## be called every UI refresh of the propulsion panel.
static var _spin_up_materials_cached: FrameMaterials


static func _spin_up_materials() -> FrameMaterials:
	if _spin_up_materials_cached == null:
		_spin_up_materials_cached = FrameMaterials.load_default()
	return _spin_up_materials_cached

## The design's air and pack temperature, C (`Project.air.pack_temp_c`, DesignSession.set_pack_temp_c).
var pack_temp_c := PackCold.REFERENCE_C
## Set only inside `at_r_temp`: the temperature the resistance is taken at in place of the design's.
var r_temp_c := NAN
## PackHeat.flight_r_temp's answers for this build.
var flight_temps := {}
## FlightLegs.legs' answers for this build, by everything they are worked from (FlightLegs.key). Emptied by `_recompute`.
var flight_legs := {}


## The builder's own figures for single cells ({pack, cells}, `PackCells`); {} = all alike.
var cell_entries := {}


## Sets the temperature and forgets every figure worked out at the old one.
func set_pack_temp_c(temp_c: float) -> void:
	pack_temp_c = temp_c
	_recompute()


## The pack's resistance at the design's temperature, ohm: what every motor solve sags through.
func pack_r_ohm() -> float:
	return float(battery["specs"]["internal_r_ohm"]) * PackCold.r_factor(pack_temp_c if is_nan(r_temp_c) else r_temp_c,
		String(battery["specs"].get("chemistry", BATTERY_DEFAULT_CHEMISTRY)))


func battery_model() -> BatteryModel:
	var model := BatteryModel.create(
		float(battery["specs"]["nominal_v"]),
		float(battery["specs"]["internal_r_ohm"]),
		float(battery["specs"]["mah"]),
		int(battery["specs"].get("cells", 0)),
		str(battery["specs"].get("chemistry", BATTERY_DEFAULT_CHEMISTRY))
	)
	if pack_temp_c != PackCold.REFERENCE_C:
		model.r_beta_k = PackCold.beta_k(model.chemistry)
		model.temp_c = pack_temp_c
	return model

## The three powertrain constants of ONE plan-position thruster, with a coaxial pair lumped into
## it: thrust is the pair's rotor-equivalents, reaction torque and current are each rotor's, summed
## (motors_per_arm times one). The lower rotor's reduced thrust does not reduce its torque or
## current (it still turns the same RPM). For a quad all three are exactly the single motor's.
func lumped_k_t() -> float:
	return k_t * (thrust_rotor_equivalents() / float(geometry.count))


func lumped_k_q() -> float:
	return k_q * float(motors_per_arm())


func lumped_max_amps() -> float:
	return effective_max_amps * float(motors_per_arm())


## The motor model of the lumped thruster `build_drone_core` flies: `motor_model()`, with its current
## scaled by the motors on the arm position (a coaxial pair draws twice one motor's current at the
## same rpm). Exactly `motor_model()` for a quad.
func lumped_motor_model() -> MotorModel:
	var mm := motor_model()
	mm.set_dc_count(float(motors_per_arm()))
	return mm


## SR1 FIELD PHYSICS: what the sim adds to a core so a long flight is believable. Every number here
## is tagged: "estimated" until a measurement replaces it, and every one is a plain field or key a
## caller can override. Items are switchable one by one (option keys below) so each can be shown to
## matter: a test that turns an item off must see the flight change.
##
## Avionics: constant electrical power of everything that is not a motor, by size class of the
## aircraft (prop diameter) and by what is fitted. Estimated from typical board and module
## consumption (flight controller 3.3-5 V at 100-300 mA; analogue VTX 0.6-3 W; HD VTX 5-9 W);
## no measured per-part table is in the repo.
const AVIONICS_W := {
	"small": {"fc": 0.8, "receiver": 0.3, "vtx": 1.5, "camera": 0.8, "gps": 0.4},    # prop <= 3 in
	"mid":   {"fc": 1.2, "receiver": 0.5, "vtx": 5.0, "camera": 1.5, "gps": 0.5},    # 3-6 in
	"large": {"fc": 1.5, "receiver": 0.5, "vtx": 6.0, "camera": 2.0, "gps": 0.6},    # > 6 in
}
## Extra constant payload power (gimbal camera, RTK, radios, vision sensors), W. A FIELD, default 0.
## SR1.1: separate from the avionics table (it is not a board or a VTX; it is whatever is bolted on), editable,
## tagged ESTIMATED. The default is 0 W for every size class because the catalog has no payload part to read a
## figure from; a reference or a user sets it (the Mavic 3M reference carries 12 W, an estimate, not tuned to
## its published flight time). Reaches the powertrain as constant power beside avionics, so a sagging pack
## draws more amps for it.
const PAYLOAD_W_DEFAULT := {"small": 0.0, "mid": 0.0, "large": 0.0}
## The drone class the project names (DroneClass id, "" when none). Read only by ClassPlausibility.
var class_id := ""
var payload_w := 0.0

## SR1.8. Capacity lost to cycling, fraction of rated (0 = a new pack). A FIELD, default 0, tagged ESTIMATED: no
## cycle data is wired, so the builder states the age. Reaches the pack through `apply_field_physics`.
var pack_fade_fraction := 0.0

## Payload MASS and POSITION (a nose gimbal, a belly sensor), fields beside the electrical load. Default 0 g, so
## nothing moves unless the builder fits one. Tagged ESTIMATED: the catalog has no payload part, so mass, size
## and seat are the builder's numbers. Position is body frame metres from the frame origin (nose = -Z, up = +Y);
## the default seat is on the nose, half an arm length forward and slightly below the plate. The part goes into
## `mass_parts()` as a box, so the centre of mass, the weight and the inertia tensor all move through the one
## parallel-axis step (no second copy of the arithmetic).
const PAYLOAD_SIZE_M := Vector3(0.05, 0.05, 0.05)
var payload_mass_g := 0.0
var payload_position_m := Vector3.INF   # INF = "use the nose seat"

## Apply a class payload (DroneClass.payload_for): sets the electrical load and the mass fields.
func apply_class_payload(payload: Dictionary) -> void:
	payload_w = float(payload.get("w", 0.0))
	payload_mass_g = float(payload.get("mass_g", 0.0))
	_recompute()


func payload_seat_m() -> Vector3:
	if payload_position_m.is_finite():
		return payload_position_m
	return Vector3(0.0, -0.02, -0.5 * arm_m)


## THE PAYLOAD PART (Project.payload, PayloadPart): a box on a hook, gimbal or plate, hung under the belly of
## whatever airframe this is. `{}` is none. It is separate from the lump above, which survey kits and the
## class payloads still feed: both can be present and the aircraft carries BOTH (`total_payload_mass_g`),
## each its own entry in `mass_parts()`, so nothing is counted twice and nothing is dropped.
var payload_part: Dictionary = {}


## Fits the payload a project saved (`{kind, mass_g?, size_mm?}`, PayloadPart.resolve) and recomputes the mass
## properties. `{}` removes it.
func set_payload_part(saved: Dictionary) -> void:
	payload_part = PayloadPart.resolve(saved)
	_recompute()


## The payload part's mass, grams. Zero when none is fitted.
func payload_part_mass_g() -> float:
	return float(payload_part.get("mass_g", 0.0))


## Everything the aircraft carries as payload: the class/survey lump plus the payload part. This is the
## figure the "plus" in AUW is made of, stated once.
func total_payload_mass_g() -> float:
	return payload_mass_g + payload_part_mass_g()


## The mean of the four motor positions in the horizontal plane (x, z), metres: where the thrust acts on
## average. A payload centred here shifts the centre of mass fore-aft and sideways by nothing.
func thrust_centroid_xz_m() -> Vector2:
	var sum := Vector2.ZERO
	for gi in geometry.count:
		var p := geometry.position_at(gi, arm_m)
		sum += Vector2(p.x, p.z)
	return sum / float(geometry.count)


## The airframe's own solid bodies as boxes in body axes, [{name, centre, size}]: both centre plates, the
## pack, the two stack boards and every fitted optional component, each where mass_parts() weighs it.
## The payload hangs below the lowest of these, and the tests ask this list whether anything overlaps it.
## Motors and props are not here: they sit at the arm tips in the y = 0 plane and the payload is always
## below the plates, so they cannot reach it.
func body_boxes() -> Array:
	var boxes: Array = []
	var mounts := mount_points()
	var side := MountLayout.centre_plate_side_m(arm_m)
	var t := plate_thickness_m()
	var stack := MountLayout.by_id(mounts, "stack")
	var top := MountLayout.by_id(mounts, "strap_top")
	var plate_size := Vector3(side, t, side)
	# The bottom plate's UPPER face is the stack's seat; the plate hangs below it.
	boxes.append({"name": "Bottom plate", "centre": Vector3(0.0, stack.position.y - t * 0.5, 0.0), "size": plate_size})
	boxes.append({"name": "Top plate", "centre": Vector3(0.0, top.position.y - t * 0.5, 0.0), "size": plate_size})
	boxes.append({"name": "Pack", "centre": battery_seat()["position"], "size": battery_size_m()})
	boxes.append({"name": "Flight controller", "centre": stack.position + Vector3(0.0, StackMesh.fc_centre_height_m(), 0.0),
		"size": StackMesh.size_m(fc_mount_pattern())})
	boxes.append({"name": "ESC", "centre": stack.position + Vector3(0.0, StackMesh.esc_centre_height_m(), 0.0),
		"size": StackMesh.size_m(esc_mount_pattern())})
	for category in OPTIONAL_COMPONENTS:
		if components.has(category):
			boxes.append({"name": category, "centre": component_centre_m(category, mounts),
				"size": component_size_of(components[category])})
	return boxes


## The y of the lowest face among `body_boxes()`.
func lowest_body_y_m() -> float:
	var low := INF
	for b in body_boxes():
		low = minf(low, (b["centre"] as Vector3).y - (b["size"] as Vector3).y * 0.5)
	return low


## The y of the lowest point of the whole aircraft: the payload's underside when one hangs, else the lowest body part.
func lowest_point_y_m() -> float:
	var low := lowest_body_y_m()
	if not payload_part.is_empty():
		low = minf(low, payload_centre_m().y - PayloadPart.size_m(payload_part).y * 0.5)
	return low


## How high the centre of mass is above the lowest point, metres: what the sim rests the aircraft at on the ground.
func rest_height_m() -> float:
	return mass_properties.com_m.y - lowest_point_y_m()


## Where the payload's mount starts, metres in body axes: on the thrust centroid, on the underside of the
## lowest body part. ZERO with no payload.
func payload_attach_m() -> Vector3:
	if payload_part.is_empty():
		return Vector3.ZERO
	var c := thrust_centroid_xz_m()
	return Vector3(c.x, lowest_body_y_m(), c.y - payload_fore_m())


## How far the payload may slide fore or aft of the thrust centroid, metres: the box stays within the front-to-rear
## motor span of THIS frame (the front motor's |z| is the half-span, MotorLayout.motor_position on this arm), so
## the half-length of the box is taken off it. ZERO with no payload, and zero for a box as long as the span.
func payload_fore_limit_m() -> float:
	if payload_part.is_empty():
		return 0.0
	var half_span := _half_span_m()
	return maxf(0.0, half_span - PayloadPart.size_m(payload_part).z * 0.5)


## The payload's fore-aft slide actually applied, metres, positive toward the nose (-Z): the saved figure as typed (it may
## overhang the frame's span, which payload_fore_limit_m only reports).
func payload_fore_m() -> float:
	if payload_part.is_empty():
		return 0.0
	# Any figure: the frame's span is only the USUAL range (limits batch 5), a payload may overhang and the panel says so.
	return float(payload_part.get("fore_mm", 0.0)) / 1000.0


## The payload box's centre: the attach point, then the mount's gap, then half the box's height further
## down. ZERO with no payload.
func payload_centre_m() -> Vector3:
	if payload_part.is_empty():
		return Vector3.ZERO
	var attach := payload_attach_m()
	var size := PayloadPart.size_m(payload_part)
	return attach - Vector3(0.0, PayloadPart.mount_gap_m(payload_part) + size.y * 0.5, 0.0)


func payload_mass_breakdown() -> Dictionary:
	return {"g": payload_mass_g, "position_m": payload_seat_m(), "tag": "estimated", "edited": payload_mass_g != 0.0 or payload_position_m.is_finite()}


## Pitch torque about the centre of mass if all four motors share the hover thrust equally, N*m about +X (positive
## = nose-up by the physics.md convention, so a nose-heavy aircraft reads negative). A balanced build reads 0. The
## mixer has to cancel this with a front/rear thrust difference; `hover_pitch_trim_thrust_delta_n` is that difference.
## Uses MotorLayout.thrust_torque with the composite centre of mass, the same call the sim makes.
func hover_pitch_trim_nm() -> float:
	var each := weight_n() / float(geometry.count)
	var tau := Vector3.ZERO
	for gi in geometry.count:
		tau += MotorLayout.thrust_torque(geometry.names[gi], each, arm_m, mass_properties.com_m, geometry)
	return tau.x


## The front motors' fore-aft distance from the origin: the front motor's |z| for the quad (M2), the farthest
## motor's |z| for any other arrangement.
func _half_span_m() -> float:
	if geometry.standard_quad:
		return absf(geometry.position_at(1, arm_m).z)
	var z := 0.0
	for gi in geometry.count:
		z = maxf(z, absf(geometry.position_at(gi, arm_m).z))
	return z


## Front-minus-rear thrust difference per motor (N) that cancels `hover_pitch_trim_nm`: front motors carry +delta/2,
## rear -delta/2, so the extra torque about +X is 2 * d * delta with d the motor's fore/aft distance.
func hover_pitch_trim_thrust_delta_n() -> float:
	var d: float = _half_span_m()
	return -hover_pitch_trim_nm() / (2.0 * d)


## The payload load as a labelled field: value, source tag, class default and whether it was edited.
func payload_breakdown() -> Dictionary:
	var default_w: float = PAYLOAD_W_DEFAULT[avionics_size_class()]
	return {"w": payload_w, "tag": "estimated", "default_w": default_w, "edited": not is_equal_approx(payload_w, default_w)}


func payload_load_w() -> float:
	return maxf(payload_w, 0.0)


## Everything that draws power and is not a motor: the avionics parts plus the payload.
func non_motor_load_w() -> float:
	return avionics_w() + payload_load_w()

func avionics_size_class() -> String:
	var d_in := float(propeller["specs"]["diameter_inches"])
	return "small" if d_in <= 3.0 else ("mid" if d_in <= 6.0 else "large")


## The non-motor load by part, W, each tagged. A part's own `specs.power_w` wins over the class default.
func avionics_breakdown() -> Dictionary:
	var table: Dictionary = AVIONICS_W[avionics_size_class()]
	var out := {}
	if not absent.has("flight_controller"):
		out["fc"] = {"w": float(fc.get("specs", {}).get("power_w", table["fc"])), "tag": "estimated"}
	# Every EXTRA instance draws like the primary (keys "gps#2" ...): one more of a part is one more draw.
	for cat in ["receiver", "vtx", "camera", "gps"]:
		var extras: Array = extra_components.get(cat, [])
		for j in extras.size():
			var extra_specs: Dictionary = (extras[j] as Dictionary).get("specs", {})
			out["%s#%d" % [cat, j + 2]] = {"w": float(extra_specs.get("power_w", table[cat])), "tag": "estimated"}
	for cat in ["receiver", "vtx", "camera", "gps"]:
		if not components.has(cat):
			continue
		var c: Variant = components[cat]
		if (c is String and c == "") or (c is Dictionary and c.is_empty()):
			continue
		var specs: Dictionary = c.get("specs", {}) if c is Dictionary else {}
		out[cat] = {"w": float(specs.get("power_w", table[cat])), "tag": "estimated"}
	return out


func avionics_w() -> float:
	var total := 0.0
	for k in avionics_breakdown():
		total += float(avionics_breakdown()[k]["w"])
	return total


## ESC conduction resistance (ohm) and switching loss fraction. Estimated: Rds(on) scales inversely
## with the board's continuous rating (about 4 mohm at 35 A per channel: two FETs plus traces); the
## switching loss is a flat fraction of motor input power. `specs.r_on_ohm` / `specs.sw_loss_frac`
## on the part win. Not measured; the MQTB held-out test bounds the sum of ESC and motor error.
const ESC_R_OHM_AMP := 0.14
const ESC_SW_LOSS_FRAC := 0.015

func esc_r_ohm() -> float:
	var specs: Dictionary = esc.get("specs", {})
	if specs.has("r_on_ohm"):
		return float(specs["r_on_ohm"])
	return ESC_R_OHM_AMP / maxf(esc_continuous_a(), 5.0)


func esc_sw_loss_frac() -> float:
	return float(esc.get("specs", {}).get("sw_loss_frac", ESC_SW_LOSS_FRAC))


## Copper / stator-iron / bell split of a catalog motor's mass, ESTIMATED (outrunner class-typical):
## copper 20 %, stator iron incl. base and shaft 40 %, bell from the part's own bell_mass_fraction.
func motor_thermal_masses_g() -> Dictionary:
	var m := float(motor.get("mass_g", 30.0))
	var specs: Dictionary = motor.get("specs", {})
	return {
		"mass_g": m, "copper_g": 0.20 * m, "stator_g": 0.40 * m,
		"bell_g": float(specs.get("bell_mass_fraction", 0.4)) * m,
		"stator_d_mm": float(specs.get("stator_diameter_mm", 22.0)),
		"stator_h_mm": float(specs.get("stator_height_mm", 7.0)),
	}


## Applies the field-physics items to a core. `opts` keys (all default true unless stated):
## avionics, esc, thermal, battery; pack_temp_c (default 25), ambient_c (default: the air's).
func apply_field_physics(core: DroneCore, opts: Dictionary = {}) -> void:
	var pt := core.powertrain
	# SR1 ground effect: off unless a caller that has a ground asks for it ("ground_effect": true).
	core.ground_effect_enabled = bool(opts.get("ground_effect", false))
	core.ground_y_m = float(opts.get("ground_y_m", 0.0))
	if opts.get("avionics", true):
		pt.avionics_w = avionics_w()
	if opts.get("payload", true):
		pt.avionics_w += payload_load_w()
	if opts.get("esc", true):
		var mm := pt.motor_model
		mm.esc_r_ohm = esc_r_ohm()
		mm.esc_sw_frac = esc_sw_loss_frac()
	if opts.get("battery", true):
		pt.battery.enable_field_realism(float(opts.get("pack_temp_c", pack_temp_c)))
		pt.battery.cap_loss_per_c_cold = (1.0 - PackCold.at_zero(battery)) / PackCold.REFERENCE_C
		pt.battery.fade_fraction = clampf(pack_fade_fraction, 0.0, 0.95)
		# A pack part may publish its own delivered/rated capacity at 1C (SR1.7); it replaces the chemistry constant.
		if battery["specs"].has("delivered_1c_factor"):
			pt.battery.delivered_1c_factor = float(battery["specs"]["delivered_1c_factor"])
	if opts.get("thermal", true) and dc_motor_params(motor).size() > 0:
		var f := motor_thermal_masses_g()
		pt.set_thermal(f["mass_g"], f["copper_g"], f["stator_g"], f["bell_g"], f["stator_d_mm"],
			f["stator_h_mm"], float(opts.get("ambient_c", air.temperature_c)))


## Fore/aft side of every motor for the rotor-rotor interference: +1 rear (body +Z), -1 front, 0 within 5% of an
## arm of the centreline (in nobody's wake). The standard quad gives [+1, -1, +1, -1], the old even-index rule.
func _rear_flags() -> PackedInt32Array:
	return geometry.rear_flags(arm_m)


func build_drone_core(field_opts: Dictionary = {}) -> DroneCore:
	if not absent.is_empty():
		# REFUSED, with a reason (`cannot_fly_reasons`): a core built on zero-mass stand-ins would fly a phantom.
		push_warning("Build.build_drone_core: %s" % "; ".join(PackedStringArray(cannot_fly_reasons())))
		return null
	var prop_geo := _prop_geometry(propeller)
	# A coaxial pair is flown as ONE thruster at its plan position (the sim has four): see
	# lumped_k_t / lumped_k_q / lumped_max_amps. FrameBench and RateTune's plant read the SAME
	# three, so the gains are derived for the aircraft the sim flies. All exactly the single-motor
	# values for a quad.
	var core := DroneCore.new(mass_properties, lumped_motor_model(), arm_m, lumped_k_t(), lumped_k_q(),
		battery_model(), lumped_max_amps(), rated_rpm(), drag_coefficient,
		pole_pairs(), prop_geo.blades, prop_geo.diameter_m * 0.5, gyro(), prop_geo.pitch_m,
		air.kgm3(), blade_chord(), guard_closure, blade_twist())
	core.drag_axes = drag_axes
	# A payload hangs below everything, so an aircraft that cannot lift it must sit ON it, not sink through the
	# floor (and into the sim's crash-and-respawn). Opt-in: no payload leaves the core exactly as it was.
	core.rest_height_m = rest_height_m()
	core.ground_contact_enabled = not payload_part.is_empty()
	# The aircraft the sim flies is the aircraft the builder configured, including a spin map
	# Lothal has warned about: design §5.3 — fly it badly, do not refuse it.
	core.config = config
	core.geometry = geometry
	core.powertrain.set_motor_count(geometry.count)
	core.powertrain.observables.motors_per_thruster = motors_per_arm()
	core.powertrain.set_rear_flags(_rear_flags())
	# `rear_thrust_loss` in `field_opts` turns the SR1.5 thrust-loss form on for THIS core without touching
	# the Build, so a free-flight caller (the interactive sim) can fly it while every harness, mission and
	# golden that builds from the same Build keeps the mean power factor it was frozen with.
	if bool(field_opts.get("rear_thrust_loss", rear_thrust_loss_in_sim)):
		core.powertrain.apply_rear_thrust_loss(rotor_interference_loss if motor_count() >= 4 else 0.0)
	else:
		core.powertrain.set_interference_loss(rotor_interference_loss if motor_count() >= 4 else 0.0)
	if not field_opts.get("off", false):
		apply_field_physics(core, field_opts)
	return core

## Electrical frequency is per POLE PAIR, not per pole — a 14-pole motor turns through
## seven electrical cycles per revolution, not fourteen. Getting this wrong is a factor of
## two on the whine, which sounds like a different motor rather than like a bug.
func pole_pairs() -> float:
	return float(motor["specs"]["poles"]) * 0.5


# ---------------------------------------------------------------------------
# The five derived stats (parts.md). This feedback loop is the product.
# ---------------------------------------------------------------------------

func all_up_weight_g() -> float:
	return mass_properties.total_mass_kg * 1000.0

## The pack's own mass, as the catalogue gives it (the Design Space battery callout reads this).
func battery_mass_g() -> float:
	return float(battery["mass_g"])


## True when every required part is fitted. False -> `absent` names what is missing and the flight numbers read as
## cannot-fly (see `absent`).
func is_flyable() -> bool:
	return absent.is_empty()


## One line per absent required part, "no battery fitted: cannot fly" ...
func cannot_fly_reasons() -> Array[String]:
	var out: Array[String] = []
	for category in ABSENT_ORDER:
		if absent.has(category):
			out.append(ABSENT_TEXT[category])
	return out


## The frame's mass with any designer edit applied (`set_frame_edit` refits `frame`), as the mass
## properties use it (the Design Space frame callout reads this).
func frame_mass_g() -> float:
	return float(frame["mass_g"])


## Thrust-to-weight IN THE AIR: the peak thrust the pack can actually reach (sag and the current
## cap included, `peak_thrust`) over the weight, where `thrust_to_weight` is the bench figure at
## nominal volts. The same ratio `pack_sag` and `cannot_hover` carry as `reachable_twr`; the Design
## Space's readout mark for a current-capped build reads it from here.
func reachable_thrust_to_weight() -> float:
	return float(peak_thrust()["thrust_n"]) / weight_n()


func weight_n() -> float:
	return mass_properties.total_mass_kg * GRAVITY_MPS2

## Motors on each arm position: 2 for a coaxial pair (frame specs `motors_per_arm`), 1 for every
## other frame. Clamped to at least 1 so a malformed catalog entry cannot zero the thrust.
func motors_per_arm() -> int:
	return maxi(int(frame.get("specs", {}).get("motors_per_arm", 1)), 1)


## Every motor on the aircraft: the plan positions times the motors on each.
func motor_count() -> int:
	return geometry.count * motors_per_arm()


## Thrust of the whole aircraft in units of one motor's thrust. A quad is exactly 4.0. In a coaxial
## pair the lower rotor works in the upper rotor's wake and gives only COAXIAL_LOWER_ROTOR_THRUST of
## an isolated rotor's thrust at the same RPM. Current is NOT scaled the same way: both motors draw
## their full share (see motor_count), which is what makes coaxial inefficient.
func thrust_rotor_equivalents() -> float:
	return float(geometry.count) * (1.0 + COAXIAL_LOWER_ROTOR_THRUST * float(motors_per_arm() - 1))


## Quoted at NOMINAL pack voltage, deliberately. This is the bench figure — the same
## convention every manufacturer thrust table and every spec sheet uses, and the one
## physics.md §8 and parts.md's reference build state as the 11.7:1 oracle. Evaluating it
## at the sagged full-throttle voltage instead would read ~8.9:1 for the reference build
## and quietly move the project's own smoke-test number.
##
## Sag is not being ignored — it is fully modelled where it is actually felt, in flight
## and in hover throttle. A spec sheet number and a flying number are different things.
## Quoted at the MOTOR's current limit as well, for the same reason and by the same line of
## argument. A pack's C-rating is a property of the battery strapped on today, not of the
## airframe: swap the pack and this number would move, and the figure two builders compare would
## stop being about the aircraft. So the bench figure asks what these motors and props can make at
## this voltage, and the pack's limit binds everywhere the machine is actually flown —
## max_throttle_fraction(), and therefore peak thrust, hover, top speed and the sim's own ceiling.
##
## warnings() says out loud when the reachable thrust is far below this, which is where a
## builder finds out that the bench figure is not the flying figure. Naming the gap is worth more
## than hiding it inside a single number that then explains nothing.
func max_total_thrust_n() -> float:
	return thrust_rotor_equivalents() * PropellerModel.thrust_n(k_t, max_rpm_at_nominal())


## The RPM behind the bench figure above: KV at nominal volts, capped by what the motors' own
## current limit lets them reach. Factored out because top_speed_kmh() asks the same question at a
## non-zero airspeed, and two spellings of one RPM ceiling is one edit away from two answers.
func max_rpm_at_nominal() -> float:
	var a := _dc_args()
	if a.is_empty():
		return 0.0
	# Loaded rpm on the DC model at the bench limit, straight off nominal volts (no sag).
	return Fitting.dc_rpm_at_throttle(motor_bench_limit(), 1.0, a[0], a[1], a[2], a[3], a[4],
		float(battery["specs"]["nominal_v"]), 0.0, 1.0)

func thrust_to_weight() -> float:
	if not absent.is_empty():
		return 0.0
	return max_total_thrust_n() / weight_n()

## Steady-state total thrust at a given throttle, with the pack sagging under the current
## that throttle draws. This is deliberately NOT monotonic: on a high-resistance pack,
## past some throttle the extra current costs more voltage than the extra command buys,
## and thrust peaks and then falls. That is the Li-ion entry's whole reason to exist, and
## it is why hover is solved by bracketing rather than by iterating a fixed point — the
## fixed point diverges on exactly the packs the catalog includes to be interesting.
func thrust_at_throttle_n(throttle: float, open_circuit_v: float = AT_NOMINAL) -> float:
	return _thrust_at_throttle_capped_n(throttle, max_throttle_fraction(), open_circuit_v)


## `thrust_at_throttle_n` with the throttle ceiling passed in. peak_thrust and hover_throttle ask
## ~460 throttles per call; re-deriving the ceiling (three limit chains) each time was most of
## their cost once every motor went onto the DC law. Same answer, computed once per call.
func _thrust_at_throttle_capped_n(throttle: float, cap: float, open_circuit_v: float) -> float:
	return thrust_rotor_equivalents() * PropellerModel.thrust_n(k_t,
		_rpm_at_throttle_capped(throttle, cap, open_circuit_v))

## Steady-state RPM at a throttle command. RPM and pack sag depend on each other, but the
## loop converges quickly: more sag means less RPM means less current means less sag.
## Turns the AT_NOMINAL sentinel into a voltage. Anything non-negative is taken at face value: a
## caller that has a real pack in hand passes what that pack is actually resting at.
func resolve_open_circuit_v(open_circuit_v: float) -> float:
	if open_circuit_v < 0.0:
		return float(battery["specs"]["nominal_v"])
	return open_circuit_v


## The one motor law (owner decision 2026-11-03): EVERY motor draws current from the DC model --
## Kv, Rm, Io and the prop's torque. The legacy rated-amps law and the `specs.current_model == "dc"`
## gate that kept the 16 presets on it are retired. A motor record that carries Rm and Io (all
## presets, designer motors) uses them; one that does not (a Lab-form custom motor) gets the same
## est. values the preset table was derived from, off its stator size and KV. This is false only
## for a motor with no stator size to derive from, which the custom-motor validator already rejects.
func uses_dc_motor() -> bool:
	return not _dc_args().is_empty()


static var _motor_cfg: MotorConfigs = null


## The DC model's arguments for this build's motor and prop, in Fitting's order: kv, rm, io, io_v, k_q.
## Empty when there is no k_q or no way to know Rm and Io.
func _dc_args() -> Array:
	if k_q <= 0.0:
		return []
	var p := dc_motor_params(motor)
	if p.is_empty():
		return []
	return p + [k_q]


## A motor record's DC parameters, [kv, rm, io, io_v]: its own Rm/Io when it carries them, else the
## est. values the preset table was derived from, off its stator size and KV. Empty when there is
## nothing to derive from. Static because the k_t fit (`fit_rated_point`) needs them before any
## Build exists — ThrustValidation and MotorPlausibility fit a motor with no frame or pack.
static func dc_motor_params(m: Dictionary) -> Array:
	var sp: Dictionary = m.get("specs", {})
	var kv := float(sp.get("kv", 0.0))
	var rm := float(sp.get("rm_ohm", 0.0))
	var io := float(sp.get("io_a", 0.0))
	var io_v := float(sp.get("io_voltage_v", 0.0))
	if rm <= 0.0 or not sp.has("io_a") or io_v <= 0.0:
		if _motor_cfg == null:
			_motor_cfg = MotorConfigs.load_default()
		io_v = float(m.get("thrust_test", {}).get("voltage_v", 0.0))
		var d := _motor_cfg.derive_stator(float(sp.get("stator_diameter_mm", 0.0)),
			float(sp.get("stator_height_mm", 0.0)), kv, io_v)
		if d.is_empty():
			return []
		rm = float(d["rm_ohm"])
		io = float(d["io_a"])
	return [kv, rm, io, io_v]


## The motor's thrust coefficient on its own test prop, fitted at the LOADED rated point, plus that
## point: {k_t, k_q, rpm}. A thrust table is "this motor, this prop, this voltage, flat out": the
## datasheet thrust happens at the rpm the motor actually reaches under that prop's torque, not at
## the no-load Kv x V. Fitting at Kv x V (the pre-2026-11-03 fit) put full-throttle thrust at
## 0.67-0.79x the datasheet once the DC model solved the real, lower rpm (MOTOR_REBASELINE.md).
##
## Solved jointly with the prop torque: k_q is the fixed aero multiple of k_t, so each k_t moves
## the load, which moves the loaded rpm, which moves k_t. Fixed-point iteration on
## k_t = T / omega_loaded(k_q(k_t))^2; it settles in a handful of steps because the torque at the
## fitted point is k_q w^2 = (k_q/k_t) T, independent of w. No sag: the spec-sheet form, like
## `motor_rated_draw_a`. A motor with no DC parameters keeps the no-load fit.
##
## MEMOISED: `_recompute` and every `spin_up()` (so every `motor_model()`) ask for it, and each solve is
## up to 100 operating-point bisections. Uncached it pushed the full suite past its 1200 s watchdog.
## The key is every input the solve reads, so an edited motor (the designer) gets a fresh fit.
static var _rated_fit_cache: Dictionary = {}

static func fit_rated_point(m: Dictionary, test_prop: Dictionary) -> Dictionary:
	var sp: Dictionary = m.get("specs", {})
	var key := "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s" % [sp.get("kv"), sp.get("rm_ohm"), sp.get("io_a"),
		sp.get("io_voltage_v"), sp.get("stator_diameter_mm"), sp.get("stator_height_mm"),
		sp.get("max_thrust_g"), m.get("thrust_test", {}).get("voltage_v"),
		test_prop.get("part_id", test_prop.get("specs", {}).get("diameter_inches")), m.has("specs")]
	if _rated_fit_cache.has(key):
		return (_rated_fit_cache[key] as Dictionary).duplicate()
	var fit := _fit_rated_point_uncached(m, test_prop)
	_rated_fit_cache[key] = fit
	return fit.duplicate()


static func _fit_rated_point_uncached(m: Dictionary, test_prop: Dictionary) -> Dictionary:
	# k_t AND k_q come from the same blade-element integral on the test prop (2026-11-04), so they
	# are consistent: hover figure of merit is an output of the prop, not of a datasheet table.
	# The datasheet `max_thrust_g` / `thrust_test` stay as a REFERENCE (thrust_validation reports
	# the gap); they no longer set k_t. `rpm` is the loaded DC operating point flat out at the
	# test voltage on that prop.
	var v := float(m["thrust_test"]["voltage_v"])
	var kv := float(m["specs"]["kv"])
	var doc := PropellerDocument.from_catalog_prop(test_prop)
	var kt := doc.static_k_t()
	var q_over_t := doc.torque_to_thrust_m()
	var kq := PropellerModel.fit_k_q(kt, q_over_t)
	var rpm := kv * v
	var p := dc_motor_params(m)
	if not p.is_empty() and kt > 0.0:
		var r := float(MotorModel.operating_point(v, p[0], p[1], p[2], p[3], kq)["rpm"])
		if r > 0.0:
			rpm = r
	return {"k_t": kt, "k_q": kq, "rpm": rpm}


## What the DATASHEET thrust figure alone would imply, kept as a REFERENCE (2026-11-04). It never
## drives k_t: `fit_rated_point` takes k_t and k_q from the test prop's blade-element integral.
## This is the old fit (k_t = datasheet thrust / w^2 at the loaded rated rpm, solved with k_q tied
## to that k_t) and exists so the typed figure can be compared with the model's own and shown
## beside it: {k_t, rpm, thrust_g} are the datasheet's; `model_thrust_g` is what the model makes
## the same prop and motor produce flat out at the test voltage.
static func datasheet_reference(m: Dictionary, test_prop: Dictionary) -> Dictionary:
	var thrust_g := float(m.get("specs", {}).get("max_thrust_g", 0.0))
	var v := float(m.get("thrust_test", {}).get("voltage_v", 0.0))
	var kv := float(m.get("specs", {}).get("kv", 0.0))
	var model := fit_rated_point(m, test_prop)
	var model_g := PropellerModel.thrust_n(float(model["k_t"]), float(model["rpm"])) / GRAVITY_MPS2 * 1000.0
	var out := {"k_t": 0.0, "rpm": 0.0, "thrust_g": thrust_g, "model_thrust_g": model_g}
	if thrust_g <= 0.0 or v <= 0.0 or kv <= 0.0:
		return out
	var q_over_t := PropellerDocument.from_catalog_prop(test_prop).torque_to_thrust_m()
	var rpm := kv * v
	var kt := PropellerModel.fit_k_t(thrust_g, rpm)
	var p := dc_motor_params(m)
	if not p.is_empty():
		for _i in 100:
			var r := float(MotorModel.operating_point(v, p[0], p[1], p[2], p[3],
				PropellerModel.fit_k_q(kt, q_over_t))["rpm"])
			if r <= 0.0:
				break
			var next_kt := PropellerModel.fit_k_t(thrust_g, r)
			rpm = r
			var done := absf(next_kt - kt) <= 1e-10 * next_kt
			kt = next_kt
			if done:
				break
	out["k_t"] = kt
	out["rpm"] = rpm
	return out


## The rpm at the build's own throttle ceiling, at the nominal pack: the scale of the flying HUD's throttle bar
## for a motor with no DC figures. Solved once and kept until the build recomputes (same lifetime as the throttle limits it comes from).
func throttle_ceiling_rpm() -> float:
	if _ceiling_rpm_cache < 0.0:
		_ceiling_rpm_cache = rpm_at_throttle(max_throttle_fraction())
	return _ceiling_rpm_cache


## The throttle that holds one motor at `rpm` on a supply already sagged to `supply_v`: `rpm_at_throttle` backwards
## (back-EMF plus the winding's drop, over the supply). The flying HUD asks every tick.
func duty_at_rpm(rpm: float, supply_v: float) -> float:
	if rpm <= 0.0 or supply_v <= 0.0:
		return 0.0
	var a := _dc_args()
	if a.is_empty():
		return rpm / maxf(throttle_ceiling_rpm(), 1.0)
	return (rpm / float(a[0]) + Fitting.dc_current_at_rpm(rpm, a[0], a[2], a[3], a[4]) * float(a[1])) / supply_v


func rpm_at_throttle(throttle: float, open_circuit_v: float = AT_NOMINAL) -> float:
	return _rpm_at_throttle_capped(throttle, max_throttle_fraction(), open_circuit_v)


## One steady operating point at a throttle with NO ceiling applied, on a pack resting at
## `open_circuit_v`: what the Motor Designer's bench sweeps, so it can show a motor past its own
## rating instead of a flat line at the limit. Same DC law and the same pack solve as
## `rpm_at_throttle` and `hover_current_a` (cap 1.0), nothing new in the physics. Returns rpm,
## thrust_n (all rotors), pack_current_a (all motors) and winding_current_a (one motor).
func uncapped_point(throttle: float, open_circuit_v: float = AT_NOMINAL) -> Dictionary:
	var a := _dc_args()
	if a.is_empty():
		return {}
	var t := clampf(throttle, 0.0, 1.0)
	var v := resolve_open_circuit_v(open_circuit_v)
	var rpm := _rpm_at_throttle_capped(t, 1.0, v)
	var pack_a := 0.0
	if t > 0.0:
		pack_a = Fitting.dc_pack_draw_a(t, a[0], a[1], a[2], a[3], a[4], v,
			pack_r_ohm(), float(motor_count()))
	return {"rpm": rpm, "pack_current_a": pack_a,
		"thrust_n": thrust_rotor_equivalents() * PropellerModel.thrust_n(k_t, rpm),
		"winding_current_a": Fitting.dc_current_at_rpm(rpm, a[0], a[2], a[3], a[4])}


func _rpm_at_throttle_capped(throttle: float, cap: float, open_circuit_v: float) -> float:
	var a := _dc_args()
	if a.is_empty():
		return 0.0
	return Fitting.dc_rpm_at_throttle(throttle, cap, a[0], a[1], a[2], a[3],
		a[4], resolve_open_circuit_v(open_circuit_v),
		pack_r_ohm(), float(motor_count()))

## PACK current drawn by one motor at a given RPM on a supply of `supply_v` volts (default: the
## pack's nominal) — see DroneCore.current_at_rpm, which this must agree with exactly at the same
## supply voltage, or the HUD's numbers and the flight model's numbers diverge. Pack-side, not the
## winding current: the ESC's duty (rpm/Kv + I*Rm over the supply) scales one into the other.
func current_at_rpm(rpm: float, supply_v: float = AT_NOMINAL) -> float:
	var a := _dc_args()
	if a.is_empty():
		return 0.0
	return Fitting.dc_pack_current_at_rpm(rpm, resolve_open_circuit_v(supply_v), a[0], a[1], a[2],
		a[3], a[4])


## The current in ONE motor's winding at a given RPM: Io(rpm) + prop torque / Kt. What the motor's
## copper and its rated amps are about; the pack sees this times the ESC duty (`current_at_rpm`).
func winding_current_at_rpm(rpm: float) -> float:
	var a := _dc_args()
	if a.is_empty():
		return 0.0
	return Fitting.dc_current_at_rpm(rpm, a[0], a[2], a[3], a[4])

## The RPM at which this motor draws its rated amps with the prop actually fitted: KV times
## the pack voltage the manufacturer's amp figure was measured at.
func rated_rpm() -> float:
	return Fitting.rated_rpm(float(motor["specs"]["kv"]), float(motor["thrust_test"]["voltage_v"]))

## Throttle at which sagged thrust peaks, and that peak. Everything above this throttle is
## the pack losing the argument with the motors.
func peak_thrust(open_circuit_v: float = AT_NOMINAL) -> Dictionary:
	if not absent.is_empty():
		return {"throttle": 0.0, "thrust_n": 0.0}
	var cap := max_throttle_fraction()
	# Every input of the 401 solves below, so the same question is answered once and never from another drone's figures.
	var key := [cap, resolve_open_circuit_v(open_circuit_v), pack_r_ohm(), k_t, _dc_args(), motor_count(),
		thrust_rotor_equivalents()]
	if _peaks.has(key):
		return (_peaks[key] as Dictionary).duplicate()
	var best_throttle := 0.0
	var best_thrust := 0.0
	var samples := 400
	for i in range(samples + 1):
		var t := cap * float(i) / float(samples)
		var thrust := _thrust_at_throttle_capped_n(t, cap, open_circuit_v)
		if thrust > best_thrust:
			best_thrust = thrust
			best_throttle = t
	if _peaks.size() > 500:
		_peaks.clear()
	_peaks[key] = {"throttle": best_throttle, "thrust_n": best_thrust}
	return (_peaks[key] as Dictionary).duplicate()


static var _peaks := {}

## True when the build can actually generate its own weight in thrust, sag included.
func can_hover(open_circuit_v: float = AT_NOMINAL) -> bool:
	return peak_thrust(open_circuit_v)["thrust_n"] > weight_n()

## Steady-state hover throttle AT THE NOMINAL VOLTAGE DATUM by default (physics.md §5) — the
## project's 29% oracle, and the figure the stats panel quotes. Pass a resting voltage, or use
## hover_throttle_for(), to ask what a pack in a particular state of charge actually needs.
##
## Bisected on the rising branch of thrust_at_throttle_n,
## so it is the LOWER of the two throttles that produce hover thrust — the stable one.
## Returns the peak-thrust throttle for a build that cannot hold itself up, which reads as
## "flat out and still sinking" rather than as a number that was quietly clamped.
func hover_throttle(open_circuit_v: float = AT_NOMINAL) -> float:
	var peak := peak_thrust(open_circuit_v)
	var target_n := weight_n()
	if peak["thrust_n"] <= target_n:
		return peak["throttle"]

	var low := 0.0
	var high: float = peak["throttle"]
	var cap := max_throttle_fraction()
	for _i in 60:
		var mid := (low + high) * 0.5
		if _thrust_at_throttle_capped_n(mid, cap, open_circuit_v) < target_n:
			low = mid
		else:
			high = mid
	return high

## This board's mass, or the budgeted share if a selection reached here without one.
## The sensor this aircraft flies, from the fitted board. The ONE answer to "what gyro is on
## this build" — the details panel and the flying aircraft read the same call, so they cannot
## come to describe different sensors.
## The six part ids that make this build, joined — a stable name for THIS combination of parts.
##
## Used to key the builder's saved PID tunes, and it is all six rather than the frame alone because
## the plant a tune is derived against is the whole aircraft: a 5" freestyle with 2807s on it is a
## different thing to fly than the same frame with 2207s, and a tune that followed one to the other
## would recreate the bug RateTune exists to fix. The ids rather than an index or a hash, so the
## saved file stays readable and a part that is renamed in the catalog fails to match instead of
## silently matching something else.
func fingerprint() -> String:
	var ids: Array[String] = []
	for part in [frame, motor, propeller, battery, esc, fc]:
		ids.append(String(part.get("part_id", "?")))
	return "/".join(ids)


## The fitted board's sensor, ON THIS AIRFRAME. Two different aircraft carrying the same board get
## the same sensor and a different shake, which is the point: the noise a gyro reads stopped being
## a property of the board when frame resonance arrived, and became a property of the board plus
## the thing it is bolted to.
func gyro() -> Gyro:
	var g := Gyro.from_part(fc)
	g.vibration = VibrationModel.for_build(self)
	return g


## This board's mass, or the budgeted share if a selection reached here without one.
func fc_mass_g() -> float:
	return float(fc.get("mass_g", FC_BUDGET_MASS_G))


func fc_mount_pattern() -> String:
	return str(fc.get("mounting", {}).get("pattern", STACK_MOUNT_PATTERN))


func esc_mass_g() -> float:
	return float(esc.get("mass_g", ESC_BUDGET_MASS_G))


func esc_mount_pattern() -> String:
	return str(esc.get("mounting", {}).get("pattern", STACK_MOUNT_PATTERN))


## What the ESC will pass in TOTAL: its per-channel continuous rating times its channel count.
##
## Reading a "45A 4-in-1" as 45 A for the whole aircraft is the mistake this function exists to
## make impossible — it is four 45 A channels, so 180 A, and the other reading would make every
## board in the catalog the binding constraint on every build. Burst is carried in the catalog and
## deliberately not used: applying a burst rating as though it were continuous is just a larger
## continuous rating wearing a misleading name, and doing it properly needs a thermal state.
func esc_max_amps() -> float:
	var specs: Dictionary = esc.get("specs", {})
	return float(specs.get("continuous_a", 0.0)) * float(specs.get("channels", 4.0))


func esc_throttle_limit() -> float:
	return supply_limit_for(esc_max_amps())


## The board's continuous rating for ONE CHANNEL, which is the number printed on the product and
## the number the hardware actually enforces. esc_max_amps() above is this times the channel count;
## the two are a factor of four apart on every board in the catalog, and confusing them in either
## direction is the single most expensive mistake available here.
func esc_continuous_a() -> float:
	return float(esc.get("specs", {}).get("continuous_a", 0.0))


func esc_channels() -> int:
	return int(esc.get("specs", {}).get("channels", 4))


## The board's BURST rating per channel, carried and deliberately not used as a limit anywhere.
## Exposed only so a readout can show it while saying it is not modelled — a builder comparing two
## boards compares both numbers, and leaving it off the screen entirely would be its own kind of
## dishonesty. Modelling it properly needs a thermal state (how long the burst has lasted, how hot
## the board already was); applied as though it were continuous it is simply a larger continuous
## rating wearing a misleading name.
func esc_burst_a() -> float:
	return float(esc.get("specs", {}).get("burst_a", 0.0))


## What ONE motor pulls at the highest throttle the MOTORS themselves can reach — the demand one
## channel of the board has to pass.
##
## Quoted at motor_bench_limit() and NOT at max_throttle_fraction(), which is the whole trick.
## max_throttle_fraction() is already clamped by the ESC, so asking what the motors draw there
## would ask what they draw once the board has stopped them — and every board in the catalog would
## report exactly enough headroom for itself. A bench that cannot fail is not a bench.
##
## The pack is left out for a different reason: a weak pack would make a weak board look adequate,
## and the moment you fit a better battery the board is the thing that lets the smoke out. What the
## pack does to this build is reported by name through limiting_component(), which is where a
## builder finds out that the money is better spent there.
##
## Equal to the motor's rated max_amps whenever the fitted prop is heavy enough to reach that
## rating (DC model, at the thrust-test voltage), and less on a prop too small to load the motor that far — which is why this bench, like
## the thrust stand, is testing a PAIRING and not a board against a datasheet.
func motor_demand_per_channel_a() -> float:
	var ceiling := motor_bench_limit()
	var a := _dc_args()
	if a.is_empty():
		return 0.0
	return Fitting.dc_pack_draw_a(ceiling, a[0], a[1], a[2], a[3], a[4],
		float(motor["thrust_test"]["voltage_v"]), 0.0, 1.0)


## Continuous amps available on one channel, less what one motor will ask of it. Negative means the
## board is undersized for these motors and would be the thing that fails.
func esc_channel_headroom_a() -> float:
	# Both sides PER CHANNEL. Putting esc_max_amps() on the left — the board's total against one
	# motor's draw — is the reading escs.json's schema warns about, and it reports 208 A of headroom
	# where there are 28: every board in the catalog looks ample, which is a failure that resembles
	# a working feature.
	return esc_continuous_a() - motor_demand_per_channel_a()


func esc_has_channel_headroom() -> bool:
	return esc_channel_headroom_a() >= 0.0


## Total pack current at a throttle command, via the RPM that throttle actually reaches.
##
## The PACK's current: the same series solve `rpm_at_throttle` makes (winding current times the ESC
## duty, summed over the motors, with the pack sagging under it), at the throttle clamped to the ceiling.
func hover_current_a(throttle: float, open_circuit_v: float = AT_NOMINAL) -> float:
	var a := _dc_args()
	if a.is_empty():
		return 0.0
	return Fitting.dc_pack_draw_a(clampf(throttle, 0.0, max_throttle_fraction()), a[0], a[1], a[2],
		a[3], a[4], resolve_open_circuit_v(open_circuit_v),
		pack_r_ohm(), float(motor_count()))


## The hover throttle for a pack in the state it is ACTUALLY in, rather than at the nominal datum.
##
## This is what the field flies. scenes/main.gd rests the throttle stick here, so centring the
## stick hovers whatever pack came out of the bag — a fresh one, which rests above nominal and
## needs LESS than the quoted 29%, or a half-used one, which needs a little more. Solved once at
## spawn and then left alone: the pack keeps draining while you fly, and the aircraft settling
## slowly downward over four minutes is the consequence pack choice exists to teach, not a bug to
## servo out. What was a bug was the aircraft dropping out of the sky at half pack, which was the
## discharge datum and is fixed in BatteryModel.
##
## Deliberately NOT what the stats panel shows. That number is quoted at nominal voltage, it is
## the one two builders can compare, and it does not move.
func hover_throttle_for(pack: BatteryModel) -> float:
	return hover_throttle(pack.resting_voltage_v())


## Electrical power a hovering aircraft draws from THIS pack in its present state, from the same powertrain model
## the flying sim steps: the motors' pack current at the hover throttle AND the resting voltage that throttle was
## solved at (hover_current_a(thr) alone prices the current at the NOMINAL voltage, a different supply from the one
## the throttle was found on, and reads 20 percent low on a fresh pack), plus the avionics load the sim adds
## (avionics_w / V), then the terminal power V_rest*I - R*I^2 with the pack's own internal resistance.
func hover_power_w(pack: BatteryModel) -> float:
	var v := pack.resting_voltage_v()
	var i_motors := hover_current_a(hover_throttle(v), v)
	var i_total := i_motors + non_motor_load_w() / maxf(v, 1.0)
	return v * i_total - pack.internal_r_ohm * i_total * i_total

## Total pack current holding a trimmed flight at one airspeed and load factor.
##
## The aircraft leans until the horizontal component of thrust balances drag, so both the lean and
## the thrust needed fall out of the airspeed rather than being chosen: total thrust is the
## hypotenuse of the lift it must hold and the drag it must beat. The throttle that produces that
## thrust is then bisected on the RISING branch, capped at the peak-thrust throttle, for the same
## reason hover_throttle() is — on a high-resistance pack thrust is not monotonic in throttle, and
## a fixed point would diverge on exactly the packs the catalog carries to be interesting.
##
## The lean is what puts the freestream on the rotor axis, so it is also what decides how much of
## the airspeed unloads the prop and how much of it is the edgewise flow that makes the rotor
## cheaper. Both come out of the one angle; neither is a separate assumption.
func flight_current_at_a(airspeed_mps: float, load_factor: float, throttle_ceiling: float,
		open_circuit_v: float = AT_NOMINAL, side_on: bool = false, reach: Dictionary = {},
		reach_only: bool = false) -> float:
	var ratios := forward_ratios()

	var lift_n := load_factor * weight_n()
	var trim := trim_lean(airspeed_mps, lift_n, side_on)
	var lean_rad: float = trim["lean_rad"]
	# B1: the rotor works in its TIP-PATH PLANE, tilted back from the shaft by the flap angle a1. Flapping is a tilt
	# of the thrust, not a dissipation: the extra shaft lean it needs is cancelled by the disc tilting back, so the
	# axial flow the blades see (and hence the power) is V sin(lean - a1). Reading it at the shaft would charge the
	# flapping H-force as H x V of extra climb power, which is what erased the power bucket.
	var flow := RotorHForce.tpp_flow(airspeed_mps * sin(lean_rad), airspeed_mps * cos(lean_rad),
		float(trim.get("flap_tilt_rad", 0.0)))
	var v_axial := flow.x
	var v_edge := flow.y
	var target_n: float = trim["thrust_n"]

	# Loop invariants, read once: the ceilings, DC figures and pack figures do not move inside this solve, and
	# re-reading them per step (3 ceilings x 1240 steps a segment) was most of the F10 cost. Same values, same order.
	var lp := _loaded_rpm_params(open_circuit_v)
	var rotors := thrust_rotor_equivalents()
	# `reach["reached"]`: whether the thrust is there at all (FlightLegs reads it). `reach_only` stops here: it needs no
	# throttle and no current, and the 40 steps below are nearly all of this function's time.
	var top_rpm := _loaded_rpm_fast(lp, throttle_ceiling, throttle_ceiling, ratios, v_axial, v_edge)
	reach["reached"] = rotors * PropellerModel.thrust_n(k_t, top_rpm) \
		* ratios.thrust_ratio(top_rpm, v_axial, v_edge) >= target_n * (1.0 - 1.0e-9)
	if reach_only:
		return 0.0
	var low := 0.0
	var high := throttle_ceiling
	for _i in 40:
		var mid := (low + high) * 0.5
		var mid_rpm := _loaded_rpm_fast(lp, mid, throttle_ceiling, ratios, v_axial, v_edge)
		var thrust_n := rotors * PropellerModel.thrust_n(k_t, mid_rpm) \
			* ratios.thrust_ratio(mid_rpm, v_axial, v_edge)
		if thrust_n < target_n:
			low = mid
		else:
			high = mid

	# `high` is the ceiling itself when this segment is unreachable, which reads as "flat out and
	# still not holding it" — the same convention hover_throttle() uses for a build that cannot
	# hold itself up, rather than a number quietly clamped into looking achievable.
	# Pack current = duty x winding current: the duty is the throttle (clamped to the ceiling, as
	# rpm_at_throttle clamps it), the winding carries the airspeed-scaled torque.
	# F10: the motors fly the prop's torque at this airspeed (k_q x the power ratio, step_dynamic_loaded), so an unloaded
	# prop spins faster at a given throttle: the throttle, and so the ESC duty, that holds the needed rpm is LOWER than
	# the static law's. Reading the duty off the static rpm curve overstated forward-flight current by ~3.5% at 15 m/s
	# on the reference build against the settled DroneCore; Io is not scaled (the sim scales only the prop's k_q).
	var a := _dc_args()
	if a.is_empty():
		var rpm0 := rpm_at_throttle(high, open_circuit_v)
		return float(motor_count()) * clampf(high, 0.0, max_throttle_fraction()) * winding_current_at_rpm(rpm0) \
			* ratios.power_ratio(rpm0, v_axial, v_edge)
	var rpm := _loaded_rpm_fast(lp, high, throttle_ceiling, ratios, v_axial, v_edge)
	var duty := clampf(high, 0.0, max_throttle_fraction())
	return float(motor_count()) * duty * Fitting.dc_current_at_rpm(rpm, a[0], a[2], a[3],
		float(a[4]) * ratios.power_ratio(rpm, v_axial, v_edge))


## F10: the steady rpm at a throttle with the prop's torque scaled by the BEMT power ratio at this flow (the law
## DroneCore's motors fly). rpm = f(rpm) is bisected as in `_flat_out_forces`; static law when there are no DC figures.
func _loaded_rpm_at_throttle(throttle: float, ceiling: float, open_circuit_v: float, ratios: BemtRatios,
		v_axial: float, v_edge: float) -> float:
	var a := _dc_args()
	var static_rpm := rpm_at_throttle(minf(throttle, ceiling), open_circuit_v)
	if a.is_empty() or (v_axial == 0.0 and v_edge == 0.0) or static_rpm <= 0.0:
		return static_rpm
	var t := minf(throttle, ceiling)
	var v := resolve_open_circuit_v(open_circuit_v)
	var r_int := pack_r_ohm()
	var lo := static_rpm * 0.5
	var hi := static_rpm * 3.0
	for _q in 30:
		var mid := (lo + hi) * 0.5
		var f := Fitting.dc_rpm_at_throttle(t, max_throttle_fraction(), a[0], a[1], a[2], a[3],
			float(a[4]) * ratios.power_ratio(mid, v_axial, v_edge), v, r_int, float(motor_count()))
		if f > mid:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5


## `_loaded_rpm_at_throttle` with its build-constant inputs read once: [dc args, max throttle fraction, resolved volts,
## pack resistance, motor count]. Bit-identical to calling it directly.
func _loaded_rpm_params(open_circuit_v: float) -> Array:
	var a := _dc_args()
	return [a, max_throttle_fraction(), resolve_open_circuit_v(open_circuit_v),
		pack_r_ohm() if not a.is_empty() else 0.0, float(motor_count())]


func _loaded_rpm_fast(lp: Array, throttle: float, ceiling: float, ratios: BemtRatios, v_axial: float,
		v_edge: float) -> float:
	var a: Array = lp[0]
	if a.is_empty():
		return 0.0
	var mtf: float = lp[1]
	var v: float = lp[2]
	var n: float = lp[4]
	var t := minf(throttle, ceiling)
	var static_rpm := Fitting.dc_rpm_at_throttle(t, mtf, a[0], a[1], a[2], a[3], a[4], v, lp[3], n)
	if (v_axial == 0.0 and v_edge == 0.0) or static_rpm <= 0.0:
		return static_rpm
	var r_int: float = lp[3]
	var kq := float(a[4])
	var lo := static_rpm * 0.5
	var hi := static_rpm * 3.0
	for _q in 30:
		var mid := (lo + hi) * 0.5
		var f := Fitting.dc_rpm_at_throttle(t, mtf, a[0], a[1], a[2], a[3],
			kq * ratios.power_ratio(mid, v_axial, v_edge), v, r_int, n)
		if f > mid:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5


## SR1: the steady lean for level flight at one airspeed, with DIRECTIONAL drag. The body is leaned
## by `lean_rad` about its lateral axis, so the air arrives with a component along the rotor axis
## (v sin lean, which meets the TOP area) and one along the nose (v cos lean, FRONTAL area). With
## k = 0.5 rho V, ay/az the top/frontal Cd*A halves:
##   horizontal drag  D_h = k V (ay sin^2 + az cos^2)
##   vertical  drag   D_v = k V (ay - az) sin cos          (up is negative: it presses down if ay > az)
## and the thrust T balances  T sin = D_h,  T cos = W + D_v.  Fixed-point on the lean (it converges in
## a few passes: the drag terms are small beside the weight at the leans a mapper flies).
## `side_on` flies the same speed with the SIDE area in the frontal role (a crab or a beam wind).
##
## B1: the rotors' own in-plane H-force (RotorHForce, blade-element theory) enters the same balance. It acts in the
## rotor plane against the edgewise airspeed v cos(lean), so it adds h cos(lean) of horizontal drag and h sin(lean) of
## lift, and it depends on the thrust through the rpm and the inflow, so it rides the same fixed point. This is the
## same law DroneCore flies, which is what keeps the analytic and the flown speeds one number. CONVERGES only to about 70 degrees
## of lean; past that the fixed point oscillates, so top speed has its own solve (`top_speed_point`).
func trim_lean(airspeed_mps: float, lift_n: float, side_on: bool = false) -> Dictionary:
	var az := drag_axes.x if side_on else drag_axes.z
	var ay := drag_axes.y
	var v2 := airspeed_mps * airspeed_mps
	var lean := atan2(az * v2, lift_n)
	var thrust := lift_n
	var h := 0.0
	var a1 := 0.0
	for _i in 60:
		var s := sin(lean)
		var c := cos(lean)
		var hf := rotor_h_and_flap(airspeed_mps, lean, thrust)
		h = hf.x
		a1 = hf.y
		var d_h := v2 * (ay * s * s + az * c * c) + h * c
		var d_v := v2 * (ay - az) * s * c - h * s
		var next := atan2(d_h, maxf(lift_n + d_v, 1e-6))
		var next_t := sqrt(d_h * d_h + (lift_n + d_v) * (lift_n + d_v))
		if absf(next - lean) < 1e-9 and absf(next_t - thrust) < 1e-7:
			lean = next
			thrust = next_t
			break
		lean = next
		thrust = next_t
	var s2 := sin(lean)
	var c2 := cos(lean)
	var d_h2 := v2 * (ay * s2 * s2 + az * c2 * c2) + h * c2
	var d_v2 := v2 * (ay - az) * s2 * c2 - h * s2
	return {"lean_rad": lean, "thrust_n": sqrt(d_h2 * d_h2 + (lift_n + d_v2) * (lift_n + d_v2)), "drag_h_n": d_h2,
		"rotor_h_n": h, "flap_tilt_rad": a1}


## B1: (P, I) of RotorHForce for the fitted blade at this build's air density. Same inputs as the core gets.
func rotor_h_coeffs() -> Vector2:
	var g := _prop_geometry(propeller)
	return RotorHForce.coefficients(g.blades, g.diameter_m * 0.5, g.pitch_m, blade_chord(), blade_twist(), air.kgm3())


## B1: the whole aircraft's rotor H-force (N, in the rotor plane) in level flight at `airspeed_mps` and `lean_rad`
## making `thrust_n` in total: each rotor equivalent at its share of the thrust, at the rpm that makes that share at
## this flow (the BEMT ratio surface), with Glauert inflow. Zero when still.
func rotor_h_force_n(airspeed_mps: float, lean_rad: float, thrust_n: float) -> float:
	return rotor_h_and_flap(airspeed_mps, lean_rad, thrust_n).x


## B1: (H in N, flap tilt a1 in rad) for the whole aircraft. The rotor's flow is read in its TIP-PATH PLANE, which
## the flapping tilts back from the shaft by a1 (see `tpp_flow`), and a1 itself depends on that flow's rpm, so three
## passes settle it (the change after the second is under 0.1 percent). DroneCore does the same with the previous
## tick's a1, so the analytic and flown numbers stay one law.
func rotor_h_and_flap(airspeed_mps: float, lean_rad: float, thrust_n: float) -> Vector2:
	if airspeed_mps <= 0.0 or thrust_n <= 0.0:
		return Vector2.ZERO
	if _h_coeffs_cache.is_empty():
		_h_coeffs_cache = [rotor_h_coeffs()]
	var coeffs: Vector2 = _h_coeffs_cache[0]
	if coeffs == Vector2.ZERO:
		return Vector2.ZERO
	var n := thrust_rotor_equivalents()
	var per := thrust_n / n
	var n_h := h_rotor_count()
	var v_ax := airspeed_mps * sin(lean_rad)
	var v_e := airspeed_mps * cos(lean_rad)
	var g := _prop_geometry(propeller)
	var r: float = g.diameter_m * 0.5
	var th75 := RotorHForce.theta_75(r, g.pitch_m, blade_twist())
	var a1 := 0.0
	var h := 0.0
	for _p in 3:
		var flow := RotorHForce.tpp_flow(v_ax, v_e, a1)
		var rpm := rpm_for_rotor_thrust(per, flow.x, flow.y)
		var inflow := RotorHForce.inflow_mps(per, v_ax, v_e, air.kgm3(), r)
		var omega := rpm * TAU / 60.0
		var flap := RotorHForce.flap_per_mps(per, omega, r, inflow, v_e, th75)
		a1 = flap * v_e / per
		h = n_h * (RotorHForce.per_mps(coeffs, omega, inflow) + flap) * v_e
	return Vector2(h, a1)


## F10: how many rotors carry an in-plane H-force: EVERY rotor, the lower of a coaxial pair included. Its thrust is
## cut by the upper's wake (COAXIAL_LOWER_ROTOR_THRUST) but its blades' profile drag is not; until F10 a pair was charged
## the thrust-equivalent 1.75 rotors here and ONE rotor in the sim. Each rotor's H is read at one rotor's thrust (ESTIMATED:
## the lower's own, smaller thrust and its wake-fed inflow are not modelled separately).
func h_rotor_count() -> float:
	return float(geometry.count * motors_per_arm())


## B1: the rpm at which one rotor makes `thrust_n` at this axial/edgewise airspeed (static k_t x the BEMT ratio).
func rpm_for_rotor_thrust(thrust_n: float, v_axial: float, v_edge: float) -> float:
	var t1 := PropellerModel.thrust_n(k_t, 1000.0)
	if t1 <= 0.0 or thrust_n <= 0.0:
		return 0.0
	var ratios := forward_ratios()
	# Bisection, not a fixed point: at speed the ratio is ZERO at the static rpm (the blade is fully unloaded), and a
	# fixed point stopped there, under-reading the rpm by ~40 percent at 108 km/h. Thrust rises with rpm at a given flow.
	var low := 1000.0 * sqrt(thrust_n / t1)
	var high := low
	for _i in 30:
		if PropellerModel.thrust_n(k_t, high) * ratios.thrust_ratio(high, v_axial, v_edge) >= thrust_n:
			break
		low = high
		high *= 1.25
	# And DOWNWARD: in edgewise flow at a low axial inflow the ratio exceeds 1 (translational lift), so the rpm that makes
	# the thrust is BELOW the static one. Without this bracket the bisection returned the static rpm there (9 percent
	# high at 15 m/s on the reference build, which under-read the flap tilt a1 ~ 1/(Omega R)).
	for _i in 30:
		if PropellerModel.thrust_n(k_t, low) * ratios.thrust_ratio(low, v_axial, v_edge) < thrust_n:
			break
		high = low
		low *= 0.8
	for _i in 40:
		var mid := 0.5 * (low + high)
		if PropellerModel.thrust_n(k_t, mid) * ratios.thrust_ratio(mid, v_axial, v_edge) < thrust_n:
			low = mid
		else:
			high = mid
	return high


## The current a pack actually sees over a flight: the model's answer at each row of
## FREESTYLE_FLIGHT_PROFILE, weighted by how much of the time is spent there.
##
## `wind_mps` is a HEADWIND term added to every segment's own airspeed (F8, design §4.3): the
## mission profile already states each leg as a speed over the ground, so a headwind is simply more
## airspeed at the same leg — the honest conservative reading, and no new physics.
##
## Defaults to `WIND_FROM_FIELD`, i.e. this Build's own `field_wind_mps` — which is 0.0 on a Build
## nobody has handed a conditions set, so every caller written before F8 still gets exactly the
## calm figure it always did (check 1 pins that against the pre-F8 literal), while a caller that
## forgets the argument on a Build that IS in weather gets that weather rather than silently
## quoting calm. See `field_wind_mps`.
func average_flight_current_a(open_circuit_v: float = AT_NOMINAL,
		wind_mps: float = WIND_FROM_FIELD) -> float:
	var leg_wind := field_wind_mps if wind_mps < 0.0 else wind_mps
	# Legs the pack cannot fly still count, at the current their thrust needs (FlightLegs).
	return FlightLegs.average_a(self, open_circuit_v, leg_wind)


## What the drone really draws over the same legs: a leg out of reach counts at what the pack, ESC and motors give.
## The wires carry this; flight time uses `average_flight_current_a`.
func flown_flight_current_a(open_circuit_v: float = AT_NOMINAL, wind_mps: float = WIND_FROM_FIELD) -> float:
	return FlightLegs.average_a(self, open_circuit_v, field_wind_mps if wind_mps < 0.0 else wind_mps, "flown")


## Zero for a build that cannot hover — there is no flight to put a time on.
##
## `wind_mps` reaches `average_flight_current_a` unchanged (F8) — a headwind on every leg of the
## mission profile, at the nominal voltage the stats panel always quotes at. Defaults to
## `WIND_FROM_FIELD` (this Build's own `field_wind_mps`, 0.0 unless somebody set it), which is
## bit-identical calm-day behaviour for every pre-F8 caller (check 1).
## `weakest_cell` false: as if every cell were alike (the Cells tab's own comparison).
func flight_time_min(wind_mps: float = WIND_FROM_FIELD, weakest_cell := true) -> float:
	if not can_hover():
		return 0.0
	var average_current_a := average_flight_current_a(AT_NOMINAL, wind_mps)
	if average_current_a <= 0.0:
		return 0.0
	var usable_mah: float = float(battery["specs"]["mah"]) * USABLE_CAPACITY_FRACTION \
		* PackCold.capacity_factor(battery, pack_temp_c)
	return (usable_mah / (average_current_a * 1000.0)) * 60.0 * (PackCells.flight_share(self) if weakest_cell else 1.0)


## A hover held against a headwind — the same claim `flight_current_at_a` already answers for any
## trimmed flight, at `load_factor = 1.0` (level) and the build's own peak-thrust ceiling. NOT a
## second solve: a hover in a 25 km/h headwind IS a trimmed flight at 6.9 m/s, so this calls the
## one function that already knows how to trim a lean against an airspeed (F8, design §4.3/§5.3).
##
## RULING 57 — MEASURED, NOT ASSUMED: at this build's trimmed hold-station, current at low-to-
## moderate headwinds (measured 3 and 7 m/s) sits BELOW the calm figure — translational lift cuts
## the thrust a hover needs faster than the lean adds drag, until well past the power curve's
## minimum. It rises above the calm figure only once the headwind is large enough (measured
## between 7 and 12 m/s for the reference build) that the extra drag has overtaken the lift
## saved. Callers of this function must not assume monotonicity; `tests/test_wind_numbers.gd`
## pins the measured (non-monotonic) shape rather than asserting the tidier, false one.
##
## NO PANEL ROW QUOTES THIS TODAY, and that is not an oversight (F8 fix round 1, review finding 7).
## Design §4.3 names exactly two conditional Lab numbers — flight time and flight current — and
## both are mission-profile averages, not a hold-station figure; this function is the profile's
## own building block and the interface the F8 brief asked for. It is called by
## `tests/test_wind_numbers.gd` and by whatever room next wants to quote a hover in weather.
func hover_current_in_wind_a(wind_mps: float, open_circuit_v: float = AT_NOMINAL) -> float:
	var ceiling: float = peak_thrust(open_circuit_v)["throttle"]
	return flight_current_at_a(wind_mps, 1.0, ceiling, open_circuit_v)

## How much flying is LEFT in a pack in the state it is actually in, in minutes.
##
## The same convention as flight_time_min() — average current is the model's own answer over
## FREESTYLE_FLIGHT_PROFILE, and only USABLE_CAPACITY_FRACTION of the pack is flown — so the
## HUD's countdown and the stats panel's estimate are the same claim about the same aircraft, and
## a pilot who reads 4.1 minutes in the garage and 4.1 minutes at spawn is not being told two
## different things by two different formulas.
##
## THAT PROMISE IS WHY THIS IS WIND-AWARE (F8 fix round 1, review finding 5). `average_flight_current_a`
## below is called with no wind argument, which since F8's fix round means "this Build's own
## `field_wind_mps`" — the same field the stats panel's now-labelled estimate is quoted in, set on
## the flying Build by `main.gd` from the same selected conditions Sim's `Wind` is built from. Left
## as it was, the garage would have said 3.2 min under the selected conditions while the HUD counted
## down from the calm 4.6, which is exactly the two-formulas-one-aircraft split this docstring
## promises does not happen.
##
## What differs is only the capacity remaining, and the voltage it is solved at: a half-empty pack
## rests lower, so the hover it has to hold costs a little more current. Zero for a build that
## cannot hover, and zero once the usable capacity is gone — the pack is not flat, it is past the
## reserve you would have landed on.
func remaining_flight_time_min(pack: BatteryModel) -> float:
	var rest_v := pack.resting_voltage_v()
	if not can_hover(rest_v):
		return 0.0
	var average_current_a := average_flight_current_a(rest_v)
	if average_current_a <= 0.0:
		return 0.0
	var usable_mah := pack.capacity_mah * USABLE_CAPACITY_FRACTION * PackCold.capacity_factor(battery, pack_temp_c) \
		- pack.used_mah
	if usable_mah <= 0.0:
		return 0.0
	return (usable_mah / (average_current_a * 1000.0)) * 60.0


## The calibration's own speed: the fastest level flight at a lean of DRAG_CAL_LEAN_DEG or less. What
## REFERENCE_DRAG_AREA_M2 is fitted to (108.2 km/h on the reference 5"), and a brisk cruise the mission planner and the
## prop-unloading check lean on. NOT the top speed: see `top_speed_kmh`.
func drag_cal_speed_kmh() -> float:
	if not absent.is_empty():
		return 0.0
	var weight := weight_n()
	var max_rpm := max_rpm_at_nominal()
	var ratios := forward_ratios()

	# An upper bound: the horizontal drag at any lean is at least the smaller of the top and frontal Cd*A terms.
	var high := sqrt(weight * tan(DRAG_CAL_LEAN_RAD) / maxf(minf(drag_coefficient, minf(drag_axes.y, drag_axes.z)), 1e-9))
	var low := 0.0
	for _i in 40:
		var mid := (low + high) * 0.5
		var trim := trim_lean(mid, weight)
		var lean: float = trim["lean_rad"]
		var available_n := thrust_rotor_equivalents() * PropellerModel.thrust_n(k_t, max_rpm) \
			* ratios.thrust_ratio(max_rpm, mid * sin(lean), mid * cos(lean))
		if lean <= DRAG_CAL_LEAN_RAD and float(trim["thrust_n"]) <= available_n:
			low = mid
		else:
			high = mid
	return low * 3.6


## Top speed: the fastest LEVEL flight at full throttle, the lean free. Full throttle is the reachable rpm (the motor, pack
## and ESC current limits) on a pack resting at NOMINAL volts and sagging under its load.
func top_speed_kmh() -> float:
	return float(top_speed_point()["speed_mps"]) * 3.6


## The flight `top_speed_kmh` quotes: {speed_mps, lean_rad, rpm, thrust_ratio}; thrust_ratio is the share of their static
## thrust the props still make there. All zero for a build that cannot fly level.
##
## At each speed full throttle holds height at one lean; the aircraft accelerates while that lean leaves forward force over,
## and top speed is where it stops. `rpm` is for a caller that knows the flown rpm (a test against the sim).
func top_speed_point(rpm: float = -1.0) -> Dictionary:
	var none := {"speed_mps": 0.0, "lean_rad": 0.0, "rpm": 0.0, "thrust_ratio": 0.0}
	if not absent.is_empty():
		return none
	var pinned := rpm >= 0.0
	if rpm < 0.0:
		var peak := peak_thrust()
		if float(peak["thrust_n"]) <= weight_n():
			return none   # it cannot hover, so it never gets to a speed
		rpm = rpm_at_throttle(peak["throttle"])
	if rpm <= 0.0:
		return none
	var key := [rpm, pinned, weight_n(), drag_axes, k_t, air.kgm3()]
	if not _top_speed_cache.is_empty() and _top_speed_cache[0] == key:
		return _top_speed_cache[1].duplicate()
	var ctx := top_speed_context(rpm, pinned)
	# Up in steps to the first speed that cannot be held, then bisected: past it the balance may cross again.
	var low := 0.0
	var high := 0.0
	while high < TOP_SPEED_SEARCH_MPS:
		high += 4.0
		if not _accelerates_at(high, ctx):
			break
		low = high
	for _i in 30:
		var mid := (low + high) * 0.5
		if _accelerates_at(mid, ctx):
			low = mid
		else:
			high = mid
	if low <= 1e-6:
		return none
	var lean := _level_lean(low, ctx)
	var at := _flat_out_forces(low, lean, ctx)
	var point := {"speed_mps": low, "lean_rad": lean, "rpm": at.w if not pinned else rpm, "thrust_ratio": at.z}
	_top_speed_cache = [key, point]
	return point.duplicate()


## `top_speed_point`'s context: `_flat_out_context` plus, unless the rpm is pinned, the motors' DC balance. Public so a
## test can read the forward force's slope in lean at the top-speed point (the mass rule in test_top_speed).
func top_speed_context(rpm: float, pinned: bool) -> Dictionary:
	var ctx := _flat_out_context(rpm)
	if not pinned and not _dc_args().is_empty():
		# The sim's own field physics (apply_field_physics): the ESC's conduction path in series with the winding, its
		# switching loss on the pack side, and the avionics drawing from the same sagging pack.
		var a := _dc_args()
		a[1] = float(a[1]) + esc_r_ohm()
		ctx["dc"] = a
		ctx["throttle"] = float(peak_thrust()["throttle"])
		ctx["cap"] = max_throttle_fraction()
		var r_int := pack_r_ohm()
		var rest := resolve_open_circuit_v(AT_NOMINAL)
		ctx["rest_v"] = rest - r_int * non_motor_load_w() / maxf(rest, 1.0)
		ctx["r_int"] = r_int * (1.0 + esc_sw_loss_frac())
		ctx["n_motors"] = float(motor_count())
	return ctx


## What `_flat_out_forces` reads that neither the speed nor the lean moves.
func _flat_out_context(rpm: float) -> Dictionary:
	var g := _prop_geometry(propeller)
	var r: float = g.diameter_m * 0.5
	if _h_coeffs_cache.is_empty():
		_h_coeffs_cache = [rotor_h_coeffs()]
	return {"rpm": rpm, "omega": rpm * TAU / 60.0, "static_n": PropellerModel.thrust_n(k_t, rpm), "coeffs": _h_coeffs_cache[0],
		"n": thrust_rotor_equivalents(), "n_h": h_rotor_count(), "r": r, "th75": RotorHForce.theta_75(r, g.pitch_m, blade_twist()), "rho": air.kgm3(),
		"weight_n": weight_n(), "ratios": forward_ratios()}


func _accelerates_at(speed_mps: float, ctx: Dictionary) -> bool:
	var lean := _level_lean(speed_mps, ctx)
	return lean >= 0.0 and _flat_out_forces(speed_mps, lean, ctx).y > 0.0


## The lean at which full throttle just holds height at this speed, or -1 when it cannot even level.
func _level_lean(speed_mps: float, ctx: Dictionary) -> float:
	if _flat_out_forces(speed_mps, 0.0, ctx).x < 0.0:
		return -1.0
	var low := 0.0
	var high := PI * 0.5
	for _i in 30:
		var mid := (low + high) * 0.5
		if _flat_out_forces(speed_mps, mid, ctx).x >= 0.0:
			low = mid
		else:
			high = mid
	return low


## Net force on the aircraft at full throttle, as (up N, forward N, the props' share of their static thrust, the rpm). The rpm
## is the motors' balance at this flight's prop load (F10), or the context's own when a caller pinned it. The laws are `trim_lean`'s (directional drag,
## rotor H-force) with the rotor read in its tip-path plane, as the sim reads it.
func _flat_out_forces(speed_mps: float, lean_rad: float, ctx: Dictionary) -> Vector4:
	var coeffs: Vector2 = ctx["coeffs"]
	var ratios: BemtRatios = ctx["ratios"]
	var n: float = ctx["n"]
	var r: float = ctx["r"]
	var th75: float = ctx["th75"]
	var s := sin(lean_rad)
	var c := cos(lean_rad)
	var v_ax := speed_mps * s
	var v_e := speed_mps * c
	var rpm: float = ctx["rpm"]
	if ctx.has("dc"):
		# F10: full throttle spins the props up as the freestream unloads them: the motor's own DC balance at the prop's
		# torque here (k_q x the BEMT power ratio), on the sagging pack, the law DroneCore's motors now fly.
		# The balance rpm = f(rpm) is bisected (f falls as rpm rises, so there is one crossing); plain iteration oscillates.
		var a: Array = ctx["dc"]
		var lo := rpm * 0.5
		var hi := rpm * 3.0
		for _q in 18:
			var mid := (lo + hi) * 0.5
			var f := Fitting.dc_rpm_at_throttle(ctx["throttle"], ctx["cap"], a[0], a[1], a[2], a[3],
				float(a[4]) * ratios.power_ratio(mid, v_ax, v_e), ctx["rest_v"], ctx["r_int"], ctx["n_motors"])
			if f > mid:
				lo = mid
			else:
				hi = mid
		rpm = (lo + hi) * 0.5
	var omega: float = rpm * TAU / 60.0
	var static_n: float = PropellerModel.thrust_n(k_t, rpm)
	var a1 := 0.0
	var h := 0.0
	var ratio := 1.0
	for _p in 4:
		var flow := RotorHForce.tpp_flow(v_ax, v_e, a1) if a1 != 0.0 else Vector2(v_ax, v_e)
		ratio = ratios.thrust_ratio(rpm, flow.x, flow.y)
		var per := static_n * ratio
		if coeffs == Vector2.ZERO or speed_mps <= 0.0:
			break
		if per <= 0.0:
			h = float(ctx["n_h"]) * RotorHForce.per_mps(coeffs, omega, v_ax) * v_e
			break
		var inflow := RotorHForce.inflow_mps(per, v_ax, v_e, ctx["rho"], r)
		var flap := RotorHForce.flap_per_mps(per, omega, r, inflow, v_e, th75)
		a1 = flap * v_e / per
		h = float(ctx["n_h"]) * (RotorHForce.per_mps(coeffs, omega, inflow) + flap) * v_e
	var thrust := n * static_n * ratio
	var v2 := speed_mps * speed_mps
	return Vector4(thrust * c + h * s - v2 * (drag_axes.y - drag_axes.z) * s * c - float(ctx["weight_n"]),
		thrust * s - h * c - v2 * (drag_axes.y * s * s + drag_axes.z * c * c), ratio, rpm)


## One line saying what the top speed assumes, for a tooltip or a client.
func top_speed_basis() -> String:
	var top := top_speed_point()
	if float(top["speed_mps"]) <= 0.0:
		return ""
	return "Level, full throttle at %.0f° lean, pack at nominal %.1f V (est.)" % [
		rad_to_deg(float(top["lean_rad"])), float(battery["specs"]["nominal_v"])]


# ---------------------------------------------------------------------------
# Compatibility: warn, never block (parts.md). "What happens if I put 7-inch props on a
# race frame" is exactly the curiosity that makes a builder sim worth using, and the sim
# answering "it barely lifts and the inertia is awful" teaches more than a greyed-out
# dropdown ever would.
# ---------------------------------------------------------------------------

const ABSENT_ORDER := ["motor", "propeller", "battery", "esc", "flight_controller"]
const ABSENT_TEXT := {
	"motor": "no motors fitted: cannot fly", "propeller": "no propellers fitted: cannot fly",
	"battery": "no battery fitted: cannot fly", "esc": "no ESC fitted: cannot fly",
	"flight_controller": "no flight controller fitted: cannot fly",
}


## What an aircraft with a required part taken off can honestly say: the absent parts (IMPOSSIBLE, like
## `cannot_hover`) and the structural checks of the parts that ARE there. Everything that reads the powertrain is
## skipped, because it would be computed on a zero-mass stand-in and describe an aircraft that does not exist.
## Hover or cruise draws more than the pack can hold (PackCanHold) and it would overheat or run low before landing with the
## usual charge left. One that lands in time is shown on the battery sheet, not warned. Full
## throttle above it is ordinary for a freestyle drone and is shown with its time on the battery sheet, not warned.
func _pack_cant_hold() -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	if not absent.is_empty() or not can_hover():
		return out
	var result := PackCanHold.fitted(self)
	if not result["ok"]:
		return out
	var over: Array = []
	for row in [["Hover", PowerFigures.hover_draw_a(self), PackCanHold.air_mps(self, "hover")],
			["Cruise", PackCanHold.cruise_a(self), PackCanHold.air_mps(self, "cruise")]]:
		var held_for := PackCanHold.hold(result, float(row[1]), float(row[2]))
		if not held_for["within"] and not held_for.get("lands", false):
			over.append(row)
	if over.is_empty():
		out = _pack_low_at_reserve()
		out.append_array(_pack_hot_in_flight())
		return out
	var worst: Array = over[over.size() - 1] if float(over[over.size() - 1][1]) >= float(over[0][1]) else over[0]
	var held := PackCanHold.hold(result, float(worst[1]), float(worst[2]))
	var what := " and ".join(PackedStringArray(over.map(func(r: Array) -> String: return String(r[0]).to_lower())))
	var steady := PackCanHold.in_air(result, float(worst[2]))
	var cooled := "%.0f m/s of air past it" % float(worst[2]) if float(worst[2]) > 0.0 else "still air"
	var words := "%s draws about %s A, more than the %s A the %s can hold in %s: %s." % [
		String(worst[0]), PowerFigures.amps_text(float(worst[1])), PowerFigures.amps_text(float(steady["amps"])),
		battery["name"], cooled, PackCanHold.time_words(result, held)]
	if String(held["by"]) == PackCanHold.PRINTED:
		words = "%s draws about %s A, more than the %s A printed on the %s." % [String(worst[0]),
			PowerFigures.amps_text(float(worst[1])), PowerFigures.amps_text(float(result["printed_a"])), battery["name"]]
	out.append(BuildWarning.limiting(&"pack_cant_hold", words,
		{"flight": what, "amps": float(worst[1]), "steady_a": float(steady["amps"]), "by": String(held["by"])}))
	return out


## The drone's own flight mix (the Power tab's chart) takes the pack to its heat limit, though neither a hover nor a cruise
## held from full would (`_pack_cant_hold` says so when one would).
func _pack_hot_in_flight() -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	var trace := PackHeat.flight(self)
	if trace.is_empty() or is_inf(float(trace["to_limit_s"])):
		return out
	var words := "In its own flight mix the %s reaches its %.0f °C limit after about %s, and peaks near %.0f °C (estimate)." % [
		battery["name"], float(trace["limit"]), BatteryCard.duration(float(trace["to_limit_s"])), float(trace["peak"])]
	out.append(BuildWarning.limiting(&"pack_hot_in_flight", words,
		{"seconds": float(trace["to_limit_s"]), "peak_c": float(trace["peak"])}))
	return out


## Take-off with a cold pack. Warns, never blocks.
func _pack_cold() -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	out.append_array(PackCells.warnings(self))
	var words := PackCold.warning_words(pack_temp_c)
	if words == "" or absent.has("battery"):
		return out
	var values := {"temp_c": pack_temp_c}
	out.append(BuildWarning.limiting(&"pack_cold", words, values) if pack_temp_c < PackCold.STRONG_BELOW_C
		else BuildWarning.characteristic(&"pack_cold", words, values))
	return out


## Hover or cruise that would take a cell under its low limit, or a drone that can no longer hover, before the usual
## landing (PackUnderLoad, an estimate). Only asked when `_pack_cant_hold` has nothing to say.
func _pack_low_at_reserve() -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	var problems := PackUnderLoad.reserve_problems(self)
	if problems.is_empty():
		return out
	var left := 100.0 * (1.0 - USABLE_CAPACITY_FRACTION)
	var worst: Dictionary = problems[problems.size() - 1]
	var words := "With %.0f%% left, %s takes the %s to about %.1f V per cell, under its %.1f V limit (estimate)." % [left,
		String(worst.get("name", "")).to_lower(), battery["name"], float(worst.get("volts", 0.0)), float(worst.get("floor_v", 0.0))]
	if worst.get("cannot", false):
		words = "With %.0f%% left the %s sags too far to hold a hover (estimate)." % [left, battery["name"]]
	out.append(BuildWarning.limiting(&"pack_low_at_reserve", words, {}))
	return out


func _absent_warnings() -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	for category in ABSENT_ORDER:
		if absent.has(category):
			out.append(BuildWarning.impossible(StringName("absent_" + category), ABSENT_TEXT[category],
				{"category": category}))
	var clear_in := FrameClearance.max_prop_inches(frame)
	if not absent.has("propeller") and float(propeller["specs"]["diameter_inches"]) > clear_in:
		out.append(BuildWarning.limiting(&"prop_clearance",
			"%s props exceed the %s's %.1f\" clearance — they would strike the frame." % [
				propeller["name"], frame["name"], clear_in],
			{"prop_inches": float(propeller["specs"]["diameter_inches"]),
				"max_prop_inches": clear_in}))
	if not absent.has("motor") and motor.get("mount_pattern", "") != frame["specs"].get("motor_mount", ""):
		out.append(BuildWarning.limiting(&"motor_mount",
			"%s uses a %s mount; the %s is drilled %s." % [
				motor["name"], motor.get("mount_pattern", "?"),
				frame["name"], frame["specs"].get("motor_mount", "?")],
			{"motor_pattern": str(motor.get("mount_pattern", "?")),
				"frame_pattern": str(frame["specs"].get("motor_mount", "?"))}))
	if not absent.has("esc"):
		out.append_array(_stack_fit_warning(esc, esc_mount_pattern(), &"stack_mount", "The ESC"))
	if not absent.has("flight_controller"):
		out.append_array(_stack_fit_warning(fc, fc_mount_pattern(), &"fc_stack_mount",
			"The flight controller"))
	return out


## What this build is for (MissionGoals ids, normalised), set by Project.to_build. Empty = no goals. It orders warnings
## (`ranked_warnings`) and steers Suggestions; it changes no physics and no warning's wording or severity.
var goals: Array = []


## `warnings()` ordered for this build's goals: severity first, then the goals' warnings first within a severity.
func ranked_warnings() -> Array[BuildWarning]:
	return MissionGoals.rank(warnings(), goals)


## `serious_only` drops the CHARACTERISTIC rows and skips `_prop_unloading` (which only ever emits one, and pays for
## the calibration-cruise and top-speed solves to do it): the same impossible/limiting rows as the full call, for a
## caller that reads no other kind (Suggestions ranks thousands of trial builds on exactly these).
## `frame_only` also skips the sources that raise no frame warning (the flight-quality margins and the harness's wire and plug checks) and the arm-count and
## class checks the caller asks for directly, for the Tests tab, which reads the frame's ids alone; their rows are absent from the result, every other row is as without it.
func warnings(serious_only: bool = false, frame_only: bool = false) -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	if not absent.is_empty():
		return _absent_warnings()
	if pack_cells_mismatch:
		# PARALLEL packs of different cell counts: a WARNING, never a refusal. The primary's cell count stands
		# for the pack here; on a real aircraft this connection would be destructive.
		out.append(BuildWarning.limiting(&"pack_cells_mismatch",
			"The packs fitted have different cell counts (%s); wired in parallel they would fight each other. The %dS of the first pack is used." % [
				", ".join(PackedStringArray(([battery_primary] + battery_extras).map(func(p): return "%dS" % int(p["specs"].get("cells", 0))))),
				int(battery_primary["specs"].get("cells", 0))],
			{"cells": ([battery_primary] + battery_extras).map(func(p): return int(p["specs"].get("cells", 0)))}))

	var prop_inches: float = float(propeller["specs"]["diameter_inches"])
	var max_prop_inches: float = FrameClearance.max_prop_inches(frame)
	if prop_inches > max_prop_inches:
		out.append(BuildWarning.limiting(&"prop_clearance",
			"%s props exceed the %s's %.1f\" clearance — they would strike the frame." % [
				propeller["name"], frame["name"], max_prop_inches],
			{"prop_inches": prop_inches, "max_prop_inches": max_prop_inches}))

	if motor.get("mount_pattern", "") != frame["specs"].get("motor_mount", ""):
		out.append(BuildWarning.limiting(&"motor_mount",
			"%s uses a %s mount; the %s is drilled %s." % [
				motor["name"], motor.get("mount_pattern", "?"),
				frame["name"], frame["specs"].get("motor_mount", "?")],
			{"motor_pattern": str(motor.get("mount_pattern", "?")),
				"frame_pattern": str(frame["specs"].get("motor_mount", "?"))}))

	# Named by the component that actually binds. Reporting "too much prop for the motor" when it
	# is the pack that runs out first would send a builder to buy the wrong part, which is the
	# whole reason the binding constraint is modelled separately rather than as one ceiling.
	var throttle_cap := max_throttle_fraction()
	if throttle_cap < 0.99:
		var limit := limiting_component()
		var limit_values := {
			"limited_by": str(limit["name"]), "limit_amps": float(limit["amps"]),
			"throttle_cap": throttle_cap,
		}
		match limit["name"]:
			"battery":
				out.append(BuildWarning.limiting(&"current_limit",
					"The %s runs out of current before the motors or the %s do — %s A continuous caps this build at %.0f%% throttle." % [
						limit["label"], esc.get("name", "ESC"), PowerFigures.amps_text(float(limit["amps"])), throttle_cap * 100.0],
					limit_values))
			"esc":
				out.append(BuildWarning.limiting(&"current_limit",
					"The %s runs out of current first — %.0f A across %d channels caps this build at %.0f%% throttle, where the %s would take %.0f%% and the %s would pass %.0f A." % [
						limit["label"], limit["amps"], esc_channels(), throttle_cap * 100.0,
						motor["name"], motor_throttle_limit() * 100.0,
						battery["name"], pack_max_amps()],
					limit_values))
			_:
				out.append(BuildWarning.limiting(&"current_limit",
					"%s is too much prop for the %s — it hits its %.0f A limit at %.0f%% throttle." % [
						propeller["name"], motor["name"],
						float(motor["specs"]["max_amps"]), throttle_cap * 100.0],
					limit_values))

	# More motors than ESC channels. The board's total current is rating x channels, so every channel it lacks is
	# a motor's worth of current missing from the limit (a 4-channel board on six motors caps throttle on current
	# with nothing on screen saying why). LIMITING: it binds the build. EscFit fixes it when a count changes.
	if esc_channels() < motor_count():
		out.append(BuildWarning.limiting(&"esc_channels_short",
			"The %s has %d ESC channels for %d motors, so %d motor%s have no channel of their own and the board's %.0f A total is shared by all of them - throttle is capped at %.0f%% on current because of it. Fit an ESC with at least %d channels (EscFit scales the current board's per-channel ratings to the motor count)." % [
				esc.get("name", "ESC"), esc_channels(), motor_count(), motor_count() - esc_channels(),
				"s" if motor_count() - esc_channels() != 1 else "", esc_max_amps(), throttle_cap * 100.0, motor_count()],
			{"channels": esc_channels(), "motors": motor_count(), "throttle_cap": throttle_cap, "esc_max_amps": esc_max_amps()}))

	# Both boards bolt to the frame through the same centre pattern, and either can be the wrong
	# one. This is the same check the motors already get, and the same mistake someone makes
	# exactly once: a 20x20 board and a 30.5x30.5 frame do not meet.
	out.append_array(_stack_fit_warning(esc, esc_mount_pattern(), &"stack_mount", "The ESC"))
	out.append_array(_stack_fit_warning(fc, fc_mount_pattern(), &"fc_stack_mount",
		"The flight controller"))

	# CHARACTERISTIC, and deliberately: labs-and-sim.md §2.1's rule is that where the physics has
	# a hard boundary you warn, and where it has a continuum you describe. Four grams over a
	# budgeted share is a position on a continuum. Nothing binds, nothing refuses — the aircraft is
	# simply heavier, and every number on the panel already says so. LIMITING would claim something
	# caps this build when nothing does, which is the failure the severity scale exists to prevent.
	var fc_budget := fc_budget_g()
	if fc_mass_g() > fc_budget:
		out.append(BuildWarning.characteristic(&"fc_mass_budget",
			"%s is %.0f g against the %.0f g the electronics budget allots — the aircraft carries the extra %.0f g." % [
				fc.get("name", "The flight controller"), fc_mass_g(), fc_budget,
				fc_mass_g() - fc_budget],
			{"board_mass_g": fc_mass_g(), "budget_mass_g": fc_budget,
				"excess_g": fc_mass_g() - fc_budget}))

	# Thrust-to-weight is a bench number at nominal voltage (see max_total_thrust_n). On a
	# high-resistance pack the thrust actually reachable is far below it, which would
	# otherwise surface as the baffling combination of a healthy TWR next to a drone that
	# will not fly. Say it out loud instead — this is the lesson the Li-ion is here to teach.
	var reachable_thrust_n: float = peak_thrust()["thrust_n"]
	var usable_fraction := reachable_thrust_n / max_total_thrust_n()
	if usable_fraction < SAG_WORTH_NAMING:
		out.append(BuildWarning.limiting(&"pack_sag",
			"The %s sags hard under load — only %.0f%% of that %.1f:1 bench figure is reachable, or %.1f:1 in the air." % [
				battery["name"], usable_fraction * 100.0, thrust_to_weight(),
				reachable_thrust_n / weight_n()],
			{"usable_fraction": usable_fraction, "bench_twr": thrust_to_weight(),
				"reachable_twr": reachable_thrust_n / weight_n()}))

	out.append_array(_pack_cant_hold())
	out.append_array(_pack_cold())

	# The field comes FIRST of the three, deliberately. It is the frame every number below it is
	# quoted in, and a reader who meets "cannot hover" before they have been told they are at
	# 3500 m has been handed the conclusion before the premise.
	out.append_array(_field_air())
	out.append_array(_field_wind())
	if not frame_only:
		out.append_array(_flight_quality())
	if not serious_only:
		out.append_array(_prop_unloading())
	out.append_array(_vibration_character())
	out.append_array(_tube_strength())

	# What this build's frame is, where its numbers came from, and the one place Lothal knows it is
	# wrong. Its own file because the bounds each need a paragraph of justification and this
	# function is already long — see FramePlausibility for every number in it.
	out.append_array(FramePlausibility.warnings_for(self))
	out.append_array(CarbonContact.warnings_for(self))

	# And the same for the motor, which needs its own file for a reason the frame's does not: a
	# frame's surprising numbers are visible on screen, and a motor's are not. A thrust figure
	# with a digit wrong draws an aircraft that looks entirely normal.
	out.append_array(MotorPlausibility.warnings_for(self))

	# How far this build extrapolates from the manufacturer's own thrust-test row — fired for
	# catalog and custom builds alike, because whether the extrapolation is trustworthy is a
	# question about the k_t scaling law and not about who typed the numbers in.
	out.append_array(PropExtrapolation.warnings_for(self))

	# What this build's custom prop is, when it has one — analogous to MotorPlausibility, and
	# empty for a catalog prop.
	out.append_array(PropPlausibility.warnings_for(self))

	# And the same for the pack — empty for a catalog battery, and for a custom one it says the
	# two things a builder needs to know: the derived internal resistance is a self-consistency
	# assumption reproduced (not a measurement), and every flight-time figure is averaged over an
	# assumed mission profile named FREESTYLE_FLIGHT_PROFILE.
	out.append_array(BatteryPlausibility.warnings_for(self))

	# And the two halves of the stack. The ESC's file exists for one check above all others — the
	# per-board/per-channel confusion escs.json's schema puts in capitals — and the FC's exists to
	# keep two derived numbers from being read as the same kind of number: its noise floor is
	# datasheet-backed and its bias is illustrative.
	out.append_array(EscPlausibility.warnings_for(self))
	out.append_array(FcPlausibility.warnings_for(self))

	# And what the pilot's intent passes through on its way to the motors
	# (plans/2026-09-12-control-room-plan.md C6): an aircraft with no receiver at all, a buzzer that
	# goes silent with the pack, and a COUNT of the parts wanting a serial port — stated without a
	# port count, because no board in this catalog publishes one and a headroom figure derived from
	# a number nobody published is the one thing design §0 still refuses.
	out.append_array(ControlPlausibility.warnings_for(self))

	# And what the picture passes through (video-room design §3, slice V4): a camera the builder's
	# uptilt tips into the top plate, and a transmitter fitted with no antenna. Both read the build
	# alone — the tilt comes out of `assembly`, never off a drawn node.
	out.append_array(VideoPlausibility.warnings_for(self))

	# And the path the current takes to get there (plans/2026-09-10-power-room-plan.md PW3): wire
	# ampacity per segment, the harness's own voltage drop reported APART from the pack's sag, the
	# plug's rating and — the one hard refusal in the set — whether the plug on the aircraft mates
	# with the one on the pack. Last of the list because it is the only entry that reads a primed
	# powertrain, and a reader meeting "your leads lose 0.4 V" before they have been told what the
	# build draws has been handed a consequence with no premise.
	if not frame_only:
		out.append_array(HarnessChecks.warnings_for(self))

	# And what the builder will type into a configurator (config-room design §5, slice C2): today,
	# a motor map that cannot fly. Registered here exactly as the eleven modules above are, because
	# a check the aggregate does not carry is a check nobody sees.
	out.append_array(ConfigPlausibility.warnings_for(self))

	# Any number of arms is allowed; what an odd count, a bad layout or a dead motor does is said here.
	# (`frame_only`: the Tests tab asks these two directly, whole, so they are not worked out twice.)
	if not frame_only:
		out.append_array(ArmCountPlausibility.warnings_for(self))
		out.append_array(ClassPlausibility.warnings_for(self))
	if serious_only:
		var serious: Array[BuildWarning] = []
		for w in out:
			if w.severity != BuildWarning.Severity.CHARACTERISTIC:
				serious.append(w)
		return serious
	return out


## The throttle command that settles at a given RPM — rpm_at_throttle inverted, by bisection.
##
## Bisection rather than the obvious `rpm / rpm_at_throttle(1.0)`, and the difference is not small:
## that ratio puts the reference build's 180 Hz crossing at 44% throttle, where it actually turns
## 207 Hz. The curve is not a line, because voltage sags with load and the motor's own current cap
## bites near the top, so a linear inversion is wrong by 15% in the middle of the range — exactly
## where a builder would be listening for the peak. rpm_at_throttle IS monotone, which is all
## bisection needs, and asking IT rather than modelling its shape here means this stays correct if
## the powertrain ever gains another nonlinearity.
##
## Returns above 1.0 for an rpm this build cannot reach, so a caller can tell "at 140% throttle"
## from "at full throttle" and say the honest thing about it.
func throttle_at_rpm(target_rpm: float) -> float:
	var full := rpm_at_throttle(1.0)
	if full <= 0.0:
		return INF
	if target_rpm >= full:
		return target_rpm / full   # unreachable: report how far out of reach, not a clamp
	var low := 0.0
	var high := 1.0
	# 40 halvings takes the bracket below one part in 10^12 — far past the precision of anything
	# that reads this, and cheap enough that there is no reason to stop earlier.
	for i in 40:
		var mid := (low + high) * 0.5
		if rpm_at_throttle(mid) < target_rpm:
			low = mid
		else:
			high = mid
	return (low + high) * 0.5


## TUBE ARM STRENGTH (tube-arm T3): TubeBeam.strength's rows as build warnings. The load is one arm's share of the peak static
## thrust (every motor at its best), applied at the tip. The safety factor is the material's strength over M c / I at the root and
## at each joint, with the material's tier. A joint with no rated moment says "not checked": never "fine". The strength is the
## TENSILE strength standing in for flexural, because no source gives a tube's flexural strength; the sentence says so.
## Warn, never block: a factor under 1 is LIMITING (a pin on the arm), anything else is a note.
func _tube_strength() -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	if not TubeBeam.applies(frame):
		return out
	# Bent from where the hub lets go of the tube (ArmSection.free_model), the same length every figure of the arm uses.
	var model: Dictionary = ArmSection.free_of_frame(frame)
	var arm_force_n := float(peak_thrust()["thrust_n"]) / float(maxi(geometry.count, 1))
	var rows := TubeBeam.strength(model, FrameMaterials.load_default(), arm_force_n)
	var parts: Array[String] = []
	var worst := INF
	var worst_where := ""
	var tier := ""
	for row in rows:
		var kind := "tube"
		var at := float(row["station_mm"])
		for j in ArmJoint.joints_of(model):
			if absf(float(j["station_mm"]) - at) < 1.0e-9:
				kind = String(j["kind"])
		var text := "%s (%s) " % [row["where"], kind]
		if bool(row["strength_known"]):
			text += "safety factor %.1f (%s)" % [float(row["safety_factor"]), row["tier"]]
			tier = String(row["tier"])
			if float(row["safety_factor"]) < worst:
				worst = float(row["safety_factor"])
				worst_where = String(row["where"])
		else:
			text += "tube strength not known"
		if kind in [ArmJoint.KIND_CLAMP, ArmJoint.KIND_FOLD, ArmJoint.KIND_CUSTOM]:
			if String(row["rated"]) == "checked":
				text += ", joint %.1f x its rated moment" % float(row["rated_factor"])
				if float(row["rated_factor"]) < worst:
					worst = float(row["rated_factor"])
					worst_where = "%s joint" % row["where"]
			else:
				text += ", joint slip/yield not checked (no rated moment given)"
		parts.append(text)
	var values := {"rows": rows, "arm_force_n": arm_force_n, "min_safety_factor": worst if worst < INF else 0.0,
		"weakest": worst_where, "tier": tier, "tensile_based": true}
	out.append(BuildWarning.characteristic(&"tube_arm_strength",
		"Tube arm strength at %.0f N on one arm (peak thrust): %s. TENSILE-based: the tube's tensile strength stands in for flexural, because no source gives a tube's flexural strength. A static check, not a crash prediction." % [
			arm_force_n, "; ".join(PackedStringArray(parts))], values))
	if worst < 1.0:
		out.append(BuildWarning.limiting(&"tube_arm_overstress",
			"The tube arm's %s is loaded past its limit at peak thrust: safety factor %.2f (tier %s). Tensile-based, so a rough ranking; the build is not blocked." % [
				worst_where, worst, tier], values))
	return out


## Where this airframe rings, and where in the throttle range its own harmonics drive it.
##
## CHARACTERISTIC, and this is the purest case of the rule in the whole file. There is no throttle
## at which a resonance stops the aircraft working; there is one at which the gyro gets noisy, the
## D term starts spending itself on shake, and the motors get warm. That is a continuum from end to
## end — parts.md: where physics has a hard boundary, warn; where it has a continuum, describe. A
## build whose hover harmonic sits on its frame mode has not made a mistake. Half the 5" quads ever
## built are that build.
##
## WHAT THIS SENTENCE MAY AND MAY NOT SAY. VibrationModel's whole scale rests on one guessed
## constant and no manufacturer publishes a frame resonance for anything, so there is no held-out
## measurement to be right or wrong against. It may therefore quote FREQUENCIES and THROTTLES —
## those come from the cantilever scaling law and from this build's own rpm curve, both of which
## are derivations a reader can check — and it may NOT quote an amplitude, an error bar, or an
## accuracy. labs-and-sim.md §2.1 says a bench that will not quote its own error bar is
## decoration; the converse is that one quoting a fabricated error bar is worse than decoration,
## and a test in tests/test_build_warnings.gd holds this sentence to it.
func _vibration_character() -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	var model := VibrationModel.for_build(self)
	var full_rpm := rpm_at_throttle(1.0)
	# FRAME-100 A2: a frame whose arm inputs are not published has NO computed mode. Say so, never show a stand-in.
	if full_rpm > 0.0 and not model.mode_computed and model.mode_reason != "":
		out.append(BuildWarning.characteristic(&"frame_mode_not_computed",
			"%s: the arms' first bending mode is not computed, because %s. No arm ringing is added to the gyro for this frame until it is." % [
				frame["name"], model.mode_reason],
			{"reason": model.mode_reason}))
	if full_rpm <= 0.0 or model.resonance_hz <= 0.0:
		return out
	# OUTSIDE THE MODEL: the cantilever scaling law is anchored on a 110 mm plate arm and checked to the 400 mm edge
	# (FramePlausibility.ARM_MAX_MM). A long tube arm needs its published tube OD and wall, which no source gives for these
	# frames, so no frequency is shown: the warning says the mode is outside the model, and the hover-on-mode check is skipped.
	if not model.in_model_range:
		out.append(BuildWarning.characteristic(&"frame_resonance_range",
			"%s arms are %.0f mm, past the %.0f mm the first-bending-mode model covers. Its scaling law is anchored on a 110 mm plate arm and a long tube arm needs a published tube diameter and wall that no source gives for this frame, so no frame resonance is shown — outside model range, not a measurement." % [
				frame["name"], arm_m * 1000.0, FramePlausibility.ARM_MAX_MM],
			{"arm_mm": arm_m * 1000.0, "max_mm": FramePlausibility.ARM_MAX_MM}))
		return out

	var blades: float = prop_geometry().blades
	var imbalance_throttle := throttle_at_rpm(model.resonance_hz * 60.0)
	var blade_throttle := throttle_at_rpm(model.resonance_hz * 60.0 / blades)
	var hover := hover_throttle()

	# The sentence changes when the crossing is out of reach, because "sweeps through it at 140%
	# throttle" is arithmetic rather than information — the same reason manoeuvre headroom has two
	# wordings for one figure.
	var where := "Prop imbalance sweeps through it at %.0f%% throttle and blade passage at %.0f%%" % [
		imbalance_throttle * 100.0, blade_throttle * 100.0]
	if imbalance_throttle > 1.0:
		where = "Blade passage sweeps through it at %.0f%% throttle; rotation itself never reaches it" % [
			blade_throttle * 100.0]
	if blade_throttle > 1.0:
		where = "Neither harmonic reaches it inside the throttle range — this airframe rings above anything its own props can drive"
	# The band the props spend flight in, and where the mode sits against it: the throttle scale runs from IDLE (0%), so a
	# crossing below hover happens only on the way up, and the once-per-turn line then never meets the mode in flight.
	var hover_rot_hz := rpm_at_throttle(hover) / 60.0
	var max_rot_hz := full_rpm / 60.0
	var band := " Rotation runs %.0f to %.0f Hz from hover to full throttle." % [hover_rot_hz, max_rot_hz]
	if imbalance_throttle <= 1.0 and imbalance_throttle < hover:
		band = " That is below hover (%.0f%% throttle): rotation runs %.0f to %.0f Hz from hover to full throttle, so it passes the mode only on the way up." % [
			hover * 100.0, hover_rot_hz, max_rot_hz]

	var tube_note := ""
	if model.tube_tier != "":
		tube_note = " Computed from the tube section%s; tier %s." % [
			" assuming an ideally clamped root where a joint's compliance is not given" if model.tube_guessed_fixity else " and the joint compliances you gave", model.tube_tier]
	out.append(BuildWarning.characteristic(&"frame_resonance",
		"%s arms put the first bending mode near %.0f Hz. %s — that is where the gyro is noisiest and where the D term costs the most.%s%s" % [
			frame["name"], model.resonance_hz, where, band, tube_note],
		{"resonance_hz": model.resonance_hz, "tube_tier": model.tube_tier,
			"hover_hz": hover_rot_hz, "max_hz": max_rot_hz,
			"imbalance_crossing_throttle": imbalance_throttle,
			"blade_crossing_throttle": blade_throttle,
			"hover_throttle": hover,
			"blades": blades}))

	# FRAME-100 A3: the mode against the whole band the motors drive (hover to full throttle, once per turn and blade
	# passage) and against the gyro and D-term low-passes this build runs.
	var gyro_cutoff := float((fc.get("specs", {}) as Dictionary).get("gyro_cutoff_hz", Gyro.DEFAULT_CUTOFF_HZ))
	out.append_array(FrameMode.overlap_warnings(model.resonance_hz, rpm_at_throttle(hover) / 60.0, full_rpm / 60.0, blades, [
		{"name": "gyro low-pass", "cutoff_hz": gyro_cutoff},
		{"name": "D-term low-pass 1", "cutoff_hz": BetaflightPid.DTERM_LPF1_HZ},
		{"name": "D-term low-pass 2", "cutoff_hz": BetaflightPid.DTERM_LPF2_HZ}]))

	# A separate id rather than a clause on the one above, because it is a separate fact and a
	# panel or a test must be able to ask about it alone. It is the fact a builder can act on:
	# hover is where the aircraft spends its life, and a harmonic parked on the mode there is a
	# permanently noisy gyro rather than a peak you fly through.
	var hover_hz := rpm_at_throttle(hover) / 60.0
	for harmonic in [{"hz": hover_hz, "what": "Prop imbalance"}, {"hz": hover_hz * blades, "what": "Blade passage"}]:
		if absf(float(harmonic["hz"]) - model.resonance_hz) < model.resonance_hz * 0.15:
			out.append(BuildWarning.characteristic(&"hover_on_resonance",
				"%s sits at %.0f Hz at hover, right on the %.0f Hz frame mode — this one will be shaking the gyro the whole flight rather than only on the way past." % [
					harmonic["what"], float(harmonic["hz"]), model.resonance_hz],
				{"harmonic_hz": float(harmonic["hz"]), "resonance_hz": model.resonance_hz,
					"hover_throttle": hover}))
			break

	return out


## One board's bolt pattern against the frame's, as a list so a caller can append it
## unconditionally.
##
## One helper rather than two copies of the comparison: the ESC and the flight controller bolt
## through the SAME holes, and two copies is how they come to disagree about what "fits" means.
##
## IMPOSSIBLE because there is a boundary in the geometry to point at — the holes either line up
## or they do not. But IT STILL MOUNTS: labs-and-sim.md §2.6 is explicit that zip-tying a
## mismatched board on is a thing real builders do on a Saturday afternoon, and the useful answer
## is a sentence you can act on rather than a dropdown that has greyed itself out. Severity
## changes how this is SAID, never whether the part can be chosen.
##
## Separate ids for the two boards rather than one shared id, because a build can get this wrong
## twice independently, and two warnings answering to one name cannot be told apart by a test or
## filtered by a panel.
func _stack_fit_warning(board: Dictionary, board_pattern: String, id: StringName,
		fallback_name: String) -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	var frame_stack: String = str(frame["specs"].get("stack_mount", ""))
	if frame_stack == "" or board_pattern == frame_stack:
		return out
	out.append(BuildWarning.impossible(id,
		"%s is a %s board; the %s is drilled %s for its stack." % [
			board.get("name", fallback_name), board_pattern, frame["name"], frame_stack],
		{"board_pattern": board_pattern, "frame_pattern": frame_stack}))
	return out


## What this aircraft DOES, in numbers with units — as opposed to whether it is any good.
##
## This block used to be three branches on one axis: cannot hover, else TWR < 2.0 "will barely
## leave the ground", else hover > 60% "almost no headroom". Four things were wrong with it, and
## they are worth naming because they are the failure modes this whole file now guards against.
##
##   1. 2.0:1 IS TASTE WEARING PHYSICS CLOTHING. It is not a boundary between flying and not
##      flying; it is roughly the boundary between sluggish and sporty. Cinelifters and camera
##      rigs fly at and below it deliberately, and one such build was told it would barely leave a
##      ground it had in fact left, climbed away from and flown laps around.
##   2. IT CUT ONE QUANTITY TWICE. Hover throttle is sqrt(1 / TWR) — thrust goes as RPM squared
##      and RPM as the command — so TWR 2.0 IS hover 70.7%. Two constants, one continuum, and
##      either could be edited into disagreeing with the other about the same aircraft.
##   3. `elif` HID THE USEFUL STATEMENT BEHIND THE ALARMING ONE. The reported build never saw the
##      headroom sentence, which was the accurate and actionable one, because the TWR branch
##      consumed it first. They are not mutually exclusive facts.
##   4. IT WAS ALL THE SAME SEVERITY as a pack that physically does not fit.
##
## What is left is one hard boundary and two descriptions. The boundary is real: peak thrust below
## weight means the aircraft cannot hold itself up, and no wording makes that a preference. The two
## descriptions are both reported, every time, because they are different facts — how hard it can
## climb, and how much of a stick input it can absorb without giving up altitude to do it.
##
## There is deliberately no derived "floor" between them. The only floor that could be computed
## honestly — the TWR at which climb margin no longer arrests a descent — depends on the descent
## rate being arrested, which is a pilot's choice and not a property of the parts. Rather than
## assert one, the margin itself is printed and the reader can do what they like with it.
## What the propeller's own pitch costs this build at speed.
##
## A prop stops making thrust at an advance ratio near its geometric pitch over its diameter, so a
## high-pitch prop on a low-revving motor runs out of blade before it runs out of drag: the aircraft
## is not slow because it is draggy, it is slow because the propeller has nothing left to push
## against. That is a genuinely different diagnosis from "too heavy" or "not enough thrust", it is
## invisible on any static figure the stats panel shows, and before the forward-flight model
## (2026-08-14) Lothal could not tell a builder about it at all.
##
## CHARACTERISTIC, and warn-never-block as always: a high-pitch prop is a legitimate choice with a
## consequence, which is exactly the case this severity exists for.
##
## Quotes no error bar and must not grow one. The model under it is characteristic
## (validation.md) — there is no published C_T(J) for any FPV propeller — so what is trustworthy
## here is the ranking and the mechanism, not the metre per second.
func _prop_unloading() -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	if not can_hover():
		return out

	# TRIGGERED at the calibration cruise, not at top speed: flat out every fast build has spent its props (that is what
	# stops it), so there the line would fire on all of them. What it QUOTES is the top speed the panel shows.
	var cal_mps := drag_cal_speed_kmh() / 3.6
	var cal_lean: float = trim_lean(cal_mps, weight_n())["lean_rad"]
	if forward_ratios().thrust_ratio(max_rpm_at_nominal(), cal_mps * sin(cal_lean), cal_mps * cos(cal_lean)) \
			>= UNLOADING_WORTH_NAMING:
		return out
	var prop_geo := prop_geometry()
	var top := top_speed_point()
	var top_mps: float = top["speed_mps"]
	var v_axial := top_mps * sin(float(top["lean_rad"]))
	var max_rpm: float = top["rpm"]
	var remaining: float = top["thrust_ratio"]
	if top_mps <= 0.0 or remaining >= UNLOADING_WORTH_NAMING:
		return out

	out.append(BuildWarning.characteristic(&"prop_unloading",
		"The %s is steep for these motors — at its own top speed this build's props are down to %.0f%% of the thrust they make on a stand, because the aircraft is flying at %.0f%% of the speed the blade would screw itself forward at. A lower-pitch prop, or more RPM, buys back the top end." % [
			propeller["name"], remaining * 100.0,
			PropellerModel.advance_ratio(max_rpm, prop_geo.diameter_m, v_axial)
				/ PropellerModel.j_zero(prop_geo.diameter_m, prop_geo.pitch_m) * 100.0],
		{"thrust_fraction_at_top_speed": remaining,
			"advance_ratio": PropellerModel.advance_ratio(max_rpm, prop_geo.diameter_m, v_axial),
			"j_zero": PropellerModel.j_zero(prop_geo.diameter_m, prop_geo.pitch_m),
			"top_speed_kmh": top_mps * 3.6}))
	return out


func _flight_quality() -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []

	if not can_hover():
		# WHERE it cannot hover matters, and saying only "it will not leave the ground" to a builder
		# whose design is fine at sea level would be the cinelifter bug in a new place: a true
		# sentence that leads to the wrong action. They would go and buy different motors when what
		# they have is a perfectly good aircraft for a lower field.
		#
		# The twin is built ONLY on this branch and only when the air is non-standard, so the common
		# path costs nothing. It cannot recurse: the twin is at standard air, and this block is the
		# only caller of at_air().
		var ground := "This build cannot lift its own %.0f g — it will not leave the ground." % all_up_weight_g()
		var detail := {"all_up_weight_g": all_up_weight_g(), "twr": thrust_to_weight(),
			"reachable_twr": peak_thrust()["thrust_n"] / weight_n()}
		if not air.is_standard():
			var sea_level := at_air(AirDensity.standard())
			if sea_level.can_hover():
				ground = "This build cannot lift its own %.0f g AT THIS FIELD — %.0f m and %.0f °C is %.3f kg/m³, %.1f%% less air than sea level. The same aircraft hovers at %.0f%% throttle at sea level, %.1f:1. It is the field, not the parts." % [
					all_up_weight_g(), air.elevation_m, air.temperature_c, air.kgm3(),
					air.fraction_below_standard() * 100.0,
					sea_level.hover_throttle() * 100.0, sea_level.thrust_to_weight()]
				detail["twr_at_sea_level"] = sea_level.thrust_to_weight()
				detail["hover_throttle_at_sea_level"] = sea_level.hover_throttle()
		out.append(BuildWarning.impossible(&"cannot_hover", ground, detail))
		# Climb margin and headroom are statements about flight, and there is none. Printing
		# "climbs at -2 m/s^2" beneath "it will not leave the ground" would be arithmetic, not
		# information.
		return out

	var climb := climb_margin_mps2()
	out.append(BuildWarning.characteristic(&"climb_margin",
		"Thrust-to-weight %.1f:1 — %.1f m/s%s of climb available above hover, about %.1f g." % [
			thrust_to_weight(), climb, "²", climb / GRAVITY_MPS2],
		{"twr": thrust_to_weight(), "climb_accel_mps2": climb,
			"climb_g": climb / GRAVITY_MPS2}))

	# Two wordings for one figure, because "past that" is not a true clause when there is no past
	# that: a build with the whole range in hand should read as having it, rather than as having
	# 100% of something it is about to run out of.
	var demand := attitude_demand_at_hover()
	var headroom := "Hover sits at %.0f%% throttle and holds it through any input the mixer can ask for." % [
		hover_throttle() * 100.0]
	if demand < 1.0:
		headroom = "Hover sits at %.0f%% throttle, and holds it through %.0f%% of a full roll-pitch-yaw demand — past that the mixer keeps the attitude and gives up the collective." % [
			hover_throttle() * 100.0, demand * 100.0]
	out.append(BuildWarning.characteristic(&"manoeuvre_headroom", headroom,
		{"hover_throttle": hover_throttle(), "attitude_demand_fraction": demand}))

	return out


## What the air at this field is, and what it costs — with units, and no judgement.
##
## CHARACTERISTIC, and it could not honestly be anything else. There is no boundary in air density:
## 900 m is not a different kind of place from 800 m, and any elevation at which Lothal started
## calling a field a problem would be a picked constant describing the taste of whoever typed it
## rather than the aircraft — the 2.0:1 thrust-to-weight mistake relocated to geography. Everything
## that BINDS is already reported by the branches above, evaluated at this air: a build that cannot
## hover here says so, and one whose hover throttle has eaten its attitude headroom says that.
## This warning's whole job is to make the reason legible.
##
## Silent at standard air. A course at sea level saying "0.0% below sea level" is a line of text
## that reports nothing, and the warning list is not a status bar.
func _field_air() -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	if air.is_standard():
		return out

	var fraction := air.fraction_below_standard()
	# Thrust is linear in density (T = C_T·ρ·n²·D⁴), so the thrust statement is exactly the density
	# statement and is quoted as the same number rather than as a second calculation.
	out.append(BuildWarning.characteristic(&"field_air",
		"This course is at %.0f m and %.0f °C — %.3f kg/m³, %.1f%% %s sea-level air. Thrust is linear in air density, so every figure here is quoted %.1f%% %s than the same build at sea level." % [
			air.elevation_m, air.temperature_c, air.kgm3(),
			absf(fraction) * 100.0, "below" if fraction > 0.0 else "above",
			absf(fraction) * 100.0, "lower" if fraction > 0.0 else "higher"],
		{"elevation_m": air.elevation_m, "temperature_c": air.temperature_c,
			"air_density_kgm3": air.kgm3(), "fraction_below_standard": fraction}))
	return out


## What the day's wind is, against what this build can do — with units, and no judgement (F8,
## design §7's fourth row).
##
## CHARACTERISTIC, and deliberately, for `_field_air()`'s own reason restated for wind: there is no
## boundary in a headwind. A build that cannot hold station in it already says so elsewhere in this
## list (`current_limit`) — this row's whole job is to put the wind speed next to the number a
## pilot would compare it against, in one sentence, so they judge it themselves.
## THE WORD "GRADE" NEVER APPEARS HERE, ON PURPOSE: no "too windy", no wind_verdict, no threshold —
## checks 10 and 11 assert both by id, over the whole list, not only this row.
##
## Silent BELOW `Conditions.CALM_TOLERANCE_MPS`, not below an exact zero, for `_field_air()`'s
## reason: "0 km/h wind against a 108 km/h top speed" is a line that reports nothing, and the
## warning list is not a status bar. `<= 0.0` was not enough (F8 fix round 1, review finding 4) —
## a set typed as 0.004 m/s is calm in every sense a pilot means, and `conditions.gd` already owns
## the number that says so, at 0.01 m/s. A second threshold spelled here would be a second source
## of truth for "a wind is not a wind"; anything under 0.14 m/s rounds to "0 km/h" on this row
## anyway, so the old comparison printed the exact vacuous line this function exists to prevent.
##
## The second sentence is the consequence clause every other characteristic row carries (see
## `_field_air()`). It states only that the two conditional numbers beside it were quoted in this
## wind — TRUE, checkable, and carrying no direction, because Ruling 57 measured that wind does not
## always cost a builder current. A row that said "so expect less" would be a grade with better
## manners.
func _field_wind() -> Array[BuildWarning]:
	var out: Array[BuildWarning] = []
	if absf(field_wind_mps) < Conditions.CALM_TOLERANCE_MPS:
		return out

	var wind_kmh := field_wind_mps * 3.6
	var top_kmh := top_speed_kmh()
	out.append(BuildWarning.characteristic(&"field_wind",
		("This day's wind is %.0f km/h against this build's %.0f km/h top speed. "
			+ "The flight time and flight current quoted beside this are quoted in it.") % [
			wind_kmh, top_kmh],
		{"wind_mps": field_wind_mps, "wind_kmh": wind_kmh, "top_speed_kmh": top_kmh}))
	return out


## Upward acceleration available above hover, in m/s^2. Whatever thrust is not holding the aircraft
## up is free to accelerate it, so this is exactly g(TWR - 1) — a physical statement with units,
## and one that needs no threshold to be worth printing.
func climb_margin_mps2() -> float:
	return GRAVITY_MPS2 * (thrust_to_weight() - 1.0)


## How much of a full simultaneous roll-pitch-yaw demand this build can absorb while still HOLDING
## its hover throttle, as a fraction of full command. 1.0 means the stick can go anywhere and the
## aircraft keeps its altitude authority.
##
## This is the honest reason a high hover throttle matters, and it is derived from the mixer rather
## than asserted. MotorMixer gives attitude priority over collective (airmode, see its header): it
## builds the per-motor attitude deltas first, then shifts the collective until they fit inside
## [0, 1]. So the throttle actually delivered is capped at 1 - hi, where hi is the largest delta,
## and a build hovering above that cap sinks whenever the pilot asks for that much attitude.
##
## Bisected against MotorMixer.mix() itself rather than solved from MIX_GAIN, so that if the mixing
## strategy changes — a different gain, a different airmode policy, renormalisation — this figure
## follows it instead of quietly describing a mixer that no longer exists.
func attitude_demand_at_hover() -> float:
	var hover := hover_throttle()
	if _holds_collective(hover, 1.0):
		return 1.0

	var low := 0.0
	var high := 1.0
	for _i in 40:
		var mid := (low + high) * 0.5
		if _holds_collective(hover, mid):
			low = mid
		else:
			high = mid
	return low


## Does the mixer still deliver the commanded collective at this demand? The three mix rows each
## sum to zero across the four motors, so the mean of the mixed commands IS the collective the
## mixer settled on — below the command means it has started trading throttle for attitude.
func _holds_collective(throttle: float, demand: float) -> bool:
	var mixed := MotorMixer.mix(throttle, demand, demand, demand, {}, 1.0, geometry)
	var total := 0.0
	for name in geometry.names:
		total += float(mixed[name])
	return total / float(geometry.count) >= throttle - 1e-6
