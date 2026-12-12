//! Zig bindings for the FreeType public interface.
//! ### License: Zlib
//! ### Dependency Licenses:
//! - FreeType: (FTL / GPLv2) https://gitlab.freedesktop.org/freetype/freetype/-/blob/master/docs/FTL.TXT

// THE FOLLOWING LICENSE APPLIES TO _THIS_ SOURCE FILE ONLY
// Zlib license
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
const Flags = Root.Flags.Flags;

const dummy_alloc = AllocatorModule.Dummy.allocator_panic_free_noop;
const assert_with_reason = Assert.assert_with_reason;
const assert_with_reason_debug_only = Assert.assert_with_reason_debug_only;
const assert_unreachable = Assert.assert_unreachable;
const assert_unreachable_err = Assert.assert_unreachable_err;
const num_cast = Cast.num_cast;

const DEBUG_VAL = Utils.DebugPrint.debug_val;
const AABB = Root.AABB2.define_aabb2_type;

pub const GlyphRasterAdapter = @import("./Text_FreeType_GlyphRasterAdapter.zig");

comptime {
    if (build.is_test) {
        _ = @import("./Text_FreeType_GlyphRasterAdapter.zig");
    }
}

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
pub const Int16 = c_short;
pub const UInt16 = c_ushort;
pub const Int32 = c_int;
pub const UInt32 = c_uint;
pub const IntFast = c_int;
pub const UintFast = c_uint;
pub const Int64 = c_long;
pub const UInt64 = c_ulong;
pub const IntPos = c_long;
pub const IntBool = Common.BoolInt(u8);
pub const IntFWord = c_short;
pub const UintFWord = c_ushort;
pub const Int8 = i8;
pub const Byte = u8;
pub const Bytes = ?[*]const Byte;
pub const Tag = extern struct {
    val: UInt32,

    pub const to_c = c_non_opaque_conversions(Tag, UInt32).to_c;
    pub const from_c = c_non_opaque_conversions(Tag, UInt32).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Tag, UInt32).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Tag, UInt32).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Tag, UInt32).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Tag, UInt32).from_c_ptr_const;

    pub fn new(val: UInt32) Tag {
        return Tag{ .val = val };
    }

    pub fn raw_from_bytes(a: u8, b: u8, c: u8, d: u8) UInt32 {
        return (@as(UInt32, a) << 24) | (@as(UInt32, b) << 16) | (@as(UInt32, c) << 8) | @as(UInt32, d);
    }

    pub fn from_bytes(a: u8, b: u8, c: u8, d: u8) Tag {
        return Tag.new(raw_from_bytes(a, b, c, d));
    }
};
pub const Uint8 = u8;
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
// Enums and flags
// -----------------------------------------------------------------------------
pub const PixelMode = enum(u8) {
    NONE = C.FT_PIXEL_MODE_NONE,
    MONO = C.FT_PIXEL_MODE_MONO,
    GRAY = C.FT_PIXEL_MODE_GRAY,
    GRAY2 = C.FT_PIXEL_MODE_GRAY2,
    GRAY4 = C.FT_PIXEL_MODE_GRAY4,
    LCD = C.FT_PIXEL_MODE_LCD,
    LCD_V = C.FT_PIXEL_MODE_LCD_V,
    BGRA = C.FT_PIXEL_MODE_BGRA,
    MAX = C.FT_PIXEL_MODE_MAX,
    _,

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
    _,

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
    _,

    pub const GB2312 = C.FT_ENCODING_GB2312;
    pub const MS_SJIS = C.FT_ENCODING_MS_SJIS;
    pub const MS_GB2312 = C.FT_ENCODING_MS_GB2312;
    pub const MS_BIG5 = C.FT_ENCODING_MS_BIG5;
    pub const MS_WANSUNG = C.FT_ENCODING_MS_WANSUNG;
    pub const MS_JOHAB = C.FT_ENCODING_MS_JOHAB;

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
    _,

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
    _,

    pub const to_c = c_enum_conversions(RenderMode, C.FT_Render_Mode).to_c;
    pub const from_c = c_enum_conversions(RenderMode, C.FT_Render_Mode).from_c;
};

pub const KerningMode = enum(c_uint) {
    DEFAULT = C.FT_KERNING_DEFAULT,
    UNFITTED = C.FT_KERNING_UNFITTED,
    UNSCALED = C.FT_KERNING_UNSCALED,
    _,

    pub const to_c = c_enum_conversions(KerningMode, C.FT_Kerning_Mode).to_c;
    pub const from_c = c_enum_conversions(KerningMode, C.FT_Kerning_Mode).from_c;
};

pub const GlyphBBoxMode = enum(c_uint) {
    UNSCALED = C.FT_GLYPH_BBOX_UNSCALED,
    GRIDFIT = C.FT_GLYPH_BBOX_GRIDFIT,
    TRUNCATE = C.FT_GLYPH_BBOX_TRUNCATE,
    PIXELS = C.FT_GLYPH_BBOX_PIXELS,
    _,

    pub const SUBPIXELS = GlyphBBoxMode.UNSCALED;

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
    _,

    pub const FIVE_TAPS = 5;

    pub const to_c = c_enum_conversions(LcdFilter, C.FT_LcdFilter).to_c;
    pub const from_c = c_enum_conversions(LcdFilter, C.FT_LcdFilter).from_c;
};

pub const TrueTypeEngineType = enum(c_uint) {
    NONE = C.FT_TRUETYPE_ENGINE_TYPE_NONE,
    UNPATENTED = C.FT_TRUETYPE_ENGINE_TYPE_UNPATENTED,
    PATENTED = C.FT_TRUETYPE_ENGINE_TYPE_PATENTED,
    _,

    pub const to_c = c_enum_conversions(TrueTypeEngineType, C.FT_TrueTypeEngineType).to_c;
    pub const from_c = c_enum_conversions(TrueTypeEngineType, C.FT_TrueTypeEngineType).from_c;
};

pub const Orientation = enum(c_uint) {
    TRUETYPE = C.FT_ORIENTATION_TRUETYPE,
    POSTSCRIPT = C.FT_ORIENTATION_POSTSCRIPT,
    NONE = C.FT_ORIENTATION_NONE,
    _,

    pub const FILL_RIGHT = Orientation.TRUETYPE;
    pub const FILL_LEFT = Orientation.POSTSCRIPT;

    pub const to_c = c_enum_conversions(Orientation, C.FT_Orientation).to_c;
    pub const from_c = c_enum_conversions(Orientation, C.FT_Orientation).from_c;
};

pub const StrokerLineJoin = enum(c_uint) {
    ROUND = C.FT_STROKER_LINEJOIN_ROUND,
    BEVEL = C.FT_STROKER_LINEJOIN_BEVEL,
    MITER_VARIABLE = C.FT_STROKER_LINEJOIN_MITER_VARIABLE,
    MITER_FIXED = C.FT_STROKER_LINEJOIN_MITER_FIXED,
    _,

    pub const MITER = StrokerLineJoin.MITER_VARIABLE;

    pub const to_c = c_enum_conversions(StrokerLineJoin, C.FT_Stroker_LineJoin).to_c;
    pub const from_c = c_enum_conversions(StrokerLineJoin, C.FT_Stroker_LineJoin).from_c;
};

pub const StrokerLineCap = enum(c_uint) {
    BUTT = C.FT_STROKER_LINECAP_BUTT,
    ROUND = C.FT_STROKER_LINECAP_ROUND,
    SQUARE = C.FT_STROKER_LINECAP_SQUARE,
    _,

    pub const to_c = c_enum_conversions(StrokerLineCap, C.FT_Stroker_LineCap).to_c;
    pub const from_c = c_enum_conversions(StrokerLineCap, C.FT_Stroker_LineCap).from_c;
};

pub const StrokerBorder = enum(c_uint) {
    LEFT = C.FT_STROKER_BORDER_LEFT,
    RIGHT = C.FT_STROKER_BORDER_RIGHT,
    _,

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
    _,

    pub const to_c = c_enum_conversions(SfntTag, C.FT_Sfnt_Tag).to_c;
    pub const from_c = c_enum_conversions(SfntTag, C.FT_Sfnt_Tag).from_c;
};

pub const PropertyType = enum(c_uint) {
    NONE = C.BDF_PROPERTY_TYPE_NONE,
    ATOM = C.BDF_PROPERTY_TYPE_ATOM,
    INTEGER = C.BDF_PROPERTY_TYPE_INTEGER,
    CARDINAL = C.BDF_PROPERTY_TYPE_CARDINAL,
    _,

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
    _,

    pub const to_c = c_enum_conversions(PaintFormat, C.FT_PaintFormat).to_c;
    pub const from_c = c_enum_conversions(PaintFormat, C.FT_PaintFormat).from_c;
};

pub const PaintExtend = enum(c_uint) {
    PAD = C.FT_COLR_PAINT_EXTEND_PAD,
    REPEAT = C.FT_COLR_PAINT_EXTEND_REPEAT,
    REFLECT = C.FT_COLR_PAINT_EXTEND_REFLECT,
    _,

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
    _,

    pub const to_c = c_enum_conversions(CompositeMode, C.FT_Composite_Mode).to_c;
    pub const from_c = c_enum_conversions(CompositeMode, C.FT_Composite_Mode).from_c;
};

pub const ColorRootTransform = enum(c_uint) {
    INCLUDE_ROOT_TRANSFORM = C.FT_COLOR_INCLUDE_ROOT_TRANSFORM,
    NO_ROOT_TRANSFORM = C.FT_COLOR_NO_ROOT_TRANSFORM,
    ROOT_TRANSFORM_MAX = C.FT_COLOR_ROOT_TRANSFORM_MAX,
    _,

    pub const to_c = c_enum_conversions(ColorRootTransform, C.FT_Color_Root_Transform).to_c;
    pub const from_c = c_enum_conversions(ColorRootTransform, C.FT_Color_Root_Transform).from_c;
};

pub const CurveTag = enum(u8) {
    CONIC = C.FT_CURVE_TAG_CONIC,
    ON = C.FT_CURVE_TAG_ON,
    CUBIC = C.FT_CURVE_TAG_CUBIC,
    HAS_SCANMODE = C.FT_CURVE_TAG_HAS_SCANMODE,
    TOUCH_X = C.FT_CURVE_TAG_TOUCH_X,
    TOUCH_Y = C.FT_CURVE_TAG_TOUCH_Y,
    TOUCH_BOTH = C.FT_CURVE_TAG_TOUCH_BOTH,
    _,

    pub fn from_flags(flag: u8) CurveTag {
        return @fromBackingInt(@intCast(if (flag & 1 != 0) 1 else flag & 3));
    }
};

pub const OutlineFlags = Flags(enum(c_int) {
    NONE = C.FT_OUTLINE_NONE,
    OWNER = C.FT_OUTLINE_OWNER,
    EVEN_ODD_FILL = C.FT_OUTLINE_EVEN_ODD_FILL,
    REVERSE_FILL = C.FT_OUTLINE_REVERSE_FILL,
    IGNORE_DROPOUTS = C.FT_OUTLINE_IGNORE_DROPOUTS,
    SMART_DROPOUTS = C.FT_OUTLINE_SMART_DROPOUTS,
    INCLUDE_STUBS = C.FT_OUTLINE_INCLUDE_STUBS,
    OVERLAP = C.FT_OUTLINE_OVERLAP,
    HIGH_PRECISION = C.FT_OUTLINE_HIGH_PRECISION,
    SINGLE_PASS = C.FT_OUTLINE_SINGLE_PASS,
    _,
});

pub const RasterFlags = Flags(enum(c_int) {
    DEFAULT = C.FT_RASTER_FLAG_DEFAULT,
    AA = C.FT_RASTER_FLAG_AA,
    DIRECT = C.FT_RASTER_FLAG_DIRECT,
    CLIP = C.FT_RASTER_FLAG_CLIP,
    SDF = C.FT_RASTER_FLAG_SDF,
    _,
});

pub const FaceFlags = Flags(enum(c_ulong) {
    SCALABLE = C.FT_FACE_FLAG_SCALABLE,
    FIXED_SIZES = C.FT_FACE_FLAG_FIXED_SIZES,
    FIXED_WIDTH = C.FT_FACE_FLAG_FIXED_WIDTH,
    SFNT = C.FT_FACE_FLAG_SFNT,
    HORIZONTAL = C.FT_FACE_FLAG_HORIZONTAL,
    VERTICAL = C.FT_FACE_FLAG_VERTICAL,
    KERNING = C.FT_FACE_FLAG_KERNING,
    FAST_GLYPHS = C.FT_FACE_FLAG_FAST_GLYPHS,
    MULTIPLE_MASTERS = C.FT_FACE_FLAG_MULTIPLE_MASTERS,
    GLYPH_NAMES = C.FT_FACE_FLAG_GLYPH_NAMES,
    EXTERNAL_STREAM = C.FT_FACE_FLAG_EXTERNAL_STREAM,
    HINTER = C.FT_FACE_FLAG_HINTER,
    CID_KEYED = C.FT_FACE_FLAG_CID_KEYED,
    TRICKY = C.FT_FACE_FLAG_TRICKY,
    COLOR = C.FT_FACE_FLAG_COLOR,
    VARIATION = C.FT_FACE_FLAG_VARIATION,
    SVG = C.FT_FACE_FLAG_SVG,
    SBIX = C.FT_FACE_FLAG_SBIX,
    SBIX_OVERLAY = C.FT_FACE_FLAG_SBIX_OVERLAY,
    _,
});

pub const StyleFlags = Flags(enum(c_ulong) {
    ITALIC = C.FT_STYLE_FLAG_ITALIC,
    BOLD = C.FT_STYLE_FLAG_BOLD,
    _,
});

pub const OpenFlags = Flags(enum(c_uint) {
    MEMORY = C.FT_OPEN_MEMORY,
    STREAM = C.FT_OPEN_STREAM,
    PATHNAME = C.FT_OPEN_PATHNAME,
    DRIVER = C.FT_OPEN_DRIVER,
    PARAMS = C.FT_OPEN_PARAMS,
    _,
});

pub const LoadFlags = Flags(enum(c_int) {
    DEFAULT = C.FT_LOAD_DEFAULT,
    NO_SCALE = C.FT_LOAD_NO_SCALE,
    NO_HINTING = C.FT_LOAD_NO_HINTING,
    RENDER = C.FT_LOAD_RENDER,
    NO_BITMAP = C.FT_LOAD_NO_BITMAP,
    VERTICAL_LAYOUT = C.FT_LOAD_VERTICAL_LAYOUT,
    FORCE_AUTOHINT = C.FT_LOAD_FORCE_AUTOHINT,
    CROP_BITMAP = C.FT_LOAD_CROP_BITMAP,
    PEDANTIC = C.FT_LOAD_PEDANTIC,
    IGNORE_GLOBAL_ADVANCE_WIDTH = C.FT_LOAD_IGNORE_GLOBAL_ADVANCE_WIDTH,
    NO_RECURSE = C.FT_LOAD_NO_RECURSE,
    IGNORE_TRANSFORM = C.FT_LOAD_IGNORE_TRANSFORM,
    MONOCHROME = C.FT_LOAD_MONOCHROME,
    LINEAR_DESIGN = C.FT_LOAD_LINEAR_DESIGN,
    SBITS_ONLY = C.FT_LOAD_SBITS_ONLY,
    NO_AUTOHINT = C.FT_LOAD_NO_AUTOHINT,
    COLOR = C.FT_LOAD_COLOR,
    COMPUTE_METRICS = C.FT_LOAD_COMPUTE_METRICS,
    BITMAP_METRICS_ONLY = C.FT_LOAD_BITMAP_METRICS_ONLY,
    NO_SVG = C.FT_LOAD_NO_SVG,
    ADVANCE_ONLY = C.FT_LOAD_ADVANCE_ONLY,
    SVG_ONLY = C.FT_LOAD_SVG_ONLY,
    TARGET_LIGHT = C.FT_LOAD_TARGET_LIGHT,
    TARGET_MONO = C.FT_LOAD_TARGET_MONO,
    TARGET_LCD = C.FT_LOAD_TARGET_LCD,
    TARGET_LCD_V = C.FT_LOAD_TARGET_LCD_V,
    _,

    pub const TARGET_NORMAL = @This().DEFAULT;
});

pub const SubGlyphFlags = Flags(enum(c_uint) {
    ARGS_ARE_WORDS = C.FT_SUBGLYPH_FLAG_ARGS_ARE_WORDS,
    ARGS_ARE_XY_VALUES = C.FT_SUBGLYPH_FLAG_ARGS_ARE_XY_VALUES,
    ROUND_XY_TO_GRID = C.FT_SUBGLYPH_FLAG_ROUND_XY_TO_GRID,
    SCALE = C.FT_SUBGLYPH_FLAG_SCALE,
    XY_SCALE = C.FT_SUBGLYPH_FLAG_XY_SCALE,
    MATRIX_2X2 = C.FT_SUBGLYPH_FLAG_2X2,
    USE_MY_METRICS = C.FT_SUBGLYPH_FLAG_USE_MY_METRICS,
    _,
});

pub const FSTypeFlags = Flags(enum(c_ushort) {
    INSTALLABLE_EMBEDDING = C.FT_FSTYPE_INSTALLABLE_EMBEDDING,
    RESTRICTED_LICENSE_EMBEDDING = C.FT_FSTYPE_RESTRICTED_LICENSE_EMBEDDING,
    PREVIEW_AND_PRINT_EMBEDDING = C.FT_FSTYPE_PREVIEW_AND_PRINT_EMBEDDING,
    EDITABLE_EMBEDDING = C.FT_FSTYPE_EDITABLE_EMBEDDING,
    NO_SUBSETTING = C.FT_FSTYPE_NO_SUBSETTING,
    BITMAP_EMBEDDING_ONLY = C.FT_FSTYPE_BITMAP_EMBEDDING_ONLY,
    _,
});

pub const PaletteFlags = Flags(enum(c_ushort) {
    FOR_LIGHT_BACKGROUND = C.FT_PALETTE_FOR_LIGHT_BACKGROUND,
    FOR_DARK_BACKGROUND = C.FT_PALETTE_FOR_DARK_BACKGROUND,
    _,
});

pub const ModuleFlags = Flags(enum(c_ulong) {
    FONT_DRIVER = C.FT_MODULE_FONT_DRIVER,
    RENDERER = C.FT_MODULE_RENDERER,
    HINTER = C.FT_MODULE_HINTER,
    STYLER = C.FT_MODULE_STYLER,
    DRIVER_SCALABLE = C.FT_MODULE_DRIVER_SCALABLE,
    DRIVER_NO_OUTLINES = C.FT_MODULE_DRIVER_NO_OUTLINES,
    DRIVER_HAS_HINTER = C.FT_MODULE_DRIVER_HAS_HINTER,
    DRIVER_HINTS_LIGHTLY = C.FT_MODULE_DRIVER_HINTS_LIGHTLY,
    _,
});

pub const ValidationFlags = Flags(enum(c_uint) {
    BASE = C.FT_VALIDATE_BASE,
    GDEF = C.FT_VALIDATE_GDEF,
    GPOS = C.FT_VALIDATE_GPOS,
    GSUB = C.FT_VALIDATE_GSUB,
    JSTF = C.FT_VALIDATE_JSTF,
    MATH = C.FT_VALIDATE_MATH,
    OT = C.FT_VALIDATE_OT,
    _,
});

pub const VarAxisFlags = Flags(enum(c_uint) {
    HIDDEN = C.FT_VAR_AXIS_FLAG_HIDDEN,
    _,
});

pub const GaspFlags = Flags(enum(c_int) {
    DO_GRIDFIT = C.FT_GASP_DO_GRIDFIT,
    DO_GRAY = C.FT_GASP_DO_GRAY,
    SYMMETRIC_GRIDFIT = C.FT_GASP_SYMMETRIC_GRIDFIT,
    SYMMETRIC_SMOOTHING = C.FT_GASP_SYMMETRIC_SMOOTHING,
    _,

    pub const NO_TABLE: c_int = C.FT_GASP_NO_TABLE;
});

pub const Hinting = enum(c_int) {
    FREETYPE = C.FT_HINTING_FREETYPE,
    ADOBE = C.FT_HINTING_ADOBE,
    _,
};

pub const CffHinting = enum(c_int) {
    FREETYPE = C.FT_CFF_HINTING_FREETYPE,
    ADOBE = C.FT_CFF_HINTING_ADOBE,
    _,
};

pub const TTInterpreterVersion = enum(c_int) {
    VERSION_35 = C.TT_INTERPRETER_VERSION_35,
    VERSION_38 = C.TT_INTERPRETER_VERSION_38,
    VERSION_40 = C.TT_INTERPRETER_VERSION_40,
    _,
};

pub const AutohinterScript = enum(c_int) {
    NONE = C.FT_AUTOHINTER_SCRIPT_NONE,
    LATIN = C.FT_AUTOHINTER_SCRIPT_LATIN,
    CJK = C.FT_AUTOHINTER_SCRIPT_CJK,
    INDIC = C.FT_AUTOHINTER_SCRIPT_INDIC,
    _,
};

pub const WinFNTID = enum(u8) {
    CP1252 = C.FT_WinFNT_ID_CP1252,
    DEFAULT = C.FT_WinFNT_ID_DEFAULT,
    SYMBOL = C.FT_WinFNT_ID_SYMBOL,
    MAC = C.FT_WinFNT_ID_MAC,
    CP932 = C.FT_WinFNT_ID_CP932,
    CP949 = C.FT_WinFNT_ID_CP949,
    CP1361 = C.FT_WinFNT_ID_CP1361,
    CP936 = C.FT_WinFNT_ID_CP936,
    CP950 = C.FT_WinFNT_ID_CP950,
    CP1253 = C.FT_WinFNT_ID_CP1253,
    CP1254 = C.FT_WinFNT_ID_CP1254,
    CP1258 = C.FT_WinFNT_ID_CP1258,
    CP1255 = C.FT_WinFNT_ID_CP1255,
    CP1256 = C.FT_WinFNT_ID_CP1256,
    CP1257 = C.FT_WinFNT_ID_CP1257,
    CP1251 = C.FT_WinFNT_ID_CP1251,
    CP874 = C.FT_WinFNT_ID_CP874,
    CP1250 = C.FT_WinFNT_ID_CP1250,
    OEM = C.FT_WinFNT_ID_OEM,
    _,
};

pub const DebugHook = enum(c_uint) {
    TRUETYPE = C.FT_DEBUG_HOOK_TRUETYPE,
    _,
};

pub const ParamTag = enum(UintLong) {
    IGNORE_TYPOGRAPHIC_FAMILY = Tag.raw_from_bytes('i', 'g', 'p', 'f'),
    IGNORE_TYPOGRAPHIC_SUBFAMILY = Tag.raw_from_bytes('i', 'g', 'p', 's'),
    INCREMENTAL = Tag.raw_from_bytes('i', 'n', 'c', 'r'),
    IGNORE_SBIX = Tag.raw_from_bytes('i', 's', 'b', 'x'),
    LCD_FILTER_WEIGHTS = Tag.raw_from_bytes('l', 'c', 'd', 'f'),
    RANDOM_SEED = Tag.raw_from_bytes('s', 'e', 'e', 'd'),
    STEM_DARKENING = Tag.raw_from_bytes('d', 'a', 'r', 'k'),
    UNPATENTED_HINTING = Tag.raw_from_bytes('u', 'n', 'p', 'a'),
    _,

    pub const IGNORE_PREFERRED_FAMILY = ParamTag.IGNORE_TYPOGRAPHIC_FAMILY;
    pub const IGNORE_PREFERRED_SUBFAMILY = ParamTag.IGNORE_TYPOGRAPHIC_SUBFAMILY;
};

pub const Version = struct {
    pub const MAJOR: c_int = 2;
    pub const MINOR: c_int = 15;
    pub const PATCH: c_int = 0;
};

pub const Angles = struct {
    pub const PI: c_long = @as(c_long, 180) << 16;
    pub const PI_2: c_long = (@as(c_long, 180) << 16) * 2;
    pub const PI_OVER_2: c_long = (@as(c_long, 180) << 16) / 2;
    pub const PI_OVER_4: c_long = (@as(c_long, 180) << 16) / 4;
};

pub const Error = enum(c_int) {
    OK = 0,
    CANNOT_OPEN_RESOURCE = 1,
    UNKNOWN_FILE_FORMAT = 2,
    INVALID_FILE_FORMAT = 3,
    INVALID_VERSION = 4,
    LOWER_MODULE_VERSION = 5,
    INVALID_ARGUMENT = 6,
    UNIMPLEMENTED_FEATURE = 7,
    INVALID_TABLE = 8,
    INVALID_OFFSET = 9,
    ARRAY_TOO_LARGE = 10,
    MISSING_MODULE = 11,
    MISSING_PROPERTY = 12,
    INVALID_GLYPH_INDEX = 16,
    INVALID_CHARACTER_CODE = 17,
    INVALID_GLYPH_FORMAT = 18,
    CANNOT_RENDER_GLYPH = 19,
    INVALID_OUTLINE = 20,
    INVALID_COMPOSITE = 21,
    TOO_MANY_HINTS = 22,
    INVALID_PIXEL_SIZE = 23,
    INVALID_SVG_DOCUMENT = 24,
    INVALID_HANDLE = 32,
    INVALID_LIBRARY_HANDLE = 33,
    INVALID_DRIVER_HANDLE = 34,
    INVALID_FACE_HANDLE = 35,
    INVALID_SIZE_HANDLE = 36,
    INVALID_SLOT_HANDLE = 37,
    INVALID_CHAR_MAP_HANDLE = 38,
    INVALID_CACHE_HANDLE = 39,
    INVALID_STREAM_HANDLE = 40,
    TOO_MANY_DRIVERS = 48,
    TOO_MANY_EXTENSIONS = 49,
    OUT_OF_MEMORY = 64,
    UNLISTED_OBJECT = 65,
    CANNOT_OPEN_STREAM = 81,
    INVALID_STREAM_SEEK = 82,
    INVALID_STREAM_SKIP = 83,
    INVALID_STREAM_READ = 84,
    INVALID_STREAM_OPERATION = 85,
    INVALID_FRAME_OPERATION = 86,
    NESTED_FRAME_ACCESS = 87,
    INVALID_FRAME_READ = 88,
    RASTER_UNINITIALIZED = 96,
    RASTER_CORRUPTED = 97,
    RASTER_OVERFLOW = 98,
    RASTER_NEGATIVE_HEIGHT = 99,
    TOO_MANY_CACHES = 112,
    INVALID_OPCODE = 128,
    TOO_FEW_ARGUMENTS = 129,
    STACK_OVERFLOW = 130,
    CODE_OVERFLOW = 131,
    BAD_ARGUMENT = 132,
    DIVIDE_BY_ZERO = 133,
    INVALID_REFERENCE = 134,
    DEBUG_OP_CODE = 135,
    ENDF_IN_EXEC_STREAM = 136,
    NESTED_DEFS = 137,
    INVALID_CODE_RANGE = 138,
    EXECUTION_TOO_LONG = 139,
    TOO_MANY_FUNCTION_DEFS = 140,
    TOO_MANY_INSTRUCTION_DEFS = 141,
    TABLE_MISSING = 142,
    HORIZ_HEADER_MISSING = 143,
    LOCATIONS_MISSING = 144,
    NAME_TABLE_MISSING = 145,
    CMAP_TABLE_MISSING = 146,
    HMTX_TABLE_MISSING = 147,
    POST_TABLE_MISSING = 148,
    INVALID_HORIZ_METRICS = 149,
    INVALID_CHAR_MAP_FORMAT = 150,
    INVALID_PPEM = 151,
    INVALID_VERT_METRICS = 152,
    COULD_NOT_FIND_CONTEXT = 153,
    INVALID_POST_TABLE_FORMAT = 154,
    INVALID_POST_TABLE = 155,
    DEF_IN_GLYF_BYTECODE = 156,
    MISSING_BITMAP = 157,
    MISSING_SVG_HOOKS = 158,
    SYNTAX_ERROR = 160,
    STACK_UNDERFLOW = 161,
    IGNORE = 162,
    NO_UNICODE_GLYPH_NAME = 163,
    GLYPH_TOO_BIG = 164,
    MISSING_STARTFONT_FIELD = 176,
    MISSING_FONT_FIELD = 177,
    MISSING_SIZE_FIELD = 178,
    MISSING_FONTBOUNDINGBOX_FIELD = 179,
    MISSING_CHARS_FIELD = 180,
    MISSING_STARTCHAR_FIELD = 181,
    MISSING_ENCODING_FIELD = 182,
    MISSING_BBX_FIELD = 183,
    BBX_TOO_BIG = 184,
    CORRUPTED_FONT_HEADER = 185,
    CORRUPTED_FONT_GLYPHS = 186,
    MAX = 187,
    _,

    pub const to_c = c_enum_conversions(Error, C.FT_Error).to_c;
    pub const from_c = c_enum_conversions(Error, C.FT_Error).from_c;

    pub fn string(self: Error) ?[*:0]const u8 {
        return @ptrCast(C.FT_Error_String(self.to_c()));
    }
};

const NUM_NAMED_ERRORS = @typeInfo(Error).@"enum".field_values.len - 2;

pub const ErrorZig = error{
    FREETYPE_UNKNOWN_ERROR,
    FREETYPE_CANNOT_OPEN_RESOURCE,
    FREETYPE_UNKNOWN_FILE_FORMAT,
    FREETYPE_INVALID_FILE_FORMAT,
    FREETYPE_INVALID_VERSION,
    FREETYPE_LOWER_MODULE_VERSION,
    FREETYPE_INVALID_ARGUMENT,
    FREETYPE_UNIMPLEMENTED_FEATURE,
    FREETYPE_INVALID_TABLE,
    FREETYPE_INVALID_OFFSET,
    FREETYPE_ARRAY_TOO_LARGE,
    FREETYPE_MISSING_MODULE,
    FREETYPE_MISSING_PROPERTY,
    FREETYPE_INVALID_GLYPH_INDEX,
    FREETYPE_INVALID_CHARACTER_CODE,
    FREETYPE_INVALID_GLYPH_FORMAT,
    FREETYPE_CANNOT_RENDER_GLYPH,
    FREETYPE_INVALID_OUTLINE,
    FREETYPE_INVALID_COMPOSITE,
    FREETYPE_TOO_MANY_HINTS,
    FREETYPE_INVALID_PIXEL_SIZE,
    FREETYPE_INVALID_SVG_DOCUMENT,
    FREETYPE_INVALID_HANDLE,
    FREETYPE_INVALID_LIBRARY_HANDLE,
    FREETYPE_INVALID_DRIVER_HANDLE,
    FREETYPE_INVALID_FACE_HANDLE,
    FREETYPE_INVALID_SIZE_HANDLE,
    FREETYPE_INVALID_SLOT_HANDLE,
    FREETYPE_INVALID_CHAR_MAP_HANDLE,
    FREETYPE_INVALID_CACHE_HANDLE,
    FREETYPE_INVALID_STREAM_HANDLE,
    FREETYPE_TOO_MANY_DRIVERS,
    FREETYPE_TOO_MANY_EXTENSIONS,
    FREETYPE_OUT_OF_MEMORY,
    FREETYPE_UNLISTED_OBJECT,
    FREETYPE_CANNOT_OPEN_STREAM,
    FREETYPE_INVALID_STREAM_SEEK,
    FREETYPE_INVALID_STREAM_SKIP,
    FREETYPE_INVALID_STREAM_READ,
    FREETYPE_INVALID_STREAM_OPERATION,
    FREETYPE_INVALID_FRAME_OPERATION,
    FREETYPE_NESTED_FRAME_ACCESS,
    FREETYPE_INVALID_FRAME_READ,
    FREETYPE_RASTER_UNINITIALIZED,
    FREETYPE_RASTER_CORRUPTED,
    FREETYPE_RASTER_OVERFLOW,
    FREETYPE_RASTER_NEGATIVE_HEIGHT,
    FREETYPE_TOO_MANY_CACHES,
    FREETYPE_INVALID_OPCODE,
    FREETYPE_TOO_FEW_ARGUMENTS,
    FREETYPE_STACK_OVERFLOW,
    FREETYPE_CODE_OVERFLOW,
    FREETYPE_BAD_ARGUMENT,
    FREETYPE_DIVIDE_BY_ZERO,
    FREETYPE_INVALID_REFERENCE,
    FREETYPE_DEBUG_OP_CODE,
    FREETYPE_ENDF_IN_EXEC_STREAM,
    FREETYPE_NESTED_DEFS,
    FREETYPE_INVALID_CODE_RANGE,
    FREETYPE_EXECUTION_TOO_LONG,
    FREETYPE_TOO_MANY_FUNCTION_DEFS,
    FREETYPE_TOO_MANY_INSTRUCTION_DEFS,
    FREETYPE_TABLE_MISSING,
    FREETYPE_HORIZ_HEADER_MISSING,
    FREETYPE_LOCATIONS_MISSING,
    FREETYPE_NAME_TABLE_MISSING,
    FREETYPE_CMAP_TABLE_MISSING,
    FREETYPE_HMTX_TABLE_MISSING,
    FREETYPE_POST_TABLE_MISSING,
    FREETYPE_INVALID_HORIZ_METRICS,
    FREETYPE_INVALID_CHAR_MAP_FORMAT,
    FREETYPE_INVALID_PPEM,
    FREETYPE_INVALID_VERT_METRICS,
    FREETYPE_COULD_NOT_FIND_CONTEXT,
    FREETYPE_INVALID_POST_TABLE_FORMAT,
    FREETYPE_INVALID_POST_TABLE,
    FREETYPE_DEF_IN_GLYF_BYTECODE,
    FREETYPE_MISSING_BITMAP,
    FREETYPE_MISSING_SVG_HOOKS,
    FREETYPE_SYNTAX_ERROR,
    FREETYPE_STACK_UNDERFLOW,
    FREETYPE_IGNORE,
    FREETYPE_NO_UNICODE_GLYPH_NAME,
    FREETYPE_GLYPH_TOO_BIG,
    FREETYPE_MISSING_STARTFONT_FIELD,
    FREETYPE_MISSING_FONT_FIELD,
    FREETYPE_MISSING_SIZE_FIELD,
    FREETYPE_MISSING_FONTBOUNDINGBOX_FIELD,
    FREETYPE_MISSING_CHARS_FIELD,
    FREETYPE_MISSING_STARTCHAR_FIELD,
    FREETYPE_MISSING_ENCODING_FIELD,
    FREETYPE_MISSING_BBX_FIELD,
    FREETYPE_BBX_TOO_BIG,
    FREETYPE_CORRUPTED_FONT_HEADER,
    FREETYPE_CORRUPTED_FONT_GLYPHS,
};

const ERR_TABLE: [@backingInt(Error.MAX)]ErrorZig = make: {
    var out: [@backingInt(Error.MAX)]ErrorZig = @splat(ErrorZig.FREETYPE_UNKNOWN_ERROR);
    for (@typeInfo(Error).@"enum".field_values, @typeInfo(Error).@"enum".field_names) |err_val, err_name| {
        if (err_val == @backingInt(Error.OK) or err_val >= @backingInt(Error.MAX)) continue;
        out[err_val] = @field(ErrorZig, "FREETYPE_" ++ err_name);
    }
    break :make out;
};

pub fn check_err(err_int: ErrorInt) ErrorZig!void {
    if (err_int == @backingInt(Error.OK)) return {};
    if (err_int < 0 or err_int >= @backingInt(Error.MAX)) return ErrorZig.FREETYPE_UNKNOWN_ERROR;
    return ERR_TABLE[@intCast(err_int)];
}

pub const ModuleError = struct {
    pub const BASE: c_int = 0;
    pub const MAX: c_int = 1;
    pub const AUTOFIT: c_int = BASE;
    pub const BDF: c_int = BASE;
    pub const BZIP2: c_int = BASE;
    pub const CACHE: c_int = BASE;
    pub const CFF: c_int = BASE;
    pub const CID: c_int = BASE;
    pub const GZIP: c_int = BASE;
    pub const LZW: c_int = BASE;
    pub const OTVALID: c_int = BASE;
    pub const PCF: c_int = BASE;
    pub const PFR: c_int = BASE;
    pub const PSAUX: c_int = BASE;
    pub const PSHINTER: c_int = BASE;
    pub const PSNAMES: c_int = BASE;
    pub const RASTER: c_int = BASE;
    pub const SFNT: c_int = BASE;
    pub const SMOOTH: c_int = BASE;
    pub const TRUE_TYPE: c_int = BASE;
    pub const TYPE1: c_int = BASE;
    pub const TYPE42: c_int = BASE;
    pub const WINFONTS: c_int = BASE;
    pub const GXVALID: c_int = BASE;
    pub const SDF: c_int = BASE;
    pub const HVF: c_int = BASE;
};
// -----------------------------------------------------------------------------
// Structs and unions
// -----------------------------------------------------------------------------
pub const Memory = extern struct {
    user: ?*anyopaque,
    alloc: AllocFunc,
    free: FreeFunc,
    realloc: ReallocFunc,

    pub const to_c = c_non_opaque_conversions(Memory, C.struct_FT_MemoryRec_).to_c;
    pub const from_c = c_non_opaque_conversions(Memory, C.struct_FT_MemoryRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Memory, C.struct_FT_MemoryRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Memory, C.struct_FT_MemoryRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Memory, C.struct_FT_MemoryRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Memory, C.struct_FT_MemoryRec_).from_c_ptr_const;

    pub fn new_library(self: *Memory, alibrary: *?*Library) ErrorZig!void {
        return check_err(C.FT_New_Library(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(alibrary))));
    }
};

pub const StreamDesc = extern union {
    value: c_long,
    pointer: ?*anyopaque,

    pub const to_c = c_non_opaque_conversions(StreamDesc, C.union_FT_StreamDesc_).to_c;
    pub const from_c = c_non_opaque_conversions(StreamDesc, C.union_FT_StreamDesc_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(StreamDesc, C.union_FT_StreamDesc_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(StreamDesc, C.union_FT_StreamDesc_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(StreamDesc, C.union_FT_StreamDesc_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(StreamDesc, C.union_FT_StreamDesc_).from_c_ptr_const;
};

pub const Stream = extern struct {
    base: ?[*]u8,
    size: c_ulong,
    pos: c_ulong,
    descriptor: StreamDesc,
    pathname: StreamDesc,
    read: StreamIoFunc,
    close: StreamCloseFunc,
    memory: *Memory,
    cursor: ?[*]u8,
    limit: ?[*]u8,

    pub const to_c = c_non_opaque_conversions(Stream, C.struct_FT_StreamRec_).to_c;
    pub const from_c = c_non_opaque_conversions(Stream, C.struct_FT_StreamRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Stream, C.struct_FT_StreamRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Stream, C.struct_FT_StreamRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Stream, C.struct_FT_StreamRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Stream, C.struct_FT_StreamRec_).from_c_ptr_const;
};

pub const Vector = Root.Vec2.Vec2(IntPos);

pub const VectorUtils = struct {
    pub const to_c = c_non_opaque_conversions(Vector, C.struct_FT_Vector_).to_c;
    pub const from_c = c_non_opaque_conversions(Vector, C.struct_FT_Vector_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Vector, C.struct_FT_Vector_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Vector, C.struct_FT_Vector_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Vector, C.struct_FT_Vector_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Vector, C.struct_FT_Vector_).from_c_ptr_const;

    pub fn transform(vec: *Vector, matrix: *const Matrix) void {
        C.FT_Vector_Transform(@ptrCast(@alignCast(vec)), @ptrCast(@alignCast(matrix)));
    }

    pub fn unit(vec: *Vector, angle: Angle) void {
        C.FT_Vector_Unit(@ptrCast(@alignCast(vec)), angle);
    }

    pub fn rotate(vec: *Vector, angle: Angle) void {
        C.FT_Vector_Rotate(@ptrCast(@alignCast(vec)), angle);
    }

    pub fn fixed_length(vec: *Vector) IntFixed {
        return C.FT_Vector_Length(@ptrCast(@alignCast(vec)));
    }

    pub fn polarize(vec: *Vector, length_param: ?*IntFixed, angle: ?*Angle) void {
        C.FT_Vector_Polarize(@ptrCast(@alignCast(vec)), @ptrCast(@alignCast(length_param)), @ptrCast(@alignCast(angle)));
    }

    pub fn from_polar(vec: *Vector, length_param: IntFixed, angle: Angle) void {
        C.FT_Vector_From_Polar(@ptrCast(@alignCast(vec)), length_param, angle);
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
    buffer: ?[*]u8,
    num_grays: c_ushort,
    pixel_mode: PixelMode,
    palette_mode: PixelMode,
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
    points: ?[*]Vector,
    tags: ?[*]u8,
    contours: ?[*]c_ushort,
    flags: OutlineFlags,

    pub const to_c = c_non_opaque_conversions(Outline, C.struct_FT_Outline_).to_c;
    pub const from_c = c_non_opaque_conversions(Outline, C.struct_FT_Outline_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Outline, C.struct_FT_Outline_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Outline, C.struct_FT_Outline_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Outline, C.struct_FT_Outline_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Outline, C.struct_FT_Outline_).from_c_ptr_const;

    pub fn get_exact_bounding_box(self: *Outline, abbox: *BBox) ErrorZig!void {
        return check_err(C.FT_Outline_Get_BBox(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(abbox))));
    }

    pub fn decompose(self: *Outline, func_interface: *const OutlineFuncs, user: ?*anyopaque) ErrorZig!void {
        return check_err(C.FT_Outline_Decompose(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(func_interface)), user));
    }

    pub fn check(self: *Outline) ErrorZig!void {
        return check_err(C.FT_Outline_Check(@ptrCast(@alignCast(self))));
    }

    pub fn get_control_bounding_box(self: *const Outline, acbox: *BBox) void {
        C.FT_Outline_Get_CBox(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(acbox)));
    }

    pub fn translate(self: *const Outline, x_offset: IntPos, y_offset: IntPos) void {
        C.FT_Outline_Translate(@ptrCast(@alignCast(self)), x_offset, y_offset);
    }

    pub fn copy(self: *const Outline, target: *Outline) ErrorZig!void {
        return check_err(C.FT_Outline_Copy(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(target))));
    }

    pub fn transform(self: *const Outline, matrix: *const Matrix) void {
        C.FT_Outline_Transform(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(matrix)));
    }

    pub fn embolden(self: *Outline, strength: IntPos) ErrorZig!void {
        return check_err(C.FT_Outline_Embolden(@ptrCast(@alignCast(self)), strength));
    }

    pub fn embolden_xy(self: *Outline, xstrength: IntPos, ystrength: IntPos) ErrorZig!void {
        return check_err(C.FT_Outline_EmboldenXY(@ptrCast(@alignCast(self)), xstrength, ystrength));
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
    target: ?*const Bitmap,
    source: ?*const anyopaque,
    flags: RasterFlags,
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

pub const Raster = opaque {
    pub const to_c = c_opaque_conversions(Raster, C.struct_FT_RasterRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(Raster, C.struct_FT_RasterRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(Raster, C.struct_FT_RasterRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Raster, C.struct_FT_RasterRec_).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Raster, C.struct_FT_RasterRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Raster, C.struct_FT_RasterRec_).from_c_ptr_const;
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

pub const UnitVector = Root.Vec2.Vec2(F2Dot14);

pub const UnitVectorUtils = struct {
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

    pub fn multiply(self: *const Matrix, b: *Matrix) void {
        C.FT_Matrix_Multiply(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(b)));
    }

    pub fn invert(self: *Matrix) ErrorZig!void {
        return check_err(C.FT_Matrix_Invert(@ptrCast(@alignCast(self))));
    }
};

pub const Data = extern struct {
    pointer: ?[*]const Byte,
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

pub const ListNode = extern struct {
    prev: ?*ListNode,
    next: ?*ListNode,
    data: ?*anyopaque,

    pub const to_c = c_non_opaque_conversions(ListNode, C.struct_FT_ListNodeRec_).to_c;
    pub const from_c = c_non_opaque_conversions(ListNode, C.struct_FT_ListNodeRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ListNode, C.struct_FT_ListNodeRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ListNode, C.struct_FT_ListNodeRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ListNode, C.struct_FT_ListNodeRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ListNode, C.struct_FT_ListNodeRec_).from_c_ptr_const;
};

pub const List = extern struct {
    head: ?*ListNode,
    tail: ?*ListNode,

    pub const to_c = c_non_opaque_conversions(List, C.struct_FT_ListRec_).to_c;
    pub const from_c = c_non_opaque_conversions(List, C.struct_FT_ListRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(List, C.struct_FT_ListRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(List, C.struct_FT_ListRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(List, C.struct_FT_ListRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(List, C.struct_FT_ListRec_).from_c_ptr_const;

    pub fn is_empty(self: List) bool {
        return self.head == null;
    }

    pub fn find(self: *List, data: ?*anyopaque) ?*ListNode {
        return @ptrCast(C.FT_List_Find(@ptrCast(@alignCast(self)), data));
    }

    pub fn add(self: *List, node: *ListNode) void {
        C.FT_List_Add(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(node)));
    }

    pub fn insert(self: *List, node: *ListNode) void {
        C.FT_List_Insert(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(node)));
    }

    pub fn remove(self: *List, node: *ListNode) void {
        C.FT_List_Remove(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(node)));
    }

    pub fn up(self: *List, node: *ListNode) void {
        C.FT_List_Up(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(node)));
    }

    pub fn iterate(self: *List, iterator: ListIterator, user: ?*anyopaque) ErrorZig!void {
        return check_err(C.FT_List_Iterate(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(iterator)), user));
    }

    pub fn finalize(self: *List, destroy: ListDestructor, memory: *Memory, user: ?*anyopaque) void {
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

pub const Library = opaque {
    pub const to_c = c_opaque_conversions(Library, C.struct_FT_LibraryRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(Library, C.struct_FT_LibraryRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(Library, C.struct_FT_LibraryRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Library, C.struct_FT_LibraryRec_).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Library, C.struct_FT_LibraryRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Library, C.struct_FT_LibraryRec_).from_c_ptr_const;

    pub fn init(alibrary: *?*Library) ErrorZig!void {
        return check_err(C.FT_Init_FreeType(@ptrCast(@alignCast(alibrary))));
    }

    pub fn done(self: *Library) ErrorZig!void {
        return check_err(C.FT_Done_FreeType(@ptrCast(@alignCast(self))));
    }

    pub fn new_face(self: *Library, filepathname: ?[*:0]const u8, face_index: IntLong, aface: *?*Face) ErrorZig!void {
        return check_err(C.FT_New_Face(@ptrCast(@alignCast(self)), @ptrCast(filepathname), face_index, @ptrCast(@alignCast(aface))));
    }

    pub fn new_memory_face(self: *Library, file_base: []const Byte, face_index: IntLong, aface: *?*Face) ErrorZig!void {
        return check_err(C.FT_New_Memory_Face(@ptrCast(@alignCast(self)), file_base.ptr, @intCast(file_base.len), face_index, @ptrCast(@alignCast(aface))));
    }

    pub fn open_face(self: *Library, args: *const OpenArgs, face_index: IntLong, aface: *?*Face) ErrorZig!void {
        return check_err(C.FT_Open_Face(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(args)), face_index, @ptrCast(@alignCast(aface))));
    }

    pub fn version(self: *Library, amajor: ?*Int, aminor: ?*Int, apatch: ?*Int) void {
        C.FT_Library_Version(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(amajor)), @ptrCast(@alignCast(aminor)), @ptrCast(@alignCast(apatch)));
    }

    pub fn bitmap_copy(self: *Library, source: *const Bitmap, target: *Bitmap) ErrorZig!void {
        return check_err(C.FT_Bitmap_Copy(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(source)), @ptrCast(@alignCast(target))));
    }

    pub fn bitmap_embolden(self: *Library, bitmap: *Bitmap, x_strength: IntPos, y_strength: IntPos) ErrorZig!void {
        return check_err(C.FT_Bitmap_Embolden(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(bitmap)), x_strength, y_strength));
    }

    pub fn bitmap_convert(self: *Library, source: *const Bitmap, target: *Bitmap, alignment: Int) ErrorZig!void {
        return check_err(C.FT_Bitmap_Convert(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(source)), @ptrCast(@alignCast(target)), alignment));
    }

    pub fn bitmap_blend(self: *Library, source: *const Bitmap, source_offset: Vector, target: *Bitmap, atarget_offset: *Vector, color: Color) ErrorZig!void {
        return check_err(C.FT_Bitmap_Blend(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(source)), VectorUtils.to_c(source_offset), @ptrCast(@alignCast(target)), @ptrCast(@alignCast(atarget_offset)), ColorUtils.to_c(color)));
    }

    pub fn bitmap_done(self: *Library, bitmap: *Bitmap) ErrorZig!void {
        return check_err(C.FT_Bitmap_Done(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(bitmap))));
    }

    pub fn new_glyph(self: *Library, format: GlyphFormat, aglyph: *?*Glyph) ErrorZig!void {
        return check_err(C.FT_New_Glyph(@ptrCast(@alignCast(self)), format.to_c(), @ptrCast(@alignCast(aglyph))));
    }

    pub fn manager_new(self: *Library, max_faces: Uint, max_sizes: Uint, max_bytes: UintLong, requester: FaceRequester, req_data: OpqPointer, amanager: *?*Manager) ErrorZig!void {
        return check_err(C.FTC_Manager_New(@ptrCast(@alignCast(self)), max_faces, max_sizes, max_bytes, @ptrCast(@alignCast(requester)), req_data, @ptrCast(@alignCast(amanager))));
    }

    pub fn set_lcd_filter(self: *Library, filter: LcdFilter) ErrorZig!void {
        return check_err(C.FT_Library_SetLcdFilter(@ptrCast(@alignCast(self)), filter.to_c()));
    }

    pub fn set_lcd_filter_weights(self: *Library, weights: *const LcdFiveTapFilter) ErrorZig!void {
        return check_err(C.FT_Library_SetLcdFilterWeights(@ptrCast(@alignCast(self)), weights));
    }

    pub fn set_lcd_geometry(self: *Library, sub: *const [3]Vector) ErrorZig!void {
        return check_err(C.FT_Library_SetLcdGeometry(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(sub))));
    }

    pub fn done_with_font_variation_axis_data(self: *Library, amaster: *FontVariationAxes) ErrorZig!void {
        return check_err(C.FT_Done_MM_Var(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(amaster))));
    }

    pub fn add_module(self: *Library, clazz: *const ModuleClass) ErrorZig!void {
        return check_err(C.FT_Add_Module(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(clazz))));
    }

    pub fn get_module(self: *Library, module_name: ?[*:0]const u8) ?*Module {
        return @ptrCast(C.FT_Get_Module(@ptrCast(@alignCast(self)), @ptrCast(module_name)));
    }

    pub fn remove_module(self: *Library, module: ?*Module) ErrorZig!void {
        return check_err(C.FT_Remove_Module(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(module))));
    }

    pub fn property_set(self: *Library, module_name: ?[*:0]const Uint8, property_name: ?[*:0]const Uint8, value: ?*const anyopaque) ErrorZig!void {
        return check_err(C.FT_Property_Set(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(module_name)), @ptrCast(@alignCast(property_name)), value));
    }

    pub fn property_get(self: *Library, module_name: ?[*:0]const Uint8, property_name: ?[*:0]const Uint8, value: ?*anyopaque) ErrorZig!void {
        return check_err(C.FT_Property_Get(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(module_name)), @ptrCast(@alignCast(property_name)), value));
    }

    pub fn set_default_properties(self: *Library) void {
        C.FT_Set_Default_Properties(@ptrCast(@alignCast(self)));
    }

    pub fn reference(self: *Library) ErrorZig!void {
        return check_err(C.FT_Reference_Library(@ptrCast(@alignCast(self))));
    }

    pub fn set_debug_hook(self: *Library, hook_index: Uint, debug_hook: DebugHookFunc) void {
        C.FT_Set_Debug_Hook(@ptrCast(@alignCast(self)), hook_index, @ptrCast(@alignCast(debug_hook)));
    }

    pub fn add_default_modules(self: *Library) void {
        C.FT_Add_Default_Modules(@ptrCast(@alignCast(self)));
    }

    pub fn get_truetype_engine_type(self: *Library) TrueTypeEngineType {
        return TrueTypeEngineType.from_c(C.FT_Get_TrueType_Engine_Type(@ptrCast(@alignCast(self))));
    }

    pub fn outline_new(self: *Library, num_points: Uint, num_contours: Int, anoutline: *Outline) ErrorZig!void {
        return check_err(C.FT_Outline_New(@ptrCast(@alignCast(self)), num_points, num_contours, @ptrCast(@alignCast(anoutline))));
    }

    pub fn outline_done(self: *Library, outline: *Outline) ErrorZig!void {
        return check_err(C.FT_Outline_Done(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(outline))));
    }

    pub fn outline_get_bitmap(self: *Library, outline: *Outline, abitmap: *const Bitmap) ErrorZig!void {
        return check_err(C.FT_Outline_Get_Bitmap(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(outline)), @ptrCast(@alignCast(abitmap))));
    }

    pub fn outline_render(self: *Library, outline: *Outline, params: *RasterParams) ErrorZig!void {
        return check_err(C.FT_Outline_Render(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(outline)), @ptrCast(@alignCast(params))));
    }

    pub fn get_renderer(self: *Library, format: GlyphFormat) ?*Renderer {
        return @ptrCast(C.FT_Get_Renderer(@ptrCast(@alignCast(self)), format.to_c()));
    }

    pub fn set_renderer(self: *Library, renderer: ?*Renderer, parameters: []Parameter) ErrorZig!void {
        return check_err(C.FT_Set_Renderer(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(renderer)), @intCast(parameters.len), parameters.ptr));
    }

    pub fn stroker_new(self: *Library, astroker: *?*Stroker) ErrorZig!void {
        return check_err(C.FT_Stroker_New(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(astroker))));
    }
};

pub const Module = opaque {
    pub const to_c = c_opaque_conversions(Module, C.struct_FT_ModuleRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(Module, C.struct_FT_ModuleRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(Module, C.struct_FT_ModuleRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Module, C.struct_FT_ModuleRec_).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Module, C.struct_FT_ModuleRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Module, C.struct_FT_ModuleRec_).from_c_ptr_const;
};

pub const Driver = opaque {
    pub const to_c = c_opaque_conversions(Driver, C.struct_FT_DriverRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(Driver, C.struct_FT_DriverRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(Driver, C.struct_FT_DriverRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Driver, C.struct_FT_DriverRec_).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Driver, C.struct_FT_DriverRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Driver, C.struct_FT_DriverRec_).from_c_ptr_const;
};

pub const Renderer = opaque {
    pub const to_c = c_opaque_conversions(Renderer, C.struct_FT_RendererRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(Renderer, C.struct_FT_RendererRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(Renderer, C.struct_FT_RendererRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Renderer, C.struct_FT_RendererRec_).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Renderer, C.struct_FT_RendererRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Renderer, C.struct_FT_RendererRec_).from_c_ptr_const;
};

pub const CharMap = extern struct {
    face: *Face,
    encoding: Encoding,
    platform_id: UIntShort,
    encoding_id: UIntShort,

    pub const to_c = c_non_opaque_conversions(CharMap, C.struct_FT_CharMapRec_).to_c;
    pub const from_c = c_non_opaque_conversions(CharMap, C.struct_FT_CharMapRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(CharMap, C.struct_FT_CharMapRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(CharMap, C.struct_FT_CharMapRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(CharMap, C.struct_FT_CharMapRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(CharMap, C.struct_FT_CharMapRec_).from_c_ptr_const;

    pub fn get_charmap_index(self: *CharMap) Int {
        return C.FT_Get_Charmap_Index(@ptrCast(@alignCast(self)));
    }

    pub fn get_cmap_language_id(self: *CharMap) UintLong {
        return C.FT_Get_CMap_Language_ID(@ptrCast(@alignCast(self)));
    }

    pub fn get_cmap_format(self: *CharMap) IntLong {
        return C.FT_Get_CMap_Format(@ptrCast(@alignCast(self)));
    }
};

pub const SubGlyph = opaque {
    pub const to_c = c_opaque_conversions(SubGlyph, C.struct_FT_SubGlyphRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(SubGlyph, C.struct_FT_SubGlyphRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(SubGlyph, C.struct_FT_SubGlyphRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(SubGlyph, C.struct_FT_SubGlyphRec_).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(SubGlyph, C.struct_FT_SubGlyphRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(SubGlyph, C.struct_FT_SubGlyphRec_).from_c_ptr_const;
};

pub const SlotInternal = opaque {
    pub const to_c = c_opaque_conversions(SlotInternal, C.struct_FT_Slot_InternalRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(SlotInternal, C.struct_FT_Slot_InternalRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(SlotInternal, C.struct_FT_Slot_InternalRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(SlotInternal, C.struct_FT_Slot_InternalRec_).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(SlotInternal, C.struct_FT_Slot_InternalRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(SlotInternal, C.struct_FT_Slot_InternalRec_).from_c_ptr_const;
};

pub const GlyphSlot = extern struct {
    library: ?*Library,
    face: *Face,
    next: ?*GlyphSlot,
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
    subglyphs: ?*SubGlyph,
    control_data: ?*anyopaque,
    control_len: c_long,
    lsb_delta: IntPos,
    rsb_delta: IntPos,
    other: ?*anyopaque,
    internal: ?*SlotInternal,

    pub const to_c = c_non_opaque_conversions(GlyphSlot, C.struct_FT_GlyphSlotRec_).to_c;
    pub const from_c = c_non_opaque_conversions(GlyphSlot, C.struct_FT_GlyphSlotRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(GlyphSlot, C.struct_FT_GlyphSlotRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GlyphSlot, C.struct_FT_GlyphSlotRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GlyphSlot, C.struct_FT_GlyphSlotRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GlyphSlot, C.struct_FT_GlyphSlotRec_).from_c_ptr_const;

    pub fn render(self: *GlyphSlot, render_mode: RenderMode) ErrorZig!void {
        return check_err(C.FT_Render_Glyph(@ptrCast(@alignCast(self)), render_mode.to_c()));
    }

    pub fn get_sub_glyph_info(self: *GlyphSlot, sub_index: Uint, p_index: ?*Int, p_flags: *SubGlyphFlags, p_arg_1: ?*Int, p_arg_2: ?*Int, p_transform: *Matrix) ErrorZig!void {
        return check_err(C.FT_Get_SubGlyph_Info(@ptrCast(@alignCast(self)), sub_index, @ptrCast(@alignCast(p_index)), @ptrCast(@alignCast(p_flags)), @ptrCast(@alignCast(p_arg_1)), @ptrCast(@alignCast(p_arg_2)), @ptrCast(@alignCast(p_transform))));
    }

    pub fn own_bitmap(self: *GlyphSlot) ErrorZig!void {
        return check_err(C.FT_GlyphSlot_Own_Bitmap(@ptrCast(@alignCast(self))));
    }

    pub fn get_glyph(self: *GlyphSlot, aglyph: *?*Glyph) ErrorZig!void {
        return check_err(C.FT_Get_Glyph(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(aglyph))));
    }

    pub fn embolden(self: *GlyphSlot) void {
        C.FT_GlyphSlot_Embolden(@ptrCast(@alignCast(self)));
    }

    pub fn adjust_weight(self: *GlyphSlot, xdelta: IntFixed, ydelta: IntFixed) void {
        C.FT_GlyphSlot_AdjustWeight(@ptrCast(@alignCast(self)), xdelta, ydelta);
    }

    pub fn oblique(self: *GlyphSlot) void {
        C.FT_GlyphSlot_Oblique(@ptrCast(@alignCast(self)));
    }

    pub fn slant(self: *GlyphSlot, xslant: IntFixed, yslant: IntFixed) void {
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

pub const SizeInternal = opaque {
    pub const to_c = c_opaque_conversions(SizeInternal, C.struct_FT_Size_InternalRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(SizeInternal, C.struct_FT_Size_InternalRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(SizeInternal, C.struct_FT_Size_InternalRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(SizeInternal, C.struct_FT_Size_InternalRec_).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(SizeInternal, C.struct_FT_Size_InternalRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(SizeInternal, C.struct_FT_Size_InternalRec_).from_c_ptr_const;
};

pub const Size = extern struct {
    face: *Face,
    generic: Generic,
    metrics: SizeMetrics,
    internal: ?*SizeInternal,

    pub const to_c = c_non_opaque_conversions(Size, C.struct_FT_SizeRec_).to_c;
    pub const from_c = c_non_opaque_conversions(Size, C.struct_FT_SizeRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Size, C.struct_FT_SizeRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Size, C.struct_FT_SizeRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Size, C.struct_FT_SizeRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Size, C.struct_FT_SizeRec_).from_c_ptr_const;

    pub fn done(self: *Size) ErrorZig!void {
        return check_err(C.FT_Done_Size(@ptrCast(@alignCast(self))));
    }

    pub fn activate(self: *Size) ErrorZig!void {
        return check_err(C.FT_Activate_Size(@ptrCast(@alignCast(self))));
    }
};

pub const FaceInternal = opaque {
    pub const to_c = c_opaque_conversions(FaceInternal, C.struct_FT_Face_InternalRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(FaceInternal, C.struct_FT_Face_InternalRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(FaceInternal, C.struct_FT_Face_InternalRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(FaceInternal, C.struct_FT_Face_InternalRec_).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(FaceInternal, C.struct_FT_Face_InternalRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(FaceInternal, C.struct_FT_Face_InternalRec_).from_c_ptr_const;
};

pub const Face = extern struct {
    num_faces: IntLong,
    face_index: IntLong,
    face_flags: FaceFlags,
    style_flags: StyleFlags,
    num_glyphs: IntLong,
    family_name: ?[*:0]Uint8,
    style_name: ?[*:0]Uint8,
    num_fixed_sizes: Int,
    available_sizes: ?[*]BitmapSize,
    num_charmaps: Int,
    charmaps: ?[*]*CharMap,
    generic: Generic,
    bbox: BBox,
    units_per_em: UIntShort,
    ascender: IntShort,
    descender: IntShort,
    height: IntShort,
    max_advance_width: IntShort,
    max_advance_height: IntShort,
    underline_position: IntShort,
    underline_thickness: IntShort,
    glyph: ?*GlyphSlot,
    size: ?*Size,
    charmap: ?*CharMap,
    driver: ?*Driver,
    memory: *Memory,
    stream: *Stream,
    sizes_list: List,
    autohint: Generic,
    extensions: ?*anyopaque,
    internal: ?*FaceInternal,

    pub const to_c = c_non_opaque_conversions(Face, C.struct_FT_FaceRec_).to_c;
    pub const from_c = c_non_opaque_conversions(Face, C.struct_FT_FaceRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Face, C.struct_FT_FaceRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Face, C.struct_FT_FaceRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Face, C.struct_FT_FaceRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Face, C.struct_FT_FaceRec_).from_c_ptr_const;

    pub fn attach_file(self: *Face, filepathname: ?[*:0]const u8) ErrorZig!void {
        return check_err(C.FT_Attach_File(@ptrCast(@alignCast(self)), @ptrCast(filepathname)));
    }

    pub fn attach_stream(self: *Face, parameters: *const OpenArgs) ErrorZig!void {
        return check_err(C.FT_Attach_Stream(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(parameters))));
    }

    pub fn reference(self: *Face) ErrorZig!void {
        return check_err(C.FT_Reference_Face(@ptrCast(@alignCast(self))));
    }

    pub fn done(self: *Face) ErrorZig!void {
        return check_err(C.FT_Done_Face(@ptrCast(@alignCast(self))));
    }

    pub fn select_size(self: *Face, strike_index: Int) ErrorZig!void {
        return check_err(C.FT_Select_Size(@ptrCast(@alignCast(self)), strike_index));
    }

    pub fn request_size(self: *Face, req: *SizeRequest) ErrorZig!void {
        return check_err(C.FT_Request_Size(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(req))));
    }

    pub fn set_char_size(self: *Face, char_width: F26Dot6, char_height: F26Dot6, horz_resolution: Uint, vert_resolution: Uint) ErrorZig!void {
        return check_err(C.FT_Set_Char_Size(@ptrCast(@alignCast(self)), char_width, char_height, horz_resolution, vert_resolution));
    }

    pub fn set_pixel_sizes(self: *Face, pixel_width: Uint, pixel_height: Uint) ErrorZig!void {
        return check_err(C.FT_Set_Pixel_Sizes(@ptrCast(@alignCast(self)), pixel_width, pixel_height));
    }

    pub fn load_glyph(self: *Face, glyph_index: Uint, load_flags: LoadFlags) ErrorZig!void {
        return check_err(C.FT_Load_Glyph(@ptrCast(@alignCast(self)), glyph_index, load_flags.raw));
    }

    pub fn load_char(self: *Face, char_code: UintLong, load_flags: LoadFlags) ErrorZig!void {
        return check_err(C.FT_Load_Char(@ptrCast(@alignCast(self)), char_code, load_flags.raw));
    }

    pub fn set_transform(self: *Face, matrix: ?*Matrix, delta: ?*Vector) void {
        C.FT_Set_Transform(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(matrix)), @ptrCast(@alignCast(delta)));
    }

    pub fn get_transform(self: *Face, matrix: ?*Matrix, delta: ?*Vector) void {
        C.FT_Get_Transform(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(matrix)), @ptrCast(@alignCast(delta)));
    }

    pub fn get_kerning(self: *Face, left_glyph: Uint, right_glyph: Uint, kern_mode: KerningMode, akerning: *Vector) ErrorZig!void {
        return check_err(C.FT_Get_Kerning(@ptrCast(@alignCast(self)), left_glyph, right_glyph, kern_mode.to_c(), @ptrCast(@alignCast(akerning))));
    }

    pub fn get_track_kerning(self: *Face, point_size: IntFixed, degree: Int, akerning: ?*IntFixed) ErrorZig!void {
        return check_err(C.FT_Get_Track_Kerning(@ptrCast(@alignCast(self)), point_size, degree, @ptrCast(@alignCast(akerning))));
    }

    pub fn select_charmap(self: *Face, encoding: Encoding) ErrorZig!void {
        return check_err(C.FT_Select_Charmap(@ptrCast(@alignCast(self)), encoding.to_c()));
    }

    pub fn set_charmap(self: *Face, charmap: *CharMap) ErrorZig!void {
        return check_err(C.FT_Set_Charmap(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(charmap))));
    }

    pub fn get_char_index(self: *Face, charcode: UintLong) Uint {
        return C.FT_Get_Char_Index(@ptrCast(@alignCast(self)), charcode);
    }

    pub fn get_first_char(self: *Face, agindex: ?*Uint) UintLong {
        return C.FT_Get_First_Char(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(agindex)));
    }

    pub fn get_next_char(self: *Face, char_code: UintLong, agindex: ?*Uint) UintLong {
        return C.FT_Get_Next_Char(@ptrCast(@alignCast(self)), char_code, @ptrCast(@alignCast(agindex)));
    }

    pub fn properties(self: *Face, properties_param: []Parameter) ErrorZig!void {
        return check_err(C.FT_Face_Properties(@ptrCast(@alignCast(self)), @intCast(properties_param.len), properties_param.ptr));
    }

    pub fn get_name_index(self: *Face, glyph_name: ?[*:0]const Uint8) Uint {
        return C.FT_Get_Name_Index(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(glyph_name)));
    }

    pub fn get_glyph_name(self: *Face, glyph_index: Uint, buffer: []u8) ErrorZig!void {
        return check_err(C.FT_Get_Glyph_Name(@ptrCast(@alignCast(self)), glyph_index, buffer.ptr, @intCast(buffer.len)));
    }

    pub fn get_postscript_name(self: *Face) ?[*:0]const u8 {
        return @ptrCast(C.FT_Get_Postscript_Name(@ptrCast(@alignCast(self))));
    }

    pub fn get_fstype_flags(self: *Face) FSTypeFlags {
        return FSTypeFlags.from_raw(C.FT_Get_FSType_Flags(@ptrCast(@alignCast(self))));
    }

    pub fn get_char_variant_index(self: *Face, charcode: UintLong, variant_selector: UintLong) Uint {
        return C.FT_Face_GetCharVariantIndex(@ptrCast(@alignCast(self)), charcode, variant_selector);
    }

    pub fn get_char_variant_is_default(self: *Face, charcode: UintLong, variant_selector: UintLong) bool {
        return C.FT_Face_GetCharVariantIsDefault(@ptrCast(@alignCast(self)), charcode, variant_selector) != 0;
    }

    pub fn get_variant_selectors(self: *Face) ?[*]UInt32 {
        return @ptrCast(C.FT_Face_GetVariantSelectors(@ptrCast(@alignCast(self))));
    }

    pub fn get_variants_of_char(self: *Face, charcode: UintLong) ?[*]UInt32 {
        return @ptrCast(C.FT_Face_GetVariantsOfChar(@ptrCast(@alignCast(self)), charcode));
    }

    pub fn get_chars_of_variant(self: *Face, variant_selector: UintLong) ?[*]UInt32 {
        return @ptrCast(C.FT_Face_GetCharsOfVariant(@ptrCast(@alignCast(self)), variant_selector));
    }

    pub fn check_truetype_patents(self: *Face) bool {
        return C.FT_Face_CheckTrueTypePatents(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn set_unpatented_hinting(self: *Face, value: bool) bool {
        return C.FT_Face_SetUnpatentedHinting(@ptrCast(@alignCast(self)), @intFromBool(value)) != 0;
    }

    pub fn get_bdf_charset_id(self: *Face, acharset_encoding: ?*?[*:0]const u8, acharset_registry: ?*?[*:0]const u8) ErrorZig!void {
        return check_err(C.FT_Get_BDF_Charset_ID(@ptrCast(@alignCast(self)), @ptrCast(acharset_encoding), @ptrCast(acharset_registry)));
    }

    pub fn get_bdf_property(self: *Face, prop_name: ?[*:0]const u8, aproperty: *BDFProperty) ErrorZig!void {
        return check_err(C.FT_Get_BDF_Property(@ptrCast(@alignCast(self)), @ptrCast(prop_name), @ptrCast(@alignCast(aproperty))));
    }

    pub fn palette_data_get(self: *Face, apalette: *PaletteData) ErrorZig!void {
        return check_err(C.FT_Palette_Data_Get(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(apalette))));
    }

    pub fn palette_select(self: *Face, palette_index: UIntShort, apalette: *?*Color) ErrorZig!void {
        return check_err(C.FT_Palette_Select(@ptrCast(@alignCast(self)), palette_index, @ptrCast(@alignCast(apalette))));
    }

    pub fn palette_set_foreground_color(self: *Face, foreground_color: Color) ErrorZig!void {
        return check_err(C.FT_Palette_Set_Foreground_Color(@ptrCast(@alignCast(self)), ColorUtils.to_c(foreground_color)));
    }

    pub fn get_color_glyph_layer(self: *Face, base_glyph: Uint, aglyph_index: ?*Uint, acolor_index: ?*Uint, iterator: *LayerIterator) bool {
        return C.FT_Get_Color_Glyph_Layer(@ptrCast(@alignCast(self)), base_glyph, @ptrCast(@alignCast(aglyph_index)), @ptrCast(@alignCast(acolor_index)), @ptrCast(@alignCast(iterator))) != 0;
    }

    pub fn get_color_glyph_paint(self: *Face, base_glyph: Uint, root_transform: ColorRootTransform, paint: *OpaquePaint) bool {
        return C.FT_Get_Color_Glyph_Paint(@ptrCast(@alignCast(self)), base_glyph, root_transform.to_c(), @ptrCast(@alignCast(paint))) != 0;
    }

    pub fn get_color_glyph_clip_box(self: *Face, base_glyph: Uint, clip_box: *ClipBox) bool {
        return C.FT_Get_Color_Glyph_ClipBox(@ptrCast(@alignCast(self)), base_glyph, @ptrCast(@alignCast(clip_box))) != 0;
    }

    pub fn get_paint_layers(self: *Face, iterator: *LayerIterator, paint: *OpaquePaint) bool {
        return C.FT_Get_Paint_Layers(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(iterator)), @ptrCast(@alignCast(paint))) != 0;
    }

    pub fn get_colorline_stops(self: *Face, color_stop: *ColorStop, iterator: *ColorStopIterator) bool {
        return C.FT_Get_Colorline_Stops(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(color_stop)), @ptrCast(@alignCast(iterator))) != 0;
    }

    pub fn get_paint(self: *Face, opaque_paint: OpaquePaint, paint: *ColrPaint) bool {
        return C.FT_Get_Paint(@ptrCast(@alignCast(self)), opaque_paint, @ptrCast(@alignCast(paint))) != 0;
    }

    pub fn get_cid_registry_ordering_supplement(self: *Face, registry: ?*?[*:0]const u8, ordering: ?*?[*:0]const u8, supplement: ?*Int) ErrorZig!void {
        return check_err(C.FT_Get_CID_Registry_Ordering_Supplement(@ptrCast(@alignCast(self)), @ptrCast(registry), @ptrCast(ordering), @ptrCast(@alignCast(supplement))));
    }

    pub fn get_cid_is_internally_cid_keyed(self: *Face, is_cid: ?*bool) ErrorZig!void {
        var c_is_cid: Byte = 0;
        const err = C.FT_Get_CID_Is_Internally_CID_Keyed(@ptrCast(@alignCast(self)), &c_is_cid);
        if (is_cid) |out| out.* = c_is_cid != 0;
        return check_err(err);
    }

    pub fn get_cid_from_glyph_index(self: *Face, glyph_index: Uint, cid: ?*Uint) ErrorZig!void {
        return check_err(C.FT_Get_CID_From_Glyph_Index(@ptrCast(@alignCast(self)), glyph_index, @ptrCast(@alignCast(cid))));
    }

    pub fn get_font_format(self: *Face) ?[*:0]const u8 {
        return @ptrCast(C.FT_Get_Font_Format(@ptrCast(@alignCast(self))));
    }

    pub fn get_x11_font_format(self: *Face) ?[*:0]const u8 {
        return @ptrCast(C.FT_Get_X11_Font_Format(@ptrCast(@alignCast(self))));
    }

    pub fn get_gasp(self: *Face, ppem: Uint) GaspFlags {
        return GaspFlags.from_raw(C.FT_Get_Gasp(@ptrCast(@alignCast(self)), ppem));
    }

    pub fn get_multi_master(self: *Face, amaster: *MultiMaster) ErrorZig!void {
        return check_err(C.FT_Get_Multi_Master(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(amaster))));
    }

    pub fn get_variation_axis_data(self: *Face, amaster: *?*FontVariationAxes) ErrorZig!void {
        return check_err(C.FT_Get_MM_Var(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(amaster))));
    }

    pub fn set_mm_design_coordinates(self: *Face, coords: []const IntLong) ErrorZig!void {
        return check_err(C.FT_Set_MM_Design_Coordinates(@ptrCast(@alignCast(self)), @intCast(coords.len), coords.ptr));
    }

    pub fn set_var_design_coordinates(self: *Face, coords: []const IntFixed) ErrorZig!void {
        return check_err(C.FT_Set_Var_Design_Coordinates(@ptrCast(@alignCast(self)), @intCast(coords.len), coords.ptr));
    }

    pub fn get_var_design_coordinates(self: *Face, coords: []IntFixed) ErrorZig!void {
        return check_err(C.FT_Get_Var_Design_Coordinates(@ptrCast(@alignCast(self)), @intCast(coords.len), coords.ptr));
    }

    pub fn set_mm_blend_coordinates(self: *Face, coords: []const IntFixed) ErrorZig!void {
        return check_err(C.FT_Set_MM_Blend_Coordinates(@ptrCast(@alignCast(self)), @intCast(coords.len), coords.ptr));
    }

    pub fn get_mm_blend_coordinates(self: *Face, coords: []IntFixed) ErrorZig!void {
        return check_err(C.FT_Get_MM_Blend_Coordinates(@ptrCast(@alignCast(self)), @intCast(coords.len), coords.ptr));
    }

    pub fn set_var_blend_coordinates(self: *Face, coords: []const IntFixed) ErrorZig!void {
        return check_err(C.FT_Set_Var_Blend_Coordinates(@ptrCast(@alignCast(self)), @intCast(coords.len), coords.ptr));
    }

    pub fn get_var_blend_coordinates(self: *Face, coords: []IntFixed) ErrorZig!void {
        return check_err(C.FT_Get_Var_Blend_Coordinates(@ptrCast(@alignCast(self)), @intCast(coords.len), coords.ptr));
    }

    pub fn set_mm_weight_vector(self: *Face, weightvector: []const IntFixed) ErrorZig!void {
        return check_err(C.FT_Set_MM_WeightVector(@ptrCast(@alignCast(self)), @intCast(weightvector.len), weightvector.ptr));
    }

    pub fn get_mm_weight_vector(self: *Face, len: ?*Uint, weightvector: ?[*]IntFixed) ErrorZig!void {
        return check_err(C.FT_Get_MM_WeightVector(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(len)), @ptrCast(@alignCast(weightvector))));
    }

    pub fn set_named_instance(self: *Face, instance_index: Uint) ErrorZig!void {
        return check_err(C.FT_Set_Named_Instance(@ptrCast(@alignCast(self)), instance_index));
    }

    pub fn get_default_named_instance(self: *Face, instance_index: ?*Uint) ErrorZig!void {
        return check_err(C.FT_Get_Default_Named_Instance(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(instance_index))));
    }

    pub fn open_type_validate(self: *Face, validation_flags: ValidationFlags, base_table: ?*Bytes, gdef_table: ?*Bytes, gpos_table: ?*Bytes, gsub_table: ?*Bytes, jstf_table: ?*Bytes) ErrorZig!void {
        return check_err(C.FT_OpenType_Validate(@ptrCast(@alignCast(self)), validation_flags.raw, @ptrCast(@alignCast(base_table)), @ptrCast(@alignCast(gdef_table)), @ptrCast(@alignCast(gpos_table)), @ptrCast(@alignCast(gsub_table)), @ptrCast(@alignCast(jstf_table))));
    }

    pub fn open_type_free(self: *Face, table: Bytes) void {
        C.FT_OpenType_Free(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(table)));
    }

    pub fn get_pfr_metrics(self: *Face, aoutline_resolution: ?*Uint, ametrics_resolution: ?*Uint, ametrics_x_scale: ?*IntFixed, ametrics_y_scale: ?*IntFixed) ErrorZig!void {
        return check_err(C.FT_Get_PFR_Metrics(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(aoutline_resolution)), @ptrCast(@alignCast(ametrics_resolution)), @ptrCast(@alignCast(ametrics_x_scale)), @ptrCast(@alignCast(ametrics_y_scale))));
    }

    pub fn get_pfr_kerning(self: *Face, left: Uint, right: Uint, avector: *Vector) ErrorZig!void {
        return check_err(C.FT_Get_PFR_Kerning(@ptrCast(@alignCast(self)), left, right, @ptrCast(@alignCast(avector))));
    }

    pub fn get_pfr_advance(self: *Face, gindex: Uint, aadvance: ?*IntPos) ErrorZig!void {
        return check_err(C.FT_Get_PFR_Advance(@ptrCast(@alignCast(self)), gindex, @ptrCast(@alignCast(aadvance))));
    }

    pub fn get_sfnt_name_count(self: *Face) Uint {
        return C.FT_Get_Sfnt_Name_Count(@ptrCast(@alignCast(self)));
    }

    pub fn get_sfnt_name(self: *Face, idx: Uint, aname: *SfntName) ErrorZig!void {
        return check_err(C.FT_Get_Sfnt_Name(@ptrCast(@alignCast(self)), idx, @ptrCast(@alignCast(aname))));
    }

    pub fn get_sfnt_lang_tag(self: *Face, lang_id: Uint, alang_tag: *SfntLangTag) ErrorZig!void {
        return check_err(C.FT_Get_Sfnt_LangTag(@ptrCast(@alignCast(self)), lang_id, @ptrCast(@alignCast(alang_tag))));
    }

    pub fn new_size(self: *Face, size: *?*Size) ErrorZig!void {
        return check_err(C.FT_New_Size(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(size))));
    }

    pub fn get_sfnt_table(self: *Face, tag: SfntTag) ?*anyopaque {
        return C.FT_Get_Sfnt_Table(@ptrCast(@alignCast(self)), tag.to_c());
    }

    pub fn load_sfnt_table(self: *Face, tag: UintLong, offset: IntLong, buffer: ?[*]Byte, length: ?*UintLong) ErrorZig!void {
        return check_err(C.FT_Load_Sfnt_Table(@ptrCast(@alignCast(self)), tag, offset, @ptrCast(@alignCast(buffer)), @ptrCast(@alignCast(length))));
    }

    pub fn sfnt_table_info(self: *Face, table_index: Uint, tag: ?*UintLong, length: ?*UintLong) ErrorZig!void {
        return check_err(C.FT_Sfnt_Table_Info(@ptrCast(@alignCast(self)), table_index, @ptrCast(@alignCast(tag)), @ptrCast(@alignCast(length))));
    }

    pub fn get_winfnt_header(self: *Face, aheader: *WinFNTHeader) ErrorZig!void {
        return check_err(C.FT_Get_WinFNT_Header(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(aheader))));
    }
};

pub const Parameter = extern struct {
    tag: ParamTag,
    data: OpqPointer,

    pub const to_c = c_non_opaque_conversions(Parameter, C.struct_FT_Parameter_).to_c;
    pub const from_c = c_non_opaque_conversions(Parameter, C.struct_FT_Parameter_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Parameter, C.struct_FT_Parameter_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Parameter, C.struct_FT_Parameter_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Parameter, C.struct_FT_Parameter_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Parameter, C.struct_FT_Parameter_).from_c_ptr_const;
};

pub const OpenArgs = extern struct {
    flags: OpenFlags,
    memory_base: ?[*]const Byte,
    memory_size: IntLong,
    pathname: ?[*:0]Uint8,
    stream: *Stream,
    driver: ?*Module,
    num_params: Int,
    params: ?[*]Parameter,

    pub const to_c = c_non_opaque_conversions(OpenArgs, C.struct_FT_Open_Args_).to_c;
    pub const from_c = c_non_opaque_conversions(OpenArgs, C.struct_FT_Open_Args_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(OpenArgs, C.struct_FT_Open_Args_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(OpenArgs, C.struct_FT_Open_Args_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(OpenArgs, C.struct_FT_Open_Args_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(OpenArgs, C.struct_FT_Open_Args_).from_c_ptr_const;
};

pub const SizeRequest = extern struct {
    type: SizeRequestType,
    width: IntLong,
    height: IntLong,
    hori_resolution: Uint,
    vert_resolution: Uint,
    pub const to_c = c_non_opaque_conversions(SizeRequest, C.struct_FT_Size_RequestRec_).to_c;
    pub const from_c = c_non_opaque_conversions(SizeRequest, C.struct_FT_Size_RequestRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(SizeRequest, C.struct_FT_Size_RequestRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(SizeRequest, C.struct_FT_Size_RequestRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(SizeRequest, C.struct_FT_Size_RequestRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(SizeRequest, C.struct_FT_Size_RequestRec_).from_c_ptr_const;
};

pub const BDFPropertyUnion = extern union {
    atom: ?[*:0]const u8,
    integer: Int32,
    cardinal: UInt32,

    pub const to_c = c_non_opaque_conversions(BDFPropertyUnion, C.union_unnamed_7).to_c;
    pub const from_c = c_non_opaque_conversions(BDFPropertyUnion, C.union_unnamed_7).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(BDFPropertyUnion, C.union_unnamed_7).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(BDFPropertyUnion, C.union_unnamed_7).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(BDFPropertyUnion, C.union_unnamed_7).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(BDFPropertyUnion, C.union_unnamed_7).from_c_ptr_const;
};

pub const BDFProperty = extern struct {
    type: PropertyType,
    data: BDFPropertyUnion,

    pub const to_c = c_non_opaque_conversions(BDFProperty, C.struct_BDF_PropertyRec_).to_c;
    pub const from_c = c_non_opaque_conversions(BDFProperty, C.struct_BDF_PropertyRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(BDFProperty, C.struct_BDF_PropertyRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(BDFProperty, C.struct_BDF_PropertyRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(BDFProperty, C.struct_BDF_PropertyRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(BDFProperty, C.struct_BDF_PropertyRec_).from_c_ptr_const;
};

/// FreeType stores colors as blue, green, red, alpha bytes, matching `.BGRA`.
pub const Color = Root.Color.Color(Byte, .BGRA);

pub const ColorUtils = struct {
    pub const to_c = c_non_opaque_conversions(Color, C.struct_FT_Color_).to_c;
    pub const from_c = c_non_opaque_conversions(Color, C.struct_FT_Color_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Color, C.struct_FT_Color_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Color, C.struct_FT_Color_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Color, C.struct_FT_Color_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Color, C.struct_FT_Color_).from_c_ptr_const;
};

pub const PaletteData = extern struct {
    num_palettes: UIntShort,
    palette_name_ids: ?[*]const UIntShort,
    palette_flags: ?[*]const PaletteFlags,
    num_palette_entries: UIntShort,
    palette_entry_name_ids: ?[*]const UIntShort,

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
    p: ?[*]Byte,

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
    p: ?[*]Byte,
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

pub const Affine23 = extern struct {
    xx: IntFixed,
    xy: IntFixed,
    dx: IntFixed,
    yx: IntFixed,
    yy: IntFixed,
    dy: IntFixed,

    pub const to_c = c_non_opaque_conversions(Affine23, C.struct_FT_Affine_23_).to_c;
    pub const from_c = c_non_opaque_conversions(Affine23, C.struct_FT_Affine_23_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Affine23, C.struct_FT_Affine_23_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Affine23, C.struct_FT_Affine_23_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Affine23, C.struct_FT_Affine_23_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Affine23, C.struct_FT_Affine_23_).from_c_ptr_const;
};

pub const OpaquePaint = extern struct {
    p: ?[*]Byte,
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
    glyph_id: Uint,
    pub const to_c = c_non_opaque_conversions(PaintGlyph, C.struct_FT_PaintGlyph_).to_c;
    pub const from_c = c_non_opaque_conversions(PaintGlyph, C.struct_FT_PaintGlyph_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaintGlyph, C.struct_FT_PaintGlyph_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaintGlyph, C.struct_FT_PaintGlyph_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaintGlyph, C.struct_FT_PaintGlyph_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaintGlyph, C.struct_FT_PaintGlyph_).from_c_ptr_const;
};

pub const PaintColrGlyph = extern struct {
    glyph_id: Uint,
    pub const to_c = c_non_opaque_conversions(PaintColrGlyph, C.struct_FT_PaintColrGlyph_).to_c;
    pub const from_c = c_non_opaque_conversions(PaintColrGlyph, C.struct_FT_PaintColrGlyph_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaintColrGlyph, C.struct_FT_PaintColrGlyph_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaintColrGlyph, C.struct_FT_PaintColrGlyph_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaintColrGlyph, C.struct_FT_PaintColrGlyph_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaintColrGlyph, C.struct_FT_PaintColrGlyph_).from_c_ptr_const;
};

pub const PaintTransform = extern struct {
    paint: OpaquePaint,
    affine: Affine23,

    pub const to_c = c_non_opaque_conversions(PaintTransform, C.struct_FT_PaintTransform_).to_c;
    pub const from_c = c_non_opaque_conversions(PaintTransform, C.struct_FT_PaintTransform_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaintTransform, C.struct_FT_PaintTransform_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaintTransform, C.struct_FT_PaintTransform_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaintTransform, C.struct_FT_PaintTransform_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaintTransform, C.struct_FT_PaintTransform_).from_c_ptr_const;
};

pub const PaintTranslate = extern struct {
    paint: OpaquePaint,
    dx: IntFixed,
    dy: IntFixed,

    pub const to_c = c_non_opaque_conversions(PaintTranslate, C.struct_FT_PaintTranslate_).to_c;
    pub const from_c = c_non_opaque_conversions(PaintTranslate, C.struct_FT_PaintTranslate_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaintTranslate, C.struct_FT_PaintTranslate_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaintTranslate, C.struct_FT_PaintTranslate_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaintTranslate, C.struct_FT_PaintTranslate_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaintTranslate, C.struct_FT_PaintTranslate_).from_c_ptr_const;
};

pub const PaintScale = extern struct {
    paint: OpaquePaint,
    scale_x: IntFixed,
    scale_y: IntFixed,
    center_x: IntFixed,
    center_y: IntFixed,

    pub const to_c = c_non_opaque_conversions(PaintScale, C.struct_FT_PaintScale_).to_c;
    pub const from_c = c_non_opaque_conversions(PaintScale, C.struct_FT_PaintScale_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaintScale, C.struct_FT_PaintScale_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaintScale, C.struct_FT_PaintScale_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaintScale, C.struct_FT_PaintScale_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaintScale, C.struct_FT_PaintScale_).from_c_ptr_const;
};

pub const PaintRotate = extern struct {
    paint: OpaquePaint,
    angle: IntFixed,
    center_x: IntFixed,
    center_y: IntFixed,

    pub const to_c = c_non_opaque_conversions(PaintRotate, C.struct_FT_PaintRotate_).to_c;
    pub const from_c = c_non_opaque_conversions(PaintRotate, C.struct_FT_PaintRotate_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaintRotate, C.struct_FT_PaintRotate_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaintRotate, C.struct_FT_PaintRotate_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaintRotate, C.struct_FT_PaintRotate_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaintRotate, C.struct_FT_PaintRotate_).from_c_ptr_const;
};

pub const PaintSkew = extern struct {
    paint: OpaquePaint,
    x_skew_angle: IntFixed,
    y_skew_angle: IntFixed,
    center_x: IntFixed,
    center_y: IntFixed,

    pub const to_c = c_non_opaque_conversions(PaintSkew, C.struct_FT_PaintSkew_).to_c;
    pub const from_c = c_non_opaque_conversions(PaintSkew, C.struct_FT_PaintSkew_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaintSkew, C.struct_FT_PaintSkew_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaintSkew, C.struct_FT_PaintSkew_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaintSkew, C.struct_FT_PaintSkew_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaintSkew, C.struct_FT_PaintSkew_).from_c_ptr_const;
};

pub const PaintComposite = extern struct {
    source_paint: OpaquePaint,
    composite_mode: CompositeMode,
    backdrop_paint: OpaquePaint,

    pub const to_c = c_non_opaque_conversions(PaintComposite, C.struct_FT_PaintComposite_).to_c;
    pub const from_c = c_non_opaque_conversions(PaintComposite, C.struct_FT_PaintComposite_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PaintComposite, C.struct_FT_PaintComposite_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PaintComposite, C.struct_FT_PaintComposite_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PaintComposite, C.struct_FT_PaintComposite_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PaintComposite, C.struct_FT_PaintComposite_).from_c_ptr_const;
};

pub const ColrPaintU = extern union {
    colr_layers: PaintColrLayers,
    glyph: PaintGlyph,
    solid: PaintSolid,
    linear_gradient: PaintLinearGradient,
    radial_gradient: PaintRadialGradient,
    sweep_gradient: PaintSweepGradient,
    transform: PaintTransform,
    translate: PaintTranslate,
    scale: PaintScale,
    rotate: PaintRotate,
    skew: PaintSkew,
    composite: PaintComposite,
    colr_glyph: PaintColrGlyph,

    pub const to_c = c_non_opaque_conversions(ColrPaintU, C.union_unnamed_8).to_c;
    pub const from_c = c_non_opaque_conversions(ColrPaintU, C.union_unnamed_8).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ColrPaintU, C.union_unnamed_8).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ColrPaintU, C.union_unnamed_8).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ColrPaintU, C.union_unnamed_8).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ColrPaintU, C.union_unnamed_8).from_c_ptr_const;
};

pub const ColrPaint = extern struct {
    format: PaintFormat,
    u: ColrPaintU,

    pub const to_c = c_non_opaque_conversions(ColrPaint, C.struct_FT_COLR_Paint_).to_c;
    pub const from_c = c_non_opaque_conversions(ColrPaint, C.struct_FT_COLR_Paint_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ColrPaint, C.struct_FT_COLR_Paint_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ColrPaint, C.struct_FT_COLR_Paint_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ColrPaint, C.struct_FT_COLR_Paint_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ColrPaint, C.struct_FT_COLR_Paint_).from_c_ptr_const;
};

pub const ClipBox = extern struct {
    bottom_left: Vector,
    top_left: Vector,
    top_right: Vector,
    bottom_right: Vector,

    pub const to_c = c_non_opaque_conversions(ClipBox, C.struct_FT_ClipBox_).to_c;
    pub const from_c = c_non_opaque_conversions(ClipBox, C.struct_FT_ClipBox_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ClipBox, C.struct_FT_ClipBox_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ClipBox, C.struct_FT_ClipBox_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ClipBox, C.struct_FT_ClipBox_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ClipBox, C.struct_FT_ClipBox_).from_c_ptr_const;
};

pub const Glyph = extern struct {
    library: ?*Library,
    clazz: ?*const GlyphClass,
    format: GlyphFormat,
    advance: Vector,

    pub const to_c = c_non_opaque_conversions(Glyph, C.struct_FT_GlyphRec_).to_c;
    pub const from_c = c_non_opaque_conversions(Glyph, C.struct_FT_GlyphRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Glyph, C.struct_FT_GlyphRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Glyph, C.struct_FT_GlyphRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Glyph, C.struct_FT_GlyphRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Glyph, C.struct_FT_GlyphRec_).from_c_ptr_const;

    pub fn copy(self: *Glyph, target: *?*Glyph) ErrorZig!void {
        return check_err(C.FT_Glyph_Copy(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(target))));
    }

    pub fn transform(self: *Glyph, matrix: *const Matrix, delta: *const Vector) ErrorZig!void {
        return check_err(C.FT_Glyph_Transform(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(matrix)), @ptrCast(@alignCast(delta))));
    }

    pub fn get_cbox(self: *Glyph, bbox_mode: GlyphBBoxMode, acbox: *BBox) void {
        C.FT_Glyph_Get_CBox(@ptrCast(@alignCast(self)), bbox_mode.to_c(), @ptrCast(@alignCast(acbox)));
    }

    pub fn done(self: *Glyph) void {
        C.FT_Done_Glyph(@ptrCast(@alignCast(self)));
    }

    pub fn stroke(self: *Glyph, stroker: *Stroker, destroy: bool) ErrorZig!void {
        return check_err(C.FT_Glyph_Stroke(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(stroker)), @intFromBool(destroy)));
    }

    pub fn stroke_border(self: *Glyph, stroker: *Stroker, inside: bool, destroy: bool) ErrorZig!void {
        return check_err(C.FT_Glyph_StrokeBorder(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(stroker)), @intFromBool(inside), @intFromBool(destroy)));
    }

    pub fn to_bitmap(self: *Glyph, render_mode: RenderMode, origin: ?*const Vector, destroy: bool) ErrorZig!void {
        return check_err(C.FT_Glyph_To_Bitmap(@ptrCast(@alignCast(self)), render_mode.to_c(), @ptrCast(origin), @intFromBool(destroy)));
    }
};

pub const GlyphClass = extern struct {
    glyph_size: IntLong,
    glyph_format: GlyphFormat,
    glyph_init: GlyphInitFunc,
    glyph_done: GlyphDoneFunc,
    glyph_copy: GlyphCopyFunc,
    glyph_transform: GlyphTransformFunc,
    glyph_bbox: GlyphGetBBoxFunc,
    glyph_prepare: GlyphPrepareFunc,

    pub const to_c = c_non_opaque_conversions(GlyphClass, C.struct_FT_Glyph_Class_).to_c;
    pub const from_c = c_non_opaque_conversions(GlyphClass, C.struct_FT_Glyph_Class_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(GlyphClass, C.struct_FT_Glyph_Class_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GlyphClass, C.struct_FT_Glyph_Class_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GlyphClass, C.struct_FT_Glyph_Class_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GlyphClass, C.struct_FT_Glyph_Class_).from_c_ptr_const;
};

pub const BitmapGlyph = extern struct {
    root: Glyph,
    left: Int,
    top: Int,
    bitmap: Bitmap,

    pub const to_c = c_non_opaque_conversions(BitmapGlyph, C.struct_FT_BitmapGlyphRec_).to_c;
    pub const from_c = c_non_opaque_conversions(BitmapGlyph, C.struct_FT_BitmapGlyphRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(BitmapGlyph, C.struct_FT_BitmapGlyphRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(BitmapGlyph, C.struct_FT_BitmapGlyphRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(BitmapGlyph, C.struct_FT_BitmapGlyphRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(BitmapGlyph, C.struct_FT_BitmapGlyphRec_).from_c_ptr_const;
};

pub const OutlineGlyph = extern struct {
    root: Glyph,
    outline: Outline,

    pub const to_c = c_non_opaque_conversions(OutlineGlyph, C.struct_FT_OutlineGlyphRec_).to_c;
    pub const from_c = c_non_opaque_conversions(OutlineGlyph, C.struct_FT_OutlineGlyphRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(OutlineGlyph, C.struct_FT_OutlineGlyphRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(OutlineGlyph, C.struct_FT_OutlineGlyphRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(OutlineGlyph, C.struct_FT_OutlineGlyphRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(OutlineGlyph, C.struct_FT_OutlineGlyphRec_).from_c_ptr_const;
};

pub const SvgGlyph = extern struct {
    root: Glyph,
    svg_document: ?[*]Byte,
    svg_document_length: UintLong,
    glyph_index: Uint,
    metrics: SizeMetrics,
    units_per_em: UIntShort,
    start_glyph_id: UIntShort,
    end_glyph_id: UIntShort,
    transform: Matrix,
    delta: Vector,

    pub const to_c = c_non_opaque_conversions(SvgGlyph, C.struct_FT_SvgGlyphRec_).to_c;
    pub const from_c = c_non_opaque_conversions(SvgGlyph, C.struct_FT_SvgGlyphRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(SvgGlyph, C.struct_FT_SvgGlyphRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(SvgGlyph, C.struct_FT_SvgGlyphRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(SvgGlyph, C.struct_FT_SvgGlyphRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(SvgGlyph, C.struct_FT_SvgGlyphRec_).from_c_ptr_const;
};

pub const Manager = opaque {
    pub const to_c = c_opaque_conversions(Manager, C.struct_FTC_ManagerRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(Manager, C.struct_FTC_ManagerRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(Manager, C.struct_FTC_ManagerRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Manager, C.struct_FTC_ManagerRec_).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Manager, C.struct_FTC_ManagerRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Manager, C.struct_FTC_ManagerRec_).from_c_ptr_const;

    pub fn reset(self: *Manager) void {
        C.FTC_Manager_Reset(@ptrCast(@alignCast(self)));
    }

    pub fn done(self: *Manager) void {
        C.FTC_Manager_Done(@ptrCast(@alignCast(self)));
    }

    pub fn lookup_face(self: *Manager, face_id: FaceID, aface: *?*Face) ErrorZig!void {
        return check_err(C.FTC_Manager_LookupFace(@ptrCast(@alignCast(self)), face_id, @ptrCast(@alignCast(aface))));
    }

    pub fn lookup_size(self: *Manager, scaler: *Scaler, asize: *?*Size) ErrorZig!void {
        return check_err(C.FTC_Manager_LookupSize(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(scaler)), @ptrCast(@alignCast(asize))));
    }

    pub fn remove_face_id(self: *Manager, face_id: FaceID) void {
        C.FTC_Manager_RemoveFaceID(@ptrCast(@alignCast(self)), face_id);
    }

    pub fn cmap_cache_new(self: *Manager, acache: *?*CMapCache) ErrorZig!void {
        return check_err(C.FTC_CMapCache_New(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(acache))));
    }

    pub fn image_cache_new(self: *Manager, acache: *?*ImageCache) ErrorZig!void {
        return check_err(C.FTC_ImageCache_New(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(acache))));
    }

    pub fn sbit_cache_new(self: *Manager, acache: *?*SBitCache) ErrorZig!void {
        return check_err(C.FTC_SBitCache_New(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(acache))));
    }
};

pub const Node = opaque {
    pub const to_c = c_opaque_conversions(Node, C.struct_FTC_NodeRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(Node, C.struct_FTC_NodeRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(Node, C.struct_FTC_NodeRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Node, C.struct_FTC_NodeRec_).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Node, C.struct_FTC_NodeRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Node, C.struct_FTC_NodeRec_).from_c_ptr_const;

    pub fn unref(self: *Node, manager: ?*Manager) void {
        C.FTC_Node_Unref(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(manager)));
    }
};

pub const Scaler = extern struct {
    face_id: FaceID,
    width: Uint,
    height: Uint,
    pixel: Int,
    x_res: Uint,
    y_res: Uint,

    pub const to_c = c_non_opaque_conversions(Scaler, C.struct_FTC_ScalerRec_).to_c;
    pub const from_c = c_non_opaque_conversions(Scaler, C.struct_FTC_ScalerRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Scaler, C.struct_FTC_ScalerRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Scaler, C.struct_FTC_ScalerRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Scaler, C.struct_FTC_ScalerRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Scaler, C.struct_FTC_ScalerRec_).from_c_ptr_const;
};

pub const CMapCache = opaque {
    pub const to_c = c_opaque_conversions(CMapCache, C.struct_FTC_CMapCacheRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(CMapCache, C.struct_FTC_CMapCacheRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(CMapCache, C.struct_FTC_CMapCacheRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(CMapCache, C.struct_FTC_CMapCacheRec_).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(CMapCache, C.struct_FTC_CMapCacheRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(CMapCache, C.struct_FTC_CMapCacheRec_).from_c_ptr_const;

    pub fn lookup(self: *CMapCache, face_id: FaceID, cmap_index: Int, char_code: UInt32) Uint {
        return C.FTC_CMapCache_Lookup(@ptrCast(@alignCast(self)), face_id, cmap_index, char_code);
    }
};

pub const ImageType = extern struct {
    face_id: FaceID,
    width: Uint,
    height: Uint,
    flags: LoadFlags,

    pub const to_c = c_non_opaque_conversions(ImageType, C.struct_FTC_ImageTypeRec_).to_c;
    pub const from_c = c_non_opaque_conversions(ImageType, C.struct_FTC_ImageTypeRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ImageType, C.struct_FTC_ImageTypeRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ImageType, C.struct_FTC_ImageTypeRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ImageType, C.struct_FTC_ImageTypeRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ImageType, C.struct_FTC_ImageTypeRec_).from_c_ptr_const;
};

pub const ImageCache = opaque {
    pub const to_c = c_opaque_conversions(ImageCache, C.struct_FTC_ImageCacheRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(ImageCache, C.struct_FTC_ImageCacheRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(ImageCache, C.struct_FTC_ImageCacheRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(ImageCache, C.struct_FTC_ImageCacheRec_).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(ImageCache, C.struct_FTC_ImageCacheRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(ImageCache, C.struct_FTC_ImageCacheRec_).from_c_ptr_const;

    pub fn lookup(self: *ImageCache, image_type: *ImageType, gindex: Uint, aglyph: *?*Glyph, anode: *?*Node) ErrorZig!void {
        return check_err(C.FTC_ImageCache_Lookup(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(image_type)), gindex, @ptrCast(@alignCast(aglyph)), @ptrCast(@alignCast(anode))));
    }

    pub fn lookup_scaler(self: *ImageCache, scaler: *Scaler, load_flags: LoadFlags, gindex: Uint, aglyph: *?*Glyph, anode: *?*Node) ErrorZig!void {
        return check_err(C.FTC_ImageCache_LookupScaler(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(scaler)), @intCast(load_flags.raw), gindex, @ptrCast(@alignCast(aglyph)), @ptrCast(@alignCast(anode))));
    }
};

pub const SBit = extern struct {
    width: Byte,
    height: Byte,
    left: Int8,
    top: Int8,
    format: PixelMode,
    max_grays: Byte,
    pitch: IntShort,
    xadvance: Int8,
    yadvance: Int8,
    buffer: ?[*]Byte,

    pub const to_c = c_non_opaque_conversions(SBit, C.struct_FTC_SBitRec_).to_c;
    pub const from_c = c_non_opaque_conversions(SBit, C.struct_FTC_SBitRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(SBit, C.struct_FTC_SBitRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(SBit, C.struct_FTC_SBitRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(SBit, C.struct_FTC_SBitRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(SBit, C.struct_FTC_SBitRec_).from_c_ptr_const;
};

pub const SBitCache = opaque {
    pub const to_c = c_opaque_conversions(SBitCache, C.struct_FTC_SBitCacheRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(SBitCache, C.struct_FTC_SBitCacheRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(SBitCache, C.struct_FTC_SBitCacheRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(SBitCache, C.struct_FTC_SBitCacheRec_).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(SBitCache, C.struct_FTC_SBitCacheRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(SBitCache, C.struct_FTC_SBitCacheRec_).from_c_ptr_const;

    pub fn lookup(self: *SBitCache, image_type: *ImageType, gindex: Uint, sbit: *?*SBit, anode: *?*Node) ErrorZig!void {
        return check_err(C.FTC_SBitCache_Lookup(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(image_type)), gindex, @ptrCast(@alignCast(sbit)), @ptrCast(@alignCast(anode))));
    }

    pub fn lookup_scaler(self: *SBitCache, scaler: *Scaler, load_flags: LoadFlags, gindex: Uint, sbit: *?*SBit, anode: *?*Node) ErrorZig!void {
        return check_err(C.FTC_SBitCache_LookupScaler(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(scaler)), @intCast(load_flags.raw), gindex, @ptrCast(@alignCast(sbit)), @ptrCast(@alignCast(anode))));
    }
};

pub const PropGlyphToScriptMap = extern struct {
    face: *Face,
    map: ?[*]UIntShort,

    pub const to_c = c_non_opaque_conversions(PropGlyphToScriptMap, C.struct_FT_Prop_GlyphToScriptMap_).to_c;
    pub const from_c = c_non_opaque_conversions(PropGlyphToScriptMap, C.struct_FT_Prop_GlyphToScriptMap_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PropGlyphToScriptMap, C.struct_FT_Prop_GlyphToScriptMap_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PropGlyphToScriptMap, C.struct_FT_Prop_GlyphToScriptMap_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PropGlyphToScriptMap, C.struct_FT_Prop_GlyphToScriptMap_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PropGlyphToScriptMap, C.struct_FT_Prop_GlyphToScriptMap_).from_c_ptr_const;
};

pub const PropIncreaseXHeight = extern struct {
    face: *Face,
    limit: Uint,

    pub const to_c = c_non_opaque_conversions(PropIncreaseXHeight, C.struct_FT_Prop_IncreaseXHeight_).to_c;
    pub const from_c = c_non_opaque_conversions(PropIncreaseXHeight, C.struct_FT_Prop_IncreaseXHeight_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PropIncreaseXHeight, C.struct_FT_Prop_IncreaseXHeight_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(PropIncreaseXHeight, C.struct_FT_Prop_IncreaseXHeight_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PropIncreaseXHeight, C.struct_FT_Prop_IncreaseXHeight_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(PropIncreaseXHeight, C.struct_FT_Prop_IncreaseXHeight_).from_c_ptr_const;
};

pub const MMAxis = extern struct {
    name: ?[*:0]Uint8,
    minimum: IntLong,
    maximum: IntLong,

    pub const to_c = c_non_opaque_conversions(MMAxis, C.struct_FT_MM_Axis_).to_c;
    pub const from_c = c_non_opaque_conversions(MMAxis, C.struct_FT_MM_Axis_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(MMAxis, C.struct_FT_MM_Axis_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(MMAxis, C.struct_FT_MM_Axis_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(MMAxis, C.struct_FT_MM_Axis_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(MMAxis, C.struct_FT_MM_Axis_).from_c_ptr_const;
};

pub const MultiMaster = extern struct {
    num_axis: Uint,
    num_designs: Uint,
    axis: [4]MMAxis,

    pub const to_c = c_non_opaque_conversions(MultiMaster, C.struct_FT_Multi_Master_).to_c;
    pub const from_c = c_non_opaque_conversions(MultiMaster, C.struct_FT_Multi_Master_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(MultiMaster, C.struct_FT_Multi_Master_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(MultiMaster, C.struct_FT_Multi_Master_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(MultiMaster, C.struct_FT_Multi_Master_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(MultiMaster, C.struct_FT_Multi_Master_).from_c_ptr_const;
};

pub const VarAxis = extern struct {
    name: ?[*:0]Uint8,
    minimum: IntFixed,
    def: IntFixed,
    maximum: IntFixed,
    tag: UintLong,
    strid: Uint,

    pub const to_c = c_non_opaque_conversions(VarAxis, C.struct_FT_Var_Axis_).to_c;
    pub const from_c = c_non_opaque_conversions(VarAxis, C.struct_FT_Var_Axis_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(VarAxis, C.struct_FT_Var_Axis_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(VarAxis, C.struct_FT_Var_Axis_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(VarAxis, C.struct_FT_Var_Axis_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(VarAxis, C.struct_FT_Var_Axis_).from_c_ptr_const;
};

pub const VarNamedStyle = extern struct {
    coords: ?[*]IntFixed,
    strid: Uint,
    psid: Uint,

    pub const to_c = c_non_opaque_conversions(VarNamedStyle, C.struct_FT_Var_Named_Style_).to_c;
    pub const from_c = c_non_opaque_conversions(VarNamedStyle, C.struct_FT_Var_Named_Style_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(VarNamedStyle, C.struct_FT_Var_Named_Style_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(VarNamedStyle, C.struct_FT_Var_Named_Style_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(VarNamedStyle, C.struct_FT_Var_Named_Style_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(VarNamedStyle, C.struct_FT_Var_Named_Style_).from_c_ptr_const;
};

pub const FontVariationAxes = extern struct {
    num_axis: Uint,
    num_designs: Uint,
    num_namedstyles: Uint,
    axis: ?[*]VarAxis,
    namedstyle: ?[*]VarNamedStyle,

    pub const to_c = c_non_opaque_conversions(FontVariationAxes, C.struct_FT_MM_Var_).to_c;
    pub const from_c = c_non_opaque_conversions(FontVariationAxes, C.struct_FT_MM_Var_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FontVariationAxes, C.struct_FT_MM_Var_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FontVariationAxes, C.struct_FT_MM_Var_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FontVariationAxes, C.struct_FT_MM_Var_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FontVariationAxes, C.struct_FT_MM_Var_).from_c_ptr_const;

    pub fn get_var_axis_flags(self: *FontVariationAxes, axis_index: Uint, flags: *VarAxisFlags) ErrorZig!void {
        return check_err(C.FT_Get_Var_Axis_Flags(@ptrCast(@alignCast(self)), axis_index, @ptrCast(@alignCast(flags))));
    }

    pub inline fn done(self: *FontVariationAxes, lib: *Library) ErrorZig!void {
        return lib.done_with_font_variation_axis_data(self);
    }
};

pub const ModuleClass = extern struct {
    module_flags: ModuleFlags,
    module_size: IntLong,
    module_name: ?[*:0]const Uint8,
    module_version: IntFixed,
    module_requires: IntFixed,
    module_interface: ?*const anyopaque,
    module_init: ModuleConstructor,
    module_done: ModuleDestructor,
    get_interface: ModuleRequester,

    pub const to_c = c_non_opaque_conversions(ModuleClass, C.struct_FT_Module_Class_).to_c;
    pub const from_c = c_non_opaque_conversions(ModuleClass, C.struct_FT_Module_Class_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ModuleClass, C.struct_FT_Module_Class_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ModuleClass, C.struct_FT_Module_Class_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ModuleClass, C.struct_FT_Module_Class_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ModuleClass, C.struct_FT_Module_Class_).from_c_ptr_const;
};

pub const RendererClass = extern struct {
    root: ModuleClass,
    glyph_format: GlyphFormat,
    render_glyph: RendererRenderFunc,
    transform_glyph: RendererTransformFunc,
    get_glyph_cbox: RendererGetCBoxFunc,
    set_mode: RendererSetModeFunc,
    raster_class: ?*const RasterFuncs,

    pub const to_c = c_non_opaque_conversions(RendererClass, C.struct_FT_Renderer_Class_).to_c;
    pub const from_c = c_non_opaque_conversions(RendererClass, C.struct_FT_Renderer_Class_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(RendererClass, C.struct_FT_Renderer_Class_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(RendererClass, C.struct_FT_Renderer_Class_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(RendererClass, C.struct_FT_Renderer_Class_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(RendererClass, C.struct_FT_Renderer_Class_).from_c_ptr_const;
};

pub const SfntName = extern struct {
    platform_id: UIntShort,
    encoding_id: UIntShort,
    language_id: UIntShort,
    name_id: UIntShort,
    string: ?[*]Byte,
    string_len: Uint,

    pub const to_c = c_non_opaque_conversions(SfntName, C.struct_FT_SfntName_).to_c;
    pub const from_c = c_non_opaque_conversions(SfntName, C.struct_FT_SfntName_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(SfntName, C.struct_FT_SfntName_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(SfntName, C.struct_FT_SfntName_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(SfntName, C.struct_FT_SfntName_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(SfntName, C.struct_FT_SfntName_).from_c_ptr_const;
};

pub const SfntLangTag = extern struct {
    string: ?[*]Byte,
    string_len: Uint,

    pub const to_c = c_non_opaque_conversions(SfntLangTag, C.struct_FT_SfntLangTag_).to_c;
    pub const from_c = c_non_opaque_conversions(SfntLangTag, C.struct_FT_SfntLangTag_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(SfntLangTag, C.struct_FT_SfntLangTag_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(SfntLangTag, C.struct_FT_SfntLangTag_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(SfntLangTag, C.struct_FT_SfntLangTag_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(SfntLangTag, C.struct_FT_SfntLangTag_).from_c_ptr_const;
};

pub const Stroker = opaque {
    pub const to_c = c_opaque_conversions(Stroker, C.struct_FT_StrokerRec_).to_c_ptr;
    pub const from_c = c_opaque_conversions(Stroker, C.struct_FT_StrokerRec_).from_c_ptr;
    pub const to_c_ptr = c_opaque_conversions(Stroker, C.struct_FT_StrokerRec_).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Stroker, C.struct_FT_StrokerRec_).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Stroker, C.struct_FT_StrokerRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Stroker, C.struct_FT_StrokerRec_).from_c_ptr_const;

    pub fn set(self: *Stroker, radius: IntFixed, line_cap: StrokerLineCap, line_join: StrokerLineJoin, miter_limit: IntFixed) void {
        C.FT_Stroker_Set(@ptrCast(@alignCast(self)), radius, line_cap.to_c(), line_join.to_c(), miter_limit);
    }

    pub fn rewind(self: *Stroker) void {
        C.FT_Stroker_Rewind(@ptrCast(@alignCast(self)));
    }

    pub fn parse_outline(self: *Stroker, outline: *Outline, opened: bool) ErrorZig!void {
        return check_err(C.FT_Stroker_ParseOutline(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(outline)), @intFromBool(opened)));
    }

    pub fn begin_subpath(self: *Stroker, to: *Vector, open: bool) ErrorZig!void {
        return check_err(C.FT_Stroker_BeginSubPath(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(to)), @intFromBool(open)));
    }

    pub fn end_subpath(self: *Stroker) ErrorZig!void {
        return check_err(C.FT_Stroker_EndSubPath(@ptrCast(@alignCast(self))));
    }

    pub fn line_to(self: *Stroker, to: *Vector) ErrorZig!void {
        return check_err(C.FT_Stroker_LineTo(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(to))));
    }

    pub fn conic_to(self: *Stroker, control: *Vector, to: *Vector) ErrorZig!void {
        return check_err(C.FT_Stroker_ConicTo(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(control)), @ptrCast(@alignCast(to))));
    }

    pub fn cubic_to(self: *Stroker, control_1: *Vector, control_2: *Vector, to: *Vector) ErrorZig!void {
        return check_err(C.FT_Stroker_CubicTo(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(control_1)), @ptrCast(@alignCast(control_2)), @ptrCast(@alignCast(to))));
    }

    pub fn get_border_counts(self: *Stroker, border: StrokerBorder, anum_points: ?*Uint, anum_contours: ?*Uint) ErrorZig!void {
        return check_err(C.FT_Stroker_GetBorderCounts(@ptrCast(@alignCast(self)), border.to_c(), @ptrCast(@alignCast(anum_points)), @ptrCast(@alignCast(anum_contours))));
    }

    pub fn export_border(self: *Stroker, border: StrokerBorder, outline: *Outline) void {
        C.FT_Stroker_ExportBorder(@ptrCast(@alignCast(self)), border.to_c(), @ptrCast(@alignCast(outline)));
    }

    pub fn get_counts(self: *Stroker, anum_points: ?*Uint, anum_contours: ?*Uint) ErrorZig!void {
        return check_err(C.FT_Stroker_GetCounts(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(anum_points)), @ptrCast(@alignCast(anum_contours))));
    }

    pub fn export_outline(self: *Stroker, outline: *Outline) void {
        C.FT_Stroker_Export(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(outline)));
    }

    pub fn done(self: *Stroker) void {
        C.FT_Stroker_Done(@ptrCast(@alignCast(self)));
    }
};

pub const TtHeader = extern struct {
    table_version: IntFixed,
    font_revision: IntFixed,
    check_sum_adjust: IntLong,
    magic_number: IntLong,
    flags: UIntShort,
    units_per_em: UIntShort,
    created: [2]UintLong,
    modified: [2]UintLong,
    x_min: IntShort,
    y_min: IntShort,
    x_max: IntShort,
    y_max: IntShort,
    mac_style: UIntShort,
    lowest_rec_ppem: UIntShort,
    font_direction: IntShort,
    index_to_loc_format: IntShort,
    glyph_data_format: IntShort,
    pub const to_c = c_non_opaque_conversions(TtHeader, C.struct_TT_Header_).to_c;
    pub const from_c = c_non_opaque_conversions(TtHeader, C.struct_TT_Header_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(TtHeader, C.struct_TT_Header_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TtHeader, C.struct_TT_Header_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(TtHeader, C.struct_TT_Header_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(TtHeader, C.struct_TT_Header_).from_c_ptr_const;
};

pub const TtHoriHeader = extern struct {
    version: IntFixed,
    ascender: IntShort,
    descender: IntShort,
    line_gap: IntShort,
    advance_width_max: UIntShort,
    min_left_side_bearing: IntShort,
    min_right_side_bearing: IntShort,
    x_max_extent: IntShort,
    caret_slope_rise: IntShort,
    caret_slope_run: IntShort,
    caret_offset: IntShort,
    reserved: [4]IntShort,
    metric_data_format: IntShort,
    number_of_h_metrics: UIntShort,
    long_metrics: ?*anyopaque,
    short_metrics: ?*anyopaque,

    pub const to_c = c_non_opaque_conversions(TtHoriHeader, C.struct_TT_HoriHeader_).to_c;
    pub const from_c = c_non_opaque_conversions(TtHoriHeader, C.struct_TT_HoriHeader_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(TtHoriHeader, C.struct_TT_HoriHeader_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TtHoriHeader, C.struct_TT_HoriHeader_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(TtHoriHeader, C.struct_TT_HoriHeader_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(TtHoriHeader, C.struct_TT_HoriHeader_).from_c_ptr_const;
};

pub const TtVertHeader = extern struct {
    version: IntFixed,
    ascender: IntShort,
    descender: IntShort,
    line_gap: IntShort,
    advance_height_max: UIntShort,
    min_top_side_bearing: IntShort,
    min_bottom_side_bearing: IntShort,
    y_max_extent: IntShort,
    caret_slope_rise: IntShort,
    caret_slope_run: IntShort,
    caret_offset: IntShort,
    reserved: [4]IntShort,
    metric_data_format: IntShort,
    number_of_v_metrics: UIntShort,
    long_metrics: ?*anyopaque,
    short_metrics: ?*anyopaque,

    pub const to_c = c_non_opaque_conversions(TtVertHeader, C.struct_TT_VertHeader_).to_c;
    pub const from_c = c_non_opaque_conversions(TtVertHeader, C.struct_TT_VertHeader_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(TtVertHeader, C.struct_TT_VertHeader_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TtVertHeader, C.struct_TT_VertHeader_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(TtVertHeader, C.struct_TT_VertHeader_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(TtVertHeader, C.struct_TT_VertHeader_).from_c_ptr_const;
};

pub const TtOs2 = extern struct {
    version: UIntShort,
    x_avg_char_width: IntShort,
    us_weight_class: UIntShort,
    us_width_class: UIntShort,
    fs_type: FSTypeFlags,
    y_subscript_x_size: IntShort,
    y_subscript_y_size: IntShort,
    y_subscript_x_offset: IntShort,
    y_subscript_y_offset: IntShort,
    y_superscript_x_size: IntShort,
    y_superscript_y_size: IntShort,
    y_superscript_x_offset: IntShort,
    y_superscript_y_offset: IntShort,
    y_strikeout_size: IntShort,
    y_strikeout_position: IntShort,
    s_family_class: IntShort,
    panose: [10]Byte,
    ul_unicode_range1: UintLong,
    ul_unicode_range2: UintLong,
    ul_unicode_range3: UintLong,
    ul_unicode_range4: UintLong,
    ach_vend_id: [4]Int8,
    fs_selection: UIntShort,
    us_first_char_index: UIntShort,
    us_last_char_index: UIntShort,
    s_typo_ascender: IntShort,
    s_typo_descender: IntShort,
    s_typo_line_gap: IntShort,
    us_win_ascent: UIntShort,
    us_win_descent: UIntShort,
    ul_code_page_range1: UintLong,
    ul_code_page_range2: UintLong,
    sx_height: IntShort,
    s_cap_height: IntShort,
    us_default_char: UIntShort,
    us_break_char: UIntShort,
    us_max_context: UIntShort,
    us_lower_optical_point_size: UIntShort,
    us_upper_optical_point_size: UIntShort,
    pub const to_c = c_non_opaque_conversions(TtOs2, C.struct_TT_OS2_).to_c;
    pub const from_c = c_non_opaque_conversions(TtOs2, C.struct_TT_OS2_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(TtOs2, C.struct_TT_OS2_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TtOs2, C.struct_TT_OS2_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(TtOs2, C.struct_TT_OS2_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(TtOs2, C.struct_TT_OS2_).from_c_ptr_const;
};

pub const TtPostscript = extern struct {
    format_type: IntFixed,
    italic_angle: IntFixed,
    underline_position: IntShort,
    underline_thickness: IntShort,
    is_fixed_pitch: UintLong,
    min_mem_type42: UintLong,
    max_mem_type42: UintLong,
    min_mem_type1: UintLong,
    max_mem_type1: UintLong,
    pub const to_c = c_non_opaque_conversions(TtPostscript, C.struct_TT_Postscript_).to_c;
    pub const from_c = c_non_opaque_conversions(TtPostscript, C.struct_TT_Postscript_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(TtPostscript, C.struct_TT_Postscript_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TtPostscript, C.struct_TT_Postscript_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(TtPostscript, C.struct_TT_Postscript_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(TtPostscript, C.struct_TT_Postscript_).from_c_ptr_const;
};

pub const TtPclt = extern struct {
    version: IntFixed,
    font_number: UintLong,
    pitch: UIntShort,
    x_height: UIntShort,
    style: UIntShort,
    type_family: UIntShort,
    cap_height: UIntShort,
    symbol_set: UIntShort,
    type_face: [16]Int8,
    character_complement: [8]Int8,
    file_name: [6]Int8,
    stroke_weight: Int8,
    width_type: Int8,
    serif_style: Byte,
    reserved: Byte,
    pub const to_c = c_non_opaque_conversions(TtPclt, C.struct_TT_PCLT_).to_c;
    pub const from_c = c_non_opaque_conversions(TtPclt, C.struct_TT_PCLT_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(TtPclt, C.struct_TT_PCLT_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TtPclt, C.struct_TT_PCLT_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(TtPclt, C.struct_TT_PCLT_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(TtPclt, C.struct_TT_PCLT_).from_c_ptr_const;
};

pub const TtMaxProfile = extern struct {
    version: IntFixed,
    num_glyphs: UIntShort,
    max_points: UIntShort,
    max_contours: UIntShort,
    max_composite_points: UIntShort,
    max_composite_contours: UIntShort,
    max_zones: UIntShort,
    max_twilight_points: UIntShort,
    max_storage: UIntShort,
    max_function_defs: UIntShort,
    max_instruction_defs: UIntShort,
    max_stack_elements: UIntShort,
    max_size_of_instructions: UIntShort,
    max_component_elements: UIntShort,
    max_component_depth: UIntShort,
    pub const to_c = c_non_opaque_conversions(TtMaxProfile, C.struct_TT_MaxProfile_).to_c;
    pub const from_c = c_non_opaque_conversions(TtMaxProfile, C.struct_TT_MaxProfile_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(TtMaxProfile, C.struct_TT_MaxProfile_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(TtMaxProfile, C.struct_TT_MaxProfile_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(TtMaxProfile, C.struct_TT_MaxProfile_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(TtMaxProfile, C.struct_TT_MaxProfile_).from_c_ptr_const;
};

pub const WinFNTHeader = extern struct {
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
    charset: WinFNTID,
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
    a_space: UIntShort,
    b_space: UIntShort,
    c_space: UIntShort,
    color_table_offset: UIntShort,
    reserved1: [4]UintLong,
    pub const to_c = c_non_opaque_conversions(WinFNTHeader, C.struct_FT_WinFNT_HeaderRec_).to_c;
    pub const from_c = c_non_opaque_conversions(WinFNTHeader, C.struct_FT_WinFNT_HeaderRec_).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(WinFNTHeader, C.struct_FT_WinFNT_HeaderRec_).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(WinFNTHeader, C.struct_FT_WinFNT_HeaderRec_).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(WinFNTHeader, C.struct_FT_WinFNT_HeaderRec_).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(WinFNTHeader, C.struct_FT_WinFNT_HeaderRec_).from_c_ptr_const;
};

// -----------------------------------------------------------------------------
// Type aliases and callbacks
// -----------------------------------------------------------------------------

pub const AllocFunc = ?*const fn (memory: *Memory, size: c_long) callconv(.c) ?*anyopaque;
pub const FreeFunc = ?*const fn (memory: *Memory, block: ?*anyopaque) callconv(.c) void;
pub const ReallocFunc = ?*const fn (memory: *Memory, cur_size: c_long, new_size: c_long, block: ?*anyopaque) callconv(.c) ?*anyopaque;
pub const StreamIoFunc = ?*const fn (stream: *Stream, offset: c_ulong, buffer: ?[*]u8, count: c_ulong) callconv(.c) c_ulong;
pub const StreamCloseFunc = ?*const fn (stream: *Stream) callconv(.c) void;
pub const OutlineMoveToFunc = ?*const fn (to: *const Vector, user: ?*anyopaque) callconv(.c) c_int;
pub const OutlineLineToFunc = ?*const fn (to: *const Vector, user: ?*anyopaque) callconv(.c) c_int;
pub const OutlineConicToFunc = ?*const fn (control: *const Vector, to: *const Vector, user: ?*anyopaque) callconv(.c) c_int;
pub const OutlineCubicToFunc = ?*const fn (control1: *const Vector, control2: *const Vector, to: *const Vector, user: ?*anyopaque) callconv(.c) c_int;
pub const SpanFunc = ?*const fn (y: c_int, count: c_int, spans: *const Span, user: ?*anyopaque) callconv(.c) void;
pub const RasterBitTestFunc = ?*const fn (y: c_int, x: c_int, user: ?*anyopaque) callconv(.c) c_int;
pub const RasterBitSetFunc = ?*const fn (y: c_int, x: c_int, user: ?*anyopaque) callconv(.c) void;
pub const RasterNewFunc = ?*const fn (memory: ?*anyopaque, raster: ?*?*Raster) callconv(.c) c_int;
pub const RasterDoneFunc = ?*const fn (raster: ?*Raster) callconv(.c) void;
pub const RasterResetFunc = ?*const fn (raster: ?*Raster, pool_base: ?[*]u8, pool_size: c_ulong) callconv(.c) void;
pub const RasterSetModeFunc = ?*const fn (raster: ?*Raster, mode: c_ulong, args: ?*anyopaque) callconv(.c) c_int;
pub const RasterRenderFunc = ?*const fn (raster: ?*Raster, params: *const RasterParams) callconv(.c) c_int;
pub const GenericFinalizer = ?*const fn (object: ?*anyopaque) callconv(.c) void;
pub const GlyphInitFunc = ?*const fn (glyph: *Glyph, slot: *GlyphSlot) callconv(.c) ErrorInt;
pub const GlyphDoneFunc = ?*const fn (glyph: *Glyph) callconv(.c) void;
pub const GlyphCopyFunc = ?*const fn (source: *Glyph, target: *Glyph) callconv(.c) ErrorInt;
pub const GlyphTransformFunc = ?*const fn (glyph: *Glyph, matrix: *const Matrix, delta: *const Vector) callconv(.c) void;
pub const GlyphGetBBoxFunc = ?*const fn (glyph: *Glyph, abbox: *BBox) callconv(.c) void;
pub const GlyphPrepareFunc = ?*const fn (glyph: *Glyph, slot: *GlyphSlot) callconv(.c) ErrorInt;
pub const FaceRequester = ?*const fn (face_id: FaceID, library: ?*Library, req_data: OpqPointer, aface: *?*Face) callconv(.c) ErrorInt;
pub const ListIterator = ?*const fn (node: ?*ListNode, user: ?*anyopaque) callconv(.c) ErrorInt;
pub const ListDestructor = ?*const fn (memory: *Memory, data: ?*anyopaque, user: ?*anyopaque) callconv(.c) void;
pub const ModuleConstructor = ?*const fn (module: ?*Module) callconv(.c) ErrorInt;
pub const ModuleDestructor = ?*const fn (module: ?*Module) callconv(.c) void;
pub const ModuleRequester = ?*const fn (module: ?*Module, name: ?[*:0]const u8) callconv(.c) ModuleInterface;
pub const DebugHookFunc = ?*const fn (arg: ?*anyopaque) callconv(.c) ErrorInt;
pub const RendererRenderFunc = ?*const fn (renderer: ?*Renderer, slot: *GlyphSlot, mode: RenderMode, origin: *const Vector) callconv(.c) ErrorInt;
pub const RendererTransformFunc = ?*const fn (renderer: ?*Renderer, slot: *GlyphSlot, matrix: *const Matrix, delta: *const Vector) callconv(.c) ErrorInt;
pub const RendererGetCBoxFunc = ?*const fn (renderer: ?*Renderer, slot: *GlyphSlot, cbox: *BBox) callconv(.c) void;
pub const RendererSetModeFunc = ?*const fn (renderer: ?*Renderer, mode_tag: UintLong, mode_ptr: OpqPointer) callconv(.c) ErrorInt;
// -----------------------------------------------------------------------------
// Helpers and numeric constants
// -----------------------------------------------------------------------------
pub const Load = struct {
    pub inline fn target(mode: RenderMode) LoadFlags {
        return LoadFlags{ .raw = @as(c_int, @intCast(mode.to_c() & 15)) << 16 };
    }

    pub inline fn target_mode(flags: LoadFlags) RenderMode {
        return @fromBackingInt(@intCast((@as(c_uint, @bitCast(flags.raw)) >> 16) & 15));
    }
};

pub const Limits = struct {
    pub const RENDER_POOL_SIZE: c_long = 16384;
    pub const MAX_MODULES: c_int = 32;
    pub const INT64_ZERO: c_int = 0;
    pub const CHAR_BIT: comptime_int = @bitSizeOf(u8);
    pub const USHORT_MAX: c_ushort = std.math.maxInt(c_ushort);
    pub const INT_MAX: c_int = std.math.maxInt(c_int);
    pub const INT_MIN: c_int = std.math.minInt(c_int);
    pub const UINT_MAX: c_uint = std.math.maxInt(c_uint);
    pub const LONG_MIN: c_long = std.math.minInt(c_long);
    pub const LONG_MAX: c_long = std.math.maxInt(c_long);
    pub const ULONG_MAX: c_ulong = std.math.maxInt(c_ulong);
    pub const LLONG_MAX: c_longlong = std.math.maxInt(c_longlong);
    pub const LLONG_MIN: c_longlong = std.math.minInt(c_longlong);
    pub const ULLONG_MAX: c_ulonglong = std.math.maxInt(c_ulonglong);
    pub const SIZEOF_INT: comptime_int = @sizeOf(c_int);
    pub const SIZEOF_LONG: comptime_int = @sizeOf(c_long);
    pub const SIZEOF_LONG_LONG: comptime_int = @sizeOf(c_longlong);
    pub const OUTLINE_CONTOURS_MAX: c_ushort = std.math.maxInt(c_ushort);
    pub const OUTLINE_POINTS_MAX: c_ushort = std.math.maxInt(c_ushort);
};

// -----------------------------------------------------------------------------
// Free functions
// -----------------------------------------------------------------------------
pub const Fixed = struct {
    pub fn mul_div(a: IntLong, b: IntLong, c: IntLong) IntLong {
        return C.FT_MulDiv(a, b, c);
    }

    pub fn mul_fix(a: IntLong, b: IntLong) IntLong {
        return C.FT_MulFix(a, b);
    }

    pub fn div_fix(a: IntLong, b: IntLong) IntLong {
        return C.FT_DivFix(a, b);
    }

    pub fn round(a: IntFixed) IntFixed {
        return C.FT_RoundFix(a);
    }

    pub fn ceil(a: IntFixed) IntFixed {
        return C.FT_CeilFix(a);
    }

    pub fn floor(a: IntFixed) IntFixed {
        return C.FT_FloorFix(a);
    }
};

pub const Trigonometry = struct {
    pub fn sin(angle: Angle) IntFixed {
        return C.FT_Sin(angle);
    }

    pub fn cos(angle: Angle) IntFixed {
        return C.FT_Cos(angle);
    }

    pub fn tan(angle: Angle) IntFixed {
        return C.FT_Tan(angle);
    }

    pub fn atan2(x: IntFixed, y: IntFixed) Angle {
        return C.FT_Atan2(x, y);
    }

    pub fn angle_diff(angle_1: Angle, angle_2: Angle) Angle {
        return C.FT_Angle_Diff(angle_1, angle_2);
    }
};

test "FreeType -> enum fields are valid" {
    const enum_types = .{ PixelMode, GlyphFormat, Encoding, SizeRequestType, RenderMode, KerningMode, GlyphBBoxMode, LcdFilter, TrueTypeEngineType, Orientation, StrokerLineJoin, StrokerLineCap, StrokerBorder, SfntTag, PropertyType, PaintFormat, PaintExtend, CompositeMode, ColorRootTransform, CurveTag, Hinting, CffHinting, TTInterpreterVersion, AutohinterScript, WinFNTID, DebugHook, ParamTag, Error };
    inline for (enum_types) |E| {
        inline for (@typeInfo(E).@"enum".field_names) |field_name| {
            _ = @backingInt(@field(E, field_name));
        }
    }
}

test "FreeType -> flag values" {
    try std.testing.expectEqual(@as(c_int, 0), @backingInt(LoadFlags.ENUM.DEFAULT));
    try std.testing.expectEqual(@as(c_int, 0), @backingInt(LoadFlags.ENUM.TARGET_NORMAL));
    try std.testing.expectEqual(@as(c_int, 0x10000), @backingInt(LoadFlags.ENUM.TARGET_LIGHT));
    try std.testing.expectEqual(@as(c_int, 0x20000), @backingInt(LoadFlags.ENUM.TARGET_MONO));
    try std.testing.expectEqual(@as(c_int, 0x30000), @backingInt(LoadFlags.ENUM.TARGET_LCD));
    try std.testing.expectEqual(@as(c_int, 0x40000), @backingInt(LoadFlags.ENUM.TARGET_LCD_V));
    try std.testing.expectEqual(@as(c_int, 0x10000), Load.target(.LIGHT).raw);
    try std.testing.expectEqual(RenderMode.LIGHT, Load.target_mode(Load.target(.LIGHT)));
}

test "FreeType -> color layout" {
    const c_color: C.struct_FT_Color_ = .{ .blue = 1, .green = 2, .red = 3, .alpha = 4 };
    const color = ColorUtils.from_c(c_color);
    try std.testing.expectEqual(@as(Byte, 1), color.get(.B));
    try std.testing.expectEqual(@as(Byte, 2), color.get(.G));
    try std.testing.expectEqual(@as(Byte, 3), color.get(.R));
    try std.testing.expectEqual(@as(Byte, 4), color.get(.A));

    const round_trip = ColorUtils.to_c(color);
    try std.testing.expectEqual(c_color.blue, round_trip.blue);
    try std.testing.expectEqual(c_color.green, round_trip.green);
    try std.testing.expectEqual(c_color.red, round_trip.red);
    try std.testing.expectEqual(c_color.alpha, round_trip.alpha);
}

test "FreeType -> sanity check" {
    var library: ?*Library = null;
    try Library.init(&library);
    const lib = library orelse return error.TestUnexpectedResult;
    defer lib.done() catch {};

    var major: Int = 0;
    var minor: Int = 0;
    var patch: Int = 0;
    lib.version(&major, &minor, &patch);
    try std.testing.expect(major == 2);
}
