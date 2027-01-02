// Copyright (c) 2026 Bida Sim fork authors.

//! The three cues a player brings to the table, what the playing cue is put together from,
//! and where the hand puts the tip.

use pool_core::{
    shot_min_elevation_deg, simulate, CueGeometry, CueParams, EquipmentCatalog, ShotParams, ShotRecord, SimError, SimOptions,
    SystemState,
};

/// The game's playing cue has an ideal tip. Leather gives back 0.73, so a hand
/// speed is worth this much more with a cue whose tip is entered as measured.
const HAND: f64 = 2.0 / 1.73;
/// What the front of the playing cue's shaft weighs on the ball, by the kernel's own rule
/// from a pivot 12.5 in behind the tip [kg]; robots measured 7.6 in (break cues) to 14.1 in
/// (the best low-deflection shafts). It pushes the cue ball off the line of the cue, 2.3
/// degrees with the tip half a radius to the side. Tried by hand: the kernel's default,
/// 5.7 g, deflects too little, a plain maple shaft, 10.3 g, too much.
const SHAFT_END: f64 = 0.0070;
/// No cue sends the ball off faster than the playing cue at full power, 31 mph.
const FASTEST_BREAK: f64 = 9.0 * 2.0 / 1.85;
/// The tip goes up the ball rather than the butt higher than this [deg]. Above it
/// a hard shot hops over the rails; a lower limit would forbid draw near them.
const FLAT: f64 = 5.0;
/// The highest a tip goes, just inside the miscue ring [R].
const TOP: f64 = 0.6;
/// A full-length cue is twice as heavy as a jump cue: it runs on after the hit and holds the
/// ball down, the more so the steeper it stands. `(angle [deg], the share of its bounce off the
/// bed that is left)`, straight lines between. (The kernel strikes in an instant and knows nothing
/// of it: there the heavier cue hopped higher, and a draw shot from near a rail, the butt up
/// 10 to 20 degrees, flew higher than a ball.) A level cue is left alone: what the cloth does to those
/// strokes was fitted without this. Estimated from play, where a full cue gets over a ball only
/// with 30 degrees and a hard stroke, and a hard draw shot over the rail hops by a centimetre or two.
const HELD: [(f64, f64); 4] = [(4.0, 1.0), (9.0, 0.56), (30.0, 0.56), (45.0, 0.3)];

/// What the parts of a playing cue change about a shot. The default is `Cue::Play` itself.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Fit {
    /// What the front of the shaft weighs on the ball [kg], see SHAFT_END.
    pub end_mass: f64,
    /// The curve of the tip [m]: a rounder one, of a smaller radius, meets the ball further out, for more spin.
    pub tip_radius: f64,
    /// Ball speed against the standard tip's.
    pub power: f64,
    /// The whole cue [kg].
    pub mass: f64,
}

impl Default for Fit {
    fn default() -> Self {
        let c = CueParams::default();
        Self { end_mass: SHAFT_END, tip_radius: c.tip_radius, power: 1.0, mass: c.m }
    }
}

impl Fit {
    /// Whatever is asked for, a cue somebody could play with.
    pub fn checked(self) -> Self {
        let within = |x: f64, low: f64, high: f64, or: f64| if x.is_finite() { x.clamp(low, high) } else { or };
        let d = Self::default();
        Self {
            end_mass: within(self.end_mass, 0.004, 0.013, d.end_mass),
            tip_radius: within(self.tip_radius, 0.0085, 0.0130, d.tip_radius),
            power: within(self.power, 0.95, 1.05, 1.0),
            mass: within(self.mass, 0.48, 0.62, d.mass),
        }
    }
}

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub enum Cue {
    #[default]
    Play,
    /// The same, put together by the player.
    Made(Fit),
    /// Hard tip: 7 % more speed from the same stroke, and more squirt.
    Break,
    /// Short, less than half the weight: the one that gets out of the way of a jumping ball.
    Jump,
}

impl Cue {
    pub fn from_id(id: &str) -> Self {
        match id {
            "break" => Self::Break,
            "jump" => Self::Jump,
            _ => Self::Play,
        }
    }

    fn params(self, playing: CueParams) -> CueParams {
        let id = match self {
            Self::Play => return CueParams { end_mass: SHAFT_END, ..playing },
            Self::Made(f) => return CueParams { m: f.mass, end_mass: f.end_mass, tip_radius: f.tip_radius, ..playing },
            Self::Break => "break_phenolic",
            Self::Jump => "jump_phenolic",
        };
        EquipmentCatalog::get().cue(id).map_or(playing, |c| c.params)
    }

    pub fn options(self, table: &SimOptions) -> SimOptions {
        SimOptions { cue: self.params(table.cue), ..*table }
    }

    /// The stroke this cue makes of a hand speed.
    pub fn stroke(self, s: ShotParams) -> ShotParams {
        let v0 = match self {
            Self::Play => s.v0,
            Self::Made(f) => s.v0 * f.power,
            Self::Break => (s.v0 * HAND).min(FASTEST_BREAK),
            Self::Jump => s.v0 * HAND,
        };
        ShotParams { v0, ..s }
    }

    /// How much of its bounce off the bed the cue ball keeps with the cue raised by `theta` [rad].
    fn bounce(self, theta: f64) -> f64 {
        if self == Self::Jump {
            return 1.0;
        }
        let deg = theta.to_degrees().clamp(HELD[0].0, HELD[3].0);
        let k = HELD[1..3].iter().filter(|p| deg > p.0).count();
        let (from, to) = (HELD[k], HELD[k + 1]);
        from.1 + (to.1 - from.1) * (deg - from.0) / (to.0 - from.0)
    }

    /// The shot, struck with this cue by a hand moving at `s.v0`.
    pub fn shoot(self, sys: &SystemState, s: ShotParams, table: &SimOptions) -> Result<ShotRecord, SimError> {
        let (stroke, options) = (self.stroke(s), self.options(table));
        let kept = self.bounce(s.theta);
        let Some(k) = sys.balls.iter().position(|b| b.id.0 == 0).filter(|_| kept < 1.0) else {
            return simulate(sys, &stroke, &options);
        };
        let mut held = sys.clone();
        held.balls[k].params.e_t *= kept;
        let mut record = simulate(&held, &stroke, &options)?;
        record.initial.balls[k].params = sys.balls[k].params;   // for this shot only
        Ok(record)
    }

    /// The rod against the rails as the game draws them; it may lie on a rail. A
    /// cushion is lowest at its nose, and behind a pocket stands a solid casting, so
    /// the pockets are no way through.
    fn rod(self) -> CueGeometry {
        CueGeometry {
            cue_len: if self == Self::Jump { 1.023 } else { 1.489 },
            rail_top: 0.0384,
            frame_top: 0.0445,
            mouths: None,
            // the break cue is thicker than the kernel thinks
            rail_clear: if self == Self::Break { 0.0018 } else { 0.0005 },
            ..CueGeometry::default()
        }
    }

    /// Lowest elevation [deg] that clears the rails and the other balls.
    pub fn min_elevation(self, sys: &SystemState, phi: f64, a: f64, b: f64) -> Option<f64> {
        let s = ShotParams { v0: 1.0, phi, theta: 0.0, a, b, seed: 0 };
        shot_min_elevation_deg(sys, &s, &self.rod()).ok().map(|deg| deg.max(0.0))
    }

    /// How the tip is really put to the ball when the player asks for the height
    /// `b` and has raised the cue to `raised` degrees: `(b, lowest elevation)`.
    /// With a rail or a ball under the cue the tip goes up the ball, as at a real
    /// table, and only what is still in the way then lifts the butt. To hit lower
    /// the player has to raise the cue.
    pub fn address(self, sys: &SystemState, phi: f64, a: f64, b: f64, raised: f64) -> Option<(f64, f64)> {
        let need = |b: f64| self.min_elevation(sys, phi, a, b);
        let flat = raised.max(FLAT);
        let asked = need(b)?;
        let top = (TOP * TOP - a * a).max(0.0).sqrt();
        if asked <= flat || b >= top {
            return Some((b, asked));
        }
        let best = need(top)?;
        if best >= asked {
            return Some((b, asked));
        }
        if best > flat {
            return Some((top, best));
        }
        let (mut low, mut high) = (b, top);
        for _ in 0..10 {
            let mid = 0.5 * (low + high);
            if need(mid)? > flat {
                low = mid;
            } else {
                high = mid;
            }
        }
        Some((high, need(high)?))
    }
}
