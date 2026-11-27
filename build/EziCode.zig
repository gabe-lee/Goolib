const std = @import("std");
const Options = @import("../build.zig").Options;

pub fn sub_build(b: *std.Build, goolib: *std.Build.Module, opts: Options) !void {
    if (!opts.INCLUDE_EZI_CODE) return;

    const ezi_code_dep = try b.dependencyLazy("ezi_code", .{
        .target = opts.TARGET,
        .optimize = opts.OPTIMIZE,
    });
    goolib.addImport("ezi_code", ezi_code_dep.module("ezi_code"));
}
