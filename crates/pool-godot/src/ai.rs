// Copyright (c) 2026 Bida Sim fork authors.

//! The computer opponent. It has no private physics: every shot it considers
//! is played out by the kernel, many times over with the hand error of its
//! level, and the one with the best average result is chosen. A weak level is
//! weak the way a person is — it aims less exactly and looks less far ahead.

use std::collections::HashMap;
use std::f64::consts::{PI, SQRT_2, TAU};
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};

use pool_core::{EventKind, MotionState, ShotParams, ShotRecord, SimOptions, SystemState};

use crate::cues::Cue;
use crate::{layout, rest_state};

/// One playing strength. Errors are standard deviations.
#[derive(Clone, Copy, Debug)]
pub struct Level {
    pub aim_deg: f64,
    pub speed: f64,
    pub tip: f64,
    /// On top of `aim_deg` for each cushion the cue ball takes on its way to the first ball:
    /// how a ball comes off a rail is judged by eye, not known.
    pub rail_deg: f64,
    /// 0 pots whatever is on, 1 plays for the next ball and for safety.
    pub plan: f64,
    /// Trial shots per finalist.
    pub trials: usize,
}

pub const LEVELS: [Level; 5] = [
    Level { aim_deg: 0.95, speed: 0.12, tip: 0.05, rail_deg: 3.5, plan: 0.0, trials: 6 },
    Level { aim_deg: 0.50, speed: 0.08, tip: 0.04, rail_deg: 2.5, plan: 0.35, trials: 8 },
    Level { aim_deg: 0.26, speed: 0.05, tip: 0.03, rail_deg: 1.7, plan: 0.75, trials: 12 },
    Level { aim_deg: 0.13, speed: 0.03, tip: 0.02, rail_deg: 1.1, plan: 1.0, trials: 16 },
    Level { aim_deg: 0.05, speed: 0.015, tip: 0.01, rail_deg: 0.7, plan: 1.0, trials: 24 },
];

/// What the rules want from this shot.
#[derive(Clone, Debug, Default)]
pub struct Goal {
    /// Balls that may be hit first.
    pub first: Vec<u8>,
    /// Balls that keep the turn when potted.
    pub keep: Vec<u8>,
    /// The ball that ends the rack, and whether potting it now wins it.
    pub money: u8,
    pub money_on: bool,
    /// The lowest ball on the table is always the one to hit (9-ball, 10-ball).
    pub rotation: bool,
    /// Only a ball that goes where anybody sees it is meant to go counts (`obvious`): every one in
    /// 10-ball, in 8-ball the 8.
    pub called: bool,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Hand {
    None,
    Anywhere,
    Kitchen,
}

#[derive(Clone, Debug)]
pub struct Task {
    pub system: SystemState,
    pub options: SimOptions,
    pub goal: Goal,
    pub hand: Hand,
    pub is_break: bool,
    pub can_push: bool,
    pub level: Level,
    pub seed: u64,
}

#[derive(Clone, Copy, Debug)]
pub struct Decision {
    pub place: Option<(f64, f64)>,
    /// The stroke as it will actually come out, hand error included.
    pub shot: ShotParams,
    pub push: bool,
    /// How good the table is for whoever shoots now, 0..1.
    pub chance: f64,
}

// ---- random numbers -----------------------------------------------------------
pub struct Rng(u64);

impl Rng {
    pub fn new(seed: u64) -> Self {
        Self(seed ^ 0x9e37_79b9_7f4a_7c15)
    }

    /// splitmix64
    fn next(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(0x9e37_79b9_7f4a_7c15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xbf58_476d_1ce4_e5b9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94d0_49bb_1331_11eb);
        z ^ (z >> 31)
    }

    pub fn unit(&mut self) -> f64 {
        (self.next() >> 11) as f64 / (1u64 << 53) as f64
    }

    fn normal(&mut self) -> f64 {
        (-2.0 * (1.0 - self.unit()).ln()).sqrt() * (TAU * self.unit()).cos()
    }
}

/// The same shot as this hand would really deliver it. `rails`: how many cushions it takes
/// before the first ball.
fn shaky(s: &ShotParams, l: &Level, rails: usize, rng: &mut Rng) -> ShotParams {
    // a hard stroke is harder to keep straight
    let wild = 1.0 + (s.v0 - 3.0).max(0.0) * 0.12;
    let aim = (l.aim_deg * wild).hypot(l.rail_deg * rails as f64);
    ShotParams {
        v0: (s.v0 * (1.0 + l.speed * rng.normal())).clamp(0.3, 9.5),
        phi: s.phi + (aim * rng.normal()).to_radians(),
        a: s.a + l.tip * rng.normal(),
        b: s.b + l.tip * rng.normal(),
        ..*s
    }
}

// ---- geometry -----------------------------------------------------------------
pub type P = (f64, f64);

pub fn sub(a: P, b: P) -> P {
    (a.0 - b.0, a.1 - b.1)
}

/// `a` moved `d` along direction `dir`.
pub fn along(a: P, dir: f64, d: f64) -> P {
    (a.0 + d * dir.cos(), a.1 + d * dir.sin())
}

pub fn len(a: P) -> f64 {
    a.0.hypot(a.1)
}

pub fn angle(a: P) -> f64 {
    a.1.atan2(a.0)
}

pub fn wrap(a: f64) -> f64 {
    (a + PI).rem_euclid(TAU) - PI
}

/// Balls on the table with their places.
pub fn balls(sys: &SystemState) -> Vec<(u8, P)> {
    sys.balls
        .iter()
        .filter(|b| b.state.motion != MotionState::Pocketed)
        .map(|b| (b.id.0, (b.state.pos.x, b.state.pos.y)))
        .collect()
}

pub fn cue_of(bs: &[(u8, P)]) -> Option<P> {
    bs.iter().find(|b| b.0 == 0).map(|b| b.1)
}

/// Can a ball roll from `a` to `b` without touching any ball but `skip`?
fn clear(bs: &[(u8, P)], skip: [u8; 2], a: P, b: P, r: f64) -> bool {
    let d = sub(b, a);
    let l2 = (d.0 * d.0 + d.1 * d.1).max(1e-12);
    bs.iter().all(|&(id, c)| {
        skip.contains(&id) || {
            let v = sub(c, a);
            let u = ((v.0 * d.0 + v.1 * d.1) / l2).clamp(0.0, 1.0);
            len((v.0 - d.0 * u, v.1 - d.1 * u)) > 2.0 * r
        }
    })
}

/// Chance of potting ball `t` in pocket `k` from `cue`, judged by the room there
/// is at the pocket and how far an aim error of `sigma` grows on the way.
pub fn ease(sys: &SystemState, bs: &[(u8, P)], cue: P, t: (u8, P), k: usize, sigma: f64) -> f64 {
    let r = sys.balls[0].params.r;
    let c = sys.table.pockets[k].center;
    let to = sub((c.x, c.y), t.1);
    let dir = angle(to);
    let ghost = along(t.1, dir, -2.0 * r);
    let run = sub(ghost, cue);
    let cut = wrap(angle(run) - dir).abs();
    if cut > 1.36 || !clear(bs, [0, t.0], cue, ghost, r) || !clear(bs, [0, t.0], t.1, (c.x, c.y), r) {
        return 0.0;
    }
    // how squarely the ball comes at the opening
    let side = c.y.abs() < 0.1;
    let face = angle((c.x.signum(), if side { 0.0 } else { c.y.signum() }));
    let skew = wrap(dir - face).abs();
    let room = if side { 0.030 * (1.0 - skew / 0.95) } else { 0.027 * (1.0 - 0.45 * skew / 0.785) };
    if room <= 0.0 {
        return 0.0;
    }
    let err = sigma * (len(run) + 0.05) / (2.0 * r * cut.cos());
    let x = room / len(to).max(0.05) / err / SQRT_2;
    (1.0 - (-1.27 * x * x).exp()).sqrt() // erf, near enough
}

/// How good this table is for the player about to shoot at `goal`, 0..1.
fn prospect(sys: &SystemState, goal: &Goal, sigma: f64) -> f64 {
    let bs = balls(sys);
    let Some(cue) = cue_of(&bs) else { return 1.0 };
    let mut best: f64 = 0.0;
    for &t in bs.iter().filter(|b| goal.first.contains(&b.0)) {
        for k in 0..sys.table.pockets.len() {
            best = best.max(ease(sys, &bs, cue, t, k, sigma));
        }
    }
    best
}

// ---- judging a trial ------------------------------------------------------------
pub struct Seen {
    pub first: Option<u8>,
    pub potted: Vec<u8>,
    pub rail: bool,
    pub off: bool,
}

pub fn see(rec: &ShotRecord) -> Seen {
    let mut s = Seen { first: None, potted: Vec::new(), rail: false, off: false };
    for e in &rec.events {
        match e.kind {
            EventKind::BallBall { b1, b2 } if s.first.is_none() => {
                s.first = Some(if b1.0 == 0 { b2.0 } else { b1.0 });
            }
            EventKind::BallLinearCushion { .. } | EventKind::BallCircularCushion { .. } => {
                s.rail |= s.first.is_some();
            }
            EventKind::BallPocket { ball, .. } => s.potted.push(ball.0),
            EventKind::BallOffTable { .. } => s.off = true,
            _ => {}
        }
    }
    s
}

/// How near its pocket a ball may brush a cushion or a jaw and still have gone straight in [m].
const AT_THE_POCKET: f64 = 0.3;
/// A ball that runs along a rail may graze it: how far it may turn there [rad].
const GRAZE: f64 = 0.35;

/// The pocket `ball` went into, whichever way.
pub fn pocket_of(rec: &ShotRecord, ball: u8) -> Option<usize> {
    rec.events.iter().find_map(|e| match e.kind {
        EventKind::BallPocket { ball: b, pocket } if b.0 == ball => Some(usize::from(pocket)),
        _ => None,
    })
}

/// The pocket `ball` went into straight off the cue ball: no bank, no other ball on the way,
/// for either. Nobody has to call such a shot. None: it stayed up, or went in some other way.
pub fn obvious(rec: &ShotRecord, ball: u8) -> Option<usize> {
    let pocket = pocket_of(rec, ball)?;
    let hole = rec.initial.table.pockets.get(pocket)?.center;
    let hole = (hole.x, hole.y);
    let from = balls(&rec.initial).iter().find(|b| b.0 == ball)?.1;
    let on_the_way = |at: P| {
        let (come, go) = (sub(at, from), sub(hole, at));
        len(go) < AT_THE_POCKET || len(come) < 0.01 || wrap(angle(come) - angle(go)).abs() < GRAZE
    };
    let mut met = false;
    for e in &rec.events {
        match e.kind {
            EventKind::BallBall { b1, b2 } => {
                let (a, b) = (b1.0.min(b2.0), b1.0.max(b2.0));
                if (a, b) == (0, ball) {
                    met = true;
                } else if !met || a == ball || b == ball {
                    return None;
                }
            }
            EventKind::BallLinearCushion { ball: b, .. } | EventKind::BallCircularCushion { ball: b, .. } => {
                if b.0 == 0 && !met {
                    return None;
                }
                let here = e.post.iter().find(|p| p.0 == b).map(|p| (p.1.pos.x, p.1.pos.y));
                if b.0 == ball && !here.is_some_and(on_the_way) {
                    return None;
                }
            }
            EventKind::BallPocket { ball: b, .. } if b.0 == ball => return met.then_some(pocket),
            _ => {}
        }
    }
    None
}

/// How many cushions the cue ball took on its way to the first ball.
fn rails_first(rec: &ShotRecord) -> usize {
    rec.events
        .iter()
        .take_while(|e| !matches!(e.kind, EventKind::BallBall { .. }))
        .filter(|e| matches!(e.kind, EventKind::BallLinearCushion { ball, .. } | EventKind::BallCircularCushion { ball, .. } if ball.0 == 0))
        .count()
}

/// `ball` was potted by way of a rail, its own or that of a ball that sent it. The search over
/// all directions finds many of these, and nobody at a table sees them: they are luck, not a plan.
fn lucky(rec: &ShotRecord, ball: u8) -> bool {
    let start = balls(&rec.initial);
    // a ball that brushes the jaws, or grazes the rail it runs along, still goes straight in
    let straight = |b: u8, at: P| {
        let from = start.iter().find(|s| s.0 == b).map_or(at, |s| s.1);
        rec.initial.table.pockets.iter().any(|p| {
            let go = sub((p.center.x, p.center.y), at);
            len(go) < AT_THE_POCKET || (b != 0 && wrap(angle(sub(at, from)) - angle(go)).abs() < GRAZE)
        })
    };
    let mut railed: Vec<u8> = Vec::new();
    for e in &rec.events {
        match e.kind {
            EventKind::BallBall { b1, b2 } if railed.contains(&b1.0) || railed.contains(&b2.0) => {
                railed.extend([b1.0, b2.0]);
            }
            EventKind::BallLinearCushion { ball: b, .. } | EventKind::BallCircularCushion { ball: b, .. } => {
                let at = e.post.iter().find(|p| p.0 == b).map(|p| (p.1.pos.x, p.1.pos.y));
                if !at.is_some_and(|at| straight(b.0, at)) {
                    railed.push(b.0);
                }
            }
            EventKind::BallPocket { ball: b, .. } if b.0 == ball => return railed.contains(&ball),
            _ => {}
        }
    }
    false
}

/// The goal once this shot is over, for whoever shoots next.
fn after(goal: &Goal, sys: &SystemState, same_player: bool) -> Goal {
    let mut g = goal.clone();
    let left: Vec<u8> = balls(sys).iter().map(|b| b.0).filter(|&b| b != 0).collect();
    if goal.rotation {
        g.first = left.iter().min().copied().into_iter().collect();
        g.keep = left;
        return g;
    }
    let open = g.first.iter().any(|&b| b < goal.money) && g.first.iter().any(|&b| b > goal.money);
    if same_player || open {   // (8-ball, nobody has a group yet)
        g.first.retain(|b| left.contains(b));
    } else {
        g.first = left.into_iter().filter(|b| !goal.first.contains(b) && *b != goal.money).collect();
    }
    if g.first.is_empty() {
        g.first = vec![goal.money];
    }
    g
}

/// Rough chance of winning the rack once this trial has come to rest.
fn worth(rec: &ShotRecord, goal: &Goal, l: &Level) -> f64 {
    let s = see(rec);
    let legal = s.first.is_some_and(|f| goal.first.contains(&f))
        && !s.potted.contains(&0)
        && !s.off
        && (s.rail || !s.potted.is_empty());
    let meant = |b: u8| s.potted.contains(&b) && !lucky(rec, b);
    let counts = |b: u8| meant(b) && (!goal.called || obvious(rec, b).is_some());
    let won = goal.money_on && counts(goal.money);
    if s.potted.contains(&goal.money) && !goal.rotation && !(legal && won) {
        return 0.0;
    }
    if !legal {
        return 0.08;
    }
    if won {
        return 1.0;
    }
    let rest = rest_state(rec, &rec.sampler());
    let mine = goal.keep.iter().any(|&b| if goal.rotation { counts(b) } else { meant(b) });
    let p = prospect(&rest, &after(goal, &rest, mine), l.aim_deg.clamp(0.12, 0.5).to_radians());
    // a planner feels the difference, a beginner only sees "potted" and "missed"
    let p = 0.5 + (p - 0.5) * l.plan;
    if mine {
        0.45 + 0.5 * p
    } else {
        0.60 - 0.45 * p
    }
}

// ---- the search ---------------------------------------------------------------
#[derive(Clone, Copy)]
struct Try {
    place: Option<P>,
    shot: ShotParams,
    value: f64,
    /// Which pot it belongs to; `LOOSE` for a safety or a kick.
    from: usize,
    /// Cushions before the first ball.
    rails: usize,
}

const LOOSE: usize = usize::MAX;

#[derive(Clone)]
struct Pot {
    place: Option<P>,
    sys: SystemState,
    ball: (u8, P),
    /// Which way the object ball should leave.
    dir: f64,
    /// Distance to the pocket.
    far: f64,
    /// Aim azimuth change per radian of object-ball direction.
    lead: f64,
    phi: f64,
}

/// Run `f` over the items on a few threads, keeping their order.
pub fn spread<T: Sync, R: Send>(items: &[T], f: impl Fn(usize, &T) -> R + Sync) -> Vec<R> {
    let n = std::thread::available_parallelism().map_or(1, |n| n.get().saturating_sub(2)).clamp(1, 4);
    let next = AtomicUsize::new(0);
    let worker = || {
        let mut out = Vec::new();
        loop {
            let i = next.fetch_add(1, Ordering::Relaxed);
            let Some(x) = items.get(i) else { return out };
            out.push((i, f(i, x)));
        }
    };
    let mut all: Vec<(usize, R)> = std::thread::scope(|sc| {
        let hands: Vec<_> = (0..n).map(|_| sc.spawn(worker)).collect();
        hands.into_iter().flat_map(|h| h.join().unwrap_or_default()).collect()
    });
    all.sort_by_key(|x| x.0);
    all.into_iter().map(|x| x.1).collect()
}

fn stroke(v0: f64, phi: f64, a: f64, b: f64) -> ShotParams {
    ShotParams { v0, phi, theta: 0.0, a, b, seed: 0 }
}

/// Which way ball `t` leaves the first collision, if it is in it.
fn sent(rec: &ShotRecord, t: u8) -> Option<f64> {
    let e = rec.events.iter().find(|e| matches!(e.kind, EventKind::BallBall { .. }))?;
    let v = e.post.iter().find(|p| p.0 .0 == t)?.1.vel;
    (v.x.hypot(v.y) > 1e-6).then(|| v.y.atan2(v.x))
}

struct Thinker<'a> {
    task: &'a Task,
    stop: &'a AtomicBool,
}

impl Thinker<'_> {
    /// The hand's address: tip and elevation as the rails and the other balls allow.
    fn held(&self, sys: &SystemState, mut s: ShotParams) -> ShotParams {
        let (b, deg) = self.cue().address(sys, s.phi, s.a, s.b, 0.0).unwrap_or((s.b, 5.0));
        s.b = b;
        s.theta = (deg + 0.05).min(80.0).to_radians();
        s
    }

    fn cue(&self) -> Cue {
        if self.task.is_break { Cue::Break } else { Cue::Play }
    }

    fn play(&self, sys: &SystemState, s: &ShotParams) -> Option<ShotRecord> {
        if self.stop.load(Ordering::Relaxed) {
            return None;
        }
        self.cue().shoot(sys, self.held(sys, *s), &self.task.options).ok()
    }

    fn table(&self, place: Option<P>) -> SystemState {
        let mut sys = self.task.system.clone();
        if let Some((x, y)) = place {
            layout::place(&mut sys, 0, x, y);
        }
        sys
    }

    /// Correct the aim until the ball leaves along `pot.dir` (throw, squirt and all).
    fn dial(&self, pot: &Pot, mut s: ShotParams) -> Option<(ShotParams, ShotRecord)> {
        let mut rec = self.play(&pot.sys, &s)?;
        for _ in 0..2 {
            let off = wrap(sent(&rec, pot.ball.0)? - pot.dir);
            if off.abs() < 6e-4 {
                break;
            }
            s.phi += (off * pot.lead).clamp(-0.06, 0.06);
            rec = self.play(&pot.sys, &s)?;
        }
        sent(&rec, pot.ball.0)?;
        Some((s, rec))
    }

    fn pot(&self, place: Option<P>, ball: (u8, P), k: usize) -> Option<Pot> {
        let sys = self.table(place);
        let r = sys.balls[0].params.r;
        let c = sys.table.pockets[k].center;
        let to = sub((c.x, c.y), ball.1);
        let dir = angle(to);
        let run = sub(along(ball.1, dir, -2.0 * r), cue_of(&balls(&sys))?);
        let lead = 2.0 * r * wrap(angle(run) - dir).cos() / len(run).max(0.03);
        Some(Pot { place, sys, ball, dir, far: len(to), lead, phi: angle(run) })
    }

    /// The pots worth a look from where the cue ball is, or from where it may be put.
    fn pots(&self) -> Vec<Pot> {
        let sys = &self.task.system;
        let bs = balls(sys);
        let r = sys.balls[0].params.r;
        let sigma = self.task.level.aim_deg.max(0.1).to_radians();
        let mut found: Vec<(f64, Option<P>, (u8, P), usize)> = Vec::new();
        for &t in bs.iter().filter(|b| self.task.goal.first.contains(&b.0)) {
            for (k, p) in sys.table.pockets.iter().enumerate() {
                if self.task.hand == Hand::None {
                    if let Some(cue) = cue_of(&bs) {
                        found.push((ease(sys, &bs, cue, t, k, sigma), None, t, k));
                    }
                    continue;
                }
                let dir = angle(sub((p.center.x, p.center.y), t.1));
                let ghost = along(t.1, dir, -2.0 * r);
                for cut in [-45.0, -30.0, -15.0, 0.0, 15.0, 30.0, 45.0_f64] {
                    for gap in [0.18, 0.35, 0.6] {
                        let c = along(ghost, dir + PI + cut.to_radians(), gap);
                        if layout::free(sys, 0, c.0, c.1) {
                            found.push((ease(sys, &bs, c, t, k, sigma), Some(c), t, k));
                        }
                    }
                }
            }
        }
        found.retain(|f| f.0 > 0.03);
        found.sort_by(|a, b| b.0.total_cmp(&a.0));
        found.truncate(if self.task.hand == Hand::None { 10 } else { 26 });
        found.into_iter().filter_map(|(_, place, ball, k)| self.pot(place, ball, k)).collect()
    }

    /// Point the pot at the middle of the directions in which the ball really drops.
    fn center(&self, pot: &Pot) -> Option<Pot> {
        let (s, _) = self.dial(pot, stroke(2.4, pot.phi, 0.0, 0.0))?;
        let step = (0.007 / pot.far.max(0.12)).min(0.05);
        let aim = |i: f64| s.phi - i * step * pot.lead;
        let (mut best, mut run): ((i32, i32), Option<i32>) = ((0, -1), None);
        for i in -7..=8 {
            let hit = i < 8
                && self
                    .play(&pot.sys, &stroke(2.4, aim(f64::from(i)), 0.0, 0.0))
                    .is_some_and(|rec| see(&rec).potted.contains(&pot.ball.0));
            match (hit, run) {
                (true, None) => run = Some(i),
                (false, Some(a)) => {
                    if i - 1 - a > best.1 - best.0 {
                        best = (a, i - 1);
                    }
                    run = None;
                }
                _ => {}
            }
        }
        if best.1 < best.0 {
            return None;
        }
        let mid = f64::from(best.0 + best.1) / 2.0;
        Some(Pot { phi: aim(mid), dir: pot.dir + mid * step, ..pot.clone() })
    }

    /// Every sensible stroke for one pot, the best few of them.
    fn strokes(&self, i: usize, pot: &Pot) -> Vec<Try> {
        const TIPS: [P; 10] = [
            (0.0, 0.0),
            (0.0, 0.4),
            (0.0, -0.4),
            (0.0, -0.2),
            (0.3, 0.0),
            (-0.3, 0.0),
            (0.3, 0.3),
            (-0.3, 0.3),
            (0.3, -0.3),
            (-0.3, -0.3),
        ];
        let l = &self.task.level;
        let known = if l.plan < 0.1 { 1 } else if l.plan < 0.5 { 3 } else { TIPS.len() };
        let mut out = Vec::new();
        for v0 in [1.2, 1.7, 2.4, 3.3, 4.6] {
            for &(a, b) in &TIPS[..known] {
                let Some((shot, rec)) = self.dial(pot, stroke(v0, pot.phi, a, b)) else { continue };
                if see(&rec).potted.contains(&pot.ball.0) {
                    out.push(Try { place: pot.place, shot, value: worth(&rec, &self.task.goal, l), from: i, rails: 0 });
                }
            }
        }
        out.sort_by(|a, b| b.value.total_cmp(&a.value));
        out.truncate(5);
        out
    }

    /// All round the compass at three speeds: safeties, kicks, lucky ways out.
    fn fan(&self, push: bool) -> Vec<Try> {
        let mut rng = Rng::new(self.task.seed ^ 0xfa);
        let sys = &self.task.system;
        let (spots, steps): (Vec<Option<P>>, usize) = if self.task.hand == Hand::None {
            (vec![None], 240)
        } else {
            let anywhere = std::iter::repeat_with(|| ((rng.unit() - 0.5) * 1.2, (rng.unit() - 0.5) * 2.4));
            (anywhere.take(60).filter(|p| layout::free(sys, 0, p.0, p.1)).take(6).map(Some).collect(), 40)
        };
        let mut aims: Vec<(Option<P>, f64, f64)> = Vec::new();
        for &p in &spots {
            let turn = rng.unit();
            for i in 0..steps {
                for v in [0.9, 1.8, 3.6] {
                    aims.push((p, (i as f64 + turn) * TAU / steps as f64, v));
                }
            }
        }
        let tried = spread(&aims, |_, &(place, phi, v0)| {
            let shot = stroke(v0, phi, 0.0, 0.0);
            let rec = self.play(&self.table(place), &shot)?;
            Some(Try { place, shot, value: self.rate(&rec, push), from: LOOSE, rails: rails_first(&rec) })
        });
        tried.into_iter().flatten().collect()
    }

    fn rate(&self, rec: &ShotRecord, push: bool) -> f64 {
        let (goal, l) = (&self.task.goal, &self.task.level);
        if !push {
            return worth(rec, goal, l);
        }
        // The other side picks who plays on, so leave a shot neither easy nor hopeless.
        let s = see(rec);
        if s.off || !s.potted.is_empty() {
            return 0.0;
        }
        let p = prospect(&rest_state(rec, &rec.sampler()), goal, l.aim_deg.max(0.12).to_radians());
        0.5 - (p - 0.45).abs()
    }

    /// Play the finalists as this hand would and keep the best on average.
    fn finals(&self, mut tries: Vec<Try>, push: bool) -> Option<Try> {
        tries.sort_by(|a, b| b.value.total_cmp(&a.value));
        let mut seats = HashMap::new();
        tries.retain(|t| {
            let n = seats.entry(t.from).or_insert(0);
            *n += 1;
            *n <= if t.from == LOOSE { 24 } else { 3 }
        });
        tries.truncate(30);
        let l = &self.task.level;
        let mean = spread(&tries, |i, t| {
            let mut rng = Rng::new(self.task.seed.wrapping_add(i as u64 * 7919));
            let sys = self.table(t.place);
            let sum: f64 = (0..l.trials)
                .map(|_| self.play(&sys, &shaky(&t.shot, l, t.rails, &mut rng)).map_or(0.0, |rec| self.rate(&rec, push)))
                .sum();
            sum / l.trials as f64
        });
        tries.iter_mut().zip(mean).for_each(|(t, m)| t.value = m);
        tries.into_iter().max_by(|a, b| a.value.total_cmp(&b.value))
    }

    /// Smash the front of the rack from one side of the kitchen.
    fn smash(&self, rng: &mut Rng) -> Try {
        let sys = &self.task.system;
        let side = if rng.unit() < 0.5 { -1.0 } else { 1.0 };
        let want = (side * (0.22 + 0.12 * rng.unit()), -sys.table.length / 4.0 - 0.02 - 0.04 * rng.unit());
        let place = (self.task.hand != Hand::None && layout::free(sys, 0, want.0, want.1)).then_some(want);
        let bs = balls(&self.table(place));
        let cue = cue_of(&bs).unwrap_or(want);
        let head = bs.iter().filter(|b| b.0 != 0).min_by(|a, b| a.1 .1.total_cmp(&b.1 .1));
        let phi = head.map_or(PI / 2.0, |h| angle(sub(h.1, cue)));
        let shot = stroke(6.8 + 1.2 * self.task.level.plan, phi, 0.0, -0.05);
        Try { place, shot, value: 0.5, from: LOOSE, rails: 0 }
    }

    fn think(&self) -> Option<Decision> {
        let l = &self.task.level;
        let mut rng = Rng::new(self.task.seed);
        let mut push = false;
        let mut best = if self.task.is_break {
            Some(self.smash(&mut rng))
        } else {
            let mut pots: Vec<Pot> = spread(&self.pots(), |_, p| self.center(p)).into_iter().flatten().collect();
            pots.truncate(14);
            let good = spread(&pots, |i, p| self.strokes(i, p));
            self.finals(good.into_iter().flatten().collect(), false)
        };
        let chance = best.map_or(0.0, |b| b.value);
        if !self.task.is_break && chance < 0.5 {
            if self.task.can_push && chance < 0.42 && l.plan > 0.3 {
                push = true;
                best = self.finals(self.fan(true), true).or(best);
            } else if let Some(way_out) = self.finals(self.fan(false), false) {
                if way_out.value > chance {
                    best = Some(way_out);
                }
            }
        }
        if self.stop.load(Ordering::Relaxed) {
            return None;
        }
        let best = best?;
        let shot = self.held(&self.table(best.place), shaky(&best.shot, l, best.rails, &mut rng));
        Some(Decision { place: best.place, shot, push, chance })
    }
}

/// Choose a shot. None when told to stop.
pub fn think(task: &Task, stop: &AtomicBool) -> Option<Decision> {
    Thinker { task, stop }.think()
}
