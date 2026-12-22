// Copyright (c) 2026 Bida Sim fork authors.

//! Putting balls on the table: ball in hand, spotting, practice layouts.

use pool_core::{MotionState, SystemState, Vec3};

/// Balls placed by hand keep this gap, so they never start out touching [m].
const GAP: f64 = 2e-4;

/// Can the centre of ball `id` lie at (x, y): on the bed, clear of the others?
pub fn free(sys: &SystemState, id: u8, x: f64, y: f64) -> bool {
    let Some(r) = sys.balls.first().map(|b| b.params.r) else { return false };
    let (hw, hl) = (sys.table.width / 2.0 - r - GAP, sys.table.length / 2.0 - r - GAP);
    x.abs() <= hw
        && y.abs() <= hl
        && sys.balls.iter().all(|b| {
            b.id.0 == id || b.state.motion == MotionState::Pocketed || {
                let (dx, dy) = (b.state.pos.x - x, b.state.pos.y - y);
                (dx * dx + dy * dy).sqrt() >= r + b.params.r + GAP
            }
        })
}

/// Put ball `id` at rest at (x, y), if there is room.
pub fn place(sys: &mut SystemState, id: u8, x: f64, y: f64) -> bool {
    if !free(sys, id, x, y) {
        return false;
    }
    let Some(b) = sys.balls.iter_mut().find(|b| b.id.0 == id) else { return false };
    b.state.pos = Vec3::new(x, y, b.params.r);
    b.state.vel = Vec3::new(0.0, 0.0, 0.0);
    b.state.avel = Vec3::new(0.0, 0.0, 0.0);
    b.state.pinch = None;
    b.state.motion = MotionState::Stationary;
    true
}

/// Spot a ball: on the foot spot, else on the long string behind it as near as
/// possible, else in front of it (WPA 1.5).
pub fn spot(sys: &mut SystemState, id: u8) -> bool {
    let foot = sys.table.length / 4.0;
    let steps = |dir: f64| (0..700).map(move |i| foot + dir * f64::from(i) * 0.001);
    let ys: Vec<f64> = steps(1.0).chain(steps(-1.0)).collect();
    ys.into_iter().any(|y| place(sys, id, 0.0, y))
}
