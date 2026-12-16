const std = @import("std");
const builtin = @import("builtin");
const Options = @import("../build.zig").Options;

pub fn sub_build(b: *std.Build, goolib: *std.Build.Module, opts: Options) void {
    const lib_check = b.addTest(.{
        .root_module = goolib,
        .use_llvm = opts.USE_LLVM,
    });
    const run_check = b.step("check_ast", "Type-check the library without building");
    run_check.dependOn(&lib_check.step);
}
