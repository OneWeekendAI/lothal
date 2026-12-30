//! Motors, propellers and the pack — the electro-mechanical half of the simulation, with no
//! rigid body anywhere in it. Ported from src/sim/powertrain.gd, golden cross-checked before
//! the GDScript was deleted.
//!
//! The split exists because a bench and a flight need exactly the same electrical model and
//! share nothing else. DroneCore (GDScript, unported) adds the flight half to the SAME
//! Observables instance, so consumers never learn which half produced what.
//!
//! Observables stays GDScript (design §4.3): this class writes into it once per publish(),
//! once per step — never per consumer read. HUD, RotorSynth and FlightRecorder read pure
//! GDScript with zero FFI.
//!
//! Across FFI, `motor_rpm` (a Dictionary keyed "M1".."M4" in the original) is a
//! PackedFloat64Array indexed 0..3 in MotorLayout.MOTOR_NAMES order, and `step()` takes the
//! throttle commands as the same shape.

use godot::prelude::*;

use crate::battery::BatteryModel;
use crate::bemt_ratios::BemtRatios;
use crate::motor::MotorModel;
use crate::propeller::PropellerModel;

/// `prime` stops when a step moves the pack voltage less than this, or after PRIME_MAX_STEPS.
const PRIME_TOLERANCE_V: f64 = 1.0e-9;
const PRIME_MAX_STEPS: usize = 200;

#[derive(GodotClass)]
#[class(no_init, base=RefCounted)]
pub struct Powertrain {
    #[var]
    pub motor_model: Gd<MotorModel>,
    #[var]
    pub battery: Gd<BatteryModel>,
    #[var]
    pub k_t: f64,
    #[var]
    pub k_q: f64,
    #[var]
    pub motor_max_amps: f64,
    /// The RPM at which a motor draws motor_max_amps with the fitted prop — a FIXED reference
    /// (KV x the voltage the amp figure was measured at), never the live RPM ceiling.
    #[var]
    pub rated_rpm: f64,
    #[var]
    pub pole_pairs: f64,
    #[var]
    pub blades: f64,
    #[var]
    pub prop_radius_m: f64,
    /// Prop pitch. Carried for the panels and the audio, and required at construction rather than
    /// settable afterwards: a powertrain that flew with an unset pitch would silently be the
    /// static model, which is the one failure the forward-flight slice exists to make impossible.
    #[var]
    pub prop_pitch_m: f64,
    /// The BEMT forward-flight ratio surface for the fitted propeller (P6's closure,
    /// bemt_ratios.rs). Since this landed, `PropellerModel::thrust_factor` and `power_factor` —
    /// the linear-C_T rule of thumb and the Glauert-plus-FIGURE_OF_MERIT construction — are
    /// deleted, and forward flight reaches the tick through blade-element theory on the blade's
    /// own planform.
    ///
    /// Required at construction, and for exactly `prop_pitch_m`'s reason: a powertrain handed no
    /// surface would fly the static model with total confidence. A bench pays nothing for
    /// carrying it — `for_prop` is cached, and every read short-circuits to 1.0 at zero velocity.
    pub forward_ratios: Gd<BemtRatios>,
    /// The air this powertrain is running in — a property of the FIELD, handed in by whoever
    /// built it (labs-and-sim.md §1). Required at construction for exactly prop_pitch_m's reason:
    /// a powertrain that flew with an unset density would silently be a sea-level powertrain, and
    /// on a 3500 m field that is a 36% error in thrust reported with total confidence.
    ///
    /// A bench runs at the selected field's air too. A thrust stand is in the same garage, in the
    /// same atmosphere, as the flying — a bench that reported sea-level thrust while the flight
    /// model used the field's would be two answers to one question.
    #[var]
    pub air_density_kgm3: f64,
    /// MotorLayout.MOTOR_NAMES order (M1..M4). Was a Dictionary in the GDScript; the array is
    /// the same storage the cross-check verified against before the twin was deleted.
    #[var]
    pub motor_rpm: PackedFloat64Array,
    #[var]
    pub last_voltage_v: f64,
    #[var]
    pub last_current_total_a: f64,
    /// The supply voltage `last_current_total_a` was computed at: the voltage at the START of the
    /// last step (or the primed voltage). A DC motor's PACK current is duty x winding current and
    /// the duty depends on the supply, so publish() must price each motor's current at this
    /// voltage, not at the post-step sagged `last_voltage_v`, or the per-motor currents stop
    /// summing to the pack current they were drawn as (2026-11-03: 40.9 A vs 39.7 A).
    #[var]
    pub current_supply_v: f64,
    /// SR1. True once the pack has been at or under its per-cell cutoff (sag included) for
    /// `cutoff_hold_s`: the ESC low-voltage cutoff. Latched, and every motor command reads 0 after.
    /// Only ever set when the battery's `cutoff_enabled` is on (field realism).
    #[var]
    pub cutoff_latched: bool,
    /// SR1. Seconds under cutoff before the latch (a real ESC rides out a punch-out dip).
    /// ESTIMATED, 0.5 s.
    #[var]
    pub cutoff_hold_s: f64,
    #[var]
    pub cutoff_low_s: f64,
    /// The aircraft's velocity in the BODY frame as of the last step, kept so publish() can be
    /// idempotent: it recomputes reaction torque and per-motor current from stored state, and
    /// those are now functions of airspeed as well as rpm. Vector3::ZERO on a bench, for ever,
    /// which is the static path exactly (PropellerModel's forward-flight block).
    #[var]
    pub last_body_velocity_mps: Vector3,
    /// SR1.5: thrust fraction lost by the rear rotor pair at equal rpm in forward flight (0 = off). The pair
    /// downstream is decided by the body velocity: flying nose-first (-Z) the rear pair is M1 and M3.
    #[var]
    pub rear_thrust_loss: f64,
    /// Per-motor fore/aft side from the geometry: +1 rear (body +Z), -1 front, 0 on the centreline (in nobody's
    /// wake). Empty = the quad pattern (even index = rear). Set by `set_rear_flags`.
    rear_flags: Vec<i8>,
    /// R1.5: the vortex-ring thrust fluctuation is drawn when true (default). Off exists so a test can prove the
    /// fluctuation, rather than the mean deficit, is what a check reads.
    #[var]
    pub vrs_fluctuation_on: bool,
    /// R1.5: one low-passed unit-variance noise state and one xorshift stream per rotor, seeded from a constant so a
    /// run is repeatable and the four rotors are independent.
    vrs_noise: Vec<f64>,
    vrs_rng: Vec<u64>,
    /// Number of motors (thrusters). 4 unless `set_motor_count` says otherwise.
    motor_count: usize,
    /// The published observables layer. Created here and shared with DroneCore when one wraps
    /// this — exactly one instance per simulation, bench or flight.
    #[var]
    pub observables: Gd<godot::classes::RefCounted>,
    /// SR1: constant electrical load of everything that is not a motor (flight controller, video
    /// transmitter, receiver, camera, GPS, payload), watts. Drawn from the pack at the live voltage.
    /// 0 = the pre-SR1 aircraft. Build sets it from labelled per-part defaults, all estimated.
    #[var]
    pub avionics_w: f64,
    /// SR1: the motor thermal model is in the loop when true (see `set_thermal`).
    #[var]
    pub thermal_on: bool,
    /// Air temperature the motors shed heat into, C.
    #[var]
    pub ambient_c: f64,
    /// Lumped winding + stator temperature and bell temperature, C. One lump for the four motors:
    /// they carry near-equal loads in steady flight (named simplification).
    #[var]
    pub winding_c: f64,
    #[var]
    pub bell_c: f64,
    /// Copper temperature coefficient of resistance, per K. Published: 0.00393 (annealed copper).
    #[var]
    pub rm_alpha_per_k: f64,
    pub th_c_stator: f64,
    pub th_c_bell: f64,
    pub th_g_cond: f64,
    pub th_mass_g: f64,
    pub th_stator_d_mm: f64,
    pub th_stator_h_mm: f64,
    pub th_acc_s: f64,
    /// Heat shed by one motor's winding at the last thermal update, W (for the panels and tests).
    #[var]
    pub last_motor_loss_w: f64,
    /// R1.4. Mean winding current of ONE motor over the last step, per motor, A (signed; negative
    /// is ESC braking). Only meaningful while the motor's dynamics are on; the thermal path reads it.
    #[var]
    pub motor_winding_a: PackedFloat64Array,
    /// R1.4. Pack-side current each thruster drew over the last step, A (what publish() reports
    /// per motor while dynamics are on, so the per-motor figures still sum to the pack current).
    #[var]
    pub motor_pack_a: PackedFloat64Array,
}

impl Powertrain {
    /// Heat the winding and stator shed, W per motor, averaged over the four, then one two-lump
    /// step every 50 ms (the lumps' time constants are minutes, so 20 Hz is exact enough and keeps
    /// the 1 kHz tick cheap). Winding resistance follows the winding temperature on the next tick.
    fn thermal_update(&mut self, thrusts: &[f64], v_axial: f64, v_edge: f64, dt: f64) {
        self.th_acc_s += dt;
        if self.th_acc_s < 0.05 {
            return;
        }
        let step_dt = self.th_acc_s;
        self.th_acc_s = 0.0;
        let (kv, rm, io, io_v, count, scale) = {
            let mm = self.motor_model.bind();
            (mm.kv, mm.dc_rm_ohm, mm.dc_io_a, mm.dc_io_v, mm.dc_count.max(1.0), mm.rm_temp_scale)
        };
        if rm <= 0.0 || kv <= 0.0 {
            return;
        }
        let dynamics = self.motor_model.bind().dynamics_on();
        let mut loss = 0.0;
        let mut rpm_sum = 0.0;
        let mut thrust_sum = 0.0;
        for i in 0..self.motor_count {
            let rpm = self.motor_rpm[i];
            let ratio = self.forward_ratios.bind().power_ratio(rpm, v_axial, v_edge);
            let i_w = if dynamics {
                // F10: the dynamic winding current is already the loaded one (step_dynamic_loaded).
                self.motor_winding_a[i]
            } else {
                self.motor_model.bind().dc_current_at_rpm(rpm) / count * ratio
            };
            loss += i_w * i_w * rm * scale
                + crate::motor::io_impl(io, io_v, kv, rpm) * rpm / kv;
            rpm_sum += rpm;
            thrust_sum += thrusts[i];
        }
        let inv_n = 1.0 / self.motor_count as f64;
        loss *= inv_n;
        rpm_sum *= inv_n;
        thrust_sum *= inv_n;
        self.last_motor_loss_w = loss;
        let area = std::f64::consts::PI * self.prop_radius_m * self.prop_radius_m;
        let wash = (thrust_sum.max(0.0) / (2.0 * self.air_density_kgm3.max(0.1) * area.max(1e-9))).sqrt();
        let g_air = MotorModel::air_conductance_w_per_k(self.th_mass_g, rpm_sum);
        let g_stator = MotorModel::stator_air_conductance_w_per_k(self.th_stator_d_mm, self.th_stator_h_mm, wash);
        let (tw, tb) = crate::motor::two_lump_step_amb(self.winding_c, self.bell_c, loss, self.th_c_stator,
            self.th_c_bell, self.th_g_cond, g_air, g_stator, step_dt, self.ambient_c);
        self.winding_c = tw;
        self.bell_c = tb;
        self.apply_rm_temperature();
    }

    /// R1.4. Re-derives the dynamic path's stored per-motor currents from the stored rpm, as the
    /// steady (no transient) figures: used wherever rpm is placed rather than integrated (prime,
    /// set_motor_rpm_at), so a republish stays idempotent and consistent.
    fn sync_dynamic_currents_to_rpm(&mut self) {
        let (count, dynamics) = {
            let mm = self.motor_model.bind();
            (mm.dc_count.max(1.0), mm.dynamics_on())
        };
        if !dynamics {
            return;
        }
        let (v_axial, v_edge) = self.airspeed_components();
        for i in 0..self.motor_count {
            let rpm = self.motor_rpm[i];
            let ratio = self.forward_ratios.bind().power_ratio(rpm, v_axial, v_edge);
            // F10: placed rpm, so the steady winding current at this airspeed's load (as step_dynamic_loaded holds it).
            self.motor_winding_a[i] = self.motor_model.bind().dc_current_at_rpm(rpm) / count * ratio;
            self.motor_pack_a[i] = self.current_at_rpm_on(rpm, self.current_supply_v) * ratio;
        }
    }

    fn make_observables() -> Gd<godot::classes::RefCounted> {
        let mut loader = godot::classes::ResourceLoader::singleton();
        let resource = loader
            .load("res://src/sim/observables.gd")
            .expect("observables.gd should load");
        let mut script: Gd<godot::classes::GDScript> = resource
            .try_cast::<godot::classes::GDScript>()
            .expect("loaded resource should be a GDScript");
        script
            .instantiate(&[])
            .try_to::<Gd<godot::classes::RefCounted>>()
            .expect("instantiated script should be a RefCounted")
    }

    /// The stored body velocity split into the two components the propeller model asks for.
    /// Thrust is along body +Y (physics.md §1), so `.y` IS the axial component — positive when
    /// climbing or leaning into forward flight, which is the direction that unloads the prop.
    ///
    /// All four rotors are given the same velocity. A rotating aircraft has a different local
    /// velocity at each rotor and in a fast roll that difference is real; carrying it would need
    /// the rotor POSITIONS in here, which are the mass model's business and not the electrical
    /// model's. Named as a simplification rather than left to be discovered.
    /// Motor index (M1..M4 = 0..3) sits in the wake of the pair ahead of it. Nose is -Z; M1 and M3 are the rear
    /// pair (+Z). Flying forward (body velocity -Z) the rear pair is downstream; backwards, the front pair.
    fn is_downstream(&self, i: usize) -> bool {
        let flag = self.rear_flags.get(i).copied();
        Self::downstream_for(flag, i, self.last_body_velocity_mps.z)
    }

    /// Pure rule behind `is_downstream`. `flag` is the geometry side (+1 rear, -1 front, 0 centreline); `None`
    /// falls back to the quad pattern (M1/M3 rear = even index). Flying forward (vz < 0) the rear rotors sit in
    /// the wake; backwards (vz > 0) the front ones do; a centreline rotor is in neither.
    fn downstream_for(flag: Option<i8>, i: usize, vz: f32) -> bool {
        let side = flag.unwrap_or(if i % 2 == 0 { 1 } else { -1 });
        match side {
            1 => vz < 0.0,
            -1 => vz > 0.0,
            _ => false,
        }
    }

    /// R1.5: the multiplicative vortex-ring thrust fluctuation for rotor `i` this tick. 1.0 outside the band.
    /// A first-order low-pass at `VRS_FLUCT_HZ` on unit-variance noise, scaled by `VRS_FLUCT_RMS` times the band and
    /// forward-clearing weight, so the RMS is 10 percent at the peak and fades to zero at the band edges. The exact
    /// discretisation keeps the stationary variance at one for any dt.
    fn vrs_fluctuation(&mut self, i: usize, rpm: f64, v_axial: f64, v_edge: f64, dt: f64) -> f64 {
        if !self.vrs_fluctuation_on {
            return 1.0;
        }
        let w = self.forward_ratios.bind().vrs_weight(rpm, v_axial, v_edge);
        if w <= 0.0 {
            return 1.0;
        }
        let mut sum = 0.0;
        for _ in 0..12 {
            let mut x = self.vrs_rng[i];
            x ^= x >> 12;
            x ^= x << 25;
            x ^= x >> 27;
            self.vrs_rng[i] = x;
            sum += (x.wrapping_mul(0x2545_F491_4F6C_DD1D) >> 11) as f64 / (1u64 << 53) as f64;
        }
        let g = sum - 6.0;
        let a = (-std::f64::consts::TAU * crate::bemt_ratios::VRS_FLUCT_HZ * dt).exp();
        self.vrs_noise[i] = a * self.vrs_noise[i] + (1.0 - a * a).sqrt() * g;
        (1.0 + crate::bemt_ratios::VRS_FLUCT_RMS * w * self.vrs_noise[i]).max(0.0)
    }

    /// Seed of motor `i`'s vortex-ring noise stream. Indices 0..3 are the historical constants (quads stay
    /// bit-identical); beyond that a splitmix64 of the index, never zero.
    fn vrs_seed(i: usize) -> u64 {
        const FIRST: [u64; 4] = [0x9E37_79B9_7F4A_7C15, 0xBF58_476D_1CE4_E5B9, 0x94D0_49BB_1331_11EB, 0xD6E8_FEB8_6659_FD93];
        if i < 4 {
            return FIRST[i];
        }
        let mut z = (i as u64).wrapping_mul(0x9E37_79B9_7F4A_7C15).wrapping_add(0x9E37_79B9_7F4A_7C15);
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^= z >> 31;
        if z == 0 { 0x9E37_79B9_7F4A_7C15 } else { z }
    }

    fn airspeed_components(&self) -> (f64, f64) {
        let v = self.last_body_velocity_mps;
        let axial = v.y as f64;
        let edge = ((v.x as f64) * (v.x as f64) + (v.z as f64) * (v.z as f64)).sqrt();
        (axial, edge)
    }
}

#[godot_api]
impl Powertrain {
    #[func]
    fn create(motor_model: Gd<MotorModel>, k_t: f64, k_q: f64, battery: Gd<BatteryModel>,
              motor_max_amps: f64, rated_rpm: f64, pole_pairs: f64, blades: f64,
              prop_radius_m: f64, prop_pitch_m: f64, air_density_kgm3: f64,
              blade_chord_mm: PackedFloat64Array,
              #[opt(default = &PackedFloat64Array::new())] blade_twist: PackedFloat64Array) -> Gd<Self> {
        Self::create_with_guard(motor_model, k_t, k_q, battery, motor_max_amps, rated_rpm,
            pole_pairs, blades, prop_radius_m, prop_pitch_m, air_density_kgm3,
            blade_chord_mm, 0.0, blade_twist)
    }

    /// Switches the motor thermal model on (SR1). Masses in grams, from the motor part record; the
    /// copper / stator-iron / bell split is ESTIMATED (outrunner class-typical: copper 20 %, stator
    /// iron 40 % incl. base and shaft, bell `bell_g`), so every figure is a field the caller can
    /// override by passing different masses. `ambient_c` is the air and the starting temperature.
    #[func]
    fn set_thermal(&mut self, motor_mass_g: f64, copper_g: f64, stator_g: f64, bell_g: f64,
                   stator_d_mm: f64, stator_h_mm: f64, ambient_c: f64) {
        self.th_c_stator = MotorModel::thermal_mass_j_per_k(copper_g, stator_g);
        self.th_c_bell = MotorModel::bell_thermal_mass_j_per_k(bell_g);
        self.th_g_cond = MotorModel::bell_conduction_w_per_k(motor_mass_g);
        self.th_mass_g = motor_mass_g;
        self.th_stator_d_mm = stator_d_mm;
        self.th_stator_h_mm = stator_h_mm;
        self.ambient_c = ambient_c;
        self.winding_c = ambient_c;
        self.bell_c = ambient_c;
        self.thermal_on = true;
        self.th_acc_s = 0.0;
        self.apply_rm_temperature();
    }

    fn apply_rm_temperature(&mut self) {
        let scale = 1.0 + self.rm_alpha_per_k * (self.winding_c - 25.0);
        self.motor_model.bind_mut().rm_temp_scale = scale.max(0.5);
    }

    /// What the flight tick reads for thrust at this airspeed, so a test can ask the powertrain
    /// itself rather than a second surface built beside it.
    #[func]
    fn set_interference_loss(&mut self, loss: f64) {
        self.forward_ratios.bind_mut().interference_loss = loss;
    }

    /// SR1.5 (OPT-IN, not the default: see SR_TRACKER). The rear-rotor loss as a per-rotor THRUST loss at equal rpm.
    /// The mean power factor is switched OFF here so the loss is not counted twice (the controller's extra rpm on
    /// the rear pair already costs the power).
    #[func]
    fn apply_rear_thrust_loss(&mut self, loss: f64) {
        self.rear_thrust_loss = loss;
        self.forward_ratios.bind_mut().interference_loss = 0.0;
    }

    /// The fore/aft side of each motor, from the arm geometry: +1 rear (body +Z), -1 front, 0 on the centreline.
    /// An empty array restores the quad pattern. Lets hex, octo, tri and custom layouts get the rear-rotor loss
    /// on the rotors that are actually behind, not on every even index.
    #[func]
    fn set_rear_flags(&mut self, flags: PackedInt32Array) {
        self.rear_flags = flags.as_slice().iter().map(|f| (*f).clamp(-1, 1) as i8).collect();
    }

    #[func]
    fn forward_thrust_ratio(&self, rpm: f64, v_axial_mps: f64, v_edge_mps: f64) -> f64 {
        self.forward_ratios.bind().thrust_ratio(rpm, v_axial_mps, v_edge_mps)
    }

    /// The P10b closure-aware form. `guard_closure` is the `PropGuard::tip_loss_closure` value
    /// for whatever guard this build has fitted; it reaches the ratio surface here so the
    /// same aircraft with and without a duct fits two different surfaces (plans/
    /// 2026-08-26-propulsion-room-design.md §4.0). The static path is handled in `Build`,
    /// which multiplies k_t by `BemtRatios::static_closure_factor()` at recompute time.
    #[func]
    fn create_with_guard(motor_model: Gd<MotorModel>, k_t: f64, k_q: f64, battery: Gd<BatteryModel>,
              motor_max_amps: f64, rated_rpm: f64, pole_pairs: f64, blades: f64,
              prop_radius_m: f64, prop_pitch_m: f64, air_density_kgm3: f64,
              blade_chord_mm: PackedFloat64Array, guard_closure: f64,
              #[opt(default = &PackedFloat64Array::new())] blade_twist: PackedFloat64Array) -> Gd<Self> {
        let last_voltage_v = battery.bind().nominal_v;
        let forward_ratios = BemtRatios::for_prop_with_guard(
            prop_radius_m * 2.0, prop_pitch_m, blades, blade_chord_mm, guard_closure, blade_twist);
        let observables = Self::make_observables();
        let mut pt = Gd::from_object(Self {
            motor_model,
            battery,
            k_t,
            k_q,
            motor_max_amps,
            rated_rpm,
            pole_pairs,
            blades,
            prop_radius_m,
            prop_pitch_m,
            forward_ratios,
            air_density_kgm3,
            motor_rpm: PackedFloat64Array::from([0.0; 4]),
            last_voltage_v,
            last_current_total_a: 0.0,
            current_supply_v: last_voltage_v,
            cutoff_latched: false,
            cutoff_hold_s: 0.5,
            cutoff_low_s: 0.0,
            last_body_velocity_mps: Vector3::ZERO,
            rear_thrust_loss: 0.0,
            rear_flags: Vec::new(),
            vrs_fluctuation_on: true,
            vrs_noise: vec![0.0; 4],
            vrs_rng: (0..4).map(Self::vrs_seed).collect(),
            motor_count: 4,
            observables,
            avionics_w: 0.0,
            thermal_on: false,
            ambient_c: 25.0,
            winding_c: 25.0,
            bell_c: 25.0,
            rm_alpha_per_k: 0.00393,
            th_c_stator: 0.0,
            th_c_bell: 0.0,
            th_g_cond: 0.0,
            th_mass_g: 0.0,
            th_stator_d_mm: 0.0,
            th_stator_h_mm: 0.0,
            th_acc_s: 0.0,
            last_motor_loss_w: 0.0,
            motor_winding_a: PackedFloat64Array::from([0.0, 0.0, 0.0, 0.0]),
            motor_pack_a: PackedFloat64Array::from([0.0, 0.0, 0.0, 0.0]),
        });
        pt.bind_mut().publish();
        pt
    }

    /// Current drawn by ONE motor at a given RPM. Current tracks shaft torque, and torque
    /// goes as RPM^2 just like thrust, so the reference point is a fixed RPM — the one the
    /// motor's amp rating was measured at — never the live RPM ceiling. Against the live
    /// ceiling, a high-resistance pack would run away to a total voltage collapse.
    #[func]
    fn current_at_rpm(&self, rpm: f64) -> f64 {
        self.current_at_rpm_on(rpm, self.last_voltage_v)
    }

    /// `current_at_rpm` with the supply voltage stated: a DC motor's PACK current depends on it
    /// (the ESC's duty), so a solve that is still iterating the sag must pass its own voltage.
    fn current_at_rpm_on(&self, rpm: f64, v_supply: f64) -> f64 {
        {
            // Motor Designer M4: a motor on the DC model draws Io(rpm) + torque/Kt, with the
            // torque of THIS powertrain's prop; every other motor keeps the rated-amps law.
            let mm = self.motor_model.bind();
            if mm.uses_dc() {
                return mm.dc_pack_current_at_rpm(rpm, v_supply);
            }
        }
        if self.rated_rpm <= 0.0 {
            return 0.0;
        }
        let rpm_fraction = rpm / self.rated_rpm;
        self.motor_max_amps * rpm_fraction * rpm_fraction
    }

    /// The same current, at airspeed. Current tracks shaft TORQUE, and shaft torque is shaft power
    /// over omega, so the forward-flight power factor is exactly the factor current carries — the
    /// same one reaction torque carries, because they are the same quantity read two ways. One
    /// factor rather than two is what stops the yaw authority the mixer sees and the current the
    /// pack sees disagreeing about what the rotor is doing.
    #[func]
    fn current_in_flight_at_rpm(&self, rpm: f64, v_axial_mps: f64, v_edge_mps: f64) -> f64 {
        self.current_at_rpm(rpm)
            * self.forward_ratios.bind().power_ratio(rpm, v_axial_mps, v_edge_mps)
    }

    #[func]
    fn prop_diameter_m(&self) -> f64 {
        self.prop_radius_m * 2.0
    }

    /// Places all four motors at the steady-state RPM for a given throttle, and the pack at
    /// the voltage that draws. Motors otherwise start dead.
    /// Resizes every per-motor store to `n` motors (min 1). Existing motors keep their state; new ones
    /// start dead with their own noise stream. Default is 4, so every existing caller is unchanged.
    #[func]
    fn set_motor_count(&mut self, n: i64) {
        let n = n.max(1) as usize;
        self.motor_rpm.resize(n);
        self.motor_winding_a.resize(n);
        self.motor_pack_a.resize(n);
        let old = self.vrs_rng.len();
        self.vrs_noise.resize(n, 0.0);
        self.vrs_rng.truncate(n);
        for i in old..n {
            self.vrs_rng.push(Self::vrs_seed(i));
        }
        self.motor_count = n;
        let mut thr = self.observables.get("thrust_n").try_to::<PackedFloat32Array>().unwrap_or_default();
        thr.resize(n);
        self.observables.set("thrust_n", &thr.to_variant());
        self.publish();
    }

    #[func]
    fn prime(&mut self, throttle: f64) {
        let t = throttle.clamp(0.0, self.motor_model.bind().max_throttle);
        // rpm and the sag it causes are mutually dependent. The more resistance the pack has, the more
        // steps they take to agree, so iterate until the voltage stops moving, with a safe maximum.
        let mut voltage_v = self.battery.bind().nominal_v;
        let mut rpm = 0.0;
        for _ in 0..PRIME_MAX_STEPS {
            let before_v = voltage_v;
            rpm = self.motor_model.bind().target_rpm(t, voltage_v);
            voltage_v = self.battery.bind().voltage_live(self.motor_count as f64 * self.current_at_rpm_on(rpm, voltage_v));
            if (voltage_v - before_v).abs() < PRIME_TOLERANCE_V {
                break;
            }
        }
        self.last_current_total_a = self.motor_count as f64 * self.current_at_rpm_on(rpm, voltage_v);
        self.last_voltage_v = voltage_v;
        self.current_supply_v = voltage_v;
        // Priming means "standing still at this throttle". A respawn after a fast flight must not
        // inherit that flight's airspeed into its first published tick.
        self.last_body_velocity_mps = Vector3::ZERO;
        for i in 0..self.motor_count {
            self.motor_rpm[i] = rpm;
        }
        self.sync_dynamic_currents_to_rpm();
        self.publish();
    }

    /// Advances every motor one dt, drains the pack, and republishes — STANDING STILL.
    /// `motor_throttle_cmds` is MotorLayout.MOTOR_NAMES order (M1..M4), values 0..1.
    ///
    /// This is the bench's step and it is not a special case of the flight one dressed up: it takes
    /// the static path exactly, because the forward-flight terms short-circuit at zero velocity
    /// rather than evaluating to something very close to 1. Every bench call site predates the
    /// forward-flight model and is unchanged by it, which is the property that keeps 496.0 g,
    /// 11.69:1 and 29.6% bit-identical.
    ///
    /// (gdext registers no default arguments, so the airspeed-aware form is a second method rather
    /// than a third parameter with a default. The guarantee is the same one and it is stronger for
    /// being a distinct name: a caller cannot fly forward by forgetting an argument.)
    #[func]
    fn step(&mut self, motor_throttle_cmds: PackedFloat64Array, dt: f64) {
        self.step_in_flight(motor_throttle_cmds, dt, Vector3::ZERO);
    }

    /// The same step, told how the aircraft is moving.
    ///
    /// `body_velocity_mps` is the aircraft's velocity in the BODY frame. Body frame, and one vector
    /// rather than a world velocity plus an attitude, because in the body frame the geometry is
    /// already resolved: thrust is along body +Y, so the axial component IS `.y` and the edgewise
    /// component is the length of the other two. No lean angle is ever materialised, no Basis
    /// crosses the FFI boundary, and there is exactly one place where the sign convention could be
    /// got wrong instead of two.
    ///
    /// Handed in rather than held as a reference to the rigid body, because a BENCH runs a
    /// powertrain with no rigid body at all — the split this class's header describes. A held
    /// reference would give every bench a stationary aircraft to invent.
    #[func]
    fn step_in_flight(&mut self, motor_throttle_cmds: PackedFloat64Array, dt: f64,
                      body_velocity_mps: Vector3) {
        self.last_body_velocity_mps = body_velocity_mps;
        let (v_axial, v_edge) = self.airspeed_components();

        let mut total_current_a = 0.0;
        let n = self.motor_count;
        let mut thrusts = vec![0.0f64; n];

        let dynamics = self.motor_model.bind().dynamics_on();
        // F10: d(pack current)/d(supply volts), summed over the motors, for the implicit sag below.
        let mut di_dv = 0.0;
        for i in 0..n {
            let cmd = if self.cutoff_latched { 0.0 } else { motor_throttle_cmds.get(i).unwrap_or(0.0) };
            let mut pack_a = 0.0;
            let rpm = if dynamics {
                // R1.4: voltage- and current-limited electromechanical response; its pack current
                // (spin-up transient included) is what drains and sags the battery below.
                // F10: the prop's torque at this airspeed loads the motor (the power ratio at the rpm it starts the
                // step at), so an unloaded prop spins up. The winding and pack currents then already carry the
                // unloading; until F10 the rpm ran on the static load and only the pack current was scaled after.
                let load = self.forward_ratios.bind().power_ratio(self.motor_rpm[i], v_axial, v_edge);
                let out = self.motor_model.bind().step_dynamic_loaded(
                    self.motor_rpm[i], cmd, self.last_voltage_v, dt, load);
                self.motor_winding_a[i] = out[1];
                pack_a = out[2];
                self.motor_pack_a[i] = pack_a;
                {
                    let m = self.motor_model.bind();
                    let t = cmd.clamp(0.0, m.max_throttle);
                    if m.esc_i_limit_a <= 0.0 || out[1].abs() < m.esc_i_limit_a {
                        di_dv += m.dc_count * (1.0 + m.esc_sw_frac) * t * t / m.series_r_ohm().max(1e-6);
                    }
                }
                out[0]
            } else {
                self.motor_model.bind().step(self.motor_rpm[i], cmd, self.last_voltage_v, dt)
            };
            self.motor_rpm[i] = rpm;
            let mut thrust = PropellerModel::thrust_n(self.k_t, rpm)
                * self.forward_ratios.bind().thrust_ratio(rpm, v_axial, v_edge);
            thrust *= self.vrs_fluctuation(i, rpm, v_axial, v_edge, dt);
            if self.rear_thrust_loss > 0.0 && self.is_downstream(i) {
                thrust *= BemtRatios::interference_thrust_factor(self.rear_thrust_loss, v_axial, v_edge, rpm, self.prop_radius_m);
            }
            thrusts[i] = thrust;
            total_current_a += if dynamics {
                pack_a
            } else {
                self.current_in_flight_at_rpm(rpm, v_axial, v_edge)
            };
        }
        self.observables.set(
            "thrust_n",
            &PackedFloat32Array::from(thrusts.iter().map(|t| *t as f32).collect::<Vec<f32>>()).to_variant(),
        );

        // The simulation's own clock, here rather than in DroneCore because a BENCH runs a
        // powertrain with no rigid body and still has an elapsed time.
        let elapsed = self.observables.get("elapsed_s").try_to::<f64>().expect("elapsed_s should be a float");
        self.observables.set("elapsed_s", &(elapsed + dt).to_variant());

        // SR1: the non-motor load, a constant POWER, so a sagging pack draws more amps for it.
        if self.avionics_w > 0.0 {
            total_current_a += self.avionics_w / self.last_voltage_v.max(1.0);
        }
        if self.thermal_on {
            self.thermal_update(&thrusts, v_axial, v_edge, dt);
        }
        self.battery.bind_mut().drain(total_current_a, dt);
        self.last_current_total_a = total_current_a;
        if self.battery.bind().cutoff_enabled && !self.cutoff_latched {
            if self.battery.bind().below_cutoff(total_current_a) {
                self.cutoff_low_s += dt;
                if self.cutoff_low_s >= self.cutoff_hold_s {
                    self.cutoff_latched = true;
                }
            } else {
                self.cutoff_low_s = 0.0;
            }
        }
        self.current_supply_v = self.last_voltage_v;
        // The live voltage the NEXT step's RPM ceiling is taken against. This one line is the
        // difference between a bench and a spreadsheet.
        // F10: one Newton step on V = rest - r I(V), not the plain lag V' = rest - r I(V). The plain lag is stable only
        // while r x dI/dV < 1; a stiff motor on a high-resistance pack (the X-class: 0.2 ohm, four 0.047 ohm windings)
        // has it near 3, and the pack voltage rang to below zero at full throttle. The fixed point, and so every steady
        // state, is the same; only the approach to it is damped.
        let target_v = self.battery.bind().voltage_live(total_current_a);
        let r_live = self.battery.bind().internal_r_ohm * self.battery.bind().r_temp_factor();
        let gain = r_live * di_dv;
        // With no voltage-dependent draw (the steady-state law, a cut motor) it is the plain update, bit for bit.
        self.last_voltage_v = if gain > 0.0 && gain.is_finite() && target_v.is_finite() && self.last_voltage_v.is_finite() {
            self.last_voltage_v + (target_v - self.last_voltage_v) / (1.0 + gain)
        } else {
            target_v
        };

        self.publish();
    }

    /// Fills the powertrain half of the observables layer. The ONLY place blade-pass and
    /// electrical frequency are computed. Called from step() and prime(), never from a
    /// consumer — a consumer that can trigger a republish can trigger it at a different rate
    /// than physics runs at.
    #[func]
    fn publish(&mut self) {
        let mut rpm_arr = Vec::with_capacity(self.motor_count);
        let mut blade_pass = Vec::with_capacity(self.motor_count);
        let mut electrical = Vec::with_capacity(self.motor_count);
        let mut tip_speed = Vec::with_capacity(self.motor_count);
        let mut reaction = Vec::with_capacity(self.motor_count);
        let mut current = Vec::with_capacity(self.motor_count);

        // Read ONCE, outside the loop. thrust_n is written by step() before publish() runs, and
        // nothing in this loop writes it, so fetching it per-iteration crossed the FFI boundary
        // four times for one unchanging array — on the 1 kHz flight tick that is three wasted
        // Variant round-trips per publish.
        let thrust_arr: PackedFloat32Array = self.observables.get("thrust_n").to();

        // Reaction torque and current are functions of AIRSPEED as well as rpm now, so the velocity
        // this tick was stepped at is read back from storage here — the same reason rpm is. A
        // republish still recomputes from stored state and integrates nothing, so it is still
        // idempotent, which is what tests/test_observables.gd writes rpm directly to check.
        let (v_axial, v_edge) = self.airspeed_components();
        let power_ratio_at = |rpm: f64| self.forward_ratios.bind()
            .power_ratio(rpm, v_axial, v_edge);

        let dynamics = self.motor_model.bind().dynamics_on();
        let mut total_thrust = 0.0;
        for i in 0..self.motor_count {
            let rpm = self.motor_rpm[i];
            let rev_per_s = rpm / 60.0;
            rpm_arr.push(rpm as f32);
            blade_pass.push((rev_per_s * self.blades) as f32);
            electrical.push((rev_per_s * self.pole_pairs) as f32);
            tip_speed.push((PropellerModel::rpm_to_rad_s(rpm) * self.prop_radius_m) as f32);
            let reaction_nm = PropellerModel::reaction_torque_n_m(self.k_q, rpm)
                * power_ratio_at(rpm);
            reaction.push(reaction_nm);
            current.push(if dynamics {
                self.motor_pack_a[i]
            } else {
                self.current_at_rpm_on(rpm, self.current_supply_v) * power_ratio_at(rpm)
            });
            // Recomputed from stored rpm like everything else in this function, so a republish
            // is still idempotent — the value step() published this tick, read back the same.
            total_thrust += thrust_arr.get(i).unwrap_or(0.0) as f64;
        }

        self.observables.set("rpm", &PackedFloat32Array::from(rpm_arr).to_variant());
        self.observables.set("blade_pass_hz", &PackedFloat32Array::from(blade_pass).to_variant());
        self.observables.set("electrical_hz", &PackedFloat32Array::from(electrical).to_variant());
        self.observables.set("tip_speed_mps", &PackedFloat32Array::from(tip_speed).to_variant());
        self.observables.set("reaction_torque_n_m", &PackedFloat64Array::from(reaction).to_variant());
        self.observables.set("current_a", &PackedFloat64Array::from(current).to_variant());
        self.observables.set("total_thrust_n", &total_thrust.to_variant());
        self.observables.set("current_total_a", &self.last_current_total_a.to_variant());
        self.observables.set("voltage_live_v", &self.last_voltage_v.to_variant());
        self.observables
            .set("capacity_used_fraction", &(1.0 - self.battery.bind().remaining_fraction()).to_variant());
        self.observables.set("prop_radius_m", &self.prop_radius_m.to_variant());
        self.observables.set("blades", &self.blades.to_variant());
        self.observables.set("pole_pairs", &self.pole_pairs.to_variant());
    }

    /// Test/divergence seam for setting one motor's stored RPM directly. The GDScript used a
    /// Dictionary alias so `core.motor_rpm[name] = rpm` reached the powertrain's storage;
    /// PackedFloat64Array is copy-on-write, so the write must go through the class instead.
    #[func]
    fn set_motor_rpm_at(&mut self, index: i64, rpm: f64) {
        self.motor_rpm[index as usize] = rpm;
        self.sync_dynamic_currents_to_rpm();
    }
}

#[cfg(test)]
mod rear_flag_tests {
    use super::Powertrain;

    #[test]
    fn quad_pattern_when_no_flags() {
        // Even index = rear: downstream flying forward (vz < 0), not backwards.
        assert!(Powertrain::downstream_for(None, 0, -5.0));
        assert!(!Powertrain::downstream_for(None, 1, -5.0));
        assert!(Powertrain::downstream_for(None, 1, 5.0));
    }

    #[test]
    fn geometry_flags_override_index_parity() {
        // A hex whose motor 2 (even index) is a FRONT rotor: parity would call it rear, the flag must not.
        assert!(!Powertrain::downstream_for(Some(-1), 2, -5.0));
        assert!(Powertrain::downstream_for(Some(-1), 2, 5.0));
        // An odd index that is actually behind the centre.
        assert!(Powertrain::downstream_for(Some(1), 3, -5.0));
    }

    #[test]
    fn centreline_rotor_is_in_nobody_s_wake() {
        assert!(!Powertrain::downstream_for(Some(0), 0, -5.0));
        assert!(!Powertrain::downstream_for(Some(0), 0, 5.0));
    }
}
