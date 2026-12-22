// Copyright (c) 2026 Bida Sim fork authors.

//! What the aiming guides draw: the kernel's own run of the shot, from the cue
//! ball's way to its first contact on to where the two balls next touch anything.

use pool_core::{simulate, BallId, EventKind, ShotParams, SimOptions, SystemState};

/// Every path has this many points, evenly spaced in time.
pub const POINTS: usize = 24;

/// `ball` touches a cushion, a pocket, the floor or another ball.
fn touches(kind: &EventKind, ball: BallId) -> bool {
    match *kind {
        EventKind::BallBall { b1, b2 } => b1 == ball || b2 == ball,
        EventKind::BallLinearCushion { ball: b, .. }
        | EventKind::BallCircularCushion { ball: b, .. }
        | EventKind::BallPocket { ball: b, .. }
        | EventKind::BallOffTable { ball: b } => b == ball,
        _ => false,
    }
}

/// `[id, x, y, ...]`: the ball met first and three paths of POINTS points — the cue
/// ball to the contact, that ball after it, the cue ball after it. When a cushion
/// or nothing comes first, id is -1 and only the first path is there.
pub fn run(sys: &SystemState, shot: &ShotParams, options: &SimOptions) -> Vec<f64> {
    let Ok(rec) = simulate(sys, shot, options) else { return Vec::new() };
    let sampler = rec.sampler();
    let mut all = Vec::new();
    let mut path = |out: &mut Vec<f64>, id: BallId, from: f64, to: f64| {
        for n in 0..POINTS {
            sampler.sample_at(from + (to - from) * n as f64 / (POINTS - 1) as f64, &mut all);
            if let Some(b) = all.iter().find(|b| b.id == id) {
                out.extend_from_slice(&[b.pos.x, b.pos.y]);
            }
        }
    };
    let cue = BallId(0);
    let end = rec.duration();
    let first = rec.events.iter().find(|e| touches(&e.kind, cue));
    let t = first.map_or(end, |e| e.t);
    let mut out = vec![-1.0];
    path(&mut out, cue, 0.0, t);
    if let Some(EventKind::BallBall { b1, b2 }) = first.map(|e| &e.kind) {
        let met = if *b1 == cue { *b2 } else { *b1 };
        out[0] = f64::from(met.0);
        for id in [met, cue] {
            let next = rec.events.iter().find(|e| e.t > t + 1e-6 && touches(&e.kind, id));
            path(&mut out, id, t, next.map_or(end, |e| e.t));
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::layout;
    use pool_core::MotionState;

    #[test]
    fn a_half_ball_hit() {
        let mut sys = SystemState::nine_ball_rack(1);
        for b in sys.balls.iter_mut().filter(|b| b.id.0 > 1) {
            b.state.motion = MotionState::Pocketed;
        }
        assert!(layout::place(&mut sys, 0, 0.0, -0.5) && layout::place(&mut sys, 1, 0.028575, 0.0));
        let up = std::f64::consts::FRAC_PI_2;
        let shot = ShotParams { v0: 2.5, phi: up, theta: 0.0, a: 0.0, b: 0.0, seed: 0 };
        let p = run(&sys, &shot, &SimOptions::realistic());
        assert_eq!((p[0], p.len()), (1.0, 1 + 3 * 2 * POINTS));
        let end = |k: usize| (p[k * 2 * POINTS - 1], p[k * 2 * POINTS]);
        let ghost = end(1);
        assert!(ghost.0.abs() < 1e-3 && (ghost.1 + 0.0495).abs() < 1e-3, "ghost ball {ghost:?}");
        assert!(end(2).0 > 0.3 && end(2).1 > 0.5, "the object ball goes right {:?}", end(2));
        assert!(end(3).0 < -0.1, "the cue ball goes left {:?}", end(3));

        let p = run(&sys, &ShotParams { phi: -up, ..shot }, &SimOptions::realistic());
        assert_eq!((p[0], p.len()), (-1.0, 1 + 2 * POINTS));
        assert!((p[2 * POINTS] + 1.27 - 0.028575).abs() < 0.01, "stops at the cushion {p:?}");
    }
}
