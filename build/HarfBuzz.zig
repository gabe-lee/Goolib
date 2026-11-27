const std = @import("std");
const Options = @import("../build.zig").Options;
const FreeType = @import("./FreeType.zig");
const translate_c = @import("translate_c");

pub fn sub_build(b: *std.Build, goolib: *std.Build.Module, opts: Options, freetype: ?FreeType.Build) !void {
    if (!opts.INCLUDE_HARFBUZZ) return;

    const upstream = try b.dependencyLazy("harfbuzz", .{});

    const with_freetype = opts.INCLUDE_FREETYPE;
    const ft = if (with_freetype)
        freetype orelse return error.FreeTypeMustBeBuiltBeforeHarfBuzz
    else
        null;

    const lib = b.addLibrary(.{
        .name = "harfbuzz",
        .linkage = if (opts.PREFERRED_LINKAGE == .dynamic) .dynamic else .static,
        .root_module = b.createModule(.{
            .target = opts.TARGET,
            .optimize = opts.OPTIMIZE,
            .link_libc = true,
            .link_libcpp = true,
            .pic = opts.POS_INDEPENDANT_CODE,
            .strip = opts.STRIP_DEBUG,
        }),
    });
    lib.root_module.addIncludePath(upstream.path("src"));

    var flags: std.ArrayList([]const u8) = .empty;
    defer flags.deinit(b.allocator);

    try flags.append(b.allocator, "-DHAVE_STDBOOL_H");
    if (opts.TARGET.result.os.tag != .windows) {
        try flags.appendSlice(b.allocator, &.{
            "-DHAVE_UNISTD_H",
            "-DHAVE_SYS_MMAN_H",
            "-DHAVE_PTHREAD=1",
        });
    }

    if (ft) |freetype_build| {
        lib.root_module.addIncludePath(freetype_build.include_path);
        lib.root_module.linkLibrary(freetype_build.lib);
        try flags.appendSlice(b.allocator, &.{
            "-DHAVE_FREETYPE=1",

            // Assume we are targeting a recent FreeType API
            "-DHAVE_FT_GET_VAR_BLEND_COORDINATES=1",
            "-DHAVE_FT_SET_VAR_BLEND_COORDINATES=1",
            "-DHAVE_FT_DONE_MM_VAR=1",
            "-DHAVE_FT_GET_TRANSFORM=1",
        });
    }

    lib.root_module.addCSourceFile(.{
        .file = upstream.path("src/harfbuzz.cc"),
        .flags = flags.items,
    });
    lib.installHeadersDirectory(
        upstream.path("src"),
        "",
        .{ .include_extensions = &.{".h"} },
    );

    const translate_c_dep = try b.dependencyLazy("translate_c", .{});
    const translator: translate_c.Translator = .init(translate_c_dep, .{
        .name = "harfbuzz_c",
        .c_source_file = b.addWriteFiles().add("harfbuzz_c.h", if (with_freetype)
            \\#include <hb.h>
            \\#include <hb-ot.h>
            \\#include <hb-ft.h>
        else
            \\#include <hb.h>
            \\#include <hb-ot.h>
        ),
        .target = opts.TARGET,
        .optimize = opts.OPTIMIZE,
    });
    translator.linkLibrary(lib);
    if (ft) |freetype_build| {
        translator.linkLibrary(freetype_build.lib);
    }
    goolib.addImport("harfbuzz_c", translator.mod);
}
