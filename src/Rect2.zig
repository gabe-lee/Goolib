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

comptime {
    if (@import("builtin").is_test) {
        _ = @import("./Rect_Tests.zig");
    }
}

const std = @import("std");
const math = std.math;
const Type = std.lang.Type;
const mem = std.mem;

const Root = @import("./_root.zig");
const Common = Root.CommonTypes;
const num_cast = Root.Cast.num_cast;

const XYOrigin = Common.XYOrigin;
const YDir = Common.YDirection;
const XDir = Common.XDirection;

pub fn Rect2(comptime T: type) type {
    return extern struct {
        const T_Rect2 = @This();
        const T_AABB2 = Root.AABB2.define_aabb2_type(T);
        const T_Vec2 = Root.Vec2.Vec2(T);
        const INF = if (@typeInfo(T).int) math.maxInt(T) else math.inf(T);
        const NEG_INF = if (@typeInfo(T).int) math.minInt(T) else -math.inf(T);
        const IS_FLOAT = switch (T) {
            f16, f32, f64, f80, f128, c_longdouble => true,
            else => false,
        };
        const IS_INT = switch (T) {
            i8, i16, i32, i64, i128, isize, u8, u16, u32, u64, u128, usize, c_short, c_int, c_long, c_longlong, c_char, c_ushort, c_uint, c_ulong, c_ulonglong => true,
            else => false,
        };

        pub const ExtentInclusivity = union(enum) {
            /// `pos + size` is outside the rect, and `pos + size - unit` is the maximum point still within the rect
            EXTENT_EXCLUDED: T,
            /// `pos + size` is the maximum point still within the rect
            EXTENT_INCLUDED: void,

            /// `pos + size` is outside the rect, and `pos + size - unit` is the maximum point still within the rect
            pub fn extent_excluded_with_unit(unit: T) ExtentInclusivity {
                return ExtentInclusivity{ .EXTENT_EXCLUDED = unit };
            }
            /// `pos + size` is the maximum point still within the rect
            pub fn extent_included() ExtentInclusivity {
                return ExtentInclusivity{ .EXTENT_INCLUDED = {} };
            }

            pub inline fn inclusive_shift(self: ExtentInclusivity) T {
                return switch (self) {
                    .EXTENT_EXCLUDED => |V| V,
                    .EXTENT_INCLUDED => 0,
                };
            }
            pub inline fn inclusive_shift_vec(self: ExtentInclusivity) T_Vec2 {
                return switch (self) {
                    .EXTENT_EXCLUDED => |V| T_Vec2.new_splat(V),
                    .EXTENT_INCLUDED => .ZERO,
                };
            }
            pub inline fn inclusive_shift_ct(comptime self: ExtentInclusivity) T {
                return switch (comptime self) {
                    .EXTENT_EXCLUDED => |V| V,
                    .EXTENT_INCLUDED => 0,
                };
            }
            pub inline fn inclusive_shift_vec_ct(comptime self: ExtentInclusivity) T_Vec2 {
                return switch (comptime self) {
                    .EXTENT_EXCLUDED => |V| comptime T_Vec2.new_splat(V),
                    .EXTENT_INCLUDED => .ZERO,
                };
            }
        };

        pos: T_Vec2 = .{},
        size: T_Vec2 = .{},

        pub fn new_xywh(x: T, y: T, w: T, h: T) T_Rect2 {
            return T_Rect2{ .pos = .new(x, y), .size = .new(w, h) };
        }
        pub fn new(pos: T_Vec2, size: T_Vec2) T_Rect2 {
            return T_Rect2{ .pos = pos, .size = size };
        }

        pub fn overlaps(self: T_Rect2, other: T_Rect2) bool {
            return self.to_aabb2().overlaps(other.to_aabb2());
        }

        pub fn approx_overlaps(self: T_Rect2, other: T_Rect2) bool {
            return self.to_aabb2().approx_overlaps(other.to_aabb2());
        }

        /// Assumes coordinate plane origin is .TOP_LEFT
        ///
        /// Returns `pos`
        pub fn top_left(self: T_Rect2) T_Vec2 {
            return self.pos;
        }
        /// Gives the top-left position included in the rect, given the specified `origin` and `extent` inclusivity
        pub fn top_left_inclusive_with_origin(self: T_Rect2, origin: XYOrigin, comptime extent: ExtentInclusivity) T_Vec2 {
            return switch (origin) {
                .TOP_LEFT => self.pos,
                .BOT_LEFT => self.pos.add_component(.Y, self.size.y - extent.inclusive_shift_ct()),
                .TOP_RIGHT => self.pos.add_component(.X, self.size.x - extent.inclusive_shift_ct()),
                .BOT_RIGHT => self.pos.add(self.size).subtract(extent.inclusive_shift_vec_ct()),
            };
        }
        /// Gives the top-left position included in the rect, given the specified `origin` and `extent` inclusivity
        pub inline fn top_left_inclusive_with_origin_ct(self: T_Rect2, comptime origin: XYOrigin, comptime extent: ExtentInclusivity) T_Vec2 {
            return switch (comptime origin) {
                .TOP_LEFT => self.pos,
                .BOT_LEFT => self.pos.add_component(.Y, self.size.y - extent.inclusive_shift_ct()),
                .TOP_RIGHT => self.pos.add_component(.X, self.size.x - extent.inclusive_shift_ct()),
                .BOT_RIGHT => self.pos.add(self.size).subtract(extent.inclusive_shift_vec_ct()),
            };
        }
        /// Assumes coordinate plane origin is .TOP_LEFT
        ///
        /// Returns `x = pos.x + size.x`
        pub fn top_right(self: T_Rect2) T_Vec2 {
            return T_Vec2{
                .x = self.pos.x + self.size.x,
                .y = self.pos.y,
            };
        }
        /// Gives the top-right position included in the rect, given the specified `origin` and `extent` inclusivity
        pub fn top_right_inclusive_with_origin(self: T_Rect2, origin: XYOrigin, comptime extent: ExtentInclusivity) T_Vec2 {
            return switch (origin) {
                .TOP_LEFT => self.pos.add_component(.X, self.size.x - extent.inclusive_shift_ct()),
                .BOT_LEFT => self.pos.add(self.size).subtract(extent.inclusive_shift_vec_ct()),
                .TOP_RIGHT => self.pos,
                .BOT_RIGHT => self.pos.add_component(.Y, self.size.y - extent.inclusive_shift_ct()),
            };
        }
        /// Gives the top-right position included in the rect, given the specified `origin` and `extent` inclusivity
        pub inline fn top_right_inclusive_with_origin_ct(self: T_Rect2, comptime origin: XYOrigin, comptime extent: ExtentInclusivity) T_Vec2 {
            return switch (comptime origin) {
                .TOP_LEFT => self.pos.add_component(.X, self.size.x - extent.inclusive_shift_ct()),
                .BOT_LEFT => self.pos.add(self.size).subtract(extent.inclusive_shift_vec_ct()),
                .TOP_RIGHT => self.pos,
                .BOT_RIGHT => self.pos.add_component(.Y, self.size.y - extent.inclusive_shift_ct()),
            };
        }
        /// Assumes coordinate plane origin is .TOP_LEFT
        ///
        /// Returns `y = pos.y + size.y`
        pub fn bot_left(self: T_Rect2) T_Vec2 {
            return T_Vec2{
                .x = self.pos.x,
                .y = self.pos.y + self.size.y,
            };
        }
        /// Gives the bot-left position included in the rect, given the specified `origin` and `extent` inclusivity
        pub fn bot_left_inclusive_with_origin(self: T_Rect2, origin: XYOrigin, comptime extent: ExtentInclusivity) T_Vec2 {
            return switch (origin) {
                .TOP_LEFT => self.pos.add_component(.Y, self.size.y - extent.inclusive_shift_ct()),
                .BOT_LEFT => self.pos,
                .TOP_RIGHT => self.pos.add(self.size).subtract(extent.inclusive_shift_vec_ct()),
                .BOT_RIGHT => self.pos.add_component(.X, self.size.x - extent.inclusive_shift_ct()),
            };
        }
        /// Gives the bot-left position included in the rect, given the specified `origin` and `extent` inclusivity
        pub inline fn bot_left_inclusive_with_origin_ct(self: T_Rect2, comptime origin: XYOrigin, comptime extent: ExtentInclusivity) T_Vec2 {
            return switch (comptime origin) {
                .TOP_LEFT => self.pos.add_component(.Y, self.size.y - extent.inclusive_shift_ct()),
                .BOT_LEFT => self.pos,
                .TOP_RIGHT => self.pos.add(self.size).subtract(extent.inclusive_shift_vec_ct()),
                .BOT_RIGHT => self.pos.add_component(.X, self.size.x - extent.inclusive_shift_ct()),
            };
        }
        /// Assumes coordinate plane origin is .TOP_LEFT
        ///
        /// Returns `x = pos.x + size.x` and `y = pos.y + size.y`
        pub fn bot_right(self: T_Rect2) T_Vec2 {
            return self.pos.add(self.size);
        }
        /// Gives the bot-right position included in the rect, given the specified `origin` and `extent` inclusivity
        pub fn bot_right_inclusive_with_origin(self: T_Rect2, origin: XYOrigin, comptime extent: ExtentInclusivity) T_Vec2 {
            return switch (origin) {
                .TOP_LEFT => self.pos.add(self.size).subtract(extent.inclusive_shift_vec_ct()),
                .BOT_LEFT => self.pos.add_component(.X, self.size.x - extent.inclusive_shift_ct()),
                .TOP_RIGHT => self.pos.add_component(.Y, self.size.y - extent.inclusive_shift_ct()),
                .BOT_RIGHT => self.pos,
            };
        }
        /// Gives the bot-right position included in the rect, given the specified `origin` and `extent` inclusivity
        pub inline fn bot_right_inclusive_with_origin_ct(self: T_Rect2, comptime origin: XYOrigin, comptime extent: ExtentInclusivity) T_Vec2 {
            return switch (comptime origin) {
                .TOP_LEFT => self.pos.add(self.size).subtract(extent.inclusive_shift_vec_ct()),
                .BOT_LEFT => self.pos.add_component(.X, self.size.x - extent.inclusive_shift_ct()),
                .TOP_RIGHT => self.pos.add_component(.Y, self.size.y - extent.inclusive_shift_ct()),
                .BOT_RIGHT => self.pos,
            };
        }

        /// Re-orients the rect with a new origin direction. Assumes both rects are relative to origin (0, 0), 'pos' is always the minimum position included in the rect, and `pos + size`
        /// is included/excluded from the rect depending on the setting of `extent` (and the unit value if it is excluded)
        pub fn convert_origin_pos_inclusive(self: T_Rect2, old_origin: XYOrigin, new_origin: XYOrigin, comptime extent: ExtentInclusivity) T_Rect2 {
            var new_pos = switch (new_origin) {
                .TOP_LEFT => self.top_left_inclusive_with_origin(old_origin, extent),
                .BOT_LEFT => self.bot_left_inclusive_with_origin(old_origin, extent),
                .TOP_RIGHT => self.top_right_inclusive_with_origin(old_origin, extent),
                .BOT_RIGHT => self.bot_right_inclusive_with_origin(old_origin, extent),
            };
            const old_y = old_origin.y_dir();
            const old_x = old_origin.x_dir();
            const new_y = new_origin.y_dir();
            const new_x = new_origin.x_dir();
            if (old_y != new_y) {
                new_pos.y = -new_pos.y;
            }
            if (old_x != new_x) {
                new_pos.x = -new_pos.x;
            }
            return T_Rect2{
                .pos = new_pos,
                .size = self.size,
            };
        }
        /// Re-orients the rect with a new origin direction. Assumes both rects are relative to origin (0, 0), 'pos' is always the minimum position included in the rect, and `pos + size`
        /// is included/excluded from the rect depending on the setting of `extent` (and the unit value if it is excluded)
        pub fn convert_origin_pos_inclusive_ct_rt(self: T_Rect2, comptime old_origin: XYOrigin, new_origin: XYOrigin, comptime extent: ExtentInclusivity) T_Rect2 {
            var new_pos = switch (new_origin) {
                .TOP_LEFT => self.top_left_inclusive_with_origin_ct(old_origin, extent),
                .BOT_LEFT => self.bot_left_inclusive_with_origin_ct(old_origin, extent),
                .TOP_RIGHT => self.top_right_inclusive_with_origin_ct(old_origin, extent),
                .BOT_RIGHT => self.bot_right_inclusive_with_origin_ct(old_origin, extent),
            };
            const old_y = comptime old_origin.y_dir();
            const old_x = comptime old_origin.x_dir();
            const new_y = new_origin.y_dir();
            const new_x = new_origin.x_dir();
            if (old_y != new_y) {
                new_pos.y = -new_pos.y;
            }
            if (old_x != new_x) {
                new_pos.x = -new_pos.x;
            }
            return T_Rect2{
                .pos = new_pos,
                .size = self.size,
            };
        }
        /// Re-orients the rect with a new origin direction. Assumes both rects are relative to origin (0, 0), 'pos' is always the minimum position included in the rect, and `pos + size`
        /// is included/excluded from the rect depending on the setting of `extent` (and the unit value if it is excluded)
        pub fn convert_origin_pos_inclusive_rt_ct(self: T_Rect2, old_origin: XYOrigin, comptime new_origin: XYOrigin, comptime extent: ExtentInclusivity) T_Rect2 {
            var new_pos = switch (comptime new_origin) {
                .TOP_LEFT => self.top_left_inclusive_with_origin(old_origin, extent),
                .BOT_LEFT => self.bot_left_inclusive_with_origin(old_origin, extent),
                .TOP_RIGHT => self.top_right_inclusive_with_origin(old_origin, extent),
                .BOT_RIGHT => self.bot_right_inclusive_with_origin(old_origin, extent),
            };
            const old_y = old_origin.y_dir();
            const old_x = old_origin.x_dir();
            const new_y = comptime new_origin.y_dir();
            const new_x = comptime new_origin.x_dir();
            if (old_y != new_y) {
                new_pos.y = -new_pos.y;
            }
            if (old_x != new_x) {
                new_pos.x = -new_pos.x;
            }
            return T_Rect2{
                .pos = new_pos,
                .size = self.size,
            };
        }
        /// Re-orients the rect with a new origin direction. Assumes both rects are relative to origin (0, 0), 'pos' is always the minimum position included in the rect, and `pos + size`
        /// is included/excluded from the rect depending on the setting of `extent` (and the unit value if it is excluded)
        pub inline fn convert_origin_pos_inclusive_ct(self: T_Rect2, comptime old_origin: XYOrigin, comptime new_origin: XYOrigin, comptime extent: ExtentInclusivity) T_Rect2 {
            var new_pos = switch (comptime new_origin) {
                .TOP_LEFT => self.top_left_inclusive_with_origin_ct(old_origin, extent),
                .BOT_LEFT => self.bot_left_inclusive_with_origin_ct(old_origin, extent),
                .TOP_RIGHT => self.top_right_inclusive_with_origin_ct(old_origin, extent),
                .BOT_RIGHT => self.bot_right_inclusive_with_origin_ct(old_origin, extent),
            };
            const old_y = comptime old_origin.y_dir();
            const old_x = comptime old_origin.x_dir();
            const new_y = comptime new_origin.y_dir();
            const new_x = comptime new_origin.x_dir();
            if (comptime old_y != new_y) {
                new_pos.y = -new_pos.y;
            }
            if (comptime old_x != new_x) {
                new_pos.x = -new_pos.x;
            }
            return T_Rect2{
                .pos = new_pos,
                .size = self.size,
            };
        }

        pub fn overlap_area(self: T_Rect2, other: T_Rect2) ?T_Rect2 {
            const overlap_aabb = self.to_aabb2().overlap_area(other.to_aabb2());
            if (overlap_aabb) |aabb| return aabb.to_rect2();
            return null;
        }

        pub fn overlap_area_guaranteed(self: T_Rect2, other: T_Rect2) T_Rect2 {
            return self.to_aabb2().overlap_area_graranteed(other.to_aabb2()).to_rect2();
        }

        pub fn point_within(self: T_Rect2, point: T_Vec2) bool {
            return self.to_aabb2().point_within(point);
        }

        pub fn all_points_within(self: T_Rect2, points: []const T_Vec2) bool {
            return self.to_aabb2().all_points_within(points);
        }

        pub fn point_approx_within(self: T_Rect2, point: T_Vec2) bool {
            return self.to_aabb2().point_approx_within(point);
        }

        pub fn equals(self: T_Rect2, other: T_Rect2) bool {
            return self.pos.equals(other.pos) and self.size.equals(other.size);
        }
        pub fn approx_equal(self: T_Rect2, other: T_Rect2) bool {
            return self.pos.approx_equal(other.pos) and self.size.approx_equal(other.size);
        }
        pub fn approx_equal_with_epsilon(self: T_Rect2, other: T_Rect2, epsilon: T) bool {
            return self.pos.approx_equal_with_epsilon(other.pos, epsilon) and self.size.approx_equal(other.size, epsilon);
        }

        pub fn to_aabb2(self: T_Rect2) T_AABB2 {
            return T_AABB2{
                .x_min = self.pos.x,
                .y_min = self.pos.y,
                .x_max = self.pos.x + self.size.x,
                .y_max = self.pos.y + self.size.y,
            };
        }

        pub fn to_new_type(self: T_Rect2, comptime NEW_T: type) Rect2(NEW_T) {
            const R = Rect2(NEW_T);
            return R{
                .pos = .new(num_cast(self.pos.x, NEW_T), num_cast(self.pos.y, NEW_T)),
                .size = .new(num_cast(self.size.x, NEW_T), num_cast(self.size.y, NEW_T)),
            };
        }

        pub fn normalize(self: T_Rect2, max_size: T_Vec2) T_Rect2 {
            return T_Rect2{
                .pos = self.pos.divide(max_size),
                .size = self.size.divide(max_size),
            };
        }
    };
}
