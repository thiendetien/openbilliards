// Copyright (c) 2026 Bida Sim fork authors.

//! The teacher: what was wrong with a shot at one ball, and the shot that would have
//! been right. No rules of thumb — it plays the same stroke again in the kernel, turned
//! a little at a time, and sees where the ball starts and stops dropping.

use pool_core::{simulate, EventKind, MotionState, ShotParams, ShotRecord, SimOptions, SystemState};
use serde_json::{json, Value};

use crate::ai::{along, angle, balls, cue_of, ease, len, see, spread, sub, wrap, P};
use crate::cues::Cue;

/// A stroke that gets any ball to any pocket and is not hard to control [m/s].
const PLAIN: f64 = 2.4;

pub struct Table<'a> {
    pub before: &'a SystemState,
    pub options: &'a SimOptions,
    pub cue: Cue,
}

/// The cue ball meets the ball, straight and not off a cushion.
struct Contact {
    t: f64,
    cue: P,
    ball: P,
    /// Which way the cue ball was going, and the ball goes.
    came: f64,
    sent: f64,
}

/// The aims with which this stroke pots the ball.
struct Window {
    low: f64,
    high: f64,
}

impl Window {
    fn middle(&self) -> f64 {
        0.5 * (self.low + self.high)
    }
}

fn contact(rec: &ShotRecord, ball: u8) -> Option<Contact> {
    let e = rec.events.iter().find(|e| {
        matches!(e.kind, EventKind::BallBall { .. } | EventKind::BallLinearCushion { .. } | EventKind::BallCircularCushion { .. })
    })?;
    if !matches!(e.kind, EventKind::BallBall { .. }) {
        return None;
    }
    let of = |id: u8| e.post.iter().find(|p| p.0 .0 == id).map(|p| p.1);
    let (c, b) = (of(0)?, of(ball)?);
    let before = place(rec, 0, (e.t - 0.004).max(0.0))?;
    let way = angle(sub((c.pos.x, c.pos.y), before));
    // Where they first touched, from the line it came on: a rack gives by a millimetre
    // before the kernel parts them, which would look like a much thinner hit.
    let one = place(rec, ball, (e.t - 0.004).max(0.0))?;
    let two = 2.0 * rec.initial.balls.iter().find(|x| x.id.0 == ball)?.params.r;
    let d = sub(one, before);
    let cut = ((way.cos() * d.1 - way.sin() * d.0) / two).clamp(-1.0, 1.0).asin();
    let to = way + cut;
    let cue = (one.0 - two * to.cos(), one.1 - two * to.sin());
    Some(Contact { t: e.t, cue, ball: one, came: way, sent: b.vel.y.atan2(b.vel.x) })
}

fn place(rec: &ShotRecord, ball: u8, t: f64) -> Option<P> {
    let mut at = Vec::new();
    rec.sampler().sample_at(t, &mut at);
    at.iter().find(|s| s.id.0 == ball).map(|s| (s.pos.x, s.pos.y))
}

/// The way of a ball over the cloth between two moments, a point every centimetre or so.
fn way(rec: &ShotRecord, ball: u8, from: f64, to: f64) -> Vec<P> {
    let sampler = rec.sampler();
    let mut out: Vec<P> = Vec::new();
    let mut all = Vec::new();
    let steps = ((to - from) / 0.01).ceil().clamp(1.0, 2000.0);
    for i in 0..=steps as u32 {
        sampler.sample_at(from + (to - from) * f64::from(i) / steps, &mut all);
        let Some(s) = all.iter().find(|s| s.id.0 == ball) else { break };
        let p = (s.pos.x, s.pos.y);
        if s.motion == MotionState::Pocketed {   // where it went over the edge
            out.push(p);
            break;
        }
        if out.last().is_none_or(|&l| len(sub(p, l)) > 0.012) {
            out.push(p);
        }
    }
    out
}

/// Where the ball dropped, and how often it touched a cushion or a jaw on the way.
fn fate(rec: &ShotRecord, ball: u8) -> (Option<usize>, usize) {
    let mut bumps = 0;
    for e in &rec.events {
        match e.kind {
            EventKind::BallPocket { ball: b, pocket } if b.0 == ball => return (Some(usize::from(pocket)), bumps),
            EventKind::BallLinearCushion { ball: b, .. } | EventKind::BallCircularCushion { ball: b, .. } if b.0 == ball => {
                bumps += 1;
            }
            _ => {}
        }
    }
    (None, bumps)
}

impl Table<'_> {
    fn play(&self, s: &ShotParams) -> Option<ShotRecord> {
        simulate(self.before, &self.cue.stroke(*s), &self.cue.options(self.options)).ok()
    }

    /// A stroke through the middle of the ball, the cue as level as it goes.
    fn level(&self, v0: f64, phi: f64) -> ShotParams {
        let (b, deg) = self.cue.address(self.before, phi, 0.0, 0.0, 0.0).unwrap_or((0.0, 0.0));
        ShotParams { v0, phi, theta: deg.to_radians(), a: 0.0, b, seed: 0 }
    }

    /// Does this stroke put the ball in pocket `k`, `clean` without touching a cushion?
    fn pots(&self, s: &ShotParams, ball: u8, k: usize, clean: bool) -> bool {
        self.play(s).is_some_and(|rec| {
            let (pocket, bumps) = fate(&rec, ball);
            contact(&rec, ball).is_some() && pocket == Some(k) && bumps <= if clean { 0 } else { 2 }
        })
    }

    /// The pocket the ball was sent at, if it was sent near one that is on; else `want`.
    fn pocket(&self, ball: (u8, P), sent: Option<f64>, want: usize) -> usize {
        let bs = balls(self.before);
        let Some(cue) = cue_of(&bs) else { return want };
        let off = |k: usize| {
            let c = self.before.table.pockets[k].center;
            sent.map_or(f64::MAX, |s| wrap(s - angle(sub((c.x, c.y), ball.1))).abs())
        };
        (0..self.before.table.pockets.len())
            .filter(|&k| off(k) < 0.2 && ease(self.before, &bs, cue, ball, k, 0.008) > 0.05)
            .min_by(|&a, &b| off(a).total_cmp(&off(b)))
            .unwrap_or(want)
    }

    /// Turn the stroke `s` until the ball goes for the middle of pocket `k`. Also: how
    /// much the aim turns for each radian the ball's way turns.
    fn turn(&self, mut s: ShotParams, ball: (u8, P), k: usize) -> Option<(ShotParams, f64)> {
        let r = self.before.balls[0].params.r;
        let c = self.before.table.pockets[k].center;
        let dir = angle(sub((c.x, c.y), ball.1));
        let run = sub(along(ball.1, dir, -2.0 * r), cue_of(&balls(self.before))?);
        let lead = 2.0 * r * wrap(angle(run) - dir).cos() / len(run).max(0.03);
        s.phi = angle(run);
        for _ in 0..4 {
            let off = wrap(contact(&self.play(&s)?, ball.0)?.sent - dir);
            if off.abs() < 3e-4 {
                break;
            }
            s.phi += (off * lead).clamp(-0.06, 0.06);
        }
        Some((s, lead))
    }

    /// The aims round there that pot it: feel for both ends of them.
    fn window(&self, s: ShotParams, ball: (u8, P), k: usize, clean: bool) -> Option<Window> {
        let (s, lead) = self.turn(s, ball, k)?;
        let c = self.before.table.pockets[k].center;
        let step = 0.004 / len(sub((c.x, c.y), ball.1)).max(0.12) * lead;
        let hit = |i: i32| self.pots(&ShotParams { phi: s.phi + f64::from(i) * step, ..s }, ball.0, k, clean);
        let start = (0..14).flat_map(|i| [i, -i]).find(|&i| hit(i))?;
        let end = |way: i32| {
            let mut i = start;
            while (i - start).abs() < 24 && hit(i + way) {
                i += way;
            }
            s.phi + f64::from(i) * step
        };
        let (a, b) = (end(-1), end(1));
        Some(Window { low: a.min(b), high: a.max(b) })
    }
}

/// How the shot looked, for the lines on the cloth and the words about it.
fn drawn(rec: &ShotRecord, ball: u8) -> Value {
    let hit = contact(rec, ball);
    let until = hit.as_ref().map_or(rec.duration(), |h| h.t);
    json!({
        "cue": way(rec, 0, 0.0, until),
        "ball": hit.as_ref().map(|h| way(rec, ball, h.t, rec.duration())).unwrap_or_default(),
        "at": hit.as_ref().map(|h| [h.cue.0, h.cue.1]),
        // signed angle between the way of the cue ball and the line of the two centres
        "cut": hit.as_ref().map(|h| wrap(angle(sub(h.ball, h.cue)) - h.came)),
    })
}

/// `struck` as the player asked for it, `rec` what became of it, `want` the pocket meant.
///
/// fault: "" potted · "luck" potted off a cushion or somewhere else · "scratch" potted, and the cue ball too · "spin" with the tip in the
/// middle the same aim pots · "aim" · "soft" / "hard" no aim pots at this speed · "lost"
/// there is no such pot.
pub fn teach(table: &Table, struck: &ShotParams, rec: &ShotRecord, ball: u8, want: usize) -> Value {
    judge(table, struck, rec, ball, want, true)
}

/// The right shot before anybody has played: `teach` for a plain stroke at the ball.
pub fn plan(table: &Table, ball: u8, want: usize) -> Value {
    let bs = balls(table.before);
    let (Some(cue), Some(at)) = (cue_of(&bs), bs.iter().find(|b| b.0 == ball)) else { return json!({ "fault": "lost" }) };
    let s = table.level(PLAIN, angle(sub(at.1, cue)));
    match table.play(&s) {
        Some(rec) => judge(table, &s, &rec, ball, want, false),
        None => json!({ "fault": "lost" }),
    }
}

/// The dead spot: where `ball` has to be hit to drop into pocket `want`, or into the easiest
/// one. From its middle to that of the cue ball as they touch, and the pocket. Throw is in it,
/// for a plain stroke with the tip at (`a`, `b`) and the cue raised to `raised` degrees.
pub fn dead_spot(table: &Table, ball: u8, want: Option<usize>, a: f64, b: f64, raised: f64) -> Option<(P, usize)> {
    let bs = balls(table.before);
    let cue = cue_of(&bs)?;
    let at = *bs.iter().find(|x| x.0 == ball)?;
    let mut on: Vec<(f64, usize)> = (0..table.before.table.pockets.len())
        .filter(|&k| want.is_none_or(|w| w == k))
        .map(|k| (ease(table.before, &bs, cue, at, k, 0.008), k))
        .filter(|x| x.0 > 0.0)
        .collect();
    on.sort_by(|x, y| y.0.total_cmp(&x.0));
    on.into_iter().find_map(|(_, k)| {
        let phi = angle(sub(at.1, cue));
        let (b, need) = table.cue.address(table.before, phi, a, b, raised)?;
        let s = ShotParams { v0: PLAIN, phi, theta: need.max(raised).to_radians(), a, b, seed: 0 };
        let (mut s, _) = table.turn(s, at, k)?;
        if !table.pots(&s, ball, k, false) {   // past a jaw or along a rail: not at the middle of the pocket
            s.phi = table.window(s, at, k, false)?.middle();
        }
        let hit = contact(&table.play(&s)?, ball)?;
        Some((sub(hit.cue, hit.ball), k))
    })
}

/// `guess`: the ball may have been meant for another pocket than `want`.
fn judge(table: &Table, struck: &ShotParams, rec: &ShotRecord, ball: u8, want: usize, guess: bool) -> Value {
    let Some(at) = balls(table.before).into_iter().find(|b| b.0 == ball) else { return json!({ "fault": "lost" }) };
    let seen = see(rec);
    let potted = seen.potted.contains(&ball);
    let hit = contact(rec, ball);
    let sent = hit.as_ref().map(|h| h.sent).filter(|_| guess);
    let k = table.pocket(at, sent, want.min(table.before.table.pockets.len() - 1));
    let (home, bumps) = fate(rec, ball);
    // off a cushion or into some other pocket: luck, not a pot
    let luck = potted && (home != Some(k) || bumps > 2);
    // The way in that touches nothing: what a teacher shows. Along a rail there may be none.
    let clean = |s: ShotParams| table.window(s, at, k, true).map(|w| (w, true));
    let any = |s: ShotParams| table.window(s, at, k, false).map(|w| (w, false));
    let same = clean(*struck);
    let on_line = |w: &Window| struck.phi >= w.low && struck.phi <= w.high;

    // the right shot: the player's own stroke if it can pot the ball, a plain one if not
    let mut right = *struck;
    let mut window = same;
    let own = window.is_some();
    if !own {
        right = ShotParams { v0: PLAIN, a: 0.0, b: 0.0, ..*struck };
        window = clean(right).or_else(|| any(*struck).inspect(|_| right = *struck)).or_else(|| any(right));
    }
    let Some((window, untouched)) = window else { return json!({ "fault": "lost", "potted": potted }) };
    // the middle, or the nearest aim to it that is seen to work
    let half = 0.5 * (window.high - window.low);
    let sure = (0..=20)
        .flat_map(|i| [i, -i])
        .map(|i| ShotParams { phi: window.middle() + half * f64::from(i) / 20.0, ..right })
        .find(|s| table.pots(s, ball, k, untouched));
    let Some(right) = sure else { return json!({ "fault": "lost", "potted": potted }) };
    let Some(shown) = table.play(&right) else { return json!({ "fault": "lost", "potted": potted }) };

    let fault = if luck {
        "luck"
    } else if potted {
        if seen.potted.contains(&0) { "scratch" } else { "" }
    } else if own {
        let straight = ShotParams { a: 0.0, b: struck.b, ..*struck };
        let spun = struck.a.abs() > 0.08 && !on_line(&window) && table.pots(&straight, ball, k, false);
        if spun { "spin" } else { "aim" }
    } else if struck.v0 < PLAIN {
        "soft"
    } else {
        "hard"
    };
    let c = table.before.table.pockets[k].center;
    let end = place(rec, ball, rec.duration()).unwrap_or(at.1);
    let off = wrap(right.phi - struck.phi);
    let cue = cue_of(&balls(table.before)).unwrap_or_default();
    json!({
        "fault": fault,
        "potted": potted,
        "hit": hit.is_some(),
        // turn the cue by this much [rad, + to the left], which at the ball is so far [m]
        "off": off,
        "aside": off * len(sub(at.1, cue)),
        // 0 the middle of the pocket, 1 the edge
        "edge": (off / half.max(1e-5)).abs(),
        "short": len(sub((c.x, c.y), end)),
        "pocket": [c.x, c.y],
        "was": drawn(rec, ball),
        "right": drawn(&shown, ball),
        "shot": [0.0, 0.0, 0.0, right.v0, right.phi, right.theta, right.a, right.b, 0.0, 0.0],
    })
}

// ---- the break ------------------------------------------------------------------

/// A hard break, nearly all the break cue gives [m/s of the hand].
const BREAK: f64 = 8.0;
/// So many cuts are tried on the head ball, half either side of the one taught, this far apart [rad].
const CUTS: usize = 32;
const CUT_STEP: f64 = 0.4 * std::f64::consts::PI / 180.0;

/// The head ball drops in pocket `k`, off no more than the jaws, and the cue ball stays up.
fn broke_well(rec: &ShotRecord, ball: u8, k: usize) -> bool {
    let (pocket, bumps) = fate(rec, ball);
    pocket == Some(k) && bumps <= 2 && !see(rec).potted.contains(&0)
}

/// Where the ball first meets a rail or drops, and when.
fn first_rail(rec: &ShotRecord, ball: u8) -> (f64, Option<P>) {
    for e in &rec.events {
        let hit = match e.kind {
            EventKind::BallLinearCushion { ball: b, .. }
            | EventKind::BallCircularCushion { ball: b, .. }
            | EventKind::BallPocket { ball: b, .. } => b.0 == ball,
            _ => false,
        };
        if hit {
            return (e.t, place(rec, ball, e.t));
        }
    }
    (rec.duration(), None)
}

fn drawn_break(rec: &ShotRecord, ball: u8) -> Value {
    let mut out = drawn(rec, ball);
    let hit = contact(rec, ball).map_or(0.0, |h| h.t);
    let dropped = fate(rec, ball).0.is_some_and(|_| fate(rec, ball).1 <= 2);
    let (t, rail) = first_rail(rec, ball);
    let until = if dropped { rec.duration() } else { (t + 0.25).min(rec.duration()) };
    out["ball"] = json!(way(rec, ball, hit, until));
    out["rail"] = json!(rail.map(|p| [p.0, p.1]));
    out
}

/// The break that sends the head ball into side pocket `want`. `struck` and `rec`: what the
/// player did; None before the shot.
///
/// fault: "" · "luck" the ball dropped elsewhere · "scratch" · "spin" the same without side
/// goes · "thick" / "thin" / "aim" · "soft" / "hard" · "lost" no way with this rack.
pub fn teach_break(table: &Table, struck: Option<(&ShotParams, &ShotRecord)>, ball: u8, want: usize, cut: f64) -> Value {
    let bs = balls(table.before);
    let (Some(cue), Some(at)) = (cue_of(&bs), bs.iter().find(|b| b.0 == ball)) else { return json!({ "fault": "lost" }) };
    let r = table.before.balls[0].params.r;
    let run = sub(at.1, cue);
    // cut toward the side the cue ball comes from
    let side = if cue.0 > at.1 .0 { -1.0 } else { 1.0 };
    let steps: Vec<f64> = (0..=CUTS).map(|i| cut + (i as f64 - CUTS as f64 / 2.0) * CUT_STEP).collect();
    let aim = |c: f64| angle(run) + side * (2.0 * r * c.sin() / len(run)).asin();
    // the middle of the best run of cuts that work: wide, and near the one that is taught
    let find = |v0: f64, b: Option<f64>| -> Option<(f64, ShotParams)> {
        let shots: Vec<ShotParams> = steps
            .iter()
            .map(|&c| {
                let s = table.level(v0, aim(c));
                ShotParams { b: b.unwrap_or(s.b), ..s }
            })
            .collect();
        let good = spread(&shots, |_, s| table.play(s).is_some_and(|rec| broke_well(&rec, ball, want)));
        let mut best: Option<(f64, usize)> = None;
        let mut i = 0;
        while i < good.len() {
            let mut j = i;
            while j < good.len() && good[j] {
                j += 1;
            }
            if j > i {
                let mid = (i + j - 1) / 2;
                let worth = (j - i) as f64 - ((steps[mid] - cut) / CUT_STEP).abs() * 0.4;
                if best.is_none_or(|b| worth > b.0) {
                    best = Some((worth, mid));
                }
            }
            i = j + 1;
        }
        best.map(|(_, i)| (steps[i], shots[i]))
    };
    let own = struck.and_then(|(s, _)| find(s.v0, Some(s.b)));
    let Some((right_cut, right)) = own.or_else(|| find(BREAK, None)).or_else(|| find(BREAK * 0.8, None)) else {
        return json!({ "fault": "lost" });
    };
    let Some(shown) = table.play(&right) else { return json!({ "fault": "lost" }) };
    let c = table.before.table.pockets[want].center;
    let mut out = json!({
        "fault": "",
        "cut": right_cut,
        "pocket": [c.x, c.y],
        "right": drawn_break(&shown, ball),
        "shot": [0.0, 0.0, 0.0, right.v0, right.phi, right.theta, right.a, right.b, 0.0, 0.0],
    });
    let Some((s, rec)) = struck else { return out };
    let was = drawn_break(rec, ball);
    let potted = see(rec).potted;
    // as a cut toward our side, whatever the sign
    let was_cut = was["cut"].as_f64().map(|w| w * out["right"]["cut"].as_f64().unwrap_or(1.0).signum());
    out["fault"] = json!(if broke_well(rec, ball, want) {
        ""
    } else if fate(rec, ball).0 == Some(want) && fate(rec, ball).1 <= 2 {
        "scratch"
    } else if potted.contains(&ball) {
        "luck"
    } else if was_cut.is_none() {
        "aim"
    } else if s.a.abs() > 0.08 && table.play(&ShotParams { a: 0.0, ..*s }).is_some_and(|x| broke_well(&x, ball, want)) {
        "spin"
    } else if own.is_none() {
        if s.v0 < BREAK { "soft" } else { "hard" }
    } else if was_cut.unwrap_or(0.0) < right_cut {
        "thick"
    } else {
        "thin"
    });
    out["was"] = was;
    out["potted"] = json!(potted);
    out
}
