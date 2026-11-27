const std = @import("std");
const Options = @import("../build.zig").Options;
const ZLib = @import("./ZLib.zig");
const translate_c = @import("translate_c");

/// Passed to FreeType so it links against the same libpng build that is
/// exposed to Zig code as the "libpng_c" module.
pub const Build = struct {
    lib: *std.Build.Step.Compile,
    include_path: std.Build.LazyPath,
};

pub fn sub_build(
    b: *std.Build,
    goolib: *std.Build.Module,
    opts: Options,
    zlib: ?ZLib.Build,
) !?Build {
    if (!opts.INCLUDE_LIBPNG and !opts.FREETYPE_ENABLE_PNG_GLYPHS_VIA_LIBPNG) return null;

    const libpng_dep = try b.dependencyLazy("libpng", .{});

    const libpng_lib = b.addLibrary(.{
        .name = "png",
        .linkage = if (opts.PREFERRED_LINKAGE == .dynamic) .dynamic else .static,
        .root_module = b.createModule(.{
            .target = opts.TARGET,
            .optimize = opts.OPTIMIZE,
            .link_libc = true,
            .pic = opts.POS_INDEPENDANT_CODE,
            .strip = opts.STRIP_DEBUG,
        }),
    });
    libpng_lib.root_module.addIncludePath(libpng_dep.path(""));

    const write_files = b.addWriteFiles();
    const pnglibconf = write_files.addCopyFile(
        libpng_dep.path("scripts/pnglibconf.h.prebuilt"),
        "pnglibconf.h",
    );
    libpng_lib.root_module.addIncludePath(write_files.getDirectory());

    const zlib_build = zlib orelse return error.ZLibMustBeBuiltBeforeLibPNG;
    libpng_lib.root_module.addIncludePath(zlib_build.include_path);
    libpng_lib.root_module.linkLibrary(zlib_build.lib);

    var flags: std.ArrayList([]const u8) = .empty;
    defer flags.deinit(b.allocator);

    try flags.appendSlice(b.allocator, &.{
        "-DPNG_ARM_NEON_OPT=0",
        "-DPNG_POWERPC_VSX_OPT=0",
        "-DPNG_INTEL_SSE_OPT=0",
        "-DPNG_MIPS_MSA_OPT=0",
    });

    libpng_lib.root_module.addCSourceFiles(.{
        .root = libpng_dep.path(""),
        .files = source_files,
        .flags = flags.items,
    });

    libpng_lib.installHeader(pnglibconf, "pnglibconf.h");
    libpng_lib.installHeadersDirectory(
        libpng_dep.path("."),
        "",
        .{ .include_extensions = &.{".h"} },
    );

    const translate_c_dep = try b.dependencyLazy("translate_c", .{});
    const translator: translate_c.Translator = .init(translate_c_dep, .{
        .name = "libpng_c",
        .c_source_file = b.addWriteFiles().add("libpng_c.h",
            \\#include <png.h>
        ),
        .target = opts.TARGET,
        .optimize = opts.OPTIMIZE,
    });
    translator.linkLibrary(libpng_lib);
    goolib.addImport("libpng_c", translator.mod);

    return .{
        .lib = libpng_lib,
        .include_path = libpng_lib.getEmittedIncludeTree(),
    };
}

const source_files: []const []const u8 = &.{
    "png.c",
    "pngerror.c",
    "pngget.c",
    "pngmem.c",
    "pngpread.c",
    "pngread.c",
    "pngrio.c",
    "pngrtran.c",
    "pngrutil.c",
    "pngset.c",
    "pngtrans.c",
    "pngwio.c",
    "pngwrite.c",
    "pngwtran.c",
    "pngwutil.c",
};
