// Copyright (c) 2026 Bida Sim fork authors.

// SPDX-License-Identifier: MIT
//! `nineball-v2` scenarios: synthetic shot records, assertions on the
//! parsed judgments (tenball_scenarios.rs style).

use serde_json::{json, Value};

use pool_rules::{apply_decision_json, hud_state_json, initial_state_json,
    judge_json};

const ID: &str = "nineball-v2";

fn ev(t: f64, kind: Value) -> Value {
    json!({ "t": t, "kind": kind, "post": [] })
}
fn hit(b: i64) -> Value { ev(0.1, json!({ "BallBall": { "b1": 0, "b2": b } })) }
fn pot(b: i64) -> Value { ev(0.2, json!({ "BallPocket": { "ball": b, "pocket": 1 } })) }
fn rail(b: i64) -> Value { ev(0.3, json!({ "BallLinearCushion": { "ball": b } })) }
fn off(b: i64) -> Value { ev(0.4, json!({ "BallOffTable": { "ball": b } })) }

fn try_judge(state: &Value, events: Vec<Value>, call: Value)
    -> Result<Value, pool_rules::RulesError> {
    let ball = |id: i64, y: f64| json!({
        "id": id, "params": { "r": 0.028575 },
        "state": { "pos": { "x": 0.0, "y": y, "z": 0.028575 },
                   "motion": "Stationary" } });
    let mut all = vec![ev(0.0, json!({ "Strike": { "ball": 0 } }))];
    all.extend(events);
    all.push(ev(1.0, json!("Rest")));
    let rec = json!({
        "initial": { "balls": [ball(0, -0.6), ball(1, 0.6)],
                     "table": { "width": 1.27, "length": 2.54, "pockets": [] } },
        "events": all });
    judge_json(ID, &state.to_string(), &rec.to_string(), &call.to_string())
        .map(|s| serde_json::from_str(&s).unwrap())
}

fn judge(state: &Value, events: Vec<Value>) -> Value {
    try_judge(state, events, Value::Null).unwrap()
}

fn state(phase: &str, on_table: &[i64]) -> Value {
    json!({
        "phase": phase, "shooter": 1, "breaker": 1, "onTable": on_table,
        "consecutiveFouls": { "1": 0, "2": 0 },
        "pendingDecision": null, "foulContext": null, "result": null })
}

const FULL: [i64; 9] = [1, 2, 3, 4, 5, 6, 7, 8, 9];

fn codes(j: &Value) -> Vec<&str> {
    j["fouls"].as_array().unwrap().iter()
        .map(|f| f["code"].as_str().unwrap()).collect()
}

#[test]
fn opens_at_the_break() {
    let s: Value = serde_json::from_str(&initial_state_json(ID, 2).unwrap()).unwrap();
    assert_eq!((&s["phase"], &s["shooter"], &s["onTable"]),
        (&json!("break"), &json!(2), &json!(FULL)));
}

#[test]
fn dry_break_needs_four_balls_to_a_rail() {
    let s = state("break", &FULL);
    let j = judge(&s, vec![hit(1), rail(1), rail(2), rail(3), rail(0)]);
    assert_eq!(codes(&j), ["illegal-break"]);
    assert_eq!(j["ballInHand"], "anywhere");
    assert_eq!(j["next"]["phase"], "play", "no push out after a foul break");

    let j = judge(&s, vec![hit(1), rail(1), rail(2), rail(3), rail(4)]);
    assert_eq!(j["legal"], true);
    assert_eq!(j["next"]["shooter"], 2);
    assert_eq!(j["next"]["phase"], "pushout");

    let j = judge(&s, vec![hit(1), pot(5)]);
    assert_eq!(j["next"]["shooter"], 1, "a pot keeps the table");
    assert_eq!(j["next"]["phase"], "pushout");
}

#[test]
fn nine_wins_on_any_legal_shot() {
    let j = judge(&state("break", &FULL), vec![hit(1), pot(9)]);
    assert_eq!(j["terminal"]["winner"], 1, "on the break");
    let j = judge(&state("play", &[3, 9]), vec![hit(3), pot(9)]);
    assert_eq!(j["terminal"]["reason"], "nine-ball-pocketed", "combination");
    assert_eq!(j["next"]["phase"], "over");
}

#[test]
fn nine_is_spotted_after_a_foul_and_off_the_table() {
    let j = judge(&state("play", &[3, 9]), vec![hit(3), pot(9), pot(0)]);
    assert_eq!(codes(&j), ["scratch"]);
    assert_eq!(j["respot"], json!([9]));
    assert_eq!(j["next"]["onTable"], json!([3, 9]));
    assert_eq!(j["next"]["shooter"], 2);

    let j = judge(&state("play", &[3, 4, 9]), vec![hit(3), rail(3), off(4), off(9)]);
    assert_eq!(codes(&j), ["ball-off-table"]);
    assert_eq!(j["next"]["onTable"], json!([3, 9]), "only the 9 comes back");
}

#[test]
fn fouls_on_the_shot() {
    let s = state("play", &[2, 5, 9]);
    assert_eq!(codes(&judge(&s, vec![rail(0)])), ["no-contact"]);
    assert_eq!(codes(&judge(&s, vec![hit(5), pot(5)])), ["wrong-first-ball"]);
    assert_eq!(codes(&judge(&s, vec![rail(0), hit(2)])), ["no-rail-after-contact"]);
    let j = judge(&s, vec![hit(2), rail(0)]);
    assert_eq!((&j["legal"], &j["turn"]), (&json!(true), &json!("pass")));
    let j = judge(&s, vec![hit(2), pot(5)]);
    assert_eq!(j["turn"], "continue", "slop counts, the shooter stays");
}

#[test]
fn push_out_and_its_answer() {
    let push = json!({ "kind": "push" });
    let s = state("pushout", &[1, 2, 9]);
    let j = try_judge(&s, vec![], push.clone()).unwrap();
    assert_eq!(j["legal"], true, "a push out may touch nothing");
    assert_eq!(j["decisionRequired"]["kind"], "pushout_response");
    assert_eq!(j["next"]["shooter"], 1);
    let next = j["next"].to_string();
    for (choice, shooter) in [(1, 1), (2, 2)] {
        let d = json!({ "decision": 12, "choice": choice }).to_string();
        let n: Value = serde_json::from_str(
            &apply_decision_json(ID, &next, &d).unwrap()).unwrap();
        assert_eq!((&n["shooter"], &n["phase"]), (&json!(shooter), &json!("play")));
        assert_eq!(n["pendingDecision"], Value::Null);
    }
    assert!(try_judge(&j["next"], vec![hit(1)], Value::Null).is_err());

    let j = try_judge(&s, vec![hit(2), pot(9)], push.clone()).unwrap();
    assert_eq!(j["terminal"], Value::Null);
    assert_eq!(j["respot"], json!([9]), "the 9 never counts on a push out");
    let j = try_judge(&s, vec![pot(0)], push.clone()).unwrap();
    assert_eq!(codes(&j), ["scratch"], "a scratch is still a foul");
    assert_eq!(j["decisionRequired"], Value::Null);
    assert!(try_judge(&state("play", &FULL), vec![], push).is_err());
}

#[test]
fn three_fouls_in_a_row_lose_the_rack() {
    let mut s = state("play", &[2, 9]);
    s["consecutiveFouls"] = json!({ "1": 2, "2": 1 });
    let j = judge(&s, vec![pot(0)]);
    assert_eq!(j["terminal"]["winner"], 2);
    assert_eq!(j["terminal"]["reason"], "three-consecutive-fouls");
    let j = judge(&s, vec![hit(2), rail(2)]);
    assert_eq!(j["next"]["consecutiveFouls"], json!({ "1": 0, "2": 1 }));
}

#[test]
fn hud_names_the_ball_on() {
    let h: Value = serde_json::from_str(
        &hud_state_json(ID, &state("play", &[4, 7, 9]).to_string()).unwrap()).unwrap();
    assert_eq!(h["lowest"], 4);
}
