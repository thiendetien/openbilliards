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

/// Where ball `id` is in the list.
fn at(sys: &SystemState, id: u8) -> Option<usize> {
    sys.balls.iter().position(|b| b.id.0 == id)
}

fn swap(sys: &mut SystemState, i: usize, j: usize) {
    let (p, q) = (sys.balls[i].state.pos, sys.balls[j].state.pos);
    sys.balls[i].state.pos = q;
    sys.balls[j].state.pos = p;
}

/// Shuffle a fresh rack and set it down slightly off. Balls that touch keep touching: the rack
/// moves whole. Nine balls: the 1 in front, the 9 in the middle, the 2 at the back. Ten: the 1 in
/// front, the 10 in the middle, the 2 and the 3 at the back corners. Fifteen: the 8 in the middle, a solid and a stripe at the corners.
/// `high` (nine balls): the 9 stands on the foot spot instead of the 1, the rack two rows nearer
/// the breaker.
pub fn by_hand(sys: &mut SystemState, seed: u64, high: bool) {
    let mut dice = Dice(seed ^ 0x9_ba11);
    let Some(apex) = at(sys, 1).map(|i| sys.balls[i].state.pos) else { return };
    match sys.balls.len() {
        10 => nine(sys, &mut dice, apex),
        11 => ten(sys, &mut dice),
        _ => fifteen(sys, &mut dice),
    }
    let up = at(sys, 9).filter(|_| high && sys.balls.len() == 10).map_or(0.0, |i| apex.y - sys.balls[i].state.pos.y);
    let (dx, dy) = (dice.spread() * OFF_SPOT, dice.spread() * OFF_SPOT + up);
    let (sin, cos) = (dice.spread() * TURNED).sin_cos();
    for b in sys.balls.iter_mut().filter(|b| b.id.0 != 0) {
        let (x, y) = (b.state.pos.x - apex.x, b.state.pos.y - apex.y);
        b.state.pos = Vec3::new(apex.x + dx + x * cos - y * sin, apex.y + dy + x * sin + y * cos, b.state.pos.z);
    }
}

/// Every object ball that is `loose` ends up in the place of another.
fn shuffle(sys: &mut SystemState, dice: &mut Dice, loose: impl Fn(u8) -> bool) {
    let top = sys.balls.len() as u8;
    let loose: Vec<usize> = (1..top).filter(|&id| loose(id)).filter_map(|id| at(sys, id)).collect();
    for i in (1..loose.len()).rev() {
        let j = (dice.next() % (i as u64 + 1)) as usize;
        swap(sys, loose[i], loose[j]);
    }
}

fn nine(sys: &mut SystemState, dice: &mut Dice, apex: Vec3) {
    let back = (1..=9).filter_map(|id| at(sys, id)).max_by(|a, b| {
        let y = |i: usize| (sys.balls[i].state.pos.y - apex.y).abs();
        y(*a).total_cmp(&y(*b))
    });
    if let (Some(two), Some(back)) = (at(sys, 2), back) {
        swap(sys, two, back);
    }
    shuffle(sys, dice, |id| (3..=8).contains(&id));
}

fn ten(sys: &mut SystemState, dice: &mut Dice) {
    if let Some(two) = at(sys, 2) {
        let (_, right) = corners(sys);
        swap(sys, two, right);
    }
    if let Some(three) = at(sys, 3) {
        let (left, _) = corners(sys);
        swap(sys, three, left);
    }
    shuffle(sys, dice, |id| (4..=9).contains(&id));
}

fn fifteen(sys: &mut SystemState, dice: &mut Dice) {
    shuffle(sys, dice, |id| id != 8);
    let (left, right) = corners(sys);
    let solid = |sys: &SystemState, i: usize| sys.balls[i].id.0 < 8;
    if solid(sys, left) == solid(sys, right) {
        let other = |&i: &usize| !matches!(sys.balls[i].id.0, 0 | 8) && solid(sys, i) != solid(sys, right);
        let others: Vec<usize> = (0..sys.balls.len()).filter(other).collect();
        swap(sys, right, others[(dice.next() % others.len() as u64) as usize]);
    }
}

/// The two balls at the back corners of a triangle.
fn corners(sys: &SystemState) -> (usize, usize) {
    // (the corner to the left is the farthest back and to the left, and so on)
    let far = |side: f64| {
        let reach = |i: &usize| sys.balls[*i].state.pos.y + side * sys.balls[*i].state.pos.x;
        (0..sys.balls.len()).filter(|&i| sys.balls[i].id.0 != 0).max_by(|a, b| reach(a).total_cmp(&reach(b))).unwrap_or(0)
    };
    (far(-1.0), far(1.0))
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
    fn ten_and_fifteen_have_their_money_ball_in_the_middle() {
        for seed in 0..200 {
            let place = |sys: &SystemState, id: u8| sys.balls[at(sys, id).unwrap()].state.pos;
            let mut ten = SystemState::ten_ball_rack(seed);
            let (front, middle) = (place(&ten, 1), place(&ten, 10));
            by_hand(&mut ten, seed, true);
            assert!((place(&ten, 1) - front).norm() < 0.003 && (place(&ten, 10) - middle).norm() < 0.003);
            let (l, r) = corners(&ten);
            assert_eq!((ten.balls[l].id.0, ten.balls[r].id.0), (3, 2));
            let mut all = SystemState::fifteen_ball_rack(seed);
            let middle = place(&all, 8);
            by_hand(&mut all, seed, false);
            assert!((place(&all, 8) - middle).norm() < 0.003);
            let (l, r) = corners(&all);
            assert_ne!(all.balls[l].id.0 < 8, all.balls[r].id.0 < 8);
            for sys in [&ten, &all] {   // nobody inside another
                for (i, a) in sys.balls.iter().enumerate() {
                    for b in &sys.balls[..i] {
                        assert!((a.state.pos - b.state.pos).norm() > 2.0 * a.params.r - 1e-6);
                    }
                }
            }
        }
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
