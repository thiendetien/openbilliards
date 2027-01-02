// Copyright (c) 2026 Bida Sim fork authors.

//! pool-godot — exposes the pool-core kernel to Godot as the `PoolSim` class.
//!
//! Coordinates stay in KERNEL space (SI, z-up, origin at table centre, +y
//! toward the foot/rack end). The Godot scene puts balls and table under a
//! node rotated −90° about X, so kernel positions and quaternions are used
//! verbatim (no per-frame conversion, no chance of a handedness slip).
//!
//! Flat sample layout (same as the wasm sampler): 8 f64 per ball,
//! `[x, y, z, qw, qx, qy, qz, motion_code]`, motion codes
//! Stationary=0 Spinning=1 Sliding=2 Rolling=3 Pocketed=4 Airborne=5,
//! and Falling=6: potted, still on its way down the pocket (pocket_fall.rs).

mod ai;
#[cfg(test)]
mod ai_test;
mod cues;
mod dead_spot;
mod layout;
#[cfg(test)]
mod physics_test;
mod last_spin;
mod pocket_fall;
mod rack;
mod sound;
mod turning;
#[cfg(target_os = "ios")]
mod app_store;
#[cfg(target_os = "ios")]
mod web_sign_in;
mod wire;

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{mpsc, Arc};

use godot::prelude::*;
use pool_core::{
    simulate, BallSample, EventKind, MotionState, Sampler, ShotParams, ShotRecord, SimOptions, SystemState,
    Vec3,
};

struct BidaExtension;

#[gdextension]
unsafe impl ExtensionLibrary for BidaExtension {}

pub const FLOATS_PER_BALL: usize = 8;

fn motion_code(m: MotionState) -> f64 {
    match m {
        MotionState::Stationary => 0.0,
        MotionState::Spinning => 1.0,
        MotionState::Sliding => 2.0,
        MotionState::Rolling => 3.0,
        MotionState::Pocketed => 4.0,
        MotionState::Airborne => 5.0,
    }
}

/// The table at rest after a shot: every ball at its final sampled
/// position, at rest, pocketed balls staying pocketed.
pub fn rest_state(record: &ShotRecord, sampler: &Sampler) -> SystemState {
    let mut end = Vec::new();
    sampler.sample_at(record.duration(), &mut end);
    let mut sys = record.initial.clone();
    for ball in &mut sys.balls {
        if let Some(s) = end.iter().find(|s| s.id == ball.id) {
            ball.state.pos = s.pos;
            ball.state.vel = Vec3::new(0.0, 0.0, 0.0);
            ball.state.avel = Vec3::new(0.0, 0.0, 0.0);
            ball.state.pinch = None;
            ball.state.motion = if s.motion == MotionState::Pocketed {
                MotionState::Pocketed
            } else {
                MotionState::Stationary
            };
        }
    }
    sys
}

fn rules_out(r: Result<String, pool_rules::RulesError>) -> GString {
    let s = r.unwrap_or_else(|e| serde_json::json!({ "error": e.to_string() }).to_string());
    GString::from(s.as_str())
}

#[derive(GodotClass)]
#[class(base = RefCounted)]
pub struct PoolSim {
    system: Option<SystemState>,
    options: SimOptions,
    cue: cues::Cue,
    fit: cues::Fit,
    record: Option<ShotRecord>,
    sampler: Option<Sampler>,
    turning: Option<turning::Turning>,
    /// The potted balls of that shot on their way down.
    falls: Vec<pocket_fall::Fall>,
    /// Balls turning on the spot at the end, and when everything else is over [s].
    last_spins: (Vec<last_spin::LastSpin>, f64),
    scratch: Vec<BallSample>,
    /// The last committed shot, kept for the replay.
    played: Option<ShotRecord>,
    /// The table before each committed shot of this rack.
    past: Vec<SystemState>,
    shot_seed: u64,
    /// The last stroke as it was asked for.
    struck: ShotParams,
    struck_with: cues::Cue,
    /// The next racks go up with the 9 on the spot, not the 1.
    high_rack: bool,
    /// How many balls go up: 9, 10 or 15.
    rack_of: i64,
    thinking: Option<Thinking>,
    base: Base<RefCounted>,
}

/// A computer opponent at work on its own thread; dropping it tells it to stop.
struct Thinking {
    answer: mpsc::Receiver<Option<ai::Decision>>,
    stop: Arc<AtomicBool>,
}

impl Drop for Thinking {
    fn drop(&mut self) {
        self.stop.store(true, Ordering::Relaxed);
    }
}

/// The table of the game: a tournament 9-ft with pockets of 105 mm (corners) and
/// 124 mm (sides), measured where the lines of rail and facing meet. Every number was
/// measured on pictures of a reference table: five views solved together, one of them
/// from above, which shows the plan of the pockets.
/// `pool_core` takes the mouths between its jaw arcs, hence the odd numbers.
/// One is not theirs: the drop at the corners lies 20 mm nearer to the table. Theirs left
/// a shelf of 53 mm behind the mouth, and a ball could stop well inside the jaws; now it
/// is 33 mm (1.3 in; the rules allow 1 to 2 1/4 in).
fn tournament_table(old: &pool_core::Table) -> pool_core::Table {
    use pool_core::table::PocketTableSpec;
    let spec = PocketTableSpec {
        cushion_width: 0.0558,
        corner_mouth: 0.10985,
        side_mouth: 0.12901,
        corner_facing_deviation_deg: 3.3,
        side_facing_deviation_deg: 5.9,
        corner_jaw_radius: 0.0086,
        side_jaw_radius: 0.003,
        corner_pocket_depth: 0.050 - pocket_fall::CORNER_DEEP,
        corner_pocket_radius: 0.052,
        side_pocket_depth: 0.067,
        side_pocket_radius: 0.050,
        ..PocketTableSpec::diamond_proam_9ft()
    };
    let mut table = pool_core::Table::from_pocket_spec(&spec, pool_core::BallParams::default().r);
    table.cushion_response = old.cushion_response.clone();
    table
}

/// Everything a table is played with. The cushions are the ones the catalog
/// measured for that table: the catalog's own default is an older model, kept
/// there only so that old replays still work, and it banks far too long.
fn equip(table_id: &str) -> Result<pool_core::ResolvedEquipment, pool_core::SimError> {
    let catalog = pool_core::EquipmentCatalog::get();
    // The catalog's measured cloth grips a quarter better than the textbook default.
    let mut spec = pool_core::EquipmentSpec {
        table_id: table_id.into(),
        cloth_id: "pool_worsted_measured".into(),
        ..Default::default()
    };
    if let Some(t) = catalog.table(table_id) {
        spec.cushion_model_id = t.recommended_cushion_model_id.clone();
    }
    let mut kit = catalog.resolve(&spec)?;
    // Its rolling resistance is the middle of two readings, 0.0086 at a crawl and
    // 0.012 at walking pace. Most rolls are decided at the faster one.
    kit.cloth.u_r = 0.012;
    // At the kernel's 0.85 a rolling ball came off a rail with 81 % of its speed. Real ones
    // keep 65 % (the catalog's measured table) to 70 % (Dr. Dave, TP B.6); this gives 71 %.
    kit.table.cushion_response.e0 = 0.75;
    if table_id == "pool_pro_9ft" {
        kit.table = tournament_table(&kit.table);
    }
    // The kernel drops a ball when its centre passes the pocket circle, as if the slate
    // ended in a blade. A real edge is rounded: past the start of the curve nothing
    // holds the ball.
    for p in &mut kit.table.pockets {
        p.radius += pocket_fall::LIP;
    }
    // The nearly level cue still points down 1-4 deg, and at break speed that makes
    // the cue ball hop just above the noses and leave the table. Let the cloth
    // swallow the hops that low.
    kit.options.bt_min_bounce_height = 0.012;
    kit.options.bb_hop_min_height = 0.005;
    Ok(kit)
}

#[godot_api]
impl IRefCounted for PoolSim {
    fn init(base: Base<RefCounted>) -> Self {
        Self {
            system: None,
            options: SimOptions::realistic(),
            cue: cues::Cue::Play,
            fit: cues::Fit::default(),
            record: None,
            sampler: None,
            turning: None,
            falls: Vec::new(),
            last_spins: (Vec::new(), 0.0),
            scratch: Vec::new(),
            played: None,
            past: Vec::new(),
            shot_seed: 0,
            struck: ShotParams { v0: 0.0, phi: 0.0, theta: 0.0, a: 0.0, b: 0.0, seed: 0 },
            struck_with: cues::Cue::Play,
            high_rack: false,
            rack_of: 9,
            thinking: None,
            base,
        }
    }
}

#[godot_api]
impl PoolSim {
    #[func]
    fn kernel_version(&self) -> GString {
        GString::from(env!("POOL_GODOT_PLAYS"))
    }

    /// Which ball stands on the foot spot from the next rack on: the 9 (high) or the 1.
    #[func]
    fn rack_high(&mut self, high: bool) {
        self.high_rack = high;
    }

    /// How many balls go up from the next rack on: 9, 10 or 15.
    #[func]
    fn rack_balls(&mut self, n: i64) {
        self.rack_of = n;
    }

    /// Fresh seeded rack, set down by hand (rack.rs), cue ball 0 behind the
    /// head string. Same seed → bit-identical rack.
    #[func]
    fn new_rack(&mut self, seed: i64) {
        let mut s = match self.rack_of {
            10 => SystemState::ten_ball_rack(seed as u64),
            15 => SystemState::fifteen_ball_rack(seed as u64),
            _ => SystemState::nine_ball_rack(seed as u64),
        };
        rack::by_hand(&mut s, seed as u64, self.high_rack);
        self.system = Some(s);
        self.options = SimOptions::realistic();
        self.forget_shots();
        self.shot_seed = seed as u64;
    }

    /// Fresh rack on a catalog table (e.g. "pool_pro_8ft"), composed by
    /// the kernel's own equipment resolve (rack, table geometry, options).
    /// Returns "" or the kernel's error.
    #[func]
    fn new_rack_on(&mut self, table_id: GString, seed: i64) -> GString {
        match equip(&table_id.to_string()) {
            Ok(r) => {
                let mut s = match self.rack_of {
                    10 => r.ten_ball_rack(seed as u64),
                    15 => r.fifteen_ball_rack(seed as u64),
                    _ => r.nine_ball_rack(seed as u64),
                };
                rack::by_hand(&mut s, seed as u64, self.high_rack);
                self.system = Some(s);
                self.options = r.options;
                self.forget_shots();
                self.shot_seed = seed as u64;
                GString::new()
            }
            Err(e) => GString::from(e.to_string().as_str()),
        }
    }

    #[func]
    fn ball_count(&self) -> i64 {
        self.system.as_ref().map_or(0, |s| s.balls.len() as i64)
    }

    /// Ball numbers in sample order (0 = cue ball).
    #[func]
    fn ball_ids(&self) -> PackedInt32Array {
        let ids: Vec<i32> = self
            .system
            .as_ref()
            .map(|s| s.balls.iter().map(|b| b.id.0 as i32).collect())
            .unwrap_or_default();
        PackedInt32Array::from(ids.as_slice())
    }

    #[func]
    fn ball_radius(&self) -> f64 {
        self.system
            .as_ref()
            .and_then(|s| s.balls.first())
            .map_or(0.028575, |b| b.params.r)
    }

    /// The kernel's own `Table` serialization (width, length, linear
    /// cushion segments, circular jaw arcs, pockets) — draw exactly this.
    #[func]
    fn table_json(&self) -> GString {
        match &self.system {
            Some(s) => GString::from(serde_json::to_string(&s.table).unwrap_or_default().as_str()),
            None => GString::new(),
        }
    }

    /// Current table at rest, flat layout (identity orientation).
    #[func]
    fn rest_samples(&self) -> PackedFloat64Array {
        let mut out = Vec::new();
        if let Some(s) = &self.system {
            for b in &s.balls {
                let p = b.state.pos;
                out.extend_from_slice(&[p.x, p.y, p.z, 1.0, 0.0, 0.0, 0.0, motion_code(b.state.motion)]);
            }
        }
        PackedFloat64Array::from(out.as_slice())
    }

    /// Move the cue ball (ball in hand / testing). Kernel coordinates.
    #[func]
    fn place_cue_ball(&mut self, x: f64, y: f64) {
        if let Some(s) = &mut self.system {
            if let Some(b) = s.balls.iter_mut().find(|b| b.id.0 == 0) {
                b.state.pos = Vec3::new(x, y, b.params.r);
                b.state.motion = MotionState::Stationary;
            }
        }
    }

    /// Can a ball's centre lie here: on the bed, clear of every ball but `id`?
    #[func]
    fn spot_free(&self, id: i64, x: f64, y: f64) -> bool {
        self.system.as_ref().is_some_and(|s| layout::free(s, id as u8, x, y))
    }

    /// Put a ball on the table (practice layouts, spotting). false = no room there.
    #[func]
    fn place_ball(&mut self, id: i64, x: f64, y: f64) -> bool {
        self.system.as_mut().is_some_and(|s| layout::place(s, id as u8, x, y))
    }

    /// Take a ball off the table (practice layouts).
    #[func]
    fn remove_ball(&mut self, id: i64) {
        if let Some(b) = self.system.as_mut().and_then(|s| s.balls.iter_mut().find(|b| b.id.0 as i64 == id)) {
            b.state.motion = MotionState::Pocketed;
        }
    }

    /// Bring a ball back on the foot spot, or as near behind it as there is room.
    #[func]
    fn spot_ball(&mut self, id: i64) -> bool {
        self.system.as_mut().is_some_and(|s| layout::spot(s, id as u8))
    }

    /// Referee (crates/pool-rules). `state` strings are the ruleset's own JSON;
    /// a failure comes back as `{"error": "..."}`.
    #[func]
    fn rules_start(&self, ruleset: GString, breaker: i64) -> GString {
        rules_out(pool_rules::initial_state_json(&ruleset.to_string(), breaker as u8))
    }

    /// The same for a ruleset with options: `task` is its `task-config-v1` JSON.
    #[func]
    fn rules_start_with(&self, task: GString, breaker: i64) -> GString {
        rules_out(pool_rules::task_initial_state_json(&task.to_string(), breaker as u8))
    }

    /// The pocket `ball` went into straight off the cue ball in the last shot (before
    /// commit_shot), so plainly that nobody has to call it (ai.rs). -1: none.
    #[func]
    fn obvious_pocket(&self, ball: i64) -> i64 {
        self.record.as_ref().and_then(|r| ai::obvious(r, ball as u8)).map_or(-1, |k| k as i64)
    }

    /// The pocket `ball` went into in the last shot, whichever way (before commit_shot). -1: it did not.
    #[func]
    fn pocket_of(&self, ball: i64) -> i64 {
        self.record.as_ref().and_then(|r| ai::pocket_of(r, ball as u8)).map_or(-1, |k| k as i64)
    }

    /// Judge the last shot (before commit_shot). `call` is JSON, "null" for none.
    #[func]
    fn rules_judge(&self, ruleset: GString, state: GString, call: GString) -> GString {
        let record = self.record.as_ref().map(|r| r.to_json()).unwrap_or_default();
        let judged = pool_rules::judge_json(&ruleset.to_string(), &state.to_string(), &record, &call.to_string());
        rules_out(judged.map(|j| {
            // `next` goes out as a string: GDScript would turn its integers into floats
            let mut v: serde_json::Value = serde_json::from_str(&j).unwrap_or_default();
            v["next"] = serde_json::Value::String(v["next"].to_string());
            v.to_string()
        }))
    }

    #[func]
    fn rules_decide(&self, ruleset: GString, state: GString, decision: i64, choice: i64) -> GString {
        let d = serde_json::json!({ "decision": decision, "choice": choice }).to_string();
        rules_out(pool_rules::apply_decision_json(&ruleset.to_string(), &state.to_string(), &d))
    }

    /// Simulate a cue strike. phi = aim azimuth (rad, kernel frame),
    /// theta = cue elevation (rad), a/b = tip offset (side/top, in R),
    /// v0 = cue speed (m/s). Returns "" on success or the kernel's error.
    #[func]
    fn shoot(&mut self, v0: f64, phi: f64, theta: f64, a: f64, b: f64) -> GString {
        let Some(system) = &self.system else {
            return GString::from("no rack");
        };
        self.shot_seed = self.shot_seed.wrapping_add(1);
        let shot = ShotParams { v0, phi, theta, a, b, seed: self.shot_seed };
        match self.cue.shoot(system, shot, &self.options) {
            Ok(record) => {
                self.struck = shot;
                self.struck_with = self.cue;
                self.show(Some(record));
                GString::new()
            }
            Err(e) => GString::from(e.to_string().as_str()),
        }
    }

    /// The last stroke as text for the other player (wire.rs).
    #[func]
    fn stroke(&self) -> GString {
        GString::from(wire::stroke(self.struck_with, &self.struck).as_str())
    }

    /// `[v0, phi, theta, a, b]` of such a stroke; empty: it is none.
    #[func]
    fn read_stroke(&self, text: GString) -> PackedFloat64Array {
        wire::read_stroke(&text.to_string()).map_or_else(PackedFloat64Array::new, |(_, s)| {
            PackedFloat64Array::from([s.v0, s.phi, s.theta, s.a, s.b].as_slice())
        })
    }

    /// Play it, with the other player's cue. Like `shoot`.
    #[func]
    fn play_stroke(&mut self, text: GString) -> GString {
        let (Some(system), Some((cue, shot))) = (&self.system, wire::read_stroke(&text.to_string())) else {
            return GString::from("no stroke");
        };
        match cue.shoot(system, shot, &self.options) {
            Ok(record) => {
                (self.struck, self.struck_with) = (shot, cue);
                self.show(Some(record));
                GString::new()
            }
            Err(e) => GString::from(e.to_string().as_str()),
        }
    }

    /// Where the balls lie, as text for the other player.
    #[func]
    fn table_state(&self) -> GString {
        GString::from(self.system.as_ref().map(wire::table).unwrap_or_default().as_str())
    }

    /// Lay them like that. false: that is no table of these balls.
    #[func]
    fn lay_table(&mut self, text: GString) -> bool {
        self.system.as_mut().is_some_and(|s| wire::lay_table(s, &text.to_string()))
    }

    /// Duration of the last shot [s] (0 when none).
    #[func]
    fn duration(&self) -> f64 {
        self.record.as_ref().map_or(0.0, |r| r.duration())
    }

    /// When the last shot has nothing more to show [s]: at rest, and the potted
    /// balls down. Before duration() when a ball turns on the spot for long.
    #[func]
    fn show_until(&self) -> f64 {
        let falls = self.falls.iter().map(pocket_fall::Fall::end);
        falls.chain(self.last_spins.0.iter().map(last_spin::LastSpin::end)).fold(self.last_spins.1, f64::max)
    }

    /// Sample the last shot at time t [s] (flat layout), up to show_until.
    #[func]
    fn sample(&mut self, t: f64) -> PackedFloat64Array {
        let (Some(sampler), Some(turning)) = (&self.sampler, &self.turning) else {
            return self.rest_samples();
        };
        sampler.sample_at(t, &mut self.scratch);
        let mut out = Vec::with_capacity(self.scratch.len() * FLOATS_PER_BALL);
        for s in &self.scratch {
            if s.motion == MotionState::Pocketed {
                if let Some((p, q)) = self.falls.iter().find(|f| f.ball == s.id).and_then(|f| f.at(t)) {
                    out.extend_from_slice(&[p.x, p.y, p.z, q.w, q.x, q.y, q.z, 6.0]);
                    continue;
                }
            }
            let last = self.last_spins.0.iter().find(|l| l.ball == s.id);
            let q = turning.at(s.id, last.map_or(t, |l| l.moment(t)));
            out.extend_from_slice(&[
                s.pos.x, s.pos.y, s.pos.z, q.w, q.x, q.y, q.z,
                motion_code(s.motion),
            ]);
        }
        PackedFloat64Array::from(out.as_slice())
    }

    /// Accept the last shot's end position as the new table state.
    #[func]
    fn commit_shot(&mut self) {
        if let (Some(r), Some(s)) = (&self.record, &self.sampler) {
            self.system = Some(rest_state(r, s));
            self.past.push(r.initial.clone());
            self.played = self.record.take();
        }
        self.show(None);
    }

    /// Put the table back as it was before the last shot of this rack. false = no such shot.
    #[func]
    fn undo_shot(&mut self) -> bool {
        let Some(before) = self.past.pop() else { return false };
        self.system = Some(before);
        true
    }

    #[func]
    fn has_replay(&self) -> bool {
        self.played.is_some()
    }

    /// Make the last committed shot the current one again, for duration / sample /
    /// sound_cues, until replay_end. false = nothing to replay.
    #[func]
    fn replay_begin(&mut self) -> bool {
        self.show(self.played.clone());
        self.record.is_some()
    }

    #[func]
    fn replay_end(&mut self) {
        self.show(None);
    }

    /// The first ball the cue ball met in the last shot (before commit_shot), -1 for none.
    #[func]
    fn first_hit(&self) -> i64 {
        let events = self.record.iter().flat_map(|r| &r.events);
        events
            .filter_map(|e| match e.kind {
                EventKind::BallBall { b1, b2 } if b1.0 == 0 => Some(b2),
                EventKind::BallBall { b1, b2 } if b2.0 == 0 => Some(b1),
                _ => None,
            })
            .next()
            .map_or(-1, |b| i64::from(b.0))
    }

    /// Where `ball` has to be hit for pocket `pocket` (-1: the easiest), dead_spot.rs:
    /// `[x, y, pocket, blocked]`, x and y from its middle to the cue ball's as they touch.
    /// Empty: too thin a cut for any stroke.
    #[func]
    fn dead_spot(&self, ball: i64, pocket: i64, a: f64, b: f64, raised: f64) -> PackedFloat64Array {
        let spot = self.system.as_ref().and_then(|before| {
            let table = dead_spot::Table { before, options: &self.options, cue: self.cue };
            dead_spot::dead_spot(&table, ball as u8, usize::try_from(pocket).ok(), a, b, raised)
        });
        spot.map_or_else(PackedFloat64Array::new, |s| {
            PackedFloat64Array::from([s.side.0, s.side.1, s.pocket as f64, f64::from(u8::from(s.blocked))].as_slice())
        })
    }

    /// The cue in the player's hands: "play", "break" or "jump" (cues.rs).
    #[func]
    fn take_cue(&mut self, id: GString) {
        self.cue = match cues::Cue::from_id(&id.to_string()) {
            cues::Cue::Play => cues::Cue::Made(self.fit),
            other => other,
        };
    }

    /// The parts of the playing cue (cues.rs, Fit): the front of the shaft [kg], the curve of the
    /// tip [m], × ball speed, the whole cue [kg]. Zeros: the standard cue, as the computer's.
    #[func]
    fn fit_cue(&mut self, end_mass: f64, tip_radius: f64, power: f64, mass: f64) {
        self.fit = if mass > 0.0 { cues::Fit { end_mass, tip_radius, power, mass }.checked() } else { cues::Fit::default() };
        if matches!(self.cue, cues::Cue::Play | cues::Cue::Made(_)) {
            self.cue = cues::Cue::Made(self.fit);
        }
    }

    /// Where the tip goes when the player asks for the offset (a, b) with the cue
    /// raised to `raised` degrees: `[b, lowest elevation in degrees]`. Rails and
    /// balls under the cue push the tip up the ball first, then lift the butt.
    #[func]
    fn address(&self, phi: f64, a: f64, b: f64, raised: f64) -> PackedFloat64Array {
        let at = self.system.as_ref().and_then(|s| self.cue.address(s, phi, a, b, raised));
        let (b, deg) = at.unwrap_or((b, 0.0));
        PackedFloat64Array::from([b, deg].as_slice())
    }

    /// Let the computer choose a shot for the table as it lies (ai.rs). `goal`:
    /// `{"first": [ids], "keep": [ids], "money": id, "money_on": bool, "rotation": bool, "called": bool}`;
    /// hand: 0 none, 1 anywhere, 2 behind the head string; level 1..5.
    /// Works in the background: ask ai_poll for the answer.
    #[func]
    fn ai_start(&mut self, goal: GString, hand: i64, is_break: bool, can_push: bool, level: i64) -> bool {
        self.thinking = None;
        let Some(system) = self.system.clone() else { return false };
        let Ok(goal) = serde_json::from_str::<serde_json::Value>(&goal.to_string()) else { return false };
        // GDScript writes numbers as floats
        let ids = |key: &str| -> Vec<u8> {
            goal[key].as_array().map(|a| a.iter().filter_map(|v| v.as_f64()).map(|v| v as u8).collect()).unwrap_or_default()
        };
        let task = ai::Task {
            system,
            options: self.options,
            goal: ai::Goal {
                first: ids("first"),
                keep: ids("keep"),
                money: goal["money"].as_f64().unwrap_or(0.0) as u8,
                money_on: goal["money_on"] == true,
                rotation: goal["rotation"] == true,
                called: goal["called"] == true,
            },
            hand: [ai::Hand::None, ai::Hand::Anywhere, ai::Hand::Kitchen][hand.clamp(0, 2) as usize],
            is_break,
            can_push,
            level: ai::LEVELS[(level - 1).clamp(0, ai::LEVELS.len() as i64 - 1) as usize],
            seed: self.shot_seed,
        };
        let stop = Arc::new(AtomicBool::new(false));
        let (send, answer) = mpsc::channel();
        self.thinking = Some(Thinking { answer, stop: stop.clone() });
        std::thread::spawn(move || {
            let _ = send.send(ai::think(&task, &stop));
        });
        true
    }

    /// Empty while the computer thinks, then once
    /// `[placed, x, y, v0, phi, theta, a, b, push, chance]`, or `[-1]` if it found nothing.
    #[func]
    fn ai_poll(&mut self) -> PackedFloat64Array {
        let got = match self.thinking.as_ref().map(|t| t.answer.try_recv()) {
            None | Some(Err(mpsc::TryRecvError::Empty)) => return PackedFloat64Array::new(),
            Some(got) => got.ok().flatten(),
        };
        self.thinking = None;
        let Some(d) = got else { return PackedFloat64Array::from([-1.0].as_slice()) };
        let (x, y) = d.place.unwrap_or((0.0, 0.0));
        let flag = |b: bool| if b { 1.0 } else { 0.0 };
        let s = d.shot;
        PackedFloat64Array::from(
            [flag(d.place.is_some()), x, y, s.v0, s.phi, s.theta, s.a, s.b, flag(d.push), d.chance].as_slice(),
        )
    }

    #[func]
    fn ai_cancel(&mut self) {
        self.thinking = None;
    }

    /// What the last shot sounds like: flat `[t, kind, strength, x, y]` per
    /// audible event (kinds and strength law in sound.rs).
    #[func]
    fn sound_cues(&self) -> PackedFloat64Array {
        let mut cues = self.record.as_ref().map(sound::cues).unwrap_or_default();
        sound::drops(&mut cues, &self.falls);
        PackedFloat64Array::from(cues.as_slice())
    }

    /// Kinds of events in the last shot as JSON (for sounds/rules later).
    #[func]
    fn events_json(&self) -> GString {
        match &self.record {
            Some(r) => GString::from(serde_json::to_string(&r.events).unwrap_or_default().as_str()),
            None => GString::from("[]"),
        }
    }
}

impl PoolSim {
    /// The shot that duration, sample and the rest speak of.
    fn show(&mut self, record: Option<ShotRecord>) {
        self.sampler = record.as_ref().map(ShotRecord::sampler);
        self.turning = record.as_ref().map(turning::Turning::new);
        self.falls = match (&record, &self.sampler, &self.turning) {
            (Some(r), Some(s), Some(q)) => pocket_fall::falls(r, s, q),
            _ => Vec::new(),
        };
        self.last_spins = record.as_ref().map_or((Vec::new(), 0.0), last_spin::find);
        self.record = record;
    }

    fn forget_shots(&mut self) {
        self.show(None);
        self.played = None;
        self.past.clear();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn break_shot_settles_and_commits() {
        let sys = SystemState::nine_ball_rack(7);
        let shot = ShotParams { v0: 8.0, phi: std::f64::consts::FRAC_PI_2, theta: 0.0, a: 0.0, b: 0.0, seed: 7 };
        let rec = simulate(&sys, &shot, &SimOptions::realistic()).expect("break simulates");
        assert!(rec.duration() > 0.5);
        let sampler = rec.sampler();
        let rest = rest_state(&rec, &sampler);
        assert_eq!(rest.balls.len(), sys.balls.len());
        assert!(rest.balls.iter().all(|b| b.state.vel == Vec3::new(0.0, 0.0, 0.0)));
        // the rest state is itself a valid scenario: a second shot simulates
        let shot2 = ShotParams { v0: 2.0, phi: 0.3, theta: 0.0, a: 0.0, b: 0.0, seed: 8 };
        let cue_alive = rest.balls.iter().any(|b| b.id.0 == 0 && b.state.motion != MotionState::Pocketed);
        if cue_alive {
            simulate(&rest, &shot2, &SimOptions::realistic()).expect("second shot simulates");
        }
    }

    #[test]
    fn harder_shots_sound_louder() {
        let cues = |v0: f64| {
            let shot = ShotParams { v0, phi: std::f64::consts::FRAC_PI_2, theta: 0.0, a: 0.0, b: 0.0, seed: 7 };
            sound::cues(&simulate(&SystemState::nine_ball_rack(7), &shot, &SimOptions::realistic()).unwrap())
        };
        let (soft, hard) = (cues(2.0), cues(9.0));
        for c in [&soft, &hard] {
            assert!(c.chunks(5).zip(c.chunks(5).skip(1)).all(|(a, b)| a[0] <= b[0]), "in time order");
            assert_eq!(c[1], 0.0, "the tip is heard first");
            assert_eq!(c[6], 1.0, "then the rack");
        }
        assert!(hard[2] > 0.9 && soft[2] < 0.45, "tip {} {}", soft[2], hard[2]);
        assert!(hard[7] > 2.0 * soft[7], "rack {} {}", soft[7], hard[7]);
    }

    /// The same stroke on fresh racks must not play the same break.
    #[test]
    fn no_two_racks_break_alike() {
        let ends = |hand: bool| -> Vec<Vec<Vec3>> {
            (1..=12)
                .map(|seed| {
                    let kit = equip("pool_pro_9ft").unwrap();
                    let mut sys = kit.nine_ball_rack(seed);
                    if hand {
                        rack::by_hand(&mut sys, seed, false);
                        let mut again = kit.nine_ball_rack(seed);
                        rack::by_hand(&mut again, seed, false);
                        assert_eq!(format!("{sys:?}"), format!("{again:?}"), "seeded");
                    }
                    let at = |id: u8| sys.balls.iter().find(|b| b.id.0 == id).unwrap().state.pos;
                    let len = |a: Vec3, b: Vec3| (a.x - b.x).hypot(a.y - b.y);
                    let r = sys.balls[0].params.r;
                    assert!(len(at(1), Vec3::new(0.0, sys.table.length / 4.0, r)) < 0.002, "1 in front");
                    assert!((len(at(1), at(9)) - 4.0 * r * 0.75f64.sqrt()).abs() < 1e-3, "9 in the middle");
                    let touching = (2..=8).filter(|&i| len(at(1), at(i)) < 2.0 * r + 1e-5).count();
                    assert_eq!(touching, 2, "the front stays tight");
                    let s = ShotParams { v0: 9.0, phi: std::f64::consts::FRAC_PI_2, theta: 0.02, a: 0.0, b: 0.0, seed: 1 };
                    let rec = simulate(&sys, &s, &kit.options).unwrap();
                    let end = rest_state(&rec, &rec.sampler());
                    end.balls.iter().map(|b| b.state.pos).collect()
                })
                .collect()
        };
        let apart = |racks: &[Vec<Vec3>], ball: usize| {
            let mean = |f: &dyn Fn(&Vec3) -> f64| racks.iter().map(|r| f(&r[ball])).sum::<f64>() / racks.len() as f64;
            let (mx, my) = (mean(&|p| p.x), mean(&|p| p.y));
            mean(&|p| (p.x - mx).hypot(p.y - my))
        };
        let (kernel, hand) = (ends(false), ends(true));
        for ball in 0..10 {
            println!("ball {ball}: kernel {:.2} m, by hand {:.2} m", apart(&kernel, ball), apart(&hand, ball));
        }
        assert!((0..10).all(|b| apart(&hand, b) > 0.15), "every ball ends somewhere else");
    }

    /// Potted balls go down the hole without a jump and without leaving it.
    #[test]
    fn potted_balls_drop() {
        let kit = equip("pool_pro_9ft").unwrap();
        let mut seen = 0;
        for hole in 0..6 {
            for k in 0..120 {
                let (v0, off) = (0.75 + 8.25 * f64::from(k) / 119.0, 0.004 * f64::from(k % 11) - 0.02);
                let mut sys = kit.nine_ball_rack(1);
                sys.balls.truncate(1);
                let (p, r) = (sys.table.pockets[hole].clone(), sys.balls[0].params.r);
                let from = (0.35 * p.center.x, 0.35 * p.center.y);
                let phi = (p.center.y + off - from.1).atan2(p.center.x + off - from.0);
                sys.balls[0].state.pos = Vec3::new(from.0, from.1, r);
                let s = ShotParams { v0, phi, theta: 0.02, a: 0.0, b: 0.0, seed: 1 };
                let rec = simulate(&sys, &s, &kit.options).unwrap();
                let sampler = rec.sampler();
                for f in pocket_fall::falls(&rec, &sampler, &turning::Turning::new(&rec)) {
                    seen += 1;
                    let start = rec.events.iter().find(|e| matches!(e.kind, EventKind::BallPocket { .. })).unwrap().t;
                    let took = f.end() - start;
                    // (a miss may well drop into another one)
                    let into = rec.events.iter().find_map(|e| match e.kind {
                        EventKind::BallPocket { pocket, .. } => Some(&sys.table.pockets[usize::from(pocket)]),
                        _ => None,
                    });
                    let into = into.unwrap();
                    assert!((0.3..1.3).contains(&took), "hole {hole} v0 {v0}: down in {took:.3} s");
                    let mut buf = Vec::new();
                    sampler.sample_at(start - 1e-6, &mut buf);
                    let (mut last, mut t) = (buf[0].pos, start);
                    while let Some((q, _)) = f.at(t) {
                        let step = ((q.x - last.x).powi(2) + (q.y - last.y).powi(2) + (q.z - last.z).powi(2)).sqrt();
                        assert!(step < 0.018, "hole {hole} v0 {v0}: jump of {step}");
                        let deep = q.z < -0.1; // there it may roll off, but only under the bed
                        let off = (q.x - into.center.x).hypot(q.y - into.center.y);
                        assert!(off < into.radius + if deep { 0.09 } else { 0.012 }, "stays in the hole");
                        assert!(off < into.radius + 0.012 || q.x.hypot(q.y) < into.center.x.hypot(into.center.y), "rolls inward");
                        assert!(q.z < r + 0.03, "does not hop out: {}", q.z);
                        last = q;
                        t += 0.001;
                    }
                    let (knock, landing) = f.heard();
                    assert!(knock <= landing && landing < start + 0.6, "lands after {:.3} s", landing - start);
                    assert!(last.z < -0.12 && last.z > -0.13, "ends on the bottom, not at {}", last.z);
                }
            }
        }
        assert!(seen > 300, "only {seen} potted");
    }

    #[test]
    fn spotting_finds_room() {
        let mut sys = SystemState::nine_ball_rack(5);
        assert!(!layout::free(&sys, 0, 0.0, sys.table.length / 4.0), "the 1 ball is there");
        assert!(!layout::free(&sys, 0, 0.7, 0.0), "off the bed");
        assert!(layout::place(&mut sys, 0, 0.1, -0.8));
        assert!(layout::spot(&mut sys, 9), "spots the 9 with the rack in the way");
        let nine = sys.balls.iter().find(|b| b.id.0 == 9).unwrap().state.pos;
        assert!(nine.x == 0.0 && nine.y > sys.table.length / 4.0);
        assert!(layout::free(&sys, 9, nine.x, nine.y));
    }

    #[test]
    fn the_referee_reads_a_real_record() {
        let sys = SystemState::nine_ball_rack(7);
        let shot = ShotParams { v0: 9.0, phi: std::f64::consts::FRAC_PI_2, theta: 0.0, a: 0.0, b: 0.0, seed: 7 };
        let rec = simulate(&sys, &shot, &SimOptions::realistic()).unwrap();
        let state = pool_rules::initial_state_json("nineball-v2", 1).unwrap();
        let j = pool_rules::judge_json("nineball-v2", &state, &rec.to_json(), "null").unwrap();
        let j: serde_json::Value = serde_json::from_str(&j).unwrap();
        assert!(!j["fouls"].to_string().contains("wrong-first"), "{j}");
        let on = j["next"]["onTable"].as_array().unwrap().len();
        let potted = j["pocketed"].as_array().unwrap().iter().filter(|b| **b != 0).count();
        assert!(on + potted >= 9 || j["terminal"].is_object(), "{j}");
    }

    #[test]
    fn deterministic_records() {
        let sys = SystemState::nine_ball_rack(3);
        let shot = ShotParams { v0: 7.0, phi: 1.55, theta: 0.05, a: 0.1, b: -0.2, seed: 3 };
        let a = simulate(&sys, &shot, &SimOptions::realistic()).unwrap().to_json();
        let b = simulate(&sys, &shot, &SimOptions::realistic()).unwrap().to_json();
        assert_eq!(a, b);
    }
}
