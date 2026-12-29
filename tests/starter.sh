#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ln -s "$PWD" "$tmp/react-children-zig"
cd "$tmp"
cp -R react-children-zig/examples/summary .
cd summary
check() {
    zig build
    ./zig-out/bin/summary >actual
    printf '%s\n' "$1" | diff -u - actual
}
check 'Status .1:$a=2b=0c'
sed -i 's/a:b=c/docs\/link/' main.zig
check 'Status .1:$docs/link'
sed -i 's/\.nodes = 6/.nodes = 5/' main.zig
zig build
status=0
./zig-out/bin/summary >actual 2>err || status=$?
test "$status" = 2
test ! -s actual
printf 'TooManyNodes\n' | diff -u - err
cp ../react-children-zig/examples/summary/main.zig .
check 'Status .1:$a=2b=0c'
echo 'Verified sibling import, changed key, failure and recovery'
