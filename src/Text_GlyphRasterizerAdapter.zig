// //! //TODO Documentation
// //! #### License: Zlib

// // zlib license
// //
// // Copyright (c) 2025-2026, Gabriel Lee Anderson <gla.ander@gmail.com>
// //
// // This software is provided 'as-is', without any express or implied
// // warranty. In no event will the authors be held liable for any damages
// // arising from the use of this software.
// //
// // Permission is granted to anyone to use this software for any purpose,
// // including commercial applications, and to alter it and redistribute it
// // freely, subject to the following restrictions:
// //
// // 1. The origin of this software must not be misrepresented; you must not
// //    claim that you wrote the original software. If you use this software
// //    in a product, an acknowledgment in the product documentation would be
// //    appreciated but is not required.
// // 2. Altered source versions must be plainly marked as such, and must not be
// //    misrepresented as being the original software.
// // 3. This notice may not be removed or altered from any source distribution.

// const std = @import("std");
// const build = @import("builtin");

// /// std imports
// const Allocator = std.mem.Allocator;
// const Io = std.Io;
// const math = std.math;
// const DEBUG = std.debug.print;

// /// Goolib imports
// const Root = @import("./_root.zig");
// const CONFIG = Root.CONFIG;
// const Cast = Root.Cast;
// const Types = Root.Types;
// const Math = Root.Math;
// const Assert = Root.Assert;
// const Utils = Root.Utils;
// const Common = Root.CommonTypes;
// const Test = Root.Testing;
// const AllocatorModule = Root.Allocator;
// const ListSlice = Root.ListSlice;
// const Rect2 = Root.Rect2.Rect2;
// const Vec2 = Root.Vec2.Vec2;
// const ComptimeTypePointer = Common.ComptimeTypePointer;
// const Fixed_16_16 = if (CONFIG.INCLUDE_FREETYPE) Root.Text.FreeType.IntFixed else i64;
// const Fixed_26_6 = if (CONFIG.INCLUDE_FREETYPE) Root.Text.FreeType.F26Dot6 else i64;

// const dummy_alloc = AllocatorModule.Dummy.allocator_panic_free_noop;
// const assert_with_reason = Assert.assert_with_reason;
// const assert_with_reason_debug_only = Assert.assert_with_reason_debug_only;
// const assert_unreachable = Assert.assert_unreachable;
// const assert_unreachable_err = Assert.assert_unreachable_err;
// const ct_assert_with_reason = Assert.ct_assert_with_reason;
// const ct_assert_with_reason_debug_only = Assert.ct_assert_with_reason_debug_only;
// const ct_assert_unreachable = Assert.ct_assert_unreachable;
// const ct_assert_unreachable_err = Assert.ct_assert_unreachable_err;
// const num_cast = Cast.num_cast;

// const DEBUG_VAL = Utils.DebugPrint.debug_val;

// pub const FirstByteCorner = enum {
//     TOP_LEFT,
//     BOT_LEFT,
// };

// pub const RasterDestYDirection = enum {
//     Y_INCREASES_UPWARD,
//     Y_INCREASES_DOWNWARD,
// };

// pub const RasterDest = struct {
//     first_byte_of_first_pixel: [*]u8,
//     pixel_width: u32,
//     pixel_height: u32,
//     row_stride_in_pixels: u32,
//     bytes_per_pixel: u32,
//     first_pixel_corner: FirstByteCorner,
//     y_direction_of_dest: RasterDestYDirection,

//     pub fn row_stride_in_bytes(self: RasterDest) u32 {
//         return self.row_stride_in_pixels * self.bytes_per_pixel;
//     }
//     pub fn signed_row_stride_in_bytes(self: RasterDest) i32 {
//         var istride: i32 = @intCast(self.row_stride_in_bytes());
//         switch (self.first_pixel_corner) {
//             .TOP_LEFT => switch (self.y_direction_of_dest) {
//                 .Y_INCREASES_DOWNWARD => {},
//                 .Y_INCREASES_UPWARD => {
//                     istride = -istride;
//                 },
//             },
//             .BOT_LEFT => switch (self.y_direction_of_dest) {
//                 .Y_INCREASES_DOWNWARD => {
//                     istride = -istride;
//                 },
//                 .Y_INCREASES_UPWARD => {},
//             },
//         }
//         return istride;
//     }
//     pub fn change_corner(self: RasterDest, new_corner: FirstByteCorner) RasterDest {
//         if (self.first_pixel_corner == new_corner) return self;
//         const byte_stride = self.row_stride_in_bytes();
//         const y_delta_bytes = (self.pixel_height - 1) * byte_stride;
//         var out = self;
//         switch (self.first_pixel_corner) {
//             .TOP_LEFT => switch (self.y_direction_of_dest) {
//                 .Y_INCREASES_DOWNWARD => {
//                     out.first_byte_of_first_pixel += y_delta_bytes;
//                 },
//                 .Y_INCREASES_UPWARD => {
//                     out.first_byte_of_first_pixel -= y_delta_bytes;
//                 },
//             },
//             .BOT_LEFT => switch (self.y_direction_of_dest) {
//                 .Y_INCREASES_DOWNWARD => {
//                     out.first_byte_of_first_pixel -= y_delta_bytes;
//                 },
//                 .Y_INCREASES_UPWARD => {
//                     out.first_byte_of_first_pixel += y_delta_bytes;
//                 },
//             },
//         }
//         return out;
//     }
// };

// pub const FontSourceKind = enum {
//     BYTES,
//     PATH,
// };

// pub const FontSource = union(FontSourceKind) {
//     BYTES: []const u8,
//     PATH: Utils.File.Path,

//     pub fn font_from_bytes(font_bytes: []const u8) FontSource {
//         return FontSource{ .BYTES = font_bytes };
//     }
//     pub fn font_from_path(path: Utils.File.Path) FontSource {
//         return FontSource{ .PATH = path };
//     }
// };

// pub const FRect = Rect2(f32);
// pub const IRect = Rect2(i32);
// pub const FVec = Vec2(f32);
// pub const IVec = Vec2(i32);
// pub const Vec_26_6 = Vec2(Fixed_26_6);
// pub const Vec_16_16 = Vec2(Fixed_16_16);

// pub const FontSize = union(enum) {
//     PIXELS_PER_EM_FLOAT: FVec,
//     PIXELS_PER_EM_FIXED_26_6: Vec_26_6,

//     pub fn pixels_per_em_float(vec: FVec) FontSize {
//         return FontSize{ .PIXELS_PER_EM_FLOAT = vec };
//     }
//     pub fn pixels_per_em_fixed_26_6(vec: Vec_26_6) FontSize {
//         return FontSize{ .PIXELS_PER_EM_FIXED_26_6 = vec };
//     }
// };

// pub const PixelOffset = union(enum) {
//     NONE: void,
//     PIXELS_FLOAT: FVec,
//     PIXELS_FIXED_26_6: Vec_26_6,

//     pub fn no_pixel_offset() PixelOffset {
//         return PixelOffset{ .NONE = {} };
//     }
//     pub fn pixel_offset_float(vec: FVec) PixelOffset {
//         return PixelOffset{ .PIXELS_FLOAT = vec };
//     }
//     pub fn pixel_offset_fixed_26_6(vec: Vec_26_6) PixelOffset {
//         return PixelOffset{ .PIXELS_FIXED_26_6 = vec };
//     }
// };

// pub const GlyphRasterCheckSizeOptions = struct {
//     /// The source of the font data. The implementation may choose to cache
//     /// a font once loaded, and compare it's cached font to this font source,
//     /// or it may reload the font for every glyph request
//     font: FontSource,
//     /// For font files/data that have multiple fonts per file,
//     /// this indicates which of the fonts to use.
//     font_index: u32 = 0,
//     /// The glyph index to render. This is not the same as the character code,
//     /// and the glyph index should be retrieved by some other external means
//     glyph: u32,
//     /// The realative size to render the glyph at. This defines the 'base size' for
//     /// the font, but each glyph may render at a different true size relative to this
//     /// base size
//     size: FontSize,
//     /// The sub-pixel offset to render the glyph at, if any
//     sub_pixel_offset: PixelOffset = .no_pixel_offset(),
//     /// The settings for fonts with variable axes. Fonts that have no variable axes, or backends that
//     /// do not support variable axes may choose to ignore these values.
//     var_axes: AxisVariations = AxisVariations.use_previous_font_axis_settings(),
//     /// The current relative application time (ticks since application start).
//     /// Implementations may choose to ignore this parameter, and applications that do not have
//     /// ticks may choose to supply the exact same value on every call, which the implementation
//     /// should handle gracefully as if no time has passed at all since the first call.
//     current_ticks: u64 = 0,
// };

// pub const GlyphRasterSizeKind = enum {
//     MISSING_GLYPH,
//     GLYPH_IS_NON_RENDERED,
//     RASTERIZER_ERROR,
//     GLYPH_RECT,
// };

// pub const GlyphSize = struct {
//     pixel_rect: IRect,

// };

// pub const GlyphRasterSizeResult = union(GlyphRasterSizeKind) {
//     MISSING_GLYPH: void,
//     GLYPH_IS_NON_RENDERED: void,
//     RASTERIZER_ERROR: void,
//     GLYPH_RECT: IRect,

//     pub fn missing_glyph() GlyphRasterSizeResult {
//         return GlyphRasterSizeResult{ .MISSING_GLYPH = {} };
//     }
//     pub fn glyph_is_non_rendered() GlyphRasterSizeResult {
//         return GlyphRasterSizeResult{ .GLYPH_IS_NON_RENDERED = {} };
//     }
//     pub fn rasterizer_error() GlyphRasterSizeResult {
//         return GlyphRasterSizeResult{ .RASTERIZER_ERROR = {} };
//     }
//     pub fn glyph_bounding_rect(rect: IRect) GlyphRasterSizeResult {
//         return GlyphRasterSizeResult{ .GLYPH_RECT = rect };
//     }
// };

// pub const Result = enum {
//     OK,
//     ERROR,
// };

// pub const GlyphRasterOptions = struct {
//     /// The source of the font data. The implementation may choose to cache
//     /// a font once loaded, and compare it's cached font to this font source,
//     /// or it may reload the font for every glyph request
//     font: FontSource,
//     /// For font files/data that have multiple fonts per file,
//     /// this indicates which of the fonts to use.
//     font_index: u32 = 0,
//     /// The glyph index to render. This is not the same as the character code,
//     /// and the glyph index should be retrieved by some other external means
//     glyph: u32,
//     /// The realative size to render the glyph at. This defines the 'base size' for
//     /// the font, but each glyph may render at a different true size relative to this
//     /// base size
//     size: FontSize,
//     /// The sub-pixel offset to render the glyph at, if any
//     sub_pixel_offset: PixelOffset = .no_pixel_offset(),
//     /// The settings for fonts with variable axes. Fonts that have no variable axes, or backends that
//     /// do not support variable axes may choose to ignore these values.
//     var_axes: AxisVariations = AxisVariations.reset_font_variable_axes_to_default(),
//     /// The destination bytes to rasterize to.
//     raster_dest: RasterDest,
//     /// The current relative application time (ticks since application start).
//     /// Implementations may choose to ignore this parameter, and applications that do not have
//     /// ticks may choose to supply the exact same value on every call, which the implementation
//     /// should handle gracefully as if no time has passed at all since the first call.
//     current_ticks: u64 = 0,
// };

// pub const GlyphRasterizerComptimeSettings = struct {
//     /// The index type for rasterization destinations
//     RASTER_DEST_INDEX_TYPE: type,
//     /// The time 'tick' type for the rasterizer backend. This may be used for time-based
//     /// descisions, or it may be ignored. Applications may choose to send the same exact tick
//     /// value for the duration of the program, and the backend should handle it as if
//     /// no time has passed at all since the previous/first call.
//     TICK_TYPE: type,
//     /// The error type returned by the backend, if any. This error type provides additional info about errors,
//     /// but the interface/adapter contract already requires an indication whether an error of any kind occured
//     ERROR_TYPE: type,
// };

// /// An interface object for an arbitrary glyph rasterizer backend.
// ///
// /// The interface doesn't care about HOW the rasterization occurs (1-bit, 8-bit greyscale, sdf/msdf, color vectors, hinting, etc.),
// /// it only cares about:
// /// * How big will the glyph be after it is rasterized given the input options
// /// * Rasterize the glyph to a memory region with the input options
// /// * Maybe do something when application ticks change
// pub fn GlyphRasterInterface(comptime SETTINGS: GlyphRasterizerComptimeSettings) type {
//     ct_assert_with_reason(Types.type_is_int(SETTINGS.RASTER_DEST_INDEX_TYPE), @src(), "`RASTER_DEST_INDEX_TYPE` must be an integer type, got type `{s}``", .{@typeName(SETTINGS.RASTER_DEST_INDEX_TYPE)});
//     ct_assert_with_reason(Types.type_is_int(SETTINGS.TICK_TYPE), @src(), "`TICK_TYPE` must be an integer type, got type `{s}``", .{@typeName(SETTINGS.TICK_TYPE)});
//     return struct {
//         const Self = @This();

//         object: ?*anyopaque = null,
//         vtable: *const VTable = &VTABLE_UNIMPLEMENTED,

//         pub const Index = SETTINGS.RASTER_DEST_INDEX_TYPE;
//         pub const Tick = SETTINGS.TICK_TYPE;
//         pub const Error = SETTINGS.ERROR_TYPE;
//         pub const Dest = RasterDest(Index);

//         pub const IRect = Rect2(Index);
//         pub const IVec = Vec2(Index);

//         pub const VTable = struct {
//             /// Get the expected bounding box (`Rect2(Index)`) of the glyph after rasterization, or indicate if the glyph doesnt exist in the font or some other error occured
//             get_size_for_rasterized_glyph: *const fn (obj: ?*anyopaque, options: GlyphRasterCheckSizeOptions(Tick)) GlyphRasterSize(Index, Error),
//             /// Rasterize the glyph to the destination bytes, returning `.OK` if successful, or `.ERR` if an error occured, and any error value associated.
//             rasterize_glyph: *const fn (obj: ?*anyopaque, options: GlyphRasterOptions(Index, Tick)) Result(Error),
//             /// Indicate to the glyph rasterizer backend that the current application-relative time (ticks) has changed.
//             /// The glyph rasterizer may choose to do nothing with this data, but one use case may be to unload a font face that has not been used for
//             /// a relatively long period of time to free system memory.
//             ///
//             /// Returns `.OK` if successful, or `.ERR` if an error occured, and any error value associated.
//             tick_glyph_rasterizer: *const fn (obj: ?*anyopaque, current_ticks: Tick) Result(Error),
//         };
//         pub const VTABLE_UNIMPLEMENTED = VTable{
//             .get_size_for_rasterized_glyph = get_size_for_rasterized_glyph_unimplemented,
//             .rasterize_glyph = rasterize_glyph_unimplemented,
//             .tick_glyph_rasterizer = tick_glyph_rasterizer_unimplemented,
//         };

//         fn get_size_for_rasterized_glyph_unimplemented(_: ?*anyopaque, _: GlyphRasterCheckSizeOptions(Tick)) GlyphRasterSize(Index, Error) {
//             assert_unreachable(@src(), "no `get_size_for_rasterized_glyph` function supplied", .{});
//             return GlyphRasterSize(Index, Error).glyph_is_non_rendered();
//         }
//         fn rasterize_glyph_unimplemented(_: ?*anyopaque, _: GlyphRasterOptions(Index, Tick)) Result(Error) {
//             assert_unreachable(@src(), "no `rasterize_glyph` function supplied", .{});
//             return Result(Error).ok();
//         }
//         fn tick_glyph_rasterizer_unimplemented(_: ?*anyopaque, _: Tick) Result(Error) {
//             assert_unreachable(@src(), "no `tick_glyph_rasterizer` function supplied", .{});
//             return Result(Error).ok();
//         }

//         /// Get the expected bounding box (`Rect2(Index)`) of the glyph after rasterization, or indicate if the glyph doesnt exist in the font or some other error occured
//         pub fn get_size_for_rasterized_glyph(self: Self, options: GlyphRasterCheckSizeOptions(Tick)) GlyphRasterSize(Index, Error) {
//             return self.vtable.get_size_for_rasterized_glyph(self.object, options);
//         }

//         /// Rasterize the glyph to the destination bytes, returning `.OK` if successful, or `.ERR` if an error occured, and any error value associated.
//         pub fn rasterize_glyph(self: Self, options: GlyphRasterOptions(Index, Tick)) Result(Error) {
//             return self.vtable.rasterize_glyph(self.object, options);
//         }

//         /// Indicate to the glyph rasterizer backend that the current application-relative time (ticks) has changed.
//         /// The glyph rasterizer may choose to do nothing with this data, but one use case may be to unload a font face that has not been used for
//         /// a relatively long period of time to free system memory.
//         ///
//         /// Returns `.OK` if successful, or `.ERR` if an error occured, and any error value associated.
//         pub fn tick_glyph_rasterizer(self: Self, current_ticks: Tick) Result(Error) {
//             return self.vtable.tick_glyph_rasterizer(self.object, current_ticks);
//         }
//     };
// }

// pub const GlyphRasterSourceKind = enum {
//     PASSED_INTERFACE,
//     CACHED_INTERFACE,
//     COMPTIME_INTERFACE_PTR,
//     PASSED_COMPLIANT_INSTANCE_PTR,
//     CACHED_COMPLIANT_INSTANCE_PTR,
//     COMPTIME_COMPLIANT_INSTANCE_PTR,
// };

// pub fn GlyphRasterSource(comptime RASTER_GRID_INDEX_TYPE: type) type {
//     return union(GlyphRasterSourceKind) {
//         const Self = @This();

//         PASSED_INTERFACE: void,
//         CACHED_INTERFACE: void,
//         COMPTIME_INTERFACE_PTR: *const GlyphRasterInterface(RASTER_GRID_INDEX_TYPE),
//         PASSED_COMPLIANT_INSTANCE_PTR: type,
//         CACHED_COMPLIANT_INSTANCE_PTR: type,
//         COMPTIME_COMPLIANT_INSTANCE_PTR: ComptimeTypePointer,

//         pub fn passed_interface() Self {
//             return Self{ .PASSED_INTERFACE = {} };
//         }
//         pub fn cached_interface() Self {
//             return Self{ .CACHED_INTERFACE = {} };
//         }
//         pub fn comptime_interface_ptr(ptr: *const GlyphRasterInterface(RASTER_GRID_INDEX_TYPE)) Self {
//             return Self{ .COMPTIME_INTERFACE_PTR = ptr };
//         }
//         pub fn passed_compliant_instance_ptr(comptime T: type) Self {
//             return Self{ .PASSED_COMPLIANT_INSTANCE_PTR = T };
//         }
//         pub fn cached_compliant_instance_ptr(comptime T: type) Self {
//             return Self{ .CACHED_COMPLIANT_INSTANCE_PTR = T };
//         }
//         pub fn comptime_compliant_instance_ptr(comptime T: type, comptime ptr: *T) Self {
//             return Self{ .COMPTIME_COMPLIANT_INSTANCE_PTR = .comptime_type_pointer(T, ptr) };
//         }

//         pub fn CONST_TYPE(comptime self: Self) type {
//             return switch (comptime self) {
//                 .PASSED_INTERFACE => void,
//                 .CACHED_INTERFACE => void,
//                 .COMPTIME_INTERFACE_PTR => *const GlyphRasterInterface(RASTER_GRID_INDEX_TYPE),
//                 .PASSED_COMPLIANT_INSTANCE_PTR => void,
//                 .CACHED_COMPLIANT_INSTANCE_PTR => void,
//                 .COMPTIME_COMPLIANT_INSTANCE_PTR => |INFO| INFO.Type(),
//             };
//         }
//         pub fn CONST_TYPE_INIT(comptime self: Self) self.CONST_TYPE() {
//             return switch (comptime self) {
//                 .PASSED_INTERFACE => {},
//                 .CACHED_INTERFACE => {},
//                 .COMPTIME_INTERFACE_PTR => |PTR| PTR,
//                 .PASSED_COMPLIANT_INSTANCE_PTR => {},
//                 .CACHED_COMPLIANT_INSTANCE_PTR => {},
//                 .COMPTIME_COMPLIANT_INSTANCE_PTR => |INFO| INFO.typed(),
//             };
//         }
//         pub fn FIELD_TYPE(comptime self: Self) type {
//             return switch (comptime self) {
//                 .PASSED_INTERFACE => void,
//                 .CACHED_INTERFACE => GlyphRasterInterface(RASTER_GRID_INDEX_TYPE),
//                 .COMPTIME_INTERFACE_PTR => void,
//                 .PASSED_COMPLIANT_INSTANCE_PTR => void,
//                 .CACHED_COMPLIANT_INSTANCE_PTR => |T| *T,
//                 .COMPTIME_COMPLIANT_INSTANCE_PTR => void,
//             };
//         }
//         pub fn FIELD_TYPE_INIT(comptime self: Self) self.FIELD_TYPE() {
//             return switch (comptime self) {
//                 .PASSED_INTERFACE => {},
//                 .CACHED_INTERFACE => GlyphRasterInterface(RASTER_GRID_INDEX_TYPE){},
//                 .COMPTIME_INTERFACE_PTR => {},
//                 .PASSED_COMPLIANT_INSTANCE_PTR => {},
//                 .CACHED_COMPLIANT_INSTANCE_PTR => undefined,
//                 .COMPTIME_COMPLIANT_INSTANCE_PTR => {},
//             };
//         }
//         pub fn PASSED_TYPE(comptime self: Self) type {
//             return switch (comptime self) {
//                 .PASSED_INTERFACE => GlyphRasterInterface(RASTER_GRID_INDEX_TYPE),
//                 .CACHED_INTERFACE => void,
//                 .COMPTIME_INTERFACE_PTR => void,
//                 .PASSED_COMPLIANT_INSTANCE_PTR => |T| *T,
//                 .CACHED_COMPLIANT_INSTANCE_PTR => void,
//                 .COMPTIME_COMPLIANT_INSTANCE_PTR => void,
//             };
//         }
//         pub fn PASSED_NIL(comptime self: Self) self.PASSED_TYPE() {
//             return switch (comptime self) {
//                 .PASSED_INTERFACE => GlyphRasterInterface(RASTER_GRID_INDEX_TYPE){},
//                 .CACHED_INTERFACE => {},
//                 .COMPTIME_INTERFACE_PTR => {},
//                 .PASSED_COMPLIANT_INSTANCE_PTR => undefined,
//                 .CACHED_COMPLIANT_INSTANCE_PTR => {},
//                 .COMPTIME_COMPLIANT_INSTANCE_PTR => {},
//             };
//         }

//         pub fn USE_CONST(comptime self: Self) bool {
//             return switch (comptime self) {
//                 .COMPTIME_INTERFACE_PTR, .COMPTIME_COMPLIANT_INSTANCE_PTR => true,
//                 else => false,
//             };
//         }
//         pub fn USE_FIELD(comptime self: Self) bool {
//             return switch (comptime self) {
//                 .CACHED_INTERFACE, .CACHED_COMPLIANT_INSTANCE_PTR => true,
//                 else => false,
//             };
//         }
//         pub fn USE_PASSED(comptime self: Self) bool {
//             return switch (comptime self) {
//                 .PASSED_INTERFACE, .PASSED_COMPLIANT_INSTANCE_PTR => true,
//                 else => false,
//             };
//         }
//     };
// }

// pub const FontAxisValueFloat = struct {
//     tag: [4]u8 = @splat(' '),
//     val: f32,

//     pub fn axis_val(tag: []const u8, val: f32) FontAxisValueFloat {
//         var out = FontAxisValueFloat{
//             .val = val,
//         };
//         const tag_len = @min(4, tag.len);
//         @memcpy(out.tag[0..tag_len], tag[0..tag_len]);
//         return out;
//     }
// };
// pub const FontAxisValueFixed_16_16 = struct {
//     tag: [4]u8 = @splat(' '),
//     val: Fixed_16_16,

//     pub fn axis_val(tag: []const u8, val: Fixed_16_16) FontAxisValueFixed_16_16 {
//         var out = FontAxisValueFixed_16_16{
//             .val = val,
//         };
//         const tag_len = @min(4, tag.len);
//         @memcpy(out.tag[0..tag_len], tag[0..tag_len]);
//         return out;
//     }
// };

// pub const AxisVariations = union(enum) {
//     NONE: void,
//     USE_PREVIOUS: void,
//     RESET_TO_DEFAULT: void,
//     SET_VARIABLE_AXES_FIXED_16_16_GUARANTEED_ORDER: []const Fixed_16_16,
//     SET_VARIABLE_AXES_FLOAT_GUARANTEED_ORDER: []const f32,
//     SET_VARIABLE_AXES_FIXED_16_16: []const FontAxisValueFixed_16_16,
//     SET_VARIABLE_AXES_FLOAT: []const FontAxisValueFloat,

//     pub fn no_variable_font_axes() AxisVariations {
//         return AxisVariations{ .NONE = {} };
//     }
//     pub fn use_previous_font_axis_settings() AxisVariations {
//         return AxisVariations{ .USE_PREVIOUS = {} };
//     }
//     pub fn reset_font_variable_axes_to_default() AxisVariations {
//         return AxisVariations{ .RESET_TO_DEFAULT = {} };
//     }
//     pub fn set_font_variable_axes_fixed_16_16_guaranteed_order(data: []const Fixed_16_16) AxisVariations {
//         return AxisVariations{ .SET_VARIABLE_AXES_FIXED_16_16_GUARANTEED_ORDER = data };
//     }
//     pub fn set_font_variable_axes_float_guaranteed_order(data: []const f32) AxisVariations {
//         return AxisVariations{ .SET_VARIABLE_AXES_FLOAT_GUARANTEED_ORDER = data };
//     }
//     pub fn set_font_variable_axes_fixed_16_16(data: []const FontAxisValueFixed_16_16) AxisVariations {
//         return AxisVariations{ .SET_VARIABLE_AXES_FIXED_16_16 = data };
//     }
//     pub fn set_font_variable_axes_float(data: []const FontAxisValueFloat) AxisVariations {
//         return AxisVariations{ .SET_VARIABLE_AXES_FLOAT = data };
//     }
// };

// pub fn ct_assert_type_is_compliant_type(comptime T: type, comptime RASTER_GRID_INDEX_TYPE: type) void {
//     ct_assert_with_reason(Types.type_has_decl_with_type(T, "get_size_for_rasterized_glyph", fn (*T, FontSource, u16, FVec, AxisVariations) ?FRect), @src(), "type `{s}` is missing the `pub fn get_size_for_rasterized_glyph(self: *{s}, font: FontSource, glyph: u16, scale: Vec2(f32), var_axes: AxisVariations) ?Rect2(f32)` function", .{ @typeName(T), @typeName(T) });
//     ct_assert_with_reason(Types.type_has_decl_with_type(T, "rasterize_glyph", fn (*T, FontSource, u16, FVec, AxisVariations, FVec, RasterDest(RASTER_GRID_INDEX_TYPE)) bool), @src(), "type `{s}` is missing the `pub fn rasterize_glyph(self: *{s}, font: FontSource, glyph: u16, scale: Vec2(f32), var_axes: AxisVariations, offset: Vec2(f32), dest: RasterDest(RASTER_GRID_INDEX_TYPE)) bool` function", .{ @typeName(T), @typeName(T) });
// }

// pub fn GlyphRasterAdapter(comptime SETTINGS: GlyphRasterizerComptimeSettings, comptime RASTER_SOURCE: GlyphRasterSource(SETTINGS.RASTER_DEST_INDEX_TYPE)) type {
//     switch (comptime RASTER_SOURCE) {
//         .PASSED_COMPLIANT_INSTANCE_PTR, .CACHED_COMPLIANT_INSTANCE_PTR => |T| {
//             ct_assert_type_is_compliant_type(T, SETTINGS.RASTER_DEST_INDEX_TYPE);
//         },
//         .COMPTIME_COMPLIANT_INSTANCE_PTR => |INFO| {
//             ct_assert_type_is_compliant_type(INFO.T, SETTINGS.RASTER_DEST_INDEX_TYPE);
//         },
//         else => {},
//     }
//     return struct {
//         const Self = @This();

//         const C: RASTER_SOURCE.CONST_TYPE() = RASTER_SOURCE.CONST_TYPE_INIT();
//         f: RASTER_SOURCE.FIELD_TYPE() = RASTER_SOURCE.FIELD_TYPE_INIT(),

//         pub const PassedType = RASTER_SOURCE.PASSED_TYPE();
//         pub const CachedType = RASTER_SOURCE.FIELD_TYPE();
//         pub const StaticType = RASTER_SOURCE.CONST_TYPE();

//         pub const Index = SETTINGS.RASTER_DEST_INDEX_TYPE;
//         pub const Error = SETTINGS.ERROR_TYPE;
//         pub const Tick = SETTINGS.TICK_TYPE;

//         pub const Dest = RasterDest(Index);

//         pub const IRect = Rect2(Index);
//         pub const IVec = Vec2(Index);

//         pub fn glyph_raster_adapter(cache: CachedType) Self {
//             return Self{ .f = cache };
//         }

//         /// Get the expected bounding box (`Rect2(Index)`) of the glyph after rasterization, or indicate if the glyph doesnt exist in the font or some other error occured
//         pub inline fn get_size_for_rasterized_glyph(self: Self, options: GlyphRasterCheckSizeOptions(Tick), passed_glyph_rasterizer: PassedType) GlyphRasterSize(Index, Error) {
//             if (comptime RASTER_SOURCE.USE_PASSED()) {
//                 return passed_glyph_rasterizer.get_size_for_rasterized_glyph(options);
//             } else if (comptime RASTER_SOURCE.USE_FIELD()) {
//                 return self.f.get_size_for_rasterized_glyph(options);
//             } else {
//                 return C.get_size_for_rasterized_glyph(options);
//             }
//         }

//         /// Rasterize the glyph to the destination bytes, returning `true` if successful, or `false` if an error occured.
//         pub inline fn rasterize_glyph(self: Self, options: GlyphRasterOptions(Index, Tick), passed_glyph_rasterizer: PassedType) Result(Error) {
//             if (comptime RASTER_SOURCE.USE_PASSED()) {
//                 return passed_glyph_rasterizer.rasterize_glyph(options);
//             } else if (comptime RASTER_SOURCE.USE_FIELD()) {
//                 return self.f.rasterize_glyph(options);
//             } else {
//                 return C.rasterize_glyph(options);
//             }
//         }

//         /// Indicate to the glyph rasterizer backend that the current application-relative time (ticks) has changed.
//         /// The glyph rasterizer may choose to do nothing with this data, but one use case may be to unload a font face that has not been used for
//         /// a relatively long period of time to free system memory.
//         ///
//         /// Returns `.OK` if successful, or `.ERR` if an error occured, and any error value associated.
//         pub fn tick_glyph_rasterizer(self: Self, current_ticks: Tick, passed_glyph_rasterizer: PassedType) Result(Error) {
//             if (comptime RASTER_SOURCE.USE_PASSED()) {
//                 return passed_glyph_rasterizer.tick_glyph_rasterizer(current_ticks);
//             } else if (comptime RASTER_SOURCE.USE_FIELD()) {
//                 return self.f.tick_glyph_rasterizer(current_ticks);
//             } else {
//                 return C.tick_glyph_rasterizer(current_ticks);
//             }
//         }
//     };
// }
