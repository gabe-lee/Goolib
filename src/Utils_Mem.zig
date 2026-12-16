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
const builtin = std.lang;
const SourceLocation = builtin.SourceLocation;
const mem = std.mem;
const assert = std.debug.assert;
const Allocator = std.mem.Allocator;
const Writer = std.Io.Writer;
const Utils = Root.Utils;
const math = std.math;
const fmt = std.fmt;

const Root = @import("./_root.zig");
const Cast = Root.Cast;
const object_equals = Root.Utils.Compare.shallow_equals;
const Assert = Root.Assert;
const Types = Root.Types;
const Test = Root.Testing;
const assert_with_reason = Assert.assert_with_reason;
const assert_unreachable = Assert.assert_unreachable;
const assert_unreachable_err = Assert.assert_unreachable_err;
const addr_cast = Root.Cast.addr_cast;
const num_cast = Root.Cast.num_cast;
const array_to_vector = Cast.array_to_vector;
const vector_to_array = Cast.vector_to_array;
const Endian = Root.CommonTypes.Endian;
const Math = Root.Math;

const Kind = Types.Kind;
const KindInfo = Types.KindInfo;

const NON_SIMD_UNROLL_LEN: comptime_int = 8;
const NON_SIMD_UNROLL_LEN_BIT_SHIFT: comptime_int = 3;
const USIZE_SIZE: comptime_int = @sizeOf(usize);

/// This should match `std.mem.use_vectors`
pub const use_vectors = switch (build.zig_backend) {
    // These backends don't support vectors yet.
    .stage2_aarch64,
    .stage2_powerpc,
    .stage2_riscv64,
    => false,
    // The SPIR-V backend does not support the optimized path yet.
    .stage2_spirv => false,
    else => true,
};

pub const ValReturnMode = enum(u8) {
    VAL,
    PTR,
    CONST_PTR,

    pub fn get_type(comptime self: ValReturnMode, comptime T: type) type {
        switch (self) {
            .VAL => T,
            .PTR => *T,
            .CONST_PTR => *const T,
        }
    }
};

pub fn pointer_resides_in_slice(comptime T: type, slice: []const T, pointer: *const T) bool {
    const start_addr = @intFromPtr(slice.ptr);
    const end_addr = @intFromPtr(slice.ptr + slice.len);
    const ptr_addr = @intFromPtr(pointer);
    return start_addr <= ptr_addr and ptr_addr < end_addr;
}

pub fn slice_resides_in_slice(comptime T: type, slice: []const T, sub_slice: []const T) bool {
    const start_addr = @intFromPtr(slice.ptr);
    const end_addr = @intFromPtr(slice.ptr + slice.len);
    const sub_start_addr = @intFromPtr(sub_slice.ptr);
    const sub_end_addr = @intFromPtr(sub_slice.ptr + sub_slice.len);
    return start_addr <= sub_start_addr and sub_end_addr <= end_addr;
}

pub fn slices_overlap(comptime T: type, slice_a: []const T, slice_b: []const T) bool {
    if (slice_a.len == 0 or slice_b.len == 0) return false;
    const a_start = @intFromPtr(slice_a.ptr);
    const a_end = @intFromPtr(slice_a.ptr + slice_a.len);
    const b_start = @intFromPtr(slice_b.ptr);
    const b_end = @intFromPtr(slice_b.ptr + slice_b.len);
    return a_start < b_end and b_start < a_end;
}

pub fn index_from_pointer(comptime T: type, comptime IDX: type, base_ptr: [*]const T, elem_ptr: *const T) IDX {
    const base_addr = @intFromPtr(base_ptr);
    const elem_addr = @intFromPtr(elem_ptr);
    assert_with_reason(elem_addr >= base_addr, @src(), "elem_addr {x} < base_addr {x}, pointer cannot possibly be part of the base collection", .{ elem_addr, base_addr });
    const addr_delta = @intFromPtr(elem_ptr) - @intFromPtr(base_ptr);
    return @intCast(addr_delta / @sizeOf(T));
}

pub inline fn secure_zero(comptime T: type, slice: []volatile T) void {
    const raw_len = slice.len * @sizeOf(T);
    const u8_ptr: [*]volatile u8 = @ptrCast(slice.ptr);
    @memset(u8_ptr[0..raw_len], 0);
}
pub inline fn secure_memset_undefined(comptime T: type, slice: []volatile T) void {
    if (build.mode == .debug or build.mode == .safe) {
        const cast_ptr: [*]volatile u8 = @ptrCast(@alignCast(slice.ptr));
        const byte_len = slice.len * @sizeOf(T);
        const cast_slice: []volatile u8 = cast_ptr[0..byte_len];
        @memset(cast_slice, 0xAA);
    } else {
        @memset(slice, 0);
    }
}
pub inline fn secure_memset(comptime T: type, slice: []volatile T, val: T) void {
    @memset(slice, val);
}

/// This should match `std.mem.reverseVector`
inline fn reverse_vector_slice(comptime N: usize, comptime T: type, a: []T) [N]T {
    var res: [N]T = undefined;
    inline for (0..N) |i| {
        res[i] = a[N - i - 1];
    }
    return res;
}

/// This function aligns an address forward, with the additional condition that the object
/// memory span cannot cross some *larger* boundary alignment, *UNLESS* the original offset
/// was also already aligned to the larger boundary offset. If the aligned address would cause
/// the object to cross the boundary alignment *AND* it was not already aligned to the boundary
/// alignment, it instead returns an address aligned to the larger boundary alignment.
pub fn align_forward_without_breaking_align_boundary_unless_offset_boundary_aligned(offset: usize, len_: usize, object_align: usize, boundary_align: usize) usize {
    assert_with_reason(object_align <= boundary_align, @src(), "object_align must be <= boundary_align to use this function, got {d} > {d}", .{ object_align, boundary_align });
    const initial_align = std.mem.alignForward(usize, offset, object_align);
    const initial_delta = initial_align - offset;
    if (initial_delta == 0 or object_align == boundary_align) return initial_align;
    const start_boundary_align = std.mem.alignBackward(usize, initial_align, boundary_align);
    const end_minus_one_boundary_align = std.mem.alignBackward(usize, initial_align + len_ - 1, boundary_align);
    if (start_boundary_align == end_minus_one_boundary_align) return initial_align;
    return std.mem.alignForward(usize, offset, boundary_align);
}

/// Compares two of any type for equality. Containers that do not support comparison
/// on their own are compared on a field-by-field basis. Pointers are not followed.
///
/// Struct, Enum, Union, and Opaque types
pub fn shallow_equals(a: anytype, b: anytype) bool {
    const T_A = @TypeOf(a);
    const T_B = @TypeOf(b);
    const T_SAME = T_A == T_B;
    const T_DIFF = T_A != T_B;
    const INFO_A = Types.KindInfo.get_kind_info(T_A);
    switch (INFO_A) {
        .STRUCT => |STRUCT| {
            if (@hasDecl(T_A, "equals") and @TypeOf(@field(T_A, "equals")) == fn (T_A, T_B) bool) {
                return @call(.auto, @field(T_A, "equals"), .{ a, b });
            } else if (T_DIFF and @hasDecl(T_B, "equals") and @TypeOf(@field(T_B, "equals")) == fn (T_B, T_A) bool) {
                return @call(.auto, @field(T_B, "equals"), .{ b, a });
            }
            assert_with_reason(T_SAME, @src(), "cannot compare two structs with different types, got `{s}` and `{s}`", .{ @typeName(T_A), @typeName(T_B) });
            if (STRUCT.layout == .@"packed") return a == b;

            inline for (STRUCT.field_names) |field_info_name| {
                if (!shallow_equals(@field(a, field_info_name), @field(b, field_info_name))) return false;
            }
            return true;
        },
        .ERROR_UNION => {
            if (a) |a_p| {
                if (b) |b_p| return shallow_equals(a_p, b_p) else |_| return false;
            } else |a_e| {
                if (b) |_| return false else |b_e| return a_e == b_e;
            }
        },
        .UNION => |UNION| {
            if (@hasDecl(T_A, "equals") and @TypeOf(@field(T_A, "equals")) == fn (T_A, T_B) bool) {
                return @call(.auto, @field(T_A, "equals"), .{ a, b });
            } else if (T_DIFF and @hasDecl(T_B, "equals") and @TypeOf(@field(T_B, "equals")) == fn (T_B, T_A) bool) {
                return @call(.auto, @field(T_B, "equals"), .{ b, a });
            }
            assert_with_reason(T_SAME, @src(), "cannot compare two unions with different types, got `{s}` and `{s}`", .{ @typeName(T_A), @typeName(T_B) });
            if (UNION.tag_type) |UnionTag| {
                const tag_a: UnionTag = a;
                const tag_b: UnionTag = b;
                if (tag_a != tag_b) return false;

                return switch (a) {
                    inline else => |val, tag| return shallow_equals(val, @field(b, @tagName(tag))),
                };
            }
            if (UNION.layout == .@"packed") {
                const CONTAINER = packed struct {
                    u: T_A,
                };
                const u_a = CONTAINER{
                    .u = a,
                };
                const u_b = CONTAINER{
                    .u = b,
                };
                return u_a == u_b;
            }
            @compileError("cannot compare untagged and non-packed union type " ++ @typeName(T_A));
        },
        .ARRAY => {
            assert_with_reason(T_SAME, @src(), "cannot compare two arrays with different types, got `{s}` and `{s}`", .{ @typeName(T_A), @typeName(T_B) });
            for (a[0..], b[0..]) |aa, bb|
                if (!shallow_equals(aa, bb)) return false;
            return true;
        },
        .VECTOR => |VECTOR| {
            assert_with_reason(T_SAME, @src(), "cannot compare two vectors with different types, got `{s}` and `{s}`", .{ @typeName(T_A), @typeName(T_B) });
            const arr_a: [VECTOR.len]VECTOR.child = a;
            const arr_b: [VECTOR.len]VECTOR.child = b;
            for (arr_a[0..], arr_b[0..]) |aa, bb|
                if (!shallow_equals(aa, bb)) return false;
            return true;
        },
        .POINTER => {
            const flat_a = Types.get_flat_ptr_info(a);
            const flat_b = Types.get_flat_ptr_info(b);
            return flat_a.equals(flat_b);
        },
        .OPTIONAL => |OPTIONAL| {
            const child_info = Types.KindInfo.get_kind_info(OPTIONAL.child);
            switch (child_info) {
                .POINTER => {
                    const flat_a = Types.get_flat_ptr_info(a);
                    const flat_b = Types.get_flat_ptr_info(b);
                    return flat_a.equals(flat_b);
                },
                else => {
                    assert_with_reason(T_SAME, @src(), "cannot compare two optionals with different types, got `{s}` and `{s}`", .{ @typeName(T_A), @typeName(T_B) });
                    if (a == null and b == null) return true;
                    if (a == null or b == null) return false;
                    return shallow_equals(a.?, b.?);
                },
            }
        },
        .ENUM => {
            if (@hasDecl(T_A, "equals") and @TypeOf(@field(T_A, "equals")) == fn (T_A, T_B) bool) {
                return @call(.auto, @field(T_A, "equals"), .{ a, b });
            } else if (T_DIFF and @hasDecl(T_B, "equals") and @TypeOf(@field(T_B, "equals")) == fn (T_B, T_A) bool) {
                return @call(.auto, @field(T_B, "equals"), .{ b, a });
            }
            assert_with_reason(T_SAME, @src(), "cannot compare two enums with different types, got `{s}` and `{s}`", .{ @typeName(T_A), @typeName(T_B) });
            return a == b;
        },
        .OPAQUE => {
            if (@hasDecl(T_A, "equals") and @TypeOf(@field(T_A, "equals")) == fn (T_A, T_B) bool) {
                return @call(.auto, @field(T_A, "equals"), .{ a, b });
            } else if (T_DIFF and @hasDecl(T_B, "equals") and @TypeOf(@field(T_B, "equals")) == fn (T_B, T_A) bool) {
                return @call(.auto, @field(T_B, "equals"), .{ b, a });
            }
            assert_unreachable(@src(), "opaque types can only be tested for equality if they implement `pub fn equals(a: T, b: T) bool`", .{});
        },
        .ERROR_SET => {
            if (@hasDecl(T_A, "equals") and @TypeOf(@field(T_A, "equals")) == fn (T_A, T_B) bool) {
                return @call(.auto, @field(T_A, "equals"), .{ a, b });
            } else if (T_DIFF and @hasDecl(T_B, "equals") and @TypeOf(@field(T_B, "equals")) == fn (T_B, T_A) bool) {
                return @call(.auto, @field(T_B, "equals"), .{ b, a });
            }
            return a == b;
        },
        else => return Math.upgrade_equal_to(a, b),
    }
}

const MEM_COPY_INFO = struct {
    const SIMD_SIZE_U8 = if (std.simd.suggestVectorLength(u8)) |LEN| LEN else 0;
    const USE_SIMD_U8 = SIMD_SIZE_U8 >= 16 and std.math.isPowerOfTwo(SIMD_SIZE_U8);
    const SimdVecU8 = if (USE_SIMD_U8) @Vector(SIMD_SIZE_U8, u8) else void;
    const SIMD_COUNT_SHIFT_U8: comptime_int = if (USE_SIMD_U8) @ctz(SIMD_SIZE_U8) else 0;
    const SIMD_SUB_COUNT_MASK_U8: comptime_int = if (USE_SIMD_U8) SIMD_SIZE_U8 - 1 else 0;
    const SimdRev = if (USE_SIMD_U8) @Vector(SIMD_SIZE_U8, i32) else void;
    const SIMD_REV_MASK_U8: SimdRev = if (USE_SIMD_U8) make: {
        var arr: [SIMD_SIZE_U8]i32 align(@alignOf(SimdRev)) = undefined;
        var i: usize = 0;
        var n: i32 = SIMD_SIZE_U8;
        while (i < SIMD_SIZE_U8) {
            n -= 1;
            arr[i] = n;
            i += 1;
        }
        break :make @as(SimdRev, @bitCast(arr));
    } else {};
};

pub fn memcopy_reverse(
    noalias src: [*]const u8,
    noalias dst: [*]u8,
    len: usize,
) void {
    const USE_SIMD_U8 = MEM_COPY_INFO.USE_SIMD_U8;
    const SIMD_SIZE_U8 = MEM_COPY_INFO.SIMD_SIZE_U8;
    const SIMD_COUNT_SHIFT_U8 = MEM_COPY_INFO.SIMD_COUNT_SHIFT_U8;
    const SIMD_SUB_COUNT_MASK_U8 = MEM_COPY_INFO.SIMD_SUB_COUNT_MASK_U8;
    const SimdVecU8 = MEM_COPY_INFO.SimdVecU8;
    const SIMD_REV_MASK_U8 = MEM_COPY_INFO.SIMD_REV_MASK_U8;
    var remaining = len;
    var src_ = src;
    var dst_ = dst + len;
    // SIMD path
    if (comptime (USE_SIMD_U8)) {
        const vec_len = len >> SIMD_COUNT_SHIFT_U8;
        const vec_scalar_len = len & ~SIMD_SUB_COUNT_MASK_U8;
        const v: usize = 0;
        while (v < vec_len) {
            dst_ -= SIMD_SIZE_U8;
            const dst_vec: *align(1) SimdVecU8 = @ptrCast(@alignCast(dst_));
            const src_vec: *align(1) const SimdVecU8 = @ptrCast(@alignCast(src_));
            dst_vec.* = @shuffle(u8, src_vec.*, undefined, SIMD_REV_MASK_U8);
            src_ += SIMD_SIZE_U8;
        }
        remaining -= vec_scalar_len;
    }
    // Byte swap path
    while (remaining >= 8) {
        dst_ -= 8;
        const dst_u64: *align(1) u64 = @ptrCast(dst_);
        const src_u64: *align(1) const u64 = @ptrCast(src_);
        dst_u64.* = @byteSwap(src_u64.*);
        src_ += 8;
        remaining -= 8;
    }
    while (remaining >= 4) {
        dst_ -= 4;
        const dst_u32: *align(1) u32 = @ptrCast(dst_);
        const src_u32: *align(1) const u32 = @ptrCast(src_);
        dst_u32.* = @byteSwap(src_u32.*);
        src_ += 4;
        remaining -= 4;
    }
    // Singles path
    while (remaining > 0) {
        dst_ -= 1;
        dst_[0] = src_[0];
        src_ += 1;
        remaining -= 1;
    }
}

pub inline fn memcopy_reverse_2_src_1_dst(
    noalias src_1: [*]const u8,
    len_1: usize,
    noalias src_2: [*]const u8,
    len_2: usize,
    noalias dst: [*]u8,
) void {
    const dst_1 = dst; // has len_2
    const dst_2 = dst + len_2; // has len_1
    memcopy_reverse(src_1, dst_2, len_1);
    memcopy_reverse(src_2, dst_1, len_2);
}

pub inline fn memcopy_reverse_1_src_2_dst(
    noalias src: [*]const u8,
    noalias dst_1: [*]u8,
    len_1: usize,
    noalias dst_2: [*]u8,
    len_2: usize,
) void {
    const src_1 = src; // has len_2
    const src_2 = src + len_2; // has len_1
    memcopy_reverse(src_1, dst_2, len_2);
    memcopy_reverse(src_2, dst_1, len_1);
}

/// Caller must ensure the total lengths of sources and dests are exactly equal
pub inline fn memcopy_reverse_2_src_2_dst(
    noalias src_1: [*]const u8,
    src_len_1: usize,
    noalias src_2: [*]const u8,
    src_len_2: usize,
    noalias dst_1: [*]u8,
    dst_len_1: usize,
    noalias dst_2: [*]u8,
    dst_len_2: usize,
) void {
    const total = src_len_1 + src_len_2;
    assert_with_reason(dst_len_1 + dst_len_2 == total, @src(), "the total length of the sources ({d}) does not equal the total length of the destinations ({d})", .{ total, dst_len_1 + dst_len_2 });
    if (src_len_1 == dst_len_2) {
        memcopy_reverse(src_1, dst_2, src_len_1);
        memcopy_reverse(src_2, dst_1, src_len_2);
    } else {
        var srcs: [4][*]const u8 = undefined;
        var dsts: [4][*]u8 = undefined;
        var lens: [4]usize = undefined;
        var steps: usize = 0;
        var rem: usize = total;
        var s = src_1;
        var sl = src_len_1;
        var d = dst_2 + dst_len_2;
        var dl = dst_len_2;
        while (rem > 0) {
            const next_len = @min(sl, dl);
            d -= next_len;
            dl -= next_len;
            srcs[steps] = s;
            dsts[steps] = d;
            lens[steps] = next_len;
            s += next_len;
            sl -= next_len;
            if (sl == 0) {
                s = src_2;
                sl = src_len_2;
            } else if (dl == 0) {
                d = dst_1 + dst_len_1;
                dl = dst_len_1;
            }
            steps += 1;
            rem -= next_len;
        }
        memcopy_reverse(srcs[0], dsts[0], lens[0]);
        memcopy_reverse(srcs[1], dsts[1], lens[1]);
        if (steps > 2) {
            memcopy_reverse(srcs[2], dsts[2], lens[2]);
        }
        if (steps > 3) {
            memcopy_reverse(srcs[3], dsts[3], lens[3]);
        }
    }
}

pub inline fn memcopy_2_src_1_dst(
    noalias src_1: [*]const u8,
    len_1: usize,
    noalias src_2: [*]const u8,
    len_2: usize,
    noalias dst: [*]u8,
) void {
    @memcpy(dst[0..len_1], src_1);
    @memcpy(dst[len_1..(len_1 + len_2)], src_2);
}

pub inline fn memcopy_1_src_2_dst(
    noalias src: [*]const u8,
    noalias dst_1: [*]u8,
    len_1: usize,
    noalias dst_2: [*]u8,
    len_2: usize,
) void {
    @memcpy(dst_1, src[0..len_1]);
    @memcpy(dst_2, src[len_1..(len_1 + len_2)]);
}

/// Caller must ensure the total lengths of sources and dests are exactly equal
pub inline fn memcopy_2_src_2_dst(
    noalias src_1: [*]const u8,
    src_len_1: usize,
    noalias src_2: [*]const u8,
    src_len_2: usize,
    noalias dst_1: [*]u8,
    dst_len_1: usize,
    noalias dst_2: [*]u8,
    dst_len_2: usize,
) void {
    const total = src_len_1 + src_len_2;
    assert_with_reason(dst_len_1 + dst_len_2 == total, @src(), "the total length of the sources ({d}) does not equal the total length of the destinations ({d})", .{ total, dst_len_1 + dst_len_2 });
    if (src_len_1 == dst_len_1) {
        @memcpy(dst_1, src_1[src_len_1]);
        @memcpy(dst_2, src_2[src_len_2]);
    } else {
        var srcs: [4][*]const u8 = undefined;
        var dsts: [4][*]u8 = undefined;
        var lens: [4]usize = undefined;
        var steps: usize = 0;
        var rem: usize = total;
        var s = src_1;
        var sl = src_len_1;
        var d = dst_1;
        var dl = dst_len_1;
        while (rem > 0) {
            const next_len = @min(sl, dl);
            srcs[steps] = s;
            dsts[steps] = d;
            lens[steps] = next_len;
            d += next_len;
            dl -= next_len;
            s += next_len;
            sl -= next_len;
            if (sl == 0) {
                s = src_2;
                sl = src_len_2;
            } else if (dl == 0) {
                d = dst_2;
                dl = dst_len_2;
            }
            steps += 1;
            rem -= next_len;
        }
        @memcpy(dsts[0], srcs[0][0..lens[0]]);
        @memcpy(dsts[1], srcs[1][0..lens[1]]);
        if (steps > 2) {
            @memcpy(dsts[2], srcs[2][0..lens[2]]);
        }
        if (steps > 3) {
            @memcpy(dsts[3], srcs[3][0..lens[3]]);
        }
    }
}

const MemCopySpecialSrc = enum(u8) {
    _1_SOURCE,
    _2_SOURCES,

    pub fn is_two(comptime self: MemCopySpecialSrc) bool {
        return self == ._2_SOURCES;
    }
};
const MemCopySpecialDst = enum(u8) {
    _1_DEST,
    _2_DESTS,

    pub fn is_two(comptime self: MemCopySpecialDst) bool {
        return self == ._2_DESTS;
    }
};

const MemCopySpecialRev = enum {
    SAME_ORDER,
    REVERSE,
};

pub inline fn memcopy_special(
    comptime NUM_SRCS: MemCopySpecialSrc,
    noalias src_1: [*]const u8,
    src_1_len: usize,
    noalias src_2: if (NUM_SRCS.is_two()) [*]const u8 else void,
    src_2_len: if (NUM_SRCS.is_two()) usize else void,
    comptime NUM_DSTS: MemCopySpecialDst,
    noalias dst_1: [*]u8,
    dst_1_len: usize,
    noalias dst_2: if (NUM_DSTS.is_two()) [*]u8 else void,
    dst_2_len: if (NUM_DSTS.is_two()) usize else void,
    comptime REV: MemCopySpecialRev,
) void {
    switch (comptime REV) {
        .SAME_ORDER => switch (comptime NUM_SRCS) {
            ._1_SOURCE => switch (comptime NUM_DSTS) {
                ._1_DEST => @memcpy(dst_1[0..dst_1_len], src_1[0..src_1_len]),
                ._2_DESTS => memcopy_1_src_2_dst(src_1, dst_1, dst_1_len, dst_2, dst_2_len),
            },
            ._2_SOURCES => switch (comptime NUM_DSTS) {
                ._1_DEST => memcopy_2_src_1_dst(src_1, src_1_len, src_2, src_2_len, dst_1),
                ._2_DESTS => memcopy_2_src_2_dst(src_1, src_1_len, src_2, src_2_len, dst_1, dst_1_len, dst_2, dst_2_len),
            },
        },
        .REVERSE => switch (comptime NUM_SRCS) {
            ._1_SOURCE => switch (comptime NUM_DSTS) {
                ._1_DEST => memcopy_reverse(src_1, dst_1, src_1_len),
                ._2_DESTS => memcopy_reverse_1_src_2_dst(src_1, dst_1, dst_1_len, dst_2, dst_2_len),
            },
            ._2_SOURCES => switch (comptime NUM_DSTS) {
                ._1_DEST => memcopy_reverse_2_src_1_dst(src_1, src_1_len, src_2, src_2_len, dst_1),
                ._2_DESTS => memcopy_reverse_2_src_2_dst(src_1, src_1_len, src_2, src_2_len, dst_1, dst_1_len, dst_2, dst_2_len),
            },
        },
    }
}
