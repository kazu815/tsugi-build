#!/bin/bash
# Builds the engine for the iPad and for the simulator. Works on Linux too: a static library
# needs no linker, and ring's few C files need only the small headers in tools/ios-stub.
set -euo pipefail
cd "$(dirname "$0")"
if [ "$(uname)" != Darwin ]; then
  export SDKROOT="$PWD/../tools/ios-stub"
  export CFLAGS_aarch64_apple_ios="-ffreestanding" CFLAGS_aarch64_apple_ios_sim="-ffreestanding"
  export CARGO_TARGET_AARCH64_APPLE_IOS_LINKER="$SDKROOT/no-link.sh" CARGO_TARGET_AARCH64_APPLE_IOS_SIM_LINKER="$SDKROOT/no-link.sh"
fi
export IPHONEOS_DEPLOYMENT_TARGET=27.0
for target in "${@:-aarch64-apple-ios}"; do
  # Tests in the simulator have the other end of the VPN in the app itself.
  more=(); case "$target" in *-sim) more=(--features peer);; esac
  cargo build --release --locked --lib --target "$target" ${more[@]+"${more[@]}"}
done
