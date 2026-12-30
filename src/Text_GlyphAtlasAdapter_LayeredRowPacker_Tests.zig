//! Tests for `Text_GlyphAtlasAdapter_LayeredRowPacker.zig`.
//!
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

const Root = @import("./_root.zig");
const AtlasModule = Root.Text.GlyphAtlasAdapter.LayeredRowPackedGlyphAtlasModule;
const GlyphRasterKey = AtlasModule.GlyphRasterKey;
const FontSize = AtlasModule.FontSize;
const FontSource = AtlasModule.FontSource;
const YDirection = AtlasModule.YDirection;
const XYOrigin = Root.CommonTypes.XYOrigin;

const Rect = Root.Rect2.Rect2(u32);
const RasterRect = Root.Rect2.Rect2(i32);

const expect = std.testing.expect;
const expectEqual = std.testing.expectEqual;
const expectError = std.testing.expectError;

const TEST_FONT_DATA = "Goolib dummy test font bytes";

fn test_font_source() FontSource {
    return FontSource.font_from_bytes(TEST_FONT_DATA[0..]);
}

fn test_glyph_key(glyph: u32) GlyphRasterKey {
    return GlyphRasterKey{
        .font = test_font_source(),
        .glyph = glyph,
        .size = FontSize.pixels_per_em_float(.new_splat(@as(f32, 16))),
    };
}

fn expect_rect_equal(actual: anytype, expected: anytype) !void {
    try expectEqual(expected.pos.x, actual.pos.x);
    try expectEqual(expected.pos.y, actual.pos.y);
    try expectEqual(expected.size.x, actual.size.x);
    try expectEqual(expected.size.y, actual.size.y);
}

fn strictly_overlaps(a: anytype, b: @TypeOf(a)) bool {
    return a.pos.x < b.pos.x + b.size.x and b.pos.x < a.pos.x + a.size.x and
        a.pos.y < b.pos.y + b.size.y and b.pos.y < a.pos.y + a.size.y;
}

fn expect_loc_equal(actual: anytype, expected: anytype) !void {
    try expect_rect_equal(actual.rect, expected.rect);
    try expectEqual(expected.rect_is_rotated, actual.rect_is_rotated);
    try expectEqual(expected.layer, actual.layer);
    try expectEqual(expected.min_pos_to_pen_pos.x, actual.min_pos_to_pen_pos.x);
    try expectEqual(expected.min_pos_to_pen_pos.y, actual.min_pos_to_pen_pos.y);
}

const BasicAtlas = AtlasModule.LayeredRowPackedGlyphAtlas(.{
    .ATLAS_SIZE_TYPE = u32,
    .OFFSET_SIZE_TYPE = i32,
    .RASTER_SIZE_TYPE = i32,
    .ATLAS_GROW_MODE = .NEVER_ADD_LAYERS,
    .ATLAS_ORIGIN = .TOP_LEFT,
}, .ignore_threshold());

fn init_basic_atlas(atlas: *BasicAtlas, alloc: std.mem.Allocator, region: Rect) void {
    atlas.init(.{
        .atlas_alloc_init = alloc,
        .atlas_hash_map_init_cap = 16,
        .atlas_row_packer_init_cap = 8,
        .atlas_hole_tracker_init_cap = 16,
        .atlas_layer_init_cap = 4,
        .atlas_initial_region = region,
        .atlas_default_height_fit_threshold = .threshold_val(1.0, 1000),
    });
}

const ExtraUserdata = struct {
    tag: u16,
    count: u32,
};

const FeatureAtlas = AtlasModule.LayeredRowPackedGlyphAtlas(.{
    .ATLAS_SIZE_TYPE = u32,
    .OFFSET_SIZE_TYPE = i32,
    .RASTER_SIZE_TYPE = i32,
    .EXTRA_USERDATA_TYPE = ExtraUserdata,
    .GLYPH_STABLE_ID_TYPE = u32,
    .ATLAS_GROW_MODE = .ADD_LAYER_IF_NO_SPACE,
    .ATLAS_ORIGIN = .TOP_LEFT,
}, .custom_threshold(0.9, 4));

fn init_feature_atlas(atlas: *FeatureAtlas, alloc: std.mem.Allocator, region: Rect, row_cap: u16, layer_cap: u8) void {
    atlas.init(.{
        .atlas_alloc_init = alloc,
        .atlas_hash_map_init_cap = 32,
        .atlas_row_packer_init_cap = row_cap,
        .atlas_hole_tracker_init_cap = 32,
        .atlas_layer_init_cap = layer_cap,
        .atlas_initial_region = region,
        .atlas_default_height_fit_threshold = .threshold_val(0.9, 4),
        .stable_id_pool_cap = 16,
    });
}

fn feature_userdata(extra: ExtraUserdata) FeatureAtlas.Userdata {
    return .{
        // The atlas assigns its own stable id on add; this input is ignored.
        .stable_id = 0xFFFF_FFFF,
        .extra = extra,
    };
}

const RotationAtlas = AtlasModule.LayeredRowPackedGlyphAtlas(.{
    .ATLAS_SIZE_TYPE = u32,
    .OFFSET_SIZE_TYPE = i32,
    .RASTER_SIZE_TYPE = i32,
    .GLYPH_ROTATION_MODE = .ALLOW_90_DEGREE_ROTATION,
    .ATLAS_GROW_MODE = .NEVER_ADD_LAYERS,
    .ATLAS_ORIGIN = .TOP_LEFT,
}, .ignore_threshold());

test "LayeredRowPackedGlyphAtlas -> lookup, add, delete workflow" {
    const alloc = std.testing.allocator;
    var atlas: BasicAtlas = undefined;
    init_basic_atlas(&atlas, alloc, Rect.new_xywh(0, 0, 96, 96));
    defer atlas.uninit({});

    const key_a = test_glyph_key(1);
    const key_b = test_glyph_key(2);
    const empty_userdata = BasicAtlas.Userdata{ .stable_id = {}, .extra = {} };

    // 1. Not present yet.
    try expect(atlas.get_existing_glyph_location(key_a) == null);

    // 2. Add with a dummy raster rect.
    const raster_a = RasterRect.new_xywh(2, 3, 10, 12);
    const loc_a = try atlas.add_new_glyph(key_a, raster_a, .Y_INCREASES_DOWNWARD, empty_userdata, {});
    try expect_rect_equal(loc_a.rect, Rect.new_xywh(0, 0, 10, 12));
    try expectEqual(@as(u8, 0), loc_a.layer);
    try expect(!loc_a.rect_is_rotated);
    try expectEqual(@as(i32, -2), loc_a.min_pos_to_pen_pos.x);
    try expectEqual(@as(i32, -3), loc_a.min_pos_to_pen_pos.y);
    try expectEqual(@as(i32, 2), loc_a.get_offset_pen_pos_to_rect_pos().x);
    try expectEqual(@as(i32, 3), loc_a.get_offset_pen_pos_to_rect_pos().y);

    // 1 (again). It is now present and matches what add reported.
    const found_a = atlas.get_existing_glyph_location(key_a) orelse return error.TestUnexpectedResult;
    try expect_loc_equal(found_a, loc_a);

    // A sibling glyph gets packed into the same row directly after key_a.
    const loc_b = try atlas.add_new_glyph(key_b, RasterRect.new_xywh(0, 0, 7, 8), .Y_INCREASES_DOWNWARD, empty_userdata, {});
    try expect_rect_equal(loc_b.rect, Rect.new_xywh(10, 0, 7, 8));

    // 3. Delete key_a and verify only it disappears.
    try atlas.delete_glyph(key_a, {});
    try expect(atlas.get_existing_glyph_location(key_a) == null);
    try expect(atlas.get_existing_glyph_location(key_b) != null);

    // Deleting a glyph that is not present is an error, not a panic.
    try expectError(error.GLYPH_ATLAS_GLYPH_NOT_FOUND, atlas.delete_glyph(key_a, {}));

    // Re-adding key_a reuses the released hole.
    const loc_a_again = try atlas.add_new_glyph(key_a, raster_a, .Y_INCREASES_DOWNWARD, empty_userdata, {});
    try expect_rect_equal(loc_a_again.rect, Rect.new_xywh(0, 0, 10, 12));
    try expect_loc_equal(atlas.get_existing_glyph_location(key_a).?, loc_a_again);

    try atlas.delete_glyph(key_b, {});
    try atlas.delete_glyph(key_a, {});
    try expect(atlas.get_existing_glyph_location(key_a) == null);
    try expect(atlas.get_existing_glyph_location(key_b) == null);
}

test "LayeredRowPackedGlyphAtlas -> userdata can be set and read back" {
    const alloc = std.testing.allocator;
    var atlas: FeatureAtlas = undefined;
    init_feature_atlas(&atlas, alloc, Rect.new_xywh(0, 0, 128, 128), 16, 4);
    defer atlas.uninit({});

    const key = test_glyph_key(42);
    const initial_extra = ExtraUserdata{ .tag = 3, .count = 17 };
    const loc = try atlas.add_new_glyph(
        key,
        RasterRect.new_xywh(4, 5, 12, 14),
        .Y_INCREASES_DOWNWARD,
        feature_userdata(initial_extra),
        {},
    );
    try expectEqual(@as(u32, 0), loc.userdata.stable_id);
    try expectEqual(@as(u16, 3), loc.userdata.extra.tag);
    try expectEqual(@as(u32, 17), loc.userdata.extra.count);

    const looked_up = atlas.get_existing_glyph_location(key) orelse return error.TestUnexpectedResult;
    try expectEqual(@as(u16, 3), looked_up.userdata.extra.tag);
    try expectEqual(@as(u32, 17), looked_up.userdata.extra.count);

    // Update userdata after insertion. `stable_id` must remain unchanged.
    const updated_extra = ExtraUserdata{ .tag = 9, .count = 1234 };
    try atlas.set_userdata(key, .{ .stable_id = 999, .extra = updated_extra });

    const after_set = atlas.get_existing_glyph_location(key) orelse return error.TestUnexpectedResult;
    try expectEqual(@as(u16, 9), after_set.userdata.extra.tag);
    try expectEqual(@as(u32, 1234), after_set.userdata.extra.count);
    try expectEqual(@as(u32, 0), after_set.userdata.stable_id);
    try expect_rect_equal(after_set.rect, loc.rect);

    // Setting userdata on a missing glyph returns an error.
    try expectError(
        error.GLYPH_ATLAS_GLYPH_NOT_FOUND,
        atlas.set_userdata(test_glyph_key(43), .{ .stable_id = 0, .extra = updated_extra }),
    );

    try atlas.delete_glyph(key, {});
    try expect(atlas.get_existing_glyph_location(key) == null);
}

test "LayeredRowPackedGlyphAtlas -> stable ids are unique, preserved, and recycled" {
    const alloc = std.testing.allocator;
    var atlas: FeatureAtlas = undefined;
    init_feature_atlas(&atlas, alloc, Rect.new_xywh(0, 0, 96, 96), 16, 4);
    defer atlas.uninit({});

    const key_a = test_glyph_key(100);
    const key_b = test_glyph_key(101);
    const key_c = test_glyph_key(102);

    const loc_a = try atlas.add_new_glyph(
        key_a,
        RasterRect.new_xywh(0, 0, 10, 10),
        .Y_INCREASES_DOWNWARD,
        feature_userdata(.{ .tag = 1, .count = 1 }),
        {},
    );
    const loc_b = try atlas.add_new_glyph(
        key_b,
        RasterRect.new_xywh(0, 0, 10, 10),
        .Y_INCREASES_DOWNWARD,
        feature_userdata(.{ .tag = 2, .count = 2 }),
        {},
    );
    try expectEqual(@as(u32, 0), loc_a.userdata.stable_id);
    try expectEqual(@as(u32, 1), loc_b.userdata.stable_id);
    try expect(loc_a.userdata.stable_id != loc_b.userdata.stable_id);

    // Setting userdata does not overwrite the stable id.
    try atlas.set_userdata(key_a, .{ .stable_id = 77, .extra = .{ .tag = 5, .count = 6 } });
    const still_a = atlas.get_existing_glyph_location(key_a) orelse return error.TestUnexpectedResult;
    try expectEqual(@as(u32, 0), still_a.userdata.stable_id);
    try expectEqual(@as(u16, 5), still_a.userdata.extra.tag);

    // Delete a non-last id so it goes onto the free list, then re-add.
    try atlas.delete_glyph(key_a, {});
    const loc_c = try atlas.add_new_glyph(
        key_c,
        RasterRect.new_xywh(0, 0, 10, 10),
        .Y_INCREASES_DOWNWARD,
        feature_userdata(.{ .tag = 3, .count = 3 }),
        {},
    );
    try expectEqual(loc_a.userdata.stable_id, loc_c.userdata.stable_id);

    const found_b = atlas.get_existing_glyph_location(key_b) orelse return error.TestUnexpectedResult;
    try expectEqual(loc_b.userdata.stable_id, found_b.userdata.stable_id);

    try atlas.delete_glyph(key_b, {});
    try atlas.delete_glyph(key_c, {});
}

test "LayeredRowPackedGlyphAtlas -> fast paths match normal paths" {
    const alloc = std.testing.allocator;
    var atlas: FeatureAtlas = undefined;
    init_feature_atlas(&atlas, alloc, Rect.new_xywh(0, 0, 128, 96), 16, 4);
    defer atlas.uninit({});

    const key_a = test_glyph_key(200);
    const fast_a = atlas.fast_glyph_key_id(key_a);
    try expect(atlas.get_existing_glyph_location_fast(fast_a) == null);

    const loc_a = try atlas.add_new_glyph_fast(
        fast_a,
        RasterRect.new_xywh(1, 2, 11, 13),
        .Y_INCREASES_DOWNWARD,
        feature_userdata(.{ .tag = 10, .count = 20 }),
        {},
    );
    const found_fast_a = atlas.get_existing_glyph_location_fast(fast_a) orelse return error.TestUnexpectedResult;
    const found_normal_a = atlas.get_existing_glyph_location(key_a) orelse return error.TestUnexpectedResult;
    try expect_loc_equal(found_fast_a, loc_a);
    try expect_loc_equal(found_normal_a, loc_a);
    try expectEqual(@as(u16, 10), found_fast_a.userdata.extra.tag);

    const new_extra = ExtraUserdata{ .tag = 55, .count = 66 };
    try atlas.set_userdata_fast(fast_a, .{ .stable_id = 0, .extra = new_extra });
    const after_set = atlas.get_existing_glyph_location_fast(fast_a) orelse return error.TestUnexpectedResult;
    try expectEqual(@as(u16, 55), after_set.userdata.extra.tag);
    try expectEqual(@as(u32, 66), after_set.userdata.extra.count);
    try expectEqual(loc_a.userdata.stable_id, after_set.userdata.stable_id);

    // Add through the normal path and look it up through the fast path.
    const key_b = test_glyph_key(201);
    const fast_b = atlas.fast_glyph_key_id(key_b);
    const loc_b = try atlas.add_new_glyph(
        key_b,
        RasterRect.new_xywh(0, 0, 9, 7),
        .Y_INCREASES_DOWNWARD,
        feature_userdata(.{ .tag = 11, .count = 21 }),
        {},
    );
    try expect_loc_equal(atlas.get_existing_glyph_location_fast(fast_b).?, loc_b);

    try atlas.delete_glyph_fast(fast_a, {});
    try expect(atlas.get_existing_glyph_location_fast(fast_a) == null);
    try expect(atlas.get_existing_glyph_location(key_a) == null);
    try expectError(error.GLYPH_ATLAS_GLYPH_NOT_FOUND, atlas.delete_glyph_fast(fast_a, {}));

    try atlas.delete_glyph(key_b, {});
    try expect(atlas.get_existing_glyph_location_fast(fast_b) == null);
}

test "LayeredRowPackedGlyphAtlas -> layers grow and failed claims do not leak ids" {
    const alloc = std.testing.allocator;
    var atlas: FeatureAtlas = undefined;
    init_feature_atlas(&atlas, alloc, Rect.new_xywh(0, 0, 20, 20), 8, 4);
    defer atlas.uninit({});

    const key_a = test_glyph_key(300);
    const key_b = test_glyph_key(301);
    const key_huge = test_glyph_key(302);
    const key_c = test_glyph_key(303);

    const loc_a = try atlas.add_new_glyph(
        key_a,
        RasterRect.new_xywh(0, 0, 20, 20),
        .Y_INCREASES_DOWNWARD,
        feature_userdata(.{ .tag = 1, .count = 1 }),
        {},
    );
    try expectEqual(@as(u8, 0), loc_a.layer);
    try expectEqual(@as(u32, 0), loc_a.userdata.stable_id);

    // Layer 0 is full, so this adds and uses layer 1.
    const loc_b = try atlas.add_new_glyph(
        key_b,
        RasterRect.new_xywh(0, 0, 20, 20),
        .Y_INCREASES_DOWNWARD,
        feature_userdata(.{ .tag = 2, .count = 2 }),
        {},
    );
    try expectEqual(@as(u8, 1), loc_b.layer);
    try expectEqual(@as(u32, 1), loc_b.userdata.stable_id);

    // Too big for any layer: claim fails, key is not inserted, stable id is returned.
    try expectError(
        error.GLYPH_ATLAS_FAILED_TO_CLAIM_RECT,
        atlas.add_new_glyph(
            key_huge,
            RasterRect.new_xywh(0, 0, 21, 21),
            .Y_INCREASES_DOWNWARD,
            feature_userdata(.{ .tag = 3, .count = 3 }),
            {},
        ),
    );
    try expect(atlas.get_existing_glyph_location(key_huge) == null);

    // The failed claim must have returned id 2 to the pool, so this gets id 2.
    const loc_c = try atlas.add_new_glyph(
        key_c,
        RasterRect.new_xywh(0, 0, 5, 5),
        .Y_INCREASES_DOWNWARD,
        feature_userdata(.{ .tag = 4, .count = 4 }),
        {},
    );
    try expectEqual(@as(u8, 2), loc_c.layer);
    try expectEqual(@as(u32, 2), loc_c.userdata.stable_id);

    try atlas.delete_glyph(key_a, {});
    try atlas.delete_glyph(key_b, {});
    try atlas.delete_glyph(key_c, {});
}

test "LayeredRowPackedGlyphAtlas -> raster rect y direction converts min_pos_to_pen_pos" {
    const alloc = std.testing.allocator;
    var atlas: BasicAtlas = undefined;
    init_basic_atlas(&atlas, alloc, Rect.new_xywh(0, 0, 96, 96));
    defer atlas.uninit({});

    const empty_userdata = BasicAtlas.Userdata{ .stable_id = {}, .extra = {} };

    // Y increases downward: raster origin matches atlas TOP_LEFT directly.
    const loc_down = try atlas.add_new_glyph(
        test_glyph_key(400),
        RasterRect.new_xywh(2, 3, 10, 12),
        .Y_INCREASES_DOWNWARD,
        empty_userdata,
        {},
    );
    try expectEqual(@as(i32, -2), loc_down.min_pos_to_pen_pos.x);
    try expectEqual(@as(i32, -3), loc_down.min_pos_to_pen_pos.y);

    // Y increases upward: the rect's bottom-left pos must be flipped into the
    // atlas' top-left y-down space. The far extent `pos + size` is exclusive,
    // so the included top edge is `pos.y + size.y - 1 = 12`.
    const loc_up = try atlas.add_new_glyph(
        test_glyph_key(401),
        RasterRect.new_xywh(4, 5, 6, 8),
        .Y_INCREASES_UPWARD,
        empty_userdata,
        {},
    );
    try expectEqual(@as(i32, -4), loc_up.min_pos_to_pen_pos.x);
    try expectEqual(@as(i32, 12), loc_up.min_pos_to_pen_pos.y);

    try expectEqual(XYOrigin.TOP_LEFT, atlas.atlas_origin());
    try atlas.delete_glyph(test_glyph_key(400), {});
    try atlas.delete_glyph(test_glyph_key(401), {});
}

test "LayeredRowPackedGlyphAtlas -> rotated glyph preserves rect and min_pos_to_pen_pos" {
    const alloc = std.testing.allocator;
    var atlas: RotationAtlas = undefined;
    atlas.init(.{
        .atlas_alloc_init = alloc,
        .atlas_hash_map_init_cap = 8,
        .atlas_row_packer_init_cap = 4,
        .atlas_hole_tracker_init_cap = 8,
        .atlas_layer_init_cap = 4,
        .atlas_initial_region = Rect.new_xywh(0, 0, 40, 80),
        .atlas_default_height_fit_threshold = .threshold_val(1.0, 1000),
    });
    defer atlas.uninit({});

    const key = test_glyph_key(500);
    const loc = try atlas.add_new_glyph(
        key,
        RasterRect.new_xywh(5, 7, 80, 40),
        .Y_INCREASES_DOWNWARD,
        .{ .stable_id = {}, .extra = {} },
        {},
    );
    try expect(loc.rect_is_rotated);
    try expect_rect_equal(loc.rect, Rect.new_xywh(0, 0, 40, 80));

    // Rotation is an atlas texture-UV concern only; the pen offset is independent.
    try expectEqual(@as(i32, -5), loc.min_pos_to_pen_pos.x);
    try expectEqual(@as(i32, -7), loc.min_pos_to_pen_pos.y);

    const found = atlas.get_existing_glyph_location(key) orelse return error.TestUnexpectedResult;
    try expect(found.rect_is_rotated);
    try expect_loc_equal(found, loc);

    try atlas.delete_glyph(key, {});
    try expect(atlas.get_existing_glyph_location(key) == null);
}

test "LayeredRowPackedGlyphAtlas -> randomized add/lookup/delete workflow" {
    const alloc = std.testing.allocator;
    var atlas: FeatureAtlas = undefined;
    init_feature_atlas(&atlas, alloc, Rect.new_xywh(0, 0, 64, 64), 64, 8);
    defer atlas.uninit({});

    const KEY_COUNT = 20;
    const keys: [KEY_COUNT]GlyphRasterKey = blk: {
        var out: [KEY_COUNT]GlyphRasterKey = undefined;
        for (&out, 0..) |*key, i| key.* = test_glyph_key(@intCast(600 + i));
        break :blk out;
    };
    const sizes: [KEY_COUNT]RasterRect = blk: {
        var out: [KEY_COUNT]RasterRect = undefined;
        for (&out, 0..) |*rect, i| {
            rect.* = RasterRect.new_xywh(
                @as(i32, @intCast(i % 5)) - 2,
                @as(i32, @intCast(i % 3)) - 1,
                @intCast(3 + (i % 7)),
                @intCast(2 + ((i * 3) % 5)),
            );
        }
        break :blk out;
    };

    var live: [KEY_COUNT]?FeatureAtlas.GlyphLoc = @splat(null);
    var prng = std.Random.DefaultPrng.init(0xC0FFEE);
    const random = prng.random();

    for (0..500) |step| {
        const idx = random.intRangeLessThan(usize, 0, KEY_COUNT);
        const key = keys[idx];

        if (live[idx]) |expected| {
            const found = atlas.get_existing_glyph_location(key) orelse return error.TestUnexpectedResult;
            try expect_loc_equal(found, expected);

            if (step % 5 == 0) {
                const updated = ExtraUserdata{ .tag = @intCast(step & 0xFFFF), .count = @intCast(step) };
                try atlas.set_userdata(key, .{ .stable_id = 0, .extra = updated });
                const after = atlas.get_existing_glyph_location(key) orelse return error.TestUnexpectedResult;
                try expectEqual(updated.tag, after.userdata.extra.tag);
                try expectEqual(updated.count, after.userdata.extra.count);
                try expectEqual(expected.userdata.stable_id, after.userdata.stable_id);
            }

            try atlas.delete_glyph(key, {});
            try expect(atlas.get_existing_glyph_location(key) == null);
            live[idx] = null;
        } else {
            try expect(atlas.get_existing_glyph_location(key) == null);
            const extra = ExtraUserdata{ .tag = @intCast(idx), .count = @intCast(step) };
            const loc = try atlas.add_new_glyph(
                key,
                sizes[idx],
                if ((idx & 1) == 0) .Y_INCREASES_DOWNWARD else .Y_INCREASES_UPWARD,
                feature_userdata(extra),
                {},
            );

            try expect(loc.rect.pos.x >= 0);
            try expect(loc.rect.pos.y >= 0);
            try expect(loc.rect.pos.x + loc.rect.size.x <= 64);
            try expect(loc.rect.pos.y + loc.rect.size.y <= 64);

            for (live, 0..) |maybe_other, other_idx| {
                if (other_idx == idx) continue;
                const other = maybe_other orelse continue;
                if (other.layer != loc.layer) continue;
                try expect(!strictly_overlaps(loc.rect, other.rect));
            }

            const found = atlas.get_existing_glyph_location(key) orelse return error.TestUnexpectedResult;
            try expect_loc_equal(found, loc);
            try expectEqual(extra.tag, loc.userdata.extra.tag);
            try expectEqual(extra.count, loc.userdata.extra.count);
            live[idx] = loc;
        }
    }

    for (live, 0..) |maybe_loc, idx| {
        if (maybe_loc != null) {
            try atlas.delete_glyph(keys[idx], {});
            try expect(atlas.get_existing_glyph_location(keys[idx]) == null);
        }
    }
}

const PassedAllocAtlas = AtlasModule.LayeredRowPackedGlyphAtlas(.{
    .ATLAS_SIZE_TYPE = u32,
    .OFFSET_SIZE_TYPE = i32,
    .RASTER_SIZE_TYPE = i32,
    .ALLOC_SOURCE = .passed_allocator_interface(),
    .LOCK_KIND = .RW_SPIN_LOCK,
    .ATLAS_GROW_MODE = .NEVER_ADD_LAYERS,
    .ATLAS_ORIGIN = .TOP_LEFT,
}, .ignore_threshold());

test "LayeredRowPackedGlyphAtlas -> passed allocator and lock variant workflow" {
    const alloc = std.testing.allocator;
    var atlas: PassedAllocAtlas = undefined;
    atlas.init(.{
        .atlas_alloc_init = alloc,
        .atlas_hash_map_init_cap = 8,
        .atlas_row_packer_init_cap = 4,
        .atlas_hole_tracker_init_cap = 8,
        .atlas_layer_init_cap = 2,
        .atlas_initial_region = Rect.new_xywh(0, 0, 64, 64),
    });
    defer atlas.uninit(alloc);

    const key = test_glyph_key(650);
    const userdata = PassedAllocAtlas.Userdata{ .stable_id = {}, .extra = {} };
    try expect(atlas.get_existing_glyph_location(key) == null);
    const loc = try atlas.add_new_glyph(
        key,
        RasterRect.new_xywh(3, 4, 9, 11),
        .Y_INCREASES_UPWARD,
        userdata,
        alloc,
    );
    try expect_rect_equal(loc.rect, Rect.new_xywh(0, 0, 9, 11));
    try expectEqual(@as(i32, -3), loc.min_pos_to_pen_pos.x);
    try expectEqual(@as(i32, 14), loc.min_pos_to_pen_pos.y);

    const found = atlas.get_existing_glyph_location(key) orelse return error.TestUnexpectedResult;
    try expect_loc_equal(found, loc);
    try atlas.set_userdata(key, userdata);
    try atlas.delete_glyph(key, alloc);
    try expect(atlas.get_existing_glyph_location(key) == null);
}

test "GlyphAtlasAdapter -> passed compliant instance workflow uses fast paths" {
    const alloc = std.testing.allocator;
    const AdapterDef = BasicAtlas.GlyphAtlasSourceTypeDef;
    const AdapterSource = Root.Text.GlyphAtlasAdapter.GlyphAtlasSource(AdapterDef).passed_compliant_instance_ptr(BasicAtlas);
    const Adapter = Root.Text.GlyphAtlasAdapter.GlyphAtlasAdapter(AdapterDef, AdapterSource);

    var atlas: BasicAtlas = undefined;
    init_basic_atlas(&atlas, alloc, Rect.new_xywh(0, 0, 96, 96));
    defer atlas.uninit({});

    var adapter = Adapter{};
    const key = test_glyph_key(700);
    const empty_userdata = BasicAtlas.Userdata{ .stable_id = {}, .extra = {} };

    try expect(adapter.get_existing_glyph_location(key, &atlas) == null);
    const fast = adapter.fast_glyph_key_id(key, &atlas);
    try expect(adapter.get_existing_glyph_location_fast(fast, &atlas) == null);

    const loc = try adapter.add_new_glyph_fast(
        fast,
        RasterRect.new_xywh(1, 2, 8, 9),
        .Y_INCREASES_DOWNWARD,
        empty_userdata,
        &atlas,
        {},
    );
    try expect_rect_equal(loc.rect, Rect.new_xywh(0, 0, 8, 9));
    try expectEqual(@as(i32, -1), loc.min_pos_to_pen_pos.x);
    try expectEqual(@as(i32, -2), loc.min_pos_to_pen_pos.y);

    const found = adapter.get_existing_glyph_location_fast(fast, &atlas) orelse return error.TestUnexpectedResult;
    try expect_loc_equal(found, loc);
    try expect(adapter.get_existing_glyph_location(key, &atlas) != null);

    try adapter.set_userdata(key, empty_userdata, &atlas);
    try adapter.set_userdata_fast(fast, empty_userdata, &atlas);

    try adapter.delete_glyph_fast(fast, &atlas, {});
    try expect(adapter.get_existing_glyph_location_fast(fast, &atlas) == null);
    try expect(adapter.get_existing_glyph_location(key, &atlas) == null);
    try expectEqual(XYOrigin.TOP_LEFT, adapter.atlas_origin(&atlas));
}
