// Copyright (c) 2026 Bida Sim fork authors.

//! The physics as it is actually played — this game's table, cloth, balls, cue
//! and cushions — measured against the textbook formulas and published numbers.
//! `cargo test --release physics_test -- --nocapture --test-threads 1` prints
//! the measurements.

use std::f64::consts::{FRAC_PI_2, FRAC_PI_4, PI};

use pool_core::{
    simulate, BallState, Event, EventKind, MotionState, ShotParams, ShotRecord, SimOptions, SystemState, Vec3, G,
};

use crate::cues::Cue;
use crate::{equip, layout};

const TABLE: &str = "pool_pro_9ft";
const R: f64 = 0.028575;
const DIAMOND: f64 = 0.3175;

/// The game's table with only these balls on it.
fn table(balls: &[(u8, f64, f64)]) -> (SystemState, SimOptions) {
    let r = equip(TABLE).unwrap();
    let mut sys = r.nine_ball_rack(1);
    for b in &mut sys.balls {
        b.state.motion = MotionState::Pocketed;
    }
    for &(id, x, y) in balls {
        assert!(layout::place(&mut sys, id, x, y), "no room for ball {id} at {x}, {y}");
    }
    (sys, r.options)
}

fn shot(v0: f64, phi: f64, a: f64, b: f64) -> ShotParams {
    ShotParams { v0, phi, theta: 0.0, a, b, seed: 0 }
}

fn play(balls: &[(u8, f64, f64)], s: ShotParams) -> ShotRecord {
    let (sys, options) = table(balls);
    simulate(&sys, &s, &options).unwrap()
}

/// State of a ball right after an event.
fn post(e: &Event, id: u8) -> Option<&BallState> {
    e.post.iter().find(|(b, _)| b.0 == id).map(|(_, s)| s)
}

fn first(rec: &ShotRecord, kind: impl Fn(&EventKind) -> bool) -> Option<&Event> {
    rec.events.iter().find(|e| kind(&e.kind))
}

fn hit(rec: &ShotRecord) -> &Event {
    first(rec, |k| matches!(k, EventKind::BallBall { .. })).expect("the balls touch")
}

/// Direction in degrees, from +y towards +x.
fn heading(v: Vec3) -> f64 {
    v.x.atan2(v.y).to_degrees()
}

fn speed(v: Vec3) -> f64 {
    v.norm()
}

fn position(rec: &ShotRecord, id: u8, t: f64) -> Vec3 {
    let mut out = Vec::new();
    rec.sampler().sample_at(t, &mut out);
    out.iter().find(|s| s.id.0 == id).unwrap().pos
}

fn energy(s: &BallState) -> f64 {
    let m = 0.170097;
    let spin = 0.2 * m * R * R * s.avel.norm().powi(2);
    0.5 * m * s.vel.norm().powi(2) + spin + m * G * (s.pos.z - R).max(0.0)
}

/// Heading of a ball once it rolls again after the event at `t`.
fn settled(rec: &ShotRecord, id: u8, t: f64) -> Option<Vec3> {
    rec.events
        .iter()
        .filter(|e| e.t > t)
        .find(|e| matches!(e.kind, EventKind::Transition { ball, to: MotionState::Rolling, .. } if ball.0 == id))
        .and_then(|e| post(e, id))
        .map(|s| s.vel)
}

/// Where to put the cue ball for a cut: the object ball stands at the origin and
/// goes along +y, `cut` degrees off the line of the shot. Returns (x, y, phi).
fn cut(angle: f64, gap: f64) -> (f64, f64, f64) {
    let a = angle.to_radians();
    let d = 2.0 * R + 1e-6;
    // ghost ball right below the object ball, the cue ball back along the shot
    (-gap * a.sin(), -d - gap * a.cos(), FRAC_PI_2 - a)
}

#[test]
fn sliding_then_rolling_follows_the_formulas() {
    let cloth = equip(TABLE).unwrap().cloth;
    for v0 in [0.2, 0.3, 0.4] {
        let rec = play(&[(0, 0.0, -1.1)], shot(v0, FRAC_PI_2, 0.0, 0.0));
        let v = speed(post(&rec.events[0], 0).unwrap().vel);
        let roll = first(&rec, |k| matches!(k, EventKind::Transition { to: MotionState::Rolling, .. })).unwrap();
        let ratio = speed(post(roll, 0).unwrap().vel) / v;
        let dist = position(&rec, 0, rec.duration()).y + 1.1;
        let want = 12.0 * v * v / (49.0 * cloth.u_s * G) + (5.0 / 7.0 * v).powi(2) / (2.0 * cloth.u_r * G);
        println!(
            "cue {v0} m/s -> ball {v:.3}; rolls at {ratio:.4} (5/7 = 0.7143) after {:.4} s ({:.4}); stops after {dist:.3} m ({want:.3})",
            roll.t,
            2.0 * v / (7.0 * cloth.u_s * G)
        );
        assert!((ratio - 5.0 / 7.0).abs() < 1e-3 && (dist - want).abs() < 0.01);
        assert!((roll.t - 2.0 * v / (7.0 * cloth.u_s * G)).abs() < 1e-3);
    }
}

#[test]
fn a_full_stun_shot_stops_the_cue_ball() {
    let (x, y, phi) = cut(0.0, 0.05);
    let rec = play(&[(0, x, y), (1, 0.0, 0.0)], shot(2.0, phi, 0.0, 0.0));
    let e = hit(&rec);
    let (c, o) = (speed(post(e, 0).unwrap().vel), speed(post(e, 1).unwrap().vel));
    println!("full stun: cue ball keeps {:.1} % of the speed, object ball gets {:.1} %", 100.0 * c / (c + o), 100.0 * o / (c + o));
    assert!((o / (c + o) - 0.975).abs() < 0.005);
}

#[test]
fn stun_leaves_at_a_right_angle() {
    for angle in [15.0, 30.0, 45.0, 60.0] {
        let (x, y, phi) = cut(angle, 0.01);
        let rec = play(&[(0, x, y), (1, 0.0, 0.0)], shot(4.0, phi, 0.0, 0.0));
        let e = hit(&rec);
        let between = (heading(post(e, 0).unwrap().vel) - heading(post(e, 1).unwrap().vel)).abs();
        println!("stun, cut {angle}: {between:.1} deg between the balls");
        assert!((82.0..=94.0).contains(&between), "{between}");
    }
}

#[test]
fn a_rolling_cue_ball_obeys_the_30_degree_rule() {
    // Dr. Dave: 27-34 deg for any hit from a quarter ball to three quarters.
    for fraction in [0.25, 0.375, 0.5, 0.625, 0.75f64] {
        let angle = (1.0 - fraction).asin().to_degrees();
        let (x, y, phi) = cut(angle, 0.5);
        let rec = play(&[(0, x, y), (1, 0.0, 0.0)], shot(0.8, phi, 0.0, 0.3));
        let e = hit(&rec);
        let bend = (heading(settled(&rec, 0, e.t).unwrap()) - angle).abs();
        println!("rolling, {fraction} ball: turns {bend:.1} deg");
        assert!((24.0..=36.0).contains(&bend), "{bend}");
    }
}

#[test]
fn follow_and_draw_grow_with_the_tip_offset() {
    let mut last = -9.0;
    for b in [-0.6, -0.4, -0.2, 0.0, 0.2, 0.4, 0.6] {
        let rec = play(&[(0, 0.0, -0.45), (1, 0.0, 0.0)], shot(2.6, FRAC_PI_2, 0.0, b));
        let e = hit(&rec);
        let from = post(e, 0).unwrap().pos.y;
        // up to the first rail or ball it meets again
        let end = rec
            .events
            .iter()
            .find(|n| n.t > e.t + 1e-9 && post(n, 0).is_some() && !matches!(n.kind, EventKind::Transition { .. } | EventKind::BallTable { .. }))
            .map_or(rec.duration(), |n| n.t);
        let went = position(&rec, 0, end).y - from;
        println!("tip {b:+.1} R: cue ball goes {went:+.2} m after a full hit");
        assert!(went > last - 0.02, "{went} after {last}");
        last = went;
    }
    assert!(last > 0.4);
}

#[test]
fn throw_matches_the_published_range() {
    // Dr. Dave: 4-6 deg at most, at slow stun half-ball hits, less with speed.
    let throw = |v0: f64, a: f64| {
        let (x, y, phi) = cut(30.0, 0.006);
        let rec = play(&[(0, x, y), (1, 0.0, 0.0)], shot(v0, phi, a, 0.0));
        let e = hit(&rec);
        let c = post(e, 0).unwrap().pos - post(e, 1).unwrap().pos;
        heading(post(e, 1).unwrap().vel) - heading(Vec3::new(-c.x, -c.y, 0.0))
    };
    let mut last = 9.0;
    for v0 in [0.5, 1.0, 2.0, 4.0, 7.0] {
        let t = throw(v0, 0.0).abs();
        println!("half-ball stun, cue {v0} m/s: throw {t:.2} deg");
        assert!(t < last && t < 6.0);
        last = t;
    }
    assert!(throw(0.5, 0.0).abs() > 4.0);
    // cutting to the left of the shot: left english is outside, right is inside
    for a in [-0.5, -0.25, 0.25, 0.5] {
        println!("  with side {a:+}: {:+.2} deg (none: {:+.2})", throw(1.0, a), throw(1.0, 0.0));
    }
    assert!(throw(1.0, -0.5) * throw(1.0, 0.5) < 0.0 || throw(1.0, -0.5).abs() < throw(1.0, 0.0).abs());
}

#[test]
fn english_squirts_the_cue_ball_the_other_way() {
    for a in [0.2, 0.4, 0.6] {
        let rec = play(&[(0, 0.0, -0.6)], shot(3.0, FRAC_PI_2, a, 0.0));
        let squirt = heading(post(&rec.events[0], 0).unwrap().vel);
        println!("tip {a} R right: squirt {squirt:+.2} deg");
        assert!(squirt < 0.0 && squirt > -4.0);
    }
}

/// A sliding bank into the corner as in TP B.28: the cue ball comes from the
/// diamond `from` on the opposite rail, through the diamond `aim` on the banking
/// rail (+x). Returns how far from the corner it lands [diamonds], + is short of it.
fn bank(aim: f64, from: f64, options: &SimOptions) -> f64 {
    let (mut sys, _) = table(&[]);
    let half = sys.table.width / 2.0;
    let corner = -sys.table.length / 2.0;
    let d = 0.34 * DIAMOND;   // the diamonds stand this far behind the cushion nose
    let slope = (aim - from) * DIAMOND / (2.0 * (half + d));
    let x = half - R - 0.15;
    let y = corner + from * DIAMOND + slope * (x + half + d);
    assert!(layout::place(&mut sys, 0, x, y));
    let rec = simulate(&sys, &shot(4.0, slope.atan(), 0.0, 0.0), options).unwrap();
    let e = first(&rec, |k| matches!(k, EventKind::BallLinearCushion { .. })).unwrap();
    let next = rec.events.iter().find(|n| n.t > e.t && !matches!(n.kind, EventKind::Transition { .. } | EventKind::BallTable { .. }));
    let end = next.map_or(rec.duration(), |n| n.t) - 1e-3;
    let (p, q) = (position(&rec, 0, end), position(&rec, 0, end - 0.01));
    // the last bit of the path, run on to the nose line
    (p.y + (p.y - q.y) / (q.x - p.x) * (p.x + half) - corner) / DIAMOND
}

#[test]
fn banks_match_a_measured_table() {
    // Dr. Dave TP B.28, sliding banks on a 9 ft table with these pockets and
    // rails: where the cue has to lie to bank into the corner.
    let want = [1.40, 2.93, 4.52, 5.60, 6.92];
    let good = equip(TABLE).unwrap().options;
    let old = SimOptions { cushion_model: Default::default(), cushion_friction: Default::default(), ..good };
    let line = |aim: f64, options: &SimOptions| {
        let (mut lo, mut hi) = (aim, 3.6 * aim + 0.5);
        for _ in 0..30 {
            let mid = (lo + hi) / 2.0;
            if bank(aim, mid, options) > 0.0 { lo = mid } else { hi = mid }
        }
        lo
    };
    let mut miss = [0.0f64; 2];
    for (i, w) in want.iter().enumerate() {
        let aim = 0.5 * (i + 1) as f64;
        let got = [line(aim, &good), line(aim, &old)];
        println!("bank through {aim}: measured from {w:.2}, game {:.2}, default cushions {:.2}", got[0], got[1]);
        for k in 0..2 {
            miss[k] += (got[k] - w).abs() / want.len() as f64;
        }
    }
    println!("average miss: game {:.2}, default cushions {:.2} diamonds", miss[0], miss[1]);
    assert!(miss[0] < 0.35 && miss[0] < miss[1], "{miss:?}");
}

#[test]
fn side_spin_kicks_one_two_three_diamonds() {
    // Dr. Dave: a third, two thirds and full english bring a ball sent straight
    // up the table back 1, 2 and 3 diamonds to the side.
    for third in 1..=3 {
        let rec = play(&[(0, -0.45, -1.2)], shot(2.4, FRAC_PI_2, 0.5 * f64::from(third) / 3.0, 0.0));
        let mut rails = rec.events.iter().filter(|e| matches!(e.kind, EventKind::BallLinearCushion { .. }));
        let back = rails.nth(1).unwrap();
        let off = (post(back, 0).unwrap().pos.x + 0.45) / DIAMOND;
        println!("english {third}/3: comes back {off:.2} diamonds over");
        assert!((off - f64::from(third)).abs() < 0.3, "{off}");
    }
}

#[test]
fn a_ball_loses_a_real_share_of_speed_on_a_rail() {
    for v0 in [0.6, 1.5, 3.0, 6.0] {
        let rec = play(&[(0, 0.2, 0.9)], shot(v0, FRAC_PI_2, 0.0, 0.3));
        let e = first(&rec, |k| matches!(k, EventKind::BallLinearCushion { .. })).unwrap();
        let after = speed(post(e, 0).unwrap().vel);
        let before = speed(position(&rec, 0, e.t - 1e-4) - position(&rec, 0, e.t - 1.1e-3)) / 1e-3;
        let kept = after / before;
        println!("straight into a rail at {before:.2} m/s: {:.0} % comes back", kept * 100.0);
        assert!((0.55..0.95).contains(&kept));
    }
}

#[test]
fn pockets_take_less_from_a_harder_or_steeper_shot() {
    let (sys, _) = table(&[]);
    let corner = sys.table.pockets.iter().find(|p| p.center.x > 0.5 && p.center.y > 1.0).unwrap().center;
    let side = sys.table.pockets.iter().find(|p| p.center.x > 0.5 && p.center.y.abs() < 0.1).unwrap().center;
    // How far to either side a shot from 0.8 m may be aimed and still drop,
    // as a width at the pocket [mm].
    let width = |at: Vec3, from: f64, v0: f64| {
        let (x, y) = (at.x - 0.8 * from.cos(), at.y - 0.8 * from.sin());
        (-120..=120)
            .filter(|i| {
                let off = f64::from(*i) * 0.0005;
                let rec = play(&[(0, x, y)], shot(v0, from + off, 0.0, 0.0));
                // straight in: before any long way round
                let far = rec.events.iter().filter(|e| matches!(e.kind, EventKind::BallLinearCushion { .. })).count();
                far <= 2 && first(&rec, |k| matches!(k, EventKind::BallPocket { .. })).is_some()
            })
            .count() as f64
            * 0.4
    };
    for (name, at, angles) in [("corner", corner, [45.0, 60.0, 75.0f64]), ("side", side, [0.0, 25.0, 45.0])] {
        let mut row = Vec::new();
        for deg in angles {
            row.push([0.8, 2.0, 5.0].map(|v| width(at, deg.to_radians(), v)));
            println!("{name} pocket, from {deg} deg: takes {:?} mm at cue 0.8 / 2 / 5 m/s", row.last().unwrap());
        }
        assert!(row[0][0] > 40.0 && row[0][0] >= row[0][2], "{row:?}");
        assert!(row[2][2] < row[0][2], "{row:?}");
    }
}

#[test]
fn the_break_spreads_and_pots_like_a_real_one() {
    // Professional events count 25-36 % dry breaks; nearly all break from close
    // to a long rail, because a square hit from the middle rarely pots.
    let r = equip(TABLE).unwrap();
    let mut dry_rate = Vec::new();
    for (name, x, v0) in [("the middle", 0.0, 7.0), ("the side rail", 0.55, 7.0), ("the side rail", 0.55, 8.0), ("the side rail", 0.55, 9.0)] {
        let (mut potted, mut dry, mut scratch, mut rails, mut ball) = (0, 0, 0, 0, 0.0);
        let n = 300;
        for seed in 0..n {
            let mut sys = r.nine_ball_rack(seed);
            assert!(layout::place(&mut sys, 0, x, -0.64));
            let one = sys.balls.iter().find(|b| b.id.0 == 1).unwrap().state.pos;
            let rec = simulate(&sys, &shot(v0, (one.y + 0.64).atan2(one.x - x), 0.0, 0.0), &r.options).unwrap();
            ball = speed(post(&rec.events[0], 0).unwrap().vel);
            let (mut down, mut rail) = (Vec::new(), Vec::new());
            for e in &rec.events {
                match e.kind {
                    EventKind::BallPocket { ball, .. } => down.push(ball.0),
                    EventKind::BallLinearCushion { ball, .. } if ball.0 != 0 && !rail.contains(&ball.0) => rail.push(ball.0),
                    _ => {}
                }
            }
            rails += rail.len();
            scratch += usize::from(down.contains(&0));
            let own = down.iter().filter(|b| **b != 0).count();
            potted += own;
            dry += usize::from(own == 0);
        }
        let per = |k: usize| k as f64 / n as f64;
        println!(
            "break from {name}, ball at {:.0} mph: {:.2} balls down, dry {:.0} %, scratch {:.0} %, {:.1} of 9 reach a rail",
            ball * 2.237, per(potted), 100.0 * per(dry), 100.0 * per(scratch), per(rails)
        );
        assert!(per(rails) > 5.0 && ball * 2.237 < 35.0);
        dry_rate.push(per(dry));
    }
    assert!(dry_rate[1..].iter().all(|d| *d < 0.45 && *d < dry_rate[0]), "{dry_rate:?}");
}

#[test]
fn jump_and_masse_work() {
    let mut s = shot(3.5, FRAC_PI_2, 0.0, 0.0);
    s.theta = 45f64.to_radians();
    let rec = play(&[(0, 0.0, -0.8)], s);
    let top = (0..600).map(|i| position(&rec, 0, f64::from(i) * 0.001).z).fold(0.0, f64::max);
    println!("45 deg, 3.5 m/s: the cue ball jumps {:.0} mm", (top - R) * 1e3);
    assert!(top - R > 0.03);
    s = shot(1.6, FRAC_PI_2, 0.4, 0.0);
    s.theta = 60f64.to_radians();
    let rec = play(&[(0, 0.0, -0.8)], s);
    let v0 = heading(post(&rec.events[0], 0).unwrap().vel);
    let rail = first(&rec, |k| matches!(k, EventKind::BallLinearCushion { .. })).unwrap().t;
    let v1 = heading(position(&rec, 0, rail - 0.001) - position(&rec, 0, rail - 0.011));
    println!("masse, 60 deg with right side: turns {:+.0} deg", v1 - v0);
    assert!(v1 - v0 > 10.0);
}

struct Dice(u64);

impl Dice {
    fn roll(&mut self, lo: f64, hi: f64) -> f64 {
        self.0 = self.0.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        lo + (hi - lo) * ((self.0 >> 33) as f64 / (1u64 << 31) as f64)
    }

    fn layout(&mut self, balls: u8) -> Vec<(u8, f64, f64)> {
        let mut out: Vec<(u8, f64, f64)> = Vec::new();
        while out.len() < balls as usize {
            let (x, y) = (self.roll(-0.6, 0.6), self.roll(-1.23, 1.23));
            if out.iter().all(|b| (b.1 - x).hypot(b.2 - y) > 2.0 * R + 0.001) {
                out.push((out.len() as u8, x, y));
            }
        }
        out
    }
}

#[test]
fn nothing_impossible_happens_in_thousands_of_shots() {
    let mut dice = Dice(7);
    let (mut shots, mut off, mut worst, mut deepest) = (0, 0, 0.0f64, 0.0f64);
    let mut by = [(0usize, 0usize); 3];   // (left, shots): level up to 5 m/s, level faster, raised cue
    let mut out = Vec::new();
    for round in 0..3000 {
        let n = 2 + (round % 9) as u8;
        let balls = dice.layout(n);
        let (sys, options) = table(&balls);
        let mut s = shot(dice.roll(0.3, 9.0), dice.roll(-PI, PI), dice.roll(-0.45, 0.45), dice.roll(-0.45, 0.45));
        if round % 5 == 0 {
            s.theta = dice.roll(0.0, 1.2);
        }
        let rec = simulate(&sys, &s, &options).unwrap_or_else(|e| panic!("{s:?} {balls:?}: {e}"));
        shots += 1;
        let again = simulate(&sys, &s, &options).unwrap();
        assert!(rec.events.len() == again.events.len() && rec.duration() == again.duration(), "not repeatable: {s:?}");

        // friction only takes: what the balls had after their last event is an
        // upper bound, and no event may raise the sum
        let mut have = [0.0f64; 16];
        for e in &rec.events {
            let (mut was, mut is) = (0.0, 0.0);
            for (id, st) in &e.post {
                assert!(st.is_finite(), "{s:?}");
                was += have[id.0 as usize];
                is += energy(st);
                have[id.0 as usize] = energy(st);
            }
            if !matches!(e.kind, EventKind::Strike { .. }) {
                worst = worst.max(is - was);
                assert!(is <= was + 1e-6, "energy {was} -> {is} at {:?} in {s:?} {balls:?}", e.kind);
            }
        }

        let sampler = rec.sampler();
        let mut before: Vec<Vec3> = Vec::new();
        let steps = (rec.duration() / 0.004) as usize + 1;
        let left = rec.events.iter().any(|e| matches!(e.kind, EventKind::BallOffTable { .. }));
        off += usize::from(left);
        let class = if s.theta > 0.0 { 2 } else { usize::from(s.v0 > 5.0) };
        by[class].0 += usize::from(left);
        by[class].1 += 1;
        for i in 0..=steps {
            sampler.sample_at((i as f64 * 0.004).min(rec.duration()), &mut out);
            let on: Vec<_> = out.iter().map(|b| b.motion != MotionState::Pocketed).collect();
            for (k, b) in out.iter().enumerate() {
                if !on[k] {
                    continue;
                }
                if !left {
                    assert!(b.pos.x.abs() < 0.75 && b.pos.y.abs() < 1.40, "ball {} is out at {:?}: {s:?}", b.id.0, b.pos);
                }
                if let Some(p) = before.get(k) {
                    assert!((b.pos - *p).norm() < 0.004 * 16.0, "ball {} leaps: {s:?} {balls:?}", b.id.0);
                }
                for (l, c) in out.iter().enumerate().skip(k + 1) {
                    if on[l] {
                        deepest = deepest.max(2.0 * R - (b.pos - c.pos).norm());
                    }
                }
            }
            before = out.iter().map(|b| b.pos).collect();
        }
        assert!(rec.duration() < 60.0);
    }
    println!(
        "{shots} random shots: all end, all repeat exactly, energy never rises (worst {worst:.1e} J), balls overlap at most {:.4} mm, {off} leave the table",
        deepest * 1e3
    );
    for (name, (left, shots)) in ["level cue, up to 5 m/s", "level cue, faster", "raised cue"].iter().zip(by) {
        println!("  {name}: a ball leaves in {left} of {shots}");
    }
    assert!(deepest < 2e-5, "{deepest}");
}

#[test]
fn left_and_right_are_the_same() {
    let mut dice = Dice(11);
    let mut worst = 0.0f64;
    for _ in 0..300 {
        let balls = dice.layout(3);
        let s = shot(dice.roll(0.5, 3.0), dice.roll(-PI, PI), dice.roll(-0.4, 0.4), dice.roll(-0.4, 0.4));
        let flip: Vec<_> = balls.iter().map(|b| (b.0, -b.1, b.2)).collect();
        let a = play(&balls, s);
        let b = play(&flip, ShotParams { phi: PI - s.phi, a: -s.a, ..s });
        assert_eq!(a.events.len(), b.events.len(), "{s:?} {balls:?}");
        for id in 0..3 {
            let (p, q) = (position(&a, id, a.duration()), position(&b, id, b.duration()));
            worst = worst.max((p.x + q.x).abs().max((p.y - q.y).abs()));
        }
    }
    println!("300 mirrored shots end within {:.1e} mm of each other", worst * 1e3);
    assert!(worst < 1e-4);
}

#[test]
fn the_corner_takes_a_straight_shot_at_any_speed() {
    for v0 in [0.8, 2.0, 5.0, 9.0] {
        let rec = play(&[(0, 0.0, 0.62)], shot(v0, FRAC_PI_4, 0.0, 0.0));
        assert!(first(&rec, |k| matches!(k, EventKind::BallPocket { .. })).is_some(), "{v0}");
    }
}

#[test]
fn a_slightly_raised_cue_keeps_the_ball_on_the_table() {
    // the cue nearly always points down 1.5-4 deg, to clear the rail behind
    let mut dice = Dice(3);
    for round in 0..4000 {
        let balls = dice.layout(5);
        let (sys, options) = table(&balls);
        let mut s = shot(dice.roll(3.0, 9.0), dice.roll(-PI, PI), 0.0, dice.roll(-0.3, 0.3));
        s.theta = f64::from(round % 5).to_radians();
        let rec = simulate(&sys, &s, &options).unwrap();
        assert!(!rec.events.iter().any(|e| matches!(e.kind, EventKind::BallOffTable { .. })), "{s:?} {balls:?}");
    }
}

fn flies(rec: &ShotRecord) -> bool {
    rec.events.iter().any(|e| matches!(e.kind, EventKind::BallOffTable { .. }))
}

/// The stroke as this cue really makes it when the player asks for the height b.
fn addressed(cue: Cue, sys: &SystemState, s: ShotParams, raised: f64) -> ShotParams {
    let (b, deg) = cue.address(sys, s.phi, s.a, s.b, raised).unwrap();
    ShotParams { b, theta: deg.max(raised).to_radians(), ..s }
}

#[test]
fn a_ball_near_the_rail_is_struck_above_centre() {
    let (sys, _) = table(&[(0, -0.635 + R + 0.0005, 0.5)]);
    assert!(addressed(Cue::Play, &sys, shot(5.0, 0.0, 0.0, 0.0), 0.0).b > 0.55);
    let mut dice = Dice(5);
    for n in 0..1500 {
        let mut balls = dice.layout(5);
        balls.truncate(1);
        balls[0] = (0, -0.635 + R + dice.roll(0.0005, 0.05), dice.roll(0.2, 0.9));
        let (sys, options) = table(&balls);
        let want = shot(dice.roll(1.0, 7.0), dice.roll(-1.2, 1.2), 0.0, dice.roll(-0.3, 0.3));
        let s = addressed(Cue::Play, &sys, want, 0.0);
        assert!(s.b >= want.b && s.theta.to_degrees() < 10.0, "{n}: {s:?}");
        assert!(!flies(&simulate(&sys, &s, &options).unwrap()), "{n}: {s:?}");
    }
}

#[test]
fn only_a_raised_cue_reaches_low_on_the_ball_near_a_rail() {
    let (sys, _) = table(&[(0, -0.635 + R + 0.05, 0.5)]);
    let mut last = 1.0;
    for raised in [0.0, 10.0, 15.0, 22.0] {
        let (b, deg) = Cue::Play.address(&sys, 0.0, 0.0, -0.3, raised).unwrap();
        println!("raised {raised:>4} deg: tip at {b:+.2} R, needs {deg:.1} deg");
        assert!(b < last && b >= -0.3);
        last = b;
    }
    assert_eq!(last, -0.3);
    // in the open nothing moves the tip
    let (sys, _) = table(&[(0, 0.0, -0.3)]);
    assert_eq!(Cue::Play.address(&sys, FRAC_PI_2, 0.2, -0.5, 0.0).unwrap().0, -0.5);
}

#[test]
fn the_break_cue_hits_harder_and_squirts_more() {
    let (sys, table_options) = table(&[(0, 0.0, -0.635)]);
    let leave = |cue: Cue, v0: f64, a: f64| {
        let rec = cue.shoot(&sys, shot(v0, FRAC_PI_2, a, 0.0), &table_options).unwrap();
        let v = post(&rec.events[0], 0).unwrap().vel;
        (speed(v), heading(v).abs())
    };
    for v0 in [2.0, 5.0, 8.0, 9.0] {
        println!("hand {v0} m/s: play {:.2}, break {:.2}, jump {:.2} m/s", leave(Cue::Play, v0, 0.0).0, leave(Cue::Break, v0, 0.0).0, leave(Cue::Jump, v0, 0.0).0);
    }
    let gain = leave(Cue::Break, 8.0, 0.0).0 / leave(Cue::Play, 8.0, 0.0).0;
    assert!((1.04..1.10).contains(&gain), "{gain}");
    let (most, playing) = (leave(Cue::Break, 9.0, 0.0).0, leave(Cue::Play, 9.0, 0.0).0);
    assert!(most <= playing * 1.02 && most >= playing, "{most} {playing}");
    let (dull, stiff) = (leave(Cue::Play, 5.0, 0.4).1, leave(Cue::Break, 5.0, 0.4).1);
    println!("squirt at 0.4 R: play {dull:.2} deg, break {stiff:.2} deg");
    assert!(stiff > dull * 1.1 && dull > 1.5, "{dull} {stiff}");
}

#[test]
fn a_full_cue_jumps_worse_than_the_jump_cue() {
    let (sys, options) = table(&[(0, 0.0, -0.9)]);
    let height = |cue: Cue, v0: f64, raised: f64| {
        let s = ShotParams { theta: raised.to_radians(), ..shot(v0, FRAC_PI_2, 0.0, 0.0) };
        let rec = cue.shoot(&sys, s, &options).unwrap();
        assert_eq!(rec.initial.balls[0].params.e_t, sys.balls[0].params.e_t);   // held for that shot only
        (0..400).map(|i| position(&rec, 0, f64::from(i) * 0.001).z).fold(0.0, f64::max) - R
    };
    for raised in [35.0, 40.0, 50.0, 60.0] {
        for cue in [Cue::Play, Cue::Break] {
            assert!(height(cue, 3.5, raised) < 0.6 * height(Cue::Jump, 3.5, raised), "{cue:?} at {raised} deg");
        }
    }
    assert!(height(Cue::Play, 5.0, 40.0) < 2.0 * R);   // not over a ball
    assert!(height(Cue::Play, 5.0, 30.0) > 2.0 * R);   // flat and hard it still goes
    assert!(height(Cue::Play, 6.0, 13.0) < 0.022);     // a hard draw shot over the rail: a hop, no jump
    assert!(height(Cue::Play, 6.0, 20.0) < 2.0 * R);
}

#[test]
fn the_jump_cue_clears_a_ball_in_the_way() {
    let (sys, options) = table(&[(0, 0.0, -0.9), (5, 0.0, -0.6)]);
    let cue = Cue::Jump;
    for v0 in [3.0, 3.5, 4.0, 4.5] {
        let s = addressed(cue, &sys, shot(v0, FRAC_PI_2, 0.0, 0.0), 40.0);
        let rec = cue.shoot(&sys, s, &options).unwrap();
        let past = position(&rec, 5, 0.45) == position(&rec, 5, 0.0) && position(&rec, 0, 0.45).y > -0.5;
        assert!(past && !flies(&rec), "{v0} m/s");
    }
}
