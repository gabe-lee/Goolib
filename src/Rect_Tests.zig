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
// 2. Altered source versions must be plainly marked as such, and must not
//    be misrepresented as being the original software.
// 3. This notice may not be removed or altered from any source distribution.

const std = @import("std");
const testing = std.testing;

const Root = @import("./_root.zig");
const Common = Root.CommonTypes;
const Rect2Module = Root.Rect2;
const Vec2Module = Root.Vec2;

const XYOrigin = Common.XYOrigin;

const VI = Vec2Module.Vec2(i32);
const VF = Vec2Module.Vec2(f32);
const VU = Vec2Module.Vec2(u32);
const RectI = Rect2Module.Rect2(i32);
const RectF = Rect2Module.Rect2(f32);
const RectU = Rect2Module.Rect2(u32);
const ExtentI = RectI.ExtentInclusivity;
const ExtentF = RectF.ExtentInclusivity;
const ExtentU = RectU.ExtentInclusivity;

const origins = [_]XYOrigin{ .TOP_LEFT, .TOP_RIGHT, .BOT_LEFT, .BOT_RIGHT };

fn expectVecI(actual: VI, expected: VI) !void {
    try testing.expectEqual(expected.x, actual.x);
    try testing.expectEqual(expected.y, actual.y);
}

fn expectVecF(actual: VF, expected: VF) !void {
    try testing.expectEqual(expected.x, actual.x);
    try testing.expectEqual(expected.y, actual.y);
}

fn expectVecU(actual: VU, expected: VU) !void {
    try testing.expectEqual(expected.x, actual.x);
    try testing.expectEqual(expected.y, actual.y);
}

fn expectRectI(actual: RectI, expected: RectI) !void {
    try expectVecI(actual.pos, expected.pos);
    try expectVecI(actual.size, expected.size);
}

fn expectRectF(actual: RectF, expected: RectF) !void {
    try expectVecF(actual.pos, expected.pos);
    try expectVecF(actual.size, expected.size);
}

const CornerSet = struct {
    tl: VI,
    tr: VI,
    bl: VI,
    br: VI,
};

const CornerCase = struct {
    origin: XYOrigin,
    expected: CornerSet,
};

// RectI pos = (-2, -3), size = (7, 8), extent excluded by unit 1.
// The included coordinate ranges are x = -2..4 and y = -3..4.
const corner_cases = [_]CornerCase{
    .{
        .origin = .TOP_LEFT,
        .expected = .{
            .tl = VI.new(-2, -3),
            .tr = VI.new(4, -3),
            .bl = VI.new(-2, 4),
            .br = VI.new(4, 4),
        },
    },
    .{
        .origin = .TOP_RIGHT,
        .expected = .{
            .tl = VI.new(4, -3),
            .tr = VI.new(-2, -3),
            .bl = VI.new(4, 4),
            .br = VI.new(-2, 4),
        },
    },
    .{
        .origin = .BOT_LEFT,
        .expected = .{
            .tl = VI.new(-2, 4),
            .tr = VI.new(4, 4),
            .bl = VI.new(-2, -3),
            .br = VI.new(4, -3),
        },
    },
    .{
        .origin = .BOT_RIGHT,
        .expected = .{
            .tl = VI.new(4, 4),
            .tr = VI.new(-2, 4),
            .bl = VI.new(4, -3),
            .br = VI.new(-2, -3),
        },
    },
};

test "Rect2 -> boundary corners use pos + size" {
    const rect = RectI.new_xywh(-2, -3, 7, 8);
    try expectVecI(rect.top_left(), VI.new(-2, -3));
    try expectVecI(rect.top_right(), VI.new(5, -3));
    try expectVecI(rect.bot_left(), VI.new(-2, 5));
    try expectVecI(rect.bot_right(), VI.new(5, 5));
}

test "Rect2 -> inclusive corners use exclusive extent shift for every origin" {
    const rect = RectI.new_xywh(-2, -3, 7, 8);
    const extent = comptime ExtentI.extent_excluded_with_unit(1);

    for (corner_cases) |case| {
        const expected = case.expected;
        try expectVecI(rect.top_left_inclusive_with_origin(case.origin, extent), expected.tl);
        try expectVecI(rect.top_right_inclusive_with_origin(case.origin, extent), expected.tr);
        try expectVecI(rect.bot_left_inclusive_with_origin(case.origin, extent), expected.bl);
        try expectVecI(rect.bot_right_inclusive_with_origin(case.origin, extent), expected.br);
    }
}

test "Rect2 -> comptime inclusive corner helpers match runtime helpers" {
    const rect = RectI.new_xywh(-2, -3, 7, 8);
    const extent = comptime ExtentI.extent_excluded_with_unit(1);

    inline for (corner_cases) |case| {
        const expected = case.expected;
        try expectVecI(rect.top_left_inclusive_with_origin_ct(case.origin, extent), expected.tl);
        try expectVecI(rect.top_right_inclusive_with_origin_ct(case.origin, extent), expected.tr);
        try expectVecI(rect.bot_left_inclusive_with_origin_ct(case.origin, extent), expected.bl);
        try expectVecI(rect.bot_right_inclusive_with_origin_ct(case.origin, extent), expected.br);
    }
}

test "Rect2 -> inclusive corners support included and custom excluded extents" {
    const rect = RectF.new_xywh(-1.5, 2.25, 4.0, 6.0);
    const extent_included = comptime ExtentF.extent_included();
    const extent_excluded_half = comptime ExtentF.extent_excluded_with_unit(0.5);

    // Continuous/closed extent: the far boundary at pos + size is included.
    try expectVecF(rect.top_left_inclusive_with_origin(.BOT_LEFT, extent_included), VF.new(-1.5, 8.25));
    try expectVecF(rect.top_right_inclusive_with_origin(.BOT_LEFT, extent_included), VF.new(2.5, 8.25));
    try expectVecF(rect.bot_left_inclusive_with_origin(.BOT_LEFT, extent_included), VF.new(-1.5, 2.25));
    try expectVecF(rect.bot_right_inclusive_with_origin(.BOT_LEFT, extent_included), VF.new(2.5, 2.25));

    // Excluded by a custom unit: the far included point is pos + size - 0.5.
    try expectVecF(rect.top_left_inclusive_with_origin(.BOT_LEFT, extent_excluded_half), VF.new(-1.5, 7.75));
    try expectVecF(rect.top_right_inclusive_with_origin(.BOT_LEFT, extent_excluded_half), VF.new(2.0, 7.75));
    try expectVecF(rect.bot_left_inclusive_with_origin(.BOT_LEFT, extent_excluded_half), VF.new(-1.5, 2.25));
    try expectVecF(rect.bot_right_inclusive_with_origin(.BOT_LEFT, extent_excluded_half), VF.new(2.0, 2.25));
}

test "Rect2 -> inclusive corners handle zero size and unit size" {
    const pos = VI.new(5, -7);

    // With an included extent and zero size, every corner collapses to pos.
    const zero_rect = RectI.new(pos, .ZERO);
    const extent_included = comptime ExtentI.extent_included();
    for (origins) |origin| {
        try expectVecI(zero_rect.top_left_inclusive_with_origin(origin, extent_included), pos);
        try expectVecI(zero_rect.top_right_inclusive_with_origin(origin, extent_included), pos);
        try expectVecI(zero_rect.bot_left_inclusive_with_origin(origin, extent_included), pos);
        try expectVecI(zero_rect.bot_right_inclusive_with_origin(origin, extent_included), pos);
    }

    // With excluded extent unit 1 and size (1, 1), every corner is the single included cell.
    const unit_rect = RectI.new_xywh(5, -7, 1, 1);
    const extent_excluded = comptime ExtentI.extent_excluded_with_unit(1);
    for (origins) |origin| {
        try expectVecI(unit_rect.top_left_inclusive_with_origin(origin, extent_excluded), pos);
        try expectVecI(unit_rect.top_right_inclusive_with_origin(origin, extent_excluded), pos);
        try expectVecI(unit_rect.bot_left_inclusive_with_origin(origin, extent_excluded), pos);
        try expectVecI(unit_rect.bot_right_inclusive_with_origin(origin, extent_excluded), pos);
    }
}

test "Rect2 -> unsigned rect supports inclusive corner helpers" {
    const rect = RectU.new_xywh(2, 5, 4, 3);
    const extent = comptime ExtentU.extent_excluded_with_unit(1);

    try expectVecU(rect.top_left_inclusive_with_origin(.BOT_LEFT, extent), VU.new(2, 7));
    try expectVecU(rect.top_right_inclusive_with_origin(.BOT_LEFT, extent), VU.new(5, 7));
    try expectVecU(rect.bot_left_inclusive_with_origin(.BOT_LEFT, extent), VU.new(2, 5));
    try expectVecU(rect.bot_right_inclusive_with_origin(.BOT_LEFT, extent), VU.new(5, 5));
}

test "Rect2 -> origin conversion matches all origin pairs" {
    const rect = RectI.new_xywh(-2, -3, 7, 8);
    const extent = comptime ExtentI.extent_excluded_with_unit(1);

    // Row = old origin, column = new origin, ordered as `origins`.
    // pos = (-2, -3), size = (7, 8), included max = (4, 4), reflected about (0, 0).
    const expected_positions = [_][4]VI{
        .{ VI.new(-2, -3), VI.new(-4, -3), VI.new(-2, -4), VI.new(-4, -4) },
        .{ VI.new(-4, -3), VI.new(-2, -3), VI.new(-4, -4), VI.new(-2, -4) },
        .{ VI.new(-2, -4), VI.new(-4, -4), VI.new(-2, -3), VI.new(-4, -3) },
        .{ VI.new(-4, -4), VI.new(-2, -4), VI.new(-4, -3), VI.new(-2, -3) },
    };

    for (origins, 0..) |old_origin, old_idx| {
        for (origins, 0..) |new_origin, new_idx| {
            const converted = rect.convert_origin_pos_inclusive(old_origin, new_origin, extent);
            try expectRectI(converted, RectI.new(expected_positions[old_idx][new_idx], rect.size));

            // Converting back must restore the original rect exactly.
            const round_trip = converted.convert_origin_pos_inclusive(new_origin, old_origin, extent);
            try expectRectI(round_trip, rect);
        }
    }
}

test "Rect2 -> origin conversion respects included and fractional excluded extents" {
    const rect = RectF.new_xywh(-1.5, 2.25, 4.0, 6.0);
    const extent_included = comptime ExtentF.extent_included();
    const extent_excluded_half = comptime ExtentF.extent_excluded_with_unit(0.5);

    // BOT_LEFT -> TOP_LEFT: top-left in y-up is (-1.5, 2.25 + 6) and reflects to y = -8.25.
    const included_converted = rect.convert_origin_pos_inclusive(.BOT_LEFT, .TOP_LEFT, extent_included);
    try expectRectF(included_converted, RectF.new_xywh(-1.5, -8.25, 4.0, 6.0));

    // With excluded extent 0.5, the included top row is 7.75 and reflects to y = -7.75.
    const excluded_converted = rect.convert_origin_pos_inclusive(.BOT_LEFT, .TOP_LEFT, extent_excluded_half);
    try expectRectF(excluded_converted, RectF.new_xywh(-1.5, -7.75, 4.0, 6.0));

    // Both variants round-trip.
    try expectRectF(
        included_converted.convert_origin_pos_inclusive(.TOP_LEFT, .BOT_LEFT, extent_included),
        rect,
    );
    try expectRectF(
        excluded_converted.convert_origin_pos_inclusive(.TOP_LEFT, .BOT_LEFT, extent_excluded_half),
        rect,
    );
}

test "Rect2 -> compile-time origin conversion variants match runtime" {
    const rect = RectI.new_xywh(-2, -3, 7, 8);
    const extent = comptime ExtentI.extent_excluded_with_unit(1);

    inline for (origins) |old_origin| {
        for (origins) |new_origin| {
            const expected = rect.convert_origin_pos_inclusive(old_origin, new_origin, extent);
            try expectRectI(rect.convert_origin_pos_inclusive_ct_rt(old_origin, new_origin, extent), expected);
        }
    }

    for (origins) |old_origin| {
        inline for (origins) |new_origin| {
            const expected = rect.convert_origin_pos_inclusive(old_origin, new_origin, extent);
            try expectRectI(rect.convert_origin_pos_inclusive_rt_ct(old_origin, new_origin, extent), expected);
        }
    }

    inline for (origins) |old_origin| {
        inline for (origins) |new_origin| {
            const expected = rect.convert_origin_pos_inclusive(old_origin, new_origin, extent);
            try expectRectI(rect.convert_origin_pos_inclusive_ct(old_origin, new_origin, extent), expected);
        }
    }
}
