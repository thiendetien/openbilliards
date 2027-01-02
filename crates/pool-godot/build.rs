// Copyright (c) 2027 Bida Sim fork authors.

//! POOL_GODOT_PLAYS: a number for everything that decides how a shot runs and what the rules make of
//! it, worked out from the source itself. Two devices may play each other when theirs is the same.
//! (The kernel's own version is the git commit: a new one with every commit, even if only a picture
//! in the menu has changed, and then a PC and an iPad built an hour apart would refuse each other.)

use std::fs;
use std::path::{Path, PathBuf};

/// Of this crate: what is only seen or heard, or runs on one kind of device.
const APART: [&str; 5] = ["web_sign_in.rs", "sound.rs", "pocket_fall.rs", "ai_test.rs", "physics_test.rs"];

fn gather(dir: &Path, all: &mut Vec<PathBuf>) {
    for e in fs::read_dir(dir).expect("source folder").map(|e| e.expect("source file").path()) {
        if e.is_dir() {
            gather(&e, all);
        } else if e.extension().is_some_and(|x| x == "rs") {
            all.push(e);
        }
    }
}

fn main() {
    println!("cargo:rerun-if-changed=build.rs");
    let here = Path::new(env!("CARGO_MANIFEST_DIR"));
    let mut files = Vec::new();
    for dir in ["../kroots/src", "../pool-core/src", "../pool-rules/src", "src"] {
        println!("cargo:rerun-if-changed={dir}");
        let root = here.join(dir);
        let mut found = Vec::new();
        gather(&root, &mut found);
        for f in found {
            let name = f.strip_prefix(&root).unwrap().to_string_lossy().replace('\\', "/");
            if dir != "src" || !APART.contains(&name.as_str()) {
                files.push((format!("{dir}/{name}"), f));
            }
        }
    }
    files.sort();
    let mut hash = 0xcbf2_9ce4_8422_2325_u64;      // FNV-1a
    for (name, f) in files {
        let text = fs::read(f).expect("source file");
        // (whatever a checkout has made of the line ends)
        for b in name.bytes().chain([0]).chain(text.into_iter().filter(|b| *b != b'\r')).chain([0]) {
            hash = (hash ^ u64::from(b)).wrapping_mul(0x0100_0000_01b3);
        }
    }
    println!("cargo:rustc-env=POOL_GODOT_PLAYS={hash:016x}");
}
