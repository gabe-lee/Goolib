//! //TODO Documentation
//! #### License: Zlib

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
const Types = Root.Types;
const Math = Root.Math;
const Assert = Root.Assert;
const Utils = Root.Utils;
const Common = Root.CommonTypes;
const Test = Root.Testing;
const AllocatorModule = Root.Allocator;
const ListSlice = Root.ListSlice;
const Rect2 = Root.Rect2.Rect2;
const Vec2 = Root.Vec2.Vec2;
const Flags = Root.Flags.Flags;
const ComptimeTypePointer = Common.ComptimeTypePointer;
pub const Fixed_16_16 = if (CONFIG.INCLUDE_FREETYPE) Root.Text.FreeType.IntFixed else i32;
pub const Fixed_26_6 = if (CONFIG.INCLUDE_FREETYPE) Root.Text.FreeType.F26Dot6 else i32;

const dummy_alloc = AllocatorModule.Dummy.allocator_panic_free_noop;
const assert_with_reason = Assert.assert_with_reason;
const assert_with_reason_debug_only = Assert.assert_with_reason_debug_only;
const assert_unreachable = Assert.assert_unreachable;
const assert_unreachable_err = Assert.assert_unreachable_err;
const ct_assert_with_reason = Assert.ct_assert_with_reason;
const ct_assert_with_reason_debug_only = Assert.ct_assert_with_reason_debug_only;
const ct_assert_unreachable = Assert.ct_assert_unreachable;
const ct_assert_unreachable_err = Assert.ct_assert_unreachable_err;
const num_cast = Cast.num_cast;
const as_bytes = std.mem.asBytes;
const slice_as_bytes = std.mem.sliceAsBytes;

const DEBUG_VAL = Utils.DebugPrint.debug_val;

pub const FRect = Rect2(f32);
pub const IRect = Rect2(i32);
pub const FVec = Vec2(f32);
pub const IVec = Vec2(i32);
pub const Vec_26_6 = Vec2(Fixed_26_6);
pub const Vec_16_16 = Vec2(Fixed_16_16);

pub const FontSize = union(enum) {
    PIXELS_PER_EM_FLOAT: FVec,
    PIXELS_PER_EM_FIXED_26_6: Vec_26_6,

    pub fn pixels_per_em_float(vec: FVec) FontSize {
        return FontSize{ .PIXELS_PER_EM_FLOAT = vec };
    }
    pub fn pixels_per_em_fixed_26_6(vec: Vec_26_6) FontSize {
        return FontSize{ .PIXELS_PER_EM_FIXED_26_6 = vec };
    }

    pub fn to_fixed_26_6(self: FontSize) FontSize {
        switch (self) {
            .PIXELS_PER_EM_FIXED_26_6 => return self,
            .PIXELS_PER_EM_FLOAT => |val| {
                return FontSize{ .PIXELS_PER_EM_FIXED_26_6 = Vec_26_6{
                    .x = @intFromFloat(val.x * 64.0),
                    .y = @intFromFloat(val.y * 64.0),
                } };
            },
        }
    }
    pub fn to_float(self: FontSize) FontSize {
        switch (self) {
            .PIXELS_PER_EM_FLOAT => return self,
            .PIXELS_PER_EM_FIXED_26_6 => |val| {
                return FontSize{ .PIXELS_PER_EM_FLOAT = FVec{
                    .x = @as(f32, @floatFromInt(val.x)) / 64.0,
                    .y = @as(f32, @floatFromInt(val.y)) / 64.0,
                } };
            },
        }
    }

    pub fn get_fixed_26_6(self: FontSize) Vec_26_6 {
        return self.to_fixed_26_6().PIXELS_PER_EM_FIXED_26_6;
    }
    pub fn get_float(self: FontSize) FVec {
        return self.to_float().PIXELS_PER_EM_FLOAT;
    }
};

pub const PixelOffset = union(enum) {
    NONE: void,
    PIXELS_FLOAT: FVec,
    PIXELS_FIXED_26_6: Vec_26_6,

    pub fn no_pixel_offset() PixelOffset {
        return PixelOffset{ .NONE = {} };
    }
    pub fn pixel_offset_float(vec: FVec) PixelOffset {
        return PixelOffset{ .PIXELS_FLOAT = vec };
    }
    pub fn pixel_offset_fixed_26_6(vec: Vec_26_6) PixelOffset {
        return PixelOffset{ .PIXELS_FIXED_26_6 = vec };
    }

    pub fn to_fixed_26_6(self: PixelOffset) PixelOffset {
        switch (self) {
            .NONE => return PixelOffset{ .PIXELS_FIXED_26_6 = Vec_26_6.ZERO },
            .PIXELS_FIXED_26_6 => return self,
            .PIXELS_FLOAT => |val| {
                return PixelOffset{ .PIXELS_FIXED_26_6 = Vec_26_6{
                    .x = @intFromFloat(val.x * 64.0),
                    .y = @intFromFloat(val.y * 64.0),
                } };
            },
        }
    }
    pub fn to_float(self: PixelOffset) PixelOffset {
        switch (self) {
            .NONE => return PixelOffset{ .PIXELS_FLOAT = FVec.ZERO },
            .PIXELS_FLOAT => return self,
            .PIXELS_FIXED_26_6 => |val| {
                return PixelOffset{ .PIXELS_FLOAT = FVec{
                    .x = @as(f32, @floatFromInt(val.x)) / 64.0,
                    .y = @as(f32, @floatFromInt(val.y)) / 64.0,
                } };
            },
        }
    }
    pub fn get_fixed_26_6(self: PixelOffset) Vec_26_6 {
        return self.to_fixed_26_6().PIXELS_FIXED_26_6;
    }
    pub fn get_float(self: PixelOffset) FVec {
        return self.to_float().PIXELS_FLOAT;
    }
};

pub const FontSourceKind = enum {
    BYTES,
    PATH,
};

pub const FontSource = union(FontSourceKind) {
    BYTES: []const u8,
    PATH: Utils.File.Path,

    pub fn font_from_bytes(font_bytes: []const u8) FontSource {
        return FontSource{ .BYTES = font_bytes };
    }
    pub fn font_from_path(path: Utils.File.Path) FontSource {
        return FontSource{ .PATH = path };
    }

    pub fn hash(self: FontSource) u64 {
        var h = std.hash.Wyhash.init(0);
        self.hash_to(&h);
        return h.final();
    }
    pub fn hash_to(self: FontSource, h: *std.hash.Wyhash) void {
        switch (self) {
            .BYTES => |b| {
                h.update(&.{1});
                h.update(as_bytes(&b.ptr));
                h.update(as_bytes(&b.len));
            },
            .PATH => |p| {
                h.update(&.{2});
                switch (p) {
                    .ABSOLUTE => |pa| {
                        h.update(&.{1});
                        h.update(as_bytes(&pa.path.ptr));
                        h.update(as_bytes(&pa.path.len));
                    },
                    .RELATIVE_DIR => |pr| {
                        h.update(&.{2});
                        h.update(as_bytes(&pr.sub_path.ptr));
                        h.update(as_bytes(&pr.sub_path.len));
                        h.update(as_bytes(&pr.dir.handle));
                    },
                }
            },
        }
    }
    pub fn eql(a: FontSource, b: FontSource) bool {
        if (@backingInt(a) != @backingInt(b)) return false;
        switch (a) {
            .BYTES => |a_bytes| {
                const b_bytes = b.BYTES;
                if (a_bytes.ptr != b_bytes.ptr or a_bytes.len != b_bytes.len) return false;
            },
            .PATH => |a_path| {
                if (@backingInt(a_path) != @backingInt(b.PATH)) return false;
                switch (a_path) {
                    .ABSOLUTE => |a_abs_path| {
                        const b_abs_path = b.PATH.ABSOLUTE;
                        if (a_abs_path.path.ptr != b_abs_path.path.ptr or a_abs_path.path.len != b_abs_path.path.len) return false;
                    },
                    .RELATIVE_DIR => |a_rel_path| {
                        const b_rel_path = b.PATH.RELATIVE_DIR;
                        if (a_rel_path.sub_path.ptr != b_rel_path.sub_path.ptr or a_rel_path.sub_path.len != b_rel_path.sub_path.len or a_rel_path.dir.handle != b_rel_path.dir.handle) return false;
                    },
                }
            },
        }
        return true;
    }
};
pub const FontSourceWithIndex = struct {
    source: FontSource,
    index: u32,

    pub fn new(source: FontSource, index: u32) FontSourceWithIndex {
        return FontSourceWithIndex{ .source = source, .index = index };
    }

    pub fn hash(self: FontSourceWithIndex) u64 {
        var h = std.hash.Wyhash.init(0);
        h.update(std.mem.asBytes(&self.index));
        self.source.hash_to(&h);
        return h.final();
    }

    pub fn eql(a: FontSourceWithIndex, b: FontSourceWithIndex) bool {
        return a.index == b.index and a.source.eql(b.source);
    }
};

pub const YDirection = enum {
    Y_INCREASES_UPWARD,
    Y_INCREASES_DOWNWARD,
};

pub const GlyphHinting = Flags(enum(u8) {
    // zig fmt: off
    DEFAULT            = 0,
    NO_HINTING         = 0b01 << 0,
    NO_AUTO_HINTING    = 0b10 << 0,
    FORCE_AUTO_HINTING = 0b11 << 0,
    HINT_LIGHT         = 0b001 << 2,
    HINT_MONO          = 0b010 << 2,
    HINT_LCD_H         = 0b011 << 2,
    HINT_LCD_V         = 0b100 << 2,
    _,
    // zig fmt: on

    pub const HINT_ENABLE_MASK = 0b11 << 0;
    pub const HINT_STYLE_MASK = 0b111 << 2;
});

pub const RenderMode = Flags(enum(u8) {
    // zig fmt: off
    DEFAULT           = 0,
    GREY_1_BIT        = 1 << 0,
    GREY_8_BIT        = 1 << 1,
    GREY_8_BIT_NO_AA  = 1 << 2,
    SDF_8_BIT         = 1 << 3,
    PSDF_8_BIT        = 1 << 4,
    MSDF_24_BIT       = 1 << 5,
    _,
    // zig fmt: on
    pub const SDF_MASK = 0b111 << 3;
    pub const SDF_MASK_ENUM: @This() = @fromBackingInt(SDF_MASK);
    pub const SDF_MASK_1_CH = 0b011 << 3;
    pub const SDF_MASK_1_CH_ENUM: @This() = @fromBackingInt(SDF_MASK_1_CH);
    pub const NON_SDF_MASK = 0b111 << 0;
    pub const NON_SDF_MASK_ENUM: @This() = @fromBackingInt(NON_SDF_MASK);
});

pub const FontAxisValueFloat = struct {
    tag: [4]u8 = @splat(' '),
    val: f32,

    pub fn axis_val(tag: []const u8, val: f32) FontAxisValueFloat {
        var out = FontAxisValueFloat{
            .val = val,
        };
        const tag_len = @min(4, tag.len);
        @memcpy(out.tag[0..tag_len], tag[0..tag_len]);
        return out;
    }
};
pub const FontAxisValueFixed_16_16 = struct {
    val: Fixed_16_16,
    tag: [4]u8 = @splat(' '),

    pub fn axis_val(tag: []const u8, val: Fixed_16_16) FontAxisValueFixed_16_16 {
        var out = FontAxisValueFixed_16_16{
            .val = val,
        };
        const tag_len = @min(4, tag.len);
        @memcpy(out.tag[0..tag_len], tag[0..tag_len]);
        return out;
    }
};

pub const AxisVariations = union(enum) {
    USE_DEFAULT_VARIABLE_AXES_SETTINGS: void,
    SET_VARIABLE_AXES_FIXED_16_16_GUARANTEED_ORDER: []const Fixed_16_16,
    SET_VARIABLE_AXES_FLOAT_GUARANTEED_ORDER: []const f32,
    SET_VARIABLE_AXES_FIXED_16_16: []const FontAxisValueFixed_16_16,
    SET_VARIABLE_AXES_FLOAT: []const FontAxisValueFloat,

    pub fn use_default_variable_axes_settings() AxisVariations {
        return AxisVariations{ .USE_DEFAULT_VARIABLE_AXES_SETTINGS = {} };
    }
    pub fn set_font_variable_axes_fixed_16_16_guaranteed_order(data: []const Fixed_16_16) AxisVariations {
        return AxisVariations{ .SET_VARIABLE_AXES_FIXED_16_16_GUARANTEED_ORDER = data };
    }
    pub fn set_font_variable_axes_float_guaranteed_order(data: []const f32) AxisVariations {
        return AxisVariations{ .SET_VARIABLE_AXES_FLOAT_GUARANTEED_ORDER = data };
    }
    pub fn set_font_variable_axes_fixed_16_16(data: []const FontAxisValueFixed_16_16) AxisVariations {
        return AxisVariations{ .SET_VARIABLE_AXES_FIXED_16_16 = data };
    }
    pub fn set_font_variable_axes_float(data: []const FontAxisValueFloat) AxisVariations {
        return AxisVariations{ .SET_VARIABLE_AXES_FLOAT = data };
    }
};

pub const GlyphRasterKey = struct {
    /// The source of the font data. The implementation may choose to cache
    /// a font once loaded, and compare it's cached font to this font source,
    /// or it may reload the font for every glyph request
    font: FontSource,
    /// For font files/data that have multiple fonts per file,
    /// this indicates which of the fonts to use.
    font_index: u32 = 0,
    /// The glyph index to render. This is not the same as the character code,
    /// and the glyph index should be retrieved by some other external means
    glyph: u32,
    /// The realative size to render the glyph at. This defines the 'base size' for
    /// the font, but each glyph may render at a different true size relative to this
    /// base size
    size: FontSize,
    /// The sub-pixel offset to render the glyph at, if any.
    sub_pixel_offset: PixelOffset = .no_pixel_offset(),
    /// Request specific hinting settings. The backend may choose to ignore these or support only some flags.
    /// The backend may choose to return an error for unsupported/ignored
    /// modes, or continue silently.
    hinting: GlyphHinting = GlyphHinting.from_enum(.DEFAULT),
    /// Request one (or more) specific render mode(s) of the backend. The backend may choose the ignore this setting,
    /// or only support a subset of the options. The backend may choose to return an error for unsupported/ignored
    /// modes, or continue silently.
    render_mode: RenderMode = RenderMode.from_enum(.DEFAULT),
    /// Only for SDF rendering modes. This is the maximum unsigned/unbiased value for the sdf output,
    /// representing a point most OUTSIDE the shape.
    sdf_min_value: u8 = 0,
    /// Only for SDF rendering modes. This is the minimum unsigned/unbiased value for the sdf output,
    /// representing a point most INSIDE the shape.
    sdf_max_value: u8 = 255,
    /// Only for SDF rendering modes. This is the maximum distance an sdf can spread outward from the contour,
    /// in pixels, before the pixels are culled
    sdf_spread_distance_max: u8 = 6,
    /// Only for SDF rendering modes. Distance in pixels over which a field moving away from a contour
    /// decreases from the zero-value (on contour) to the min-value (farthest outside), or increases from the
    /// zero-value (on contour) to the max-value (farthest inside). This determines the steepness of the gradient,
    /// but `sdf_spread_distance_max` determines the maximum number of pixels away the gradient is rendered.
    sdf_spread_distance: u8 = 127,
    /// The settings for fonts with variable axes. Fonts that have no variable axes, or backends that
    /// do not support variable axes may choose to ignore these values.
    var_axes: AxisVariations = AxisVariations.use_default_variable_axes_settings(),

    pub fn to_size_check_options(self: GlyphRasterKey, current_ticks: u64) Root.Text.GlyphRasterAdapter.GlyphRasterCheckSizeOptions {
        return Root.Text.GlyphRasterAdapter.GlyphRasterCheckSizeOptions{
            .font = self.font,
            .font_index = self.font_index,
            .glyph = self.glyph,
            .size = self.size,
            .sub_pixel_offset = self.sub_pixel_offset,
            .hinting = self.hinting,
            .render_mode = self.render_mode,
            .sdf_min_value = self.sdf_min_value,
            .sdf_max_value = self.sdf_max_value,
            .sdf_spread_distance_max = self.sdf_spread_distance_max,
            .sdf_spread_distance = self.sdf_spread_distance,
            .var_axes = self.var_axes,
            .current_ticks = current_ticks,
        };
    }

    /// This is not GUARANTEED to produce a unique hash for every unique
    /// GlyphRasterKey. If you need better hashing, or have some other
    /// solution for unique glyph keys, ignore this and implement your own.
    pub fn hash(self: GlyphRasterKey) u64 {
        var h = std.hash.Wyhash.init(0);
        self.font.hash_to(&h);
        h.update(as_bytes(&self.font_index));
        h.update(as_bytes(&self.glyph));
        h.update(as_bytes(&self.size.get_fixed_26_6()));
        h.update(as_bytes(&self.sub_pixel_offset.get_fixed_26_6()));
        h.update(as_bytes(&self.hinting.raw));
        h.update(as_bytes(&self.render_mode.raw));
        h.update(as_bytes(&self.sdf_max_value));
        h.update(as_bytes(&self.sdf_min_value));
        h.update(as_bytes(&self.sdf_spread_distance_max));
        h.update(as_bytes(&self.sdf_spread_distance));
        switch (self.var_axes) {
            .USE_DEFAULT_VARIABLE_AXES_SETTINGS => {
                h.update(&.{1});
            },
            .SET_VARIABLE_AXES_FIXED_16_16_GUARANTEED_ORDER => |LIST| {
                h.update(&.{2});
                h.update(slice_as_bytes(LIST));
            },
            .SET_VARIABLE_AXES_FLOAT_GUARANTEED_ORDER => |LIST| {
                h.update(&.{3});
                h.update(slice_as_bytes(LIST));
            },
            .SET_VARIABLE_AXES_FIXED_16_16 => |LIST| {
                h.update(&.{4});
                for (LIST) |axis| {
                    h.update(as_bytes(&axis.val));
                    h.update(axis.tag[0..]);
                }
            },
            .SET_VARIABLE_AXES_FLOAT => |LIST| {
                h.update(&.{5});
                for (LIST) |axis| {
                    h.update(as_bytes(&axis.val));
                    h.update(axis.tag[0..]);
                }
            },
        }
        return h.final();
    }

    /// This is not GUARANTEED to return true for two inputs that have equal rasterizer/output results,
    /// nor is it GUARANTEED to return false for two inputs that have unequal rasterizer/output results,
    /// but it should be 'good enough' for most cases. If you need better equality, or have some other
    /// solution for unique glyph keys, ignore this and implement your own.
    pub fn eql(a: GlyphRasterKey, b: GlyphRasterKey) bool {
        if (a.font_index != b.font_index) return false;
        if (a.glyph != b.glyph) return false;
        if (a.hinting.raw != b.hinting.raw) return false;
        if (a.render_mode.raw != b.render_mode.raw) return false;
        if (!a.size.get_fixed_26_6().equals(b.size.get_fixed_26_6())) return false;
        if (!a.sub_pixel_offset.get_fixed_26_6().equals(b.sub_pixel_offset.get_fixed_26_6())) return false;
        if (a.sdf_max_value != b.sdf_max_value) return false;
        if (a.sdf_min_value != b.sdf_min_value) return false;
        if (a.sdf_spread_distance != b.sdf_spread_distance) return false;
        if (a.sdf_spread_distance_max != b.sdf_spread_distance_max) return false;
        if (!a.font.eql(b.font)) return false;
        if (@backingInt(a.var_axes) != @backingInt(b.var_axes)) return false;
        switch (a.var_axes) {
            .USE_DEFAULT_VARIABLE_AXES_SETTINGS => {},
            .SET_VARIABLE_AXES_FIXED_16_16 => |LIST| {
                const other = b.var_axes.SET_VARIABLE_AXES_FIXED_16_16;
                if (LIST.len != other.len) return false;
                for (LIST, other) |aa, bb| {
                    if (aa.val != bb.val or !std.mem.eql(u8, aa.tag[0..], bb.tag[0..])) return false;
                }
            },
            .SET_VARIABLE_AXES_FIXED_16_16_GUARANTEED_ORDER => |LIST| {
                if (!std.mem.eql(Fixed_16_16, LIST, b.var_axes.SET_VARIABLE_AXES_FIXED_16_16_GUARANTEED_ORDER)) return false;
            },
            .SET_VARIABLE_AXES_FLOAT => |LIST| {
                const other = b.var_axes.SET_VARIABLE_AXES_FLOAT;
                if (LIST.len != other.len) return false;
                for (LIST, other) |aa, bb| {
                    if (@as(u32, @bitCast(aa.val)) != @as(u32, @bitCast(bb.val)) or !std.mem.eql(u8, aa.tag[0..], bb.tag[0..])) return false;
                }
            },
            .SET_VARIABLE_AXES_FLOAT_GUARANTEED_ORDER => |LIST| {
                if (!std.mem.eql(u8, slice_as_bytes(LIST), slice_as_bytes(b.var_axes.SET_VARIABLE_AXES_FLOAT_GUARANTEED_ORDER))) return false;
            },
        }
        return true;
    }
};
