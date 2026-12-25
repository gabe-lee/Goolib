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

comptime {
    if (build.is_test) {
        _ = @import("./Text_FreeType_GlyphRasterAdapter_Tests.zig");
    }
}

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
const AllocSource = AllocatorModule.AllocSource;
const AllocatorAdapter = AllocatorModule.AllocatorAdapter;
const Pointer = Root.Pointer;
const ListSlice = Root.ListSlice;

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

const FT = Root.Text.FreeType;
const HashMap = Root.HashMap.SwissTableHashMap;
const HashMapModule = Root.HashMap.SwissTableHashMapModule;
const AdapterModule = Root.Text.GlyphRasterAdapter;
const AdapterHintFlags = AdapterModule.GlyphHinting.Flag;
const RenderFlags = AdapterModule.RenderMode.Flag;
const RenderMode = AdapterModule.RenderMode;
const RasterDest = AdapterModule.RasterDest;
const GlyphRasterCheckSizeOptions = AdapterModule.GlyphRasterCheckSizeOptions;
const GlyphRasterSizeResult = AdapterModule.GlyphRasterSizeResult;
const GlyphRasterOptions = AdapterModule.GlyphRasterOptions;

const IRect = AdapterModule.IRect;

const FontSource = AdapterModule.FontSource;
const FontSourceWithIndex = struct {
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

pub const EvictionPolicy = enum {
    NO_EVICTION,
    TICK_BASED_EVICTION,
    IMMEDIATE_EVICTION,
};

pub const AdapterDef = struct {
    ALLOC_SOURCE: AllocSource = .CACHED_ALLOCATOR_INTERFACE,
    /// How the adapter evictes old font files when not in use
    EVICTION_POLICY: EvictionPolicy = .NO_EVICTION,
    HASH_MAP_OVERRIDES: HashMapModule.Overrides = .{},
    /// `true` uses `glyph -> outline -> get_bounding_box` instead of the slightly faster `glyph -> outline -> get_control_point_bounding_box`
    TIGHTER_BOUNDING_BOXES: bool = true,
    /// `true` adds an additional linear check through the font cache for existing font faces that share the same backing data,
    /// `false` disallows and `font_index` that isn't 0
    ENABLE_FONT_FILES_WITH_MULTIPLE_FACES: bool = false,
};

pub fn Adapter(comptime DEF: AdapterDef) type {
    DEF.ALLOC_SOURCE.assert_not_passed(@src());
    return struct {
        const Self = @This();
        const Alloc = AllocatorAdapter(DEF.ALLOC_SOURCE);
        const CHILD_SOURCE = DEF.ALLOC_SOURCE.CachedToPassed();
        const InitAlloc = Alloc.InitAlloc;
        const PassedAlloc = Alloc.PassedAlloc;
        const Pointer = Alloc.Pointer;
        const NullablePointer = Alloc.NullablePointer;
        const HAS_EVICT_SETTINGS = DEF.EVICTION_POLICY == .TICK_BASED_EVICTION;
        const DOES_EVICT = DEF.EVICTION_POLICY != .NO_EVICTION;
        const TICK_EVICTION = DEF.EVICTION_POLICY == .TICK_BASED_EVICTION;
        const TIGHT_BOXES = DEF.TIGHTER_BOUNDING_BOXES;
        const ALLOW_MULTI_FACE = DEF.ENABLE_FONT_FILES_WITH_MULTIPLE_FACES;

        lib: *FT.Library,
        font_cache: FaceMap = .{},
        alloc: Alloc = .{},
        eviction_settings: EvictSettings = if (HAS_EVICT_SETTINGS) .{} else {},
        io: Io,

        const FontFaceWithTicks = struct {
            face: *FT.Face,
            allocated_bytes: NullablePointer(u8) = .{},
            allocated_bytes_len: usize = 0,
            last_used_ticks: if (TICK_EVICTION) u64 else void = if (TICK_EVICTION) 0 else {},
        };
        const EvictSettings = switch (DEF.EVICTION_POLICY) {
            .IMMEDIATE_EVICTION, .NO_EVICTION => void,
            .TICK_BASED_EVICTION => struct {
                ticks_before_eviction: u64 = 60 * 30,
                check_evict_threshold: u64 = 60 * 5,
                next_check_evict: u64 = 60 * 5,
            },
        };

        const USIZE_4 = @sizeOf(usize) == 4;
        const USIZE_8 = @sizeOf(usize) == 8;
        pub inline fn special_has_translated_dist() bool {
            return USIZE_8;
        }

        // Packs data for the Face to keep track of into a usize so it can be written to `face.generic.data` with no allocations
        const FaceSpecialData = extern struct {
            glyph_sanity_id: u16 = 0,
            glyph_is_loaded: bool = false,
            glyph_is_translated: bool = false,
            px_translated_x: if (USIZE_8) i16 else void = if (USIZE_8) 0 else void,
            px_translated_y: if (USIZE_8) i16 else void = if (USIZE_8) 0 else void,

            comptime {
                ct_assert_with_reason_debug_only(@sizeOf(FaceSpecialData) == @sizeOf(usize) and @alignOf(FaceSpecialData) <= @alignOf(usize), null, "SpecialData was not sized/aligned to usize, got {d}, {d}", .{ @sizeOf(FaceSpecialData), @alignOf(FaceSpecialData) });
            }

            pub inline fn ptr_from_generic(ptr: *?*anyopaque) *align(@alignOf(?*anyopaque)) FaceSpecialData {
                return @ptrCast(@alignCast(ptr));
            }
        };

        pub const FaceMap = HashMap(FontSourceWithIndex, FontFaceWithTicks, FontSourceWithIndex.hash, FontSourceWithIndex.eql, DEF.HASH_MAP_OVERRIDES, CHILD_SOURCE);

        pub fn init_empty(lib: *FT.Library, init_alloc: InitAlloc, io: Io) Self {
            return Self{
                .lib = lib,
                .alloc = Alloc.new_from_init_alloc(init_alloc),
                .io = io,
            };
        }

        fn get_face(self: *Self, font_key: FontSourceWithIndex, ticks: u64) anyerror!*FT.Face {
            const hash_parts = FaceMap.hash_parts(font_key);
            if (self.font_cache.get_ptr_if_exists_key_hash_parts(font_key, hash_parts)) |face_and_ticks| {
                if (comptime TICK_EVICTION) {
                    face_and_ticks.last_used_ticks = ticks;
                }
                return face_and_ticks.face;
            } else {
                var face: ?*FT.Face = null;
                var new_allocated_bytes: NullablePointer(u8) = .new_null();
                var new_allocated_bytes_len: usize = 0;
                get_face_and_bytes: switch (font_key.source) {
                    .BYTES => |data| {
                        try self.lib.new_memory_face(data, @intCast(font_key.index), &face);
                    },
                    .PATH => |path| {
                        if (comptime ALLOW_MULTI_FACE) {
                            // Look for an existing allocation matching the source path so we dont double-allocate Font files with multiple faces (.TTC)
                            // This also prevents double-allocating for invalid font indexes
                            // The number of simultaneous fonts in use is usually not large enough to make this linear search too expensive
                            var existing_ptr: ?*FontFaceWithTicks = null;
                            var iter = self.font_cache.iterator();
                            while (iter.next_key_val()) |existing| {
                                if (font_key.source.eql(existing.key.source) and existing.val.allocated_bytes.not_null()) {
                                    existing_ptr = self.font_cache.get_ptr_if_exists_key_hash_parts(existing.key, FaceMap.hash_parts(existing.key));
                                    break;
                                }
                            }
                            if (existing_ptr) |owner| {
                                if (comptime TICK_EVICTION) {
                                    owner.last_used_ticks = ticks;
                                }
                                try self.lib.new_memory_face(owner.allocated_bytes.slice_never_null(owner.allocated_bytes_len), @intCast(font_key.index), &face);
                                break :get_face_and_bytes;
                            }
                        } else {
                            assert_with_reason(font_key.index == 0, @src(), "all `font_index` must be 0 when multiple font faces per file is not enabled, got {}", .{font_key});
                        }

                        // Load a new file and allocate its bytes in memory
                        const file = try path.open_as_file(self.io, .{});
                        defer file.close(self.io);
                        const file_stats = try file.stat(self.io);
                        const file_size: usize = @intCast(file_stats.size);
                        new_allocated_bytes = self.alloc.alloc_bytes(file_size, {});
                        if (new_allocated_bytes.is_null()) return error.OutOfMemory;
                        new_allocated_bytes_len = file_size;
                        errdefer self.alloc.free_bytes(new_allocated_bytes.to_non_null(), new_allocated_bytes_len, {});
                        const new_data = new_allocated_bytes.slice_never_null(file_size);
                        const n = try file.readPositionalAll(self.io, new_data, 0);
                        try self.lib.new_memory_face(new_data[0..n], @intCast(font_key.index), &face);
                    },
                }
                if (face == null) return FT.ErrorZig.FREETYPE_UNKNOWN_ERROR;
                const new_face = FontFaceWithTicks{
                    .face = face.?,
                    .allocated_bytes = new_allocated_bytes,
                    .allocated_bytes_len = new_allocated_bytes_len,
                    .last_used_ticks = if (comptime TICK_EVICTION) ticks else {},
                };
                self.font_cache.insert_hash_parts(font_key, new_face, hash_parts, self.alloc.pass({}));
                return face.?;
            }
        }

        fn set_face_settings(face: *FT.Face, options: GlyphRasterCheckSizeOptions) anyerror!FT.LoadFlags {
            const size_26_6 = options.size.get_fixed_26_6();
            try face.set_char_size(size_26_6.x, size_26_6.y, 72, 72);
            var load_flags: FT.LoadFlags = .{};
            const hint_enable = options.hinting.raw & AdapterHintFlags.HINT_ENABLE_MASK;
            switch (hint_enable) {
                @backingInt(AdapterHintFlags.NO_HINTING) => {
                    load_flags = load_flags.set_enum(.NO_HINTING);
                },
                @backingInt(AdapterHintFlags.NO_AUTO_HINTING) => {
                    load_flags = load_flags.set_enum(.NO_AUTOHINT);
                },
                @backingInt(AdapterHintFlags.FORCE_AUTO_HINTING) => {
                    load_flags = load_flags.set_enum(.FORCE_AUTOHINT);
                },
                else => {},
            }
            const hint_style = options.hinting.raw & AdapterHintFlags.HINT_STYLE_MASK;
            switch (hint_style) {
                @backingInt(AdapterHintFlags.HINT_LIGHT) => {
                    load_flags = load_flags.set_enum(.TARGET_LIGHT);
                },
                @backingInt(AdapterHintFlags.HINT_MONO) => {
                    load_flags = load_flags.set_enum(.TARGET_MONO);
                },
                @backingInt(AdapterHintFlags.HINT_LCD_H) => {
                    load_flags = load_flags.set_enum(.TARGET_LCD);
                },
                @backingInt(AdapterHintFlags.HINT_LCD_V) => {
                    load_flags = load_flags.set_enum(.TARGET_LCD_V);
                },
                else => {},
            }
            if (options.render_mode.has_any_bits_in_enum(.SDF_MASK_ENUM)) {
                load_flags = load_flags.set_enum(.NO_BITMAP);
                load_flags = load_flags.set_enum(.NO_HINTING);
            }
            return load_flags;
        }

        fn get_pixel_box_and_sanity(face: *FT.Face, options: GlyphRasterCheckSizeOptions) anyerror!struct { IRect, u16 } {
            var pixel_box: IRect = .{ .pos = .{}, .size = .{} };
            const spread = if (options.render_mode.has_any_bits_in_enum(.SDF_MASK_1_CH_ENUM)) @as(i32, @intCast(options.sdf_spread_distance_max)) else 0;
            var translate_x: FT.IntPos = 0;
            var translate_y: FT.IntPos = 0;
            if (face.glyph.?.format == .BITMAP) {
                pixel_box.pos.x = @as(i32, @intCast(face.glyph.?.bitmap_left)) - spread;
                pixel_box.pos.y = @as(i32, @intCast(face.glyph.?.bitmap_top)) - @as(i32, @intCast(face.glyph.?.bitmap.rows)) - spread;
                pixel_box.size.x = @as(i32, @intCast(face.glyph.?.bitmap.width)) + (2 * spread);
                pixel_box.size.y = @as(i32, @intCast(face.glyph.?.bitmap.rows)) + (2 * spread);
            } else {
                var box: FT.BBox = undefined;
                if (comptime TIGHT_BOXES) {
                    try face.glyph.?.outline.get_exact_bounding_box(&box);
                } else {
                    face.glyph.?.outline.get_control_bounding_box(&box);
                }
                const sub_pixel = options.sub_pixel_offset.get_fixed_26_6();
                const sub_x: FT.IntPos = @intCast(sub_pixel.x);
                const sub_y: FT.IntPos = @intCast(sub_pixel.y);

                const x_min = (box.x_min + sub_x) & ~@as(FT.IntPos, 63);
                const y_min = (box.y_min + sub_y) & ~@as(FT.IntPos, 63);
                const x_max = ((box.x_max + sub_x) + 63) & ~@as(FT.IntPos, 63);
                const y_max = ((box.y_max + sub_y) + 63) & ~@as(FT.IntPos, 63);

                const px_x: i32 = @intCast((x_min >> 6) - spread);
                const px_y: i32 = @intCast((y_min >> 6) - spread);
                const px_width: i32 = @intCast(((x_max - x_min) >> 6) + @as(FT.IntPos, 2 * spread));
                const px_height: i32 = @intCast(((y_max - y_min) >> 6) + @as(FT.IntPos, 2 * spread));
                pixel_box.pos = .new(px_x, px_y);
                pixel_box.size = .new(px_width, px_height);

                // Move the outline so that the glyph's pixel-aligned bounding box starts at (spread, spread).
                // The fractional part of the sub-pixel offset is preserved so that it still affects rasterization.
                translate_x = sub_x - x_min + (@as(FT.IntPos, spread) << 6);
                translate_y = sub_y - y_min + (@as(FT.IntPos, spread) << 6);
                face.glyph.?.outline.translate(translate_x, translate_y);
            }
            var special = FaceSpecialData.ptr_from_generic(&face.generic.data);
            if (comptime special_has_translated_dist()) {
                special.px_translated_x = @intCast(@max(math.minInt(i16), @min(math.maxInt(i16), pixel_box.pos.x)));
                special.px_translated_y = @intCast(@max(math.minInt(i16), @min(math.maxInt(i16), pixel_box.pos.y)));
            }
            const sanity_id = @atomicRmw(u16, &special.glyph_sanity_id, .Add, 1, .monotonic);
            special.glyph_is_loaded = true;
            special.glyph_is_translated = translate_x != 0 and translate_y != 0;
            return .{ pixel_box, sanity_id };
        }

        /// Get the expected bounding box of the glyph after rasterization as a `GlyphRasterRect`
        /// (a rectangle plus the Y direction needed to find its true top-left corner),
        /// or indicate if the glyph doesnt exist in the font, is non-rendered, or an error occured
        pub fn get_size_for_rasterized_glyph(self: *Self, options: GlyphRasterCheckSizeOptions) anyerror!GlyphRasterSizeResult {
            const font_key = FontSourceWithIndex{
                .source = options.font,
                .index = options.font_index,
            };
            const face: *FT.Face = try self.get_face(font_key, options.current_ticks);
            if (options.glyph >= face.num_glyphs) return GlyphRasterSizeResult.missing_glyph();
            const load_flags = try set_face_settings(face, options);
            try face.load_glyph(@intCast(options.glyph), load_flags);
            const pixel_box, const sanity_id = try get_pixel_box_and_sanity(face, options);
            if (pixel_box.size.x == 0 or pixel_box.size.y == 0) return GlyphRasterSizeResult.glyph_is_non_rendered();
            return GlyphRasterSizeResult.glyph_bounding_rect(pixel_box, .Y_INCREASES_UPWARD, @intCast(sanity_id));
        }

        /// Move one row in the destination's positive-Y direction. This takes both
        /// `first_pixel_corner` and `y_direction_of_dest` into account.
        fn advance_dest_row(dst_row: [*]u8, dest: RasterDest) [*]u8 {
            const unsigned_stride = dest.row_stride_in_bytes();
            if (dest.unsigned_stride_is_negative()) {
                return dst_row - @as(usize, @intCast(unsigned_stride));
            } else {
                return dst_row + @as(usize, @intCast(unsigned_stride));
            }
        }

        fn copy_scratch_to_dest(dest: RasterDest, data: []const u8, src_stride: usize) void {
            const width: usize = dest.pixel_width;
            var dst_row: [*]u8 = dest.first_byte_of_first_pixel;
            var y: usize = 0;
            while (y < dest.pixel_height) : (y += 1) {
                const src_row = data[y * src_stride ..][0..width];
                if (dest.bytes_per_pixel == 1) {
                    @memcpy(dst_row[0..width], src_row);
                } else {
                    var x: usize = 0;
                    var dst_px: [*]u8 = dst_row;
                    while (x < width) : (x += 1) {
                        dst_px[0] = src_row[x];
                        dst_px += dest.bytes_per_pixel;
                    }
                }
                dst_row = advance_dest_row(dst_row, dest);
            }
        }

        fn render_grey_to_dest(self: *Self, face: *FT.Face, dest: RasterDest) anyerror!void {
            const width: usize = dest.pixel_width;
            const height: usize = dest.pixel_height;
            if (width == 0 or height == 0) return;
            const scratch_len = width * height;
            const scratch = self.alloc.alloc_bytes(scratch_len, {});
            if (scratch.is_null()) return error.OutOfMemory;
            defer self.alloc.free_bytes(scratch.to_non_null(), scratch_len, {});
            const data = scratch.slice_never_null(scratch_len);
            @memset(data, 0);
            const target = FT.Bitmap{
                .buffer = data.ptr,
                .num_grays = 256,
                .palette = null,
                .palette_mode = .NONE,
                .pitch = -@as(c_int, @intCast(width)),
                .pixel_mode = .GRAY,
                .rows = @intCast(height),
                .width = @intCast(width),
            };
            try self.lib.outline_get_bitmap(&face.glyph.?.outline, &target);
            copy_scratch_to_dest(dest, data, width);
        }

        fn render_mono_to_dest(self: *Self, face: *FT.Face, dest: RasterDest) anyerror!void {
            const width: usize = dest.pixel_width;
            const height: usize = dest.pixel_height;
            if (width == 0 or height == 0) return;
            const src_stride = (width + 7) / 8;
            const scratch_len = src_stride * height;
            const scratch = self.alloc.alloc_bytes(scratch_len, {});
            if (scratch.is_null()) return error.OutOfMemory;
            defer self.alloc.free_bytes(scratch.to_non_null(), scratch_len, {});
            const data = scratch.slice_never_null(scratch_len);
            @memset(data, 0);
            const target = FT.Bitmap{
                .buffer = data.ptr,
                .num_grays = 1,
                .palette = null,
                .palette_mode = .NONE,
                .pitch = -@as(c_int, @intCast(src_stride)),
                .pixel_mode = .MONO,
                .rows = @intCast(height),
                .width = @intCast(width),
            };
            try self.lib.outline_get_bitmap(&face.glyph.?.outline, &target);

            var dst_row: [*]u8 = dest.first_byte_of_first_pixel;
            var y: usize = 0;
            if (dest.sub_byte_pixels()) {
                while (y < height) : (y += 1) {
                    var x: usize = 0;
                    while (x < width) : (x += 1) {
                        const byte = data[(y * src_stride) + (x >> 3)];
                        const bit: u8 = (byte >> @intCast(7 - (x & 7))) & 1;
                        const mask: u8 = @as(u8, 1) << @intCast(7 - (x & 7));
                        if (bit != 0) {
                            dst_row[x >> 3] |= mask;
                        } else {
                            dst_row[x >> 3] &= ~mask;
                        }
                    }
                    dst_row = advance_dest_row(dst_row, dest);
                }
            } else {
                while (y < height) : (y += 1) {
                    var x: usize = 0;
                    var dst_px: [*]u8 = dst_row;
                    while (x < width) : (x += 1) {
                        const byte = data[(y * src_stride) + (x >> 3)];
                        const bit: u8 = (byte >> @intCast(7 - (x & 7))) & 1;
                        dst_px[0] = if (bit != 0) 255 else 0;
                        dst_px += dest.bytes_per_pixel;
                    }
                    dst_row = advance_dest_row(dst_row, dest);
                }
            }
        }

        fn copy_bitmap_to_dest(dest: RasterDest, bmp: FT.Bitmap) void {
            const src_ptr: [*]const u8 = bmp.buffer.?;
            const src_stride: usize = @intCast(@abs(bmp.pitch));
            const copy_w: usize = @min(@as(usize, @intCast(bmp.width)), dest.pixel_width);
            const copy_h: usize = @min(@as(usize, @intCast(bmp.rows)), dest.pixel_height);
            var src_row: [*]const u8 = src_ptr;
            var dst_row: [*]u8 = dest.first_byte_of_first_pixel;
            var y: usize = 0;
            while (y < copy_h) : (y += 1) {
                if (dest.bytes_per_pixel == 1) {
                    @memcpy(dst_row[0..copy_w], src_row[0..copy_w]);
                } else {
                    var x: usize = 0;
                    var dst_px: [*]u8 = dst_row;
                    var src_px: [*]const u8 = src_row;
                    while (x < copy_w) : (x += 1) {
                        dst_px[0] = src_px[0];
                        dst_px += dest.bytes_per_pixel;
                        src_px += 1;
                    }
                }
                if (bmp.pitch >= 0) {
                    src_row += src_stride;
                } else {
                    src_row -= src_stride;
                }
                dst_row = advance_dest_row(dst_row, dest);
            }
        }

        /// Rasterize the glyph to the destination bytes, returning any error that occured.
        pub fn rasterize_glyph(self: *Self, options: GlyphRasterOptions) anyerror!void {
            const font_key = FontSourceWithIndex{
                .source = options.font,
                .index = options.font_index,
            };
            const face: *FT.Face = try self.get_face(font_key, options.current_ticks);
            if (options.glyph >= face.num_glyphs) return error.GLYPH_RASTERIZER_MISSING_GLYPH;

            const special = FaceSpecialData.ptr_from_generic(&face.generic.data);
            if (options.size_check_call_id > math.maxInt(u16)) return error.GLYPH_RASTERIZER_SIZE_CHECK_CALL_ID_INVALID;
            const curr_sanity_id = @atomicLoad(u16, &special.glyph_sanity_id, .monotonic);
            const got_sanity_id: u16 = @intCast(options.size_check_call_id);
            if (!special.glyph_is_loaded or curr_sanity_id != got_sanity_id) {
                const recalc_rect = try self.get_size_for_rasterized_glyph(options.to_size_opts());
                switch (recalc_rect) {
                    .GLYPH_IS_NON_RENDERED => return,
                    .MISSING_GLYPH => return error.GLYPH_RASTERIZER_MISSING_GLYPH,
                    .GLYPH_RECT => {},
                }
            }
            var bytes_left_in_pixel = options.raster_dest.bytes_per_pixel;
            var byte_offset_in_pixel: u32 = 0;
            var render_flags = options.render_mode;
            if (render_flags.raw == 0) {
                render_flags = RenderMode.from_enum(.GREY_8_BIT);
            }

            if (render_flags.has_enum(.GREY_1_BIT)) {
                assert_with_reason(options.raster_dest.bits_per_pixel == 1, @src(), "`.GREY_1_BIT` requires a 1-bit-per-pixel RasterDest, got `bits_per_pixel == {d}`", .{options.raster_dest.bits_per_pixel});
                if (bytes_left_in_pixel < 1) return error.GLYPH_RASTERIZER_TARGET_RAN_OUT_OF_BYTES_IN_PIXEL;
                var dest = options.raster_dest.change_corner(.BOT_LEFT);
                dest.first_byte_of_first_pixel += byte_offset_in_pixel;
                try self.render_mono_to_dest(face, dest);
                bytes_left_in_pixel -= 1;
                byte_offset_in_pixel += 1;
            }
            if (render_flags.has_enum(.GREY_8_BIT)) {
                assert_with_reason(!options.raster_dest.sub_byte_pixels(), @src(), "`.GREY_8_BIT` requires a RasterDest with bits_per_pixel a multiple of 8, got `bits_per_pixel == {d}`", .{options.raster_dest.bits_per_pixel});
                if (bytes_left_in_pixel < 1) return error.GLYPH_RASTERIZER_TARGET_RAN_OUT_OF_BYTES_IN_PIXEL;
                var dest = options.raster_dest.change_corner(.BOT_LEFT);
                dest.first_byte_of_first_pixel += byte_offset_in_pixel;
                try self.render_grey_to_dest(face, dest);
                bytes_left_in_pixel -= 1;
                byte_offset_in_pixel += 1;
            }
            if (render_flags.has_enum(.GREY_8_BIT_NO_AA)) {
                assert_with_reason(!options.raster_dest.sub_byte_pixels(), @src(), "`.GREY_8_BIT_NO_AA` requires a RasterDest with bits_per_pixel a multiple of 8, got `bits_per_pixel == {d}`", .{options.raster_dest.bits_per_pixel});
                if (bytes_left_in_pixel < 1) return error.GLYPH_RASTERIZER_TARGET_RAN_OUT_OF_BYTES_IN_PIXEL;
                var dest = options.raster_dest.change_corner(.BOT_LEFT);
                dest.first_byte_of_first_pixel += byte_offset_in_pixel;
                try self.render_mono_to_dest(face, dest);
                bytes_left_in_pixel -= 1;
                byte_offset_in_pixel += 1;
            }
            if (render_flags.has_enum(.SDF_8_BIT) or render_flags.has_enum(.PSDF_8_BIT)) {
                assert_with_reason(!options.raster_dest.sub_byte_pixels(), @src(), "`.SDF_8_BIT` and `.PSDF_8_BIT` requires a RasterDest with bits_per_pixel a multiple of 8, got `bits_per_pixel == {d}`", .{options.raster_dest.bits_per_pixel});
                if (bytes_left_in_pixel < 1) return error.GLYPH_RASTERIZER_TARGET_RAN_OUT_OF_BYTES_IN_PIXEL;
                var dest = options.raster_dest.change_corner(.TOP_LEFT);
                dest.first_byte_of_first_pixel += byte_offset_in_pixel;
                if (special.glyph_is_translated) {
                    // The SDF renderer requires the glyph to be at its original position after glyph load,
                    // so we either need to un-translate the glyph (if possible) or re-load it
                    var need_reload: bool = false;
                    if (comptime !special_has_translated_dist()) {
                        // We don't have the translated distances so we just have to reload the glyph
                        need_reload = true;
                    } else if (special.px_translated_x != 0 or special.px_translated_y != 0) {
                        if (special.px_translated_x == math.minInt(i16) or special.px_translated_x == math.maxInt(i16) or special.px_translated_y == math.minInt(i16) or special.px_translated_y == math.maxInt(i16)) {
                            // We cannot simply un-translate because it might have been clamped, so reload the entire glyph.
                            need_reload = true;
                        } else {
                            // un-translate the glyph back to its original position
                            face.glyph.?.outline.translate((@as(FT.IntPos, @intCast(special.px_translated_x)) << 6), (@as(FT.IntPos, @intCast(special.px_translated_y)) << 6));
                        }
                    }
                    if (need_reload) {
                        const reload_flags = try set_face_settings(face, options.to_size_opts());
                        try face.load_glyph(options.glyph, reload_flags);
                    }
                }

                const spread: FT.Int = @intCast(options.sdf_spread_distance_max);
                const flip_y: FT.Int = 0;
                try self.lib.property_set("sdf", "spread", &spread);
                try self.lib.property_set("bsdf", "spread", &spread);
                try self.lib.property_set("sdf", "flip_y", &flip_y);
                try self.lib.property_set("bsdf", "flip_y", &flip_y);
                try face.glyph.?.render(.SDF);
                copy_bitmap_to_dest(dest, face.glyph.?.bitmap);
                bytes_left_in_pixel -= 1;
                byte_offset_in_pixel += 1;
            }
        }

        /// Indicate to the glyph rasterizer backend that the current application-relative time (ticks) has changed.
        /// The glyph rasterizer may choose to do nothing with this data, but one use case may be to unload a font face that has not been used for
        /// a relatively long period of time to free system memory.
        ///
        /// Returns any error that occured.
        pub fn tick_glyph_rasterizer(self: *Self, current_ticks: u64) anyerror!void {
            if (comptime TICK_EVICTION) {
                if (current_ticks > self.eviction_settings.next_check_evict) {
                    self.eviction_settings.next_check_evict = current_ticks + self.eviction_settings.check_evict_threshold;
                    var iter = self.font_cache.iterator();
                    while (iter.next_key_val()) |kv| {
                        if (current_ticks <= kv.val.last_used_ticks) continue;
                        if (current_ticks - kv.val.last_used_ticks <= self.eviction_settings.ticks_before_eviction) continue;
                        try kv.val.face.done();
                        if (kv.val.allocated_bytes.not_null()) {
                            // Attempt to transfer ownership to another font face from the same source.
                            var transferred = false;
                            var other_iter = self.font_cache.iterator();
                            while (other_iter.next_key_val_ptr()) |other_kv| {
                                if (!other_kv.key.source.eql(kv.key.source)) continue;
                                if (other_kv.key.index == kv.key.index) continue;
                                assert_with_reason_debug_only(other_kv.val.allocated_bytes.is_null() and other_kv.val.allocated_bytes_len == 0, @src(), "multiple font faces from the same file double allocated the file, {}, {}", .{ kv.key, other_kv.key });
                                other_kv.val.allocated_bytes = kv.val.allocated_bytes;
                                other_kv.val.allocated_bytes_len = kv.val.allocated_bytes_len;
                                transferred = true;
                                break;
                            }
                            if (!transferred) {
                                self.alloc.free_bytes(kv.val.allocated_bytes.to_non_null(), kv.val.allocated_bytes_len, {});
                            }
                        }
                        self.font_cache.delete_key(kv.key);
                    }
                }
            }
        }
    };
}
