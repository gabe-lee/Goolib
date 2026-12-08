const std = @import("std");
const builtin = @import("builtin");
const BreakoutApp = @import("./build/Breakout.zig");
const BreakoutAdvancedApp = @import("./build/BreakoutAdvanced.zig");
const BreakoutAdvancedShaders = @import("./build/BreakoutAdvancedShaders.zig");
const LayoutApp = @import("./build/Layout.zig");
const SDL3 = @import("./build/SDL3.zig");
const Box2D = @import("./build/Box2D.zig");
const EziCode = @import("./build/EziCode.zig");
const FreeType = @import("./build/FreeType.zig");
const HarfBuzz = @import("./build/HarfBuzz.zig");
const LibPNG = @import("./build/LibPNG.zig");
const ZLib = @import("./build/ZLib.zig");
const FuzzTests = @import("./build/FuzzTests.zig");
const BenchTests = @import("./build/BenchTests.zig");
const Tests = @import("./build/Tests.zig");
const Check = @import("./build/Check.zig");
const FORCE_USE_LLVM: bool = false;

pub const Options = struct {
    TARGET: std.Build.ResolvedTarget,
    OPTIMIZE: std.lang.OptimizeMode,
    USE_LLVM: bool,
    LINK_TIME_OPTIMIZE: std.zig.LtoMode,
    PREFERRED_LINKAGE: std.lang.LinkMode,
    STRIP_DEBUG: bool,
    POS_INDEPENDANT_CODE: bool,
    // SDL options
    INCLUDE_SDL: bool,
    SDL_EMSCRIPTEN_PTHREADS: bool,
    SDL_INSTALL_BUILD_CONFIG_H: bool,
    SDL_USER_HANDLES_MAIN: bool,
    SDL_USER_PROVIDES_CALLBACKS: bool,
    SDL_GFX_CONTROLLER_MAX_STORAGE_REGISTERS: u32,
    // Box2D options
    INCLUDE_BOX2D: bool,
    BOX2D_DISABLE_SIMD: bool,
    BOX2D_COMPILE_C_UNIT_TESTS: bool,
    BOX2D_COMPILE_ZIG_UNIT_TESTS: bool,
    // ezi-code options
    INCLUDE_EZI_CODE: bool,
    // FreeType options
    INCLUDE_FREETYPE: bool,
    FREETYPE_ENABLE_PNG_GLYPHS_VIA_LIBPNG: bool,
    // HarfBuzz options
    INCLUDE_HARFBUZZ: bool,
    // libpng options
    INCLUDE_LIBPNG: bool,
    // zlib options
    INCLUDE_ZLIB: bool,
};

pub const OptionsInLib = struct {
    USE_LLVM: bool,
    // SDL options
    INCLUDE_SDL: bool,
    SDL_EMSCRIPTEN_PTHREADS: bool,
    SDL_INSTALL_BUILD_CONFIG_H: bool,
    SDL_USER_HANDLES_MAIN: bool,
    SDL_USER_PROVIDES_CALLBACKS: bool,
    SDL_GFX_CONTROLLER_MAX_STORAGE_REGISTERS: u32,
    // Box2D options
    INCLUDE_BOX2D: bool,
    BOX2D_DISABLE_SIMD: bool,
    BOX2D_COMPILE_C_UNIT_TESTS: bool,
    BOX2D_COMPILE_ZIG_UNIT_TESTS: bool,
    // ezi-code options
    INCLUDE_EZI_CODE: bool,
    // FreeType options
    INCLUDE_FREETYPE: bool,
    FREETYPE_ENABLE_PNG_GLYPHS_VIA_LIBPNG: bool,
    // HarfBuzz options
    INCLUDE_HARFBUZZ: bool,
    // libpng options
    INCLUDE_LIBPNG: bool,
    // zlib options
    INCLUDE_ZLIB: bool,
};

pub fn build(b: *std.Build) !void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // OPTIONS
    const opts = Options{
        .TARGET = target,
        .OPTIMIZE = optimize,
        .USE_LLVM = FORCE_USE_LLVM or b.option(bool, "use-llvm", "use the LLVM compiler instead of the native x86-64 compiler (default: .debug = false, .Release___ = true)") orelse if (optimize == .debug) false else true,
        .PREFERRED_LINKAGE = b.option(std.lang.LinkMode, "preferred-linkage", "Prefer building statically or dynamically linked libraries (default: static)") orelse .static,
        .STRIP_DEBUG = b.option(bool, "strip-debug", "Strip debug symbols (default: varies)") orelse (optimize != .debug),
        .POS_INDEPENDANT_CODE = b.option(bool, "pos-independant-code", "Produce position-independent code (default: varies)") orelse true,
        .LINK_TIME_OPTIMIZE = b.option(std.zig.LtoMode, "link-time-optimize", "Perform link time optimization (default: varies)") orelse if (optimize == .debug) std.zig.LtoMode.none else std.zig.LtoMode.full,
        .INCLUDE_SDL = b.option(bool, "include-sdl", "include the SDL3 module (default: false)") orelse false,
        .SDL_EMSCRIPTEN_PTHREADS = b.option(bool, "sdl-emscripten-pthreads", "Build with pthreads support when targeting Emscripten (default: false)") orelse false,
        .SDL_INSTALL_BUILD_CONFIG_H = b.option(bool, "sdl-install-build-config-h", "Additionally install 'SDL_build_config.h' when installing SDL (default: false)") orelse false,
        .SDL_USER_HANDLES_MAIN = b.option(bool, "sdl-user-handles-main", "define `SDL_MAIN_HANDLED` when importing SDL (default: true)") orelse true,
        .SDL_USER_PROVIDES_CALLBACKS = b.option(bool, "sdl-user-provides-callbacks", "define `SDL_MAIN_USE_CALLBACKS` when importing SDL (default: false)") orelse false,
        .SDL_GFX_CONTROLLER_MAX_STORAGE_REGISTERS = b.option(u32, "sdl-gfx-controller-max-storage-registers", "max number of storage registers that can exist in one shader (default: 64)\n\t(# sampled textures + # storage textures + # storage buffers)") orelse 64,
        .INCLUDE_BOX2D = b.option(bool, "include-box2d", "include the Box2D module (default: false)") orelse false,
        .BOX2D_DISABLE_SIMD = b.option(bool, "box2d-disable-simd", "disable Box2D SIMD math for compatibility (default: false)") orelse false,
        .BOX2D_COMPILE_C_UNIT_TESTS = b.option(bool, "box2d-c-unit-tests", "compile Box2D C unit tests (default: false)") orelse false,
        .BOX2D_COMPILE_ZIG_UNIT_TESTS = b.option(bool, "box2d-zig-unit-tests", "compile Box2D Zig unit tests (default: false)") orelse false,
        .INCLUDE_EZI_CODE = b.option(bool, "include-ezi-code", "include the ezi-code module (default: false)") orelse false,
        .INCLUDE_FREETYPE = b.option(bool, "include-freetype", "include the FreeType module (default: false)") orelse false,
        .FREETYPE_ENABLE_PNG_GLYPHS_VIA_LIBPNG = b.option(bool, "freetype-enable-png-glyphs", "enable FreeType PNG encoded font glyphs by building libpng (default: false)") orelse false,
        .INCLUDE_HARFBUZZ = b.option(bool, "include-harfbuzz", "include the HarfBuzz module (default: false)") orelse false,
        .INCLUDE_LIBPNG = b.option(bool, "include-libpng", "include the libpng module (default: false)") orelse false,
        .INCLUDE_ZLIB = b.option(bool, "include-zlib", "include the zlib module (default: false)") orelse false,
    };

    // FreeType needs libpng when PNG-encoded glyph support is requested.
    const include_libpng = opts.INCLUDE_LIBPNG or opts.FREETYPE_ENABLE_PNG_GLYPHS_VIA_LIBPNG;
    // FreeType and libpng both link against the same zlib build.
    const include_zlib = opts.INCLUDE_ZLIB or include_libpng or opts.INCLUDE_FREETYPE;

    const opts_in_lib = OptionsInLib{
        .USE_LLVM = opts.USE_LLVM,
        // SDL options
        .INCLUDE_SDL = opts.INCLUDE_SDL,
        .SDL_EMSCRIPTEN_PTHREADS = opts.SDL_EMSCRIPTEN_PTHREADS,
        .SDL_GFX_CONTROLLER_MAX_STORAGE_REGISTERS = opts.SDL_GFX_CONTROLLER_MAX_STORAGE_REGISTERS,
        .SDL_INSTALL_BUILD_CONFIG_H = opts.SDL_INSTALL_BUILD_CONFIG_H,
        .SDL_USER_HANDLES_MAIN = opts.SDL_USER_HANDLES_MAIN,
        .SDL_USER_PROVIDES_CALLBACKS = opts.SDL_USER_PROVIDES_CALLBACKS,
        // Box2D options
        .INCLUDE_BOX2D = opts.INCLUDE_BOX2D,
        .BOX2D_DISABLE_SIMD = opts.BOX2D_DISABLE_SIMD,
        .BOX2D_COMPILE_C_UNIT_TESTS = opts.BOX2D_COMPILE_C_UNIT_TESTS,
        .BOX2D_COMPILE_ZIG_UNIT_TESTS = opts.BOX2D_COMPILE_C_UNIT_TESTS,
        // ezi-code options
        .INCLUDE_EZI_CODE = opts.INCLUDE_EZI_CODE,
        // FreeType options
        .INCLUDE_FREETYPE = opts.INCLUDE_FREETYPE,
        .FREETYPE_ENABLE_PNG_GLYPHS_VIA_LIBPNG = opts.FREETYPE_ENABLE_PNG_GLYPHS_VIA_LIBPNG,
        // HarfBuzz options
        .INCLUDE_HARFBUZZ = opts.INCLUDE_HARFBUZZ,
        // libpng options
        .INCLUDE_LIBPNG = include_libpng,
        // zlib options
        .INCLUDE_ZLIB = include_zlib,
    };

    const code_options = b.addOptions();
    code_options.addOption(OptionsInLib, "OPTS", opts_in_lib);

    const LIBC = opts.INCLUDE_SDL or opts.INCLUDE_BOX2D or opts.INCLUDE_FREETYPE or opts.INCLUDE_HARFBUZZ or include_zlib;

    //MAIN LIBRARY
    const goolib = b.addModule("Goolib", .{
        .root_source_file = b.path("src/_root.zig"),
        .target = target,
        .optimize = optimize,
        .pic = opts.POS_INDEPENDANT_CODE,
        .strip = opts.STRIP_DEBUG,
        .link_libc = LIBC,
    });

    goolib.addImport("config", code_options.createModule());

    //OPTIONAL DEPENDANCIES
    try SDL3.sub_build(b, goolib, opts);
    try Box2D.sub_build(b, goolib, opts);
    try EziCode.sub_build(b, goolib, opts);
    const zlib = try ZLib.sub_build(b, goolib, opts);
    const libpng = try LibPNG.sub_build(b, goolib, opts, zlib);
    const freetype = try FreeType.sub_build(b, goolib, opts, zlib, libpng);
    try HarfBuzz.sub_build(b, goolib, opts, freetype);

    //SAMPLE APPS
    BreakoutApp.sub_build(b, goolib, opts);
    BreakoutAdvancedApp.sub_build(b, goolib, opts);
    BreakoutAdvancedShaders.sub_build(b, goolib, opts);
    LayoutApp.sub_build(b, goolib, opts);

    //TESTING PROGRAMS
    Tests.sub_build(b, goolib, opts);
    BenchTests.sub_build(b, goolib, opts);
    FuzzTests.sub_build(b, goolib, opts);
    Check.sub_build(b, goolib, opts);
}
