// Copyright (c) 2026 Bida Sim fork authors.

//! Which events of a shot are heard, and how strongly. Strength is the struck
//! ball's velocity CHANGE (the normal impulse), so a thin cut or a grazing rail
//! touch is quiet even at high ball speed. Same law as web/app/sound.js.

use std::collections::HashMap;

use pool_core::{EventKind, ShotRecord};

/// Settling micro-contacts below this velocity change [m/s] stay silent.
const MIN_DV: f64 = 0.04;

/// Flat `[t, kind, strength, x, y]` per audible event, in time order. Kinds:
/// 0 tip, 1 ball-ball, 2 cushion, 3 pocket, 4 landing on the bed,
/// 5 a rack bursting open.
pub fn cues(record: &ShotRecord) -> Vec<f64> {
    let mut vel: HashMap<_, [f64; 3]> = HashMap::new(); // absent = at rest
    let mut out = Vec::new();
    for e in &record.events {
        let speed = |id| vel.get(&id).map_or(0.0, |v| (v[0] * v[0] + v[1] * v[1] + v[2] * v[2]).sqrt());
        let dv = |id| {
            let Some((_, s)) = e.post.iter().find(|p| p.0 == id) else { return 0.0 };
            let p = vel.get(&id).copied().unwrap_or([0.0; 3]);
            ((s.vel.x - p[0]).powi(2) + (s.vel.y - p[1]).powi(2) + (s.vel.z - p[2]).powi(2)).sqrt()
        };
        let heard = match e.kind {
            EventKind::Strike { ball } => Some((0.0, dv(ball) / 8.0, ball)),
            // a break cluster resolves as ONE event over many balls: take the hardest
            EventKind::BallBall { b1, .. } => {
                let v = e.post.iter().map(|p| dv(p.0)).fold(0.0, f64::max);
                let kind = if e.post.len() > 4 { 5.0 } else { 1.0 };
                (v >= MIN_DV).then_some((kind, v / 7.0, b1))
            }
            EventKind::BallLinearCushion { ball, .. } | EventKind::BallCircularCushion { ball, .. } => {
                let v = dv(ball);
                (v >= MIN_DV).then_some((2.0, v / 9.0, ball))
            }
            EventKind::BallPocket { ball, .. } => Some((3.0, 0.3 + speed(ball) / 5.0, ball)),
            EventKind::BallTable { ball } => {
                let v = dv(ball);
                (v >= 0.15).then_some((4.0, v / 5.0, ball))
            }
            _ => None,
        };
        if let Some((kind, strength, ball)) = heard {
            let (x, y) = e.post.iter().find(|p| p.0 == ball).map_or((0.0, 0.0), |p| (p.1.pos.x, p.1.pos.y));
            out.extend_from_slice(&[e.t, kind, strength.clamp(0.02, 1.0), x, y]);
        }
        for (id, s) in &e.post {
            vel.insert(*id, [s.vel.x, s.vel.y, s.vel.z]);
        }
    }
    out
}
