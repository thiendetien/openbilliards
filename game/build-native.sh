#!/usr/bin/env bash
# Copyright (c) 2026 Bida Sim fork authors.
#
# Build the pool-godot GDExtension (Rust, links pool-core natively) and copy
# it to game/bin/ where bida.gdextension expects it.
#   ./game/build-native.sh            host build (Windows .dll / macOS .dylib)
#   ./game/build-native.sh ios        iOS dylib (Godot wraps it in a framework on export) (run on a Mac with Xcode)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
crate="$here/../crates/pool-godot"
mkdir -p "$here/bin"
export PATH="$HOME/.cargo/bin:$PATH"

case "${1:-host}" in
  host)
    cargo build --release --manifest-path "$crate/Cargo.toml"
    case "$(uname -s)" in
      Darwin) cp "$crate/target/release/libpool_godot.dylib" "$here/bin/" ;;
      Linux)  cp "$crate/target/release/libpool_godot.so" "$here/bin/" ;;
      *)      # a running game keeps its dll locked; Windows still lets it be renamed
              rm -f "$here/bin/"pool_godot.dll.old* 2>/dev/null || true
              [ ! -f "$here/bin/pool_godot.dll" ] || mv "$here/bin/pool_godot.dll" "$here/bin/pool_godot.dll.old$$"
              cp "$crate/target/release/pool_godot.dll" "$here/bin/" ;;
    esac
    ;;
  ios)
    rustup target add aarch64-apple-ios
    cargo build --release --target aarch64-apple-ios --manifest-path "$crate/Cargo.toml"
    cp "$crate/target/aarch64-apple-ios/release/libpool_godot.dylib" "$here/bin/libpool_godot.ios.dylib"
    ;;
  *) echo "unknown target: $1" >&2; exit 2 ;;
esac
echo "built -> $here/bin"
