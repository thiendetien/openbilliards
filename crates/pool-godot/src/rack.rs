// Copyright (c) 2026 Bida Sim fork authors.

//! Racking by hand. The kernel's rack is perfect: always the same order, dead
//! straight, on the spot. A person drops the balls in any order and never sets
//! the triangle down quite the same way twice, and that is what makes breaks differ.

use pool_core::{SystemState, Vec3};

/// How far off the foot spot the rack may stand [m], and how far it may be turned [rad].
const OFF_SPOT: f64 = 0.0012;
const TURNED: f64 = 0.007;

/// Splitmix64: the same seed racks the same way.
struct Dice(u64);

impl Dice {
    fn next(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(0x9e37_79b9_7f4a_7c15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
        z ^ (z >> 31)
    }

    /// -1 .. 1
    fn spread(&mut self) -> f64 {
        self.next() as f64 / u64::MAX as f64 * 2.0 - 1.0
    }
}

/// Shuffle a fresh nine-ball rack (the 1 stays in front, the 9 in the middle) and
/// set it down slightly off. Balls that touch keep touching: the rack moves whole.
pub fn by_hand(sys: &mut SystemState, seed: u64) {
    let mut dice = Dice(seed ^ 0x9_ba11);
    let at = |sys: &SystemState, id: u8| sys.balls.iter().position(|b| b.id.0 == id);
    let Some(apex) = at(sys, 1).map(|i| sys.balls[i].state.pos) else { return };
    let loose: Vec<usize> = (2..=8).filter_map(|id| at(sys, id)).collect();
    for i in (1..loose.len()).rev() {
        let j = (dice.next() % (i as u64 + 1)) as usize;
        let (p, q) = (sys.balls[loose[i]].state.pos, sys.balls[loose[j]].state.pos);
        sys.balls[loose[i]].state.pos = q;
        sys.balls[loose[j]].state.pos = p;
    }
    let (dx, dy) = (dice.spread() * OFF_SPOT, dice.spread() * OFF_SPOT);
    let (sin, cos) = (dice.spread() * TURNED).sin_cos();
    for b in sys.balls.iter_mut().filter(|b| b.id.0 != 0) {
        let (x, y) = (b.state.pos.x - apex.x, b.state.pos.y - apex.y);
        b.state.pos = Vec3::new(apex.x + dx + x * cos - y * sin, apex.y + dy + x * sin + y * cos, b.state.pos.z);
    }
}
