#!/bin/bash
# Build Slate for Windows (x64) on this Mac → dist/Slate-<version>-setup.exe
#
# Needs: rustup target add x86_64-pc-windows-msvc
#        brew install llvm lld nsis
#        cargo install --locked cargo-xwin tauri-cli
# The first run downloads the Windows SDK headers (cargo-xwin), once.
set -e
cd "$(dirname "$0")"
source "$HOME/.cargo/env"
export PATH="/opt/homebrew/opt/llvm/bin:/opt/homebrew/opt/lld/bin:$PATH"

node ui/lists.test.js
(cd src-tauri && cargo tauri build --runner cargo-xwin --target x86_64-pc-windows-msvc)

VERSION=$(sed -n 's/.*"version": "\(.*\)".*/\1/p' src-tauri/tauri.conf.json | head -1)
mkdir -p ../dist
cp src-tauri/target/x86_64-pc-windows-msvc/release/bundle/nsis/*-setup.exe "../dist/Slate-$VERSION-setup.exe"
echo "▸ dist/Slate-$VERSION-setup.exe ($(du -h "../dist/Slate-$VERSION-setup.exe" | cut -f1))"
