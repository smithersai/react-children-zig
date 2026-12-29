const std = @import("std");
const rc = @import("react_children");
const t = std.testing;

const Case = struct {
    source: rc.Child,
    valid: bool,
    count: usize,
    first: []const rc.Child,
    again: []const rc.Child,
};

fn check(record: Case) !void {
    try t.expectEqual(record.valid, rc.isValidElement(record.source));
    if (record.valid) {
        try t.expectEqualDeep(record.source.element, try rc.Children.only(record.source));
    } else {
        try t.expectError(error.ExpectedElement, rc.Children.only(record.source));
    }
    try t.expectEqual(record.count, try rc.Children.count(record.source, .{}));
    const first = try rc.Children.toArray(t.allocator, record.source, .{});
    defer first.deinit();
    try t.expectEqualDeep(record.first, first.items);
    const again = try rc.Children.toArray(t.allocator, .{ .array = first.items }, .{});
    defer again.deinit();
    try t.expectEqualDeep(record.again, again.items);
}

test "match all three React references on both traversals" {
    var lines = std.mem.tokenizeScalar(u8, @embedFile("node_modules/children.jsonl"), '\n');
    var total: usize = 0;
    while (lines.next()) |line| {
        total += 1;
        errdefer std.debug.print("React comparison failed on line {d}\n", .{total});
        const record = try std.json.parseFromSlice(Case, t.allocator, line, .{});
        defer record.deinit();
        try check(record.value);
    }
    try t.expectEqual(135, total);
}
