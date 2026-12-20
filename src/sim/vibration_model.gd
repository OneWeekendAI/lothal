class_name VibrationModel
extends VibrationSource
## What a quadcopter shakes its own gyro with: prop imbalance at rotation frequency, blade
## passage at blades x that, and a frame mode that amplifies whichever harmonic happens to be
## sweeping through it.
##
## White noise was the wrong shape for this. Real gyro noise is structured, rpm-dependent and
## concentrated in narrow bands, and the difference is not cosmetic — it is why a D gain that
## is fine at hover heats motors at half throttle, why a cutoff sweep is worth doing, and why
## soft-mount pads exist. With white noise none of those have a cause.
##
## ===========================================================================
## THIS IS A CHARACTERISTIC MODEL, NOT A PREDICTIVE ONE. READ THIS FIRST.
## ===========================================================================
##
## NO MANUFACTURER PUBLISHES FRAME RESONANCE FREQUENCY, MODAL DAMPING, OR PROP IMBALANCE MASS.
## Not one, for any part in data/parts/. This is a harder sourcing wall than the one that capped
## build validation at two aircraft, and it changes what this file is allowed to claim.
##
## ThrustValidation can quote an error bar because held-out measurements exist: someone put a
## different prop on the same motor and wrote down the thrust. Nothing here can be checked that
## way. There is no held-out frame resonance to be wrong about.
##
## So what this file offers is not accuracy, it is STRUCTURE. Every relationship in it — how the
## amplitude follows rpm, how the mode follows arm length and tip mass, how a resonance amplifies,
## how an isolator transmits — is a law with a derivation, and each of those is stated where it is
## used so it can be argued with. What none of them have is a calibration. The absolute scale rests
## on ONE free constant, SENSOR_RESPONSE_RAD_S_PER_N, and it is a guess.
##
## The consequence, and it is a hard rule: NO BENCH BUILT ON THIS MAY QUOTE AN ERROR BAR.
## labs-and-sim.md §2.1 says a bench that will not quote its own error bar is decoration. The
## converse is worse: a bench quoting a fabricated one is a lie with a number on it. What a
## vibration bench may honestly show is how a peak MOVES with throttle, which is the instructive
## part and needs no absolute scale to be true.
##
## Where a number below has no source, it says so in that voice.
##
## ===========================================================================
## THE THREE MECHANISMS
## ===========================================================================
##
## 1. PROP IMBALANCE, at rotation frequency. An unbalanced prop is a mass offset from the shaft
##    axis, so the forcing is once per revolution and its magnitude is m * r * omega^2 — exact,
##    elementary, and the reason a nick you cannot feel at idle is a catastrophe at full throttle.
##    This is the term with real per-motor rpm behind it: the four motors are NOT at the same rpm
##    while the aircraft is manoeuvring, which is what makes the signal a beating, wandering thing
##    rather than a single sine.
##
## 2. BLADE PASSAGE, at blades x rotation. Aerodynamic — each blade passing the arm sheds a
##    pressure pulse — so it is present on a perfectly balanced prop and cannot be balanced out.
##
## 3. FRAME RESONANCE, a lightly damped mode that amplifies whatever excites it. This is what
##    turns a modest forcing into a D-term problem, and the interesting behaviour is entirely in
##    the interaction: as throttle rises the harmonics sweep UPWARD through a FIXED frame mode, so
##    the gyro sees a peak that arrives, screams and leaves. That sweep is the landmark.
##
## Plus one modifier: a soft-mount pad, which is an isolator and therefore not a free win — see
## mount_hz().
##
## ===========================================================================
## WHAT IS NOT MODELLED
## ===========================================================================
##
## Motor cogging and ESC commutation ripple (electrical, at pole-pairs x rotation — Observables
## already computes that frequency for the audio synthesiser and it would be cheap to add, but it
## is a fourth unsourced amplitude and three is already the limit of what can be defended). Higher
## frame modes; there is exactly one, and real frames have many. Gyroscopic stiffening of the arms
## with rpm. Prop-wash buffeting, which is broadband and would want a different treatment entirely.
## Any coupling back into the rigid body — see vibration_source.gd for why there is none.

# ---------------------------------------------------------------------------
# The frame mode
# ---------------------------------------------------------------------------

## A quad arm is a cantilever with a motor and a prop bolted to its tip, and its first bending
## mode is the textbook Rayleigh result:
##
##     f = (1 / 2pi) * sqrt( 3 EI / ( L^3 * (m_tip + (33/140) * m_arm) ) )
##
## Two things follow, and only the second one needs a number nobody publishes.
##
## THE EXPONENT ON LENGTH IS 1.5, NOT 2. The commonly quoted 1/L^2 law is for a BARE cantilever,
## where the effective mass is the beam's own and therefore itself proportional to L; that L
## cancels one power and leaves L^-2. Here the tip mass dominates and does not scale with L at
## all, so the L^3 in the denominator stands alone and the exponent is 1.5. On the reference build
## the arm's own share — (33/140) x roughly 10 g of arm against 36.5 g of motor and prop — is
## about a 7% correction, so it is dropped, and dropping it is what makes the exponent exactly
## 1.5 rather than something between 1.5 and 2 that varies down the catalog. That approximation
## is the least defensible thing in this block and it is the one worth revisiting first.
##
## THE MASS TERM IS REAL AND IT IS PUBLISHED. Motor mass and prop mass are both in the catalog, so
## a heavier motor genuinely lowers the mode, by sqrt — which is why the same frame rings
## differently once you rebuild it, and it costs nothing to model because the data is already
## there.
##
## WHAT IS NOT PUBLISHED is EI: the bending stiffness of a carbon arm. So the formula is used as a
## SCALING LAW anchored on one guessed frequency rather than evaluated from first principles.
## Thirteen hand-authored resonance_hz fields in frames.json would have been thirteen fabricated
## numbers wearing the catalog's authority; this is one fabricated number and one derivation, and
## the derivation is checkable even though the anchor is not.
const ARM_LENGTH_EXPONENT := 1.5

## THE ANCHOR, AND IT IS A GUESS. The first arm-bending mode of the reference 5" freestyle frame —
## a 110 mm arm carrying a 2207 and a 5x4.3x3, so 36.5 g at the tip.
##
## No source. There is no source. What can be said for it: blackbox spectra from 5" quads put
## frame and arm modes in the low hundreds of hertz, and 180 Hz sits in that band. What it buys is
## a sweep that lands in the interesting place — the reference build's 1x line crosses it at about
## 44% throttle and its blade-pass line crosses it at about 15%, so a builder sweeping the throttle
## meets both peaks in the range they actually fly in. That is a reason to believe the model is
## USEFUL and not a reason to believe it is RIGHT, and the two are being kept apart deliberately.
##
## Everything downstream is a ratio to this. Move it and every frame moves together.
## FRAME-100 A2: no longer used by `for_build`; kept for the raw-number scaling-law bench (`resonance_hz_for`) and `new()`.
const REFERENCE_RESONANCE_HZ := 180.0
const REFERENCE_ARM_M := 0.110
## 2207 (32 g) plus a 5x4.3x3 (4.5 g), which is what REFERENCE_RESONANCE_HZ is quoted for.
const REFERENCE_TIP_MASS_KG := 0.0365

## Modal damping, as a fraction of critical. GUESSED, but inside a published range rather than out
## of the air: carbon-fibre laminate itself is very lightly damped (loss factors of a fraction of a
## percent, zeta well under 0.01), while BOLTED assemblies — which is what a quad is, arms bolted
## through a plate — are conventionally taken at zeta 0.02 to 0.05 because the joints do most of
## the damping. 0.03 is the middle of that, and it puts Q = 1/(2*zeta) at about 17.
##
## This number decides how sharp the peak is and therefore how dramatic the sweep looks, so it is
## the one most tempting to tune for effect. It has not been.
const DEFAULT_DAMPING_RATIO := 0.03


# ---------------------------------------------------------------------------
# The forcing
# ---------------------------------------------------------------------------

## Residual imbalance mass of one prop, at the blade radius — the aircraft's default build quality.
##
## A BUILD QUALITY PROPERTY, NOT A PART PROPERTY, which is why it is a field here and adjustable
## through AssemblyTweaks rather than a spec on prop_5x43x3. The same prop out of the same bag is
## balanced or not depending on what happened to it, and a catalog entry claiming otherwise would
## be asserting something about an object nobody has measured.
##
## 20 mg is a decently balanced prop: a hobby balancer resolves down to a few milligrams, an
## out-of-the-box prop is typically a few tens, and a prop with a visible nick is hundreds. That
## span is the range the tweak offers.
##
## LOW BY DEFAULT, on the DEFAULT_NOISE_RAD_S precedent (gyro.gd): the stock aircraft must fly
## clean, and winding it up is how a builder learns what it does. At this default the reference
## build shakes its gyro by about half a degree per second at hover, which is below the sensor's
## own noise floor's practical significance and disturbs no existing test.
const DEFAULT_IMBALANCE_KG := 0.00002

## Blade passage, expressed as THE ROTATING IMBALANCE THAT WOULD PRODUCE THE SAME FORCE.
##
## It is not an imbalance — it is aerodynamic, and it acts at blades x rotation, not at rotation.
## But its magnitude scales with disc loading, which at fixed geometry goes as rpm^2, which is the
## same law m * r * omega^2 already expresses. So rather than introduce a SECOND unsourced
## amplitude scale with its own units and its own calibration, it is quoted in the units of the
## first. One free scale constant in this file instead of two, and the conversion is stated rather
## than buried.
##
## 30 mg-equivalent puts blade passage slightly above a well-balanced prop's 1x line, which is what
## makes it the floor a builder cannot balance away — the thing still there after the props are
## perfect. GUESSED, like everything else in this block.
const BLADE_PASS_EQUIVALENT_KG := 0.00003

## THE ONE FREE CONSTANT. How much angular rate the sensor reads per newton of forcing at an arm
## tip, off resonance and with no isolator.
##
## Physically it stands for the airframe's compliance and the modal shape that maps a tip force
## onto rotation at the stack — which is exactly the quantity no data exists for, so rather than
## pretend to derive it, it is set by choosing an OUTCOME: a decently balanced reference build
## should read about half a degree per second at hover (THIS FILE'S OWN STATED TARGET; tests/test_b5_damage_shake.gd's
## clean-shake floor of 0.5 deg/s is that target and nothing more), which is roughly what a clean 5" quad's
## blackbox trace shows.
##
## That is circular and it is stated as circular. What it is NOT is arbitrary in its consequences:
## every ratio in this file — between throttles, between frames, between a chipped prop and a good
## one, between a padded motor and a bare one — is set by the laws above and is untouched by this
## number. Change it and every reading scales together. It sets the units of the y-axis and
## nothing else, which is precisely why a bench built on this may show the SHAPE of a sweep and
## must not quote a figure.
## SENSOR_RESPONSE_RAD_S_PER_N now lives in rust/src/flight_law.rs.

## How much of an arm's shaking shows up on the YAW axis rather than on roll and pitch.
##
## An arm bends far more easily than it twists, so most of what the sensor sees is roll and pitch —
## but not all of it, and a model that put nothing on yaw would tell a builder that yaw D is free.
## 0.15 is a guess with no source; its only defence is that it is small and not zero.
## YAW_COUPLING now lives in rust/src/flight_law.rs.

## Four props balanced independently have NO phase relationship, and the model must not accidentally
## assert one. With every motor at the same rpm and the same starting phase, the four arms' roll
## contributions cancel exactly — a silent, physically meaningless null that would have made a
## hovering aircraft the quietest thing in the simulation.
##
## So the four start at fixed, deterministic, mutually irrational-ish offsets (golden-ratio spacing,
## which is the standard trick for "spread out and not commensurate"). Fixed rather than random
## because gyro.gd's "the same flight twice" guarantee is not negotiable and this model contains no
## RNG at all.
## PHASE_OFFSETS now lives in rust/src/flight_law.rs.


# ---------------------------------------------------------------------------
# The soft mount
# ---------------------------------------------------------------------------

## Soft-mount stiffness is now derived from published grommet specs (Shore A durometer, contact
## area, count) through `SoftMount` (src/propulsion/soft_mount.gd) — propulsion.md §5 and slice
## P8. The pre-P8 anchor `MOUNT_REFERENCE_HZ = 250 Hz` and its thickness reference are deleted;
## thickness enters through `k = E·A/t` where it always belonged, and the frequency is a
## computation with a citable formula rather than a guess.
##
## THE BATTERY PAD IS DELIBERATELY NOT IN THIS PATH (airframe gaps G1, `PadMount`). It isolates the
## pack, not the sensor, so its transmissibility does not multiply what the gyro reads. The seam for a
## soft-mounted STACK — the pad that would — is described at the top of pad_mount.gd: a second
## (f_n, ζ) pair into `FlightLaw.vibration_rate`'s params, which needs the Rust side to take it.
##
## Damping is still a guess and still lives in the isolator's own file: `SoftMount` owns the
## default. This file reads it through `SoftMount.damping_ratio_for()` so there is one
## source of truth for the number, not two that can disagree.


# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------

## Per motor, in MotorLayout.MOTOR_NAMES order. Pushed in by DroneCore every step, because the
## four are not equal while the aircraft is manoeuvring and that inequality is the signal.
var rpm := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])

var imbalance_kg := DEFAULT_IMBALANCE_KG
## B5: R1.1 prop damage as imbalance. A hit that costs a prop the fraction d of its thrust is taken to have
## knocked off the fraction d of ONE blade's mass, at DAMAGE_CHIP_RADIUS_FRAC of the radius: an extra 1x
## imbalance of d * prop_mass / blades * that fraction, per motor (set_damage). ESTIMATE: a chipped tip is
## the common case; nobody publishes mass-lost-per-thrust-lost.
const DAMAGE_CHIP_RADIUS_FRAC := 0.8
var prop_mass_kg := 0.0045
var damage_imbalance_kg := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
var blade_pass_kg := BLADE_PASS_EQUIVALENT_KG
var soft_mount_m := 0.0
## Optional per-mount overrides passed through to `SoftMount.compute`. Empty means the
## class-typical FPV grommet defaults soft_mount.gd owns; a future authored per-frame mount
## spec drops in here without touching any physics path.
var soft_mount_spec: Dictionary = {}
## The tip mass the mount is carrying (motor + prop, in kg). Set by `for_build`; the pad's
## own share is added inside `mount_hz()` from `SoftMount.compute` so there is one place the
## m_supported term is assembled.
var tip_load_kg := REFERENCE_TIP_MASS_KG
## 0 = not computed (modal gain exactly 1). Only `for_build` sets it, from the arm's section; a model with no build has no mode.
var resonance_hz := 0.0
## False when the arm is longer than FramePlausibility.ARM_MAX_MM (400 mm): the scaling law above is anchored on a 110 mm plate
## arm and has been checked no further than that edge, so a heavy tube arm (600 mm, 1 kg tip) would give a "2.8 Hz" that is an
## extrapolation, not a model. `resonance_hz` is still carried (the sim's modal gain reads a number), but nothing that SHOWS a
## frequency may show it while this is false: it says "outside model range" instead.
var in_model_range := true
## FRAME-100 A2: whether `resonance_hz` was computed from the arm's section, and when not, why (builder's words). A model made
## by `for_build` is never "computed" by the 180 Hz anchor; `new()` without a build is "not computed" (resonance_hz 0).
var mode_computed := false
var mode_reason := "no build, so no frame mode is computed"
## FrameMode.for_frame's whole answer for a plate arm (stiffness, breaking load, tier), {} for a tube arm.
var mode_numbers: Dictionary = {}
## Set only when the mode came from a tube arm's beam (TubeBeam): its tier (weakest input) and whether the bolted-root guess was used.
var tube_tier := ""
var tube_guessed_fixity := false
var damping_ratio := DEFAULT_DAMPING_RATIO
var blades := 3.0
var prop_radius_m := 0.0635

## Body-frame direction each motor's arm-bending shows up along, and the sign its torsion puts on
## yaw. Precomputed from the geometry once, because it is fixed for the airframe and recomputing a
## cross product four times per sample at 1 kHz is the kind of thing that turns a sim into a
## slideshow.
var _axis: Array[Vector3] = []
var _axis_packed := PackedVector3Array()
var _yaw_sign := PackedFloat64Array([1.0, -1.0, -1.0, 1.0])

## Integrated, not computed from t. A signal whose frequency follows rpm cannot be written as
## sin(2*pi*f*t): the moment the throttle moves, f changes and the phase jumps, which would put a
## broadband click into the gyro every time a motor changed speed. Integrating d(phase) = 2*pi*f*dt
## keeps it continuous through any throttle input, which is the whole reason this is a stateful
## object rather than a function of time.
var _phase := PackedFloat64Array([0.0, 0.0, 0.0, 0.0])
var _last_t := 0.0


## Rotor count (the build's geometry; four for the quad). Every per-motor array is this long.
var _n := 4
var _arm_m := REFERENCE_ARM_M


func _init(p_arm_m: float = REFERENCE_ARM_M, geometry: MotorGeometry = null) -> void:
	_arm_m = p_arm_m
	set_geometry(geometry)


## An aircraft's vibration, from the aircraft. THE ONE PLACE a build becomes a vibration model.
static func for_build(build: Build) -> VibrationModel:
	var model := VibrationModel.new(build.arm_m, build.geometry)
	var geometry := build.prop_geometry()
	model.blades = geometry.blades
	model.prop_radius_m = geometry.diameter_m * 0.5
	model.soft_mount_m = float(build.assembly_value("soft_mount_m"))
	model.soft_mount_spec = soft_mount_spec_for(build)
	model.tip_load_kg = tip_mass_kg_for(build)
	# P8: the pad's own mass lands at the arm tip and lowers the mode. Zero when no mount is
	# fitted, so the reference build's resonance is bit-identical to pre-P8.
	var mount_mass := SoftMount.mount_mass_kg(model.soft_mount_m, model.soft_mount_spec)
	# FRAME-100 A2: the mode is COMPUTED from the arm's section (FrameMode / ArmBeam) and never taken from the 180 Hz anchor.
	# A frame without the published inputs gets resonance_hz 0 (the modal gain is then exactly 1: no ringing is added) and
	# `mode_reason` saying why; nothing here falls back to REFERENCE_RESONANCE_HZ.
	model.resonance_hz = 0.0
	model.mode_computed = false
	model.in_model_range = true
	if TubeBeam.applies(build.frame):
		# A TUBE arm: its mode comes from the section, the joints and the lumped masses (tube-arm T2), with a tier.
		model.mode_reason = FrameMode.WHY_TUBE
		var tube := TubeBeam.analyse(ArmSection.free_of_frame(build.frame), FrameMaterials.load_default(), tube_tip_mass_kg(build) + mount_mass * float(build.motors_per_arm()))
		if float(tube["resonance_hz"]) > 0.0:
			model.resonance_hz = float(tube["resonance_hz"])
			model.mode_computed = true
			model.mode_reason = ""
			model.tube_tier = String(tube["tier"])
			model.tube_guessed_fixity = bool(tube["root_fixity_guess"])
	else:
		var mode := FrameMode.for_frame(build.frame, build.arm_m, model.tip_load_kg + mount_mass)
		model.mode_computed = bool(mode["computed"])
		model.mode_reason = str(mode["reason"])
		model.resonance_hz = float(mode["hz"])
		model.mode_numbers = mode
	model.imbalance_kg = float(build.assembly_value("prop_imbalance_g")) / 1000.0
	var pm := float(build.propeller.get("mass_g", 0.0)) / 1000.0
	if pm > 0.0:
		model.prop_mass_kg = pm
	return model


## B5: per-motor prop damage (DroneCore.prop_damage, 0..1) into extra 1x imbalance. See DAMAGE_CHIP_RADIUS_FRAC.
func set_damage(damage: PackedFloat64Array) -> void:
	for i in mini(_n, damage.size()):
		damage_imbalance_kg[i] = clampf(damage[i], 0.0, 1.0) * prop_mass_kg / maxf(blades, 1.0) * DAMAGE_CHIP_RADIUS_FRAC


## What hangs off the end of one arm: the motor and its prop. Both masses are published, which is
## what lets the frame mode depend on the build rather than only on the frame. The soft-mount's
## own mass (P8) is added by `for_build` on top of this — kept separate so a bench that sweeps
## motor mass at fixed mount hardware still gets the answer it asked for.
static func tip_mass_kg_for(build: Build) -> float:
	return tip_mass_kg(build.motor, float(build.propeller.get("mass_g", 0.0)))


## What hangs off one TUBE arm: a coaxial arm carries two motors and two props. (The plate law below keeps one motor, as its
## scale was set.)
static func tube_tip_mass_kg(build: Build) -> float:
	return tip_mass_kg_for(build) * float(build.motors_per_arm())


## THE ONE TIP-MASS FUNCTION (slice SM4): a motor record and the grams of propeller on its shaft, in
## kilograms. `tip_mass_kg_for` is a call of it and so is the Propulsion room's `mount_hz`, which is
## what makes the room's mount frequency and this model's the same number for the same build rather
## than two expressions that happen to agree today.
##
## The propeller is taken as GRAMS and not as a record because the room's blade is a
## `PropellerDocument`, whose mass is `published_mass_g`, and a record assembled only to be read back
## here would be a second place a prop's mass lives. The sum is the pre-SM4 expression verbatim, in
## the same order, so every pinned resonance stays bit-identical.
##
## The pad's own mass is deliberately NOT in here, and the SM4 audit's "two tip masses" was a
## misreading worth stating: both callers hand this to `SoftMount`, which adds the grommet stack's
## share inside `compute` for the MOUNT mode, and `for_build` adds it separately for the FRAME mode.
## The room and the model never disagreed about the grommet; they disagreed about which pad (the
## room kept its own, started at zero) and would have about which spec.
static func tip_mass_kg(motor: Dictionary, prop_mass_g: float) -> float:
	return (float(motor.get("mass_g", 0.0)) + prop_mass_g) / 1000.0


## The grommet spec this build's pad is made of, for `SoftMount`. One function so the Propulsion room
## and `for_build` cannot hand `SoftMount` two different pads.
##
## SM2: the fitted `Build.mount`, read through `SoftMount.spec_from_part` — which names any field the
## part left out, so an incomplete mount is REFUSED (f_n INF, `insufficient_data:missing_*`) rather
## than quietly completed from the defaults. No mount fitted is the empty spec, the class-typical
## 60A grommet every build has run since P8, so `mount_id = ""` is bit-identical to before SM2.
static func soft_mount_spec_for(build: Build) -> Dictionary:
	if build == null or build.mount.is_empty():
		return {}
	return SoftMount.spec_from_part(build.mount)


## The frame's first arm-bending mode — the scaling law at the top of this file, anchored on
## REFERENCE_RESONANCE_HZ. Static and takes raw numbers so a bench can sweep it without a Build.
static func resonance_hz_for(arm_m: float, tip_kg: float) -> float:
	return FlightLaw.resonance_hz_for(arm_m, tip_kg)

## A single-degree-of-freedom mode's magnitude response to forcing at `hz`:
##
##     |H(r)| = 1 / sqrt( (1 - r^2)^2 + (2 zeta r)^2 ),   r = f / f_n
##
## Unity well below the mode, 1/(2 zeta) exactly ON it, and falling as 1/r^2 above. The unity at
## DC matters: it means this term AMPLIFIES and never attenuates the forcing, so a build whose
## harmonics all miss the mode reads exactly what the forcing alone would give, and the resonance
## is visible as an addition rather than baked into every number.
static func modal_gain(hz: float, res_hz: float, zeta: float) -> float:
	return FlightLaw.modal_gain(hz, res_hz, zeta)

## The natural frequency of the fitted soft-mount pad, or INF when there is no pad — which makes
## transmissibility exactly 1 below, with no branch for "bare" anywhere else.
##
## P8: computed by `SoftMount.f_n_hz` from Shore A durometer, contact area and grommet count
## through Gent's correlation. Thickness is still the builder's tweak; it enters through the
## `k = E·A/t` denominator where it belongs, not through a scaling law anchored on 250 Hz.
func mount_hz() -> float:
	return SoftMount.f_n_hz(soft_mount_m, tip_load_kg, soft_mount_spec)


## What fraction of the forcing at `hz` the pad passes through to the frame:
##
##     T(r) = sqrt( (1 + (2 zeta r)^2) / ((1 - r^2)^2 + (2 zeta r)^2) ),   r = f / f_mount
##
## THE PAD IS NOT A FREE WIN, and this formula is why. Below r = sqrt(2) an isolator AMPLIFIES —
## it passes more through than no pad at all, peaking hard at its own natural frequency — and only
## above sqrt(2) does it start to isolate. That is real, it is the reason soft mounts are chosen
## for a frequency rather than for softness, and it is a thing a builder can now discover by
## fitting a pad and watching the wrong harmonic get worse.
##
## `zeta` is NAN by default, which means "the ratio this mount's spec carries". Pass a number to
## read the same curve at a STATED damping ratio — the parameter exists so that reading the curve
## at another zeta needs no write. See `mount_transmissibility_at`.
func mount_transmissibility(hz: float, zeta: float = NAN) -> float:
	var f_n := mount_hz()
	if not is_inf(f_n) and is_nan(zeta):
		zeta = SoftMount.damping_ratio_for(soft_mount_spec)
	return FlightLaw.mount_transmissibility(hz, f_n, zeta)

## The same curve, read at a STATED damping ratio rather than at the spec's.
##
## An EXTRACTION, not a second formula: it threads a zeta into the same function, so there is
## exactly one transmissibility in this codebase. P10e's vibration overlay uses it to draw the hump
## as a band across the published damping range — soft_mount.gd's `DAMPING_RATIO_LOW`/`HIGH` —
## because the height of that hump is a guess and the overlay has to say so with more than a
## caption.
##
## It is a READ, and it stays one. An earlier version set `soft_mount_spec`, called the formula and
## restored the field; a caller holding the sim's live model — or any re-entrancy — would have read
## the band's zeta out of an object that is supposed to describe the fitted pad. A query that writes
## is a torn read waiting to be found, so the ratio travels as an argument instead.
func mount_transmissibility_at(hz: float, zeta: float) -> float:
	return mount_transmissibility(hz, zeta)


## WHY `mount_hz()` said what it said: "computed", "no_mount", or "insufficient_data:<reason>".
##
## An EXTRACTION of the argument list `mount_hz()` already assembles, named because a reader of
## the vibration path needs the tier and must not rebuild the three arguments itself — a caller
## passing a different tip mass would get a tier describing a mount that is not the one fitted.
## `SoftMount.f_n_hz` returns INF for a mount that is absent AND for one whose spec it declined
## to read, and this is the only thing that tells those two apart.
func mount_tier() -> String:
	return String(SoftMount.compute(soft_mount_m, tip_load_kg, soft_mount_spec)["tier"])


## Adopts the powertrain's current motor speeds. Called by DroneCore every step: the four rpms are
## the model's only input, and the fact that they differ under manoeuvre is what makes the output a
## beating signal rather than a single sine.
func set_rpm(motor_rpm: PackedFloat64Array) -> void:
	# Geometry order — the powertrain's array, no string lookup needed.
	for i in mini(_n, motor_rpm.size()):
		rpm[i] = motor_rpm[i]


## The body-axis angular rate the airframe is shaking the sensor with at this instant, rad/s.
##
## Called once per SENSOR SAMPLE (see vibration_source.gd), so anything here above the sensor's
## Nyquist folds down on its own — which is exactly what happens to blade passage at high throttle
## on a 1 kHz gyro, and is a real reason firmware runs gyros faster than the loop.
## mount_hz() and its damping ratio, kept until the pad's inputs change. SoftMount.compute builds a dictionary and
## this ran once per gyro sample (1 kHz) with the same four inputs every time.
var _mount_f_n := INF
var _mount_zeta := 0.0
var _mount_key_m := NAN
var _mount_key_tip := NAN
var _mount_key_spec: Dictionary = {}
var _mount_valid := false


func _refresh_mount_terms() -> void:
	if _mount_valid and soft_mount_m == _mount_key_m and tip_load_kg == _mount_key_tip \
			and soft_mount_spec == _mount_key_spec:
		return
	_mount_key_m = soft_mount_m
	_mount_key_tip = tip_load_kg
	_mount_key_spec = soft_mount_spec.duplicate(true)
	_mount_f_n = mount_hz()
	_mount_zeta = 0.0 if is_inf(_mount_f_n) else SoftMount.damping_ratio_for(soft_mount_spec)
	_mount_valid = true


func angular_rate_at(t_s: float) -> Vector3:
	var dt := t_s - _last_t
	_last_t = t_s
	# The pad's two numbers are pure functions of the fitted mount, so they are read once here
	# rather than once per harmonic per motor; the forcing loop itself is FlightLaw.vibration_rate.
	_refresh_mount_terms()
	var f_n := _mount_f_n
	var zeta := _mount_zeta
	var r := FlightLaw.vibration_rate(dt, rpm, _phase, _axis_packed, _yaw_sign,
		PackedFloat64Array([prop_radius_m, blades, imbalance_kg, blade_pass_kg, resonance_hz,
			damping_ratio, f_n, zeta]))
	# A damaged prop's extra 1x line: the law is linear in imbalance mass, so it is the same law again for
	# that motor alone with only the extra mass, at the same phases (the returned phases are discarded).
	for i in _n:
		if damage_imbalance_kg[i] > 0.0:
			var only := PackedFloat64Array()
			only.resize(_n)
			only[i] = rpm[i]
			var e := FlightLaw.vibration_rate(dt, only, _phase.duplicate(), _axis_packed, _yaw_sign,
				PackedFloat64Array([prop_radius_m, blades, damage_imbalance_kg[i], 0.0, resonance_hz,
					damping_ratio, f_n, zeta]))
			r[0] += e[0]
			r[1] += e[1]
			r[2] += e[2]
	for i in _n:
		_phase[i] = r[3 + i]
	return Vector3(r[0], r[1], r[2])

## R2.3: the airframe's vibration as TONES, for the camera mount. Each motor contributes a 1x
## (imbalance) and a blade-pass line; for each, `hz` and `angle` — the body-axis rotation (rad) that
## line holds the frame at RIGHT NOW (the model's own current phase). A READ: no phase advances.
##
## Why tones and not the sampled rate: the camera shake is a displacement, the integral of the rate,
## and integrating 1 kHz samples of a 1450 Hz line integrates the ALIAS (vibration_source.gd). Per tone
## it is exact: a rate A sin(h(theta + phi)) has angle -(A / omega) cos(...), and cos(x) = sin(x + pi/2),
## so the angle is -(1 / omega) times the SAME law evaluated with theta advanced by pi / (2h). The law is
## FlightLaw.vibration_rate itself (dt = 0, one motor, one harmonic's mass), so there is one forcing law.
func tone_angles(advance_rad: float = 0.0) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var f_n := mount_hz()
	var zeta := 0.0 if is_inf(f_n) else SoftMount.damping_ratio_for(soft_mount_spec)
	for i in _n:
		var hz := rpm[i] / 60.0
		if hz <= 0.0:
			continue
		for h: float in [1.0, blades]:
			var only := PackedFloat64Array()
			only.resize(_n)
			only[i] = rpm[i]
			var ph := _phase.duplicate()
			ph[i] += PI / (2.0 * h) + advance_rad / h
			var imb := imbalance_kg + damage_imbalance_kg[i] if h == 1.0 else 0.0
			var bp := blade_pass_kg if h != 1.0 else 0.0
			var r := FlightLaw.vibration_rate(0.0, only, ph, _axis_packed, _yaw_sign,
				PackedFloat64Array([prop_radius_m, blades, imb, bp, resonance_hz, damping_ratio, f_n, zeta]))
			var w := TAU * hz * h
			out.append({"hz": hz * h, "angle": -Vector3(r[0], r[1], r[2]) / w})
	return out


## Back to t = 0 with every phase where it started. Gyro.reset() calls this, and without it a
## respawn would continue the previous flight's shake — which would break "the same flight twice"
## from a place nobody would think to look.
func reset() -> void:
	_last_t = 0.0
	for i in _n:
		_phase[i] = 0.0
		damage_imbalance_kg[i] = 0.0


## The direction each arm's bending shows up along, in body axes.
##
## An arm is far more compliant in BENDING (out of the frame's plane) than in its own plane, so the
## response to a tip force is taken along the vertical, and the rotation that produces is
## r x y_hat for that arm's position — normalised, because the magnitude is already carried by
## SENSOR_RESPONSE_RAD_S_PER_N and having it here too would make the compliance constant
## secretly depend on arm length.
##
## This is the least defensible geometric choice in the file. The honest alternative was a full
## modal shape, which needs data that does not exist; this at least makes the four arms point in
## four different directions, which is what stops the model collapsing into one sine.
func rotor_count() -> int:
	return _n


func set_geometry(geometry: MotorGeometry) -> void:
	var g := MotorLayout.geometry_for(geometry)
	_n = g.count
	rpm.resize(_n)
	damage_imbalance_kg.resize(_n)
	_phase.resize(_n)
	_yaw_sign = g.spins.duplicate()
	_axis.clear()
	for r in g.positions_at(_arm_m):
		var bending := r.cross(Vector3(0.0, 1.0, 0.0))
		_axis.append(bending.normalized() if bending.length() > 0.0 else Vector3.ZERO)
	_axis_packed = PackedVector3Array(_axis)
