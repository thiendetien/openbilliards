// Copyright (c) 2026 Bida Sim fork authors.

//! The three cues a player brings to the table, and where the hand puts the tip.

use pool_core::{shot_min_elevation_deg, CueGeometry, CueParams, EquipmentCatalog, ShotParams, SimOptions, SystemState};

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

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub enum Cue {
    #[default]
    Play,
    /// Hard tip: 7 % more speed from the same stroke, and more squirt.
    Break,
    /// Short, less than half the weight: over a ball with an easier touch.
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
            Self::Break => (s.v0 * HAND).min(FASTEST_BREAK),
            Self::Jump => s.v0 * HAND,
        };
        ShotParams { v0, ..s }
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
