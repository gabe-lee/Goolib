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
const AABB2 = Root.AABB2.define_aabb2_type;
const Vec2 = Root.Vec2.Vec2;
const Flags = Root.Flags.Flags;
const ComptimeTypePointer = Common.ComptimeTypePointer;
const Fixed_16_16 = if (CONFIG.INCLUDE_FREETYPE) Root.Text.FreeType.IntFixed else i32;
const Fixed_26_6 = if (CONFIG.INCLUDE_FREETYPE) Root.Text.FreeType.F26Dot6 else i32;
const TextCommon = Root.Text.CommonTypes;
const XYOrigin = Common.XYOrigin;

pub const LayeredRowPackedGlyphAtlasModule = @import("./Text_GlyphAtlasAdapter_LayeredRowPacker.zig");
pub const LayeredRowPackedGlyphAtlas = LayeredRowPackedGlyphAtlasModule.LayeredRowPackedGlyphAtlas;

comptime {
    if (build.is_test) {
        _ = @import("./Text_GlyphAtlasAdapter_LayeredRowPacker.zig");
    }
}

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

pub const FontSourceKind = TextCommon.FontSourceKind;
pub const FontSource = TextCommon.FontSource;

pub const FRect = Rect2(f32);
pub const IRect = Rect2(i32);
pub const URect = Rect2(u32);
pub const FVec = Vec2(f32);
pub const IVec = Vec2(i32);
pub const Vec_26_6 = Vec2(Fixed_26_6);
pub const Vec_16_16 = Vec2(Fixed_16_16);

pub const FontSize = TextCommon.FontSize;
pub const PixelOffset = TextCommon.PixelOffset;
pub const GlyphRasterKey = TextCommon.GlyphRasterKey;
pub const YDirection = TextCommon.YDirection;

pub const GlyphAtlasAdapterTypeDef = struct {
    /// The size type used in the atlas. This is almost always
    /// an unsigned integer, as it usually represents an actual
    /// x/y integer offset into a 2D array of pixels. MUST be a numeric
    /// type.
    ATLAS_SIZE_TYPE: type = u32,
    /// The allocator source used by the atlas.
    ATLAS_ALLOC_SOURCE: AllocatorModule.AllocSource = .passed_allocator_interface(),
    /// The size type used by the rasterizer. This is commonly
    /// a numeric type that can be negative. MUST be a numeric type.
    RASTER_SIZE_TYPE: type = i32,
    /// The type of the vector components for the `min_pos_to_pen_pos` field
    /// on the glyph location. Must be a numeric type, and it is recommended
    /// that it is a numeric type that can be negative.
    OFFSET_SIZE_TYPE: type = f32,
    /// A type used by the implementation to more quickly identify a unique GlyphRasterKey.
    ///
    /// This is provided for implementations and end users to pre-compute a 'fast' id version of a GlyphRasterKey
    /// for use in the 'fast' methods, if any.
    ///
    /// This could be a hash value, and integer index into a cache, or just a GlyphRasterKey (meaning there is no fast path).
    GLYPH_KEY_FAST_TYPE: type = GlyphRasterKey,
    /// The layer type that the atlas defines. This can be any type,
    /// including `void`, and is generally only used for atlas targets
    /// that have 'layers', such as a 2D texture array.
    LAYER_TYPE: type = u8,
    /// An additional userdata type that is attached to each glyph
    GLYPH_USERDATA: type = void,
};

pub fn GlyphLocation(comptime TYPE_DEF: GlyphAtlasAdapterTypeDef) type {
    return struct {
        const Self = @This();

        /// The rect position within the atlas (within the layer, if any)
        /// where the glyph exists
        rect: Rect2(TYPE_DEF.ATLAS_SIZE_TYPE),
        /// If `true`, the rect should be considered rotated 90 degrees clockwise.
        /// This may be used by some atlases for more efficient packing at the cost
        /// of a tiny amount of extra processing to pack/unpack data
        rect_is_rotated: bool,
        /// The layer where the glyph rect is relative to. Usually,
        /// this would correspond to the layer of the 2D texture where the rect
        /// exists, or has no meaning (or is void) if the atlas references
        /// a location with no layers.
        layer: TYPE_DEF.LAYER_TYPE,
        /// The offset from the top-left (min) position
        /// of the glyph rect to the pen position (font glyph origin)
        /// for the glyph. Negating this offset yeilds the offset from the
        /// pen position to the rect top left (min) position
        min_pos_to_pen_pos: Vec2(TYPE_DEF.OFFSET_SIZE_TYPE),
        /// Additional userdata attached to the glyph
        userdata: TYPE_DEF.GLYPH_USERDATA,

        pub inline fn get_offset_pen_pos_to_rect_pos(self: Self) Vec2(TYPE_DEF.OFFSET_SIZE_TYPE) {
            return self.min_pos_to_pen_pos.negate();
        }
        pub inline fn get_offset_rect_pos_to_pen_pos(self: Self) Vec2(TYPE_DEF.OFFSET_SIZE_TYPE) {
            return self.min_pos_to_pen_pos;
        }
    };
}

pub fn GlyphAtlasInterface(comptime DEF: GlyphAtlasAdapterTypeDef) type {
    return struct {
        const Self = @This();

        object: ?*anyopaque = null,
        vtable: *const VTable = undefined,

        pub const AllocSource = DEF.ATLAS_ALLOC_SOURCE;
        pub const Alloc = AllocatorModule.AllocatorAdapter(AllocSource);
        pub const PassedAlloc = Alloc.PassedAlloc;
        pub const Rect = Rect2(DEF.ATLAS_SIZE_TYPE);
        pub const RasterRect = Rect2(DEF.RASTER_SIZE_TYPE);
        pub const AABB = AABB2(DEF.ATLAS_SIZE_TYPE);
        pub const GlyphLoc = GlyphLocation(DEF);
        pub const Userdata = DEF.GLYPH_USERDATA;
        pub const GlyphKeyFast = DEF.GLYPH_KEY_FAST_TYPE;

        pub const VTable = struct {
            /// A method that pre-computes a 'fast' version of the GlyphRasterKey for faster lookups, if any.
            fast_glyph_key_id: *const fn (object: ?*anyopaque, glyph_key: GlyphRasterKey) GlyphKeyFast,
            /// Sets the userdata value on the glyph. Returns an error if the glyph didn't exist in the atlas, or some other error occured.
            set_userdata: *const fn (object: ?*anyopaque, glyph_key: GlyphRasterKey, userdata: Userdata) anyerror!void,
            /// Sets the userdata value on the glyph. Returns an error if the glyph didn't exist in the atlas, or some other error occured.
            ///
            /// This is intended to be faster for repeated lookups if the GlyphRasterKey is pre-computed into a 'fast' GlyphKeyFast,
            /// or at the very least about the same speed if no fast version is available.
            set_userdata_fast: *const fn (object: ?*anyopaque, glyph_key_fast: GlyphKeyFast, userdata: Userdata) anyerror!void,
            /// Return the glyph location for a given glyph raster key, if it already exists in the atlas.
            /// It is intended that this method is queried first before doing any rasteriaization sizing/caluculation
            ///
            /// Glyph locations are always oriented with the 'min_position' of the rect as the top-left corner, with y values increasing
            /// in the downward direction.
            get_existing_glyph_location: *const fn (object: ?*anyopaque, glyph_key: GlyphRasterKey) ?GlyphLoc,
            /// Return the glyph location for a given glyph raster key, if it already exists in the atlas.
            /// It is intended that this method is queried first before doing any rasteriaization sizing/caluculation
            ///
            /// Glyph locations are always oriented with the 'min_position' of the rect as the top-left corner, with y values increasing
            /// in the downward direction.
            ///
            /// This is intended to be faster for repeated lookups if the GlyphRasterKey is pre-computed into a 'fast' GlyphKeyFast,
            /// or at the very least about the same speed if no fast version is available.
            get_existing_glyph_location_fast: *const fn (object: ?*anyopaque, glyph_key_fast: GlyphKeyFast) ?GlyphLoc,
            /// Return the location of a new atlas location for a given glyph raster key and the raster size that results from the
            /// rasterization process of the key. Strictly speaking, the implementation MAY choose to check whether the glyph key already exists
            /// in the atlas and return that location, but it is intended that `get_existing_glyph_location` is queried first and that result is used
            /// if it exists, and as such it is generally more efficient for an implementation to assume that if this method is called,
            /// the glyph raster key DOES NOT exist in the atlas.
            ///
            /// Glyph locations are always oriented with the 'min_position' of the rect as the top-left corner, with y values increasing
            /// in the downward direction.
            ///
            /// If this returns an error, it means space for the glyph could not be found in the atlas, and/or the atlas does not
            /// have the ability to expand itself to fit the glyph, or some other error occured.
            add_new_glyph: *const fn (object: ?*anyopaque, glyph_key: GlyphRasterKey, raster_size_rect: RasterRect, raster_rect_y_dir: YDirection, userdata: Userdata, passed_alloc: PassedAlloc) anyerror!GlyphLoc,
            /// Return the location of a new atlas location for a given glyph raster key and the raster size that results from the
            /// rasterization process of the key. Strictly speaking, the implementation MAY choose to check whether the glyph key already exists
            /// in the atlas and return that location, but it is intended that `get_existing_glyph_location` is queried first and that result is used
            /// if it exists, and as such it is generally more efficient for an implementation to assume that if this method is called,
            /// the glyph raster key DOES NOT exist in the atlas.
            ///
            /// Glyph locations are always oriented with the 'min_position' of the rect as the top-left corner, with y values increasing
            /// in the downward direction.
            ///
            /// If this returns an error, it means space for the glyph could not be found in the atlas, and/or the atlas does not
            /// have the ability to expand itself to fit the glyph, or some other error occured.
            ///
            /// This is intended to be faster for repeated lookups if the GlyphRasterKey is pre-computed into a 'fast' GlyphKeyFast,
            /// or at the very least about the same speed if no fast version is available.
            add_new_glyph_fast: *const fn (object: ?*anyopaque, glyph_key_fast: GlyphKeyFast, raster_size_rect: RasterRect, raster_rect_y_dir: YDirection, userdata: Userdata, passed_alloc: PassedAlloc) anyerror!GlyphLoc,
            /// Deletes the given glyph from the atlas, returning an error if the glyph as not in the atlas, or some other error occured
            delete_glyph: *const fn (object: ?*anyopaque, glyph_key: GlyphRasterKey, passed_alloc: PassedAlloc) anyerror!void,
            /// Deletes the given glyph from the atlas, returning an error if the glyph as not in the atlas, or some other error occured
            ///
            /// This is intended to be faster for repeated lookups if the GlyphRasterKey is pre-computed into a 'fast' GlyphKeyFast,
            /// or at the very least about the same speed if no fast version is available.
            delete_glyph_fast: *const fn (object: ?*anyopaque, glyph_key_fast: GlyphKeyFast, passed_alloc: PassedAlloc) anyerror!void,
            /// Returns the 'origin' location of the atlas, which also describes the x and y directions
            atlas_origin: *const fn (object: ?*anyopaque) XYOrigin,
        };

        /// A method that pre-computes a 'fast' version of the GlyphRasterKey for faster lookups, if any.
        pub inline fn fast_glyph_key_id(self: Self, glyph_key: GlyphRasterKey) GlyphKeyFast {
            return self.vtable.fast_glyph_key_id(self.object, glyph_key);
        }

        /// Sets the userdata value on the glyph. Returns an error if the glyph didn't exist in the atlas, or some other error occured.
        pub inline fn set_userdata(self: Self, glyph_key: GlyphRasterKey, userdata: Userdata) anyerror!void {
            return self.vtable.set_userdata(self.object, glyph_key, userdata);
        }
        /// Sets the userdata value on the glyph. Returns an error if the glyph didn't exist in the atlas, or some other error occured.
        ///
        /// This is intended to be faster for repeated lookups if the GlyphRasterKey is pre-computed into a 'fast' GlyphKeyFast,
        /// or at the very least about the same speed if no fast version is available.
        pub inline fn set_userdata_fast(self: Self, glyph_key_fast: GlyphKeyFast, userdata: Userdata) anyerror!void {
            return self.vtable.set_userdata_fast(self.object, glyph_key_fast, userdata);
        }
        /// Return the glyph location for a given glyph raster key, if it already exists in the atlas.
        /// It is intended that this method is queried first before doing any rasteriaization sizing/caluculation
        ///
        /// Glyph locations are always oriented with the 'min_position' of the rect as the top-left corner, with y values increasing
        /// in the downward direction.
        pub inline fn get_existing_glyph_location(self: Self, glyph_key: GlyphRasterKey) ?GlyphLoc {
            return self.vtable.get_existing_glyph_location(self.object, glyph_key);
        }
        /// Return the glyph location for a given glyph raster key, if it already exists in the atlas.
        /// It is intended that this method is queried first before doing any rasteriaization sizing/caluculation
        ///
        /// Glyph locations are always oriented with the 'min_position' of the rect as the top-left corner, with y values increasing
        /// in the downward direction.
        ///
        /// This is intended to be faster for repeated lookups if the GlyphRasterKey is pre-computed into a 'fast' GlyphKeyFast,
        /// or at the very least about the same speed if no fast version is available.
        pub inline fn get_existing_glyph_location_fast(self: Self, glyph_key_fast: GlyphKeyFast) ?GlyphLoc {
            return self.vtable.get_existing_glyph_location_fast(self.object, glyph_key_fast);
        }
        /// Return the location of a new atlas location for a given glyph raster key and the raster size that results from the
        /// rasterization process of the key. Strictly speaking, the implementation MAY choose to check whether the glyph key already exists
        /// in the atlas and return that location, but it is intended that `get_existing_glyph_location` is queried first and that result is used
        /// if it exists, and as such it is generally more efficient for an implementation to assume that if this method is called,
        /// the glyph raster key DOES NOT exist in the atlas.
        ///
        /// Glyph locations are always oriented with the 'min_position' of the rect as the top-left corner, with y values increasing
        /// in the downward direction.
        ///
        /// If this returns an error, it means space for the glyph could not be found in the atlas, and/or the atlas does not
        /// have the ability to expand itself to fit the glyph, or some other error occured.
        pub inline fn add_new_glyph(self: Self, glyph_key: GlyphRasterKey, raster_size_rect: RasterRect, raster_rect_y_dir: YDirection, userdata: Userdata, passed_alloc: PassedAlloc) anyerror!GlyphLoc {
            return self.vtable.add_new_glyph(self.object, glyph_key, raster_size_rect, raster_rect_y_dir, userdata, passed_alloc);
        }
        /// Return the location of a new atlas location for a given glyph raster key and the raster size that results from the
        /// rasterization process of the key. Strictly speaking, the implementation MAY choose to check whether the glyph key already exists
        /// in the atlas and return that location, but it is intended that `get_existing_glyph_location` is queried first and that result is used
        /// if it exists, and as such it is generally more efficient for an implementation to assume that if this method is called,
        /// the glyph raster key DOES NOT exist in the atlas.
        ///
        /// Glyph locations are always oriented with the 'min_position' of the rect as the top-left corner, with y values increasing
        /// in the downward direction.
        ///
        /// If this returns an error, it means space for the glyph could not be found in the atlas, and/or the atlas does not
        /// have the ability to expand itself to fit the glyph, or some other error occured.
        ///
        /// This is intended to be faster for repeated lookups if the GlyphRasterKey is pre-computed into a 'fast' GlyphKeyFast,
        /// or at the very least about the same speed if no fast version is available.
        pub inline fn add_new_glyph_fast(self: Self, glyph_key_fast: GlyphKeyFast, raster_size_rect: RasterRect, raster_rect_y_dir: YDirection, userdata: Userdata, passed_alloc: PassedAlloc) anyerror!GlyphLoc {
            return self.vtable.add_new_glyph_fast(self.object, glyph_key_fast, raster_size_rect, raster_rect_y_dir, userdata, passed_alloc);
        }
        /// Deletes the given glyph from the atlas, returning an error if the glyph as not in the atlas, or some other error occured
        pub inline fn delete_glyph(self: Self, glyph_key: GlyphRasterKey, passed_alloc: PassedAlloc) anyerror!void {
            return self.vtable.delete_glyph(self.object, glyph_key, passed_alloc);
        }
        /// Deletes the given glyph from the atlas, returning an error if the glyph as not in the atlas, or some other error occured
        ///
        /// This is intended to be faster for repeated lookups if the GlyphRasterKey is pre-computed into a 'fast' GlyphKeyFast,
        /// or at the very least about the same speed if no fast version is available.
        pub inline fn delete_glyph_fast(self: Self, glyph_key_fast: GlyphKeyFast, passed_alloc: PassedAlloc) anyerror!void {
            return self.vtable.delete_glyph_fast(self.object, glyph_key_fast, passed_alloc);
        }
        /// Returns the 'origin' location of the atlas, which also describes the x and y directions
        pub inline fn atlas_origin(self: Self) XYOrigin {
            return self.vtable.atlas_origin(self.object);
        }
    };
}

pub const GlyphAtlasSourceKind = enum {
    PASSED_INTERFACE,
    CACHED_INTERFACE,
    COMPTIME_INTERFACE_PTR,
    PASSED_COMPLIANT_INSTANCE_PTR,
    CACHED_COMPLIANT_INSTANCE_PTR,
    COMPTIME_COMPLIANT_INSTANCE_PTR,
};

pub fn GlyphAtlasSource(comptime TYPE_DEF: GlyphAtlasAdapterTypeDef) type {
    return union(GlyphAtlasSourceKind) {
        const Self = @This();

        PASSED_INTERFACE: void,
        CACHED_INTERFACE: void,
        COMPTIME_INTERFACE_PTR: *const GlyphAtlasInterface(TYPE_DEF),
        PASSED_COMPLIANT_INSTANCE_PTR: type,
        CACHED_COMPLIANT_INSTANCE_PTR: type,
        COMPTIME_COMPLIANT_INSTANCE_PTR: ComptimeTypePointer,

        pub fn passed_interface() Self {
            return Self{ .PASSED_INTERFACE = {} };
        }
        pub fn cached_interface() Self {
            return Self{ .CACHED_INTERFACE = {} };
        }
        pub fn comptime_interface_ptr(ptr: *const GlyphAtlasInterface(TYPE_DEF)) Self {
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
                .COMPTIME_INTERFACE_PTR => *const GlyphAtlasInterface(TYPE_DEF),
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
                .CACHED_INTERFACE => GlyphAtlasInterface(TYPE_DEF),
                .COMPTIME_INTERFACE_PTR => void,
                .PASSED_COMPLIANT_INSTANCE_PTR => void,
                .CACHED_COMPLIANT_INSTANCE_PTR => |T| *T,
                .COMPTIME_COMPLIANT_INSTANCE_PTR => void,
            };
        }
        pub fn FIELD_TYPE_INIT(comptime self: Self) self.FIELD_TYPE() {
            return switch (comptime self) {
                .PASSED_INTERFACE => {},
                .CACHED_INTERFACE => GlyphAtlasInterface(TYPE_DEF){},
                .COMPTIME_INTERFACE_PTR => {},
                .PASSED_COMPLIANT_INSTANCE_PTR => {},
                .CACHED_COMPLIANT_INSTANCE_PTR => undefined,
                .COMPTIME_COMPLIANT_INSTANCE_PTR => {},
            };
        }
        pub fn PASSED_TYPE(comptime self: Self) type {
            return switch (comptime self) {
                .PASSED_INTERFACE => GlyphAtlasInterface(TYPE_DEF),
                .CACHED_INTERFACE => void,
                .COMPTIME_INTERFACE_PTR => void,
                .PASSED_COMPLIANT_INSTANCE_PTR => |T| *T,
                .CACHED_COMPLIANT_INSTANCE_PTR => void,
                .COMPTIME_COMPLIANT_INSTANCE_PTR => void,
            };
        }
        pub fn PASSED_NIL(comptime self: Self) self.PASSED_TYPE() {
            return switch (comptime self) {
                .PASSED_INTERFACE => GlyphAtlasInterface(TYPE_DEF){},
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
        pub fn ct_assert_type_is_compliant_type(comptime T: type) void {
            const GlyphKeyFast = TYPE_DEF.GLYPH_KEY_FAST_TYPE;
            const Userdata = TYPE_DEF.GLYPH_USERDATA;
            const AllocSource = TYPE_DEF.ATLAS_ALLOC_SOURCE;
            const Alloc = AllocatorModule.AllocatorAdapter(AllocSource);
            const PassedAlloc = Alloc.PassedAlloc;
            ct_assert_with_reason(Types.type_has_decl_with_type(T, "fast_glyph_key_id", fn (self: *const T, glyph_key: GlyphRasterKey) GlyphKeyFast), @src(), "type `{s}` is missing the `pub fn fast_glyph_key_id(self: *const {s}, glyph_key: GlyphRasterKey) {s}` function", .{ @typeName(T), @typeName(T), @typeName(GlyphKeyFast) });
            ct_assert_with_reason(Types.type_has_decl_with_type(T, "set_userdata", fn (self: *T, glyph_key: GlyphRasterKey, userdata: Userdata) anyerror!void), @src(), "type `{s}` is missing the `pub fn set_userdata(self: *{s}, glyph_key: GlyphRasterKey, userdata: {s}) anyerror!void` function", .{ @typeName(T), @typeName(T), @typeName(Userdata) });
            ct_assert_with_reason(Types.type_has_decl_with_type(T, "set_userdata_fast", fn (self: *T, glyph_key_fast: GlyphKeyFast, userdata: Userdata) anyerror!void), @src(), "type `{s}` is missing the `pub fn set_userdata_fast(self: *{s}, glyph_key_fast: {s}, userdata: {s}) anyerror!void` function", .{ @typeName(T), @typeName(T), @typeName(GlyphKeyFast), @typeName(Userdata) });
            ct_assert_with_reason(Types.type_has_decl_with_type(T, "get_existing_glyph_location", fn (self: *T, glyph_key: GlyphRasterKey) ?GlyphLocation(TYPE_DEF)), @src(), "type `{s}` is missing the `pub fn get_existing_glyph_location(self: *{s}, glyph_key: GlyphRasterKey) ?GlyphLocation(GlyphAtlasAdapterTypeDef{})` function", .{ @typeName(T), @typeName(T) });
            ct_assert_with_reason(Types.type_has_decl_with_type(T, "get_existing_glyph_location_fast", fn (self: *T, glyph_key_fast: GlyphKeyFast) ?GlyphLocation(TYPE_DEF)), @src(), "type `{s}` is missing the `pub fn get_existing_glyph_location_fast(self: *{s}, glyph_key_fast: {s}) ?GlyphLocation(GlyphAtlasAdapterTypeDef{})` function", .{ @typeName(T), @typeName(T), @typeName(GlyphKeyFast) });
            ct_assert_with_reason(Types.type_has_decl_with_type(T, "add_new_glyph", fn (self: *T, glyph_key: GlyphRasterKey, raster_size_rect: Rect2(TYPE_DEF.RASTER_SIZE_TYPE), raster_rect_y_dir: YDirection, userdata: TYPE_DEF.GLYPH_USERDATA, alloc: PassedAlloc) anyerror!GlyphLocation(TYPE_DEF)), @src(), "type `{s}` is missing the `pub fn add_new_glyph(self: *const {s}, glyph_key: GlyphRasterKey, raster_size_rect: Rect2({s}), raster_rect_y_dir: YDirection, userdata: {s}, alloc: PassedAlloc) anyerror!GlyphLocation(GlyphAtlasAdapterTypeDef{})` function", .{ @typeName(T), @typeName(T), @typeName(TYPE_DEF.RASTER_SIZE_TYPE), @typeName(TYPE_DEF.GLYPH_USERDATA) });
            ct_assert_with_reason(Types.type_has_decl_with_type(T, "add_new_glyph_fast", fn (self: *T, glyph_key_fast: GlyphKeyFast, raster_size_rect: Rect2(TYPE_DEF.RASTER_SIZE_TYPE), raster_rect_y_dir: YDirection, userdata: TYPE_DEF.GLYPH_USERDATA, alloc: PassedAlloc) anyerror!GlyphLocation(TYPE_DEF)), @src(), "type `{s}` is missing the `pub fn add_new_glyph_fast(self: *const {s}, glyph_key_fast: {s}, raster_size_rect: Rect2({s}), raster_rect_y_dir: YDirection, userdata: {s}, alloc: PassedAlloc) anyerror!GlyphLocation(GlyphAtlasAdapterTypeDef{})` function", .{ @typeName(T), @typeName(T), @typeName(GlyphKeyFast), @typeName(TYPE_DEF.RASTER_SIZE_TYPE), @typeName(TYPE_DEF.GLYPH_USERDATA) });
            ct_assert_with_reason(Types.type_has_decl_with_type(T, "delete_glyph", fn (self: *T, glyph_key: GlyphRasterKey, alloc: PassedAlloc) anyerror!void), @src(), "type `{s}` is missing the `pub fn delete_glyph(self: *{s}, glyph_key: GlyphRasterKey, alloc: PassedAlloc) anyerror!void` function", .{ @typeName(T), @typeName(T) });
            ct_assert_with_reason(Types.type_has_decl_with_type(T, "delete_glyph_fast", fn (self: *T, glyph_key_fast: GlyphKeyFast, alloc: PassedAlloc) anyerror!void), @src(), "type `{s}` is missing the `pub fn delete_glyph_fast(self: *{s}, glyph_key_fast: {s}, alloc: PassedAlloc) anyerror!void` function", .{ @typeName(T), @typeName(T), @typeName(GlyphKeyFast) });
            ct_assert_with_reason(Types.type_has_decl_with_type(T, "atlas_origin", fn (self: *const T) XYOrigin), @src(), "type `{s}` is missing the `pub fn atlas_origin(self: *const {s}) XYOrigin` function", .{ @typeName(T), @typeName(T) });
        }
    };
}

pub fn GlyphAtlasAdapter(comptime TYPE_DEF: GlyphAtlasAdapterTypeDef, comptime ATLAS_SOURCE: GlyphAtlasSource(TYPE_DEF)) type {
    switch (comptime ATLAS_SOURCE) {
        .PASSED_COMPLIANT_INSTANCE_PTR, .CACHED_COMPLIANT_INSTANCE_PTR => |T| {
            GlyphAtlasSource(TYPE_DEF).ct_assert_type_is_compliant_type(T);
        },
        .COMPTIME_COMPLIANT_INSTANCE_PTR => |INFO| {
            GlyphAtlasSource(TYPE_DEF).ct_assert_type_is_compliant_type(INFO.T);
        },
        else => {},
    }
    return struct {
        const Self = @This();

        const STATIC: ATLAS_SOURCE.CONST_TYPE() = ATLAS_SOURCE.CONST_TYPE_INIT();
        cache: ATLAS_SOURCE.FIELD_TYPE() = ATLAS_SOURCE.FIELD_TYPE_INIT(),

        pub const PassedType = ATLAS_SOURCE.PASSED_TYPE();
        pub const CachedType = ATLAS_SOURCE.FIELD_TYPE();
        pub const StaticType = ATLAS_SOURCE.CONST_TYPE();

        pub const Rect = Rect2(TYPE_DEF.ATLAS_SIZE_TYPE);
        pub const RasterRect = Rect2(TYPE_DEF.RASTER_SIZE_TYPE);
        pub const AABB = AABB2(TYPE_DEF.ATLAS_SIZE_TYPE);
        pub const GlyphLoc = GlyphLocation(TYPE_DEF);
        pub const Userdata = TYPE_DEF.GLYPH_USERDATA;
        pub const GlyphKeyFast = TYPE_DEF.GLYPH_KEY_FAST_TYPE;
        pub const AllocSource = TYPE_DEF.ATLAS_ALLOC_SOURCE;
        pub const Alloc = AllocatorModule.AllocatorAdapter(AllocSource);
        pub const PassedAlloc = Alloc.PassedAlloc;

        pub fn glyph_atlas_adapter(cache: CachedType) Self {
            return Self{ .cache = cache };
        }

        /// A method that pre-computes a 'fast' version of the GlyphRasterKey for faster lookups, if any.
        pub inline fn fast_glyph_key_id(self: Self, glyph_key: GlyphRasterKey, passed_glyph_atlas: PassedType) GlyphKeyFast {
            if (comptime ATLAS_SOURCE.USE_PASSED()) {
                return passed_glyph_atlas.fast_glyph_key_id(glyph_key);
            } else if (comptime ATLAS_SOURCE.USE_FIELD()) {
                return self.cache.fast_glyph_key_id(glyph_key);
            } else {
                return STATIC.fast_glyph_key_id(glyph_key);
            }
        }

        /// Sets the userdata value on the glyph. Returns an error if the glyph didn't exist in the atlas, or some other error occured.
        pub inline fn set_userdata(self: Self, glyph_key: GlyphRasterKey, userdata: Userdata, passed_glyph_atlas: PassedType) anyerror!void {
            if (comptime ATLAS_SOURCE.USE_PASSED()) {
                return passed_glyph_atlas.set_userdata(glyph_key, userdata);
            } else if (comptime ATLAS_SOURCE.USE_FIELD()) {
                return self.cache.set_userdata(glyph_key, userdata);
            } else {
                return STATIC.set_userdata(glyph_key, userdata);
            }
        }

        /// Sets the userdata value on the glyph. Returns an error if the glyph didn't exist in the atlas, or some other error occured.
        ///
        /// This is intended to be faster for repeated lookups if the GlyphRasterKey is pre-computed into a 'fast' GlyphKeyFast,
        /// or at the very least about the same speed if no fast version is available.
        pub inline fn set_userdata_fast(self: Self, glyph_key_fast: GlyphKeyFast, userdata: Userdata, passed_glyph_atlas: PassedType) anyerror!void {
            if (comptime ATLAS_SOURCE.USE_PASSED()) {
                return passed_glyph_atlas.set_userdata_fast(glyph_key_fast, userdata);
            } else if (comptime ATLAS_SOURCE.USE_FIELD()) {
                return self.cache.set_userdata_fast(glyph_key_fast, userdata);
            } else {
                return STATIC.set_userdata_fast(glyph_key_fast, userdata);
            }
        }

        /// Return the glyph location for a given glyph raster key, if it already exists in the atlas.
        /// It is intended that this method is queried first before doing any rasteriaization sizing/caluculation
        ///
        /// Glyph locations are always oriented with the 'min_position' of the rect as the top-left corner, with y values increasing
        /// in the downward direction.
        pub inline fn get_existing_glyph_location(self: Self, glyph_key: GlyphRasterKey, passed_glyph_atlas: PassedType) ?GlyphLoc {
            if (comptime ATLAS_SOURCE.USE_PASSED()) {
                return passed_glyph_atlas.get_existing_glyph_location(glyph_key);
            } else if (comptime ATLAS_SOURCE.USE_FIELD()) {
                return self.cache.get_existing_glyph_location(glyph_key);
            } else {
                return STATIC.get_existing_glyph_location(glyph_key);
            }
        }

        /// Return the glyph location for a given glyph raster key, if it already exists in the atlas.
        /// It is intended that this method is queried first before doing any rasteriaization sizing/caluculation
        ///
        /// Glyph locations are always oriented with the 'min_position' of the rect as the top-left corner, with y values increasing
        /// in the downward direction.
        ///
        /// This is intended to be faster for repeated lookups if the GlyphRasterKey is pre-computed into a 'fast' GlyphKeyFast,
        /// or at the very least about the same speed if no fast version is available.
        pub inline fn get_existing_glyph_location_fast(self: Self, glyph_key_fast: GlyphKeyFast, passed_glyph_atlas: PassedType) ?GlyphLoc {
            if (comptime ATLAS_SOURCE.USE_PASSED()) {
                return passed_glyph_atlas.get_existing_glyph_location_fast(glyph_key_fast);
            } else if (comptime ATLAS_SOURCE.USE_FIELD()) {
                return self.cache.get_existing_glyph_location_fast(glyph_key_fast);
            } else {
                return STATIC.get_existing_glyph_location_fast(glyph_key_fast);
            }
        }

        /// Return the location of a new atlas location for a given glyph raster key and the raster size that results from the
        /// rasterization process of the key. Strictly speaking, the implementation MAY choose to check whether the glyph key already exists
        /// in the atlas and return that location, but it is intended that `get_existing_glyph_location` is queried first and that result is used
        /// if it exists, and as such it is generally more efficient for an implementation to assume that if this method is called,
        /// the glyph raster key DOES NOT exist in the atlas.
        ///
        /// Glyph locations are always oriented with the 'min_position' of the rect as the top-left corner, with y values increasing
        /// in the downward direction.
        ///
        /// If this returns an error, it means space for the glyph could not be found in the atlas, and/or the atlas does not
        /// have the ability to expand itself to fit the glyph, or some other error occured.
        pub inline fn add_new_glyph(self: Self, glyph_key: GlyphRasterKey, raster_size_rect: RasterRect, raster_rect_y_dir: YDirection, userdata: Userdata, passed_glyph_atlas: PassedType, alloc: PassedAlloc) anyerror!GlyphLoc {
            if (comptime ATLAS_SOURCE.USE_PASSED()) {
                return passed_glyph_atlas.add_new_glyph(glyph_key, raster_size_rect, raster_rect_y_dir, userdata, alloc);
            } else if (comptime ATLAS_SOURCE.USE_FIELD()) {
                return self.cache.add_new_glyph(glyph_key, raster_size_rect, raster_rect_y_dir, userdata, alloc);
            } else {
                return STATIC.add_new_glyph(glyph_key, raster_size_rect, raster_rect_y_dir, userdata, alloc);
            }
        }

        /// Return the location of a new atlas location for a given glyph raster key and the raster size that results from the
        /// rasterization process of the key. Strictly speaking, the implementation MAY choose to check whether the glyph key already exists
        /// in the atlas and return that location, but it is intended that `get_existing_glyph_location` is queried first and that result is used
        /// if it exists, and as such it is generally more efficient for an implementation to assume that if this method is called,
        /// the glyph raster key DOES NOT exist in the atlas.
        ///
        /// Glyph locations are always oriented with the 'min_position' of the rect as the top-left corner, with y values increasing
        /// in the downward direction.
        ///
        /// If this returns an error, it means space for the glyph could not be found in the atlas, and/or the atlas does not
        /// have the ability to expand itself to fit the glyph, or some other error occured.
        ///
        /// This is intended to be faster for repeated lookups if the GlyphRasterKey is pre-computed into a 'fast' GlyphKeyFast,
        /// or at the very least about the same speed if no fast version is available.
        pub inline fn add_new_glyph_fast(self: Self, glyph_key_fast: GlyphKeyFast, raster_size_rect: RasterRect, raster_rect_y_dir: YDirection, userdata: Userdata, passed_glyph_atlas: PassedType, alloc: PassedAlloc) anyerror!GlyphLoc {
            if (comptime ATLAS_SOURCE.USE_PASSED()) {
                return passed_glyph_atlas.add_new_glyph_fast(glyph_key_fast, raster_size_rect, raster_rect_y_dir, userdata, alloc);
            } else if (comptime ATLAS_SOURCE.USE_FIELD()) {
                return self.cache.add_new_glyph_fast(glyph_key_fast, raster_size_rect, raster_rect_y_dir, userdata, alloc);
            } else {
                return STATIC.add_new_glyph_fast(glyph_key_fast, raster_size_rect, raster_rect_y_dir, userdata, alloc);
            }
        }

        /// Deletes the given glyph from the atlas, returning an error if the glyph as not in the atlas, or some other error occured
        pub inline fn delete_glyph(self: Self, glyph_key: GlyphRasterKey, passed_glyph_atlas: PassedType, alloc: PassedAlloc) anyerror!void {
            if (comptime ATLAS_SOURCE.USE_PASSED()) {
                return passed_glyph_atlas.delete_glyph(glyph_key, alloc);
            } else if (comptime ATLAS_SOURCE.USE_FIELD()) {
                return self.cache.delete_glyph(glyph_key, alloc);
            } else {
                return STATIC.delete_glyph(glyph_key, alloc);
            }
        }

        /// Deletes the given glyph from the atlas, returning an error if the glyph as not in the atlas, or some other error occured
        ///
        /// This is intended to be faster for repeated lookups if the GlyphRasterKey is pre-computed into a 'fast' GlyphKeyFast,
        /// or at the very least about the same speed if no fast version is available.
        pub inline fn delete_glyph_fast(self: Self, glyph_key_fast: GlyphKeyFast, passed_glyph_atlas: PassedType, alloc: PassedAlloc) anyerror!void {
            if (comptime ATLAS_SOURCE.USE_PASSED()) {
                return passed_glyph_atlas.delete_glyph_fast(glyph_key_fast, alloc);
            } else if (comptime ATLAS_SOURCE.USE_FIELD()) {
                return self.cache.delete_glyph_fast(glyph_key_fast, alloc);
            } else {
                return STATIC.delete_glyph_fast(glyph_key_fast, alloc);
            }
        }

        /// Returns the 'origin' location of the atlas, which also describes the x and y directions
        pub inline fn atlas_origin(self: Self, passed_glyph_atlas: PassedType) XYOrigin {
            if (comptime ATLAS_SOURCE.USE_PASSED()) {
                return passed_glyph_atlas.atlas_origin();
            } else if (comptime ATLAS_SOURCE.USE_FIELD()) {
                return self.cache.atlas_origin();
            } else {
                return STATIC.atlas_origin();
            }
        }
    };
}
