const std = @import("std");
const rc = @import("react_children");

pub fn main(init: std.process.Init) !u8 {
    // The host keeps labels and props. Only the handle crosses this boundary.
    const labels = [_][]const u8{ "Hidden", "Status" };
    const input: rc.Child = .{ .array = &.{
        .{ .element = .{ .tag = "#fragment", .id = 0 } },
        .{ .array = &.{
            .{ .boolean = false },
            .{ .element = .{ .tag = "summary", .id = 1, .key = "a:b=c" } },
        } },
        .{ .text = "Body" },
    } };
    const result = rc.Children.toArray(init.gpa, input, .{ .nodes = 6 }) catch |err| {
        std.debug.print("{s}\n", .{@errorName(err)});
        return 2;
    };
    defer result.deinit();

    for (result.items) |child| {
        if (!rc.isValidElement(child)) continue;
        const element = child.element;
        if (!std.mem.eql(u8, element.tag, "summary")) continue;
        const label = labels[element.id];
        const line = try std.fmt.allocPrint(init.gpa, "{s} {s}\n", .{ label, element.key.? });
        defer init.gpa.free(line);
        try std.Io.File.stdout().writeStreamingAll(init.io, line);
        return 0;
    }
    return error.MissingSummary;
}
