#!/bin/sh
set -eu

if [ "$MP_RUST_INDEX" = NO ]; then
    touch "$SCRIPT_OUTPUT_FILE_0"
    exit 0
fi
if [ "$MP_RUST_INDEX" != YES ] || [ "$ARCHS" != arm64 ]; then
    echo "error: MP_RUST_INDEX=YES requires ARCHS=arm64" >&2
    exit 1
fi

# Xcode launched from Finder does not inherit the interactive shell's PATH.
export PATH="$PATH:$HOME/.cargo/bin:/opt/homebrew/bin"
exec "${RUSTC:-rustc}" --edition=2021 --crate-type=lib --emit=obj \
    --target aarch64-apple-darwin -O -C panic=abort \
    "$SCRIPT_INPUT_FILE_0" -o "$SCRIPT_OUTPUT_FILE_0"
