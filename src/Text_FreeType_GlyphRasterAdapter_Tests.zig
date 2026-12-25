//! Tests for `Text_FreeType_GlyphRasterAdapter.zig`.
//!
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
const Root = @import("./_root.zig");

const Allocator = std.mem.Allocator;
const Io = std.Io;
const expect = std.testing.expect;
const expectEqual = std.testing.expectEqual;
const expectEqualSlices = std.testing.expectEqualSlices;

const FT = Root.Text.FreeType;
const AdapterModule = Root.Text.GlyphRasterAdapter;
const RasterAdapter = FT.GlyphRasterAdapter.Adapter(.{});
const DataGridModule = Root.DataGrid;
const BitmapFormat = Root.FileFormat.Bitmap;
const Utils = Root.Utils;

const FontSource = AdapterModule.FontSource;
const FontSize = AdapterModule.FontSize;
const GlyphRasterCheckSizeOptions = AdapterModule.GlyphRasterCheckSizeOptions;
const GlyphRasterSizeResult = AdapterModule.GlyphRasterSizeResult;
const RenderMode = AdapterModule.RenderMode;
const RasterDest = AdapterModule.RasterDest;
const GlyphRasterRect = AdapterModule.GlyphRasterRect;
const YDirection = AdapterModule.YDirection;

const FONT_PATH = "vendor/fonts/Lato/Lato-Regular.ttf";
const OUT_DIR = "test_out/Text_FreeType_GlyphRasterizer";
const FONT_SIZE_PX: f32 = 48;

const OUT_DEF = DataGridModule.GridDefinition{
    .LIST_DEF = .{
        .ELEM = u8,
        .OWNERSHIP = .OWNED_ALLOCATED,
    },
    .ROW_COLUMN_ORDER = .ROW_MAJOR,
    .X_ORDER = .LEFT_TO_RIGHT,
    .Y_ORDER = .TOP_TO_BOTTOM,
};
const OutGrid = DataGridModule.DataGrid(OUT_DEF);

const OUT_DEF_ADV = DataGridModule.GridDefinition{
    .LIST_DEF = .{
        .ELEM = [4]u8,
        .OWNERSHIP = .OWNED_ALLOCATED,
    },
    .ROW_COLUMN_ORDER = .ROW_MAJOR,
    .X_ORDER = .LEFT_TO_RIGHT,
    .Y_ORDER = .TOP_TO_BOTTOM,
};
const OutGridAdv = DataGridModule.DataGrid(OUT_DEF_ADV);

const FontInfo = struct {
    a_index: u32,
    b_index: u32,
    space_index: u32,
    num_glyphs: u32,
};

fn font_source() FontSource {
    return FontSource.font_from_path(Utils.File.Path.relative_cwd(FONT_PATH));
}

fn query_font_info(lib: *FT.Library) !FontInfo {
    var face: ?*FT.Face = null;
    try lib.new_face(FONT_PATH, 0, &face);
    const f = face orelse return error.TestUnexpectedResult;
    defer f.done() catch {};
    return FontInfo{
        .a_index = f.get_char_index('A'),
        .b_index = f.get_char_index('B'),
        .space_index = f.get_char_index(' '),
        .num_glyphs = @intCast(f.num_glyphs),
    };
}

fn size_options(glyph: u32, render_mode: RenderMode.Flag) GlyphRasterCheckSizeOptions {
    return .{
        .font = font_source(),
        .glyph = glyph,
        .size = FontSize.pixels_per_em_float(.new_splat(FONT_SIZE_PX)),
        .render_mode = RenderMode.from_enum(render_mode),
    };
}

fn size_options_adv(glyph: u32, render_mode: RenderMode) GlyphRasterCheckSizeOptions {
    return .{
        .font = font_source(),
        .glyph = glyph,
        .size = FontSize.pixels_per_em_float(.new_splat(FONT_SIZE_PX)),
        .render_mode = render_mode,
    };
}

fn require_rect(result: GlyphRasterSizeResult) !GlyphRasterRect {
    return switch (result) {
        .GLYPH_RECT => |rect| rect,
        .MISSING_GLYPH => error.TestUnexpectedResult,
        .GLYPH_IS_NON_RENDERED => error.TestUnexpectedResult,
    };
}

fn expect_size_kind(result: GlyphRasterSizeResult, expected: std.meta.Tag(GlyphRasterSizeResult)) !void {
    try expectEqual(expected, std.meta.activeTag(result));
}

fn dest_for_grid(grid: OutGrid, x: u32, y: u32, width: u32, height: u32, stride_in_pixels: u32) RasterDest {
    return .{
        .first_byte_of_first_pixel = @ptrCast(grid.get_cell_ptr(x, y)),
        .pixel_width = width,
        .pixel_height = height,
        .row_stride_in_pixels = stride_in_pixels,
        .bytes_per_pixel = 1,
        .bits_per_pixel = 8,
        .first_pixel_corner = .TOP_LEFT,
        .y_direction_of_dest = .Y_INCREASES_DOWNWARD,
    };
}

fn dest_for_grid_adv(grid: OutGridAdv, x: u32, y: u32, width: u32, height: u32, stride_in_pixels: u32) RasterDest {
    return .{
        .first_byte_of_first_pixel = @ptrCast(grid.get_cell_ptr(x, y)),
        .pixel_width = width,
        .pixel_height = height,
        .row_stride_in_pixels = stride_in_pixels,
        .bytes_per_pixel = 4,
        .bits_per_pixel = 32,
        .first_pixel_corner = .TOP_LEFT,
        .y_direction_of_dest = .Y_INCREASES_DOWNWARD,
    };
}

fn render_glyph_to_grid(
    adapter: *RasterAdapter,
    alloc: Allocator,
    options: GlyphRasterCheckSizeOptions,
) !OutGrid {
    const rect = try require_rect(try adapter.get_size_for_rasterized_glyph(options));
    try expectEqual(YDirection.Y_INCREASES_UPWARD, rect.rect_y_dir);
    try expect(rect.rect.size.x > 0);
    try expect(rect.rect.size.y > 0);
    const width: u32 = @intCast(rect.rect.size.x);
    const height: u32 = @intCast(rect.rect.size.y);

    var grid: OutGrid = .{};
    grid.discard_and_realloc(width, height, 0, alloc);
    const dest = dest_for_grid(grid, 0, 0, width, height, width);
    try adapter.rasterize_glyph(options.to_raster_options(dest, rect.call_id));
    return grid;
}

fn render_glyph_to_grid_adv(
    adapter: *RasterAdapter,
    alloc: Allocator,
    options: GlyphRasterCheckSizeOptions,
) !OutGridAdv {
    const rect = try require_rect(try adapter.get_size_for_rasterized_glyph(options));
    try expectEqual(YDirection.Y_INCREASES_UPWARD, rect.rect_y_dir);
    try expect(rect.rect.size.x > 0);
    try expect(rect.rect.size.y > 0);
    const width: u32 = @intCast(rect.rect.size.x);
    const height: u32 = @intCast(rect.rect.size.y);

    var grid: OutGridAdv = .{};
    grid.discard_and_realloc(width, height, @splat(0), alloc);
    const dest = dest_for_grid_adv(grid, 0, 0, width, height, width);
    try adapter.rasterize_glyph(options.to_raster_options(dest, rect.call_id));
    return grid;
}

fn save_grid(grid: OutGrid, comptime path: [:0]const u8, alloc: Allocator, io: Io) !void {
    try Io.Dir.cwd().createDirPath(io, OUT_DIR);
    _ = try BitmapFormat.save_bitmap_to_file(
        OUT_DIR ++ "/" ++ path,
        OUT_DEF,
        grid,
        .{ .bits_per_pixel = .BPP_8 },
        .NO_CONVERSION_NEEDED_ALPHA_BECOMES_COLOR_CHANNELS,
        alloc,
        io,
    );
}

fn save_grid_adv(grid: OutGridAdv, comptime path: [:0]const u8, alloc: Allocator, io: Io) !void {
    try Io.Dir.cwd().createDirPath(io, OUT_DIR);
    _ = try BitmapFormat.save_bitmap_to_file(
        OUT_DIR ++ "/" ++ path,
        OUT_DEF_ADV,
        grid,
        .{ .bits_per_pixel = .BPP_32 },
        .NO_CONVERSION_NEEDED_BGRA,
        alloc,
        io,
    );
}

fn grid_cells(grid: OutGrid) []const u8 {
    return grid.cells.zig_slice_entire();
}
fn grid_cells_adv(grid: OutGridAdv) []const [4]u8 {
    return grid.cells.zig_slice_entire();
}

fn count_in_range(grid: OutGrid, comptime pred: fn (u8) bool) usize {
    var count: usize = 0;
    for (grid_cells(grid)) |val| {
        if (pred(val)) count += 1;
    }
    return count;
}
fn count_in_range_adv(grid: OutGridAdv, comptime pred: fn ([4]u8) bool) usize {
    var count: usize = 0;
    for (grid_cells_adv(grid)) |val| {
        if (pred(val)) count += 1;
    }
    return count;
}

fn is_ink(val: u8) bool {
    return val != 0;
}
fn is_antialiased(val: u8) bool {
    return val != 0 and val != 255;
}
fn is_mono(val: u8) bool {
    return val == 0 or val == 255;
}
fn is_ink_adv(val: [4]u8) bool {
    return is_ink(val[0]) or is_ink(val[1]) or is_ink(val[2]) or is_ink(val[3]);
}
fn is_antialiased_adv(val: [4]u8) bool {
    return is_antialiased(val[0]) or is_antialiased(val[1]) or is_antialiased(val[2]) or is_antialiased(val[3]);
}
fn is_mono_adv(val: [4]u8) bool {
    return is_mono(val[0]) or is_mono(val[1]) or is_mono(val[2]) or is_mono(val[3]);
}

test "FreeType GlyphRasterAdapter -> glyph size queries" {
    const alloc = std.heap.smp_allocator;
    const io = std.testing.io;
    var library: ?*FT.Library = null;
    try FT.Library.init(&library);
    const lib = library orelse return error.TestUnexpectedResult;
    defer lib.done() catch {};

    const info = try query_font_info(lib);
    try expect(info.a_index != 0);
    try expect(info.b_index != 0);
    try expect(info.space_index != 0);

    var adapter = RasterAdapter.init_empty(lib, alloc, io);

    const a_rect = try require_rect(try adapter.get_size_for_rasterized_glyph(size_options(info.a_index, .GREY_8_BIT)));
    try expectEqual(YDirection.Y_INCREASES_UPWARD, a_rect.rect_y_dir);
    try expect(a_rect.rect.size.x > 0);
    try expect(a_rect.rect.size.y > 0);
    // 'A' is a cap-height glyph at ~48px and should be taller than it is wide.
    try expect(a_rect.rect.size.y > a_rect.rect.size.x);

    const small_rect = try require_rect(try adapter.get_size_for_rasterized_glyph(.{
        .font = font_source(),
        .glyph = info.a_index,
        .size = FontSize.pixels_per_em_float(.new_splat(16)),
        .render_mode = RenderMode.from_enum(.GREY_8_BIT),
    }));
    try expect(small_rect.rect.size.x < a_rect.rect.size.x);
    try expect(small_rect.rect.size.y < a_rect.rect.size.y);

    // A one-pixel sub-pixel offset should move the reported glyph box by exactly one pixel.
    var sub_pixel_opts = size_options(info.a_index, .GREY_8_BIT);
    sub_pixel_opts.sub_pixel_offset = AdapterModule.PixelOffset.pixel_offset_fixed_26_6(.new(64, 64));
    const sub_pixel_rect = try require_rect(try adapter.get_size_for_rasterized_glyph(sub_pixel_opts));
    try expectEqual(a_rect.rect.pos.x + 1, sub_pixel_rect.rect.pos.x);
    try expectEqual(a_rect.rect.pos.y + 1, sub_pixel_rect.rect.pos.y);
    try expectEqual(a_rect.rect.size.x, sub_pixel_rect.rect.size.x);
    try expectEqual(a_rect.rect.size.y, sub_pixel_rect.rect.size.y);

    // Glyph indexes equal to or larger than `num_glyphs` do not exist.
    try expect_size_kind(try adapter.get_size_for_rasterized_glyph(size_options(info.num_glyphs, .GREY_8_BIT)), .MISSING_GLYPH);
    try expect_size_kind(try adapter.get_size_for_rasterized_glyph(size_options(info.num_glyphs + 100, .GREY_8_BIT)), .MISSING_GLYPH);

    // A space has no outline and should be reported as non-rendered.
    try expect_size_kind(try adapter.get_size_for_rasterized_glyph(size_options(info.space_index, .GREY_8_BIT)), .GLYPH_IS_NON_RENDERED);

    // The control-point bounding box mode is a looser but cheaper estimate.
    const LooseRasterAdapter = FT.GlyphRasterAdapter.Adapter(.{ .TIGHTER_BOUNDING_BOXES = false });
    var loose_adapter = LooseRasterAdapter.init_empty(lib, alloc, io);
    const loose_rect = try require_rect(try loose_adapter.get_size_for_rasterized_glyph(size_options(info.a_index, .GREY_8_BIT)));
    try expect(loose_rect.rect.size.x >= a_rect.rect.size.x);
    try expect(loose_rect.rect.size.y >= a_rect.rect.size.y);

    // Tick-based eviction should unload and free faces that have not been used recently.
    const TickRasterAdapter = FT.GlyphRasterAdapter.Adapter(.{ .EVICTION_POLICY = .TICK_BASED_EVICTION });
    var tick_adapter = TickRasterAdapter.init_empty(lib, alloc, io);
    _ = try require_rect(try tick_adapter.get_size_for_rasterized_glyph(size_options(info.b_index, .GREY_8_BIT)));
    try expectEqual(@as(u64, 1), tick_adapter.font_cache.len);
    try tick_adapter.tick_glyph_rasterizer(10_000_000);
    try expectEqual(@as(u64, 0), tick_adapter.font_cache.len);
}

test "FreeType GlyphRasterAdapter -> grey 8-bit raster to DataGrid/BMP" {
    const alloc = std.heap.smp_allocator;
    const io = std.testing.io;
    var library: ?*FT.Library = null;
    try FT.Library.init(&library);
    const lib = library orelse return error.TestUnexpectedResult;
    defer lib.done() catch {};

    const info = try query_font_info(lib);
    var adapter = RasterAdapter.init_empty(lib, alloc, io);

    var grid = try render_glyph_to_grid(&adapter, alloc, size_options(info.a_index, .GREY_8_BIT));
    defer grid.free_if_non_zero(alloc);

    const cell_count = grid_cells(grid).len;
    const ink_count = count_in_range(grid, is_ink);
    const aa_count = count_in_range(grid, is_antialiased);
    try expect(ink_count > 0);
    try expect(ink_count < cell_count);
    // Anti-aliased glyphs should have partial coverage pixels along the contours.
    try expect(aa_count > 0);

    try save_grid(grid, "glyph_A_grey8.bmp", alloc, io);
}

test "FreeType GlyphRasterAdapter -> 1-bit and SDF render modes" {
    const alloc = std.heap.smp_allocator;
    const io = std.testing.io;
    var library: ?*FT.Library = null;
    try FT.Library.init(&library);
    const lib = library orelse return error.TestUnexpectedResult;
    defer lib.done() catch {};

    const info = try query_font_info(lib);
    var adapter = RasterAdapter.init_empty(lib, alloc, io);

    const mono_options = size_options(info.a_index, .GREY_1_BIT);
    const mono_rect = try require_rect(try adapter.get_size_for_rasterized_glyph(mono_options));
    const mono_width: u32 = @intCast(mono_rect.rect.size.x);
    const mono_height: u32 = @intCast(mono_rect.rect.size.y);
    const mono_row_bytes = (mono_width + 7) / 8;
    const mono_bits = try alloc.alloc(u8, mono_row_bytes * mono_height);
    defer alloc.free(mono_bits);
    @memset(mono_bits, 0);
    const mono_dest = RasterDest{
        .first_byte_of_first_pixel = mono_bits.ptr,
        .pixel_width = mono_width,
        .pixel_height = mono_height,
        .row_stride_in_pixels = mono_width,
        .bytes_per_pixel = 1,
        .bits_per_pixel = 1,
        .first_pixel_corner = .TOP_LEFT,
        .y_direction_of_dest = .Y_INCREASES_DOWNWARD,
    };
    try adapter.rasterize_glyph(mono_options.to_raster_options(mono_dest, mono_rect.call_id));

    var mono_grid: OutGrid = .{};
    defer mono_grid.free_if_non_zero(alloc);
    mono_grid.discard_and_realloc(mono_width, mono_height, 0, alloc);
    var mono_ink_bits: usize = 0;
    var padding_bits_clear = true;
    for (0..mono_height) |y| {
        const row = mono_bits[y * mono_row_bytes ..][0..mono_row_bytes];
        for (0..mono_width) |x| {
            const bit: u8 = (row[x >> 3] >> @intCast(7 - (x & 7))) & 1;
            if (bit != 0) mono_ink_bits += 1;
            mono_grid.set_cell(@intCast(x), @intCast(y), if (bit != 0) 255 else 0);
        }
        var padding_x: usize = mono_width;
        while (padding_x < mono_row_bytes * 8) : (padding_x += 1) {
            if (((row[padding_x >> 3] >> @intCast(7 - (padding_x & 7))) & 1) != 0) {
                padding_bits_clear = false;
            }
        }
    }
    try expect(mono_ink_bits > 0);
    try expect(padding_bits_clear);
    try expect(count_in_range(mono_grid, is_ink) > 0);
    try expectEqual(grid_cells(mono_grid).len, count_in_range(mono_grid, is_mono));
    try save_grid(mono_grid, "glyph_A_grey1.bmp", alloc, io);

    var no_aa_grid = try render_glyph_to_grid(&adapter, alloc, size_options(info.a_index, .GREY_8_BIT_NO_AA));
    defer no_aa_grid.free_if_non_zero(alloc);
    try expect(count_in_range(no_aa_grid, is_ink) > 0);
    try expectEqual(grid_cells(no_aa_grid).len, count_in_range(no_aa_grid, is_mono));
    try save_grid(no_aa_grid, "glyph_A_grey8_no_aa.bmp", alloc, io);

    var sdf_grid = try render_glyph_to_grid(&adapter, alloc, size_options(info.a_index, .SDF_8_BIT));
    defer sdf_grid.free_if_non_zero(alloc);
    var min_val: u8 = 255;
    var max_val: u8 = 0;
    for (grid_cells(sdf_grid)) |val| {
        min_val = @min(min_val, val);
        max_val = @max(max_val, val);
    }
    // The SDF should contain both inside (above the zero-isoline) and outside samples.
    try expect(min_val < 128);
    try expect(max_val > 128);
    try save_grid(sdf_grid, "glyph_A_sdf8.bmp", alloc, io);
}

test "FreeType GlyphRasterAdapter -> Dual rendering" {
    const alloc = std.heap.smp_allocator;
    const io = std.testing.io;
    var library: ?*FT.Library = null;
    try FT.Library.init(&library);
    const lib = library orelse return error.TestUnexpectedResult;
    defer lib.done() catch {};

    const info = try query_font_info(lib);
    var adapter = RasterAdapter.init_empty(lib, alloc, io);

    var dual_grid = try render_glyph_to_grid_adv(&adapter, alloc, size_options_adv(info.a_index, RenderMode.from_enums(&.{ .SDF_8_BIT, .GREY_8_BIT })));
    defer dual_grid.free_if_non_zero(alloc);
    try expect(count_in_range_adv(dual_grid, is_ink_adv) > 0);
    try expect(count_in_range_adv(dual_grid, is_antialiased_adv) > 0);
    try save_grid_adv(dual_grid, "glyph_A_grey1_sdf.bmp", alloc, io);
}

test "FreeType GlyphRasterAdapter -> glyph sheet through DataGrid regions" {
    const alloc = std.heap.smp_allocator;
    const io = std.testing.io;
    var library: ?*FT.Library = null;
    try FT.Library.init(&library);
    const lib = library orelse return error.TestUnexpectedResult;
    defer lib.done() catch {};

    var adapter = RasterAdapter.init_empty(lib, alloc, io);

    const CHARS = [_]u32{ 'A', 'B', 'c', 'g', '&', 'W' };
    const GAP: u32 = 6;
    const MARGIN: u32 = 4;

    var glyph_indices: [CHARS.len]u32 = undefined;
    for (CHARS, 0..) |char, i| {
        glyph_indices[i] = try resolve_char_index(lib, char);
    }

    var rects: [CHARS.len]GlyphRasterRect = undefined;
    var sheet_width: u32 = MARGIN;
    var sheet_height: u32 = 0;
    for (glyph_indices, 0..) |glyph, i| {
        rects[i] = try require_rect(try adapter.get_size_for_rasterized_glyph(size_options(glyph, .GREY_8_BIT)));
        sheet_width += @as(u32, @intCast(rects[i].rect.size.x)) + GAP;
        sheet_height = @max(sheet_height, @as(u32, @intCast(rects[i].rect.size.y)));
    }
    sheet_width -= GAP;
    sheet_width += MARGIN;
    sheet_height += 2 * MARGIN;

    var sheet: OutGrid = .{};
    defer sheet.free_if_non_zero(alloc);
    sheet.discard_and_realloc(sheet_width, sheet_height, 0, alloc);

    var x: u32 = MARGIN;
    for (glyph_indices, 0..) |glyph, i| {
        const w: u32 = @intCast(rects[i].rect.size.x);
        const h: u32 = @intCast(rects[i].rect.size.y);
        const dest = dest_for_grid(sheet, x, MARGIN, w, h, sheet_width);
        try adapter.rasterize_glyph(size_options(glyph, .GREY_8_BIT).to_raster_options(dest, rects[i].call_id));
        x += w + GAP;
    }

    try expect(count_in_range(sheet, is_ink) > 0);
    try save_grid(sheet, "glyph_sheet_grey8.bmp", alloc, io);
}

fn resolve_char_index(lib: *FT.Library, char: u32) !u32 {
    var face: ?*FT.Face = null;
    try lib.new_face(FONT_PATH, 0, &face);
    const f = face orelse return error.TestUnexpectedResult;
    defer f.done() catch {};
    return f.get_char_index(char);
}

test "FreeType GlyphRasterAdapter -> sized glyphs are not stale when rasterized" {
    const alloc = std.heap.smp_allocator;
    const io = std.testing.io;
    var library: ?*FT.Library = null;
    try FT.Library.init(&library);
    const lib = library orelse return error.TestUnexpectedResult;
    defer lib.done() catch {};

    const info = try query_font_info(lib);
    var adapter = RasterAdapter.init_empty(lib, alloc, io);

    // Size 'A' and 'B' first, leaving 'B' loaded in the face. Rasterizing 'A' afterwards must reload 'A'
    // rather than reusing the face's current (B) glyph.
    const a_opts = size_options(info.a_index, .GREY_8_BIT);
    const b_opts = size_options(info.b_index, .GREY_8_BIT);
    _ = try require_rect(try adapter.get_size_for_rasterized_glyph(a_opts));
    _ = try require_rect(try adapter.get_size_for_rasterized_glyph(b_opts));

    var a_after_b = try render_glyph_to_grid(&adapter, alloc, a_opts);
    defer a_after_b.free_if_non_zero(alloc);
    var b_grid = try render_glyph_to_grid(&adapter, alloc, b_opts);
    defer b_grid.free_if_non_zero(alloc);
    var a_fresh = try render_glyph_to_grid(&adapter, alloc, a_opts);
    defer a_fresh.free_if_non_zero(alloc);

    try expect(!std.mem.eql(u8, grid_cells(a_after_b), grid_cells(b_grid)));
    try expectEqualSlices(u8, grid_cells(a_fresh), grid_cells(a_after_b));
}
