//! React 19 child traversal over borrowed, already resolved UI values.
const std = @import("std");
const Allocator = std.mem.Allocator;

/// The caller chooses a type tag and an opaque handle for the original props.
/// A fragment is an element too. Its contents stay behind the handle.
pub const Element = struct {
    tag: []const u8,
    id: usize,
    key: ?[]const u8 = null,
};

pub const Child = union(enum) {
    empty,
    boolean: bool,
    number: f64,
    text: []const u8,
    element: Element,
    array: []const Child,
};

pub const Limits = struct {
    depth: usize = 64,
    nodes: usize = 65_536,
    key_bytes: usize = 4 * 1024 * 1024,
};

pub const Error = Allocator.Error || error{ InvalidLimits, TooDeep, TooManyNodes, KeysTooLarge };

/// Owns the item slice and every generated key. Text and tags remain borrowed.
pub const Array = struct {
    items: []const Child,
    allocator: Allocator,

    pub fn deinit(self: Array) void {
        freeKeys(self.allocator, self.items);
        self.allocator.free(self.items);
    }
};

pub fn isValidElement(child: Child) bool {
    return child == .element;
}

pub const Children = struct {
    /// Flatten arrays in order, skipping empty and boolean leaves.
    pub fn toArray(allocator: Allocator, root: Child, limits: Limits) Error!Array {
        var walker = try Walker.init(limits);
        walker.allocator = allocator;
        errdefer {
            freeKeys(allocator, walker.items.items);
            walker.items.deinit(allocator);
        }
        _ = try walker.visit(root, 0, 0, 1);
        return .{ .items = try walker.items.toOwnedSlice(allocator), .allocator = allocator };
    }

    /// Count all leaves, including booleans and empty array slots.
    /// An empty root is the special case of no children.
    pub fn count(root: Child, limits: Limits) Error!usize {
        var walker = try Walker.init(limits);
        return walker.visit(root, 0, 0, 1);
    }

    /// A one-element array still fails. The original element key is borrowed.
    pub fn only(root: Child) error{ExpectedElement}!Element {
        return if (isValidElement(root)) root.element else error.ExpectedElement;
    }
};

fn freeKeys(allocator: Allocator, items: []const Child) void {
    for (items) |child| {
        if (isValidElement(child)) allocator.free(child.element.key.?);
    }
}

const ceiling: Limits = .{};
// Every visited sibling index fits in four base-36 digits.
const digits = "0123456789abcdefghijklmnopqrstuvwxyz";
const width = 4;

fn base36(buf: *[width]u8, index: usize) []const u8 {
    comptime std.debug.assert(ceiling.nodes <= 36 * 36 * 36 * 36);
    var n = index;
    var start = buf.len;
    while (true) {
        start -= 1;
        buf[start] = digits[n % 36];
        n /= 36;
        if (n == 0) return buf[start..];
    }
}

const Walker = struct {
    remaining: Limits,
    allocator: ?Allocator = null,
    items: std.ArrayList(Child) = .empty,
    path: [1 + ceiling.depth * (width + 1)]u8 = undefined,

    fn init(limits: Limits) Error!Walker {
        if (limits.nodes > ceiling.nodes or limits.depth > ceiling.depth or limits.key_bytes > ceiling.key_bytes)
            return error.InvalidLimits;
        var walker: Walker = .{ .remaining = limits };
        walker.path[0] = '.';
        return walker;
    }

    fn visit(self: *Walker, child: Child, index: usize, depth: usize, prefix: usize) Error!usize {
        if (self.remaining.nodes == 0) return error.TooManyNodes;
        self.remaining.nodes -= 1;
        switch (child) {
            .array => |children| {
                if (depth >= self.remaining.depth) return error.TooDeep;
                // Nested arrays add a path segment. The root array has none.
                var end = prefix;
                if (depth != 0 and self.allocator != null) {
                    var buf: [width]u8 = undefined;
                    const part = base36(&buf, index);
                    @memcpy(self.path[end..][0..part.len], part);
                    end += part.len;
                    self.path[end] = ':';
                    end += 1;
                }
                var n: usize = 0;
                for (children, 0..) |item, i| n += try self.visit(item, i, depth + 1, end);
                return n;
            },
            .empty => return @intFromBool(depth != 0),
            .boolean => return 1,
            .text, .number, .element => {
                if (self.allocator) |allocator| {
                    try self.items.ensureUnusedCapacity(allocator, 1);
                    var value = child;
                    if (isValidElement(child))
                        value.element.key = try self.key(allocator, child.element.key, index, prefix);
                    self.items.appendAssumeCapacity(value);
                }
                return 1;
            },
        }
    }

    fn key(self: *Walker, allocator: Allocator, raw: ?[]const u8, index: usize, prefix: usize) Error![]const u8 {
        var buf: [width]u8 = undefined;
        const part = raw orelse base36(&buf, index);
        // Reject oversized inputs before scanning. Count escaped bytes before allocating.
        if (part.len > self.remaining.key_bytes) return error.KeysTooLarge;
        var size = prefix + part.len;
        if (raw != null) {
            size += 1;
            for (part) |c| size += @intFromBool(c == '=' or c == ':');
        }
        if (size > self.remaining.key_bytes) return error.KeysTooLarge;
        self.remaining.key_bytes -= size;
        const out = try allocator.alloc(u8, size);
        @memcpy(out[0..prefix], self.path[0..prefix]);
        var pos = prefix;
        if (raw != null) {
            out[pos] = '$';
            pos += 1;
        }
        for (part) |c| {
            if (c == '=' or c == ':') {
                out[pos] = '=';
                pos += 1;
            }
            out[pos] = switch (c) {
                '=' => '0',
                ':' => '2',
                else => c,
            };
            pos += 1;
        }
        return out;
    }
};

test {
    _ = @import("tests.zig");
}
