// Copyright (c) 2026 Bida Sim fork authors.

//! A stroke and a table as text, for a game over the network. Every number goes as the 16 hex
//! digits of its bits: both sides must start from the very same numbers to see the same shot,
//! and GDScript's JSON would round them. What comes in is another player's, so it is checked.

use pool_core::{MotionState, ShotParams, SystemState, Vec3};

use crate::cues::{Cue, Fit};

/// No hand is faster [m/s] (stroke_pad.gd, V_MAX).
const FASTEST: f64 = 10.0;

fn pack(numbers: &[f64]) -> String {
    numbers.iter().map(|x| format!("{:016x}", x.to_bits())).collect()
}

/// `None` unless it is exactly `n` finite numbers.
fn unpack(text: &str, n: usize) -> Option<Vec<f64>> {
    if text.len() != n * 16 || !text.bytes().all(|b| b.is_ascii_hexdigit()) {
        return None;
    }
    let read = |i: usize| u64::from_str_radix(&text[i * 16..(i + 1) * 16], 16).ok().map(f64::from_bits);
    (0..n).map(|i| read(i).filter(|x| x.is_finite())).collect()
}

pub fn stroke(cue: Cue, s: &ShotParams) -> String {
    let (kind, fit) = match cue {
        Cue::Play => (0.0, Fit::default()),
        Cue::Made(f) => (1.0, f),
        Cue::Break => (2.0, Fit::default()),
        Cue::Jump => (3.0, Fit::default()),
    };
    pack(&[kind, fit.end_mass, fit.tip_radius, fit.power, fit.mass, s.v0, s.phi, s.theta, s.a, s.b])
}

pub fn read_stroke(text: &str) -> Option<(Cue, ShotParams)> {
    let x = unpack(text, 10)?;
    let cue = match x[0] as i64 {
        0 => Cue::Play,
        1 => Cue::Made(Fit { end_mass: x[1], tip_radius: x[2], power: x[3], mass: x[4] }.checked()),
        2 => Cue::Break,
        3 => Cue::Jump,
        _ => return None,
    };
    let s = ShotParams { v0: x[5], phi: x[6], theta: x[7], a: x[8], b: x[9], seed: 0 };
    (s.v0 > 0.0 && s.v0 <= FASTEST).then_some((cue, s))
}

/// Where every ball lies, and which are down.
pub fn table(sys: &SystemState) -> String {
    let ball = |b: &pool_core::Ball| {
        let down = f64::from(u8::from(b.state.motion == MotionState::Pocketed));
        [f64::from(b.id.0), down, b.state.pos.x, b.state.pos.y]
    };
    pack(&sys.balls.iter().flat_map(ball).collect::<Vec<_>>())
}

/// How far past the cushions a ball at rest is still believed [m].
const MOUTH: f64 = 0.12;

/// Lay the balls of `sys` like that, at rest. false: not a table of these balls, nothing is changed.
pub fn lay_table(sys: &mut SystemState, text: &str) -> bool {
    let Some(x) = unpack(text, sys.balls.len() * 4) else { return false };
    // (a ball can hang in the mouth of a pocket, past the line of the cushions)
    let (hw, hl) = (sys.table.width / 2.0 + MOUTH, sys.table.length / 2.0 + MOUTH);
    let fits = |(b, x): (&pool_core::Ball, &[f64])| {
        x[0] == f64::from(b.id.0) && (x[1] == 1.0 || x[1] == 0.0 && x[2].abs() <= hw && x[3].abs() <= hl)
    };
    if !sys.balls.iter().zip(x.chunks(4)).all(fits) {
        return false;
    }
    for (b, x) in sys.balls.iter_mut().zip(x.chunks(4)) {
        b.state.motion = if x[1] == 1.0 { MotionState::Pocketed } else { MotionState::Stationary };
        b.state.pos = Vec3::new(x[2], x[3], b.params.r);
        b.state.vel = Vec3::new(0.0, 0.0, 0.0);
        b.state.avel = Vec3::new(0.0, 0.0, 0.0);
        b.state.pinch = None;
    }
    true
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn what_goes_out_comes_in() {
        let fit = Fit { end_mass: 0.0051, ..Fit::default() };
        let s = ShotParams { v0: 3.1, phi: 0.1 + 0.2, theta: 0.03, a: -0.2, b: 1.0 / 3.0, seed: 0 };
        for cue in [Cue::Play, Cue::Made(fit), Cue::Break, Cue::Jump] {
            assert_eq!(read_stroke(&stroke(cue, &s)), Some((cue, s)));
        }
        let from = SystemState::nine_ball_rack(3);
        let mut to = SystemState::nine_ball_rack(4);
        assert!(lay_table(&mut to, &table(&from)));
        assert_eq!(table(&to), table(&from));
    }

    #[test]
    fn nonsense_is_refused() {
        let good = stroke(Cue::Play, &ShotParams { v0: 3.0, phi: 0.0, theta: 0.0, a: 0.0, b: 0.0, seed: 0 });
        let fast = stroke(Cue::Play, &ShotParams { v0: 60.0, phi: 0.0, theta: 0.0, a: 0.0, b: 0.0, seed: 0 });
        for bad in ["", &good[1..], &good.replace('0', "é"), &fast, &pack(&[f64::NAN; 10])] {
            assert_eq!(read_stroke(bad), None);
        }
        let mut sys = SystemState::nine_ball_rack(1);
        let before = table(&sys);
        assert!(!lay_table(&mut sys, &before[16..]) && !lay_table(&mut sys, &pack(&[9.0; 40])));
        assert_eq!(table(&sys), before);
    }
}
