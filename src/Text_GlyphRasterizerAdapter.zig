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
const ComptimeTypePointer = Common.ComptimeTypePointer;
const Fixed_16_16 = Root.Text.FreeType.IntFixed;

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

const DEBUG_VAL = Utils.DebugPrint.debug_val;

// pub fn Rect2WithLayer(comptime UNIT_TYPE: type) type {
//     return struct {
//         rect: Rect2(UNIT_TYPE),
//         layer: UNIT_TYPE,
//     };
// }

pub fn RasterDest(comptime INDEX_TYPE: type) type {
    return struct {
        const Self = @This();

        first_byte: [*]u8,
        width: INDEX_TYPE,
        height: INDEX_TYPE,
        row_stride_in_pixels: INDEX_TYPE,
        bytes_per_pixel: INDEX_TYPE,

        pub fn row_stride_in_bytes(self: Self) INDEX_TYPE {
            return self.row_stride_in_pixels * self.bytes_per_pixel;
        }
    };
}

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
};

pub const FRect = Rect2(f32);
pub const FVec = Vec2(f32);

pub fn GlyphRasterInterface(comptime RASTER_GRID_INDEX_TYPE: type) type {
    ct_assert_with_reason(Types.type_is_int(RASTER_GRID_INDEX_TYPE), @src(), "`RASTER_GRID_INDEX_TYPE` must be an integer type, got type `{s}``", .{@typeName(RASTER_GRID_INDEX_TYPE)});
    return struct {
        const Self = @This();

        object: ?*anyopaque = null,
        vtable: *const VTable = VTABLE_UNIMPLEMENTED,

        pub const Index = RASTER_GRID_INDEX_TYPE;
        pub const Dest = RasterDest(Index);

        pub const IRect = Rect2(Index);
        pub const IVec = Vec2(Index);

        pub const VTable = struct {
            /// Get the expected bounding box (`Rect2(f32)`) of the glyph after rasterization, or null if the glyph doesnt exist in the font or some other error occured
            get_size_for_rasterized_glyph: *const fn (obj: ?*anyopaque, font: FontSource, glyph: u16, scale: FVec, var_axes: AxisVariations) ?FRect,
            /// Rasterize the glyph to the destination bytes, returning `true` if successful, or `false` if an error occured.
            rasterize_glyph: *const fn (obj: ?*anyopaque, font: FontSource, glyph: u16, scale: FVec, var_axes: AxisVariations, offset: FVec, dest: Dest) bool,
        };
        pub const VTABLE_UNIMPLEMENTED = VTable{
            .get_size_for_rasterized_glyph = get_size_for_rasterized_glyph_unimplemented,
            .rasterize_glyph = rasterize_glyph_unimplemented,
        };

        fn get_size_for_rasterized_glyph_unimplemented(_: ?*anyopaque, _: FontSource, _: u16, _: FVec, _: AxisVariations) ?FRect {
            assert_unreachable(@src(), "no `get_size_for_rasterized_glyph` function supplied", .{});
            return null;
        }
        fn rasterize_glyph_unimplemented(_: ?*anyopaque, _: FontSource, _: u16, _: FVec, _: AxisVariations, _: FVec, _: Dest) bool {
            assert_unreachable(@src(), "no `rasterize_glyph` function supplied", .{});
            return false;
        }

        /// Get the expected bounding box (`Rect2(f32)`) of the glyph after rasterization, or null if the glyph doesnt exist in the font or some other error occured
        pub fn get_size_for_rasterized_glyph(self: Self, font: FontSource, glyph: u16, scale: FVec, var_axes: AxisVariations) ?FRect {
            return self.vtable.get_size_for_rasterized_glyph(self.object, font, glyph, scale, var_axes);
        }

        /// Rasterize the glyph to the destination bytes, returning `true` if successful, or `false` if an error occured.
        pub fn rasterize_glyph(self: Self, font: FontSource, glyph: u16, scale: FVec, var_axes: AxisVariations, offset: FVec, dest: Dest) bool {
            return self.vtable.rasterize_glyph(self.object, font, glyph, scale, var_axes, offset, dest);
        }
    };
}

pub const GlyphRasterSourceKind = enum {
    PASSED_INTERFACE,
    CACHED_INTERFACE,
    COMPTIME_INTERFACE_PTR,
    PASSED_COMPLIANT_INSTANCE_PTR,
    CACHED_COMPLIANT_INSTANCE_PTR,
    COMPTIME_COMPLIANT_INSTANCE_PTR,
};

pub fn GlyphRasterSource(comptime RASTER_GRID_INDEX_TYPE: type) type {
    return union(GlyphRasterSourceKind) {
        const Self = @This();

        PASSED_INTERFACE: void,
        CACHED_INTERFACE: void,
        COMPTIME_INTERFACE_PTR: *const GlyphRasterInterface(RASTER_GRID_INDEX_TYPE),
        PASSED_COMPLIANT_INSTANCE_PTR: type,
        CACHED_COMPLIANT_INSTANCE_PTR: type,
        COMPTIME_COMPLIANT_INSTANCE_PTR: ComptimeTypePointer,

        pub fn passed_interface() Self {
            return Self{ .PASSED_INTERFACE = {} };
        }
        pub fn cached_interface() Self {
            return Self{ .CACHED_INTERFACE = {} };
        }
        pub fn comptime_interface_ptr(ptr: *const GlyphRasterInterface(RASTER_GRID_INDEX_TYPE)) Self {
            return Self{ .COMPTIME_INTERFACE_PTR = ptr };
        }
        pub fn passed_compliant_instance_ptr(comptime T: type) Self {
            return Self{ .PASSED_COMPLIANT_INSTANCE_PTR = T };
        }
        pub fn cached_compliant_instance_ptr(comptime T: type) Self {
            return Self{ .CACHED_COMPLIANT_INSTANCE_PTR = T };
        }
        pub fn comptime_compliant_instance_ptr(comptime T: type, comptime ptr: *T) Self {
            return Self{ .COMPTIME_COMPLIANT_INSTANCE_PTR = .comptime_type_pointer(T, ptr) };
        }

        pub fn CONST_TYPE(comptime self: Self) type {
            return switch (comptime self) {
                .PASSED_INTERFACE => void,
                .CACHED_INTERFACE => void,
                .COMPTIME_INTERFACE_PTR => *const GlyphRasterInterface(RASTER_GRID_INDEX_TYPE),
                .PASSED_COMPLIANT_INSTANCE_PTR => void,
                .CACHED_COMPLIANT_INSTANCE_PTR => void,
                .COMPTIME_COMPLIANT_INSTANCE_PTR => |INFO| INFO.Type(),
            };
        }
        pub fn CONST_TYPE_INIT(comptime self: Self) self.CONST_TYPE() {
            return switch (comptime self) {
                .PASSED_INTERFACE => {},
                .CACHED_INTERFACE => {},
                .COMPTIME_INTERFACE_PTR => |PTR| PTR,
                .PASSED_COMPLIANT_INSTANCE_PTR => {},
                .CACHED_COMPLIANT_INSTANCE_PTR => {},
                .COMPTIME_COMPLIANT_INSTANCE_PTR => |INFO| INFO.typed(),
            };
        }
        pub fn FIELD_TYPE(comptime self: Self) type {
            return switch (comptime self) {
                .PASSED_INTERFACE => void,
                .CACHED_INTERFACE => GlyphRasterInterface(RASTER_GRID_INDEX_TYPE),
                .COMPTIME_INTERFACE_PTR => void,
                .PASSED_COMPLIANT_INSTANCE_PTR => void,
                .CACHED_COMPLIANT_INSTANCE_PTR => |T| *T,
                .COMPTIME_COMPLIANT_INSTANCE_PTR => void,
            };
        }
        pub fn FIELD_TYPE_INIT(comptime self: Self) self.FIELD_TYPE() {
            return switch (comptime self) {
                .PASSED_INTERFACE => {},
                .CACHED_INTERFACE => GlyphRasterInterface(RASTER_GRID_INDEX_TYPE){},
                .COMPTIME_INTERFACE_PTR => {},
                .PASSED_COMPLIANT_INSTANCE_PTR => {},
                .CACHED_COMPLIANT_INSTANCE_PTR => undefined,
                .COMPTIME_COMPLIANT_INSTANCE_PTR => {},
            };
        }
        pub fn PASSED_TYPE(comptime self: Self) type {
            return switch (comptime self) {
                .PASSED_INTERFACE => GlyphRasterInterface(RASTER_GRID_INDEX_TYPE),
                .CACHED_INTERFACE => void,
                .COMPTIME_INTERFACE_PTR => void,
                .PASSED_COMPLIANT_INSTANCE_PTR => |T| *T,
                .CACHED_COMPLIANT_INSTANCE_PTR => void,
                .COMPTIME_COMPLIANT_INSTANCE_PTR => void,
            };
        }
        pub fn PASSED_NIL(comptime self: Self) self.PASSED_TYPE() {
            return switch (comptime self) {
                .PASSED_INTERFACE => GlyphRasterInterface(RASTER_GRID_INDEX_TYPE){},
                .CACHED_INTERFACE => {},
                .COMPTIME_INTERFACE_PTR => {},
                .PASSED_COMPLIANT_INSTANCE_PTR => undefined,
                .CACHED_COMPLIANT_INSTANCE_PTR => {},
                .COMPTIME_COMPLIANT_INSTANCE_PTR => {},
            };
        }

        pub fn USE_CONST(comptime self: Self) bool {
            return switch (comptime self) {
                .COMPTIME_INTERFACE_PTR, .COMPTIME_COMPLIANT_INSTANCE_PTR => true,
                else => false,
            };
        }
        pub fn USE_FIELD(comptime self: Self) bool {
            return switch (comptime self) {
                .CACHED_INTERFACE, .CACHED_COMPLIANT_INSTANCE_PTR => true,
                else => false,
            };
        }
        pub fn USE_PASSED(comptime self: Self) bool {
            return switch (comptime self) {
                .PASSED_INTERFACE, .PASSED_COMPLIANT_INSTANCE_PTR => true,
                else => false,
            };
        }
    };
}

pub const AxisVariations = union(enum) {
    NONE_OR_PREVIOUS: void,
    RESET_TO_DEFAULT: void,
    SET_VARIABLE_AXES_FIXED_16_16: []const Fixed_16_16,
    SET_VARIABLE_AXES_FLOAT: []const f32,

    pub fn no_variable_font_axes() AxisVariations {
        return AxisVariations{ .NONE_OR_PREVIOUS = {} };
    }
    pub fn use_previous_font_axis_settings() AxisVariations {
        return AxisVariations{ .NONE_OR_PREVIOUS = {} };
    }
    pub fn reset_font_variable_axes_to_default() AxisVariations {
        return AxisVariations{ .RESET_TO_DEFAULT = {} };
    }
    pub fn set_font_variable_axes_fixed_16_16(data: []const Fixed_16_16) AxisVariations {
        return AxisVariations{ .SET_VARIABLE_AXES_FIXED_16_16 = data };
    }
    pub fn set_font_variable_axes_float(data: []const f32) AxisVariations {
        return AxisVariations{ .SET_VARIABLE_AXES_FLOAT = data };
    }
};

pub fn ct_assert_type_is_compliant_type(comptime T: type, comptime RASTER_GRID_INDEX_TYPE: type) void {
    ct_assert_with_reason(Types.type_has_decl_with_type(T, "get_size_for_rasterized_glyph", fn (*T, FontSource, u16, FVec, AxisVariations) ?FRect), @src(), "type `{s}` is missing the `pub fn get_size_for_rasterized_glyph(self: *{s}, font: FontSource, glyph: u16, scale: Vec2(f32), var_axes: AxisVariations) ?Rect2(f32)` function", .{@typeName(T)}, @typeName(T));
    ct_assert_with_reason(Types.type_has_decl_with_type(T, "rasterize_glyph", fn (*T, FontSource, u16, FVec, AxisVariations, FVec, RasterDest(RASTER_GRID_INDEX_TYPE)) bool), @src(), "type `{s}` is missing the `pub fn rasterize_glyph(self: *{s}, font: FontSource, glyph: u16, scale: Vec2(f32), var_axes: AxisVariations, offset: Vec2(f32), dest: RasterDest(RASTER_GRID_INDEX_TYPE)) void` function", .{@typeName(T)}, @typeName(T));
}

pub fn GlyphRasterAdapter(comptime RASTER_GRID_INDEX_TYPE: type, comptime RASTER_SOURCE: GlyphRasterSource(RASTER_GRID_INDEX_TYPE)) type {
    switch (comptime RASTER_SOURCE) {
        .PASSED_COMPLIANT_INSTANCE_PTR, .CACHED_COMPLIANT_INSTANCE_PTR => |T| {
            ct_assert_type_is_compliant_type(T);
        },
        .COMPTIME_COMPLIANT_INSTANCE_PTR => |INFO| {
            ct_assert_type_is_compliant_type(INFO.T);
        },
        else => {},
    }
    return struct {
        const Self = @This();

        const C: RASTER_SOURCE.CONST_TYPE() = RASTER_SOURCE.CONST_TYPE_INIT();
        f: RASTER_SOURCE.FIELD_TYPE() = RASTER_SOURCE.FIELD_TYPE_INIT(),

        pub const PassedType = RASTER_SOURCE.PASSED_TYPE();
        pub const CachedType = RASTER_SOURCE.FIELD_TYPE();
        pub const StaticType = RASTER_SOURCE.CONST_TYPE();

        pub const Index = RASTER_GRID_INDEX_TYPE;
        pub const Dest = RasterDest(Index);

        pub const IRect = Rect2(Index);
        pub const IVec = Vec2(Index);

        pub fn glyph_raster_adapter(cache: CachedType) Self {
            return Self{ .f = cache };
        }

        /// Get the expected bounding box (`Rect2(f32)`) of the glyph after rasterization, or null if the glyph doesnt exist in the font or some other error occured
        pub inline fn get_size_for_rasterized_glyph(self: Self, font: FontSource, glyph: u16, scale: FVec, var_axes: AxisVariations, passed_glyph_rasterizer: PassedType) ?FRect {
            if (comptime RASTER_SOURCE.USE_PASSED()) {
                return passed_glyph_rasterizer.get_size_for_rasterized_glyph(font, glyph, scale, var_axes);
            } else if (comptime RASTER_SOURCE.USE_FIELD()) {
                return self.f.get_size_for_rasterized_glyph(font, glyph, scale, var_axes);
            } else {
                return C.get_size_for_rasterized_glyph(font, glyph, scale, var_axes);
            }
        }

        /// Rasterize the glyph to the destination bytes, returning `true` if successful, or `false` if an error occured.
        pub inline fn rasterize_glyph(self: Self, font: FontSource, glyph: u16, scale: FVec, var_axes: AxisVariations, offset: FVec, dest: Dest, passed_glyph_rasterizer: PassedType) bool {
            if (comptime RASTER_SOURCE.USE_PASSED()) {
                return passed_glyph_rasterizer.rasterize_glyph(font, glyph, scale, var_axes, offset, dest);
            } else if (comptime RASTER_SOURCE.USE_FIELD()) {
                return self.f.rasterize_glyph(font, glyph, scale, var_axes, offset, dest);
            } else {
                return C.rasterize_glyph(font, glyph, scale, var_axes, offset, dest);
            }
        }
    };
}
