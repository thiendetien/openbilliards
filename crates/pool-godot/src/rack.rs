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

/// Shuffle a fresh nine-ball rack (the 1 in front, the 9 in the middle, the 2 at the back) and
/// set it down slightly off. Balls that touch keep touching: the rack moves whole.
/// `high`: the 9 stands on the foot spot instead of the 1, the rack two rows nearer the breaker.
pub fn by_hand(sys: &mut SystemState, seed: u64, high: bool) {
    let mut dice = Dice(seed ^ 0x9_ba11);
    let at = |sys: &SystemState, id: u8| sys.balls.iter().position(|b| b.id.0 == id);
    let Some(apex) = at(sys, 1).map(|i| sys.balls[i].state.pos) else { return };
    let back = (1..=9).filter_map(|id| at(sys, id)).max_by(|a, b| {
        let y = |i: usize| (sys.balls[i].state.pos.y - apex.y).abs();
        y(*a).total_cmp(&y(*b))
    });
    if let (Some(two), Some(back)) = (at(sys, 2), back) {
        let (p, q) = (sys.balls[two].state.pos, sys.balls[back].state.pos);
        sys.balls[two].state.pos = q;
        sys.balls[back].state.pos = p;
    }
    let loose: Vec<usize> = (3..=8).filter_map(|id| at(sys, id)).collect();
    for i in (1..loose.len()).rev() {
        let j = (dice.next() % (i as u64 + 1)) as usize;
        let (p, q) = (sys.balls[loose[i]].state.pos, sys.balls[loose[j]].state.pos);
        sys.balls[loose[i]].state.pos = q;
        sys.balls[loose[j]].state.pos = p;
    }
    let up = at(sys, 9).filter(|_| high).map_or(0.0, |i| apex.y - sys.balls[i].state.pos.y);
    let (dx, dy) = (dice.spread() * OFF_SPOT, dice.spread() * OFF_SPOT + up);
    let (sin, cos) = (dice.spread() * TURNED).sin_cos();
    for b in sys.balls.iter_mut().filter(|b| b.id.0 != 0) {
        let (x, y) = (b.state.pos.x - apex.x, b.state.pos.y - apex.y);
        b.state.pos = Vec3::new(apex.x + dx + x * cos - y * sin, apex.y + dy + x * sin + y * cos, b.state.pos.z);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn one_in_front_nine_in_the_middle_two_at_the_back() {
        let mut orders = std::collections::HashSet::new();
        for seed in 0..200 {
            let mut sys = SystemState::nine_ball_rack(seed);
            by_hand(&mut sys, seed, false);
            let mut row: Vec<(u8, f64)> = sys.balls.iter().filter(|b| b.id.0 != 0).map(|b| (b.id.0, b.state.pos.y)).collect();
            row.sort_by(|a, b| a.1.total_cmp(&b.1));
            assert_eq!((row[0].0, row[8].0), (1, 2));
            let nine = sys.balls.iter().find(|b| b.id.0 == 9).unwrap().state.pos;
            assert!((nine.y - 0.5 * (row[0].1 + row[8].1)).abs() < 1e-3 && nine.x.abs() < 0.003);
            orders.insert(row.iter().map(|r| r.0).collect::<Vec<_>>());
        }
        assert!(orders.len() > 100, "only {} orders", orders.len());
    }

    #[test]
    fn a_high_rack_has_the_nine_on_the_spot() {
        for seed in 0..50 {
            let fresh = SystemState::nine_ball_rack(seed);
            let at = |sys: &SystemState, id: u8| sys.balls.iter().find(|b| b.id.0 == id).unwrap().state.pos;
            let spot = at(&fresh, 1);
            for (high, on_spot) in [(false, 1), (true, 9)] {
                let mut sys = fresh.clone();
                by_hand(&mut sys, seed, high);
                let p = at(&sys, on_spot);
                assert!((p.x - spot.x).hypot(p.y - spot.y) < 0.003, "ball {on_spot} at {p:?}");
            }
        }
    }
}
