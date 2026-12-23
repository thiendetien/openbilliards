// Copyright (c) 2026 Bida Sim fork authors.

//! How the balls turn, for the eye. The kernel's sampler works out the turning of a
//! whole roll, often several seconds, in two steps. That is right only while the axis
//! stands still: a ball that rolls with some side spin left has an axis that tips over
//! as it slows down, and it was seen to wobble and even turn backwards before it
//! stopped. Here the same motion (pool_core's evolve_ball) is followed in short steps.

use pool_core::evolve::evolve_ball;
use pool_core::{BallId, BallParams, BallState, Quat, ShotRecord, Vec3};

const STEP: f64 = 1.0 / 240.0;

struct Key {
    t: f64,
    q: Quat,
    /// The leg it belongs to.
    leg: usize,
}

struct Ball {
    id: BallId,
    params: BallParams,
    /// From one event of the ball to its next: start, state.
    legs: Vec<(f64, BallState)>,
    keys: Vec<Key>,
}

pub struct Turning(Vec<Ball>);

impl Ball {
    /// Orientation `dt` after key `k`.
    fn after(&self, k: &Key, dt: f64) -> Quat {
        let (t0, state) = &self.legs[k.leg];
        let w: Vec3 = evolve_ball(state, &self.params, k.t - t0 + 0.5 * dt).avel;
        if dt <= 0.0 || w.norm() == 0.0 {
            return k.q;
        }
        (Quat::from_axis_angle(w, w.norm() * dt) * k.q).normalized()
    }

    /// Follow the last leg up to `end`; the orientation there.
    fn follow(&mut self, end: f64) -> Quat {
        let leg = self.legs.len() - 1;
        let first = self.keys.last().map_or(0.0, |k| k.t);
        let steps = if self.legs[leg].1.avel.norm() == 0.0 && self.legs[leg].1.vel.norm() == 0.0 {
            1
        } else {
            ((end - first) / STEP).ceil().max(1.0) as usize
        };
        let dt = (end - first) / steps as f64;
        for i in 1..=steps {
            let q = self.after(&self.keys[self.keys.len() - 1], dt);
            if i == steps {
                return q;
            }
            self.keys.push(Key { t: first + dt * i as f64, q, leg });
        }
        unreachable!("at least one step")
    }
}

impl Turning {
    pub fn new(record: &ShotRecord) -> Self {
        let mut balls: Vec<Ball> = (record.initial.balls.iter())
            .map(|b| Ball {
                id: b.id,
                params: b.params,
                legs: vec![(0.0, b.state)],
                keys: vec![Key { t: 0.0, q: Quat::IDENTITY, leg: 0 }],
            })
            .collect();
        for e in &record.events {
            for (id, state) in &e.post {
                let Some(b) = balls.iter_mut().find(|b| b.id == *id) else { continue };
                let q = b.follow(e.t);
                b.legs.push((e.t, *state));
                b.keys.push(Key { t: e.t, q, leg: b.legs.len() - 1 });
            }
        }
        for b in &mut balls {
            b.follow(record.duration());
        }
        Self(balls)
    }

    /// Orientation of `ball` at time `t` of the shot, none at t = 0.
    pub fn at(&self, ball: BallId, t: f64) -> Quat {
        let Some(b) = self.0.iter().find(|b| b.id == ball) else { return Quat::IDENTITY };
        let i = b.keys.partition_point(|k| k.t <= t).max(1) - 1;
        b.after(&b.keys[i], t - b.keys[i].t)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use pool_core::{simulate, MotionState, ShotParams, SimOptions, SystemState};

    /// A rolling ball turns the way it rolls, with side spin on it as well.
    #[test]
    fn a_rolling_ball_does_not_wobble() {
        let mut sys = SystemState::nine_ball_rack(1);
        sys.balls.retain(|b| b.id.0 == 0);
        let shot = ShotParams { v0: 2.6, phi: 0.6, theta: 0.035, a: 0.2, b: 0.0, seed: 1 };
        let rec = simulate(&sys, &shot, &SimOptions::realistic()).unwrap();
        let (turning, sampler, id) = (Turning::new(&rec), rec.sampler(), sys.balls[0].id);
        let (dt, r) = (0.01, sys.balls[0].params.r);
        let (mut a, mut b) = (Vec::new(), Vec::new());
        let mut rolled = 0;
        for i in 0..(rec.duration() / dt) as usize {
            let t = i as f64 * dt;
            sampler.sample_at(t, &mut a);
            sampler.sample_at(t + dt, &mut b);
            let hit = rec.events.iter().any(|e| e.t >= t && e.t <= t + dt);
            if hit || a[0].motion != MotionState::Rolling {
                continue;
            }
            rolled += 1;
            let (p, q) = (turning.at(id, t), turning.at(id, t + dt));
            let turn = q * Quat { w: p.w, x: -p.x, y: -p.y, z: -p.z };
            let k = 2.0 * turn.w.signum() / dt;
            let (wx, wy) = (-(b[0].pos.y - a[0].pos.y) / dt / r, (b[0].pos.x - a[0].pos.x) / dt / r);
            assert!((turn.x * k - wx).hypot(turn.y * k - wy) < 0.02 * wx.hypot(wy) + 0.05, "at {t}");
        }
        assert!(rolled > 100);
    }
}
