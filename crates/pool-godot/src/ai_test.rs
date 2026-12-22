// Copyright (c) 2026 Bida Sim fork authors.

//! The computer opponent played against itself, with the real referee.

use std::sync::atomic::AtomicBool;

use pool_core::{simulate, EquipmentCatalog, EquipmentSpec, MotionState, SimOptions, SystemState};

use crate::ai::{think, Goal, Hand, Level, Task, LEVELS};
use crate::{layout, rest_state};

fn rack(seed: u64) -> (SystemState, SimOptions) {
    let spec = EquipmentSpec { table_id: "pool_pro_9ft".into(), ..Default::default() };
    let r = EquipmentCatalog::get().resolve(&spec).unwrap();
    (r.nine_ball_rack(seed), r.options)
}

#[derive(Default, Debug)]
#[allow(dead_code)] // read through Debug
struct Tally {
    shots: usize,
    pots: usize,
    fouls: usize,
    pushes: usize,
    slowest: f64,
}

/// One rack of nine-ball; returns the winning seat.
fn game(levels: [Level; 2], breaker: usize, seed: u64, tally: &mut [Tally; 2]) -> usize {
    let (mut sys, options) = rack(seed);
    let mut state = pool_rules::initial_state_json("nineball-v2", breaker as u8 + 1).unwrap();
    let mut hand = Hand::Kitchen;
    for n in 0..300 {
        let v: serde_json::Value = serde_json::from_str(&state).unwrap();
        let on: Vec<u8> = v["onTable"].as_array().unwrap().iter().map(|b| b.as_u64().unwrap() as u8).collect();
        let who = v["shooter"].as_u64().unwrap() as usize - 1;
        let first = vec![*on.iter().min().unwrap()];
        let task = Task {
            system: sys.clone(),
            options,
            goal: Goal { first, keep: on, money: 9, money_on: true, rotation: true },
            hand,
            is_break: v["phase"] == "break",
            can_push: v["phase"] == "pushout",
            level: levels[who],
            seed: seed * 1000 + n,
        };
        let clock = std::time::Instant::now();
        let d = think(&task, &AtomicBool::new(false)).expect("always finds something to play");
        let t = &mut tally[who];
        t.slowest = t.slowest.max(clock.elapsed().as_secs_f64());
        if let Some((x, y)) = d.place {
            assert!(hand != Hand::None && layout::place(&mut sys, 0, x, y));
            assert!(hand != Hand::Kitchen || y <= -sys.table.length / 4.0);
        }
        let rec = simulate(&sys, &d.shot, &options).expect("a playable shot");
        let call = if d.push { r#"{"kind":"push"}"# } else { "null" };
        let j = pool_rules::judge_json("nineball-v2", &state, &rec.to_json(), call).unwrap();
        let j: serde_json::Value = serde_json::from_str(&j).unwrap();
        t.shots += 1;
        t.pushes += usize::from(d.push);
        t.fouls += usize::from(!j["fouls"].as_array().unwrap().is_empty());
        t.pots += usize::from(j["pocketed"].as_array().unwrap().iter().any(|b| *b != 0));
        if j["terminal"].is_object() {
            return j["terminal"]["winner"].as_u64().unwrap() as usize - 1;
        }
        state = j["next"].to_string();
        sys = rest_state(&rec, &rec.sampler());
        for b in j["respot"].as_array().unwrap() {
            layout::spot(&mut sys, b.as_u64().unwrap() as u8);
        }
        if !j["decisionRequired"].is_null() {
            state = pool_rules::apply_decision_json("nineball-v2", &state, r#"{"decision":12,"choice":2}"#).unwrap();
        }
        hand = if j["ballInHand"] == "none" { Hand::None } else { Hand::Anywhere };
        if sys.balls.iter().any(|b| b.id.0 == 0 && b.state.motion == MotionState::Pocketed) {
            assert!((0..500).any(|i| layout::place(&mut sys, 0, 0.0, -0.635 - 0.001 * f64::from(i))));
        }
    }
    panic!("the rack never ended");
}

fn matchup(a: usize, b: usize, racks: u64) -> (usize, [Tally; 2]) {
    let mut tally = [Tally::default(), Tally::default()];
    let won = (0..racks).filter(|&i| game([LEVELS[a], LEVELS[b]], (i % 2) as usize, i + 1, &mut tally) == 0).count();
    (won, tally)
}

#[test]
fn the_best_beats_the_worst() {
    let (won, tally) = matchup(4, 0, 6);
    assert!(won >= 5, "won {won}/6 {tally:?}");
}

#[test]
fn told_to_stop_it_stops() {
    let (system, options) = rack(1);
    let goal = Goal { first: vec![1], keep: (1..10).collect(), money: 9, money_on: true, rotation: true };
    let level = LEVELS[4];
    let task = Task { system, options, goal, hand: Hand::None, is_break: false, can_push: false, level, seed: 1 };
    assert!(think(&task, &AtomicBool::new(true)).is_none());
}

/// Tuning aid: cargo test --release ladder -- --ignored --nocapture
#[test]
#[ignore]
fn ladder() {
    for a in 0..4 {
        let (won, tally) = matchup(a, a + 1, 20);
        println!("level {} v {}: {won}-{}", a + 1, a + 2, 20 - won);
        for t in &tally {
            println!("   {t:?} pot {:.0}%", 100.0 * t.pots as f64 / t.shots as f64);
        }
    }
}
