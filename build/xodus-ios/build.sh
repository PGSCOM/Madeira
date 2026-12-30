#!/bin/bash
# Build libmadeira_xodus.a (Xbox / Xodus auth, library, and MSIXVC downloader,
# app/Madeira/XboxLibrary.swift) for iOS arm64 and copy it to app/Madeira/,
# where the app target links it. The C interface is app/Madeira/MadeiraXodus.h.
set -euo pipefail

BUILD_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_ROOT="$(cd "$BUILD_DIR/../.." && pwd)"
TARGET=aarch64-apple-ios
export IPHONEOS_DEPLOYMENT_TARGET=17.0

if [[ "${GITHUB_ACTIONS:-}" == true && -s "$REPO_ROOT/app/Madeira/libmadeira_xodus.a" ]]; then
    echo "Using the input-matched xodus iOS cache"
    exit 0
fi

cd "$BUILD_DIR"
if ! command -v protoc >/dev/null 2>&1; then
    brew install protobuf
fi
# Release builds must not carry the builder's home folder (panic locations name
# ~/.cargo/git/checkouts/... and ~/.cargo/registry/src/...), as build/rppairing-ios.
# CARGO_ENCODED_RUSTFLAGS (0x1f-separated) keeps paths with spaces whole.
export CARGO_ENCODED_RUSTFLAGS="--remap-path-prefix=$REPO_ROOT=."$'\x1f'"--remap-path-prefix=$HOME=/builder"
export CFLAGS_aarch64_apple_ios="-ffile-prefix-map=$HOME=/builder"
rustup target add "$TARGET"
cargo build --release --target "$TARGET"
cp "target/$TARGET/release/libmadeira_xodus.a" "$REPO_ROOT/app/Madeira/libmadeira_xodus.a"
echo "-> app/Madeira/libmadeira_xodus.a"
bash "$BUILD_DIR/dedupe-std.sh"
