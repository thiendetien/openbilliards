// Copyright (c) 2026 Bida Sim fork authors.

//! The spin left in a ball that has come to a stop. Off a rail at break speed a ball
//! turns 15 times a second and cloth hardly slows that, so for the kernel (and at a
//! real table) it goes on turning on the spot for up to 14 s while the player waits.
//! Once nothing touches that ball any more its spin decides nothing, so it is shown
//! dying down sooner. This is only shown: the record and the next shot do not change.

use pool_core::{BallId, EventKind, MotionState, ShotRecord};

/// The longest a ball is shown turning on the spot after the last touch [s].
const LONGEST: f64 = 1.5;

pub struct LastSpin {
    pub ball: BallId,
    start: f64,
    /// How long the kernel lets it turn [s].
    real: f64,
}

impl LastSpin {
    /// When it is shown at rest.
    pub fn end(&self) -> f64 {
        self.start + self.real.min(LONGEST)
    }

    /// The moment of the record whose orientation to show at time `t` of the shot.
    /// Both spins start equally fast and slow down evenly, so nothing jumps: after
    /// `u` of its time a ball that stops within T has turned w (u - u^2 / 2T).
    pub fn moment(&self, t: f64) -> f64 {
        if t <= self.start {
            return t;
        }
        let shown = self.real.min(LONGEST);
        let u = (t - self.start).clamp(0.0, shown);
        if shown == self.real {
            return self.start + u;
        }
        let turned = u - u * u / (2.0 * shown);
        self.start + self.real * (1.0 - (1.0 - 2.0 * turned / self.real).max(0.0).sqrt())
    }
}

/// The balls that end the shot turning on the spot, and when the rest of it is over.
pub fn find(record: &ShotRecord) -> (Vec<LastSpin>, f64) {
    let mut turning: Vec<(BallId, f64)> = Vec::new();
    let mut out: Vec<LastSpin> = Vec::new();
    let mut over = 0.0_f64;
    for e in &record.events {
        if e.kind == EventKind::Rest {
            continue;
        }
        let stops = matches!(e.kind, EventKind::Transition { from: MotionState::Spinning, to: MotionState::Stationary, .. });
        if !stops {
            over = over.max(e.t);
        }
        for (id, state) in &e.post {
            let since = turning.iter().position(|(b, _)| b == id).map(|i| turning.swap_remove(i).1);
            out.retain(|s| s.ball != *id); // touched again: that was not the last of it
            if state.motion == MotionState::Spinning {
                turning.push((*id, e.t));
            } else if let (true, Some(start)) = (stops, since) {
                out.push(LastSpin { ball: *id, start, real: e.t - start });
            }
        }
    }
    (out, over)
}
