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
const log = std.log;
const mem = std.mem;
const Allocator = std.mem.Allocator;
const math = std.math;

const Root = @import("./_root.zig");
const Assert = Root.Assert;
const Types = Root.Types;
const Utils = Root.Utils;
const Math = Root.Math;
const Pointer = Root.Pointer;
const assert_with_reason = Assert.assert_with_reason;
const assert_unreachable = Assert.assert_unreachable;
const Log2Int = math.Log2Int;
const Log2IntCeil = math.Log2IntCeil;
const PointerInfoFlatChanges = Types.PointerInfoFlatChanges;
const PointerInfoFlat = Types.PointerInfoFlat;
const NativePointerAdvanced = Pointer.NativePointerAdvanced;
const MakePtrDefNoSize = Pointer.MakePtrDefNoSize;
const PowerOf2 = Math.PowerOf2;

comptime {
    if (build.is_test) {
        _ = @import("./Cast_Tests.zig");
    }
}

pub fn ptr_align_cast(in: anytype, comptime OUT: type) OUT {
    return @ptrCast(@alignCast(in));
}

pub fn c_non_opaque_conversions(comptime ZIG_TYPE: type, comptime C_TYPE: type) type {
    assert_with_reason(@sizeOf(ZIG_TYPE) == @sizeOf(C_TYPE), @src(), "Zig wrapper {s} is {d} bytes but C type {s} is {d} bytes", .{ @typeName(ZIG_TYPE), @sizeOf(ZIG_TYPE), @typeName(C_TYPE), @sizeOf(C_TYPE) });
    assert_with_reason(@alignOf(ZIG_TYPE) == @alignOf(C_TYPE), @src(), "Zig wrapper {s} has alignment {d} but C type {s} has alignment {d}", .{ @typeName(ZIG_TYPE), @alignOf(ZIG_TYPE), @typeName(C_TYPE), @alignOf(C_TYPE) });
    const DIRECT_INT = (Types.type_is_enum(ZIG_TYPE) or Types.type_is_packed_struct(ZIG_TYPE) or Types.type_is_packed_union(ZIG_TYPE)) and Types.type_is_int(C_TYPE);
    return struct {
        pub fn to_c(self: ZIG_TYPE) C_TYPE {
            if (comptime DIRECT_INT) {
                return @as(C_TYPE, @intCast(@backingInt(self)));
            } else {
                return @as(*const C_TYPE, @ptrCast(@alignCast(&self))).*;
            }
        }
        pub fn to_c_ptr(self: *ZIG_TYPE) *C_TYPE {
            return @ptrCast(@alignCast(self));
        }
        pub fn to_c_ptr_const(self: *const ZIG_TYPE) *const C_TYPE {
            return @ptrCast(@alignCast(self));
        }
        pub fn to_c_ptr_extern(self: *ZIG_TYPE) [*c]C_TYPE {
            return @ptrCast(@alignCast(self));
        }
        pub fn to_c_ptr_const_extern(self: *const ZIG_TYPE) [*c]const C_TYPE {
            return @ptrCast(@alignCast(self));
        }
        pub fn to_c_ptr_extern_nullable(self: ?*ZIG_TYPE) [*c]C_TYPE {
            return @ptrCast(@alignCast(self));
        }
        pub fn to_c_ptr_const_extern_nullable(self: ?*const ZIG_TYPE) [*c]const C_TYPE {
            return @ptrCast(@alignCast(self));
        }
        pub fn from_c(c_struct: C_TYPE) ZIG_TYPE {
            if (comptime DIRECT_INT) {
                switch (comptime @typeInfo(ZIG_TYPE)) {
                    .@"struct" => |S| {
                        return @fromBackingInt(@as(S.backing_integer.?, @intCast(c_struct)));
                    },
                    .@"union" => |U| {
                        return @fromBackingInt(@as(U.backing_integer.?, @intCast(c_struct)));
                    },
                    .@"enum" => |E| {
                        return @fromBackingInt(@as(E.tag_type, @intCast(c_struct)));
                    },
                    else => unreachable,
                }
            } else {
                return @as(*const ZIG_TYPE, @ptrCast(@alignCast(&c_struct))).*;
            }
        }
        pub fn from_c_ptr(c_ptr: *C_TYPE) *ZIG_TYPE {
            return @ptrCast(@alignCast(c_ptr));
        }
        pub fn from_c_ptr_const(c_ptr: *const C_TYPE) *const ZIG_TYPE {
            return @ptrCast(@alignCast(c_ptr));
        }
        pub fn from_c_ptr_extern(c_ptr: [*c]C_TYPE) ?*ZIG_TYPE {
            return @ptrCast(@alignCast(c_ptr));
        }
        pub fn from_c_ptr_const_extern(c_ptr: [*c]const C_TYPE) ?*const ZIG_TYPE {
            return @ptrCast(@alignCast(c_ptr));
        }
        pub fn from_c_ptr_extern_never_null(c_ptr: [*c]C_TYPE) *ZIG_TYPE {
            return @as(?*ZIG_TYPE, @ptrCast(@alignCast(c_ptr))).?;
        }
        pub fn from_c_ptr_const_extern_never_null(c_ptr: [*c]const C_TYPE) *const ZIG_TYPE {
            return @as(?*ZIG_TYPE, @ptrCast(@alignCast(c_ptr))).?;
        }
    };
}

pub fn c_opaque_conversions(comptime ZIG_TYPE: type, comptime C_TYPE: type) type {
    return struct {
        pub fn to_c_ptr(self: *ZIG_TYPE) *C_TYPE {
            return @ptrCast(@alignCast(self));
        }
        pub fn to_c_ptr_const(self: *const ZIG_TYPE) *const C_TYPE {
            return @ptrCast(@alignCast(self));
        }
        pub fn to_c_ptr_extern(self: *ZIG_TYPE) [*c]C_TYPE {
            return @ptrCast(@alignCast(self));
        }
        pub fn to_c_ptr_const_extern(self: *const ZIG_TYPE) [*c]const C_TYPE {
            return @ptrCast(@alignCast(self));
        }
        pub fn to_c_ptr_extern_nullable(self: ?*ZIG_TYPE) [*c]C_TYPE {
            return @ptrCast(@alignCast(self));
        }
        pub fn to_c_ptr_const_extern_nullable(self: ?*const ZIG_TYPE) [*c]const C_TYPE {
            return @ptrCast(@alignCast(self));
        }
        pub fn from_c_ptr(c_ptr: *C_TYPE) *ZIG_TYPE {
            return @ptrCast(@alignCast(c_ptr));
        }
        pub fn from_c_ptr_const(c_ptr: *const C_TYPE) *const ZIG_TYPE {
            return @ptrCast(@alignCast(c_ptr));
        }
        pub fn from_c_ptr_extern(c_ptr: [*c]C_TYPE) ?*ZIG_TYPE {
            return @ptrCast(@alignCast(c_ptr));
        }
        pub fn from_c_ptr_const_extern(c_ptr: [*c]const C_TYPE) ?*const ZIG_TYPE {
            return @ptrCast(@alignCast(c_ptr));
        }
        pub fn from_c_ptr_extern_never_null(c_ptr: [*c]C_TYPE) *ZIG_TYPE {
            return @as(?*ZIG_TYPE, @ptrCast(@alignCast(c_ptr))).?;
        }
        pub fn from_c_ptr_const_extern_never_null(c_ptr: [*c]const C_TYPE) *const ZIG_TYPE {
            return @as(?*ZIG_TYPE, @ptrCast(@alignCast(c_ptr))).?;
        }
    };
}

pub fn c_enum_conversions(comptime ZIG_TYPE: type, comptime C_TYPE: type) type {
    assert_with_reason(Types.type_is_enum(ZIG_TYPE), @src(), "ZIG_TYPE not an enum", .{});
    assert_with_reason(Types.type_is_int(C_TYPE), @src(), "C_TYPE not an integer", .{});
    return struct {
        pub fn to_c(self: ZIG_TYPE) C_TYPE {
            return @intCast(@backingInt(self));
        }
        pub fn from_c(c_integer: C_TYPE) ZIG_TYPE {
            return @fromBackingInt(@intCast(c_integer));
        }
    };
}
pub fn c_enum_conversions_compat(comptime ZIG_TYPE: type, comptime C_TYPE_INTER: type, comptime C_TYPE_FINAL: type) type {
    assert_with_reason(Types.type_is_enum(ZIG_TYPE), @src(), "ZIG_TYPE not an enum", .{});
    assert_with_reason(Types.type_is_int(C_TYPE_INTER), @src(), "C_TYPE not an integer", .{});
    assert_with_reason(Types.type_is_int(C_TYPE_FINAL), @src(), "C_TYPE not an integer", .{});
    return struct {
        pub fn to_c_inter(self: ZIG_TYPE) C_TYPE_INTER {
            return @intCast(@backingInt(self));
        }
        pub fn from_c_inter(c_integer: C_TYPE_INTER) ZIG_TYPE {
            return @fromBackingInt(@intCast(c_integer));
        }
        pub fn to_c(self: ZIG_TYPE) C_TYPE_FINAL {
            return @intCast(@backingInt(self));
        }
        pub fn from_c(c_integer: C_TYPE_FINAL) ZIG_TYPE {
            return @fromBackingInt(@intCast(@as(C_TYPE_INTER, @intCast(c_integer))));
        }
    };
}

/// Reinterprets the bytes pointed to by `from` as `TO`.
///
/// `from` must always be a pointer:
/// - a single-item, many-item, or C pointer copies the pointed-to value,
/// - a slice copies the entire byte length of the slice.
///
/// To copy the value of a pointer or slice itself, pass a pointer to that
/// pointer or slice (for example `&my_slice`).
fn memcopy_cast_internal(from: anytype, comptime TO: type, comptime ASSERT_SIZE: bool) TO {
    const FROM_PTR = @TypeOf(from);
    const FROM_INFO = @typeInfo(FROM_PTR);
    comptime assert_with_reason(FROM_INFO == .pointer, @src(), "memcopy_cast requires a pointer, got type `{s}`: pass `&value` to copy a value", .{@typeName(FROM_PTR)});
    const P = FROM_INFO.pointer;
    const TO_SIZE = @sizeOf(TO);
    // A slice has a runtime length; every other pointer copies exactly one
    // pointed-to value.
    const FROM_SIZE: usize = switch (P.size) {
        .slice => from.len * @sizeOf(P.child),
        else => @sizeOf(P.child),
    };
    if (ASSERT_SIZE) {
        assert_with_reason(FROM_SIZE == TO_SIZE, @src(), "sizes must be equal, got FROM_SIZE: {d} != TO_SIZE {d}", .{ FROM_SIZE, TO_SIZE });
    }
    const from_bytes: [*]const u8 = @ptrCast(from);
    var to: TO = undefined;
    const to_bytes: [*]u8 = @ptrCast(&to);
    const copy_len = if (comptime ASSERT_SIZE) TO_SIZE else @min(FROM_SIZE, TO_SIZE);
    @memcpy(to_bytes[0..copy_len], from_bytes[0..copy_len]);
    return to;
}
/// Reinterprets the bytes pointed to by `from` as `TO`, requiring that the
/// copied byte length equals `@sizeOf(TO)`.
///
/// `from` must be a pointer. A slice contributes its entire byte length;
/// passing `&value` copies the value itself.
pub inline fn memcopy_cast_same_size(from: anytype, comptime TO: type) TO {
    return memcopy_cast_internal(from, TO, true);
}
/// Reinterprets the bytes pointed to by `from` as `TO`, copying only the
/// smaller of the copied byte length and `@sizeOf(TO)`.
///
/// `from` must be a pointer. A slice contributes its entire byte length;
/// passing `&value` copies the value itself.
pub inline fn memcopy_cast_diff_size(from: anytype, comptime TO: type) TO {
    return memcopy_cast_internal(from, TO, false);
}

pub inline fn bitcast(from: anytype, comptime TO: type) TO {
    return @as(TO, @bitCast(from));
}

pub inline fn real_cast(val: anytype) Types.real_type(@TypeOf(val)) {
    return num_cast(val, Types.real_type(@TypeOf(val)));
}

pub inline fn int_cast_log2(from: anytype, comptime TO: type) Log2Int(TO) {
    return num_cast(from, Log2Int(TO));
}
pub inline fn int_cast_log2_ceil(from: anytype, comptime TO: type) Log2IntCeil(TO) {
    return num_cast(from, Log2IntCeil(TO));
}

pub inline fn abs_cast(from: anytype, comptime TO: type) TO {
    return num_cast(@abs(from), TO);
}

pub inline fn vector_to_array(vector: anytype) [@typeInfo(@TypeOf(vector)).vector.len]@typeInfo(@TypeOf(vector)).vector.child {
    return @as([@typeInfo(@TypeOf(vector)).vector.len]@typeInfo(@TypeOf(vector)).vector.child, vector);
}
pub inline fn vector_to_array_pointer(vector_pointer: anytype) *[@typeInfo(@typeInfo(@TypeOf(vector_pointer)).pointer.child).vector.len]@typeInfo(@typeInfo(@TypeOf(vector_pointer)).pointer.child).vector.child {
    return @ptrCast(vector_pointer);
}
pub inline fn vector_to_array_pointer_const(vector_pointer: anytype) *const [@typeInfo(@typeInfo(@TypeOf(vector_pointer)).pointer.child).vector.len]@typeInfo(@typeInfo(@TypeOf(vector_pointer)).pointer.child).vector.child {
    return @ptrCast(vector_pointer);
}
pub inline fn array_to_vector(array: anytype) @Vector(@typeInfo(@TypeOf(array)).array.len, @typeInfo(@TypeOf(array)).array.child) {
    return @as(@Vector(@typeInfo(@TypeOf(array)).array.len, @typeInfo(@TypeOf(array)).array.child), array);
}
pub inline fn array_to_vector_pointer(array_pointer: anytype) *@Vector(@typeInfo(@typeInfo(@TypeOf(array_pointer)).pointer.child).array.len, @typeInfo(@typeInfo(@TypeOf(array_pointer)).pointer.child).array.child) {
    return @ptrCast(@alignCast(array_pointer));
}
pub inline fn array_to_vector_pointer_const(array_pointer: anytype) *const @Vector(@typeInfo(@typeInfo(@TypeOf(array_pointer)).pointer.child).array.len, @typeInfo(@typeInfo(@TypeOf(array_pointer)).pointer.child).array.child) {
    return @ptrCast(@alignCast(array_pointer));
}

pub fn num_cast(from: anytype, comptime TO: type) TO {
    const FROM = @TypeOf(from);
    if (comptime FROM == TO) return from;
    const FI = @typeInfo(FROM);
    const TI = @typeInfo(TO);
    // zig fmt: off
    const FROM_INT: comptime_int       = 0b0000_00;
    const FROM_FLOAT: comptime_int     = 0b0000_01;
    const FROM_INT_VEC: comptime_int   = 0b0000_10;
    const FROM_FLOAT_VEC: comptime_int = 0b0000_11;
    const TO_INT: comptime_int         = 0b0000_00;
    const TO_FLOAT: comptime_int       = 0b0001_00;
    const TO_ENUM: comptime_int        = 0b0010_00;
    const TO_BOOL: comptime_int        = 0b0011_00;
    const TO_PTR: comptime_int         = 0b0100_00;
    const TO_INT_VEC: comptime_int     = 0b0101_00;
    const TO_FLOAT_VEC: comptime_int   = 0b0110_00;
    const TO_BOOL_VEC: comptime_int    = 0b0111_00;
    const TO_PTR_VEC: comptime_int     = 0b1000_00;
    // zig fmt: on
    comptime var LEN_IN: comptime_int = 1;
    comptime var LEN_OUT: comptime_int = 1;
    const from_kind: comptime_int = comptime switch (FI) {
        .int, .comptime_int, .@"enum", .bool, .pointer => FROM_INT,
        .float, .comptime_float => FROM_FLOAT,
        .vector => |VI| get: {
            LEN_IN = VI.len;
            break :get switch (@typeInfo(VI.child)) {
                .int, .comptime_int, .bool, .pointer => FROM_INT_VEC,
                .float, .comptime_float => FROM_FLOAT_VEC,
                else => assert_unreachable(@src(), "`from` type must be an integer, float, enum, bool, *T, or [*]T, or a @Vector(T, N) of any of the previous (except enums), got type `{s}`", .{@typeName(FROM)}),
            };
        },
        else => assert_unreachable(@src(), "`from` type must be an integer, float, enum, bool, *T, or [*]T, or a @Vector(T, N) of any of the previous (except enums), got type `{s}`", .{@typeName(FROM)}),
    };
    const cast_from = switch (FI) {
        .int, .comptime_int, .float, .comptime_float => from,
        .@"enum" => @backingInt(from),
        .bool => @intFromBool(from),
        .vector => |VI| get: {
            break :get switch (@typeInfo(VI.child)) {
                .int, .comptime_int, .float, .comptime_float => from,
                .bool => @as(@Vector(VI.len, u1), @bitCast(from)),
                .pointer => |PI| get_addr: {
                    var out: @Vector(VI.len, usize) = undefined;
                    inline for (0..VI.len) |i| {
                        out[i] = switch (PI.size) {
                            .c, .one, .many => @intFromPtr(from[i]),
                            .slice => @intFromPtr(from[i].ptr),
                        };
                    }
                    break :get_addr out;
                },
                else => comptime assert_unreachable(@src(), "`from` type must be an integer, float, enum, bool, *T, or [*]T, or a @Vector(T, N) of any of the previous (except enums), got type `{s}`", .{@typeName(FROM)}),
            };
        },
        .pointer => get_addr: {
            switch (FI.pointer.size) {
                .c, .one, .many => break :get_addr @intFromPtr(from),
                .slice => break :get_addr @intFromPtr(from.ptr),
            }
        },
        else => unreachable,
    };
    const CAST_FROM = @TypeOf(cast_from);
    const to_kind: comptime_int = comptime switch (TI) {
        .int, .comptime_int => TO_INT,
        .float, .comptime_float => TO_FLOAT,
        .@"enum" => TO_ENUM,
        .bool => TO_BOOL,
        .pointer => check: {
            assert_with_reason(Types.pointer_is_single_many_or_c(TO), @src(), "`TO` type must be an integer, float, enum, bool, *T, [*]T, [*c]T, or a @Vector(N, T) of any of the previous (except enums), got type `{s}`", .{@typeName(TO)});
            break :check TO_PTR;
        },
        .vector => |VI| get: {
            LEN_OUT = VI.len;
            break :get switch (@typeInfo(VI.child)) {
                .int, .comptime_int => TO_INT_VEC,
                .float, .comptime_float => TO_FLOAT_VEC,
                .bool => TO_BOOL_VEC,
                .pointer => check: {
                    assert_with_reason(Types.pointer_is_single_many_or_c(VI.child), @src(), "`TO` type must be an integer, float, enum, bool, *T, [*]T, [*c]T, or a @Vector(N, T) of any of the previous (except enums), got type `{s}`", .{@typeName(TO)});
                    break :check TO_PTR_VEC;
                },
                else => assert_unreachable(@src(), "`TO` type must be an integer, float, enum, bool, *T, [*]T, [*c]T, or a @Vector(N, T) of any of the previous (except enums), got type `{s}`", .{@typeName(TO)}),
            };
        },
        else => assert_unreachable(@src(), "`TO` type must be an integer, float, enum, bool, *T, [*]T, [*c]T, or a @Vector(N, T) of any of the previous (except enums), got type `{s}`", .{@typeName(TO)}),
    };
    const FROM_IS_VEC = from_kind == FROM_INT_VEC or from_kind == FROM_FLOAT_VEC;
    const TO_IS_VEC = to_kind == TO_INT_VEC or to_kind == TO_FLOAT_VEC or to_kind == TO_BOOL_VEC or to_kind == TO_PTR_VEC;
    // A length-one vector may be treated as a plain scalar, with the vector's
    // only element becoming the input to the scalar conversion.
    const VEC_LEN_1_TO_SCALAR = FROM_IS_VEC and !TO_IS_VEC and LEN_IN == 1;
    comptime assert_with_reason(!FROM_IS_VEC or VEC_LEN_1_TO_SCALAR or (TO_IS_VEC and LEN_IN == LEN_OUT), @src(), "cannot convert from a vector to a scalar (unless the vector has a length of exactly 1), or between two vectors of different lengths, got `{s}` => `{s}`", .{ @typeName(FROM), @typeName(TO) });
    if (comptime VEC_LEN_1_TO_SCALAR) {
        return num_cast(cast_from[0], TO);
    }
    const branch = comptime calc: {
        break :calc from_kind | to_kind;
    };
    // 36 total cases (4 input (after cast) x 9 output)
    // 10 invalid cases (vector to vector of different len, or vector to scalar
    // with a length other than 1; length-one vectors to scalars were handled above)
    return switch (branch) {
        // TO_BOOL cases (8 total, 6 valid, 2 invalid, 28 remaining)
        FROM_INT | TO_BOOL, FROM_FLOAT | TO_BOOL => cast_from != 0,
        FROM_INT | TO_BOOL_VEC, FROM_FLOAT | TO_BOOL_VEC => @splat(cast_from != 0),
        FROM_INT_VEC | TO_BOOL_VEC, FROM_FLOAT_VEC | TO_BOOL_VEC => cast_from != @as(CAST_FROM, @splat(0)),
        // FROM_INT cases (14 total, 10 valid, 4 invalid, 14 remainig)
        FROM_INT | TO_INT, FROM_INT_VEC | TO_INT_VEC => @intCast(cast_from),
        FROM_INT | TO_INT_VEC => @splat(@intCast(cast_from)),
        FROM_INT | TO_FLOAT, FROM_INT_VEC | TO_FLOAT_VEC => @floatFromInt(cast_from),
        FROM_INT | TO_FLOAT_VEC => @splat(@floatFromInt(cast_from)),
        FROM_INT | TO_ENUM => @fromBackingInt(@intCast(cast_from)),
        FROM_INT | TO_PTR => @ptrFromInt(@as(usize, @intCast(cast_from))),
        FROM_INT_VEC | TO_PTR_VEC => make: {
            var out: TO = undefined;
            inline for (0..LEN_OUT) |i| {
                out[i] = @ptrFromInt(@as(usize, @intCast(cast_from[i])));
            }
            break :make out;
        },
        FROM_INT | TO_PTR_VEC => @splat(@ptrFromInt(@as(usize, @intCast(cast_from)))),
        // FROM_FLOAT cases (14 total, 10 valid, 4 invalid, 0 remainig)
        FROM_FLOAT | TO_INT, FROM_FLOAT_VEC | TO_INT_VEC => @intFromFloat(cast_from),
        FROM_FLOAT | TO_INT_VEC => @splat(@intFromFloat(cast_from)),
        FROM_FLOAT | TO_FLOAT, FROM_FLOAT_VEC | TO_FLOAT_VEC => @floatCast(cast_from),
        FROM_FLOAT | TO_FLOAT_VEC => @splat(@floatCast(cast_from)),
        FROM_FLOAT | TO_ENUM => make: {
            const INT_TYPE = @typeInfo(TO).@"enum".tag_type;
            break :make @fromBackingInt(@intCast(@as(INT_TYPE, @intFromFloat(cast_from))));
        },
        FROM_FLOAT | TO_PTR => @ptrFromInt(@as(usize, @intFromFloat(cast_from))),
        FROM_FLOAT_VEC | TO_PTR_VEC => make: {
            var out: TO = undefined;
            inline for (0..LEN_OUT) |i| {
                out[i] = @ptrFromInt(@as(usize, @intFromFloat(cast_from[i])));
            }
            break :make out;
        },
        FROM_FLOAT | TO_PTR_VEC => @splat(@ptrFromInt(@as(usize, @intFromFloat(cast_from)))),
        else => assert_unreachable(@src(), "invalid casting combination that wasn't caught earlier: {b:06}, this is a library error, see source code", .{branch}),
    };
}

pub inline fn addr_cast(from: anytype, comptime TO: type) TO {
    const FROM = @TypeOf(from);
    const FI = @typeInfo(FROM);
    const TI = @typeInfo(TO);
    var raw_addr: usize = 0;
    var len: usize = 1;
    var was_null: bool = false;
    var in_size: usize = 1;
    switch (FI) {
        .pointer => |PTR_INFO| {
            in_size = @sizeOf(PTR_INFO.child);
            switch (PTR_INFO.size) {
                .slice => {
                    raw_addr = @intFromPtr(from.ptr);
                    len = from.len;
                },
                .c => {
                    raw_addr = @intFromPtr(from);
                    was_null = raw_addr == 0;
                },
                else => raw_addr = @intFromPtr(from),
            }
        },
        .optional => |OPT_INFO| {
            const CI = @typeInfo(OPT_INFO.child);
            comptime assert_with_reason(CI == .pointer or CI == .int, @src(), "optional child was not a pointer or integer, cannot cast it to a pointer or usize, got type {s}", .{@typeName(FROM)});
            if (from == null) {
                was_null = true;
            } else {
                switch (CI) {
                    .pointer => |CHILD_PTR_INFO| {
                        in_size = @sizeOf(CHILD_PTR_INFO.child);
                        switch (CHILD_PTR_INFO.size) {
                            .slice => {
                                raw_addr = @intFromPtr(from.?.ptr);
                                len = from.?.len;
                            },
                            .c => {
                                raw_addr = @intFromPtr(from.?);
                                was_null = raw_addr == 0;
                            },
                            else => raw_addr = @intFromPtr(from.?),
                        }
                    },
                    .int => |INT_INFO| {
                        assert_with_reason(INT_INFO.signedness == .unsigned and INT_INFO.bits == @bitSizeOf(usize), @src(), "integers must be unsigned and the exact same size as `usize`", .{});
                        raw_addr = @intCast(from.?);
                    },
                    else => assert_with_reason(false, @src(), "cannot convert from type {s}", .{@typeName(FROM)}),
                }
            }
        },
        .int => |INT_INFO| {
            assert_with_reason(INT_INFO.signedness == .unsigned and INT_INFO.bits == @bitSizeOf(usize), @src(), "integers must be unsigned and the exact same size as `usize`", .{});
            raw_addr = @intCast(from);
        },
        else => assert_with_reason(false, @src(), "cannot convert from type {s}", .{@typeName(FROM)}),
    }
    switch (TI) {
        .pointer => |PTR_INFO| {
            if (PTR_INFO.size != .c) {
                assert_with_reason(!was_null, @src(), "input was null, cannot cast to non-nullable output", .{});
            }
            switch (PTR_INFO.size) {
                .slice => {
                    assert_with_reason(mem.isAligned(raw_addr, PTR_INFO.attrs.@"align" orelse @alignOf(PTR_INFO.child)), @src(), "address {d} was not aligned to required alignment for type {s} ({d})", .{ raw_addr, @typeName(TO), PTR_INFO.attrs.@"align" orelse @alignOf(PTR_INFO.child) });
                    var to: TO = undefined;
                    to.ptr = @ptrFromInt(raw_addr);
                    const len_bytes = len * in_size;
                    to.len = if (comptime @sizeOf(PTR_INFO.child) == 0) 0 else @divExact(len_bytes, @sizeOf(PTR_INFO.child));
                    return to;
                },
                else => {
                    assert_with_reason(mem.isAligned(raw_addr, PTR_INFO.attrs.@"align" orelse @alignOf(PTR_INFO.child)), @src(), "address {d} was not aligned to required alignment for type {s} ({d})", .{ raw_addr, @typeName(TO), PTR_INFO.attrs.@"align" orelse @alignOf(PTR_INFO.child) });
                    return @ptrFromInt(raw_addr);
                },
            }
        },
        .optional => |OPT_INFO| {
            if (was_null) {
                return null;
            } else {
                const OPT_CHILD_INFO = @typeInfo(OPT_INFO.child);
                switch (OPT_CHILD_INFO) {
                    .pointer => |CHILD_PTR_INFO| switch (CHILD_PTR_INFO.size) {
                        .slice => {
                            assert_with_reason(mem.isAligned(raw_addr, CHILD_PTR_INFO.attrs.@"align" orelse @alignOf(CHILD_PTR_INFO.child)), @src(), "address {d} was not aligned to required alignment for type {s} ({d})", .{ raw_addr, @typeName(TO), CHILD_PTR_INFO.attrs.@"align" orelse @alignOf(CHILD_PTR_INFO.child) });
                            var inner: OPT_INFO.child = undefined;
                            inner.ptr = @ptrFromInt(raw_addr);
                            const len_bytes = len * in_size;
                            inner.len = if (comptime @sizeOf(CHILD_PTR_INFO.child) == 0) 0 else @divExact(len_bytes, @sizeOf(CHILD_PTR_INFO.child));
                            return inner;
                        },
                        else => {
                            assert_with_reason(mem.isAligned(raw_addr, CHILD_PTR_INFO.attrs.@"align" orelse @alignOf(CHILD_PTR_INFO.child)), @src(), "address {d} was not aligned to required alignment for type {s} ({d})", .{ raw_addr, @typeName(TO), CHILD_PTR_INFO.attrs.@"align" orelse @alignOf(CHILD_PTR_INFO.child) });
                            return @ptrFromInt(raw_addr);
                        },
                    },
                    .int => |INT_INFO| {
                        assert_with_reason(INT_INFO.signedness == .unsigned and INT_INFO.bits == @bitSizeOf(usize), @src(), "integers must be unsigned and the exact same size as `usize`", .{});
                        return @intCast(raw_addr);
                    },
                    else => assert_with_reason(false, @src(), "cannot convert into type {s}", .{@typeName(TO)}),
                }
            }
        },
        .int => |INT_INFO| {
            assert_with_reason(INT_INFO.signedness == .unsigned and INT_INFO.bits == @bitSizeOf(usize), @src(), "integers must be unsigned and the exact same size as `usize`", .{});
            return @intCast(raw_addr);
        },
        else => assert_with_reason(false, @src(), "cannot convert into type {s}", .{@typeName(TO)}),
    }
    unreachable;
}

pub fn many_item_with_sentinel_to_slice(many_item_ptr_with_sentinel: anytype) AlteredPointer(@TypeOf(many_item_ptr_with_sentinel), .{ .size = .slice }) {
    const MANY_ITEM_WITH_SENT = @TypeOf(many_item_ptr_with_sentinel);
    const INFO = @typeInfo(MANY_ITEM_WITH_SENT);
    assert_with_reason(INFO == .pointer and INFO.pointer.size == .many and INFO.pointer.sentinel_ptr != null, @src(), "type of `many_item_ptr_with_sentinel` must be a many-item pointer type with a sentinel, got type `{s}`", .{@typeName(MANY_ITEM_WITH_SENT)});
    const PTR = INFO.pointer;
    const SENTINEL = PTR.sentinel();
    var i: usize = 0;
    // Let the compiler try to unroll/vectorize this, if possible.
    while (true) {
        if (many_item_ptr_with_sentinel[i] == SENTINEL) break;
        i += 1;
    }
    return @ptrCast(many_item_ptr_with_sentinel[0..i]);
}

pub fn name_cast(val: anytype, comptime ENUM_TYPE_FOR_INT: ?type) []const u8 {
    const T = @TypeOf(val);
    switch (@typeInfo(T)) {
        .int, .comptime_int => {
            if (ENUM_TYPE_FOR_INT) |E_TYPE| {
                return @tagName(num_cast(val, E_TYPE));
            }
            return std.fmt.comptimePrint("<instance of type `{s}`>", .{@typeName(T)});
        },
        .error_set => {
            return @errorName(val);
        },
        .@"enum", .@"union" => {
            return @tagName(val);
        },
        .type => {
            return @typeName(val);
        },
        else => {
            return std.fmt.comptimePrint("<instance of type `{s}`>", .{@typeName(T)});
        },
    }
}

pub const AlteredPointer = Types.change_pointer_type;

fn pointer_wrapper_def_from_flat(comptime INFO: PointerInfoFlat, comptime ELEMENT: type) MakePtrDefNoSize {
    return .{
        .ELEMENT = ELEMENT,
        .ALIGNMENT = if (INFO.alignment) |ALIGN| PowerOf2.alignment_power(ALIGN) else null,
        .ALLOW_ZERO = if (INFO.is_allowzero) .ALLOW_ZERO else .NO_ALLOW_ZERO,
        .MUTABILITY = if (INFO.is_const) .CONST else .MUTABLE,
        .NULLABILITY = .NEVER_NULL,
        .ADDRSPACE = INFO.addr_space,
        .VOLATILE = if (INFO.is_volatile) .VOLATILE else .NOT_VOLATILE,
        .SENTINEL = INFO.sentinel,
    };
}

/// Given a pointer to a single item or slice, returns a slice of the underlying bytes, preserving pointer attributes.
///
/// A many-item pointer or C-pointer is interpeted as a single-item pointer
pub fn elems_as_bytes(ptr: anytype) AlteredPointer(@TypeOf(ptr), .{ .size = .slice, .element = u8 }) {
    const PTR_IN = @TypeOf(ptr);
    const PTR_IN_INFO_FLAT = comptime Types.get_pointer_info_flat(PTR_IN);
    const OUT_FLAT = comptime PTR_IN_INFO_FLAT.change(.{ .size = .slice, .element = u8 });
    const was_null = PTR_IN_INFO_FLAT.is_null(ptr);
    if (was_null and comptime OUT_FLAT.optional) return null;

    const ptr_not_null = PTR_IN_INFO_FLAT.unwrap_optional(ptr);
    const PTR_DEF = comptime pointer_wrapper_def_from_flat(PTR_IN_INFO_FLAT, PTR_IN_INFO_FLAT.element);
    const Ptr = NativePointerAdvanced(PTR_DEF);
    const ptr_for_init = switch (comptime PTR_IN_INFO_FLAT.size) {
        .slice => ptr_not_null.ptr,
        else => ptr_not_null,
    };
    const np = Ptr.new_from_any(ptr_for_init);
    const in_len: usize = if (was_null) 0 else switch (comptime PTR_IN_INFO_FLAT.size) {
        .one, .many, .c => 1,
        .slice => ptr_not_null.len,
    };
    const bytes_out = np.byte_slice(in_len);
    if (comptime OUT_FLAT.sentinel != null) return @ptrCast(bytes_out);
    return bytes_out;
}

/// Given a slice of bytes, convert it to a pointer to an element type with the same pointer attributes.
///
/// Input byte len must be exactly divisible by the size of the output element type
pub fn bytes_as_elems(bytes: anytype, comptime size: std.lang.Type.Pointer.Size, comptime elem: type) AlteredPointer(@TypeOf(bytes), .{ .size = size, .element = elem }) {
    const PTR_IN = @TypeOf(bytes);
    const PTR_IN_INFO_FLAT = comptime Types.get_pointer_info_flat(PTR_IN);
    comptime assert_with_reason(PTR_IN_INFO_FLAT.element == u8 and PTR_IN_INFO_FLAT.size == .slice, @src(), "input pointer must be a u8 slice type variant, got type {s}", .{@typeName(PTR_IN)});
    const OUT_FLAT = comptime PTR_IN_INFO_FLAT.change(.{ .size = size, .element = elem });
    if (PTR_IN_INFO_FLAT.is_null(bytes)) {
        if (comptime OUT_FLAT.optional) return null;
        assert_unreachable(@src(), "non-optional byte slice unexpectedly reported null", .{});
    }
    const bytes_not_null = PTR_IN_INFO_FLAT.unwrap_optional(bytes);
    const PTR_DEF = comptime pointer_wrapper_def_from_flat(OUT_FLAT, elem);
    const Ptr = NativePointerAdvanced(PTR_DEF);
    const np = Ptr.from_bytes_slice_never_null(bytes_not_null);
    switch (comptime size) {
        .slice => {
            const len: usize = if (comptime @sizeOf(elem) == 0) 0 else @divExact(bytes_not_null.len, @sizeOf(elem));
            return np.slice(len);
        },
        .many => return np.ptr_many(),
        .c => {
            const OUT_NON_NULL = OUT_FLAT.change(.{ .optional = false });
            const OUT_PTR = OUT_NON_NULL.Type();
            const out: OUT_PTR = @ptrCast(np.ptr_many());
            return out;
        },
        .one => {
            if (comptime @sizeOf(elem) != 0) {
                assert_with_reason(bytes_not_null.len == @sizeOf(elem), @src(), "byte len is not exactly the size of the output element", .{});
            }
            return np.ptr();
        },
    }
}
