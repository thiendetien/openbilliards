// Copyright (c) 2026 Bida Sim fork authors.

// SPDX-License-Identifier: MIT
//! `nineball-v2` — full WPA 9-Ball (WPA Rules of Play, Section 5), modelled on
//! `tenball-v1`; `nineball-v1` is the frozen simplified referee and stays as is.
//!
//! - Break: a dry break must drive at least four object balls to a rail, else
//!   it is a foul (`illegal-break`). Break fouls are standard fouls.
//! - The shot after a foul-free break may be DECLARED a push out (call
//!   `{"kind":"push"}`): wrong-ball-first and no-rail are suspended, and the
//!   other player then decides who shoots (decision id 12 `pushout_response`:
//!   1 = the pusher shoots again, 2 = the chooser takes the table).
//! - No call shots: any legally pocketed ball keeps the table.
//! - The 9 legally pocketed on any shot but a push out wins, the break
//!   included. Pocketed on a foul or a push out, or driven off the table, it
//!   is spotted; every other ball stays down.
//! - Fouls (no contact, wrong ball first, no rail, ball off table, scratch)
//!   give ball in hand anywhere; three in a row by one player lose the rack.
//!
//! The kitchen placement on the break belongs to the game, not to this referee.

use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::error::RulesError;
use crate::judgment::{
    Chooser, CitedFoul, DecisionRequired, Judgment, PlacementRight, SeatPair,
    Terminal, Turn,
};
use crate::primitives::{
    contact, counters, decisions, fouls as fouls_mod, fouls::Fouls, scan,
    terminal as term, turn,
};
use crate::rulesets::registry::{CatalogEntry, DecisionRow, RulesetEntry};
use crate::wire;

const CITE_NO_CONTACT: &str = "WPA 5.7 via 3.3";
const CITE_WRONG_FIRST: &str = "WPA 5.7 via 3.2";
const CITE_NO_RAIL: &str = "WPA 5.7 via 3.3";
const CITE_ILLEGAL_BREAK: &str = "WPA 5.3(b)";
const CITE_OFF_TABLE: &str = "WPA 5.7 via 3.5";
const CITE_SCRATCH: &str = "WPA 5.7 via 3.1";
const CITE_THREE_FOULS: &str = "WPA 5.8 via 3.13";
const CITE_WIN: &str = "WPA 5.5";
const CITE_PUSHOUT: &str = "WPA 5.4";

/// The pending push-out answer.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct NineBallV2Pending {
    pub kind: String,
    pub chooser: Chooser,
}

/// Complete state of one rack.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct NineBallV2State {
    /// `"break" | "pushout" | "play" | "over"`; `pushout` = a push out may be
    /// declared on the shot being addressed.
    pub phase: String,
    pub shooter: u8,
    pub breaker: u8,
    #[serde(rename = "onTable")]
    pub on_table: Vec<i64>,
    #[serde(rename = "consecutiveFouls")]
    pub consecutive_fouls: SeatPair<i64>,
    #[serde(rename = "pendingDecision")]
    pub pending_decision: Option<NineBallV2Pending>,
    #[serde(rename = "foulContext")]
    pub foul_context: Option<fouls_mod::FoulContext>,
    pub result: Option<Terminal>,
}

pub static ENTRY: RulesetEntry = RulesetEntry {
    id: "nineball-v2",
    initial_state,
    judge,
    apply_decision,
    hud_state,
    catalog,
};

fn parse_state(json: &str) -> Result<NineBallV2State, RulesError> {
    serde_json::from_str(json)
        .map_err(|e| RulesError::BadState(format!("nineball-v2 state: {e}")))
}

fn state_json(state: &NineBallV2State) -> Result<String, RulesError> {
    serde_json::to_string(state).map_err(|e| {
        RulesError::BadState(format!("nineball-v2 state serialization: {e}"))
    })
}

fn is_over(state: &NineBallV2State) -> bool {
    state.result.is_some() || state.phase == "over"
}

fn initial_state(breaker: u8) -> Result<String, RulesError> {
    state_json(&NineBallV2State {
        phase: "break".to_string(),
        shooter: breaker,
        breaker,
        on_table: (1..=9).collect(),
        consecutive_fouls: SeatPair::new(0, 0),
        pending_decision: None,
        foul_context: None,
        result: None,
    })
}

/// `null` = an ordinary shot, `{"kind":"push"}` = a declared push out.
fn is_push_out(call_json: &str, phase: &str) -> Result<bool, RulesError> {
    let call: Value = serde_json::from_str(call_json)
        .map_err(|e| RulesError::BadCall(format!("nineball-v2 call: {e}")))?;
    if call.is_null() {
        return Ok(false);
    }
    if call.get("kind").and_then(Value::as_str) != Some("push") {
        return Err(RulesError::BadCall(
            "nineball-v2: 9-ball has no called shots".to_string()));
    }
    if phase != "pushout" {
        return Err(RulesError::BadCall(
            "nineball-v2: a push out is only available on the shot \
             immediately after a foul-free break (WPA 5.4)".to_string()));
    }
    Ok(true)
}

#[allow(clippy::too_many_lines)]
fn judge(state_json_in: &str, record_json: &str, call_json: &str)
    -> Result<String, RulesError> {
    let state = parse_state(state_json_in)?;
    term::guard_not_over(
        is_over(&state), "nineball-v2: judge called after the rack ended")?;
    term::guard_no_pending(
        state.pending_decision.is_some(),
        "nineball-v2: judge called while the push-out answer is pending"
            .to_string(),
    )?;
    let is_break = state.phase == "break";
    let is_push = is_push_out(call_json, &state.phase)?;
    let record = wire::parse_record(record_json)?;
    let facts = scan::scan(&record, &scan::ScanConfig::default());
    let lowest = contact::lowest(&state.on_table).ok_or_else(|| {
        RulesError::BadState("nineball-v2: state.onTable is empty".to_string())
    })?;

    let shooter = state.shooter;
    let opp = turn::other(shooter);
    let pocketed = facts.pocketed_ids();

    let mut fouls = Fouls::new();
    if !is_push {
        for f in contact::check_first_contact(
            &facts,
            |ball| ball == lowest,
            || Some(CitedFoul::new("no-contact", CITE_NO_CONTACT)),
            |_| Some(CitedFoul::new("wrong-first-ball", CITE_WRONG_FIRST)),
        ) {
            fouls.push(&f.code, &f.cite);
        }
        if !is_break
            && facts.first_contact.is_some()
            && !facts.driven_after_contact
        {
            fouls.push("no-rail-after-contact", CITE_NO_RAIL);
        }
        if is_break && pocketed.is_empty() {
            // a ball that left the table counts as driven (WPA 2.7)
            let mut driven: Vec<i64> = facts.object_rail_ids.clone();
            for id in &facts.off_table {
                if !driven.contains(id) {
                    driven.push(*id);
                }
            }
            if driven.len() < 4 {
                fouls.push("illegal-break", CITE_ILLEGAL_BREAK);
            }
        }
    }
    if !facts.off_table.is_empty() {
        fouls.push("ball-off-table", CITE_OFF_TABLE);
    }
    if facts.cue_scratch {
        fouls.push("scratch", CITE_SCRATCH);
    }
    let stroke_legal = fouls.legal();

    let nine_potted = pocketed.contains(&9);
    let won = stroke_legal && !is_push && nine_potted;
    let respot_nine = !won && (nine_potted || facts.off_table.contains(&9));
    let mut on_table: Vec<i64> = state
        .on_table
        .iter()
        .copied()
        .filter(|id| !pocketed.contains(id) && !facts.off_table.contains(id))
        .collect();
    if respot_nine {
        on_table.push(9);
    }

    let mut consecutive = state.consecutive_fouls;
    let mut terminal: Option<Terminal> = None;
    let mut decision: Option<DecisionRequired> = None;
    let mut turn_v = Turn::Pass;
    let mut ball_in_hand = PlacementRight::None;
    let mut next_phase = "play";

    if stroke_legal {
        *consecutive.get_mut(shooter) = 0;
        if won {
            terminal = Some(term::terminal(
                i64::from(shooter), "nine-ball-pocketed", CITE_WIN));
            turn_v = Turn::Continue;
        } else if is_push {
            decision = Some(DecisionRequired {
                kind: "pushout_response".to_string(),
                chooser: Chooser::Seat(opp),
            });
        } else {
            if !pocketed.is_empty() {
                turn_v = Turn::Continue;
            }
            if is_break {
                next_phase = "pushout";
            }
        }
    } else {
        let stepped = counters::step(
            counters::FoulCounterMode::Tracked { loss_threshold: 3 },
            *consecutive.get(shooter),
            true,
        );
        *consecutive.get_mut(shooter) = stepped.count;
        ball_in_hand = PlacementRight::Anywhere;
        if stepped.lost {
            fouls.push("three-consecutive-fouls", CITE_THREE_FOULS);
            terminal = Some(term::terminal(
                i64::from(opp), "three-consecutive-fouls", CITE_THREE_FOULS));
            ball_in_hand = PlacementRight::None;
        }
    }

    let next_shooter = turn::resolve_seat(
        shooter, terminal.is_some(), decision.is_some(), turn_v);
    let foul_context =
        fouls_mod::foul_context(fouls.as_slice(), i64::from(shooter));
    Judgment {
        legal: fouls.legal(),
        fouls: fouls.into_vec(),
        pocketed,
        ball_in_hand,
        respot: if respot_nine { vec![9] } else { Vec::new() },
        turn: turn_v,
        decision_required: decision.clone(),
        terminal: terminal.clone(),
        next: NineBallV2State {
            phase: if terminal.is_some() { "over" } else { next_phase }
                .to_string(),
            shooter: next_shooter,
            breaker: state.breaker,
            on_table,
            consecutive_fouls: consecutive,
            pending_decision: decision.map(|d| NineBallV2Pending {
                kind: d.kind,
                chooser: d.chooser,
            }),
            foul_context,
            result: terminal,
        },
    }
    .to_json()
}

fn apply_decision(state_json_in: &str, decision_json: &str)
    -> Result<String, RulesError> {
    let state = parse_state(state_json_in)?;
    term::guard_not_over(
        is_over(&state),
        "nineball-v2: no decision can be applied after the rack ended",
    )?;
    let d = decisions::parse_decision(decision_json)?;
    if d.decision != 12 {
        return Err(decisions::unknown_id(format!(
            "nineball-v2: unknown decision id {} (only 12, pushout_response \
             — {CITE_PUSHOUT})", d.decision)));
    }
    decisions::check_pending(
        state.pending_decision.is_some(),
        "nineball-v2: no push-out answer is pending".to_string(),
    )?;
    decisions::check_choice(
        d.choice == 1 || d.choice == 2,
        format!(
            "nineball-v2: choice {} out of range (1 the pusher shoots again \
             | 2 the chooser takes the table)", d.choice),
    )?;
    state_json(&NineBallV2State {
        shooter: if d.choice == 1 {
            state.shooter
        } else {
            turn::other(state.shooter)
        },
        pending_decision: None,
        ..state
    })
}

/// The state plus `lowest`, the ball that must be hit first.
fn hud_state(state_json_in: &str) -> Result<String, RulesError> {
    let state = parse_state(state_json_in)?;
    let lowest = contact::lowest(&state.on_table);
    let mut v = serde_json::to_value(&state).map_err(|e| {
        RulesError::BadState(format!("nineball-v2 hud serialization: {e}"))
    })?;
    v["lowest"] = serde_json::json!(lowest);
    Ok(v.to_string())
}

fn catalog() -> CatalogEntry {
    CatalogEntry {
        id: "nineball-v2",
        fouls: vec![
            CitedFoul::new("no-contact", CITE_NO_CONTACT),
            CitedFoul::new("wrong-first-ball", CITE_WRONG_FIRST),
            CitedFoul::new("no-rail-after-contact", CITE_NO_RAIL),
            CitedFoul::new("illegal-break", CITE_ILLEGAL_BREAK),
            CitedFoul::new("ball-off-table", CITE_OFF_TABLE),
            CitedFoul::new("scratch", CITE_SCRATCH),
            CitedFoul::new("three-consecutive-fouls", CITE_THREE_FOULS),
        ],
        decisions: vec![
            DecisionRow { id: 12, kind: "pushout_response", choice_max: 2 },
        ],
        terminals: vec!["nine-ball-pocketed", "three-consecutive-fouls"],
        config: serde_json::json!({
            "callShot": false,
            "pushOut": true,
            "foulLabels": {
                "no-contact": "cue ball hit nothing",
                "wrong-first-ball": "wrong ball first",
                "no-rail-after-contact": "no rail after contact",
                "illegal-break": "illegal break",
                "ball-off-table": "ball driven off the table",
                "scratch": "scratch",
                "three-consecutive-fouls": "three consecutive fouls",
            },
            "notModeled": {
                "stalemate": "WPA 5.9",
                "twoFoulsWarning": "WPA 3.13",
                "breakAddressZone": "WPA 3.10/3.11",
            },
        }),
    }
}
