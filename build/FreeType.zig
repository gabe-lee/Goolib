const std = @import("std");
const builtin = @import("builtin");
const Options = @import("../build.zig").Options;
const translate_c = @import("translate_c");

pub fn sub_build(b: *std.Build, goolib: *std.Build.Module, opts: Options) !void {
    if (opts.INCLUDE_FREETYPE) {
        const freetype_dep = try b.dependencyLazy("freetype", .{
            .target = opts.TARGET,
            .optimize = opts.OPTIMIZE,
            .@"enable-libpng" = opts.FREETYPE_ENABLE_PNG_GLYPHS_VIA_LIBPNG,
        });

        const translate_c_dep = try b.dependencyLazy("translate_c", .{});
        const translator: translate_c.Translator = .init(translate_c_dep, .{
            .target = opts.TARGET,
            .optimize = opts.OPTIMIZE,
        });
        translator.linkLibrary(freetype_dep.artifact("freetype"));
        goolib.addImport("freetype_c", translator.mod);
    }
}
