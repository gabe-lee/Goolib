//! Zig bindings for the HarfBuzz public interface.
//! ### License: Zlib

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

const assertion = Assert.assert_with_reason;
const assert_with_reason = Assert.assert_with_reason;
const assert_with_reason_debug_only = Assert.assert_with_reason_debug_only;
const assert_unreachable = Assert.assert_unreachable;
const assert_unreachable_err = Assert.assert_unreachable_err;
const num_cast = Cast.num_cast;
const DEBUG_VAL = Utils.DebugPrint.debug_val;
const SimpleFlags = Root.Flags.SimpleFlags;

pub const C = @import("harfbuzz_c");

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

/// C ABI representation of `hb_bool_t`. Public APIs use Zig `bool` instead.
pub const CBool = Common.BoolInt(c_int);

pub const Codepoint = u32;

pub const Position = i32;

pub const Mask = u32;

pub const Tag = extern struct {
    val: u32,

    pub const to_c = c_non_opaque_conversions(Tag, C.hb_tag_t).to_c;
    pub const from_c = c_non_opaque_conversions(Tag, C.hb_tag_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Tag, C.hb_tag_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Tag, C.hb_tag_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Tag, C.hb_tag_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Tag, C.hb_tag_t).from_c_ptr_const;

    pub fn new(val: u32) Tag {
        return Tag{ .val = val };
    }

    pub fn from_string(str: []const u8) Tag {
        return Tag.from_c(C.hb_tag_from_string(str.ptr, @intCast(str.len)));
    }

    pub fn to_string(tag: Tag, buf: *[4]u8) void {
        C.hb_tag_to_string(tag.to_c(), buf);
    }
};

/// `hb_color_t` is a packed 32-bit BGRA value with blue in the most
/// significant byte, so it maps directly onto Root.Color's packed channels.
pub const Color = Root.Color.ColorAdvanced(
    Root.Color.Channel_BGRA,
    .packed_bits(.{
        .storage_info = .{ .total_storage_type = u32 },
        .channel_bit_sizes = .{ .B = 8, .G = 8, .R = 8, .A = 8 },
    }),
    .ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER,
    .{},
);

pub const ColorUtils = struct {
    pub const to_c = c_non_opaque_conversions(Color, C.hb_color_t).to_c;
    pub const from_c = c_non_opaque_conversions(Color, C.hb_color_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Color, C.hb_color_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Color, C.hb_color_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Color, C.hb_color_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Color, C.hb_color_t).from_c_ptr_const;

    /// Constructs a color using HarfBuzz's `HB_COLOR(b, g, r, a)` argument order.
    pub fn new(blue: u8, green: u8, red: u8, alpha: u8) Color {
        var out = Color{};
        out.set(.B, blue);
        out.set(.G, green);
        out.set(.R, red);
        out.set(.A, alpha);
        return out;
    }

    pub fn get_alpha(color: Color) u8 {
        return color.get(.A);
    }
    pub fn get_red(color: Color) u8 {
        return color.get(.R);
    }
    pub fn get_green(color: Color) u8 {
        return color.get(.G);
    }
    pub fn get_blue(color: Color) u8 {
        return color.get(.B);
    }
};

pub const OtNameId = extern struct {
    val: c_uint,

    pub const to_c = c_non_opaque_conversions(OtNameId, C.hb_ot_name_id_t).to_c;
    pub const from_c = c_non_opaque_conversions(OtNameId, C.hb_ot_name_id_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(OtNameId, C.hb_ot_name_id_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(OtNameId, C.hb_ot_name_id_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(OtNameId, C.hb_ot_name_id_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(OtNameId, C.hb_ot_name_id_t).from_c_ptr_const;

    pub fn new(val: c_uint) OtNameId {
        return OtNameId{ .val = val };
    }

    pub fn from_predefined(id: OtNameIdPredefined) OtNameId {
        return OtNameId.new(@backingInt(id));
    }
};

// -----------------------------------------------------------------------------
// Enums and flags
// -----------------------------------------------------------------------------

pub const Direction = enum(c_uint) {
    INVALID = 0,
    LTR = 4,
    RTL = 5,
    TTB = 6,
    BTT = 7,
    _,

    pub fn from_string(str: []const u8) Direction {
        return Direction.from_c(C.hb_direction_from_string(str.ptr, @intCast(str.len)));
    }

    pub fn to_string(direction: Direction) ?[*:0]const u8 {
        return @ptrCast(C.hb_direction_to_string(direction.to_c()));
    }

    pub const to_c = c_enum_conversions(Direction, C.hb_direction_t).to_c;
    pub const from_c = c_enum_conversions(Direction, C.hb_direction_t).from_c;
};

pub const Script = enum(c_uint) {
    COMMON = 1517910393,
    INHERITED = 1516858984,
    UNKNOWN = 1517976186,
    ARABIC = 1098015074,
    ARMENIAN = 1098018158,
    BENGALI = 1113943655,
    CYRILLIC = 1132032620,
    DEVANAGARI = 1147500129,
    GEORGIAN = 1197830002,
    GREEK = 1198679403,
    GUJARATI = 1198877298,
    GURMUKHI = 1198879349,
    HANGUL = 1214344807,
    HAN = 1214344809,
    HEBREW = 1214603890,
    HIRAGANA = 1214870113,
    KANNADA = 1265525857,
    KATAKANA = 1264676449,
    LAO = 1281453935,
    LATIN = 1281455214,
    MALAYALAM = 1298954605,
    ORIYA = 1332902241,
    TAMIL = 1415671148,
    TELUGU = 1415933045,
    THAI = 1416126825,
    TIBETAN = 1416192628,
    BOPOMOFO = 1114599535,
    BRAILLE = 1114792297,
    CANADIAN_SYLLABICS = 1130458739,
    CHEROKEE = 1130915186,
    ETHIOPIC = 1165256809,
    KHMER = 1265134962,
    MONGOLIAN = 1299148391,
    MYANMAR = 1299803506,
    OGHAM = 1332175213,
    RUNIC = 1383427698,
    SINHALA = 1399418472,
    SYRIAC = 1400468067,
    THAANA = 1416126817,
    YI = 1500080489,
    DESERET = 1148416628,
    GOTHIC = 1198486632,
    OLD_ITALIC = 1232363884,
    BUHID = 1114990692,
    HANUNOO = 1214344815,
    TAGALOG = 1416064103,
    TAGBANWA = 1415669602,
    CYPRIOT = 1131442804,
    LIMBU = 1281977698,
    LINEAR_B = 1281977954,
    OSMANYA = 1332964705,
    SHAVIAN = 1399349623,
    TAI_LE = 1415670885,
    UGARITIC = 1432838514,
    BUGINESE = 1114990441,
    COPTIC = 1131376756,
    GLAGOLITIC = 1198285159,
    KHAROSHTHI = 1265131890,
    NEW_TAI_LUE = 1415670901,
    OLD_PERSIAN = 1483761007,
    SYLOTI_NAGRI = 1400466543,
    TIFINAGH = 1415999079,
    BALINESE = 1113681001,
    CUNEIFORM = 1483961720,
    NKO = 1315663727,
    PHAGS_PA = 1349017959,
    PHOENICIAN = 1349021304,
    CARIAN = 1130459753,
    CHAM = 1130914157,
    KAYAH_LI = 1264675945,
    LEPCHA = 1281716323,
    LYCIAN = 1283023721,
    LYDIAN = 1283023977,
    OL_CHIKI = 1332503403,
    REJANG = 1382706791,
    SAURASHTRA = 1398895986,
    SUNDANESE = 1400204900,
    VAI = 1449224553,
    AVESTAN = 1098281844,
    BAMUM = 1113681269,
    EGYPTIAN_HIEROGLYPHS = 1164409200,
    IMPERIAL_ARAMAIC = 1098018153,
    INSCRIPTIONAL_PAHLAVI = 1349020777,
    INSCRIPTIONAL_PARTHIAN = 1349678185,
    JAVANESE = 1247901281,
    KAITHI = 1265920105,
    LISU = 1281979253,
    MEETEI_MAYEK = 1299473769,
    OLD_SOUTH_ARABIAN = 1398895202,
    OLD_TURKIC = 1332898664,
    SAMARITAN = 1398893938,
    TAI_THAM = 1281453665,
    TAI_VIET = 1415673460,
    BATAK = 1113683051,
    BRAHMI = 1114792296,
    MANDAIC = 1298230884,
    CHAKMA = 1130457965,
    MEROITIC_CURSIVE = 1298494051,
    MEROITIC_HIEROGLYPHS = 1298494063,
    MIAO = 1349284452,
    SHARADA = 1399353956,
    SORA_SOMPENG = 1399812705,
    TAKRI = 1415670642,
    BASSA_VAH = 1113682803,
    CAUCASIAN_ALBANIAN = 1097295970,
    DUPLOYAN = 1148547180,
    ELBASAN = 1164730977,
    GRANTHA = 1198678382,
    KHOJKI = 1265135466,
    KHUDAWADI = 1399418468,
    LINEAR_A = 1281977953,
    MAHAJANI = 1298229354,
    MANICHAEAN = 1298230889,
    MENDE_KIKAKUI = 1298493028,
    MODI = 1299145833,
    MRO = 1299345263,
    NABATAEAN = 1315070324,
    OLD_NORTH_ARABIAN = 1315009122,
    OLD_PERMIC = 1348825709,
    PAHAWH_HMONG = 1215131239,
    PALMYRENE = 1348562029,
    PAU_CIN_HAU = 1348564323,
    PSALTER_PAHLAVI = 1349020784,
    SIDDHAM = 1399415908,
    TIRHUTA = 1416196712,
    WARANG_CITI = 1466004065,
    AHOM = 1097363309,
    ANATOLIAN_HIEROGLYPHS = 1215067511,
    HATRAN = 1214346354,
    MULTANI = 1299541108,
    OLD_HUNGARIAN = 1215655527,
    SIGNWRITING = 1399287415,
    ADLAM = 1097100397,
    BHAIKSUKI = 1114139507,
    MARCHEN = 1298231907,
    OSAGE = 1332963173,
    TANGUT = 1415671399,
    NEWA = 1315272545,
    MASARAM_GONDI = 1198485101,
    NUSHU = 1316186229,
    SOYOMBO = 1399814511,
    ZANABAZAR_SQUARE = 1516334690,
    DOGRA = 1148151666,
    GUNJALA_GONDI = 1198485095,
    HANIFI_ROHINGYA = 1383032935,
    MAKASAR = 1298230113,
    MEDEFAIDRIN = 1298490470,
    OLD_SOGDIAN = 1399809903,
    SOGDIAN = 1399809892,
    ELYMAIC = 1164736877,
    NANDINAGARI = 1315008100,
    NYIAKENG_PUACHUE_HMONG = 1215131248,
    WANCHO = 1466132591,
    CHORASMIAN = 1130918515,
    DIVES_AKURU = 1147756907,
    KHITAN_SMALL_SCRIPT = 1265202291,
    YEZIDI = 1499822697,
    CYPRO_MINOAN = 1131441518,
    OLD_UYGHUR = 1333094258,
    TANGSA = 1416524641,
    TOTO = 1416590447,
    VITHKUQI = 1449751656,
    MATH = 1517122664,
    KAWI = 1264678761,
    NAG_MUNDARI = 1315006317,
    GARAY = 1197568609,
    GURUNG_KHEMA = 1198877544,
    KIRAT_RAI = 1265787241,
    OL_ONAL = 1332633967,
    SUNUWAR = 1400204917,
    TODHRI = 1416586354,
    TULU_TIGALARI = 1416983655,
    BERIA_ERFE = 1113944678,
    SIDETIC = 1399415924,
    TAI_YO = 1415674223,
    TOLONG_SIKI = 1416588403,
    INVALID = 0,
    _,
    pub const CANADIAN_ABORIGINAL = Script.CANADIAN_SYLLABICS;

    pub fn from_iso15924_tag(tag: Tag) Script {
        return Script.from_c(C.hb_script_from_iso15924_tag(tag.to_c()));
    }

    pub fn from_string(str: []const u8) Script {
        return Script.from_c(C.hb_script_from_string(str.ptr, @intCast(str.len)));
    }

    pub fn to_iso15924_tag(script: Script) Tag {
        return Tag.from_c(C.hb_script_to_iso15924_tag(script.to_c()));
    }

    pub fn get_horizontal_direction(script: Script) Direction {
        return Direction.from_c(C.hb_script_get_horizontal_direction(script.to_c()));
    }

    pub fn to_ot_tags(script: Script, script_tag_1: ?*Tag, script_tag_2: ?*Tag) void {
        C.hb_ot_tags_from_script(script.to_c(), @ptrCast(script_tag_1), @ptrCast(script_tag_2));
    }

    pub fn to_ot_tags_and_language(script: Script, language: ?*const Language, script_count: ?*c_uint, script_tags: ?*Tag, language_count: ?*c_uint, language_tags: ?*Tag) void {
        C.hb_ot_tags_from_script_and_language(script.to_c(), @ptrCast(@alignCast(language)), @ptrCast(script_count), @ptrCast(script_tags), @ptrCast(language_count), @ptrCast(language_tags));
    }

    pub fn from_ot_tag(tag: Tag) Script {
        return Script.from_c(C.hb_ot_tag_to_script(tag.to_c()));
    }

    pub fn from_ot_tags(script_tag: Tag, language_tag: Tag, script: ?*Script, language: ?*?*const Language) void {
        C.hb_ot_tags_to_script_and_language(script_tag.to_c(), language_tag.to_c(), @ptrCast(script), @ptrCast(language));
    }

    pub const to_c = c_enum_conversions(Script, C.hb_script_t).to_c;
    pub const from_c = c_enum_conversions(Script, C.hb_script_t).from_c;
};

pub const MemoryMode = enum(c_uint) {
    DUPLICATE = 0,
    READONLY = 1,
    WRITABLE = 2,
    READONLY_MAY_MAKE_WRITABLE = 3,
    _,

    pub const to_c = c_enum_conversions(MemoryMode, C.hb_memory_mode_t).to_c;
    pub const from_c = c_enum_conversions(MemoryMode, C.hb_memory_mode_t).from_c;
};

pub const UnicodeGeneralCategory = enum(c_uint) {
    CONTROL = 0,
    FORMAT = 1,
    UNASSIGNED = 2,
    PRIVATE_USE = 3,
    SURROGATE = 4,
    LOWERCASE_LETTER = 5,
    MODIFIER_LETTER = 6,
    OTHER_LETTER = 7,
    TITLECASE_LETTER = 8,
    UPPERCASE_LETTER = 9,
    SPACING_MARK = 10,
    ENCLOSING_MARK = 11,
    NON_SPACING_MARK = 12,
    DECIMAL_NUMBER = 13,
    LETTER_NUMBER = 14,
    OTHER_NUMBER = 15,
    CONNECT_PUNCTUATION = 16,
    DASH_PUNCTUATION = 17,
    CLOSE_PUNCTUATION = 18,
    FINAL_PUNCTUATION = 19,
    INITIAL_PUNCTUATION = 20,
    OTHER_PUNCTUATION = 21,
    OPEN_PUNCTUATION = 22,
    CURRENCY_SYMBOL = 23,
    MODIFIER_SYMBOL = 24,
    MATH_SYMBOL = 25,
    OTHER_SYMBOL = 26,
    LINE_SEPARATOR = 27,
    PARAGRAPH_SEPARATOR = 28,
    SPACE_SEPARATOR = 29,
    _,

    pub const to_c = c_enum_conversions(UnicodeGeneralCategory, C.hb_unicode_general_category_t).to_c;
    pub const from_c = c_enum_conversions(UnicodeGeneralCategory, C.hb_unicode_general_category_t).from_c;
};

pub const UnicodeCombiningClass = enum(c_uint) {
    NOT_REORDERED = 0,
    OVERLAY = 1,
    NUKTA = 7,
    KANA_VOICING = 8,
    VIRAMA = 9,
    CCC10 = 10,
    CCC11 = 11,
    CCC12 = 12,
    CCC13 = 13,
    CCC14 = 14,
    CCC15 = 15,
    CCC16 = 16,
    CCC17 = 17,
    CCC18 = 18,
    CCC19 = 19,
    CCC20 = 20,
    CCC21 = 21,
    CCC22 = 22,
    CCC23 = 23,
    CCC24 = 24,
    CCC25 = 25,
    CCC26 = 26,
    CCC27 = 27,
    CCC28 = 28,
    CCC29 = 29,
    CCC30 = 30,
    CCC31 = 31,
    CCC32 = 32,
    CCC33 = 33,
    CCC34 = 34,
    CCC35 = 35,
    CCC36 = 36,
    CCC84 = 84,
    CCC91 = 91,
    CCC103 = 103,
    CCC107 = 107,
    CCC118 = 118,
    CCC122 = 122,
    CCC129 = 129,
    CCC130 = 130,
    CCC132 = 132,
    ATTACHED_BELOW_LEFT = 200,
    ATTACHED_BELOW = 202,
    ATTACHED_ABOVE = 214,
    ATTACHED_ABOVE_RIGHT = 216,
    BELOW_LEFT = 218,
    BELOW = 220,
    BELOW_RIGHT = 222,
    LEFT = 224,
    RIGHT = 226,
    ABOVE_LEFT = 228,
    ABOVE = 230,
    ABOVE_RIGHT = 232,
    DOUBLE_BELOW = 233,
    DOUBLE_ABOVE = 234,
    IOTA_SUBSCRIPT = 240,
    INVALID = 255,
    _,
    pub const CCC133 = 133;

    pub const to_c = c_enum_conversions(UnicodeCombiningClass, C.hb_unicode_combining_class_t).to_c;
    pub const from_c = c_enum_conversions(UnicodeCombiningClass, C.hb_unicode_combining_class_t).from_c;
};

pub const DrawLineCap = enum(c_uint) {
    BUTT = 0,
    SQUARE = 1,
    _,

    pub const to_c = c_enum_conversions(DrawLineCap, C.hb_draw_line_cap_t).to_c;
    pub const from_c = c_enum_conversions(DrawLineCap, C.hb_draw_line_cap_t).from_c;
};

pub const PaintExtend = enum(c_uint) {
    PAD = 0,
    REPEAT = 1,
    REFLECT = 2,
    _,

    pub const to_c = c_enum_conversions(PaintExtend, C.hb_paint_extend_t).to_c;
    pub const from_c = c_enum_conversions(PaintExtend, C.hb_paint_extend_t).from_c;
};

pub const PaintCompositeMode = enum(c_uint) {
    CLEAR = 0,
    SRC = 1,
    DEST = 2,
    SRC_OVER = 3,
    DEST_OVER = 4,
    SRC_IN = 5,
    DEST_IN = 6,
    SRC_OUT = 7,
    DEST_OUT = 8,
    SRC_ATOP = 9,
    DEST_ATOP = 10,
    XOR = 11,
    PLUS = 12,
    SCREEN = 13,
    OVERLAY = 14,
    DARKEN = 15,
    LIGHTEN = 16,
    COLOR_DODGE = 17,
    COLOR_BURN = 18,
    HARD_LIGHT = 19,
    SOFT_LIGHT = 20,
    DIFFERENCE = 21,
    EXCLUSION = 22,
    MULTIPLY = 23,
    HSL_HUE = 24,
    HSL_SATURATION = 25,
    HSL_COLOR = 26,
    HSL_LUMINOSITY = 27,
    _,

    pub const to_c = c_enum_conversions(PaintCompositeMode, C.hb_paint_composite_mode_t).to_c;
    pub const from_c = c_enum_conversions(PaintCompositeMode, C.hb_paint_composite_mode_t).from_c;
};

pub const BufferContentType = enum(c_uint) {
    INVALID = 0,
    UNICODE = 1,
    GLYPHS = 2,
    _,

    pub const to_c = c_enum_conversions(BufferContentType, C.hb_buffer_content_type_t).to_c;
    pub const from_c = c_enum_conversions(BufferContentType, C.hb_buffer_content_type_t).from_c;
};

pub const BufferClusterLevel = enum(c_uint) {
    MONOTONE_GRAPHEMES = 0,
    MONOTONE_CHARACTERS = 1,
    CHARACTERS = 2,
    GRAPHEMES = 3,
    _,
    pub const DEFAULT = BufferClusterLevel.MONOTONE_GRAPHEMES;

    pub const to_c = c_enum_conversions(BufferClusterLevel, C.hb_buffer_cluster_level_t).to_c;
    pub const from_c = c_enum_conversions(BufferClusterLevel, C.hb_buffer_cluster_level_t).from_c;
};

pub const BufferSerializeFormat = enum(c_uint) {
    TEXT = 1413830740,
    JSON = 1246973774,
    INVALID = 0,
    _,

    pub const to_c = c_enum_conversions(BufferSerializeFormat, C.hb_buffer_serialize_format_t).to_c;
    pub const from_c = c_enum_conversions(BufferSerializeFormat, C.hb_buffer_serialize_format_t).from_c;
};

pub const StyleTag = enum(c_uint) {
    ITALIC = 1769234796,
    OPTICAL_SIZE = 1869640570,
    SLANT_ANGLE = 1936486004,
    SLANT_RATIO = 1399615092,
    WIDTH = 2003072104,
    WEIGHT = 2003265652,
    _,

    pub const to_c = c_enum_conversions(StyleTag, C.hb_style_tag_t).to_c;
    pub const from_c = c_enum_conversions(StyleTag, C.hb_style_tag_t).from_c;
};

pub const OtBitsTag = enum(c_uint) {
    FS_TYPE = 1718842480,
    FS_SELECTION = 1718842220,
    MAC_STYLE = 1835234164,
    IS_FIXED_PITCH = 1719169140,
    UNICODE_RANGE_1 = 1970433585,
    UNICODE_RANGE_2 = 1970433586,
    UNICODE_RANGE_3 = 1970433587,
    UNICODE_RANGE_4 = 1970433588,
    CODE_PAGE_RANGE_1 = 1668313649,
    CODE_PAGE_RANGE_2 = 1668313650,
    _,

    pub const to_c = c_enum_conversions(OtBitsTag, C.hb_ot_bits_tag_t).to_c;
    pub const from_c = c_enum_conversions(OtBitsTag, C.hb_ot_bits_tag_t).from_c;
};

pub const OtNumberTag = enum(c_uint) {
    FONT_X_MIN = 2020436334,
    FONT_Y_MIN = 2037213550,
    FONT_X_MAX = 2020434296,
    FONT_Y_MAX = 2037211512,
    _,

    pub const to_c = c_enum_conversions(OtNumberTag, C.hb_ot_number_tag_t).to_c;
    pub const from_c = c_enum_conversions(OtNumberTag, C.hb_ot_number_tag_t).from_c;
};

pub const OtNameIdPredefined = enum(c_uint) {
    COPYRIGHT = 0,
    FONT_FAMILY = 1,
    FONT_SUBFAMILY = 2,
    UNIQUE_ID = 3,
    FULL_NAME = 4,
    VERSION_STRING = 5,
    POSTSCRIPT_NAME = 6,
    TRADEMARK = 7,
    MANUFACTURER = 8,
    DESIGNER = 9,
    DESCRIPTION = 10,
    VENDOR_URL = 11,
    DESIGNER_URL = 12,
    LICENSE = 13,
    LICENSE_URL = 14,
    TYPOGRAPHIC_FAMILY = 16,
    TYPOGRAPHIC_SUBFAMILY = 17,
    MAC_FULL_NAME = 18,
    SAMPLE_TEXT = 19,
    CID_FINDFONT_NAME = 20,
    WWS_FAMILY = 21,
    WWS_SUBFAMILY = 22,
    LIGHT_BACKGROUND = 23,
    DARK_BACKGROUND = 24,
    VARIATIONS_PS_PREFIX = 25,
    INVALID = 65535,
    _,

    pub const to_c = c_enum_conversions(OtNameIdPredefined, C.hb_ot_name_id_predefined_t).to_c;
    pub const from_c = c_enum_conversions(OtNameIdPredefined, C.hb_ot_name_id_predefined_t).from_c;
};

pub const OtLayoutGlyphClass = enum(c_uint) {
    UNCLASSIFIED = 0,
    BASE_GLYPH = 1,
    LIGATURE = 2,
    MARK = 3,
    COMPONENT = 4,
    _,

    pub const to_c = c_enum_conversions(OtLayoutGlyphClass, C.hb_ot_layout_glyph_class_t).to_c;
    pub const from_c = c_enum_conversions(OtLayoutGlyphClass, C.hb_ot_layout_glyph_class_t).from_c;
};

pub const OtLayoutBaselineTag = enum(c_uint) {
    ROMAN = 1919905134,
    HANGING = 1751215719,
    IDEO_FACE_BOTTOM_OR_LEFT = 1768121954,
    IDEO_FACE_TOP_OR_RIGHT = 1768121972,
    IDEO_FACE_CENTRAL = 1231251043,
    IDEO_EMBOX_BOTTOM_OR_LEFT = 1768187247,
    IDEO_EMBOX_TOP_OR_RIGHT = 1768191088,
    IDEO_EMBOX_CENTRAL = 1231315813,
    MATH = 1835103336,
    _,

    pub const to_c = c_enum_conversions(OtLayoutBaselineTag, C.hb_ot_layout_baseline_tag_t).to_c;
    pub const from_c = c_enum_conversions(OtLayoutBaselineTag, C.hb_ot_layout_baseline_tag_t).from_c;

    pub fn for_script(script: Script) OtLayoutBaselineTag {
        return OtLayoutBaselineTag.from_c(C.hb_ot_layout_get_horizontal_baseline_tag_for_script(script.to_c()));
    }
};

pub const OtMathConstant = enum(c_uint) {
    SCRIPT_PERCENT_SCALE_DOWN = 0,
    SCRIPT_SCRIPT_PERCENT_SCALE_DOWN = 1,
    DELIMITED_SUB_FORMULA_MIN_HEIGHT = 2,
    DISPLAY_OPERATOR_MIN_HEIGHT = 3,
    MATH_LEADING = 4,
    AXIS_HEIGHT = 5,
    ACCENT_BASE_HEIGHT = 6,
    FLATTENED_ACCENT_BASE_HEIGHT = 7,
    SUBSCRIPT_SHIFT_DOWN = 8,
    SUBSCRIPT_TOP_MAX = 9,
    SUBSCRIPT_BASELINE_DROP_MIN = 10,
    SUPERSCRIPT_SHIFT_UP = 11,
    SUPERSCRIPT_SHIFT_UP_CRAMPED = 12,
    SUPERSCRIPT_BOTTOM_MIN = 13,
    SUPERSCRIPT_BASELINE_DROP_MAX = 14,
    SUB_SUPERSCRIPT_GAP_MIN = 15,
    SUPERSCRIPT_BOTTOM_MAX_WITH_SUBSCRIPT = 16,
    SPACE_AFTER_SCRIPT = 17,
    UPPER_LIMIT_GAP_MIN = 18,
    UPPER_LIMIT_BASELINE_RISE_MIN = 19,
    LOWER_LIMIT_GAP_MIN = 20,
    LOWER_LIMIT_BASELINE_DROP_MIN = 21,
    STACK_TOP_SHIFT_UP = 22,
    STACK_TOP_DISPLAY_STYLE_SHIFT_UP = 23,
    STACK_BOTTOM_SHIFT_DOWN = 24,
    STACK_BOTTOM_DISPLAY_STYLE_SHIFT_DOWN = 25,
    STACK_GAP_MIN = 26,
    STACK_DISPLAY_STYLE_GAP_MIN = 27,
    STRETCH_STACK_TOP_SHIFT_UP = 28,
    STRETCH_STACK_BOTTOM_SHIFT_DOWN = 29,
    STRETCH_STACK_GAP_ABOVE_MIN = 30,
    STRETCH_STACK_GAP_BELOW_MIN = 31,
    FRACTION_NUMERATOR_SHIFT_UP = 32,
    FRACTION_NUMERATOR_DISPLAY_STYLE_SHIFT_UP = 33,
    FRACTION_DENOMINATOR_SHIFT_DOWN = 34,
    FRACTION_DENOMINATOR_DISPLAY_STYLE_SHIFT_DOWN = 35,
    FRACTION_NUMERATOR_GAP_MIN = 36,
    FRACTION_NUM_DISPLAY_STYLE_GAP_MIN = 37,
    FRACTION_RULE_THICKNESS = 38,
    FRACTION_DENOMINATOR_GAP_MIN = 39,
    FRACTION_DENOM_DISPLAY_STYLE_GAP_MIN = 40,
    SKEWED_FRACTION_HORIZONTAL_GAP = 41,
    SKEWED_FRACTION_VERTICAL_GAP = 42,
    OVERBAR_VERTICAL_GAP = 43,
    OVERBAR_RULE_THICKNESS = 44,
    OVERBAR_EXTRA_ASCENDER = 45,
    UNDERBAR_VERTICAL_GAP = 46,
    UNDERBAR_RULE_THICKNESS = 47,
    UNDERBAR_EXTRA_DESCENDER = 48,
    RADICAL_VERTICAL_GAP = 49,
    RADICAL_DISPLAY_STYLE_VERTICAL_GAP = 50,
    RADICAL_RULE_THICKNESS = 51,
    RADICAL_EXTRA_ASCENDER = 52,
    RADICAL_KERN_BEFORE_DEGREE = 53,
    RADICAL_KERN_AFTER_DEGREE = 54,
    RADICAL_DEGREE_BOTTOM_RAISE_PERCENT = 55,
    _,

    pub const to_c = c_enum_conversions(OtMathConstant, C.hb_ot_math_constant_t).to_c;
    pub const from_c = c_enum_conversions(OtMathConstant, C.hb_ot_math_constant_t).from_c;
};

pub const OtMathKern = enum(c_uint) {
    TOP_RIGHT = 0,
    TOP_LEFT = 1,
    BOTTOM_RIGHT = 2,
    BOTTOM_LEFT = 3,
    _,

    pub const to_c = c_enum_conversions(OtMathKern, C.hb_ot_math_kern_t).to_c;
    pub const from_c = c_enum_conversions(OtMathKern, C.hb_ot_math_kern_t).from_c;
};

pub const OtMetaTag = enum(c_uint) {
    DESIGN_LANGUAGES = 1684827751,
    SUPPORTED_LANGUAGES = 1936485991,
    _,

    pub const to_c = c_enum_conversions(OtMetaTag, C.hb_ot_meta_tag_t).to_c;
    pub const from_c = c_enum_conversions(OtMetaTag, C.hb_ot_meta_tag_t).from_c;
};

pub const OtMetricsTag = enum(c_uint) {
    HORIZONTAL_ASCENDER = 1751216995,
    HORIZONTAL_DESCENDER = 1751413603,
    HORIZONTAL_LINE_GAP = 1751934832,
    HORIZONTAL_CLIPPING_ASCENT = 1751346273,
    HORIZONTAL_CLIPPING_DESCENT = 1751346276,
    VERTICAL_ASCENDER = 1986098019,
    VERTICAL_DESCENDER = 1986294627,
    VERTICAL_LINE_GAP = 1986815856,
    HORIZONTAL_CARET_RISE = 1751347827,
    HORIZONTAL_CARET_RUN = 1751347822,
    HORIZONTAL_CARET_OFFSET = 1751347046,
    VERTICAL_CARET_RISE = 1986228851,
    VERTICAL_CARET_RUN = 1986228846,
    VERTICAL_CARET_OFFSET = 1986228070,
    X_HEIGHT = 2020108148,
    CAP_HEIGHT = 1668311156,
    SUBSCRIPT_EM_X_SIZE = 1935833203,
    SUBSCRIPT_EM_Y_SIZE = 1935833459,
    SUBSCRIPT_EM_X_OFFSET = 1935833199,
    SUBSCRIPT_EM_Y_OFFSET = 1935833455,
    SUPERSCRIPT_EM_X_SIZE = 1936750707,
    SUPERSCRIPT_EM_Y_SIZE = 1936750963,
    SUPERSCRIPT_EM_X_OFFSET = 1936750703,
    SUPERSCRIPT_EM_Y_OFFSET = 1936750959,
    STRIKEOUT_SIZE = 1937011315,
    STRIKEOUT_OFFSET = 1937011311,
    UNDERLINE_SIZE = 1970168947,
    UNDERLINE_OFFSET = 1970168943,
    _,

    pub const to_c = c_enum_conversions(OtMetricsTag, C.hb_ot_metrics_tag_t).to_c;
    pub const from_c = c_enum_conversions(OtMetricsTag, C.hb_ot_metrics_tag_t).from_c;
};

pub const GlyphFlags = SimpleFlags(c_uint, enum(c_uint) {
    UNSAFE_TO_BREAK = 1,
    UNSAFE_TO_CONCAT = 2,
    SAFE_TO_INSERT_TATWEEL = 4,
    DEFINED = 7,
    _,
});

pub const BufferFlags = SimpleFlags(c_uint, enum(c_uint) {
    DEFAULT = 0,
    BOT = 1,
    EOT = 2,
    PRESERVE_DEFAULT_IGNORABLES = 4,
    REMOVE_DEFAULT_IGNORABLES = 8,
    DO_NOT_INSERT_DOTTED_CIRCLE = 16,
    VERIFY = 32,
    PRODUCE_UNSAFE_TO_CONCAT = 64,
    PRODUCE_SAFE_TO_INSERT_TATWEEL = 128,
    DEFINED = 255,
    _,
});

pub const BufferSerializeFlags = SimpleFlags(c_uint, enum(c_uint) {
    DEFAULT = 0,
    NO_CLUSTERS = 1,
    NO_POSITIONS = 2,
    NO_GLYPH_NAMES = 4,
    GLYPH_EXTENTS = 8,
    GLYPH_FLAGS = 16,
    NO_ADVANCES = 32,
    DEFINED = 63,
    _,
});

pub const BufferDiffFlags = SimpleFlags(c_uint, enum(c_uint) {
    EQUAL = 0,
    CONTENT_TYPE_MISMATCH = 1,
    LENGTH_MISMATCH = 2,
    NOTDEF_PRESENT = 4,
    DOTTED_CIRCLE_PRESENT = 8,
    CODEPOINT_MISMATCH = 16,
    CLUSTER_MISMATCH = 32,
    GLYPH_FLAGS_MISMATCH = 64,
    POSITION_MISMATCH = 128,
    _,
});

pub const OtColorPaletteFlags = SimpleFlags(c_uint, enum(c_uint) {
    DEFAULT = 0,
    USABLE_WITH_LIGHT_BACKGROUND = 1,
    USABLE_WITH_DARK_BACKGROUND = 2,
    _,
});

pub const OtMathGlyphPartFlags = SimpleFlags(c_uint, enum(c_uint) {
    EXTENDER = 1,
    _,
});

pub const OtVarAxisFlags = SimpleFlags(c_uint, enum(c_uint) {
    HIDDEN = 1,
    _,
});

// -----------------------------------------------------------------------------
// Grouped standalone constants
// -----------------------------------------------------------------------------
pub const Tags = struct {
    pub const NONE: Tag = Tag.from_c(C.HB_TAG_NONE);
    pub const MAX: Tag = Tag.from_c(C.HB_TAG_MAX);
    pub const MAX_SIGNED: Tag = Tag.from_c(C.HB_TAG_MAX_SIGNED);
};

pub const Version = struct {
    pub const MAJOR: c_int = C.HB_VERSION_MAJOR;
    pub const MINOR: c_int = C.HB_VERSION_MINOR;
    pub const MICRO: c_int = C.HB_VERSION_MICRO;
    pub const STRING = C.HB_VERSION_STRING;
};

pub const Unicode = struct {
    pub const MAX: Codepoint = C.HB_UNICODE_MAX;
    pub const MAX_DECOMPOSITION_LEN: c_int = C.HB_UNICODE_MAX_DECOMPOSITION_LEN;
};

pub const PaintImageFormat = struct {
    pub const PNG: Tag = Tag.from_c(C.HB_PAINT_IMAGE_FORMAT_PNG);
    pub const SVG: Tag = Tag.from_c(C.HB_PAINT_IMAGE_FORMAT_SVG);
    pub const BGRA: Tag = Tag.from_c(C.HB_PAINT_IMAGE_FORMAT_BGRA);
};

pub const OtTags = struct {
    pub const BASE: Tag = Tag.from_c(C.HB_OT_TAG_BASE);
    pub const GDEF: Tag = Tag.from_c(C.HB_OT_TAG_GDEF);
    pub const GSUB: Tag = Tag.from_c(C.HB_OT_TAG_GSUB);
    pub const GPOS: Tag = Tag.from_c(C.HB_OT_TAG_GPOS);
    pub const JSTF: Tag = Tag.from_c(C.HB_OT_TAG_JSTF);
    pub const DEFAULT_SCRIPT: Tag = Tag.from_c(C.HB_OT_TAG_DEFAULT_SCRIPT);
    pub const DEFAULT_LANGUAGE: Tag = Tag.from_c(C.HB_OT_TAG_DEFAULT_LANGUAGE);
    pub const MATH: Tag = Tag.from_c(C.HB_OT_TAG_MATH);
    pub const MATH_SCRIPT: Tag = Tag.from_c(C.HB_OT_TAG_MATH_SCRIPT);
    pub const VAR_AXIS_ITALIC: Tag = Tag.from_c(C.HB_OT_TAG_VAR_AXIS_ITALIC);
    pub const VAR_AXIS_OPTICAL_SIZE: Tag = Tag.from_c(C.HB_OT_TAG_VAR_AXIS_OPTICAL_SIZE);
    pub const VAR_AXIS_SLANT: Tag = Tag.from_c(C.HB_OT_TAG_VAR_AXIS_SLANT);
    pub const VAR_AXIS_WIDTH: Tag = Tag.from_c(C.HB_OT_TAG_VAR_AXIS_WIDTH);
    pub const VAR_AXIS_WEIGHT: Tag = Tag.from_c(C.HB_OT_TAG_VAR_AXIS_WEIGHT);
};

pub const OtLayout = struct {
    pub const NO_SCRIPT_INDEX: c_uint = C.HB_OT_LAYOUT_NO_SCRIPT_INDEX;
    pub const NO_FEATURE_INDEX: c_uint = C.HB_OT_LAYOUT_NO_FEATURE_INDEX;
    pub const DEFAULT_LANGUAGE_INDEX: c_uint = C.HB_OT_LAYOUT_DEFAULT_LANGUAGE_INDEX;
    pub const NO_VARIATIONS_INDEX: c_uint = C.HB_OT_LAYOUT_NO_VARIATIONS_INDEX;
};

pub const OtLimits = struct {
    pub const MAX_TAGS_PER_SCRIPT: c_uint = C.HB_OT_MAX_TAGS_PER_SCRIPT;
    pub const MAX_TAGS_PER_LANGUAGE: c_uint = C.HB_OT_MAX_TAGS_PER_LANGUAGE;
    pub const NO_AXIS_INDEX: c_uint = C.HB_OT_VAR_NO_AXIS_INDEX;
    pub const SHAPE_BUFFER_FORMAT_SERIAL: c_int = C.HB_OT_SHAPE_BUFFER_FORMAT_SERIAL;
};

pub const Constants = struct {
    pub const CODEPOINT_INVALID: Codepoint = C.HB_CODEPOINT_INVALID;
    pub const SET_VALUE_INVALID: Codepoint = C.HB_SET_VALUE_INVALID;
    pub const MAP_VALUE_INVALID: Codepoint = C.HB_MAP_VALUE_INVALID;
    pub const FONT_NO_VAR_NAMED_INSTANCE: c_uint = 0xFFFFFFFF;
    pub const BUFFER_REPLACEMENT_CODEPOINT_DEFAULT: Codepoint = C.HB_BUFFER_REPLACEMENT_CODEPOINT_DEFAULT;
    pub const BUFFER_FLAGS_DEFAULT: BufferFlags = BufferFlags.from_raw(C.HB_BUFFER_FLAGS_DEFAULT);
    pub const BUFFER_SERIALIZE_FLAGS_DEFAULT: BufferSerializeFlags = BufferSerializeFlags.from_raw(C.HB_BUFFER_SERIALIZE_FLAGS_DEFAULT);
    pub const MATH_GLYPH_PART_FLAG_EXTENDER: OtMathGlyphPartFlags = OtMathGlyphPartFlags.from_raw(C.HB_MATH_GLYPH_PART_FLAG_EXTENDER);
    pub const OT_MATH_SCRIPT: Tag = Tag.from_c(C.HB_OT_MATH_SCRIPT);
};

// -----------------------------------------------------------------------------
// Callback types
// -----------------------------------------------------------------------------

pub const DestroyFunc = ?*const fn (user_data: ?*anyopaque) callconv(.c) void;

pub const UnicodeCombiningClassFunc = ?*const fn (ufuncs: ?*UnicodeFuncs, unicode: Codepoint, user_data: ?*anyopaque) callconv(.c) UnicodeCombiningClass;

pub const UnicodeGeneralCategoryFunc = ?*const fn (ufuncs: ?*UnicodeFuncs, unicode: Codepoint, user_data: ?*anyopaque) callconv(.c) UnicodeGeneralCategory;

pub const UnicodeMirroringFunc = ?*const fn (ufuncs: ?*UnicodeFuncs, unicode: Codepoint, user_data: ?*anyopaque) callconv(.c) Codepoint;

pub const UnicodeScriptFunc = ?*const fn (ufuncs: ?*UnicodeFuncs, unicode: Codepoint, user_data: ?*anyopaque) callconv(.c) Script;

pub const UnicodeComposeFunc = ?*const fn (ufuncs: ?*UnicodeFuncs, a: Codepoint, b: Codepoint, ab: ?*Codepoint, user_data: ?*anyopaque) callconv(.c) CBool;

pub const UnicodeDecomposeFunc = ?*const fn (ufuncs: ?*UnicodeFuncs, ab: Codepoint, a: ?*Codepoint, b: ?*Codepoint, user_data: ?*anyopaque) callconv(.c) CBool;

pub const ReferenceTableFunc = ?*const fn (face: ?*Face, tag: Tag, user_data: ?*anyopaque) callconv(.c) ?*Blob;

pub const GetTableTagsFunc = ?*const fn (face: ?*const Face, start_offset: c_uint, table_count: ?*c_uint, table_tags: ?*Tag, user_data: ?*anyopaque) callconv(.c) c_uint;

pub const DrawMoveToFunc = ?*const fn (dfuncs: ?*DrawFuncs, draw_data: ?*anyopaque, st: ?*DrawState, to_x: f32, to_y: f32, user_data: ?*anyopaque) callconv(.c) void;

pub const DrawLineToFunc = ?*const fn (dfuncs: ?*DrawFuncs, draw_data: ?*anyopaque, st: ?*DrawState, to_x: f32, to_y: f32, user_data: ?*anyopaque) callconv(.c) void;

pub const DrawQuadraticToFunc = ?*const fn (dfuncs: ?*DrawFuncs, draw_data: ?*anyopaque, st: ?*DrawState, control_x: f32, control_y: f32, to_x: f32, to_y: f32, user_data: ?*anyopaque) callconv(.c) void;

pub const DrawCubicToFunc = ?*const fn (dfuncs: ?*DrawFuncs, draw_data: ?*anyopaque, st: ?*DrawState, control1_x: f32, control1_y: f32, control2_x: f32, control2_y: f32, to_x: f32, to_y: f32, user_data: ?*anyopaque) callconv(.c) void;

pub const DrawClosePathFunc = ?*const fn (dfuncs: ?*DrawFuncs, draw_data: ?*anyopaque, st: ?*DrawState, user_data: ?*anyopaque) callconv(.c) void;

pub const PaintPushTransformFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, xx: f32, yx: f32, xy: f32, yy: f32, dx: f32, dy: f32, user_data: ?*anyopaque) callconv(.c) void;

pub const PaintPopTransformFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, user_data: ?*anyopaque) callconv(.c) void;

pub const PaintColorGlyphFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, glyph: Codepoint, font: ?*Font, user_data: ?*anyopaque) callconv(.c) CBool;

pub const PaintFillGlyphFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, glyph: Codepoint, font: ?*Font, is_foreground: CBool, color: Color, user_data: ?*anyopaque) callconv(.c) void;

pub const PaintPushClipGlyphFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, glyph: Codepoint, font: ?*Font, user_data: ?*anyopaque) callconv(.c) void;

pub const PaintPushClipRectangleFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, xmin: f32, ymin: f32, xmax: f32, ymax: f32, user_data: ?*anyopaque) callconv(.c) void;

pub const PaintPushClipPathStartFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, draw_data: ?*?*anyopaque, user_data: ?*anyopaque) callconv(.c) ?*DrawFuncs;

pub const PaintPushClipPathEndFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, user_data: ?*anyopaque) callconv(.c) void;

pub const PaintPopClipFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, user_data: ?*anyopaque) callconv(.c) void;

pub const PaintColorFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, is_foreground: CBool, color: Color, user_data: ?*anyopaque) callconv(.c) void;

pub const PaintImageFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, image: ?*Blob, width: c_uint, height: c_uint, format: Tag, slant: f32, extents: ?*GlyphExtents, user_data: ?*anyopaque) callconv(.c) CBool;

pub const ColorLineGetColorStopsFunc = ?*const fn (color_line: ?*ColorLine, color_line_data: ?*anyopaque, start: c_uint, count: ?*c_uint, color_stops: ?*ColorStop, user_data: ?*anyopaque) callconv(.c) c_uint;

pub const ColorLineGetExtendFunc = ?*const fn (color_line: ?*ColorLine, color_line_data: ?*anyopaque, user_data: ?*anyopaque) callconv(.c) PaintExtend;

pub const PaintLinearGradientFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, color_line: ?*ColorLine, x0: f32, y0: f32, x1: f32, y1: f32, x2: f32, y2: f32, user_data: ?*anyopaque) callconv(.c) void;

pub const PaintRadialGradientFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, color_line: ?*ColorLine, x0: f32, y0: f32, r0: f32, x1: f32, y1: f32, r1: f32, user_data: ?*anyopaque) callconv(.c) void;

pub const PaintSweepGradientFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, color_line: ?*ColorLine, x0: f32, y0: f32, start_angle: f32, end_angle: f32, user_data: ?*anyopaque) callconv(.c) void;

pub const PaintPushGroupFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, user_data: ?*anyopaque) callconv(.c) void;

pub const PaintPushGroupForFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, mode: PaintCompositeMode, user_data: ?*anyopaque) callconv(.c) void;

pub const PaintPopGroupFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, mode: PaintCompositeMode, user_data: ?*anyopaque) callconv(.c) void;

pub const PaintCustomPaletteColorFunc = ?*const fn (funcs: ?*PaintFuncs, paint_data: ?*anyopaque, color_index: c_uint, color: ?*Color, user_data: ?*anyopaque) callconv(.c) CBool;

pub const PaintSweepGradientTileFunc = ?*const fn (a0: f32, c0: Color, a1: f32, c1: Color, user_data: ?*anyopaque) callconv(.c) void;

pub const FontGetFontExtentsFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, extents: ?*FontExtents, user_data: ?*anyopaque) callconv(.c) CBool;

pub const FontGetFontHExtentsFunc = FontGetFontExtentsFunc;

pub const FontGetFontVExtentsFunc = FontGetFontExtentsFunc;

pub const FontGetNominalGlyphFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, unicode: Codepoint, glyph: ?*Codepoint, user_data: ?*anyopaque) callconv(.c) CBool;

pub const FontGetVariationGlyphFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, unicode: Codepoint, variation_selector: Codepoint, glyph: ?*Codepoint, user_data: ?*anyopaque) callconv(.c) CBool;

pub const FontGetNominalGlyphsFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, count: c_uint, first_unicode: ?*const Codepoint, unicode_stride: c_uint, first_glyph: ?*Codepoint, glyph_stride: c_uint, user_data: ?*anyopaque) callconv(.c) c_uint;

pub const FontGetGlyphAdvanceFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, glyph: Codepoint, user_data: ?*anyopaque) callconv(.c) Position;

pub const FontGetGlyphHAdvanceFunc = FontGetGlyphAdvanceFunc;

pub const FontGetGlyphVAdvanceFunc = FontGetGlyphAdvanceFunc;

pub const FontGetGlyphAdvancesFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, count: c_uint, first_glyph: ?*const Codepoint, glyph_stride: c_uint, first_advance: ?*Position, advance_stride: c_uint, user_data: ?*anyopaque) callconv(.c) void;

pub const FontGetGlyphHAdvancesFunc = FontGetGlyphAdvancesFunc;

pub const FontGetGlyphVAdvancesFunc = FontGetGlyphAdvancesFunc;

pub const FontGetGlyphOriginFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, glyph: Codepoint, x: ?*Position, y: ?*Position, user_data: ?*anyopaque) callconv(.c) CBool;

pub const FontGetGlyphHOriginFunc = FontGetGlyphOriginFunc;

pub const FontGetGlyphVOriginFunc = FontGetGlyphOriginFunc;

pub const FontGetGlyphOriginsFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, count: c_uint, first_glyph: ?*const Codepoint, glyph_stride: c_uint, first_x: ?*Position, x_stride: c_uint, first_y: ?*Position, y_stride: c_uint, user_data: ?*anyopaque) callconv(.c) CBool;

pub const FontGetGlyphHOriginsFunc = FontGetGlyphOriginsFunc;

pub const FontGetGlyphVOriginsFunc = FontGetGlyphOriginsFunc;

pub const FontGetGlyphKerningFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, first_glyph: Codepoint, second_glyph: Codepoint, user_data: ?*anyopaque) callconv(.c) Position;

pub const FontGetGlyphHKerningFunc = FontGetGlyphKerningFunc;

pub const FontGetGlyphExtentsFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, glyph: Codepoint, extents: ?*GlyphExtents, user_data: ?*anyopaque) callconv(.c) CBool;

pub const FontGetGlyphContourPointFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, glyph: Codepoint, point_index: c_uint, x: ?*Position, y: ?*Position, user_data: ?*anyopaque) callconv(.c) CBool;

pub const FontGetGlyphNameFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, glyph: Codepoint, name: ?*u8, size: c_uint, user_data: ?*anyopaque) callconv(.c) CBool;

pub const FontGetGlyphFromNameFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, name: ?*const u8, len: c_int, glyph: ?*Codepoint, user_data: ?*anyopaque) callconv(.c) CBool;

pub const FontDrawGlyphOrFailFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, glyph: Codepoint, draw_funcs: ?*DrawFuncs, draw_data: ?*anyopaque, user_data: ?*anyopaque) callconv(.c) CBool;

pub const FontPaintGlyphOrFailFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, glyph: Codepoint, paint_funcs: ?*PaintFuncs, paint_data: ?*anyopaque, palette_index: c_uint, foreground: Color, user_data: ?*anyopaque) callconv(.c) CBool;

pub const BufferMessageFunc = ?*const fn (buffer: ?*Buffer, font: ?*Font, message: ?[*:0]const u8, user_data: ?*anyopaque) callconv(.c) CBool;

pub const FontGetGlyphFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, unicode: Codepoint, variation_selector: Codepoint, glyph: ?*Codepoint, user_data: ?*anyopaque) callconv(.c) CBool;

pub const UnicodeEastasianWidthFunc = ?*const fn (ufuncs: ?*UnicodeFuncs, unicode: Codepoint, user_data: ?*anyopaque) callconv(.c) c_uint;

pub const UnicodeDecomposeCompatibilityFunc = ?*const fn (ufuncs: ?*UnicodeFuncs, u: Codepoint, decomposed: ?*Codepoint, user_data: ?*anyopaque) callconv(.c) c_uint;

pub const FontGetGlyphVKerningFunc = FontGetGlyphKerningFunc;

pub const FontGetGlyphShapeFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, glyph: Codepoint, draw_funcs: ?*DrawFuncs, draw_data: ?*anyopaque, user_data: ?*anyopaque) callconv(.c) void;

pub const FontDrawGlyphFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, glyph: Codepoint, draw_funcs: ?*DrawFuncs, draw_data: ?*anyopaque, user_data: ?*anyopaque) callconv(.c) void;

pub const FontPaintGlyphFunc = ?*const fn (font: ?*Font, font_data: ?*anyopaque, glyph: Codepoint, paint_funcs: ?*PaintFuncs, paint_data: ?*anyopaque, palette_index: c_uint, foreground: Color, user_data: ?*anyopaque) callconv(.c) CBool;

// -----------------------------------------------------------------------------
// Structs, unions, and opaque types
// -----------------------------------------------------------------------------

pub const UserDataKey = extern struct {
    unused: u8,
    pub const to_c = c_non_opaque_conversions(UserDataKey, C.struct_hb_user_data_key_t).to_c;
    pub const from_c = c_non_opaque_conversions(UserDataKey, C.struct_hb_user_data_key_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(UserDataKey, C.struct_hb_user_data_key_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(UserDataKey, C.struct_hb_user_data_key_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(UserDataKey, C.struct_hb_user_data_key_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(UserDataKey, C.struct_hb_user_data_key_t).from_c_ptr_const;
};

pub const Feature = extern struct {
    tag: Tag,
    value: u32,
    start: c_uint,
    end: c_uint,
    pub const GLOBAL_START: c_uint = C.HB_FEATURE_GLOBAL_START;
    pub const GLOBAL_END: c_uint = C.HB_FEATURE_GLOBAL_END;
    pub const to_c = c_non_opaque_conversions(Feature, C.struct_hb_feature_t).to_c;
    pub const from_c = c_non_opaque_conversions(Feature, C.struct_hb_feature_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Feature, C.struct_hb_feature_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Feature, C.struct_hb_feature_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Feature, C.struct_hb_feature_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Feature, C.struct_hb_feature_t).from_c_ptr_const;
    pub fn from_string(str: []const u8, feature: ?*Feature) bool {
        return C.hb_feature_from_string(str.ptr, @intCast(str.len), @ptrCast(feature)) != 0;
    }

    pub fn to_string(self: *Feature, buf: []u8) void {
        C.hb_feature_to_string(@ptrCast(@alignCast(self)), buf.ptr, @intCast(buf.len));
    }
};

pub const Variation = extern struct {
    tag: Tag,
    value: f32,
    pub const to_c = c_non_opaque_conversions(Variation, C.struct_hb_variation_t).to_c;
    pub const from_c = c_non_opaque_conversions(Variation, C.struct_hb_variation_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Variation, C.struct_hb_variation_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Variation, C.struct_hb_variation_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Variation, C.struct_hb_variation_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Variation, C.struct_hb_variation_t).from_c_ptr_const;
    pub fn from_string(str: []const u8, variation: ?*Variation) bool {
        return C.hb_variation_from_string(str.ptr, @intCast(str.len), @ptrCast(variation)) != 0;
    }

    pub fn to_string(self: *Variation, buf: []u8) void {
        C.hb_variation_to_string(@ptrCast(@alignCast(self)), buf.ptr, @intCast(buf.len));
    }
};

pub const GlyphExtents = extern struct {
    x_bearing: Position,
    y_bearing: Position,
    width: Position,
    height: Position,
    pub const to_c = c_non_opaque_conversions(GlyphExtents, C.struct_hb_glyph_extents_t).to_c;
    pub const from_c = c_non_opaque_conversions(GlyphExtents, C.struct_hb_glyph_extents_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(GlyphExtents, C.struct_hb_glyph_extents_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GlyphExtents, C.struct_hb_glyph_extents_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GlyphExtents, C.struct_hb_glyph_extents_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GlyphExtents, C.struct_hb_glyph_extents_t).from_c_ptr_const;
};

pub const DrawState = extern struct {
    path_open: CBool,
    path_start_x: f32,
    path_start_y: f32,
    current_x: f32,
    current_y: f32,
    reserved1: VarNum,
    reserved2: VarNum,
    reserved3: VarNum,
    reserved4: VarNum,
    reserved5: VarNum,
    reserved6: VarNum,
    reserved7: VarNum,
    pub const to_c = c_non_opaque_conversions(DrawState, C.struct_hb_draw_state_t).to_c;
    pub const from_c = c_non_opaque_conversions(DrawState, C.struct_hb_draw_state_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(DrawState, C.struct_hb_draw_state_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(DrawState, C.struct_hb_draw_state_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(DrawState, C.struct_hb_draw_state_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(DrawState, C.struct_hb_draw_state_t).from_c_ptr_const;
};

pub const ColorLine = extern struct {
    data: ?*anyopaque,
    get_color_stops: ColorLineGetColorStopsFunc,
    get_color_stops_user_data: ?*anyopaque,
    get_extend: ColorLineGetExtendFunc,
    get_extend_user_data: ?*anyopaque,
    reserved0: ?*anyopaque,
    reserved1: ?*anyopaque,
    reserved2: ?*anyopaque,
    reserved3: ?*anyopaque,
    reserved5: ?*anyopaque,
    reserved6: ?*anyopaque,
    reserved7: ?*anyopaque,
    reserved8: ?*anyopaque,
    pub const to_c = c_non_opaque_conversions(ColorLine, C.struct_hb_color_line_t).to_c;
    pub const from_c = c_non_opaque_conversions(ColorLine, C.struct_hb_color_line_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ColorLine, C.struct_hb_color_line_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ColorLine, C.struct_hb_color_line_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ColorLine, C.struct_hb_color_line_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ColorLine, C.struct_hb_color_line_t).from_c_ptr_const;
    pub fn stops(self: *ColorLine, start: c_uint, count: ?*c_uint, color_stops: ?*ColorStop) c_uint {
        return C.hb_color_line_get_color_stops(@ptrCast(@alignCast(self)), start, @ptrCast(count), @ptrCast(color_stops));
    }

    pub fn extend(self: *ColorLine) PaintExtend {
        return PaintExtend.from_c(C.hb_color_line_get_extend(@ptrCast(@alignCast(self))));
    }
};

pub const FontExtents = extern struct {
    ascender: Position,
    descender: Position,
    line_gap: Position,
    reserved9: Position,
    reserved8: Position,
    reserved7: Position,
    reserved6: Position,
    reserved5: Position,
    reserved4: Position,
    reserved3: Position,
    reserved2: Position,
    reserved1: Position,
    pub const to_c = c_non_opaque_conversions(FontExtents, C.struct_hb_font_extents_t).to_c;
    pub const from_c = c_non_opaque_conversions(FontExtents, C.struct_hb_font_extents_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FontExtents, C.struct_hb_font_extents_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(FontExtents, C.struct_hb_font_extents_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FontExtents, C.struct_hb_font_extents_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(FontExtents, C.struct_hb_font_extents_t).from_c_ptr_const;
};

pub const GlyphInfo = extern struct {
    codepoint: Codepoint,
    mask: Mask,
    cluster: u32,
    var1: VarInt,
    var2: VarInt,
    pub const to_c = c_non_opaque_conversions(GlyphInfo, C.struct_hb_glyph_info_t).to_c;
    pub const from_c = c_non_opaque_conversions(GlyphInfo, C.struct_hb_glyph_info_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(GlyphInfo, C.struct_hb_glyph_info_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GlyphInfo, C.struct_hb_glyph_info_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GlyphInfo, C.struct_hb_glyph_info_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GlyphInfo, C.struct_hb_glyph_info_t).from_c_ptr_const;
    pub fn get_glyph_flags(self: *const GlyphInfo) GlyphFlags {
        return GlyphFlags.from_raw(C.hb_glyph_info_get_glyph_flags(@ptrCast(@alignCast(self))));
    }
};

pub const GlyphPosition = extern struct {
    x_advance: Position,
    y_advance: Position,
    x_offset: Position,
    y_offset: Position,
    @"var": VarInt,
    pub const to_c = c_non_opaque_conversions(GlyphPosition, C.struct_hb_glyph_position_t).to_c;
    pub const from_c = c_non_opaque_conversions(GlyphPosition, C.struct_hb_glyph_position_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(GlyphPosition, C.struct_hb_glyph_position_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GlyphPosition, C.struct_hb_glyph_position_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GlyphPosition, C.struct_hb_glyph_position_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GlyphPosition, C.struct_hb_glyph_position_t).from_c_ptr_const;
};

pub const SegmentProperties = extern struct {
    direction: Direction,
    script: Script,
    language: ?*const Language,
    reserved1: ?*anyopaque,
    reserved2: ?*anyopaque,
    pub const to_c = c_non_opaque_conversions(SegmentProperties, C.struct_hb_segment_properties_t).to_c;
    pub const from_c = c_non_opaque_conversions(SegmentProperties, C.struct_hb_segment_properties_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(SegmentProperties, C.struct_hb_segment_properties_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(SegmentProperties, C.struct_hb_segment_properties_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(SegmentProperties, C.struct_hb_segment_properties_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(SegmentProperties, C.struct_hb_segment_properties_t).from_c_ptr_const;
    pub fn equal(self: *const SegmentProperties, b: ?*const SegmentProperties) bool {
        return C.hb_segment_properties_equal(@ptrCast(@alignCast(self)), @ptrCast(b)) != 0;
    }

    pub fn hash(self: *const SegmentProperties) c_uint {
        return C.hb_segment_properties_hash(@ptrCast(@alignCast(self)));
    }

    pub fn overlay(self: *SegmentProperties, src: ?*const SegmentProperties) void {
        C.hb_segment_properties_overlay(@ptrCast(@alignCast(self)), @ptrCast(src));
    }
};

pub const OtNameEntry = extern struct {
    name_id: OtNameId,
    @"var": VarInt,
    language: ?*const Language,
    pub const to_c = c_non_opaque_conversions(OtNameEntry, C.struct_hb_ot_name_entry_t).to_c;
    pub const from_c = c_non_opaque_conversions(OtNameEntry, C.struct_hb_ot_name_entry_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(OtNameEntry, C.struct_hb_ot_name_entry_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(OtNameEntry, C.struct_hb_ot_name_entry_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(OtNameEntry, C.struct_hb_ot_name_entry_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(OtNameEntry, C.struct_hb_ot_name_entry_t).from_c_ptr_const;
};

pub const OtColorLayer = extern struct {
    glyph: Codepoint,
    color_index: c_uint,
    pub const to_c = c_non_opaque_conversions(OtColorLayer, C.struct_hb_ot_color_layer_t).to_c;
    pub const from_c = c_non_opaque_conversions(OtColorLayer, C.struct_hb_ot_color_layer_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(OtColorLayer, C.struct_hb_ot_color_layer_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(OtColorLayer, C.struct_hb_ot_color_layer_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(OtColorLayer, C.struct_hb_ot_color_layer_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(OtColorLayer, C.struct_hb_ot_color_layer_t).from_c_ptr_const;
};

pub const OtVarAxis = extern struct {
    tag: Tag,
    name_id: OtNameId,
    min_value: f32,
    default_value: f32,
    max_value: f32,
    pub const to_c = c_non_opaque_conversions(OtVarAxis, C.struct_hb_ot_var_axis_t).to_c;
    pub const from_c = c_non_opaque_conversions(OtVarAxis, C.struct_hb_ot_var_axis_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(OtVarAxis, C.struct_hb_ot_var_axis_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(OtVarAxis, C.struct_hb_ot_var_axis_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(OtVarAxis, C.struct_hb_ot_var_axis_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(OtVarAxis, C.struct_hb_ot_var_axis_t).from_c_ptr_const;
};

pub const OtMathGlyphVariant = extern struct {
    glyph: Codepoint,
    advance: Position,
    pub const to_c = c_non_opaque_conversions(OtMathGlyphVariant, C.struct_hb_ot_math_glyph_variant_t).to_c;
    pub const from_c = c_non_opaque_conversions(OtMathGlyphVariant, C.struct_hb_ot_math_glyph_variant_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(OtMathGlyphVariant, C.struct_hb_ot_math_glyph_variant_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(OtMathGlyphVariant, C.struct_hb_ot_math_glyph_variant_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(OtMathGlyphVariant, C.struct_hb_ot_math_glyph_variant_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(OtMathGlyphVariant, C.struct_hb_ot_math_glyph_variant_t).from_c_ptr_const;
};

pub const OtMathGlyphPart = extern struct {
    glyph: Codepoint,
    start_connector_length: Position,
    end_connector_length: Position,
    full_advance: Position,
    flags: OtMathGlyphPartFlags,
    pub const to_c = c_non_opaque_conversions(OtMathGlyphPart, C.struct_hb_ot_math_glyph_part_t).to_c;
    pub const from_c = c_non_opaque_conversions(OtMathGlyphPart, C.struct_hb_ot_math_glyph_part_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(OtMathGlyphPart, C.struct_hb_ot_math_glyph_part_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(OtMathGlyphPart, C.struct_hb_ot_math_glyph_part_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(OtMathGlyphPart, C.struct_hb_ot_math_glyph_part_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(OtMathGlyphPart, C.struct_hb_ot_math_glyph_part_t).from_c_ptr_const;
};

pub const OtVarAxisInfo = extern struct {
    axis_index: c_uint,
    tag: Tag,
    name_id: OtNameId,
    flags: OtVarAxisFlags,
    min_value: f32,
    default_value: f32,
    max_value: f32,
    reserved: c_uint,
    pub const to_c = c_non_opaque_conversions(OtVarAxisInfo, C.struct_hb_ot_var_axis_info_t).to_c;
    pub const from_c = c_non_opaque_conversions(OtVarAxisInfo, C.struct_hb_ot_var_axis_info_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(OtVarAxisInfo, C.struct_hb_ot_var_axis_info_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(OtVarAxisInfo, C.struct_hb_ot_var_axis_info_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(OtVarAxisInfo, C.struct_hb_ot_var_axis_info_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(OtVarAxisInfo, C.struct_hb_ot_var_axis_info_t).from_c_ptr_const;
};

pub const Language = opaque {
    pub const to_c = c_opaque_conversions(Language, C.struct_hb_language_impl_t).to_c;
    pub const from_c = c_opaque_conversions(Language, C.struct_hb_language_impl_t).from_c;
    pub const to_c_ptr = c_opaque_conversions(Language, C.struct_hb_language_impl_t).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Language, C.struct_hb_language_impl_t).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Language, C.struct_hb_language_impl_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Language, C.struct_hb_language_impl_t).from_c_ptr_const;
    pub const INVALID: ?*const Language = null;
    pub fn from_string(str: []const u8) ?*const Language {
        return @ptrCast(C.hb_language_from_string(str.ptr, @intCast(str.len)));
    }

    pub fn to_string(self: *Language) ?[*:0]const u8 {
        return @ptrCast(C.hb_language_to_string(@ptrCast(@alignCast(self))));
    }

    pub fn get_default() ?*const Language {
        return @ptrCast(C.hb_language_get_default());
    }

    pub fn matches(self: *Language, specific: ?*const Language) bool {
        return C.hb_language_matches(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(specific))) != 0;
    }

    pub fn ot_tag_from_language(self: *Language) Tag {
        return Tag.from_c(C.hb_ot_tag_from_language(@ptrCast(@alignCast(self))));
    }

    pub fn from_ot_tag(tag: Tag) ?*const Language {
        return @ptrCast(C.hb_ot_tag_to_language(tag.to_c()));
    }
};

pub const Font = opaque {
    pub const to_c = c_opaque_conversions(Font, C.struct_hb_font_t).to_c;
    pub const from_c = c_opaque_conversions(Font, C.struct_hb_font_t).from_c;
    pub const to_c_ptr = c_opaque_conversions(Font, C.struct_hb_font_t).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Font, C.struct_hb_font_t).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Font, C.struct_hb_font_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Font, C.struct_hb_font_t).from_c_ptr_const;
    pub const NO_VAR_NAMED_INSTANCE: c_uint = 0xFFFFFFFF;
    pub fn get_h_extents(self: *Font, extents: ?*FontExtents) bool {
        return C.hb_font_get_h_extents(@ptrCast(@alignCast(self)), @ptrCast(extents)) != 0;
    }

    pub fn get_v_extents(self: *Font, extents: ?*FontExtents) bool {
        return C.hb_font_get_v_extents(@ptrCast(@alignCast(self)), @ptrCast(extents)) != 0;
    }

    pub fn get_nominal_glyph(self: *Font, unicode: Codepoint, glyph: ?*Codepoint) bool {
        return C.hb_font_get_nominal_glyph(@ptrCast(@alignCast(self)), unicode, @ptrCast(glyph)) != 0;
    }

    pub fn get_variation_glyph(self: *Font, unicode: Codepoint, variation_selector: Codepoint, glyph: ?*Codepoint) bool {
        return C.hb_font_get_variation_glyph(@ptrCast(@alignCast(self)), unicode, variation_selector, @ptrCast(glyph)) != 0;
    }

    pub fn get_nominal_glyphs(self: *Font, count: c_uint, first_unicode: ?*const Codepoint, unicode_stride: c_uint, first_glyph: ?*Codepoint, glyph_stride: c_uint) c_uint {
        return C.hb_font_get_nominal_glyphs(@ptrCast(@alignCast(self)), count, @ptrCast(first_unicode), unicode_stride, @ptrCast(first_glyph), glyph_stride);
    }

    pub fn get_glyph_h_advance(self: *Font, glyph: Codepoint) Position {
        return C.hb_font_get_glyph_h_advance(@ptrCast(@alignCast(self)), glyph);
    }

    pub fn get_glyph_v_advance(self: *Font, glyph: Codepoint) Position {
        return C.hb_font_get_glyph_v_advance(@ptrCast(@alignCast(self)), glyph);
    }

    pub fn get_glyph_h_advances(self: *Font, count: c_uint, first_glyph: ?*const Codepoint, glyph_stride: c_uint, first_advance: ?*Position, advance_stride: c_uint) void {
        C.hb_font_get_glyph_h_advances(@ptrCast(@alignCast(self)), count, @ptrCast(first_glyph), glyph_stride, @ptrCast(first_advance), advance_stride);
    }

    pub fn get_glyph_v_advances(self: *Font, count: c_uint, first_glyph: ?*const Codepoint, glyph_stride: c_uint, first_advance: ?*Position, advance_stride: c_uint) void {
        C.hb_font_get_glyph_v_advances(@ptrCast(@alignCast(self)), count, @ptrCast(first_glyph), glyph_stride, @ptrCast(first_advance), advance_stride);
    }

    pub fn get_glyph_h_origin(self: *Font, glyph: Codepoint, x: ?*Position, y: ?*Position) bool {
        return C.hb_font_get_glyph_h_origin(@ptrCast(@alignCast(self)), glyph, @ptrCast(x), @ptrCast(y)) != 0;
    }

    pub fn get_glyph_v_origin(self: *Font, glyph: Codepoint, x: ?*Position, y: ?*Position) bool {
        return C.hb_font_get_glyph_v_origin(@ptrCast(@alignCast(self)), glyph, @ptrCast(x), @ptrCast(y)) != 0;
    }

    pub fn get_glyph_h_origins(self: *Font, count: c_uint, first_glyph: ?*const Codepoint, glyph_stride: c_uint, first_x: ?*Position, x_stride: c_uint, first_y: ?*Position, y_stride: c_uint) bool {
        return C.hb_font_get_glyph_h_origins(@ptrCast(@alignCast(self)), count, @ptrCast(first_glyph), glyph_stride, @ptrCast(first_x), x_stride, @ptrCast(first_y), y_stride) != 0;
    }

    pub fn get_glyph_v_origins(self: *Font, count: c_uint, first_glyph: ?*const Codepoint, glyph_stride: c_uint, first_x: ?*Position, x_stride: c_uint, first_y: ?*Position, y_stride: c_uint) bool {
        return C.hb_font_get_glyph_v_origins(@ptrCast(@alignCast(self)), count, @ptrCast(first_glyph), glyph_stride, @ptrCast(first_x), x_stride, @ptrCast(first_y), y_stride) != 0;
    }

    pub fn get_glyph_h_kerning(self: *Font, left_glyph: Codepoint, right_glyph: Codepoint) Position {
        return C.hb_font_get_glyph_h_kerning(@ptrCast(@alignCast(self)), left_glyph, right_glyph);
    }

    pub fn get_glyph_extents(self: *Font, glyph: Codepoint, extents: ?*GlyphExtents) bool {
        return C.hb_font_get_glyph_extents(@ptrCast(@alignCast(self)), glyph, @ptrCast(extents)) != 0;
    }

    pub fn get_glyph_contour_point(self: *Font, glyph: Codepoint, point_index: c_uint, x: ?*Position, y: ?*Position) bool {
        return C.hb_font_get_glyph_contour_point(@ptrCast(@alignCast(self)), glyph, point_index, @ptrCast(x), @ptrCast(y)) != 0;
    }

    pub fn get_glyph_name(self: *Font, glyph: Codepoint, name: []u8) bool {
        return C.hb_font_get_glyph_name(@ptrCast(@alignCast(self)), glyph, name.ptr, @intCast(name.len)) != 0;
    }

    pub fn get_glyph_from_name(self: *Font, name: []const u8, glyph: ?*Codepoint) bool {
        return C.hb_font_get_glyph_from_name(@ptrCast(@alignCast(self)), name.ptr, @intCast(name.len), @ptrCast(glyph)) != 0;
    }

    pub fn draw_glyph_or_fail(self: *Font, glyph: Codepoint, dfuncs: ?*DrawFuncs, draw_data: ?*anyopaque) bool {
        return C.hb_font_draw_glyph_or_fail(@ptrCast(@alignCast(self)), glyph, @ptrCast(dfuncs), draw_data) != 0;
    }

    pub fn paint_glyph_or_fail(self: *Font, glyph: Codepoint, pfuncs: ?*PaintFuncs, paint_data: ?*anyopaque, palette_index: c_uint, foreground: Color) bool {
        return C.hb_font_paint_glyph_or_fail(@ptrCast(@alignCast(self)), glyph, @ptrCast(pfuncs), paint_data, palette_index, ColorUtils.to_c(foreground)) != 0;
    }

    pub fn get_glyph(self: *Font, unicode: Codepoint, variation_selector: Codepoint, glyph: ?*Codepoint) bool {
        return C.hb_font_get_glyph(@ptrCast(@alignCast(self)), unicode, variation_selector, @ptrCast(glyph)) != 0;
    }

    pub fn get_extents_for_direction(self: *Font, direction: Direction, extents: ?*FontExtents) void {
        C.hb_font_get_extents_for_direction(@ptrCast(@alignCast(self)), direction.to_c(), @ptrCast(extents));
    }

    pub fn get_glyph_advance_for_direction(self: *Font, glyph: Codepoint, direction: Direction, x: ?*Position, y: ?*Position) void {
        C.hb_font_get_glyph_advance_for_direction(@ptrCast(@alignCast(self)), glyph, direction.to_c(), @ptrCast(x), @ptrCast(y));
    }

    pub fn get_glyph_advances_for_direction(self: *Font, direction: Direction, count: c_uint, first_glyph: ?*const Codepoint, glyph_stride: c_uint, first_advance: ?*Position, advance_stride: c_uint) void {
        C.hb_font_get_glyph_advances_for_direction(@ptrCast(@alignCast(self)), direction.to_c(), count, @ptrCast(first_glyph), glyph_stride, @ptrCast(first_advance), advance_stride);
    }

    pub fn get_glyph_origin_for_direction(self: *Font, glyph: Codepoint, direction: Direction, x: ?*Position, y: ?*Position) void {
        C.hb_font_get_glyph_origin_for_direction(@ptrCast(@alignCast(self)), glyph, direction.to_c(), @ptrCast(x), @ptrCast(y));
    }

    pub fn add_glyph_origin_for_direction(self: *Font, glyph: Codepoint, direction: Direction, x: ?*Position, y: ?*Position) void {
        C.hb_font_add_glyph_origin_for_direction(@ptrCast(@alignCast(self)), glyph, direction.to_c(), @ptrCast(x), @ptrCast(y));
    }

    pub fn subtract_glyph_origin_for_direction(self: *Font, glyph: Codepoint, direction: Direction, x: ?*Position, y: ?*Position) void {
        C.hb_font_subtract_glyph_origin_for_direction(@ptrCast(@alignCast(self)), glyph, direction.to_c(), @ptrCast(x), @ptrCast(y));
    }

    pub fn get_glyph_kerning_for_direction(self: *Font, first_glyph: Codepoint, second_glyph: Codepoint, direction: Direction, x: ?*Position, y: ?*Position) void {
        C.hb_font_get_glyph_kerning_for_direction(@ptrCast(@alignCast(self)), first_glyph, second_glyph, direction.to_c(), @ptrCast(x), @ptrCast(y));
    }

    pub fn get_glyph_extents_for_origin(self: *Font, glyph: Codepoint, direction: Direction, extents: ?*GlyphExtents) bool {
        return C.hb_font_get_glyph_extents_for_origin(@ptrCast(@alignCast(self)), glyph, direction.to_c(), @ptrCast(extents)) != 0;
    }

    pub fn get_glyph_contour_point_for_origin(self: *Font, glyph: Codepoint, point_index: c_uint, direction: Direction, x: ?*Position, y: ?*Position) bool {
        return C.hb_font_get_glyph_contour_point_for_origin(@ptrCast(@alignCast(self)), glyph, point_index, direction.to_c(), @ptrCast(x), @ptrCast(y)) != 0;
    }

    pub fn glyph_to_string(self: *Font, glyph: Codepoint, s: []u8) void {
        C.hb_font_glyph_to_string(@ptrCast(@alignCast(self)), glyph, s.ptr, @intCast(s.len));
    }

    pub fn glyph_from_string(self: *Font, s: []const u8, glyph: ?*Codepoint) bool {
        return C.hb_font_glyph_from_string(@ptrCast(@alignCast(self)), s.ptr, @intCast(s.len), @ptrCast(glyph)) != 0;
    }

    pub fn draw_glyph(self: *Font, glyph: Codepoint, dfuncs: ?*DrawFuncs, draw_data: ?*anyopaque) void {
        C.hb_font_draw_glyph(@ptrCast(@alignCast(self)), glyph, @ptrCast(dfuncs), draw_data);
    }

    pub fn paint_glyph(self: *Font, glyph: Codepoint, pfuncs: ?*PaintFuncs, paint_data: ?*anyopaque, palette_index: c_uint, foreground: Color) void {
        C.hb_font_paint_glyph(@ptrCast(@alignCast(self)), glyph, @ptrCast(pfuncs), paint_data, palette_index, ColorUtils.to_c(foreground));
    }

    pub fn create(face: ?*Face) ?*Font {
        return @ptrCast(C.hb_font_create(@ptrCast(face)));
    }

    pub fn create_sub_font(self: *Font) ?*Font {
        return @ptrCast(C.hb_font_create_sub_font(@ptrCast(@alignCast(self))));
    }

    pub fn get_empty() ?*Font {
        return @ptrCast(C.hb_font_get_empty());
    }

    pub fn reference(self: *Font) ?*Font {
        return @ptrCast(C.hb_font_reference(@ptrCast(@alignCast(self))));
    }

    pub fn destroy(self: *Font) void {
        C.hb_font_destroy(@ptrCast(@alignCast(self)));
    }

    pub fn set_user_data(self: *Font, key: ?*UserDataKey, data: ?*anyopaque, destroy_func: DestroyFunc, replace: bool) bool {
        return C.hb_font_set_user_data(@ptrCast(@alignCast(self)), @ptrCast(key), data, @ptrCast(destroy_func), @intFromBool(replace)) != 0;
    }

    pub fn get_user_data(self: *const Font, key: ?*UserDataKey) ?*anyopaque {
        return @ptrCast(C.hb_font_get_user_data(@ptrCast(@alignCast(self)), @ptrCast(key)));
    }

    pub fn make_immutable(self: *Font) void {
        C.hb_font_make_immutable(@ptrCast(@alignCast(self)));
    }

    pub fn is_immutable(self: *Font) bool {
        return C.hb_font_is_immutable(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn get_serial(self: *Font) c_uint {
        return C.hb_font_get_serial(@ptrCast(@alignCast(self)));
    }

    pub fn changed(self: *Font) void {
        C.hb_font_changed(@ptrCast(@alignCast(self)));
    }

    pub fn set_parent(self: *Font, parent: ?*Font) void {
        C.hb_font_set_parent(@ptrCast(@alignCast(self)), @ptrCast(parent));
    }

    pub fn get_parent(self: *Font) ?*Font {
        return @ptrCast(C.hb_font_get_parent(@ptrCast(@alignCast(self))));
    }

    pub fn set_face(self: *Font, face: ?*Face) void {
        C.hb_font_set_face(@ptrCast(@alignCast(self)), @ptrCast(face));
    }

    pub fn get_face(self: *Font) ?*Face {
        return @ptrCast(C.hb_font_get_face(@ptrCast(@alignCast(self))));
    }

    pub fn set_funcs(self: *Font, klass: ?*FontFuncs, font_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_set_funcs(@ptrCast(@alignCast(self)), @ptrCast(klass), font_data, @ptrCast(destroy_func));
    }

    pub fn set_funcs_data(self: *Font, font_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_set_funcs_data(@ptrCast(@alignCast(self)), font_data, @ptrCast(destroy_func));
    }

    pub fn set_funcs_using(self: *Font, name: [*:0]const u8) bool {
        return C.hb_font_set_funcs_using(@ptrCast(@alignCast(self)), @ptrCast(name)) != 0;
    }

    pub fn list_funcs() ?[*]?[*:0]const u8 {
        return @ptrCast(C.hb_font_list_funcs());
    }

    pub fn set_scale(self: *Font, x_scale: Position, y_scale: Position) void {
        C.hb_font_set_scale(@ptrCast(@alignCast(self)), x_scale, y_scale);
    }

    pub fn get_scale(self: *Font, x_scale: ?*Position, y_scale: ?*Position) void {
        C.hb_font_get_scale(@ptrCast(@alignCast(self)), @ptrCast(x_scale), @ptrCast(y_scale));
    }

    pub fn set_ppem(self: *Font, x_ppem: c_uint, y_ppem: c_uint) void {
        C.hb_font_set_ppem(@ptrCast(@alignCast(self)), x_ppem, y_ppem);
    }

    pub fn get_ppem(self: *Font, x_ppem: ?*c_uint, y_ppem: ?*c_uint) void {
        C.hb_font_get_ppem(@ptrCast(@alignCast(self)), @ptrCast(x_ppem), @ptrCast(y_ppem));
    }

    pub fn set_ptem(self: *Font, ptem: f32) void {
        C.hb_font_set_ptem(@ptrCast(@alignCast(self)), ptem);
    }

    pub fn get_ptem(self: *Font) f32 {
        return C.hb_font_get_ptem(@ptrCast(@alignCast(self)));
    }

    pub fn is_synthetic(self: *Font) bool {
        return C.hb_font_is_synthetic(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn set_synthetic_bold(self: *Font, x_embolden: f32, y_embolden: f32, in_place: bool) void {
        C.hb_font_set_synthetic_bold(@ptrCast(@alignCast(self)), x_embolden, y_embolden, @intFromBool(in_place));
    }

    pub fn get_synthetic_bold(self: *Font, x_embolden: ?*f32, y_embolden: ?*f32, in_place: ?*bool) void {
        var c_in_place: c_int = 0;
        C.hb_font_get_synthetic_bold(@ptrCast(@alignCast(self)), @ptrCast(x_embolden), @ptrCast(y_embolden), &c_in_place);
        if (in_place) |out| out.* = c_in_place != 0;
    }

    pub fn set_synthetic_slant(self: *Font, slant: f32) void {
        C.hb_font_set_synthetic_slant(@ptrCast(@alignCast(self)), slant);
    }

    pub fn get_synthetic_slant(self: *Font) f32 {
        return C.hb_font_get_synthetic_slant(@ptrCast(@alignCast(self)));
    }

    pub fn set_variations(self: *Font, variations: []const Variation) void {
        C.hb_font_set_variations(@ptrCast(@alignCast(self)), @ptrCast(variations.ptr), @intCast(variations.len));
    }

    pub fn set_variation(self: *Font, tag: Tag, value: f32) void {
        C.hb_font_set_variation(@ptrCast(@alignCast(self)), tag.to_c(), value);
    }

    pub fn set_var_coords_design(self: *Font, coords: []const f32) void {
        C.hb_font_set_var_coords_design(@ptrCast(@alignCast(self)), @ptrCast(coords.ptr), @intCast(coords.len));
    }

    pub fn get_var_coords_design(self: *Font, length: ?*c_uint) ?[*]const f32 {
        return @ptrCast(C.hb_font_get_var_coords_design(@ptrCast(@alignCast(self)), @ptrCast(length)));
    }

    pub fn set_var_coords_normalized(self: *Font, coords: []const c_int) void {
        C.hb_font_set_var_coords_normalized(@ptrCast(@alignCast(self)), @ptrCast(coords.ptr), @intCast(coords.len));
    }

    pub fn get_var_coords_normalized(self: *Font, length: ?*c_uint) ?[*]const c_int {
        return @ptrCast(C.hb_font_get_var_coords_normalized(@ptrCast(@alignCast(self)), @ptrCast(length)));
    }

    pub fn set_var_named_instance(self: *Font, instance_index: c_uint) void {
        C.hb_font_set_var_named_instance(@ptrCast(@alignCast(self)), instance_index);
    }

    pub fn get_var_named_instance(self: *Font) c_uint {
        return C.hb_font_get_var_named_instance(@ptrCast(@alignCast(self)));
    }

    pub fn get_glyph_v_kerning(self: *Font, top_glyph: Codepoint, bottom_glyph: Codepoint) Position {
        return C.hb_font_get_glyph_v_kerning(@ptrCast(@alignCast(self)), top_glyph, bottom_glyph);
    }

    pub fn get_glyph_shape(self: *Font, glyph: Codepoint, dfuncs: ?*DrawFuncs, draw_data: ?*anyopaque) void {
        C.hb_font_get_glyph_shape(@ptrCast(@alignCast(self)), glyph, @ptrCast(dfuncs), draw_data);
    }

    pub fn shape(self: *Font, buffer: ?*Buffer, features: []const Feature) void {
        C.hb_shape(@ptrCast(@alignCast(self)), @ptrCast(buffer), @ptrCast(features.ptr), @intCast(features.len));
    }

    pub fn shape_full(self: *Font, buffer: ?*Buffer, features: []const Feature, shaper_list: ?*const ?*const u8) bool {
        return C.hb_shape_full(@ptrCast(@alignCast(self)), @ptrCast(buffer), @ptrCast(features.ptr), @intCast(features.len), @ptrCast(shaper_list)) != 0;
    }

    pub fn style_get_value(self: *Font, style_tag: StyleTag) f32 {
        return C.hb_style_get_value(@ptrCast(@alignCast(self)), style_tag.to_c());
    }

    pub fn ot_color_glyph_reference_png(self: *Font, glyph: Codepoint) ?*Blob {
        return @ptrCast(C.hb_ot_color_glyph_reference_png(@ptrCast(@alignCast(self)), glyph));
    }

    pub fn set_ot_funcs(self: *Font) void {
        C.hb_ot_font_set_funcs(@ptrCast(@alignCast(self)));
    }

    pub fn ot_layout_get_ligature_carets(self: *Font, direction: Direction, glyph: Codepoint, start_offset: c_uint, caret_count: ?*c_uint, caret_array: ?*Position) c_uint {
        return C.hb_ot_layout_get_ligature_carets(@ptrCast(@alignCast(self)), direction.to_c(), glyph, start_offset, @ptrCast(caret_count), @ptrCast(caret_array));
    }

    pub fn ot_layout_lookup_get_optical_bound(self: *Font, lookup_index: c_uint, direction: Direction, glyph: Codepoint) Position {
        return C.hb_ot_layout_lookup_get_optical_bound(@ptrCast(@alignCast(self)), lookup_index, direction.to_c(), glyph);
    }

    pub fn ot_layout_get_font_extents(self: *Font, direction: Direction, script_tag: Tag, language_tag: Tag, extents: ?*FontExtents) bool {
        return C.hb_ot_layout_get_font_extents(@ptrCast(@alignCast(self)), direction.to_c(), script_tag.to_c(), language_tag.to_c(), @ptrCast(extents)) != 0;
    }

    pub fn ot_layout_get_font_extents2(self: *Font, direction: Direction, script: Script, language: ?*const Language, extents: ?*FontExtents) bool {
        return C.hb_ot_layout_get_font_extents2(@ptrCast(@alignCast(self)), direction.to_c(), script.to_c(), @ptrCast(@alignCast(language)), @ptrCast(extents)) != 0;
    }

    pub fn ot_layout_get_baseline(self: *Font, baseline_tag: OtLayoutBaselineTag, direction: Direction, script_tag: Tag, language_tag: Tag, coord: ?*Position) bool {
        return C.hb_ot_layout_get_baseline(@ptrCast(@alignCast(self)), baseline_tag.to_c(), direction.to_c(), script_tag.to_c(), language_tag.to_c(), @ptrCast(coord)) != 0;
    }

    pub fn ot_layout_get_baseline2(self: *Font, baseline_tag: OtLayoutBaselineTag, direction: Direction, script: Script, language: ?*const Language, coord: ?*Position) bool {
        return C.hb_ot_layout_get_baseline2(@ptrCast(@alignCast(self)), baseline_tag.to_c(), direction.to_c(), script.to_c(), @ptrCast(@alignCast(language)), @ptrCast(coord)) != 0;
    }

    pub fn ot_layout_get_baseline_with_fallback(self: *Font, baseline_tag: OtLayoutBaselineTag, direction: Direction, script_tag: Tag, language_tag: Tag, coord: ?*Position) void {
        C.hb_ot_layout_get_baseline_with_fallback(@ptrCast(@alignCast(self)), baseline_tag.to_c(), direction.to_c(), script_tag.to_c(), language_tag.to_c(), @ptrCast(coord));
    }

    pub fn ot_layout_get_baseline_with_fallback2(self: *Font, baseline_tag: OtLayoutBaselineTag, direction: Direction, script: Script, language: ?*const Language, coord: ?*Position) void {
        C.hb_ot_layout_get_baseline_with_fallback2(@ptrCast(@alignCast(self)), baseline_tag.to_c(), direction.to_c(), script.to_c(), @ptrCast(@alignCast(language)), @ptrCast(coord));
    }

    pub fn ot_math_get_constant(self: *Font, constant: OtMathConstant) Position {
        return C.hb_ot_math_get_constant(@ptrCast(@alignCast(self)), constant.to_c());
    }

    pub fn ot_math_get_glyph_italics_correction(self: *Font, glyph: Codepoint) Position {
        return C.hb_ot_math_get_glyph_italics_correction(@ptrCast(@alignCast(self)), glyph);
    }

    pub fn ot_math_get_glyph_top_accent_attachment(self: *Font, glyph: Codepoint) Position {
        return C.hb_ot_math_get_glyph_top_accent_attachment(@ptrCast(@alignCast(self)), glyph);
    }

    pub fn ot_math_get_glyph_kerning(self: *Font, glyph: Codepoint, kern: OtMathKern, correction_height: Position) Position {
        return C.hb_ot_math_get_glyph_kerning(@ptrCast(@alignCast(self)), glyph, kern.to_c(), correction_height);
    }

    pub fn ot_math_get_glyph_kernings(self: *Font, glyph: Codepoint, kern: OtMathKern, start_offset: c_uint, entries_count: ?*c_uint, kern_entries: ?*OtMathKernEntry) c_uint {
        return C.hb_ot_math_get_glyph_kernings(@ptrCast(@alignCast(self)), glyph, kern.to_c(), start_offset, @ptrCast(entries_count), @ptrCast(kern_entries));
    }

    pub fn ot_math_get_glyph_variants(self: *Font, glyph: Codepoint, direction: Direction, start_offset: c_uint, variants_count: ?*c_uint, variants: ?*OtMathGlyphVariant) c_uint {
        return C.hb_ot_math_get_glyph_variants(@ptrCast(@alignCast(self)), glyph, direction.to_c(), start_offset, @ptrCast(variants_count), @ptrCast(variants));
    }

    pub fn ot_math_get_min_connector_overlap(self: *Font, direction: Direction) Position {
        return C.hb_ot_math_get_min_connector_overlap(@ptrCast(@alignCast(self)), direction.to_c());
    }

    pub fn ot_math_get_glyph_assembly(self: *Font, glyph: Codepoint, direction: Direction, start_offset: c_uint, parts_count: ?*c_uint, parts: ?*OtMathGlyphPart, italics_correction: ?*Position) c_uint {
        return C.hb_ot_math_get_glyph_assembly(@ptrCast(@alignCast(self)), glyph, direction.to_c(), start_offset, @ptrCast(parts_count), @ptrCast(parts), @ptrCast(italics_correction));
    }

    pub fn ot_metrics_get_position(self: *Font, metrics_tag: OtMetricsTag, position: ?*Position) bool {
        return C.hb_ot_metrics_get_position(@ptrCast(@alignCast(self)), metrics_tag.to_c(), @ptrCast(position)) != 0;
    }

    pub fn ot_metrics_get_position_with_fallback(self: *Font, metrics_tag: OtMetricsTag, position: ?*Position) void {
        C.hb_ot_metrics_get_position_with_fallback(@ptrCast(@alignCast(self)), metrics_tag.to_c(), @ptrCast(position));
    }

    pub fn ot_metrics_get_variation(self: *Font, metrics_tag: OtMetricsTag) f32 {
        return C.hb_ot_metrics_get_variation(@ptrCast(@alignCast(self)), metrics_tag.to_c());
    }

    pub fn ot_metrics_get_x_variation(self: *Font, metrics_tag: OtMetricsTag) Position {
        return C.hb_ot_metrics_get_x_variation(@ptrCast(@alignCast(self)), metrics_tag.to_c());
    }

    pub fn ot_metrics_get_y_variation(self: *Font, metrics_tag: OtMetricsTag) Position {
        return C.hb_ot_metrics_get_y_variation(@ptrCast(@alignCast(self)), metrics_tag.to_c());
    }

    pub fn ot_shape_glyphs_closure(self: *Font, buffer: ?*Buffer, features: []const Feature, glyphs: ?*Set) void {
        C.hb_ot_shape_glyphs_closure(@ptrCast(@alignCast(self)), @ptrCast(buffer), @ptrCast(features.ptr), @intCast(features.len), @ptrCast(glyphs));
    }
};

pub const Blob = opaque {
    pub const to_c = c_opaque_conversions(Blob, C.struct_hb_blob_t).to_c;
    pub const from_c = c_opaque_conversions(Blob, C.struct_hb_blob_t).from_c;
    pub const to_c_ptr = c_opaque_conversions(Blob, C.struct_hb_blob_t).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Blob, C.struct_hb_blob_t).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Blob, C.struct_hb_blob_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Blob, C.struct_hb_blob_t).from_c_ptr_const;
    pub fn create(data: []const u8, mode: MemoryMode, user_data: ?*anyopaque, destroy_func: DestroyFunc) ?*Blob {
        return @ptrCast(C.hb_blob_create(data.ptr, @intCast(data.len), mode.to_c(), user_data, @ptrCast(destroy_func)));
    }

    pub fn create_or_fail(data: []const u8, mode: MemoryMode, user_data: ?*anyopaque, destroy_func: DestroyFunc) ?*Blob {
        return @ptrCast(C.hb_blob_create_or_fail(data.ptr, @intCast(data.len), mode.to_c(), user_data, @ptrCast(destroy_func)));
    }

    pub fn create_from_file(file_name: [*:0]const u8) ?*Blob {
        return @ptrCast(C.hb_blob_create_from_file(@ptrCast(file_name)));
    }

    pub fn create_from_file_or_fail(file_name: [*:0]const u8) ?*Blob {
        return @ptrCast(C.hb_blob_create_from_file_or_fail(@ptrCast(file_name)));
    }

    pub fn create_sub_blob(self: *Blob, offset: c_uint, length: c_uint) ?*Blob {
        return @ptrCast(C.hb_blob_create_sub_blob(@ptrCast(@alignCast(self)), offset, length));
    }

    pub fn copy_writable_or_fail(self: *Blob) ?*Blob {
        return @ptrCast(C.hb_blob_copy_writable_or_fail(@ptrCast(@alignCast(self))));
    }

    pub fn get_empty() ?*Blob {
        return @ptrCast(C.hb_blob_get_empty());
    }

    pub fn reference(self: *Blob) ?*Blob {
        return @ptrCast(C.hb_blob_reference(@ptrCast(@alignCast(self))));
    }

    pub fn destroy(self: *Blob) void {
        C.hb_blob_destroy(@ptrCast(@alignCast(self)));
    }

    pub fn set_user_data(self: *Blob, key: ?*UserDataKey, data: ?*anyopaque, destroy_func: DestroyFunc, replace: bool) bool {
        return C.hb_blob_set_user_data(@ptrCast(@alignCast(self)), @ptrCast(key), data, @ptrCast(destroy_func), @intFromBool(replace)) != 0;
    }

    pub fn get_user_data(self: *const Blob, key: ?*UserDataKey) ?*anyopaque {
        return @ptrCast(C.hb_blob_get_user_data(@ptrCast(@alignCast(self)), @ptrCast(key)));
    }

    pub fn make_immutable(self: *Blob) void {
        C.hb_blob_make_immutable(@ptrCast(@alignCast(self)));
    }

    pub fn is_immutable(self: *Blob) bool {
        return C.hb_blob_is_immutable(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn get_length(self: *Blob) c_uint {
        return C.hb_blob_get_length(@ptrCast(@alignCast(self)));
    }

    pub fn get_data(self: *Blob, length: ?*c_uint) ?[*]const u8 {
        return @ptrCast(C.hb_blob_get_data(@ptrCast(@alignCast(self)), @ptrCast(length)));
    }

    pub fn get_data_writable(self: *Blob, length: ?*c_uint) ?[*]u8 {
        return @ptrCast(C.hb_blob_get_data_writable(@ptrCast(@alignCast(self)), @ptrCast(length)));
    }

    pub fn face_count(self: *Blob) c_uint {
        return C.hb_face_count(@ptrCast(@alignCast(self)));
    }
};

pub const UnicodeFuncs = opaque {
    pub const to_c = c_opaque_conversions(UnicodeFuncs, C.struct_hb_unicode_funcs_t).to_c;
    pub const from_c = c_opaque_conversions(UnicodeFuncs, C.struct_hb_unicode_funcs_t).from_c;
    pub const to_c_ptr = c_opaque_conversions(UnicodeFuncs, C.struct_hb_unicode_funcs_t).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(UnicodeFuncs, C.struct_hb_unicode_funcs_t).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(UnicodeFuncs, C.struct_hb_unicode_funcs_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(UnicodeFuncs, C.struct_hb_unicode_funcs_t).from_c_ptr_const;
    pub fn get_default() ?*UnicodeFuncs {
        return @ptrCast(C.hb_unicode_funcs_get_default());
    }

    pub fn create(parent: ?*UnicodeFuncs) ?*UnicodeFuncs {
        return @ptrCast(C.hb_unicode_funcs_create(@ptrCast(@alignCast(parent))));
    }

    pub fn get_empty() ?*UnicodeFuncs {
        return @ptrCast(C.hb_unicode_funcs_get_empty());
    }

    pub fn reference(self: *UnicodeFuncs) ?*UnicodeFuncs {
        return @ptrCast(C.hb_unicode_funcs_reference(@ptrCast(@alignCast(self))));
    }

    pub fn destroy(self: *UnicodeFuncs) void {
        C.hb_unicode_funcs_destroy(@ptrCast(@alignCast(self)));
    }

    pub fn set_user_data(self: *UnicodeFuncs, key: ?*UserDataKey, data: ?*anyopaque, destroy_func: DestroyFunc, replace: bool) bool {
        return C.hb_unicode_funcs_set_user_data(@ptrCast(@alignCast(self)), @ptrCast(key), data, @ptrCast(destroy_func), @intFromBool(replace)) != 0;
    }

    pub fn get_user_data(self: *const UnicodeFuncs, key: ?*UserDataKey) ?*anyopaque {
        return @ptrCast(C.hb_unicode_funcs_get_user_data(@ptrCast(@alignCast(self)), @ptrCast(key)));
    }

    pub fn make_immutable(self: *UnicodeFuncs) void {
        C.hb_unicode_funcs_make_immutable(@ptrCast(@alignCast(self)));
    }

    pub fn is_immutable(self: *UnicodeFuncs) bool {
        return C.hb_unicode_funcs_is_immutable(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn get_parent(self: *UnicodeFuncs) ?*UnicodeFuncs {
        return @ptrCast(C.hb_unicode_funcs_get_parent(@ptrCast(@alignCast(self))));
    }

    pub fn set_combining_class_func(self: *UnicodeFuncs, func: UnicodeCombiningClassFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_unicode_funcs_set_combining_class_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_general_category_func(self: *UnicodeFuncs, func: UnicodeGeneralCategoryFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_unicode_funcs_set_general_category_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_mirroring_func(self: *UnicodeFuncs, func: UnicodeMirroringFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_unicode_funcs_set_mirroring_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_script_func(self: *UnicodeFuncs, func: UnicodeScriptFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_unicode_funcs_set_script_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_compose_func(self: *UnicodeFuncs, func: UnicodeComposeFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_unicode_funcs_set_compose_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_decompose_func(self: *UnicodeFuncs, func: UnicodeDecomposeFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_unicode_funcs_set_decompose_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn combining_class(self: *UnicodeFuncs, unicode: Codepoint) UnicodeCombiningClass {
        return UnicodeCombiningClass.from_c(C.hb_unicode_combining_class(@ptrCast(@alignCast(self)), unicode));
    }

    pub fn general_category(self: *UnicodeFuncs, unicode: Codepoint) UnicodeGeneralCategory {
        return UnicodeGeneralCategory.from_c(C.hb_unicode_general_category(@ptrCast(@alignCast(self)), unicode));
    }

    pub fn mirroring(self: *UnicodeFuncs, unicode: Codepoint) Codepoint {
        return C.hb_unicode_mirroring(@ptrCast(@alignCast(self)), unicode);
    }

    pub fn script(self: *UnicodeFuncs, unicode: Codepoint) Script {
        return Script.from_c(C.hb_unicode_script(@ptrCast(@alignCast(self)), unicode));
    }

    pub fn compose(self: *UnicodeFuncs, a: Codepoint, b: Codepoint, ab: ?*Codepoint) bool {
        return C.hb_unicode_compose(@ptrCast(@alignCast(self)), a, b, @ptrCast(ab)) != 0;
    }

    pub fn decompose(self: *UnicodeFuncs, ab: Codepoint, a: ?*Codepoint, b: ?*Codepoint) bool {
        return C.hb_unicode_decompose(@ptrCast(@alignCast(self)), ab, @ptrCast(a), @ptrCast(b)) != 0;
    }

    pub fn set_eastasian_width_func(self: *UnicodeFuncs, func: UnicodeEastasianWidthFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_unicode_funcs_set_eastasian_width_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn eastasian_width(self: *UnicodeFuncs, unicode: Codepoint) c_uint {
        return C.hb_unicode_eastasian_width(@ptrCast(@alignCast(self)), unicode);
    }

    pub fn set_decompose_compatibility_func(self: *UnicodeFuncs, func: UnicodeDecomposeCompatibilityFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_unicode_funcs_set_decompose_compatibility_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn decompose_compatibility(self: *UnicodeFuncs, u: Codepoint, decomposed: ?*Codepoint) c_uint {
        return C.hb_unicode_decompose_compatibility(@ptrCast(@alignCast(self)), u, @ptrCast(decomposed));
    }
};

pub const Set = opaque {
    pub const to_c = c_opaque_conversions(Set, C.struct_hb_set_t).to_c;
    pub const from_c = c_opaque_conversions(Set, C.struct_hb_set_t).from_c;
    pub const to_c_ptr = c_opaque_conversions(Set, C.struct_hb_set_t).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Set, C.struct_hb_set_t).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Set, C.struct_hb_set_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Set, C.struct_hb_set_t).from_c_ptr_const;
    pub const INVALID: Codepoint = C.HB_SET_VALUE_INVALID;
    pub fn create() ?*Set {
        return @ptrCast(C.hb_set_create());
    }

    pub fn get_empty() ?*Set {
        return @ptrCast(C.hb_set_get_empty());
    }

    pub fn reference(self: *Set) ?*Set {
        return @ptrCast(C.hb_set_reference(@ptrCast(@alignCast(self))));
    }

    pub fn destroy(self: *Set) void {
        C.hb_set_destroy(@ptrCast(@alignCast(self)));
    }

    pub fn set_user_data(self: *Set, key: ?*UserDataKey, data: ?*anyopaque, destroy_func: DestroyFunc, replace: bool) bool {
        return C.hb_set_set_user_data(@ptrCast(@alignCast(self)), @ptrCast(key), data, @ptrCast(destroy_func), @intFromBool(replace)) != 0;
    }

    pub fn get_user_data(self: *const Set, key: ?*UserDataKey) ?*anyopaque {
        return @ptrCast(C.hb_set_get_user_data(@ptrCast(@alignCast(self)), @ptrCast(key)));
    }

    pub fn allocation_successful(self: *const Set) bool {
        return C.hb_set_allocation_successful(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn copy(self: *const Set) ?*Set {
        return @ptrCast(C.hb_set_copy(@ptrCast(@alignCast(self))));
    }

    pub fn clear(self: *Set) void {
        C.hb_set_clear(@ptrCast(@alignCast(self)));
    }

    pub fn is_empty(self: *const Set) bool {
        return C.hb_set_is_empty(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn invert(self: *Set) void {
        C.hb_set_invert(@ptrCast(@alignCast(self)));
    }

    pub fn is_inverted(self: *const Set) bool {
        return C.hb_set_is_inverted(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn has(self: *const Set, codepoint: Codepoint) bool {
        return C.hb_set_has(@ptrCast(@alignCast(self)), codepoint) != 0;
    }

    pub fn add(self: *Set, codepoint: Codepoint) void {
        C.hb_set_add(@ptrCast(@alignCast(self)), codepoint);
    }

    pub fn add_range(self: *Set, first: Codepoint, last: Codepoint) void {
        C.hb_set_add_range(@ptrCast(@alignCast(self)), first, last);
    }

    pub fn add_sorted_array(self: *Set, sorted_codepoints: []const Codepoint) void {
        C.hb_set_add_sorted_array(@ptrCast(@alignCast(self)), sorted_codepoints.ptr, @intCast(sorted_codepoints.len));
    }

    pub fn del(self: *Set, codepoint: Codepoint) void {
        C.hb_set_del(@ptrCast(@alignCast(self)), codepoint);
    }

    pub fn del_range(self: *Set, first: Codepoint, last: Codepoint) void {
        C.hb_set_del_range(@ptrCast(@alignCast(self)), first, last);
    }

    pub fn is_equal(self: *const Set, other: ?*const Set) bool {
        return C.hb_set_is_equal(@ptrCast(@alignCast(self)), @ptrCast(other)) != 0;
    }

    pub fn intersects(self: *const Set, other: ?*const Set) bool {
        return C.hb_set_intersects(@ptrCast(@alignCast(self)), @ptrCast(other)) != 0;
    }

    pub fn hash(self: *const Set) c_uint {
        return C.hb_set_hash(@ptrCast(@alignCast(self)));
    }

    pub fn is_subset(self: *const Set, larger_set: ?*const Set) bool {
        return C.hb_set_is_subset(@ptrCast(@alignCast(self)), @ptrCast(larger_set)) != 0;
    }

    pub fn set(self: *Set, other: ?*const Set) void {
        C.hb_set_set(@ptrCast(@alignCast(self)), @ptrCast(other));
    }

    pub fn @"union"(self: *Set, other: ?*const Set) void {
        C.hb_set_union(@ptrCast(@alignCast(self)), @ptrCast(other));
    }

    pub fn intersect(self: *Set, other: ?*const Set) void {
        C.hb_set_intersect(@ptrCast(@alignCast(self)), @ptrCast(other));
    }

    pub fn subtract(self: *Set, other: ?*const Set) void {
        C.hb_set_subtract(@ptrCast(@alignCast(self)), @ptrCast(other));
    }

    pub fn symmetric_difference(self: *Set, other: ?*const Set) void {
        C.hb_set_symmetric_difference(@ptrCast(@alignCast(self)), @ptrCast(other));
    }

    pub fn get_population(self: *const Set) c_uint {
        return C.hb_set_get_population(@ptrCast(@alignCast(self)));
    }

    pub fn get_min(self: *const Set) Codepoint {
        return C.hb_set_get_min(@ptrCast(@alignCast(self)));
    }

    pub fn get_max(self: *const Set) Codepoint {
        return C.hb_set_get_max(@ptrCast(@alignCast(self)));
    }

    pub fn next(self: *const Set, codepoint: ?*Codepoint) bool {
        return C.hb_set_next(@ptrCast(@alignCast(self)), @ptrCast(codepoint)) != 0;
    }

    pub fn previous(self: *const Set, codepoint: ?*Codepoint) bool {
        return C.hb_set_previous(@ptrCast(@alignCast(self)), @ptrCast(codepoint)) != 0;
    }

    pub fn next_range(self: *const Set, first: ?*Codepoint, last: ?*Codepoint) bool {
        return C.hb_set_next_range(@ptrCast(@alignCast(self)), @ptrCast(first), @ptrCast(last)) != 0;
    }

    pub fn previous_range(self: *const Set, first: ?*Codepoint, last: ?*Codepoint) bool {
        return C.hb_set_previous_range(@ptrCast(@alignCast(self)), @ptrCast(first), @ptrCast(last)) != 0;
    }

    pub fn next_many(self: *const Set, codepoint: Codepoint, out: ?*Codepoint, size: c_uint) c_uint {
        return C.hb_set_next_many(@ptrCast(@alignCast(self)), codepoint, @ptrCast(out), size);
    }
};

pub const Map = opaque {
    pub const to_c = c_opaque_conversions(Map, C.struct_hb_map_t).to_c;
    pub const from_c = c_opaque_conversions(Map, C.struct_hb_map_t).from_c;
    pub const to_c_ptr = c_opaque_conversions(Map, C.struct_hb_map_t).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Map, C.struct_hb_map_t).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Map, C.struct_hb_map_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Map, C.struct_hb_map_t).from_c_ptr_const;
    pub const INVALID: Codepoint = C.HB_MAP_VALUE_INVALID;
    pub fn create() ?*Map {
        return @ptrCast(C.hb_map_create());
    }

    pub fn get_empty() ?*Map {
        return @ptrCast(C.hb_map_get_empty());
    }

    pub fn reference(self: *Map) ?*Map {
        return @ptrCast(C.hb_map_reference(@ptrCast(@alignCast(self))));
    }

    pub fn destroy(self: *Map) void {
        C.hb_map_destroy(@ptrCast(@alignCast(self)));
    }

    pub fn set_user_data(self: *Map, key: ?*UserDataKey, data: ?*anyopaque, destroy_func: DestroyFunc, replace: bool) bool {
        return C.hb_map_set_user_data(@ptrCast(@alignCast(self)), @ptrCast(key), data, @ptrCast(destroy_func), @intFromBool(replace)) != 0;
    }

    pub fn get_user_data(self: *const Map, key: ?*UserDataKey) ?*anyopaque {
        return @ptrCast(C.hb_map_get_user_data(@ptrCast(@alignCast(self)), @ptrCast(key)));
    }

    pub fn allocation_successful(self: *const Map) bool {
        return C.hb_map_allocation_successful(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn copy(self: *const Map) ?*Map {
        return @ptrCast(C.hb_map_copy(@ptrCast(@alignCast(self))));
    }

    pub fn clear(self: *Map) void {
        C.hb_map_clear(@ptrCast(@alignCast(self)));
    }

    pub fn is_empty(self: *const Map) bool {
        return C.hb_map_is_empty(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn get_population(self: *const Map) c_uint {
        return C.hb_map_get_population(@ptrCast(@alignCast(self)));
    }

    pub fn is_equal(self: *const Map, other: ?*const Map) bool {
        return C.hb_map_is_equal(@ptrCast(@alignCast(self)), @ptrCast(other)) != 0;
    }

    pub fn hash(self: *const Map) c_uint {
        return C.hb_map_hash(@ptrCast(@alignCast(self)));
    }

    pub fn set(self: *Map, key: Codepoint, value: Codepoint) void {
        C.hb_map_set(@ptrCast(@alignCast(self)), key, value);
    }

    pub fn get(self: *const Map, key: Codepoint) Codepoint {
        return C.hb_map_get(@ptrCast(@alignCast(self)), key);
    }

    pub fn del(self: *Map, key: Codepoint) void {
        C.hb_map_del(@ptrCast(@alignCast(self)), key);
    }

    pub fn has(self: *const Map, key: Codepoint) bool {
        return C.hb_map_has(@ptrCast(@alignCast(self)), key) != 0;
    }

    pub fn update(self: *Map, other: ?*const Map) void {
        C.hb_map_update(@ptrCast(@alignCast(self)), @ptrCast(other));
    }

    pub fn next(self: *const Map, idx: ?*c_int, key: ?*Codepoint, value: ?*Codepoint) bool {
        return C.hb_map_next(@ptrCast(@alignCast(self)), @ptrCast(idx), @ptrCast(key), @ptrCast(value)) != 0;
    }

    pub fn keys(self: *const Map, keys_out: ?*Set) void {
        C.hb_map_keys(@ptrCast(@alignCast(self)), @ptrCast(keys_out));
    }

    pub fn values(self: *const Map, values_out: ?*Set) void {
        C.hb_map_values(@ptrCast(@alignCast(self)), @ptrCast(values_out));
    }
};

pub const Face = opaque {
    pub const to_c = c_opaque_conversions(Face, C.struct_hb_face_t).to_c;
    pub const from_c = c_opaque_conversions(Face, C.struct_hb_face_t).from_c;
    pub const to_c_ptr = c_opaque_conversions(Face, C.struct_hb_face_t).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Face, C.struct_hb_face_t).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Face, C.struct_hb_face_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Face, C.struct_hb_face_t).from_c_ptr_const;
    pub fn create(blob: ?*Blob, index: c_uint) ?*Face {
        return @ptrCast(C.hb_face_create(@ptrCast(blob), index));
    }

    pub fn create_or_fail(blob: ?*Blob, index: c_uint) ?*Face {
        return @ptrCast(C.hb_face_create_or_fail(@ptrCast(blob), index));
    }

    pub fn create_or_fail_using(blob: ?*Blob, index: c_uint, loader_name: ?[*:0]const u8) ?*Face {
        return @ptrCast(C.hb_face_create_or_fail_using(@ptrCast(blob), index, @ptrCast(loader_name)));
    }

    pub fn create_from_file_or_fail(file_name: [*:0]const u8, index: c_uint) ?*Face {
        return @ptrCast(C.hb_face_create_from_file_or_fail(@ptrCast(file_name), index));
    }

    pub fn create_from_file_or_fail_using(file_name: [*:0]const u8, index: c_uint, loader_name: ?[*:0]const u8) ?*Face {
        return @ptrCast(C.hb_face_create_from_file_or_fail_using(@ptrCast(file_name), index, @ptrCast(loader_name)));
    }

    pub fn list_loaders() ?[*]?[*:0]const u8 {
        return @ptrCast(C.hb_face_list_loaders());
    }

    pub fn create_for_tables(reference_table_func: ReferenceTableFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) ?*Face {
        return @ptrCast(C.hb_face_create_for_tables(@ptrCast(reference_table_func), user_data, @ptrCast(destroy_func)));
    }

    pub fn get_empty() ?*Face {
        return @ptrCast(C.hb_face_get_empty());
    }

    pub fn reference(self: *Face) ?*Face {
        return @ptrCast(C.hb_face_reference(@ptrCast(@alignCast(self))));
    }

    pub fn destroy(self: *Face) void {
        C.hb_face_destroy(@ptrCast(@alignCast(self)));
    }

    pub fn set_user_data(self: *Face, key: ?*UserDataKey, data: ?*anyopaque, destroy_func: DestroyFunc, replace: bool) bool {
        return C.hb_face_set_user_data(@ptrCast(@alignCast(self)), @ptrCast(key), data, @ptrCast(destroy_func), @intFromBool(replace)) != 0;
    }

    pub fn get_user_data(self: *const Face, key: ?*UserDataKey) ?*anyopaque {
        return @ptrCast(C.hb_face_get_user_data(@ptrCast(@alignCast(self)), @ptrCast(key)));
    }

    pub fn make_immutable(self: *Face) void {
        C.hb_face_make_immutable(@ptrCast(@alignCast(self)));
    }

    pub fn is_immutable(self: *Face) bool {
        return C.hb_face_is_immutable(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn reference_table(self: *const Face, tag: Tag) ?*Blob {
        return @ptrCast(C.hb_face_reference_table(@ptrCast(@alignCast(self)), tag.to_c()));
    }

    pub fn reference_blob(self: *Face) ?*Blob {
        return @ptrCast(C.hb_face_reference_blob(@ptrCast(@alignCast(self))));
    }

    pub fn set_index(self: *Face, index: c_uint) void {
        C.hb_face_set_index(@ptrCast(@alignCast(self)), index);
    }

    pub fn get_index(self: *const Face) c_uint {
        return C.hb_face_get_index(@ptrCast(@alignCast(self)));
    }

    pub fn set_upem(self: *Face, upem: c_uint) void {
        C.hb_face_set_upem(@ptrCast(@alignCast(self)), upem);
    }

    pub fn get_upem(self: *const Face) c_uint {
        return C.hb_face_get_upem(@ptrCast(@alignCast(self)));
    }

    pub fn set_glyph_count(self: *Face, glyph_count: c_uint) void {
        C.hb_face_set_glyph_count(@ptrCast(@alignCast(self)), glyph_count);
    }

    pub fn get_glyph_count(self: *const Face) c_uint {
        return C.hb_face_get_glyph_count(@ptrCast(@alignCast(self)));
    }

    pub fn set_get_table_tags_func(self: *Face, func: GetTableTagsFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_face_set_get_table_tags_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn get_table_tags(self: *const Face, start_offset: c_uint, table_count: ?*c_uint, table_tags: ?*Tag) c_uint {
        return C.hb_face_get_table_tags(@ptrCast(@alignCast(self)), start_offset, @ptrCast(table_count), @ptrCast(table_tags));
    }

    pub fn collect_unicodes(self: *Face, out: ?*Set) void {
        C.hb_face_collect_unicodes(@ptrCast(@alignCast(self)), @ptrCast(out));
    }

    pub fn collect_nominal_glyph_mapping(self: *Face, mapping: ?*Map, unicodes: ?*Set) void {
        C.hb_face_collect_nominal_glyph_mapping(@ptrCast(@alignCast(self)), @ptrCast(mapping), @ptrCast(unicodes));
    }

    pub fn collect_variation_selectors(self: *Face, out: ?*Set) void {
        C.hb_face_collect_variation_selectors(@ptrCast(@alignCast(self)), @ptrCast(out));
    }

    pub fn collect_variation_unicodes(self: *Face, variation_selector: Codepoint, out: ?*Set) void {
        C.hb_face_collect_variation_unicodes(@ptrCast(@alignCast(self)), variation_selector, @ptrCast(out));
    }

    pub fn builder_create() ?*Face {
        return @ptrCast(C.hb_face_builder_create());
    }

    pub fn builder_add_table(self: *Face, tag: Tag, blob: ?*Blob) bool {
        return C.hb_face_builder_add_table(@ptrCast(@alignCast(self)), tag.to_c(), @ptrCast(blob)) != 0;
    }

    pub fn builder_sort_tables(self: *Face, tags: ?*const Tag) void {
        C.hb_face_builder_sort_tables(@ptrCast(@alignCast(self)), @ptrCast(tags));
    }

    pub fn ot_fetch_bits(self: *Face, tag: OtBitsTag) u32 {
        return C.hb_ot_fetch_bits(@ptrCast(@alignCast(self)), tag.to_c());
    }

    pub fn ot_fetch_number(self: *Face, tag: OtNumberTag) i32 {
        return C.hb_ot_fetch_number(@ptrCast(@alignCast(self)), tag.to_c());
    }

    pub fn ot_name_list_names(self: *Face, num_entries: ?*c_uint) ?[*]const OtNameEntry {
        return @ptrCast(C.hb_ot_name_list_names(@ptrCast(@alignCast(self)), @ptrCast(num_entries)));
    }

    pub fn ot_name_get_utf8(self: *Face, name_id: OtNameId, language: ?*const Language, text_size: ?*c_uint, text: ?*u8) c_uint {
        return C.hb_ot_name_get_utf8(@ptrCast(@alignCast(self)), name_id.to_c(), @ptrCast(@alignCast(language)), @ptrCast(text_size), @ptrCast(text));
    }

    pub fn ot_name_get_utf16(self: *Face, name_id: OtNameId, language: ?*const Language, text_size: ?*c_uint, text: ?*u16) c_uint {
        return C.hb_ot_name_get_utf16(@ptrCast(@alignCast(self)), name_id.to_c(), @ptrCast(@alignCast(language)), @ptrCast(text_size), @ptrCast(text));
    }

    pub fn ot_name_get_utf32(self: *Face, name_id: OtNameId, language: ?*const Language, text_size: ?*c_uint, text: ?*u32) c_uint {
        return C.hb_ot_name_get_utf32(@ptrCast(@alignCast(self)), name_id.to_c(), @ptrCast(@alignCast(language)), @ptrCast(text_size), @ptrCast(text));
    }

    pub fn ot_color_has_palettes(self: *Face) bool {
        return C.hb_ot_color_has_palettes(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn ot_color_palette_get_count(self: *Face) c_uint {
        return C.hb_ot_color_palette_get_count(@ptrCast(@alignCast(self)));
    }

    pub fn ot_color_palette_get_name_id(self: *Face, palette_index: c_uint) OtNameId {
        return OtNameId.from_c(C.hb_ot_color_palette_get_name_id(@ptrCast(@alignCast(self)), palette_index));
    }

    pub fn ot_color_palette_color_get_name_id(self: *Face, color_index: c_uint) OtNameId {
        return OtNameId.from_c(C.hb_ot_color_palette_color_get_name_id(@ptrCast(@alignCast(self)), color_index));
    }

    pub fn ot_color_palette_get_flags(self: *Face, palette_index: c_uint) OtColorPaletteFlags {
        return OtColorPaletteFlags.from_raw(C.hb_ot_color_palette_get_flags(@ptrCast(@alignCast(self)), palette_index));
    }

    pub fn ot_color_palette_get_colors(self: *Face, palette_index: c_uint, start_offset: c_uint, color_count: ?*c_uint, colors: ?*Color) c_uint {
        return C.hb_ot_color_palette_get_colors(@ptrCast(@alignCast(self)), palette_index, start_offset, @ptrCast(color_count), @ptrCast(colors));
    }

    pub fn ot_color_has_layers(self: *Face) bool {
        return C.hb_ot_color_has_layers(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn ot_color_glyph_get_layers(self: *Face, glyph: Codepoint, start_offset: c_uint, layer_count: ?*c_uint, layers: ?*OtColorLayer) c_uint {
        return C.hb_ot_color_glyph_get_layers(@ptrCast(@alignCast(self)), glyph, start_offset, @ptrCast(layer_count), @ptrCast(layers));
    }

    pub fn ot_color_has_paint(self: *Face) bool {
        return C.hb_ot_color_has_paint(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn ot_color_glyph_has_paint(self: *Face, glyph: Codepoint) bool {
        return C.hb_ot_color_glyph_has_paint(@ptrCast(@alignCast(self)), glyph) != 0;
    }

    pub fn ot_color_has_svg(self: *Face) bool {
        return C.hb_ot_color_has_svg(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn ot_color_get_svg_document_count(self: *Face) c_uint {
        return C.hb_ot_color_get_svg_document_count(@ptrCast(@alignCast(self)));
    }

    pub fn ot_color_glyph_get_svg_document_index(self: *Face, glyph: Codepoint, svg_document_index: ?*c_uint) bool {
        return C.hb_ot_color_glyph_get_svg_document_index(@ptrCast(@alignCast(self)), glyph, @ptrCast(svg_document_index)) != 0;
    }

    pub fn ot_color_get_svg_document_glyph_range(self: *Face, svg_document_index: c_uint, start_glyph_id: ?*Codepoint, end_glyph_id: ?*Codepoint) bool {
        return C.hb_ot_color_get_svg_document_glyph_range(@ptrCast(@alignCast(self)), svg_document_index, @ptrCast(start_glyph_id), @ptrCast(end_glyph_id)) != 0;
    }

    pub fn ot_color_glyph_reference_svg(self: *Face, glyph: Codepoint) ?*Blob {
        return @ptrCast(C.hb_ot_color_glyph_reference_svg(@ptrCast(@alignCast(self)), glyph));
    }

    pub fn ot_color_has_png(self: *Face) bool {
        return C.hb_ot_color_has_png(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn ot_layout_table_choose_script(self: *Face, table_tag: Tag, script_tags: ?*const Tag, script_index: ?*c_uint, chosen_script: ?*Tag) bool {
        return C.hb_ot_layout_table_choose_script(@ptrCast(@alignCast(self)), table_tag.to_c(), @ptrCast(script_tags), @ptrCast(script_index), @ptrCast(chosen_script)) != 0;
    }

    pub fn ot_layout_script_find_language(self: *Face, table_tag: Tag, script_index: c_uint, language_tag: Tag, language_index: ?*c_uint) bool {
        return C.hb_ot_layout_script_find_language(@ptrCast(@alignCast(self)), table_tag.to_c(), script_index, language_tag.to_c(), @ptrCast(language_index)) != 0;
    }

    pub fn ot_var_get_axes(self: *Face, start_offset: c_uint, axes_count: ?*c_uint, axes_array: ?*OtVarAxis) c_uint {
        return C.hb_ot_var_get_axes(@ptrCast(@alignCast(self)), start_offset, @ptrCast(axes_count), @ptrCast(axes_array));
    }

    pub fn ot_var_find_axis(self: *Face, axis_tag: Tag, axis_index: ?*c_uint, axis_info: ?*OtVarAxis) bool {
        return C.hb_ot_var_find_axis(@ptrCast(@alignCast(self)), axis_tag.to_c(), @ptrCast(axis_index), @ptrCast(axis_info)) != 0;
    }

    pub fn ot_layout_has_glyph_classes(self: *Face) bool {
        return C.hb_ot_layout_has_glyph_classes(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn ot_layout_get_glyph_class(self: *Face, glyph: Codepoint) OtLayoutGlyphClass {
        return OtLayoutGlyphClass.from_c(C.hb_ot_layout_get_glyph_class(@ptrCast(@alignCast(self)), glyph));
    }

    pub fn ot_layout_get_glyphs_in_class(self: *Face, klass: OtLayoutGlyphClass, glyphs: ?*Set) void {
        C.hb_ot_layout_get_glyphs_in_class(@ptrCast(@alignCast(self)), klass.to_c(), @ptrCast(glyphs));
    }

    pub fn ot_layout_get_attach_points(self: *Face, glyph: Codepoint, start_offset: c_uint, point_count: ?*c_uint, point_array: ?*c_uint) c_uint {
        return C.hb_ot_layout_get_attach_points(@ptrCast(@alignCast(self)), glyph, start_offset, @ptrCast(point_count), @ptrCast(point_array));
    }

    pub fn ot_layout_table_get_script_tags(self: *Face, table_tag: Tag, start_offset: c_uint, script_count: ?*c_uint, script_tags: ?*Tag) c_uint {
        return C.hb_ot_layout_table_get_script_tags(@ptrCast(@alignCast(self)), table_tag.to_c(), start_offset, @ptrCast(script_count), @ptrCast(script_tags));
    }

    pub fn ot_layout_table_find_script(self: *Face, table_tag: Tag, script_tag: Tag, script_index: ?*c_uint) bool {
        return C.hb_ot_layout_table_find_script(@ptrCast(@alignCast(self)), table_tag.to_c(), script_tag.to_c(), @ptrCast(script_index)) != 0;
    }

    pub fn ot_layout_table_select_script(self: *Face, table_tag: Tag, script_tags: []const Tag, script_index: ?*c_uint, chosen_script: ?*Tag) bool {
        return C.hb_ot_layout_table_select_script(@ptrCast(@alignCast(self)), table_tag.to_c(), @intCast(script_tags.len), @ptrCast(script_tags.ptr), @ptrCast(script_index), @ptrCast(chosen_script)) != 0;
    }

    pub fn ot_layout_table_get_feature_tags(self: *Face, table_tag: Tag, start_offset: c_uint, feature_count: ?*c_uint, feature_tags: ?*Tag) c_uint {
        return C.hb_ot_layout_table_get_feature_tags(@ptrCast(@alignCast(self)), table_tag.to_c(), start_offset, @ptrCast(feature_count), @ptrCast(feature_tags));
    }

    pub fn ot_layout_script_get_language_tags(self: *Face, table_tag: Tag, script_index: c_uint, start_offset: c_uint, language_count: ?*c_uint, language_tags: ?*Tag) c_uint {
        return C.hb_ot_layout_script_get_language_tags(@ptrCast(@alignCast(self)), table_tag.to_c(), script_index, start_offset, @ptrCast(language_count), @ptrCast(language_tags));
    }

    pub fn ot_layout_script_select_language(self: *Face, table_tag: Tag, script_index: c_uint, language_tags: []const Tag, language_index: ?*c_uint) bool {
        return C.hb_ot_layout_script_select_language(@ptrCast(@alignCast(self)), table_tag.to_c(), script_index, @intCast(language_tags.len), @ptrCast(language_tags.ptr), @ptrCast(language_index)) != 0;
    }

    pub fn ot_layout_script_select_language2(self: *Face, table_tag: Tag, script_index: c_uint, language_tags: []const Tag, language_index: ?*c_uint, chosen_language: ?*Tag) bool {
        return C.hb_ot_layout_script_select_language2(@ptrCast(@alignCast(self)), table_tag.to_c(), script_index, @intCast(language_tags.len), @ptrCast(language_tags.ptr), @ptrCast(language_index), @ptrCast(chosen_language)) != 0;
    }

    pub fn ot_layout_language_get_required_feature_index(self: *Face, table_tag: Tag, script_index: c_uint, language_index: c_uint, feature_index: ?*c_uint) bool {
        return C.hb_ot_layout_language_get_required_feature_index(@ptrCast(@alignCast(self)), table_tag.to_c(), script_index, language_index, @ptrCast(feature_index)) != 0;
    }

    pub fn ot_layout_language_get_required_feature(self: *Face, table_tag: Tag, script_index: c_uint, language_index: c_uint, feature_index: ?*c_uint, feature_tag: ?*Tag) bool {
        return C.hb_ot_layout_language_get_required_feature(@ptrCast(@alignCast(self)), table_tag.to_c(), script_index, language_index, @ptrCast(feature_index), @ptrCast(feature_tag)) != 0;
    }

    pub fn ot_layout_language_get_feature_indexes(self: *Face, table_tag: Tag, script_index: c_uint, language_index: c_uint, start_offset: c_uint, feature_count: ?*c_uint, feature_indexes: ?*c_uint) c_uint {
        return C.hb_ot_layout_language_get_feature_indexes(@ptrCast(@alignCast(self)), table_tag.to_c(), script_index, language_index, start_offset, @ptrCast(feature_count), @ptrCast(feature_indexes));
    }

    pub fn ot_layout_language_get_feature_tags(self: *Face, table_tag: Tag, script_index: c_uint, language_index: c_uint, start_offset: c_uint, feature_count: ?*c_uint, feature_tags: ?*Tag) c_uint {
        return C.hb_ot_layout_language_get_feature_tags(@ptrCast(@alignCast(self)), table_tag.to_c(), script_index, language_index, start_offset, @ptrCast(feature_count), @ptrCast(feature_tags));
    }

    pub fn ot_layout_language_find_feature(self: *Face, table_tag: Tag, script_index: c_uint, language_index: c_uint, feature_tag: Tag, feature_index: ?*c_uint) bool {
        return C.hb_ot_layout_language_find_feature(@ptrCast(@alignCast(self)), table_tag.to_c(), script_index, language_index, feature_tag.to_c(), @ptrCast(feature_index)) != 0;
    }

    pub fn ot_layout_feature_get_lookups(self: *Face, table_tag: Tag, feature_index: c_uint, start_offset: c_uint, lookup_count: ?*c_uint, lookup_indexes: ?*c_uint) c_uint {
        return C.hb_ot_layout_feature_get_lookups(@ptrCast(@alignCast(self)), table_tag.to_c(), feature_index, start_offset, @ptrCast(lookup_count), @ptrCast(lookup_indexes));
    }

    pub fn ot_layout_table_get_lookup_count(self: *Face, table_tag: Tag) c_uint {
        return C.hb_ot_layout_table_get_lookup_count(@ptrCast(@alignCast(self)), table_tag.to_c());
    }

    pub fn ot_layout_collect_features(self: *Face, table_tag: Tag, scripts: ?*const Tag, languages: ?*const Tag, features: ?*const Tag, feature_indexes: ?*Set) void {
        C.hb_ot_layout_collect_features(@ptrCast(@alignCast(self)), table_tag.to_c(), @ptrCast(scripts), @ptrCast(languages), @ptrCast(features), @ptrCast(feature_indexes));
    }

    pub fn ot_layout_collect_features_map(self: *Face, table_tag: Tag, script_index: c_uint, language_index: c_uint, feature_map: ?*Map) void {
        C.hb_ot_layout_collect_features_map(@ptrCast(@alignCast(self)), table_tag.to_c(), script_index, language_index, @ptrCast(feature_map));
    }

    pub fn ot_layout_collect_lookups(self: *Face, table_tag: Tag, scripts: ?*const Tag, languages: ?*const Tag, features: ?*const Tag, lookup_indexes: ?*Set) void {
        C.hb_ot_layout_collect_lookups(@ptrCast(@alignCast(self)), table_tag.to_c(), @ptrCast(scripts), @ptrCast(languages), @ptrCast(features), @ptrCast(lookup_indexes));
    }

    pub fn ot_layout_lookup_collect_glyphs(self: *Face, table_tag: Tag, lookup_index: c_uint, glyphs_before: ?*Set, glyphs_input: ?*Set, glyphs_after: ?*Set, glyphs_output: ?*Set) void {
        C.hb_ot_layout_lookup_collect_glyphs(@ptrCast(@alignCast(self)), table_tag.to_c(), lookup_index, @ptrCast(glyphs_before), @ptrCast(glyphs_input), @ptrCast(glyphs_after), @ptrCast(glyphs_output));
    }

    pub fn ot_layout_table_find_feature_variations(self: *Face, table_tag: Tag, coords: []const c_int, variations_index: ?*c_uint) bool {
        return C.hb_ot_layout_table_find_feature_variations(@ptrCast(@alignCast(self)), table_tag.to_c(), @ptrCast(coords.ptr), @intCast(coords.len), @ptrCast(variations_index)) != 0;
    }

    pub fn ot_layout_feature_with_variations_get_lookups(self: *Face, table_tag: Tag, feature_index: c_uint, variations_index: c_uint, start_offset: c_uint, lookup_count: ?*c_uint, lookup_indexes: ?*c_uint) c_uint {
        return C.hb_ot_layout_feature_with_variations_get_lookups(@ptrCast(@alignCast(self)), table_tag.to_c(), feature_index, variations_index, start_offset, @ptrCast(lookup_count), @ptrCast(lookup_indexes));
    }

    pub fn ot_layout_has_substitution(self: *Face) bool {
        return C.hb_ot_layout_has_substitution(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn ot_layout_lookup_get_glyph_alternates(self: *Face, lookup_index: c_uint, glyph: Codepoint, start_offset: c_uint, alternate_count: ?*c_uint, alternate_glyphs: ?*Codepoint) c_uint {
        return C.hb_ot_layout_lookup_get_glyph_alternates(@ptrCast(@alignCast(self)), lookup_index, glyph, start_offset, @ptrCast(alternate_count), @ptrCast(alternate_glyphs));
    }

    pub fn ot_layout_lookup_collect_glyph_alternates(self: *Face, lookup_index: c_uint, alternate_count: ?*Map, alternate_glyphs: ?*Map) bool {
        return C.hb_ot_layout_lookup_collect_glyph_alternates(@ptrCast(@alignCast(self)), lookup_index, @ptrCast(alternate_count), @ptrCast(alternate_glyphs)) != 0;
    }

    pub fn ot_layout_lookup_would_substitute(self: *Face, lookup_index: c_uint, glyphs: []const Codepoint, zero_context: bool) bool {
        return C.hb_ot_layout_lookup_would_substitute(@ptrCast(@alignCast(self)), lookup_index, glyphs.ptr, @intCast(glyphs.len), @intFromBool(zero_context)) != 0;
    }

    pub fn ot_layout_lookup_substitute_closure(self: *Face, lookup_index: c_uint, glyphs: ?*Set) void {
        C.hb_ot_layout_lookup_substitute_closure(@ptrCast(@alignCast(self)), lookup_index, @ptrCast(glyphs));
    }

    pub fn ot_layout_lookups_substitute_closure(self: *Face, lookups: ?*const Set, glyphs: ?*Set) void {
        C.hb_ot_layout_lookups_substitute_closure(@ptrCast(@alignCast(self)), @ptrCast(lookups), @ptrCast(glyphs));
    }

    pub fn ot_layout_has_positioning(self: *Face) bool {
        return C.hb_ot_layout_has_positioning(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn ot_layout_get_size_params(self: *Face, design_size: ?*c_uint, subfamily_id: ?*c_uint, subfamily_name_id: ?*OtNameId, range_start: ?*c_uint, range_end: ?*c_uint) bool {
        return C.hb_ot_layout_get_size_params(@ptrCast(@alignCast(self)), @ptrCast(design_size), @ptrCast(subfamily_id), @ptrCast(subfamily_name_id), @ptrCast(range_start), @ptrCast(range_end)) != 0;
    }

    pub fn ot_layout_feature_get_name_ids(self: *Face, table_tag: Tag, feature_index: c_uint, label_id: ?*OtNameId, tooltip_id: ?*OtNameId, sample_id: ?*OtNameId, num_named_parameters: ?*c_uint, first_param_id: ?*OtNameId) bool {
        return C.hb_ot_layout_feature_get_name_ids(@ptrCast(@alignCast(self)), table_tag.to_c(), feature_index, @ptrCast(label_id), @ptrCast(tooltip_id), @ptrCast(sample_id), @ptrCast(num_named_parameters), @ptrCast(first_param_id)) != 0;
    }

    pub fn ot_layout_feature_get_characters(self: *Face, table_tag: Tag, feature_index: c_uint, start_offset: c_uint, char_count: ?*c_uint, characters: ?*Codepoint) c_uint {
        return C.hb_ot_layout_feature_get_characters(@ptrCast(@alignCast(self)), table_tag.to_c(), feature_index, start_offset, @ptrCast(char_count), @ptrCast(characters));
    }

    pub fn ot_math_has_data(self: *Face) bool {
        return C.hb_ot_math_has_data(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn ot_math_is_glyph_extended_shape(self: *Face, glyph: Codepoint) bool {
        return C.hb_ot_math_is_glyph_extended_shape(@ptrCast(@alignCast(self)), glyph) != 0;
    }

    pub fn ot_meta_get_entry_tags(self: *Face, start_offset: c_uint, entries_count: ?*c_uint, entries: ?*OtMetaTag) c_uint {
        return C.hb_ot_meta_get_entry_tags(@ptrCast(@alignCast(self)), start_offset, @ptrCast(entries_count), @ptrCast(entries));
    }

    pub fn ot_meta_reference_entry(self: *Face, meta_tag: OtMetaTag) ?*Blob {
        return @ptrCast(C.hb_ot_meta_reference_entry(@ptrCast(@alignCast(self)), meta_tag.to_c()));
    }

    pub fn ot_var_has_data(self: *Face) bool {
        return C.hb_ot_var_has_data(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn ot_var_get_axis_count(self: *Face) c_uint {
        return C.hb_ot_var_get_axis_count(@ptrCast(@alignCast(self)));
    }

    pub fn ot_var_get_axis_infos(self: *Face, start_offset: c_uint, axes_count: ?*c_uint, axes_array: ?*OtVarAxisInfo) c_uint {
        return C.hb_ot_var_get_axis_infos(@ptrCast(@alignCast(self)), start_offset, @ptrCast(axes_count), @ptrCast(axes_array));
    }

    pub fn ot_var_find_axis_info(self: *Face, axis_tag: Tag, axis_info: ?*OtVarAxisInfo) bool {
        return C.hb_ot_var_find_axis_info(@ptrCast(@alignCast(self)), axis_tag.to_c(), @ptrCast(axis_info)) != 0;
    }

    pub fn ot_var_get_named_instance_count(self: *Face) c_uint {
        return C.hb_ot_var_get_named_instance_count(@ptrCast(@alignCast(self)));
    }

    pub fn ot_var_named_instance_get_subfamily_name_id(self: *Face, instance_index: c_uint) OtNameId {
        return OtNameId.from_c(C.hb_ot_var_named_instance_get_subfamily_name_id(@ptrCast(@alignCast(self)), instance_index));
    }

    pub fn ot_var_named_instance_get_postscript_name_id(self: *Face, instance_index: c_uint) OtNameId {
        return OtNameId.from_c(C.hb_ot_var_named_instance_get_postscript_name_id(@ptrCast(@alignCast(self)), instance_index));
    }

    pub fn ot_var_named_instance_get_design_coords(self: *Face, instance_index: c_uint, coords_length: ?*c_uint, coords: ?*f32) c_uint {
        return C.hb_ot_var_named_instance_get_design_coords(@ptrCast(@alignCast(self)), instance_index, @ptrCast(coords_length), @ptrCast(coords));
    }

    pub fn ot_var_normalize_variations(self: *Face, variations: []const Variation, coords: ?*c_int, coords_length: c_uint) void {
        C.hb_ot_var_normalize_variations(@ptrCast(@alignCast(self)), @ptrCast(variations.ptr), @intCast(variations.len), @ptrCast(coords), coords_length);
    }

    pub fn ot_var_normalize_coords(self: *Face, design_coords: []const f32, normalized_coords: ?*c_int) void {
        C.hb_ot_var_normalize_coords(@ptrCast(@alignCast(self)), @intCast(design_coords.len), design_coords.ptr, @ptrCast(normalized_coords));
    }
};

pub const DrawFuncs = opaque {
    pub const to_c = c_opaque_conversions(DrawFuncs, C.struct_hb_draw_funcs_t).to_c;
    pub const from_c = c_opaque_conversions(DrawFuncs, C.struct_hb_draw_funcs_t).from_c;
    pub const to_c_ptr = c_opaque_conversions(DrawFuncs, C.struct_hb_draw_funcs_t).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(DrawFuncs, C.struct_hb_draw_funcs_t).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(DrawFuncs, C.struct_hb_draw_funcs_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(DrawFuncs, C.struct_hb_draw_funcs_t).from_c_ptr_const;
    pub fn set_move_to_func(self: *DrawFuncs, func: DrawMoveToFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_draw_funcs_set_move_to_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_line_to_func(self: *DrawFuncs, func: DrawLineToFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_draw_funcs_set_line_to_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_quadratic_to_func(self: *DrawFuncs, func: DrawQuadraticToFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_draw_funcs_set_quadratic_to_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_cubic_to_func(self: *DrawFuncs, func: DrawCubicToFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_draw_funcs_set_cubic_to_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_close_path_func(self: *DrawFuncs, func: DrawClosePathFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_draw_funcs_set_close_path_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn create() ?*DrawFuncs {
        return @ptrCast(C.hb_draw_funcs_create());
    }

    pub fn get_empty() ?*DrawFuncs {
        return @ptrCast(C.hb_draw_funcs_get_empty());
    }

    pub fn reference(self: *DrawFuncs) ?*DrawFuncs {
        return @ptrCast(C.hb_draw_funcs_reference(@ptrCast(@alignCast(self))));
    }

    pub fn destroy(self: *DrawFuncs) void {
        C.hb_draw_funcs_destroy(@ptrCast(@alignCast(self)));
    }

    pub fn set_user_data(self: *DrawFuncs, key: ?*UserDataKey, data: ?*anyopaque, destroy_func: DestroyFunc, replace: bool) bool {
        return C.hb_draw_funcs_set_user_data(@ptrCast(@alignCast(self)), @ptrCast(key), data, @ptrCast(destroy_func), @intFromBool(replace)) != 0;
    }

    pub fn get_user_data(self: *const DrawFuncs, key: ?*UserDataKey) ?*anyopaque {
        return @ptrCast(C.hb_draw_funcs_get_user_data(@ptrCast(@alignCast(self)), @ptrCast(key)));
    }

    pub fn make_immutable(self: *DrawFuncs) void {
        C.hb_draw_funcs_make_immutable(@ptrCast(@alignCast(self)));
    }

    pub fn is_immutable(self: *DrawFuncs) bool {
        return C.hb_draw_funcs_is_immutable(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn draw_move_to(self: *DrawFuncs, draw_data: ?*anyopaque, st: ?*DrawState, to_x: f32, to_y: f32) void {
        C.hb_draw_move_to(@ptrCast(@alignCast(self)), draw_data, @ptrCast(st), to_x, to_y);
    }

    pub fn draw_line_to(self: *DrawFuncs, draw_data: ?*anyopaque, st: ?*DrawState, to_x: f32, to_y: f32) void {
        C.hb_draw_line_to(@ptrCast(@alignCast(self)), draw_data, @ptrCast(st), to_x, to_y);
    }

    pub fn draw_quadratic_to(self: *DrawFuncs, draw_data: ?*anyopaque, st: ?*DrawState, control_x: f32, control_y: f32, to_x: f32, to_y: f32) void {
        C.hb_draw_quadratic_to(@ptrCast(@alignCast(self)), draw_data, @ptrCast(st), control_x, control_y, to_x, to_y);
    }

    pub fn draw_cubic_to(self: *DrawFuncs, draw_data: ?*anyopaque, st: ?*DrawState, control1_x: f32, control1_y: f32, control2_x: f32, control2_y: f32, to_x: f32, to_y: f32) void {
        C.hb_draw_cubic_to(@ptrCast(@alignCast(self)), draw_data, @ptrCast(st), control1_x, control1_y, control2_x, control2_y, to_x, to_y);
    }

    pub fn draw_close_path(self: *DrawFuncs, draw_data: ?*anyopaque, st: ?*DrawState) void {
        C.hb_draw_close_path(@ptrCast(@alignCast(self)), draw_data, @ptrCast(st));
    }

    pub fn draw_line(self: *DrawFuncs, draw_data: ?*anyopaque, st: ?*DrawState, x0: f32, y0: f32, w0: f32, x1: f32, y1: f32, w1: f32, cap: DrawLineCap) void {
        C.hb_draw_line(@ptrCast(@alignCast(self)), draw_data, @ptrCast(st), x0, y0, w0, x1, y1, w1, cap.to_c());
    }

    pub fn draw_rectangle(self: *DrawFuncs, draw_data: ?*anyopaque, st: ?*DrawState, x: f32, y: f32, w: f32, h: f32, stroke_width: f32) void {
        C.hb_draw_rectangle(@ptrCast(@alignCast(self)), draw_data, @ptrCast(st), x, y, w, h, stroke_width);
    }

    pub fn draw_circle(self: *DrawFuncs, draw_data: ?*anyopaque, st: ?*DrawState, cx: f32, cy: f32, r: f32, stroke_width: f32) void {
        C.hb_draw_circle(@ptrCast(@alignCast(self)), draw_data, @ptrCast(st), cx, cy, r, stroke_width);
    }
};

pub const PaintFuncs = opaque {
    pub const to_c = c_opaque_conversions(PaintFuncs, C.struct_hb_paint_funcs_t).to_c;
    pub const from_c = c_opaque_conversions(PaintFuncs, C.struct_hb_paint_funcs_t).from_c;
    pub const to_c_ptr = c_opaque_conversions(PaintFuncs, C.struct_hb_paint_funcs_t).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(PaintFuncs, C.struct_hb_paint_funcs_t).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(PaintFuncs, C.struct_hb_paint_funcs_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(PaintFuncs, C.struct_hb_paint_funcs_t).from_c_ptr_const;
    pub fn create() ?*PaintFuncs {
        return @ptrCast(C.hb_paint_funcs_create());
    }

    pub fn get_empty() ?*PaintFuncs {
        return @ptrCast(C.hb_paint_funcs_get_empty());
    }

    pub fn reference(self: *PaintFuncs) ?*PaintFuncs {
        return @ptrCast(C.hb_paint_funcs_reference(@ptrCast(@alignCast(self))));
    }

    pub fn destroy(self: *PaintFuncs) void {
        C.hb_paint_funcs_destroy(@ptrCast(@alignCast(self)));
    }

    pub fn set_user_data(self: *PaintFuncs, key: ?*UserDataKey, data: ?*anyopaque, destroy_func: DestroyFunc, replace: bool) bool {
        return C.hb_paint_funcs_set_user_data(@ptrCast(@alignCast(self)), @ptrCast(key), data, @ptrCast(destroy_func), @intFromBool(replace)) != 0;
    }

    pub fn get_user_data(self: *const PaintFuncs, key: ?*UserDataKey) ?*anyopaque {
        return @ptrCast(C.hb_paint_funcs_get_user_data(@ptrCast(@alignCast(self)), @ptrCast(key)));
    }

    pub fn make_immutable(self: *PaintFuncs) void {
        C.hb_paint_funcs_make_immutable(@ptrCast(@alignCast(self)));
    }

    pub fn is_immutable(self: *PaintFuncs) bool {
        return C.hb_paint_funcs_is_immutable(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn set_push_transform_func(self: *PaintFuncs, func: PaintPushTransformFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_push_transform_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_pop_transform_func(self: *PaintFuncs, func: PaintPopTransformFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_pop_transform_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_color_glyph_func(self: *PaintFuncs, func: PaintColorGlyphFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_color_glyph_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_fill_glyph_func(self: *PaintFuncs, func: PaintFillGlyphFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_fill_glyph_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_push_clip_glyph_func(self: *PaintFuncs, func: PaintPushClipGlyphFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_push_clip_glyph_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_push_clip_rectangle_func(self: *PaintFuncs, func: PaintPushClipRectangleFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_push_clip_rectangle_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_push_clip_path_start_func(self: *PaintFuncs, func: PaintPushClipPathStartFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_push_clip_path_start_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_push_clip_path_end_func(self: *PaintFuncs, func: PaintPushClipPathEndFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_push_clip_path_end_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_pop_clip_func(self: *PaintFuncs, func: PaintPopClipFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_pop_clip_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_color_func(self: *PaintFuncs, func: PaintColorFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_color_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_image_func(self: *PaintFuncs, func: PaintImageFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_image_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_linear_gradient_func(self: *PaintFuncs, func: PaintLinearGradientFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_linear_gradient_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_radial_gradient_func(self: *PaintFuncs, func: PaintRadialGradientFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_radial_gradient_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_sweep_gradient_func(self: *PaintFuncs, func: PaintSweepGradientFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_sweep_gradient_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_push_group_func(self: *PaintFuncs, func: PaintPushGroupFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_push_group_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_push_group_for_func(self: *PaintFuncs, func: PaintPushGroupForFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_push_group_for_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_pop_group_func(self: *PaintFuncs, func: PaintPopGroupFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_pop_group_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_custom_palette_color_func(self: *PaintFuncs, func: PaintCustomPaletteColorFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_paint_funcs_set_custom_palette_color_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn paint_push_transform(self: *PaintFuncs, paint_data: ?*anyopaque, xx: f32, yx: f32, xy: f32, yy: f32, dx: f32, dy: f32) void {
        C.hb_paint_push_transform(@ptrCast(@alignCast(self)), paint_data, xx, yx, xy, yy, dx, dy);
    }

    pub fn paint_push_font_transform(self: *PaintFuncs, paint_data: ?*anyopaque, font: ?*const Font) void {
        C.hb_paint_push_font_transform(@ptrCast(@alignCast(self)), paint_data, @ptrCast(font));
    }

    pub fn paint_push_inverse_font_transform(self: *PaintFuncs, paint_data: ?*anyopaque, font: ?*const Font) void {
        C.hb_paint_push_inverse_font_transform(@ptrCast(@alignCast(self)), paint_data, @ptrCast(font));
    }

    pub fn paint_pop_transform(self: *PaintFuncs, paint_data: ?*anyopaque) void {
        C.hb_paint_pop_transform(@ptrCast(@alignCast(self)), paint_data);
    }

    pub fn paint_color_glyph(self: *PaintFuncs, paint_data: ?*anyopaque, glyph: Codepoint, font: ?*Font) bool {
        return C.hb_paint_color_glyph(@ptrCast(@alignCast(self)), paint_data, glyph, @ptrCast(font)) != 0;
    }

    pub fn paint_fill_glyph(self: *PaintFuncs, paint_data: ?*anyopaque, glyph: Codepoint, font: ?*Font, is_foreground: bool, color: Color) void {
        C.hb_paint_fill_glyph(@ptrCast(@alignCast(self)), paint_data, glyph, @ptrCast(font), @intFromBool(is_foreground), ColorUtils.to_c(color));
    }

    pub fn paint_push_clip_glyph(self: *PaintFuncs, paint_data: ?*anyopaque, glyph: Codepoint, font: ?*Font) void {
        C.hb_paint_push_clip_glyph(@ptrCast(@alignCast(self)), paint_data, glyph, @ptrCast(font));
    }

    pub fn paint_push_clip_rectangle(self: *PaintFuncs, paint_data: ?*anyopaque, xmin: f32, ymin: f32, xmax: f32, ymax: f32) void {
        C.hb_paint_push_clip_rectangle(@ptrCast(@alignCast(self)), paint_data, xmin, ymin, xmax, ymax);
    }

    pub fn paint_push_clip_path_start(self: *PaintFuncs, paint_data: ?*anyopaque, draw_data: ?*?*anyopaque) ?*DrawFuncs {
        return @ptrCast(C.hb_paint_push_clip_path_start(@ptrCast(@alignCast(self)), paint_data, @ptrCast(draw_data)));
    }

    pub fn paint_push_clip_path_end(self: *PaintFuncs, paint_data: ?*anyopaque) void {
        C.hb_paint_push_clip_path_end(@ptrCast(@alignCast(self)), paint_data);
    }

    pub fn paint_pop_clip(self: *PaintFuncs, paint_data: ?*anyopaque) void {
        C.hb_paint_pop_clip(@ptrCast(@alignCast(self)), paint_data);
    }

    pub fn paint_color(self: *PaintFuncs, paint_data: ?*anyopaque, is_foreground: bool, color: Color) void {
        C.hb_paint_color(@ptrCast(@alignCast(self)), paint_data, @intFromBool(is_foreground), ColorUtils.to_c(color));
    }

    pub fn paint_image(self: *PaintFuncs, paint_data: ?*anyopaque, image: ?*Blob, width: c_uint, height: c_uint, format: Tag, slant: f32, extents: ?*GlyphExtents) void {
        C.hb_paint_image(@ptrCast(@alignCast(self)), paint_data, @ptrCast(image), width, height, format.to_c(), slant, @ptrCast(extents));
    }

    pub fn paint_linear_gradient(self: *PaintFuncs, paint_data: ?*anyopaque, color_line: ?*ColorLine, x0: f32, y0: f32, x1: f32, y1: f32, x2: f32, y2: f32) void {
        C.hb_paint_linear_gradient(@ptrCast(@alignCast(self)), paint_data, @ptrCast(color_line), x0, y0, x1, y1, x2, y2);
    }

    pub fn paint_radial_gradient(self: *PaintFuncs, paint_data: ?*anyopaque, color_line: ?*ColorLine, x0: f32, y0: f32, r0: f32, x1: f32, y1: f32, r1: f32) void {
        C.hb_paint_radial_gradient(@ptrCast(@alignCast(self)), paint_data, @ptrCast(color_line), x0, y0, r0, x1, y1, r1);
    }

    pub fn paint_sweep_gradient(self: *PaintFuncs, paint_data: ?*anyopaque, color_line: ?*ColorLine, x0: f32, y0: f32, start_angle: f32, end_angle: f32) void {
        C.hb_paint_sweep_gradient(@ptrCast(@alignCast(self)), paint_data, @ptrCast(color_line), x0, y0, start_angle, end_angle);
    }

    pub fn paint_push_group(self: *PaintFuncs, paint_data: ?*anyopaque) void {
        C.hb_paint_push_group(@ptrCast(@alignCast(self)), paint_data);
    }

    pub fn paint_push_group_for(self: *PaintFuncs, paint_data: ?*anyopaque, mode: PaintCompositeMode) void {
        C.hb_paint_push_group_for(@ptrCast(@alignCast(self)), paint_data, mode.to_c());
    }

    pub fn paint_pop_group(self: *PaintFuncs, paint_data: ?*anyopaque, mode: PaintCompositeMode) void {
        C.hb_paint_pop_group(@ptrCast(@alignCast(self)), paint_data, mode.to_c());
    }

    pub fn paint_custom_palette_color(self: *PaintFuncs, paint_data: ?*anyopaque, color_index: c_uint, color: ?*Color) bool {
        return C.hb_paint_custom_palette_color(@ptrCast(@alignCast(self)), paint_data, color_index, @ptrCast(color)) != 0;
    }
};

pub const FontFuncs = opaque {
    pub const to_c = c_opaque_conversions(FontFuncs, C.struct_hb_font_funcs_t).to_c;
    pub const from_c = c_opaque_conversions(FontFuncs, C.struct_hb_font_funcs_t).from_c;
    pub const to_c_ptr = c_opaque_conversions(FontFuncs, C.struct_hb_font_funcs_t).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(FontFuncs, C.struct_hb_font_funcs_t).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(FontFuncs, C.struct_hb_font_funcs_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(FontFuncs, C.struct_hb_font_funcs_t).from_c_ptr_const;
    pub fn create() ?*FontFuncs {
        return @ptrCast(C.hb_font_funcs_create());
    }

    pub fn get_empty() ?*FontFuncs {
        return @ptrCast(C.hb_font_funcs_get_empty());
    }

    pub fn reference(self: *FontFuncs) ?*FontFuncs {
        return @ptrCast(C.hb_font_funcs_reference(@ptrCast(@alignCast(self))));
    }

    pub fn destroy(self: *FontFuncs) void {
        C.hb_font_funcs_destroy(@ptrCast(@alignCast(self)));
    }

    pub fn set_user_data(self: *FontFuncs, key: ?*UserDataKey, data: ?*anyopaque, destroy_func: DestroyFunc, replace: bool) bool {
        return C.hb_font_funcs_set_user_data(@ptrCast(@alignCast(self)), @ptrCast(key), data, @ptrCast(destroy_func), @intFromBool(replace)) != 0;
    }

    pub fn get_user_data(self: *const FontFuncs, key: ?*UserDataKey) ?*anyopaque {
        return @ptrCast(C.hb_font_funcs_get_user_data(@ptrCast(@alignCast(self)), @ptrCast(key)));
    }

    pub fn make_immutable(self: *FontFuncs) void {
        C.hb_font_funcs_make_immutable(@ptrCast(@alignCast(self)));
    }

    pub fn is_immutable(self: *FontFuncs) bool {
        return C.hb_font_funcs_is_immutable(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn set_font_h_extents_func(self: *FontFuncs, func: FontGetFontHExtentsFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_font_h_extents_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_font_v_extents_func(self: *FontFuncs, func: FontGetFontVExtentsFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_font_v_extents_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_nominal_glyph_func(self: *FontFuncs, func: FontGetNominalGlyphFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_nominal_glyph_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_nominal_glyphs_func(self: *FontFuncs, func: FontGetNominalGlyphsFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_nominal_glyphs_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_variation_glyph_func(self: *FontFuncs, func: FontGetVariationGlyphFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_variation_glyph_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_glyph_h_advance_func(self: *FontFuncs, func: FontGetGlyphHAdvanceFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_glyph_h_advance_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_glyph_v_advance_func(self: *FontFuncs, func: FontGetGlyphVAdvanceFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_glyph_v_advance_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_glyph_h_advances_func(self: *FontFuncs, func: FontGetGlyphHAdvancesFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_glyph_h_advances_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_glyph_v_advances_func(self: *FontFuncs, func: FontGetGlyphVAdvancesFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_glyph_v_advances_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_glyph_h_origin_func(self: *FontFuncs, func: FontGetGlyphHOriginFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_glyph_h_origin_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_glyph_v_origin_func(self: *FontFuncs, func: FontGetGlyphVOriginFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_glyph_v_origin_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_glyph_h_origins_func(self: *FontFuncs, func: FontGetGlyphHOriginsFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_glyph_h_origins_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_glyph_v_origins_func(self: *FontFuncs, func: FontGetGlyphVOriginsFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_glyph_v_origins_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_glyph_h_kerning_func(self: *FontFuncs, func: FontGetGlyphHKerningFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_glyph_h_kerning_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_glyph_extents_func(self: *FontFuncs, func: FontGetGlyphExtentsFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_glyph_extents_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_glyph_contour_point_func(self: *FontFuncs, func: FontGetGlyphContourPointFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_glyph_contour_point_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_glyph_name_func(self: *FontFuncs, func: FontGetGlyphNameFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_glyph_name_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_glyph_from_name_func(self: *FontFuncs, func: FontGetGlyphFromNameFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_glyph_from_name_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_draw_glyph_or_fail_func(self: *FontFuncs, func: FontDrawGlyphOrFailFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_draw_glyph_or_fail_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_paint_glyph_or_fail_func(self: *FontFuncs, func: FontPaintGlyphOrFailFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_paint_glyph_or_fail_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_glyph_func(self: *FontFuncs, func: FontGetGlyphFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_glyph_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_glyph_v_kerning_func(self: *FontFuncs, func: FontGetGlyphVKerningFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_glyph_v_kerning_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_glyph_shape_func(self: *FontFuncs, func: FontGetGlyphShapeFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_glyph_shape_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_draw_glyph_func(self: *FontFuncs, func: FontDrawGlyphFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_draw_glyph_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn set_paint_glyph_func(self: *FontFuncs, func: FontPaintGlyphFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_font_funcs_set_paint_glyph_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }
};

pub const Buffer = opaque {
    pub const to_c = c_opaque_conversions(Buffer, C.struct_hb_buffer_t).to_c;
    pub const from_c = c_opaque_conversions(Buffer, C.struct_hb_buffer_t).from_c;
    pub const to_c_ptr = c_opaque_conversions(Buffer, C.struct_hb_buffer_t).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(Buffer, C.struct_hb_buffer_t).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Buffer, C.struct_hb_buffer_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(Buffer, C.struct_hb_buffer_t).from_c_ptr_const;
    pub const REPLACEMENT_CODEPOINT_DEFAULT: Codepoint = C.HB_BUFFER_REPLACEMENT_CODEPOINT_DEFAULT;
    pub fn create() ?*Buffer {
        return @ptrCast(C.hb_buffer_create());
    }

    pub fn create_similar(self: *const Buffer) ?*Buffer {
        return @ptrCast(C.hb_buffer_create_similar(@ptrCast(@alignCast(self))));
    }

    pub fn reset(self: *Buffer) void {
        C.hb_buffer_reset(@ptrCast(@alignCast(self)));
    }

    pub fn get_empty() ?*Buffer {
        return @ptrCast(C.hb_buffer_get_empty());
    }

    pub fn reference(self: *Buffer) ?*Buffer {
        return @ptrCast(C.hb_buffer_reference(@ptrCast(@alignCast(self))));
    }

    pub fn destroy(self: *Buffer) void {
        C.hb_buffer_destroy(@ptrCast(@alignCast(self)));
    }

    pub fn set_user_data(self: *Buffer, key: ?*UserDataKey, data: ?*anyopaque, destroy_func: DestroyFunc, replace: bool) bool {
        return C.hb_buffer_set_user_data(@ptrCast(@alignCast(self)), @ptrCast(key), data, @ptrCast(destroy_func), @intFromBool(replace)) != 0;
    }

    pub fn get_user_data(self: *const Buffer, key: ?*UserDataKey) ?*anyopaque {
        return @ptrCast(C.hb_buffer_get_user_data(@ptrCast(@alignCast(self)), @ptrCast(key)));
    }

    pub fn set_content_type(self: *Buffer, content_type: BufferContentType) void {
        C.hb_buffer_set_content_type(@ptrCast(@alignCast(self)), content_type.to_c());
    }

    pub fn get_content_type(self: *const Buffer) BufferContentType {
        return BufferContentType.from_c(C.hb_buffer_get_content_type(@ptrCast(@alignCast(self))));
    }

    pub fn set_unicode_funcs(self: *Buffer, unicode_funcs: ?*UnicodeFuncs) void {
        C.hb_buffer_set_unicode_funcs(@ptrCast(@alignCast(self)), @ptrCast(unicode_funcs));
    }

    pub fn get_unicode_funcs(self: *const Buffer) ?*UnicodeFuncs {
        return @ptrCast(C.hb_buffer_get_unicode_funcs(@ptrCast(@alignCast(self))));
    }

    pub fn set_direction(self: *Buffer, direction: Direction) void {
        C.hb_buffer_set_direction(@ptrCast(@alignCast(self)), direction.to_c());
    }

    pub fn get_direction(self: *const Buffer) Direction {
        return Direction.from_c(C.hb_buffer_get_direction(@ptrCast(@alignCast(self))));
    }

    pub fn set_script(self: *Buffer, script: Script) void {
        C.hb_buffer_set_script(@ptrCast(@alignCast(self)), script.to_c());
    }

    pub fn get_script(self: *const Buffer) Script {
        return Script.from_c(C.hb_buffer_get_script(@ptrCast(@alignCast(self))));
    }

    pub fn set_language(self: *Buffer, language: ?*const Language) void {
        C.hb_buffer_set_language(@ptrCast(@alignCast(self)), @ptrCast(@alignCast(language)));
    }

    pub fn get_language(self: *const Buffer) ?*const Language {
        return @ptrCast(C.hb_buffer_get_language(@ptrCast(@alignCast(self))));
    }

    pub fn set_segment_properties(self: *Buffer, props: ?*const SegmentProperties) void {
        C.hb_buffer_set_segment_properties(@ptrCast(@alignCast(self)), @ptrCast(props));
    }

    pub fn get_segment_properties(self: *const Buffer, props: ?*SegmentProperties) void {
        C.hb_buffer_get_segment_properties(@ptrCast(@alignCast(self)), @ptrCast(props));
    }

    pub fn guess_segment_properties(self: *Buffer) void {
        C.hb_buffer_guess_segment_properties(@ptrCast(@alignCast(self)));
    }

    pub fn set_flags(self: *Buffer, flags: BufferFlags) void {
        C.hb_buffer_set_flags(@ptrCast(@alignCast(self)), flags.raw);
    }

    pub fn get_flags(self: *const Buffer) BufferFlags {
        return BufferFlags.from_raw(C.hb_buffer_get_flags(@ptrCast(@alignCast(self))));
    }

    pub fn set_cluster_level(self: *Buffer, cluster_level: BufferClusterLevel) void {
        C.hb_buffer_set_cluster_level(@ptrCast(@alignCast(self)), cluster_level.to_c());
    }

    pub fn get_cluster_level(self: *const Buffer) BufferClusterLevel {
        return BufferClusterLevel.from_c(C.hb_buffer_get_cluster_level(@ptrCast(@alignCast(self))));
    }

    pub fn set_replacement_codepoint(self: *Buffer, replacement: Codepoint) void {
        C.hb_buffer_set_replacement_codepoint(@ptrCast(@alignCast(self)), replacement);
    }

    pub fn get_replacement_codepoint(self: *const Buffer) Codepoint {
        return C.hb_buffer_get_replacement_codepoint(@ptrCast(@alignCast(self)));
    }

    pub fn set_invisible_glyph(self: *Buffer, invisible: Codepoint) void {
        C.hb_buffer_set_invisible_glyph(@ptrCast(@alignCast(self)), invisible);
    }

    pub fn get_invisible_glyph(self: *const Buffer) Codepoint {
        return C.hb_buffer_get_invisible_glyph(@ptrCast(@alignCast(self)));
    }

    pub fn set_not_found_glyph(self: *Buffer, not_found: Codepoint) void {
        C.hb_buffer_set_not_found_glyph(@ptrCast(@alignCast(self)), not_found);
    }

    pub fn get_not_found_glyph(self: *const Buffer) Codepoint {
        return C.hb_buffer_get_not_found_glyph(@ptrCast(@alignCast(self)));
    }

    pub fn set_not_found_variation_selector_glyph(self: *Buffer, not_found_variation_selector: Codepoint) void {
        C.hb_buffer_set_not_found_variation_selector_glyph(@ptrCast(@alignCast(self)), not_found_variation_selector);
    }

    pub fn get_not_found_variation_selector_glyph(self: *const Buffer) Codepoint {
        return C.hb_buffer_get_not_found_variation_selector_glyph(@ptrCast(@alignCast(self)));
    }

    pub fn set_random_state(self: *Buffer, state: c_uint) void {
        C.hb_buffer_set_random_state(@ptrCast(@alignCast(self)), state);
    }

    pub fn get_random_state(self: *const Buffer) c_uint {
        return C.hb_buffer_get_random_state(@ptrCast(@alignCast(self)));
    }

    pub fn clear_contents(self: *Buffer) void {
        C.hb_buffer_clear_contents(@ptrCast(@alignCast(self)));
    }

    pub fn pre_allocate(self: *Buffer, size: c_uint) bool {
        return C.hb_buffer_pre_allocate(@ptrCast(@alignCast(self)), size) != 0;
    }

    pub fn allocation_successful(self: *Buffer) bool {
        return C.hb_buffer_allocation_successful(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn reverse(self: *Buffer) void {
        C.hb_buffer_reverse(@ptrCast(@alignCast(self)));
    }

    pub fn reverse_range(self: *Buffer, start: c_uint, end: c_uint) void {
        C.hb_buffer_reverse_range(@ptrCast(@alignCast(self)), start, end);
    }

    pub fn reverse_clusters(self: *Buffer) void {
        C.hb_buffer_reverse_clusters(@ptrCast(@alignCast(self)));
    }

    pub fn add(self: *Buffer, codepoint: Codepoint, cluster: c_uint) void {
        C.hb_buffer_add(@ptrCast(@alignCast(self)), codepoint, cluster);
    }

    pub fn add_utf8(self: *Buffer, text: []const u8, item_offset: c_uint, item_length: c_int) void {
        C.hb_buffer_add_utf8(@ptrCast(@alignCast(self)), text.ptr, @intCast(text.len), item_offset, item_length);
    }

    pub fn add_utf16(self: *Buffer, text: []const u16, item_offset: c_uint, item_length: c_int) void {
        C.hb_buffer_add_utf16(@ptrCast(@alignCast(self)), text.ptr, @intCast(text.len), item_offset, item_length);
    }

    pub fn add_utf32(self: *Buffer, text: []const u32, item_offset: c_uint, item_length: c_int) void {
        C.hb_buffer_add_utf32(@ptrCast(@alignCast(self)), text.ptr, @intCast(text.len), item_offset, item_length);
    }

    pub fn add_latin1(self: *Buffer, text: []const u8, item_offset: c_uint, item_length: c_int) void {
        C.hb_buffer_add_latin1(@ptrCast(@alignCast(self)), text.ptr, @intCast(text.len), item_offset, item_length);
    }

    pub fn add_codepoints(self: *Buffer, text: []const Codepoint, item_offset: c_uint, item_length: c_int) void {
        C.hb_buffer_add_codepoints(@ptrCast(@alignCast(self)), text.ptr, @intCast(text.len), item_offset, item_length);
    }

    pub fn append(self: *Buffer, source: ?*const Buffer, start: c_uint, end: c_uint) void {
        C.hb_buffer_append(@ptrCast(@alignCast(self)), @ptrCast(source), start, end);
    }

    pub fn set_length(self: *Buffer, length: c_uint) bool {
        return C.hb_buffer_set_length(@ptrCast(@alignCast(self)), length) != 0;
    }

    pub fn get_length(self: *const Buffer) c_uint {
        return C.hb_buffer_get_length(@ptrCast(@alignCast(self)));
    }

    pub fn get_glyph_infos(self: *Buffer, length: ?*c_uint) ?[*]GlyphInfo {
        return @ptrCast(C.hb_buffer_get_glyph_infos(@ptrCast(@alignCast(self)), @ptrCast(length)));
    }

    pub fn get_glyph_positions(self: *Buffer, length: ?*c_uint) ?[*]GlyphPosition {
        return @ptrCast(C.hb_buffer_get_glyph_positions(@ptrCast(@alignCast(self)), @ptrCast(length)));
    }

    pub fn has_positions(self: *Buffer) bool {
        return C.hb_buffer_has_positions(@ptrCast(@alignCast(self))) != 0;
    }

    pub fn normalize_glyphs(self: *Buffer) void {
        C.hb_buffer_normalize_glyphs(@ptrCast(@alignCast(self)));
    }

    pub fn serialize_format_from_string(str: []const u8) BufferSerializeFormat {
        return BufferSerializeFormat.from_c(C.hb_buffer_serialize_format_from_string(str.ptr, @intCast(str.len)));
    }

    pub fn serialize_format_serial() c_uint {
        return C.hb_ot_shape_get_buffer_format_serial();
    }

    pub fn serialize_format_to_string(format: BufferSerializeFormat) ?[*:0]const u8 {
        return @ptrCast(C.hb_buffer_serialize_format_to_string(format.to_c()));
    }

    pub fn serialize_list_formats() ?[*]?[*:0]const u8 {
        return @ptrCast(C.hb_buffer_serialize_list_formats());
    }

    pub fn serialize_glyphs(self: *Buffer, start: c_uint, end: c_uint, buf: ?*u8, buf_size: c_uint, buf_consumed: ?*c_uint, font: ?*Font, format: BufferSerializeFormat, flags: BufferSerializeFlags) c_uint {
        return C.hb_buffer_serialize_glyphs(@ptrCast(@alignCast(self)), start, end, @ptrCast(buf), buf_size, @ptrCast(buf_consumed), @ptrCast(font), format.to_c(), flags.raw);
    }

    pub fn serialize_unicode(self: *Buffer, start: c_uint, end: c_uint, buf: ?*u8, buf_size: c_uint, buf_consumed: ?*c_uint, format: BufferSerializeFormat, flags: BufferSerializeFlags) c_uint {
        return C.hb_buffer_serialize_unicode(@ptrCast(@alignCast(self)), start, end, @ptrCast(buf), buf_size, @ptrCast(buf_consumed), format.to_c(), flags.raw);
    }

    pub fn serialize(self: *Buffer, start: c_uint, end: c_uint, buf: ?*u8, buf_size: c_uint, buf_consumed: ?*c_uint, font: ?*Font, format: BufferSerializeFormat, flags: BufferSerializeFlags) c_uint {
        return C.hb_buffer_serialize(@ptrCast(@alignCast(self)), start, end, @ptrCast(buf), buf_size, @ptrCast(buf_consumed), @ptrCast(font), format.to_c(), flags.raw);
    }

    pub fn deserialize_glyphs(self: *Buffer, buf: []const u8, end_ptr: ?*?[*:0]const u8, font: ?*Font, format: BufferSerializeFormat) bool {
        return C.hb_buffer_deserialize_glyphs(@ptrCast(@alignCast(self)), buf.ptr, @intCast(buf.len), @ptrCast(end_ptr), @ptrCast(font), format.to_c()) != 0;
    }

    pub fn deserialize_unicode(self: *Buffer, buf: []const u8, end_ptr: ?*?[*:0]const u8, format: BufferSerializeFormat) bool {
        return C.hb_buffer_deserialize_unicode(@ptrCast(@alignCast(self)), buf.ptr, @intCast(buf.len), @ptrCast(end_ptr), format.to_c()) != 0;
    }

    pub fn diff(self: *Buffer, reference_buffer: ?*Buffer, dottedcircle_glyph: Codepoint, position_fuzz: c_uint) BufferDiffFlags {
        return BufferDiffFlags.from_raw(C.hb_buffer_diff(@ptrCast(@alignCast(self)), @ptrCast(reference_buffer), dottedcircle_glyph, position_fuzz));
    }

    pub fn set_message_func(self: *Buffer, func: BufferMessageFunc, user_data: ?*anyopaque, destroy_func: DestroyFunc) void {
        C.hb_buffer_set_message_func(@ptrCast(@alignCast(self)), @ptrCast(func), user_data, @ptrCast(destroy_func));
    }

    pub fn changed(self: *Buffer) void {
        C.hb_buffer_changed(@ptrCast(@alignCast(self)));
    }
};

pub const ShapePlan = opaque {
    pub const to_c = c_opaque_conversions(ShapePlan, C.struct_hb_shape_plan_t).to_c;
    pub const from_c = c_opaque_conversions(ShapePlan, C.struct_hb_shape_plan_t).from_c;
    pub const to_c_ptr = c_opaque_conversions(ShapePlan, C.struct_hb_shape_plan_t).to_c_ptr;
    pub const from_c_ptr = c_opaque_conversions(ShapePlan, C.struct_hb_shape_plan_t).from_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(ShapePlan, C.struct_hb_shape_plan_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_opaque_conversions(ShapePlan, C.struct_hb_shape_plan_t).from_c_ptr_const;
    pub fn create(face: ?*Face, props: ?*const SegmentProperties, user_features: []const Feature, shaper_list: ?*const ?*const u8) ?*ShapePlan {
        return @ptrCast(C.hb_shape_plan_create(@ptrCast(face), @ptrCast(props), @ptrCast(user_features.ptr), @intCast(user_features.len), @ptrCast(shaper_list)));
    }

    pub fn create_cached(face: ?*Face, props: ?*const SegmentProperties, user_features: []const Feature, shaper_list: ?*const ?*const u8) ?*ShapePlan {
        return @ptrCast(C.hb_shape_plan_create_cached(@ptrCast(face), @ptrCast(props), @ptrCast(user_features.ptr), @intCast(user_features.len), @ptrCast(shaper_list)));
    }

    pub fn create2(face: ?*Face, props: ?*const SegmentProperties, user_features: []const Feature, coords: []const c_int, shaper_list: ?*const ?*const u8) ?*ShapePlan {
        return @ptrCast(C.hb_shape_plan_create2(@ptrCast(face), @ptrCast(props), @ptrCast(user_features.ptr), @intCast(user_features.len), @ptrCast(coords.ptr), @intCast(coords.len), @ptrCast(shaper_list)));
    }

    pub fn create_cached2(face: ?*Face, props: ?*const SegmentProperties, user_features: []const Feature, coords: []const c_int, shaper_list: ?*const ?*const u8) ?*ShapePlan {
        return @ptrCast(C.hb_shape_plan_create_cached2(@ptrCast(face), @ptrCast(props), @ptrCast(user_features.ptr), @intCast(user_features.len), @ptrCast(coords.ptr), @intCast(coords.len), @ptrCast(shaper_list)));
    }

    pub fn get_empty() ?*ShapePlan {
        return @ptrCast(C.hb_shape_plan_get_empty());
    }

    pub fn reference(self: *ShapePlan) ?*ShapePlan {
        return @ptrCast(C.hb_shape_plan_reference(@ptrCast(@alignCast(self))));
    }

    pub fn destroy(self: *ShapePlan) void {
        C.hb_shape_plan_destroy(@ptrCast(@alignCast(self)));
    }

    pub fn set_user_data(self: *ShapePlan, key: ?*UserDataKey, data: ?*anyopaque, destroy_func: DestroyFunc, replace: bool) bool {
        return C.hb_shape_plan_set_user_data(@ptrCast(@alignCast(self)), @ptrCast(key), data, @ptrCast(destroy_func), @intFromBool(replace)) != 0;
    }

    pub fn get_user_data(self: *const ShapePlan, key: ?*UserDataKey) ?*anyopaque {
        return @ptrCast(C.hb_shape_plan_get_user_data(@ptrCast(@alignCast(self)), @ptrCast(key)));
    }

    pub fn execute(self: *ShapePlan, font: ?*Font, buffer: ?*Buffer, features: []const Feature) bool {
        return C.hb_shape_plan_execute(@ptrCast(@alignCast(self)), @ptrCast(font), @ptrCast(buffer), @ptrCast(features.ptr), @intCast(features.len)) != 0;
    }

    pub fn get_shaper(self: *ShapePlan) ?[*:0]const u8 {
        return @ptrCast(C.hb_shape_plan_get_shaper(@ptrCast(@alignCast(self))));
    }

    pub fn ot_shape_plan_collect_lookups(self: *ShapePlan, table_tag: Tag, lookup_indexes: ?*Set) void {
        C.hb_ot_shape_plan_collect_lookups(@ptrCast(@alignCast(self)), table_tag.to_c(), @ptrCast(lookup_indexes));
    }

    pub fn ot_shape_plan_get_feature_tags(self: *ShapePlan, start_offset: c_uint, tag_count: ?*c_uint, tags: ?*Tag) c_uint {
        return C.hb_ot_shape_plan_get_feature_tags(@ptrCast(@alignCast(self)), start_offset, @ptrCast(tag_count), @ptrCast(tags));
    }
};

pub const ColorStop = extern struct {
    offset: f32,
    is_foreground: CBool,
    color: Color,
    pub const to_c = c_non_opaque_conversions(ColorStop, C.hb_color_stop_t).to_c;
    pub const from_c = c_non_opaque_conversions(ColorStop, C.hb_color_stop_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ColorStop, C.hb_color_stop_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ColorStop, C.hb_color_stop_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ColorStop, C.hb_color_stop_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ColorStop, C.hb_color_stop_t).from_c_ptr_const;
};

pub const OtMathKernEntry = extern struct {
    max_correction_height: Position,
    kern_value: Position,
    pub const to_c = c_non_opaque_conversions(OtMathKernEntry, C.hb_ot_math_kern_entry_t).to_c;
    pub const from_c = c_non_opaque_conversions(OtMathKernEntry, C.hb_ot_math_kern_entry_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(OtMathKernEntry, C.hb_ot_math_kern_entry_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(OtMathKernEntry, C.hb_ot_math_kern_entry_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(OtMathKernEntry, C.hb_ot_math_kern_entry_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(OtMathKernEntry, C.hb_ot_math_kern_entry_t).from_c_ptr_const;
};

pub const VarInt = extern union {
    u32: u32,
    i32: i32,
    u16: [2]u16,
    i16: [2]i16,
    u8: [4]u8,
    i8: [4]i8,
    pub const to_c = c_non_opaque_conversions(VarInt, C.union__hb_var_int_t).to_c;
    pub const from_c = c_non_opaque_conversions(VarInt, C.union__hb_var_int_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(VarInt, C.union__hb_var_int_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(VarInt, C.union__hb_var_int_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(VarInt, C.union__hb_var_int_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(VarInt, C.union__hb_var_int_t).from_c_ptr_const;
};

pub const VarNum = extern union {
    f: f32,
    u32: u32,
    i32: i32,
    u16: [2]u16,
    i16: [2]i16,
    u8: [4]u8,
    i8: [4]i8,
    pub const to_c = c_non_opaque_conversions(VarNum, C.union__hb_var_num_t).to_c;
    pub const from_c = c_non_opaque_conversions(VarNum, C.union__hb_var_num_t).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(VarNum, C.union__hb_var_num_t).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(VarNum, C.union__hb_var_num_t).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(VarNum, C.union__hb_var_num_t).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(VarNum, C.union__hb_var_num_t).from_c_ptr_const;
};

// -----------------------------------------------------------------------------
// Free functions
// -----------------------------------------------------------------------------

pub const Alloc = struct {
    pub fn malloc(size: usize) ?*anyopaque {
        return @ptrCast(C.hb_malloc(size));
    }

    pub fn calloc(nmemb: usize, size: usize) ?*anyopaque {
        return @ptrCast(C.hb_calloc(nmemb, size));
    }

    pub fn realloc(ptr: ?*anyopaque, size: usize) ?*anyopaque {
        return @ptrCast(C.hb_realloc(ptr, size));
    }

    pub fn free(ptr: ?*anyopaque) void {
        C.hb_free(ptr);
    }
};

pub const Paint = struct {
    pub fn reduce_linear_anchors(x0: f32, y0: f32, x1: f32, y1: f32, x2: f32, y2: f32, xx0: ?*f32, yy0: ?*f32, xx1: ?*f32, yy1: ?*f32) void {
        C.hb_paint_reduce_linear_anchors(x0, y0, x1, y1, x2, y2, @ptrCast(xx0), @ptrCast(yy0), @ptrCast(xx1), @ptrCast(yy1));
    }

    pub fn normalize_color_line(stops: []ColorStop, min: ?*f32, max: ?*f32) void {
        C.hb_paint_normalize_color_line(@ptrCast(stops.ptr), @intCast(stops.len), @ptrCast(min), @ptrCast(max));
    }

    pub fn sweep_gradient_tiles(stops: []const ColorStop, extend: PaintExtend, start_angle: f32, end_angle: f32, emit_patch: PaintSweepGradientTileFunc, user_data: ?*anyopaque) void {
        C.hb_paint_sweep_gradient_tiles(@ptrCast(stops.ptr), @intCast(stops.len), extend.to_c(), start_angle, end_angle, @ptrCast(emit_patch), user_data);
    }
};

pub fn shape_list_shapers() ?[*]?[*:0]const u8 {
    return @ptrCast(C.hb_shape_list_shapers());
}

pub fn version(major: ?*c_uint, minor: ?*c_uint, micro: ?*c_uint) void {
    C.hb_version(@ptrCast(major), @ptrCast(minor), @ptrCast(micro));
}

pub fn version_string() ?[*:0]const u8 {
    return @ptrCast(C.hb_version_string());
}

pub fn version_atleast(major: c_uint, minor: c_uint, micro: c_uint) bool {
    return C.hb_version_atleast(major, minor, micro) != 0;
}

test "HarfBuzz -> all declarations" {
    std.testing.refAllDecls(@This());
    inline for (.{ Alloc, Blob, Buffer, BufferClusterLevel, BufferContentType, BufferDiffFlags, BufferFlags, BufferSerializeFlags, BufferSerializeFormat, ColorLine, ColorStop, Direction, DrawFuncs, DrawLineCap, DrawState, Face, Feature, Font, FontExtents, FontFuncs, GlyphExtents, GlyphFlags, GlyphInfo, GlyphPosition, Language, Map, MemoryMode, OtBitsTag, OtColorLayer, OtColorPaletteFlags, OtLayoutBaselineTag, OtLayoutGlyphClass, OtMathConstant, OtMathGlyphPart, OtMathGlyphPartFlags, OtMathGlyphVariant, OtMathKern, OtMathKernEntry, OtMetaTag, OtMetricsTag, OtNameEntry, OtNameId, OtNameIdPredefined, OtNumberTag, OtVarAxis, OtVarAxisFlags, OtVarAxisInfo, PaintCompositeMode, PaintExtend, PaintFuncs, Script, SegmentProperties, Set, ShapePlan, StyleTag, UnicodeCombiningClass, UnicodeFuncs, UnicodeGeneralCategory, UserDataKey, VarInt, VarNum, Variation }) |T| {
        std.testing.refAllDecls(T);
    }
    inline for (.{ BufferClusterLevel, BufferContentType, BufferSerializeFormat, Direction, DrawLineCap, MemoryMode, OtBitsTag, OtLayoutBaselineTag, OtLayoutGlyphClass, OtMathConstant, OtMathKern, OtMetaTag, OtMetricsTag, OtNameIdPredefined, OtNumberTag, PaintCompositeMode, PaintExtend, Script, StyleTag, UnicodeCombiningClass, UnicodeGeneralCategory }) |E| {
        inline for (@typeInfo(E).@"enum".field_names) |field_name| {
            _ = @backingInt(@field(E, field_name));
        }
    }
    inline for (.{ BufferDiffFlags, BufferFlags, BufferSerializeFlags, GlyphFlags, OtColorPaletteFlags, OtMathGlyphPartFlags, OtVarAxisFlags }) |F| {
        inline for (@typeInfo(F.ENUM).@"enum".field_names) |field_name| {
            _ = @backingInt(@field(F.ENUM, field_name));
        }
    }
}

test "HarfBuzz -> Sanity check" {
    var major: c_uint = 0;
    var minor: c_uint = 0;
    var micro: c_uint = 0;
    version(&major, &minor, &micro);
    try std.testing.expect(major == 14);
}

test "HarfBuzz -> Color packed layout matches hb_color_t" {
    const color = ColorUtils.new(0x11, 0x22, 0x33, 0x44);
    try std.testing.expectEqual(@as(u32, 0x11223344), color.raw);
    try std.testing.expectEqual(@as(u8, 0x33), ColorUtils.get_red(color));
    try std.testing.expectEqual(@as(u8, 0x22), ColorUtils.get_green(color));
    try std.testing.expectEqual(@as(u8, 0x11), ColorUtils.get_blue(color));
    try std.testing.expectEqual(@as(u8, 0x44), ColorUtils.get_alpha(color));
    try std.testing.expectEqual(@as(u32, 0x11223344), ColorUtils.to_c(color));
    try std.testing.expectEqual(color.raw, ColorUtils.from_c(@as(C.hb_color_t, 0x11223344)).raw);
    try std.testing.expectEqual(@sizeOf(C.hb_color_t), @sizeOf(Color));
    try std.testing.expectEqual(@alignOf(C.hb_color_t), @alignOf(Color));
}
