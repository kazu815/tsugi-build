#!/bin/bash
# The filter lists and the engine, on the machine that builds the app: nothing is handed around.
set -euo pipefail
cd "$(dirname "$0")/.."
node tools/shield-data.mjs shield/data
(cd shield && cargo test --release && cargo run --release --example build data)
cp shield/data/{engine.dat,rules-*.json,resources.json,stamp.txt} ios/Web/
rustup target add aarch64-apple-ios aarch64-apple-ios-sim
core/build-ios.sh aarch64-apple-ios aarch64-apple-ios-sim
mkdir -p build/lib/iphoneos build/lib/iphonesimulator
cp core/target/aarch64-apple-ios/release/libtsugi_core.a build/lib/iphoneos/
cp core/target/aarch64-apple-ios-sim/release/libtsugi_core.a build/lib/iphonesimulator/
