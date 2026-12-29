const std = @import("std");
const t = std.testing;
const rc = @import("root.zig");
const Child = rc.Child;
const Children = rc.Children;

fn el(tag: []const u8, id: usize, key: ?[]const u8) Child {
    return .{ .element = .{ .tag = tag, .id = id, .key = key } };
}

fn array(items: []const Child) Child {
    return .{ .array = items };
}

fn expectKey(child: Child, key: []const u8) !void {
    try t.expect(rc.isValidElement(child));
    try t.expectEqualStrings(key, child.element.key.?);
}

test "the first summary stays accessible by handle and fragments stay opaque" {
    const summary = el("summary", 41, "a:b=c");
    const input = array(&.{
        el("#fragment", 4, "f"),
        array(&.{ .empty, summary, el("summary", 52, null) }),
        .{ .text = "body" },
    });
    const result = try Children.toArray(t.allocator, input, .{});
    defer result.deinit();
    try t.expectEqual(4, result.items.len);
    try t.expectEqualStrings("#fragment", result.items[0].element.tag);
    const first = result.items[1];
    try t.expectEqualStrings("summary", first.element.tag);
    try t.expectEqual(41, first.element.id);
    try expectKey(first, ".1:$a=2b=0c");
    try expectKey(result.items[2], ".1:2");
    try t.expectEqualStrings("a:b=c", summary.element.key.?);
}

test "direct element guard differs from one element in an array" {
    const button = el("ui/Button", 15, "raw:key");
    const borrowed = try Children.only(button);
    try t.expectEqual(15, borrowed.id);
    try t.expect(borrowed.key.?.ptr == button.element.key.?.ptr);
    try t.expect(rc.isValidElement(el("#fragment", 42, null)));
    for ([_]Child{ .empty, .{ .text = "button" }, .{ .number = 1 }, .{ .boolean = false }, array(&.{button}) }) |value| {
        try t.expect(!rc.isValidElement(value));
        try t.expectError(error.ExpectedElement, Children.only(value));
    }
}

test "root count and array slots have distinct empty semantics" {
    try t.expectEqual(0, try Children.count(.empty, .{}));
    try t.expectEqual(1, try Children.count(.{ .boolean = false }, .{}));
    try t.expectEqual(0, try Children.count(array(&.{}), .{}));
    const input = array(&.{ .empty, .{ .boolean = true }, array(&.{ .empty, .{ .boolean = false } }), .{ .number = 0 }, .{ .text = "" }, el("button", 2, null) });
    try t.expectEqual(7, try Children.count(input, .{}));
    const result = try Children.toArray(t.allocator, input, .{});
    defer result.deinit();
    try t.expectEqual(3, result.items.len);
    try t.expectEqual(0, result.items[0].number);
    try t.expectEqualStrings("", result.items[1].text);
    try expectKey(result.items[2], ".5");
}

test "only equals and colon are escaped and empty keys remain explicit" {
    const input = array(&.{ el("a", 0, null), el("a", 1, ""), el("a", 2, "=:/.$🧭"), el("a", 3, "") });
    const result = try Children.toArray(t.allocator, input, .{});
    defer result.deinit();
    try expectKey(result.items[0], ".0");
    try expectKey(result.items[1], ".$");
    try expectKey(result.items[2], ".$=0=2/.$🧭");
    try expectKey(result.items[3], ".$");
}

test "base 36 indices include omitted and nested siblings" {
    var items: [1297]Child = @splat(.empty);
    items[35] = el("li", 2, null);
    items[36] = array(&.{items[35]});
    items[1295] = items[35];
    items[1296] = items[35];
    const result = try Children.toArray(t.allocator, array(&items), .{});
    defer result.deinit();
    try expectKey(result.items[0], ".z");
    try expectKey(result.items[1], ".10:0");
    try expectKey(result.items[2], ".zz");
    try expectKey(result.items[3], ".100");
}

test "last legal index needs four digits and one more slot rejects the whole result" {
    const slots = try t.allocator.alloc(Child, (rc.Limits{}).nodes);
    defer t.allocator.free(slots);
    @memset(slots, .empty);
    slots[slots.len - 2] = el("button", 34, null);
    const result = try Children.toArray(t.allocator, array(slots[0 .. slots.len - 1]), .{});
    defer result.deinit();
    try expectKey(result.items[0], ".1eke");
    try t.expectError(error.TooManyNodes, Children.toArray(t.allocator, array(slots), .{}));
}

test "output keys survive changes to the source key storage" {
    var key = "a:b".*;
    const result = try Children.toArray(t.allocator, el("a", 0, &key), .{});
    defer result.deinit();
    @memset(&key, 'x');
    try expectKey(result.items[0], ".$a=2b");
}

test "each traversal rekeys its input while keeping tags and text borrowed" {
    const input = array(&.{ array(&.{el("em", 23, "k:")}), .{ .text = "label" } });
    const first = try Children.toArray(t.allocator, input, .{});
    defer first.deinit();
    const second = try Children.toArray(t.allocator, array(first.items), .{});
    defer second.deinit();
    try expectKey(first.items[0], ".0:$k=2");
    try expectKey(second.items[0], ".$.0=2$k=02");
    try t.expect(second.items[0].element.tag.ptr == input.array[0].array[0].element.tag.ptr);
    try t.expect(second.items[1].text.ptr == input.array[1].text.ptr);
}

test "numbers retain their full f64 representation" {
    for ([_]f64{ -0.0, 0.125, -2.5, std.math.floatMax(f64), std.math.inf(f64), std.math.nan(f64) }) |n| {
        const result = try Children.toArray(t.allocator, .{ .number = n }, .{});
        defer result.deinit();
        try t.expectEqual(@as(u64, @bitCast(n)), @as(u64, @bitCast(result.items[0].number)));
    }
}

test "bounds include the root, nested arrays and empty slots" {
    const input = array(&.{ array(&.{.empty}), el("p", 9, null) });
    const exact: rc.Limits = .{ .depth = 2, .nodes = 4, .key_bytes = 2 };
    const result = try Children.toArray(t.allocator, input, exact);
    defer result.deinit();
    try t.expectEqual(2, try Children.count(input, exact));
    try t.expectError(error.TooManyNodes, Children.count(input, .{ .nodes = 3 }));
    try t.expectError(error.TooDeep, Children.toArray(t.allocator, input, .{ .depth = 1 }));
    var cycle = array(&.{});
    cycle.array = @as(*[1]Child, &cycle);
    try t.expectError(error.TooDeep, Children.count(cycle, .{}));
    try t.expectError(error.TooDeep, Children.toArray(t.allocator, cycle, .{}));
}

test "cumulative key budget includes expanded keys and delimiters" {
    const input = array(&.{ el("a", 1, null), array(&.{el("a", 2, "=:")}) });
    const result = try Children.toArray(t.allocator, input, .{ .key_bytes = 10 });
    defer result.deinit();
    try expectKey(result.items[1], ".1:$=0=2");
    try t.expectError(error.KeysTooLarge, Children.toArray(t.allocator, input, .{ .key_bytes = 9 }));
    try t.expectError(error.KeysTooLarge, Children.toArray(t.allocator, input, .{ .key_bytes = 0 }));
    try t.expectEqual(2, try Children.count(input, .{ .key_bytes = 0 }));
}

test "limits cannot exceed the hard ceiling" {
    const max: rc.Limits = .{};
    for ([_]rc.Limits{ .{ .depth = max.depth + 1 }, .{ .nodes = max.nodes + 1 }, .{ .key_bytes = max.key_bytes + 1 } }) |limits| {
        try t.expectError(error.InvalidLimits, Children.toArray(t.allocator, .empty, limits));
        try t.expectError(error.InvalidLimits, Children.count(.empty, limits));
    }
}

fn exercise(allocator: std.mem.Allocator) !void {
    const tuple = [_]Child{ .{ .text = "read" }, el("a", 2, "=:/"), .empty, el("span", 3, null) };
    var items: [32]Child = undefined;
    for (&items, 0..) |*item, i| item.* = tuple[i % tuple.len];
    const result = try Children.toArray(allocator, array(&items), .{});
    defer result.deinit();
    try t.expectEqual(24, result.items.len);
    try expectKey(result.items[23], ".v");
}

test "partial output and keys are released at every allocation failure" {
    try t.checkAllAllocationFailures(t.allocator, exercise, .{});
}
