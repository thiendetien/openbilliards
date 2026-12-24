// Copyright (c) 2026 Bida Sim fork authors.

//! How a potted ball drops. For the kernel a ball is gone the moment its centre
//! passes the edge of the pocket; for the eye it still has to tip over that edge,
//! hit the liner and fall. This is only shown: it never reaches the record, the
//! rules or the next shot.

use pool_core::{BallId, BallSample, EventKind, MotionState, Quat, Sampler, ShotRecord, Vec3, G};

use crate::turning::Turning;

/// The bottom of the pocket liners in the table model [m]; a ball sinks through it.
const FLOOR: f64 = -0.155;
const DT: f64 = 0.001;
/// The edge of the slate is rounded over this width [m] (table_builder.gd POCKET_LIP).
pub const LIP: f64 = 0.006;
/// Nothing takes longer than this to fall [s].
const LONGEST: f64 = 0.6;
/// A ball that only just reached the edge still topples in [m/s].
const TOPPLE: f64 = 0.08;
/// and ever faster [m/s2]: one that rattled in the jaws crosses the hole sideways, and
/// would else ride along the edge for a quarter of a second as if on a wire.
const LEAN: f64 = 7.0;
/// The back of a side pocket's liner, from the middle of the table [m]
/// (build_table_modern.py SLOT_SIDE): nearer than the kernel's circle.
const SIDE_BACK: f64 = 0.7425;
/// The liner of a corner pocket goes on this far behind the kernel's circle [m]
/// (build_table_modern.py CORNER_DEEP).
pub const CORNER_DEEP: f64 = 0.020;
/// What the liner gives back, and what it leaves of the motion along it.
const LINER: (f64, f64) = (0.3, 0.8);
/// Sunk below this height [R] a ball no longer rides on the edge.
const SUNK: f64 = 0.6;
/// A ball inside a wall is eased out this fast [m/s], never moved in one jump.
const EASE: f64 = 2.0;

pub struct Fall {
    pub ball: BallId,
    start: f64,
    /// One step per DT.
    path: Vec<(Vec3, Quat)>,
}

impl Fall {
    pub fn end(&self) -> f64 {
        self.start + (self.path.len() - 1) as f64 * DT
    }

    /// Where the ball is at time `t` of the shot; None once it is down.
    pub fn at(&self, t: f64) -> Option<(Vec3, Quat)> {
        let u = ((t - self.start) / DT).max(0.0);
        let i = u as usize;
        let (a, b) = (self.path.get(i)?.0, self.path.get(i + 1)?);
        let f = u - i as f64;
        Some((Vec3::new(a.x + (b.0.x - a.x) * f, a.y + (b.0.y - a.y) * f, a.z + (b.0.z - a.z) * f), b.1))
    }
}

/// Orientation `q` after turning at `w` [rad/s] for `dt`.
fn turned(q: Quat, w: Vec3, dt: f64) -> Quat {
    let (x, y, z) = (w.x * dt * 0.5, w.y * dt * 0.5, w.z * dt * 0.5);
    let n = Quat {
        w: q.w - x * q.x - y * q.y - z * q.z,
        x: q.x + x * q.w + y * q.z - z * q.y,
        y: q.y + y * q.w + z * q.x - x * q.z,
        z: q.z + z * q.w + x * q.y - y * q.x,
    };
    let k = 1.0 / (n.w * n.w + n.x * n.x + n.y * n.y + n.z * n.z).sqrt();
    Quat { w: n.w * k, x: n.x * k, y: n.y * k, z: n.z * k }
}

/// The spin [rad/s] that takes orientation `a` to `b` in `dt`.
fn spin(a: Quat, b: Quat, dt: f64) -> Vec3 {
    let same = a.w * b.w + a.x * b.x + a.y * b.y + a.z * b.z >= 0.0;
    let s = if same { 2.0 / dt } else { -2.0 / dt };
    Vec3::new(
        s * (a.w * b.x - b.w * a.x - b.y * a.z + b.z * a.y),
        s * (a.w * b.y - b.w * a.y - b.z * a.x + b.x * a.z),
        s * (a.w * b.z - b.w * a.z - b.x * a.y + b.y * a.x),
    )
}

pub fn falls(record: &ShotRecord, sampler: &Sampler, turning: &Turning) -> Vec<Fall> {
    let start = &record.initial;
    let mut seen: Vec<BallSample> = Vec::new();
    let mut out = Vec::new();
    for e in &record.events {
        let EventKind::BallPocket { ball, pocket } = e.kind else { continue };
        let hole = start.table.pockets.get(usize::from(pocket));
        let (Some(hole), Some(b)) = (hole, start.balls.iter().find(|b| b.id == ball)) else { continue };
        // the kernel parks the ball at once, so its motion is read just before that
        let mut before = |dt: f64| {
            sampler.sample_at(e.t - dt, &mut seen);
            seen.iter().find(|s| s.id == ball).filter(|s| s.motion != MotionState::Pocketed).map(|s| (s.pos, turning.at(ball, e.t - dt)))
        };
        let (near, far) = (1e-6, 1e-3);
        let (Some(a), Some(z)) = (before(far), before(near)) else { continue };
        let dt = far - near;
        let v = Vec3::new((z.0.x - a.0.x) / dt, (z.0.y - a.0.y) / dt, (z.0.z - a.0.z) / dt);
        let w = spin(a.1, z.1, dt);
        out.push(Fall { ball, start: e.t, path: path(z, v, w, hole.center, hole.radius - LIP, b.params.r) });
    }
    out
}

fn path(from: (Vec3, Quat), v: Vec3, w: Vec3, hole: Vec3, rim: f64, r: f64) -> Vec<(Vec3, Quat)> {
    // in here the pocket's centre is the origin
    let (mut x, mut y, mut z) = (from.0.x - hole.x, from.0.y - hole.y, from.0.z);
    let (mut vx, mut vy, mut vz) = (v.x, v.y, v.z);
    // away from the table: down the diagonal at a corner, straight across at a side
    let out = if hole.y.abs() > 0.3 { (hole.x.signum(), hole.y.signum()) } else { (hole.x.signum(), 0.0) };
    let deep = if out.1 == 0.0 { 0.0 } else { CORNER_DEEP };
    let rho = x.hypot(y).max(1e-9);
    let short = TOPPLE + (vx * x + vy * y) / rho;
    if short > 0.0 {
        vx -= x / rho * short;
        vy -= y / rho * short;
    }
    let mut q = from.1;
    let mut path = vec![from];
    while z > FLOOR - r && path.len() as f64 * DT < LONGEST {
        vz -= G * DT;
        x += vx * DT;
        y += vy * DT;
        z += vz * DT;
        // behind its middle a corner pocket is a slot: its round end lies deeper in
        let along = (x * out.0 + y * out.1) / out.0.hypot(out.1);
        let end = along.clamp(0.0, deep) / out.0.hypot(out.1);
        let (cx, cy) = (x - out.0 * end, y - out.1 * end);
        let rho = cx.hypot(cy).max(1e-9);
        let (nx, ny) = (cx / rho, cy / rho);
        // the liner stands all round below the cloth, above it only at the back
        let wall = if z < 0.0 || along > 0.0 {
            rim - r
        } else if z < SUNK * r {
            rim - (r * r - z * z).sqrt() // too low for the edge to lift it: pushed inward
        } else {
            rim + LIP
        };
        if rho > wall {
            let back = (rho - wall).min(EASE * DT);
            x -= nx * back;
            y -= ny * back;
            let hit = vx * nx + vy * ny;
            if hit > 0.0 {
                vx = (vx - hit * nx) * LINER.1 - hit * LINER.0 * nx;
                vy = (vy - hit * ny) * LINER.1 - hit * LINER.0 * ny;
            }
        } else if z >= SUNK * r {
            // the edge of the cloth holds the ball up until it is past it
            let (dx, d) = (rho - rim, (rho - rim).hypot(z));
            if d < r && d > 1e-9 {
                let (ux, uz) = (dx / d, z / d); // from the edge to the ball
                x += nx * ux * (r - d);
                y += ny * ux * (r - d);
                z += uz * (r - d);
                let hit = (vx * nx + vy * ny) * ux + vz * uz;
                if hit < 0.0 {
                    vx -= hit * ux * nx;
                    vy -= hit * ux * ny;
                    // coming back off the liner it must not climb out again
                    vz = (vz - hit * uz).min(vz.max(0.0));
                }
                // nor come to rest balanced on the edge
                let short = TOPPLE + LEAN * path.len() as f64 * DT + vx * nx + vy * ny;
                if short > 0.0 {
                    vx -= nx * short;
                    vy -= ny * short;
                }
            }
        }
        let past = x * out.0 + hole.x.abs() + r - SIDE_BACK;
        if out.1 == 0.0 && past > 0.0 {
            x -= out.0 * past.min(EASE * DT);
            if vx * out.0 > 0.0 {
                vx *= -LINER.0;
            }
        }
        q = turned(q, w, DT);
        path.push((Vec3::new(hole.x + x, hole.y + y, z), q));
    }
    path
}
