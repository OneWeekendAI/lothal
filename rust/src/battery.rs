//! Voltage sag, capacity drain, and how far the pack has fallen as it empties (physics.md §5).
//! Ported from src/sim/battery_model.gd, golden cross-checked before the GDScript was
//! deleted. This is the file where a transcription error is most likely and least visible —
//! a wrong discharge curve moves hover throttle by a few percent and nothing crashes — so the
//! curve tables below are a VERBATIM transcription, checked by the SoC-range cross-check.
//!
//! Two separate things pull the voltage down:
//!   resting_voltage_v()  — where the pack sits with nothing drawing from it, which falls as
//!                          the pack empties. Slow, and it never comes back on its own.
//!   I * internal_r_ohm   — the sag under load. Instant, and it recovers the moment the
//!                          throttle does.
//!
//! THE DATUM: nominal_v is an operating point, not full charge. A full pack rests ABOVE
//! nominal and an empty one below it. The state-of-charge term is displacement from the
//! chemistry's nominal cell voltage, so a contributor rounding 21.6 V to 22 V still gets a
//! curve hung off the figure the catalog actually states.

use godot::prelude::*;

const DEFAULT_CHEMISTRY: &str = "LiPo";

/// Per-cell open-circuit voltage against state of charge, ascending by SoC.
/// Verbatim from battery_model.gd (sources cited in physics.md §5; both are class-typical
/// published resting curves rather than a measurement of one specific cell).
const CURVES_LIPO: [(f64, f64); 12] = [
    (0.00, 3.27),
    (0.05, 3.40),
    (0.10, 3.50),
    (0.20, 3.63),
    (0.30, 3.70),
    (0.40, 3.75),
    (0.50, 3.79),
    (0.60, 3.83),
    (0.70, 3.87),
    (0.80, 3.97),
    (0.90, 4.08),
    (1.00, 4.20),
];
const CURVES_LIION: [(f64, f64); 12] = [
    (0.00, 2.80),
    (0.05, 3.05),
    (0.10, 3.22),
    (0.20, 3.40),
    (0.30, 3.50),
    (0.40, 3.57),
    (0.50, 3.63),
    (0.60, 3.70),
    (0.70, 3.78),
    (0.80, 3.88),
    (0.90, 4.03),
    (1.00, 4.20),
];

/// Where each chemistry's NOMINAL voltage sits on its own curve, per cell. The state-of-charge
/// term is displacement from here. Published figures (3.7 V LiPo, 3.6 V Li-ion 18650/21700),
/// not values read off the curve — the two must agree, which test_battery_model.gd asserts.
const NOMINAL_CELL_LIPO: f64 = 3.70;
const NOMINAL_CELL_LIION: f64 = 3.60;
const NOMINAL_CELL_LIPO_HV: f64 = 3.85;
const NOMINAL_CELL_LIFEPO4: f64 = 3.20;

/// LiPo HV (4.35 V full) resting curve, class-typical published figures for high-voltage
/// pouch cells. Sits above the plain LiPo curve through the middle.
const CURVES_LIPO_HV: [(f64, f64); 12] = [
    (0.00, 3.30),
    (0.05, 3.45),
    (0.10, 3.55),
    (0.20, 3.68),
    (0.30, 3.76),
    (0.40, 3.82),
    (0.50, 3.87),
    (0.60, 3.93),
    (0.70, 4.00),
    (0.80, 4.10),
    (0.90, 4.22),
    (1.00, 4.35),
];

/// LiFePO4 (2.5-3.65 V) resting curve, class-typical (A123 26650-style cells): a very flat
/// plateau around 3.2-3.3 V between the knee and the top.
const CURVES_LIFEPO4: [(f64, f64); 12] = [
    (0.00, 2.80),
    (0.05, 3.00),
    (0.10, 3.15),
    (0.20, 3.22),
    (0.30, 3.25),
    (0.40, 3.27),
    (0.50, 3.28),
    (0.60, 3.30),
    (0.70, 3.32),
    (0.80, 3.33),
    (0.90, 3.40),
    (1.00, 3.65),
];

/// The four chemistries the model knows, in display order.
pub const KNOWN_CHEMISTRIES: [&str; 4] = ["LiPo", "LiPo HV", "Li-ion", "LiFePO4"];

fn known_chemistry(chemistry: &str) -> bool {
    KNOWN_CHEMISTRIES.contains(&chemistry)
}

/// Lowest per-cell voltage the chemistry should be discharged to under load (cutoff).
fn min_cell_v(chemistry: &str) -> f64 {
    match chemistry {
        "Li-ion" | "LiFePO4" => 2.5,
        _ => 3.0,
    }
}

/// Full-charge per-cell voltage; equals the top knot of the curve.
fn max_cell_v(chemistry: &str) -> f64 {
    match chemistry {
        "LiPo HV" => 4.35,
        "LiFePO4" => 3.65,
        _ => 4.2,
    }
}

/// SR1 field constants per chemistry: (Peukert k, resistance beta in K, capacity loss per C below 25).
///
/// Li-ion (the two the data fix):
/// - k = 1.0166, MEASURED FIT: least squares of ln(Q/Q_1C) on ln(C-rate) over the 1C-and-up points of
///   Samsung 30Q (15 A lower-bound point dropped), Sony VTC6 and Molicel P42A from lygte-info's
///   constant-current discharges (tests/sim_reality/measured/battery_discharge.json). Held out:
///   Molicel P28A and Samsung 40T (worst error 1.2 percent of capacity; see test_sr1_physics.gd).
/// - beta = 3545 K, MEASURED FIT: mean of ln(R_cold/R_warm) / (1/T_cold - 1/T_warm) over five cells'
///   5 A DC resistance at ~22 C and ~0 C (budgetlightforum, maukka). The cell-to-cell spread is
///   2700 to 5500 K, so a pack's cold resistance is good to about +-40 percent. Resistance only.
/// - cold resistance used: 3.0 x at 0 C for Li-ion (beta 3578.9), matching src/power/pack_cold.gd. Above 25 C only half of
///   the resistance follows the 3545 law (ESTIMATE, three Li-ion cell models).
/// - capacity loss per C below 25, ESTIMATED: LiPo 0.006 (85 percent at 0 C), Li-ion 0.002 (95), LiFePO4 0.0016 (96).
/// LiPo and the rest: NO measured data. Every figure is ESTIMATED: k = 1.05, beta borrowed from
/// Li-ion, cold capacity loss as Li-ion was. Replace with a measurement when one exists.
/// Li-ion delivered/rated capacity at 1C, mean of the three FIT cells (0.951, 0.977, 0.932), tests/sim_reality/measured.
const LIION_DELIVERED_1C: f64 = 0.953;
const LIION_COLD_BETA_K: f64 = 3578.9;
const WARM_BETA_K: f64 = 3545.0;
const WARM_SHARE: f64 = 0.5;

fn field_constants(chemistry: &str) -> (f64, f64, f64) {
    match chemistry {
        "Li-ion" => (1.0166, LIION_COLD_BETA_K, 0.002),
        "LiFePO4" => (1.05, WARM_BETA_K, 0.0016),
        _ => (1.05, WARM_BETA_K, 0.006),
    }
}

/// Resistance against temperature, 1 at 25 C. `beta` is the cold law's (0 = none); warm follows half the 3545 law.
fn resistance_factor(beta: f64, temp_c: f64) -> f64 {
    if beta == 0.0 {
        return 1.0;
    }
    let inverse = 1.0 / (temp_c + 273.15) - 1.0 / 298.15;
    if temp_c <= 25.0 {
        (beta * inverse).exp()
    } else {
        1.0 - WARM_SHARE + WARM_SHARE * (WARM_BETA_K * inverse).exp()
    }
}

/// The share of the charge there is at this temperature (1 at 25 C and above).
fn cold_share(loss_per_c: f64, temp_c: f64) -> f64 {
    (1.0 - loss_per_c * (25.0 - temp_c).max(0.0)).max(0.2)
}

/// Class-typical maximum charge rate, in C. Conservative, label as ideal.
fn max_charge_c(chemistry: &str) -> f64 {
    match chemistry {
        "Li-ion" => 0.5,
        _ => 1.0,
    }
}

/// Maximum cell temperature in degrees C: the upper end of each chemistry's PUBLISHED DISCHARGE
/// temperature range (ambient / operating), not a safety margin below thermal runaway.
///
/// - LiPo and LiPo HV, 60 C: Tattu pack listings, "Operation Temperature -20 - 60 C", discharge
///   10-60 C (Tattu Pro 22000 mAh 14S HV product page on the Gens ace / Tattu store).
/// - Li-ion, 60 C: Molicel INR-18650-P28A and INR-21700-P45B data sheets, discharge -40 to 60 C;
///   Samsung INR21700-40T specification, discharge -20 to 60 C (ambient); Sony/Murata US18650VTC6
///   specification, discharge -20 to 60 C.
/// - LiFePO4, 55 C: A123 ANR26650M1-B data sheet, discharge temperature -30 to 55 C.
fn max_temp_c(chemistry: &str) -> f64 {
    match chemistry {
        "LiFePO4" => 55.0,
        _ => 60.0,
    }
}

/// Class-typical gravimetric energy density, Wh/kg, at cell level.
fn typical_wh_per_kg(chemistry: &str) -> f64 {
    match chemistry {
        "LiPo HV" => 170.0,
        "Li-ion" => 250.0,
        "LiFePO4" => 110.0,
        _ => 150.0,
    }
}

fn curve(chemistry: &str) -> &'static [(f64, f64)] {
    match chemistry {
        "Li-ion" => &CURVES_LIION,
        "LiPo HV" => &CURVES_LIPO_HV,
        "LiFePO4" => &CURVES_LIFEPO4,
        _ => &CURVES_LIPO, // DEFAULT_CHEMISTRY, and the fallback for any unknown string
    }
}

fn nominal_cell(chemistry: &str) -> f64 {
    match chemistry {
        "Li-ion" => NOMINAL_CELL_LIION,
        "LiPo HV" => NOMINAL_CELL_LIPO_HV,
        "LiFePO4" => NOMINAL_CELL_LIFEPO4,
        _ => NOMINAL_CELL_LIPO,
    }
}

#[derive(GodotClass)]
#[class(no_init, base=RefCounted)]
pub struct BatteryModel {
    #[var]
    pub nominal_v: f64,
    #[var]
    pub internal_r_ohm: f64,
    #[var]
    pub capacity_mah: f64,
    #[var]
    pub used_mah: f64,
    /// Cell count, which turns the per-cell curve into a pack curve.
    #[var]
    pub cells: i64,
    /// Selects the curve. See the original header for why chemistry is a spec, not metadata.
    #[var]
    pub chemistry: GString,
    /// SR1. Pack temperature, C. Moves internal resistance and usable capacity. 25 = the pre-SR1 pack.
    #[var]
    pub temp_c: f64,
    /// SR1. Peukert exponent; 1.0 = no rate effect (pre-SR1). Fitted per chemistry by
    /// `enable_field_realism` against measured constant-current discharges (tests/sim_reality/measured).
    #[var]
    pub peukert_k: f64,
    /// SR1. Arrhenius-style resistance rise in the cold: R(T) = R25 * exp(beta * (1/T - 1/298.15)), K.
    /// 0 = no temperature effect on resistance.
    #[var]
    pub r_beta_k: f64,
    /// SR1. Fractional capacity lost per degree C below 25 C (linear, floored). 0 = none.
    #[var]
    pub cap_loss_per_c_cold: f64,
    /// SR1. Capacity lost to cycling, fraction. Default 0, ESTIMATED (a field; no cycle data is wired).
    #[var]
    pub fade_fraction: f64,
    /// SR1.7. Delivered over rated capacity at a 1C discharge (1.0 = the rating is delivered, the pre-SR1.7
    /// pack). Li-ion MEASURED (lygte-info 1C interpolation: fit cells 0.932-0.977, mean 0.953); other
    /// chemistries 1.0, ESTIMATED (no data). A pack part can override it with a published per-cell value.
    #[var]
    pub delivered_1c_factor: f64,
    /// SR1. The loaded per-cell voltage that ends the flight. Default is the chemistry's minimum.
    #[var]
    pub cutoff_cell_v: f64,
    /// SR1. True once `enable_field_realism` ran: the powertrain then latches the ESC cutoff.
    #[var]
    pub cutoff_enabled: bool,
}

#[godot_api]
impl BatteryModel {
    /// GDScript's `BatteryModel.new(...)` — a static factory is the gdext idiom for
    /// constructor arguments. `p_cells` defaults to whatever the nominal voltage implies at
    /// 3.7 V per cell, so a pack constructed directly still gets the right curve shape.
    #[func]
    pub fn create(nominal_v: f64, internal_r_ohm: f64, capacity_mah: f64, cells: i64,
              chemistry: GString) -> Gd<Self> {
        let chem = chemistry.to_string();
        let cells = if cells > 0 {
            cells
        } else {
            (nominal_v / 3.7).round().max(1.0) as i64
        };
        // Unknown chemistry falls back to LiPo: batteries.json is contributor-editable and a
        // typo must not silently delete the model and leave a flat baseline.
        let chemistry = if known_chemistry(chem.as_str()) {
            chemistry
        } else {
            GString::from(DEFAULT_CHEMISTRY)
        };
        Gd::from_object(Self {
            nominal_v,
            internal_r_ohm,
            capacity_mah,
            used_mah: 0.0,
            cells,
            chemistry,
            temp_c: 25.0,
            peukert_k: 1.0,
            r_beta_k: 0.0,
            cap_loss_per_c_cold: 0.0,
            fade_fraction: 0.0,
            delivered_1c_factor: 1.0,
            cutoff_cell_v: 0.0,
            cutoff_enabled: false,
        })
    }

    #[func]
    pub fn is_known_chemistry(chemistry: GString) -> bool {
        known_chemistry(&chemistry.to_string())
    }

    #[func]
    pub fn known_chemistries() -> PackedStringArray {
        KNOWN_CHEMISTRIES.iter().map(|c| GString::from(*c)).collect()
    }

    #[func]
    pub fn min_cell_v(chemistry: GString) -> f64 {
        min_cell_v(&chemistry.to_string())
    }

    #[func]
    pub fn max_cell_v(chemistry: GString) -> f64 {
        max_cell_v(&chemistry.to_string())
    }

    #[func]
    pub fn max_charge_c(chemistry: GString) -> f64 {
        max_charge_c(&chemistry.to_string())
    }

    #[func]
    pub fn max_temp_c(chemistry: GString) -> f64 {
        max_temp_c(&chemistry.to_string())
    }

    #[func]
    pub fn typical_wh_per_kg(chemistry: GString) -> f64 {
        typical_wh_per_kg(&chemistry.to_string())
    }

    /// Where the pack sits with nothing drawing from it. Falls as the pack empties, passing
    /// THROUGH nominal_v partway down rather than starting there.
    #[func]
    pub fn resting_voltage_v(&self) -> f64 {
        self.nominal_v + self.soc_offset_v()
    }

    /// The state-of-charge term itself, in volts at the pack. POSITIVE above the nominal
    /// point and negative below it — the whole content of the change of datum.
    #[func]
    pub fn soc_offset_v(&self) -> f64 {
        let cells = self.cells as f64;
        cells * (Self::cell_open_circuit_v(self.remaining_fraction(), self.chemistry.clone())
            - Self::nominal_cell_v(self.chemistry.clone()))
    }

    /// The nominal resting voltage of one cell of a chemistry. Falls back to LiPo's alongside
    /// the curve, so an unrecognised chemistry gets a consistent pair rather than one of each.
    #[func]
    pub fn nominal_cell_v(chemistry: GString) -> f64 {
        nominal_cell(&chemistry.to_string())
    }

    /// One cell's resting voltage at a state of charge, linearly interpolated between the knots.
    #[func]
    pub fn cell_open_circuit_v(soc: f64, chemistry: GString) -> f64 {
        let curve = curve(&chemistry.to_string());
        let clamped = soc.clamp(0.0, 1.0);

        for i in 1..curve.len() {
            let high = curve[i];
            if clamped <= high.0 {
                let low = curve[i - 1];
                let span = high.0 - low.0;
                // Guard against a duplicated knot rather than dividing by zero: two entries at
                // the same state of charge is a typo, and the sane reading of it is a step.
                if span <= 0.0 {
                    return high.1;
                }
                let t = (clamped - low.0) / span;
                return low.1 + (high.1 - low.1) * t;
            }
        }
        curve[curve.len() - 1].1
    }

    /// Puts this pack AT the nominal datum. This is the aircraft's reference operating point.
    #[func]
    pub fn set_to_nominal_datum(&mut self) {
        let soc = Self::soc_at_nominal(self.chemistry.clone());
        self.used_mah = self.capacity_mah * (1.0 - soc);
    }

    /// Where a chemistry's nominal voltage sits on its own discharge, as a state of charge.
    /// Bisected on the curve rather than written down: about 30% for a LiPo, about 45% for a
    /// Li-ion, and a fourth hand-entered number would be a fourth thing to keep in step.
    #[func]
    pub fn soc_at_nominal(chemistry: GString) -> f64 {
        let target = Self::nominal_cell_v(chemistry.clone());
        let mut low = 0.0;
        let mut high = 1.0;
        for _ in 0..200 {
            let mid = (low + high) * 0.5;
            if Self::cell_open_circuit_v(mid, chemistry.clone()) < target {
                low = mid;
            } else {
                high = mid;
            }
        }
        high
    }

    /// What one cell of this pack is resting at. Pack voltage means nothing without the cell
    /// count beside it.
    #[func]
    pub fn resting_cell_v(&self) -> f64 {
        if self.cells <= 0 {
            return self.resting_voltage_v();
        }
        self.resting_voltage_v() / self.cells as f64
    }

    #[func]
    pub fn voltage_live(&self, current_total_a: f64) -> f64 {
        self.resting_voltage_v() - current_total_a * self.internal_r_ohm * self.r_temp_factor()
    }

    /// Resistance multiplier from pack temperature (1.0 at 25 C or with beta 0).
    #[func]
    pub fn r_temp_factor(&self) -> f64 {
        resistance_factor(self.r_beta_k, self.temp_c)
    }

    /// Fraction of rated capacity available at this pack temperature and cycle age (1.0 = full).
    #[func]
    pub fn capacity_factor(&self) -> f64 {
        self.cold_factor() * self.wear_factor()
    }

    /// The share of the charge there is at this temperature: a ceiling on the charge (`below_cutoff`). It never speeds
    /// up the drain or lowers the volts, so the cold is counted once.
    #[func]
    pub fn cold_factor(&self) -> f64 {
        cold_share(self.cap_loss_per_c_cold, self.temp_c)
    }

    fn wear_factor(&self) -> f64 {
        (1.0 - self.fade_fraction).clamp(0.05, 1.0) * self.delivered_1c_factor.clamp(0.5, 1.0)
    }

    /// How much faster than coulomb counting the pack empties at this current: the Peukert factor
    /// (c / 1C)^(k - 1) for c above 1C, never below 1, divided by the age capacity. Temperature is not here.
    #[func]
    pub fn drain_multiplier(&self, current_total_a: f64) -> f64 {
        let ah = (self.capacity_mah / 1000.0).max(1e-9);
        let c = current_total_a.abs() / ah;
        let peukert = if self.peukert_k > 1.0 && c > 1.0 { c.powf(self.peukert_k - 1.0) } else { 1.0 };
        peukert / self.wear_factor()
    }

    /// True once the LOADED per-cell voltage at this current is at or below the cutoff, or the pack
    /// is empty, or the charge there is in the cold is used. This is what ends a flight: sag can end it before the capacity does.
    #[func]
    pub fn below_cutoff(&self, current_total_a: f64) -> bool {
        let cutoff = if self.cutoff_cell_v > 0.0 {
            self.cutoff_cell_v
        } else {
            min_cell_v(&self.chemistry.to_string())
        };
        let cells = self.cells.max(1) as f64;
        self.voltage_live(current_total_a) / cells <= cutoff
            || self.used_mah >= self.capacity_mah * self.cold_factor()
    }

    /// Turns on the SR1 rate, temperature and cutoff behaviour with the per-chemistry constants
    /// fitted to measured discharge data (see FIELD_* below and tests/sim_reality/measured/).
    /// `temp_c` is the pack temperature for the flight. Every constant stays a plain field the
    /// caller can overwrite afterwards.
    /// Provenance of each SR1 field constant for a chemistry: "measured" or "estimated".
    #[func]
    pub fn field_constant_tags(chemistry: GString) -> VarDictionary {
        let li = chemistry.to_string() == "Li-ion";
        let rate = if li { "measured" } else { "estimated" };
        let mut d = VarDictionary::new();
        d.set("peukert_k", rate);
        d.set("r_beta_k", rate);
        d.set("cap_loss_per_c_cold", "estimated");
        d.set("fade_fraction", "estimated");
        d.set("delivered_1c_factor", if li { "measured" } else { "estimated" });
        d.set("cutoff_cell_v", "published");
        d
    }

    #[func]
    pub fn enable_field_realism(&mut self, temp_c: f64) {
        let (k, beta, cap_cold) = field_constants(&self.chemistry.to_string());
        self.peukert_k = k;
        self.r_beta_k = beta;
        self.cap_loss_per_c_cold = cap_cold;
        self.delivered_1c_factor = if self.chemistry.to_string() == "Li-ion" { LIION_DELIVERED_1C } else { 1.0 };
        self.temp_c = temp_c;
        self.cutoff_enabled = true;
    }

    #[func]
    pub fn drain(&mut self, current_total_a: f64, dt: f64) {
        let mult = if self.peukert_k > 1.0 || self.cap_loss_per_c_cold > 0.0 || self.fade_fraction > 0.0 || self.delivered_1c_factor < 1.0 {
            self.drain_multiplier(current_total_a)
        } else {
            1.0
        };
        self.used_mah += current_total_a * (dt / 3600.0) * 1000.0 * mult;
    }

    #[func]
    pub fn remaining_fraction(&self) -> f64 {
        (1.0 - self.used_mah / self.capacity_mah).clamp(0.0, 1.0)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const ALL: [&str; 4] = ["LiPo", "LiPo HV", "Li-ion", "LiFePO4"];

    #[test]
    fn curves_monotonic_and_end_at_limits() {
        for chem in ALL {
            assert!(known_chemistry(chem), "{chem} should be known");
            let c = curve(chem);
            for w in c.windows(2) {
                assert!(w[1].0 > w[0].0, "{chem}: soc knots must ascend");
                assert!(w[1].1 >= w[0].1, "{chem}: voltage must not fall as soc rises");
            }
            assert_eq!(c[c.len() - 1].0, 1.0);
            assert_eq!(c[c.len() - 1].1, max_cell_v(chem), "{chem}: full cell sits at its max");
            assert!(c[0].1 >= min_cell_v(chem) - 0.3, "{chem}: empty knot near min");
            let n = nominal_cell(chem);
            assert!(n > c[0].1 && n < c[c.len() - 1].1, "{chem}: nominal on its curve");
        }
        assert!(!known_chemistry("Unobtainium"));
    }

    #[test]
    fn max_temp_follows_each_chemistrys_published_discharge_limit() {
        assert_eq!(max_temp_c("LiPo"), 60.0);
        assert_eq!(max_temp_c("LiPo HV"), 60.0);
        assert_eq!(max_temp_c("Li-ion"), 60.0);
        assert_eq!(max_temp_c("LiFePO4"), 55.0, "A123 publishes -30 to 55 C");
    }

    #[test]
    fn resistance_against_temperature() {
        let at = |chemistry: &str, temp: f64| resistance_factor(field_constants(chemistry).1, temp);
        assert_eq!(at("LiPo", 25.0), 1.0);
        assert!((at("Li-ion", 0.0) - 3.0).abs() < 0.001);
        assert!((at("LiPo", 0.0) - 2.969).abs() < 0.002);
        for (temp, want) in [(40.0, 0.78), (50.0, 0.70), (60.0, 0.64)] {
            assert!((at("LiPo", temp) - want).abs() < 0.006, "{temp}");
            assert!((at("Li-ion", temp) - want).abs() < 0.006, "{temp}");
        }
        assert_eq!(resistance_factor(0.0, -10.0), 1.0);
    }

    #[test]
    fn the_cold_share_follows_the_chemistry() {
        let at = |chemistry: &str, temp: f64| cold_share(field_constants(chemistry).2, temp);
        assert!((at("LiPo", 0.0) - 0.85).abs() < 1e-9);
        assert!((at("Li-ion", 0.0) - 0.95).abs() < 1e-9);
        assert!((at("LiFePO4", 0.0) - 0.96).abs() < 1e-9);
        assert_eq!(at("LiPo", 25.0), 1.0);
        assert_eq!(at("LiPo", 40.0), 1.0);
    }

    #[test]
    fn match_arms_cover_all() {
        assert_ne!(nominal_cell("LiFePO4"), nominal_cell("LiPo"));
        assert_ne!(nominal_cell("LiPo HV"), nominal_cell("LiPo"));
        assert_ne!(curve("LiFePO4")[5].1, curve("LiPo")[5].1);
    }

    // SR1.7: the Li-ion delivered/rated constant sits inside the measured spread of the three fit cells.
    #[test]
    fn liion_delivered_1c_inside_measured_fit_spread() {
        assert!(LIION_DELIVERED_1C > 0.932 && LIION_DELIVERED_1C < 0.977);
    }
}
