// Copyright (c) 2026 Bida Sim fork authors.

//! The dead spot: where a ball has to be hit to drop. No rules of thumb: the kernel plays a
//! stroke at the ball, turned a little at a time, until it goes where it is meant to.

use pool_core::{simulate, EventKind, ShotParams, ShotRecord, SimOptions, SystemState};

use crate::ai::{along, angle, balls, cue_of, ease, len, sub, wrap, P};
use crate::cues::Cue;

/// A stroke that gets any ball to any pocket and is not hard to control [m/s].
const PLAIN: f64 = 2.4;

pub struct Table<'a> {
    pub before: &'a SystemState,
    pub options: &'a SimOptions,
    pub cue: Cue,
}

pub struct Spot {
    /// From the middle of the ball to that of the cue ball as they touch.
    pub side: P,
    pub pocket: usize,
    /// Another ball is in the way: it would drop from here if that one were not there.
    pub blocked: bool,
}

/// The cue ball meets the ball, straight and not off a cushion.
struct Contact {
    cue: P,
    ball: P,
    /// Which way the ball goes.
    sent: f64,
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
    Some(Contact { cue, ball: one, sent: b.vel.y.atan2(b.vel.x) })
}

fn place(rec: &ShotRecord, ball: u8, t: f64) -> Option<P> {
    let mut at = Vec::new();
    rec.sampler().sample_at(t, &mut at);
    at.iter().find(|s| s.id.0 == ball).map(|s| (s.pos.x, s.pos.y))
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

    /// Does this stroke put the ball in pocket `k`, off no more than the jaws?
    fn pots(&self, s: &ShotParams, ball: u8, k: usize) -> bool {
        self.play(s).is_some_and(|rec| contact(&rec, ball).is_some() && fate(&rec, ball).0 == Some(k) && fate(&rec, ball).1 <= 2)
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

    /// The middle of the aims round there that pot it: feel for both ends of them.
    fn middle(&self, s: ShotParams, lead: f64, ball: (u8, P), k: usize) -> Option<ShotParams> {
        let c = self.before.table.pockets[k].center;
        let step = 0.004 / len(sub((c.x, c.y), ball.1)).max(0.12) * lead;
        let turned = |i: i32| ShotParams { phi: s.phi + f64::from(i) * step, ..s };
        let hit = |i: i32| self.pots(&turned(i), ball.0, k);
        let start = (0..14).flat_map(|i| [i, -i]).find(|&i| hit(i))?;
        let end = |way: i32| {
            let mut i = start;
            while (i - start).abs() < 24 && hit(i + way) {
                i += way;
            }
            i
        };
        Some(turned((end(-1) + end(1)) / 2))
    }

    /// The stroke at the ball for pocket `k`, and how the ball is touched. `real`: the table with
    /// every ball on it, where it has to work.
    fn stroke(&self, real: &Table, s: ShotParams, ball: (u8, P), k: usize) -> Option<P> {
        let (s, lead) = self.turn(s, ball, k)?;
        // past a jaw, along a rail or another ball: not at the middle of the pocket
        let s = if real.pots(&s, ball.0, k) { s } else { real.middle(s, lead, ball, k)? };
        let hit = contact(&real.play(&s)?, ball.0)?;
        Some(sub(hit.cue, hit.ball))
    }
}

/// Where `ball` has to be hit to drop into pocket `want`, or into the easiest one. Throw is in
/// it, for a plain stroke with the tip at (`a`, `b`) and the cue raised to `raised` degrees.
/// With other balls in the way there is still such a place, and it is still worth seeing.
pub fn dead_spot(table: &Table, ball: u8, want: Option<usize>, a: f64, b: f64, raised: f64) -> Option<Spot> {
    let bs = balls(table.before);
    let cue = cue_of(&bs)?;
    let at = *bs.iter().find(|x| x.0 == ball)?;
    let two = [(0, cue), at];
    let mut bare = table.before.clone();
    bare.balls.retain(|x| x.id.0 == 0 || x.id.0 == ball);
    let bare = Table { before: &bare, ..*table };
    // the easiest first; those with a ball near the way after all that are open
    let mut on: Vec<(f64, f64, usize)> = (0..table.before.table.pockets.len())
        .filter(|&k| want.is_none_or(|w| w == k))
        .map(|k| (ease(table.before, &bs, cue, at, k, 0.008), ease(table.before, &two, cue, at, k, 0.008), k))
        .filter(|x| x.1 > 0.0)
        .collect();
    on.sort_by(|x, y| (y.0, y.1).partial_cmp(&(x.0, x.1)).unwrap_or(std::cmp::Ordering::Equal));
    let phi = angle(sub(at.1, cue));
    let (b, need) = table.cue.address(table.before, phi, a, b, raised)?;
    let s = ShotParams { v0: PLAIN, phi, theta: need.max(raised).to_radians(), a, b, seed: 0 };
    let find = |real: &Table, blocked: bool| {
        on.iter().take(3).find_map(|&(_, _, k)| bare.stroke(real, s, at, k).map(|side| Spot { side, pocket: k, blocked }))
    };
    find(table, false).or_else(|| find(&bare, true))
}
