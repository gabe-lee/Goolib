const std = @import("std");
const Options = @import("../build.zig").Options;
const LibPNG = @import("./LibPNG.zig");
const ZLib = @import("./ZLib.zig");
const translate_c = @import("translate_c");

pub const Build = struct {
    lib: *std.Build.Step.Compile,
    include_path: std.Build.LazyPath,
};

pub fn sub_build(b: *std.Build, goolib: *std.Build.Module, opts: Options, zlib: ?ZLib.Build, libpng: ?LibPNG.Build) !?Build {
    if (!opts.INCLUDE_FREETYPE) return null;

    const freetype_lib = try b.dependencyLazy("freetype", .{});
    const zlib_build = zlib orelse return error.ZLibMustBeBuiltBeforeFreeType;

    const lib = b.addLibrary(.{
        .name = "freetype",
        .linkage = if (opts.PREFERRED_LINKAGE == .dynamic) .dynamic else .static,
        .root_module = b.createModule(.{
            .target = opts.TARGET,
            .optimize = opts.OPTIMIZE,
            .link_libc = true,
            .pic = opts.POS_INDEPENDANT_CODE,
            .strip = opts.STRIP_DEBUG,
        }),
    });
    lib.root_module.addIncludePath(freetype_lib.path("include"));

    var flags: std.ArrayList([]const u8) = .empty;
    defer flags.deinit(b.allocator);

    try flags.appendSlice(b.allocator, &.{
        "-DFT2_BUILD_LIBRARY",
        "-DFT_CONFIG_OPTION_SYSTEM_ZLIB=1",
        "-DHAVE_UNISTD_H",
        "-DHAVE_FCNTL_H",
        "-fno-sanitize=undefined",
    });

    lib.root_module.addIncludePath(zlib_build.include_path);
    lib.root_module.linkLibrary(zlib_build.lib);

    if (opts.FREETYPE_ENABLE_PNG_GLYPHS_VIA_LIBPNG) {
        const png = libpng orelse return error.LibPNGMustBeBuiltBeforeFreeType;
        try flags.append(b.allocator, "-DFT_CONFIG_OPTION_USE_PNG=1");
        lib.root_module.addIncludePath(png.include_path);
        lib.root_module.linkLibrary(png.lib);
    }

    lib.root_module.addCSourceFiles(.{
        .root = freetype_lib.path(""),
        .files = source_files,
        .flags = flags.items,
    });

    switch (opts.TARGET.result.os.tag) {
        .linux => lib.root_module.addCSourceFile(.{
            .file = freetype_lib.path("builds/unix/ftsystem.c"),
            .flags = flags.items,
        }),
        .windows => lib.root_module.addCSourceFile(.{
            .file = freetype_lib.path("builds/windows/ftsystem.c"),
            .flags = flags.items,
        }),
        else => lib.root_module.addCSourceFile(.{
            .file = freetype_lib.path("src/base/ftsystem.c"),
            .flags = flags.items,
        }),
    }

    switch (opts.TARGET.result.os.tag) {
        .windows => {
            lib.root_module.addCSourceFile(.{
                .file = freetype_lib.path("builds/windows/ftdebug.c"),
                .flags = flags.items,
            });
            lib.root_module.addWin32ResourceFile(.{
                .file = freetype_lib.path("src/base/ftver.rc"),
            });
        },
        else => lib.root_module.addCSourceFile(.{
            .file = freetype_lib.path("src/base/ftdebug.c"),
            .flags = flags.items,
        }),
    }

    lib.installHeadersDirectory(
        freetype_lib.path("include"),
        "",
        .{ .include_extensions = &.{".h"} },
    );

    const translate_c_dep = try b.dependencyLazy("translate_c", .{});
    const translator: translate_c.Translator = .init(translate_c_dep, .{
        .name = "freetype_c",
        .c_source_file = b.addWriteFiles().add("freetype_c.h",
            \\#include <ft2build.h>
            \\#include FT_FREETYPE_H
            \\#include FT_BBOX_H
            \\#include FT_BDF_H
            \\#include FT_BITMAP_H
            \\#include FT_CACHE_H
            \\#include FT_CID_H
            \\#include FT_COLOR_H
            \\#include FT_DRIVER_H
            \\#include FT_FONT_FORMATS_H
            \\#include FT_GASP_H
            \\#include FT_GLYPH_H
            \\#include FT_LCD_FILTER_H
            \\#include FT_LIST_H
            \\#include FT_MULTIPLE_MASTERS_H
            \\#include FT_MODULE_H
            \\#include FT_OPENTYPE_VALIDATE_H
            \\#include FT_OUTLINE_H
            \\#include FT_PARAMETER_TAGS_H
            \\#include FT_PFR_H
            \\#include FT_RENDER_H
            \\#include FT_SFNT_NAMES_H
            \\#include FT_SIZES_H
            \\#include FT_STROKER_H
            \\#include FT_SYNTHESIS_H
            \\#include FT_TRUETYPE_TABLES_H
            \\#include FT_TRUETYPE_TAGS_H
            \\#include FT_TRIGONOMETRY_H
            \\#include FT_WINFONTS_H
        ),
        .target = opts.TARGET,
        .optimize = opts.OPTIMIZE,
    });
    translator.linkLibrary(lib);
    goolib.addImport("freetype_c", translator.mod);

    return .{
        .lib = lib,
        .include_path = freetype_lib.path("include"),
    };
}

const source_files: []const []const u8 = &.{
    "src/autofit/autofit.c",
    "src/base/ftbase.c",
    "src/base/ftbbox.c",
    "src/base/ftbdf.c",
    "src/base/ftbitmap.c",
    "src/base/ftcid.c",
    "src/base/ftfstype.c",
    "src/base/ftgasp.c",
    "src/base/ftglyph.c",
    "src/base/ftgxval.c",
    "src/base/ftinit.c",
    "src/base/ftmm.c",
    "src/base/ftotval.c",
    "src/base/ftpatent.c",
    "src/base/ftpfr.c",
    "src/base/ftstroke.c",
    "src/base/ftsynth.c",
    "src/base/fttype1.c",
    "src/base/ftwinfnt.c",
    "src/bdf/bdf.c",
    "src/bzip2/ftbzip2.c",
    "src/cache/ftcache.c",
    "src/cff/cff.c",
    "src/cid/type1cid.c",
    "src/gzip/ftgzip.c",
    "src/lzw/ftlzw.c",
    "src/pcf/pcf.c",
    "src/pfr/pfr.c",
    "src/psaux/psaux.c",
    "src/pshinter/pshinter.c",
    "src/psnames/psnames.c",
    "src/raster/raster.c",
    "src/sdf/sdf.c",
    "src/sfnt/sfnt.c",
    "src/smooth/smooth.c",
    "src/svg/svg.c",
    "src/truetype/truetype.c",
    "src/type1/type1.c",
    "src/type42/type42.c",
    "src/winfonts/winfnt.c",
    "src/hvf/hvf.c",
};
