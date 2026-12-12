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
        self.source.hash_to(h);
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

        // Packs date for the Face to keep track of into a usize so it can be written to `face.generic.data` with no allocations
        const FaceSpecialData = packed struct(usize) {
            px_translated_x: i16 = 0,
            px_translated_y: i16 = 0,
            __pad_3: if (USIZE_4) void else u8 = if (USIZE_4) {} else 0,
            __pad_4: if (USIZE_4) void else u8 = if (USIZE_4) {} else 0,
            __pad_5: if (USIZE_4) void else u8 = if (USIZE_4) {} else 0,
            __pad_6: if (USIZE_4) void else u8 = if (USIZE_4) {} else 0,

            comptime {
                ct_assert_with_reason_debug_only(@sizeOf(FaceSpecialData) == @sizeOf(usize) and @alignOf(FaceSpecialData) == @alignOf(usize), null, "SpecialData was not sized/aligned to usize, got {d}, {d}", .{ @sizeOf(FaceSpecialData), @alignOf(FaceSpecialData) });
            }

            pub fn from_generic(ptr: ?*anyopaque) FaceSpecialData {
                return @fromBackingInt(@intFromPtr(ptr));
            }
            pub fn to_generic(self: FaceSpecialData) ?*anyopaque {
                return @ptrFromInt(@backingInt(self));
            }
        };

        pub const FaceMap = HashMap(FontSourceWithIndex, FontFaceWithTicks, FontSourceWithIndex.hash, FontSourceWithIndex.eql, .{}, CHILD_SOURCE);

        pub fn init_empty(lib: *FT.Library, init_alloc: InitAlloc, io: Io, eviction: EvictionPolicy) Self {
            return Self{
                .lib = lib,
                .alloc = Alloc.new_from_init_alloc(init_alloc),
                .eviction_settings = eviction,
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
                        // Look for an existing allocation matching the source path so we dont double-allocate Font files with multiple faces (.TTC)
                        // This also prevents double-allocating for invalid font indexes
                        // The number of simultaneous fonts in use is usually not large enough to make this linear search too expensive
                        const iter = self.font_cache.iterator();
                        while (iter.next_key_val()) |existing| {
                            if (font_key.source.eql(existing.key.source) and existing.val.allocated_bytes.not_null()) {
                                try self.lib.new_memory_face(existing.val.allocated_bytes.slice_never_null(existing.val.allocated_bytes_len), @intCast(font_key.index), &face);
                                break :get_face_and_bytes;
                            }
                        }
                        // Load a new file and allocate its bytes in memory
                        const file = try path.open_as_file(self.io, .{});
                        defer file.close(self.io);
                        const file_stats = try file.stat(self.io);
                        const file_size: usize = @intCast(file_stats.size);
                        new_allocated_bytes = self.alloc.alloc_bytes(file_size, {});
                        if (new_allocated_bytes.is_null()) return error.OutOfMemory;
                        new_allocated_bytes_len = file_size;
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
                    .last_used_ticks = ticks,
                };
                self.font_cache.insert_hash_parts(font_key, new_face, hash_parts, self.alloc.pass({}));
                return new_face.face;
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
            const special = FaceSpecialData{
                .hints = options.hinting.raw,
                .render = options.render_mode.raw,
            };
            face.generic.data = special.to_generic();
            return load_flags;
        }

        fn get_pixel_box(face: *FT.Face, options: GlyphRasterCheckSizeOptions) anyerror!IRect {
            var pixel_box: IRect = .ZERO;
            const spread = if (options.render_mode.has_any_bits_in_enum(.SDF_MASK_1_CH_ENUM)) @as(i32, @intCast(options.sdf_spread_distance)) else 0;
            if (face.glyph.?.format == .BITMAP) {
                pixel_box.pos.x = @as(i32, @intCast(face.glyph.?.bitmap_left)) - spread;
                pixel_box.pos.y = @as(i32, @intCast(face.glyph.?.bitmap_top)) - spread;
                pixel_box.size.x = @as(i32, @intCast(face.glyph.?.bitmap.width)) + (2 * spread);
                pixel_box.size.y = @as(i32, @intCast(face.glyph.?.bitmap.rows)) + (2 * spread);
            } else {
                const box: FT.BBox = undefined;
                if (comptime TIGHT_BOXES) {
                    try face.glyph.?.outline.get_exact_bounding_box(&box);
                } else {
                    try face.glyph.?.outline.get_control_bounding_box(&box);
                }
                const x_min = box.xMin & ~@as(FT.IntPos, 63);
                const y_min = box.yMin & ~@as(FT.IntPos, 63);
                const x_max = (box.xMax + 63) & ~@as(FT.IntPos, 63);
                const y_max = (box.yMax + 63) & ~@as(FT.IntPos, 63);

                const px_x: i32 = @as(i32, @intCast(x_min >> 6)) - spread;
                const px_y: i32 = @as(i32, @intCast(y_min >> 6)) - spread;

                const px_width: i32 = (@as(i32, @intCast(x_max - x_min)) >> 6) + (2 * spread);
                const px_height: i32 = (@as(i32, @intCast(y_max - y_min)) >> 6) + (2 * spread);
                pixel_box.pos.x = px_x;
                pixel_box.pos.y = px_y;
                pixel_box.size.x = px_width;
                pixel_box.size.y = px_height;
            }
            const special = FaceSpecialData{};
            special.px_translated_x = @intCast(@max(math.minInt(i16), @min(math.maxInt(i16), pixel_box.pos.x)));
            special.px_translated_y = @intCast(@max(math.minInt(i16), @min(math.maxInt(i16), pixel_box.pos.y)));
            face.generic.data = special.to_generic();
            face.glyph.?.outline.translate(-(@as(FT.IntPos, @intCast(pixel_box.pos.x)) << 6), -(@as(FT.IntPos, @intCast(pixel_box.pos.y)) << 6));
            return pixel_box;
        }

        /// Get the expected bounding box (`Rect2(i32)`) of the glyph after rasterization,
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
            const pixel_box = try get_pixel_box(face);
            if (pixel_box.size == .ZERO) return GlyphRasterSizeResult.glyph_is_non_rendered();
            return GlyphRasterSizeResult.glyph_bounding_rect(pixel_box);
        }

        /// Rasterize the glyph to the destination bytes, returning any error that occured.
        pub fn rasterize_glyph(self: *Self, options: GlyphRasterOptions) anyerror!void {
            const font_key = FontSourceWithIndex{
                .source = options.font,
                .index = options.font_index,
            };
            const face: *FT.Face = try self.get_face(font_key, options.current_ticks);
            const special = FaceSpecialData.from_generic(face.generic.data);
            var dest = options.raster_dest.change_corner(.BOT_LEFT);
            const i_stride = dest.signed_row_stride_in_bytes();
            const render_flags = options.render_mode;
            const bytes_left_in_pixel = dest.bytes_per_pixel;
            if (render_flags.has_enum(.GREY_1_BIT)) {
                if (bytes_left_in_pixel < 1) return error.GLYPH_RASTERIZER_TARGET_RAN_OUT_OF_BYTES_IN_PIXEL;
                const target = FT.Bitmap{
                    .buffer = dest.first_byte_of_first_pixel,
                    .num_grays = 1,
                    .palette = null,
                    .palette_mode = .NONE,
                    .pitch = @intCast(i_stride),
                    .pixel_mode = .MONO,
                    .rows = @intCast(dest.pixel_height),
                    .width = @intCast(dest.pixel_width),
                };
                try self.lib.outline_get_bitmap(&face.glyph.?.outline, &target);
                bytes_left_in_pixel -= 1;
                dest.first_byte_of_first_pixel += 1;
            }
            if (render_flags.has_enum(.GREY_8_BIT) or render_flags.has_enum(.GREY_8_BIT_NO_AA)) {
                if (bytes_left_in_pixel < 1) return error.GLYPH_RASTERIZER_TARGET_RAN_OUT_OF_BYTES_IN_PIXEL;
                const target = FT.Bitmap{
                    .buffer = dest.first_byte_of_first_pixel,
                    .num_grays = 256,
                    .palette = null,
                    .palette_mode = .NONE,
                    .pitch = @intCast(i_stride),
                    .pixel_mode = .GRAY,
                    .rows = @intCast(dest.pixel_height),
                    .width = @intCast(dest.pixel_width),
                };git
                try self.lib.outline_get_bitmap(&face.glyph.?.outline, &target);
                bytes_left_in_pixel -= 1;
                dest.first_byte_of_first_pixel += 1;
            }
            if (render_flags.has_enum(.SDF_8_BIT) or render_flags.has_enum(.PSDF_8_BIT)) {
                if (bytes_left_in_pixel < 1) return error.GLYPH_RASTERIZER_TARGET_RAN_OUT_OF_BYTES_IN_PIXEL;
                if (special.px_translated_x != 0 or special.px_translated_y != 0) {
                    if (special.px_translated_x == math.minInt(i16) or special.px_translated_x == math.maxInt(i16) or special.px_translated_y == math.minInt(i16) or special.px_translated_y == math.maxInt(i16)) {
                        // we cannot simply un-translate because it might have been clamped, we have to reload the entire glyph.
                        const load_flags = try set_face_settings(face, options.to_size_opts());
                        try face.load_glyph(options.glyph, load_flags);
                    } else {
                        face.glyph.?.outline.translate((@as(FT.IntPos, @intCast(special.px_translated_x)) << 6), (@as(FT.IntPos, @intCast(special.px_translated_y)) << 6));
                    }
                }
                const spread: FT.Int = @intCast(options.sdf_spread_distance);
                const fliy_y: FT.IntBool = .FALSE;
                try self.lib.property_set("sdf", "spread", &spread);
                try self.lib.property_set("bsdf", "spread", &spread);
                try self.lib.property_set("sdf", "flip_y", &fliy_y);
                try self.lib.property_set("bsdf", "flip_y", &fliy_y);
                face.glyph.?.render(.SDF);

                const bmp = face.glyph.?.bitmap;
                const src_ptr: [*]const u8 = bmp.buffer.?;
                const src_height: u32 = @intCast(bmp.rows);
                const src_width: u32 = @intCast(bmp.width);
                const src_stride_bytes: u32 = @intCast(@abs(bmp.pitch));

                const copy_w = @min(src_width, dest.pixel_width);
                const copy_h = @min(src_height, dest.pixel_height);
                const dest_stride_bytes = dest.row_stride_in_bytes();

                dest = dest.change_corner(.TOP_LEFT);

                var y: u32 = 0;
                var src_row: [*]const u8 = if (bmp.pitch >= 0)
                    src_ptr
                else
                    src_ptr + ((src_height - 1) * @as(u32, @intCast(-bmp.pitch)));
                var dst_row: [*]u8 = dest.first_byte_of_first_pixel;
                while (y < copy_h) : (y += 1) {
                    if (dest.bytes_per_pixel == 1) {
                        @memcpy(dst_row[0..copy_w], src_row[0..copy_w]);
                    } else {
                        var x: u32 = 0;
                        var dst_px: [*]u8 = dst_row;
                        var src_px: [*]const u8 = src_row;
                        while (x < copy_w) : (x += 1) {
                            dst_px[0] = src_px[0];
                            dst_px += dest.bytes_per_pixel;
                            src_px += 1;
                        }
                    }
                    if (bmp.pitch >= 0) {
                        src_row += src_stride_bytes;
                    } else {
                        src_row -= src_stride_bytes;
                    }
                    if (dest.y_direction_of_dest == .Y_INCREASES_UPWARD) {
                        dst_row -= dest_stride_bytes;
                    } else {
                        dst_row += dest_stride_bytes;
                    }
                }
                bytes_left_in_pixel -= 1;
                dest.first_byte_of_first_pixel += 1;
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
                        if (current_ticks - kv.val.last_used_ticks > self.eviction_settings.ticks_before_eviction) {
                            try kv.val.face.done();
                            if (kv.val.allocated_bytes.not_null()) {
                                self.alloc.free_bytes(kv.val.allocated_bytes.to_non_null(), kv.val.allocated_bytes_len, {});
                            }
                            self.font_cache.delete_key(kv.key);
                        }
                    }
                }
            }
        }
    };
}
