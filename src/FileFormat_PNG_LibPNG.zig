//! Zig bindings for the libpng public interface.
//!
//! The raw translated header is available as `C` for escape-hatch use.  The
//! public surface follows the rest of Goolib: PascalCase types, snake_case
//! methods, enums/flags for C constants, slices for contiguous buffers, and
//! conversions between wrapper types and their C ABI counterparts.
//!
//! ### License: Zlib
//! ### Dependency Licenses:
//! - libpng: (libpng-2.0) https://github.com/glennrp/libpng/blob/libpng16/LICENSE
//! - zlib: (Zlib) https://github.com/madler/zlib/blob/develop/LICENSE

// zlib license
//
// Copyright (c) 2025-2026, Gabriel Lee Anderson <gla.ander@gmail.com>
//
// This software is provided 'as-is', without any express or implied
// warranty. In no event will the authors be held liable for any damages
// arising from the use of this software.
//
// Permission is granted to anyone to use this software for any purpose,
// including commercial applications, and to alter it and redistribute it
// freely, subject to the following restrictions:
//
// 1. The origin of this software must not be misrepresented; you must not
//    claim that you wrote the original software. If you use this software
//    in a product, an acknowledgment in the product documentation would be
//    appreciated but is not required.
// 2. Altered source versions must be plainly marked as such, and must not be
//    misrepresented as being the original software.
// 3. This notice may not be removed or altered from any source distribution.

const std = @import("std");
const build = @import("builtin");

/// std imports
const Allocator = std.mem.Allocator;
const math = std.math;

/// Goolib imports
const Root = @import("./_root.zig");
const CONFIG = Root.CONFIG;
const Cast = Root.Cast;
const Common = Root.CommonTypes;
const Test = Root.Testing;
const AllocatorModule = Root.Allocator;
const SimpleFlags = Root.Flags.SimpleFlags;

const dummy_alloc = AllocatorModule.Dummy.allocator_panic_free_noop;
const num_cast = Cast.num_cast;

comptime {
    if (build.is_test) {
        _ = @import("./FileFormat_PNG_LibPNG_Tests.zig");
    }
}

/// The libpng license:
///
/// libpng versions 1.0.7, July 1, 2000 through 1.6.57, March 31, 2025 are
/// Copyright (c) 2000-2002, 2004, 2006-2018 Glenn Randers-Pehrson, are
/// derived from libpng-1.0.6, and are distributed according to the same
/// disclaimer and license as libpng-1.0.6 with the following individuals
/// added to the list of Contributing Authors:
///
///    Simon-Pierre Cadieux
///    Eric S. Raymond
///    Mans Rullgard
///    Cosmin Truta
///    Gilles Vollant
///    James Yu
///    Mandar Sahastrabuddhe
///    Google Inc.
///    Vadim Barkov
///
/// and with the following additions to the disclaimer:
///
///    There is no warranty against interference with your enjoyment of the
///    library or against infringement.  There is no warranty that our
///    efforts or the library will fulfill any of your particular purposes
///    or needs.  This library is provided with all faults, and the entire
///    risk of satisfactory quality, performance, accuracy, and effort is
///    with the user.
///
/// Copyright (c) 2018-2025 Cosmin Truta
/// Copyright (c) 1998-2002, 2004, 2006-2018 Glenn Randers-Pehrson
/// Copyright (c) 1996-1997 Andreas Dilger
/// Copyright (c) 1995-1996 Guy Eric Schalnat, Group 42, Inc.
///
/// This code is released under the libpng license.  For conditions of
/// distribution and use, see the LICENSE file in the libpng distribution.
pub const C = @import("libpng_c");

const c_non_opaque_conversions = Cast.c_non_opaque_conversions;
const c_enum_conversions = Cast.c_enum_conversions;

fn c_opaque_conversions(comptime ZIG_TYPE: type, comptime C_TYPE: type) type {
    const Opaque = Cast.c_opaque_conversions(ZIG_TYPE, C_TYPE);
    return struct {
        pub const to_c = Opaque.to_c_ptr;
        pub const from_c = Opaque.from_c_ptr;
        pub const to_c_ptr = Opaque.to_c_ptr;
        pub const to_c_ptr_const = Opaque.to_c_ptr_const;
        pub const from_c_ptr = Opaque.from_c_ptr;
        pub const from_c_ptr_const = Opaque.from_c_ptr_const;
    };
}

// -----------------------------------------------------------------------------
// Primitive types
// -----------------------------------------------------------------------------
pub const Byte = u8;
pub const Int16 = c_short;
pub const UInt16 = c_ushort;
pub const Int32 = c_int;
pub const UInt32 = c_uint;
pub const Size = usize;
pub const AllocSize = usize;
pub const FixedPoint = c_int;
pub const VoidPtr = ?*anyopaque;
pub const ConstVoidPtr = ?*const anyopaque;

// -----------------------------------------------------------------------------
// Enums and flags
// -----------------------------------------------------------------------------

/// PNG color type.  Stored in the C API as a single byte.
pub const ColorType = enum(u8) {
    GRAY = C.PNG_COLOR_TYPE_GRAY,
    RGB = C.PNG_COLOR_TYPE_RGB,
    PALETTE = C.PNG_COLOR_TYPE_PALETTE,
    GRAY_ALPHA = C.PNG_COLOR_TYPE_GRAY_ALPHA,
    RGBA = C.PNG_COLOR_TYPE_RGBA,
    _,

    pub const GA = ColorType.GRAY_ALPHA;
    pub const GRAY_ALPHA_ALIAS = ColorType.GRAY_ALPHA;

    pub const to_c = c_enum_conversions(ColorType, C.png_byte).to_c;
    pub const from_c = c_enum_conversions(ColorType, C.png_byte).from_c;

    pub fn from_int(value: c_int) ColorType {
        return @fromBackingInt(@intCast(@as(u8, @intCast(value))));
    }

    pub fn to_int(self: ColorType) c_int {
        return @intCast(@backingInt(self));
    }

    pub fn has_alpha(self: ColorType) bool {
        return switch (self) {
            .GRAY_ALPHA, .RGBA => true,
            else => false,
        };
    }

    pub fn channel_count(self: ColorType) u8 {
        return switch (self) {
            .GRAY, .PALETTE => 1,
            .GRAY_ALPHA => 2,
            .RGB => 3,
            .RGBA => 4,
            _ => 0,
        };
    }
};

/// Bit depth per channel.
pub const BitDepth = enum(u8) {
    ONE = 1,
    TWO = 2,
    FOUR = 4,
    EIGHT = 8,
    SIXTEEN = 16,
    _,

    pub const to_c = c_enum_conversions(BitDepth, C.png_byte).to_c;
    pub const from_c = c_enum_conversions(BitDepth, C.png_byte).from_c;

    pub fn from_int(value: c_int) BitDepth {
        return @fromBackingInt(@intCast(@as(u8, @intCast(value))));
    }

    pub fn to_int(self: BitDepth) c_int {
        return @intCast(@backingInt(self));
    }
};

/// Interlace method.
pub const Interlace = enum(c_int) {
    NONE = C.PNG_INTERLACE_NONE,
    ADAM7 = C.PNG_INTERLACE_ADAM7,
    _,

    pub const to_c = c_enum_conversions(Interlace, c_int).to_c;
    pub const from_c = c_enum_conversions(Interlace, c_int).from_c;
};

/// Compression method.
pub const CompressionType = enum(c_int) {
    BASE = C.PNG_COMPRESSION_TYPE_BASE,
    _,

    pub const DEFAULT = CompressionType.BASE;

    pub const to_c = c_enum_conversions(CompressionType, c_int).to_c;
    pub const from_c = c_enum_conversions(CompressionType, c_int).from_c;
};

/// Filter method.
pub const FilterType = enum(c_int) {
    BASE = C.PNG_FILTER_TYPE_BASE,
    _,

    pub const DEFAULT = FilterType.BASE;

    pub const to_c = c_enum_conversions(FilterType, c_int).to_c;
    pub const from_c = c_enum_conversions(FilterType, c_int).from_c;
};

/// Filter selection passed to `Context.set_filter`.
pub const Filter = SimpleFlags(c_int, enum(c_int) {
    NONE = C.PNG_FILTER_NONE,
    SUB = C.PNG_FILTER_SUB,
    UP = C.PNG_FILTER_UP,
    AVG = C.PNG_FILTER_AVG,
    PAETH = C.PNG_FILTER_PAETH,
    _,
});

pub const FAST_FILTERS = Filter.from_enums(&.{ .NONE, .SUB, .UP });
pub const ALL_FILTERS = Filter.from_enums(&.{ .NONE, .SUB, .UP, .AVG, .PAETH });

/// CRC handling action.
pub const CrcAction = enum(c_int) {
    DEFAULT = C.PNG_CRC_DEFAULT,
    ERROR_QUIT = C.PNG_CRC_ERROR_QUIT,
    WARN_DISCARD = C.PNG_CRC_WARN_DISCARD,
    WARN_USE = C.PNG_CRC_WARN_USE,
    QUIET_USE = C.PNG_CRC_QUIET_USE,
    NO_CHANGE = C.PNG_CRC_NO_CHANGE,
    _,

    pub const to_c = c_enum_conversions(CrcAction, c_int).to_c;
    pub const from_c = c_enum_conversions(CrcAction, c_int).from_c;
};

/// Read/write transform flags used by `png_read_png` and `png_write_png`.
pub const Transform = SimpleFlags(c_int, enum(c_int) {
    IDENTITY = C.PNG_TRANSFORM_IDENTITY,
    STRIP_16 = C.PNG_TRANSFORM_STRIP_16,
    STRIP_ALPHA = C.PNG_TRANSFORM_STRIP_ALPHA,
    PACKING = C.PNG_TRANSFORM_PACKING,
    PACKSWAP = C.PNG_TRANSFORM_PACKSWAP,
    EXPAND = C.PNG_TRANSFORM_EXPAND,
    INVERT_MONO = C.PNG_TRANSFORM_INVERT_MONO,
    SHIFT = C.PNG_TRANSFORM_SHIFT,
    BGR = C.PNG_TRANSFORM_BGR,
    SWAP_ALPHA = C.PNG_TRANSFORM_SWAP_ALPHA,
    SWAP_ENDIAN = C.PNG_TRANSFORM_SWAP_ENDIAN,
    INVERT_ALPHA = C.PNG_TRANSFORM_INVERT_ALPHA,
    STRIP_FILLER = C.PNG_TRANSFORM_STRIP_FILLER,
    STRIP_FILLER_AFTER = C.PNG_TRANSFORM_STRIP_FILLER_AFTER,
    GRAY_TO_RGB = C.PNG_TRANSFORM_GRAY_TO_RGB,
    EXPAND_16 = C.PNG_TRANSFORM_EXPAND_16,
    SCALE_16 = C.PNG_TRANSFORM_SCALE_16,
    _,
});

/// Information flags reported by `png_get_valid`.
pub const InfoFlags = SimpleFlags(c_uint, enum(c_uint) {
    NONE = 0,
    gAMA = C.PNG_INFO_gAMA,
    sBIT = C.PNG_INFO_sBIT,
    cHRM = C.PNG_INFO_cHRM,
    PLTE = C.PNG_INFO_PLTE,
    tRNS = C.PNG_INFO_tRNS,
    bKGD = C.PNG_INFO_bKGD,
    hIST = C.PNG_INFO_hIST,
    pHYs = C.PNG_INFO_pHYs,
    oFFs = C.PNG_INFO_oFFs,
    tIME = C.PNG_INFO_tIME,
    pCAL = C.PNG_INFO_pCAL,
    sRGB = C.PNG_INFO_sRGB,
    iCCP = C.PNG_INFO_iCCP,
    sPLT = C.PNG_INFO_sPLT,
    sCAL = C.PNG_INFO_sCAL,
    IDAT = C.PNG_INFO_IDAT,
    eXIf = C.PNG_INFO_eXIf,
    cICP = C.PNG_INFO_cICP,
    cLLI = C.PNG_INFO_cLLI,
    mDCV = C.PNG_INFO_mDCV,
    acTL = C.PNG_INFO_acTL,
    fcTL = C.PNG_INFO_fcTL,
    fdAT = C.PNG_INFO_fdAT,
    _,
});

/// Text chunk compression mode.
pub const TextCompression = enum(c_int) {
    NONE = C.PNG_TEXT_COMPRESSION_NONE,
    zTXt = C.PNG_TEXT_COMPRESSION_zTXt,
    NONE_WR = C.PNG_TEXT_COMPRESSION_NONE_WR,
    zTXt_WR = C.PNG_TEXT_COMPRESSION_zTXt_WR,
    _,

    pub const to_c = c_enum_conversions(TextCompression, c_int).to_c;
    pub const from_c = c_enum_conversions(TextCompression, c_int).from_c;
};

/// Units used by the oFFs chunk.
pub const OffsetUnit = enum(c_int) {
    PIXEL = C.PNG_OFFSET_PIXEL,
    MICROMETER = C.PNG_OFFSET_MICROMETER,
    _,

    pub const to_c = c_enum_conversions(OffsetUnit, c_int).to_c;
    pub const from_c = c_enum_conversions(OffsetUnit, c_int).from_c;
};

/// Units used by the pHYs chunk.
pub const ResolutionUnit = enum(c_int) {
    UNKNOWN = C.PNG_RESOLUTION_UNKNOWN,
    METER = C.PNG_RESOLUTION_METER,
    _,

    pub const to_c = c_enum_conversions(ResolutionUnit, c_int).to_c;
    pub const from_c = c_enum_conversions(ResolutionUnit, c_int).from_c;
};

/// Gamma/background handling mode.
pub const BackgroundGamma = enum(c_int) {
    UNKNOWN = C.PNG_BACKGROUND_GAMMA_UNKNOWN,
    SCREEN = C.PNG_BACKGROUND_GAMMA_SCREEN,
    FILE = C.PNG_BACKGROUND_GAMMA_FILE,
    UNIQUE = C.PNG_BACKGROUND_GAMMA_UNIQUE,
    _,

    pub const to_c = c_enum_conversions(BackgroundGamma, c_int).to_c;
    pub const from_c = c_enum_conversions(BackgroundGamma, c_int).from_c;
};

/// Alpha mode used by `png_set_alpha_mode`.
pub const AlphaMode = enum(c_int) {
    PNG = C.PNG_ALPHA_PNG,
    STANDARD = C.PNG_ALPHA_STANDARD,
    OPTIMIZED = C.PNG_ALPHA_OPTIMIZED,
    BROKEN = C.PNG_ALPHA_BROKEN,
    _,

    pub const ASSOCIATED: AlphaMode = .STANDARD;
    pub const PREMULTIPLIED: AlphaMode = .STANDARD;

    pub const to_c = c_enum_conversions(AlphaMode, c_int).to_c;
    pub const from_c = c_enum_conversions(AlphaMode, c_int).from_c;
};

/// Simplified API output pixel format flags.
pub const ImageFormat = SimpleFlags(c_uint, enum(c_uint) {
    GRAY = C.PNG_FORMAT_GRAY,
    GA = C.PNG_FORMAT_GA,
    AG = C.PNG_FORMAT_AG,
    RGB = C.PNG_FORMAT_RGB,
    BGR = C.PNG_FORMAT_BGR,
    RGBA = C.PNG_FORMAT_RGBA,
    ARGB = C.PNG_FORMAT_ARGB,
    BGRA = C.PNG_FORMAT_BGRA,
    ABGR = C.PNG_FORMAT_ABGR,
    LINEAR_Y = C.PNG_FORMAT_LINEAR_Y,
    LINEAR_Y_ALPHA = C.PNG_FORMAT_LINEAR_Y_ALPHA,
    LINEAR_RGB = C.PNG_FORMAT_LINEAR_RGB,
    LINEAR_RGB_ALPHA = C.PNG_FORMAT_LINEAR_RGB_ALPHA,
    RGB_COLORMAP = C.PNG_FORMAT_RGB_COLORMAP,
    BGR_COLORMAP = C.PNG_FORMAT_BGR_COLORMAP,
    RGBA_COLORMAP = C.PNG_FORMAT_RGBA_COLORMAP,
    ARGB_COLORMAP = C.PNG_FORMAT_ARGB_COLORMAP,
    BGRA_COLORMAP = C.PNG_FORMAT_BGRA_COLORMAP,
    ABGR_COLORMAP = C.PNG_FORMAT_ABGR_COLORMAP,
    _,
});

/// Simplified API behavior flags.
pub const ImageFlags = SimpleFlags(c_uint, enum(c_uint) {
    NONE = 0,
    COLORSPACE_NOT_sRGB = C.PNG_IMAGE_FLAG_COLORSPACE_NOT_sRGB,
    FAST = C.PNG_IMAGE_FLAG_FAST,
    BIT16_sRGB = C.PNG_IMAGE_FLAG_16BIT_sRGB,
    _,
});

// -----------------------------------------------------------------------------
// Concrete types
// -----------------------------------------------------------------------------

pub const Color = extern struct {
    red: Byte = 0,
    green: Byte = 0,
    blue: Byte = 0,

    pub const to_c = c_non_opaque_conversions(Color, C.png_color).to_c;
    pub const from_c = c_non_opaque_conversions(Color, C.png_color).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Color, C.png_color).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Color, C.png_color).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Color, C.png_color).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Color, C.png_color).from_c_ptr_const;

    pub fn new(red: u8, green: u8, blue: u8) Color {
        return .{ .red = red, .green = green, .blue = blue };
    }
};

pub const Color16 = extern struct {
    index: Byte = 0,
    red: UInt16 = 0,
    green: UInt16 = 0,
    blue: UInt16 = 0,
    gray: UInt16 = 0,

    pub const to_c = c_non_opaque_conversions(Color16, C.png_color_16).to_c;
    pub const from_c = c_non_opaque_conversions(Color16, C.png_color_16).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Color16, C.png_color_16).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Color16, C.png_color_16).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Color16, C.png_color_16).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Color16, C.png_color_16).from_c_ptr_const;

    pub fn new(red: u16, green: u16, blue: u16) Color16 {
        return .{ .red = red, .green = green, .blue = blue };
    }
};

pub const Color8 = extern struct {
    red: Byte = 0,
    green: Byte = 0,
    blue: Byte = 0,
    gray: Byte = 0,
    alpha: Byte = 0,

    pub const to_c = c_non_opaque_conversions(Color8, C.png_color_8).to_c;
    pub const from_c = c_non_opaque_conversions(Color8, C.png_color_8).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Color8, C.png_color_8).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Color8, C.png_color_8).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Color8, C.png_color_8).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Color8, C.png_color_8).from_c_ptr_const;
};

pub const SpltEntry = extern struct {
    red: UInt16 = 0,
    green: UInt16 = 0,
    blue: UInt16 = 0,
    alpha: UInt16 = 0,
    frequency: UInt16 = 0,

    pub const to_c = c_non_opaque_conversions(SpltEntry, C.png_sPLT_entry).to_c;
    pub const from_c = c_non_opaque_conversions(SpltEntry, C.png_sPLT_entry).from_c;
};

pub const Splt = extern struct {
    name: ?[*:0]u8 = null,
    depth: Byte = 0,
    entries: ?[*]SpltEntry = null,
    entry_count: Int32 = 0,

    pub const to_c = c_non_opaque_conversions(Splt, C.png_sPLT_t).to_c;
    pub const from_c = c_non_opaque_conversions(Splt, C.png_sPLT_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Splt, C.png_sPLT_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Splt, C.png_sPLT_t).from_c_ptr;
};

pub const Text = extern struct {
    compression: Int32 = 0,
    key: ?[*:0]u8 = null,
    text: ?[*]u8 = null,
    text_length: Size = 0,
    itxt_length: Size = 0,
    lang: ?[*:0]u8 = null,
    lang_key: ?[*:0]u8 = null,

    pub const to_c = c_non_opaque_conversions(Text, C.png_text).to_c;
    pub const from_c = c_non_opaque_conversions(Text, C.png_text).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Text, C.png_text).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Text, C.png_text).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Text, C.png_text).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Text, C.png_text).from_c_ptr_const;
};

pub const Time = extern struct {
    year: UInt16 = 0,
    month: Byte = 0,
    day: Byte = 0,
    hour: Byte = 0,
    minute: Byte = 0,
    second: Byte = 0,

    pub const to_c = c_non_opaque_conversions(Time, C.png_time).to_c;
    pub const from_c = c_non_opaque_conversions(Time, C.png_time).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Time, C.png_time).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Time, C.png_time).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Time, C.png_time).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Time, C.png_time).from_c_ptr_const;

    pub fn from_tm(tm: *const C.struct_tm) Time {
        var value: C.png_time = std.mem.zeroes(C.png_time);
        C.png_convert_from_struct_tm(&value, tm);
        return Time.from_c(value);
    }

    pub fn from_time_t(value: C.time_t) Time {
        var time_value: C.png_time = std.mem.zeroes(C.png_time);
        C.png_convert_from_time_t(&time_value, value);
        return Time.from_c(time_value);
    }

    pub fn to_rfc1123_buffer(value: Time, buffer: []u8) bool {
        if (buffer.len < 30) return false;
        return C.png_convert_to_rfc1123_buffer(buffer.ptr, @ptrCast(&value)) != 0;
    }
};

pub const UnknownChunk = extern struct {
    name: [5]Byte = .{ 0, 0, 0, 0, 0 },
    data: ?[*]u8 = null,
    size: Size = 0,
    location: Byte = 0,

    pub const to_c = c_non_opaque_conversions(UnknownChunk, C.png_unknown_chunk).to_c;
    pub const from_c = c_non_opaque_conversions(UnknownChunk, C.png_unknown_chunk).from_c;
};

pub const RowInfo = extern struct {
    width: UInt32 = 0,
    row_bytes: Size = 0,
    color_type: ColorType = .GRAY,
    bit_depth: BitDepth = .EIGHT,
    channels: Byte = 0,
    pixel_depth: Byte = 0,

    pub const to_c = c_non_opaque_conversions(RowInfo, C.png_row_info).to_c;
    pub const from_c = c_non_opaque_conversions(RowInfo, C.png_row_info).from_c;
};

/// Header returned by `Info.get_IHDR`.
pub const Header = struct {
    width: UInt32,
    height: UInt32,
    bit_depth: BitDepth,
    color_type: ColorType,
    interlace: Interlace,
    compression: CompressionType,
    filter: FilterType,
};

/// CIE chromaticities in floating-point form.
pub const Chromaticities = struct {
    white_x: f64 = 0,
    white_y: f64 = 0,
    red_x: f64 = 0,
    red_y: f64 = 0,
    green_x: f64 = 0,
    green_y: f64 = 0,
    blue_x: f64 = 0,
    blue_y: f64 = 0,
};

/// CIE chromaticities in libpng's fixed-point form.
pub const ChromaticitiesFixed = struct {
    white_x: FixedPoint = 0,
    white_y: FixedPoint = 0,
    red_x: FixedPoint = 0,
    red_y: FixedPoint = 0,
    green_x: FixedPoint = 0,
    green_y: FixedPoint = 0,
    blue_x: FixedPoint = 0,
    blue_y: FixedPoint = 0,
};

/// CIE XYZ chromaticities.
pub const XyzChromaticities = struct {
    red_x: f64 = 0,
    red_y: f64 = 0,
    red_z: f64 = 0,
    green_x: f64 = 0,
    green_y: f64 = 0,
    green_z: f64 = 0,
    blue_x: f64 = 0,
    blue_y: f64 = 0,
    blue_z: f64 = 0,
};

/// CIE XYZ chromaticities in fixed-point form.
pub const XyzChromaticitiesFixed = struct {
    red_x: FixedPoint = 0,
    red_y: FixedPoint = 0,
    red_z: FixedPoint = 0,
    green_x: FixedPoint = 0,
    green_y: FixedPoint = 0,
    green_z: FixedPoint = 0,
    blue_x: FixedPoint = 0,
    blue_y: FixedPoint = 0,
    blue_z: FixedPoint = 0,
};

pub const ContentLightLevel = struct {
    maximum_content_light_level: f64 = 0,
    maximum_frame_average_light_level: f64 = 0,
};

pub const ContentLightLevelFixed = struct {
    maximum_content_light_level: UInt32 = 0,
    maximum_frame_average_light_level: UInt32 = 0,
};

pub const MasteringDisplay = struct {
    chromaticities: Chromaticities = .{},
    maximum_luminance: f64 = 0,
    minimum_luminance: f64 = 0,
};

pub const MasteringDisplayFixed = struct {
    chromaticities: ChromaticitiesFixed = .{},
    maximum_luminance: UInt32 = 0,
    minimum_luminance: UInt32 = 0,
};

pub const ColorPrimaries = struct {
    colour_primaries: Byte = 0,
    transfer_function: Byte = 0,
    matrix_coefficients: Byte = 0,
    video_full_range_flag: Byte = 0,
};

pub const Scale = struct {
    unit: c_int = 0,
    width: f64 = 0,
    height: f64 = 0,
};

pub const ScaleFixed = struct {
    unit: c_int = 0,
    width: FixedPoint = 0,
    height: FixedPoint = 0,
};

pub const ScaleString = struct {
    unit: c_int = 0,
    width: ?[*:0]const u8 = null,
    height: ?[*:0]const u8 = null,
};

pub const Transparency = struct {
    alpha: ?[]const Byte = null,
    color: ?Color16 = null,
};

pub const IccProfile = struct {
    name: ?[*:0]const u8 = null,
    compression: c_int = 0,
    profile: []const Byte = &.{},
};

pub const ExifData = struct {
    data: []const Byte = &.{},
};

pub const Calibration = struct {
    purpose: ?[*:0]const u8 = null,
    x0: Int32 = 0,
    x1: Int32 = 0,
    calibration_type: c_int = 0,
    units: ?[*:0]const u8 = null,
    params: ?[*]?[*:0]const u8 = null,
    param_count: c_int = 0,
};

// -----------------------------------------------------------------------------
// Callback types
// -----------------------------------------------------------------------------

pub const ErrorFn = ?*const fn (context: ?*Context, message: ?[*:0]const u8) callconv(.c) void;
pub const ReadFn = ?*const fn (context: ?*Context, data: ?[*]u8, length: Size) callconv(.c) void;
pub const WriteFn = ?*const fn (context: ?*Context, data: ?[*]const u8, length: Size) callconv(.c) void;
pub const FlushFn = ?*const fn (context: ?*Context) callconv(.c) void;
pub const ReadStatusFn = ?*const fn (context: ?*Context, row_number: UInt32, pass: c_int) callconv(.c) void;
pub const WriteStatusFn = ?*const fn (context: ?*Context, row_number: UInt32, pass: c_int) callconv(.c) void;
pub const UserTransformFn = ?*const fn (context: ?*Context, row_info: ?*RowInfo, data: ?[*]u8) callconv(.c) void;
pub const UserChunkFn = ?*const fn (context: ?*Context, chunk: ?*UnknownChunk) callconv(.c) c_int;
pub const MallocFn = ?*const fn (context: ?*Context, size: AllocSize) callconv(.c) VoidPtr;
pub const FreeFn = ?*const fn (context: ?*Context, pointer: VoidPtr) callconv(.c) void;
pub const ProgressiveInfoFn = ?*const fn (context: ?*Context, info: ?*Info) callconv(.c) void;
pub const ProgressiveRowFn = ?*const fn (context: ?*Context, data: ?[*]u8, row_number: UInt32, pass: c_int) callconv(.c) void;
pub const ProgressiveEndFn = ?*const fn (context: ?*Context, info: ?*Info) callconv(.c) void;

// -----------------------------------------------------------------------------
// Opaque handles
// -----------------------------------------------------------------------------

/// Opaque `png_struct` handle.
pub const Context = opaque {
    pub const to_c = c_opaque_conversions(Context, C.png_struct).to_c;
    pub const from_c = c_opaque_conversions(Context, C.png_struct).from_c;
    pub const to_c_ptr = c_opaque_conversions(Context, C.png_struct).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Context, C.png_struct).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Context, C.png_struct).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Context, C.png_struct).from_c_ptr_const;

    pub fn create_read(error_ptr: VoidPtr, error_fn: ErrorFn, warn_fn: ErrorFn) ?*Context {
        return @ptrCast(C.png_create_read_struct(C.PNG_LIBPNG_VER_STRING, error_ptr, @ptrCast(error_fn), @ptrCast(warn_fn)));
    }

    pub fn create_write(error_ptr: VoidPtr, error_fn: ErrorFn, warn_fn: ErrorFn) ?*Context {
        return @ptrCast(C.png_create_write_struct(C.PNG_LIBPNG_VER_STRING, error_ptr, @ptrCast(error_fn), @ptrCast(warn_fn)));
    }

    pub fn create_read_with(error_ptr: VoidPtr, error_fn: ErrorFn, warn_fn: ErrorFn, mem_ptr: VoidPtr, malloc_fn: MallocFn, free_fn: FreeFn) ?*Context {
        return @ptrCast(C.png_create_read_struct_2(C.PNG_LIBPNG_VER_STRING, error_ptr, @ptrCast(error_fn), @ptrCast(warn_fn), mem_ptr, @ptrCast(malloc_fn), @ptrCast(free_fn)));
    }

    pub fn create_write_with(error_ptr: VoidPtr, error_fn: ErrorFn, warn_fn: ErrorFn, mem_ptr: VoidPtr, malloc_fn: MallocFn, free_fn: FreeFn) ?*Context {
        return @ptrCast(C.png_create_write_struct_2(C.PNG_LIBPNG_VER_STRING, error_ptr, @ptrCast(error_fn), @ptrCast(warn_fn), mem_ptr, @ptrCast(malloc_fn), @ptrCast(free_fn)));
    }

    pub fn destroy_read(context_ptr: *?*Context, info_ptr: *?*Info, end_info_ptr: *?*Info) void {
        C.png_destroy_read_struct(@ptrCast(context_ptr), @ptrCast(info_ptr), @ptrCast(end_info_ptr));
    }

    pub fn destroy_write(context_ptr: *?*Context, info_ptr: *?*Info) void {
        C.png_destroy_write_struct(@ptrCast(context_ptr), @ptrCast(info_ptr));
    }

    pub fn create_info(self: *const Context) ?*Info {
        return @ptrCast(C.png_create_info_struct(@ptrCast(self)));
    }

    pub fn set_sig_bytes(self: *Context, num_bytes: c_int) void {
        C.png_set_sig_bytes(@ptrCast(self), num_bytes);
    }

    pub fn get_compression_buffer_size(self: *const Context) Size {
        return C.png_get_compression_buffer_size(@ptrCast(self));
    }

    pub fn set_compression_buffer_size(self: *Context, size: Size) void {
        C.png_set_compression_buffer_size(@ptrCast(self), size);
    }

    pub fn write_sig(self: *Context) void {
        C.png_write_sig(@ptrCast(self));
    }

    pub fn write_chunk(self: *Context, chunk_name: []const u8, data: []const u8) void {
        C.png_write_chunk(@ptrCast(self), chunk_name.ptr, if (data.len == 0) null else data.ptr, data.len);
    }

    pub fn write_info_before_PLTE(self: *Context, info: *const Info) void {
        C.png_write_info_before_PLTE(@ptrCast(self), @ptrCast(info));
    }

    pub fn write_info(self: *Context, info: *const Info) void {
        C.png_write_info(@ptrCast(self), @ptrCast(info));
    }

    pub fn read_info(self: *Context, info: *Info) void {
        C.png_read_info(@ptrCast(self), @ptrCast(info));
    }

    pub fn set_expand(self: *Context) void {
        C.png_set_expand(@ptrCast(self));
    }

    pub fn set_expand_gray_1_2_4_to_8(self: *Context) void {
        C.png_set_expand_gray_1_2_4_to_8(@ptrCast(self));
    }

    pub fn set_palette_to_rgb(self: *Context) void {
        C.png_set_palette_to_rgb(@ptrCast(self));
    }

    pub fn set_tRNS_to_alpha(self: *Context) void {
        C.png_set_tRNS_to_alpha(@ptrCast(self));
    }

    pub fn set_expand_16(self: *Context) void {
        C.png_set_expand_16(@ptrCast(self));
    }

    pub fn set_bgr(self: *Context) void {
        C.png_set_bgr(@ptrCast(self));
    }

    pub fn set_gray_to_rgb(self: *Context) void {
        C.png_set_gray_to_rgb(@ptrCast(self));
    }

    pub fn set_rgb_to_gray(self: *Context, error_action: c_int, red: f64, green: f64) void {
        C.png_set_rgb_to_gray(@ptrCast(self), error_action, red, green);
    }

    pub fn set_rgb_to_gray_fixed(self: *Context, error_action: c_int, red: FixedPoint, green: FixedPoint) void {
        C.png_set_rgb_to_gray_fixed(@ptrCast(self), error_action, red, green);
    }

    pub fn set_alpha_mode(self: *Context, mode: AlphaMode, output_gamma: f64) void {
        C.png_set_alpha_mode(@ptrCast(self), mode.to_c(), output_gamma);
    }

    pub fn set_strip_alpha(self: *Context) void {
        C.png_set_strip_alpha(@ptrCast(self));
    }

    pub fn set_swap_alpha(self: *Context) void {
        C.png_set_swap_alpha(@ptrCast(self));
    }

    pub fn set_invert_alpha(self: *Context) void {
        C.png_set_invert_alpha(@ptrCast(self));
    }

    pub fn set_filler(self: *Context, filler: UInt32, flags: c_int) void {
        C.png_set_filler(@ptrCast(self), filler, flags);
    }

    pub fn set_add_alpha(self: *Context, filler: UInt32, flags: c_int) void {
        C.png_set_add_alpha(@ptrCast(self), filler, flags);
    }

    pub fn set_swap(self: *Context) void {
        C.png_set_swap(@ptrCast(self));
    }

    pub fn set_packing(self: *Context) void {
        C.png_set_packing(@ptrCast(self));
    }

    pub fn set_packswap(self: *Context) void {
        C.png_set_packswap(@ptrCast(self));
    }

    pub fn set_shift(self: *Context, true_bits: *const Color8) void {
        C.png_set_shift(@ptrCast(self), @ptrCast(true_bits));
    }

    pub fn set_interlace_handling(self: *Context) c_int {
        return C.png_set_interlace_handling(@ptrCast(self));
    }

    pub fn set_invert_mono(self: *Context) void {
        C.png_set_invert_mono(@ptrCast(self));
    }

    pub fn set_background(self: *Context, background_color: *const Color16, background_gamma_code: BackgroundGamma, need_expand: bool, background_gamma: f64) void {
        C.png_set_background(@ptrCast(self), @ptrCast(background_color), background_gamma_code.to_c(), @intFromBool(need_expand), background_gamma);
    }

    pub fn set_background_fixed(self: *Context, background_color: *const Color16, background_gamma_code: BackgroundGamma, need_expand: bool, background_gamma: FixedPoint) void {
        C.png_set_background_fixed(@ptrCast(self), @ptrCast(background_color), background_gamma_code.to_c(), @intFromBool(need_expand), background_gamma);
    }

    pub fn set_scale_16(self: *Context) void {
        C.png_set_scale_16(@ptrCast(self));
    }

    pub fn set_strip_16(self: *Context) void {
        C.png_set_strip_16(@ptrCast(self));
    }

    pub fn set_quantize(self: *Context, palette: []Color, maximum_colors: c_int, histogram: ?[]const UInt16, full_quantize: bool) void {
        C.png_set_quantize(@ptrCast(self), @ptrCast(palette.ptr), @intCast(palette.len), maximum_colors, if (histogram) |values| values.ptr else null, @intFromBool(full_quantize));
    }

    pub fn set_gamma(self: *Context, screen_gamma: f64, override_file_gamma: f64) void {
        C.png_set_gamma(@ptrCast(self), screen_gamma, override_file_gamma);
    }

    pub fn set_gamma_fixed(self: *Context, screen_gamma: FixedPoint, override_file_gamma: FixedPoint) void {
        C.png_set_gamma_fixed(@ptrCast(self), screen_gamma, override_file_gamma);
    }

    pub fn set_flush(self: *Context, row_count: c_int) void {
        C.png_set_flush(@ptrCast(self), row_count);
    }

    pub fn write_flush(self: *Context) void {
        C.png_write_flush(@ptrCast(self));
    }

    pub fn start_read_image(self: *Context) void {
        C.png_start_read_image(@ptrCast(self));
    }

    pub fn read_update_info(self: *Context, info: *Info) void {
        C.png_read_update_info(@ptrCast(self), @ptrCast(info));
    }

    pub fn read_rows(self: *Context, rows: []?[*]u8, display_rows: ?[]?[*]u8, num_rows: UInt32) void {
        C.png_read_rows(@ptrCast(self), @ptrCast(rows.ptr), if (display_rows) |value| @ptrCast(value.ptr) else null, num_rows);
    }

    pub fn read_row(self: *Context, row: ?[*]u8, display_row: ?[*]u8) void {
        C.png_read_row(@ptrCast(self), row, display_row);
    }

    pub fn read_image(self: *Context, image: []?[*]u8) void {
        C.png_read_image(@ptrCast(self), @ptrCast(image.ptr));
    }

    pub fn write_row(self: *Context, row: [*]const u8) void {
        C.png_write_row(@ptrCast(self), row);
    }

    pub fn write_rows(self: *Context, rows: []const ?[*]u8, num_rows: UInt32) void {
        C.png_write_rows(@ptrCast(self), @ptrCast(@constCast(rows.ptr)), num_rows);
    }

    pub fn write_image(self: *Context, image: []const ?[*]u8) void {
        C.png_write_image(@ptrCast(self), @ptrCast(@constCast(image.ptr)));
    }

    pub fn write_end(self: *Context, info: ?*Info) void {
        C.png_write_end(@ptrCast(self), if (info) |value| @ptrCast(value) else null);
    }

    pub fn read_end(self: *Context, info: ?*Info) void {
        C.png_read_end(@ptrCast(self), if (info) |value| @ptrCast(value) else null);
    }

    pub fn set_crc_action(self: *Context, critical_action: CrcAction, ancillary_action: CrcAction) void {
        C.png_set_crc_action(@ptrCast(self), critical_action.to_c(), ancillary_action.to_c());
    }

    pub fn set_filter(self: *Context, method: c_int, filters: Filter) void {
        C.png_set_filter(@ptrCast(self), method, filters.raw);
    }

    pub fn set_filter_heuristics(self: *Context, heuristic_method: c_int, num_weights: c_int, filter_weights: ?[]const f64, filter_costs: ?[]const f64) void {
        C.png_set_filter_heuristics(@ptrCast(self), heuristic_method, num_weights, if (filter_weights) |values| values.ptr else null, if (filter_costs) |values| values.ptr else null);
    }

    pub fn set_compression_level(self: *Context, level: c_int) void {
        C.png_set_compression_level(@ptrCast(self), level);
    }

    pub fn set_compression_mem_level(self: *Context, mem_level: c_int) void {
        C.png_set_compression_mem_level(@ptrCast(self), mem_level);
    }

    pub fn set_compression_strategy(self: *Context, strategy: c_int) void {
        C.png_set_compression_strategy(@ptrCast(self), strategy);
    }

    pub fn set_compression_window_bits(self: *Context, window_bits: c_int) void {
        C.png_set_compression_window_bits(@ptrCast(self), window_bits);
    }

    pub fn set_compression_method(self: *Context, method: CompressionType) void {
        C.png_set_compression_method(@ptrCast(self), method.to_c());
    }

    pub fn set_text_compression_level(self: *Context, level: c_int) void {
        C.png_set_text_compression_level(@ptrCast(self), level);
    }

    pub fn set_text_compression_mem_level(self: *Context, mem_level: c_int) void {
        C.png_set_text_compression_mem_level(@ptrCast(self), mem_level);
    }

    pub fn set_text_compression_strategy(self: *Context, strategy: c_int) void {
        C.png_set_text_compression_strategy(@ptrCast(self), strategy);
    }

    pub fn set_text_compression_window_bits(self: *Context, window_bits: c_int) void {
        C.png_set_text_compression_window_bits(@ptrCast(self), window_bits);
    }

    pub fn set_text_compression_method(self: *Context, method: CompressionType) void {
        C.png_set_text_compression_method(@ptrCast(self), method.to_c());
    }

    pub fn init_io(self: *Context, file: ?*C.FILE) void {
        C.png_init_io(@ptrCast(self), file);
    }

    pub fn set_error_fn(self: *Context, error_ptr: VoidPtr, error_fn: ErrorFn, warning_fn: ErrorFn) void {
        C.png_set_error_fn(@ptrCast(self), error_ptr, @ptrCast(error_fn), @ptrCast(warning_fn));
    }

    pub fn get_error_ptr(self: *const Context) VoidPtr {
        return C.png_get_error_ptr(@ptrCast(self));
    }

    pub fn set_write_fn(self: *Context, io_ptr: VoidPtr, write_fn: WriteFn, flush_fn: FlushFn) void {
        C.png_set_write_fn(@ptrCast(self), io_ptr, @ptrCast(write_fn), @ptrCast(flush_fn));
    }

    pub fn set_read_fn(self: *Context, io_ptr: VoidPtr, read_fn: ReadFn) void {
        C.png_set_read_fn(@ptrCast(self), io_ptr, @ptrCast(read_fn));
    }

    pub fn get_io_ptr(self: *const Context) VoidPtr {
        return C.png_get_io_ptr(@ptrCast(self));
    }

    pub fn set_read_status_fn(self: *Context, read_row_fn: ReadStatusFn) void {
        C.png_set_read_status_fn(@ptrCast(self), @ptrCast(read_row_fn));
    }

    pub fn set_write_status_fn(self: *Context, write_row_fn: WriteStatusFn) void {
        C.png_set_write_status_fn(@ptrCast(self), @ptrCast(write_row_fn));
    }

    pub fn set_mem_fn(self: *Context, mem_ptr: VoidPtr, malloc_fn: MallocFn, free_fn: FreeFn) void {
        C.png_set_mem_fn(@ptrCast(self), mem_ptr, @ptrCast(malloc_fn), @ptrCast(free_fn));
    }

    pub fn get_mem_ptr(self: *const Context) VoidPtr {
        return C.png_get_mem_ptr(@ptrCast(self));
    }

    pub fn set_read_user_chunk_fn(self: *Context, user_chunk_ptr: VoidPtr, read_user_chunk_fn: UserChunkFn) void {
        C.png_set_read_user_chunk_fn(@ptrCast(self), user_chunk_ptr, @ptrCast(read_user_chunk_fn));
    }

    pub fn get_user_chunk_ptr(self: *const Context) VoidPtr {
        return C.png_get_user_chunk_ptr(@ptrCast(self));
    }

    pub fn set_read_user_transform_fn(self: *Context, transform_fn: UserTransformFn) void {
        C.png_set_read_user_transform_fn(@ptrCast(self), @ptrCast(transform_fn));
    }

    pub fn set_write_user_transform_fn(self: *Context, transform_fn: UserTransformFn) void {
        C.png_set_write_user_transform_fn(@ptrCast(self), @ptrCast(transform_fn));
    }

    pub fn get_current_row_number(self: *const Context) UInt32 {
        return C.png_get_current_row_number(@ptrCast(self));
    }

    pub fn get_current_pass_number(self: *const Context) Byte {
        return C.png_get_current_pass_number(@ptrCast(self));
    }

    pub fn set_benign_errors(self: *Context, allowed: bool) void {
        C.png_set_benign_errors(@ptrCast(self), @intFromBool(allowed));
    }

    pub fn read_png(self: *Context, info: *Info, transforms: Transform, params: VoidPtr) void {
        C.png_read_png(@ptrCast(self), @ptrCast(info), transforms.raw, params);
    }

    pub fn write_png(self: *Context, info: *Info, transforms: Transform, params: VoidPtr) void {
        C.png_write_png(@ptrCast(self), @ptrCast(info), transforms.raw, params);
    }

    pub fn get_copyright(self: *const Context) ?[*:0]const u8 {
        return @ptrCast(C.png_get_copyright(@ptrCast(self)));
    }

    pub fn get_header_version(self: *const Context) ?[*:0]const u8 {
        return @ptrCast(C.png_get_header_version(@ptrCast(self)));
    }

    pub fn get_libpng_version(self: *const Context) ?[*:0]const u8 {
        return @ptrCast(C.png_get_libpng_ver(@ptrCast(self)));
    }

    pub fn convert_to_rfc1123(self: *Context, time_value: *const Time) ?[*:0]const u8 {
        return @ptrCast(C.png_convert_to_rfc1123(@ptrCast(self), @ptrCast(time_value)));
    }

    pub fn set_user_limits(self: *Context, max_width: UInt32, max_height: UInt32) void {
        C.png_set_user_limits(@ptrCast(self), max_width, max_height);
    }

    pub fn set_chunk_cache_max(self: *Context, max_entries: UInt32) void {
        C.png_set_chunk_cache_max(@ptrCast(self), max_entries);
    }

    pub fn set_chunk_malloc_max(self: *Context, max_bytes: AllocSize) void {
        C.png_set_chunk_malloc_max(@ptrCast(self), max_bytes);
    }

    pub fn get_io_state(self: *const Context) UInt32 {
        return C.png_get_io_state(@ptrCast(self));
    }

    pub fn raise_error(self: *const Context, message: [*:0]const u8) noreturn {
        C.png_error(@ptrCast(self), message);
    }

    pub fn raise_chunk_error(self: *const Context, message: [*:0]const u8) noreturn {
        C.png_chunk_error(@ptrCast(self), message);
    }

    pub fn warning(self: *const Context, message: [*:0]const u8) void {
        C.png_warning(@ptrCast(self), message);
    }

    pub fn chunk_warning(self: *const Context, message: [*:0]const u8) void {
        C.png_chunk_warning(@ptrCast(self), message);
    }

    pub fn benign_error(self: *const Context, message: [*:0]const u8) void {
        C.png_benign_error(@ptrCast(self), message);
    }

    pub fn chunk_benign_error(self: *const Context, message: [*:0]const u8) void {
        C.png_chunk_benign_error(@ptrCast(self), message);
    }

    pub fn malloc(self: *const Context, size: AllocSize) VoidPtr {
        return C.png_malloc(@ptrCast(self), size);
    }

    pub fn calloc(self: *const Context, size: AllocSize) VoidPtr {
        return C.png_calloc(@ptrCast(self), size);
    }

    pub fn malloc_warn(self: *const Context, size: AllocSize) VoidPtr {
        return C.png_malloc_warn(@ptrCast(self), size);
    }

    pub fn malloc_default(self: *const Context, size: AllocSize) VoidPtr {
        return C.png_malloc_default(@ptrCast(self), size);
    }

    pub fn free(self: *const Context, pointer: VoidPtr) void {
        C.png_free(@ptrCast(self), pointer);
    }

    pub fn free_default(self: *const Context, pointer: VoidPtr) void {
        C.png_free_default(@ptrCast(self), pointer);
    }

    pub fn set_longjmp_fn(self: *Context, longjmp_fn: C.png_longjmp_ptr, jmp_buf_size: usize) ?*C.jmp_buf {
        return @ptrCast(C.png_set_longjmp_fn(@ptrCast(self), longjmp_fn, jmp_buf_size));
    }

    pub fn longjmp(self: *const Context, value: c_int) noreturn {
        C.png_longjmp(@ptrCast(self), value);
    }

    pub fn reset_zstream(self: *Context) c_int {
        return C.png_reset_zstream(@ptrCast(self));
    }

    pub fn get_header_ver(self: *const Context) ?[*:0]const u8 {
        return @ptrCast(C.png_get_header_ver(@ptrCast(self)));
    }

    pub fn permit_mng_features(self: *Context, features: UInt32) UInt32 {
        return C.png_permit_mng_features(@ptrCast(self), features);
    }

    pub fn get_chunk_cache_max(self: *const Context) UInt32 {
        return C.png_get_chunk_cache_max(@ptrCast(self));
    }

    pub fn get_chunk_malloc_max(self: *const Context) AllocSize {
        return C.png_get_chunk_malloc_max(@ptrCast(self));
    }

    pub fn get_user_width_max(self: *const Context) UInt32 {
        return C.png_get_user_width_max(@ptrCast(self));
    }

    pub fn get_user_height_max(self: *const Context) UInt32 {
        return C.png_get_user_height_max(@ptrCast(self));
    }

    pub fn get_io_chunk_type(self: *const Context) UInt32 {
        return C.png_get_io_chunk_type(@ptrCast(self));
    }

    pub fn get_rgb_to_gray_status(self: *const Context) Byte {
        return C.png_get_rgb_to_gray_status(@ptrCast(self));
    }

    pub fn set_check_for_invalid_index(self: *Context, allowed: bool) void {
        C.png_set_check_for_invalid_index(@ptrCast(self), @intFromBool(allowed));
    }

    pub fn set_alpha_mode_fixed(self: *Context, mode: AlphaMode, output_gamma: FixedPoint) void {
        C.png_set_alpha_mode_fixed(@ptrCast(self), mode.to_c(), output_gamma);
    }

    pub fn set_filter_heuristics_fixed(self: *Context, heuristic_method: c_int, filter_weights: ?[]const FixedPoint, filter_costs: ?[]const FixedPoint) void {
        const count: c_int = if (filter_weights) |weights| @intCast(weights.len) else if (filter_costs) |costs| @intCast(costs.len) else 0;
        C.png_set_filter_heuristics_fixed(@ptrCast(self), heuristic_method, count, if (filter_weights) |values| values.ptr else null, if (filter_costs) |values| values.ptr else null);
    }

    pub fn process_data(self: *Context, info: *Info, data: []u8) void {
        C.png_process_data(@ptrCast(self), @ptrCast(info), data.ptr, data.len);
    }

    pub fn process_data_pause(self: *Context, save: bool) usize {
        return C.png_process_data_pause(@ptrCast(self), @intFromBool(save));
    }

    pub fn process_data_skip(self: *Context) UInt32 {
        return C.png_process_data_skip(@ptrCast(self));
    }

    pub fn get_progressive_ptr(self: *const Context) VoidPtr {
        return C.png_get_progressive_ptr(@ptrCast(self));
    }

    pub fn set_progressive_read_fn(self: *Context, progressive_ptr: VoidPtr, info_fn: ProgressiveInfoFn, row_fn: ProgressiveRowFn, end_fn: ProgressiveEndFn) void {
        C.png_set_progressive_read_fn(@ptrCast(self), progressive_ptr, @ptrCast(info_fn), @ptrCast(row_fn), @ptrCast(end_fn));
    }

    pub fn progressive_combine_row(self: *const Context, old_row: [*]u8, new_row: [*]const u8) void {
        C.png_progressive_combine_row(@ptrCast(self), old_row, new_row);
    }

    pub fn set_user_transform_info(self: *Context, transform_ptr: VoidPtr, depth: c_int, channels: c_int) void {
        C.png_set_user_transform_info(@ptrCast(self), transform_ptr, depth, channels);
    }

    pub fn get_user_transform_ptr(self: *const Context) VoidPtr {
        return C.png_get_user_transform_ptr(@ptrCast(self));
    }

    pub fn set_keep_unknown_chunks(self: *Context, keep: c_int, chunk_list: ?[]const Byte, num_chunks: c_int) void {
        C.png_set_keep_unknown_chunks(@ptrCast(self), keep, if (chunk_list) |list| list.ptr else null, num_chunks);
    }

    pub fn handle_as_unknown(self: *const Context, chunk_name: *const [4]Byte) c_int {
        return C.png_handle_as_unknown(@ptrCast(self), chunk_name);
    }

    pub fn write_chunk_start(self: *Context, chunk_name: *const [4]Byte, length: UInt32) void {
        C.png_write_chunk_start(@ptrCast(self), chunk_name, length);
    }

    pub fn write_chunk_data(self: *Context, data: []const Byte) void {
        C.png_write_chunk_data(@ptrCast(self), if (data.len == 0) null else data.ptr, data.len);
    }

    pub fn write_chunk_end(self: *Context) void {
        C.png_write_chunk_end(@ptrCast(self));
    }
};

/// Opaque `png_info` handle.  Memory is owned by libpng once attached to a
/// `Context`; `destroy` releases it.
pub const Info = opaque {
    pub const to_c = c_opaque_conversions(Info, C.png_info).to_c;
    pub const from_c = c_opaque_conversions(Info, C.png_info).from_c;
    pub const to_c_ptr = c_opaque_conversions(Info, C.png_info).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Info, C.png_info).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Info, C.png_info).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Info, C.png_info).from_c_ptr_const;

    pub fn create(context: *const Context) ?*Info {
        return @ptrCast(C.png_create_info_struct(@ptrCast(context)));
    }

    pub fn destroy(context: *const Context, info_ptr: *?*Info) void {
        C.png_destroy_info_struct(@ptrCast(context), @ptrCast(info_ptr));
    }

    pub fn get_IHDR(self: *const Info, context: *const Context) Header {
        var width: UInt32 = 0;
        var height: UInt32 = 0;
        var bit_depth: c_int = 0;
        var color_type: c_int = 0;
        var interlace: c_int = 0;
        var compression: c_int = 0;
        var filter: c_int = 0;
        _ = C.png_get_IHDR(@ptrCast(context), @ptrCast(self), &width, &height, &bit_depth, &color_type, &interlace, &compression, &filter);
        return .{
            .width = width,
            .height = height,
            .bit_depth = BitDepth.from_int(bit_depth),
            .color_type = ColorType.from_int(color_type),
            .interlace = Interlace.from_c(interlace),
            .compression = CompressionType.from_c(compression),
            .filter = FilterType.from_c(filter),
        };
    }

    pub fn set_IHDR(self: *Info, context: *const Context, width: UInt32, height: UInt32, bit_depth: BitDepth, color_type: ColorType, interlace: Interlace, compression: CompressionType, filter: FilterType) void {
        C.png_set_IHDR(@ptrCast(context), @ptrCast(self), width, height, bit_depth.to_int(), color_type.to_int(), interlace.to_c(), compression.to_c(), filter.to_c());
    }

    pub fn get_image_width(self: *const Info, context: *const Context) UInt32 {
        return C.png_get_image_width(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_image_height(self: *const Info, context: *const Context) UInt32 {
        return C.png_get_image_height(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_bit_depth(self: *const Info, context: *const Context) BitDepth {
        return BitDepth.from_c(C.png_get_bit_depth(@ptrCast(context), @ptrCast(self)));
    }

    pub fn get_color_type(self: *const Info, context: *const Context) ColorType {
        return ColorType.from_c(C.png_get_color_type(@ptrCast(context), @ptrCast(self)));
    }

    pub fn get_filter_type(self: *const Info, context: *const Context) FilterType {
        return FilterType.from_c(C.png_get_filter_type(@ptrCast(context), @ptrCast(self)));
    }

    pub fn get_interlace_type(self: *const Info, context: *const Context) Interlace {
        return Interlace.from_c(C.png_get_interlace_type(@ptrCast(context), @ptrCast(self)));
    }

    pub fn get_compression_type(self: *const Info, context: *const Context) CompressionType {
        return CompressionType.from_c(C.png_get_compression_type(@ptrCast(context), @ptrCast(self)));
    }

    pub fn get_channels(self: *const Info, context: *const Context) Byte {
        return C.png_get_channels(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_row_bytes(self: *const Info, context: *const Context) Size {
        return C.png_get_rowbytes(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_rows(self: *const Info, context: *const Context) []?[*]u8 {
        const height: usize = @intCast(self.get_image_height(context));
        const rows = C.png_get_rows(@ptrCast(context), @ptrCast(self));
        return if (rows == null) &.{} else @as([*]?[*]u8, @ptrCast(rows))[0..height];
    }

    pub fn set_rows(self: *Info, context: *const Context, rows: []?[*]u8) void {
        C.png_set_rows(@ptrCast(context), @ptrCast(self), @ptrCast(rows.ptr));
    }

    pub fn get_valid(self: *const Info, context: *const Context, flag: InfoFlags) InfoFlags {
        return .{ .raw = C.png_get_valid(@ptrCast(context), @ptrCast(self), flag.raw) };
    }

    pub fn get_pixels_per_meter(self: *const Info, context: *const Context) UInt32 {
        return C.png_get_pixels_per_meter(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_pixel_aspect_ratio(self: *const Info, context: *const Context) f32 {
        return C.png_get_pixel_aspect_ratio(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_signature(self: *const Info, context: *const Context) ?[]const u8 {
        const signature = C.png_get_signature(@ptrCast(context), @ptrCast(self));
        return if (signature == null) null else signature[0..8];
    }

    pub fn get_bKGD(self: *Info, context: *const Context) ?Color16 {
        var background: ?*C.png_color_16 = null;
        const result = C.png_get_bKGD(@ptrCast(context), @ptrCast(self), &background);
        if (result == 0 or background == null) return null;
        return Color16.from_c(background.?.*);
    }

    pub fn set_bKGD(self: *Info, context: *const Context, background: *const Color16) void {
        C.png_set_bKGD(@ptrCast(context), @ptrCast(self), @ptrCast(background));
    }

    pub fn get_gAMA(self: *const Info, context: *const Context) ?f64 {
        var gamma: f64 = 0;
        if (C.png_get_gAMA(@ptrCast(context), @ptrCast(self), &gamma) == 0) return null;
        return gamma;
    }

    pub fn set_gAMA(self: *Info, context: *const Context, file_gamma: f64) void {
        C.png_set_gAMA(@ptrCast(context), @ptrCast(self), file_gamma);
    }

    pub fn get_sRGB(self: *const Info, context: *const Context) ?c_int {
        var intent: c_int = 0;
        if (C.png_get_sRGB(@ptrCast(context), @ptrCast(self), &intent) == 0) return null;
        return intent;
    }

    pub fn set_sRGB(self: *Info, context: *const Context, intent: c_int) void {
        C.png_set_sRGB(@ptrCast(context), @ptrCast(self), intent);
    }

    pub fn get_oFFs(self: *Info, context: *const Context) ?struct { x: Int32, y: Int32, unit: OffsetUnit } {
        var x: Int32 = 0;
        var y: Int32 = 0;
        var unit: c_int = 0;
        if (C.png_get_oFFs(@ptrCast(context), @ptrCast(self), &x, &y, &unit) == 0) return null;
        return .{ .x = x, .y = y, .unit = OffsetUnit.from_c(unit) };
    }

    pub fn set_oFFs(self: *Info, context: *const Context, x: Int32, y: Int32, unit: OffsetUnit) void {
        C.png_set_oFFs(@ptrCast(context), @ptrCast(self), x, y, unit.to_c());
    }

    pub fn get_pHYs(self: *Info, context: *const Context) ?struct { x: UInt32, y: UInt32, unit: ResolutionUnit } {
        var x: UInt32 = 0;
        var y: UInt32 = 0;
        var unit: c_int = 0;
        if (C.png_get_pHYs(@ptrCast(context), @ptrCast(self), &x, &y, &unit) == 0) return null;
        return .{ .x = x, .y = y, .unit = ResolutionUnit.from_c(unit) };
    }

    pub fn set_pHYs(self: *Info, context: *const Context, x: UInt32, y: UInt32, unit: ResolutionUnit) void {
        C.png_set_pHYs(@ptrCast(context), @ptrCast(self), x, y, unit.to_c());
    }

    pub fn get_PLTE(self: *Info, context: *const Context) []Color {
        var palette: ?[*]C.png_color = null;
        var count: c_int = 0;
        if (C.png_get_PLTE(@ptrCast(context), @ptrCast(self), &palette, &count) == 0 or palette == null) return &.{};
        return @as([*]Color, @ptrCast(palette.?))[0..@intCast(count)];
    }

    pub fn set_PLTE(self: *Info, context: *const Context, palette: []const Color) void {
        C.png_set_PLTE(@ptrCast(@constCast(context)), @ptrCast(self), @ptrCast(palette.ptr), @intCast(palette.len));
    }

    pub fn get_text(self: *Info, context: *const Context) []Text {
        var text_pointer: ?[*]C.png_text = null;
        var count: c_int = 0;
        const result = C.png_get_text(@ptrCast(context), @ptrCast(self), &text_pointer, &count);
        if (result == 0 or text_pointer == null) return &.{};
        return @as([*]Text, @ptrCast(text_pointer.?))[0..@intCast(count)];
    }

    pub fn set_text(self: *Info, context: *const Context, text: []const Text) void {
        C.png_set_text(@ptrCast(context), @ptrCast(self), @ptrCast(text.ptr), @intCast(text.len));
    }

    pub fn get_tIME(self: *Info, context: *const Context) ?Time {
        var mod_time: C.png_time = std.mem.zeroes(C.png_time);
        var mod_time_ptr: C.png_timep = &mod_time;
        if (C.png_get_tIME(@ptrCast(context), @ptrCast(self), &mod_time_ptr) == 0) return null;
        return Time.from_c(mod_time);
    }

    pub fn set_tIME(self: *Info, context: *const Context, mod_time: *const Time) void {
        C.png_set_tIME(@ptrCast(context), @ptrCast(self), @ptrCast(mod_time));
    }

    pub fn get_cHRM(self: *const Info, context: *const Context) ?Chromaticities {
        var value = Chromaticities{};
        if (C.png_get_cHRM(@ptrCast(context), @ptrCast(self), &value.white_x, &value.white_y, &value.red_x, &value.red_y, &value.green_x, &value.green_y, &value.blue_x, &value.blue_y) == 0) return null;
        return value;
    }

    pub fn get_cHRM_fixed(self: *const Info, context: *const Context) ?ChromaticitiesFixed {
        var value = ChromaticitiesFixed{};
        if (C.png_get_cHRM_fixed(@ptrCast(context), @ptrCast(self), &value.white_x, &value.white_y, &value.red_x, &value.red_y, &value.green_x, &value.green_y, &value.blue_x, &value.blue_y) == 0) return null;
        return value;
    }

    pub fn get_cHRM_XYZ(self: *const Info, context: *const Context) ?XyzChromaticities {
        var value = XyzChromaticities{};
        if (C.png_get_cHRM_XYZ(@ptrCast(context), @ptrCast(self), &value.red_x, &value.red_y, &value.red_z, &value.green_x, &value.green_y, &value.green_z, &value.blue_x, &value.blue_y, &value.blue_z) == 0) return null;
        return value;
    }

    pub fn get_cHRM_XYZ_fixed(self: *const Info, context: *const Context) ?XyzChromaticitiesFixed {
        var value = XyzChromaticitiesFixed{};
        if (C.png_get_cHRM_XYZ_fixed(@ptrCast(context), @ptrCast(self), &value.red_x, &value.red_y, &value.red_z, &value.green_x, &value.green_y, &value.green_z, &value.blue_x, &value.blue_y, &value.blue_z) == 0) return null;
        return value;
    }

    pub fn set_cHRM(self: *Info, context: *const Context, value: Chromaticities) void {
        C.png_set_cHRM(@ptrCast(context), @ptrCast(self), value.white_x, value.white_y, value.red_x, value.red_y, value.green_x, value.green_y, value.blue_x, value.blue_y);
    }

    pub fn set_cHRM_fixed(self: *Info, context: *const Context, value: ChromaticitiesFixed) void {
        C.png_set_cHRM_fixed(@ptrCast(context), @ptrCast(self), value.white_x, value.white_y, value.red_x, value.red_y, value.green_x, value.green_y, value.blue_x, value.blue_y);
    }

    pub fn set_cHRM_XYZ(self: *Info, context: *const Context, value: XyzChromaticities) void {
        C.png_set_cHRM_XYZ(@ptrCast(context), @ptrCast(self), value.red_x, value.red_y, value.red_z, value.green_x, value.green_y, value.green_z, value.blue_x, value.blue_y, value.blue_z);
    }

    pub fn set_cHRM_XYZ_fixed(self: *Info, context: *const Context, value: XyzChromaticitiesFixed) void {
        C.png_set_cHRM_XYZ_fixed(@ptrCast(context), @ptrCast(self), value.red_x, value.red_y, value.red_z, value.green_x, value.green_y, value.green_z, value.blue_x, value.blue_y, value.blue_z);
    }

    pub fn get_cICP(self: *const Info, context: *const Context) ?ColorPrimaries {
        var value = ColorPrimaries{};
        if (C.png_get_cICP(@ptrCast(context), @ptrCast(self), &value.colour_primaries, &value.transfer_function, &value.matrix_coefficients, &value.video_full_range_flag) == 0) return null;
        return value;
    }

    pub fn set_cICP(self: *Info, context: *const Context, value: ColorPrimaries) void {
        C.png_set_cICP(@ptrCast(context), @ptrCast(self), value.colour_primaries, value.transfer_function, value.matrix_coefficients, value.video_full_range_flag);
    }

    pub fn get_cLLI(self: *const Info, context: *const Context) ?ContentLightLevel {
        var value = ContentLightLevel{};
        if (C.png_get_cLLI(@ptrCast(context), @ptrCast(self), &value.maximum_content_light_level, &value.maximum_frame_average_light_level) == 0) return null;
        return value;
    }

    pub fn get_cLLI_fixed(self: *const Info, context: *const Context) ?ContentLightLevelFixed {
        var value = ContentLightLevelFixed{};
        if (C.png_get_cLLI_fixed(@ptrCast(context), @ptrCast(self), &value.maximum_content_light_level, &value.maximum_frame_average_light_level) == 0) return null;
        return value;
    }

    pub fn set_cLLI(self: *Info, context: *const Context, value: ContentLightLevel) void {
        C.png_set_cLLI(@ptrCast(context), @ptrCast(self), value.maximum_content_light_level, value.maximum_frame_average_light_level);
    }

    pub fn set_cLLI_fixed(self: *Info, context: *const Context, value: ContentLightLevelFixed) void {
        C.png_set_cLLI_fixed(@ptrCast(context), @ptrCast(self), value.maximum_content_light_level, value.maximum_frame_average_light_level);
    }

    pub fn get_eXIf(self: *Info, context: *const Context) ?[*]const Byte {
        var exif: ?[*]C.png_byte = null;
        if (C.png_get_eXIf(@ptrCast(context), @ptrCast(self), &exif) == 0 or exif == null) return null;
        return exif.?;
    }

    pub fn get_eXIf_1(self: *Info, context: *const Context) ExifData {
        var length: UInt32 = 0;
        var exif: ?[*]C.png_byte = null;
        if (C.png_get_eXIf_1(@ptrCast(context), @ptrCast(self), &length, &exif) == 0 or exif == null) return .{};
        return .{ .data = exif.?[0..@intCast(length)] };
    }

    pub fn set_eXIf(self: *Info, context: *const Context, data: []const Byte) void {
        C.png_set_eXIf_1(@ptrCast(context), @ptrCast(self), @intCast(data.len), if (data.len == 0) null else @constCast(data.ptr));
    }

    /// Legacy setter that relies on the libpng-managed EXIF length.  Prefer
    /// `set_eXIf` when the length is known.
    pub fn set_eXIf_legacy(self: *Info, context: *const Context, data: [*]const Byte) void {
        C.png_set_eXIf(@ptrCast(context), @ptrCast(self), @constCast(data));
    }

    pub fn get_gAMA_fixed(self: *const Info, context: *const Context) ?FixedPoint {
        var value: FixedPoint = 0;
        if (C.png_get_gAMA_fixed(@ptrCast(context), @ptrCast(self), &value) == 0) return null;
        return value;
    }

    pub fn set_gAMA_fixed(self: *Info, context: *const Context, value: FixedPoint) void {
        C.png_set_gAMA_fixed(@ptrCast(context), @ptrCast(self), value);
    }

    pub fn get_hIST(self: *Info, context: *const Context) []const UInt16 {
        const palette_length = self.get_PLTE(context).len;
        if (palette_length == 0) return &.{};
        var histogram: ?[*]C.png_uint_16 = null;
        if (C.png_get_hIST(@ptrCast(context), @ptrCast(self), &histogram) == 0 or histogram == null) return &.{};
        return histogram.?[0..palette_length];
    }

    pub fn set_hIST(self: *Info, context: *const Context, histogram: []const UInt16) void {
        C.png_set_hIST(@ptrCast(context), @ptrCast(self), if (histogram.len == 0) null else histogram.ptr);
    }

    pub fn get_iCCP(self: *Info, context: *const Context) ?IccProfile {
        var name: C.png_charp = null;
        var compression: c_int = 0;
        var profile: C.png_bytep = null;
        var profile_length: UInt32 = 0;
        if (C.png_get_iCCP(@ptrCast(context), @ptrCast(self), &name, &compression, &profile, &profile_length) == 0) return null;
        return .{
            .name = @ptrCast(name),
            .compression = compression,
            .profile = if (profile == null) &.{} else profile[0..@intCast(profile_length)],
        };
    }

    pub fn set_iCCP(self: *Info, context: *const Context, name: [:0]const u8, compression: c_int, profile: []const Byte) void {
        C.png_set_iCCP(@ptrCast(context), @ptrCast(self), name.ptr, compression, if (profile.len == 0) null else profile.ptr, @intCast(profile.len));
    }

    pub fn get_mDCV(self: *const Info, context: *const Context) ?MasteringDisplay {
        var value = MasteringDisplay{};
        if (C.png_get_mDCV(@ptrCast(context), @ptrCast(self), &value.chromaticities.white_x, &value.chromaticities.white_y, &value.chromaticities.red_x, &value.chromaticities.red_y, &value.chromaticities.green_x, &value.chromaticities.green_y, &value.chromaticities.blue_x, &value.chromaticities.blue_y, &value.maximum_luminance, &value.minimum_luminance) == 0) return null;
        return value;
    }

    pub fn get_mDCV_fixed(self: *const Info, context: *const Context) ?MasteringDisplayFixed {
        var value = MasteringDisplayFixed{};
        if (C.png_get_mDCV_fixed(@ptrCast(context), @ptrCast(self), &value.chromaticities.white_x, &value.chromaticities.white_y, &value.chromaticities.red_x, &value.chromaticities.red_y, &value.chromaticities.green_x, &value.chromaticities.green_y, &value.chromaticities.blue_x, &value.chromaticities.blue_y, &value.maximum_luminance, &value.minimum_luminance) == 0) return null;
        return value;
    }

    pub fn set_mDCV(self: *Info, context: *const Context, value: MasteringDisplay) void {
        C.png_set_mDCV(@ptrCast(context), @ptrCast(self), value.chromaticities.white_x, value.chromaticities.white_y, value.chromaticities.red_x, value.chromaticities.red_y, value.chromaticities.green_x, value.chromaticities.green_y, value.chromaticities.blue_x, value.chromaticities.blue_y, value.maximum_luminance, value.minimum_luminance);
    }

    pub fn set_mDCV_fixed(self: *Info, context: *const Context, value: MasteringDisplayFixed) void {
        C.png_set_mDCV_fixed(@ptrCast(context), @ptrCast(self), value.chromaticities.white_x, value.chromaticities.white_y, value.chromaticities.red_x, value.chromaticities.red_y, value.chromaticities.green_x, value.chromaticities.green_y, value.chromaticities.blue_x, value.chromaticities.blue_y, value.maximum_luminance, value.minimum_luminance);
    }

    pub fn get_pCAL(self: *Info, context: *const Context) ?Calibration {
        var value = Calibration{};
        var purpose: C.png_charp = null;
        var units: C.png_charp = null;
        var params: C.png_charpp = null;
        if (C.png_get_pCAL(@ptrCast(context), @ptrCast(self), &purpose, &value.x0, &value.x1, &value.calibration_type, &value.param_count, &units, &params) == 0) return null;
        value.purpose = @ptrCast(purpose);
        value.units = @ptrCast(units);
        value.params = @ptrCast(params);
        return value;
    }

    pub fn set_pCAL(self: *Info, context: *const Context, value: Calibration) void {
        C.png_set_pCAL(@ptrCast(context), @ptrCast(self), value.purpose, value.x0, value.x1, value.calibration_type, value.param_count, value.units, @ptrCast(value.params));
    }

    pub fn get_pHYs_dpi(self: *Info, context: *const Context) ?struct { x: UInt32, y: UInt32, unit: ResolutionUnit } {
        var x: UInt32 = 0;
        var y: UInt32 = 0;
        var unit: c_int = 0;
        if (C.png_get_pHYs_dpi(@ptrCast(context), @ptrCast(self), &x, &y, &unit) == 0) return null;
        return .{ .x = x, .y = y, .unit = ResolutionUnit.from_c(unit) };
    }

    pub fn get_palette_max(self: *const Info, context: *const Context) c_int {
        return C.png_get_palette_max(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_pixel_aspect_ratio_fixed(self: *const Info, context: *const Context) FixedPoint {
        return C.png_get_pixel_aspect_ratio_fixed(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_pixels_per_inch(self: *const Info, context: *const Context) UInt32 {
        return C.png_get_pixels_per_inch(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_x_pixels_per_inch(self: *const Info, context: *const Context) UInt32 {
        return C.png_get_x_pixels_per_inch(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_y_pixels_per_inch(self: *const Info, context: *const Context) UInt32 {
        return C.png_get_y_pixels_per_inch(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_x_pixels_per_meter(self: *const Info, context: *const Context) UInt32 {
        return C.png_get_x_pixels_per_meter(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_y_pixels_per_meter(self: *const Info, context: *const Context) UInt32 {
        return C.png_get_y_pixels_per_meter(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_x_offset_inches(self: *const Info, context: *const Context) f32 {
        return C.png_get_x_offset_inches(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_x_offset_inches_fixed(self: *const Info, context: *const Context) FixedPoint {
        return C.png_get_x_offset_inches_fixed(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_y_offset_inches(self: *const Info, context: *const Context) f32 {
        return C.png_get_y_offset_inches(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_y_offset_inches_fixed(self: *const Info, context: *const Context) FixedPoint {
        return C.png_get_y_offset_inches_fixed(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_x_offset_microns(self: *const Info, context: *const Context) Int32 {
        return C.png_get_x_offset_microns(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_y_offset_microns(self: *const Info, context: *const Context) Int32 {
        return C.png_get_y_offset_microns(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_x_offset_pixels(self: *const Info, context: *const Context) Int32 {
        return C.png_get_x_offset_pixels(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_y_offset_pixels(self: *const Info, context: *const Context) Int32 {
        return C.png_get_y_offset_pixels(@ptrCast(context), @ptrCast(self));
    }

    pub fn get_sBIT(self: *Info, context: *const Context) ?Color8 {
        var value: C.png_color_8 = std.mem.zeroes(C.png_color_8);
        var value_ptr: C.png_color_8p = &value;
        if (C.png_get_sBIT(@ptrCast(context), @ptrCast(self), &value_ptr) == 0) return null;
        return Color8.from_c(value);
    }

    pub fn set_sBIT(self: *Info, context: *const Context, value: *const Color8) void {
        C.png_set_sBIT(@ptrCast(context), @ptrCast(self), @ptrCast(value));
    }

    pub fn get_sCAL(self: *Info, context: *const Context) ?Scale {
        var value = Scale{};
        if (C.png_get_sCAL(@ptrCast(context), @ptrCast(self), &value.unit, &value.width, &value.height) == 0) return null;
        return value;
    }

    pub fn get_sCAL_fixed(self: *Info, context: *const Context) ?ScaleFixed {
        var value = ScaleFixed{};
        if (C.png_get_sCAL_fixed(@ptrCast(context), @ptrCast(self), &value.unit, &value.width, &value.height) == 0) return null;
        return value;
    }

    pub fn get_sCAL_s(self: *Info, context: *const Context) ?ScaleString {
        var value = ScaleString{};
        var width: C.png_charp = null;
        var height: C.png_charp = null;
        if (C.png_get_sCAL_s(@ptrCast(context), @ptrCast(self), &value.unit, &width, &height) == 0) return null;
        value.width = @ptrCast(width);
        value.height = @ptrCast(height);
        return value;
    }

    pub fn set_sCAL(self: *Info, context: *const Context, unit: c_int, width: f64, height: f64) void {
        C.png_set_sCAL(@ptrCast(context), @ptrCast(self), unit, width, height);
    }

    pub fn set_sCAL_fixed(self: *Info, context: *const Context, unit: c_int, width: FixedPoint, height: FixedPoint) void {
        C.png_set_sCAL_fixed(@ptrCast(context), @ptrCast(self), unit, width, height);
    }

    pub fn set_sCAL_s(self: *Info, context: *const Context, unit: c_int, width: [:0]const u8, height: [:0]const u8) void {
        C.png_set_sCAL_s(@ptrCast(context), @ptrCast(self), unit, width.ptr, height.ptr);
    }

    pub fn get_sPLT(self: *Info, context: *const Context) []Splt {
        var entries: ?[*]C.png_sPLT_t = null;
        const count = C.png_get_sPLT(@ptrCast(context), @ptrCast(self), &entries);
        if (count <= 0 or entries == null) return &.{};
        return @as([*]Splt, @ptrCast(entries.?))[0..@intCast(count)];
    }

    pub fn set_sPLT(self: *Info, context: *const Context, entries: []const Splt) void {
        C.png_set_sPLT(@ptrCast(context), @ptrCast(self), @ptrCast(entries.ptr), @intCast(entries.len));
    }

    pub fn set_sRGB_gAMA_and_cHRM(self: *Info, context: *const Context, intent: c_int) void {
        C.png_set_sRGB_gAMA_and_cHRM(@ptrCast(context), @ptrCast(self), intent);
    }

    pub fn get_tRNS(self: *Info, context: *const Context) Transparency {
        var alpha: ?[*]C.png_byte = null;
        var count: c_int = 0;
        var color: ?*C.png_color_16 = null;
        if (C.png_get_tRNS(@ptrCast(context), @ptrCast(self), &alpha, &count, &color) == 0) return .{};
        return .{
            .alpha = if (alpha == null) null else alpha.?[0..@intCast(count)],
            .color = if (color == null) null else Color16.from_c(color.?.*),
        };
    }

    pub fn set_tRNS(self: *Info, context: *const Context, alpha: []const Byte, color: ?*const Color16) void {
        C.png_set_tRNS(@ptrCast(@constCast(context)), @ptrCast(self), if (alpha.len == 0) null else alpha.ptr, @intCast(alpha.len), if (color) |value| @ptrCast(value) else null);
    }

    pub fn get_unknown_chunks(self: *Info, context: *const Context) []UnknownChunk {
        var entries: ?[*]C.png_unknown_chunk = null;
        const count = C.png_get_unknown_chunks(@ptrCast(context), @ptrCast(self), &entries);
        if (count <= 0 or entries == null) return &.{};
        return @as([*]UnknownChunk, @ptrCast(entries.?))[0..@intCast(count)];
    }

    pub fn set_unknown_chunks(self: *Info, context: *const Context, chunks: []const UnknownChunk) void {
        C.png_set_unknown_chunks(@ptrCast(context), @ptrCast(self), @ptrCast(chunks.ptr), @intCast(chunks.len));
    }

    pub fn set_unknown_chunk_location(self: *Info, context: *const Context, chunk_index: c_int, location: c_int) void {
        C.png_set_unknown_chunk_location(@ptrCast(context), @ptrCast(self), chunk_index, location);
    }

    pub fn free_data(self: *Info, context: *const Context, free_me: UInt32, num: c_int) void {
        C.png_free_data(@ptrCast(context), @ptrCast(self), free_me, num);
    }

    pub fn data_freer(self: *Info, context: *const Context, freer: c_int, mask: UInt32) void {
        C.png_data_freer(@ptrCast(context), @ptrCast(self), freer, mask);
    }

    pub fn set_invalid(self: *Info, context: *const Context, mask: c_int) void {
        C.png_set_invalid(@ptrCast(context), @ptrCast(self), mask);
    }

    pub fn init_legacy(info_ptr: *?*Info, info_size: usize) void {
        C.png_info_init_3(@ptrCast(info_ptr), info_size);
    }
};

// -----------------------------------------------------------------------------
// Simplified memory image API
// -----------------------------------------------------------------------------

/// Wrapper around `png_image`, the simplified in-memory libpng interface.
///
/// The image owns the `Context` needed while reading/writing.  Call `deinit`
/// after a successful read/write to release libpng's internal allocations.
pub const Image = extern struct {
    handle: ?*anyopaque = null,
    version: UInt32 = C.PNG_IMAGE_VERSION,
    width: UInt32 = 0,
    height: UInt32 = 0,
    format: ImageFormat.ENUM = .RGBA,
    flags: ImageFlags.ENUM = .NONE,
    colormap_entries: UInt32 = 0,
    warning_or_error: UInt32 = 0,
    message: [64]u8 = std.mem.zeroes([64]u8),

    pub const to_c = c_non_opaque_conversions(Image, C.png_image).to_c;
    pub const from_c = c_non_opaque_conversions(Image, C.png_image).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Image, C.png_image).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Image, C.png_image).from_c_ptr;

    pub fn init(format: ImageFormat.ENUM) Image {
        return .{ .format = format };
    }

    pub fn deinit(image: *Image) void {
        C.png_image_free(@ptrCast(image));
    }

    pub fn begin_read_from_memory(image: *Image, data: []const u8) bool {
        return C.png_image_begin_read_from_memory(@ptrCast(image), data.ptr, data.len) != 0;
    }

    pub fn begin_read_from_file(image: *Image, path: [:0]const u8) bool {
        return C.png_image_begin_read_from_file(@ptrCast(image), path.ptr) != 0;
    }

    pub fn begin_read_from_stdio(image: *Image, file: ?*C.FILE) bool {
        return C.png_image_begin_read_from_stdio(@ptrCast(image), file) != 0;
    }

    pub fn finish_read(image: *Image, background: ?*const Color, buffer: []u8, row_stride: c_int, colormap: ?*anyopaque) bool {
        return C.png_image_finish_read(@ptrCast(image), if (background) |value| @ptrCast(value) else null, buffer.ptr, row_stride, colormap) != 0;
    }

    pub fn write_to_memory(image: *Image, buffer: []u8, convert_to_8_bit: bool, pixels: []const u8, row_stride: c_int, colormap: ?*const anyopaque) ?usize {
        var size: C.png_alloc_size_t = buffer.len;
        const result = C.png_image_write_to_memory(@ptrCast(image), buffer.ptr, &size, @intFromBool(convert_to_8_bit), pixels.ptr, row_stride, if (colormap) |value| @ptrCast(value) else null);
        if (result == 0) return null;
        return @intCast(size);
    }

    pub fn write_to_file(image: *Image, path: [:0]const u8, convert_to_8_bit: bool, pixels: []const u8, row_stride: c_int, colormap: ?*const anyopaque) bool {
        return C.png_image_write_to_file(@ptrCast(image), path.ptr, @intFromBool(convert_to_8_bit), pixels.ptr, row_stride, if (colormap) |value| @ptrCast(value) else null) != 0;
    }

    pub fn write_to_stdio(image: *Image, file: ?*C.FILE, convert_to_8_bit: bool, pixels: []const u8, row_stride: c_int, colormap: ?*const anyopaque) bool {
        return C.png_image_write_to_stdio(@ptrCast(image), file, @intFromBool(convert_to_8_bit), pixels.ptr, row_stride, if (colormap) |value| @ptrCast(value) else null) != 0;
    }

    pub fn error_message(image: *const Image) []const u8 {
        return std.mem.sliceTo(&image.message, 0);
    }

    pub fn error_code(image: *const Image) UInt32 {
        return image.warning_or_error;
    }
};

// -----------------------------------------------------------------------------
// Module-level functions
// -----------------------------------------------------------------------------

pub fn version_number() UInt32 {
    return C.png_access_version_number();
}

pub fn version_string() []const u8 {
    return std.mem.span(@as([*:0]const u8, @ptrCast(C.PNG_LIBPNG_VER_STRING)));
}

pub fn check_signature(data: []const u8) bool {
    if (data.len < 8) return false;
    return C.png_sig_cmp(data.ptr, 0, 8) == 0;
}

pub fn get_uint_32(bytes: *const [4]u8) UInt32 {
    return C.png_get_uint_32(bytes);
}

pub fn get_uint_16(bytes: *const [2]u8) UInt16 {
    return C.png_get_uint_16(bytes);
}

pub fn get_int_32(bytes: *const [4]u8) Int32 {
    return C.png_get_int_32(bytes);
}

pub fn save_uint_32(bytes: *[4]u8, value: UInt32) void {
    C.png_save_uint_32(bytes, value);
}

pub fn save_uint_16(bytes: *[2]u8, value: UInt16) void {
    C.png_save_uint_16(bytes, value);
}

pub fn save_int_32(bytes: *[4]u8, value: Int32) void {
    C.png_save_int_32(bytes, value);
}

pub fn get_uint_31(context: *const Context, bytes: *const [4]u8) UInt32 {
    return C.png_get_uint_31(@ptrCast(context), bytes);
}

pub fn build_grayscale_palette(bit_depth: c_int, palette: []Color) void {
    C.png_build_grayscale_palette(bit_depth, @ptrCast(palette.ptr));
}

pub fn set_option(context: *Context, option: c_int, enabled: bool) c_int {
    return C.png_set_option(@ptrCast(context), option, @intFromBool(enabled));
}

pub const LIBPNG_VERSION_STRING = C.PNG_LIBPNG_VER_STRING;
pub const LIBPNG_VERSION_NUMBER: UInt32 = C.PNG_LIBPNG_VER;

test "LibPNG -> exported declarations are present" {
    std.testing.refAllDecls(@This());
    inline for (.{ Context, Info, Image, Time }) |T| {
        std.testing.refAllDecls(T);
    }
    inline for (.{ ColorType, BitDepth, Interlace, CompressionType, FilterType, CrcAction, TextCompression, OffsetUnit, ResolutionUnit, BackgroundGamma, AlphaMode }) |E| {
        inline for (@typeInfo(E).@"enum".field_names) |field_name| {
            _ = @backingInt(@field(E, field_name));
        }
    }
    inline for (.{ Filter, Transform, InfoFlags, ImageFormat, ImageFlags }) |F| {
        inline for (@typeInfo(F.ENUM).@"enum".field_names) |field_name| {
            _ = @backingInt(@field(F.ENUM, field_name));
        }
    }
}

pub const PngStruct = Context;
pub const PngInfo = Info;
pub const PngImage = Image;
pub const Struct = Context;
pub const ImageInfo = Info;
