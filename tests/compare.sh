#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
NODE_ENV=production node tests/reference.mjs
zig test --dep react_children -Mroot=tests/compare.zig -Mreact_children=src/root.zig
