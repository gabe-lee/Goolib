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
const Type = Root.Types;
const Math = Root.Math;
const Assert = Root.Assert;
const Utils = Root.Utils;
const Common = Root.CommonTypes;
const Test = Root.Testing;
const AllocatorModule = Root.Allocator;
const ListSlice = Root.ListSlice;
const Rect2 = Root.Rect2.Rect2;
const Vec2 = Root.Vec2.Vec2;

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

pub const GlyphRasterSourceKind = enum {
    PASSED_INTERFACE,
    CACHED_INTERFACE,
    COMPTIME_INTERFACE_PTR,
    PASSED_COMPLIANT_TYPE_PTR,
    CACHED_COMPLIANT_TYPE_PTR,
    COMPTIME_COMPLIANT_TYPE_PTR,
};

pub fn Rect2WithLayer(comptime UNIT_TYPE: type) type {
    return struct {
        rect: Rect2(UNIT_TYPE),
        layer: UNIT_TYPE,
    };
}

pub fn RasterDest(comptime INDEX_TYPE: type) type {
    return struct {
        const Self = @This();

        first_byte: [*]u8,
        width: INDEX_TYPE,
        height: INDEX_TYPE,
        row_stride: INDEX_TYPE,
        bytes_per_pixel: INDEX_TYPE,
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

pub fn GlyphRasterInterface(comptime RASTER_GRID_INDEX_TYPE: type) type {
    ct_assert_with_reason(Type.type_is_int(RASTER_GRID_INDEX_TYPE), @src(), "`RASTER_GRID_INDEX_TYPE` must be a numeric type (int or float), got type `{s}``", .{@typeName(RASTER_GRID_INDEX_TYPE)});
    return struct {
        const Self = @This();

        object: ?*anyopaque,
        vtable: *const VTable,

        pub const Index = RASTER_GRID_INDEX_TYPE;
        pub const Dest = RasterDest(Index);

        pub const Rect = Rect2(Index);
        pub const Vec = Vec2(Index);
        pub const FVec = Vec2(f32);

        pub const VTable = struct {
            get_size_for_rasterized_glyph: *const fn (obj: ?*anyopaque, font: FontSource, glyph: u16, scale: FVec) ?FRect,
            rasterize_glyph: *const fn (obj: ?*anyopaque, font: FontSource, glyph: u16, scale: FVec, offset: FVec, dest: Dest) void,
        };

        pub fn get_size_for_rasterized_glyph(self: Self, font: FontSource, glyph: u16, scale: FVec) ?FRect {
            return self.vtable.get_size_for_rasterized_glyph(self.object, font, glyph, scale);
        }

        pub fn rasterize_glyph(self: Self, font: FontSource, glyph: u16, scale: FVec, offset: FVec, dest: Dest) void {
            return self.vtable.rasterize_glyph(self.object, font, glyph, scale, offset, dest);
        }
    };
}
