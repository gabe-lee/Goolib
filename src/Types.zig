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
const builtin = std.lang;
const SourceLocation = builtin.SourceLocation;
const mem = std.mem;
const math = std.math;
const assert = std.debug.assert;
const build = @import("builtin");

const Root = @import("./_root.zig");
const ANSI = Root.ANSI;
const BinarySearch = Root.BinarySearch;
const Assert = Root.Assert;
const MathX = Root.Math;
const Utils = Root.Utils;
const assert_with_reason = Assert.assert_with_reason;
const ct_assert_with_reason = Assert.ct_assert_with_reason;
const assert_unreachable = Assert.assert_unreachable;
const ct_assert_unreachable = Assert.ct_assert_unreachable;
pub const StructFieldAttr = Type.Struct.FieldAttributes;
pub const UnionFieldAttr = Type.Union.FieldAttributes;
const PointerModule = Root.Pointer;
const NativePointerAdv = PointerModule.NativePointerAdvanced;

pub const Type = std.lang.Type;
pub const TypeId = std.lang.TypeId;

const _TK = @import("./Types_Kind.zig");
pub const Kind = _TK.Kind;
pub const KindInfo = _TK.KindInfo;
pub const Id = @import("./Types_Id.zig");

pub const fsize = switch (@bitSizeOf(usize)) {
    16 => f16,
    32 => f32,
    64 => f64,
    else => f32,
};

pub fn FloatSizeForMaxIntExact(comptime INT: type) type {
    const MAX: comptime_int = math.maxInt(INT);
    switch (MAX) {
        0...MathX.MAX_EXACT_INTEGER_F16 => f16,
        (MathX.MAX_EXACT_INTEGER_F16 + 1)...MathX.MAX_EXACT_INTEGER_F32 => f32,
        (MathX.MAX_EXACT_INTEGER_F32 + 1)...MathX.MAX_EXACT_INTEGER_F64 => f64,
        (MathX.MAX_EXACT_INTEGER_F64 + 1)...MathX.MAX_EXACT_INTEGER_F128 => f128,
        else => assert_unreachable(@src(), "integer type has a max positive size of {d}, which is outside the range an f128 can exactly represent", .{MAX}),
    }
}

pub fn SmallestUnsignedIntWithAtLeastNBits(comptime N: anytype) type {
    const LIMIT = @min(256, 1 << N);
    const POW: MathX.PowerOf2 = @fromBackingInt(@intCast(LIMIT));
    return POW.unsigned_integer_type_that_holds_all_values_less_than();
}
pub fn SmallestUnsignedIntThatCanHoldValue(comptime V: anytype) type {
    return MathX.PowerOf2.round_up_to_power_of_2_at_least(._128, V).unsigned_integer_type_that_holds_all_values_up_to_and_including();
}

pub fn UnsignedIntegerWithSameSize(comptime T: type) type {
    const bytes = @sizeOf(T);
    const bits: u16 = bytes << 3;
    const UINT = @Int(.unsigned, bits);
    assert_with_reason(@sizeOf(UINT) == @sizeOf(T), @src(), "type `{s}` does not have a native matching integer size, its size is `{d}`, but converted to an integer is `{d}`", .{ @typeName(T), @sizeOf(T), @sizeOf(UINT) });
    return UINT;
}

pub fn TryUnsignedIntegerWithSameSize(comptime T: type) ?type {
    const bytes = @sizeOf(T);
    const bits: u16 = bytes << 3;
    const UINT = @Int(.unsigned, bits);
    if (@sizeOf(UINT) != @sizeOf(T)) return null;
    return UINT;
}

pub fn SignedIntegerWithSameSize(comptime T: type) type {
    const bytes = @sizeOf(T);
    const bits: u16 = bytes << 3;
    const INT = @Int(.signed, bits);
    assert_with_reason(@sizeOf(INT) == @sizeOf(T), @src(), "type `{s}` does not have a native matching integer size, its size is `{d}`, but converted to an integer is `{d}`", .{ @typeName(T), @sizeOf(T), @sizeOf(INT) });
    return INT;
}

pub fn FloatWithSameSize(comptime T: type) type {
    const SIZE = @sizeOf(T);
    return switch (SIZE) {
        2 => f16,
        4 => f32,
        8 => f64,
        else => assert_unreachable(@src(), "ony ltpes with sizes 2, 4, or 8 have the same size as a native float, got size {d} for type `{s}`", .{ SIZE, @typeName(T) }),
    };
}

pub fn TrySignedIntegerWithSameSize(comptime T: type) ?type {
    const bytes = @sizeOf(T);
    const bits: u16 = bytes << 3;
    const INT = @Int(.signed, bits);
    if (@sizeOf(INT) != @sizeOf(T)) return null;
    return INT;
}

/// Returns a unique identifier for the given type, which can be used at runtime.
///
/// This uses a trick where a unique phantom type is generated for every
/// call of this function with a unique `T` value, then taking a pointer
/// to a single const byte on the phantom type, and using the usize address
/// of that byte pointer as the 'type id' for the original type
pub fn get_type_id(comptime T: type) usize {
    const UNIQUE_TYPE = struct {
        const byte: u8 = 0;
        const _ = T;
    };
    return @intFromPtr(&UNIQUE_TYPE.byte);
}
/// Returns a unique identifier for the given string, which can be used at runtime.
///
/// This uses a trick where a unique phantom type is generated for every
/// call of this function with a unique `STR` value, then taking a pointer
/// to a single const byte on the phantom type, and using the usize address
/// of that byte pointer as the 'type id' for the original type
pub fn get_string_id(comptime STR: []const u8) usize {
    const UNIQUE_STR = struct {
        const byte: u8 = 0;
        const _ = STR;
    };
    return @intFromPtr(&UNIQUE_STR.byte);
}
pub fn assert_type_generic_id_matches(comptime T: type, comptime STR: []const u8) bool {
    assert_with_reason(type_has_decl_with_type_and_val(T, "TYPE_ID_GENERIC", usize, get_string_id(STR)), @src(), "type `{s}` id not have a generic type ID that matched `{s}`", .{ @typeName(T), STR });
}

// DEPRECATE move to Cast.zig
pub fn intcast(val: anytype, comptime T: type) T {
    assert_with_reason(type_is_int(T), @src(), "output type T must be an integer type, got type `{s}`", .{@typeName(T)});
    const V = @TypeOf(val);
    if (type_is_int(V)) {
        return @intCast(val);
    } else if (type_is_float(V)) {
        return @as(T, @intFromFloat(val));
    } else if (type_is_enum(V)) {
        return @as(T, @intCast(@backingInt(val)));
    } else if (type_is_bool(V)) {
        return @as(T, @intCast(@intFromBool(val)));
    } else {
        Assert.assert_unreachable(@src(), "cannot cast type `{s}` to an integer", .{@typeName(V)});
    }
}

// DEPRECATE move to Cast.zig
pub fn floatcast(val: anytype, comptime T: type) T {
    assert_with_reason(type_is_float(T), @src(), "output type T must be a float type, got type `{s}`", .{@typeName(T)});
    const V = @TypeOf(val);
    if (type_is_float(V)) {
        return @floatCast(val);
    } else if (type_is_int(V)) {
        return @as(T, @floatFromInt(val));
    } else if (type_is_enum(V)) {
        return @as(T, @floatFromInt(@backingInt(val)));
    } else if (type_is_bool(V)) {
        return @as(T, @floatFromInt(@intFromBool(val)));
    } else {
        Assert.assert_unreachable(@src(), "cannot cast type `{s}` to a float", .{@typeName(V)});
    }
}

// DEPRECATE move to Cast.zig
pub fn ptr_cast_const(ptr_or_slice: anytype, comptime new_type: type) *const new_type {
    const PTR = @TypeOf(ptr_or_slice);
    const P_INFO = @typeInfo(PTR);
    assert_with_reason(P_INFO == .pointer, @src(), "input `ptr_or_slice` must be a pointer type", .{});
    const PTR_INFO = P_INFO.pointer;
    return switch (PTR_INFO.size) {
        .slice => @ptrCast(@alignCast(ptr_or_slice.ptr)),
        else => @ptrCast(@alignCast(ptr_or_slice)),
    };
}

// DEPRECATE move to Cast.zig
pub fn ptr_cast(ptr_or_slice: anytype, comptime new_type: type) *new_type {
    const PTR = @TypeOf(ptr_or_slice);
    const P_INFO = @typeInfo(PTR);
    assert_with_reason(P_INFO == .pointer, @src(), "input `ptr_or_slice` must be a pointer type", .{});
    const PTR_INFO = P_INFO.pointer;
    return switch (PTR_INFO.size) {
        .slice => switch (PTR_INFO.is_const) {
            true => @ptrCast(@alignCast(@constCast(ptr_or_slice.ptr))),
            false => @ptrCast(@alignCast(ptr_or_slice.ptr)),
        },
        else => switch (PTR_INFO.is_const) {
            true => @ptrCast(@alignCast(@constCast(ptr_or_slice))),
            false => @ptrCast(@alignCast(ptr_or_slice)),
        },
    };
}

// DEPRECATE move to Cast.zig
pub fn slice_cast(ptr_or_slice: anytype, comptime T: type, len: usize) []T {
    const PTR = @TypeOf(ptr_or_slice);
    const P_INFO = @typeInfo(PTR);
    assert_with_reason(P_INFO == .pointer, @src(), "input `ptr_or_slice` must be a pointer type", .{});
    const PTR_INFO = P_INFO.pointer;
    const ptr: [*]T = switch (PTR_INFO.size) {
        .slice => switch (PTR_INFO.is_const) {
            true => @ptrCast(@alignCast(@constCast(ptr_or_slice.ptr))),
            false => @ptrCast(@alignCast(ptr_or_slice.ptr)),
        },
        else => switch (PTR_INFO.is_const) {
            true => @ptrCast(@alignCast(@constCast(ptr_or_slice))),
            false => @ptrCast(@alignCast(ptr_or_slice)),
        },
    };
    return ptr[0..len];
}
// DEPRECATE move to Cast.zig
pub fn slice_cast_implicit_len(ptr_or_slice: anytype, comptime T: type) []T {
    const PTR = @TypeOf(ptr_or_slice);
    const P_INFO = @typeInfo(PTR);
    assert_with_reason(P_INFO == .pointer, @src(), "input `ptr_or_slice` must be a pointer type", .{});
    const PTR_INFO = P_INFO.pointer;
    const ptr: [*]T = switch (PTR_INFO.size) {
        .slice => switch (PTR_INFO.is_const) {
            true => @ptrCast(@alignCast(@constCast(ptr_or_slice.ptr))),
            false => @ptrCast(@alignCast(ptr_or_slice.ptr)),
        },
        else => switch (PTR_INFO.is_const) {
            true => @ptrCast(@alignCast(@constCast(ptr_or_slice))),
            false => @ptrCast(@alignCast(ptr_or_slice)),
        },
    };
    const original_len: usize = switch (PTR_INFO.size) {
        .slice => ptr_or_slice.len,
        else => 1,
    };
    const raw_len = @sizeOf(PTR_INFO.child) * original_len;
    const new_len = raw_len / @sizeOf(T);
    return ptr[0..new_len];
}
// DEPRECATE move to Cast.zig
pub fn raw_ptr_cast_const(ptr_or_slice: anytype) [*]const u8 {
    const PTR = @TypeOf(ptr_or_slice);
    const P_INFO = @typeInfo(PTR);
    assert_with_reason(P_INFO == .pointer, @src(), "input `ptr_or_slice` must be a pointer type", .{});
    const PTR_INFO = P_INFO.pointer;
    return if (PTR_INFO.size == .slice) @ptrCast(@alignCast(ptr_or_slice.ptr)) else @ptrCast(@alignCast(ptr_or_slice));
}
// DEPRECATE move to Cast.zig
pub fn raw_ptr_cast(ptr_or_slice: anytype) [*]u8 {
    const PTR = @TypeOf(ptr_or_slice);
    const P_INFO = @typeInfo(PTR);
    assert_with_reason(P_INFO == .pointer, @src(), "input `ptr_or_slice` must be a pointer type", .{});
    const PTR_INFO = P_INFO.pointer;
    return if (PTR_INFO.size == .slice) @ptrCast(@alignCast(ptr_or_slice.ptr)) else @ptrCast(@alignCast(ptr_or_slice));
}
// DEPRECATE move to Cast.zig
pub fn raw_slice_cast_const(slice_or_many_with_sentinel: anytype) []const u8 {
    const SLICE = @TypeOf(slice_or_many_with_sentinel);
    const S_INFO = @typeInfo(SLICE);
    assert_with_reason(S_INFO == .pointer and (S_INFO.pointer.size == .slice or (S_INFO.pointer.size == .many and S_INFO.pointer.sentinel_ptr != null)), @inComptime(), @src(), "input `slice` must be a slice or many-item-pointer with a sentinel");
    const SLICE_INFO = S_INFO.pointer;
    const CHILD = SLICE_INFO.child;
    const SIZE = @sizeOf(CHILD);
    const slice_with_len: []const CHILD = if (SLICE_INFO.size == .many) build: {
        const sent: *const CHILD = @ptrCast(@alignCast(SLICE_INFO.sentinel_ptr.?));
        break :build make_const_slice_from_sentinel_ptr(CHILD, sent.*, slice_or_many_with_sentinel);
    } else slice_or_many_with_sentinel;
    const ptr: [*]const u8 = @ptrCast(@alignCast(slice_with_len.ptr));
    const len: usize = slice_or_many_with_sentinel.len * SIZE;
    return ptr[0..len];
}
// DEPRECATE move to Cast.zig
pub fn raw_slice_cast(slice_or_many_with_sentinel: anytype) []u8 {
    const SLICE = @TypeOf(slice_or_many_with_sentinel);
    const S_INFO = @typeInfo(SLICE);
    assert_with_reason(S_INFO == .pointer and (S_INFO.pointer.size == .slice or (S_INFO.pointer.size == .many and S_INFO.pointer.sentinel_ptr != null)), @inComptime(), @src(), "input `slice` must be a slice or many-item-pointer with a sentinel");
    const SLICE_INFO = S_INFO.pointer;
    const CHILD = SLICE_INFO.child;
    const SIZE = @sizeOf(CHILD);
    const slice_with_len: []CHILD = if (SLICE_INFO.size == .many) build: {
        const sent: *const CHILD = @ptrCast(@alignCast(SLICE_INFO.sentinel_ptr.?));
        break :build make_slice_from_sentinel_ptr(CHILD, sent.*, slice_or_many_with_sentinel);
    } else slice_or_many_with_sentinel;
    const ptr: [*]u8 = @ptrCast(@alignCast(slice_with_len.ptr));
    const len: usize = slice_or_many_with_sentinel.len * SIZE;
    return ptr[0..len];
}
pub fn SliceChild(comptime T: type) type {
    const INFO = KindInfo.get_kind_info(T);
    switch (INFO) {
        .POINTER => |POINTER| {
            const CHILD_INFO = KindInfo.get_kind_info(POINTER.child);
            if (POINTER.size == .one and CHILD_INFO == .ARRAY) return CHILD_INFO.ARRAY.child;
            if (POINTER.size == .one and CHILD_INFO == .VECTOR) return CHILD_INFO.VECTOR.child;
            assert_with_reason(POINTER.size == .many or POINTER.size == .slice, @src(), "type `{s}` is not a slice, many-item-pointer, array, or vector", .{@typeName(T)});
            return POINTER.child;
        },
        .ARRAY => |ARRAY| {
            return ARRAY.child;
        },
        .VECTOR => |VECTOR| {
            return VECTOR.child;
        },
        else => assert_unreachable(@src(), "type `{s}` is not a slice, array, or vector", .{@typeName(T)}),
    }
}

pub fn IndexableChild(comptime PARENT: type) type {
    return KindInfo.get_kind_info(PARENT).indexed_child_type();
}
pub fn is_indexable(comptime PARENT: type) bool {
    return KindInfo.get_kind_info(PARENT).is_indexable();
}

pub fn has_len(comptime T: type) bool {
    const K = KindInfo.get_kind_info(T);
    switch (K) {
        .ARRAY, .VECTOR => return true,
        .POINTER => |POINTER| {
            switch (POINTER.size) {
                .slice => return true,
                .many => return false,
                .one, .c => {
                    const KK = KindInfo.get_kind_info(POINTER.child);
                    switch (KK) {
                        .ARRAY, .VECTOR => return true,
                        else => return false,
                    }
                },
            }
        },
        .STRUCT => {
            if (@hasField(T, "len")) {
                const K_LEN = KindInfo.get_kind_info(@FieldType(T, "len"));
                return K_LEN.is_int_or_comptime_int();
            }
            return false;
        },
        else => return false,
    }
}
pub fn assert_has_len(comptime T: type, comptime src: std.lang.SourceLocation) void {
    assert_with_reason(has_len(T), src, "type `{s}` has no `len` field", .{@typeName(T)});
}

pub fn all_enum_values_start_from_zero_with_no_gaps(comptime ENUM: type) bool {
    if (@typeInfo(ENUM).@"enum".field_names.len == 0) return true;
    const min = enum_min_value(ENUM);
    if (min != 0) return false;
    const max = enum_max_value(ENUM);
    const EI = @typeInfo(ENUM);
    assert_with_reason(EI == .@"enum", @src(), "input `ENUM` must be an enum type", .{});
    const E_INFO = EI.@"enum";
    const range = (max - min) + 1;
    return (range - E_INFO.field_names.len) == 0;
}

pub fn count_enum_gaps_between_raw_min_and_enum_max_val(comptime ENUM: type) comptime_int {
    const EI = @typeInfo(ENUM);
    assert_with_reason(EI == .@"enum", @src(), "input `ENUM` must be an enum type", .{});
    const E_INFO = EI.@"enum";
    if (!E_INFO.mode == .exhaustive) return 0;
    const raw_smallest = std.math.minInt(E_INFO.tag_type);
    const largest = enum_max_value(ENUM);
    const range = largest - raw_smallest;
    return @intCast(range - E_INFO.field_names.len);
}

pub fn count_enum_gaps_between_zero_and_enum_max_val(comptime ENUM: type) comptime_int {
    const EI = @typeInfo(ENUM);
    assert_with_reason(EI == .@"enum", @src(), "input `ENUM` must be an enum type", .{});
    const E_INFO = EI.@"enum";
    if (!E_INFO.mode == .exhaustive) return 0;
    const largest = enum_max_value(ENUM);
    return @intCast(largest - E_INFO.field_names.len);
}

pub fn count_enum_gaps_between_enum_min_and_enum_max_val(comptime ENUM: type) comptime_int {
    const EI = @typeInfo(ENUM);
    assert_with_reason(EI == .@"enum", @src(), "input `ENUM` must be an enum type", .{});
    const E_INFO = EI.@"enum";
    if (!E_INFO.mode == .exhaustive) return 0;
    const largest = enum_max_value(ENUM);
    const smallest = enum_min_value(ENUM);
    const range = largest - smallest;
    return @intCast(range - E_INFO.field_names.len);
}

pub fn enum_min_value(comptime ENUM: type) comptime_int {
    const EI = @typeInfo(ENUM);
    assert_with_reason(EI == .@"enum", @src(), "input `ENUM` must be an enum type", .{});
    const E_INFO = EI.@"enum";
    const raw_largest: comptime_int = std.math.maxInt(E_INFO.tag_type);
    var smallest: comptime_int = raw_largest;
    for (E_INFO.field_values) |field_value| {
        if (field_value < smallest) smallest = field_value;
    }
    return smallest;
}
pub fn enum_max_value(comptime ENUM: type) comptime_int {
    const EI = @typeInfo(ENUM);
    assert_with_reason(EI == .@"enum", @src(), "input `ENUM` must be an enum type", .{});
    const E_INFO = EI.@"enum";
    const raw_smallest: comptime_int = std.math.minInt(E_INFO.tag_type);
    var largest: comptime_int = raw_smallest;
    for (E_INFO.field_values) |field_value| {
        if (field_value > largest) largest = field_value;
    }
    return largest;
}

pub fn enum_max_field_count(comptime ENUM: type) comptime_int {
    const EI = @typeInfo(ENUM);
    assert_with_reason(EI == .@"enum", @src(), "input `ENUM` must be an enum type", .{});
    const E_INFO = EI.@"enum";
    if (!E_INFO.mode == .exhaustive) return @intCast(std.math.maxInt(E_INFO.tag_type));
    return @intCast(E_INFO.field_names.len);
}

pub fn enum_defined_field_count(comptime ENUM: type) comptime_int {
    const EI = @typeInfo(ENUM);
    assert_with_reason(EI == .@"enum", @src(), "input `ENUM` must be an enum type", .{});
    const E_INFO = EI.@"enum";
    return @intCast(E_INFO.field_names.len);
}

pub fn enum_is_exhaustive(comptime ENUM: type) bool {
    const EI = @typeInfo(ENUM);
    assert_with_reason(EI == .@"enum", @src(), "input `ENUM` must be an enum type", .{});
    const E_INFO = EI.@"enum";
    return E_INFO.mode == .exhaustive;
}

pub fn ptr_with_sentinel_has_min_len(comptime T: type, comptime S: T, ptr: [*:S]const T, len: usize) bool {
    var i: usize = 0;
    while (ptr[i] != S) : (i += 1) {
        if (i >= len) return true;
    }
    return false;
}

pub inline fn type_is_vector_or_array_with_child_type(comptime T: type, comptime CHILD: type) bool {
    const INFO = @typeInfo(T);
    if (INFO == .array and INFO.array.child == CHILD) return true;
    if (INFO == .vector and INFO.vector.child == CHILD) return true;
    return false;
}

pub inline fn type_is_pointer_with_child_type(comptime T: type, comptime CHILD: type) bool {
    const INFO = @typeInfo(T);
    return INFO == .pointer and INFO.pointer.child == CHILD;
}
pub inline fn type_is_pointer_with_child_int_type(comptime T: type) bool {
    const INFO = @typeInfo(T);
    return INFO == .pointer and @typeInfo(INFO.pointer.child) == .int;
}
pub inline fn type_is_pointer_with_child_unsigned_int_type(comptime T: type) bool {
    const INFO = @typeInfo(T);
    return INFO == .pointer and @typeInfo(INFO.pointer.child) == .int and @typeInfo(INFO.pointer.child).int.signedness == .unsigned;
}
pub inline fn type_is_pointer_with_child_signed_int_type(comptime T: type) bool {
    const INFO = @typeInfo(T);
    return INFO == .pointer and @typeInfo(INFO.pointer.child) == .int and @typeInfo(INFO.pointer.child).int.signedness == .signed;
}
pub inline fn type_is_pointer_with_child_float_type(comptime T: type) bool {
    const INFO = @typeInfo(T);
    return INFO == .pointer and @typeInfo(INFO.pointer.child) == .float;
}

pub inline fn pointer_field_child_type(comptime T: type, comptime field: []const u8) type {
    return @typeInfo(@FieldType(T, field)).pointer.child;
}
pub inline fn pointer_child_type(comptime T: type) type {
    switch (KindInfo.get_kind_info(T)) {
        .OPTIONAL => |OPTIONAL| {
            switch (KindInfo.get_kind_info(OPTIONAL.child)) {
                .POINTER => |POINTER| return POINTER.child,
                else => {},
            }
        },
        .POINTER => |POINTER| return POINTER.child,
        else => {},
    }
    assert_unreachable(@src(), "type `{s}` is not a pointer type", .{@typeName(T)});
}
pub inline fn pointer_child_child_type(comptime T: type) type {
    return pointer_child_type(pointer_child_type(T));
}
pub inline fn pointer_type_has_sentinel(comptime T: type) bool {
    return @typeInfo(T).pointer.sentinel_ptr != null;
}
pub inline fn pointer_type_sentinel(comptime T: type) *const @typeInfo(T).pointer.child {
    return @ptrCast(@alignCast(@typeInfo(T).pointer.sentinel_ptr.?));
}
pub inline fn pointer_is_c_pointer(comptime T: type) bool {
    return @typeInfo(T).pointer.size == .c;
}
pub inline fn pointer_might_be_zero(comptime T: type) bool {
    return @typeInfo(T).pointer.size == .c or @typeInfo(T).pointer.is_allowzero;
}
pub inline fn pointer_is_zero(ptr: anytype) bool {
    return @intFromPtr(ptr) == 0;
}
pub inline fn type_has_field_with_type(comptime T: type, comptime field: []const u8, comptime T_FIELD: type) bool {
    return @hasField(T, field) and @FieldType(T, field) == T_FIELD;
}
pub inline fn type_has_any_field_with_type(comptime T: type, comptime T_FIELD: type) bool {
    const INFO = @typeInfo(T).@"struct";
    inline for (INFO.field_types) |field_type_| {
        if (field_type_ == T_FIELD) return true;
    }
    return false;
}
pub inline fn type_has_exactly_all_field_types(comptime T: type, comptime T_FIELDS: []const type) bool {
    const found_idx: [T_FIELDS.len]usize = undefined;
    const INFO = @typeInfo(T).@"struct";
    if (INFO.field_names.len != T_FIELDS.len) return false;
    inline for (T_FIELDS, 0..) |find_type, i| {
        comptime var found_match = false;
        inline for (INFO.field_types, 0..) |field_type_, f| {
            if (field_type_ == find_type) {
                comptime var unique: bool = true;
                inline for (found_idx[0..i]) |prev_found_f| {
                    if (prev_found_f == f) {
                        unique = false;
                        break;
                    }
                }
                if (unique) {
                    found_idx[i] = f;
                    found_match = true;
                    break;
                }
            }
        }
        if (!found_match) return false;
    }
    return true;
}
pub inline fn type_has_field_with_any_pointer_type(comptime T: type, comptime field: []const u8) bool {
    return @hasField(T, field) and @typeInfo(@FieldType(T, field)) == .pointer;
}
pub inline fn type_has_field_with_any_integer_type(comptime T: type, comptime field: []const u8) bool {
    return @hasField(T, field) and @typeInfo(@FieldType(T, field)) == .int;
}
pub inline fn type_has_field_with_any_unsigned_integer_type(comptime T: type, comptime field: []const u8) bool {
    return @hasField(T, field) and @typeInfo(@FieldType(T, field)) == .int and @typeInfo(@FieldType(T, field)).int.signedness == .unsigned;
}
pub inline fn type_has_field_with_any_signed_integer_type(comptime T: type, comptime field: []const u8) bool {
    return @hasField(T, field) and @typeInfo(@FieldType(T, field)) == .int and @typeInfo(@FieldType(T, field)).int.signedness == .signed;
}
pub inline fn type_has_field_with_any_float_type(comptime T: type, comptime field: []const u8) bool {
    return @hasField(T, field) and @typeInfo(@FieldType(T, field)) == .float;
}

pub inline fn type_has_decl_with_type(comptime T: type, comptime decl: []const u8, comptime T_DECL: type) bool {
    return @hasDecl(T, decl) and @TypeOf(@field(T, decl)) == T_DECL;
}
pub inline fn type_has_decl_with_type_and_val(comptime T: type, comptime decl: []const u8, comptime T_DECL: type, comptime V_DECL: T_DECL) bool {
    return @hasDecl(T, decl) and @TypeOf(@field(T, decl)) == T_DECL and @field(T, decl) == V_DECL;
}
pub inline fn type_has_decl_with_any_pointer_type(comptime T: type, comptime decl: []const u8) bool {
    return @hasDecl(T, decl) and @typeInfo(@TypeOf(@field(T, decl))) == .pointer;
}
pub inline fn type_has_decl_with_any_integer_type(comptime T: type, comptime decl: []const u8) bool {
    return @hasDecl(T, decl) and @typeInfo(@TypeOf(@field(T, decl))) == .int;
}
pub inline fn type_has_decl_with_any_signed_integer_type(comptime T: type, comptime decl: []const u8) bool {
    return @hasDecl(T, decl) and @typeInfo(@TypeOf(@field(T, decl))) == .int and @typeInfo(@TypeOf(@field(T, decl))).int.signedness == .signed;
}
pub inline fn type_has_decl_with_any_unsigned_integer_type(comptime T: type, comptime decl: []const u8) bool {
    return @hasDecl(T, decl) and @typeInfo(@TypeOf(@field(T, decl))) == .int and @typeInfo(@TypeOf(@field(T, decl))).int.signedness == .unsigned;
}
pub inline fn type_has_decl_with_any_float_type(comptime T: type, comptime decl: []const u8) bool {
    return @hasDecl(T, decl) and @typeInfo(@TypeOf(@field(T, decl))) == .float;
}

pub inline fn type_is_pointer_or_slice(comptime T: type) bool {
    return @typeInfo(T) == .pointer;
}
pub inline fn type_is_optional_non_slice_pointer(comptime T: type) bool {
    const INFO = KindInfo.get_kind_info(T);
    return INFO.is_optional() and KindInfo.get_kind_info(INFO.OPTIONAL.child).is_non_slice_pointer();
}
pub inline fn type_is_optional_slice(comptime T: type) bool {
    const INFO = KindInfo.get_kind_info(T);
    return INFO.is_optional() and KindInfo.get_kind_info(INFO.OPTIONAL.child).is_slice();
}
pub inline fn type_is_pointer_or_slice_possibly_optional(comptime T: type) bool {
    const INFO = KindInfo.get_kind_info(T);
    return INFO.is_pointer_or_optional_pointer();
}
pub inline fn type_is_zig_list(comptime T: type, comptime ELEM: type) bool {
    return T == std.ArrayList(ELEM);
}
pub inline fn type_is_zig_list_managed(comptime T: type, comptime ELEM: type) bool {
    return T == std.array_list.Managed(ELEM);
}
pub inline fn type_is_slice(comptime T: type) bool {
    return @typeInfo(T) == .pointer and @typeInfo(T).pointer.size == .slice;
}
pub inline fn type_is_slice_with_child_type(comptime T: type, comptime C: type) bool {
    return @typeInfo(T) == .pointer and @typeInfo(T).pointer.size == .slice and @typeInfo(T).pointer.child == C;
}
pub inline fn type_is_many_item_pointer(comptime T: type) bool {
    return @typeInfo(T) == .pointer and @typeInfo(T).pointer.size == .many;
}
pub inline fn type_is_many_item_pointer_with_child_type(comptime T: type, comptime ELEM: type) bool {
    return @typeInfo(T) == .pointer and @typeInfo(T).pointer.size == .many and @typeInfo(T).pointer.child == ELEM;
}
pub inline fn type_is_many_item_pointer_or_slice(comptime T: type) bool {
    return @typeInfo(T) == .pointer and (@typeInfo(T).pointer.size == .many or @typeInfo(T).pointer.size == .slice);
}
pub inline fn type_is_single_item_pointer(comptime T: type) bool {
    return @typeInfo(T) == .pointer and @typeInfo(T).pointer.size == .one;
}
pub inline fn type_is_slice_or_pointer_to_slice(comptime T: type) bool {
    return @typeInfo(T) == .pointer and (@typeInfo(T).pointer.size == .slice or (@typeInfo(@typeInfo(T).pointer.child) == .pointer and @typeInfo(@typeInfo(T).pointer.child).pointer.size == .slice));
}
pub inline fn pointer_is_slice(comptime T: type) bool {
    return @typeInfo(T).pointer.size == .slice;
}
pub inline fn pointer_is_single(comptime T: type) bool {
    return @typeInfo(T).pointer.size == .one;
}
pub inline fn pointer_is_many(comptime T: type) bool {
    return @typeInfo(T).pointer.size == .many;
}
pub inline fn pointer_is_single_or_many(comptime T: type) bool {
    return @typeInfo(T).pointer.size == .one or @typeInfo(T).pointer.size == .many;
}
pub inline fn pointer_is_single_many_or_c(comptime T: type) bool {
    return @typeInfo(T).pointer.size == .one or @typeInfo(T).pointer.size == .many or @typeInfo(T).pointer.size == .c;
}
pub inline fn type_is_array_or_vector(comptime T: type) bool {
    return @typeInfo(T) == .array or @typeInfo(T) == .vector;
}
pub inline fn type_is_vector(comptime T: type) bool {
    return @typeInfo(T) == .vector;
}
pub inline fn type_is_vector_with_child_type(comptime T: type, comptime CHILD: type) bool {
    return @typeInfo(T) == .vector and @typeInfo(T).vector.child == CHILD;
}
pub inline fn type_is_array(comptime T: type) bool {
    return @typeInfo(T) == .array;
}
pub inline fn type_is_array_with_child_type(comptime T: type, comptime CHILD: type) bool {
    return @typeInfo(T) == .array and @typeInfo(T).array.child == CHILD;
}
pub inline fn type_is_pointer_to_vector_with_child_type(comptime T: type, comptime CHILD: type) bool {
    return @typeInfo(T) == .pointer and @typeInfo(@typeInfo(T).pointer.child) == .vector and @typeInfo(@typeInfo(T).pointer.child).vector.child == CHILD;
}
pub inline fn type_is_pointer_to_vector(comptime T: type) bool {
    return @typeInfo(T) == .pointer and @typeInfo(@typeInfo(T).pointer.child) == .vector;
}
pub inline fn array_or_vector_child_type(comptime T: type) type {
    if (@typeInfo(T) == .array) return @typeInfo(T).array.child;
    return @typeInfo(T).vector.child;
}
pub inline fn pointer_is_mutable(comptime T: type) bool {
    return @typeInfo(T).pointer.is_const == false;
}
pub inline fn pointer_is_immutable(comptime T: type) bool {
    return @typeInfo(T).pointer.is_const == true;
}

pub inline fn type_is_optional(comptime T: type) bool {
    return @typeInfo(T) == .optional;
}
pub inline fn optional_type_child(comptime T: type) type {
    return @typeInfo(T).optional.child;
}
//DEPRECATE
pub inline fn type_is_comptime(comptime T: type) bool {
    return type_is_comptime_only(T);
}
pub inline fn type_is_float(comptime T: type) bool {
    return @typeInfo(T) == .float or @typeInfo(T) == .comptime_float;
}
pub inline fn type_is_float_or_float_vector(comptime T: type) bool {
    return @typeInfo(T) == .float or @typeInfo(T) == .comptime_float or (@typeInfo(T) == .vector and type_is_float(@typeInfo(T).vector.child));
}
pub inline fn type_is_int(comptime T: type) bool {
    return @typeInfo(T) == .int or @typeInfo(T) == .comptime_int;
}
pub inline fn type_is_int_or_int_vector(comptime T: type) bool {
    return @typeInfo(T) == .int or @typeInfo(T) == .comptime_int or (@typeInfo(T) == .vector and type_is_int(@typeInfo(T).vector.child));
}
pub inline fn type_is_int_aligned(comptime T: type) bool {
    return @typeInfo(T) == .int and (MathX.PowerOf2.value_is_aligned_at_least(._8, @bitSizeOf(T)));
}
pub inline fn type_is_numeric(comptime T: type) bool {
    return @typeInfo(T) == .int or @typeInfo(T) == .comptime_int or @typeInfo(T) == .float or @typeInfo(T) == .comptime_float;
}
pub inline fn type_is_numeric_not_comptime(comptime T: type) bool {
    return @typeInfo(T) == .int or @typeInfo(T) == .float;
}

pub const FlatPtrInfo = struct {
    addr: usize = 0,
    len: usize = 0,

    pub fn equals(self: FlatPtrInfo, other: FlatPtrInfo) bool {
        if (self.was_not_pointer or other.was_not_pointer) return false;
        if (self.is_null != other.is_null) return false;
        return ( //
            (self.addr == other.addr) and
                (self.len == other.len) //
        );
    }
};

pub fn get_flat_ptr_info(ptr: anytype) FlatPtrInfo {
    const T = @TypeOf(ptr);
    const INFO = KindInfo.get_kind_info(T);
    switch (INFO) {
        .POINTER => |POINTER| {
            switch (POINTER.size) {
                .one, .c, .many => {
                    return FlatPtrInfo{
                        .addr = @intFromPtr(ptr),
                        .len = 1,
                    };
                },
                .slice => {
                    return FlatPtrInfo{
                        .addr = @intFromPtr(ptr.ptr),
                        .len = ptr.len,
                    };
                },
            }
        },
        .OPTIONAL => |OPTIONAL| {
            const INFO_2 = KindInfo.get_kind_info(OPTIONAL.child);
            switch (INFO_2) {
                .POINTER => |POINTER| {
                    if (ptr == null) return FlatPtrInfo{
                        .addr = 0,
                        .len = 0,
                    };
                    switch (POINTER.size) {
                        .one, .c, .many => {
                            return FlatPtrInfo{
                                .addr = @intFromPtr(ptr.?),
                                .len = 1,
                            };
                        },
                        .slice => {
                            return FlatPtrInfo{
                                .addr = @intFromPtr(ptr.?.ptr),
                                .len = ptr.?.len,
                            };
                        },
                    }
                },
                else => assert_unreachable(@src(), "type was not a pointer, got `{s}`", .{@typeName(T)}),
            }
        },
        else => assert_unreachable(@src(), "type was not a pointer, got `{s}`", .{@typeName(T)}),
    }
}

pub const PointerFinalChild = struct {
    TYPE: type,
    DEPTH: u32 = 0,
};

pub inline fn DeepestPointerChild(comptime T: type) PointerFinalChild {
    const INFO = KindInfo.get_kind_info(T);
    comptime var result = PointerFinalChild{ .TYPE = T };
    deeper: switch (INFO) {
        .POINTER => |POINTER| {
            result.TYPE = POINTER.child;
            result.DEPTH += 1;
            continue :deeper KindInfo.get_kind_info(result.TYPE);
        },
        else => return result,
    }
}

pub fn unrwap_all_pointers(val: anytype) DeepestPointerChild(@TypeOf(val)).TYPE {
    const T = @TypeOf(val);
    const UNWRAP = DeepestPointerChild(T);
    if (UNWRAP.DEPTH == 0) return val;
    var d: u32 = 1;
    var addr: usize = @intFromPtr(val);
    while (d < UNWRAP.DEPTH) : (d += 1) {
        const next_addr_ptr: *const usize = @ptrFromInt(addr);
        addr = next_addr_ptr.*;
    }
    const final_ptr: *const UNWRAP.TYPE = @ptrFromInt(addr);
    return final_ptr.*;
}

pub const NumericTransform = enum(u8) {
    NONE_NEEDED,
    INT_TO_INT,
    FLOAT_TO_FLOAT,
    FLOAT_TO_INT,
    INT_TO_FLOAT,
    @"BIT_CAST_SIGNED => INT_TO_INT",
    @"BIT_CAST_SIGNED => INT_TO_FLOAT",
    @"BIT_CAST_UNSIGNED => INT_TO_INT",
    @"BIT_CAST_UNSIGNED => INT_TO_FLOAT",
    @"BIT_CAST_FLOAT => FLOAT_TO_FLOAT",
    @"BIT_CAST_FLOAT => FLOAT_TO_INT",
    @"ENUM_TO_INT => INT_TO_INT",
    @"ENUM_TO_INT => INT_TO_FLOAT",
    @"BOOL_TO_INT => INT_TO_INT",
    @"BOOL_TO_INT => INT_TO_FLOAT",
    @"PTR_TO_INT => INT_TO_INT",
    @"PTR_TO_INT => INT_TO_FLOAT",

    pub fn transform(comptime self: NumericTransform, in: anytype, comptime OUT: type) OUT {
        const IN = @TypeOf(in);
        switch (self) {
            NumericTransform.NONE_NEEDED => {
                return in;
            },
            NumericTransform.INT_TO_INT => {
                return @intCast(in);
            },
            NumericTransform.FLOAT_TO_FLOAT => {
                return @floatCast(in);
            },
            NumericTransform.FLOAT_TO_INT => {
                return @intFromFloat(in);
            },
            NumericTransform.INT_TO_FLOAT => {
                return @floatFromInt(in);
            },
            NumericTransform.@"BIT_CAST_SIGNED => INT_TO_INT" => {
                return @intCast(@as(SignedIntegerWithSameSize(IN), @bitCast(in)));
            },
            NumericTransform.@"BIT_CAST_SIGNED => INT_TO_FLOAT" => {
                return @floatFromInt(@as(SignedIntegerWithSameSize(IN), @bitCast(in)));
            },
            NumericTransform.@"BIT_CAST_UNSIGNED => INT_TO_INT" => {
                return @intCast(@as(UnsignedIntegerWithSameSize(IN), @bitCast(in)));
            },
            NumericTransform.@"BIT_CAST_UNSIGNED => INT_TO_FLOAT" => {
                return @floatFromInt(@as(UnsignedIntegerWithSameSize(IN), @bitCast(in)));
            },
            NumericTransform.@"BIT_CAST_FLOAT => FLOAT_TO_FLOAT" => {
                return @floatCast(@as(FloatWithSameSize(IN), @bitCast(in)));
            },
            NumericTransform.@"BIT_CAST_FLOAT => FLOAT_TO_INT" => {
                return @intFromFloat(@as(FloatWithSameSize(IN), @bitCast(in)));
            },
            NumericTransform.@"ENUM_TO_INT => INT_TO_INT" => {
                return @intCast(@as(enum_tag_type(IN), @fromBackingInt(@intCast(in))));
            },
            NumericTransform.@"ENUM_TO_INT => INT_TO_FLOAT" => {
                return @floatFromInt(@as(enum_tag_type(IN), @fromBackingInt(@intCast(in))));
            },
            NumericTransform.@"BOOL_TO_INT => INT_TO_INT" => {
                return @intCast(@intFromBool(in));
            },
            NumericTransform.@"BOOL_TO_INT => INT_TO_FLOAT" => {
                return @floatFromInt(@intFromBool(in));
            },
            NumericTransform.@"PTR_TO_INT => INT_TO_INT" => {
                return @intCast(@intFromPtr(in));
            },
            NumericTransform.@"PTR_TO_INT => INT_TO_FLOAT" => {
                return @floatFromInt(@intFromPtr(in));
            },
        }
    }
};
pub inline fn numeric_equivalent_type_and_transform(comptime T: type) struct { type, NumericTransform } {
    const INFO = KindInfo.get_kind_info(T);
    switch (INFO) {
        .INT => return .{ T, NumericTransform.NONE_NEEDED },
        .FLOAT => return .{ T, NumericTransform.NONE_NEEDED },
        .BOOL => return .{ u1, NumericTransform.@"BOOL_TO_INT => INT_TO_INT" },
        .ENUM => |ENUM| return .{ ENUM.tag_type, NumericTransform.@"ENUM_TO_INT => INT_TO_INT" },
        .STRUCT => |STRUCT| {
            assert_with_reason(STRUCT.backing_integer != null, @src(), "only packed structs have numeric equivalent types, got non-packed struct `{s}`", .{@typeName(T)});
            .{ STRUCT.backing_integer.?, NumericTransform.@"BIT_CAST_UNSIGNED => INT_TO_INT" };
        },
        .UNION => |UNION| {
            assert_with_reason(UNION.layout != .@"packed", @src(), "only packed unions have numeric equivalent types, got non-packed struct `{s}`", .{@typeName(T)});
            return .{ @Int(.unsigned, @bitSizeOf(UNION)), NumericTransform.@"BIT_CAST_UNSIGNED => INT_TO_INT" };
        },
        .POINTER => return .{ usize, NumericTransform.@"PTR_TO_INT => INT_TO_INT" },
        .OPTIONAL => |OPTIONAL| {
            const CHILD_INFO = KindInfo.get_kind_info(OPTIONAL.child);
            assert_with_reason(CHILD_INFO == .POINTER, @src(), "only optional pointers have numeric equivalent types, got type `{s}`", .{@typeName(T)});
            return .{ usize, NumericTransform.@"PTR_TO_INT => INT_TO_INT" };
        },
        .COMPTIME_FLOAT => return .{ f64, NumericTransform.FLOAT_TO_FLOAT },
        .COMPTIME_INT => return .{ u64, NumericTransform.INT_TO_INT },
        else => assert_unreachable(@src(), "kind `{s}`, type `{s}` has no numeric equivalent type", .{ @tagName(INFO), @typeName(T) }),
    }
}
pub inline fn type_is_equatable(comptime T: type) bool {
    const I = @typeInfo(T);
    return I == .int or I == .comptime_int or I == .float or I == .comptime_float or I == .@"enum" or I == .bool;
}
pub inline fn type_is_unsigned_int(comptime T: type) bool {
    return @typeInfo(T) == .int and @typeInfo(T).int.signedness == .unsigned;
}
pub inline fn type_is_comptime_or_unsigned_int(comptime T: type) bool {
    return @typeInfo(T) == .comptime_int or (@typeInfo(T) == .int and @typeInfo(T).int.signedness == .unsigned);
}
pub inline fn type_is_comptime_or_signed_int(comptime T: type) bool {
    return @typeInfo(T) == .comptime_int or (@typeInfo(T) == .int and @typeInfo(T).int.signedness == .signed);
}
pub inline fn type_is_unsigned_int_aligned(comptime T: type) bool {
    switch (T) {
        u8, u16, u32, u64, u128, usize => return true,
        else => return false,
    }
}
pub inline fn type_is_signed_int(comptime T: type) bool {
    return @typeInfo(T) == .int and @typeInfo(T).int.signedness == .signed;
}
pub inline fn type_is_signed_int_aligned(comptime T: type) bool {
    switch (T) {
        i8, i16, i32, i64, i128, isize => return true,
        else => return false,
    }
}
pub inline fn type_is_bool(comptime T: type) bool {
    return T == bool;
}
pub inline fn type_is_enum(comptime T: type) bool {
    return @typeInfo(T) == .@"enum";
}
pub inline fn type_is_enum_with_backing_integer(comptime T: type, comptime INT: type) bool {
    return @typeInfo(T) == .@"enum" and @typeInfo(T).@"enum".tag_type == INT;
}
pub inline fn type_is_exhaustive_enum(comptime T: type) bool {
    return @typeInfo(T) == .@"enum" and @typeInfo(T).@"enum".mode == .exhaustive;
}
pub inline fn type_is_non_exhaustive_enum(comptime T: type) bool {
    return @typeInfo(T) == .@"enum" and @typeInfo(T).@"enum".mode == .nonexhaustive;
}
pub inline fn type_is_exhaustive_enum_with_backing_integer(comptime T: type, comptime INT: type) bool {
    const INFO = @typeInfo(T);
    if (INFO != .@"enum") return false;
    const EINFO = INFO.@"enum";
    return EINFO.tag_type == INT and EINFO.mode == .exhaustive;
}
pub inline fn type_is_non_exhaustive_enum_with_backing_integer(comptime T: type, comptime INT: type) bool {
    const INFO = @typeInfo(T);
    if (INFO != .@"enum") return false;
    const EINFO = INFO.@"enum";
    return EINFO.tag_type == INT and EINFO.mode == .nonexhaustive;
}
pub inline fn type_is_union(comptime T: type) bool {
    return @typeInfo(T) == .@"union";
}
pub inline fn type_is_packed_union(comptime T: type) bool {
    return @typeInfo(T) == .@"union" and @typeInfo(T).@"union".backing_integer != null;
}
pub inline fn type_is_packed_union_with_backing_type(comptime T: type, comptime INT: type) bool {
    return @typeInfo(T) == .@"union" and @typeInfo(T).@"union".backing_integer != null and @typeInfo(T).@"union".backing_integer.? == INT;
}
pub inline fn type_is_struct(comptime T: type) bool {
    return @typeInfo(T) == .@"struct";
}
pub inline fn type_is_packed_struct(comptime T: type) bool {
    return @typeInfo(T) == .@"struct" and @typeInfo(T).@"struct".backing_integer != null;
}
pub inline fn type_is_packed_struct_with_backing_type(comptime T: type, comptime INT: type) bool {
    return @typeInfo(T) == .@"struct" and @typeInfo(T).@"struct".backing_integer != null and @typeInfo(T).@"struct".backing_integer.? == INT;
}
pub inline fn type_is_tuple(comptime T: type) bool {
    return @typeInfo(T) == .@"struct" and @typeInfo(T).@"struct".is_tuple == true;
}
pub inline fn type_is_void(comptime T: type) bool {
    return @typeInfo(T) == .void;
}
pub inline fn type_is_func(comptime T: type) bool {
    return @typeInfo(T) == .@"fn";
}

pub inline fn type_is_one_of(comptime T: type, comptime Ts: []const type) bool {
    inline for (Ts) |Tt| {
        if (T == Tt) return true;
    }
    return false;
}

pub inline fn type_name_list(comptime Ts: []const type) [:0]const u8 {
    comptime var S: [:0]const u8 = "{ ";
    inline for (Ts) |T| {
        S = S ++ @typeName(T) ++ " ";
    }
    S = S ++ "}";
    return S;
}

pub inline fn integer_type_A_has_bits_greater_than_B(comptime A: type, comptime B: type) bool {
    return @typeInfo(A).int.bits > @typeInfo(B).int.bits;
}

pub inline fn integer_type_A_has_bits_greater_than_N(comptime A: type, comptime N: comptime_int) bool {
    return @typeInfo(A).int.bits > N;
}

pub inline fn integer_type_A_has_bits_greater_than_or_equal_to_B(comptime A: type, comptime B: type) bool {
    return @typeInfo(A).int.bits >= @typeInfo(B).int.bits;
}

pub inline fn integer_type_A_has_bits_greater_than_or_equal_to_N(comptime A: type, comptime N: comptime_int) bool {
    return @typeInfo(A).int.bits >= N;
}
pub fn union_and_enum_have_exact_same_fields(comptime UNION: type, comptime ENUM: type) bool {
    const U_INFO = @typeInfo(UNION).@"union";
    const E_INFO = @typeInfo(ENUM).@"enum";
    next_union_field: inline for (U_INFO.field_names) |u_field_name| {
        inline for (E_INFO.field_names) |e_field_name| {
            if (std.mem.eql(u8, u_field_name, e_field_name)) {
                continue :next_union_field;
            }
        }
        return false;
    }
    return true;
}
pub inline fn type_is_struct_with_all_fields_same_type(comptime T: type, comptime F: type) bool {
    const INFO = @typeInfo(T);
    switch (INFO) {
        .@"struct" => {},
        else => return false,
    }
    const STRUCT = INFO.@"struct";
    inline for (STRUCT.field_types) |field_type_| {
        if (field_type_ != F) return false;
    }
    return true;
}
pub inline fn two_structs_have_exact_same_field_names_and_order(comptime A: type, comptime B: type) bool {
    const INFO_A = @typeInfo(A);
    const INFO_B = @typeInfo(B);
    const STRUCT_A = INFO_A.@"struct";
    const STRUCT_B = INFO_B.@"struct";
    if (STRUCT_A.field_names.len != STRUCT_B.field_names.len) return false;
    inline for (STRUCT_A.field_names, STRUCT_B.field_names) |field_a_name, field_b_name| {
        if (!std.mem.eql(u8, field_a_name, field_b_name)) {
            return false;
        }
    }
    return true;
}
pub inline fn type_is_struct_with_all_decls_same_type(comptime T: type, comptime D: type) bool {
    const INFO = @typeInfo(T);
    switch (INFO) {
        .@"struct" => {},
        else => return false,
    }
    const STRUCT = INFO.@"struct";
    inline for (STRUCT.decls) |decl| {
        if (@TypeOf(@field(T, decl.name)) != D) return false;
    }
    return true;
}
pub inline fn type_is_struct_with_all_fields_same_type_any(comptime T: type) bool {
    const INFO = @typeInfo(T);
    switch (INFO) {
        .@"struct" => {},
        else => return false,
    }
    const STRUCT = INFO.@"struct";
    const FIELD_TYPE = STRUCT.fields[0].type;
    inline for (STRUCT.fields[1..]) |field| {
        if (field.type != FIELD_TYPE) return false;
    }
    return true;
}
pub inline fn type_is_union_with_all_fields_same_type(comptime T: type, comptime F: type) bool {
    const INFO = @typeInfo(T);
    switch (INFO) {
        .@"union" => {},
        else => return false,
    }
    const UNION = INFO.@"union";
    for (UNION.field_types) |field_type_| {
        if (field_type_ != F) return false;
    }
    return true;
}
pub inline fn type_class(comptime T: type) std.lang.TypeId {
    return comptime std.meta.activeTag(@typeInfo(T));
}
pub inline fn type_is_struct_with_all_fields_same_type_class(comptime T: type, comptime TYPE_ID: std.lang.TypeId) bool {
    const INFO = @typeInfo(T);
    switch (INFO) {
        .@"struct" => {},
        else => return false,
    }
    const STRUCT = INFO.@"struct";
    for (STRUCT.field_types) |field_type_| {
        if (type_class(field_type_) != TYPE_ID) return false;
    }
    return true;
}
pub inline fn type_is_union_with_all_fields_same_type_class(comptime T: type, comptime TYPE_ID: std.lang.TypeId) bool {
    const INFO = @typeInfo(T);
    switch (INFO) {
        .@"union" => {},
        else => return false,
    }
    const UNION = INFO.@"union";
    for (UNION.field_types) |field_type_| {
        if (type_class(field_type_) != TYPE_ID) return false;
    }
    return true;
}
pub inline fn type_is_union_with_all_fields_an_enum_type_with_all_tag_values_from_0_to_max_with_no_gaps(comptime T: type) bool {
    const INFO = @typeInfo(T);
    switch (INFO) {
        .@"union" => {},
        else => return false,
    }
    const UNION = INFO.@"union";
    for (UNION.field_types) |field_type_| {
        const FINFO = @typeInfo(field_type_);
        switch (FINFO) {
            .@"enum" => {
                if (!all_enum_values_start_from_zero_with_no_gaps(FINFO.type)) return false;
            },
            else => return false,
        }
    }
    return true;
}
pub inline fn type_is_struct_with_all_fields_an_enum_type_with_all_tag_values_from_0_to_max_with_no_gaps(comptime T: type) bool {
    const INFO = @typeInfo(T);
    switch (INFO) {
        .@"struct" => {},
        else => return false,
    }
    const STRUCT = INFO.@"struct";
    for (STRUCT.field_types) |field_type_| {
        const FINFO = @typeInfo(field_type_);
        switch (FINFO) {
            .@"enum" => {
                if (!all_enum_values_start_from_zero_with_no_gaps(FINFO.type)) return false;
            },
            else => return false,
        }
    }
    return true;
}

pub inline fn type_has_method_with_signature(comptime TYPE: type, comptime NAME: []const u8, comptime INPUTS: []const builtin.Type.Fn.Param, comptime OUTPUT: ?type) bool {
    if (!@hasDecl(TYPE, NAME)) return false;
    if (@typeInfo(@TypeOf(@field(TYPE, NAME))) != .@"fn") return false;
    const FN_INFO = @typeInfo(@TypeOf(@field(TYPE, NAME))).@"fn";
    if (FN_INFO.return_type == null) {
        if (OUTPUT != null) return false;
    } else {
        if (OUTPUT == null) return false;
        if (FN_INFO.return_type.? != OUTPUT.?) return false;
    }
    const INS = FN_INFO.params;
    if (INS.len != INPUTS.len) return false;
    for (INS[0..], INPUTS[0..]) |got_in, exp_in| {
        if (got_in.is_generic != exp_in.is_generic) return false;
        if (got_in.is_noalias != exp_in.is_noalias) return false;
        if (got_in.type == null) {
            if (exp_in.type != null) return false;
        } else {
            if (exp_in.type == null) return false;
            if (got_in.type.? != exp_in.type.?) return false;
        }
    }
    return true;
}

pub fn type_is_instantiable(comptime T: type) bool {
    return switch (@typeInfo(T)) {
        .noreturn,
        .@"opaque",
        .frame,
        .@"anyframe",
        .type,
        => false,
        // All other type patterns are generally safe for @sizeOf / @alignOf
        else => true,
    };
}

pub fn real_type_of(t: anytype) type {
    const T = @TypeOf(t);
    return real_type(T);
}

pub fn real_type(comptime T: type) type {
    return switch (@typeInfo(T)) {
        .comptime_int => u64,
        .comptime_float => f64,
        else => T,
    };
}

pub fn ptr_element_type(comptime POINTER_OR_SLICE: type) type {
    const INFO = @typeInfo(POINTER_OR_SLICE);
    assert_with_reason(INFO == .pointer, @src(), "type of `POINTER_OR_SLICE` must be a pointer type, got type `{s}`", .{@typeName(POINTER_OR_SLICE)});
    const PTR = INFO.pointer;
    return PTR.child;
}

// pub inline fn all_struct_fields_are_same_type(comptime T: type, comptime T_FIELD: type) bool {}

pub fn is_valid_value_for_enum(comptime ENUM_TYPE: type, int_value: anytype) bool {
    const enum_info = @typeInfo(ENUM_TYPE).@"enum";
    if (!enum_info.mode == .exhaustive) {
        if (std.math.cast(enum_info.tag_type, int_value) == null) return false;
        return true;
    }

    const ordered_values = comptime make: {
        var arr: [enum_info.field_names.len]enum_info.tag_type = undefined;
        var len: usize = 0;
        while (len < enum_info.field_names.len) : (len += 1) {
            const ins_idx = BinarySearch.simple_binary_search_insert_index(enum_info.tag_type, false, arr[0..len], enum_info.fields[len].value);
            mem.copyBackwards(enum_info.tag_type, arr[ins_idx + 1 .. len + 1], arr[ins_idx..len]);
            arr[ins_idx] = enum_info.fields[len].value;
        }
        break :make arr;
    };

    if (BinarySearch.simple_binary_search(enum_info.tag_type, ordered_values[0..], int_value) == null) return false;
    return true;
}

pub fn is_valid_tag_name_for_enum(comptime ENUM_TYPE: type, tag_name: [:0]const u8) bool {
    const enum_info = @typeInfo(ENUM_TYPE).@"enum";
    for (enum_info.field_names) |field_name| {
        if (std.mem.eql(u8, field_name, tag_name)) return true;
    }
    return false;
}

pub fn make_slice_from_sentinel_ptr(comptime T: type, comptime S: T, ptr: [*:S]T) [:S]T {
    var i: usize = 0;
    while (ptr[i] != S) : (i += 1) {}
    return ptr[0..i :S];
}

pub fn make_const_slice_from_sentinel_ptr(comptime T: type, comptime S: T, ptr: [*:S]const T) [:S]T {
    var i: usize = 0;
    while (ptr[i] != S) : (i += 1) {}
    return ptr[0..i :S];
}

pub fn make_slice_from_sentinel_ptr_max_len(comptime T: type, comptime S: T, ptr: [*:S]T, max_len: usize) [:S]T {
    var i: usize = 0;
    while (ptr[i] != S and i < max_len) : (i += 1) {}
    return ptr[0..i :S];
}

pub fn make_const_slice_from_sentinel_ptr_max_len(comptime T: type, comptime S: T, ptr: [*:S]const T, max_len: usize) [:S]T {
    var i: usize = 0;
    while (ptr[i] != S and i < max_len) : (i += 1) {}
    return ptr[0..i :S];
}

pub fn get_mem_len(mem_val: anytype, comptime IDX: type) IDX {
    const T = @TypeOf(mem_val);
    const INFO = KindInfo.get_kind_info(T);
    switch (INFO) {
        .POINTER => |POINTER| {
            const CHILD_INFO = KindInfo.get_kind_info(POINTER.child);
            switch (POINTER.size) {
                .one, .c => switch (CHILD_INFO) {
                    .ARRAY => |ARRAY| {
                        return @intCast(ARRAY.len);
                    },
                    .VECTOR => |VECTOR| {
                        return @intCast(VECTOR.len);
                    },
                    else => return 1,
                },
                .many => return math.maxInt(IDX),
                .slice => return @intCast(mem_val.len),
            }
        },
        .ARRAY => |ARRAY| {
            return @intCast(ARRAY.len);
        },
        .VECTOR => |VECTOR| {
            return @intCast(VECTOR.len);
        },
        .OPTIONAL => |OPTIONAL| {
            const PAYLOAD_INFO = KindInfo.get_kind_info(OPTIONAL.child);
            switch (PAYLOAD_INFO) {
                .POINTER => |POINTER| {
                    if (mem_val == null) return 0;
                    const CHILD_INFO = KindInfo.get_kind_info(POINTER.child);
                    switch (POINTER.size) {
                        .one, .c => switch (CHILD_INFO) {
                            .ARRAY => |ARRAY| {
                                return @intCast(ARRAY.len);
                            },
                            .VECTOR => |VECTOR| {
                                return @intCast(VECTOR.len);
                            },
                            else => return 1,
                        },
                        .many => return math.maxInt(IDX),
                        .slice => return @intCast(mem_val.?.len),
                    }
                },
                .ARRAY => |ARRAY| {
                    if (mem_val == null) return 0;
                    return @intCast(ARRAY.len);
                },
                .VECTOR => |VECTOR| {
                    if (mem_val == null) return 0;
                    return @intCast(VECTOR.len);
                },
                else => {
                    if (Id.GoolibTypeData.lookup_type_data(T)) |data| {
                        if (data.category == .SLICE or data.category == .LIST) {
                            return @intCast(mem_val.len);
                        }
                    }
                    assert_unreachable(@src(), "type `{s}` does not have a len", .{@typeName(T)});
                },
            }
        },
        else => {
            if (Id.GoolibTypeData.lookup_type_data(T)) |data| {
                if (data.category == .SLICE or data.category == .LIST) {
                    return @intCast(mem_val.len);
                }
            }
            assert_unreachable(@src(), "type `{s}` does not have a len", .{@typeName(T)});
        },
    }
}

pub fn get_mem_ptr_addr(mem_val: anytype) usize {
    const T = @TypeOf(mem_val);
    const INFO = KindInfo.get_kind_info(T);
    switch (INFO) {
        .POINTER, .OPTIONAL => {
            return @intFromPtr(mem_val);
        },
        else => {
            if (Id.GoolibTypeData.lookup_type_data(T)) |data| {
                if (data.category == .POINTER or data.category == .SLICE or data.category == .LIST) {
                    return @intFromPtr(mem_val.ptr);
                }
            }
            assert_unreachable(@src(), "type `{s}` does not have a pointer field/value", .{@typeName(T)});
        },
    }
}

pub fn get_ptr_len(ptr: anytype) usize {
    const T = @TypeOf(ptr);
    const I = @typeInfo(T);
    switch (I) {
        .pointer => |INFO| {
            switch (INFO.size) {
                .slice => {
                    return ptr.len;
                },
                .many => {
                    assert_with_reason(INFO.sentinel_ptr != null, @src(), "many-item pointers must have sentinel values to find their length", .{});
                    const sent_ptr: *const INFO.child = @ptrCast(@alignCast(INFO.sentinel_ptr.?));
                    const sent = sent_ptr.*;
                    var i: usize = 0;
                    while (ptr[i] != sent) : (i += 1) {}
                    return i;
                },
                else => assert_with_reason(false, @src(), "only slices or many-item pointers with sentinel values can return their length", .{}),
            }
        },
        else => assert_with_reason(false, @src(), "`ptr` must be a pointer type, got type {s}", .{@typeName(T)}),
    }
}

pub fn can_get_ptr_len(comptime ptr_type: type) bool {
    const T = ptr_type;
    const I = @typeInfo(T);
    switch (I) {
        .pointer => |INFO| {
            switch (INFO.size) {
                .slice => {
                    return true;
                },
                .many => {
                    return INFO.sentinel_ptr != null;
                },
                else => return false,
            }
        },
        else => return false,
    }
}

pub inline fn enum_tag_type(comptime T: type) type {
    const TI = @typeInfo(T);
    assert_with_reason(TI == .@"enum", @src(), "`T` must be an enum type", .{});
    const E_INFO = TI.@"enum";
    return E_INFO.tag_type;
}

pub inline fn union_tag_type(comptime T: type) type {
    const TI = @typeInfo(T);
    assert_with_reason(TI == .@"union", @src(), "`T` must be an union type", .{});
    const U_INFO = TI.@"union";
    assert_with_reason(U_INFO.tag_type != null, @src(), "union type `{s}` has no defined tag type", .{@typeName(T)});
    return U_INFO.tag_type.?;
}

pub inline fn union_tag(union_val: anytype) union_tag_type(@TypeOf(union_val)) {
    return @fromBackingInt(@intCast(@backingInt(union_val)));
}

pub fn is_error(error_union: anytype) bool {
    return if (error_union) |_| false else |_| true;
}

pub fn not_error(error_union: anytype) bool {
    return if (error_union) |_| true else |_| false;
}

pub fn both_or_neither_null(a: anytype, b: anytype) bool {
    var c: u8 = @intCast(@intFromBool(a == null));
    c += @intCast(@intFromBool(b == null));
    return c != 1;
}

pub fn unimplemented_5_params(comptime NAME: []const u8, comptime P1: type, comptime P2: type, comptime P3: type, comptime P4: type, comptime P5: type, comptime OUT: type) fn (P1, P2, P3, P4, P5) OUT {
    const PROTO = struct {
        fn FUNC(_: P1, _: P2, _: P3, _: P4, _: P5) OUT {
            assert_with_reason(false, null, "function {s} is not implemented.", .{NAME});
            unreachable;
        }
    };
    return PROTO.FUNC;
}
pub fn unimplemented_4_params(comptime NAME: []const u8, comptime P1: type, comptime P2: type, comptime P3: type, comptime P4: type, comptime OUT: type) fn (P1, P2, P3, P4) OUT {
    const PROTO = struct {
        fn FUNC(_: P1, _: P2, _: P3, _: P4) OUT {
            assert_with_reason(false, null, "function {s} is not implemented.", .{NAME});
            unreachable;
        }
    };
    return PROTO.FUNC;
}
pub fn unimplemented_3_params(comptime NAME: []const u8, comptime P1: type, comptime P2: type, comptime P3: type, comptime OUT: type) fn (P1, P2, P3) OUT {
    const PROTO = struct {
        fn FUNC(_: P1, _: P2, _: P3) OUT {
            assert_with_reason(false, null, "function {s} is not implemented.", .{NAME});
            unreachable;
        }
    };
    return PROTO.FUNC;
}
pub fn unimplemented_2_params(comptime NAME: []const u8, comptime P1: type, comptime P2: type, comptime OUT: type) fn (P1, P2) OUT {
    const PROTO = struct {
        fn FUNC(_: P1, _: P2) OUT {
            assert_with_reason(false, null, "function {s} is not implemented.", .{NAME});
            unreachable;
        }
    };
    return PROTO.FUNC;
}
pub fn unimplemented_1_params(comptime NAME: []const u8, comptime P1: type, comptime OUT: type) fn (P1) OUT {
    const PROTO = struct {
        fn FUNC(_: P1) OUT {
            assert_with_reason(false, null, "function {s} is not implemented.", .{NAME});
            unreachable;
        }
    };
    return PROTO.FUNC;
}
pub fn unimplemented_0_params(comptime NAME: []const u8, comptime OUT: type) fn () OUT {
    const PROTO = struct {
        fn FUNC() OUT {
            assert_with_reason(false, null, "function {s} is not implemented.", .{NAME});
            unreachable;
        }
    };
    return PROTO.FUNC;
}

pub fn child_type(comptime T: type) type {
    const I = @typeInfo(T);
    switch (I) {
        .pointer => |P| {
            return P.child;
        },
        .array => |A| {
            return A.child;
        },
        .vector => |V| {
            return V.child;
        },
        else => {
            Assert.assert_unreachable(@src(), "type {s} does not have a child type", .{@typeName(T)});
        },
    }
}

pub fn child_type_or_type(comptime T: type) type {
    const I = @typeInfo(T);
    switch (I) {
        .pointer => |P| {
            return P.child;
        },
        .array => |A| {
            return A.child;
        },
        .vector => |V| {
            return V.child;
        },
        else => {
            return T;
        },
    }
}

pub fn type_has_equals(comptime T: type) bool {
    const I = @typeInfo(T);
    switch (I) {
        .comptime_int, .comptime_float, .bool, .@"enum", .int, .float, .type, .enum_literal => return true,
        .@"struct" => {
            if (type_has_method_with_signature(T, "equals", &.{builtin.Type.Fn.Param{
                .is_generic = false,
                .is_noalias = false,
                .type = T,
            }}, bool)) {
                return true;
            } else {
                return false;
            }
        },
        else => return false,
    }
}

pub const EqualsMode = enum(u8) {
    none,
    native,
    slice,
    method,
};

pub fn type_equals_mode(comptime T: type) EqualsMode {
    const I = @typeInfo(T);
    switch (I) {
        .comptime_int, .comptime_float, .bool, .@"enum", .int, .float, .type, .enum_literal => return .native,
        .@"struct" => {
            if (type_has_method_with_signature(T, "equals", &.{builtin.Type.Fn.Param{
                .is_generic = false,
                .is_noalias = false,
                .type = T,
            }}, bool)) {
                return .function;
            } else {
                return .none;
            }
        },
        .array => |A| {
            if (type_equals_mode(A.child) != .native) return .none;
            return .slice;
        },
        .vector => |V| {
            if (type_equals_mode(V.child) != .native) return .none;
            return .slice;
        },
        .pointer => |P| {
            switch (P.size) {
                .one => return .native,
                .slice => {
                    if (type_equals_mode(P.child) != .native) return .none;
                    return .slice;
                },
                else => return .none,
            }
        },
        else => return .none,
    }
}

pub fn type_is_comptime_only(comptime T: type) bool {
    switch (@typeInfo(T)) {
        .comptime_int, .comptime_float, .type, .frame => return true,
        .@"struct" => |info| {
            inline for (info.field_types) |field_type_| {
                if (type_is_comptime_only(field_type_)) return true;
            }
            return false;
        },
        .@"union" => |info| {
            inline for (info.field_types) |field_type_| {
                if (type_is_comptime_only(field_type_)) return true;
            }
            return false;
        },
        .array => |info| return type_is_comptime_only(info.child),
        .pointer => |info| return type_is_comptime_only(info.child),
        .vector => |info| return type_is_comptime_only(info.child),
        .optional => |info| return type_is_comptime_only(info.child),
        .error_union => |info| return type_is_comptime_only(info.payload) or type_is_comptime_only(info.error_set),
        else => return false,
    }
}

pub const InterfaceSignatureError = error{
    missing_function,
    function_has_wrong_signature,
    missing_field,
    field_has_wrong_type,
    missing_const_declaration,
    const_declaration_wrong_type,
    const_declaration_wrong_val,
};

//DEPRECATE
pub const InterfaceSignature = struct {
    interface_name: []const u8,
    const_decls: []const ConstDeclDefinition = &.{},
    struct_fields: []const StructFieldDefinition = &.{},
    functions: []const MethodDefinition = &.{},

    pub fn type_fulfills(comptime self: InterfaceSignature, comptime T: type) bool {
        inline for (self.functions) |func| {
            if (func.has_func_error(T) != null) return false;
        }
        inline for (self.const_decls) |const_decl| {
            if (const_decl.has_decl_error(T) != null) return false;
        }
        inline for (self.struct_fields) |field| {
            if (field.has_field_error(T) != null) return false;
        }
        return true;
    }

    pub fn assert_type_fulfills(comptime self: InterfaceSignature, comptime T: type, comptime src_loc: ?SourceLocation) void {
        inline for (self.functions) |func| {
            if (func.has_func_error(T)) |err| switch (err) {
                InterfaceSignatureError.missing_function => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` is missing function `{s}`", .{ self.interface_name, @typeName(T), func.name }),
                InterfaceSignatureError.function_has_wrong_signature => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` function `{s}` does not match the needed signature `{s}`, got `{s}`", .{ self.interface_name, @typeName(T), func.name, @typeName(func.signature_builder(T)), @typeName(@TypeOf(@field(T, func.name))) }),
                else => unreachable,
            };
        }
        inline for (self.const_decls) |const_decl| {
            if (const_decl.has_decl_error(T)) |err| switch (err) {
                InterfaceSignatureError.missing_const_declaration => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` is missing constant declaration `{s}`", .{ self.interface_name, @typeName(T), const_decl.name }),
                InterfaceSignatureError.const_declaration_wrong_type => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` constant declaration `{s}` is not the needed type `{s}`, got `{s}`", .{ self.interface_name, @typeName(T), const_decl.name, @typeName(const_decl.T), @typeName(@TypeOf(@field(T, const_decl.name))) }),
                InterfaceSignatureError.const_declaration_wrong_val => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` constant declaration `{s}` does not have the required value `{any}`, got `{any}`", .{ self.interface_name, @typeName(T), const_decl.name, @as(*const const_decl.T, @ptrCast(@alignCast(const_decl.needed_val.?))).*, @field(T, const_decl.name) }),
                else => unreachable,
            };
        }
        inline for (self.struct_fields) |field| {
            if (field.has_field_error(T)) |err| switch (err) {
                InterfaceSignatureError.missing_field => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` is missing field `{s}`", .{ self.interface_name, @typeName(T), field.name }),
                InterfaceSignatureError.field_has_wrong_type => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` field `{s}` is not the correct type `{s}`, got type `{s}`", .{ self.interface_name, @typeName(T), field.name, @typeName(field.T), @typeName(@FieldType(T, field.name)) }),
                else => unreachable,
            };
        }
    }
};

pub const InterfaceSignature2 = struct {
    interface_name: []const u8,
    const_decls: []const ConstDeclDefinition = &.{},
    struct_fields: []const StructFieldDefinition = &.{},
    methods: []const MethodDefinition2 = &.{},
    static_functions: []const StaticFunctionDefinition = &.{},

    pub fn type_fulfills(comptime self: InterfaceSignature2, comptime T: type) bool {
        inline for (self.methods) |method| {
            if (method.has_func_error(T) != null) return false;
        }
        inline for (self.static_functions) |func| {
            if (func.has_func_error(T) != null) return false;
        }
        inline for (self.const_decls) |const_decl| {
            if (const_decl.has_decl_error(T) != null) return false;
        }
        inline for (self.struct_fields) |field| {
            if (field.has_field_error(T) != null) return false;
        }
        return true;
    }

    pub fn assert_type_fulfills_return_base_type(comptime self: InterfaceSignature2, comptime T: type, comptime src_loc: ?SourceLocation) type {
        const BASE_TYPE = switch (@typeInfo(T)) {
            .pointer => |p| p.child,
            else => T,
        };
        inline for (self.methods) |method| {
            if (method.has_func_error(BASE_TYPE)) |err| switch (err) {
                InterfaceSignatureError.missing_function => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` is missing function `{s}`", .{ self.interface_name, @typeName(BASE_TYPE), method.name }),
                InterfaceSignatureError.field_has_wrong_type => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` field `{s}` is not a function type, got type `{s}`", .{ self.interface_name, @typeName(BASE_TYPE), method.name, @typeName(@TypeOf(@field(BASE_TYPE, method.name))) }),
                InterfaceSignatureError.function_has_wrong_signature => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` function `{s}` does not match the needed signature `{s}`, got `{s}`", .{ self.interface_name, @typeName(BASE_TYPE), method.name, @typeName(method.signature), @typeName(@TypeOf(@field(BASE_TYPE, method.name))) }),
                else => unreachable,
            };
        }
        inline for (self.static_functions) |func| {
            if (func.has_func_error(BASE_TYPE)) |err| switch (err) {
                InterfaceSignatureError.missing_function => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` is missing function `{s}`", .{ self.interface_name, @typeName(BASE_TYPE), func.name }),
                InterfaceSignatureError.field_has_wrong_type => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` field `{s}` is not a function type, got type `{s}`", .{ self.interface_name, @typeName(BASE_TYPE), func.name, @typeName(@TypeOf(@field(BASE_TYPE, func.name))) }),
                InterfaceSignatureError.function_has_wrong_signature => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` function `{s}` does not match the needed signature `{s}`, got `{s}`", .{ self.interface_name, @typeName(BASE_TYPE), func.name, @typeName(func.signature), @typeName(@TypeOf(@field(BASE_TYPE, func.name))) }),
                else => unreachable,
            };
        }
        inline for (self.const_decls) |const_decl| {
            if (const_decl.has_decl_error(BASE_TYPE)) |err| switch (err) {
                InterfaceSignatureError.missing_const_declaration => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` is missing constant declaration `{s}`", .{ self.interface_name, @typeName(BASE_TYPE), const_decl.name }),
                InterfaceSignatureError.const_declaration_wrong_type => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` constant declaration `{s}` is not the needed type `{s}`, got `{s}`", .{ self.interface_name, @typeName(BASE_TYPE), const_decl.name, @typeName(const_decl.T), @typeName(@TypeOf(@field(BASE_TYPE, const_decl.name))) }),
                InterfaceSignatureError.const_declaration_wrong_val => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` constant declaration `{s}` does not have the required value `{any}`, got `{any}`", .{ self.interface_name, @typeName(BASE_TYPE), const_decl.name, @as(*const const_decl.T, @ptrCast(@alignCast(const_decl.needed_val.?))).*, @field(BASE_TYPE, const_decl.name) }),
                else => unreachable,
            };
        }
        inline for (self.struct_fields) |field| {
            if (field.has_field_error(BASE_TYPE)) |err| switch (err) {
                InterfaceSignatureError.missing_field => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` is missing field `{s}`", .{ self.interface_name, @typeName(BASE_TYPE), field.name }),
                InterfaceSignatureError.field_has_wrong_type => assert_unreachable(src_loc, "(assert interface `{s}`) type `{s}` field `{s}` is not the correct type `{s}`, got type `{s}`", .{ self.interface_name, @typeName(BASE_TYPE), field.name, @typeName(field.T), @typeName(@FieldType(BASE_TYPE, field.name)) }),
                else => unreachable,
            };
        }
        return BASE_TYPE;
    }
};

pub const RecieverKind = enum {
    VALUE,
    PTR_MUTABLE,
    PTR_CONST,

    pub fn CastType(comptime self: RecieverKind, comptime BaseType: type) type {
        switch (comptime self) {
            .VALUE => return BaseType,
            .PTR_MUTABLE => return *BaseType,
            .PTR_CONST => return *const BaseType,
        }
    }
    pub fn Cast(comptime self: RecieverKind, comptime BaseType: type, val: anytype, comptime target: RecieverKind) self.CastType(BaseType) {
        if (self == target) return val;
        switch (self) {
            .VALUE => assert_unreachable(@src(), "cannot cast a value reciever to a pointer reciever", .{}),
            .PTR_CONST => switch (target) {
                .VALUE => return val.*,
                .PTR_MUTABLE => assert_unreachable(@src(), "cannot cast a constant pointer reciever to a mutable pointer reciever", .{}),
                else => unreachable,
            },
            .PTR_MUTABLE => switch (target) {
                .VALUE => return val.*,
                .PTR_CONST => return @ptrCast(val),
                else => unreachable,
            },
        }
    }
    pub fn assert_can_cast(comptime self: RecieverKind, comptime target: RecieverKind) void {
        switch (self) {
            .VALUE => {
                assert_unreachable(@src(), "cannot cast a value reciever to a pointer reciever", .{});
            },
            .PTR_CONST => {
                switch (target) {
                    .PTR_MUTABLE => {
                        assert_unreachable(@src(), "cannot cast a constant pointer reciever to a mutable pointer reciever", .{});
                    },
                    else => {},
                }
            },
            .PTR_MUTABLE => {},
        }
    }
};

pub const ConstDeclDefinition = struct {
    name: [:0]const u8,
    T: type,
    needed_val: ?*const anyopaque = null,

    pub fn has_decl_error(comptime self: ConstDeclDefinition, comptime T: type) ?InterfaceSignatureError {
        if (!@hasDecl(T, self.name)) return InterfaceSignatureError.missing_const_declaration;
        if (@TypeOf(@field(T, self.name)) != self.T) return InterfaceSignatureError.const_declaration_wrong_type;
        if (self.needed_val) |need_val_opaque| {
            const need_val: *const self.T = @ptrCast(@alignCast(need_val_opaque));
            if (@field(T, self.name) != need_val) return InterfaceSignatureError.const_declaration_wrong_type;
        }
        return null;
    }

    pub fn define_const_decl(comptime name: [:0]const u8, comptime T: type) ConstDeclDefinition {
        return ConstDeclDefinition{
            .name = name,
            .T = T,
            .needed_val = null,
        };
    }
    pub fn define_const_decl_with_val(comptime name: [:0]const u8, comptime T: type, comptime val: *const T) ConstDeclDefinition {
        return ConstDeclDefinition{
            .name = name,
            .T = T,
            .needed_val = @ptrCast(val),
        };
    }
};

pub const StructFieldDefinition = struct {
    name: [:0]const u8,
    T: type,

    pub fn has_field_error(comptime self: StructFieldDefinition, comptime T: type) ?InterfaceSignatureError {
        if (!@hasField(T, self.name)) return InterfaceSignatureError.missing_field;
        if (@FieldType(T, self.name) != self.T) return InterfaceSignatureError.field_has_wrong_type;
        return null;
    }

    pub fn define_field(comptime name: [:0]const u8, comptime T: type) StructFieldDefinition {
        return StructFieldDefinition{
            .name = name,
            .T = T,
        };
    }
};

pub const MethodDefinition = struct {
    name: [:0]const u8,
    signature_builder: fn (comptime BASE_TYPE: type) type,

    pub fn has_func_error(comptime self: MethodDefinition, comptime T: type) ?InterfaceSignatureError {
        if (!@hasDecl(T, self.name)) return InterfaceSignatureError.missing_function;
        const needed_signature = self.signature_builder(T);
        if (@TypeOf(@field(T, self.name)) != needed_signature) return InterfaceSignatureError.function_has_wrong_signature;
        return null;
    }

    pub fn define_func_with_builder(comptime name: [:0]const u8, comptime signature_builder: fn (comptime SELF_T: type) type) MethodDefinition {
        return MethodDefinition{
            .name = name,
            .signature_builder = signature_builder,
        };
    }
};

pub const MethodDefinition2 = struct {
    name: [:0]const u8,
    signature: type,

    pub fn has_func_error(comptime self: MethodDefinition2, comptime BASE_TYPE: type) ?InterfaceSignatureError {
        if (!@hasDecl(BASE_TYPE, self.name)) return InterfaceSignatureError.missing_function;
        const NEED_FUNC = @typeInfo(self.signature).@"fn";
        const NEED_PARAM_TYPES = NEED_FUNC.param_types;
        const NEED_PARAM_ATTRS = NEED_FUNC.param_attrs;
        const NEED_RETURN = NEED_FUNC.return_type;
        const GOT_FIELD = @TypeOf(@field(BASE_TYPE, self.name));
        const GOT_INFO = @typeInfo(GOT_FIELD);
        switch (GOT_INFO) {
            .@"fn" => |GOT_FUNC| {
                const GOT_PARAM_TYPES = GOT_FUNC.param_types;
                const GOT_PARAM_ATTRS = GOT_FUNC.param_attrs;
                const GOT_RETURN = GOT_FUNC.return_type;
                if (GOT_PARAM_TYPES.len != NEED_PARAM_TYPES.len) return InterfaceSignatureError.function_has_wrong_signature;
                if (GOT_RETURN != NEED_RETURN) return InterfaceSignatureError.function_has_wrong_signature;
                if (GOT_PARAM_TYPES.len > 1) {
                    inline for (NEED_PARAM_TYPES[1..], GOT_PARAM_TYPES[1..], NEED_PARAM_ATTRS[1..], GOT_PARAM_ATTRS[1..]) |got_p_type, need_p_type, got_p_attr, need_p_attr| {
                        if (got_p_type != need_p_type) return InterfaceSignatureError.function_has_wrong_signature;
                        if (got_p_attr.@"noalias" != need_p_attr.@"noalias") return InterfaceSignatureError.function_has_wrong_signature;
                    }
                }
            },
            else => return InterfaceSignatureError.field_has_wrong_type,
        }
        return null;
    }

    pub fn define_method(comptime name: [:0]const u8, comptime opaque_signature: type) MethodDefinition2 {
        return MethodDefinition2{
            .name = name,
            .signature = opaque_signature,
        };
    }
};

pub const StaticFunctionDefinition = struct {
    name: [:0]const u8,
    signature: type,

    pub fn has_func_error(comptime self: StaticFunctionDefinition, comptime BASE_TYPE: type) ?InterfaceSignatureError {
        if (!@hasDecl(BASE_TYPE, self.name)) return InterfaceSignatureError.missing_function;
        const NEED_FUNC = @typeInfo(self.signature).@"fn";
        const NEED_PARAMS = NEED_FUNC.params;
        const NEED_RETURN = NEED_FUNC.return_type;
        const GOT_FIELD = @TypeOf(@field(BASE_TYPE, self.name));
        const GOT_INFO = @typeInfo(GOT_FIELD);
        switch (GOT_INFO) {
            .@"fn" => |GOT_FUNC| {
                const GOT_PARAMS = GOT_FUNC.params;
                const GOT_RETURN = GOT_FUNC.return_type;
                if (GOT_PARAMS.len != NEED_PARAMS.len) return InterfaceSignatureError.function_has_wrong_signature;
                if (GOT_RETURN != NEED_RETURN) return InterfaceSignatureError.function_has_wrong_signature;
                if (GOT_PARAMS.len > 0) {
                    inline for (NEED_PARAMS, GOT_PARAMS) |got_param, need_param| {
                        if (got_param.type != need_param.type) return InterfaceSignatureError.function_has_wrong_signature;
                    }
                }
            },
            else => return InterfaceSignatureError.field_has_wrong_type,
        }
        return null;
    }

    pub fn define_static_func(comptime name: [:0]const u8, comptime signature: type) StaticFunctionDefinition {
        return StaticFunctionDefinition{
            .name = name,
            .signature = signature,
        };
    }
};

pub fn all_enum_names_match_all_object_field_names(comptime ENUM: type, comptime STRUCT_OR_UNION_OR_ENUM: type) bool {
    const E_INFO = @typeInfo(ENUM).@"enum";
    const len = switch (@typeInfo(STRUCT_OR_UNION_OR_ENUM)) {
        .@"struct" => |info| info.field_names.len,
        .@"union" => |info| info.field_names.len,
        .@"enum" => |info| info.field_names.len,
        else => unreachable,
    };
    if (E_INFO.field_names.len != len) return false;
    for (E_INFO.field_names) |e_field_name| {
        if (!@hasField(STRUCT_OR_UNION_OR_ENUM, e_field_name)) return false;
    }
    return true;
}

pub fn all_enum_names_match_an_object_field_name(comptime ENUM: type, comptime STRUCT_OR_UNION_OR_ENUM: type) bool {
    const E_INFO = @typeInfo(ENUM).@"enum";
    for (E_INFO.field_names) |e_field_name| {
        if (!@hasField(STRUCT_OR_UNION_OR_ENUM, e_field_name)) return false;
    }
    return true;
}
pub fn all_enum_names_match_an_object_field_name_with_same_type(comptime ENUM: type, comptime STRUCT_OR_UNION_OR_ENUM: type, comptime FIELD_TYPE: type) bool {
    const E_INFO = @typeInfo(ENUM).@"enum";
    for (E_INFO.field_names) |e_field_name| {
        if (!@hasField(STRUCT_OR_UNION_OR_ENUM, e_field_name)) return false;
        if (@FieldType(STRUCT_OR_UNION_OR_ENUM, e_field_name) != FIELD_TYPE) return false;
    }
    return true;
}

pub fn all_enum_names_match_an_object_decl_name(comptime ENUM: type, comptime STRUCT_OR_UNION_OR_ENUM: type) bool {
    const E_INFO = @typeInfo(ENUM).@"enum";
    for (E_INFO.field_names) |e_field_name| {
        if (!@hasDecl(STRUCT_OR_UNION_OR_ENUM, e_field_name)) return false;
    }
    return true;
}

pub fn all_enum_names_match_an_object_decl_name_with_same_type(comptime ENUM: type, comptime STRUCT_OR_UNION_OR_ENUM: type, comptime DECL_TYPE: type) bool {
    const E_INFO = @typeInfo(ENUM).@"enum";
    for (E_INFO.field_names) |e_field_name| {
        if (!@hasDecl(STRUCT_OR_UNION_OR_ENUM, e_field_name)) return false;
        if (@TypeOf(@field(STRUCT_OR_UNION_OR_ENUM, e_field_name)) != DECL_TYPE) return false;
    }
    return true;
}

pub const Combined2EnumIntInfo = struct {
    combined_type: type,
    width_1: u16,
    mask_1: u64,
};

/// Returns an integer type that can hold all bitwise values from both enums side-by-side,
/// and the number of bits the second enum needs to be shifted to combine
pub fn Combined2EnumInt(comptime E1: type, comptime E2: type) Combined2EnumIntInfo {
    const largest_1: u64 = enum_max_value(E1);
    const largest_2: u64 = enum_max_value(E2);
    const bit_width_1: u16 = @intCast(64 - @clz(largest_1));
    var mask_1: u64 = @as(u64, 1) << @intCast(bit_width_1 - 1);
    mask_1 |= mask_1 >> 1;
    mask_1 |= mask_1 >> 2;
    mask_1 |= mask_1 >> 4;
    mask_1 |= mask_1 >> 8;
    mask_1 |= mask_1 >> 16;
    mask_1 |= mask_1 >> 32;
    const bit_width_2: u16 = @intCast(64 - @clz(largest_2));
    const total = bit_width_1 + bit_width_2;
    const INT = @Int(.unsigned, total);
    return Combined2EnumIntInfo{ .combined_type = INT, .width_1 = bit_width_1, .mask_1 = mask_1 };
}

pub fn combine_2_enums(enum_1: anytype, enum_2: anytype) Combined2EnumInt(@TypeOf(enum_1), @TypeOf(enum_1)).combined_type {
    const INFO = Combined2EnumInt(@TypeOf(enum_1), @TypeOf(enum_1));
    const a: INFO.combined_type = @intCast(@backingInt(enum_1));
    const b: INFO.combined_type = @intCast(@backingInt(enum_2));
    return a | (b << @intCast(INFO.width_1));
}
pub fn decombine_2_enums(combined: anytype, comptime ENUM_1: type, comptime ENUM_2: type) .{ ENUM_1, ENUM_2 } {
    const INFO = Combined2EnumInt(ENUM_1, ENUM_2);
    const a: enum_tag_type(ENUM_1) = @intCast(combined & @as(@TypeOf(combined), @intCast(INFO.mask_1)));
    const b: enum_tag_type(ENUM_2) = @intCast(combined >> @intCast(INFO.width_1));
    return .{ @fromBackingInt(@intCast(a)), @fromBackingInt(@intCast(b)) };
}

/// Returns a struct type with matching fields that holds *CONCRETE SCALAR* types of the matching fields in the given type
///
/// Scalar concrete fields in the source struct becomse scalar concrete fields in the new struct (eg. `value: u32` => `value: u32`)
///
/// Pointer, array, and vector fields in the source struct become scalar concrete fields in the new struct (eg. `values: []u32` => `values: u32`)
pub fn make_temp_value_struct_from_struct_type(comptime STRUCT_TYPE: type) type {
    const INFO = @typeInfo(STRUCT_TYPE);
    switch (INFO) {
        .@"struct" => |STRUCT| {
            // comptime var new_fields: [STRUCT.field_names.len]std.lang.Type.StructField = undefined;
            comptime var field_names: [STRUCT.field_names.len][]const u8 = undefined;
            comptime var field_types: [STRUCT.field_names.len]type = undefined;
            comptime var field_attrs: [STRUCT.field_names.len]std.lang.Type.Struct.FieldAttributes = undefined;
            inline for (STRUCT.field_names, STRUCT.field_types, STRUCT.field_attrs, 0..) |field_name, field_type_, field_attr, f| {
                switch (@typeInfo(field_type_)) {
                    .pointer => |P| {
                        field_names[f] = field_name;
                        field_types[f] = P.child;
                        field_attrs[f] = std.lang.Type.Struct.FieldAttributes{
                            .@"align" = field_attr.alignment,
                            .@"comptime" = field_attr.is_comptime,
                            .default_value_ptr = null,
                        };
                    },
                    .array => |A| {
                        field_names[f] = field_name;
                        field_types[f] = A.child;
                        field_attrs[f] = std.lang.Type.Struct.FieldAttributes{
                            .@"align" = field_attr.alignment,
                            .@"comptime" = field_attr.is_comptime,
                            .default_value_ptr = null,
                        };
                    },
                    .vector => |V| {
                        field_names[f] = field_name;
                        field_types[f] = V.child;
                        field_attrs[f] = std.lang.Type.Struct.FieldAttributes{
                            .@"align" = field_attr.alignment,
                            .@"comptime" = field_attr.is_comptime,
                            .default_value_ptr = null,
                        };
                    },
                    else => {
                        field_names[f] = field_name;
                        field_types[f] = field_type_;
                        field_attrs[f] = std.lang.Type.Struct.FieldAttributes{
                            .@"align" = field_attr.alignment,
                            .@"comptime" = field_attr.is_comptime,
                            .default_value_ptr = field_attr.default_value_ptr,
                        };
                    },
                }
            }
            return @Struct(STRUCT.layout, STRUCT.backing_integer, &field_names, &field_types, &field_attrs);
        },
        else => assert_unreachable(@src(), "type `STRUCT_TYPE` must be a struct type, got type `{s}`", .{@typeName(STRUCT_TYPE)}),
    }
}

pub fn error_union_payload(comptime T: type) type {
    const INFO = @typeInfo(T);
    switch (INFO) {
        .error_union => |ERR| {
            return ERR.payload;
        },
        else => {
            return T;
        },
    }
}
pub fn error_union_error(comptime T: type) type {
    const INFO = @typeInfo(T);
    switch (INFO) {
        .error_union => |ERR| {
            return ERR.error_set;
        },
        else => {
            return void;
        },
    }
}

/// create a bare union type with the same fields as the tagged union
///
/// This does not and *cannot* copy static declarations
pub fn bare_union_with_same_fields_as_tagged_union(comptime UNION: type, comptime NEW_LAYOUT: ?std.lang.Type.ContainerLayout) type {
    const TAGGED_INFO = @typeInfo(UNION).@"union";
    const NUM_FIELDS = TAGGED_INFO.field_names.len;
    comptime var field_names: [NUM_FIELDS][]const u8 = undefined;
    comptime var field_types: [NUM_FIELDS]type = undefined;
    comptime var field_attrs: [NUM_FIELDS]std.lang.Type.UnionField.Attributes = undefined;
    inline for (TAGGED_INFO.field_names, TAGGED_INFO.field_types, TAGGED_INFO.field_attrs, 0..) |field_name, field_type_, field_attr, f| {
        field_names[f] = field_name;
        field_types[f] = field_type_;
        field_attrs[f] = std.lang.Type.UnionField.Attributes{ .@"align" = field_attr.alignment };
    }
    return @Union(if (NEW_LAYOUT) |LAY| LAY else TAGGED_INFO.layout, null, &field_names, &field_types, &field_attrs);
}

pub const DefinedLayout = enum(u8) {
    EXTERN,
    PACKED,

    pub inline fn to_native(comptime self: DefinedLayout) std.lang.Type.ContainerLayout {
        return switch (self) {
            .EXTERN => std.lang.Type.ContainerLayout.@"extern",
            .PACKED => std.lang.Type.ContainerLayout.@"packed",
        };
    }
};

pub fn StructInfo(comptime NUM_FIELDS: usize) type {
    return struct {
        layout: Type.ContainerLayout,
        backing_int: ?type,
        field_names: [NUM_FIELDS][]const u8,
        field_types: [NUM_FIELDS]type,
        field_attrs: [NUM_FIELDS]StructFieldAttr,

        pub fn build_struct_type(comptime self: *const @This()) type {
            return @Struct(self.layout, self.backing_int, self.field_names[0..], &self.field_types, &self.field_attrs);
        }

        pub fn type_for_field(comptime self: @This(), comptime field: []const u8) type {
            inline for (self.field_names, 0..) |f_name, f| {
                if (std.mem.eql(u8, field, f_name)) {
                    return self.field_types[f];
                }
            }
            if (std.mem.eql(u8, field, "@Self")) {
                return self.build_struct_type();
            }
            assert_unreachable(@src(), "struct has no field `{s}`\nvalid fields: {any}", .{ field, self.field_names });
        }

        pub fn type_attrs_for_field(comptime self: @This(), comptime field: []const u8) struct { type, StructFieldAttr } {
            inline for (self.field_names, 0..) |f_name, f| {
                if (std.mem.eql(u8, field, f_name)) {
                    return .{ self.field_types[f], self.field_attrs[f] };
                }
            }
            if (std.mem.eql(u8, field, "@Self")) {
                const T = self.build_struct_type();
                return .{ T, StructFieldAttr{ .@"align" = @alignOf(T) } };
            }
            assert_unreachable(@src(), "struct has no field `{s}`\nvalid fields: {any}", .{ field, self.field_names });
        }

        pub fn to_struct_info(comptime self: @This()) @This() {
            return self;
        }
    };
}

pub fn extract_struct_info(comptime STRUCT: type) StructInfo(@typeInfo(STRUCT).@"struct".field_names.len) {
    const INFO = @typeInfo(STRUCT).@"struct";
    const NUM_FIELDS = INFO.field_names.len;
    comptime var NAMES: [NUM_FIELDS][]const u8 = undefined;
    comptime var TYPES: [NUM_FIELDS]type = undefined;
    comptime var ATTRS: [NUM_FIELDS]StructFieldAttr = undefined;
    inline for (INFO.field_names, INFO.field_types, INFO.field_attrs, 0..) |field_name, field_type_, field_attr, f| {
        NAMES[f] = field_name;
        TYPES[f] = field_type_;
        ATTRS[f] = field_attr;
    }
    return StructInfo(NUM_FIELDS){
        .backing_int = INFO.backing_integer,
        .layout = INFO.layout,
        .field_names = NAMES,
        .field_types = TYPES,
        .field_attrs = ATTRS,
    };
}

pub fn UnionInfo(comptime NUM_FIELDS: usize) type {
    return struct {
        layout: Type.ContainerLayout,
        tag_type: ?type,
        backing_int: ?type,
        field_names: [NUM_FIELDS][]const u8,
        field_types: [NUM_FIELDS]type,
        field_attrs: [NUM_FIELDS]UnionFieldAttr,

        pub fn build_union_type(comptime self: @This()) type {
            return @Union(self.layout, self.tag_type, self.field_names[0..], &self.field_types, &self.field_attrs);
        }

        pub fn type_for_field(comptime self: @This(), comptime field: []const u8) type {
            inline for (self.field_names, 0..) |f_name, f| {
                if (std.mem.eql(u8, field, f_name)) {
                    return self.field_types[f];
                }
            }
            if (std.mem.eql(u8, field, "@Self")) {
                return self.build_union_type();
            }
            assert_unreachable(@src(), "union has no field `{s}`\nvalid fields: {any}", .{ field, self.field_names });
        }

        pub fn type_attrs_for_field(comptime self: @This(), comptime field: []const u8) struct { type, UnionFieldAttr } {
            inline for (self.field_names, 0..) |f_name, f| {
                if (std.mem.eql(u8, field, f_name)) {
                    return .{ self.field_types[f], self.field_attrs[f] };
                }
            }
            if (std.mem.eql(u8, field, "@Self")) {
                const T = self.build_union_type();
                return .{ T, UnionFieldAttr{ .@"align" = @alignOf(T) } };
            }
            assert_unreachable(@src(), "union has no field `{s}`\nvalid fields: {any}", .{ field, self.field_names });
        }

        pub fn to_struct_info(comptime self: @This()) StructInfo(NUM_FIELDS) {
            comptime var new_attrs: [NUM_FIELDS]StructFieldAttr = undefined;
            inline for (self.field_attrs, 0..) |attr, a| {
                new_attrs[a] = StructFieldAttr{
                    .@"align" = attr.@"align",
                };
            }
            return StructInfo(NUM_FIELDS){
                .layout = .auto,
                .backing_int = null,
                .field_attrs = new_attrs,
                .field_names = self.field_names,
                .field_types = self.field_types,
            };
        }
    };
}

pub fn extract_union_info(comptime UNION: type) UnionInfo(@typeInfo(UNION).@"union".field_names.len) {
    const INFO = @typeInfo(UNION).@"union";
    const NUM_FIELDS = INFO.field_names.len;
    comptime var NAMES: [NUM_FIELDS][]const u8 = undefined;
    comptime var TYPES: [NUM_FIELDS]type = undefined;
    comptime var ATTRS: [NUM_FIELDS]UnionFieldAttr = undefined;
    inline for (INFO.field_names, INFO.field_types, INFO.field_attrs, 0..) |field_name, field_type_, field_attr, f| {
        NAMES[f] = field_name;
        TYPES[f] = field_type_;
        ATTRS[f] = UnionFieldAttr{
            .@"align" = field_attr.@"align",
        };
    }
    return UnionInfo(NUM_FIELDS){
        .backing_int = INFO.backing_integer,
        .layout = INFO.layout,
        .tag_type = INFO.tag_type,
        .field_names = NAMES,
        .field_types = TYPES,
        .field_attrs = ATTRS,
    };
}

pub fn extract_non_struct_union_dummy_field_info(comptime T: type) NonStructUnionTypeDummyFieldInfo {
    return NonStructUnionTypeDummyFieldInfo{
        .field_types = .{T},
        .field_attrs = .{StructFieldAttr{ .@"align" = @alignOf(T) }},
    };
}

pub const NonStructUnionTypeDummyFieldInfo = struct {
    field_names: [1][]const u8 = .{"@Self"},
    field_types: [1]type,
    field_attrs: [1]StructFieldAttr,

    pub fn type_for_field(comptime self: @This(), comptime field: []const u8) type {
        if (std.mem.eql(u8, field, "@Self")) {
            return self.field_types[0];
        }
        assert_unreachable(@src(), "non-struct, non-union type only accepts the string \"@Self\" as a 'field', which returns its own type (it has no fields). got field `{s}`", .{field});
    }

    pub fn type_attrs_for_field(comptime self: @This(), comptime field: []const u8) struct { type, StructFieldAttr } {
        return .{ self.type_for_field(field), StructFieldAttr{ .@"align" = @alignOf(self.field_types[0]) } };
    }

    pub fn to_struct_info(comptime self: @This()) StructInfo(1) {
        return StructInfo(1){
            .layout = .auto,
            .backing_int = null,
            .field_attrs = self.field_attrs,
            .field_names = self.field_names,
            .field_types = self.field_types,
        };
    }
};

pub fn ExtractStructUnionOrDummyType(comptime T: type) type {
    const KIND = KindInfo.get_kind_info(T);
    switch (KIND) {
        .STRUCT => |STRUCT| return StructInfo(STRUCT.field_names.len),
        .UNION => |UNION| return UnionInfo(UNION.field_names.len),
        else => return NonStructUnionTypeDummyFieldInfo,
    }
}

pub fn extract_struct_union_or_dummy_field_info(comptime T: type) ExtractStructUnionOrDummyType(T) {
    const KIND = KindInfo.get_kind_info(T);
    switch (KIND) {
        .STRUCT => return extract_struct_info(T),
        .UNION => return extract_union_info(T),
        else => return extract_non_struct_union_dummy_field_info(T),
    }
}

pub fn field_type(comptime ELEM: type, comptime field: []const u8) type {
    const INFO = extract_struct_union_or_dummy_field_info(ELEM);
    return INFO.type_for_field(field);
}

pub fn CombinedErrors(comptime possible_errors: []const ?type) ?type {
    var has_error: bool = false;
    var combined_error: type = void;
    inline for (possible_errors) |opt_err| {
        if (opt_err) |e| {
            if (!has_error) {
                has_error = true;
                combined_error = e;
            } else {
                combined_error = combined_error || e;
            }
        }
    }
    if (comptime has_error) {
        return combined_error;
    } else {
        return null;
    }
}

pub fn CombinedErrorsPayload(comptime payload: type, comptime possible_errors: []const ?type) type {
    var has_error: bool = false;
    var combined_error: type = void;
    inline for (possible_errors) |opt_err| {
        if (opt_err) |e| {
            if (!has_error) {
                has_error = true;
                combined_error = e;
            } else {
                combined_error = combined_error || e;
            }
        }
    }
    if (comptime has_error) {
        return combined_error!payload;
    } else {
        return payload;
    }
}

pub const StructFieldTypeAttrPkg = struct {
    type: type,
    name: []const u8,
    attr: StructFieldAttr,
};

pub fn StructWithAllFieldsSameType(comptime FIELDS: type, comptime TYPE: type) type {
    assert_with_reason(type_is_enum(FIELDS), @src(), "type `FIELDS` must be an enum type, got type `{s}`", .{@typeName(FIELDS)});
    const NUM_FIELDS = enum_defined_field_count(FIELDS);
    comptime var names: [NUM_FIELDS][:0]const u8 = undefined;
    comptime var types: [NUM_FIELDS]type = @splat(TYPE);
    comptime var attrs: [NUM_FIELDS]std.lang.Type.Struct.FieldAttributes = @splat(.{});
    return @Struct(.auto, null, names[0..], &types, &attrs);
}

pub const PointerInfoFlat = struct {
    optional: bool,
    element: type,
    size: std.lang.Type.Pointer.Size,
    addr_space: ?std.lang.AddressSpace,
    alignment: ?usize,
    is_allowzero: bool,
    is_const: bool,
    is_volatile: bool,
    sentinel: ?*const anyopaque,

    pub const NullCheckStrategy = enum(u2) {
        NEVER_NULL = 0b00,
        C_ADDR_0 = 0b01,
        OPTIONAL_TAG = 0b10,
        C_ADDR_0_AND_OPTIONAL_TAG = 0b11,
    };

    pub inline fn get_sentinel(comptime self: PointerInfoFlat) self.element {
        if (self.sentinel) |sentinel_opq| {
            return @as(*const self.element, @ptrCast(@alignCast(sentinel_opq))).*;
        } else {
            assert_unreachable(@src(), "pointer has no sentinel", .{});
        }
    }
    pub inline fn get_optional_sentinel(comptime self: PointerInfoFlat) ?self.element {
        if (self.sentinel) |sentinel_opq| {
            return @as(*const self.element, @ptrCast(@alignCast(sentinel_opq))).*;
        } else {
            return null;
        }
    }
    pub inline fn null_check_strategy(comptime self: PointerInfoFlat) NullCheckStrategy {
        const c_zero_is_null: u2 = comptime @intCast(@intFromBool(self.size == .c));
        const has_optional: u2 = comptime @as(u2, @intCast(@intFromBool(self.optional))) << 1;
        return @fromBackingInt(c_zero_is_null | has_optional);
    }
    pub inline fn can_be_null(comptime self: PointerInfoFlat) bool {
        return self.null_check_strategy() != .NEVER_NULL;
    }
    pub inline fn is_null(comptime self: PointerInfoFlat, ptr: self.Type()) bool {
        switch (comptime self.null_check_strategy()) {
            .NEVER_NULL => return false,
            .C_ADDR_0 => return @intFromPtr(ptr) == 0,
            .OPTIONAL_TAG => return ptr == null,
            .C_ADDR_0_AND_OPTIONAL_TAG => {
                if (ptr) |ptr_unwrapped| {
                    return @intFromPtr(ptr_unwrapped) == 0;
                }
                return true;
            },
        }
    }
    pub inline fn unwrap_optional(comptime self: PointerInfoFlat, ptr: self.Type()) self.change(.{ .optional = false }).Type() {
        if (comptime self.optional) {
            return ptr.?;
        } else {
            return ptr;
        }
    }

    pub inline fn change(comptime self: PointerInfoFlat, comptime changes: PointerInfoFlatChanges) PointerInfoFlat {
        comptime var new_flat = self;
        if (changes.optional) |optional| {
            new_flat.optional = optional;
        }
        if (changes.addr_space) |addr_space| {
            new_flat.addr_space = addr_space;
        }
        if (changes.alignment) |alignment| {
            new_flat.alignment = alignment;
        }
        if (changes.is_allowzero) |is_allowzero| {
            new_flat.is_allowzero = is_allowzero;
        }
        if (changes.is_const) |is_const| {
            new_flat.is_const = is_const;
        }
        if (changes.is_volatile) |is_volatile| {
            new_flat.is_volatile = is_volatile;
        }
        if (changes.sentinel) |sentinel| {
            new_flat.sentinel = sentinel;
        }
        if (changes.element) |element| {
            if (self.element != element) {
                new_flat.sentinel = @as(?*const anyopaque, null);
            }
            new_flat.element = element;
        }
        if (changes.size) |size| {
            if (size == .one or size == .c) {
                new_flat.sentinel = @as(?*const anyopaque, null);
            }
            new_flat.size = size;
        }
        return new_flat;
    }

    pub inline fn Type(comptime self: PointerInfoFlat) type {
        const P = @Pointer(self.size, .{
            .@"addrspace" = self.addr_space,
            .@"align" = self.alignment,
            .@"allowzero" = self.is_allowzero,
            .@"const" = self.is_const,
            .@"volatile" = self.is_volatile,
        }, self.element, self.get_optional_sentinel());
        if (comptime self.optional) {
            return ?P;
        } else {
            return P;
        }
    }

    pub inline fn to_pointer_wrapper_def_assert_many(comptime self: PointerInfoFlat) PointerModule.MakePtrDefNoSize {
        ct_assert_with_reason(self.size == .many, @src(), "this method can only be used for a many-item pointer, got kind `{s}`", .{@tagName(self.size)});
        return self.to_pointer_wrapper_def_force_many();
    }
    pub inline fn to_pointer_wrapper_def_force_many(comptime self: PointerInfoFlat) PointerModule.MakePtrDefNoSize {
        return PointerModule.MakePtrDefNoSize{
            .ELEMENT = self.element,
            .ADDRSPACE = self.addr_space,
            .ALIGNMENT = if (self.alignment) |a| MathX.PowerOf2.alignment_power(a) else null,
            .ALLOW_ZERO = if (self.is_allowzero) .ALLOW_ZERO else .NO_ALLOW_ZERO,
            .MUTABILITY = if (self.is_const) .CONST else .MUTABLE,
            .NULLABILITY = if (self.can_be_null) .CAN_BE_NULL else .NEVER_NULL,
            .SENTINEL = self.sentinel,
            .VOLATILE = if (self.is_volatile) .VOLATILE else .NOT_VOLATILE,
        };
    }

    pub inline fn PointerWrapper(comptime self: PointerInfoFlat) type {
        return NativePointerAdv(self.to_pointer_wrapper_def_assert_many());
    }
    pub fn to_wrapper(comptime self: PointerInfoFlat, ptr: self.Type()) self.PointerWrapper() {
        const Ptr = self.PointerWrapper();
        return Ptr.new_from(ptr);
    }
};
pub fn get_pointer_info_flat(comptime T: type) PointerInfoFlat {
    const INFO = @typeInfo(T);
    switch (comptime INFO) {
        .pointer => |PTR| {
            return PointerInfoFlat{
                .optional = false,
                .element = PTR.child,
                .addr_space = PTR.attrs.@"addrspace",
                .alignment = PTR.attrs.@"align",
                .is_allowzero = PTR.attrs.@"allowzero",
                .is_const = PTR.attrs.@"const",
                .is_volatile = PTR.attrs.@"volatile",
                .sentinel = PTR.sentinel_ptr,
                .size = PTR.size,
            };
        },
        .optional => |OPT| {
            const CINFO = @typeInfo(OPT.child);
            switch (comptime CINFO) {
                .pointer => |PTR| {
                    return PointerInfoFlat{
                        .optional = true,
                        .element = PTR.child,
                        .addr_space = PTR.attrs.@"addrspace",
                        .alignment = PTR.attrs.@"align",
                        .is_allowzero = PTR.attrs.@"allowzero",
                        .is_const = PTR.attrs.@"const",
                        .is_volatile = PTR.attrs.@"volatile",
                        .sentinel = PTR.sentinel_ptr,
                        .size = PTR.size,
                    };
                },
                else => assert_unreachable(@src(), "type was not a pointer, got type {s}", .{@typeName(T)}),
            }
        },
        else => assert_unreachable(@src(), "type was not a pointer, got type {s}", .{@typeName(T)}),
    }
}
pub const PointerInfoFlatChanges = struct {
    optional: ?bool = null,
    element: ?type = null,
    size: ?std.lang.Type.Pointer.Size = null,
    addr_space: ??std.lang.AddressSpace = null,
    alignment: ??usize = null,
    is_allowzero: ?bool = null,
    is_const: ?bool = null,
    is_volatile: ?bool = null,
    sentinel: ??*const anyopaque = null,
};
pub fn change_pointer_type(comptime T: type, comptime CHANGES: PointerInfoFlatChanges) type {
    return get_pointer_info_flat(T).change(CHANGES).Type();
}
