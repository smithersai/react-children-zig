# React child traversal in Zig

Find the first Markdown summary, split a link label into nodes or check
whether a tooltip trigger is a single element. The `react_children` module
works on values your application has already resolved. It flattens arrays,
keeps elements and fragments opaque, and computes React 19 keys. The native
library uses only the Zig standard library.

## Find a summary

Use Git, Bash, GNU sed and Zig 0.17.1 on x86-64 Linux. Start in an empty,
writable scratch directory. The native example works offline after cloning.

```sh
git clone https://github.com/smithersai/react-children-zig.git
cp -R react-children-zig/examples/summary .
cd summary
zig build
./zig-out/bin/summary
```

Expect one line on standard output and exit code 0.

```text
Status .1:$a=2b=0c
```

The fragment stays intact. The summary sits in the second array slot and
has explicit key `a:b=c`. Its handle selects the label `Status` in the
application's table. Try changing just the key.

```sh
sed -i 's/a:b=c/docs\/link/' main.zig
zig build
./zig-out/bin/summary
```

Expect `Status .1:$docs/link`. Now lower the visit limit by one.

```sh
sed -i 's/\.nodes = 6/.nodes = 5/' main.zig
zig build
./zig-out/bin/summary
```

Expect exit code 2, empty standard output and `TooManyNodes` on standard
error. The root array, fragment, nested array, boolean, summary and body
require six visits. Restore the original example and verify its first line.

```sh
cp ../react-children-zig/examples/summary/main.zig .
zig build
./zig-out/bin/summary
cd ../react-children-zig
zig build test --summary all
```

## Import the module

The example is a standalone project. Copy it beside the library before
building. In an existing sibling project, add this dependency to the
`.dependencies` table in `build.zig.zon`.

```zig
.react_children = .{ .path = "../react-children-zig" },
```

In `build.zig`, after creating `exe`, import the dependency.

```zig
const dep = b.dependency("react_children", .{ .target = target, .optimize = optimize });
exe.root_module.addImport("react_children", dep.module("react_children"));
```

See [the complete consumer](examples/summary/main.zig) for an example of
using the handle to read application data.

```zig
const rc = @import("react_children");
const result = try rc.Children.toArray(allocator, input, .{});
defer result.deinit();
for (result.items) |child| {
    if (rc.isValidElement(child)) {
        // Use child.element.tag, child.element.id and child.element.key.? here.
    }
}
```

## Input and ownership

Represent a root or one slot as a [`Child`](src/root.zig).

| Variant | Meaning |
| --- | --- |
| `.empty` | Null, undefined or an empty slot |
| `.boolean` | A true or false value |
| `.text` | Borrowed UTF-8, including empty strings |
| `.number` | Any `f64` value, including signed zero, infinities and NaN |
| `.array` | A borrowed slice of children in source order |
| `.element` | A resolved type tag, a `usize` handle and an optional string key |

Assign a distinct tag to each type identity. For example, use `button` for
a host element, `ui/Button` for one particular imported component and
`#fragment` for a fragment. A matching display name alone cannot identify
a component. Keep props and children behind the handle in your application.
The tag and handle have no effect on keys.

- `isValidElement(child)` checks for the element variant.
  `Children.only(child)` returns that element with its original borrowed
  key or fails with `ExpectedElement`, even for a one-element array.
- `Children.count(root, .{})` walks arrays without allocating. Each leaf
  counts once, including booleans and empty slots. An empty root counts
  zero. An empty array contributes zero.
- `Children.toArray(allocator, root, .{})` drops empty and boolean values.
  They still occupy positions when assigning implicit keys. Text,
  including empty strings, and numbers keep their order and value.
  A direct unkeyed element gets `.0`. A nested unkeyed element at index
  36 inside the second slot gets `.1:10` because indices use base 36.
- Supply keys after string conversion. A missing key (`null`) uses the
  sibling index. An explicit empty key gets the `$` prefix. In explicit
  keys, `=` becomes `=0`, `:` becomes `=2` and slashes stay unchanged.
  A second traversal treats generated keys as explicit input keys.
- Keep input slices stable during each call. The returned array owns
  its item storage and generated keys. Keep text, tags, the allocator and
  host data alive while using the result. Call `deinit()` exactly once.
  The input arrays and original key bytes can be released after the call.

Only pass valid UTF-8. The library treats strings as bytes and does no
validation or coercion. Use JavaScript Numbers for numeric parity.
Integers outside the safe range of ±9,007,199,254,740,991 can lose
precision on conversion to `f64`. BigInt, function children, portals,
thenables, arbitrary objects and custom iterables are outside the model.
Keep JSX, rendering, component execution, events and callbacks in the host.

## Limits and errors

The settings in `Limits` can lower any default. Raising a default
fails with `InvalidLimits`. There is no partial result on failure.

| Setting | Default | Failure |
| --- | ---: | --- |
| `depth` | 64 nested arrays | `TooDeep`, including cyclic input |
| `nodes` | 65,536 visits including root, arrays and omitted slots | `TooManyNodes` |
| `key_bytes` | 4,194,304 generated bytes in total | `KeysTooLarge` |

Counting produces no keys. Only `toArray` allocates and can return
`OutOfMemory`. Split an oversized input only if keys may restart per
group. Remove cycles before traversing again.

## Verify or upgrade

From the library checkout, run these checks. The first three use Zig
and ordinary shell tools. Reference comparison also requires Node
24.22.2 and npm. The install uses the pinned test lockfile and fetches packages from
npm's public registry with lifecycle scripts disabled.

```sh
zig build test --summary all
zig build test -Doptimize=ReleaseSafe --summary all
bash tests/starter.sh
npm ci --prefix tests --ignore-scripts --no-audit --no-fund
bash tests/compare.sh
```

Expect passing native tests and a successful sibling import, change,
failure and recovery. Each of React 19.3.0, 19.3.1 and 19.2.7 checks
135 inputs. Zig compares guards, counts, handles, values and exact keys
on both the first and second traversals. [Markdown cases](tests/markdown.jsonl)
exercise the input shapes used by [T3 details](https://github.com/smithersai/t3code/blob/7434e4a745eb8b909aee6764d48bc51d79f9451e/apps/web/src/components/chat/MarkdownDetails.tsx#L25-L34)
and [external links](https://github.com/smithersai/t3code/blob/7434e4a745eb8b909aee6764d48bc51d79f9451e/apps/web/src/components/chat/MarkdownExternalLink.tsx#L58-L114).
The [reference suite](tests/reference.mjs) also covers the element guards
used by [Paperclip Markdown](https://github.com/smithersai/smithers-paperclip/blob/d2d9eb8bdda182944fe51880123f5f15f2b86687/apps/ui/src/components/MarkdownBody.tsx#L27-L40)
and [Tevm tooltips](https://github.com/evmts/tevm-examples/blob/59ce09a5ecc8af89a2622350816b26e983c79fe4/apps/next/src/components/common/tooltip-responsive.tsx#L47-L58).

This is the first release. The module stores no state and needs no data
migration. To update a checkout, record the current commit and starter
output, switch to the new revision and rebuild the same consumer. Compare
the saved line, repeat the failure and recovery, and run the checks above.
Zig can report a cached success on repeat builds. If behavior changes
unexpectedly, restore the previous revision, rebuild and compare again.
To clean up, remove only the two scratch directories you created.

Released under the [MIT license](LICENSE).
