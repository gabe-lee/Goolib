const std = @import("std");
const Options = @import("../build.zig").Options;
const translate_c = @import("translate_c");

pub const Build = struct {
    lib: *std.Build.Step.Compile,
    include_path: std.Build.LazyPath,
};

pub fn sub_build(b: *std.Build, goolib: *std.Build.Module, opts: Options) !?Build {
    if (!opts.INCLUDE_ZLIB and !opts.INCLUDE_LIBPNG and (!opts.INCLUDE_FREETYPE or !opts.FREETYPE_ENABLE_PNG_GLYPHS_VIA_LIBPNG)) return null;

    const zlib_dep = try b.dependencyLazy("zlib", .{});

    const lib = b.addLibrary(.{
        .name = "z",
        .linkage = if (opts.PREFERRED_LINKAGE == .dynamic) .dynamic else .static,
        .root_module = b.createModule(.{
            .target = opts.TARGET,
            .optimize = opts.OPTIMIZE,
            .link_libc = true,
            .pic = opts.POS_INDEPENDANT_CODE,
            .strip = opts.STRIP_DEBUG,
        }),
    });
    lib.root_module.addIncludePath(zlib_dep.path(""));

    var flags: std.ArrayList([]const u8) = .empty;
    defer flags.deinit(b.allocator);

    try flags.appendSlice(b.allocator, &.{
        "-DHAVE_SYS_TYPES_H",
        "-DHAVE_STDINT_H",
        "-DHAVE_STDDEF_H",
        "-DZ_HAVE_UNISTD_H",
    });
    if (opts.POS_INDEPENDANT_CODE) try flags.append(b.allocator, "-fPIC");

    lib.root_module.addCSourceFiles(.{
        .root = zlib_dep.path(""),
        .files = source_files,
        .flags = flags.items,
    });

    lib.installHeadersDirectory(
        zlib_dep.path(""),
        "",
        .{ .include_extensions = &.{ "zconf.h", "zlib.h" } },
    );

    const translate_c_dep = try b.dependencyLazy("translate_c", .{});
    const translator: translate_c.Translator = .init(translate_c_dep, .{
        .name = "zlib_c",
        .c_source_file = b.addWriteFiles().add("zlib_c.h",
            \\#include <zlib.h>
        ),
        .target = opts.TARGET,
        .optimize = opts.OPTIMIZE,
    });
    translator.linkLibrary(lib);
    goolib.addImport("zlib_c", translator.mod);

    return .{
        .lib = lib,
        .include_path = lib.getEmittedIncludeTree(),
    };
}

const source_files: []const []const u8 = &.{
    "adler32.c",
    "crc32.c",
    "deflate.c",
    "infback.c",
    "inffast.c",
    "inflate.c",
    "inftrees.c",
    "trees.c",
    "zutil.c",
    "compress.c",
    "uncompr.c",
    "gzclose.c",
    "gzlib.c",
    "gzread.c",
    "gzwrite.c",
};
