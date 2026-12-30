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
    if (build.is_test) {
        _ = @import("./Vec2_Tests.zig");
    }
}

const std = @import("std");
const math = std.math;
const assert = std.debug.assert;
const build = @import("builtin");

const Root = @import("./_root.zig");
const ShapeWinding = Root.CommonTypes.ShapeWinding;
const Assert = Root.Assert;
const MathX = Root.Math;
const SDL3 = Root.SDL3;
const Common = Root.CommonTypes;
const Types = Root.Types;
const AABB2 = Root.AABB2;
const Matrix = Root.Matrix;
const Vec3Module = Root.Vec3;
const Utils = Root.Utils;

const assert_is_float = Assert.assert_is_float;
const assert_with_reason = Assert.assert_with_reason;
const num_cast = Root.Cast.num_cast;
const real_cast = Root.Cast.real_cast;

pub const PerpendicularZero = Common.PerpendicularZero;
pub const NormalizeZero = Common.NormalizeZero;
pub const ShouldTranslate = Common.ShouldTranslate;

pub const Axis = enum(u1) {
    X = 0,
    Y = 1,

    pub fn opposite(self: Axis) Axis {
        return @fromBackingInt(@intCast(@backingInt(self) ^ @as(u1, 1)));
    }
    pub fn OPPOSITE(comptime self: Axis) Axis {
        switch (comptime self) {
            .X => return .Y,
            .Y => return .X,
        }
    }
};

pub const AspectRatio = enum(u1) {
    RATIO_X_TO_Y_IS,
    RATIO_Y_TO_X_IS,
};

pub fn Vec2(comptime T: type) type {
    return extern struct {
        const Self = @This();
        const AABB = AABB2.define_aabb2_type(T);
        const Vec3 = Vec3Module.define_vec3_type(T, 2);
        const IS_FLOAT = switch (T) {
            f16, f32, f64, f80, f128, c_longdouble => true,
            else => false,
        };
        const IS_INT = switch (T) {
            i8, i16, i32, i64, i128, isize, u8, u16, u32, u64, u128, usize, c_short, c_int, c_long, c_longlong, c_char, c_ushort, c_uint, c_ulong, c_ulonglong => true,
            else => false,
        };
        const IS_LARGE_INT = switch (T) {
            i64, i128, isize, u64, u128, usize, c_longlong, c_ulonglong => true,
            else => false,
        };
        pub const F = if (IS_FLOAT) T else if (IS_LARGE_INT) f64 else f32;

        x: T = 0,
        y: T = 0,

        pub const VEC: type = @Vector(LEN, T);
        pub const LEN = 2;
        pub const ZERO = Self{ .x = 0, .y = 0 };
        pub const ONE = Self{ .x = 1, .y = 1 };
        pub const TWO = Self{ .x = 2, .y = 2 };
        pub const MIN = Self{ .x = MIN_T, .y = MIN_T };
        pub const MAX = Self{ .x = MAX_T, .y = MAX_T };
        pub const FILLED_WITH_2 = Self{ .x = 2, .y = 2 };
        pub const MIN_T = if (IS_FLOAT) -math.inf(T) else math.minInt(T);
        pub const MAX_T = if (IS_FLOAT) math.inf(T) else math.maxInt(T);
        pub const INF = MAX;

        pub fn new(x: T, y: T) Self {
            return Self{ .x = x, .y = y };
        }
        pub fn new_splat(val: T) Self {
            return Self{ .x = val, .y = val };
        }
        pub fn new_any(x: anytype, y: anytype) Self {
            return Self{ .x = num_cast(x, T), .y = num_cast(y, T) };
        }
        pub fn new_splat_any(val: anytype) Self {
            return new_splat(num_cast(val, T));
        }
        pub fn new_from_aspect_ratio(comptime ASPECT_RATIO_MODE: AspectRatio, ratio: T, comptime KNOWN_AXIS: Axis, known_axis_size: T) Self {
            const other_axis: T = switch (comptime KNOWN_AXIS) {
                .X => switch (comptime ASPECT_RATIO_MODE) {
                    .RATIO_X_TO_Y_IS => known_axis_size / ratio,
                    .RATIO_Y_TO_X_IS => known_axis_size * ratio,
                },
                .Y => switch (comptime ASPECT_RATIO_MODE) {
                    .RATIO_Y_TO_X_IS => known_axis_size / ratio,
                    .RATIO_X_TO_Y_IS => known_axis_size * ratio,
                },
            };
            var out: Self = undefined;
            out.set(KNOWN_AXIS, known_axis_size);
            out.set(KNOWN_AXIS.OPPOSITE(), other_axis);
            return out;
        }

        pub inline fn get(self: Self, comptime AXIS: Axis) T {
            return self.to_vec()[@backingInt(AXIS)];
        }
        pub inline fn set(self: *Self, comptime AXIS: Axis, val: T) void {
            var f = self.to_vec();
            f[@backingInt(AXIS)] = val;
            self.* = .from_vec(f);
        }

        pub inline fn to_vec(self: Self) VEC {
            return .{ self.x, self.y };
        }
        pub inline fn from_vec(vec: VEC) Self {
            return .{ .x = vec[0], .y = vec[1] };
        }

        pub fn change_component_type(self: Self, comptime NEW_T: type) Vec2(NEW_T) {
            const V = Vec2(NEW_T);
            return V{ .x = num_cast(self.x, NEW_T), .y = num_cast(self.y, NEW_T) };
        }

        pub fn upgrade_to_vec3_fill_1(self: Self) Vec3 {
            return Vec3{ .x = self.x, .y = self.y, .z = 1 };
        }
        pub fn upgrade_to_vec3_fill_0(self: Self) Vec3 {
            return Vec3{ .x = self.x, .y = self.y, .z = 0 };
        }

        pub fn swizzle(self: Self, new_x: Axis, new_y: Axis) Self {
            const vec = self.to_vec();
            return Self{ .x = vec[@backingInt(new_x)], .y = vec[@backingInt(new_y)] };
        }

        pub fn inverse(self: Self) Self {
            return .from_vec(ONE.to_vec() / self.to_vec());
        }

        pub fn flip_components(self: Self) Self {
            return Self{
                .x = self.y,
                .y = self.x,
            };
        }

        pub fn ceil(self: Self) Self {
            if (IS_INT) return self;
            return .from_vec(@ceil(self.to_vec()));
        }

        pub fn floor(self: Self) Self {
            if (IS_INT) return self;
            return .from_vec(@floor(self.to_vec()));
        }

        pub fn round(self: Self) Self {
            if (IS_INT) return self;
            return .from_vec(@round(self.to_vec()));
        }

        pub fn dot_product(self: Self, other: Self) T {
            const products = self.to_vec() * other.to_vec();
            return @reduce(.Add, products);
        }
        pub inline fn dot(self: Self, other: Self) T {
            return self.dot_product(other);
        }
        pub inline fn dot_product_self(self: Self) T {
            return self.dot_product(self);
        }
        pub inline fn dot_self(self: Self) T {
            return self.dot_product_self();
        }

        pub fn cross_product(self: Self, other: Self) T {
            return (self.x * other.y) - (self.y * other.x);
        }
        pub inline fn cross(self: Self, other: Self) T {
            return self.cross_product(other);
        }

        pub inline fn shoelace_area_step(self: Self, next: Self) T {
            return (next.x - self.x) * (self.y + next.y);
        }

        pub fn add(self: Self, other: Self) Self {
            return .from_vec(self.to_vec() + other.to_vec());
        }

        pub inline fn add_component(self: Self, comptime axis: Axis, val: T) Self {
            var out = self;
            switch (comptime axis) {
                .X => out.x += val,
                .Y => out.y += val,
            }
            return out;
        }

        pub fn subtract(self: Self, other: Self) Self {
            return .from_vec(self.to_vec() - other.to_vec());
        }

        pub inline fn subtract_component(self: Self, comptime axis: Axis, val: T) Self {
            var out = self;
            switch (comptime axis) {
                .X => out.x -= val,
                .Y => out.y -= val,
            }
            return out;
        }

        pub fn multiply(self: Self, other: Self) Self {
            return .from_vec(self.to_vec() * other.to_vec());
        }

        pub inline fn multiply_component(self: Self, comptime axis: Axis, val: T) Self {
            var out = self;
            switch (comptime axis) {
                .X => out.x *= val,
                .Y => out.y *= val,
            }
            return out;
        }

        pub fn divide(self: Self, other: Self) Self {
            assert_with_reason(!@reduce(.Or, other.to_vec() == ZERO.to_vec()), @src(), "cannot divide two vectors when one of the components of the divisor vector is 0, got divisor = {any}", .{other});
            return .from_vec(self.to_vec() / other.to_vec());
        }

        pub inline fn divide_component(self: Self, comptime axis: Axis, val: T) Self {
            var out = self;
            switch (comptime axis) {
                .X => out.x /= val,
                .Y => out.y /= val,
            }
            return out;
        }

        pub fn scale(self: Self, val: anytype) Self {
            const v = real_cast(val);
            const val_vec: @Vector(LEN, @TypeOf(v)) = @splat(val);
            return .from_vec(MathX.upgrade_multiply_out(self.to_vec(), val_vec, VEC));
        }
        pub fn inverse_scale(self: Self, val: anytype) Self {
            if (@TypeOf(val) == bool) {
                assert_with_reason(val != false, @src(), "cannot `inverse_scale()` when the scale value is `false`, (divide by zero)", .{});
            } else {
                assert_with_reason(val != 0, @src(), "cannot `inverse_scale()` when the scale value is 0, (divide by zero)", .{});
            }
            const v = real_cast(val);
            const val_vec: @Vector(LEN, @TypeOf(v)) = @splat(v);
            return .from_vec(MathX.upgrade_divide_out(self.to_vec(), val_vec, VEC));
        }

        pub fn add_scale(self: Self, add_vec: Self, scale_add_vec_by: anytype) Self {
            return self.add(add_vec.scale(scale_add_vec_by));
        }

        pub fn subtract_scale(self: Self, subtract_vec: Self, scale_subtract_vec_by: anytype) Self {
            return self.subtract(subtract_vec.scale(scale_subtract_vec_by));
        }

        pub fn squared(self: Self) Self {
            return .from_vec(self.to_vec() * self.to_vec());
        }

        pub fn component_sum(self: Self) T {
            return @reduce(.Add, self.to_vec());
        }
        pub fn component_mult(self: Self) T {
            return @reduce(.Mul, self.to_vec());
        }

        pub fn distance_to(self: Self, other: Self) T {
            const sum_squares = self.distance_to_squared(other);
            return num_cast(@sqrt(MathX.upgrade_to_float(sum_squares, F)), T);
        }

        pub fn distance_to_squared(self: Self, other: Self) T {
            const delta = other.subtract(self);
            const square = delta.squared();
            return square.component_sum();
        }

        pub fn length(self: Self) T {
            const squared_sum = self.length_squared();
            return num_cast(@sqrt(MathX.upgrade_to_float(squared_sum, F)), T);
        }

        pub fn length_squared(self: Self) T {
            const square = self.squared();
            return square.component_sum();
        }

        pub fn length_using_squares(self_squared: Self) T {
            assert_with_reason(@reduce(.And, self_squared.to_vec() >= ZERO.to_vec()), @src(), "all components of `self_squared` must be positive or zero, got {any}", .{self_squared.to_vec()});
            const sum = self_squared.component_sum();
            return num_cast(@sqrt(MathX.upgrade_to_float(sum, F)), T);
        }

        pub fn normalize(self: Self) Self {
            assert_with_reason(@reduce(.Or, self.to_vec() != ZERO.to_vec()), @src(), "at least one component of `self` must be nonzero, otherwise a it will cause a divide by zero", .{});
            const len = self.length();
            return self.inverse_scale(len);
        }

        pub fn normalize_using_length(self: Self, len: anytype) Self {
            assert_with_reason(len != 0, @src(), "`len` must be nonzero, otherwise a it will cause a divide by zero", .{});
            return self.inverse_scale(len);
        }

        pub fn normalize_using_squares(self: Self, self_squared: Self) Self {
            assert_with_reason(@reduce(.And, self_squared.to_vec() >= ZERO.to_vec()), @src(), "all components of `self_squared` must be positive or zero, got {any}", .{self_squared.to_vec()});
            const sum = self_squared.component_sum();
            const len = num_cast(@sqrt(MathX.upgrade_to_float(sum, F)), T);
            return self.inverse_scale(len);
        }

        pub fn normalize_may_be_zero(self: Self, comptime zero_behavior: NormalizeZero) Self {
            if (@reduce(.And, self.to_vec() == ZERO.to_vec())) {
                @branchHint(.unlikely);
                var out = ZERO;
                if (zero_behavior == .NORM_ZERO_IS_LAST_COMPONENT_1) {
                    out.y = 1;
                }
                return out;
            }
            return self.normalize();
        }
        pub fn normalize_may_be_zero_with_length(self: Self, len: anytype, comptime zero_behavior: NormalizeZero) Self {
            if (self.is_zero()) {
                @branchHint(.unlikely);
                var out = ZERO;
                if (zero_behavior == .NORM_ZERO_IS_LAST_COMPONENT_1) {
                    out.y = 1;
                }
                return out;
            }
            return self.normalize_using_length(len);
        }

        pub fn orthoganal_normal_ccw(self: Self, comptime zero_behavior: PerpendicularZero) Self {
            if (self.is_zero()) {
                @branchHint(.unlikely);
                return .new(0, if (zero_behavior == .PERP_ZERO_IS_ZERO) 0 else 1);
            }
            const len = self.length();
            return self.normalize_using_length(len).perp_ccw();
        }
        pub fn orthoganal_normal_cw(self: Self, comptime zero_behavior: PerpendicularZero) Self {
            if (self.is_zero()) {
                @branchHint(.unlikely);
                return .new(0, if (zero_behavior == .PERP_ZERO_IS_ZERO) 0 else -1);
            }
            const len = self.length();
            return self.normalize_using_length(len).perp_cw();
        }

        pub fn angle_between(self: Self, other: Self, comptime OUT: type) OUT {
            const dot_prod = self.dot_product(other);
            const self_length_squared = self.length_squared();
            const self_length_squared_float = MathX.upgrade_to_float(self_length_squared, F);
            const other_length_squared = other.length_squared();
            const other_length_squared_float = MathX.upgrade_to_float(other_length_squared, F);
            const lengths_multiplied = @sqrt(self_length_squared_float) * @sqrt(other_length_squared_float);
            return num_cast(math.acos(MathX.upgrade_to_float(dot_prod, F) / lengths_multiplied), OUT);
        }

        pub fn angle_between_using_lengths(self: Self, other: Self, len_self: anytype, len_other: anytype, comptime OUT: type) OUT {
            const dot_prod = self.dot_product(other);
            const self_length_float = MathX.upgrade_to_float(len_self, F);
            const other_length_float = MathX.upgrade_to_float(len_other, F);
            const lengths_multiplied = MathX.upgrade_multiply(self_length_float, other_length_float);
            return num_cast(math.acos(MathX.upgrade_divide(MathX.upgrade_to_float(dot_prod, F), lengths_multiplied)), OUT);
        }

        pub fn angle_between_using_norms(self_norm: Self, other_norm: Self, comptime OUT: type) OUT {
            const dot_prod = self_norm.dot_product(other_norm);
            return num_cast(math.acos(MathX.upgrade_to_float(dot_prod, F)), OUT);
        }

        /// Assuming `a` and `b` are vectors from the origin
        /// AND are colinear, return the ratio of the length
        /// of `a` compared to the legnth of `b`
        ///
        /// this equals `a.x / b.x` or `a.y / b.y`
        pub fn colinear_ratio_a_of_b(a: Self, b: Self) T {
            if (b.y != 0) return a.y / b.y;
            if (b.x != 0) return a.x / b.x;
            return 0;
        }

        pub fn perp_ccw(self: Self) Self {
            return Self{ .x = -self.y, .y = self.x };
        }
        pub fn perp_left(self: Self) Self {
            return self.perp_ccw();
        }

        pub fn perp_cw(self: Self) Self {
            return Self{ .x = self.y, .y = -self.x };
        }
        pub fn perp_right(self: Self) Self {
            return self.perp_cw();
        }

        fn lerp_internal(p1: Self, p2: Self, percent: anytype) Self {
            const delta = if (Types.type_is_vector(@TypeOf(percent))) get: {
                const CHILD = @typeInfo(@TypeOf(percent)).vector.child;
                assert_is_float(CHILD, @src());
                break :get percent;
            } else get: {
                assert_is_float(@TypeOf(percent), @src());
                const per = real_cast(percent);
                break :get @as(@Vector(LEN, @TypeOf(per)), @splat(per));
            };
            const nums = MathX.upgrade_3_numbers_for_math(p1.to_vec(), p2.to_vec(), delta);
            const TU = @FieldType(@TypeOf(nums), "a");
            const result = @mulAdd(TU, nums.c, nums.b, @mulAdd(TU, -nums.c, nums.a, nums.a));
            return .from_vec(num_cast(result, VEC));
        }

        pub fn lerp(p1: Self, p2: Self, percent: anytype) Self {
            return lerp_internal(p1, p2, percent);
        }
        pub inline fn linear_interp(p1: Self, p2: Self, percent: anytype) Self {
            return lerp_internal(p1, p2, percent);
        }
        pub fn quadratic_interp(p1: Self, p2: Self, p3: Self, percent: anytype) Self {
            const p12 = lerp_internal(p1, p2, percent);
            const p23 = lerp_internal(p2, p3, percent);
            return lerp_internal(p12, p23, percent);
        }
        pub fn cubic_interp(p1: Self, p2: Self, p3: Self, p4: Self, percent: anytype) Self {
            const p12 = lerp_internal(p1, p2, percent);
            const p23 = lerp_internal(p2, p3, percent);
            const p34 = lerp_internal(p3, p4, percent);
            const p12_23 = lerp_internal(p12, p23, percent);
            const p23_34 = lerp_internal(p23, p34, percent);
            return lerp_internal(p12_23, p23_34, percent);
        }
        pub fn n_bezier_interp(comptime NN: comptime_int, p: [NN]Self, percent: anytype) Self {
            var tmp: [2][NN]Self = .{ p, @splat(Self{}) };
            var curr: usize = 0;
            var next: usize = 1;
            var curr_points: usize = NN;
            var i: usize = undefined;
            var j: usize = undefined;
            while (curr_points > 1) {
                i = 0;
                j = 1;
                while (j < curr_points) {
                    tmp[next][i] = lerp_internal(tmp[curr][i], tmp[curr][j], percent);
                    i = j;
                    j += 1;
                }
                curr_points -= 1;
                curr = curr ^ 1;
                next = next ^ 1;
            }
            return tmp[curr][0];
        }

        pub fn lerp_delta_range(self: Self, other: Self, min_delta: anytype, max_delta: anytype, range_delta: anytype) Self {
            const range = MathX.upgrade_subtract(max_delta, min_delta);
            const range_percent = MathX.upgrade_multiply(range, range_delta);
            const percent = MathX.upgrade_add(min_delta, range_percent);
            return lerp_internal(self, other, percent);
        }

        pub fn lerp_delta_delta(self: Self, other: Self, delta: anytype, delta_delta: anytype) Self {
            const percent = MathX.upgrade_multiply(delta, delta_delta);
            return lerp_internal(self, other, percent);
        }

        pub fn rotate_radians(self: Self, radians: anytype) Self {
            const cos = @cos(radians);
            const sin = @sin(radians);
            return self.rotate_sin_cos(sin, cos);
        }

        pub fn rotate_degrees(self: Self, degrees: T) Self {
            const rads = degrees * math.rad_per_deg;
            const cos = @cos(rads);
            const sin = @sin(rads);
            return self.rotate_sin_cos(sin, cos);
        }

        pub fn rotate_sin_cos(self: Self, sin: T, cos: T) Self {
            return Self{ .x = MathX.upgrade_multiply_out(self.x, cos, T) - MathX.upgrade_multiply_out(self.y, sin, T), .y = MathX.upgrade_multiply_out(self.x, sin, T) + MathX.upgrade_multiply_out(self.y, cos, T) };
        }

        pub inline fn negate(self: Self) Self {
            return Self{ .x = -self.x, .y = -self.y };
        }

        pub inline fn negate_component(self: Self, comptime axis: Axis) Self {
            var out = self;
            switch (comptime axis) {
                .X => out.x = -out.x,
                .Y => out.y = -out.y,
            }
            return out;
        }

        pub inline fn equals(self: Self, other: Self) bool {
            return self.x == other.x and self.y == other.y;
        }

        pub fn approx_equal(self: Self, other: Self) bool {
            return MathX.approx_equal(T, self.x, other.x) and MathX.approx_equal(T, self.y, other.y);
        }
        pub fn approx_equal_with_epsilon(self: Self, other: Self, epsilon: T) bool {
            return MathX.approx_equal_with_epsilon(T, self.x, other.x, epsilon) and MathX.approx_equal_with_epsilon(T, self.y, other.y, epsilon);
        }

        pub fn is_zero(self: Self) bool {
            return self.x == 0 and self.y == 0;
        }
        pub fn non_zero(self: Self) bool {
            return !self.is_zero();
        }
        pub fn reflect(self: Self, reflect_normal: Self) Self {
            const fix_scale = 2 * ((self.x * reflect_normal.x) + (self.y * reflect_normal.y));
            return Self{ .x = self.x - (reflect_normal.x * fix_scale), .y = self.y - (reflect_normal.y * fix_scale) };
        }

        pub fn slope(self: Self) T {
            return self.y / self.x;
        }

        fn cross_3(self: Self, other_a: Self, other_b: Self) T {
            return ((other_b.y - self.y) * (other_a.x - self.x)) - ((other_b.x - self.x) * (other_a.y - self.y));
        }

        pub fn approx_colinear(self: Self, other_a: Self, other_b: Self) bool {
            if (IS_INT) return self.colinear(other_a, other_b);
            const _cross_3 = self.cross_3(other_a, other_b);
            return @abs(_cross_3) <= math.floatEps(T);
        }

        pub fn colinear(self: Self, other_a: Self, other_b: Self) bool {
            const _cross_3 = self.cross_3(other_a, other_b);
            return _cross_3 == 0;
        }

        pub fn approx_orientation(a: Self, b: Self, c: Self) ShapeWinding {
            const _cross_3 = a.cross_3(b, c);
            if (@abs(_cross_3) <= math.floatEpsAt(f32, _cross_3)) return ShapeWinding.COLINEAR;
            if (_cross_3 > 0) return ShapeWinding.WINDING_CW;
            return ShapeWinding.WINDING_CCW;
        }

        pub fn orientation(a: Self, b: Self, c: Self) ShapeWinding {
            const _cross_3 = a.cross_3(b, c);
            if (_cross_3 == 0) return ShapeWinding.COLINEAR;
            if (_cross_3 > 0) return ShapeWinding.WINDING_CW;
            return ShapeWinding.WINDING_CCW;
        }

        pub fn approx_on_segment(self: Self, line_a: Self, line_b: Self) bool {
            if (self.approx_orientation(line_a, line_b) != ShapeWinding.COLINEAR) return false;
            const line_aabb = AABB.from_static_line(line_a, line_b);
            return line_aabb.point_approx_within(self);
        }

        pub fn on_segment(self: Self, line_a: Self, line_b: Self) bool {
            if (self.orientation(line_a, line_b) != ShapeWinding.COLINEAR) return false;
            const line_aabb = AABB.from_static_line(line_a, line_b);
            return line_aabb.point_within(self);
        }

        pub fn rate_required_to_reach_point_at_time(self: Self, point: Self, time: anytype) Self {
            return point.subtract(self).scale(1 / time);
        }

        pub fn rate_required_to_reach_point_inverse_time(self: Self, point: Self, inverse_time: anytype) Self {
            return point.subtract(self).scale(inverse_time);
        }

        pub fn forms_corner_simple(self: Self, other: Self) bool {
            return self.dot(other) <= 0;
        }

        /// Where:
        ///   - `ratio == 0` means the vectors only form a corner if they are perpendicular or point in generally opposite directions
        ///   - `ratio == 1` means the vectors always form a corner even if they are pointing in the exact same direction
        ///   - `ratio == -1` means the vectors only form a corner if they are pointing in exact opposite directions
        pub fn forms_corner_flatness_ratio(self: Self, other: Self, ratio: anytype) bool {
            const dot_threshold = MathX.upgrade_multiply(self.length() * other.length(), @cos(MathX.HALF_PI - (MathX.upgrade_to_float(ratio, f32) * MathX.HALF_PI)));
            return self.dot(other) <= dot_threshold;
        }
        /// Where:
        ///   - `ratio == 0` means the vectors only form a corner if they are perpendicular or point in generally opposite directions
        ///   - `ratio == 1` means the vectors always form a corner even if they are pointing in the exact same direction
        ///   - `ratio == -1` means the vectors only form a corner if they are pointing in exact opposite directions
        pub fn forms_corner_flatness_ratio_using_lengths(self: Self, self_len: T, other: Self, other_len: T, ratio: anytype) bool {
            const dot_threshold = MathX.upgrade_multiply(self_len * other_len, @cos(MathX.HALF_PI - (MathX.upgrade_to_float(ratio, f32) * MathX.HALF_PI)));
            return self.dot(other) <= dot_threshold;
        }
        /// Where:
        ///   - `threshold == 0` means the vectors only form a corner if they are perpendicular or point in generally opposite directions
        ///   - `threshold > 0` means the vectors form a corner if they are perpendicular, point in generally opposite directions, or point in somewhat the same direction but not enough to cross above the threshold (higher numbers allow 'flatter' corners to pass)
        ///   - `threshold < 0` means the vectors only form a corner if they are pointing in opposite directions enough to remain below the threshold (lower numbers require 'sharper' corners to pass)
        pub fn forms_corner_dot_product_threshold(self: Self, other: Self, threshold: anytype) bool {
            return self.dot(other) <= threshold;
        }
        /// Where:
        ///   - `@abs(threshold) == 0` means the vectors only DONT form a corner if they point in EXACTLY the same direction
        ///   - `@abs(threshold) > 0` means the vectors only form a corner if they are perpendicular, point in generally opposite directions, or point in somewhat the same dirction but not enough to fall below the threshold (smaller numbers allow 'flatter' corners to pass)
        pub fn forms_corner_dot_or_cross_product_threshold(self: Self, other: Self, threshold: anytype) bool {
            return self.dot(other) <= threshold or @abs(self.cross(other)) > threshold;
        }
        /// Where:
        ///   - `degrees == 180` means the vectors only DONT form a corner if they are pointing in the exact same direction
        ///   - `degrees == 90` means the vectors only form a corner if they are perpendicular or point in generally opposite directions
        ///   - `degrees == 0` means the vectors only form a corner if they are pointing in exact opposite directions
        ///
        /// degrees are clamped to between 0 and 180
        pub fn forms_corner_less_than_degrees(self: Self, other: Self, degrees: anytype) bool {
            const rads = MathX.DEG_TO_RAD * MathX.clamp(0, degrees, 180);
            const dot_threshold = MathX.upgrade_multiply(self.length() * other.length(), @cos(rads));
            return self.dot(other) <= dot_threshold;
        }
        /// Where:
        ///   - `degrees == 180` means the vectors only DONT form a corner if they are pointing in the exact same direction
        ///   - `degrees == 90` means the vectors only form a corner if they are perpendicular or point in generally opposite directions
        ///   - `degrees == 0` means the vectors only form a corner if they are pointing in exact opposite directions
        ///
        /// degrees are clamped to between 0 and 180
        pub fn forms_corner_less_than_degrees_using_lengths(self: Self, self_len: T, other: Self, other_len: T, degrees: anytype) bool {
            const rads = MathX.DEG_TO_RAD * MathX.clamp(0, degrees, 180);
            const dot_threshold = MathX.upgrade_multiply(self_len * other_len, @cos(rads));
            return self.dot(other) <= dot_threshold;
        }
        /// Where:
        ///   - `radians == PI` means the vectors only DONT form a corner if they are pointing in the exact same direction
        ///   - `radians == HALF_PI` means the vectors only form a corner if they are perpendicular or point in generally opposite directions
        ///   - `radians == 0` means the vectors only form a corner if they are pointing in exact opposite directions
        ///
        /// degrees are clamped to between 0 and PI
        pub fn forms_corner_less_than_radians(self: Self, other: Self, radians: anytype) bool {
            const dot_threshold = MathX.upgrade_multiply(self.length() * other.length(), @cos(radians));
            return self.dot(other) <= dot_threshold;
        }
        /// Where:
        ///   - `radians == PI` means the vectors only DONT form a corner if they are pointing in the exact same direction
        ///   - `radians == HALF_PI` means the vectors only form a corner if they are perpendicular or point in generally opposite directions
        ///   - `radians == 0` means the vectors only form a corner if they are pointing in exact opposite directions
        ///
        /// degrees are clamped to between 0 and PI
        pub fn forms_corner_less_than_radians_using_lengths(self: Self, self_len: T, other: Self, other_len: T, radians: anytype) bool {
            const dot_threshold = MathX.upgrade_multiply(self_len * other_len, @cos(radians));
            return self.dot(other) <= dot_threshold;
        }
        /// Where:
        ///   - `max_cos == -1` means the vectors only DONT form a corner if they are pointing in the exact same direction
        ///   - `max_cos == 0` means the vectors only form a corner if they are perpendicular or point in generally opposite directions
        ///   - `max_cos == 1` means the vectors only form a corner if they are pointing in exact opposite directions
        pub fn forms_corner_less_than_cosine_of_angle_between(self: Self, other: Self, max_cos_of_angle_between: anytype) bool {
            const dot_threshold = MathX.upgrade_multiply(self.length() * other.length(), max_cos_of_angle_between);
            return self.dot(other) <= dot_threshold;
        }
        /// Where:
        ///   - `max_cos == -1` means the vectors only DONT form a corner if they are pointing in the exact same direction
        ///   - `max_cos == 0` means the vectors only form a corner if they are perpendicular or point in generally opposite directions
        ///   - `max_cos == 1` means the vectors only form a corner if they are pointing in exact opposite directions
        pub fn forms_corner_less_than_cosine_of_angle_between_using_lengths(self: Self, self_len: T, other: Self, other_len: T, max_cos_of_angle_between: anytype) bool {
            const dot_threshold = MathX.upgrade_multiply(self_len * other_len, max_cos_of_angle_between);
            return self.dot(other) <= dot_threshold;
        }

        pub const MiterNormsAndOffset = struct {
            corner_to_prev_norm: Self = .ZERO,
            corner_to_next_norm: Self = .ZERO,
            inner_miter_offset_norm: Self = .ZERO,
        };

        pub const MiterResult = struct {
            corner_to_prev_norm: Self = .ZERO,
            corner_to_next_norm: Self = .ZERO,
            inner_miter_offset_norm: Self = .ZERO,
            inner_offset: Self = .ZERO,
            inner_point: Self = .ZERO,
            outer_point: Self = .ZERO,
            infinite: bool = false,

            pub fn new_infinite(norms: MiterNormsAndOffset) MiterResult {
                return MiterResult{
                    .corner_to_next_norm = norms.corner_to_next_norm,
                    .corner_to_prev_norm = norms.corner_to_prev_norm,
                    .inner_miter_offset_norm = norms.inner_miter_offset_norm,
                    .infinite = true,
                };
            }
            pub fn new_infinite_seg_norms_only(corner_to_prev_norm: Self, corner_to_next_norm: Self) MiterResult {
                return MiterResult{
                    .corner_to_next_norm = corner_to_next_norm,
                    .corner_to_prev_norm = corner_to_prev_norm,
                    .inner_miter_offset_norm = corner_to_next_norm,
                    .infinite = true,
                };
            }
        };

        pub fn miter_points_same_line_width(corner: Self, prev_point: Self, next_point: Self, width: anytype) MiterResult {
            const norms = corner.inner_miter_offset_normal_same_line_width(prev_point, next_point);
            return corner.miter_points_same_line_width_using_norms(norms, width);
        }
        pub fn miter_points_same_line_width_using_norms(corner: Self, norms: MiterNormsAndOffset, width: anytype) MiterResult {
            const angle_between_segs = norms.corner_to_prev_norm.angle_between_using_norms(norms.corner_to_next_norm, f32);
            if (angle_between_segs == 0) return MiterResult.new_infinite(norms);
            const miter_length = MathX.upgrade_divide(MathX.upgrade_divide(width, 2.0), @sin(MathX.upgrade_divide(angle_between_segs, 2.0)));
            const miter_offset_inner = norms.inner_miter_offset_norm.scale(miter_length);
            const miter_inner = corner.add(miter_offset_inner);
            const miter_outer = corner.subtract(miter_offset_inner);
            return MiterResult{
                .inner_point = miter_inner,
                .outer_point = miter_outer,
                .inner_offset = miter_offset_inner,
                .inner_offset_norm = norms.inner_miter_offset_norm,
                .corner_to_next_norm = norms.corner_to_next_norm,
                .corner_to_prev_norm = norms.corner_to_prev_norm,
            };
        }
        pub fn miter_outer_points_same_line_width(corner: Self, prev_point: Self, next_point: Self, width: anytype) MiterResult {
            const norms = corner.inner_miter_offset_normal_same_line_width(prev_point, next_point);
            return corner.miter_outer_point_same_line_width_using_norms(norms, width);
        }
        pub fn miter_outer_point_same_line_width_using_norms(corner: Self, norms: MiterNormsAndOffset, width: anytype) MiterResult {
            const angle_between_segs = norms.corner_to_prev_norm.angle_between_using_norms(norms.corner_to_next_norm, f32);
            if (angle_between_segs == 0) return MiterResult.new_infinite(norms);
            const miter_length = MathX.upgrade_divide(MathX.upgrade_divide(width, 2.0), @sin(MathX.upgrade_divide(angle_between_segs, 2.0)));
            const miter_offset_inner = norms.inner_miter_offset_norm.scale(miter_length);
            const miter_outer = corner.subtract(miter_offset_inner);
            return MiterResult{
                .inner_point = .ZERO,
                .outer_point = miter_outer,
                .inner_offset = miter_offset_inner,
                .inner_offset_norm = norms.inner_miter_offset_norm,
                .corner_to_next_norm = norms.corner_to_next_norm,
                .corner_to_prev_norm = norms.corner_to_prev_norm,
            };
        }
        pub fn inner_miter_offset_normal_same_line_width(corner: Self, prev_point: Self, next_point: Self) MiterNormsAndOffset {
            const delta_prev_norm = prev_point.subtract(corner).normalize_may_be_zero(.NORM_ZERO_IS_ZERO);
            const delta_next_norm = next_point.subtract(corner).normalize_may_be_zero(.NORM_ZERO_IS_ZERO);
            const miter_offset_norm_inner = delta_prev_norm.lerp(delta_next_norm, 0.5).normalize_may_be_zero(.NORM_ZERO_IS_ZERO);
            return MiterNormsAndOffset{
                .corner_to_prev_norm = delta_prev_norm,
                .corner_to_next_norm = delta_next_norm,
                .inner_miter_offset_norm = miter_offset_norm_inner,
            };
        }
        pub fn miter_different_widths_no_inner_normal(corner: Self, prev_point: Self, prev_segment_width: anytype, next_point: Self, next_segment_width: anytype) MiterResult {
            const delta_prev_norm = prev_point.subtract(corner).normalize_may_be_zero(.NORM_ZERO_IS_ZERO);
            const delta_next_norm = next_point.subtract(corner).normalize_may_be_zero(.NORM_ZERO_IS_ZERO);
            const angle_between_segs = delta_prev_norm.angle_between_using_norms(delta_next_norm, f32);
            const sin_angle_between = @sin(angle_between_segs);
            if (angle_between_segs == 0) return MiterResult.new_infinite_seg_norms_only(delta_prev_norm, delta_next_norm);
            const len_prev_seg = next_segment_width / sin_angle_between;
            const len_next_seg = prev_segment_width / sin_angle_between;
            const delta_1 = delta_prev_norm.scale(len_prev_seg);
            const delta_2 = delta_next_norm.scale(len_next_seg);
            const inner_offset = delta_1.add(delta_2);
            const inner_point = corner.add(inner_offset);
            const outer_point = corner.subtract(inner_offset);
            return MiterResult{
                .corner_to_prev_norm = delta_prev_norm,
                .corner_to_next_norm = delta_next_norm,
                .inner_offset = inner_offset,
                .inner_point = inner_point,
                .outer_point = outer_point,
            };
        }

        pub fn miter_different_widths_with_inner_normal(corner: Self, prev_point: Self, prev_segment_width: anytype, next_point: Self, next_segment_width: anytype) MiterResult {
            var result = corner.miter_different_widths_no_inner_normal(prev_point, prev_segment_width, next_point, next_segment_width);
            result.inner_miter_offset_norm = result.inner_offset.normalize_may_be_zero(.NORM_ZERO_IS_ZERO);
            return result;
        }

        pub fn apply_transform(self: Self, transform: TransformStep) Self {
            return self.apply_transform_advanced(transform, .PREFORM_TRANSLATIONS);
        }
        pub fn apply_transform_ignore_translate(self: Self, transform: TransformStep) Self {
            return self.apply_transform_advanced(transform, .IGNORE_TRANSLATIONS);
        }
        fn apply_transform_advanced(self: Self, transform: TransformStep, should_translate: ShouldTranslate) Self {
            return switch (transform) {
                .TRANSLATE => |vec| if (should_translate == .PREFORM_TRANSLATIONS) self.add(vec) else self,
                .TRANSLATE_X => |x| if (should_translate == .PREFORM_TRANSLATIONS) Self{ .x = self.x + x, .y = self.y } else self,
                .TRANSLATE_Y => |y| if (should_translate == .PREFORM_TRANSLATIONS) Self{ .x = self.x, .y = self.y + y } else self,
                .SCALE => |vec| self.multiply(vec),
                .SCALE_X => |x| Self{ .x = self.x * x, .y = self.y },
                .SCALE_Y => |y| Self{ .x = self.x, .y = self.y * y },
                .SKEW_X => |ratio| Self{ .x = self.x + (ratio * self.y), .y = self.y },
                .SKEW_Y => |ratio| Self{ .x = self.x, .y = self.y + (ratio * self.x) },
                .ROTATE => |sincos| self.rotate_sin_cos(sincos.sin, sincos.cos),
            };
        }
        pub fn apply_inverse_transform(self: Self, transform: TransformStep) Self {
            return self.apply_inverse_transform_advanced(transform, .PREFORM_TRANSLATIONS);
        }
        pub fn apply_inverse_transform_ignore_translate(self: Self, transform: TransformStep) Self {
            return self.apply_inverse_transform_advanced(transform, .IGNORE_TRANSLATIONS);
        }
        fn apply_inverse_transform_advanced(self: Self, transform: TransformStep, should_translate: ShouldTranslate) Self {
            return switch (transform) {
                .TRANSLATE => |vec| if (should_translate == .PREFORM_TRANSLATIONS) self.subtract(vec) else self,
                .TRANSLATE_X => |x| if (should_translate == .PREFORM_TRANSLATIONS) Self{ .x = self.x - x, .y = self.y } else self,
                .TRANSLATE_Y => |y| if (should_translate == .PREFORM_TRANSLATIONS) Self{ .x = self.x, .y = self.y - y } else self,
                .SCALE => |vec| self.divide(vec),
                .SCALE_X => |x| Self{ .x = self.x / x, .y = self.y },
                .SCALE_Y => |y| Self{ .x = self.x, .y = self.y / y },
                .SKEW_X => |ratio| Self{ .x = self.x + (-ratio * self.y), .y = self.y },
                .SKEW_Y => |ratio| Self{ .x = self.x, .y = self.y + (-ratio * self.x) },
                .ROTATE => |sincos| self.rotate_sin_cos(-sincos.sin, sincos.cos),
            };
        }

        fn apply_complex_transform(self: Self, steps: []const TransformStep) Self {
            return self.apply_complex_transform_advanced(steps, .PREFORM_TRANSLATIONS);
        }
        fn apply_complex_transform_ignore_translate(self: Self, steps: []const TransformStep) Self {
            return self.apply_complex_transform_advanced(steps, .IGNORE_TRANSLATIONS);
        }
        fn apply_complex_transform_advanced(self: Self, steps: []const TransformStep, should_translate: ShouldTranslate) Self {
            var out = self;
            for (0..steps.len) |i| {
                out = out.apply_transform_advanced(steps[i], should_translate);
            }
            return out;
        }
        fn apply_inverse_complex_transform(self: Self, steps: []const TransformStep) Self {
            return self.apply_inverse_complex_transform_advanced(steps, .PREFORM_TRANSLATIONS);
        }
        fn apply_inverse_complex_transform_ignore_translate(self: Self, steps: []const TransformStep) Self {
            return self.apply_inverse_complex_transform_advanced(steps, .IGNORE_TRANSLATIONS);
        }
        fn apply_inverse_complex_transform_advanced(self: Self, steps: []const TransformStep, should_translate: ShouldTranslate) Self {
            var out = self;
            const LAST_STEP = steps.len - 1;
            for (0..steps.len) |i| {
                const ii = LAST_STEP - i;
                out = out.apply_inverse_transform_advanced(steps[ii], should_translate);
            }
            return out;
        }

        pub fn complex_transform_to_affine_matrix(steps: []const TransformStep) Matrix.define_square_NxN_matrix_type(T, 3, .ROW_MAJOR, 0) {
            return complex_transform_to_affine_matrix_advanced(steps, .PREFORM_TRANSLATIONS, T, .ROW_MAJOR, 0);
        }
        pub fn complex_transform_to_affine_matrix_ignore_translations(steps: []const TransformStep) Matrix.define_square_NxN_matrix_type(T, 3, .ROW_MAJOR, 0) {
            return complex_transform_to_affine_matrix_advanced(steps, .IGNORE_TRANSLATIONS, T, .ROW_MAJOR, 0);
        }

        pub fn complex_transform_to_affine_matrix_advanced(steps: []const TransformStep, should_translate: ShouldTranslate, comptime MAT_T: type, comptime MAT_ORDER: Matrix.RowColumnOrder, comptime MAJOR_PAD: comptime_int) Matrix.define_square_NxN_matrix_type(MAT_T, 3, MAT_ORDER, MAJOR_PAD) {
            const MAT = Matrix.define_square_NxN_matrix_type(MAT_T, 3, MAT_ORDER, MAJOR_PAD);
            const LAST_STEP: usize = steps.len - 1;
            var matrix = MAT.IDENTITY;
            for (0..steps.len) |i| {
                const ii = LAST_STEP - i;
                if (should_translate == .IGNORE_TRANSLATIONS and steps[ii].is_translate()) continue;
                matrix = matrix.multiply(steps[ii].to_affine_matrix_advanced(MAT_T, MAT_ORDER, MAJOR_PAD));
            }
            return matrix;
        }

        pub fn complex_transform_to_inverse_affine_matrix(steps: []const TransformStep) Matrix.define_square_NxN_matrix_type(T, 3, .ROW_MAJOR, 0) {
            return complex_transform_to_inverse_affine_matrix_advanced(steps, .PREFORM_TRANSLATIONS, T, .ROW_MAJOR, 0);
        }
        pub fn complex_transform_to_inverse_affine_matrix_ignore_translations(steps: []const TransformStep) Matrix.define_square_NxN_matrix_type(T, 3, .ROW_MAJOR, 0) {
            return complex_transform_to_inverse_affine_matrix_advanced(steps, .IGNORE_TRANSLATIONS, T, .ROW_MAJOR, 0);
        }

        pub fn complex_transform_to_inverse_affine_matrix_advanced(steps: []const TransformStep, should_translate: ShouldTranslate, comptime MAT_T: type, comptime MAT_ORDER: Matrix.RowColumnOrder, comptime MAJOR_PAD: comptime_int) Matrix.define_square_NxN_matrix_type(MAT_T, 3, MAT_ORDER, MAJOR_PAD) {
            const MAT = Matrix.define_square_NxN_matrix_type(MAT_T, 3, MAT_ORDER, MAJOR_PAD);
            var matrix = MAT.IDENTITY;
            for (0..steps.len) |i| {
                if (should_translate == .IGNORE_TRANSLATIONS and steps[i].is_translate()) continue;
                matrix = matrix.multiply(steps[i].to_affine_matrix_advanced(MAT_T, MAT_ORDER, MAJOR_PAD));
            }
            return matrix;
        }

        pub fn as_3x1_matrix_column_fill_1(self: Self) Matrix.define_rectangular_RxC_matrix_type(T, 3, 1, .COLUMN_MAJOR, 0) {
            const raw: [3]T = .{ self.x, self.y, 1 };
            return .new(.{raw});
        }
        pub fn as_1x3_matrix_row_fill_1(self: Self) Matrix.define_rectangular_RxC_matrix_type(T, 1, 3, .ROW_MAJOR, 0) {
            const raw: [3]T = .{ self.x, self.y, 1 };
            return .new(.{raw});
        }
        pub fn as_3x1_matrix_column_fill_0(self: Self) Matrix.define_rectangular_RxC_matrix_type(T, 3, 1, .COLUMN_MAJOR, 0) {
            const raw: [3]T = .{ self.x, self.y, 0 };
            return .new(.{raw});
        }
        pub fn as_1x3_matrix_row_fill_0(self: Self) Matrix.define_rectangular_RxC_matrix_type(T, 1, 3, .ROW_MAJOR, 0) {
            const raw: [3]T = .{ self.x, self.y, 0 };
            return .new(.{raw});
        }

        pub fn apply_affine_matrix_transform(self: Self, matrix: anytype) Self {
            return self.apply_affine_matrix_transform_advanced(matrix, .PREFORM_TRANSLATIONS);
        }
        pub fn apply_affine_matrix_transform_ignore_translations(self: Self, matrix: anytype) Self {
            return self.apply_affine_matrix_transform_advanced(matrix, .IGNORE_TRANSLATIONS);
        }

        fn apply_affine_matrix_transform_advanced(self: Self, matrix: anytype, should_translate: ShouldTranslate) Self {
            const SELF_MAT = Matrix.define_rectangular_RxC_matrix_type(T, 3, 1, .COLUMN_MAJOR, 0);
            const SELF_DEF = SELF_MAT.DEF;
            const self_as_mat = if (should_translate == .PREFORM_TRANSLATIONS) self.as_3x1_matrix_column_fill_1() else self.as_3x1_matrix_column_fill_0();
            const DEF = @TypeOf(matrix).DEF;
            assert_with_reason(DEF.COLS == 3 and DEF.ROWS == 3, @src(), "affine matrix to apply MUST be a 3x3 matrix, got {d}x{d}", .{ DEF.ROWS, DEF.COLS });
            const result = Matrix.Advanced.multiply_matrices(DEF, matrix.mat, SELF_DEF, self_as_mat.mat, T, .COLUMN_MAJOR, 0);
            return Self{ .x = result[0][0], .y = result[0][1] };
        }

        pub const TransformStep = union(TransformKind) {
            TRANSLATE: Self,
            TRANSLATE_X: T,
            TRANSLATE_Y: T,
            SCALE: Self,
            SCALE_X: T,
            SCALE_Y: T,
            SKEW_X: T,
            SKEW_Y: T,
            ROTATE: struct {
                sin: F,
                cos: F,
            },

            pub fn translate(vec: Self) TransformStep {
                return TransformStep{ .TRANSLATE = vec };
            }
            pub fn translate_x(x: T) TransformStep {
                return TransformStep{ .TRANSLATE_X = x };
            }
            pub fn translate_y(y: T) TransformStep {
                return TransformStep{ .TRANSLATE_Y = y };
            }
            pub fn scale(vec: Self) TransformStep {
                return TransformStep{ .SCALE = vec };
            }
            pub fn scale_x(x: T) TransformStep {
                return TransformStep{ .SCALE_X = x };
            }
            pub fn scale_y(y: T) TransformStep {
                return TransformStep{ .SCALE_Y = y };
            }
            pub fn skew_x_ratio(x_ratio_or_tangent_of_angle_from_y_axis: T) TransformStep {
                return TransformStep{ .SKEW_X = x_ratio_or_tangent_of_angle_from_y_axis };
            }
            pub fn skew_y_ratio(y_ratio_or_tangent_of_angle_from_x_axis: T) TransformStep {
                return TransformStep{ .SKEW_Y = y_ratio_or_tangent_of_angle_from_x_axis };
            }
            pub fn skew_x_radians(radians_from_y_axis: T) TransformStep {
                return TransformStep{ .SKEW_X = @tan(radians_from_y_axis) };
            }
            pub fn skew_y_radians(radians_from_x_axis: T) TransformStep {
                return TransformStep{ .SKEW_Y = @tan(radians_from_x_axis) };
            }
            pub fn skew_x_degrees(degrees_from_y_axis: T) TransformStep {
                return TransformStep{ .SKEW_X = @tan(degrees_from_y_axis * MathX.DEG_TO_RAD) };
            }
            pub fn skew_y_degrees(degrees_from_x_axis: T) TransformStep {
                return TransformStep{ .SKEW_Y = @tan(degrees_from_x_axis * MathX.DEG_TO_RAD) };
            }
            pub fn rotate_radians(radians: F) TransformStep {
                return TransformStep{ .ROTATE = .{ .sin = @sin(radians), .cos = @cos(radians) } };
            }
            pub fn rotate_degrees(degrees: F) TransformStep {
                return TransformStep{ .ROTATE = .{ .sin = @sin(degrees * MathX.DEG_TO_RAD), .cos = @cos(degrees * MathX.DEG_TO_RAD) } };
            }
            pub fn rotate_sin_cos(sin: F, cos: F) TransformStep {
                return TransformStep{ .ROTATE = .{ .sin = sin, .cos = cos } };
            }
            pub fn relect_across_origin() TransformStep {
                return TransformStep{ .SCALE = .new(-1, -1) };
            }
            pub fn relect_across_y_axis() TransformStep {
                return TransformStep{ .SCALE_X = -1 };
            }
            pub fn relect_across_x_axis() TransformStep {
                return TransformStep{ .SCALE_Y = -1 };
            }

            pub fn to_affine_matrix(self: TransformStep) Matrix.define_square_NxN_matrix_type(T, 3, .ROW_MAJOR, 0) {
                return self.to_affine_matrix_advanced(T, .PREFORM_TRANSLATIONS, .ROW_MAJOR, 0);
            }
            pub fn to_affine_matrix_ignore_translations(self: TransformStep) Matrix.define_square_NxN_matrix_type(T, 3, .ROW_MAJOR, 0) {
                return self.to_affine_matrix_advanced(T, .IGNORE_TRANSLATIONS, .ROW_MAJOR, 0);
            }

            pub fn to_affine_matrix_advanced(self: TransformStep, comptime MAT_T: type, should_translate: ShouldTranslate, comptime MAT_ORDER: Matrix.RowColumnOrder, comptime MAJOR_PAD: comptime_int) Matrix.define_square_NxN_matrix_type(MAT_T, 3, MAT_ORDER, MAJOR_PAD) {
                const MAT = Matrix.define_square_NxN_matrix_type(MAT_T, 3, MAT_ORDER, MAJOR_PAD);
                const DEF = MAT.DEF;
                var m = MAT.IDENTITY;
                switch (self) {
                    // TRANSLATIONS
                    //
                    // 1 0 x
                    // 0 1 y
                    // 0 0 1
                    .TRANSLATE => |v| {
                        if (should_translate == .PREFORM_TRANSLATIONS) {
                            DEF.set_cell(&m.mat, 0, 2, num_cast(v.x, MAT_T));
                            DEF.set_cell(&m.mat, 1, 2, num_cast(v.y, MAT_T));
                        }
                    },
                    .TRANSLATE_X => |v| {
                        if (should_translate == .PREFORM_TRANSLATIONS) {
                            DEF.set_cell(&m.mat, 0, 2, num_cast(v, MAT_T));
                        }
                    },
                    .TRANSLATE_Y => |v| {
                        if (should_translate == .PREFORM_TRANSLATIONS) {
                            DEF.set_cell(&m.mat, 1, 2, num_cast(v, MAT_T));
                        }
                    },
                    // SCALES
                    //
                    // x 0 0
                    // 0 y 0
                    // 0 0 1
                    .SCALE => |v| {
                        DEF.set_cell(&m.mat, 0, 0, num_cast(v.x, MAT_T));
                        DEF.set_cell(&m.mat, 1, 1, num_cast(v.y, MAT_T));
                    },
                    .SCALE_X => |v| {
                        DEF.set_cell(&m.mat, 0, 0, num_cast(v, MAT_T));
                    },
                    .SCALE_Y => |v| {
                        DEF.set_cell(&m.mat, 1, 1, num_cast(v, MAT_T));
                    },
                    // SHEARS
                    // X away Y  Y away X
                    //
                    //  1 * 0     1 0 0
                    //  0 1 0     * 1 0
                    //  0 0 1     0 0 1
                    .SKEW_X => |v| {
                        DEF.set_cell(&m.mat, 0, 1, num_cast(v, MAT_T));
                    },
                    .SKEW_Y => |v| {
                        DEF.set_cell(&m.mat, 1, 0, num_cast(v, MAT_T));
                    },
                    // ROTATION
                    //
                    //  C -S  0
                    //  S  C  0
                    //  0  0  1
                    .ROTATE => |v| {
                        DEF.set_cell(&m.mat, 0, 0, num_cast(v.cos, MAT_T));
                        DEF.set_cell(&m.mat, 1, 1, num_cast(v.cos, MAT_T));
                        DEF.set_cell(&m.mat, 0, 1, num_cast(-v.sin, MAT_T));
                        DEF.set_cell(&m.mat, 1, 0, num_cast(v.sin, MAT_T));
                    },
                }
                return m;
            }

            pub fn to_inverse_affine_matrix(self: TransformStep) Matrix.define_square_NxN_matrix_type(T, 3, .ROW_MAJOR, 0) {
                return self.to_inverse_affine_matrix_advanced(T, .PREFORM_TRANSLATIONS, .ROW_MAJOR, 0);
            }
            pub fn to_inverse_affine_matrix_ignore_translations(self: TransformStep) Matrix.define_square_NxN_matrix_type(T, 3, .ROW_MAJOR, 0) {
                return self.to_inverse_affine_matrix_advanced(T, .IGNORE_TRANSLATIONS, .ROW_MAJOR, 0);
            }

            pub fn to_inverse_affine_matrix_advanced(self: TransformStep, comptime MAT_T: type, should_translate: ShouldTranslate, comptime MAT_ORDER: Matrix.RowColumnOrder, comptime MAJOR_PAD: comptime_int) Matrix.define_square_NxN_matrix_type(MAT_T, 3, MAT_ORDER, MAJOR_PAD) {
                const MAT = Matrix.define_square_NxN_matrix_type(MAT_T, 3, MAT_ORDER, MAJOR_PAD);
                const DEF = MAT.DEF;
                var m = MAT.IDENTITY;
                switch (self) {
                    // TRANSLATIONS
                    //
                    // 1 0 x
                    // 0 1 y
                    // 0 0 1
                    .TRANSLATE => |v| {
                        if (should_translate == .PREFORM_TRANSLATIONS) {
                            DEF.set_cell(&m.mat, 0, 2, num_cast(-v.x, MAT_T));
                            DEF.set_cell(&m.mat, 1, 2, num_cast(-v.y, MAT_T));
                        }
                    },
                    .TRANSLATE_X => |v| {
                        if (should_translate == .PREFORM_TRANSLATIONS) {
                            DEF.set_cell(&m.mat, 0, 2, num_cast(-v, MAT_T));
                        }
                    },
                    .TRANSLATE_Y => |v| {
                        if (should_translate == .PREFORM_TRANSLATIONS) {
                            DEF.set_cell(&m.mat, 1, 2, num_cast(-v, MAT_T));
                        }
                    },
                    // SCALES
                    //
                    // x 0 0
                    // 0 y 0
                    // 0 0 1
                    .SCALE => |v| {
                        DEF.set_cell(&m.mat, 0, 0, num_cast(1 / v.x, MAT_T));
                        DEF.set_cell(&m.mat, 1, 1, num_cast(1 / v.y, MAT_T));
                    },
                    .SCALE_X => |v| {
                        DEF.set_cell(&m.mat, 0, 0, num_cast(1 / v, MAT_T));
                    },
                    .SCALE_Y => |v| {
                        DEF.set_cell(&m.mat, 1, 1, num_cast(1 / v, MAT_T));
                    },
                    // SHEARS
                    // X away Y  Y away X
                    //
                    //  1 * 0     1 0 0
                    //  0 1 0     * 1 0
                    //  0 0 1     0 0 1
                    .SKEW_X => |v| {
                        DEF.set_cell(&m.mat, 0, 1, num_cast(-v, MAT_T));
                    },
                    .SKEW_Y => |v| {
                        DEF.set_cell(&m.mat, 1, 0, num_cast(-v, MAT_T));
                    },
                    // ROTATION
                    //
                    //  C -S  0
                    //  S  C  0
                    //  0  0  1
                    .ROTATE => |v| {
                        DEF.set_cell(&m.mat, 0, 0, num_cast(v.cos, MAT_T));
                        DEF.set_cell(&m.mat, 1, 1, num_cast(v.cos, MAT_T));
                        DEF.set_cell(&m.mat, 0, 1, num_cast(v.sin, MAT_T));
                        DEF.set_cell(&m.mat, 1, 0, num_cast(-v.sin, MAT_T));
                    },
                }
                return m;
            }
        };
    };
}

pub const TransformKind = enum(u8) {
    TRANSLATE,
    TRANSLATE_X,
    TRANSLATE_Y,
    SCALE,
    SCALE_X,
    SCALE_Y,
    SKEW_X,
    SKEW_Y,
    ROTATE,
};
