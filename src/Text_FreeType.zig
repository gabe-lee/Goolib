//! Zig bindings for the FreeType public interface.
//! ### License: Zlib
//! ### Dependency Licenses:
//! - FreeType: (FTL / GPLv2) https://gitlab.freedesktop.org/freetype/freetype/-/blob/master/docs/FTL.TXT

// THE FOLLOWING LICENSE APPLIES TO _THIS_ SOURCE FILE ONLY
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
const Io = std.Io;
const math = std.math;
const DEBUG = std.debug.print;

/// Goolib imports
const Root = @import("./_root.zig");
const CONFIG = Root.CONFIG;
const Cast = Root.Cast;
const Type = Root.Types;
const Math = Root.Math;
const Assert = Root.Assert;
const Utils = Root.Utils;
const Common = Root.CommonTypes;
const Test = Root.Testing;
const AllocatorModule = Root.Allocator;
const ListSlice = Root.ListSlice;

const dummy_alloc = AllocatorModule.Dummy.allocator_panic_free_noop;
const assert_with_reason = Assert.assert_with_reason;
const assert_with_reason_debug_only = Assert.assert_with_reason_debug_only;
const assert_unreachable = Assert.assert_unreachable;
const assert_unreachable_err = Assert.assert_unreachable_err;
const num_cast = Cast.num_cast;

const DEBUG_VAL = Utils.DebugPrint.debug_val;
const AABB = Root.AABB2.define_aabb2_type;

///                     The FreeType Project LICENSE
///                     ----------------------------
///
///                             2006-Jan-27
///
///                     Copyright 1996-2002, 2006 by
///           David Turner, Robert Wilhelm, and Werner Lemberg
///
///
///
/// Introduction
/// ============
///
///   The FreeType  Project is distributed in  several archive packages;
///   some of them may contain, in addition to the FreeType font engine,
///   various tools and  contributions which rely on, or  relate to, the
///   FreeType Project.
///
///   This  license applies  to all  files found  in such  packages, and
///   which do not  fall under their own explicit  license.  The license
///   affects  thus  the  FreeType   font  engine,  the  test  programs,
///   documentation and makefiles, at the very least.
///
///   This  license   was  inspired  by  the  BSD,   Artistic,  and  IJG
///   (Independent JPEG  Group) licenses, which  all encourage inclusion
///   and  use of  free  software in  commercial  and freeware  products
///   alike.  As a consequence, its main points are that:
///
///     o We don't promise that this software works. However, we will be
///       interested in any kind of bug reports. (`as is' distribution)
///
///     o You can  use this software for whatever you  want, in parts or
///       full form, without having to pay us. (`royalty-free' usage)
///
///     o You may not pretend that  you wrote this software.  If you use
///       it, or  only parts of it,  in a program,  you must acknowledge
///       somewhere  in  your  documentation  that  you  have  used  the
///       FreeType code. (`credits')
///
///   We  specifically  permit  and  encourage  the  inclusion  of  this
///   software, with  or without modifications,  in commercial products.
///   We  disclaim  all warranties  covering  The  FreeType Project  and
///   assume no liability related to The FreeType Project.
///
///
///   Finally,  many  people  asked  us  for  a  preferred  form  for  a
///   credit/disclaimer to use in compliance with this license.  We thus
///   encourage you to use the following text:
///
///    """
///     Portions of this software are copyright © <year> The FreeType
///     Project (https://freetype.org).  All rights reserved.
///    """
///
///   Please replace <year> with the value from the FreeType version you
///   actually use.
///
///
/// Legal Terms
/// ===========
///
/// 0. Definitions
/// --------------
///
///   Throughout this license,  the terms `package', `FreeType Project',
///   and  `FreeType  archive' refer  to  the  set  of files  originally
///   distributed  by the  authors  (David Turner,  Robert Wilhelm,  and
///   Werner Lemberg) as the `FreeType Project', be they named as alpha,
///   beta or final release.
///
///   `You' refers to  the licensee, or person using  the project, where
///   `using' is a generic term including compiling the project's source
///   code as  well as linking it  to form a  `program' or `executable'.
///   This  program is  referred to  as  `a program  using the  FreeType
///   engine'.
///
///   This  license applies  to all  files distributed  in  the original
///   FreeType  Project,   including  all  source   code,  binaries  and
///   documentation,  unless  otherwise  stated   in  the  file  in  its
///   original, unmodified form as  distributed in the original archive.
///   If you are  unsure whether or not a particular  file is covered by
///   this license, you must contact us to verify this.
///
///   The FreeType  Project is copyright (C) 1996-2000  by David Turner,
///   Robert Wilhelm, and Werner Lemberg.  All rights reserved except as
///   specified below.
///
/// 1. No Warranty
/// --------------
///
///   THE FREETYPE PROJECT  IS PROVIDED `AS IS' WITHOUT  WARRANTY OF ANY
///   KIND, EITHER  EXPRESS OR IMPLIED,  INCLUDING, BUT NOT  LIMITED TO,
///   WARRANTIES  OF  MERCHANTABILITY   AND  FITNESS  FOR  A  PARTICULAR
///   PURPOSE.  IN NO EVENT WILL ANY OF THE AUTHORS OR COPYRIGHT HOLDERS
///   BE LIABLE  FOR ANY DAMAGES CAUSED  BY THE USE OR  THE INABILITY TO
///   USE, OF THE FREETYPE PROJECT.
///
/// 2. Redistribution
/// -----------------
///
///   This  license  grants  a  worldwide, royalty-free,  perpetual  and
///   irrevocable right  and license to use,  execute, perform, compile,
///   display,  copy,   create  derivative  works   of,  distribute  and
///   sublicense the  FreeType Project (in  both source and  object code
///   forms)  and  derivative works  thereof  for  any  purpose; and  to
///   authorize others  to exercise  some or all  of the  rights granted
///   herein, subject to the following conditions:
///
///     o Redistribution of  source code  must retain this  license file
///       (`FTL.TXT') unaltered; any  additions, deletions or changes to
///       the original  files must be clearly  indicated in accompanying
///       documentation.   The  copyright   notices  of  the  unaltered,
///       original  files must  be  preserved in  all  copies of  source
///       files.
///
///     o Redistribution in binary form must provide a  disclaimer  that
///       states  that  the software is based in part of the work of the
///       FreeType Team,  in  the  distribution  documentation.  We also
///       encourage you to put an URL to the FreeType web page  in  your
///       documentation, though this isn't mandatory.
///
///   These conditions  apply to any  software derived from or  based on
///   the FreeType Project,  not just the unmodified files.   If you use
///   our work, you  must acknowledge us.  However, no  fee need be paid
///   to us.
///
/// 3. Advertising
/// --------------
///
///   Neither the  FreeType authors and  contributors nor you  shall use
///   the name of the  other for commercial, advertising, or promotional
///   purposes without specific prior written permission.
///
///   We suggest,  but do not require, that  you use one or  more of the
///   following phrases to refer  to this software in your documentation
///   or advertising  materials: `FreeType Project',  `FreeType Engine',
///   `FreeType library', or `FreeType Distribution'.
///
///   As  you have  not signed  this license,  you are  not  required to
///   accept  it.   However,  as  the FreeType  Project  is  copyrighted
///   material, only  this license, or  another one contracted  with the
///   authors, grants you  the right to use, distribute,  and modify it.
///   Therefore,  by  using,  distributing,  or modifying  the  FreeType
///   Project, you indicate that you understand and accept all the terms
///   of this license.
///
/// 4. Contacts
/// -----------
///
///   There are two mailing lists related to FreeType:
///
///     o freetype@nongnu.org
///
///       Discusses general use and applications of FreeType, as well as
///       future and  wanted additions to the  library and distribution.
///       If  you are looking  for support,  start in  this list  if you
///       haven't found anything to help you in the documentation.
///
///     o freetype-devel@nongnu.org
///
///       Discusses bugs,  as well  as engine internals,  design issues,
///       specific licenses, porting, etc.
///
///   Our home page can be found at
///
///     https://freetype.org
///
///
/// --- end of FTL.TXT ---
pub const C = @import("freetype_c");

fn c_non_opaque_conversions(comptime ZIG_TYPE: type, comptime C_TYPE: type) type {
    return struct {
        pub fn to_c(self: ZIG_TYPE) C_TYPE {
            return @bitCast(self);
        }
        pub fn to_c_ptr(self: *ZIG_TYPE) *C_TYPE {
            return @ptrCast(@alignCast(self));
        }
        pub fn to_c_ptr_const(self: *const ZIG_TYPE) *const C_TYPE {
            return @ptrCast(@alignCast(self));
        }
        pub fn from_c(c_struct: C_TYPE) ZIG_TYPE {
            return @bitCast(c_struct);
        }
        pub fn from_c_ptr(c_ptr: *C_TYPE) *ZIG_TYPE {
            return @ptrCast(@alignCast(c_ptr));
        }
        pub fn from_c_ptr_const(c_ptr: *const C_TYPE) *const ZIG_TYPE {
            return @ptrCast(@alignCast(c_ptr));
        }
    };
}

fn c_opaque_conversions(comptime ZIG_TYPE: type, comptime C_TYPE: type) type {
    return struct {
        pub fn to_c_ptr(self: *ZIG_TYPE) *C_TYPE {
            return @ptrCast(@alignCast(self));
        }
        pub fn from_c_ptr(c_ptr: *C_TYPE) *ZIG_TYPE {
            return @ptrCast(@alignCast(c_ptr));
        }
        pub fn to_c_ptr_const(self: *const ZIG_TYPE) *const C_TYPE {
            return @ptrCast(@alignCast(self));
        }
        pub fn from_c_ptr_const(c_ptr: *const C_TYPE) *const ZIG_TYPE {
            return @ptrCast(@alignCast(c_ptr));
        }
    };
}

fn c_enum_conversions(comptime ZIG_TYPE: type, comptime C_TYPE: type) type {
    assert_with_reason(Type.type_is_enum(ZIG_TYPE), @src(), "ZIG_TYPE not an enum", .{});
    assert_with_reason(Type.type_is_int(C_TYPE), @src(), "C_TYPE not an integer", .{});
    return struct {
        pub fn to_c(self: ZIG_TYPE) C_TYPE {
            return @backingInt(self);
        }
        pub fn from_c(c_integer: C_TYPE) ZIG_TYPE {
            return @fromBackingInt(@intCast(c_integer));
        }
    };
}

// -----------------------------------------------------------------------------
// Primitive types
// -----------------------------------------------------------------------------
pub const Int16 = c_short;
pub const UInt16 = c_ushort;
pub const Int32 = c_int;
pub const UInt32 = c_uint;
pub const IntFast = c_int;
pub const UintFast = c_uint;
pub const Int64 = c_long;
pub const UInt64 = c_ulong;
pub const IntPos = c_long;
pub const IntBool = u8;
pub const IntFWord = c_short;
pub const UintFWord = c_ushort;
pub const CharI = i8;
pub const Byte = u8;
pub const Bytes = [*c]const Byte;
pub const Tag = UInt32;
pub const CharU = u8;
pub const IntShort = c_short;
pub const UIntShort = c_ushort;
pub const Int = c_int;
pub const Uint = c_uint;
pub const IntLong = c_long;
pub const UintLong = c_ulong;
pub const F2Dot14 = c_short;
pub const F26Dot6 = c_long;
pub const IntFixed = c_long;
pub const ErrorInt = c_int;
pub const OpqPointer = ?*anyopaque;
pub const Offset = usize;
pub const PtrDist = isize;
pub const FaceID = OpqPointer;
pub const LcdFiveTapFilter = [5]Byte;
pub const ModuleInterface = OpqPointer;
pub const Angle = IntFixed;

// -----------------------------------------------------------------------------
// Enums
// -----------------------------------------------------------------------------
pub const PixelMode = enum(c_uint) {
    NONE = C.FT_PIXEL_MODE_NONE,
    MONO = C.FT_PIXEL_MODE_MONO,
    GRAY = C.FT_PIXEL_MODE_GRAY,
    GRAY2 = C.FT_PIXEL_MODE_GRAY2,
    GRAY4 = C.FT_PIXEL_MODE_GRAY4,
    LCD = C.FT_PIXEL_MODE_LCD,
    LCD_V = C.FT_PIXEL_MODE_LCD_V,
    BGRA = C.FT_PIXEL_MODE_BGRA,
    MAX = C.FT_PIXEL_MODE_MAX,

    pub const to_c = c_enum_conversions(PixelMode, C.FT_Pixel_Mode).to_c;
    pub const from_c = c_enum_conversions(PixelMode, C.FT_Pixel_Mode).from_c;
};

pub const GlyphFormat = enum(c_uint) {
    NONE = C.FT_GLYPH_FORMAT_NONE,
    COMPOSITE = C.FT_GLYPH_FORMAT_COMPOSITE,
    BITMAP = C.FT_GLYPH_FORMAT_BITMAP,
    OUTLINE = C.FT_GLYPH_FORMAT_OUTLINE,
    PLOTTER = C.FT_GLYPH_FORMAT_PLOTTER,
    SVG = C.FT_GLYPH_FORMAT_SVG,

    pub const to_c = c_enum_conversions(GlyphFormat, C.FT_Glyph_Format).to_c;
    pub const from_c = c_enum_conversions(GlyphFormat, C.FT_Glyph_Format).from_c;
};

pub const Encoding = enum(c_uint) {
    NONE = C.FT_ENCODING_NONE,
    MS_SYMBOL = C.FT_ENCODING_MS_SYMBOL,
    UNICODE = C.FT_ENCODING_UNICODE,
    SJIS = C.FT_ENCODING_SJIS,
    PRC = C.FT_ENCODING_PRC,
    BIG5 = C.FT_ENCODING_BIG5,
    WANSUNG = C.FT_ENCODING_WANSUNG,
    JOHAB = C.FT_ENCODING_JOHAB,
    ADOBE_STANDARD = C.FT_ENCODING_ADOBE_STANDARD,
    ADOBE_EXPERT = C.FT_ENCODING_ADOBE_EXPERT,
    ADOBE_CUSTOM = C.FT_ENCODING_ADOBE_CUSTOM,
    ADOBE_LATIN_1 = C.FT_ENCODING_ADOBE_LATIN_1,
    OLD_LATIN_2 = C.FT_ENCODING_OLD_LATIN_2,
    APPLE_ROMAN = C.FT_ENCODING_APPLE_ROMAN,

    pub const to_c = c_enum_conversions(Encoding, C.FT_Encoding).to_c;
    pub const from_c = c_enum_conversions(Encoding, C.FT_Encoding).from_c;
};

pub const SizeRequestType = enum(c_uint) {
    NOMINAL = C.FT_SIZE_REQUEST_TYPE_NOMINAL,
    REAL_DIM = C.FT_SIZE_REQUEST_TYPE_REAL_DIM,
    BBOX = C.FT_SIZE_REQUEST_TYPE_BBOX,
    CELL = C.FT_SIZE_REQUEST_TYPE_CELL,
    SCALES = C.FT_SIZE_REQUEST_TYPE_SCALES,
    MAX = C.FT_SIZE_REQUEST_TYPE_MAX,

    pub const to_c = c_enum_conversions(SizeRequestType, C.FT_Size_Request_Type).to_c;
    pub const from_c = c_enum_conversions(SizeRequestType, C.FT_Size_Request_Type).from_c;
};

pub const RenderMode = enum(c_uint) {
    NORMAL = C.FT_RENDER_MODE_NORMAL,
    LIGHT = C.FT_RENDER_MODE_LIGHT,
    MONO = C.FT_RENDER_MODE_MONO,
    LCD = C.FT_RENDER_MODE_LCD,
    LCD_V = C.FT_RENDER_MODE_LCD_V,
    SDF = C.FT_RENDER_MODE_SDF,
    MAX = C.FT_RENDER_MODE_MAX,

    pub const to_c = c_enum_conversions(RenderMode, C.FT_Render_Mode).to_c;
    pub const from_c = c_enum_conversions(RenderMode, C.FT_Render_Mode).from_c;
};

pub const KerningMode = enum(c_uint) {
    DEFAULT = C.FT_KERNING_DEFAULT,
    UNFITTED = C.FT_KERNING_UNFITTED,
    UNSCALED = C.FT_KERNING_UNSCALED,

    pub const to_c = c_enum_conversions(KerningMode, C.FT_Kerning_Mode).to_c;
    pub const from_c = c_enum_conversions(KerningMode, C.FT_Kerning_Mode).from_c;
};

pub const GlyphBBoxMode = enum(c_uint) {
    UNSCALED = C.FT_GLYPH_BBOX_UNSCALED,
    GRIDFIT = C.FT_GLYPH_BBOX_GRIDFIT,
    TRUNCATE = C.FT_GLYPH_BBOX_TRUNCATE,
    PIXELS = C.FT_GLYPH_BBOX_PIXELS,

    pub const to_c = c_enum_conversions(GlyphBBoxMode, C.FT_Glyph_BBox_Mode).to_c;
    pub const from_c = c_enum_conversions(GlyphBBoxMode, C.FT_Glyph_BBox_Mode).from_c;
};

pub const LcdFilter = enum(c_uint) {
    NONE = C.FT_LCD_FILTER_NONE,
    DEFAULT = C.FT_LCD_FILTER_DEFAULT,
    LIGHT = C.FT_LCD_FILTER_LIGHT,
    LEGACY1 = C.FT_LCD_FILTER_LEGACY1,
    LEGACY = C.FT_LCD_FILTER_LEGACY,
    MAX = C.FT_LCD_FILTER_MAX,

    pub const to_c = c_enum_conversions(LcdFilter, C.FT_LcdFilter).to_c;
    pub const from_c = c_enum_conversions(LcdFilter, C.FT_LcdFilter).from_c;
};

pub const TrueTypeEngineType = enum(c_uint) {
    NONE = C.FT_TRUETYPE_ENGINE_TYPE_NONE,
    UNPATENTED = C.FT_TRUETYPE_ENGINE_TYPE_UNPATENTED,
    PATENTED = C.FT_TRUETYPE_ENGINE_TYPE_PATENTED,

    pub const to_c = c_enum_conversions(TrueTypeEngineType, C.FT_TrueTypeEngineType).to_c;
    pub const from_c = c_enum_conversions(TrueTypeEngineType, C.FT_TrueTypeEngineType).from_c;
};

pub const Orientation = enum(c_uint) {
    TRUETYPE = C.FT_ORIENTATION_TRUETYPE,
    POSTSCRIPT = C.FT_ORIENTATION_POSTSCRIPT,
    NONE = C.FT_ORIENTATION_NONE,

    pub const to_c = c_enum_conversions(Orientation, C.FT_Orientation).to_c;
    pub const from_c = c_enum_conversions(Orientation, C.FT_Orientation).from_c;
};

pub const StrokerLineJoin = enum(c_uint) {
    ROUND = C.FT_STROKER_LINEJOIN_ROUND,
    BEVEL = C.FT_STROKER_LINEJOIN_BEVEL,
    MITER_VARIABLE = C.FT_STROKER_LINEJOIN_MITER_VARIABLE,
    MITER_FIXED = C.FT_STROKER_LINEJOIN_MITER_FIXED,

    pub const to_c = c_enum_conversions(StrokerLineJoin, C.FT_Stroker_LineJoin).to_c;
    pub const from_c = c_enum_conversions(StrokerLineJoin, C.FT_Stroker_LineJoin).from_c;
};

pub const StrokerLineCap = enum(c_uint) {
    BUTT = C.FT_STROKER_LINECAP_BUTT,
    ROUND = C.FT_STROKER_LINECAP_ROUND,
    SQUARE = C.FT_STROKER_LINECAP_SQUARE,

    pub const to_c = c_enum_conversions(StrokerLineCap, C.FT_Stroker_LineCap).to_c;
    pub const from_c = c_enum_conversions(StrokerLineCap, C.FT_Stroker_LineCap).from_c;
};

pub const StrokerBorder = enum(c_uint) {
    LEFT = C.FT_STROKER_BORDER_LEFT,
    RIGHT = C.FT_STROKER_BORDER_RIGHT,

    pub const to_c = c_enum_conversions(StrokerBorder, C.FT_StrokerBorder).to_c;
    pub const from_c = c_enum_conversions(StrokerBorder, C.FT_StrokerBorder).from_c;
};

pub const SfntTag = enum(c_uint) {
    HEAD = C.FT_SFNT_HEAD,
    MAXP = C.FT_SFNT_MAXP,
    OS2 = C.FT_SFNT_OS2,
    HHEA = C.FT_SFNT_HHEA,
    VHEA = C.FT_SFNT_VHEA,
    POST = C.FT_SFNT_POST,
    PCLT = C.FT_SFNT_PCLT,
    MAX = C.FT_SFNT_MAX,

    pub const to_c = c_enum_conversions(SfntTag, C.FT_Sfnt_Tag).to_c;
    pub const from_c = c_enum_conversions(SfntTag, C.FT_Sfnt_Tag).from_c;
};

pub const PropertyType = enum(c_uint) {
    NONE = C.BDF_PROPERTY_TYPE_NONE,
    ATOM = C.BDF_PROPERTY_TYPE_ATOM,
    INTEGER = C.BDF_PROPERTY_TYPE_INTEGER,
    CARDINAL = C.BDF_PROPERTY_TYPE_CARDINAL,

    pub const to_c = c_enum_conversions(PropertyType, C.BDF_PropertyType).to_c;
    pub const from_c = c_enum_conversions(PropertyType, C.BDF_PropertyType).from_c;
};

pub const PaintFormat = enum(c_uint) {
    COLR_LAYERS = C.FT_COLR_PAINTFORMAT_COLR_LAYERS,
    SOLID = C.FT_COLR_PAINTFORMAT_SOLID,
    LINEAR_GRADIENT = C.FT_COLR_PAINTFORMAT_LINEAR_GRADIENT,
    RADIAL_GRADIENT = C.FT_COLR_PAINTFORMAT_RADIAL_GRADIENT,
    SWEEP_GRADIENT = C.FT_COLR_PAINTFORMAT_SWEEP_GRADIENT,
    GLYPH = C.FT_COLR_PAINTFORMAT_GLYPH,
    COLR_GLYPH = C.FT_COLR_PAINTFORMAT_COLR_GLYPH,
    TRANSFORM = C.FT_COLR_PAINTFORMAT_TRANSFORM,
    TRANSLATE = C.FT_COLR_PAINTFORMAT_TRANSLATE,
    SCALE = C.FT_COLR_PAINTFORMAT_SCALE,
    ROTATE = C.FT_COLR_PAINTFORMAT_ROTATE,
    SKEW = C.FT_COLR_PAINTFORMAT_SKEW,
    COMPOSITE = C.FT_COLR_PAINTFORMAT_COMPOSITE,
    MAX = C.FT_COLR_PAINT_FORMAT_MAX,
    UNSUPPORTED = C.FT_COLR_PAINTFORMAT_UNSUPPORTED,

    pub const to_c = c_enum_conversions(PaintFormat, C.FT_PaintFormat).to_c;
    pub const from_c = c_enum_conversions(PaintFormat, C.FT_PaintFormat).from_c;
};

pub const PaintExtend = enum(c_uint) {
    PAD = C.FT_COLR_PAINT_EXTEND_PAD,
    REPEAT = C.FT_COLR_PAINT_EXTEND_REPEAT,
    REFLECT = C.FT_COLR_PAINT_EXTEND_REFLECT,

    pub const to_c = c_enum_conversions(PaintExtend, C.FT_PaintExtend).to_c;
    pub const from_c = c_enum_conversions(PaintExtend, C.FT_PaintExtend).from_c;
};

pub const CompositeMode = enum(c_uint) {
    CLEAR = C.FT_COLR_COMPOSITE_CLEAR,
    SRC = C.FT_COLR_COMPOSITE_SRC,
    DEST = C.FT_COLR_COMPOSITE_DEST,
    SRC_OVER = C.FT_COLR_COMPOSITE_SRC_OVER,
    DEST_OVER = C.FT_COLR_COMPOSITE_DEST_OVER,
    SRC_IN = C.FT_COLR_COMPOSITE_SRC_IN,
    DEST_IN = C.FT_COLR_COMPOSITE_DEST_IN,
    SRC_OUT = C.FT_COLR_COMPOSITE_SRC_OUT,
    DEST_OUT = C.FT_COLR_COMPOSITE_DEST_OUT,
    SRC_ATOP = C.FT_COLR_COMPOSITE_SRC_ATOP,
    DEST_ATOP = C.FT_COLR_COMPOSITE_DEST_ATOP,
    XOR = C.FT_COLR_COMPOSITE_XOR,
    PLUS = C.FT_COLR_COMPOSITE_PLUS,
    SCREEN = C.FT_COLR_COMPOSITE_SCREEN,
    OVERLAY = C.FT_COLR_COMPOSITE_OVERLAY,
    DARKEN = C.FT_COLR_COMPOSITE_DARKEN,
    LIGHTEN = C.FT_COLR_COMPOSITE_LIGHTEN,
    COLOR_DODGE = C.FT_COLR_COMPOSITE_COLOR_DODGE,
    COLOR_BURN = C.FT_COLR_COMPOSITE_COLOR_BURN,
    HARD_LIGHT = C.FT_COLR_COMPOSITE_HARD_LIGHT,
    SOFT_LIGHT = C.FT_COLR_COMPOSITE_SOFT_LIGHT,
    DIFFERENCE = C.FT_COLR_COMPOSITE_DIFFERENCE,
    EXCLUSION = C.FT_COLR_COMPOSITE_EXCLUSION,
    MULTIPLY = C.FT_COLR_COMPOSITE_MULTIPLY,
    HSL_HUE = C.FT_COLR_COMPOSITE_HSL_HUE,
    HSL_SATURATION = C.FT_COLR_COMPOSITE_HSL_SATURATION,
    HSL_COLOR = C.FT_COLR_COMPOSITE_HSL_COLOR,
    HSL_LUMINOSITY = C.FT_COLR_COMPOSITE_HSL_LUMINOSITY,
    MAX = C.FT_COLR_COMPOSITE_MAX,

    pub const to_c = c_enum_conversions(CompositeMode, C.FT_Composite_Mode).to_c;
    pub const from_c = c_enum_conversions(CompositeMode, C.FT_Composite_Mode).from_c;
};

pub const ColorRootTransform = enum(c_uint) {
    INCLUDE_ROOT_TRANSFORM = C.FT_COLOR_INCLUDE_ROOT_TRANSFORM,
    NO_ROOT_TRANSFORM = C.FT_COLOR_NO_ROOT_TRANSFORM,
    ROOT_TRANSFORM_MAX = C.FT_COLOR_ROOT_TRANSFORM_MAX,

    pub const to_c = c_enum_conversions(ColorRootTransform, C.FT_Color_Root_Transform).to_c;
    pub const from_c = c_enum_conversions(ColorRootTransform, C.FT_Color_Root_Transform).from_c;
};

// pub const FT_PIXEL_MODE_NONE: c_int = 0;
// pub const FT_PIXEL_MODE_MONO: c_int = 1;
// pub const FT_PIXEL_MODE_GRAY: c_int = 2;
// pub const FT_PIXEL_MODE_GRAY2: c_int = 3;
// pub const FT_PIXEL_MODE_GRAY4: c_int = 4;
// pub const FT_PIXEL_MODE_LCD: c_int = 5;
// pub const FT_PIXEL_MODE_LCD_V: c_int = 6;
// pub const FT_PIXEL_MODE_BGRA: c_int = 7;
// pub const FT_PIXEL_MODE_MAX: c_int = 8;
// pub const FT_GLYPH_FORMAT_NONE: c_int = 0;
// pub const FT_GLYPH_FORMAT_COMPOSITE: c_int = 1668246896;
// pub const FT_GLYPH_FORMAT_BITMAP: c_int = 1651078259;
// pub const FT_GLYPH_FORMAT_OUTLINE: c_int = 1869968492;
// pub const FT_GLYPH_FORMAT_PLOTTER: c_int = 1886154612;
// pub const FT_GLYPH_FORMAT_SVG: c_int = 1398163232;
// pub const FT_ENCODING_NONE: c_int = 0;
// pub const FT_ENCODING_MS_SYMBOL: c_int = 1937337698;
// pub const FT_ENCODING_UNICODE: c_int = 1970170211;
// pub const FT_ENCODING_SJIS: c_int = 1936353651;
// pub const FT_ENCODING_PRC: c_int = 1734484000;
// pub const FT_ENCODING_BIG5: c_int = 1651074869;
// pub const FT_ENCODING_WANSUNG: c_int = 2002873971;
// pub const FT_ENCODING_JOHAB: c_int = 1785686113;
// pub const FT_ENCODING_ADOBE_STANDARD: c_int = 1094995778;
// pub const FT_ENCODING_ADOBE_EXPERT: c_int = 1094992453;
// pub const FT_ENCODING_ADOBE_CUSTOM: c_int = 1094992451;
// pub const FT_ENCODING_ADOBE_LATIN_1: c_int = 1818326065;
// pub const FT_ENCODING_OLD_LATIN_2: c_int = 1818326066;
// pub const FT_ENCODING_APPLE_ROMAN: c_int = 1634889070;
// pub const FT_SIZE_REQUEST_TYPE_NOMINAL: c_int = 0;
// pub const FT_SIZE_REQUEST_TYPE_REAL_DIM: c_int = 1;
// pub const FT_SIZE_REQUEST_TYPE_BBOX: c_int = 2;
// pub const FT_SIZE_REQUEST_TYPE_CELL: c_int = 3;
// pub const FT_SIZE_REQUEST_TYPE_SCALES: c_int = 4;
// pub const FT_SIZE_REQUEST_TYPE_MAX: c_int = 5;
// pub const FT_RENDER_MODE_NORMAL: c_int = 0;
// pub const FT_RENDER_MODE_LIGHT: c_int = 1;
// pub const FT_RENDER_MODE_MONO: c_int = 2;
// pub const FT_RENDER_MODE_LCD: c_int = 3;
// pub const FT_RENDER_MODE_LCD_V: c_int = 4;
// pub const FT_RENDER_MODE_SDF: c_int = 5;
// pub const FT_RENDER_MODE_MAX: c_int = 6;
// pub const FT_KERNING_DEFAULT: c_int = 0;
// pub const FT_KERNING_UNFITTED: c_int = 1;
// pub const FT_KERNING_UNSCALED: c_int = 2;
// pub const BDF_PROPERTY_TYPE_NONE: c_int = 0;
// pub const BDF_PROPERTY_TYPE_ATOM: c_int = 1;
// pub const BDF_PROPERTY_TYPE_INTEGER: c_int = 2;
// pub const BDF_PROPERTY_TYPE_CARDINAL: c_int = 3;
// pub const FT_COLR_PAINTFORMAT_COLR_LAYERS: c_int = 1;
// pub const FT_COLR_PAINTFORMAT_SOLID: c_int = 2;
// pub const FT_COLR_PAINTFORMAT_LINEAR_GRADIENT: c_int = 4;
// pub const FT_COLR_PAINTFORMAT_RADIAL_GRADIENT: c_int = 6;
// pub const FT_COLR_PAINTFORMAT_SWEEP_GRADIENT: c_int = 8;
// pub const FT_COLR_PAINTFORMAT_GLYPH: c_int = 10;
// pub const FT_COLR_PAINTFORMAT_COLR_GLYPH: c_int = 11;
// pub const FT_COLR_PAINTFORMAT_TRANSFORM: c_int = 12;
// pub const FT_COLR_PAINTFORMAT_TRANSLATE: c_int = 14;
// pub const FT_COLR_PAINTFORMAT_SCALE: c_int = 16;
// pub const FT_COLR_PAINTFORMAT_ROTATE: c_int = 24;
// pub const FT_COLR_PAINTFORMAT_SKEW: c_int = 28;
// pub const FT_COLR_PAINTFORMAT_COMPOSITE: c_int = 32;
// pub const FT_COLR_PAINT_FORMAT_MAX: c_int = 33;
// pub const FT_COLR_PAINTFORMAT_UNSUPPORTED: c_int = 255;
// pub const FT_COLR_PAINT_EXTEND_PAD: c_int = 0;
// pub const FT_COLR_PAINT_EXTEND_REPEAT: c_int = 1;
// pub const FT_COLR_PAINT_EXTEND_REFLECT: c_int = 2;
// pub const FT_COLR_COMPOSITE_CLEAR: c_int = 0;
// pub const FT_COLR_COMPOSITE_SRC: c_int = 1;
// pub const FT_COLR_COMPOSITE_DEST: c_int = 2;
// pub const FT_COLR_COMPOSITE_SRC_OVER: c_int = 3;
// pub const FT_COLR_COMPOSITE_DEST_OVER: c_int = 4;
// pub const FT_COLR_COMPOSITE_SRC_IN: c_int = 5;
// pub const FT_COLR_COMPOSITE_DEST_IN: c_int = 6;
// pub const FT_COLR_COMPOSITE_SRC_OUT: c_int = 7;
// pub const FT_COLR_COMPOSITE_DEST_OUT: c_int = 8;
// pub const FT_COLR_COMPOSITE_SRC_ATOP: c_int = 9;
// pub const FT_COLR_COMPOSITE_DEST_ATOP: c_int = 10;
// pub const FT_COLR_COMPOSITE_XOR: c_int = 11;
// pub const FT_COLR_COMPOSITE_PLUS: c_int = 12;
// pub const FT_COLR_COMPOSITE_SCREEN: c_int = 13;
// pub const FT_COLR_COMPOSITE_OVERLAY: c_int = 14;
// pub const FT_COLR_COMPOSITE_DARKEN: c_int = 15;
// pub const FT_COLR_COMPOSITE_LIGHTEN: c_int = 16;
// pub const FT_COLR_COMPOSITE_COLOR_DODGE: c_int = 17;
// pub const FT_COLR_COMPOSITE_COLOR_BURN: c_int = 18;
// pub const FT_COLR_COMPOSITE_HARD_LIGHT: c_int = 19;
// pub const FT_COLR_COMPOSITE_SOFT_LIGHT: c_int = 20;
// pub const FT_COLR_COMPOSITE_DIFFERENCE: c_int = 21;
// pub const FT_COLR_COMPOSITE_EXCLUSION: c_int = 22;
// pub const FT_COLR_COMPOSITE_MULTIPLY: c_int = 23;
// pub const FT_COLR_COMPOSITE_HSL_HUE: c_int = 24;
// pub const FT_COLR_COMPOSITE_HSL_SATURATION: c_int = 25;
// pub const FT_COLR_COMPOSITE_HSL_COLOR: c_int = 26;
// pub const FT_COLR_COMPOSITE_HSL_LUMINOSITY: c_int = 27;
// pub const FT_COLR_COMPOSITE_MAX: c_int = 28;
// pub const FT_COLOR_INCLUDE_ROOT_TRANSFORM: c_int = 0;
// pub const FT_COLOR_NO_ROOT_TRANSFORM: c_int = 1;
// pub const FT_COLOR_ROOT_TRANSFORM_MAX: c_int = 2;
// pub const FT_GLYPH_BBOX_UNSCALED: c_int = 0;
// pub const FT_GLYPH_BBOX_GRIDFIT: c_int = 1;
// pub const FT_GLYPH_BBOX_TRUNCATE: c_int = 2;
// pub const FT_GLYPH_BBOX_PIXELS: c_int = 3;
// pub const FT_LCD_FILTER_NONE: c_int = 0;
// pub const FT_LCD_FILTER_DEFAULT: c_int = 1;
// pub const FT_LCD_FILTER_LIGHT: c_int = 2;
// pub const FT_LCD_FILTER_LEGACY1: c_int = 3;
// pub const FT_LCD_FILTER_LEGACY: c_int = 16;
// pub const FT_LCD_FILTER_MAX: c_int = 17;
// pub const FT_TRUETYPE_ENGINE_TYPE_NONE: c_int = 0;
// pub const FT_TRUETYPE_ENGINE_TYPE_UNPATENTED: c_int = 1;
// pub const FT_TRUETYPE_ENGINE_TYPE_PATENTED: c_int = 2;
// pub const FT_ORIENTATION_TRUETYPE: c_int = 0;
// pub const FT_ORIENTATION_POSTSCRIPT: c_int = 1;
// pub const FT_ORIENTATION_NONE: c_int = 2;
// pub const FT_STROKER_LINEJOIN_ROUND: c_int = 0;
// pub const FT_STROKER_LINEJOIN_BEVEL: c_int = 1;
// pub const FT_STROKER_LINEJOIN_MITER_VARIABLE: c_int = 2;
// pub const FT_STROKER_LINEJOIN_MITER_FIXED: c_int = 3;
// pub const FT_STROKER_LINECAP_BUTT: c_int = 0;
// pub const FT_STROKER_LINECAP_ROUND: c_int = 1;
// pub const FT_STROKER_LINECAP_SQUARE: c_int = 2;
// pub const FT_STROKER_BORDER_LEFT: c_int = 0;
// pub const FT_STROKER_BORDER_RIGHT: c_int = 1;
// pub const FT_SFNT_HEAD: c_int = 0;
// pub const FT_SFNT_MAXP: c_int = 1;
// pub const FT_SFNT_OS2: c_int = 2;
// pub const FT_SFNT_HHEA: c_int = 3;
// pub const FT_SFNT_VHEA: c_int = 4;
// pub const FT_SFNT_POST: c_int = 5;
// pub const FT_SFNT_PCLT: c_int = 6;
// pub const FT_SFNT_MAX: c_int = 7;

// -----------------------------------------------------------------------------
// Structs and unions
// -----------------------------------------------------------------------------
pub const MemoryRec = extern struct {
    user: ?*anyopaque,
    alloc: AllocFunc,
    free: FreeFunc,
    realloc: ReallocFunc,

    pub const to_c = c_non_opaque_conversions(MemoryRec, C.struct_FT_MemoryRec_).to_c;
    pub const from_c = c_non_opaque_conversions(MemoryRec, C.struct_FT_MemoryRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(MemoryRec, C.struct_FT_MemoryRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(MemoryRec, C.struct_FT_MemoryRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(MemoryRec, C.struct_FT_MemoryRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(MemoryRec, C.struct_FT_MemoryRec_).from_c_ptr_const;

    pub fn new_library(self: *MemoryRec, alibrary: [*c]Library) ErrorInt {
        return C.FT_New_Library(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(alibrary)));
    }
};

pub const StreamDesc = extern union {
    value: c_long,
    pointer: ?*anyopaque,

    pub const to_c = c_non_opaque_conversions(StreamDesc, C.union_FT_StreamDesc_).to_c;
    pub const from_c = c_non_opaque_conversions(StreamDesc, C.union_FT_StreamDesc_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(StreamDesc, C.union_FT_StreamDesc_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(StreamDesc, C.union_FT_StreamDesc_).from_c_ptr;
};

pub const StreamRec = extern struct {
    base: [*c]u8,
    size: c_ulong,
    pos: c_ulong,
    descriptor: StreamDesc,
    pathname: StreamDesc,
    read: StreamIoFunc,
    close: StreamCloseFunc,
    memory: Memory,
    cursor: [*c]u8,
    limit: [*c]u8,

    pub const to_c = c_non_opaque_conversions(StreamRec, C.struct_FT_StreamRec_).to_c;
    pub const from_c = c_non_opaque_conversions(StreamRec, C.struct_FT_StreamRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(StreamRec, C.struct_FT_StreamRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(StreamRec, C.struct_FT_StreamRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(StreamRec, C.struct_FT_StreamRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(StreamRec, C.struct_FT_StreamRec_).from_c_ptr_const;
};

pub const Vector = extern struct {
    x: IntPos,
    y: IntPos,

    pub const to_c = c_non_opaque_conversions(Vector, C.struct_FT_Vector_).to_c;
    pub const from_c = c_non_opaque_conversions(Vector, C.struct_FT_Vector_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Vector, C.struct_FT_Vector_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Vector, C.struct_FT_Vector_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Vector, C.struct_FT_Vector_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Vector, C.struct_FT_Vector_).from_c_ptr_const;

    pub fn transform(self: *Vector, matrix: [*c]const Matrix) void {
        C.FT_Vector_Transform(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(matrix)));
    }

    pub fn unit(self: *Vector, angle: Angle) void {
        C.FT_Vector_Unit(@ptrCast(@alignCast(self)), angle);
    }

    pub fn rotate(self: *Vector, angle: Angle) void {
        C.FT_Vector_Rotate(@ptrCast(@alignCast(self)), angle);
    }

    pub fn length(self: *Vector) IntFixed {
        return C.FT_Vector_Length(@ptrCast(@alignCast(self)));
    }

    pub fn polarize(self: *Vector, length_param: [*c]IntFixed, angle: [*c]Angle) void {
        C.FT_Vector_Polarize(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(length_param)), @ptrCast(@alignCast(angle)));
    }

    pub fn from_polar(self: *Vector, length_param: IntFixed, angle: Angle) void {
        C.FT_Vector_From_Polar(@ptrCast(@alignCast(self)), length_param, angle);
    }
};

pub const BBox = extern struct {
    x_min: IntPos,
    y_min: IntPos,
    x_max: IntPos,
    y_max: IntPos,

    pub const to_c = c_non_opaque_conversions(BBox, C.struct_FT_BBox_).to_c;
    pub const from_c = c_non_opaque_conversions(BBox, C.struct_FT_BBox_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(BBox, C.struct_FT_BBox_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(BBox, C.struct_FT_BBox_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(BBox, C.struct_FT_BBox_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(BBox, C.struct_FT_BBox_).from_c_ptr_const;

    pub fn to_aabb(self: BBox) AABB(IntPos) {
        return AABB(IntPos){
            .x_max = self.x_max,
            .x_min = self.x_min,
            .y_max = self.y_max,
            .y_min = self.y_min,
        };
    }
    pub fn from_aabb(aabb: AABB(IntPos)) BBox {
        return BBox{
            .x_max = aabb.x_max,
            .x_min = aabb.x_min,
            .y_max = aabb.y_max,
            .y_min = aabb.y_min,
        };
    }
};

pub const Bitmap = extern struct {
    rows: c_uint,
    width: c_uint,
    pitch: c_int,
    buffer: [*c]u8,
    num_grays: c_ushort,
    pixel_mode: u8,
    palette_mode: u8,
    palette: ?*anyopaque,

    pub const to_c = c_non_opaque_conversions(Bitmap, C.struct_FT_Bitmap_).to_c;
    pub const from_c = c_non_opaque_conversions(Bitmap, C.struct_FT_Bitmap_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Bitmap, C.struct_FT_Bitmap_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Bitmap, C.struct_FT_Bitmap_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Bitmap, C.struct_FT_Bitmap_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Bitmap, C.struct_FT_Bitmap_).from_c_ptr_const;

    pub fn init(self: *Bitmap) void {
        C.FT_Bitmap_Init(@ptrCast(@alignCast(self)));
    }

    pub fn new(self: *Bitmap) void {
        C.FT_Bitmap_New(@ptrCast(@alignCast(self)));
    }
};

pub const Outline = extern struct {
    n_contours: c_ushort,
    n_points: c_ushort,
    points: [*c]Vector,
    tags: [*c]u8,
    contours: [*c]c_ushort,
    flags: c_int,

    pub const to_c = c_non_opaque_conversions(Outline, C.struct_FT_Outline_).to_c;
    pub const from_c = c_non_opaque_conversions(Outline, C.struct_FT_Outline_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Outline, C.struct_FT_Outline_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Outline, C.struct_FT_Outline_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Outline, C.struct_FT_Outline_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Outline, C.struct_FT_Outline_).from_c_ptr_const;

    pub fn get_bbox(self: *Outline, abbox: [*c]BBox) ErrorInt {
        return C.FT_Outline_Get_BBox(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(abbox)));
    }

    pub fn decompose(self: *Outline, func_interface: [*c]const OutlineFuncs, user: ?*anyopaque) ErrorInt {
        return C.FT_Outline_Decompose(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(func_interface)), user);
    }

    pub fn check(self: *Outline) ErrorInt {
        return C.FT_Outline_Check(@ptrCast(@alignCast(self)));
    }

    pub fn get_cbox(self: *const Outline, acbox: [*c]BBox) void {
        C.FT_Outline_Get_CBox(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(acbox)));
    }

    pub fn translate(self: *const Outline, x_offset: IntPos, y_offset: IntPos) void {
        C.FT_Outline_Translate(@ptrCast(@alignCast(self)), x_offset, y_offset);
    }

    pub fn copy(self: *const Outline, target: [*c]Outline) ErrorInt {
        return C.FT_Outline_Copy(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(target)));
    }

    pub fn transform(self: *const Outline, matrix: [*c]const Matrix) void {
        C.FT_Outline_Transform(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(matrix)));
    }

    pub fn embolden(self: *Outline, strength: IntPos) ErrorInt {
        return C.FT_Outline_Embolden(@ptrCast(@alignCast(self)), strength);
    }

    pub fn embolden_xy(self: *Outline, xstrength: IntPos, ystrength: IntPos) ErrorInt {
        return C.FT_Outline_EmboldenXY(@ptrCast(@alignCast(self)), xstrength, ystrength);
    }

    pub fn reverse(self: *Outline) void {
        C.FT_Outline_Reverse(@ptrCast(@alignCast(self)));
    }

    pub fn get_orientation(self: *Outline) Orientation {
        return Orientation.from_c(C.FT_Outline_Get_Orientation(@ptrCast(@alignCast(self))));
    }

    pub fn get_inside_border(self: *Outline) StrokerBorder {
        return StrokerBorder.from_c(C.FT_Outline_GetInsideBorder(@ptrCast(@alignCast(self))));
    }

    pub fn get_outside_border(self: *Outline) StrokerBorder {
        return StrokerBorder.from_c(C.FT_Outline_GetOutsideBorder(@ptrCast(@alignCast(self))));
    }
};

pub const OutlineFuncs = extern struct {
    move_to: OutlineMoveToFunc,
    line_to: OutlineLineToFunc,
    conic_to: OutlineConicToFunc,
    cubic_to: OutlineCubicToFunc,
    shift: c_int,
    delta: IntPos,

    pub const to_c = c_non_opaque_conversions(OutlineFuncs, C.struct_FT_Outline_Funcs_).to_c;
    pub const from_c = c_non_opaque_conversions(OutlineFuncs, C.struct_FT_Outline_Funcs_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(OutlineFuncs, C.struct_FT_Outline_Funcs_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(OutlineFuncs, C.struct_FT_Outline_Funcs_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(OutlineFuncs, C.struct_FT_Outline_Funcs_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(OutlineFuncs, C.struct_FT_Outline_Funcs_).from_c_ptr_const;
};

pub const Span = extern struct {
    x: c_short,
    len: c_ushort,
    coverage: u8,

    pub const to_c = c_non_opaque_conversions(Span, C.struct_FT_Span_).to_c;
    pub const from_c = c_non_opaque_conversions(Span, C.struct_FT_Span_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Span, C.struct_FT_Span_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Span, C.struct_FT_Span_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Span, C.struct_FT_Span_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Span, C.struct_FT_Span_).from_c_ptr_const;
};

pub const RasterParams = extern struct {
    target: [*c]const Bitmap,
    source: ?*const anyopaque,
    flags: c_int,
    gray_spans: SpanFunc,
    black_spans: SpanFunc,
    bit_test: RasterBitTestFunc,
    bit_set: RasterBitSetFunc,
    user: ?*anyopaque,
    clip_box: BBox,

    pub const to_c = c_non_opaque_conversions(RasterParams, C.struct_FT_Raster_Params_).to_c;
    pub const from_c = c_non_opaque_conversions(RasterParams, C.struct_FT_Raster_Params_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(RasterParams, C.struct_FT_Raster_Params_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(RasterParams, C.struct_FT_Raster_Params_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(RasterParams, C.struct_FT_Raster_Params_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(RasterParams, C.struct_FT_Raster_Params_).from_c_ptr_const;
};

pub const RasterRec = opaque {
    pub const to_c = c_opaque_conversions(RasterRec, C.struct_FT_RasterRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(RasterRec, C.struct_FT_RasterRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(RasterRec, C.struct_FT_RasterRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(RasterRec, C.struct_FT_RasterRec_).from_c_ptr;
};

pub const RasterFuncs = extern struct {
    glyph_format: GlyphFormat,
    raster_new: RasterNewFunc,
    raster_reset: RasterResetFunc,
    raster_set_mode: RasterSetModeFunc,
    raster_render: RasterRenderFunc,
    raster_done: RasterDoneFunc,

    pub const to_c = c_non_opaque_conversions(RasterFuncs, C.struct_FT_Raster_Funcs_).to_c;
    pub const from_c = c_non_opaque_conversions(RasterFuncs, C.struct_FT_Raster_Funcs_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(RasterFuncs, C.struct_FT_Raster_Funcs_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(RasterFuncs, C.struct_FT_Raster_Funcs_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(RasterFuncs, C.struct_FT_Raster_Funcs_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(RasterFuncs, C.struct_FT_Raster_Funcs_).from_c_ptr_const;
};

pub const UnitVector = extern struct {
    x: F2Dot14,
    y: F2Dot14,

    pub const to_c = c_non_opaque_conversions(UnitVector, C.struct_FT_UnitVector_).to_c;
    pub const from_c = c_non_opaque_conversions(UnitVector, C.struct_FT_UnitVector_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(UnitVector, C.struct_FT_UnitVector_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(UnitVector, C.struct_FT_UnitVector_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(UnitVector, C.struct_FT_UnitVector_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(UnitVector, C.struct_FT_UnitVector_).from_c_ptr_const;
};

pub const Matrix = extern struct {
    xx: IntFixed,
    xy: IntFixed,
    yx: IntFixed,
    yy: IntFixed,

    pub const to_c = c_non_opaque_conversions(Matrix, C.struct_FT_Matrix_).to_c;
    pub const from_c = c_non_opaque_conversions(Matrix, C.struct_FT_Matrix_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Matrix, C.struct_FT_Matrix_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Matrix, C.struct_FT_Matrix_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Matrix, C.struct_FT_Matrix_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Matrix, C.struct_FT_Matrix_).from_c_ptr_const;

    pub fn multiply(self: *const Matrix, b: [*c]Matrix) void {
        C.FT_Matrix_Multiply(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(b)));
    }

    pub fn invert(self: *Matrix) ErrorInt {
        return C.FT_Matrix_Invert(@ptrCast(@alignCast(self)));
    }
};

pub const Data = extern struct {
    pointer: [*c]const Byte,
    length: Uint,

    pub const to_c = c_non_opaque_conversions(Data, C.struct_FT_Data_).to_c;
    pub const from_c = c_non_opaque_conversions(Data, C.struct_FT_Data_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Data, C.struct_FT_Data_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Data, C.struct_FT_Data_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Data, C.struct_FT_Data_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Data, C.struct_FT_Data_).from_c_ptr_const;
};

pub const Generic = extern struct {
    data: ?*anyopaque,
    finalizer: GenericFinalizer,

    pub const to_c = c_non_opaque_conversions(Generic, C.struct_FT_Generic_).to_c;
    pub const from_c = c_non_opaque_conversions(Generic, C.struct_FT_Generic_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Generic, C.struct_FT_Generic_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Generic, C.struct_FT_Generic_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Generic, C.struct_FT_Generic_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Generic, C.struct_FT_Generic_).from_c_ptr_const;
};

pub const ListNodeRec = extern struct {
    prev: ListNode,
    next: ListNode,
    data: ?*anyopaque,

    pub const to_c = c_non_opaque_conversions(ListNodeRec, C.struct_FT_ListNodeRec_).to_c;
    pub const from_c = c_non_opaque_conversions(ListNodeRec, C.struct_FT_ListNodeRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ListNodeRec, C.struct_FT_ListNodeRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ListNodeRec, C.struct_FT_ListNodeRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ListNodeRec, C.struct_FT_ListNodeRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ListNodeRec, C.struct_FT_ListNodeRec_).from_c_ptr_const;
};

pub const ListRec = extern struct {
    head: ListNode,
    tail: ListNode,

    pub const to_c = c_non_opaque_conversions(ListRec, C.struct_FT_ListRec_).to_c;
    pub const from_c = c_non_opaque_conversions(ListRec, C.struct_FT_ListRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ListRec, C.struct_FT_ListRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ListRec, C.struct_FT_ListRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ListRec, C.struct_FT_ListRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ListRec, C.struct_FT_ListRec_).from_c_ptr_const;

    pub fn find(self: *ListRec, data: ?*anyopaque) ListNode {
        return @ptrCast(C.FT_List_Find(@ptrCast(@alignCast(self)), data));
    }

    pub fn add(self: *ListRec, node: ListNode) void {
        C.FT_List_Add(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(node)));
    }

    pub fn insert(self: *ListRec, node: ListNode) void {
        C.FT_List_Insert(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(node)));
    }

    pub fn remove(self: *ListRec, node: ListNode) void {
        C.FT_List_Remove(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(node)));
    }

    pub fn up(self: *ListRec, node: ListNode) void {
        C.FT_List_Up(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(node)));
    }

    pub fn iterate(self: *ListRec, iterator: ListIterator, user: ?*anyopaque) ErrorInt {
        return C.FT_List_Iterate(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(iterator)), user);
    }

    pub fn finalize(self: *ListRec, destroy: ListDestructor, memory: Memory, user: ?*anyopaque) void {
        C.FT_List_Finalize(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(destroy)), @ptrCast(@alignCast(memory)), user);
    }
};

pub const GlyphMetrics = extern struct {
    width: IntPos,
    height: IntPos,
    hori_bearing_x: IntPos,
    hori_bearing_y: IntPos,
    hori_advance: IntPos,
    vert_bearing_x: IntPos,
    vert_bearing_y: IntPos,
    vert_advance: IntPos,

    pub const to_c = c_non_opaque_conversions(GlyphMetrics, C.struct_FT_Glyph_Metrics_).to_c;
    pub const from_c = c_non_opaque_conversions(GlyphMetrics, C.struct_FT_Glyph_Metrics_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(GlyphMetrics, C.struct_FT_Glyph_Metrics_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GlyphMetrics, C.struct_FT_Glyph_Metrics_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GlyphMetrics, C.struct_FT_Glyph_Metrics_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GlyphMetrics, C.struct_FT_Glyph_Metrics_).from_c_ptr_const;
};

pub const BitmapSize = extern struct {
    height: IntShort,
    width: IntShort,
    size: IntPos,
    x_ppem: IntPos,
    y_ppem: IntPos,

    pub const to_c = c_non_opaque_conversions(BitmapSize, C.struct_FT_Bitmap_Size_).to_c;
    pub const from_c = c_non_opaque_conversions(BitmapSize, C.struct_FT_Bitmap_Size_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(BitmapSize, C.struct_FT_Bitmap_Size_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(BitmapSize, C.struct_FT_Bitmap_Size_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(BitmapSize, C.struct_FT_Bitmap_Size_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(BitmapSize, C.struct_FT_Bitmap_Size_).from_c_ptr_const;
};

pub const LibraryRec = opaque {
    pub const to_c = c_opaque_conversions(LibraryRec, C.struct_FT_LibraryRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(LibraryRec, C.struct_FT_LibraryRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(LibraryRec, C.struct_FT_LibraryRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(LibraryRec, C.struct_FT_LibraryRec_).from_c_ptr;

    pub fn done_free_type(self: *LibraryRec) ErrorInt {
        return C.FT_Done_FreeType(@ptrCast(@alignCast(self)));
    }

    pub fn new_face(self: *LibraryRec, filepathname: [*c]const u8, face_index: IntLong, aface: [*c]Face) ErrorInt {
        return C.FT_New_Face(@ptrCast(@alignCast(self)), filepathname, face_index, @ptrCast(@alignCast(aface)));
    }

    pub fn new_memory_face(self: *LibraryRec, file_base: [*c]const Byte, file_size: IntLong, face_index: IntLong, aface: [*c]Face) ErrorInt {
        return C.FT_New_Memory_Face(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(file_base)), file_size, face_index, @ptrCast(@alignCast(aface)));
    }

    pub fn open_face(self: *LibraryRec, args: [*c]const OpenArgs, face_index: IntLong, aface: [*c]Face) ErrorInt {
        return C.FT_Open_Face(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(args)), face_index, @ptrCast(@alignCast(aface)));
    }

    pub fn version(self: *LibraryRec, amajor: [*c]Int, aminor: [*c]Int, apatch: [*c]Int) void {
        C.FT_Library_Version(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(amajor)), @ptrCast(@alignCast(aminor)), @ptrCast(@alignCast(apatch)));
    }

    pub fn bitmap_copy(self: *LibraryRec, source: [*c]const Bitmap, target: [*c]Bitmap) ErrorInt {
        return C.FT_Bitmap_Copy(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(source)), @ptrCast(@alignCast(target)));
    }

    pub fn bitmap_embolden(self: *LibraryRec, bitmap: [*c]Bitmap, x_strength: IntPos, y_strength: IntPos) ErrorInt {
        return C.FT_Bitmap_Embolden(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(bitmap)), x_strength, y_strength);
    }

    pub fn bitmap_convert(self: *LibraryRec, source: [*c]const Bitmap, target: [*c]Bitmap, alignment: Int) ErrorInt {
        return C.FT_Bitmap_Convert(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(source)), @ptrCast(@alignCast(target)), alignment);
    }

    pub fn bitmap_blend(self: *LibraryRec, source: [*c]const Bitmap, source_offset: Vector, target: [*c]Bitmap, atarget_offset: [*c]Vector, color: Color) ErrorInt {
        return C.FT_Bitmap_Blend(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(source)), source_offset.to_c(), @ptrCast(@alignCast(target)), @ptrCast(@alignCast(atarget_offset)), color.to_c());
    }

    pub fn bitmap_done(self: *LibraryRec, bitmap: [*c]Bitmap) ErrorInt {
        return C.FT_Bitmap_Done(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(bitmap)));
    }

    pub fn new_glyph(self: *LibraryRec, format: GlyphFormat, aglyph: [*c]Glyph) ErrorInt {
        return C.FT_New_Glyph(@ptrCast(@alignCast(self)), format.to_c(), @ptrCast(@alignCast(aglyph)));
    }

    pub fn manager_new(self: *LibraryRec, max_faces: Uint, max_sizes: Uint, max_bytes: UintLong, requester: FaceRequester, req_data: OpqPointer, amanager: [*c]Manager) ErrorInt {
        return C.FTC_Manager_New(@ptrCast(@alignCast(self)), max_faces, max_sizes, max_bytes, @ptrCast(@alignCast(requester)), req_data, @ptrCast(@alignCast(amanager)));
    }

    pub fn set_lcd_filter(self: *LibraryRec, filter: LcdFilter) ErrorInt {
        return C.FT_Library_SetLcdFilter(@ptrCast(@alignCast(self)), filter.to_c());
    }

    pub fn set_lcd_filter_weights(self: *LibraryRec, weights: [*c]u8) ErrorInt {
        return C.FT_Library_SetLcdFilterWeights(@ptrCast(@alignCast(self)), weights);
    }

    pub fn set_lcd_geometry(self: *LibraryRec, sub: [*c]Vector) ErrorInt {
        return C.FT_Library_SetLcdGeometry(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(sub)));
    }

    pub fn done_mm_var(self: *LibraryRec, amaster: [*c]FT_MM_Var) ErrorInt {
        return C.FT_Done_MM_Var(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(amaster)));
    }

    pub fn add_module(self: *LibraryRec, clazz: [*c]const FT_Module_Class) ErrorInt {
        return C.FT_Add_Module(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(clazz)));
    }

    pub fn get_module(self: *LibraryRec, module_name: [*c]const u8) Module {
        return @ptrCast(C.FT_Get_Module(@ptrCast(@alignCast(self)), module_name));
    }

    pub fn remove_module(self: *LibraryRec, module: Module) ErrorInt {
        return C.FT_Remove_Module(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(module)));
    }

    pub fn property_set(self: *LibraryRec, module_name: [*c]const CharU, property_name: [*c]const CharU, value: ?*const anyopaque) ErrorInt {
        return C.FT_Property_Set(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(module_name)), @ptrCast(@alignCast(property_name)), value);
    }

    pub fn property_get(self: *LibraryRec, module_name: [*c]const CharU, property_name: [*c]const CharU, value: ?*anyopaque) ErrorInt {
        return C.FT_Property_Get(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(module_name)), @ptrCast(@alignCast(property_name)), value);
    }

    pub fn set_default_properties(self: *LibraryRec) void {
        C.FT_Set_Default_Properties(@ptrCast(@alignCast(self)));
    }

    pub fn reference_library(self: *LibraryRec) ErrorInt {
        return C.FT_Reference_Library(@ptrCast(@alignCast(self)));
    }

    pub fn done_library(self: *LibraryRec) ErrorInt {
        return C.FT_Done_Library(@ptrCast(@alignCast(self)));
    }

    pub fn set_debug_hook(self: *LibraryRec, hook_index: Uint, debug_hook: DebugHookFunc) void {
        C.FT_Set_Debug_Hook(@ptrCast(@alignCast(self)), hook_index, @ptrCast(@alignCast(debug_hook)));
    }

    pub fn add_default_modules(self: *LibraryRec) void {
        C.FT_Add_Default_Modules(@ptrCast(@alignCast(self)));
    }

    pub fn get_truetype_engine_type(self: *LibraryRec) TrueTypeEngineType {
        return TrueTypeEngineType.from_c(C.FT_Get_TrueType_Engine_Type(@ptrCast(@alignCast(self))));
    }

    pub fn outline_new(self: *LibraryRec, num_points: Uint, num_contours: Int, anoutline: [*c]Outline) ErrorInt {
        return C.FT_Outline_New(@ptrCast(@alignCast(self)), num_points, num_contours, @ptrCast(@alignCast(anoutline)));
    }

    pub fn outline_done(self: *LibraryRec, outline: [*c]Outline) ErrorInt {
        return C.FT_Outline_Done(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(outline)));
    }

    pub fn outline_get_bitmap(self: *LibraryRec, outline: [*c]Outline, abitmap: [*c]const Bitmap) ErrorInt {
        return C.FT_Outline_Get_Bitmap(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(outline)), @ptrCast(@alignCast(abitmap)));
    }

    pub fn outline_render(self: *LibraryRec, outline: [*c]Outline, params: [*c]RasterParams) ErrorInt {
        return C.FT_Outline_Render(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(outline)), @ptrCast(@alignCast(params)));
    }

    pub fn get_renderer(self: *LibraryRec, format: GlyphFormat) Renderer {
        return @ptrCast(C.FT_Get_Renderer(@ptrCast(@alignCast(self)), format.to_c()));
    }

    pub fn set_renderer(self: *LibraryRec, renderer: Renderer, num_params: Uint, parameters: [*c]Parameter) ErrorInt {
        return C.FT_Set_Renderer(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(renderer)), num_params, @ptrCast(@alignCast(parameters)));
    }

    pub fn stroker_new(self: *LibraryRec, astroker: [*c]Stroker) ErrorInt {
        return C.FT_Stroker_New(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(astroker)));
    }
};

pub const ModuleRec = opaque {
    pub const to_c = c_opaque_conversions(ModuleRec, C.struct_FT_ModuleRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(ModuleRec, C.struct_FT_ModuleRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(ModuleRec, C.struct_FT_ModuleRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(ModuleRec, C.struct_FT_ModuleRec_).from_c_ptr;
};

pub const DriverRec = opaque {
    pub const to_c = c_opaque_conversions(DriverRec, C.struct_FT_DriverRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(DriverRec, C.struct_FT_DriverRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(DriverRec, C.struct_FT_DriverRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(DriverRec, C.struct_FT_DriverRec_).from_c_ptr;
};

pub const RendererRec = opaque {
    pub const to_c = c_opaque_conversions(RendererRec, C.struct_FT_RendererRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(RendererRec, C.struct_FT_RendererRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(RendererRec, C.struct_FT_RendererRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(RendererRec, C.struct_FT_RendererRec_).from_c_ptr;
};

pub const CharMapRec = extern struct {
    face: Face,
    encoding: Encoding,
    platform_id: UIntShort,
    encoding_id: UIntShort,

    pub const to_c = c_non_opaque_conversions(CharMapRec, C.struct_FT_CharMapRec_).to_c;
    pub const from_c = c_non_opaque_conversions(CharMapRec, C.struct_FT_CharMapRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(CharMapRec, C.struct_FT_CharMapRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(CharMapRec, C.struct_FT_CharMapRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(CharMapRec, C.struct_FT_CharMapRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(CharMapRec, C.struct_FT_CharMapRec_).from_c_ptr_const;

    pub fn get_charmap_index(self: *CharMapRec) Int {
        return C.FT_Get_Charmap_Index(@ptrCast(@alignCast(self)));
    }

    pub fn get_cmap_language_id(self: *CharMapRec) UintLong {
        return C.FT_Get_CMap_Language_ID(@ptrCast(@alignCast(self)));
    }

    pub fn get_cmap_format(self: *CharMapRec) IntLong {
        return C.FT_Get_CMap_Format(@ptrCast(@alignCast(self)));
    }
};

pub const SubGlyphRec = opaque {
    pub const to_c = c_opaque_conversions(SubGlyphRec, C.struct_FT_SubGlyphRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(SubGlyphRec, C.struct_FT_SubGlyphRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(SubGlyphRec, C.struct_FT_SubGlyphRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(SubGlyphRec, C.struct_FT_SubGlyphRec_).from_c_ptr;
};

pub const SlotInternalRec = opaque {
    pub const to_c = c_opaque_conversions(SlotInternalRec, C.struct_FT_Slot_InternalRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(SlotInternalRec, C.struct_FT_Slot_InternalRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(SlotInternalRec, C.struct_FT_Slot_InternalRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(SlotInternalRec, C.struct_FT_Slot_InternalRec_).from_c_ptr;
};

pub const GlyphSlotRec = extern struct {
    library: Library,
    face: Face,
    next: GlyphSlot,
    glyph_index: Uint,
    generic: Generic,
    metrics: GlyphMetrics,
    linear_hori_advance: IntFixed,
    linear_vert_advance: IntFixed,
    advance: Vector,
    format: GlyphFormat,
    bitmap: Bitmap,
    bitmap_left: Int,
    bitmap_top: Int,
    outline: Outline,
    num_subglyphs: Uint,
    subglyphs: SubGlyph,
    control_data: ?*anyopaque,
    control_len: c_long,
    lsb_delta: IntPos,
    rsb_delta: IntPos,
    other: ?*anyopaque,
    internal: SlotInternal,

    pub const to_c = c_non_opaque_conversions(GlyphSlotRec, C.struct_FT_GlyphSlotRec_).to_c;
    pub const from_c = c_non_opaque_conversions(GlyphSlotRec, C.struct_FT_GlyphSlotRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(GlyphSlotRec, C.struct_FT_GlyphSlotRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GlyphSlotRec, C.struct_FT_GlyphSlotRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GlyphSlotRec, C.struct_FT_GlyphSlotRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GlyphSlotRec, C.struct_FT_GlyphSlotRec_).from_c_ptr_const;

    pub fn render_glyph(self: *GlyphSlotRec, render_mode: RenderMode) ErrorInt {
        return C.FT_Render_Glyph(@ptrCast(@alignCast(self)), render_mode.to_c());
    }

    pub fn get_sub_glyph_info(self: *GlyphSlotRec, sub_index: Uint, p_index: [*c]Int, p_flags: [*c]Uint, p_arg_1: [*c]Int, p_arg_2: [*c]Int, p_transform: [*c]Matrix) ErrorInt {
        return C.FT_Get_SubGlyph_Info(@ptrCast(@alignCast(self)), sub_index, @ptrCast(@alignCast(p_index)), @ptrCast(@alignCast(p_flags)), @ptrCast(@alignCast(p_arg_1)), @ptrCast(@alignCast(p_arg_2)), @ptrCast(@alignCast(p_transform)));
    }

    pub fn own_bitmap(self: *GlyphSlotRec) ErrorInt {
        return C.FT_GlyphSlot_Own_Bitmap(@ptrCast(@alignCast(self)));
    }

    pub fn get_glyph(self: *GlyphSlotRec, aglyph: [*c]Glyph) ErrorInt {
        return C.FT_Get_Glyph(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(aglyph)));
    }

    pub fn embolden(self: *GlyphSlotRec) void {
        C.FT_GlyphSlot_Embolden(@ptrCast(@alignCast(self)));
    }

    pub fn adjust_weight(self: *GlyphSlotRec, xdelta: IntFixed, ydelta: IntFixed) void {
        C.FT_GlyphSlot_AdjustWeight(@ptrCast(@alignCast(self)), xdelta, ydelta);
    }

    pub fn oblique(self: *GlyphSlotRec) void {
        C.FT_GlyphSlot_Oblique(@ptrCast(@alignCast(self)));
    }

    pub fn slant(self: *GlyphSlotRec, xslant: IntFixed, yslant: IntFixed) void {
        C.FT_GlyphSlot_Slant(@ptrCast(@alignCast(self)), xslant, yslant);
    }
};

pub const SizeMetrics = extern struct {
    x_ppem: UIntShort,
    y_ppem: UIntShort,
    x_scale: IntFixed,
    y_scale: IntFixed,
    ascender: IntPos,
    descender: IntPos,
    height: IntPos,
    max_advance: IntPos,

    pub const to_c = c_non_opaque_conversions(SizeMetrics, C.struct_FT_Size_Metrics_).to_c;
    pub const from_c = c_non_opaque_conversions(SizeMetrics, C.struct_FT_Size_Metrics_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(SizeMetrics, C.struct_FT_Size_Metrics_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(SizeMetrics, C.struct_FT_Size_Metrics_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(SizeMetrics, C.struct_FT_Size_Metrics_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(SizeMetrics, C.struct_FT_Size_Metrics_).from_c_ptr_const;
};

pub const SizeInternalRec = opaque {
    pub const to_c = c_opaque_conversions(SizeInternalRec, C.struct_FT_Size_InternalRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(SizeInternalRec, C.struct_FT_Size_InternalRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(SizeInternalRec, C.struct_FT_Size_InternalRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(SizeInternalRec, C.struct_FT_Size_InternalRec_).from_c_ptr;
};

pub const SizeRec = extern struct {
    face: Face,
    generic: Generic,
    metrics: SizeMetrics,
    internal: SizeInternal,

    pub const to_c = c_non_opaque_conversions(SizeRec, C.struct_FT_SizeRec_).to_c;
    pub const from_c = c_non_opaque_conversions(SizeRec, C.struct_FT_SizeRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(SizeRec, C.struct_FT_SizeRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(SizeRec, C.struct_FT_SizeRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(SizeRec, C.struct_FT_SizeRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(SizeRec, C.struct_FT_SizeRec_).from_c_ptr_const;

    pub fn done_size(self: *SizeRec) ErrorInt {
        return C.FT_Done_Size(@ptrCast(@alignCast(self)));
    }

    pub fn activate_size(self: *SizeRec) ErrorInt {
        return C.FT_Activate_Size(@ptrCast(@alignCast(self)));
    }
};

pub const FaceInternalRec = opaque {
    pub const to_c = c_opaque_conversions(FaceInternalRec, C.struct_FT_Face_InternalRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(FaceInternalRec, C.struct_FT_Face_InternalRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(FaceInternalRec, C.struct_FT_Face_InternalRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(FaceInternalRec, C.struct_FT_Face_InternalRec_).from_c_ptr;
};

pub const FaceRec = extern struct {
    num_faces: IntLong,
    face_index: IntLong,
    face_flags: IntLong,
    style_flags: IntLong,
    num_glyphs: IntLong,
    family_name: [*c]CharU,
    style_name: [*c]CharU,
    num_fixed_sizes: Int,
    available_sizes: [*c]BitmapSize,
    num_charmaps: Int,
    charmaps: [*c]CharMap,
    generic: Generic,
    bbox: BBox,
    units_per_EM: UIntShort,
    ascender: IntShort,
    descender: IntShort,
    height: IntShort,
    max_advance_width: IntShort,
    max_advance_height: IntShort,
    underline_position: IntShort,
    underline_thickness: IntShort,
    glyph: GlyphSlot,
    size: Size,
    charmap: CharMap,
    driver: Driver,
    memory: Memory,
    stream: Stream,
    sizes_list: ListRec,
    autohint: Generic,
    extensions: ?*anyopaque,
    internal: FaceInternal,

    pub const to_c = c_non_opaque_conversions(FaceRec, C.struct_FT_FaceRec_).to_c;
    pub const from_c = c_non_opaque_conversions(FaceRec, C.struct_FT_FaceRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FaceRec, C.struct_FT_FaceRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FaceRec, C.struct_FT_FaceRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FaceRec, C.struct_FT_FaceRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FaceRec, C.struct_FT_FaceRec_).from_c_ptr_const;

    pub fn attach_file(self: *FaceRec, filepathname: [*c]const u8) ErrorInt {
        return C.FT_Attach_File(@ptrCast(@alignCast(self)), filepathname);
    }

    pub fn attach_stream(self: *FaceRec, parameters: [*c]const OpenArgs) ErrorInt {
        return C.FT_Attach_Stream(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(parameters)));
    }

    pub fn reference_face(self: *FaceRec) ErrorInt {
        return C.FT_Reference_Face(@ptrCast(@alignCast(self)));
    }

    pub fn done_face(self: *FaceRec) ErrorInt {
        return C.FT_Done_Face(@ptrCast(@alignCast(self)));
    }

    pub fn select_size(self: *FaceRec, strike_index: Int) ErrorInt {
        return C.FT_Select_Size(@ptrCast(@alignCast(self)), strike_index);
    }

    pub fn request_size(self: *FaceRec, req: SizeRequest) ErrorInt {
        return C.FT_Request_Size(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(req)));
    }

    pub fn set_char_size(self: *FaceRec, char_width: F26Dot6, char_height: F26Dot6, horz_resolution: Uint, vert_resolution: Uint) ErrorInt {
        return C.FT_Set_Char_Size(@ptrCast(@alignCast(self)), char_width, char_height, horz_resolution, vert_resolution);
    }

    pub fn set_pixel_sizes(self: *FaceRec, pixel_width: Uint, pixel_height: Uint) ErrorInt {
        return C.FT_Set_Pixel_Sizes(@ptrCast(@alignCast(self)), pixel_width, pixel_height);
    }

    pub fn load_glyph(self: *FaceRec, glyph_index: Uint, load_flags: Int32) ErrorInt {
        return C.FT_Load_Glyph(@ptrCast(@alignCast(self)), glyph_index, load_flags);
    }

    pub fn load_char(self: *FaceRec, char_code: UintLong, load_flags: Int32) ErrorInt {
        return C.FT_Load_Char(@ptrCast(@alignCast(self)), char_code, load_flags);
    }

    pub fn set_transform(self: *FaceRec, matrix: [*c]Matrix, delta: [*c]Vector) void {
        C.FT_Set_Transform(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(matrix)), @ptrCast(@alignCast(delta)));
    }

    pub fn get_transform(self: *FaceRec, matrix: [*c]Matrix, delta: [*c]Vector) void {
        C.FT_Get_Transform(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(matrix)), @ptrCast(@alignCast(delta)));
    }

    pub fn get_kerning(self: *FaceRec, left_glyph: Uint, right_glyph: Uint, kern_mode: KerningMode, akerning: [*c]Vector) ErrorInt {
        return C.FT_Get_Kerning(@ptrCast(@alignCast(self)), left_glyph, right_glyph, kern_mode.to_c(), @ptrCast(@alignCast(akerning)));
    }

    pub fn get_track_kerning(self: *FaceRec, point_size: IntFixed, degree: Int, akerning: [*c]IntFixed) ErrorInt {
        return C.FT_Get_Track_Kerning(@ptrCast(@alignCast(self)), point_size, degree, @ptrCast(@alignCast(akerning)));
    }

    pub fn select_charmap(self: *FaceRec, encoding: Encoding) ErrorInt {
        return C.FT_Select_Charmap(@ptrCast(@alignCast(self)), encoding.to_c());
    }

    pub fn set_charmap(self: *FaceRec, charmap: CharMap) ErrorInt {
        return C.FT_Set_Charmap(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(charmap)));
    }

    pub fn get_char_index(self: *FaceRec, charcode: UintLong) Uint {
        return C.FT_Get_Char_Index(@ptrCast(@alignCast(self)), charcode);
    }

    pub fn get_first_char(self: *FaceRec, agindex: [*c]Uint) UintLong {
        return C.FT_Get_First_Char(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(agindex)));
    }

    pub fn get_next_char(self: *FaceRec, char_code: UintLong, agindex: [*c]Uint) UintLong {
        return C.FT_Get_Next_Char(@ptrCast(@alignCast(self)), char_code, @ptrCast(@alignCast(agindex)));
    }

    pub fn properties(self: *FaceRec, num_properties: Uint, properties_param: [*c]Parameter) ErrorInt {
        return C.FT_Face_Properties(@ptrCast(@alignCast(self)), num_properties, @ptrCast(@alignCast(properties_param)));
    }

    pub fn get_name_index(self: *FaceRec, glyph_name: [*c]const CharU) Uint {
        return C.FT_Get_Name_Index(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(glyph_name)));
    }

    pub fn get_glyph_name(self: *FaceRec, glyph_index: Uint, buffer: OpqPointer, buffer_max: Uint) ErrorInt {
        return C.FT_Get_Glyph_Name(@ptrCast(@alignCast(self)), glyph_index, buffer, buffer_max);
    }

    pub fn get_postscript_name(self: *FaceRec) [*c]const u8 {
        return C.FT_Get_Postscript_Name(@ptrCast(@alignCast(self)));
    }

    pub fn get_fstype_flags(self: *FaceRec) UIntShort {
        return C.FT_Get_FSType_Flags(@ptrCast(@alignCast(self)));
    }

    pub fn get_char_variant_index(self: *FaceRec, charcode: UintLong, variant_selector: UintLong) Uint {
        return C.FT_Face_GetCharVariantIndex(@ptrCast(@alignCast(self)), charcode, variant_selector);
    }

    pub fn get_char_variant_is_default(self: *FaceRec, charcode: UintLong, variant_selector: UintLong) Int {
        return C.FT_Face_GetCharVariantIsDefault(@ptrCast(@alignCast(self)), charcode, variant_selector);
    }

    pub fn get_variant_selectors(self: *FaceRec) [*c]UInt32 {
        return @ptrCast(C.FT_Face_GetVariantSelectors(@ptrCast(@alignCast(self))));
    }

    pub fn get_variants_of_char(self: *FaceRec, charcode: UintLong) [*c]UInt32 {
        return @ptrCast(C.FT_Face_GetVariantsOfChar(@ptrCast(@alignCast(self)), charcode));
    }

    pub fn get_chars_of_variant(self: *FaceRec, variant_selector: UintLong) [*c]UInt32 {
        return @ptrCast(C.FT_Face_GetCharsOfVariant(@ptrCast(@alignCast(self)), variant_selector));
    }

    pub fn check_truetype_patents(self: *FaceRec) IntBool {
        return C.FT_Face_CheckTrueTypePatents(@ptrCast(@alignCast(self)));
    }

    pub fn set_unpatented_hinting(self: *FaceRec, value: IntBool) IntBool {
        return C.FT_Face_SetUnpatentedHinting(@ptrCast(@alignCast(self)), value);
    }

    pub fn get_bdf_charset_id(self: *FaceRec, acharset_encoding: [*c][*c]const u8, acharset_registry: [*c][*c]const u8) ErrorInt {
        return C.FT_Get_BDF_Charset_ID(@ptrCast(@alignCast(self)), acharset_encoding, acharset_registry);
    }

    pub fn get_bdf_property(self: *FaceRec, prop_name: [*c]const u8, aproperty: [*c]BDFPropertyRec) ErrorInt {
        return C.FT_Get_BDF_Property(@ptrCast(@alignCast(self)), prop_name, @ptrCast(@alignCast(aproperty)));
    }

    pub fn palette_data_get(self: *FaceRec, apalette: [*c]PaletteData) ErrorInt {
        return C.FT_Palette_Data_Get(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(apalette)));
    }

    pub fn palette_select(self: *FaceRec, palette_index: UIntShort, apalette: [*c][*c]Color) ErrorInt {
        return C.FT_Palette_Select(@ptrCast(@alignCast(self)), palette_index, @ptrCast(@alignCast(apalette)));
    }

    pub fn palette_set_foreground_color(self: *FaceRec, foreground_color: Color) ErrorInt {
        return C.FT_Palette_Set_Foreground_Color(@ptrCast(@alignCast(self)), foreground_color.to_c());
    }

    pub fn get_color_glyph_layer(self: *FaceRec, base_glyph: Uint, aglyph_index: [*c]Uint, acolor_index: [*c]Uint, iterator: [*c]LayerIterator) IntBool {
        return C.FT_Get_Color_Glyph_Layer(@ptrCast(@alignCast(self)), base_glyph, @ptrCast(@alignCast(aglyph_index)), @ptrCast(@alignCast(acolor_index)), @ptrCast(@alignCast(iterator)));
    }

    pub fn get_color_glyph_paint(self: *FaceRec, base_glyph: Uint, root_transform: ColorRootTransform, paint: [*c]OpaquePaint) IntBool {
        return C.FT_Get_Color_Glyph_Paint(@ptrCast(@alignCast(self)), base_glyph, root_transform.to_c(), @ptrCast(@alignCast(paint)));
    }

    pub fn get_color_glyph_clip_box(self: *FaceRec, base_glyph: Uint, clip_box: [*c]FT_ClipBox) IntBool {
        return C.FT_Get_Color_Glyph_ClipBox(@ptrCast(@alignCast(self)), base_glyph, @ptrCast(@alignCast(clip_box)));
    }

    pub fn get_paint_layers(self: *FaceRec, iterator: [*c]LayerIterator, paint: [*c]OpaquePaint) IntBool {
        return C.FT_Get_Paint_Layers(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(iterator)), @ptrCast(@alignCast(paint)));
    }

    pub fn get_colorline_stops(self: *FaceRec, color_stop: [*c]ColorStop, iterator: [*c]ColorStopIterator) IntBool {
        return C.FT_Get_Colorline_Stops(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(color_stop)), @ptrCast(@alignCast(iterator)));
    }

    pub fn get_paint(self: *FaceRec, opaque_paint: OpaquePaint, paint: [*c]FT_COLR_Paint) IntBool {
        return C.FT_Get_Paint(@ptrCast(@alignCast(self)), opaque_paint, @ptrCast(@alignCast(paint)));
    }

    pub fn get_cid_registry_ordering_supplement(self: *FaceRec, registry: [*c][*c]const u8, ordering: [*c][*c]const u8, supplement: [*c]Int) ErrorInt {
        return C.FT_Get_CID_Registry_Ordering_Supplement(@ptrCast(@alignCast(self)), registry, ordering, @ptrCast(@alignCast(supplement)));
    }

    pub fn get_cid_is_internally_cid_keyed(self: *FaceRec, is_cid: [*c]IntBool) ErrorInt {
        return C.FT_Get_CID_Is_Internally_CID_Keyed(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(is_cid)));
    }

    pub fn get_cid_from_glyph_index(self: *FaceRec, glyph_index: Uint, cid: [*c]Uint) ErrorInt {
        return C.FT_Get_CID_From_Glyph_Index(@ptrCast(@alignCast(self)), glyph_index, @ptrCast(@alignCast(cid)));
    }

    pub fn get_font_format(self: *FaceRec) [*c]const u8 {
        return C.FT_Get_Font_Format(@ptrCast(@alignCast(self)));
    }

    pub fn get_x11_font_format(self: *FaceRec) [*c]const u8 {
        return C.FT_Get_X11_Font_Format(@ptrCast(@alignCast(self)));
    }

    pub fn get_gasp(self: *FaceRec, ppem: Uint) Int {
        return C.FT_Get_Gasp(@ptrCast(@alignCast(self)), ppem);
    }

    pub fn get_multi_master(self: *FaceRec, amaster: [*c]FT_Multi_Master) ErrorInt {
        return C.FT_Get_Multi_Master(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(amaster)));
    }

    pub fn get_mm_var(self: *FaceRec, amaster: [*c][*c]FT_MM_Var) ErrorInt {
        return C.FT_Get_MM_Var(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(amaster)));
    }

    pub fn set_mm_design_coordinates(self: *FaceRec, num_coords: Uint, coords: [*c]IntLong) ErrorInt {
        return C.FT_Set_MM_Design_Coordinates(@ptrCast(@alignCast(self)), num_coords, @ptrCast(@alignCast(coords)));
    }

    pub fn set_var_design_coordinates(self: *FaceRec, num_coords: Uint, coords: [*c]IntFixed) ErrorInt {
        return C.FT_Set_Var_Design_Coordinates(@ptrCast(@alignCast(self)), num_coords, @ptrCast(@alignCast(coords)));
    }

    pub fn get_var_design_coordinates(self: *FaceRec, num_coords: Uint, coords: [*c]IntFixed) ErrorInt {
        return C.FT_Get_Var_Design_Coordinates(@ptrCast(@alignCast(self)), num_coords, @ptrCast(@alignCast(coords)));
    }

    pub fn set_mm_blend_coordinates(self: *FaceRec, num_coords: Uint, coords: [*c]IntFixed) ErrorInt {
        return C.FT_Set_MM_Blend_Coordinates(@ptrCast(@alignCast(self)), num_coords, @ptrCast(@alignCast(coords)));
    }

    pub fn get_mm_blend_coordinates(self: *FaceRec, num_coords: Uint, coords: [*c]IntFixed) ErrorInt {
        return C.FT_Get_MM_Blend_Coordinates(@ptrCast(@alignCast(self)), num_coords, @ptrCast(@alignCast(coords)));
    }

    pub fn set_var_blend_coordinates(self: *FaceRec, num_coords: Uint, coords: [*c]IntFixed) ErrorInt {
        return C.FT_Set_Var_Blend_Coordinates(@ptrCast(@alignCast(self)), num_coords, @ptrCast(@alignCast(coords)));
    }

    pub fn get_var_blend_coordinates(self: *FaceRec, num_coords: Uint, coords: [*c]IntFixed) ErrorInt {
        return C.FT_Get_Var_Blend_Coordinates(@ptrCast(@alignCast(self)), num_coords, @ptrCast(@alignCast(coords)));
    }

    pub fn set_mm_weight_vector(self: *FaceRec, len: Uint, weightvector: [*c]IntFixed) ErrorInt {
        return C.FT_Set_MM_WeightVector(@ptrCast(@alignCast(self)), len, @ptrCast(@alignCast(weightvector)));
    }

    pub fn get_mm_weight_vector(self: *FaceRec, len: [*c]Uint, weightvector: [*c]IntFixed) ErrorInt {
        return C.FT_Get_MM_WeightVector(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(len)), @ptrCast(@alignCast(weightvector)));
    }

    pub fn set_named_instance(self: *FaceRec, instance_index: Uint) ErrorInt {
        return C.FT_Set_Named_Instance(@ptrCast(@alignCast(self)), instance_index);
    }

    pub fn get_default_named_instance(self: *FaceRec, instance_index: [*c]Uint) ErrorInt {
        return C.FT_Get_Default_Named_Instance(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(instance_index)));
    }

    pub fn open_type_validate(self: *FaceRec, validation_flags: Uint, base_table: [*c]Bytes, gdef_table: [*c]Bytes, gpos_table: [*c]Bytes, gsub_table: [*c]Bytes, jstf_table: [*c]Bytes) ErrorInt {
        return C.FT_OpenType_Validate(@ptrCast(@alignCast(self)), validation_flags, @ptrCast(@alignCast(base_table)), @ptrCast(@alignCast(gdef_table)), @ptrCast(@alignCast(gpos_table)), @ptrCast(@alignCast(gsub_table)), @ptrCast(@alignCast(jstf_table)));
    }

    pub fn open_type_free(self: *FaceRec, table: Bytes) void {
        C.FT_OpenType_Free(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(table)));
    }

    pub fn get_pfr_metrics(self: *FaceRec, aoutline_resolution: [*c]Uint, ametrics_resolution: [*c]Uint, ametrics_x_scale: [*c]IntFixed, ametrics_y_scale: [*c]IntFixed) ErrorInt {
        return C.FT_Get_PFR_Metrics(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(aoutline_resolution)), @ptrCast(@alignCast(ametrics_resolution)), @ptrCast(@alignCast(ametrics_x_scale)), @ptrCast(@alignCast(ametrics_y_scale)));
    }

    pub fn get_pfr_kerning(self: *FaceRec, left: Uint, right: Uint, avector: [*c]Vector) ErrorInt {
        return C.FT_Get_PFR_Kerning(@ptrCast(@alignCast(self)), left, right, @ptrCast(@alignCast(avector)));
    }

    pub fn get_pfr_advance(self: *FaceRec, gindex: Uint, aadvance: [*c]IntPos) ErrorInt {
        return C.FT_Get_PFR_Advance(@ptrCast(@alignCast(self)), gindex, @ptrCast(@alignCast(aadvance)));
    }

    pub fn get_sfnt_name_count(self: *FaceRec) Uint {
        return C.FT_Get_Sfnt_Name_Count(@ptrCast(@alignCast(self)));
    }

    pub fn get_sfnt_name(self: *FaceRec, idx: Uint, aname: [*c]FT_SfntName) ErrorInt {
        return C.FT_Get_Sfnt_Name(@ptrCast(@alignCast(self)), idx, @ptrCast(@alignCast(aname)));
    }

    pub fn get_sfnt_lang_tag(self: *FaceRec, lang_id: Uint, alang_tag: [*c]FT_SfntLangTag) ErrorInt {
        return C.FT_Get_Sfnt_LangTag(@ptrCast(@alignCast(self)), lang_id, @ptrCast(@alignCast(alang_tag)));
    }

    pub fn new_size(self: *FaceRec, size: [*c]Size) ErrorInt {
        return C.FT_New_Size(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(size)));
    }

    pub fn get_sfnt_table(self: *FaceRec, tag: SfntTag) ?*anyopaque {
        return C.FT_Get_Sfnt_Table(@ptrCast(@alignCast(self)), tag.to_c());
    }

    pub fn load_sfnt_table(self: *FaceRec, tag: UintLong, offset: IntLong, buffer: [*c]Byte, length: [*c]UintLong) ErrorInt {
        return C.FT_Load_Sfnt_Table(@ptrCast(@alignCast(self)), tag, offset, @ptrCast(@alignCast(buffer)), @ptrCast(@alignCast(length)));
    }

    pub fn sfnt_table_info(self: *FaceRec, table_index: Uint, tag: [*c]UintLong, length: [*c]UintLong) ErrorInt {
        return C.FT_Sfnt_Table_Info(@ptrCast(@alignCast(self)), table_index, @ptrCast(@alignCast(tag)), @ptrCast(@alignCast(length)));
    }

    pub fn get_winfnt_header(self: *FaceRec, aheader: [*c]WinFNTHeaderRec) ErrorInt {
        return C.FT_Get_WinFNT_Header(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(aheader)));
    }
};

pub const Parameter = extern struct {
    tag: UintLong,
    data: OpqPointer,

    pub const to_c = c_non_opaque_conversions(Parameter, C.struct_FT_Parameter_).to_c;
    pub const from_c = c_non_opaque_conversions(Parameter, C.struct_FT_Parameter_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Parameter, C.struct_FT_Parameter_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Parameter, C.struct_FT_Parameter_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Parameter, C.struct_FT_Parameter_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Parameter, C.struct_FT_Parameter_).from_c_ptr_const;
};

pub const OpenArgs = extern struct {
    flags: Uint,
    memory_base: [*c]const Byte,
    memory_size: IntLong,
    pathname: [*c]CharU,
    stream: Stream,
    driver: Module,
    num_params: Int,
    params: [*c]Parameter,

    pub const to_c = c_non_opaque_conversions(OpenArgs, C.struct_FT_Open_Args_).to_c;
    pub const from_c = c_non_opaque_conversions(OpenArgs, C.struct_FT_Open_Args_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(OpenArgs, C.struct_FT_Open_Args_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(OpenArgs, C.struct_FT_Open_Args_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(OpenArgs, C.struct_FT_Open_Args_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(OpenArgs, C.struct_FT_Open_Args_).from_c_ptr_const;
};

pub const SizeRequestRec = extern struct {
    type: SizeRequestType,
    width: IntLong,
    height: IntLong,
    horiResolution: Uint,
    vertResolution: Uint,

    pub const to_c = c_non_opaque_conversions(SizeRequestRec, C.struct_FT_Size_RequestRec_).to_c;
    pub const from_c = c_non_opaque_conversions(SizeRequestRec, C.struct_FT_Size_RequestRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(SizeRequestRec, C.struct_FT_Size_RequestRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(SizeRequestRec, C.struct_FT_Size_RequestRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(SizeRequestRec, C.struct_FT_Size_RequestRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(SizeRequestRec, C.struct_FT_Size_RequestRec_).from_c_ptr_const;
};

pub const BDFPropertyRecUnion = extern union {
    atom: [*c]const u8,
    integer: Int32,
    cardinal: UInt32,
};

pub const BDFPropertyRec = extern struct {
    type: PropertyType,
    data: BDFPropertyRecUnion,

    pub const to_c = c_non_opaque_conversions(BDFPropertyRec, C.struct_BDF_PropertyRec_).to_c;
    pub const from_c = c_non_opaque_conversions(BDFPropertyRec, C.struct_BDF_PropertyRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(BDFPropertyRec, C.struct_BDF_PropertyRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(BDFPropertyRec, C.struct_BDF_PropertyRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(BDFPropertyRec, C.struct_BDF_PropertyRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(BDFPropertyRec, C.struct_BDF_PropertyRec_).from_c_ptr_const;
};

pub const Color = extern struct {
    blue: Byte,
    green: Byte,
    red: Byte,
    alpha: Byte,

    pub const to_c = c_non_opaque_conversions(Color, C.struct_FT_Color_).to_c;
    pub const from_c = c_non_opaque_conversions(Color, C.struct_FT_Color_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Color, C.struct_FT_Color_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Color, C.struct_FT_Color_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Color, C.struct_FT_Color_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Color, C.struct_FT_Color_).from_c_ptr_const;
};

pub const PaletteData = extern struct {
    num_palettes: UIntShort,
    palette_name_ids: [*c]const UIntShort,
    palette_flags: [*c]const UIntShort,
    num_palette_entries: UIntShort,
    palette_entry_name_ids: [*c]const UIntShort,

    pub const to_c = c_non_opaque_conversions(PaletteData, C.struct_FT_Palette_Data_).to_c;
    pub const from_c = c_non_opaque_conversions(PaletteData, C.struct_FT_Palette_Data_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaletteData, C.struct_FT_Palette_Data_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaletteData, C.struct_FT_Palette_Data_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaletteData, C.struct_FT_Palette_Data_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaletteData, C.struct_FT_Palette_Data_).from_c_ptr_const;
};

pub const LayerIterator = extern struct {
    num_layers: Uint,
    layer: Uint,
    p: [*c]Byte,

    pub const to_c = c_non_opaque_conversions(LayerIterator, C.struct_FT_LayerIterator_).to_c;
    pub const from_c = c_non_opaque_conversions(LayerIterator, C.struct_FT_LayerIterator_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(LayerIterator, C.struct_FT_LayerIterator_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(LayerIterator, C.struct_FT_LayerIterator_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(LayerIterator, C.struct_FT_LayerIterator_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(LayerIterator, C.struct_FT_LayerIterator_).from_c_ptr_const;
};

pub const ColorStopIterator = extern struct {
    num_color_stops: Uint,
    current_color_stop: Uint,
    p: [*c]Byte,
    read_variable: IntBool,

    pub const to_c = c_non_opaque_conversions(ColorStopIterator, C.struct_FT_ColorStopIterator_).to_c;
    pub const from_c = c_non_opaque_conversions(ColorStopIterator, C.struct_FT_ColorStopIterator_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ColorStopIterator, C.struct_FT_ColorStopIterator_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ColorStopIterator, C.struct_FT_ColorStopIterator_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ColorStopIterator, C.struct_FT_ColorStopIterator_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ColorStopIterator, C.struct_FT_ColorStopIterator_).from_c_ptr_const;
};

pub const ColorIndex = extern struct {
    palette_index: UInt16,
    alpha: F2Dot14,

    pub const to_c = c_non_opaque_conversions(ColorIndex, C.struct_FT_ColorIndex_).to_c;
    pub const from_c = c_non_opaque_conversions(ColorIndex, C.struct_FT_ColorIndex_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ColorIndex, C.struct_FT_ColorIndex_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ColorIndex, C.struct_FT_ColorIndex_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ColorIndex, C.struct_FT_ColorIndex_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ColorIndex, C.struct_FT_ColorIndex_).from_c_ptr_const;
};

pub const ColorStop = extern struct {
    stop_offset: IntFixed,
    color: ColorIndex,

    pub const to_c = c_non_opaque_conversions(ColorStop, C.struct_FT_ColorStop_).to_c;
    pub const from_c = c_non_opaque_conversions(ColorStop, C.struct_FT_ColorStop_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ColorStop, C.struct_FT_ColorStop_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ColorStop, C.struct_FT_ColorStop_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ColorStop, C.struct_FT_ColorStop_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ColorStop, C.struct_FT_ColorStop_).from_c_ptr_const;
};

pub const ColorLine = extern struct {
    extend: PaintExtend,
    color_stop_iterator: ColorStopIterator,

    pub const to_c = c_non_opaque_conversions(ColorLine, C.struct_FT_ColorLine_).to_c;
    pub const from_c = c_non_opaque_conversions(ColorLine, C.struct_FT_ColorLine_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ColorLine, C.struct_FT_ColorLine_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ColorLine, C.struct_FT_ColorLine_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ColorLine, C.struct_FT_ColorLine_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ColorLine, C.struct_FT_ColorLine_).from_c_ptr_const;
};

pub const Affine_23 = extern struct {
    xx: IntFixed,
    xy: IntFixed,
    dx: IntFixed,
    yx: IntFixed,
    yy: IntFixed,
    dy: IntFixed,

    pub const to_c = c_non_opaque_conversions(Affine_23, C.struct_FT_Affine_23_).to_c;
    pub const from_c = c_non_opaque_conversions(Affine_23, C.struct_FT_Affine_23_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Affine_23, C.struct_FT_Affine_23_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Affine_23, C.struct_FT_Affine_23_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Affine_23, C.struct_FT_Affine_23_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Affine_23, C.struct_FT_Affine_23_).from_c_ptr_const;
};

pub const OpaquePaint = extern struct {
    p: [*c]Byte,
    insert_root_transform: IntBool,

    pub const to_c = c_non_opaque_conversions(OpaquePaint, C.struct_FT_Opaque_Paint_).to_c;
    pub const from_c = c_non_opaque_conversions(OpaquePaint, C.struct_FT_Opaque_Paint_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(OpaquePaint, C.struct_FT_Opaque_Paint_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(OpaquePaint, C.struct_FT_Opaque_Paint_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(OpaquePaint, C.struct_FT_Opaque_Paint_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(OpaquePaint, C.struct_FT_Opaque_Paint_).from_c_ptr_const;
};

pub const PaintColrLayers = extern struct {
    layer_iterator: LayerIterator,

    pub const to_c = c_non_opaque_conversions(PaintColrLayers, C.struct_FT_PaintColrLayers_).to_c;
    pub const from_c = c_non_opaque_conversions(PaintColrLayers, C.struct_FT_PaintColrLayers_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaintColrLayers, C.struct_FT_PaintColrLayers_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaintColrLayers, C.struct_FT_PaintColrLayers_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaintColrLayers, C.struct_FT_PaintColrLayers_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaintColrLayers, C.struct_FT_PaintColrLayers_).from_c_ptr_const;
};

pub const PaintSolid = extern struct {
    color: ColorIndex,

    pub const to_c = c_non_opaque_conversions(PaintSolid, C.struct_FT_PaintSolid_).to_c;
    pub const from_c = c_non_opaque_conversions(PaintSolid, C.struct_FT_PaintSolid_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaintSolid, C.struct_FT_PaintSolid_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaintSolid, C.struct_FT_PaintSolid_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaintSolid, C.struct_FT_PaintSolid_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaintSolid, C.struct_FT_PaintSolid_).from_c_ptr_const;
};

pub const PaintLinearGradient = extern struct {
    colorline: ColorLine,
    p0: Vector,
    p1: Vector,
    p2: Vector,

    pub const to_c = c_non_opaque_conversions(PaintLinearGradient, C.struct_FT_PaintLinearGradient_).to_c;
    pub const from_c = c_non_opaque_conversions(PaintLinearGradient, C.struct_FT_PaintLinearGradient_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaintLinearGradient, C.struct_FT_PaintLinearGradient_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaintLinearGradient, C.struct_FT_PaintLinearGradient_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaintLinearGradient, C.struct_FT_PaintLinearGradient_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaintLinearGradient, C.struct_FT_PaintLinearGradient_).from_c_ptr_const;
};

pub const PaintRadialGradient = extern struct {
    colorline: ColorLine,
    c0: Vector,
    r0: IntPos,
    c1: Vector,
    r1: IntPos,

    pub const to_c = c_non_opaque_conversions(PaintRadialGradient, C.struct_FT_PaintRadialGradient_).to_c;
    pub const from_c = c_non_opaque_conversions(PaintRadialGradient, C.struct_FT_PaintRadialGradient_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaintRadialGradient, C.struct_FT_PaintRadialGradient_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaintRadialGradient, C.struct_FT_PaintRadialGradient_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaintRadialGradient, C.struct_FT_PaintRadialGradient_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaintRadialGradient, C.struct_FT_PaintRadialGradient_).from_c_ptr_const;
};

pub const PaintSweepGradient = extern struct {
    colorline: ColorLine,
    center: Vector,
    start_angle: IntFixed,
    end_angle: IntFixed,

    pub const to_c = c_non_opaque_conversions(PaintSweepGradient, C.struct_FT_PaintSweepGradient_).to_c;
    pub const from_c = c_non_opaque_conversions(PaintSweepGradient, C.struct_FT_PaintSweepGradient_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaintSweepGradient, C.struct_FT_PaintSweepGradient_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaintSweepGradient, C.struct_FT_PaintSweepGradient_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaintSweepGradient, C.struct_FT_PaintSweepGradient_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaintSweepGradient, C.struct_FT_PaintSweepGradient_).from_c_ptr_const;
};

pub const PaintGlyph = extern struct {
    paint: OpaquePaint,
    glyphID: Uint,

    pub const to_c = c_non_opaque_conversions(PaintGlyph, C.struct_FT_PaintGlyph_).to_c;
    pub const from_c = c_non_opaque_conversions(PaintGlyph, C.struct_FT_PaintGlyph_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaintGlyph, C.struct_FT_PaintGlyph_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaintGlyph, C.struct_FT_PaintGlyph_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaintGlyph, C.struct_FT_PaintGlyph_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaintGlyph, C.struct_FT_PaintGlyph_).from_c_ptr_const;
};

pub const PaintColrGlyph = extern struct {
    glyphID: Uint,

    pub const to_c = c_non_opaque_conversions(PaintColrGlyph, C.struct_FT_PaintColrGlyph_).to_c;
    pub const from_c = c_non_opaque_conversions(PaintColrGlyph, C.struct_FT_PaintColrGlyph_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaintColrGlyph, C.struct_FT_PaintColrGlyph_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaintColrGlyph, C.struct_FT_PaintColrGlyph_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaintColrGlyph, C.struct_FT_PaintColrGlyph_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaintColrGlyph, C.struct_FT_PaintColrGlyph_).from_c_ptr_const;
};

pub const PaintTransform = extern struct {
    paint: OpaquePaint,
    affine: Affine_23,

    pub const to_c = c_non_opaque_conversions(PaintTransform, C.struct_FT_PaintTransform_).to_c;
    pub const from_c = c_non_opaque_conversions(PaintTransform, C.struct_FT_PaintTransform_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaintTransform, C.struct_FT_PaintTransform_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaintTransform, C.struct_FT_PaintTransform_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaintTransform, C.struct_FT_PaintTransform_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaintTransform, C.struct_FT_PaintTransform_).from_c_ptr_const;
};

pub const FT_PaintTranslate = extern struct {
    paint: OpaquePaint,
    dx: IntFixed,
    dy: IntFixed,

    pub const to_c = c_non_opaque_conversions(FT_PaintTranslate, C.struct_FT_PaintTranslate_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_PaintTranslate, C.struct_FT_PaintTranslate_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_PaintTranslate, C.struct_FT_PaintTranslate_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_PaintTranslate, C.struct_FT_PaintTranslate_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_PaintTranslate, C.struct_FT_PaintTranslate_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_PaintTranslate, C.struct_FT_PaintTranslate_).from_c_ptr_const;
};

pub const FT_PaintScale = extern struct {
    paint: OpaquePaint,
    scale_x: IntFixed,
    scale_y: IntFixed,
    center_x: IntFixed,
    center_y: IntFixed,

    pub const to_c = c_non_opaque_conversions(FT_PaintScale, C.struct_FT_PaintScale_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_PaintScale, C.struct_FT_PaintScale_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_PaintScale, C.struct_FT_PaintScale_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_PaintScale, C.struct_FT_PaintScale_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_PaintScale, C.struct_FT_PaintScale_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_PaintScale, C.struct_FT_PaintScale_).from_c_ptr_const;
};

pub const FT_PaintRotate = extern struct {
    paint: OpaquePaint,
    angle: IntFixed,
    center_x: IntFixed,
    center_y: IntFixed,

    pub const to_c = c_non_opaque_conversions(FT_PaintRotate, C.struct_FT_PaintRotate_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_PaintRotate, C.struct_FT_PaintRotate_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_PaintRotate, C.struct_FT_PaintRotate_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_PaintRotate, C.struct_FT_PaintRotate_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_PaintRotate, C.struct_FT_PaintRotate_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_PaintRotate, C.struct_FT_PaintRotate_).from_c_ptr_const;
};

pub const FT_PaintSkew = extern struct {
    paint: OpaquePaint,
    x_skew_angle: IntFixed,
    y_skew_angle: IntFixed,
    center_x: IntFixed,
    center_y: IntFixed,

    pub const to_c = c_non_opaque_conversions(FT_PaintSkew, C.struct_FT_PaintSkew_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_PaintSkew, C.struct_FT_PaintSkew_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_PaintSkew, C.struct_FT_PaintSkew_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_PaintSkew, C.struct_FT_PaintSkew_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_PaintSkew, C.struct_FT_PaintSkew_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_PaintSkew, C.struct_FT_PaintSkew_).from_c_ptr_const;
};

pub const FT_PaintComposite = extern struct {
    source_paint: OpaquePaint,
    composite_mode: CompositeMode,
    backdrop_paint: OpaquePaint,

    pub const to_c = c_non_opaque_conversions(FT_PaintComposite, C.struct_FT_PaintComposite_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_PaintComposite, C.struct_FT_PaintComposite_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_PaintComposite, C.struct_FT_PaintComposite_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_PaintComposite, C.struct_FT_PaintComposite_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_PaintComposite, C.struct_FT_PaintComposite_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_PaintComposite, C.struct_FT_PaintComposite_).from_c_ptr_const;
};

pub const FT_COLR_Paint_U = extern union {
    colr_layers: PaintColrLayers,
    glyph: PaintGlyph,
    solid: PaintSolid,
    linear_gradient: PaintLinearGradient,
    radial_gradient: PaintRadialGradient,
    sweep_gradient: PaintSweepGradient,
    transform: PaintTransform,
    translate: FT_PaintTranslate,
    scale: FT_PaintScale,
    rotate: FT_PaintRotate,
    skew: FT_PaintSkew,
    composite: FT_PaintComposite,
    colr_glyph: PaintColrGlyph,
};

pub const FT_COLR_Paint = extern struct {
    format: PaintFormat,
    u: FT_COLR_Paint_U,

    pub const to_c = c_non_opaque_conversions(FT_COLR_Paint, C.struct_FT_COLR_Paint_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_COLR_Paint, C.struct_FT_COLR_Paint_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_COLR_Paint, C.struct_FT_COLR_Paint_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_COLR_Paint, C.struct_FT_COLR_Paint_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_COLR_Paint, C.struct_FT_COLR_Paint_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_COLR_Paint, C.struct_FT_COLR_Paint_).from_c_ptr_const;
};

pub const FT_ClipBox = extern struct {
    bottom_left: Vector,
    top_left: Vector,
    top_right: Vector,
    bottom_right: Vector,

    pub const to_c = c_non_opaque_conversions(FT_ClipBox, C.struct_FT_ClipBox_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_ClipBox, C.struct_FT_ClipBox_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_ClipBox, C.struct_FT_ClipBox_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_ClipBox, C.struct_FT_ClipBox_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_ClipBox, C.struct_FT_ClipBox_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_ClipBox, C.struct_FT_ClipBox_).from_c_ptr_const;
};

pub const GlyphRec = extern struct {
    library: Library,
    clazz: [*c]const FT_Glyph_Class,
    format: GlyphFormat,
    advance: Vector,

    pub const to_c = c_non_opaque_conversions(GlyphRec, C.struct_FT_GlyphRec_).to_c;
    pub const from_c = c_non_opaque_conversions(GlyphRec, C.struct_FT_GlyphRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(GlyphRec, C.struct_FT_GlyphRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GlyphRec, C.struct_FT_GlyphRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GlyphRec, C.struct_FT_GlyphRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GlyphRec, C.struct_FT_GlyphRec_).from_c_ptr_const;

    pub fn copy(self: *GlyphRec, target: [*c]Glyph) ErrorInt {
        return C.FT_Glyph_Copy(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(target)));
    }

    pub fn transform(self: *GlyphRec, matrix: [*c]const Matrix, delta: [*c]const Vector) ErrorInt {
        return C.FT_Glyph_Transform(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(matrix)), @ptrCast(@alignCast(delta)));
    }

    pub fn get_cbox(self: *GlyphRec, bbox_mode: GlyphBBoxMode, acbox: [*c]BBox) void {
        C.FT_Glyph_Get_CBox(@ptrCast(@alignCast(self)), bbox_mode.to_c(), @ptrCast(@alignCast(acbox)));
    }

    pub fn done_glyph(self: *GlyphRec) void {
        C.FT_Done_Glyph(@ptrCast(@alignCast(self)));
    }
};

pub const FT_Glyph_Class = extern struct {
    glyph_size: IntLong,
    glyph_format: GlyphFormat,
    glyph_init: GlyphInitFunc,
    glyph_done: GlyphDoneFunc,
    glyph_copy: GlyphCopyFunc,
    glyph_transform: GlyphTransformFunc,
    glyph_bbox: GlyphGetBBoxFunc,
    glyph_prepare: GlyphPrepareFunc,

    pub const to_c = c_non_opaque_conversions(FT_Glyph_Class, C.struct_FT_Glyph_Class_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_Glyph_Class, C.struct_FT_Glyph_Class_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_Glyph_Class, C.struct_FT_Glyph_Class_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_Glyph_Class, C.struct_FT_Glyph_Class_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_Glyph_Class, C.struct_FT_Glyph_Class_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_Glyph_Class, C.struct_FT_Glyph_Class_).from_c_ptr_const;
};

pub const BitmapGlyphRec = extern struct {
    root: GlyphRec,
    left: Int,
    top: Int,
    bitmap: Bitmap,

    pub const to_c = c_non_opaque_conversions(BitmapGlyphRec, C.struct_FT_BitmapGlyphRec_).to_c;
    pub const from_c = c_non_opaque_conversions(BitmapGlyphRec, C.struct_FT_BitmapGlyphRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(BitmapGlyphRec, C.struct_FT_BitmapGlyphRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(BitmapGlyphRec, C.struct_FT_BitmapGlyphRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(BitmapGlyphRec, C.struct_FT_BitmapGlyphRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(BitmapGlyphRec, C.struct_FT_BitmapGlyphRec_).from_c_ptr_const;
};

pub const OutlineGlyphRec = extern struct {
    root: GlyphRec,
    outline: Outline,

    pub const to_c = c_non_opaque_conversions(OutlineGlyphRec, C.struct_FT_OutlineGlyphRec_).to_c;
    pub const from_c = c_non_opaque_conversions(OutlineGlyphRec, C.struct_FT_OutlineGlyphRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(OutlineGlyphRec, C.struct_FT_OutlineGlyphRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(OutlineGlyphRec, C.struct_FT_OutlineGlyphRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(OutlineGlyphRec, C.struct_FT_OutlineGlyphRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(OutlineGlyphRec, C.struct_FT_OutlineGlyphRec_).from_c_ptr_const;
};

pub const SvgGlyphRec = extern struct {
    root: GlyphRec,
    svg_document: [*c]Byte,
    svg_document_length: UintLong,
    glyph_index: Uint,
    metrics: SizeMetrics,
    units_per_EM: UIntShort,
    start_glyph_id: UIntShort,
    end_glyph_id: UIntShort,
    transform: Matrix,
    delta: Vector,

    pub const to_c = c_non_opaque_conversions(SvgGlyphRec, C.struct_FT_SvgGlyphRec_).to_c;
    pub const from_c = c_non_opaque_conversions(SvgGlyphRec, C.struct_FT_SvgGlyphRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(SvgGlyphRec, C.struct_FT_SvgGlyphRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(SvgGlyphRec, C.struct_FT_SvgGlyphRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(SvgGlyphRec, C.struct_FT_SvgGlyphRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(SvgGlyphRec, C.struct_FT_SvgGlyphRec_).from_c_ptr_const;
};

pub const ManagerRec = opaque {
    pub const to_c = c_opaque_conversions(ManagerRec, C.struct_FTC_ManagerRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(ManagerRec, C.struct_FTC_ManagerRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(ManagerRec, C.struct_FTC_ManagerRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(ManagerRec, C.struct_FTC_ManagerRec_).from_c_ptr;

    pub fn reset(self: *ManagerRec) void {
        C.FTC_Manager_Reset(@ptrCast(@alignCast(self)));
    }

    pub fn done(self: *ManagerRec) void {
        C.FTC_Manager_Done(@ptrCast(@alignCast(self)));
    }

    pub fn lookup_face(self: *ManagerRec, face_id: FaceID, aface: [*c]Face) ErrorInt {
        return C.FTC_Manager_LookupFace(@ptrCast(@alignCast(self)), face_id, @ptrCast(@alignCast(aface)));
    }

    pub fn lookup_size(self: *ManagerRec, scaler: Scaler, asize: [*c]Size) ErrorInt {
        return C.FTC_Manager_LookupSize(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(scaler)), @ptrCast(@alignCast(asize)));
    }

    pub fn remove_face_id(self: *ManagerRec, face_id: FaceID) void {
        C.FTC_Manager_RemoveFaceID(@ptrCast(@alignCast(self)), face_id);
    }

    pub fn cmap_cache_new(self: *ManagerRec, acache: [*c]CMapCache) ErrorInt {
        return C.FTC_CMapCache_New(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(acache)));
    }

    pub fn image_cache_new(self: *ManagerRec, acache: [*c]ImageCache) ErrorInt {
        return C.FTC_ImageCache_New(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(acache)));
    }

    pub fn sbit_cache_new(self: *ManagerRec, acache: [*c]SBitCache) ErrorInt {
        return C.FTC_SBitCache_New(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(acache)));
    }
};

pub const NodeRec = opaque {
    pub const to_c = c_opaque_conversions(NodeRec, C.struct_FTC_NodeRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(NodeRec, C.struct_FTC_NodeRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(NodeRec, C.struct_FTC_NodeRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(NodeRec, C.struct_FTC_NodeRec_).from_c_ptr;

    pub fn unref(self: *NodeRec, manager: Manager) void {
        C.FTC_Node_Unref(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(manager)));
    }
};

pub const ScalerRec = extern struct {
    face_id: FaceID,
    width: Uint,
    height: Uint,
    pixel: Int,
    x_res: Uint,
    y_res: Uint,

    pub const to_c = c_non_opaque_conversions(ScalerRec, C.struct_FTC_ScalerRec_).to_c;
    pub const from_c = c_non_opaque_conversions(ScalerRec, C.struct_FTC_ScalerRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ScalerRec, C.struct_FTC_ScalerRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ScalerRec, C.struct_FTC_ScalerRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ScalerRec, C.struct_FTC_ScalerRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ScalerRec, C.struct_FTC_ScalerRec_).from_c_ptr_const;
};

pub const CMapCacheRec = opaque {
    pub const to_c = c_opaque_conversions(CMapCacheRec, C.struct_FTC_CMapCacheRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(CMapCacheRec, C.struct_FTC_CMapCacheRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(CMapCacheRec, C.struct_FTC_CMapCacheRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(CMapCacheRec, C.struct_FTC_CMapCacheRec_).from_c_ptr;

    pub fn lookup(self: *CMapCacheRec, face_id: FaceID, cmap_index: Int, char_code: UInt32) Uint {
        return C.FTC_CMapCache_Lookup(@ptrCast(@alignCast(self)), face_id, cmap_index, char_code);
    }
};

pub const ImageTypeRec = extern struct {
    face_id: FaceID,
    width: Uint,
    height: Uint,
    flags: Int32,

    pub const to_c = c_non_opaque_conversions(ImageTypeRec, C.struct_FTC_ImageTypeRec_).to_c;
    pub const from_c = c_non_opaque_conversions(ImageTypeRec, C.struct_FTC_ImageTypeRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ImageTypeRec, C.struct_FTC_ImageTypeRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ImageTypeRec, C.struct_FTC_ImageTypeRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ImageTypeRec, C.struct_FTC_ImageTypeRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ImageTypeRec, C.struct_FTC_ImageTypeRec_).from_c_ptr_const;
};

pub const ImageCacheRec = opaque {
    pub const to_c = c_opaque_conversions(ImageCacheRec, C.struct_FTC_ImageCacheRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(ImageCacheRec, C.struct_FTC_ImageCacheRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(ImageCacheRec, C.struct_FTC_ImageCacheRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(ImageCacheRec, C.struct_FTC_ImageCacheRec_).from_c_ptr;

    pub fn lookup(self: *ImageCacheRec, image_type: ImageType, gindex: Uint, aglyph: [*c]Glyph, anode: [*c]Node) ErrorInt {
        return C.FTC_ImageCache_Lookup(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(image_type)), gindex, @ptrCast(@alignCast(aglyph)), @ptrCast(@alignCast(anode)));
    }

    pub fn lookup_scaler(self: *ImageCacheRec, scaler: Scaler, load_flags: UintLong, gindex: Uint, aglyph: [*c]Glyph, anode: [*c]Node) ErrorInt {
        return C.FTC_ImageCache_LookupScaler(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(scaler)), load_flags, gindex, @ptrCast(@alignCast(aglyph)), @ptrCast(@alignCast(anode)));
    }
};

pub const SBitRec = extern struct {
    width: Byte,
    height: Byte,
    left: CharI,
    top: CharI,
    format: Byte,
    max_grays: Byte,
    pitch: IntShort,
    xadvance: CharI,
    yadvance: CharI,
    buffer: [*c]Byte,

    pub const to_c = c_non_opaque_conversions(SBitRec, C.struct_FTC_SBitRec_).to_c;
    pub const from_c = c_non_opaque_conversions(SBitRec, C.struct_FTC_SBitRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(SBitRec, C.struct_FTC_SBitRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(SBitRec, C.struct_FTC_SBitRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(SBitRec, C.struct_FTC_SBitRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(SBitRec, C.struct_FTC_SBitRec_).from_c_ptr_const;
};

pub const SBitCacheRec = opaque {
    pub const to_c = c_opaque_conversions(SBitCacheRec, C.struct_FTC_SBitCacheRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(SBitCacheRec, C.struct_FTC_SBitCacheRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(SBitCacheRec, C.struct_FTC_SBitCacheRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(SBitCacheRec, C.struct_FTC_SBitCacheRec_).from_c_ptr;

    pub fn lookup(self: *SBitCacheRec, image_type: ImageType, gindex: Uint, sbit: [*c]SBit, anode: [*c]Node) ErrorInt {
        return C.FTC_SBitCache_Lookup(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(image_type)), gindex, @ptrCast(@alignCast(sbit)), @ptrCast(@alignCast(anode)));
    }

    pub fn lookup_scaler(self: *SBitCacheRec, scaler: Scaler, load_flags: UintLong, gindex: Uint, sbit: [*c]SBit, anode: [*c]Node) ErrorInt {
        return C.FTC_SBitCache_LookupScaler(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(scaler)), load_flags, gindex, @ptrCast(@alignCast(sbit)), @ptrCast(@alignCast(anode)));
    }
};

pub const FT_Prop_GlyphToScriptMap = extern struct {
    face: Face,
    map: [*c]UIntShort,

    pub const to_c = c_non_opaque_conversions(FT_Prop_GlyphToScriptMap, C.struct_FT_Prop_GlyphToScriptMap_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_Prop_GlyphToScriptMap, C.struct_FT_Prop_GlyphToScriptMap_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_Prop_GlyphToScriptMap, C.struct_FT_Prop_GlyphToScriptMap_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_Prop_GlyphToScriptMap, C.struct_FT_Prop_GlyphToScriptMap_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_Prop_GlyphToScriptMap, C.struct_FT_Prop_GlyphToScriptMap_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_Prop_GlyphToScriptMap, C.struct_FT_Prop_GlyphToScriptMap_).from_c_ptr_const;
};

pub const FT_Prop_IncreaseXHeight = extern struct {
    face: Face,
    limit: Uint,

    pub const to_c = c_non_opaque_conversions(FT_Prop_IncreaseXHeight, C.struct_FT_Prop_IncreaseXHeight_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_Prop_IncreaseXHeight, C.struct_FT_Prop_IncreaseXHeight_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_Prop_IncreaseXHeight, C.struct_FT_Prop_IncreaseXHeight_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_Prop_IncreaseXHeight, C.struct_FT_Prop_IncreaseXHeight_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_Prop_IncreaseXHeight, C.struct_FT_Prop_IncreaseXHeight_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_Prop_IncreaseXHeight, C.struct_FT_Prop_IncreaseXHeight_).from_c_ptr_const;
};

pub const FT_MM_Axis = extern struct {
    name: [*c]CharU,
    minimum: IntLong,
    maximum: IntLong,

    pub const to_c = c_non_opaque_conversions(FT_MM_Axis, C.struct_FT_MM_Axis_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_MM_Axis, C.struct_FT_MM_Axis_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_MM_Axis, C.struct_FT_MM_Axis_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_MM_Axis, C.struct_FT_MM_Axis_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_MM_Axis, C.struct_FT_MM_Axis_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_MM_Axis, C.struct_FT_MM_Axis_).from_c_ptr_const;
};

pub const FT_Multi_Master = extern struct {
    num_axis: Uint,
    num_designs: Uint,
    axis: [4]FT_MM_Axis,

    pub const to_c = c_non_opaque_conversions(FT_Multi_Master, C.struct_FT_Multi_Master_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_Multi_Master, C.struct_FT_Multi_Master_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_Multi_Master, C.struct_FT_Multi_Master_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_Multi_Master, C.struct_FT_Multi_Master_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_Multi_Master, C.struct_FT_Multi_Master_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_Multi_Master, C.struct_FT_Multi_Master_).from_c_ptr_const;
};

pub const FT_Var_Axis = extern struct {
    name: [*c]CharU,
    minimum: IntFixed,
    def: IntFixed,
    maximum: IntFixed,
    tag: UintLong,
    strid: Uint,

    pub const to_c = c_non_opaque_conversions(FT_Var_Axis, C.struct_FT_Var_Axis_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_Var_Axis, C.struct_FT_Var_Axis_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_Var_Axis, C.struct_FT_Var_Axis_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_Var_Axis, C.struct_FT_Var_Axis_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_Var_Axis, C.struct_FT_Var_Axis_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_Var_Axis, C.struct_FT_Var_Axis_).from_c_ptr_const;
};

pub const FT_Var_Named_Style = extern struct {
    coords: [*c]IntFixed,
    strid: Uint,
    psid: Uint,

    pub const to_c = c_non_opaque_conversions(FT_Var_Named_Style, C.struct_FT_Var_Named_Style_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_Var_Named_Style, C.struct_FT_Var_Named_Style_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_Var_Named_Style, C.struct_FT_Var_Named_Style_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_Var_Named_Style, C.struct_FT_Var_Named_Style_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_Var_Named_Style, C.struct_FT_Var_Named_Style_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_Var_Named_Style, C.struct_FT_Var_Named_Style_).from_c_ptr_const;
};

pub const FT_MM_Var = extern struct {
    num_axis: Uint,
    num_designs: Uint,
    num_namedstyles: Uint,
    axis: [*c]FT_Var_Axis,
    namedstyle: [*c]FT_Var_Named_Style,

    pub const to_c = c_non_opaque_conversions(FT_MM_Var, C.struct_FT_MM_Var_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_MM_Var, C.struct_FT_MM_Var_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_MM_Var, C.struct_FT_MM_Var_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_MM_Var, C.struct_FT_MM_Var_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_MM_Var, C.struct_FT_MM_Var_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_MM_Var, C.struct_FT_MM_Var_).from_c_ptr_const;

    pub fn get_var_axis_flags(self: *FT_MM_Var, axis_index: Uint, flags: [*c]Uint) ErrorInt {
        return C.FT_Get_Var_Axis_Flags(@ptrCast(@alignCast(self)), axis_index, @ptrCast(@alignCast(flags)));
    }
};

pub const FT_Module_Class = extern struct {
    module_flags: UintLong,
    module_size: IntLong,
    module_name: [*c]const CharU,
    module_version: IntFixed,
    module_requires: IntFixed,
    module_interface: ?*const anyopaque,
    module_init: ModuleConstructor,
    module_done: ModuleDestructor,
    get_interface: ModuleRequester,

    pub const to_c = c_non_opaque_conversions(FT_Module_Class, C.struct_FT_Module_Class_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_Module_Class, C.struct_FT_Module_Class_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_Module_Class, C.struct_FT_Module_Class_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_Module_Class, C.struct_FT_Module_Class_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_Module_Class, C.struct_FT_Module_Class_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_Module_Class, C.struct_FT_Module_Class_).from_c_ptr_const;
};

pub const FT_Renderer_Class = extern struct {
    root: FT_Module_Class,
    glyph_format: GlyphFormat,
    render_glyph: RendererRenderFunc,
    transform_glyph: RendererTransformFunc,
    get_glyph_cbox: RendererGetCBoxFunc,
    set_mode: RendererSetModeFunc,
    raster_class: [*c]const RasterFuncs,

    pub const to_c = c_non_opaque_conversions(FT_Renderer_Class, C.struct_FT_Renderer_Class_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_Renderer_Class, C.struct_FT_Renderer_Class_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_Renderer_Class, C.struct_FT_Renderer_Class_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_Renderer_Class, C.struct_FT_Renderer_Class_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_Renderer_Class, C.struct_FT_Renderer_Class_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_Renderer_Class, C.struct_FT_Renderer_Class_).from_c_ptr_const;
};

pub const FT_SfntName = extern struct {
    platform_id: UIntShort,
    encoding_id: UIntShort,
    language_id: UIntShort,
    name_id: UIntShort,
    string: [*c]Byte,
    string_len: Uint,

    pub const to_c = c_non_opaque_conversions(FT_SfntName, C.struct_FT_SfntName_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_SfntName, C.struct_FT_SfntName_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_SfntName, C.struct_FT_SfntName_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_SfntName, C.struct_FT_SfntName_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_SfntName, C.struct_FT_SfntName_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_SfntName, C.struct_FT_SfntName_).from_c_ptr_const;
};

pub const FT_SfntLangTag = extern struct {
    string: [*c]Byte,
    string_len: Uint,

    pub const to_c = c_non_opaque_conversions(FT_SfntLangTag, C.struct_FT_SfntLangTag_).to_c;
    pub const from_c = c_non_opaque_conversions(FT_SfntLangTag, C.struct_FT_SfntLangTag_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FT_SfntLangTag, C.struct_FT_SfntLangTag_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FT_SfntLangTag, C.struct_FT_SfntLangTag_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FT_SfntLangTag, C.struct_FT_SfntLangTag_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FT_SfntLangTag, C.struct_FT_SfntLangTag_).from_c_ptr_const;
};

pub const StrokerRec = opaque {
    pub const to_c = c_opaque_conversions(StrokerRec, C.struct_FT_StrokerRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(StrokerRec, C.struct_FT_StrokerRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(StrokerRec, C.struct_FT_StrokerRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(StrokerRec, C.struct_FT_StrokerRec_).from_c_ptr;

    pub fn set(self: *StrokerRec, radius: IntFixed, line_cap: StrokerLineCap, line_join: StrokerLineJoin, miter_limit: IntFixed) void {
        C.FT_Stroker_Set(@ptrCast(@alignCast(self)), radius, line_cap.to_c(), line_join.to_c(), miter_limit);
    }

    pub fn rewind(self: *StrokerRec) void {
        C.FT_Stroker_Rewind(@ptrCast(@alignCast(self)));
    }

    pub fn parse_outline(self: *StrokerRec, outline: [*c]Outline, opened: IntBool) ErrorInt {
        return C.FT_Stroker_ParseOutline(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(outline)), opened);
    }

    pub fn begin_subpath(self: *StrokerRec, to: [*c]Vector, open: IntBool) ErrorInt {
        return C.FT_Stroker_BeginSubPath(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(to)), open);
    }

    pub fn end_subpath(self: *StrokerRec) ErrorInt {
        return C.FT_Stroker_EndSubPath(@ptrCast(@alignCast(self)));
    }

    pub fn line_to(self: *StrokerRec, to: [*c]Vector) ErrorInt {
        return C.FT_Stroker_LineTo(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(to)));
    }

    pub fn conic_to(self: *StrokerRec, control: [*c]Vector, to: [*c]Vector) ErrorInt {
        return C.FT_Stroker_ConicTo(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(control)), @ptrCast(@alignCast(to)));
    }

    pub fn cubic_to(self: *StrokerRec, control_1: [*c]Vector, control_2: [*c]Vector, to: [*c]Vector) ErrorInt {
        return C.FT_Stroker_CubicTo(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(control_1)), @ptrCast(@alignCast(control_2)), @ptrCast(@alignCast(to)));
    }

    pub fn get_border_counts(self: *StrokerRec, border: StrokerBorder, anum_points: [*c]Uint, anum_contours: [*c]Uint) ErrorInt {
        return C.FT_Stroker_GetBorderCounts(@ptrCast(@alignCast(self)), border.to_c(), @ptrCast(@alignCast(anum_points)), @ptrCast(@alignCast(anum_contours)));
    }

    pub fn export_border(self: *StrokerRec, border: StrokerBorder, outline: [*c]Outline) void {
        C.FT_Stroker_ExportBorder(@ptrCast(@alignCast(self)), border.to_c(), @ptrCast(@alignCast(outline)));
    }

    pub fn get_counts(self: *StrokerRec, anum_points: [*c]Uint, anum_contours: [*c]Uint) ErrorInt {
        return C.FT_Stroker_GetCounts(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(anum_points)), @ptrCast(@alignCast(anum_contours)));
    }

    pub fn export_(self: *StrokerRec, outline: [*c]Outline) void {
        C.FT_Stroker_Export(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(outline)));
    }

    pub fn done(self: *StrokerRec) void {
        C.FT_Stroker_Done(@ptrCast(@alignCast(self)));
    }
};

pub const TT_Header = extern struct {
    Table_Version: IntFixed,
    Font_Revision: IntFixed,
    CheckSum_Adjust: IntLong,
    Magic_Number: IntLong,
    Flags: UIntShort,
    Units_Per_EM: UIntShort,
    Created: [2]UintLong,
    Modified: [2]UintLong,
    xMin: IntShort,
    yMin: IntShort,
    xMax: IntShort,
    yMax: IntShort,
    Mac_Style: UIntShort,
    Lowest_Rec_PPEM: UIntShort,
    Font_Direction: IntShort,
    Index_To_Loc_Format: IntShort,
    Glyph_Data_Format: IntShort,

    pub const to_c = c_non_opaque_conversions(TT_Header, C.struct_TT_Header_).to_c;
    pub const from_c = c_non_opaque_conversions(TT_Header, C.struct_TT_Header_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(TT_Header, C.struct_TT_Header_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TT_Header, C.struct_TT_Header_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(TT_Header, C.struct_TT_Header_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(TT_Header, C.struct_TT_Header_).from_c_ptr_const;
};

pub const TT_HoriHeader = extern struct {
    Version: IntFixed,
    Ascender: IntShort,
    Descender: IntShort,
    Line_Gap: IntShort,
    advance_Width_Max: UIntShort,
    min_Left_Side_Bearing: IntShort,
    min_Right_Side_Bearing: IntShort,
    xMax_Extent: IntShort,
    caret_Slope_Rise: IntShort,
    caret_Slope_Run: IntShort,
    caret_Offset: IntShort,
    Reserved: [4]IntShort,
    metric_Data_Format: IntShort,
    number_Of_HMetrics: UIntShort,
    long_metrics: ?*anyopaque,
    short_metrics: ?*anyopaque,

    pub const to_c = c_non_opaque_conversions(TT_HoriHeader, C.struct_TT_HoriHeader_).to_c;
    pub const from_c = c_non_opaque_conversions(TT_HoriHeader, C.struct_TT_HoriHeader_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(TT_HoriHeader, C.struct_TT_HoriHeader_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TT_HoriHeader, C.struct_TT_HoriHeader_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(TT_HoriHeader, C.struct_TT_HoriHeader_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(TT_HoriHeader, C.struct_TT_HoriHeader_).from_c_ptr_const;
};

pub const TT_VertHeader = extern struct {
    Version: IntFixed,
    Ascender: IntShort,
    Descender: IntShort,
    Line_Gap: IntShort,
    advance_Height_Max: UIntShort,
    min_Top_Side_Bearing: IntShort,
    min_Bottom_Side_Bearing: IntShort,
    yMax_Extent: IntShort,
    caret_Slope_Rise: IntShort,
    caret_Slope_Run: IntShort,
    caret_Offset: IntShort,
    Reserved: [4]IntShort,
    metric_Data_Format: IntShort,
    number_Of_VMetrics: UIntShort,
    long_metrics: ?*anyopaque,
    short_metrics: ?*anyopaque,

    pub const to_c = c_non_opaque_conversions(TT_VertHeader, C.struct_TT_VertHeader_).to_c;
    pub const from_c = c_non_opaque_conversions(TT_VertHeader, C.struct_TT_VertHeader_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(TT_VertHeader, C.struct_TT_VertHeader_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TT_VertHeader, C.struct_TT_VertHeader_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(TT_VertHeader, C.struct_TT_VertHeader_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(TT_VertHeader, C.struct_TT_VertHeader_).from_c_ptr_const;
};

pub const TT_OS2 = extern struct {
    version: UIntShort,
    xAvgCharWidth: IntShort,
    usWeightClass: UIntShort,
    usWidthClass: UIntShort,
    fsType: UIntShort,
    ySubscriptXSize: IntShort,
    ySubscriptYSize: IntShort,
    ySubscriptXOffset: IntShort,
    ySubscriptYOffset: IntShort,
    ySuperscriptXSize: IntShort,
    ySuperscriptYSize: IntShort,
    ySuperscriptXOffset: IntShort,
    ySuperscriptYOffset: IntShort,
    yStrikeoutSize: IntShort,
    yStrikeoutPosition: IntShort,
    sFamilyClass: IntShort,
    panose: [10]Byte,
    ulUnicodeRange1: UintLong,
    ulUnicodeRange2: UintLong,
    ulUnicodeRange3: UintLong,
    ulUnicodeRange4: UintLong,
    achVendID: [4]CharI,
    fsSelection: UIntShort,
    usFirstCharIndex: UIntShort,
    usLastCharIndex: UIntShort,
    sTypoAscender: IntShort,
    sTypoDescender: IntShort,
    sTypoLineGap: IntShort,
    usWinAscent: UIntShort,
    usWinDescent: UIntShort,
    ulCodePageRange1: UintLong,
    ulCodePageRange2: UintLong,
    sxHeight: IntShort,
    sCapHeight: IntShort,
    usDefaultChar: UIntShort,
    usBreakChar: UIntShort,
    usMaxContext: UIntShort,
    usLowerOpticalPointSize: UIntShort,
    usUpperOpticalPointSize: UIntShort,

    pub const to_c = c_non_opaque_conversions(TT_OS2, C.struct_TT_OS2_).to_c;
    pub const from_c = c_non_opaque_conversions(TT_OS2, C.struct_TT_OS2_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(TT_OS2, C.struct_TT_OS2_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TT_OS2, C.struct_TT_OS2_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(TT_OS2, C.struct_TT_OS2_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(TT_OS2, C.struct_TT_OS2_).from_c_ptr_const;
};

pub const TT_Postscript = extern struct {
    FormatType: IntFixed,
    italicAngle: IntFixed,
    underlinePosition: IntShort,
    underlineThickness: IntShort,
    isFixedPitch: UintLong,
    minMemType42: UintLong,
    maxMemType42: UintLong,
    minMemType1: UintLong,
    maxMemType1: UintLong,

    pub const to_c = c_non_opaque_conversions(TT_Postscript, C.struct_TT_Postscript_).to_c;
    pub const from_c = c_non_opaque_conversions(TT_Postscript, C.struct_TT_Postscript_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(TT_Postscript, C.struct_TT_Postscript_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TT_Postscript, C.struct_TT_Postscript_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(TT_Postscript, C.struct_TT_Postscript_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(TT_Postscript, C.struct_TT_Postscript_).from_c_ptr_const;
};

pub const TT_PCLT = extern struct {
    Version: IntFixed,
    FontNumber: UintLong,
    Pitch: UIntShort,
    xHeight: UIntShort,
    Style: UIntShort,
    TypeFamily: UIntShort,
    CapHeight: UIntShort,
    SymbolSet: UIntShort,
    TypeFace: [16]CharI,
    CharacterComplement: [8]CharI,
    FileName: [6]CharI,
    StrokeWeight: CharI,
    WidthType: CharI,
    SerifStyle: Byte,
    Reserved: Byte,

    pub const to_c = c_non_opaque_conversions(TT_PCLT, C.struct_TT_PCLT_).to_c;
    pub const from_c = c_non_opaque_conversions(TT_PCLT, C.struct_TT_PCLT_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(TT_PCLT, C.struct_TT_PCLT_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TT_PCLT, C.struct_TT_PCLT_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(TT_PCLT, C.struct_TT_PCLT_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(TT_PCLT, C.struct_TT_PCLT_).from_c_ptr_const;
};

pub const TT_MaxProfile = extern struct {
    version: IntFixed,
    numGlyphs: UIntShort,
    maxPoints: UIntShort,
    maxContours: UIntShort,
    maxCompositePoints: UIntShort,
    maxCompositeContours: UIntShort,
    maxZones: UIntShort,
    maxTwilightPoints: UIntShort,
    maxStorage: UIntShort,
    maxFunctionDefs: UIntShort,
    maxInstructionDefs: UIntShort,
    maxStackElements: UIntShort,
    maxSizeOfInstructions: UIntShort,
    maxComponentElements: UIntShort,
    maxComponentDepth: UIntShort,

    pub const to_c = c_non_opaque_conversions(TT_MaxProfile, C.struct_TT_MaxProfile_).to_c;
    pub const from_c = c_non_opaque_conversions(TT_MaxProfile, C.struct_TT_MaxProfile_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(TT_MaxProfile, C.struct_TT_MaxProfile_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TT_MaxProfile, C.struct_TT_MaxProfile_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(TT_MaxProfile, C.struct_TT_MaxProfile_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(TT_MaxProfile, C.struct_TT_MaxProfile_).from_c_ptr_const;
};

pub const WinFNTHeaderRec = extern struct {
    version: UIntShort,
    file_size: UintLong,
    copyright: [60]Byte,
    file_type: UIntShort,
    nominal_point_size: UIntShort,
    vertical_resolution: UIntShort,
    horizontal_resolution: UIntShort,
    ascent: UIntShort,
    internal_leading: UIntShort,
    external_leading: UIntShort,
    italic: Byte,
    underline: Byte,
    strike_out: Byte,
    weight: UIntShort,
    charset: Byte,
    pixel_width: UIntShort,
    pixel_height: UIntShort,
    pitch_and_family: Byte,
    avg_width: UIntShort,
    max_width: UIntShort,
    first_char: Byte,
    last_char: Byte,
    default_char: Byte,
    break_char: Byte,
    bytes_per_row: UIntShort,
    device_offset: UintLong,
    face_name_offset: UintLong,
    bits_pointer: UintLong,
    bits_offset: UintLong,
    reserved: Byte,
    flags: UintLong,
    A_space: UIntShort,
    B_space: UIntShort,
    C_space: UIntShort,
    color_table_offset: UIntShort,
    reserved1: [4]UintLong,

    pub const to_c = c_non_opaque_conversions(WinFNTHeaderRec, C.struct_FT_WinFNT_HeaderRec_).to_c;
    pub const from_c = c_non_opaque_conversions(WinFNTHeaderRec, C.struct_FT_WinFNT_HeaderRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(WinFNTHeaderRec, C.struct_FT_WinFNT_HeaderRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(WinFNTHeaderRec, C.struct_FT_WinFNT_HeaderRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(WinFNTHeaderRec, C.struct_FT_WinFNT_HeaderRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(WinFNTHeaderRec, C.struct_FT_WinFNT_HeaderRec_).from_c_ptr_const;
};

// -----------------------------------------------------------------------------
// Type aliases and callbacks
// -----------------------------------------------------------------------------
pub const Memory = [*c]MemoryRec;
pub const AllocFunc = ?*const fn (memory: Memory, size: c_long) callconv(.c) ?*anyopaque;
pub const FreeFunc = ?*const fn (memory: Memory, block: ?*anyopaque) callconv(.c) void;
pub const ReallocFunc = ?*const fn (memory: Memory, cur_size: c_long, new_size: c_long, block: ?*anyopaque) callconv(.c) ?*anyopaque;
pub const Stream = [*c]StreamRec;
pub const StreamIoFunc = ?*const fn (stream: Stream, offset: c_ulong, buffer: [*c]u8, count: c_ulong) callconv(.c) c_ulong;
pub const StreamCloseFunc = ?*const fn (stream: Stream) callconv(.c) void;
pub const OutlineMoveToFunc = ?*const fn (to: [*c]const Vector, user: ?*anyopaque) callconv(.c) c_int;
pub const OutlineLineToFunc = ?*const fn (to: [*c]const Vector, user: ?*anyopaque) callconv(.c) c_int;
pub const OutlineConicToFunc = ?*const fn (control: [*c]const Vector, to: [*c]const Vector, user: ?*anyopaque) callconv(.c) c_int;
pub const OutlineCubicToFunc = ?*const fn (control1: [*c]const Vector, control2: [*c]const Vector, to: [*c]const Vector, user: ?*anyopaque) callconv(.c) c_int;
pub const SpanFunc = ?*const fn (y: c_int, count: c_int, spans: [*c]const Span, user: ?*anyopaque) callconv(.c) void;
pub const RasterBitTestFunc = ?*const fn (y: c_int, x: c_int, user: ?*anyopaque) callconv(.c) c_int;
pub const RasterBitSetFunc = ?*const fn (y: c_int, x: c_int, user: ?*anyopaque) callconv(.c) void;
pub const Raster = ?*RasterRec;
pub const RasterNewFunc = ?*const fn (memory: ?*anyopaque, raster: [*c]Raster) callconv(.c) c_int;
pub const RasterDoneFunc = ?*const fn (raster: Raster) callconv(.c) void;
pub const RasterResetFunc = ?*const fn (raster: Raster, pool_base: [*c]u8, pool_size: c_ulong) callconv(.c) void;
pub const RasterSetModeFunc = ?*const fn (raster: Raster, mode: c_ulong, args: ?*anyopaque) callconv(.c) c_int;
pub const RasterRenderFunc = ?*const fn (raster: Raster, params: [*c]const RasterParams) callconv(.c) c_int;
pub const GenericFinalizer = ?*const fn (object: ?*anyopaque) callconv(.c) void;
pub const ListNode = [*c]ListNodeRec;
pub const List = [*c]ListRec;
pub const Library = ?*LibraryRec;
pub const Module = ?*ModuleRec;
pub const Driver = ?*DriverRec;
pub const Renderer = ?*RendererRec;
pub const Face = [*c]FaceRec;
pub const CharMap = [*c]CharMapRec;
pub const SubGlyph = ?*SubGlyphRec;
pub const SlotInternal = ?*SlotInternalRec;
pub const GlyphSlot = [*c]GlyphSlotRec;
pub const SizeInternal = ?*SizeInternalRec;
pub const Size = [*c]SizeRec;
pub const FaceInternal = ?*FaceInternalRec;
pub const SizeRequest = [*c]SizeRequestRec;
pub const BDF_Property = [*c]BDFPropertyRec;
pub const Glyph = [*c]GlyphRec;
pub const GlyphInitFunc = ?*const fn (glyph: Glyph, slot: GlyphSlot) callconv(.c) ErrorInt;
pub const GlyphDoneFunc = ?*const fn (glyph: Glyph) callconv(.c) void;
pub const GlyphCopyFunc = ?*const fn (source: Glyph, target: Glyph) callconv(.c) ErrorInt;
pub const GlyphTransformFunc = ?*const fn (glyph: Glyph, matrix: [*c]const Matrix, delta: [*c]const Vector) callconv(.c) void;
pub const GlyphGetBBoxFunc = ?*const fn (glyph: Glyph, abbox: [*c]BBox) callconv(.c) void;
pub const GlyphPrepareFunc = ?*const fn (glyph: Glyph, slot: GlyphSlot) callconv(.c) ErrorInt;
pub const BitmapGlyph = [*c]BitmapGlyphRec;
pub const OutlineGlyph = [*c]OutlineGlyphRec;
pub const SvgGlyph = [*c]SvgGlyphRec;
pub const FaceRequester = ?*const fn (face_id: FaceID, library: Library, req_data: OpqPointer, aface: [*c]Face) callconv(.c) ErrorInt;
pub const Manager = ?*ManagerRec;
pub const Node = ?*NodeRec;
pub const Scaler = [*c]ScalerRec;
pub const CMapCache = ?*CMapCacheRec;
pub const ImageType = [*c]ImageTypeRec;
pub const ImageCache = ?*ImageCacheRec;
pub const SBit = [*c]SBitRec;
pub const SBitCache = ?*SBitCacheRec;
pub const ListIterator = ?*const fn (node: ListNode, user: ?*anyopaque) callconv(.c) ErrorInt;
pub const ListDestructor = ?*const fn (memory: Memory, data: ?*anyopaque, user: ?*anyopaque) callconv(.c) void;
pub const ModuleConstructor = ?*const fn (module: Module) callconv(.c) ErrorInt;
pub const ModuleDestructor = ?*const fn (module: Module) callconv(.c) void;
pub const ModuleRequester = ?*const fn (module: Module, name: [*c]const u8) callconv(.c) ModuleInterface;
pub const DebugHookFunc = ?*const fn (arg: ?*anyopaque) callconv(.c) ErrorInt;
pub const RendererRenderFunc = ?*const fn (renderer: Renderer, slot: GlyphSlot, mode: RenderMode, origin: [*c]const Vector) callconv(.c) ErrorInt;
pub const RendererTransformFunc = ?*const fn (renderer: Renderer, slot: GlyphSlot, matrix: [*c]const Matrix, delta: [*c]const Vector) callconv(.c) ErrorInt;
pub const RendererGetCBoxFunc = ?*const fn (renderer: Renderer, slot: GlyphSlot, cbox: [*c]BBox) callconv(.c) void;
pub const RendererSetModeFunc = ?*const fn (renderer: Renderer, mode_tag: UintLong, mode_ptr: OpqPointer) callconv(.c) ErrorInt;
pub const Stroker = ?*StrokerRec;
pub const WinFNTHeader = [*c]WinFNTHeaderRec;
// -----------------------------------------------------------------------------
// Constants
// -----------------------------------------------------------------------------
pub const FT_Mod_Err_Base: c_int = 0;
pub const FT_Mod_Err_Autofit: c_int = 0;
pub const FT_Mod_Err_BDF: c_int = 0;
pub const FT_Mod_Err_Bzip2: c_int = 0;
pub const FT_Mod_Err_Cache: c_int = 0;
pub const FT_Mod_Err_CFF: c_int = 0;
pub const FT_Mod_Err_CID: c_int = 0;
pub const FT_Mod_Err_Gzip: c_int = 0;
pub const FT_Mod_Err_LZW: c_int = 0;
pub const FT_Mod_Err_OTvalid: c_int = 0;
pub const FT_Mod_Err_PCF: c_int = 0;
pub const FT_Mod_Err_PFR: c_int = 0;
pub const FT_Mod_Err_PSaux: c_int = 0;
pub const FT_Mod_Err_PShinter: c_int = 0;
pub const FT_Mod_Err_PSnames: c_int = 0;
pub const FT_Mod_Err_Raster: c_int = 0;
pub const FT_Mod_Err_SFNT: c_int = 0;
pub const FT_Mod_Err_Smooth: c_int = 0;
pub const FT_Mod_Err_TrueType: c_int = 0;
pub const FT_Mod_Err_Type1: c_int = 0;
pub const FT_Mod_Err_Type42: c_int = 0;
pub const FT_Mod_Err_Winfonts: c_int = 0;
pub const FT_Mod_Err_GXvalid: c_int = 0;
pub const FT_Mod_Err_Sdf: c_int = 0;
pub const FT_Mod_Err_HVF: c_int = 0;
pub const FT_Mod_Err_Max: c_int = 1;
pub const FT_Err_Ok: c_int = 0;
pub const FT_Err_Cannot_Open_Resource: c_int = 1;
pub const FT_Err_Unknown_File_Format: c_int = 2;
pub const FT_Err_Invalid_File_Format: c_int = 3;
pub const FT_Err_Invalid_Version: c_int = 4;
pub const FT_Err_Lower_Module_Version: c_int = 5;
pub const FT_Err_Invalid_Argument: c_int = 6;
pub const FT_Err_Unimplemented_Feature: c_int = 7;
pub const FT_Err_Invalid_Table: c_int = 8;
pub const FT_Err_Invalid_Offset: c_int = 9;
pub const FT_Err_Array_Too_Large: c_int = 10;
pub const FT_Err_Missing_Module: c_int = 11;
pub const FT_Err_Missing_Property: c_int = 12;
pub const FT_Err_Invalid_Glyph_Index: c_int = 16;
pub const FT_Err_Invalid_Character_Code: c_int = 17;
pub const FT_Err_Invalid_Glyph_Format: c_int = 18;
pub const FT_Err_Cannot_Render_Glyph: c_int = 19;
pub const FT_Err_Invalid_Outline: c_int = 20;
pub const FT_Err_Invalid_Composite: c_int = 21;
pub const FT_Err_Too_Many_Hints: c_int = 22;
pub const FT_Err_Invalid_Pixel_Size: c_int = 23;
pub const FT_Err_Invalid_SVG_Document: c_int = 24;
pub const FT_Err_Invalid_Handle: c_int = 32;
pub const FT_Err_Invalid_Library_Handle: c_int = 33;
pub const FT_Err_Invalid_Driver_Handle: c_int = 34;
pub const FT_Err_Invalid_Face_Handle: c_int = 35;
pub const FT_Err_Invalid_Size_Handle: c_int = 36;
pub const FT_Err_Invalid_Slot_Handle: c_int = 37;
pub const FT_Err_Invalid_CharMap_Handle: c_int = 38;
pub const FT_Err_Invalid_Cache_Handle: c_int = 39;
pub const FT_Err_Invalid_Stream_Handle: c_int = 40;
pub const FT_Err_Too_Many_Drivers: c_int = 48;
pub const FT_Err_Too_Many_Extensions: c_int = 49;
pub const FT_Err_Out_Of_Memory: c_int = 64;
pub const FT_Err_Unlisted_Object: c_int = 65;
pub const FT_Err_Cannot_Open_Stream: c_int = 81;
pub const FT_Err_Invalid_Stream_Seek: c_int = 82;
pub const FT_Err_Invalid_Stream_Skip: c_int = 83;
pub const FT_Err_Invalid_Stream_Read: c_int = 84;
pub const FT_Err_Invalid_Stream_Operation: c_int = 85;
pub const FT_Err_Invalid_Frame_Operation: c_int = 86;
pub const FT_Err_Nested_Frame_Access: c_int = 87;
pub const FT_Err_Invalid_Frame_Read: c_int = 88;
pub const FT_Err_Raster_Uninitialized: c_int = 96;
pub const FT_Err_Raster_Corrupted: c_int = 97;
pub const FT_Err_Raster_Overflow: c_int = 98;
pub const FT_Err_Raster_Negative_Height: c_int = 99;
pub const FT_Err_Too_Many_Caches: c_int = 112;
pub const FT_Err_Invalid_Opcode: c_int = 128;
pub const FT_Err_Too_Few_Arguments: c_int = 129;
pub const FT_Err_Stack_Overflow: c_int = 130;
pub const FT_Err_Code_Overflow: c_int = 131;
pub const FT_Err_Bad_Argument: c_int = 132;
pub const FT_Err_Divide_By_Zero: c_int = 133;
pub const FT_Err_Invalid_Reference: c_int = 134;
pub const FT_Err_Debug_OpCode: c_int = 135;
pub const FT_Err_ENDF_In_Exec_Stream: c_int = 136;
pub const FT_Err_Nested_DEFS: c_int = 137;
pub const FT_Err_Invalid_CodeRange: c_int = 138;
pub const FT_Err_Execution_Too_Long: c_int = 139;
pub const FT_Err_Too_Many_Function_Defs: c_int = 140;
pub const FT_Err_Too_Many_Instruction_Defs: c_int = 141;
pub const FT_Err_Table_Missing: c_int = 142;
pub const FT_Err_Horiz_Header_Missing: c_int = 143;
pub const FT_Err_Locations_Missing: c_int = 144;
pub const FT_Err_Name_Table_Missing: c_int = 145;
pub const FT_Err_CMap_Table_Missing: c_int = 146;
pub const FT_Err_Hmtx_Table_Missing: c_int = 147;
pub const FT_Err_Post_Table_Missing: c_int = 148;
pub const FT_Err_Invalid_Horiz_Metrics: c_int = 149;
pub const FT_Err_Invalid_CharMap_Format: c_int = 150;
pub const FT_Err_Invalid_PPem: c_int = 151;
pub const FT_Err_Invalid_Vert_Metrics: c_int = 152;
pub const FT_Err_Could_Not_Find_Context: c_int = 153;
pub const FT_Err_Invalid_Post_Table_Format: c_int = 154;
pub const FT_Err_Invalid_Post_Table: c_int = 155;
pub const FT_Err_DEF_In_Glyf_Bytecode: c_int = 156;
pub const FT_Err_Missing_Bitmap: c_int = 157;
pub const FT_Err_Missing_SVG_Hooks: c_int = 158;
pub const FT_Err_Syntax_Error: c_int = 160;
pub const FT_Err_Stack_Underflow: c_int = 161;
pub const FT_Err_Ignore: c_int = 162;
pub const FT_Err_No_Unicode_Glyph_Name: c_int = 163;
pub const FT_Err_Glyph_Too_Big: c_int = 164;
pub const FT_Err_Missing_Startfont_Field: c_int = 176;
pub const FT_Err_Missing_Font_Field: c_int = 177;
pub const FT_Err_Missing_Size_Field: c_int = 178;
pub const FT_Err_Missing_Fontboundingbox_Field: c_int = 179;
pub const FT_Err_Missing_Chars_Field: c_int = 180;
pub const FT_Err_Missing_Startchar_Field: c_int = 181;
pub const FT_Err_Missing_Encoding_Field: c_int = 182;
pub const FT_Err_Missing_Bbx_Field: c_int = 183;
pub const FT_Err_Bbx_Too_Big: c_int = 184;
pub const FT_Err_Corrupted_Font_Header: c_int = 185;
pub const FT_Err_Corrupted_Font_Glyphs: c_int = 186;
pub const FT_Err_Max: c_int = 187;
pub const FT_ENCODING_GB2312: c_int = 1734484000;
pub const FT_ENCODING_MS_SJIS: c_int = 1936353651;
pub const FT_ENCODING_MS_GB2312: c_int = 1734484000;
pub const FT_ENCODING_MS_BIG5: c_int = 1651074869;
pub const FT_ENCODING_MS_WANSUNG: c_int = 2002873971;
pub const FT_ENCODING_MS_JOHAB: c_int = 1785686113;
pub const FT_GLYPH_BBOX_SUBPIXELS: c_int = 0;
pub const FT_ORIENTATION_FILL_RIGHT: c_int = 0;
pub const FT_ORIENTATION_FILL_LEFT: c_int = 1;
pub const FT_STROKER_LINEJOIN_MITER: c_int = 2;

// -----------------------------------------------------------------------------
// Flags, tags, and other public constants
// -----------------------------------------------------------------------------
pub inline fn make_tag(a: u8, b: u8, c: u8, d: u8) Tag {
    return (@as(Tag, a) << 24) | (@as(Tag, b) << 16) | (@as(Tag, c) << 8) | @as(Tag, d);
}

pub inline fn load_target(mode: RenderMode) Int32 {
    return @as(Int32, @intCast(mode.to_c() & 15)) << 16;
}

pub inline fn load_target_mode(flags: Int32) RenderMode {
    return @fromBackingInt(@intCast(@as(c_uint, @intCast((flags >> 16) & 15))));
}

pub inline fn curve_tag(flag: u8) u8 {
    return if (flag & 1 != 0) 1 else flag & 3;
}

pub inline fn is_empty(list: ListRec) bool {
    return list.head == null;
}

pub inline fn to_bool(x: anytype) IntBool {
    return @intFromBool(x != 0);
}
pub const FT_BEGIN_HEADER = "";
pub const FT_END_HEADER = "";
pub const FT_RENDER_POOL_SIZE = @as(c_long, 16384);
pub const FT_MAX_MODULES = @as(c_int, 32);
pub const FT_INT64 = c_long;
pub const FT_UINT64 = c_ulong;
pub const FT_INT64_ZERO = @as(c_int, 0);
pub const FT_OUTLINE_NONE = @as(c_int, 0x0);
pub const FT_OUTLINE_OWNER = @as(c_int, 0x1);
pub const FT_OUTLINE_EVEN_ODD_FILL = @as(c_int, 0x2);
pub const FT_OUTLINE_REVERSE_FILL = @as(c_int, 0x4);
pub const FT_OUTLINE_IGNORE_DROPOUTS = @as(c_int, 0x8);
pub const FT_OUTLINE_SMART_DROPOUTS = @as(c_int, 0x10);
pub const FT_OUTLINE_INCLUDE_STUBS = @as(c_int, 0x20);
pub const FT_OUTLINE_OVERLAP = @as(c_int, 0x40);
pub const FT_OUTLINE_HIGH_PRECISION = @as(c_int, 0x100);
pub const FT_OUTLINE_SINGLE_PASS = @as(c_int, 0x200);
pub const FT_CURVE_TAG_ON = @as(c_int, 0x01);
pub const FT_CURVE_TAG_CONIC = @as(c_int, 0x00);
pub const FT_CURVE_TAG_CUBIC = @as(c_int, 0x02);
pub const FT_CURVE_TAG_HAS_SCANMODE = @as(c_int, 0x04);
pub const FT_CURVE_TAG_TOUCH_X = @as(c_int, 0x08);
pub const FT_CURVE_TAG_TOUCH_Y = @as(c_int, 0x10);
pub const FT_CURVE_TAG_TOUCH_BOTH = FT_CURVE_TAG_TOUCH_X | FT_CURVE_TAG_TOUCH_Y;
pub const FT_Curve_Tag_On = FT_CURVE_TAG_ON;
pub const FT_Curve_Tag_Conic = FT_CURVE_TAG_CONIC;
pub const FT_Curve_Tag_Cubic = FT_CURVE_TAG_CUBIC;
pub const FT_Curve_Tag_Touch_X = FT_CURVE_TAG_TOUCH_X;
pub const FT_Curve_Tag_Touch_Y = FT_CURVE_TAG_TOUCH_Y;
pub const FT_Outline_MoveTo_Func = OutlineMoveToFunc;
pub const FT_Outline_LineTo_Func = OutlineLineToFunc;
pub const FT_Outline_ConicTo_Func = OutlineConicToFunc;
pub const FT_Outline_CubicTo_Func = OutlineCubicToFunc;
pub const FT_Raster_Span_Func = SpanFunc;
pub const FT_RASTER_FLAG_DEFAULT = @as(c_int, 0x0);
pub const FT_RASTER_FLAG_AA = @as(c_int, 0x1);
pub const FT_RASTER_FLAG_DIRECT = @as(c_int, 0x2);
pub const FT_RASTER_FLAG_CLIP = @as(c_int, 0x4);
pub const FT_RASTER_FLAG_SDF = @as(c_int, 0x8);
pub const FT_Raster_New_Func = RasterNewFunc;
pub const FT_Raster_Done_Func = RasterDoneFunc;
pub const FT_Raster_Reset_Func = RasterResetFunc;
pub const FT_Raster_Set_Mode_Func = RasterSetModeFunc;
pub const FT_Raster_Render_Func = RasterRenderFunc;
pub const FT_ERR_PROTOS_DEFINED = "";
pub const FT_FACE_FLAG_SCALABLE = @as(c_long, 1) << @as(c_int, 0);
pub const FT_FACE_FLAG_FIXED_SIZES = @as(c_long, 1) << @as(c_int, 1);
pub const FT_FACE_FLAG_FIXED_WIDTH = @as(c_long, 1) << @as(c_int, 2);
pub const FT_FACE_FLAG_SFNT = @as(c_long, 1) << @as(c_int, 3);
pub const FT_FACE_FLAG_HORIZONTAL = @as(c_long, 1) << @as(c_int, 4);
pub const FT_FACE_FLAG_VERTICAL = @as(c_long, 1) << @as(c_int, 5);
pub const FT_FACE_FLAG_KERNING = @as(c_long, 1) << @as(c_int, 6);
pub const FT_FACE_FLAG_FAST_GLYPHS = @as(c_long, 1) << @as(c_int, 7);
pub const FT_FACE_FLAG_MULTIPLE_MASTERS = @as(c_long, 1) << @as(c_int, 8);
pub const FT_FACE_FLAG_GLYPH_NAMES = @as(c_long, 1) << @as(c_int, 9);
pub const FT_FACE_FLAG_EXTERNAL_STREAM = @as(c_long, 1) << @as(c_int, 10);
pub const FT_FACE_FLAG_HINTER = @as(c_long, 1) << @as(c_int, 11);
pub const FT_FACE_FLAG_CID_KEYED = @as(c_long, 1) << @as(c_int, 12);
pub const FT_FACE_FLAG_TRICKY = @as(c_long, 1) << @as(c_int, 13);
pub const FT_FACE_FLAG_COLOR = @as(c_long, 1) << @as(c_int, 14);
pub const FT_FACE_FLAG_VARIATION = @as(c_long, 1) << @as(c_int, 15);
pub const FT_FACE_FLAG_SVG = @as(c_long, 1) << @as(c_int, 16);
pub const FT_FACE_FLAG_SBIX = @as(c_long, 1) << @as(c_int, 17);
pub const FT_FACE_FLAG_SBIX_OVERLAY = @as(c_long, 1) << @as(c_int, 18);
pub const FT_STYLE_FLAG_ITALIC = @as(c_int, 1) << @as(c_int, 0);
pub const FT_STYLE_FLAG_BOLD = @as(c_int, 1) << @as(c_int, 1);
pub const FT_OPEN_MEMORY = @as(c_int, 0x1);
pub const FT_OPEN_STREAM = @as(c_int, 0x2);
pub const FT_OPEN_PATHNAME = @as(c_int, 0x4);
pub const FT_OPEN_DRIVER = @as(c_int, 0x8);
pub const FT_OPEN_PARAMS = @as(c_int, 0x10);
pub const FT_LOAD_DEFAULT = @as(c_int, 0x0);
pub const FT_LOAD_NO_SCALE = @as(c_long, 1) << @as(c_int, 0);
pub const FT_LOAD_NO_HINTING = @as(c_long, 1) << @as(c_int, 1);
pub const FT_LOAD_RENDER = @as(c_long, 1) << @as(c_int, 2);
pub const FT_LOAD_NO_BITMAP = @as(c_long, 1) << @as(c_int, 3);
pub const FT_LOAD_VERTICAL_LAYOUT = @as(c_long, 1) << @as(c_int, 4);
pub const FT_LOAD_FORCE_AUTOHINT = @as(c_long, 1) << @as(c_int, 5);
pub const FT_LOAD_CROP_BITMAP = @as(c_long, 1) << @as(c_int, 6);
pub const FT_LOAD_PEDANTIC = @as(c_long, 1) << @as(c_int, 7);
pub const FT_LOAD_IGNORE_GLOBAL_ADVANCE_WIDTH = @as(c_long, 1) << @as(c_int, 9);
pub const FT_LOAD_NO_RECURSE = @as(c_long, 1) << @as(c_int, 10);
pub const FT_LOAD_IGNORE_TRANSFORM = @as(c_long, 1) << @as(c_int, 11);
pub const FT_LOAD_MONOCHROME = @as(c_long, 1) << @as(c_int, 12);
pub const FT_LOAD_LINEAR_DESIGN = @as(c_long, 1) << @as(c_int, 13);
pub const FT_LOAD_SBITS_ONLY = @as(c_long, 1) << @as(c_int, 14);
pub const FT_LOAD_NO_AUTOHINT = @as(c_long, 1) << @as(c_int, 15);
pub const FT_LOAD_COLOR = @as(c_long, 1) << @as(c_int, 20);
pub const FT_LOAD_COMPUTE_METRICS = @as(c_long, 1) << @as(c_int, 21);
pub const FT_LOAD_BITMAP_METRICS_ONLY = @as(c_long, 1) << @as(c_int, 22);
pub const FT_LOAD_NO_SVG = @as(c_long, 1) << @as(c_int, 24);
pub const FT_LOAD_ADVANCE_ONLY = @as(c_long, 1) << @as(c_int, 8);
pub const FT_LOAD_SVG_ONLY = @as(c_long, 1) << @as(c_int, 23);
pub const FT_SUBGLYPH_FLAG_ARGS_ARE_WORDS = @as(c_int, 1);
pub const FT_SUBGLYPH_FLAG_ARGS_ARE_XY_VALUES = @as(c_int, 2);
pub const FT_SUBGLYPH_FLAG_ROUND_XY_TO_GRID = @as(c_int, 4);
pub const FT_SUBGLYPH_FLAG_SCALE = @as(c_int, 8);
pub const FT_SUBGLYPH_FLAG_XY_SCALE = @as(c_int, 0x40);
pub const FT_SUBGLYPH_FLAG_2X2 = @as(c_int, 0x80);
pub const FT_SUBGLYPH_FLAG_USE_MY_METRICS = @as(c_int, 0x200);
pub const FT_FSTYPE_INSTALLABLE_EMBEDDING = @as(c_int, 0x0000);
pub const FT_FSTYPE_RESTRICTED_LICENSE_EMBEDDING = @as(c_int, 0x0002);
pub const FT_FSTYPE_PREVIEW_AND_PRINT_EMBEDDING = @as(c_int, 0x0004);
pub const FT_FSTYPE_EDITABLE_EMBEDDING = @as(c_int, 0x0008);
pub const FT_FSTYPE_NO_SUBSETTING = @as(c_int, 0x0100);
pub const FT_FSTYPE_BITMAP_EMBEDDING_ONLY = @as(c_int, 0x0200);
pub const FREETYPE_MAJOR = @as(c_int, 2);
pub const FREETYPE_MINOR = @as(c_int, 15);
pub const FREETYPE_PATCH = @as(c_int, 0);
pub const FT_PALETTE_FOR_LIGHT_BACKGROUND = @as(c_int, 0x01);
pub const FT_PALETTE_FOR_DARK_BACKGROUND = @as(c_int, 0x02);
pub const FT_PARAM_TAG_IGNORE_TYPOGRAPHIC_FAMILY = make_tag('i', 'g', 'p', 'f');
pub const FT_PARAM_TAG_IGNORE_PREFERRED_FAMILY = FT_PARAM_TAG_IGNORE_TYPOGRAPHIC_FAMILY;
pub const FT_PARAM_TAG_IGNORE_TYPOGRAPHIC_SUBFAMILY = make_tag('i', 'g', 'p', 's');
pub const FT_PARAM_TAG_IGNORE_PREFERRED_SUBFAMILY = FT_PARAM_TAG_IGNORE_TYPOGRAPHIC_SUBFAMILY;
pub const FT_PARAM_TAG_INCREMENTAL = make_tag('i', 'n', 'c', 'r');
pub const FT_PARAM_TAG_IGNORE_SBIX = make_tag('i', 's', 'b', 'x');
pub const FT_PARAM_TAG_LCD_FILTER_WEIGHTS = make_tag('l', 'c', 'd', 'f');
pub const FT_PARAM_TAG_RANDOM_SEED = make_tag('s', 'e', 'e', 'd');
pub const FT_PARAM_TAG_STEM_DARKENING = make_tag('d', 'a', 'r', 'k');
pub const FT_PARAM_TAG_UNPATENTED_HINTING = make_tag('u', 'n', 'p', 'a');
pub const FT_HINTING_FREETYPE = @as(c_int, 0);
pub const FT_HINTING_ADOBE = @as(c_int, 1);
pub const FT_CFF_HINTING_FREETYPE = FT_HINTING_FREETYPE;
pub const FT_CFF_HINTING_ADOBE = FT_HINTING_ADOBE;
pub const TT_INTERPRETER_VERSION_35 = @as(c_int, 35);
pub const TT_INTERPRETER_VERSION_38 = @as(c_int, 38);
pub const TT_INTERPRETER_VERSION_40 = @as(c_int, 40);
pub const FT_AUTOHINTER_SCRIPT_NONE = @as(c_int, 0);
pub const FT_AUTOHINTER_SCRIPT_LATIN = @as(c_int, 1);
pub const FT_AUTOHINTER_SCRIPT_CJK = @as(c_int, 2);
pub const FT_AUTOHINTER_SCRIPT_INDIC = @as(c_int, 3);
pub const FT_GASP_NO_TABLE = -@as(c_int, 1);
pub const FT_GASP_DO_GRIDFIT = @as(c_int, 0x01);
pub const FT_GASP_DO_GRAY = @as(c_int, 0x02);
pub const FT_GASP_SYMMETRIC_GRIDFIT = @as(c_int, 0x04);
pub const FT_GASP_SYMMETRIC_SMOOTHING = @as(c_int, 0x08);
pub const FT_LCD_FILTER_FIVE_TAPS = @as(c_int, 5);
pub const FT_VAR_AXIS_FLAG_HIDDEN = @as(c_int, 1);
pub const FT_MODULE_FONT_DRIVER = @as(c_int, 1);
pub const FT_MODULE_RENDERER = @as(c_int, 2);
pub const FT_MODULE_HINTER = @as(c_int, 4);
pub const FT_MODULE_STYLER = @as(c_int, 8);
pub const FT_MODULE_DRIVER_SCALABLE = @as(c_int, 0x100);
pub const FT_MODULE_DRIVER_NO_OUTLINES = @as(c_int, 0x200);
pub const FT_MODULE_DRIVER_HAS_HINTER = @as(c_int, 0x400);
pub const FT_MODULE_DRIVER_HINTS_LIGHTLY = @as(c_int, 0x800);
pub const FT_DEBUG_HOOK_TRUETYPE = @as(c_int, 0);
pub const FT_VALIDATE_BASE = @as(c_int, 0x0100);
pub const FT_VALIDATE_GDEF = @as(c_int, 0x0200);
pub const FT_VALIDATE_GPOS = @as(c_int, 0x0400);
pub const FT_VALIDATE_GSUB = @as(c_int, 0x0800);
pub const FT_VALIDATE_JSTF = @as(c_int, 0x1000);
pub const FT_VALIDATE_MATH = @as(c_int, 0x2000);
pub const FT_VALIDATE_OT = ((((FT_VALIDATE_BASE | FT_VALIDATE_GDEF) | FT_VALIDATE_GPOS) | FT_VALIDATE_GSUB) | FT_VALIDATE_JSTF) | FT_VALIDATE_MATH;
pub const FT_Glyph_Init_Func = GlyphInitFunc;
pub const FT_Glyph_Done_Func = GlyphDoneFunc;
pub const FT_Glyph_Transform_Func = GlyphTransformFunc;
pub const FT_Glyph_BBox_Func = GlyphGetBBoxFunc;
pub const FT_Glyph_Copy_Func = GlyphCopyFunc;
pub const FT_Glyph_Prepare_Func = GlyphPrepareFunc;
pub const FT_WinFNT_ID_CP1252 = @as(c_int, 0);
pub const FT_WinFNT_ID_DEFAULT = @as(c_int, 1);
pub const FT_WinFNT_ID_SYMBOL = @as(c_int, 2);
pub const FT_WinFNT_ID_MAC = @as(c_int, 77);
pub const FT_WinFNT_ID_CP932 = @as(c_int, 128);
pub const FT_WinFNT_ID_CP949 = @as(c_int, 129);
pub const FT_WinFNT_ID_CP1361 = @as(c_int, 130);
pub const FT_WinFNT_ID_CP936 = @as(c_int, 134);
pub const FT_WinFNT_ID_CP950 = @as(c_int, 136);
pub const FT_WinFNT_ID_CP1253 = @as(c_int, 161);
pub const FT_WinFNT_ID_CP1254 = @as(c_int, 162);
pub const FT_WinFNT_ID_CP1258 = @as(c_int, 163);
pub const FT_WinFNT_ID_CP1255 = @as(c_int, 177);
pub const FT_WinFNT_ID_CP1256 = @as(c_int, 178);
pub const FT_WinFNT_ID_CP1257 = @as(c_int, 186);
pub const FT_WinFNT_ID_CP1251 = @as(c_int, 204);
pub const FT_WinFNT_ID_CP874 = @as(c_int, 222);
pub const FT_WinFNT_ID_CP1250 = @as(c_int, 238);
pub const FT_WinFNT_ID_OEM = @as(c_int, 255);

pub const FT_CHAR_BIT = @bitSizeOf(u8);
pub const FT_USHORT_MAX = std.math.maxInt(c_ushort);
pub const FT_INT_MAX = std.math.maxInt(c_int);
pub const FT_INT_MIN = std.math.minInt(c_int);
pub const FT_UINT_MAX = std.math.maxInt(c_uint);
pub const FT_LONG_MIN = std.math.minInt(c_long);
pub const FT_LONG_MAX = std.math.maxInt(c_long);
pub const FT_ULONG_MAX = std.math.maxInt(c_ulong);
pub const FT_LLONG_MAX = std.math.maxInt(c_longlong);
pub const FT_LLONG_MIN = std.math.minInt(c_longlong);
pub const FT_ULLONG_MAX = std.math.maxInt(c_ulonglong);
pub const FT_SIZEOF_INT = @sizeOf(c_int);
pub const FT_SIZEOF_LONG = @sizeOf(c_long);
pub const FT_SIZEOF_LONG_LONG = @sizeOf(c_longlong);
pub const FT_ANGLE_PI = @as(c_long, 180) << 16;
pub const FT_ANGLE_2PI = FT_ANGLE_PI * 2;
pub const FT_ANGLE_PI2 = FT_ANGLE_PI / 2;
pub const FT_ANGLE_PI4 = FT_ANGLE_PI / 4;
pub const FT_OUTLINE_CONTOURS_MAX = std.math.maxInt(c_ushort);
pub const FT_OUTLINE_POINTS_MAX = std.math.maxInt(c_ushort);

pub const FT_LOAD_TARGET_NORMAL = load_target(.NORMAL);
pub const FT_LOAD_TARGET_LIGHT = load_target(.LIGHT);
pub const FT_LOAD_TARGET_MONO = load_target(.MONO);
pub const FT_LOAD_TARGET_LCD = load_target(.LCD);
pub const FT_LOAD_TARGET_LCD_V = load_target(.LCD_V);

// -----------------------------------------------------------------------------
// Free functions
// -----------------------------------------------------------------------------
pub fn error_string(error_code: ErrorInt) [*c]const u8 {
    return C.FT_Error_String(error_code);
}

pub fn init_free_type(alibrary: [*c]Library) ErrorInt {
    return C.FT_Init_FreeType(@ptrCast(@alignCast(alibrary)));
}

pub fn done_free_type(library: Library) ErrorInt {
    return C.FT_Done_FreeType(@ptrCast(@alignCast(library)));
}

pub fn new_face(library: Library, filepathname: [*c]const u8, face_index: IntLong, aface: [*c]Face) ErrorInt {
    return C.FT_New_Face(@ptrCast(@alignCast(library)), filepathname, face_index, @ptrCast(@alignCast(aface)));
}

pub fn new_memory_face(library: Library, file_base: [*c]const Byte, file_size: IntLong, face_index: IntLong, aface: [*c]Face) ErrorInt {
    return C.FT_New_Memory_Face(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(file_base)), file_size, face_index, @ptrCast(@alignCast(aface)));
}

pub fn open_face(library: Library, args: [*c]const OpenArgs, face_index: IntLong, aface: [*c]Face) ErrorInt {
    return C.FT_Open_Face(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(args)), face_index, @ptrCast(@alignCast(aface)));
}

pub fn attach_file(face: Face, filepathname: [*c]const u8) ErrorInt {
    return C.FT_Attach_File(@ptrCast(@alignCast(face)), filepathname);
}

pub fn attach_stream(face: Face, parameters: [*c]const OpenArgs) ErrorInt {
    return C.FT_Attach_Stream(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(parameters)));
}

pub fn reference_face(face: Face) ErrorInt {
    return C.FT_Reference_Face(@ptrCast(@alignCast(face)));
}

pub fn done_face(face: Face) ErrorInt {
    return C.FT_Done_Face(@ptrCast(@alignCast(face)));
}

pub fn select_size(face: Face, strike_index: Int) ErrorInt {
    return C.FT_Select_Size(@ptrCast(@alignCast(face)), strike_index);
}

pub fn request_size(face: Face, req: SizeRequest) ErrorInt {
    return C.FT_Request_Size(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(req)));
}

pub fn set_char_size(face: Face, char_width: F26Dot6, char_height: F26Dot6, horz_resolution: Uint, vert_resolution: Uint) ErrorInt {
    return C.FT_Set_Char_Size(@ptrCast(@alignCast(face)), char_width, char_height, horz_resolution, vert_resolution);
}

pub fn set_pixel_sizes(face: Face, pixel_width: Uint, pixel_height: Uint) ErrorInt {
    return C.FT_Set_Pixel_Sizes(@ptrCast(@alignCast(face)), pixel_width, pixel_height);
}

pub fn load_glyph(face: Face, glyph_index: Uint, load_flags: Int32) ErrorInt {
    return C.FT_Load_Glyph(@ptrCast(@alignCast(face)), glyph_index, load_flags);
}

pub fn load_char(face: Face, char_code: UintLong, load_flags: Int32) ErrorInt {
    return C.FT_Load_Char(@ptrCast(@alignCast(face)), char_code, load_flags);
}

pub fn set_transform(face: Face, matrix: [*c]Matrix, delta: [*c]Vector) void {
    C.FT_Set_Transform(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(matrix)), @ptrCast(@alignCast(delta)));
}

pub fn get_transform(face: Face, matrix: [*c]Matrix, delta: [*c]Vector) void {
    C.FT_Get_Transform(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(matrix)), @ptrCast(@alignCast(delta)));
}

pub fn render_glyph(slot: GlyphSlot, render_mode: RenderMode) ErrorInt {
    return C.FT_Render_Glyph(@ptrCast(@alignCast(slot)), render_mode.to_c());
}

pub fn get_kerning(face: Face, left_glyph: Uint, right_glyph: Uint, kern_mode: KerningMode, akerning: [*c]Vector) ErrorInt {
    return C.FT_Get_Kerning(@ptrCast(@alignCast(face)), left_glyph, right_glyph, kern_mode.to_c(), @ptrCast(@alignCast(akerning)));
}

pub fn get_track_kerning(face: Face, point_size: IntFixed, degree: Int, akerning: [*c]IntFixed) ErrorInt {
    return C.FT_Get_Track_Kerning(@ptrCast(@alignCast(face)), point_size, degree, @ptrCast(@alignCast(akerning)));
}

pub fn select_charmap(face: Face, encoding: Encoding) ErrorInt {
    return C.FT_Select_Charmap(@ptrCast(@alignCast(face)), encoding.to_c());
}

pub fn set_charmap(face: Face, charmap: CharMap) ErrorInt {
    return C.FT_Set_Charmap(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(charmap)));
}

pub fn get_charmap_index(charmap: CharMap) Int {
    return C.FT_Get_Charmap_Index(@ptrCast(@alignCast(charmap)));
}

pub fn get_char_index(face: Face, charcode: UintLong) Uint {
    return C.FT_Get_Char_Index(@ptrCast(@alignCast(face)), charcode);
}

pub fn get_first_char(face: Face, agindex: [*c]Uint) UintLong {
    return C.FT_Get_First_Char(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(agindex)));
}

pub fn get_next_char(face: Face, char_code: UintLong, agindex: [*c]Uint) UintLong {
    return C.FT_Get_Next_Char(@ptrCast(@alignCast(face)), char_code, @ptrCast(@alignCast(agindex)));
}

pub fn face_properties(face: Face, num_properties: Uint, properties: [*c]Parameter) ErrorInt {
    return C.FT_Face_Properties(@ptrCast(@alignCast(face)), num_properties, @ptrCast(@alignCast(properties)));
}

pub fn get_name_index(face: Face, glyph_name: [*c]const CharU) Uint {
    return C.FT_Get_Name_Index(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(glyph_name)));
}

pub fn get_glyph_name(face: Face, glyph_index: Uint, buffer: OpqPointer, buffer_max: Uint) ErrorInt {
    return C.FT_Get_Glyph_Name(@ptrCast(@alignCast(face)), glyph_index, buffer, buffer_max);
}

pub fn get_postscript_name(face: Face) [*c]const u8 {
    return C.FT_Get_Postscript_Name(@ptrCast(@alignCast(face)));
}

pub fn get_sub_glyph_info(glyph: GlyphSlot, sub_index: Uint, p_index: [*c]Int, p_flags: [*c]Uint, p_arg_1: [*c]Int, p_arg_2: [*c]Int, p_transform: [*c]Matrix) ErrorInt {
    return C.FT_Get_SubGlyph_Info(@ptrCast(@alignCast(glyph)), sub_index, @ptrCast(@alignCast(p_index)), @ptrCast(@alignCast(p_flags)), @ptrCast(@alignCast(p_arg_1)), @ptrCast(@alignCast(p_arg_2)), @ptrCast(@alignCast(p_transform)));
}

pub fn get_fstype_flags(face: Face) UIntShort {
    return C.FT_Get_FSType_Flags(@ptrCast(@alignCast(face)));
}

pub fn face_get_char_variant_index(face: Face, charcode: UintLong, variant_selector: UintLong) Uint {
    return C.FT_Face_GetCharVariantIndex(@ptrCast(@alignCast(face)), charcode, variant_selector);
}

pub fn face_get_char_variant_is_default(face: Face, charcode: UintLong, variant_selector: UintLong) Int {
    return C.FT_Face_GetCharVariantIsDefault(@ptrCast(@alignCast(face)), charcode, variant_selector);
}

pub fn face_get_variant_selectors(face: Face) [*c]UInt32 {
    return @ptrCast(C.FT_Face_GetVariantSelectors(@ptrCast(@alignCast(face))));
}

pub fn face_get_variants_of_char(face: Face, charcode: UintLong) [*c]UInt32 {
    return @ptrCast(C.FT_Face_GetVariantsOfChar(@ptrCast(@alignCast(face)), charcode));
}

pub fn face_get_chars_of_variant(face: Face, variant_selector: UintLong) [*c]UInt32 {
    return @ptrCast(C.FT_Face_GetCharsOfVariant(@ptrCast(@alignCast(face)), variant_selector));
}

pub fn mul_div(a: IntLong, b: IntLong, c: IntLong) IntLong {
    return C.FT_MulDiv(a, b, c);
}

pub fn mul_fix(a: IntLong, b: IntLong) IntLong {
    return C.FT_MulFix(a, b);
}

pub fn div_fix(a: IntLong, b: IntLong) IntLong {
    return C.FT_DivFix(a, b);
}

pub fn round_fix(a: IntFixed) IntFixed {
    return C.FT_RoundFix(a);
}

pub fn ceil_fix(a: IntFixed) IntFixed {
    return C.FT_CeilFix(a);
}

pub fn floor_fix(a: IntFixed) IntFixed {
    return C.FT_FloorFix(a);
}

pub fn vector_transform(vector: [*c]Vector, matrix: [*c]const Matrix) void {
    C.FT_Vector_Transform(@ptrCast(@alignCast(vector)), @ptrCast(@alignCast(matrix)));
}

pub fn library_version(library: Library, amajor: [*c]Int, aminor: [*c]Int, apatch: [*c]Int) void {
    C.FT_Library_Version(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(amajor)), @ptrCast(@alignCast(aminor)), @ptrCast(@alignCast(apatch)));
}

pub fn face_check_truetype_patents(face: Face) IntBool {
    return C.FT_Face_CheckTrueTypePatents(@ptrCast(@alignCast(face)));
}

pub fn face_set_unpatented_hinting(face: Face, value: IntBool) IntBool {
    return C.FT_Face_SetUnpatentedHinting(@ptrCast(@alignCast(face)), value);
}

pub fn outline_get_bbox(outline: [*c]Outline, abbox: [*c]BBox) ErrorInt {
    return C.FT_Outline_Get_BBox(@ptrCast(@alignCast(outline)), @ptrCast(@alignCast(abbox)));
}

pub fn get_bdf_charset_id(face: Face, acharset_encoding: [*c][*c]const u8, acharset_registry: [*c][*c]const u8) ErrorInt {
    return C.FT_Get_BDF_Charset_ID(@ptrCast(@alignCast(face)), acharset_encoding, acharset_registry);
}

pub fn get_bdf_property(face: Face, prop_name: [*c]const u8, aproperty: [*c]BDFPropertyRec) ErrorInt {
    return C.FT_Get_BDF_Property(@ptrCast(@alignCast(face)), prop_name, @ptrCast(@alignCast(aproperty)));
}

pub fn palette_data_get(face: Face, apalette: [*c]PaletteData) ErrorInt {
    return C.FT_Palette_Data_Get(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(apalette)));
}

pub fn palette_select(face: Face, palette_index: UIntShort, apalette: [*c][*c]Color) ErrorInt {
    return C.FT_Palette_Select(@ptrCast(@alignCast(face)), palette_index, @ptrCast(@alignCast(apalette)));
}

pub fn palette_set_foreground_color(face: Face, foreground_color: Color) ErrorInt {
    return C.FT_Palette_Set_Foreground_Color(@ptrCast(@alignCast(face)), foreground_color.to_c());
}

pub fn get_color_glyph_layer(face: Face, base_glyph: Uint, aglyph_index: [*c]Uint, acolor_index: [*c]Uint, iterator: [*c]LayerIterator) IntBool {
    return C.FT_Get_Color_Glyph_Layer(@ptrCast(@alignCast(face)), base_glyph, @ptrCast(@alignCast(aglyph_index)), @ptrCast(@alignCast(acolor_index)), @ptrCast(@alignCast(iterator)));
}

pub fn get_color_glyph_paint(face: Face, base_glyph: Uint, root_transform: ColorRootTransform, paint: [*c]OpaquePaint) IntBool {
    return C.FT_Get_Color_Glyph_Paint(@ptrCast(@alignCast(face)), base_glyph, root_transform.to_c(), @ptrCast(@alignCast(paint)));
}

pub fn get_color_glyph_clip_box(face: Face, base_glyph: Uint, clip_box: [*c]FT_ClipBox) IntBool {
    return C.FT_Get_Color_Glyph_ClipBox(@ptrCast(@alignCast(face)), base_glyph, @ptrCast(@alignCast(clip_box)));
}

pub fn get_paint_layers(face: Face, iterator: [*c]LayerIterator, paint: [*c]OpaquePaint) IntBool {
    return C.FT_Get_Paint_Layers(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(iterator)), @ptrCast(@alignCast(paint)));
}

pub fn get_colorline_stops(face: Face, color_stop: [*c]ColorStop, iterator: [*c]ColorStopIterator) IntBool {
    return C.FT_Get_Colorline_Stops(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(color_stop)), @ptrCast(@alignCast(iterator)));
}

pub fn get_paint(face: Face, opaque_paint: OpaquePaint, paint: [*c]FT_COLR_Paint) IntBool {
    return C.FT_Get_Paint(@ptrCast(@alignCast(face)), opaque_paint, @ptrCast(@alignCast(paint)));
}

pub fn bitmap_init(abitmap: [*c]Bitmap) void {
    C.FT_Bitmap_Init(@ptrCast(@alignCast(abitmap)));
}

pub fn bitmap_new(abitmap: [*c]Bitmap) void {
    C.FT_Bitmap_New(@ptrCast(@alignCast(abitmap)));
}

pub fn bitmap_copy(library: Library, source: [*c]const Bitmap, target: [*c]Bitmap) ErrorInt {
    return C.FT_Bitmap_Copy(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(source)), @ptrCast(@alignCast(target)));
}

pub fn bitmap_embolden(library: Library, bitmap: [*c]Bitmap, x_strength: IntPos, y_strength: IntPos) ErrorInt {
    return C.FT_Bitmap_Embolden(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(bitmap)), x_strength, y_strength);
}

pub fn bitmap_convert(library: Library, source: [*c]const Bitmap, target: [*c]Bitmap, alignment: Int) ErrorInt {
    return C.FT_Bitmap_Convert(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(source)), @ptrCast(@alignCast(target)), alignment);
}

pub fn bitmap_blend(library: Library, source: [*c]const Bitmap, source_offset: Vector, target: [*c]Bitmap, atarget_offset: [*c]Vector, color: Color) ErrorInt {
    return C.FT_Bitmap_Blend(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(source)), source_offset.to_c(), @ptrCast(@alignCast(target)), @ptrCast(@alignCast(atarget_offset)), color.to_c());
}

pub fn glyph_slot_own_bitmap(slot: GlyphSlot) ErrorInt {
    return C.FT_GlyphSlot_Own_Bitmap(@ptrCast(@alignCast(slot)));
}

pub fn bitmap_done(library: Library, bitmap: [*c]Bitmap) ErrorInt {
    return C.FT_Bitmap_Done(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(bitmap)));
}

pub fn new_glyph(library: Library, format: GlyphFormat, aglyph: [*c]Glyph) ErrorInt {
    return C.FT_New_Glyph(@ptrCast(@alignCast(library)), format.to_c(), @ptrCast(@alignCast(aglyph)));
}

pub fn get_glyph(slot: GlyphSlot, aglyph: [*c]Glyph) ErrorInt {
    return C.FT_Get_Glyph(@ptrCast(@alignCast(slot)), @ptrCast(@alignCast(aglyph)));
}

pub fn glyph_copy(source: Glyph, target: [*c]Glyph) ErrorInt {
    return C.FT_Glyph_Copy(@ptrCast(@alignCast(source)), @ptrCast(@alignCast(target)));
}

pub fn glyph_transform(glyph: Glyph, matrix: [*c]const Matrix, delta: [*c]const Vector) ErrorInt {
    return C.FT_Glyph_Transform(@ptrCast(@alignCast(glyph)), @ptrCast(@alignCast(matrix)), @ptrCast(@alignCast(delta)));
}

pub fn glyph_get_cbox(glyph: Glyph, bbox_mode: GlyphBBoxMode, acbox: [*c]BBox) void {
    C.FT_Glyph_Get_CBox(@ptrCast(@alignCast(glyph)), bbox_mode.to_c(), @ptrCast(@alignCast(acbox)));
}

pub fn glyph_to_bitmap(the_glyph: [*c]Glyph, render_mode: RenderMode, origin: [*c]const Vector, destroy: IntBool) ErrorInt {
    return C.FT_Glyph_To_Bitmap(@ptrCast(@alignCast(the_glyph)), render_mode.to_c(), @ptrCast(@alignCast(origin)), destroy);
}

pub fn done_glyph(glyph: Glyph) void {
    C.FT_Done_Glyph(@ptrCast(@alignCast(glyph)));
}

pub fn matrix_multiply(a: [*c]const Matrix, b: [*c]Matrix) void {
    C.FT_Matrix_Multiply(@ptrCast(@alignCast(a)), @ptrCast(@alignCast(b)));
}

pub fn matrix_invert(matrix: [*c]Matrix) ErrorInt {
    return C.FT_Matrix_Invert(@ptrCast(@alignCast(matrix)));
}

pub fn manager_new(library: Library, max_faces: Uint, max_sizes: Uint, max_bytes: UintLong, requester: FaceRequester, req_data: OpqPointer, amanager: [*c]Manager) ErrorInt {
    return C.FTC_Manager_New(@ptrCast(@alignCast(library)), max_faces, max_sizes, max_bytes, @ptrCast(@alignCast(requester)), req_data, @ptrCast(@alignCast(amanager)));
}

pub fn manager_reset(manager: Manager) void {
    C.FTC_Manager_Reset(@ptrCast(@alignCast(manager)));
}

pub fn manager_done(manager: Manager) void {
    C.FTC_Manager_Done(@ptrCast(@alignCast(manager)));
}

pub fn manager_lookup_face(manager: Manager, face_id: FaceID, aface: [*c]Face) ErrorInt {
    return C.FTC_Manager_LookupFace(@ptrCast(@alignCast(manager)), face_id, @ptrCast(@alignCast(aface)));
}

pub fn manager_lookup_size(manager: Manager, scaler: Scaler, asize: [*c]Size) ErrorInt {
    return C.FTC_Manager_LookupSize(@ptrCast(@alignCast(manager)), @ptrCast(@alignCast(scaler)), @ptrCast(@alignCast(asize)));
}

pub fn node_unref(node: Node, manager: Manager) void {
    C.FTC_Node_Unref(@ptrCast(@alignCast(node)), @ptrCast(@alignCast(manager)));
}

pub fn manager_remove_face_id(manager: Manager, face_id: FaceID) void {
    C.FTC_Manager_RemoveFaceID(@ptrCast(@alignCast(manager)), face_id);
}

pub fn cmap_cache_new(manager: Manager, acache: [*c]CMapCache) ErrorInt {
    return C.FTC_CMapCache_New(@ptrCast(@alignCast(manager)), @ptrCast(@alignCast(acache)));
}

pub fn cmap_cache_lookup(cache: CMapCache, face_id: FaceID, cmap_index: Int, char_code: UInt32) Uint {
    return C.FTC_CMapCache_Lookup(@ptrCast(@alignCast(cache)), face_id, cmap_index, char_code);
}

pub fn image_cache_new(manager: Manager, acache: [*c]ImageCache) ErrorInt {
    return C.FTC_ImageCache_New(@ptrCast(@alignCast(manager)), @ptrCast(@alignCast(acache)));
}

pub fn image_cache_lookup(cache: ImageCache, image_type: ImageType, gindex: Uint, aglyph: [*c]Glyph, anode: [*c]Node) ErrorInt {
    return C.FTC_ImageCache_Lookup(@ptrCast(@alignCast(cache)), @ptrCast(@alignCast(image_type)), gindex, @ptrCast(@alignCast(aglyph)), @ptrCast(@alignCast(anode)));
}

pub fn image_cache_lookup_scaler(cache: ImageCache, scaler: Scaler, load_flags: UintLong, gindex: Uint, aglyph: [*c]Glyph, anode: [*c]Node) ErrorInt {
    return C.FTC_ImageCache_LookupScaler(@ptrCast(@alignCast(cache)), @ptrCast(@alignCast(scaler)), load_flags, gindex, @ptrCast(@alignCast(aglyph)), @ptrCast(@alignCast(anode)));
}

pub fn sbit_cache_new(manager: Manager, acache: [*c]SBitCache) ErrorInt {
    return C.FTC_SBitCache_New(@ptrCast(@alignCast(manager)), @ptrCast(@alignCast(acache)));
}

pub fn sbit_cache_lookup(cache: SBitCache, image_type: ImageType, gindex: Uint, sbit: [*c]SBit, anode: [*c]Node) ErrorInt {
    return C.FTC_SBitCache_Lookup(@ptrCast(@alignCast(cache)), @ptrCast(@alignCast(image_type)), gindex, @ptrCast(@alignCast(sbit)), @ptrCast(@alignCast(anode)));
}

pub fn sbit_cache_lookup_scaler(cache: SBitCache, scaler: Scaler, load_flags: UintLong, gindex: Uint, sbit: [*c]SBit, anode: [*c]Node) ErrorInt {
    return C.FTC_SBitCache_LookupScaler(@ptrCast(@alignCast(cache)), @ptrCast(@alignCast(scaler)), load_flags, gindex, @ptrCast(@alignCast(sbit)), @ptrCast(@alignCast(anode)));
}

pub fn get_cid_registry_ordering_supplement(face: Face, registry: [*c][*c]const u8, ordering: [*c][*c]const u8, supplement: [*c]Int) ErrorInt {
    return C.FT_Get_CID_Registry_Ordering_Supplement(@ptrCast(@alignCast(face)), registry, ordering, @ptrCast(@alignCast(supplement)));
}

pub fn get_cid_is_internally_cid_keyed(face: Face, is_cid: [*c]IntBool) ErrorInt {
    return C.FT_Get_CID_Is_Internally_CID_Keyed(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(is_cid)));
}

pub fn get_cid_from_glyph_index(face: Face, glyph_index: Uint, cid: [*c]Uint) ErrorInt {
    return C.FT_Get_CID_From_Glyph_Index(@ptrCast(@alignCast(face)), glyph_index, @ptrCast(@alignCast(cid)));
}

pub fn get_font_format(face: Face) [*c]const u8 {
    return C.FT_Get_Font_Format(@ptrCast(@alignCast(face)));
}

pub fn get_x11_font_format(face: Face) [*c]const u8 {
    return C.FT_Get_X11_Font_Format(@ptrCast(@alignCast(face)));
}

pub fn get_gasp(face: Face, ppem: Uint) Int {
    return C.FT_Get_Gasp(@ptrCast(@alignCast(face)), ppem);
}

pub fn library_set_lcd_filter(library: Library, filter: LcdFilter) ErrorInt {
    return C.FT_Library_SetLcdFilter(@ptrCast(@alignCast(library)), filter.to_c());
}

pub fn library_set_lcd_filter_weights(library: Library, weights: [*c]u8) ErrorInt {
    return C.FT_Library_SetLcdFilterWeights(@ptrCast(@alignCast(library)), weights);
}

pub fn library_set_lcd_geometry(library: Library, sub: [*c]Vector) ErrorInt {
    return C.FT_Library_SetLcdGeometry(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(sub)));
}

pub fn list_find(list: List, data: ?*anyopaque) ListNode {
    return @ptrCast(C.FT_List_Find(@ptrCast(@alignCast(list)), data));
}

pub fn list_add(list: List, node: ListNode) void {
    C.FT_List_Add(@ptrCast(@alignCast(list)), @ptrCast(@alignCast(node)));
}

pub fn list_insert(list: List, node: ListNode) void {
    C.FT_List_Insert(@ptrCast(@alignCast(list)), @ptrCast(@alignCast(node)));
}

pub fn list_remove(list: List, node: ListNode) void {
    C.FT_List_Remove(@ptrCast(@alignCast(list)), @ptrCast(@alignCast(node)));
}

pub fn list_up(list: List, node: ListNode) void {
    C.FT_List_Up(@ptrCast(@alignCast(list)), @ptrCast(@alignCast(node)));
}

pub fn list_iterate(list: List, iterator: ListIterator, user: ?*anyopaque) ErrorInt {
    return C.FT_List_Iterate(@ptrCast(@alignCast(list)), @ptrCast(@alignCast(iterator)), user);
}

pub fn list_finalize(list: List, destroy: ListDestructor, memory: Memory, user: ?*anyopaque) void {
    C.FT_List_Finalize(@ptrCast(@alignCast(list)), @ptrCast(@alignCast(destroy)), @ptrCast(@alignCast(memory)), user);
}

pub fn get_multi_master(face: Face, amaster: [*c]FT_Multi_Master) ErrorInt {
    return C.FT_Get_Multi_Master(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(amaster)));
}

pub fn get_mm_var(face: Face, amaster: [*c][*c]FT_MM_Var) ErrorInt {
    return C.FT_Get_MM_Var(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(amaster)));
}

pub fn done_mm_var(library: Library, amaster: [*c]FT_MM_Var) ErrorInt {
    return C.FT_Done_MM_Var(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(amaster)));
}

pub fn set_mm_design_coordinates(face: Face, num_coords: Uint, coords: [*c]IntLong) ErrorInt {
    return C.FT_Set_MM_Design_Coordinates(@ptrCast(@alignCast(face)), num_coords, @ptrCast(@alignCast(coords)));
}

pub fn set_var_design_coordinates(face: Face, num_coords: Uint, coords: [*c]IntFixed) ErrorInt {
    return C.FT_Set_Var_Design_Coordinates(@ptrCast(@alignCast(face)), num_coords, @ptrCast(@alignCast(coords)));
}

pub fn get_var_design_coordinates(face: Face, num_coords: Uint, coords: [*c]IntFixed) ErrorInt {
    return C.FT_Get_Var_Design_Coordinates(@ptrCast(@alignCast(face)), num_coords, @ptrCast(@alignCast(coords)));
}

pub fn set_mm_blend_coordinates(face: Face, num_coords: Uint, coords: [*c]IntFixed) ErrorInt {
    return C.FT_Set_MM_Blend_Coordinates(@ptrCast(@alignCast(face)), num_coords, @ptrCast(@alignCast(coords)));
}

pub fn get_mm_blend_coordinates(face: Face, num_coords: Uint, coords: [*c]IntFixed) ErrorInt {
    return C.FT_Get_MM_Blend_Coordinates(@ptrCast(@alignCast(face)), num_coords, @ptrCast(@alignCast(coords)));
}

pub fn set_var_blend_coordinates(face: Face, num_coords: Uint, coords: [*c]IntFixed) ErrorInt {
    return C.FT_Set_Var_Blend_Coordinates(@ptrCast(@alignCast(face)), num_coords, @ptrCast(@alignCast(coords)));
}

pub fn get_var_blend_coordinates(face: Face, num_coords: Uint, coords: [*c]IntFixed) ErrorInt {
    return C.FT_Get_Var_Blend_Coordinates(@ptrCast(@alignCast(face)), num_coords, @ptrCast(@alignCast(coords)));
}

pub fn set_mm_weight_vector(face: Face, len: Uint, weightvector: [*c]IntFixed) ErrorInt {
    return C.FT_Set_MM_WeightVector(@ptrCast(@alignCast(face)), len, @ptrCast(@alignCast(weightvector)));
}

pub fn get_mm_weight_vector(face: Face, len: [*c]Uint, weightvector: [*c]IntFixed) ErrorInt {
    return C.FT_Get_MM_WeightVector(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(len)), @ptrCast(@alignCast(weightvector)));
}

pub fn get_var_axis_flags(master: [*c]FT_MM_Var, axis_index: Uint, flags: [*c]Uint) ErrorInt {
    return C.FT_Get_Var_Axis_Flags(@ptrCast(@alignCast(master)), axis_index, @ptrCast(@alignCast(flags)));
}

pub fn set_named_instance(face: Face, instance_index: Uint) ErrorInt {
    return C.FT_Set_Named_Instance(@ptrCast(@alignCast(face)), instance_index);
}

pub fn get_default_named_instance(face: Face, instance_index: [*c]Uint) ErrorInt {
    return C.FT_Get_Default_Named_Instance(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(instance_index)));
}

pub fn add_module(library: Library, clazz: [*c]const FT_Module_Class) ErrorInt {
    return C.FT_Add_Module(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(clazz)));
}

pub fn get_module(library: Library, module_name: [*c]const u8) Module {
    return @ptrCast(C.FT_Get_Module(@ptrCast(@alignCast(library)), module_name));
}

pub fn remove_module(library: Library, module: Module) ErrorInt {
    return C.FT_Remove_Module(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(module)));
}

pub fn property_set(library: Library, module_name: [*c]const CharU, property_name: [*c]const CharU, value: ?*const anyopaque) ErrorInt {
    return C.FT_Property_Set(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(module_name)), @ptrCast(@alignCast(property_name)), value);
}

pub fn property_get(library: Library, module_name: [*c]const CharU, property_name: [*c]const CharU, value: ?*anyopaque) ErrorInt {
    return C.FT_Property_Get(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(module_name)), @ptrCast(@alignCast(property_name)), value);
}

pub fn set_default_properties(library: Library) void {
    C.FT_Set_Default_Properties(@ptrCast(@alignCast(library)));
}

pub fn reference_library(library: Library) ErrorInt {
    return C.FT_Reference_Library(@ptrCast(@alignCast(library)));
}

pub fn new_library(memory: Memory, alibrary: [*c]Library) ErrorInt {
    return C.FT_New_Library(@ptrCast(@alignCast(memory)), @ptrCast(@alignCast(alibrary)));
}

pub fn done_library(library: Library) ErrorInt {
    return C.FT_Done_Library(@ptrCast(@alignCast(library)));
}

pub fn set_debug_hook(library: Library, hook_index: Uint, debug_hook: DebugHookFunc) void {
    C.FT_Set_Debug_Hook(@ptrCast(@alignCast(library)), hook_index, @ptrCast(@alignCast(debug_hook)));
}

pub fn add_default_modules(library: Library) void {
    C.FT_Add_Default_Modules(@ptrCast(@alignCast(library)));
}

pub fn get_truetype_engine_type(library: Library) TrueTypeEngineType {
    return TrueTypeEngineType.from_c(C.FT_Get_TrueType_Engine_Type(@ptrCast(@alignCast(library))));
}

pub fn open_type_validate(face: Face, validation_flags: Uint, base_table: [*c]Bytes, gdef_table: [*c]Bytes, gpos_table: [*c]Bytes, gsub_table: [*c]Bytes, jstf_table: [*c]Bytes) ErrorInt {
    return C.FT_OpenType_Validate(@ptrCast(@alignCast(face)), validation_flags, @ptrCast(@alignCast(base_table)), @ptrCast(@alignCast(gdef_table)), @ptrCast(@alignCast(gpos_table)), @ptrCast(@alignCast(gsub_table)), @ptrCast(@alignCast(jstf_table)));
}

pub fn open_type_free(face: Face, table: Bytes) void {
    C.FT_OpenType_Free(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(table)));
}

pub fn outline_decompose(outline: [*c]Outline, func_interface: [*c]const OutlineFuncs, user: ?*anyopaque) ErrorInt {
    return C.FT_Outline_Decompose(@ptrCast(@alignCast(outline)), @ptrCast(@alignCast(func_interface)), user);
}

pub fn outline_new(library: Library, num_points: Uint, num_contours: Int, anoutline: [*c]Outline) ErrorInt {
    return C.FT_Outline_New(@ptrCast(@alignCast(library)), num_points, num_contours, @ptrCast(@alignCast(anoutline)));
}

pub fn outline_done(library: Library, outline: [*c]Outline) ErrorInt {
    return C.FT_Outline_Done(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(outline)));
}

pub fn outline_check(outline: [*c]Outline) ErrorInt {
    return C.FT_Outline_Check(@ptrCast(@alignCast(outline)));
}

pub fn outline_get_cbox(outline: [*c]const Outline, acbox: [*c]BBox) void {
    C.FT_Outline_Get_CBox(@ptrCast(@alignCast(outline)), @ptrCast(@alignCast(acbox)));
}

pub fn outline_translate(outline: [*c]const Outline, x_offset: IntPos, y_offset: IntPos) void {
    C.FT_Outline_Translate(@ptrCast(@alignCast(outline)), x_offset, y_offset);
}

pub fn outline_copy(source: [*c]const Outline, target: [*c]Outline) ErrorInt {
    return C.FT_Outline_Copy(@ptrCast(@alignCast(source)), @ptrCast(@alignCast(target)));
}

pub fn outline_transform(outline: [*c]const Outline, matrix: [*c]const Matrix) void {
    C.FT_Outline_Transform(@ptrCast(@alignCast(outline)), @ptrCast(@alignCast(matrix)));
}

pub fn outline_embolden(outline: [*c]Outline, strength: IntPos) ErrorInt {
    return C.FT_Outline_Embolden(@ptrCast(@alignCast(outline)), strength);
}

pub fn outline_embolden_xy(outline: [*c]Outline, xstrength: IntPos, ystrength: IntPos) ErrorInt {
    return C.FT_Outline_EmboldenXY(@ptrCast(@alignCast(outline)), xstrength, ystrength);
}

pub fn outline_reverse(outline: [*c]Outline) void {
    C.FT_Outline_Reverse(@ptrCast(@alignCast(outline)));
}

pub fn outline_get_bitmap(library: Library, outline: [*c]Outline, abitmap: [*c]const Bitmap) ErrorInt {
    return C.FT_Outline_Get_Bitmap(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(outline)), @ptrCast(@alignCast(abitmap)));
}

pub fn outline_render(library: Library, outline: [*c]Outline, params: [*c]RasterParams) ErrorInt {
    return C.FT_Outline_Render(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(outline)), @ptrCast(@alignCast(params)));
}

pub fn outline_get_orientation(outline: [*c]Outline) Orientation {
    return Orientation.from_c(C.FT_Outline_Get_Orientation(@ptrCast(@alignCast(outline))));
}

pub fn get_pfr_metrics(face: Face, aoutline_resolution: [*c]Uint, ametrics_resolution: [*c]Uint, ametrics_x_scale: [*c]IntFixed, ametrics_y_scale: [*c]IntFixed) ErrorInt {
    return C.FT_Get_PFR_Metrics(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(aoutline_resolution)), @ptrCast(@alignCast(ametrics_resolution)), @ptrCast(@alignCast(ametrics_x_scale)), @ptrCast(@alignCast(ametrics_y_scale)));
}

pub fn get_pfr_kerning(face: Face, left: Uint, right: Uint, avector: [*c]Vector) ErrorInt {
    return C.FT_Get_PFR_Kerning(@ptrCast(@alignCast(face)), left, right, @ptrCast(@alignCast(avector)));
}

pub fn get_pfr_advance(face: Face, gindex: Uint, aadvance: [*c]IntPos) ErrorInt {
    return C.FT_Get_PFR_Advance(@ptrCast(@alignCast(face)), gindex, @ptrCast(@alignCast(aadvance)));
}

pub fn get_renderer(library: Library, format: GlyphFormat) Renderer {
    return @ptrCast(C.FT_Get_Renderer(@ptrCast(@alignCast(library)), format.to_c()));
}

pub fn set_renderer(library: Library, renderer: Renderer, num_params: Uint, parameters: [*c]Parameter) ErrorInt {
    return C.FT_Set_Renderer(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(renderer)), num_params, @ptrCast(@alignCast(parameters)));
}

pub fn get_sfnt_name_count(face: Face) Uint {
    return C.FT_Get_Sfnt_Name_Count(@ptrCast(@alignCast(face)));
}

pub fn get_sfnt_name(face: Face, idx: Uint, aname: [*c]FT_SfntName) ErrorInt {
    return C.FT_Get_Sfnt_Name(@ptrCast(@alignCast(face)), idx, @ptrCast(@alignCast(aname)));
}

pub fn get_sfnt_lang_tag(face: Face, lang_id: Uint, alang_tag: [*c]FT_SfntLangTag) ErrorInt {
    return C.FT_Get_Sfnt_LangTag(@ptrCast(@alignCast(face)), lang_id, @ptrCast(@alignCast(alang_tag)));
}

pub fn new_size(face: Face, size: [*c]Size) ErrorInt {
    return C.FT_New_Size(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(size)));
}

pub fn done_size(size: Size) ErrorInt {
    return C.FT_Done_Size(@ptrCast(@alignCast(size)));
}

pub fn activate_size(size: Size) ErrorInt {
    return C.FT_Activate_Size(@ptrCast(@alignCast(size)));
}

pub fn outline_get_inside_border(outline: [*c]Outline) StrokerBorder {
    return StrokerBorder.from_c(C.FT_Outline_GetInsideBorder(@ptrCast(@alignCast(outline))));
}

pub fn outline_get_outside_border(outline: [*c]Outline) StrokerBorder {
    return StrokerBorder.from_c(C.FT_Outline_GetOutsideBorder(@ptrCast(@alignCast(outline))));
}

pub fn stroker_new(library: Library, astroker: [*c]Stroker) ErrorInt {
    return C.FT_Stroker_New(@ptrCast(@alignCast(library)), @ptrCast(@alignCast(astroker)));
}

pub fn stroker_set(stroker: Stroker, radius: IntFixed, line_cap: StrokerLineCap, line_join: StrokerLineJoin, miter_limit: IntFixed) void {
    C.FT_Stroker_Set(@ptrCast(@alignCast(stroker)), radius, line_cap.to_c(), line_join.to_c(), miter_limit);
}

pub fn stroker_rewind(stroker: Stroker) void {
    C.FT_Stroker_Rewind(@ptrCast(@alignCast(stroker)));
}

pub fn stroker_parse_outline(stroker: Stroker, outline: [*c]Outline, opened: IntBool) ErrorInt {
    return C.FT_Stroker_ParseOutline(@ptrCast(@alignCast(stroker)), @ptrCast(@alignCast(outline)), opened);
}

pub fn stroker_begin_subpath(stroker: Stroker, to: [*c]Vector, open: IntBool) ErrorInt {
    return C.FT_Stroker_BeginSubPath(@ptrCast(@alignCast(stroker)), @ptrCast(@alignCast(to)), open);
}

pub fn stroker_end_subpath(stroker: Stroker) ErrorInt {
    return C.FT_Stroker_EndSubPath(@ptrCast(@alignCast(stroker)));
}

pub fn stroker_line_to(stroker: Stroker, to: [*c]Vector) ErrorInt {
    return C.FT_Stroker_LineTo(@ptrCast(@alignCast(stroker)), @ptrCast(@alignCast(to)));
}

pub fn stroker_conic_to(stroker: Stroker, control: [*c]Vector, to: [*c]Vector) ErrorInt {
    return C.FT_Stroker_ConicTo(@ptrCast(@alignCast(stroker)), @ptrCast(@alignCast(control)), @ptrCast(@alignCast(to)));
}

pub fn stroker_cubic_to(stroker: Stroker, control_1: [*c]Vector, control_2: [*c]Vector, to: [*c]Vector) ErrorInt {
    return C.FT_Stroker_CubicTo(@ptrCast(@alignCast(stroker)), @ptrCast(@alignCast(control_1)), @ptrCast(@alignCast(control_2)), @ptrCast(@alignCast(to)));
}

pub fn stroker_get_border_counts(stroker: Stroker, border: StrokerBorder, anum_points: [*c]Uint, anum_contours: [*c]Uint) ErrorInt {
    return C.FT_Stroker_GetBorderCounts(@ptrCast(@alignCast(stroker)), border.to_c(), @ptrCast(@alignCast(anum_points)), @ptrCast(@alignCast(anum_contours)));
}

pub fn stroker_export_border(stroker: Stroker, border: StrokerBorder, outline: [*c]Outline) void {
    C.FT_Stroker_ExportBorder(@ptrCast(@alignCast(stroker)), border.to_c(), @ptrCast(@alignCast(outline)));
}

pub fn stroker_get_counts(stroker: Stroker, anum_points: [*c]Uint, anum_contours: [*c]Uint) ErrorInt {
    return C.FT_Stroker_GetCounts(@ptrCast(@alignCast(stroker)), @ptrCast(@alignCast(anum_points)), @ptrCast(@alignCast(anum_contours)));
}

pub fn stroker_export(stroker: Stroker, outline: [*c]Outline) void {
    C.FT_Stroker_Export(@ptrCast(@alignCast(stroker)), @ptrCast(@alignCast(outline)));
}

pub fn stroker_done(stroker: Stroker) void {
    C.FT_Stroker_Done(@ptrCast(@alignCast(stroker)));
}

pub fn glyph_stroke(pglyph: [*c]Glyph, stroker: Stroker, destroy: IntBool) ErrorInt {
    return C.FT_Glyph_Stroke(@ptrCast(@alignCast(pglyph)), @ptrCast(@alignCast(stroker)), destroy);
}

pub fn glyph_stroke_border(pglyph: [*c]Glyph, stroker: Stroker, inside: IntBool, destroy: IntBool) ErrorInt {
    return C.FT_Glyph_StrokeBorder(@ptrCast(@alignCast(pglyph)), @ptrCast(@alignCast(stroker)), inside, destroy);
}

pub fn glyph_slot_embolden(slot: GlyphSlot) void {
    C.FT_GlyphSlot_Embolden(@ptrCast(@alignCast(slot)));
}

pub fn glyph_slot_adjust_weight(slot: GlyphSlot, xdelta: IntFixed, ydelta: IntFixed) void {
    C.FT_GlyphSlot_AdjustWeight(@ptrCast(@alignCast(slot)), xdelta, ydelta);
}

pub fn glyph_slot_oblique(slot: GlyphSlot) void {
    C.FT_GlyphSlot_Oblique(@ptrCast(@alignCast(slot)));
}

pub fn glyph_slot_slant(slot: GlyphSlot, xslant: IntFixed, yslant: IntFixed) void {
    C.FT_GlyphSlot_Slant(@ptrCast(@alignCast(slot)), xslant, yslant);
}

pub fn get_sfnt_table(face: Face, tag: SfntTag) ?*anyopaque {
    return C.FT_Get_Sfnt_Table(@ptrCast(@alignCast(face)), tag.to_c());
}

pub fn load_sfnt_table(face: Face, tag: UintLong, offset: IntLong, buffer: [*c]Byte, length: [*c]UintLong) ErrorInt {
    return C.FT_Load_Sfnt_Table(@ptrCast(@alignCast(face)), tag, offset, @ptrCast(@alignCast(buffer)), @ptrCast(@alignCast(length)));
}

pub fn sfnt_table_info(face: Face, table_index: Uint, tag: [*c]UintLong, length: [*c]UintLong) ErrorInt {
    return C.FT_Sfnt_Table_Info(@ptrCast(@alignCast(face)), table_index, @ptrCast(@alignCast(tag)), @ptrCast(@alignCast(length)));
}

pub fn get_cmap_language_id(charmap: CharMap) UintLong {
    return C.FT_Get_CMap_Language_ID(@ptrCast(@alignCast(charmap)));
}

pub fn get_cmap_format(charmap: CharMap) IntLong {
    return C.FT_Get_CMap_Format(@ptrCast(@alignCast(charmap)));
}

pub fn sin(angle: Angle) IntFixed {
    return C.FT_Sin(angle);
}

pub fn cos(angle: Angle) IntFixed {
    return C.FT_Cos(angle);
}

pub fn tan(angle: Angle) IntFixed {
    return C.FT_Tan(angle);
}

pub fn atan_2(x: IntFixed, y: IntFixed) Angle {
    return C.FT_Atan2(x, y);
}

pub fn angle_diff(angle_1: Angle, angle_2: Angle) Angle {
    return C.FT_Angle_Diff(angle_1, angle_2);
}

pub fn vector_unit(vec: [*c]Vector, angle: Angle) void {
    C.FT_Vector_Unit(@ptrCast(@alignCast(vec)), angle);
}

pub fn vector_rotate(vec: [*c]Vector, angle: Angle) void {
    C.FT_Vector_Rotate(@ptrCast(@alignCast(vec)), angle);
}

pub fn vector_length(vec: [*c]Vector) IntFixed {
    return C.FT_Vector_Length(@ptrCast(@alignCast(vec)));
}

pub fn vector_polarize(vec: [*c]Vector, length: [*c]IntFixed, angle: [*c]Angle) void {
    C.FT_Vector_Polarize(@ptrCast(@alignCast(vec)), @ptrCast(@alignCast(length)), @ptrCast(@alignCast(angle)));
}

pub fn vector_from_polar(vec: [*c]Vector, length: IntFixed, angle: Angle) void {
    C.FT_Vector_From_Polar(@ptrCast(@alignCast(vec)), length, angle);
}

pub fn get_winfnt_header(face: Face, aheader: [*c]WinFNTHeaderRec) ErrorInt {
    return C.FT_Get_WinFNT_Header(@ptrCast(@alignCast(face)), @ptrCast(@alignCast(aheader)));
}

test "FreeType wrappers" {
    var library: Library = null;
    try std.testing.expectEqual(@as(ErrorInt, FT_Err_Ok), init_free_type(&library));
    defer _ = done_free_type(library);

    var major: Int = 0;
    var minor: Int = 0;
    var patch: Int = 0;
    if (library) |lib| {
        lib.version(&major, &minor, &patch);
    } else {
        library_version(library, &major, &minor, &patch);
    }
    try std.testing.expect(major == 2);
}
