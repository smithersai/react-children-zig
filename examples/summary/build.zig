const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const dep = b.dependency("react_children", .{ .target = target, .optimize = optimize });
    const exe = b.addExecutable(.{
        .name = "summary",
        .root_module = b.createModule(.{
            .root_source_file = b.path("main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{.{ .name = "react_children", .module = dep.module("react_children") }},
        }),
    });
    b.installArtifact(exe);
}
