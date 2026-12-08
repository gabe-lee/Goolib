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

const std = @import("std");
const build = @import("builtin");

/// std imports
const Allocator = std.mem.Allocator;
const DEBUG = std.debug.print;
const math = std.math;

/// Goolib imports
const Root = @import("./_root.zig");
const Cast = Root.Cast;
const Type = Root.Types;
const Math = Root.Math;
const KindInfo = Type.KindInfo;
const Assert = Root.Assert;
const Utils = Root.Utils;
const Common = Root.CommonTypes;
const Test = Root.Testing;
const dummy_alloc = Root.Allocator.Dummy.allocator_panic_free_noop;
const Random = std.Random;
const Io = std.Io;
const Growth = Common.GrowthModel;
const FuncParamType = Common.FuncParamType;
const ErrorBehavior = Common.ErrorBehavior;
const AllocErr = Utils.Alloc.AllocErr;

const assert_with_reason = Assert.assert_with_reason;
const assert_with_reason_debug_only = Assert.assert_with_reason_debug_only;
const assert_unreachable = Assert.assert_unreachable;
const assert_unreachable_err = Assert.assert_unreachable_err;
const assert_unreachable_err_always_panic = Assert.assert_unreachable_err_always_panic;
const num_cast = Cast.num_cast;
const kind_info = KindInfo.get_kind_info;

const GooListSliceModule = Root.ListSlice;
const ListNotAllocatedAdvanced = GooListSliceModule.ListNotAllocatedAdvanced;
const ListAllocatedAdvanced = GooListSliceModule.ListAllocatedAdvanced;
const SliceMutableAdvanced = GooListSliceModule.SliceMutableAdvanced;
const SliceImmutableAdvanced = GooListSliceModule.SliceImmutableAdvanced;
const ListSlice = GooListSliceModule.ListSlice;
const FieldLayout = GooListSliceModule.FieldLayout;
const IndexLayout = GooListSliceModule.IndexLayout;

/// Asserts that `list` contains exactly `expected`.
fn expectListEqual(
    comptime L: type,
    list: L,
    expected: []const L.LIST_DEF.ELEM,
    comptime src: std.lang.SourceLocation,
    comptime fail_description: []const u8,
    fail_args: anytype,
) !void {
    const IDX = L.LIST_DEF.IDX;
    try Test.expect_equal_src(list.get_len(), @as(IDX, @intCast(expected.len)), src, fail_description, fail_args);
    for (expected, 0..) |e, i| {
        try Test.expect_equal_src(list.get(@intCast(i)), e, src, fail_description, fail_args);
    }
}

/// Asserts that two lists contain the same elements in the same order.
fn expectListsEqual(
    comptime A: type,
    comptime B: type,
    a: A,
    b: B,
    comptime src: std.lang.SourceLocation,
    comptime fail_description: []const u8,
    fail_args: anytype,
) !void {
    const a_len: usize = @intCast(a.get_len());
    const b_len: usize = @intCast(b.get_len());
    try Test.expect_equal_src(a_len, b_len, src, fail_description, fail_args);
    for (0..a_len) |i| {
        const a_val = a.get(@intCast(i));
        const b_val = b.get(@intCast(i));
        if (!std.meta.eql(a_val, b_val)) {
            std.debug.print("\nList contents differ at index {d}: A = {any}, B = {any}\n", .{ i, a_val, b_val });
        }
        try Test.expect_equal_src(a_val, b_val, src, fail_description, fail_args);
    }
}

fn isSortable(comptime ELEM: type) bool {
    return switch (@typeInfo(ELEM)) {
        .int, .float, .@"enum" => true,
        else => false,
    };
}

fn randomElement(comptime ELEM: type, rand: Random) ELEM {
    return switch (@typeInfo(ELEM)) {
        .int => rand.int(ELEM),
        .bool => rand.boolean(),
        .@"struct" => |s| blk: {
            if (s.layout == .@"packed") {
                const Bits = @Int(.unsigned, @bitSizeOf(ELEM));
                break :blk @bitCast(rand.int(Bits));
            }
            var val: ELEM = undefined;
            inline for (s.field_names, 0..) |name, field_i| {
                @field(val, name) = randomElement(s.field_types[field_i], rand);
            }
            break :blk val;
        },
        .@"union" => blk: {
            if (comptime @typeInfo(ELEM).@"union".layout != .@"packed") @compileError("randomElement only supports packed unions");
            const Bits = @Int(.unsigned, @bitSizeOf(ELEM));
            break :blk @bitCast(rand.int(Bits));
        },
        else => @compileError("randomElement does not support type `" ++ @typeName(ELEM) ++ "`"),
    };
}

test "ListSlice -> basic operations (whole structs)" {
    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const Src = SliceImmutableAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);

    var buf: [32]u32 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    try Test.expect_true_src(list.is_empty(), @src(), "new list should be empty", .{});
    try Test.expect_true_src(!list.not_empty(), @src(), "new list should not be non-empty", .{});
    try Test.expect_equal_src(list.get_len(), 0, @src(), "len", .{});
    try Test.expect_equal_src(list.get_cap(), 32, @src(), "cap", .{});
    try Test.expect_equal_src(list.get_unused_space(), 32, @src(), "unused space", .{});

    const src_arr = [_]u32{ 40, 50 };
    const src = Src.from_slice_const_keep_data(src_arr[0..]);
    const src2_arr = [_]u32{ 1, 2 };
    const src2 = Src.from_slice_const_keep_data(src2_arr[0..]);
    const src3_arr = [_]u32{ 7, 8 };
    const src3 = Src.from_slice_const_keep_data(src3_arr[0..]);
    const src4_arr = [_]u32{ 60, 70 };
    const src4 = Src.from_slice_const_keep_data(src4_arr[0..]);

    // Append
    const appended_idx = list.append_one_assume_cap_get_idx(10);
    try Test.expect_equal_src(appended_idx, 0, @src(), "appended idx", .{});
    const appended_ptr = list.append_one_assume_cap_get_ptr(20);
    appended_ptr.* = 21;
    const appended_ptr2, const appended_idx2 = list.append_one_assume_cap_get_ptr_idx(30);
    appended_ptr2.* = 31;
    try Test.expect_equal_src(appended_idx2, 2, @src(), "appended idx 2", .{});
    list.append_many_assume_cap(src);
    try expectListEqual(L, list, &.{ 10, 21, 31, 40, 50 }, @src(), "after appends", .{});

    // Prepend
    list.prepend_one_assume_cap(5);
    list.prepend_many_assume_cap(src2);
    try expectListEqual(L, list, &.{ 1, 2, 5, 10, 21, 31, 40, 50 }, @src(), "after prepends", .{});

    // Insert
    list.insert_one_assume_cap(3, 99);
    list.insert_many_assume_cap(0, src3);
    list.insert_many_assume_cap(list.get_len(), src4);
    try expectListEqual(L, list, &.{ 7, 8, 1, 2, 5, 99, 10, 21, 31, 40, 50, 60, 70 }, @src(), "after inserts", .{});

    // Set / get
    list.set(0, 77);
    list.set_last(88);
    list.set_nth_from_end(1, 66);
    try Test.expect_equal_src(list.get_last(), 88, @src(), "get_last", .{});
    try Test.expect_equal_src(list.get_nth_from_end(1), 66, @src(), "get_nth_from_end", .{});
    list.get_ptr(0).* = 78;
    try Test.expect_equal_src(list.get_ptr_const(0).*, 78, @src(), "get_ptr_const", .{});
    try Test.expect_equal_src(list.get_last_ptr().*, 88, @src(), "get_last_ptr", .{});
    try Test.expect_equal_src(list.get_last_ptr_const().*, 88, @src(), "get_last_ptr_const", .{});
    try Test.expect_equal_src(list.get_nth_from_end_ptr(1).*, 66, @src(), "get_nth_from_end_ptr", .{});
    try Test.expect_equal_src(list.get_nth_from_end_ptr_const(1).*, 66, @src(), "get_nth_from_end_ptr_const", .{});
    try expectListEqual(L, list, &.{ 78, 8, 1, 2, 5, 99, 10, 21, 31, 40, 50, 66, 88 }, @src(), "after set/get", .{});

    // Delete one (ordered)
    {
        var arr = [_]u32{ 0, 1, 2, 3, 4 };
        var l = L.from_slice_keep_data(arr[0..]);
        l.delete_one(0);
        try expectListEqual(L, l, &.{ 1, 2, 3, 4 }, @src(), "delete_one first", .{});
        arr = [_]u32{ 0, 1, 2, 3, 4 };
        l = L.from_slice_keep_data(arr[0..]);
        l.delete_one(2);
        try expectListEqual(L, l, &.{ 0, 1, 3, 4 }, @src(), "delete_one middle", .{});
        arr = [_]u32{ 0, 1, 2, 3, 4 };
        l = L.from_slice_keep_data(arr[0..]);
        try Test.expect_equal_src(l.remove_one(1), 1, @src(), "remove_one return", .{});
        try expectListEqual(L, l, &.{ 0, 2, 3, 4 }, @src(), "remove_one list", .{});
        try Test.expect_equal_src(l.pop(), 4, @src(), "pop return", .{});
        try expectListEqual(L, l, &.{ 0, 2, 3 }, @src(), "pop list", .{});
        try Test.expect_equal_src(l.try_pop(), @as(?u32, 3), @src(), "try_pop return", .{});
        l.clear();
        try Test.expect_true_src(l.is_empty(), @src(), "clear empties list", .{});
        try Test.expect_equal_src(l.try_pop(), @as(?u32, null), @src(), "try_pop empty", .{});
    }

    // Swap delete one
    {
        var arr = [_]u32{ 0, 1, 2, 3, 4 };
        var l = L.from_slice_keep_data(arr[0..]);
        l.swap_delete_one(1);
        try expectListEqual(L, l, &.{ 0, 4, 2, 3 }, @src(), "swap_delete_one", .{});
        arr = [_]u32{ 0, 1, 2, 3, 4 };
        l = L.from_slice_keep_data(arr[0..]);
        try Test.expect_equal_src(l.swap_remove_one(1), 1, @src(), "swap_remove_one return", .{});
        try expectListEqual(L, l, &.{ 0, 4, 2, 3 }, @src(), "swap_remove_one list", .{});
    }

    // Delete/remove ranges
    {
        var arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        var l = L.from_slice_keep_data(arr[0..]);
        l.delete_range(1, 3);
        try expectListEqual(L, l, &.{ 0, 3, 4, 5 }, @src(), "delete_range", .{});
        arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        l = L.from_slice_keep_data(arr[0..]);
        l.delete_count(1, 2);
        try expectListEqual(L, l, &.{ 0, 3, 4, 5 }, @src(), "delete_count", .{});

        var dest_buf: [8]u32 = undefined;
        var dest = L.from_slice_set_empty(dest_buf[0..]);
        arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        l = L.from_slice_keep_data(arr[0..]);
        l.remove_range(1, 3, &dest);
        try expectListEqual(L, l, &.{ 0, 3, 4, 5 }, @src(), "remove_range list", .{});
        try expectListEqual(L, dest, &.{ 1, 2 }, @src(), "remove_range dest", .{});

        dest.clear();
        arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        l = L.from_slice_keep_data(arr[0..]);
        l.remove_count(1, 2, &dest);
        try expectListEqual(L, l, &.{ 0, 3, 4, 5 }, @src(), "remove_count list", .{});
        try expectListEqual(L, dest, &.{ 1, 2 }, @src(), "remove_count dest", .{});

        arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        l = L.from_slice_keep_data(arr[0..]);
        l.swap_delete_range(1, 3);
        try expectListEqual(L, l, &.{ 0, 4, 5, 3 }, @src(), "swap_delete_range", .{});
        arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        l = L.from_slice_keep_data(arr[0..]);
        l.swap_delete_count(1, 2);
        try expectListEqual(L, l, &.{ 0, 4, 5, 3 }, @src(), "swap_delete_count", .{});

        dest.clear();
        arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        l = L.from_slice_keep_data(arr[0..]);
        l.swap_remove_range(1, 3, &dest);
        try expectListEqual(L, l, &.{ 0, 4, 5, 3 }, @src(), "swap_remove_range list", .{});
        try expectListEqual(L, dest, &.{ 1, 2 }, @src(), "swap_remove_range dest", .{});

        dest.clear();
        arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        l = L.from_slice_keep_data(arr[0..]);
        l.swap_remove_count(1, 2, &dest);
        try expectListEqual(L, l, &.{ 0, 4, 5, 3 }, @src(), "swap_remove_count list", .{});
        try expectListEqual(L, dest, &.{ 1, 2 }, @src(), "swap_remove_count dest", .{});
    }
}

test "ListSlice -> len/cap helpers" {
    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    var buf: [10]u32 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);

    list.set_len(5);
    try Test.expect_equal_src(list.get_len(), 5, @src(), "set_len", .{});
    list.incr_len(2);
    try Test.expect_equal_src(list.get_len(), 7, @src(), "incr_len", .{});
    list.decr_len(1);
    try Test.expect_equal_src(list.get_len(), 6, @src(), "decr_len", .{});
    list.set_len_unchecked(3);
    try Test.expect_equal_src(list.get_len(), 3, @src(), "set_len_unchecked", .{});
    list.set_len_to_cap();
    try Test.expect_equal_src(list.get_len(), 10, @src(), "set_len_to_cap", .{});
    list.decr_len_unchecked(4);
    try Test.expect_equal_src(list.get_len(), 6, @src(), "decr_len_unchecked", .{});
    list.incr_len_unchecked(2);
    try Test.expect_equal_src(list.get_len(), 8, @src(), "incr_len_unchecked", .{});
    list.incr_len_to_cap();
    try Test.expect_equal_src(list.get_len(), 10, @src(), "incr_len_to_cap", .{});
    list.set_len_clamped(20);
    try Test.expect_equal_src(list.get_len(), 10, @src(), "set_len_clamped high", .{});
    list.set_len_clamped(4);
    try Test.expect_equal_src(list.get_len(), 4, @src(), "set_len_clamped low", .{});
    list.incr_len_clamped(100);
    try Test.expect_equal_src(list.get_len(), 10, @src(), "incr_len_clamped", .{});
    list.decr_len_clamped(100);
    try Test.expect_equal_src(list.get_len(), 0, @src(), "decr_len_clamped", .{});

    list.set_len_unchecked(9);
    list.set_root_cap(8);
    try Test.expect_equal_src(list.get_cap(), 8, @src(), "set_root_cap cap", .{});
    try Test.expect_equal_src(list.get_len(), 8, @src(), "set_root_cap clamps len", .{});
    list.incr_root_cap(2);
    try Test.expect_equal_src(list.get_cap(), 10, @src(), "incr_root_cap", .{});
    list.decr_root_cap(3);
    try Test.expect_equal_src(list.get_cap(), 7, @src(), "decr_root_cap", .{});
    try Test.expect_equal_src(list.get_len(), 7, @src(), "decr_root_cap clamps len", .{});
    list.incr_root_cap_clamped(5);
    try Test.expect_equal_src(list.get_cap(), 12, @src(), "incr_root_cap_clamped", .{});
    list.decr_root_cap_clamped(100);
    try Test.expect_equal_src(list.get_cap(), 0, @src(), "decr_root_cap_clamped", .{});
    try Test.expect_equal_src(list.get_len(), 0, @src(), "decr_root_cap_clamped clamps len", .{});
}

test "ListSlice -> slices and references" {
    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const S = SliceMutableAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const SC = SliceImmutableAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const Src = SliceImmutableAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);

    var buf: [10]u32 = undefined;
    var base = L.from_slice_keep_data(buf[0..]);
    for (0..10) |i| base.set(@intCast(i), @intCast(i));

    // slice()
    {
        var s = base.slice(2, 5);
        try Test.expect_equal_src(s.get_len(), 3, @src(), "slice len", .{});
        try Test.expect_equal_src(s.get_cap(), 8, @src(), "slice cap", .{});
        try expectListEqual(S, s, &.{ 2, 3, 4 }, @src(), "slice contents", .{});
        s.set(0, 20);
        try Test.expect_equal_src(base.get(2), 20, @src(), "slice set writes through", .{});
        try expectListEqual(S, base.slice_from_start(3), &.{ 0, 1, 20 }, @src(), "slice_from_start", .{});
        try expectListEqual(S, base.slice_to_end(7), &.{ 7, 8, 9 }, @src(), "slice_to_end", .{});
        try expectListEqual(S, base.slice_entire(), &.{ 0, 1, 20, 3, 4, 5, 6, 7, 8, 9 }, @src(), "slice_entire", .{});

        const sc = base.slice_const(1, 4);
        try expectListEqual(SC, sc, &.{ 1, 20, 3 }, @src(), "slice_const", .{});
        try expectListEqual(SC, base.slice_from_start_const(2), &.{ 0, 1 }, @src(), "slice_from_start_const", .{});
        try expectListEqual(SC, base.slice_to_end_const(8), &.{ 8, 9 }, @src(), "slice_to_end_const", .{});
        try expectListEqual(SC, base.slice_entire_const(), &.{ 0, 1, 20, 3, 4, 5, 6, 7, 8, 9 }, @src(), "slice_entire_const", .{});

        // zig slices
        try Test.expect_slices_equal_t_src(u32, &.{ 1, 20, 3 }, base.zig_slice(1, 4), @src(), "zig_slice", .{});
        try Test.expect_slices_equal_t_src(u32, &.{ 1, 20, 3 }, base.zig_slice_const(1, 4), @src(), "zig_slice_const", .{});
        try Test.expect_slices_equal_t_src(u32, &.{ 0, 1 }, base.zig_slice_from_start(2), @src(), "zig_slice_from_start", .{});
        try Test.expect_slices_equal_t_src(u32, &.{ 0, 1 }, base.zig_slice_from_start_const(2), @src(), "zig_slice_from_start_const", .{});
        try Test.expect_slices_equal_t_src(u32, &.{ 8, 9 }, base.zig_slice_to_end(8), @src(), "zig_slice_to_end", .{});
        try Test.expect_slices_equal_t_src(u32, &.{ 8, 9 }, base.zig_slice_to_end_const(8), @src(), "zig_slice_to_end_const", .{});
        try Test.expect_slices_equal_t_src(u32, &.{ 0, 1, 20, 3, 4, 5, 6, 7, 8, 9 }, base.zig_slice_entire(), @src(), "zig_slice_entire", .{});
        try Test.expect_slices_equal_t_src(u32, &.{ 0, 1, 20, 3, 4, 5, 6, 7, 8, 9 }, base.zig_slice_entire_const(), @src(), "zig_slice_entire_const", .{});
    }

    // Reference movement and mutation
    {
        var s = base.slice(2, 5); // [20, 3, 4]
        s.incr_slice_start(1);
        try expectListEqual(S, s, &.{ 3, 4 }, @src(), "incr_slice_start", .{});
        try Test.expect_equal_src(s.get_cap(), 7, @src(), "incr_slice_start cap", .{});
        s.decr_slice_start(1);
        try expectListEqual(S, s, &.{ 20, 3, 4 }, @src(), "decr_slice_start", .{});
        s.incr_slice_end(1);
        try expectListEqual(S, s, &.{ 20, 3, 4, 5 }, @src(), "incr_slice_end", .{});
        s.decr_slice_end(1);
        try expectListEqual(S, s, &.{ 20, 3, 4 }, @src(), "decr_slice_end", .{});
        s.slide_slice_lower(1);
        try expectListEqual(S, s, &.{ 1, 20, 3 }, @src(), "slide_slice_lower", .{});
        s.slide_slice_higher(1);
        try expectListEqual(S, s, &.{ 20, 3, 4 }, @src(), "slide_slice_higher", .{});

        s.append_one_assume_cap(99);
        try expectListEqual(S, s, &.{ 20, 3, 4, 99 }, @src(), "reference append", .{});
        s.prepend_one_assume_cap(88);
        try expectListEqual(S, s, &.{ 88, 20, 3, 4, 99 }, @src(), "reference prepend", .{});
        s.insert_one_assume_cap(2, 77);
        try expectListEqual(S, s, &.{ 88, 20, 77, 3, 4, 99 }, @src(), "reference insert", .{});

        const more_arr = [_]u32{ 7, 8 };
        const more = Src.from_slice_const_keep_data(more_arr[0..]);
        s.append_many_assume_cap(more);
        try expectListEqual(S, s, &.{ 88, 20, 77, 3, 4, 99, 7, 8 }, @src(), "reference append_many", .{});

        s.delete_one(0);
        try expectListEqual(S, s, &.{ 20, 77, 3, 4, 99, 7, 8 }, @src(), "reference delete_one", .{});
        try Test.expect_equal_src(s.pop(), 8, @src(), "reference pop", .{});
        try expectListEqual(S, s, &.{ 20, 77, 3, 4, 99, 7 }, @src(), "reference pop list", .{});
    }

    // split off slices
    {
        const base_vals = [_]u32{ 0, 1, 20, 3, 4, 5, 6, 7, 8, 9 };
        for (base_vals, 0..) |v, i| base.set(@intCast(i), v);
        var s = base.slice(1, 7); // [1, 20, 3, 4, 5, 6]
        const first = s.split_off_slice_from_start(2);
        try expectListEqual(S, first, &.{ 1, 20 }, @src(), "split_off_slice_from_start first", .{});
        try expectListEqual(S, s, &.{ 3, 4, 5, 6 }, @src(), "split_off_slice_from_start rest", .{});
        const last = s.split_off_slice_from_end(1);
        try expectListEqual(S, last, &.{6}, @src(), "split_off_slice_from_end last", .{});
        try expectListEqual(S, s, &.{ 3, 4, 5 }, @src(), "split_off_slice_from_end rest", .{});

        var s2 = base.slice(2, 8); // [20, 3, 4, 5, 6, 7]
        const first_c = s2.split_off_slice_from_start_const(2);
        try expectListEqual(SC, first_c, &.{ 20, 3 }, @src(), "split_off_slice_from_start_const", .{});
        try expectListEqual(S, s2, &.{ 4, 5, 6, 7 }, @src(), "split_off_slice_from_start_const rest", .{});
        const last_c = s2.split_off_slice_from_end_const(1);
        try expectListEqual(SC, last_c, &.{7}, @src(), "split_off_slice_from_end_const", .{});
        try expectListEqual(S, s2, &.{ 4, 5, 6 }, @src(), "split_off_slice_from_end_const rest", .{});

        var s3 = base.slice(1, 6); // [1, 20, 3, 4, 5]
        const zs = s3.split_off_zig_slice_from_start(2);
        try Test.expect_slices_equal_t_src(u32, &.{ 1, 20 }, zs, @src(), "split_off_zig_slice_from_start", .{});
        try expectListEqual(S, s3, &.{ 3, 4, 5 }, @src(), "split_off_zig_slice_from_start rest", .{});
        const ze = s3.split_off_zig_slice_from_end(1);
        try Test.expect_slices_equal_t_src(u32, &.{5}, ze, @src(), "split_off_zig_slice_from_end", .{});
        try expectListEqual(S, s3, &.{ 3, 4 }, @src(), "split_off_zig_slice_from_end rest", .{});

        var s4 = base.slice(1, 6);
        const zsc = s4.split_off_zig_slice_from_start_const(2);
        try Test.expect_slices_equal_t_src(u32, &.{ 1, 20 }, zsc, @src(), "split_off_zig_slice_from_start_const", .{});
        try expectListEqual(S, s4, &.{ 3, 4, 5 }, @src(), "split_off_zig_slice_from_start_const rest", .{});
        const zec = s4.split_off_zig_slice_from_end_const(1);
        try Test.expect_slices_equal_t_src(u32, &.{5}, zec, @src(), "split_off_zig_slice_from_end_const", .{});
        try expectListEqual(S, s4, &.{ 3, 4 }, @src(), "split_off_zig_slice_from_end_const rest", .{});
    }
}

test "ListSlice -> memset" {
    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    var buf: [8]u32 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    list.set_len_to_cap();

    list.memset_cap(1);
    try expectListEqual(L, list, &.{ 1, 1, 1, 1, 1, 1, 1, 1 }, @src(), "memset_cap", .{});
    list.memset_range(2, 2, 5);
    try expectListEqual(L, list, &.{ 1, 1, 2, 2, 2, 1, 1, 1 }, @src(), "memset_range nonzero start", .{});
    list.memset_len(3);
    try expectListEqual(L, list, &.{ 3, 3, 3, 3, 3, 3, 3, 3 }, @src(), "memset_len", .{});

    list.memset_field_range(.@"$SELF", 4, 1, 3);
    try expectListEqual(L, list, &.{ 3, 4, 4, 3, 3, 3, 3, 3 }, @src(), "memset_field_range", .{});
    list.memset_field_len(.@"$SELF", 5);
    try expectListEqual(L, list, &.{ 5, 5, 5, 5, 5, 5, 5, 5 }, @src(), "memset_field_len", .{});
    list.memset_field_cap(.@"$SELF", 6);
    try expectListEqual(L, list, &.{ 6, 6, 6, 6, 6, 6, 6, 6 }, @src(), "memset_field_cap", .{});
}

test "ListSlice -> reverse/rotate/move/swap/shuffle" {
    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const Src = SliceImmutableAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);

    // reverse
    {
        var arr = [_]u32{ 0, 1, 2, 3, 4 };
        var list = L.from_slice_keep_data(arr[0..]);
        list.reverse_range(1, 4);
        try expectListEqual(L, list, &.{ 0, 3, 2, 1, 4 }, @src(), "reverse_range", .{});
        list.reverse();
        try expectListEqual(L, list, &.{ 4, 1, 2, 3, 0 }, @src(), "reverse", .{});
    }

    // rotate
    {
        var arr = [_]u32{ 0, 1, 2, 3, 4 };
        var list = L.from_slice_keep_data(arr[0..]);
        list.rotate(2);
        try expectListEqual(L, list, &.{ 3, 4, 0, 1, 2 }, @src(), "rotate right", .{});
        list.rotate(-1);
        try expectListEqual(L, list, &.{ 4, 0, 1, 2, 3 }, @src(), "rotate left", .{});
        list.rotate_range(1, 4, 1);
        try expectListEqual(L, list, &.{ 4, 2, 0, 1, 3 }, @src(), "rotate_range", .{});

        arr = [_]u32{ 0, 1, 2, 3, 4 };
        list = L.from_slice_keep_data(arr[0..]);
        list.rotate_range_right(0, 5, 2);
        try expectListEqual(L, list, &.{ 3, 4, 0, 1, 2 }, @src(), "rotate_range_right", .{});
        list.rotate_range_left(0, 5, 2);
        try expectListEqual(L, list, &.{ 0, 1, 2, 3, 4 }, @src(), "rotate_range_left", .{});
        list.rotate_right(1);
        try expectListEqual(L, list, &.{ 4, 0, 1, 2, 3 }, @src(), "rotate_right", .{});
        list.rotate_left(1);
        try expectListEqual(L, list, &.{ 0, 1, 2, 3, 4 }, @src(), "rotate_left", .{});
    }

    // move block
    {
        var arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        var list = L.from_slice_keep_data(arr[0..]);
        list.move_block_displace(1, 3, 4);
        try expectListEqual(L, list, &.{ 0, 3, 4, 5, 1, 2 }, @src(), "move_block_displace right", .{});
        arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        list = L.from_slice_keep_data(arr[0..]);
        list.move_block_right_displace(1, 3, 4);
        try expectListEqual(L, list, &.{ 0, 3, 4, 5, 1, 2 }, @src(), "move_block_right_displace", .{});
        arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        list = L.from_slice_keep_data(arr[0..]);
        list.move_block_left_displace(4, 6, 1);
        try expectListEqual(L, list, &.{ 0, 4, 5, 1, 2, 3 }, @src(), "move_block_left_displace", .{});
        arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        list = L.from_slice_keep_data(arr[0..]);
        list.move_block_right_overwrite(1, 3, 4);
        try expectListEqual(L, list, &.{ 0, 1, 2, 3, 1, 2 }, @src(), "move_block_right_overwrite", .{});
        arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        list = L.from_slice_keep_data(arr[0..]);
        list.move_block_left_overwrite(4, 6, 1);
        try expectListEqual(L, list, &.{ 0, 4, 5, 3, 4, 5 }, @src(), "move_block_left_overwrite", .{});
    }

    // move one / swap
    {
        var arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        var list = L.from_slice_keep_data(arr[0..]);
        list.move_one_displace(1, 4);
        try expectListEqual(L, list, &.{ 0, 2, 3, 4, 1, 5 }, @src(), "move_one_displace right", .{});
        arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        list = L.from_slice_keep_data(arr[0..]);
        list.move_one_displace(4, 1);
        try expectListEqual(L, list, &.{ 0, 4, 1, 2, 3, 5 }, @src(), "move_one_displace left", .{});
        arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        list = L.from_slice_keep_data(arr[0..]);
        list.move_one_right_displace(0, 2);
        try expectListEqual(L, list, &.{ 1, 2, 0, 3, 4, 5 }, @src(), "move_one_right_displace", .{});
        arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        list = L.from_slice_keep_data(arr[0..]);
        list.move_one_left_displace(3, 1);
        try expectListEqual(L, list, &.{ 0, 3, 1, 2, 4, 5 }, @src(), "move_one_left_displace", .{});
        arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        list = L.from_slice_keep_data(arr[0..]);
        list.move_one_overwrite(5, 0);
        try expectListEqual(L, list, &.{ 5, 1, 2, 3, 4, 5 }, @src(), "move_one_overwrite", .{});
        arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
        list = L.from_slice_keep_data(arr[0..]);
        list.swap(0, 5);
        try expectListEqual(L, list, &.{ 5, 1, 2, 3, 4, 0 }, @src(), "swap", .{});
        const val_b = list.get(5);
        list.swap_already_have_b(0, 5, val_b);
        try expectListEqual(L, list, &.{ 0, 1, 2, 3, 4, 5 }, @src(), "swap_already_have_b", .{});
    }

    // shuffle preserves the multiset
    {
        const N = 16;
        var arr: [N]u32 = undefined;
        for (0..N) |i| arr[i] = @intCast(i);
        var rand_impl = Root.Rand.create_new_default_prng_seeded_from_time(Test.io);
        const rand = rand_impl.random();

        var list = L.from_slice_keep_data(arr[0..]);
        list.shuffle_unbiased_once(rand);
        try expectMultiset(L, list, N, @src(), "shuffle_unbiased_once", .{});
        list.shuffle_unbiased(3, rand);
        try expectMultiset(L, list, N, @src(), "shuffle_unbiased", .{});
        list.shuffle_range_unbiased(0, N, 2, rand);
        try expectMultiset(L, list, N, @src(), "shuffle_range_unbiased", .{});
        list.shuffle_range_unbiased_once(2, N - 2, rand);
        try expectMultiset(L, list, N, @src(), "shuffle_range_unbiased_once", .{});
        list.shuffle_biased(5, rand);
        try expectMultiset(L, list, N, @src(), "shuffle_biased", .{});
        list.shuffle_range_biased(2, N - 2, 5, rand);
        try expectMultiset(L, list, N, @src(), "shuffle_range_biased", .{});

        const empty_src = [_]u32{};
        const empty = Src.from_slice_const_keep_data(empty_src[0..]);
        _ = empty;
    }
}

fn expectMultiset(comptime L: type, list: L, comptime N: usize, comptime src: std.lang.SourceLocation, comptime fail_description: []const u8, fail_args: anytype) !void {
    var seen: [N]u8 = @splat(0);
    for (0..list.get_len()) |i| {
        const v = list.get(@intCast(i));
        try Test.expect_true_src(v < N, src, fail_description ++ " (value out of range)", fail_args);
        try Test.expect_equal_src(seen[v], 0, src, fail_description ++ " (duplicate value)", fail_args);
        seen[v] = 1;
    }
    for (seen) |s| {
        try Test.expect_equal_src(s, 1, src, fail_description ++ " (missing value)", fail_args);
    }
}

test "ListSlice -> Traverser" {
    //    I
    //   / \
    //  G   H
    // /|\ /|\
    // ABC DEF
    const I: u8 = 0;
    const G: u8 = 1;
    const H: u8 = 2;
    const A: u8 = 3;
    const B: u8 = 4;
    const C: u8 = 5;
    const D: u8 = 6;
    const E: u8 = 7;
    const F: u8 = 8;
    const AA: u8 = 9;
    const BB: u8 = 10;
    const CC: u8 = 11;
    const DD: u8 = 12;
    const EE: u8 = 13;
    const FF: u8 = 14;
    const NULL: u8 = 255;
    const Node = struct {
        char: u8,
        first_child: u8,
        next_sibling: u8,
    };
    const NodeDual = struct {
        char: u8,
        first_child_lower: u8,
        first_child_upper: u8,
        next_sibling: u8,
    };
    var mem: [9]Node = undefined;
    var mem_dual: [15]NodeDual = undefined;
    mem[I] = Node{
        .char = 'i',
        .first_child = G,
        .next_sibling = NULL,
    };
    mem[G] = Node{
        .char = 'g',
        .first_child = A,
        .next_sibling = H,
    };
    mem[H] = Node{
        .char = 'h',
        .first_child = D,
        .next_sibling = NULL,
    };
    mem[A] = Node{
        .char = 'a',
        .first_child = NULL,
        .next_sibling = B,
    };
    mem[B] = Node{
        .char = 'b',
        .first_child = NULL,
        .next_sibling = C,
    };
    mem[C] = Node{
        .char = 'c',
        .first_child = NULL,
        .next_sibling = NULL,
    };
    mem[D] = Node{
        .char = 'd',
        .first_child = NULL,
        .next_sibling = E,
    };
    mem[E] = Node{
        .char = 'e',
        .first_child = NULL,
        .next_sibling = F,
    };
    mem[F] = Node{
        .char = 'f',
        .first_child = NULL,
        .next_sibling = NULL,
    };
    mem_dual[I] = NodeDual{
        .char = 'i',
        .first_child_lower = G,
        .first_child_upper = NULL,
        .next_sibling = NULL,
    };
    mem_dual[G] = NodeDual{
        .char = 'g',
        .first_child_lower = A,
        .first_child_upper = AA,
        .next_sibling = H,
    };
    mem_dual[H] = NodeDual{
        .char = 'h',
        .first_child_lower = D,
        .first_child_upper = DD,
        .next_sibling = NULL,
    };
    mem_dual[A] = NodeDual{
        .char = 'a',
        .first_child_lower = NULL,
        .first_child_upper = NULL,
        .next_sibling = B,
    };
    mem_dual[B] = NodeDual{
        .char = 'b',
        .first_child_lower = NULL,
        .first_child_upper = NULL,
        .next_sibling = C,
    };
    mem_dual[C] = NodeDual{
        .char = 'c',
        .first_child_lower = NULL,
        .first_child_upper = NULL,
        .next_sibling = NULL,
    };
    mem_dual[D] = NodeDual{
        .char = 'd',
        .first_child_lower = NULL,
        .first_child_upper = NULL,
        .next_sibling = E,
    };
    mem_dual[E] = NodeDual{
        .char = 'e',
        .first_child_lower = NULL,
        .first_child_upper = NULL,
        .next_sibling = F,
    };
    mem_dual[F] = NodeDual{
        .char = 'f',
        .first_child_lower = NULL,
        .first_child_upper = NULL,
        .next_sibling = NULL,
    };
    mem_dual[AA] = NodeDual{
        .char = 'A',
        .first_child_lower = NULL,
        .first_child_upper = NULL,
        .next_sibling = BB,
    };
    mem_dual[BB] = NodeDual{
        .char = 'B',
        .first_child_lower = NULL,
        .first_child_upper = NULL,
        .next_sibling = CC,
    };
    mem_dual[CC] = NodeDual{
        .char = 'C',
        .first_child_lower = NULL,
        .first_child_upper = NULL,
        .next_sibling = NULL,
    };
    mem_dual[DD] = NodeDual{
        .char = 'D',
        .first_child_lower = NULL,
        .first_child_upper = NULL,
        .next_sibling = EE,
    };
    mem_dual[EE] = NodeDual{
        .char = 'E',
        .first_child_lower = NULL,
        .first_child_upper = NULL,
        .next_sibling = FF,
    };
    mem_dual[FF] = NodeDual{
        .char = 'F',
        .first_child_lower = NULL,
        .first_child_upper = NULL,
        .next_sibling = NULL,
    };
    const Out = struct {
        buf: [15]u8 = undefined,
        idx: u8 = 0,
    };
    const TravList = ListSlice(.{ .ELEM = Node, .IDX = u8, .FIELD_LAYOUT = .WHOLE_STRUCTS, .INDEX_LAYOUT = .SERIAL_INDEXES, .OWNERSHIP = .OWNED_NOT_ALLOCATED, .ALLOC_SOURCE = .PASSED_ALLOCATOR_INTERFACE });
    const TravListDual = ListSlice(.{ .ELEM = NodeDual, .IDX = u8, .FIELD_LAYOUT = .WHOLE_STRUCTS, .INDEX_LAYOUT = .SERIAL_INDEXES, .OWNERSHIP = .OWNED_NOT_ALLOCATED, .ALLOC_SOURCE = .PASSED_ALLOCATOR_INTERFACE });
    const Trav = TravList.ForwardLinkedTraverser(&.{TravList.Field.first_child}, TravList.Field.next_sibling, .MAX_STACK_LEN_NOT_IMPORTANT);
    const TravDual = TravListDual.ForwardLinkedTraverser(&.{ TravListDual.Field.first_child_lower, TravListDual.Field.first_child_upper }, TravListDual.Field.next_sibling, .MAX_STACK_LEN_NOT_IMPORTANT);
    const PROTO = struct {
        fn act(list: TravList, idx: u8, out: *Out, comptime _: void) void {
            out.buf[out.idx] = list.get(idx).char;
            out.idx += 1;
        }
        fn act_rt(list: TravList, idx: u8, out: *Out, _: void) void {
            out.buf[out.idx] = list.get(idx).char;
            out.idx += 1;
        }
        fn act_dual(list: TravListDual, idx: u8, out: *Out, comptime _: void) void {
            out.buf[out.idx] = list.get(idx).char;
            out.idx += 1;
        }
        fn act_dual_rt(list: TravListDual, idx: u8, out: *Out, _: void) void {
            out.buf[out.idx] = list.get(idx).char;
            out.idx += 1;
        }
    };
    var stack_mem: [4]Trav.StackFrame = undefined;
    var stack_mem_dual: [4]TravDual.StackFrame = undefined;
    const stack = Trav.Stack.from_slice_set_empty(stack_mem[0..]);
    const stack_dual = TravDual.Stack.from_slice_set_empty(stack_mem_dual[0..]);
    const nodes = TravList.from_slice_keep_data(mem[0..]);
    const nodes_dual = TravListDual.from_slice_keep_data(mem_dual[0..]);
    var out = Out{};
    var trav = Trav.init_static_stack(nodes, stack);
    var trav_dual = TravDual.init_static_stack(nodes_dual, stack_dual);
    try trav.do_action_on_all_nodes(.CHILDREN_FIRST, .all_child_paths(), I, &out, {}, null, .COMPTIME_FN_PTR, {}, PROTO.act);
    try Test.expect_strings_equal(out.buf[0..out.idx], "result", "abcgdefhi", "expected", "", .{});
    out.idx = 0;
    try trav.do_action_on_all_nodes(.CHILDREN_FIRST, .all_child_paths(), I, &out, {}, null, .RUNTIME_FN_PTR, PROTO.act_rt, {});
    try Test.expect_strings_equal(out.buf[0..out.idx], "result", "abcgdefhi", "expected", "", .{});
    out.idx = 0;
    try trav.do_action_on_all_nodes(.PARENTS_FIRST, .all_child_paths(), I, &out, {}, null, .COMPTIME_FN_PTR, {}, PROTO.act);
    try Test.expect_strings_equal(out.buf[0..out.idx], "result", "igabchdef", "expected", "", .{});
    out.idx = 0;
    try trav_dual.do_action_on_all_nodes(.CHILDREN_FIRST, .all_child_paths(), I, &out, {}, null, .COMPTIME_FN_BODY, {}, PROTO.act_dual);
    try Test.expect_strings_equal(out.buf[0..out.idx], "result", "abcABCgdefDEFhi", "expected", "", .{});
    out.idx = 0;
    try trav_dual.do_action_on_all_nodes(.CHILDREN_FIRST, .all_child_paths(), I, &out, {}, null, .RUNTIME_FN_PTR, PROTO.act_dual_rt, {});
    try Test.expect_strings_equal(out.buf[0..out.idx], "result", "abcABCgdefDEFhi", "expected", "", .{});
    out.idx = 0;
    try trav_dual.do_action_on_all_nodes(.PARENTS_FIRST, .all_child_paths(), I, &out, {}, null, .COMPTIME_FN_PTR, {}, PROTO.act_dual);
    try Test.expect_strings_equal(out.buf[0..out.idx], "result", "igabcABChdefDEF", "expected", "", .{});
    out.idx = 0;
    try trav_dual.do_action_on_all_nodes(.CHILDREN_FIRST, .only_child_paths(&.{.first_child_lower}), I, &out, {}, null, .COMPTIME_FN_PTR, {}, PROTO.act_dual);
    try Test.expect_strings_equal(out.buf[0..out.idx], "result", "abcgdefhi", "expected", "", .{});
    out.idx = 0;
    try trav_dual.do_action_on_all_nodes(.PARENTS_FIRST, .exclude_child_paths(&.{.first_child_lower}), I, &out, {}, null, .COMPTIME_FN_PTR, {}, PROTO.act_dual);
    try Test.expect_strings_equal(out.buf[0..out.idx], "result", "i", "expected", "", .{});
    out.idx = 0;
    try trav_dual.do_action_on_all_nodes(.PARENTS_FIRST, .only_child_paths(&.{.first_child_upper}), I, &out, {}, null, .COMPTIME_FN_PTR, {}, PROTO.act_dual);
    try Test.expect_strings_equal(out.buf[0..out.idx], "result", "i", "expected", "", .{});
    out.idx = 0;
    try trav_dual.do_action_on_all_nodes(.CHILDREN_FIRST, .exclude_child_paths(&.{.first_child_upper}), I, &out, {}, null, .COMPTIME_FN_PTR, {}, PROTO.act_dual);
    try Test.expect_strings_equal(out.buf[0..out.idx], "result", "abcgdefhi", "expected", "", .{});
    out.idx = 0;
}

test "ListSlice -> median_of_3_indexes" {
    const STATIC_IDS = [3]u32{ 0, 1, 2 };
    const Case = struct {
        input: [3]u8,
        med_idxs: []const u32,

        pub fn new(vals: [3]u8, med_idxs: []const u32) @This() {
            return @This(){
                .input = vals,
                .med_idxs = med_idxs,
            };
        }
    };
    const cases = [_]Case{
        Case.new(.{ 1, 2, 3 }, &.{1}),
        Case.new(.{ 1, 3, 2 }, &.{2}),
        Case.new(.{ 2, 1, 3 }, &.{0}),
        Case.new(.{ 2, 3, 1 }, &.{0}),
        Case.new(.{ 3, 1, 2 }, &.{2}),
        Case.new(.{ 3, 2, 1 }, &.{1}),
        Case.new(.{ 3, 3, 3 }, &.{ 0, 1, 2 }),
        Case.new(.{ 1, 1, 2 }, &.{ 0, 1 }),
        Case.new(.{ 1, 2, 2 }, &.{ 1, 2 }),
    };
    const U8List = SliceImmutableAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const SORT = struct {
        fn u8_greater_than_idx_idx(self: U8List, idx_a: u32, idx_b: u32, _: void, _: void) bool {
            return self.get(idx_a) > self.get(idx_b);
        }
    };
    next_case: for (cases) |case| {
        const list = U8List.from_slice_const_keep_data(&case.input);
        const med_idx = list.median_index_of_3(STATIC_IDS, SORT.u8_greater_than_idx_idx);
        const med_val = list.get(med_idx);
        for (case.med_idxs) |valid_median_idx| {
            if (med_idx == valid_median_idx) {
                try Test.expect_equal(med_val, "med_val", case.input[med_idx], "case.input[med_idx]", "", .{});
                continue :next_case;
            }
        }
        return error.median_idx_returned_is_incorrect;
    }
}

test "ListSlice -> sorting algorithms" {
    const SORT_TEST_CASES = struct {
        pub const Case = struct {
            input: []const u8,
            expected_output: []const u8,
        };

        const in01 = [_]u8{};
        const ex01 = [_]u8{};

        const in02 = [_]u8{42};
        const ex02 = [_]u8{42};

        const in03 = [_]u8{ 1, 2 };
        const ex03 = [_]u8{ 1, 2 };

        const in04 = [_]u8{ 2, 1 };
        const ex04 = [_]u8{ 1, 2 };

        const in05 = [_]u8{ 7, 7 };
        const ex05 = [_]u8{ 7, 7 };

        const in06 = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8 };
        const ex06 = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8 };

        const in07 = [_]u8{ 8, 7, 6, 5, 4, 3, 2, 1 };
        const ex07 = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8 };

        const in08 = [_]u8{ 0, 0, 0, 0, 0 };
        const ex08 = [_]u8{ 0, 0, 0, 0, 0 };

        const in09 = [_]u8{ 255, 255, 255, 255, 255 };
        const ex09 = [_]u8{ 255, 255, 255, 255, 255 };

        const in10 = [_]u8{ 0, 255, 0, 255, 0, 255, 0, 255 };
        const ex10 = [_]u8{ 0, 0, 0, 0, 255, 255, 255, 255 };

        const in11 = [_]u8{ 255, 0, 128, 0, 255, 128 };
        const ex11 = [_]u8{ 0, 0, 128, 128, 255, 255 };

        const in12 = [_]u8{ 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5 };
        const ex12 = [_]u8{ 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5, 5 };

        const in13 = [_]u8{ 1, 2, 1, 2, 1, 2, 1, 2 };
        const ex13 = [_]u8{ 1, 1, 1, 1, 2, 2, 2, 2 };

        const in14 = [_]u8{ 3, 1, 2, 3, 1, 2, 3, 1, 2, 3 };
        const ex14 = [_]u8{ 1, 1, 1, 2, 2, 2, 3, 3, 3, 3 };

        const in15 = [_]u8{ 9, 9, 9, 1, 9, 9, 9, 9, 9, 9 };
        const ex15 = [_]u8{ 1, 9, 9, 9, 9, 9, 9, 9, 9, 9 };

        const in16 = [_]u8{ 9, 1, 2, 3, 4, 5, 6, 7, 8 };
        const ex16 = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8, 9 };

        const in17 = [_]u8{ 2, 3, 4, 5, 6, 7, 8, 9, 1 };
        const ex17 = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8, 9 };

        const in18 = [_]u8{ 1, 2, 3, 5, 4, 6, 7, 8 };
        const ex18 = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8 };

        const in19 = [_]u8{ 1, 3, 5, 7, 8, 6, 4, 2 };
        const ex19 = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8 };

        const in20 = [_]u8{ 1, 2, 3, 1, 2, 3, 1, 2, 3, 1, 2, 3 };
        const ex20 = [_]u8{ 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3 };

        const in21 = [_]u8{ 5, 6, 7, 8, 1, 2, 3, 4 };
        const ex21 = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8 };

        const in22 = [_]u8{ 200, 100, 100, 100, 100, 100, 50 };
        const ex22 = [_]u8{ 50, 100, 100, 100, 100, 100, 200 };

        const in23 = [_]u8{ 10, 30, 20, 10, 30, 20, 10, 30, 20 };
        const ex23 = [_]u8{ 10, 10, 10, 20, 20, 20, 30, 30, 30 };

        const in24 = [_]u8{
            32, 31, 30, 29, 28, 27, 26, 25,
            24, 23, 22, 21, 20, 19, 18, 17,
            16, 15, 14, 13, 12, 11, 10, 9,
            8,  7,  6,  5,  4,  3,  2,  1,
        };
        const ex24 = [_]u8{
            1,  2,  3,  4,  5,  6,  7,  8,
            9,  10, 11, 12, 13, 14, 15, 16,
            17, 18, 19, 20, 21, 22, 23, 24,
            25, 26, 27, 28, 29, 30, 31, 32,
        };

        const in25 = [_]u8{
            255, 254, 253, 252, 251, 250, 249, 248,
            247, 246, 245, 244, 243, 242, 241, 240,
            128, 127, 126, 125, 3,   2,   1,   0,
        };
        const ex25 = [_]u8{
            0,   1,   2,   3,   125, 126, 127, 128,
            240, 241, 242, 243, 244, 245, 246, 247,
            248, 249, 250, 251, 252, 253, 254, 255,
        };

        const CASES = [_]Case{
            Case{ .input = in01[0..], .expected_output = ex01[0..] },
            Case{ .input = in02[0..], .expected_output = ex02[0..] },
            Case{ .input = in03[0..], .expected_output = ex03[0..] },
            Case{ .input = in04[0..], .expected_output = ex04[0..] },
            Case{ .input = in05[0..], .expected_output = ex05[0..] },
            Case{ .input = in06[0..], .expected_output = ex06[0..] },
            Case{ .input = in07[0..], .expected_output = ex07[0..] },
            Case{ .input = in08[0..], .expected_output = ex08[0..] },
            Case{ .input = in09[0..], .expected_output = ex09[0..] },
            Case{ .input = in10[0..], .expected_output = ex10[0..] },
            Case{ .input = in11[0..], .expected_output = ex11[0..] },
            Case{ .input = in12[0..], .expected_output = ex12[0..] },
            Case{ .input = in13[0..], .expected_output = ex13[0..] },
            Case{ .input = in14[0..], .expected_output = ex14[0..] },
            Case{ .input = in15[0..], .expected_output = ex15[0..] },
            Case{ .input = in16[0..], .expected_output = ex16[0..] },
            Case{ .input = in17[0..], .expected_output = ex17[0..] },
            Case{ .input = in18[0..], .expected_output = ex18[0..] },
            Case{ .input = in19[0..], .expected_output = ex19[0..] },
            Case{ .input = in20[0..], .expected_output = ex20[0..] },
            Case{ .input = in21[0..], .expected_output = ex21[0..] },
            Case{ .input = in22[0..], .expected_output = ex22[0..] },
            Case{ .input = in23[0..], .expected_output = ex23[0..] },
            Case{ .input = in24[0..], .expected_output = ex24[0..] },
            Case{ .input = in25[0..], .expected_output = ex25[0..] },
        };
        const LONGEST_CASE = find: {
            var longest: usize = 0;
            for (CASES[0..]) |case| {
                longest = @max(longest, case.input.len);
            }
            break :find longest;
        };
        const NUM_RANDOM_TESTS: usize = 50;
    };
    const BUF_MAX_LEN: usize = @max(SORT_TEST_CASES.LONGEST_CASE, 50);
    const U8ListWhole = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    // const U8ListSplit = ListNotAllocated(u8, .SPLIT_FIELDS, .SERIAL_INDEXES);
    var rand_impl = Root.Rand.create_new_default_prng_seeded_from_time(Test.io);
    const rand = rand_impl.random();
    const SORT = struct {
        fn u8_less_than_idx_val(list: U8ListWhole, idx_a: u32, val_b: u8, _: void, _: void) bool {
            return list.get(idx_a) < val_b;
        }
        fn u8_greater_than_idx_val(list: U8ListWhole, idx_a: u32, val_b: u8, _: void, _: void) bool {
            return list.get(idx_a) > val_b;
        }
        fn u8_greater_than_idx_idx(list: U8ListWhole, idx_a: u32, idx_b: u32, _: void, _: void) bool {
            return list.get(idx_a) > list.get(idx_b);
        }
        fn u8_equal_idx_val(list: U8ListWhole, idx_a: u32, val_b: u8, _: void, _: void) bool {
            return list.get(idx_a) == val_b;
        }
    };
    {
        var buf_whole: [BUF_MAX_LEN]u8 = undefined;
        var list_whole = U8ListWhole.from_slice_set_empty(buf_whole[0..]);
        // var buf_whole: [BUF_MAX_LEN]u8 = undefined;
        // var list_split = U8ListSplit.from_slice_set_empty(buf[0..]);
        var is_sorted: bool = false;
        for (SORT_TEST_CASES.CASES[0..], 0..) |case, c| {
            list_whole.set_len_unchecked(@intCast(case.input.len));
            const buf_slice = list_whole.zig_slice_entire();
            // Insertion Sort
            @memcpy(buf_slice, case.input);
            list_whole.insertion_sort(SORT.u8_greater_than_idx_val);
            try Test.expect_slices_equal_t_src(u8, case.expected_output, buf_slice, @src(), "static case {d} failed on Insertion Sort", .{c + 1});
            is_sorted = list_whole.is_sorted(SORT.u8_greater_than_idx_idx);
            try Test.expect_true_src(is_sorted, @src(), "", .{});
            // Quicksort
            @memcpy(buf_slice, case.input);
            list_whole.quicksort(SORT.u8_less_than_idx_val, SORT.u8_greater_than_idx_idx, SORT.u8_greater_than_idx_val, SORT.u8_equal_idx_val);
            try Test.expect_slices_equal_t_src(u8, case.expected_output, buf_slice, @src(), "static case {d} failed on Quick Sort", .{c + 1});
            is_sorted = list_whole.is_sorted(SORT.u8_greater_than_idx_idx);
            try Test.expect_true_src(is_sorted, @src(), "", .{});
            // Heapsort
            @memcpy(buf_slice, case.input);
            list_whole.heapsort(SORT.u8_greater_than_idx_idx, SORT.u8_greater_than_idx_val);
            try Test.expect_slices_equal_t_src(u8, case.expected_output, buf_slice, @src(), "static case {d} failed on on Heap Sort", .{c + 1});
            is_sorted = list_whole.is_sorted(SORT.u8_greater_than_idx_idx);
            try Test.expect_true_src(is_sorted, @src(), "", .{});
        }
        for (0..SORT_TEST_CASES.NUM_RANDOM_TESTS) |_| {
            const buf_len = rand.intRangeAtMost(usize, 2, BUF_MAX_LEN);
            list_whole.set_len_unchecked(@intCast(buf_len));
            const buf_slice = list_whole.zig_slice_entire();
            // Insertion Sort Random
            for (0..buf_len) |i| {
                buf_slice[i] = rand.int(u8);
            }
            list_whole.insertion_sort(SORT.u8_greater_than_idx_val);
            is_sorted = list_whole.is_sorted(SORT.u8_greater_than_idx_idx);
            try Test.expect_true_src(is_sorted, @src(), "", .{});
            // Quicksort Random
            for (0..buf_len) |i| {
                buf_slice[i] = rand.int(u8);
            }
            list_whole.quicksort(SORT.u8_less_than_idx_val, SORT.u8_greater_than_idx_idx, SORT.u8_greater_than_idx_val, SORT.u8_equal_idx_val);
            is_sorted = list_whole.is_sorted(SORT.u8_greater_than_idx_idx);
            try Test.expect_true_src(is_sorted, @src(), "", .{});
            // Heapsort Random
            for (0..buf_len) |i| {
                buf_slice[i] = rand.int(u8);
            }
            list_whole.heapsort(SORT.u8_greater_than_idx_idx, SORT.u8_greater_than_idx_val);
            is_sorted = list_whole.is_sorted(SORT.u8_greater_than_idx_idx);
            try Test.expect_true_src(is_sorted, @src(), "", .{});
        }
    }
}

test "ListSlice -> copy to" {
    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    var src_buf = [_]u32{ 0, 1, 2, 3, 4, 5 };
    var dst_buf: [8]u32 = @splat(99);
    const src = L.from_slice_keep_data(src_buf[0..]);
    var dst = L.from_slice_keep_data(dst_buf[0..]);

    src.copy_self_range_to_dest_range(1, 4, &dst, 2);
    try expectListEqual(L, dst, &.{ 99, 99, 1, 2, 3, 99, 99, 99 }, @src(), "copy_self_range_to_dest_range", .{});

    dst_buf = @splat(99);
    src.copy_self_range_to_dest_start(1, 4, &dst);
    try expectListEqual(L, dst, &.{ 1, 2, 3, 99, 99, 99, 99, 99 }, @src(), "copy_self_range_to_dest_start", .{});

    dst_buf = @splat(99);
    src.copy_self_range_to_dest_end(1, 4, &dst);
    try expectListEqual(L, dst, &.{ 99, 99, 99, 99, 99, 1, 2, 3 }, @src(), "copy_self_range_to_dest_end", .{});

    dst_buf = @splat(99);
    src.copy_self_start_to_dest_range(3, &dst, 1);
    try expectListEqual(L, dst, &.{ 99, 0, 1, 2, 99, 99, 99, 99 }, @src(), "copy_self_start_to_dest_range", .{});

    dst_buf = @splat(99);
    src.copy_self_start_to_dest_start(3, &dst);
    try expectListEqual(L, dst, &.{ 0, 1, 2, 99, 99, 99, 99, 99 }, @src(), "copy_self_start_to_dest_start", .{});

    dst_buf = @splat(99);
    src.copy_self_start_to_dest_end(3, &dst);
    try expectListEqual(L, dst, &.{ 99, 99, 99, 99, 99, 0, 1, 2 }, @src(), "copy_self_start_to_dest_end", .{});

    dst_buf = @splat(99);
    src.copy_self_end_to_dest_range(2, &dst, 0);
    try expectListEqual(L, dst, &.{ 4, 5, 99, 99, 99, 99, 99, 99 }, @src(), "copy_self_end_to_dest_range", .{});

    dst_buf = @splat(99);
    src.copy_self_end_to_dest_start(2, &dst);
    try expectListEqual(L, dst, &.{ 4, 5, 99, 99, 99, 99, 99, 99 }, @src(), "copy_self_end_to_dest_start", .{});

    dst_buf = @splat(99);
    src.copy_self_end_to_dest_end(2, &dst);
    try expectListEqual(L, dst, &.{ 99, 99, 99, 99, 99, 99, 4, 5 }, @src(), "copy_self_end_to_dest_end", .{});

    dst_buf = @splat(99);
    src.copy_entire_self_to_dest_range(&dst, 2);
    try expectListEqual(L, dst, &.{ 99, 99, 0, 1, 2, 3, 4, 5 }, @src(), "copy_entire_self_to_dest_range", .{});

    dst_buf = @splat(99);
    src.copy_entire_self_to_dest_start(&dst);
    try expectListEqual(L, dst, &.{ 0, 1, 2, 3, 4, 5, 99, 99 }, @src(), "copy_entire_self_to_dest_start", .{});

    dst_buf = @splat(99);
    src.copy_entire_self_to_dest_end(&dst);
    try expectListEqual(L, dst, &.{ 99, 99, 0, 1, 2, 3, 4, 5 }, @src(), "copy_entire_self_to_dest_end", .{});
}

test "ListSlice -> find / binary search / binary insert" {
    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const Cmp = struct {
        fn equal(list: L, idx: u32, val: u32, _: void, _: void) bool {
            return list.get(idx) == val;
        }
        fn greater(list: L, idx: u32, val: u32, _: void, _: void) bool {
            return list.get(idx) > val;
        }
        fn less(list: L, idx: u32, val: u32, _: void, _: void) bool {
            return list.get(idx) < val;
        }
    };
    var buf: [8]u32 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    const init = [_]u32{ 1, 3, 3, 5, 7 };
    list.set_len_unchecked(@intCast(init.len));
    @memcpy(list.zig_slice_entire(), init[0..]);

    try Test.expect_equal_src(list.find_first_implicit(3), @as(?u32, 1), @src(), "find_first_implicit duplicate", .{});
    try Test.expect_equal_src(list.find_last_implicit(3), @as(?u32, 2), @src(), "find_last_implicit duplicate", .{});
    try Test.expect_equal_src(list.find_first_implicit(9), @as(?u32, null), @src(), "find_first_implicit missing", .{});
    try Test.expect_equal_src(list.find_first_in_range_implicit(3, 2, 5), @as(?u32, 2), @src(), "find_first_in_range_implicit", .{});
    try Test.expect_equal_src(list.find_last_in_range_implicit(3, 0, 2), @as(?u32, 1), @src(), "find_last_in_range_implicit", .{});
    try Test.expect_equal_src(list.find_first(3, Cmp.equal), @as(?u32, 1), @src(), "find_first runtime", .{});
    try Test.expect_equal_src(list.find_last(3, Cmp.equal), @as(?u32, 2), @src(), "find_last runtime", .{});

    try Test.expect_equal_src(list.binary_search_implicit(5), @as(?u32, 3), @src(), "binary_search_implicit", .{});
    try Test.expect_equal_src(list.binary_search_implicit(9), @as(?u32, null), @src(), "binary_search_implicit missing", .{});
    const found_dup = list.binary_search_implicit(3);
    try Test.expect_true_src(found_dup != null and list.get(found_dup.?) == 3, @src(), "binary_search_implicit duplicate", .{});
    try Test.expect_equal_src(list.binary_search(5, Cmp.equal, Cmp.greater), @as(?u32, 3), @src(), "binary_search runtime", .{});

    try Test.expect_equal_src(list.binary_insert_location_implicit(4), 3, @src(), "binary_insert_location_implicit", .{});
    try Test.expect_equal_src(list.binary_insert_location_advanced_left_bias(3, 0, 5, {}, {}, .RUNTIME_FN_PTR, Cmp.less, {}), 1, @src(), "binary_insert_location left bias", .{});
    try Test.expect_equal_src(list.binary_insert_location_advanced_right_bias(3, 0, 5, {}, {}, .RUNTIME_FN_PTR, Cmp.greater, {}), 3, @src(), "binary_insert_location right bias", .{});

    try Test.expect_equal_src(list.binary_insert_implicit_assume_cap(4), 3, @src(), "binary_insert_implicit_assume_cap", .{});
    try expectListEqual(L, list, &.{ 1, 3, 3, 4, 5, 7 }, @src(), "after binary insert", .{});
    try Test.expect_equal_src(list.binary_insert_assume_cap(3, Cmp.greater), 3, @src(), "binary_insert_assume_cap", .{});
    try expectListEqual(L, list, &.{ 1, 3, 3, 3, 4, 5, 7 }, @src(), "after right-biased binary insert", .{});
    try Test.expect_equal_src(list.binary_insert_in_range_implicit_assume_cap(3, 0, 7), 4, @src(), "binary_insert_in_range_implicit_assume_cap", .{});
    try expectListEqual(L, list, &.{ 1, 3, 3, 3, 3, 4, 5, 7 }, @src(), "after left-biased binary insert", .{});

    // The reallocating binary insert variants require an allocated list.
    const LA = ListAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const Src = SliceImmutableAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const CmpA = struct {
        fn greater(lst: LA, idx: u32, val: u32, _: void, _: void) bool {
            return lst.get(idx) > val;
        }
        fn less(lst: LA, idx: u32, val: u32, _: void, _: void) bool {
            return lst.get(idx) < val;
        }
    };
    const alloc = std.testing.allocator;
    var alist = LA.allocate_new(8, alloc);
    defer alist.free(alloc);
    const init_src = Src.from_slice_const_keep_data(init[0..]);
    alist.append_many_assume_cap(init_src);
    try Test.expect_equal_src(alist.binary_insert_advanced_right_bias(3, 0, 5, alloc, .GROW_BY_100_PERCENT, {}, {}, .RUNTIME_FN_PTR, CmpA.greater, {}), 3, @src(), "binary_insert_advanced_right_bias", .{});
    try expectListEqual(LA, alist, &.{ 1, 3, 3, 3, 5, 7 }, @src(), "allocated after right-biased binary insert", .{});
    try Test.expect_equal_src(alist.binary_insert_advanced_left_bias(3, 0, 6, alloc, .GROW_BY_100_PERCENT, {}, {}, .RUNTIME_FN_PTR, CmpA.less, {}), 1, @src(), "binary_insert_advanced_left_bias", .{});
    try expectListEqual(LA, alist, &.{ 1, 3, 3, 3, 3, 5, 7 }, @src(), "allocated after left-biased binary insert", .{});
}

test "ListSlice -> allocated and cached alloc" {
    const alloc = std.testing.allocator;
    const L = ListAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    var list = L.allocate_new(2, alloc);
    defer list.free_if_non_zero(alloc);
    try Test.expect_equal_src(list.get_cap(), 2, @src(), "allocated initial cap", .{});
    list.append_one(10, alloc);
    list.append_one(20, alloc);
    try expectListEqual(L, list, &.{ 10, 20 }, @src(), "allocated appends", .{});
    list.append_one(30, alloc);
    try Test.expect_true_src(list.get_cap() >= 3, @src(), "allocated grew", .{});
    try expectListEqual(L, list, &.{ 10, 20, 30 }, @src(), "allocated after growth", .{});
    list.prepend_one(5, alloc);
    list.insert_one(2, 15, alloc);
    try expectListEqual(L, list, &.{ 5, 10, 15, 20, 30 }, @src(), "allocated prepend/insert", .{});

    list.grow(16, .GROW_EXACT_NEEDED, alloc);
    try Test.expect_equal_src(list.get_cap(), 16, @src(), "grow exact", .{});
    list.shrink_capacity_to_at_most(8, alloc);
    try Test.expect_equal_src(list.get_cap(), 8, @src(), "shrink to at most", .{});
    list.shrink_capacity_reserve_at_most_n_free_space(1, alloc);
    try Test.expect_equal_src(list.get_cap(), 6, @src(), "shrink reserve free space", .{});
    try list.grow_capacity_if_needed_for_n_more_elems_might_error(4, .GROW_BY_100_PERCENT, alloc);
    try Test.expect_equal_src(list.get_cap(), 18, @src(), "grow if needed might error", .{});
    try list.resize_capacity_exact_might_error(12, alloc);
    try Test.expect_equal_src(list.get_cap(), 12, @src(), "resize exact might error", .{});
    list.free(alloc);

    const LC = ListSlice(.{ .ELEM = u32, .IDX = u32, .FIELD_LAYOUT = .WHOLE_STRUCTS, .INDEX_LAYOUT = .SERIAL_INDEXES, .OWNERSHIP = .OWNED_ALLOCATED, .ALLOC_SOURCE = .CACHED_ALLOCATOR_INTERFACE });
    var cached = LC.allocate_new(2, alloc);
    cached.append_one(1, {});
    cached.append_one(2, {});
    cached.append_one(3, {});
    cached.prepend_one(0, {});
    try expectListEqual(LC, cached, &.{ 0, 1, 2, 3 }, @src(), "cached alloc operations", .{});
    cached.grow(8, .GROW_EXACT_NEEDED, {});
    try Test.expect_equal_src(cached.get_cap(), 8, @src(), "cached grow", .{});
    cached.free({});
}

test "ListSlice -> split fields" {
    const Item = struct {
        a: u32,
        b: u16,
        c: u8,
    };
    const L = ListNotAllocatedAdvanced(Item, .SPLIT_FIELDS, .SERIAL_INDEXES);
    var buf: [6]Item = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    list.set_len_unchecked(3);
    list.set(0, .{ .a = 1, .b = 2, .c = 3 });
    list.set(1, .{ .a = 4, .b = 5, .c = 6 });
    list.set(2, .{ .a = 7, .b = 8, .c = 9 });
    try expectListEqual(L, list, &.{ Item{ .a = 1, .b = 2, .c = 3 }, Item{ .a = 4, .b = 5, .c = 6 }, Item{ .a = 7, .b = 8, .c = 9 } }, @src(), "split fields set/get", .{});

    try Test.expect_equal_src(list.get_field(.a, 1), 4, @src(), "split get_field a", .{});
    try Test.expect_equal_src(list.get_field(.b, 2), 8, @src(), "split get_field b", .{});
    list.set_field(.c, 0, 30);
    try Test.expect_equal_src(list.get_field(.c, 0), 30, @src(), "split set_field c", .{});
    list.get_field_ptr(.a, 1).* = 40;
    try Test.expect_equal_src(list.get_field(.a, 1), 40, @src(), "split get_field_ptr a", .{});

    try Test.expect_slices_equal_t_src(u32, &.{ 1, 40, 7 }, list.get_field_zig_slice(.a), @src(), "split field zig slice a", .{});
    try Test.expect_slices_equal_t_src(u16, &.{ 2, 5, 8 }, list.get_field_zig_slice_const(.b), @src(), "split field zig slice const b", .{});
    try Test.expect_equal_src(list.get_field_many_item_ptr(.c, 1)[0], 6, @src(), "split field many item ptr", .{});
    try Test.expect_equal_src(list.get_field_many_item_ptr_const(.c, 2)[0], 9, @src(), "split field many item ptr const", .{});

    list.memset_field_len(.c, 0xAB);
    try Test.expect_slices_equal_t_src(u8, &.{ 0xAB, 0xAB, 0xAB }, list.get_field_zig_slice_const(.c), @src(), "split memset_field_len", .{});
    list.set_len_to_cap();
    list.memset_field_cap(.b, 0x1234);
    try Test.expect_slices_equal_t_src(u16, &.{ 0x1234, 0x1234, 0x1234, 0x1234, 0x1234, 0x1234 }, list.get_field_zig_slice_const(.b), @src(), "split memset_field_cap", .{});

    const alloc = std.testing.allocator;
    const LA = ListAllocatedAdvanced(Item, .SPLIT_FIELDS, .SERIAL_INDEXES);
    var alist = LA.allocate_new(2, alloc);
    defer alist.free(alloc);
    alist.append_one(.{ .a = 10, .b = 11, .c = 12 }, alloc);
    alist.append_one(.{ .a = 20, .b = 21, .c = 22 }, alloc);
    alist.append_one(.{ .a = 30, .b = 31, .c = 32 }, alloc);
    try expectListEqual(LA, alist, &.{ Item{ .a = 10, .b = 11, .c = 12 }, Item{ .a = 20, .b = 21, .c = 22 }, Item{ .a = 30, .b = 31, .c = 32 } }, @src(), "split fields allocated realloc", .{});
    try Test.expect_slices_equal_t_src(u32, &.{ 10, 20, 30 }, alist.get_field_zig_slice_const(.a), @src(), "split fields allocated field slice", .{});
}

test "ListSlice -> filtered deletes" {
    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const F = struct {
        fn isEven(list: L, idx: u32, _: void, _: void) bool {
            return list.get(idx) % 2 == 0;
        }
        fn isOdd(list: L, idx: u32, _: void, _: void) bool {
            return list.get(idx) % 2 == 1;
        }
    };

    var arr = [_]u32{ 0, 1, 2, 3, 4, 5, 6, 7 };
    var list = L.from_slice_keep_data(arr[0..]);
    try Test.expect_equal_src(list.delete_filtered({}, {}, .RUNTIME_FN_PTR, F.isEven, {}), 4, @src(), "delete_filtered count", .{});
    try expectListEqual(L, list, &.{ 1, 3, 5, 7 }, @src(), "delete_filtered list", .{});

    var dest_buf: [8]u32 = undefined;
    var dest = L.from_slice_set_empty(dest_buf[0..]);
    arr = [_]u32{ 0, 1, 2, 3, 4, 5, 6, 7 };
    list = L.from_slice_keep_data(arr[0..]);
    try Test.expect_equal_src(list.remove_filtered_assume_dest_cap(&dest, {}, {}, .RUNTIME_FN_PTR, F.isEven, {}), 4, @src(), "remove_filtered_assume_dest_cap count", .{});
    try expectListEqual(L, list, &.{ 1, 3, 5, 7 }, @src(), "remove_filtered_assume_dest_cap list", .{});
    try expectListEqual(L, dest, &.{ 0, 2, 4, 6 }, @src(), "remove_filtered_assume_dest_cap dest", .{});

    const LD = ListAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const alloc_dest = std.testing.allocator;
    var allocated_dest = LD.allocate_new(8, alloc_dest);
    defer allocated_dest.free(alloc_dest);
    arr = [_]u32{ 0, 1, 2, 3, 4, 5, 6, 7 };
    list = L.from_slice_keep_data(arr[0..]);
    try Test.expect_equal_src(list.remove_filtered(&allocated_dest, .PASSED_ALLOCATOR_INTERFACE, alloc_dest, .GROW_EXACT_NEEDED, {}, {}, .RUNTIME_FN_PTR, F.isEven, {}), 4, @src(), "remove_filtered count", .{});
    try expectListEqual(L, list, &.{ 1, 3, 5, 7 }, @src(), "remove_filtered list", .{});
    try expectListEqual(LD, allocated_dest, &.{ 0, 2, 4, 6 }, @src(), "remove_filtered dest", .{});

    arr = [_]u32{ 0, 1, 2, 3, 4, 5, 6, 7 };
    list = L.from_slice_keep_data(arr[0..]);
    try Test.expect_equal_src(list.swap_delete_filtered({}, {}, .RUNTIME_FN_PTR, F.isEven, {}), 4, @src(), "swap_delete_filtered count", .{});
    try Test.expect_equal_src(list.get_len(), 4, @src(), "swap_delete_filtered len", .{});
    for (0..4) |i| {
        try Test.expect_equal_src(list.get(@intCast(i)) % 2, 1, @src(), "swap_delete_filtered kept odd", .{});
    }

    dest.clear();
    arr = [_]u32{ 0, 1, 2, 3, 4, 5, 6, 7 };
    list = L.from_slice_keep_data(arr[0..]);
    try Test.expect_equal_src(list.swap_remove_filtered_assume_dest_cap(&dest, {}, {}, .RUNTIME_FN_PTR, F.isEven, {}), 4, @src(), "swap_remove_filtered_assume_dest_cap count", .{});
    try Test.expect_equal_src(dest.get_len(), 4, @src(), "swap_remove_filtered_assume_dest_cap dest len", .{});
    for (0..4) |i| {
        try Test.expect_equal_src(dest.get(@intCast(i)) % 2, 0, @src(), "swap_remove_filtered_assume_dest_cap dest even", .{});
    }
}

test "ListSlice -> for_each" {
    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const Ctx = struct {
        order: [8]u32 = undefined,
        len: usize = 0,
    };
    const F = struct {
        fn record(list: L, idx: u32, ctx: *Ctx, _: void) void {
            ctx.order[ctx.len] = list.get(idx);
            ctx.len += 1;
        }
        fn addToSum(list: L, idx: u32, ctx: *u32, _: void) void {
            ctx.* += list.get(idx);
        }
        fn isOddCtx(list: L, idx: u32, _: *Ctx, _: void) bool {
            return list.get(idx) % 2 == 1;
        }
        fn isEvenCtx(list: L, idx: u32, _: *Ctx, _: void) bool {
            return list.get(idx) % 2 == 0;
        }
    };
    var arr = [_]u32{ 0, 1, 2, 3, 4, 5 };
    var list = L.from_slice_keep_data(arr[0..]);
    var ctx = Ctx{};

    var sum: u32 = 0;
    try Test.expect_equal_src(list.for_each_with_context(16, &sum, F.addToSum), 6, @src(), "for_each count", .{});
    try Test.expect_equal_src(sum, 15, @src(), "for_each sum", .{});

    ctx.len = 0;
    try Test.expect_equal_src(list.for_each_with_context(2, &ctx, F.record), 2, @src(), "for_each max_count", .{});
    try Test.expect_slices_equal_t_src(u32, &.{ 0, 1 }, ctx.order[0..ctx.len], @src(), "for_each max_count order", .{});

    ctx.len = 0;
    try Test.expect_equal_src(list.for_each_in_range_with_context(1, 4, 10, &ctx, F.record), 3, @src(), "for_each_in_range count", .{});
    try Test.expect_slices_equal_t_src(u32, &.{ 1, 2, 3 }, ctx.order[0..ctx.len], @src(), "for_each_in_range order", .{});

    ctx.len = 0;
    try Test.expect_equal_src(list.for_each_reverse_with_context(3, &ctx, F.record), 3, @src(), "for_each_reverse count", .{});
    try Test.expect_slices_equal_t_src(u32, &.{ 5, 4, 3 }, ctx.order[0..ctx.len], @src(), "for_each_reverse order", .{});

    ctx.len = 0;
    try Test.expect_equal_src(list.for_each_in_range_reverse_with_context(3, 0, 10, &ctx, F.record), 3, @src(), "for_each_in_range_reverse count", .{});
    try Test.expect_slices_equal_t_src(u32, &.{ 3, 2, 1 }, ctx.order[0..ctx.len], @src(), "for_each_in_range_reverse order", .{});

    ctx.len = 0;
    try Test.expect_equal_src(list.for_each_filtered_with_context(10, &ctx, F.record, F.isOddCtx), 3, @src(), "for_each_filtered count", .{});
    try Test.expect_slices_equal_t_src(u32, &.{ 1, 3, 5 }, ctx.order[0..ctx.len], @src(), "for_each_filtered order", .{});

    ctx.len = 0;
    try Test.expect_equal_src(list.for_each_filtered_reverse_with_context(10, &ctx, F.record, F.isOddCtx), 3, @src(), "for_each_filtered_reverse count", .{});
    try Test.expect_slices_equal_t_src(u32, &.{ 5, 3, 1 }, ctx.order[0..ctx.len], @src(), "for_each_filtered_reverse order", .{});

    ctx.len = 0;
    try Test.expect_equal_src(list.for_each_in_range_filtered_with_context(0, 6, 10, &ctx, F.record, F.isEvenCtx), 3, @src(), "for_each_in_range_filtered count", .{});
    try Test.expect_slices_equal_t_src(u32, &.{ 0, 2, 4 }, ctx.order[0..ctx.len], @src(), "for_each_in_range_filtered order", .{});

    ctx.len = 0;
    try Test.expect_equal_src(list.for_each_in_range_filtered_reverse_with_context(5, 1, 10, &ctx, F.record, F.isEvenCtx), 2, @src(), "for_each_in_range_filtered_reverse count", .{});
    try Test.expect_slices_equal_t_src(u32, &.{ 4, 2 }, ctx.order[0..ctx.len], @src(), "for_each_in_range_filtered_reverse order", .{});
}

test "ListSlice -> ring buffer index layout" {
    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .RING_BUFFER);
    var buf: [8]u32 = @splat(0xAA);
    var list = L.from_slice_set_empty(buf[0..]);
    list.root_offset = 5;

    for (0..5) |i| {
        list.append_one_assume_cap(@intCast(i + 1));
    }
    try Test.expect_equal_src(list.get_cap(), 8, @src(), "ring cap", .{});
    try Test.expect_equal_src(list.root_offset, 5, @src(), "ring root offset", .{});
    try expectListEqual(L, list, &.{ 1, 2, 3, 4, 5 }, @src(), "ring append order", .{});

    // The values should physically live at [5,6,7,0,1].
    try Test.expect_equal_src(buf[5], 1, @src(), "ring physical 5", .{});
    try Test.expect_equal_src(buf[6], 2, @src(), "ring physical 6", .{});
    try Test.expect_equal_src(buf[7], 3, @src(), "ring physical 7", .{});
    try Test.expect_equal_src(buf[0], 4, @src(), "ring physical 0", .{});
    try Test.expect_equal_src(buf[1], 5, @src(), "ring physical 1", .{});

    const entire = list.zig_split_slices_in_order_entire();
    try Test.expect_slices_equal_t_src(u32, &.{ 1, 2, 3 }, entire[0], @src(), "ring split entire first", .{});
    try Test.expect_slices_equal_t_src(u32, &.{ 4, 5 }, entire[1], @src(), "ring split entire second", .{});

    const middle = list.zig_split_slices_in_order(2, 5);
    try Test.expect_slices_equal_t_src(u32, &.{3}, middle[0], @src(), "ring split middle first", .{});
    try Test.expect_slices_equal_t_src(u32, &.{ 4, 5 }, middle[1], @src(), "ring split middle second", .{});

    // Prepending shifts the root offset instead of moving any elements.
    list.prepend_one_assume_cap(0);
    try Test.expect_equal_src(list.root_offset, 4, @src(), "ring prepend root offset", .{});
    try Test.expect_equal_src(buf[5], 1, @src(), "ring prepend preserved old first", .{});
    try expectListEqual(L, list, &.{ 0, 1, 2, 3, 4, 5 }, @src(), "ring after prepend", .{});

    const many = [_]u32{ 10, 11 };
    const many_src = SliceImmutableAdvanced(u32, .WHOLE_STRUCTS, .RING_BUFFER).from_slice_const_keep_data(many[0..]);
    list.insert_many_assume_cap(0, many_src);
    try Test.expect_equal_src(list.root_offset, 2, @src(), "ring insert many at 0 root offset", .{});
    try expectListEqual(L, list, &.{ 10, 11, 0, 1, 2, 3, 4, 5 }, @src(), "ring after insert at 0", .{});

    // Deleting from the front shifts the root offset forward.
    list.delete_one(0);
    try Test.expect_equal_src(list.root_offset, 3, @src(), "ring delete one root offset", .{});
    try expectListEqual(L, list, &.{ 11, 0, 1, 2, 3, 4, 5 }, @src(), "ring after delete one", .{});

    list.delete_range(0, 2);
    try Test.expect_equal_src(list.root_offset, 5, @src(), "ring delete range root offset", .{});
    try expectListEqual(L, list, &.{ 1, 2, 3, 4, 5 }, @src(), "ring after delete range", .{});

    {
        // Growing an allocated wrapped ring must preserve logical order.
        const LA = ListAllocatedAdvanced(u32, .WHOLE_STRUCTS, .RING_BUFFER);
        var grown = LA.allocate_new(4, std.testing.allocator);
        defer grown.free_if_non_zero(std.testing.allocator);
        grown.root_offset = 3;
        for (0..3) |i| grown.append_one(@intCast(i + 1), std.testing.allocator);
        try expectListEqual(LA, grown, &.{ 1, 2, 3 }, @src(), "ring before grow", .{});
        grown.append_one(4, std.testing.allocator);
        grown.append_one(5, std.testing.allocator);
        try Test.expect_equal_src(grown.root_offset, 0, @src(), "ring grow root offset", .{});
        try expectListEqual(LA, grown, &.{ 1, 2, 3, 4, 5 }, @src(), "ring after grow", .{});
    }

    {
        const Item = struct { a: u32, b: u16 };
        const LS = ListNotAllocatedAdvanced(Item, .SPLIT_FIELDS, .SERIAL_INDEXES);
        var sbuf: [12]Item = undefined;
        var split = LS.from_slice_set_empty(sbuf[0..]);
        for (0..5) |i| split.append_one_assume_cap(.{ .a = @intCast(i + 1), .b = @intCast(i + 21) });
        split.set_root_cap(8);
        for (0..5) |i| {
            const v = split.get(@intCast(i));
            try Test.expect_equal_src(v.a, @as(u32, @intCast(i + 1)), @src(), "split serial shrink a {d}", .{i});
            try Test.expect_equal_src(v.b, @as(u16, @intCast(i + 21)), @src(), "split serial shrink b {d}", .{i});
        }
        split.incr_root_cap(4);
        for (0..5) |i| {
            const v = split.get(@intCast(i));
            try Test.expect_equal_src(v.a, @as(u32, @intCast(i + 1)), @src(), "split serial grow a {d}", .{i});
            try Test.expect_equal_src(v.b, @as(u16, @intCast(i + 21)), @src(), "split serial grow b {d}", .{i});
        }
    }

    {
        const Item = struct { a: u32, b: u16 };
        const LS = ListNotAllocatedAdvanced(Item, .SPLIT_FIELDS, .RING_BUFFER);
        var sbuf: [6]Item = undefined;
        var split = LS.from_slice_set_empty(sbuf[0..]);
        split.root_offset = 4;
        split.append_one_assume_cap(.{ .a = 1, .b = 2 });
        split.append_one_assume_cap(.{ .a = 3, .b = 4 });
        split.append_one_assume_cap(.{ .a = 5, .b = 6 });
        try Test.expect_equal_src(split.get(0).a, 1, @src(), "ring split fields a0", .{});
        try Test.expect_equal_src(split.get(2).b, 6, @src(), "ring split fields b2", .{});
        try Test.expect_equal_src(split.get_field(.a, 1), 3, @src(), "ring split get_field", .{});
        split.set_field(.b, 2, 60);
        try Test.expect_equal_src(split.get(2).b, 60, @src(), "ring split set_field", .{});
        split.prepend_one_assume_cap(.{ .a = 7, .b = 8 });
        try Test.expect_equal_src(split.root_offset, 3, @src(), "ring split prepend offset", .{});
        try Test.expect_equal_src(split.get(0).a, 7, @src(), "ring split prepend value", .{});
    }
}

test "ListSlice -> packed bits field layout" {
    @setEvalBranchQuota(100_000);
    const alloc = std.testing.allocator;

    {
        // Power-of-two element sizes >= 8 fall back to whole structs.
        const L = ListAllocatedAdvanced(u8, .PACKED_BITS, .SERIAL_INDEXES);
        try Test.expect_equal_src(L.LIST_DEF.FIELD_LAYOUT, .WHOLE_STRUCTS, @src(), "packed bits power-of-two fallback", .{});

        const LF16 = ListAllocatedAdvanced(f16, .PACKED_BITS, .SERIAL_INDEXES);
        try Test.expect_equal_src(LF16.LIST_DEF.FIELD_LAYOUT, .WHOLE_STRUCTS, @src(), "packed bits f16 fallback", .{});
        const LF32 = ListAllocatedAdvanced(f32, .PACKED_BITS, .SERIAL_INDEXES);
        try Test.expect_equal_src(LF32.LIST_DEF.FIELD_LAYOUT, .WHOLE_STRUCTS, @src(), "packed bits f32 fallback", .{});
        const LF64 = ListAllocatedAdvanced(f64, .PACKED_BITS, .SERIAL_INDEXES);
        try Test.expect_equal_src(LF64.LIST_DEF.FIELD_LAYOUT, .WHOLE_STRUCTS, @src(), "packed bits f64 fallback", .{});
    }

    {
        const L = ListAllocatedAdvanced(bool, .PACKED_BITS, .SERIAL_INDEXES);
        try Test.expect_equal_src(L.LIST_DEF.FIELD_LAYOUT, .PACKED_BITS, @src(), "packed bool stays packed", .{});
        var list = L.allocate_new(3, alloc);
        defer list.free_if_non_zero(alloc);
        const vals = [_]bool{ true, false, true, true, false, false, true, false, true };
        for (vals) |v| list.append_one(v, alloc);
        for (vals, 0..) |v, i| {
            try Test.expect_equal_src(list.get(@intCast(i)), v, @src(), "packed bool get {d}", .{i});
        }
        list.set(1, true);
        try Test.expect_true_src(list.get(1), @src(), "packed bool set", .{});
    }

    {
        // A not-allocated packed list can be built directly over backing blocks.
        const L = ListNotAllocatedAdvanced(u3, .PACKED_BITS, .SERIAL_INDEXES);
        var blocks: [2]usize = @splat(0);
        var list = L.from_packed_slice_set_empty(blocks[0..]);
        try Test.expect_equal_src(list.get_cap(), 42, @src(), "packed backing-slice cap", .{});
        list.set_len_unchecked(10);
        for (0..10) |i| list.set(@intCast(i), @intCast(i % 7));
        for (0..10) |i| {
            try Test.expect_equal_src(list.get(@intCast(i)), @as(u3, @intCast(i % 7)), @src(), "packed backing-slice get {d}", .{i});
        }
    }

    {
        const L = ListAllocatedAdvanced(u3, .PACKED_BITS, .SERIAL_INDEXES);
        var list = L.allocate_new(2, alloc);
        defer list.free_if_non_zero(alloc);

        const vals = [_]u3{ 1, 2, 7, 0, 5, 3, 4, 6, 1, 2 };
        for (vals) |v| list.append_one(v, alloc);
        try Test.expect_equal_src(list.get_len(), vals.len, @src(), "packed len", .{});
        try Test.expect_true_src(list.get_cap() >= vals.len, @src(), "packed cap grew", .{});
        for (vals, 0..) |v, i| {
            try Test.expect_equal_src(list.get(@intCast(i)), v, @src(), "packed get {d}", .{i});
        }
        list.reverse();
        for (vals, 0..) |_, i| {
            try Test.expect_equal_src(list.get(@intCast(i)), vals[vals.len - 1 - i], @src(), "packed reversed get {d}", .{i});
        }
        list.rotate_left(3);
        const expected = [_]u3{ 4, 3, 5, 0, 7, 2, 1, 2, 1, 6 };
        for (expected, 0..) |v, i| {
            try Test.expect_equal_src(list.get(@intCast(i)), v, @src(), "packed rotated get {d}", .{i});
        }
    }

    {
        const Item = packed struct {
            a: u3,
            b: u2,
            c: u1,
        };
        const L = ListAllocatedAdvanced(Item, .PACKED_BITS, .SERIAL_INDEXES);
        var list = L.allocate_new(4, alloc);
        defer list.free_if_non_zero(alloc);

        list.append_one(.{ .a = 5, .b = 2, .c = 1 }, alloc);
        list.append_one(.{ .a = 1, .b = 3, .c = 0 }, alloc);
        try Test.expect_equal_src(list.get(0).a, 5, @src(), "packed struct a", .{});
        try Test.expect_equal_src(list.get(0).b, 2, @src(), "packed struct b", .{});
        try Test.expect_equal_src(list.get(0).c, 1, @src(), "packed struct c", .{});
        try Test.expect_equal_src(list.get_field(.a, 0), 5, @src(), "packed get_field a", .{});
        try Test.expect_equal_src(list.get_field(.b, 1), 3, @src(), "packed get_field b", .{});
        list.set_field(.a, 0, 3);
        list.set_field(.c, 1, 1);
        try Test.expect_equal_src(list.get(0).a, 3, @src(), "packed set_field a", .{});
        try Test.expect_equal_src(list.get(1).c, 1, @src(), "packed set_field c", .{});
        try Test.expect_equal_src(list.get(0).b, 2, @src(), "packed set_field preserved b", .{});
    }

    {
        const E = enum(u3) { a, b, c, d, e, f, g };
        const L = ListAllocatedAdvanced(E, .PACKED_BITS, .SERIAL_INDEXES);
        var list = L.allocate_new(4, alloc);
        defer list.free_if_non_zero(alloc);
        list.append_one(.e, alloc);
        list.append_one(.b, alloc);
        list.append_one(.g, alloc);
        try Test.expect_equal_src(list.get(0), .e, @src(), "packed enum 0", .{});
        try Test.expect_equal_src(list.get(1), .b, @src(), "packed enum 1", .{});
        try Test.expect_equal_src(list.get(2), .g, @src(), "packed enum 2", .{});
    }

    {
        const U = packed union {
            small: u5,
            large: u5,
        };
        const L = ListAllocatedAdvanced(U, .PACKED_BITS, .SERIAL_INDEXES);
        var list = L.allocate_new(4, alloc);
        defer list.free_if_non_zero(alloc);
        list.append_one(.{ .small = 5 }, alloc);
        list.append_one(.{ .large = 21 }, alloc);
        try Test.expect_equal_src(list.get(0).small, 5, @src(), "packed union small", .{});
        try Test.expect_equal_src(list.get(1).large, 21, @src(), "packed union large", .{});
        list.set_field(.large, 0, 17);
        try Test.expect_equal_src(list.get_field(.large, 0), 17, @src(), "packed union set_field", .{});
    }

    {
        // Non-power-of-two widths need to combine bits across backing blocks.
        const L = ListAllocatedAdvanced(u5, .PACKED_BITS, .SERIAL_INDEXES);
        var list = L.allocate_new(4, alloc);
        defer list.free_if_non_zero(alloc);
        var i: u5 = 0;
        while (i < 31) : (i += 1) {
            list.append_one(i, alloc);
        }
        list.append_one(31, alloc);
        i = 0;
        while (i < 31) : (i += 1) {
            try Test.expect_equal_src(list.get(i), i, @src(), "packed u5 straddle get {d}", .{i});
        }
        try Test.expect_equal_src(list.get(31), 31, @src(), "packed u5 straddle get 31", .{});
    }

    {
        const L = ListAllocatedAdvanced(u3, .PACKED_BITS, .RING_BUFFER);
        var list = L.allocate_new(8, alloc);
        defer list.free_if_non_zero(alloc);
        list.root_offset = 6;
        for (0..5) |i| list.append_one(@intCast(i + 1), alloc);
        try expectListEqual(L, list, &.{ 1, 2, 3, 4, 5 }, @src(), "packed ring append order", .{});
        list.prepend_one_assume_cap(0);
        try Test.expect_equal_src(list.root_offset, 5, @src(), "packed ring prepend root offset", .{});
        try expectListEqual(L, list, &.{ 0, 1, 2, 3, 4, 5 }, @src(), "packed ring after prepend", .{});
        list.delete_one(0);
        try Test.expect_equal_src(list.root_offset, 6, @src(), "packed ring delete root offset", .{});
        try expectListEqual(L, list, &.{ 1, 2, 3, 4, 5 }, @src(), "packed ring after delete", .{});
    }
}

test "ListSlice -> flat tree and pointer helpers" {
    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);

    var tree_buf = [_]u32{ 0, 1, 2, 3, 4, 5, 6 };
    var tree = L.from_slice_keep_data(tree_buf[0..]);
    try Test.expect_equal_src(tree.root_tree__parent_idx_unchecked(1, 2), 0, @src(), "root parent unchecked 1", .{});
    try Test.expect_equal_src(tree.root_tree__parent_idx_unchecked(4, 2), 1, @src(), "root parent unchecked 4", .{});
    try Test.expect_equal_src(tree.root_tree__parent_idx_if_exists(0, 2), @as(?u32, null), @src(), "root parent null", .{});
    try Test.expect_equal_src(tree.root_tree__parent_idx_if_exists(6, 2), @as(?u32, 2), @src(), "root parent exists", .{});
    try Test.expect_equal_src(tree.root_tree__nth_child_idx_unchecked(1, 2, 0), 3, @src(), "root nth child unchecked", .{});
    try Test.expect_equal_src(tree.root_tree__nth_child_idx_if_exists(2, 2, 1), @as(?u32, 6), @src(), "root nth child exists", .{});
    try Test.expect_equal_src(tree.root_tree__nth_child_idx_if_exists(2, 2, 0), @as(?u32, 5), @src(), "root nth child exists 2", .{});
    try Test.expect_equal_src(tree.root_tree__first_child_idx_unchecked(0, 2), 1, @src(), "root first child", .{});
    try Test.expect_equal_src(tree.root_tree__last_child_idx_unchecked(0, 2), 2, @src(), "root last child", .{});
    try Test.expect_equal_src(tree.root_tree__first_child_idx_if_exists(1, 2), @as(?u32, 3), @src(), "root first child exists", .{});
    try Test.expect_equal_src(tree.root_tree__last_child_idx_if_exists(1, 2), @as(?u32, 4), @src(), "root last child exists", .{});

    var slice = tree.slice(2, 7); // local indices 0..4 correspond to root indices 2..6
    try Test.expect_equal_src(slice.local_tree__parent_idx_unchecked(1, 2), 0, @src(), "local parent unchecked 1", .{});
    try Test.expect_equal_src(slice.local_tree__parent_idx_unchecked(4, 2), 1, @src(), "local parent unchecked 4", .{});
    try Test.expect_equal_src(slice.local_tree__parent_idx_if_exists(0, 2), @as(?u32, null), @src(), "local parent null", .{});
    try Test.expect_equal_src(slice.local_tree__parent_idx_if_exists(3, 2), @as(?u32, 1), @src(), "local parent exists", .{});
    try Test.expect_equal_src(slice.local_tree__nth_child_idx_unchecked(0, 2, 1), 2, @src(), "local nth child unchecked", .{});
    try Test.expect_equal_src(slice.local_tree__nth_child_idx_if_exists(1, 2, 1), @as(?u32, 4), @src(), "local nth child exists", .{});
    try Test.expect_equal_src(slice.local_tree__nth_child_idx_if_exists(2, 2, 0), @as(?u32, null), @src(), "local nth child null", .{});
    try Test.expect_equal_src(slice.local_tree__first_child_idx_unchecked(1, 2), 3, @src(), "local first child", .{});
    try Test.expect_equal_src(slice.local_tree__last_child_idx_unchecked(1, 2), 4, @src(), "local last child", .{});
    try Test.expect_equal_src(slice.local_tree__first_child_idx_if_exists(1, 2), @as(?u32, 3), @src(), "local first child exists", .{});
    try Test.expect_equal_src(slice.local_tree__last_child_idx_if_exists(2, 2), @as(?u32, null), @src(), "local last child null", .{});

    var buf = [_]u32{ 10, 20, 30, 40 };
    var list = L.from_slice_keep_data(buf[0..]);
    const p = list.get_many_item_ptr(1);
    try Test.expect_equal_src(p[0], 20, @src(), "many ptr", .{});
    try Test.expect_equal_src(p[2], 40, @src(), "many ptr offset", .{});
    try Test.expect_equal_src(L.incr_many_item_pointer(p, 2)[0], 40, @src(), "incr many ptr", .{});
    try Test.expect_equal_src(L.decr_many_item_pointer(p, 1)[0], 10, @src(), "decr many ptr", .{});
    try Test.expect_equal_src(L.move_many_item_pointer(p, 2)[0], 40, @src(), "move many ptr forward", .{});
    try Test.expect_equal_src(L.move_many_item_pointer(p, -1)[0], 10, @src(), "move many ptr back", .{});

    const pc = list.get_many_item_ptr_const(1);
    try Test.expect_equal_src(pc[0], 20, @src(), "many ptr const", .{});
    try Test.expect_equal_src(L.incr_many_item_pointer_const(pc, 2)[0], 40, @src(), "incr many ptr const", .{});
    try Test.expect_equal_src(L.decr_many_item_pointer_const(pc, 1)[0], 10, @src(), "decr many ptr const", .{});
    try Test.expect_equal_src(L.move_many_item_pointer_const(pc, 2)[0], 40, @src(), "move many ptr const forward", .{});
    try Test.expect_equal_src(L.move_many_item_pointer_const(pc, -1)[0], 10, @src(), "move many ptr const back", .{});

    try Test.expect_equal_src(L.cast_many_item_ptr_to_ptr(L.incr_many_item_pointer(p, 1)).*, 30, @src(), "cast many to one", .{});
    try Test.expect_equal_src(L.cast_many_item_ptr_to_ptr_const(pc).*, 20, @src(), "cast many to one const", .{});
    try Test.expect_equal_src(L.cast_ptr_to_many_item_ptr(list.get_ptr(2))[0], 30, @src(), "cast one to many", .{});
    try Test.expect_equal_src(L.cast_ptr_to_many_item_ptr_const(list.get_ptr_const(2))[0], 30, @src(), "cast one const to many", .{});
}

fn runAllocatedDifferential(
    comptime ELEM: type,
    comptime FIELD_LAYOUT: FieldLayout,
    comptime INDEX_LAYOUT: IndexLayout,
    comptime NUM_OPS: usize,
    seed: u64,
) !void {
    const Model = ListAllocatedAdvanced(ELEM, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const Tested = ListAllocatedAdvanced(ELEM, FIELD_LAYOUT, INDEX_LAYOUT);
    const Src = SliceImmutableAdvanced(ELEM, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const IDX = Model.LIST_DEF.IDX;
    const alloc = std.testing.allocator;

    var model = Model.allocate_new(7, alloc);
    defer model.free_if_non_zero(alloc);
    var tested = Tested.allocate_new(7, alloc);
    defer tested.free_if_non_zero(alloc);

    var rand_impl = Root.Rand.create_new_default_prng_seeded_from_num(seed);
    const rand = rand_impl.random();
    const desc = "allocated differential {s}/{s}/{s} failed at op {d}";
    const desc_args = .{ @typeName(ELEM), @tagName(FIELD_LAYOUT), @tagName(INDEX_LAYOUT) };

    var op_i: usize = 0;
    while (op_i < NUM_OPS) : (op_i += 1) {
        const len: usize = @intCast(model.get_len());
        const op = rand.intRangeAtMost(u8, 0, 29);
        switch (op) {
            0 => {
                const v = randomElement(ELEM, rand);
                model.append_one(v, alloc);
                tested.append_one(v, alloc);
            },
            1 => {
                const v = randomElement(ELEM, rand);
                model.prepend_one(v, alloc);
                tested.prepend_one(v, alloc);
            },
            2 => {
                const idx: IDX = @intCast(rand.intRangeAtMost(usize, 0, len));
                const v = randomElement(ELEM, rand);
                model.insert_one(idx, v, alloc);
                tested.insert_one(idx, v, alloc);
            },
            3 => if (len > 0) {
                const idx: IDX = @intCast(rand.intRangeAtMost(usize, 0, len - 1));
                const a = model.remove_one(idx);
                const b = tested.remove_one(idx);
                try Test.expect_equal_src(a, b, @src(), desc, desc_args ++ .{op_i});
            },
            4 => if (len > 0 and comptime INDEX_LAYOUT != .GAP_BUFFER) {
                const idx: IDX = @intCast(rand.intRangeAtMost(usize, 0, len - 1));
                const a = model.swap_remove_one(idx);
                const b = tested.swap_remove_one(idx);
                try Test.expect_equal_src(a, b, @src(), desc, desc_args ++ .{op_i});
            },
            5 => if (len > 0) {
                const idx: IDX = @intCast(rand.intRangeAtMost(usize, 0, len - 1));
                model.delete_one(idx);
                tested.delete_one(idx);
            },
            6 => if (len > 0) {
                const start = rand.intRangeAtMost(usize, 0, len - 1);
                const count = rand.intRangeAtMost(usize, 1, len - start);
                model.delete_count(@intCast(start), @intCast(count));
                tested.delete_count(@intCast(start), @intCast(count));
            },
            7 => if (len > 0 and comptime INDEX_LAYOUT != .GAP_BUFFER) {
                const start = rand.intRangeAtMost(usize, 0, len - 1);
                const count = rand.intRangeAtMost(usize, 1, len - start);
                model.swap_delete_count(@intCast(start), @intCast(count));
                tested.swap_delete_count(@intCast(start), @intCast(count));
            },
            8 => if (len > 0) {
                const idx: IDX = @intCast(rand.intRangeAtMost(usize, 0, len - 1));
                const v = randomElement(ELEM, rand);
                model.set(idx, v);
                tested.set(idx, v);
            },
            9 => if (len > 0) {
                const v = randomElement(ELEM, rand);
                model.set_last(v);
                tested.set_last(v);
            },
            10 => if (len > 0) {
                const n: IDX = @intCast(rand.intRangeAtMost(usize, 0, len - 1));
                const v = randomElement(ELEM, rand);
                model.set_nth_from_end(n, v);
                tested.set_nth_from_end(n, v);
            },
            11 => {
                model.reverse();
                tested.reverse();
            },
            12 => {
                const delta = rand.intRangeAtMost(i64, -20, 20);
                model.rotate(delta);
                tested.rotate(delta);
            },
            13 => if (len > 1) {
                const start = rand.intRangeAtMost(usize, 0, len - 2);
                const end = rand.intRangeAtMost(usize, start + 1, len);
                const count = rand.intRangeAtMost(usize, 0, len * 2);
                model.rotate_range_right(@intCast(start), @intCast(end), @intCast(count));
                tested.rotate_range_right(@intCast(start), @intCast(end), @intCast(count));
            },
            14 => if (len > 1) {
                const start = rand.intRangeAtMost(usize, 0, len - 2);
                const end = rand.intRangeAtMost(usize, start + 1, len);
                const count = rand.intRangeAtMost(usize, 0, len * 2);
                model.rotate_range_left(@intCast(start), @intCast(end), @intCast(count));
                tested.rotate_range_left(@intCast(start), @intCast(end), @intCast(count));
            },
            15 => if (len > 1) {
                const old_idx = rand.intRangeAtMost(usize, 0, len - 1);
                const new_idx = rand.intRangeAtMost(usize, 0, len - 1);
                if (old_idx != new_idx) {
                    model.move_one_displace(@intCast(old_idx), @intCast(new_idx));
                    tested.move_one_displace(@intCast(old_idx), @intCast(new_idx));
                }
            },
            16 => if (len > 1) {
                const old_start = rand.intRangeAtMost(usize, 0, len - 1);
                const block_len = rand.intRangeAtMost(usize, 1, len - old_start);
                const old_end = old_start + block_len;
                const new_start = rand.intRangeAtMost(usize, 0, len - block_len);
                if (new_start != old_start) {
                    model.move_block_displace(@intCast(old_start), @intCast(old_end), @intCast(new_start));
                    tested.move_block_displace(@intCast(old_start), @intCast(old_end), @intCast(new_start));
                }
            },
            17 => if (len > 1) {
                const idx_a = rand.intRangeAtMost(usize, 0, len - 1);
                const idx_b = rand.intRangeAtMost(usize, 0, len - 1);
                model.swap(@intCast(idx_a), @intCast(idx_b));
                tested.swap(@intCast(idx_a), @intCast(idx_b));
            },
            18 => {
                var vals: [8]ELEM = undefined;
                const n = rand.intRangeAtMost(usize, 0, vals.len);
                for (vals[0..n]) |*v| v.* = randomElement(ELEM, rand);
                const src = Src.from_slice_const_keep_data(vals[0..n]);
                model.append_many(src, alloc);
                tested.append_many(src, alloc);
            },
            19 => {
                var vals: [8]ELEM = undefined;
                const n = rand.intRangeAtMost(usize, 0, vals.len);
                for (vals[0..n]) |*v| v.* = randomElement(ELEM, rand);
                const src = Src.from_slice_const_keep_data(vals[0..n]);
                model.prepend_many(src, alloc);
                tested.prepend_many(src, alloc);
            },
            20 => {
                var vals: [8]ELEM = undefined;
                const n = rand.intRangeAtMost(usize, 0, vals.len);
                for (vals[0..n]) |*v| v.* = randomElement(ELEM, rand);
                const src = Src.from_slice_const_keep_data(vals[0..n]);
                const idx: IDX = @intCast(rand.intRangeAtMost(usize, 0, len));
                model.insert_many(idx, src, alloc);
                tested.insert_many(idx, src, alloc);
            },
            21 => if (len > 0) {
                const start = rand.intRangeAtMost(usize, 0, len);
                const end = rand.intRangeAtMost(usize, start, len);
                const v = randomElement(ELEM, rand);
                model.memset_range(v, @intCast(start), @intCast(end));
                tested.memset_range(v, @intCast(start), @intCast(end));
            },
            22 => {
                const new_cap = rand.intRangeAtMost(usize, 0, 64);
                model.resize_capacity_exact(@intCast(new_cap), alloc);
                tested.resize_capacity_exact(@intCast(new_cap), alloc);
            },
            23 => {
                const new_max_cap = rand.intRangeAtMost(usize, 0, 64);
                model.shrink_capacity_to_at_most(@intCast(new_max_cap), alloc);
                tested.shrink_capacity_to_at_most(@intCast(new_max_cap), alloc);
            },
            24 => {
                const n_more = rand.intRangeAtMost(usize, 0, 16);
                model.grow_capacity_if_needed_for_n_more_elems(@intCast(n_more), .GROW_BY_25_PERCENT, alloc);
                tested.grow_capacity_if_needed_for_n_more_elems(@intCast(n_more), .GROW_BY_25_PERCENT, alloc);
            },
            25 => if (len > 0) {
                const old_idx: IDX = @intCast(rand.intRangeAtMost(usize, 0, len - 1));
                const new_idx: IDX = @intCast(rand.intRangeAtMost(usize, 0, len - 1));
                model.move_one_overwrite(old_idx, new_idx);
                tested.move_one_overwrite(old_idx, new_idx);
            },
            26 => {
                model.clear();
                tested.clear();
            },
            27 => if (comptime isSortable(ELEM)) {
                model.insertion_sort_implicit();
                tested.insertion_sort_implicit();
            },
            28 => if (comptime isSortable(ELEM)) {
                model.quicksort_implicit();
                tested.quicksort_implicit();
            },
            29 => if (comptime isSortable(ELEM)) {
                model.heapsort_implicit();
                tested.heapsort_implicit();
            },
            else => unreachable,
        }

        try expectListsEqual(Model, Tested, model, tested, @src(), desc, desc_args ++ .{op_i});
    }
}

test "ListSlice -> allocated differential (ring buffer and packed bits)" {
    @setEvalBranchQuota(1_000_000);
    const Pair = packed struct { a: u3, b: u2, c: u1 };
    const SplitItem = struct { a: u32, b: u16, c: u8 };
    try runAllocatedDifferential(u32, .WHOLE_STRUCTS, .RING_BUFFER, 350, 0x9e3779b97f4a7c15);
    try runAllocatedDifferential(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES, 150, 0x1234567890abcdef);
    try runAllocatedDifferential(SplitItem, .SPLIT_FIELDS, .RING_BUFFER, 300, 0xdeadbeefcafebabe);
    try runAllocatedDifferential(u5, .PACKED_BITS, .SERIAL_INDEXES, 400, 0x0badf00d12345678);
    try runAllocatedDifferential(u5, .PACKED_BITS, .RING_BUFFER, 400, 0xfeedfacecafebeef);
    try runAllocatedDifferential(u6, .PACKED_BITS, .SERIAL_INDEXES, 300, 0x6666777788889999);
    try runAllocatedDifferential(u7, .PACKED_BITS, .RING_BUFFER, 300, 0xaaaabbbbccccdddd);
    try runAllocatedDifferential(u3, .PACKED_BITS, .RING_BUFFER, 350, 0x1111222233334444);
    try runAllocatedDifferential(bool, .PACKED_BITS, .SERIAL_INDEXES, 300, 0x5555666677778888);
    try runAllocatedDifferential(bool, .PACKED_BITS, .RING_BUFFER, 300, 0x9999aaaabbbbcccc);
    try runAllocatedDifferential(Pair, .PACKED_BITS, .SERIAL_INDEXES, 350, 0xdddd0000eeee1111);
    try runAllocatedDifferential(Pair, .PACKED_BITS, .RING_BUFFER, 350, 0x2222ffff3333aaaa);
    try runAllocatedDifferential(u32, .WHOLE_STRUCTS, .GAP_BUFFER, 500, 0xeeee333344445555);
    try runAllocatedDifferential(SplitItem, .SPLIT_FIELDS, .GAP_BUFFER, 450, 0xffff111122223333);
    try runAllocatedDifferential(u5, .PACKED_BITS, .GAP_BUFFER, 500, 0xabcdabcdabcdabcd);
    try runAllocatedDifferential(u3, .PACKED_BITS, .GAP_BUFFER, 450, 0xbcdebcdebcdebcde);
    try runAllocatedDifferential(bool, .PACKED_BITS, .GAP_BUFFER, 400, 0xcdefcdefcdefcdef);
    try runAllocatedDifferential(Pair, .PACKED_BITS, .GAP_BUFFER, 450, 0xdefadefadefadefa);
}

test "ListSlice -> packed bits memset edge cases" {
    @setEvalBranchQuota(1_000_000);
    const alloc = std.testing.allocator;

    {
        const L = ListAllocatedAdvanced(bool, .PACKED_BITS, .SERIAL_INDEXES);
        var list = L.allocate_new(200, alloc);
        defer list.free_if_non_zero(alloc);
        list.set_len_to_cap();

        list.memset_cap(false);
        for (0..200) |i| {
            try Test.expect_false_src(list.get(@intCast(i)), @src(), "bool memset_cap false", .{});
        }

        list.memset_range(true, 0, 137);
        for (0..137) |i| {
            try Test.expect_true_src(list.get(@intCast(i)), @src(), "bool memset_range true {d}", .{i});
        }
        for (137..200) |i| {
            try Test.expect_false_src(list.get(@intCast(i)), @src(), "bool memset_range untouched {d}", .{i});
        }

        list.memset_range(false, 61, 70);
        for (61..70) |i| {
            try Test.expect_false_src(list.get(@intCast(i)), @src(), "bool memset_range false {d}", .{i});
        }
        try Test.expect_true_src(list.get(60), @src(), "bool memset_range boundary before", .{});
        try Test.expect_true_src(list.get(70), @src(), "bool memset_range boundary after", .{});
    }

    {
        const L = ListAllocatedAdvanced(u2, .PACKED_BITS, .SERIAL_INDEXES);
        var list = L.allocate_new(150, alloc);
        defer list.free_if_non_zero(alloc);
        list.set_len_to_cap();

        list.memset_cap(0);
        list.memset_range(1, 5, 121);
        for (0..150) |i| {
            const expected: u2 = if (i >= 5 and i < 121) 1 else 0;
            try Test.expect_equal_src(list.get(@intCast(i)), expected, @src(), "u2 bulk memset {d}", .{i});
        }

        list.memset_range(3, 3, 140);
        for (0..150) |i| {
            const expected: u2 = if (i >= 3 and i < 140) 3 else if (i >= 5 and i < 121) 1 else 0;
            try Test.expect_equal_src(list.get(@intCast(i)), expected, @src(), "u2 bulk memset offset {d}", .{i});
        }
    }

    {
        const L = ListAllocatedAdvanced(u4, .PACKED_BITS, .SERIAL_INDEXES);
        var list = L.allocate_new(130, alloc);
        defer list.free_if_non_zero(alloc);
        list.set_len_to_cap();

        list.memset_cap(0);
        list.memset_range(0xF, 17, 111);
        for (0..130) |i| {
            const expected: u4 = if (i >= 17 and i < 111) 0xF else 0;
            try Test.expect_equal_src(list.get(@intCast(i)), expected, @src(), "u4 bulk memset {d}", .{i});
        }

        // Non-divisor widths take the element-wise path.
        const L5 = ListAllocatedAdvanced(u5, .PACKED_BITS, .SERIAL_INDEXES);
        var list5 = L5.allocate_new(150, alloc);
        defer list5.free_if_non_zero(alloc);
        list5.set_len_to_cap();
        list5.memset_cap(0);
        list5.memset_range(17, 3, 120);
        for (0..150) |i| {
            const expected: u5 = if (i >= 3 and i < 120) 17 else 0;
            try Test.expect_equal_src(list5.get(@intCast(i)), expected, @src(), "u5 element-wise memset {d}", .{i});
        }
    }

    {
        // For .PACKED_BITS, `memset_field_*` only accepts the whole element
        // (the synthetic `$SELF` field).
        const L = ListAllocatedAdvanced(u5, .PACKED_BITS, .RING_BUFFER);
        var list = L.allocate_new(40, alloc);
        defer list.free_if_non_zero(alloc);
        list.root_offset = 34;
        list.set_len_to_cap();
        for (0..40) |i| list.set(@intCast(i), @intCast(i % 32));

        list.memset_field_range(.@"$SELF", 7, 3, 17);
        for (0..40) |i| {
            const expected: u5 = if (i >= 3 and i < 17) 7 else @intCast(i % 32);
            try Test.expect_equal_src(list.get(@intCast(i)), expected, @src(), "packed ring memset_field_range whole element {d}", .{i});
        }

        list.memset_field_len(.@"$SELF", 9);
        for (0..40) |i| {
            try Test.expect_equal_src(list.get(@intCast(i)), @as(u5, 9), @src(), "packed ring memset_field_len whole element {d}", .{i});
        }

        list.memset_field_cap(.@"$SELF", 1);
        for (0..40) |i| {
            try Test.expect_equal_src(list.get(@intCast(i)), @as(u5, 1), @src(), "packed ring memset_field_cap whole element {d}", .{i});
        }
    }

    {
        // A packed union field value can be coerced into the full union value
        // before doing a whole-element memset.
        const U = packed union { x: u5, y: u5 };
        const L = ListAllocatedAdvanced(U, .PACKED_BITS, .RING_BUFFER);
        var list = L.allocate_new(48, alloc);
        defer list.free_if_non_zero(alloc);
        list.root_offset = 44;
        list.set_len_to_cap();
        for (0..48) |i| list.set(@intCast(i), .{ .x = @intCast(i % 32) });

        list.memset_field_range(.y, 9, 1, 25);
        for (0..48) |i| {
            if (i >= 1 and i < 25) {
                try Test.expect_equal_src(list.get_field(.y, @intCast(i)), @as(u5, 9), @src(), "packed union memset_field_range {d}", .{i});
            } else {
                try Test.expect_equal_src(list.get_field(.x, @intCast(i)), @as(u5, @intCast(i % 32)), @src(), "packed union memset_field_range untouched {d}", .{i});
            }
        }
    }

    {
        // A packed struct with exactly one field can be memset via that field,
        // because the field value fully defines the struct value.
        const One = packed struct { v: u5 };
        const L = ListAllocatedAdvanced(One, .PACKED_BITS, .RING_BUFFER);
        var list = L.allocate_new(40, alloc);
        defer list.free_if_non_zero(alloc);
        const cap: usize = @intCast(list.get_cap());
        list.root_offset = @intCast(34 % cap);
        list.set_len_to_cap();
        for (0..cap) |i| list.set(@intCast(i), .{ .v = @intCast(i % 32) });

        list.memset_field_range(.v, 7, 3, 17);
        for (0..cap) |i| {
            const expected: u5 = if (i >= 3 and i < 17) 7 else @intCast(i % 32);
            try Test.expect_equal_src(list.get(@intCast(i)).v, expected, @src(), "single-field packed struct memset_field_range {d}", .{i});
        }

        list.memset_field_len(.v, 9);
        for (0..cap) |i| {
            try Test.expect_equal_src(list.get(@intCast(i)).v, @as(u5, 9), @src(), "single-field packed struct memset_field_len {d}", .{i});
        }

        list.memset_field_cap(.v, 1);
        for (0..cap) |i| {
            try Test.expect_equal_src(list.get(@intCast(i)).v, @as(u5, 1), @src(), "single-field packed struct memset_field_cap {d}", .{i});
        }
    }

    {
        // Ring-buffer packing: logical ranges can wrap around the backing storage.
        // Packed capacities are whole backing blocks, so the bulk block path is valid.
        const L = ListAllocatedAdvanced(u2, .PACKED_BITS, .RING_BUFFER);
        const epb = L.IMPL.BACKING_BITS / L.IMPL.BITS;
        var list = L.allocate_new(80, alloc);
        defer list.free_if_non_zero(alloc);
        const cap: usize = @intCast(list.get_cap());
        try Test.expect_true_src(cap >= 80, @src(), "packed ring capacity covers request", .{});
        try Test.expect_equal_src(cap % epb, 0, @src(), "packed ring capacity is whole blocks", .{});
        list.root_offset = @intCast(50 % cap);
        list.set_len_to_cap();
        for (0..cap) |i| list.set(@intCast(i), @intCast(i % 4));

        list.memset_range(3, 3, 14);
        for (0..cap) |i| {
            const expected: u2 = if (i >= 3 and i < 14) 3 else @intCast(i % 4);
            try Test.expect_equal_src(list.get(@intCast(i)), expected, @src(), "packed ring memset_range {d}", .{i});
        }

        list.memset_cap(2);
        for (0..cap) |i| {
            try Test.expect_equal_src(list.get(@intCast(i)), @as(u2, 2), @src(), "packed ring memset_cap {d}", .{i});
        }
    }
}

test "ListSlice -> ring buffer wrap and split slices" {
    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .RING_BUFFER);
    const S = SliceMutableAdvanced(u32, .WHOLE_STRUCTS, .RING_BUFFER);

    var buf: [12]u32 = @splat(0xAAAAAAAA);
    var list = L.from_slice_set_empty(buf[0..]);
    list.root_offset = 9;
    for (0..12) |i| list.append_one_assume_cap(@intCast(i + 1));
    try Test.expect_equal_src(list.get_cap(), 12, @src(), "wrapped ring cap", .{});
    try Test.expect_equal_src(list.root_offset, 9, @src(), "wrapped ring root offset", .{});
    try expectListEqual(L, list, &.{ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 }, @src(), "wrapped ring contents", .{});

    // Physical layout starts at 9 and wraps exactly once.
    try Test.expect_equal_src(buf[9], 1, @src(), "wrapped ring physical 9", .{});
    try Test.expect_equal_src(buf[11], 3, @src(), "wrapped ring physical 11", .{});
    try Test.expect_equal_src(buf[0], 4, @src(), "wrapped ring physical 0", .{});
    try Test.expect_equal_src(buf[8], 12, @src(), "wrapped ring physical 8", .{});

    const cases = [_][2]u32{
        .{ 0, 12 },
        .{ 0, 1 },
        .{ 0, 11 },
        .{ 1, 2 },
        .{ 2, 12 },
        .{ 3, 10 },
        .{ 9, 12 },
        .{ 10, 12 },
        .{ 11, 12 },
    };
    for (cases) |case| {
        const start = case[0];
        const end = case[1];
        const slices = list.zig_split_slices_in_order(start, end);
        const const_slices = list.zig_split_slices_in_order_const(start, end);
        var expected_buf: [12]u32 = undefined;
        var const_expected_buf: [12]u32 = undefined;
        var n: usize = 0;
        for (slices[0]) |v| {
            expected_buf[n] = v;
            n += 1;
        }
        for (slices[1]) |v| {
            expected_buf[n] = v;
            n += 1;
        }
        var m: usize = 0;
        for (const_slices[0]) |v| {
            const_expected_buf[m] = v;
            m += 1;
        }
        for (const_slices[1]) |v| {
            const_expected_buf[m] = v;
            m += 1;
        }
        try Test.expect_equal_src(n, @as(usize, end - start), @src(), "split slices total len {d}..{d}", .{ start, end });
        try Test.expect_equal_src(m, n, @src(), "const split slices total len {d}..{d}", .{ start, end });
        for (0..n) |i| {
            try Test.expect_equal_src(expected_buf[i], list.get(start + @as(u32, @intCast(i))), @src(), "split slices order {d}..{d} at {d}", .{ start, end, i });
            try Test.expect_equal_src(const_expected_buf[i], expected_buf[i], @src(), "const split slices order {d}..{d} at {d}", .{ start, end, i });
        }
        try Test.expect_equal_src(slices[0].len + slices[1].len, @as(usize, end - start), @src(), "split slices total {d}..{d}", .{ start, end });
        try Test.expect_equal_src(const_slices[0].len + const_slices[1].len, @as(usize, end - start), @src(), "const split slices total {d}..{d}", .{ start, end });
    }

    // Slices of a wrapped ring keep logical order and can slide within the storage.
    {
        var s = list.slice(3, 9);
        try expectListEqual(S, s, &.{ 4, 5, 6, 7, 8, 9 }, @src(), "ring slice contents", .{});
        try Test.expect_equal_src(s.get_cap(), 9, @src(), "ring slice cap", .{});
        s.set(0, 40);
        try Test.expect_equal_src(list.get(3), 40, @src(), "ring slice write through", .{});
        s.incr_slice_start(2);
        try expectListEqual(S, s, &.{ 6, 7, 8, 9 }, @src(), "ring slice incr start", .{});
        try Test.expect_equal_src(s.get_cap(), 7, @src(), "ring slice incr start cap", .{});
        s.decr_slice_start(2);
        try expectListEqual(S, s, &.{ 40, 5, 6, 7, 8, 9 }, @src(), "ring slice decr start", .{});
        s.incr_slice_end(1);
        try expectListEqual(S, s, &.{ 40, 5, 6, 7, 8, 9, 10 }, @src(), "ring slice incr end", .{});
        s.slide_slice_higher(1);
        try expectListEqual(S, s, &.{ 5, 6, 7, 8, 9, 10, 11 }, @src(), "ring slice slide higher", .{});
        try Test.expect_equal_src(s.get_cap(), 8, @src(), "ring slice slide higher cap", .{});
        s.slide_slice_lower(1);
        try expectListEqual(S, s, &.{ 40, 5, 6, 7, 8, 9, 10 }, @src(), "ring slice slide lower", .{});
        s.decr_slice_end(2);
        try expectListEqual(S, s, &.{ 40, 5, 6, 7, 8 }, @src(), "ring slice decr end", .{});
    }

    // Front deletes/prepends/inserts around the physical wrap point.
    {
        var buf2: [10]u32 = @splat(0);
        var l = L.from_slice_set_empty(buf2[0..]);
        l.root_offset = 8;
        for (0..10) |i| l.append_one_assume_cap(@intCast(i + 1));

        l.delete_range(0, 3);
        try Test.expect_equal_src(l.root_offset, 1, @src(), "ring delete range wrap root offset", .{});
        try expectListEqual(L, l, &.{ 4, 5, 6, 7, 8, 9, 10 }, @src(), "ring delete range wrap contents", .{});

        l.delete_one(0);
        try Test.expect_equal_src(l.root_offset, 2, @src(), "ring delete one wrap root offset", .{});
        try expectListEqual(L, l, &.{ 5, 6, 7, 8, 9, 10 }, @src(), "ring delete one wrap contents", .{});

        l.prepend_one_assume_cap(0);
        try Test.expect_equal_src(l.root_offset, 1, @src(), "ring prepend wrap root offset", .{});
        try expectListEqual(L, l, &.{ 0, 5, 6, 7, 8, 9, 10 }, @src(), "ring prepend wrap contents", .{});

        l.insert_one_assume_cap(2, 99);
        try expectListEqual(L, l, &.{ 0, 5, 99, 6, 7, 8, 9, 10 }, @src(), "ring insert middle wrapped", .{});

        l.swap_delete_one(1);
        try expectListEqual(L, l, &.{ 0, 10, 99, 6, 7, 8, 9 }, @src(), "ring swap delete wrapped", .{});

        l.prepend_one_assume_cap(77);
        l.append_one_assume_cap(88);
        try expectListEqual(L, l, &.{ 77, 0, 10, 99, 6, 7, 8, 9, 88 }, @src(), "ring prepend/append near full", .{});
    }

    // Block moves whose source and destination both wrap physically.
    {
        var buf3: [10]u32 = @splat(0);
        var l = L.from_slice_set_empty(buf3[0..]);
        l.root_offset = 8;
        for (0..10) |i| l.append_one_assume_cap(@intCast(i + 1));

        l.move_block_displace(0, 3, 7);
        try expectListEqual(L, l, &.{ 4, 5, 6, 7, 8, 9, 10, 1, 2, 3 }, @src(), "ring wrapped block move right", .{});

        for (0..10) |i| l.set(@intCast(i), @intCast(i + 1));
        l.move_block_displace(7, 10, 2);
        try expectListEqual(L, l, &.{ 1, 2, 8, 9, 10, 3, 4, 5, 6, 7 }, @src(), "ring wrapped block move left", .{});

        for (0..10) |i| l.set(@intCast(i), @intCast(i + 1));
        l.move_one_displace(0, 9);
        try expectListEqual(L, l, &.{ 2, 3, 4, 5, 6, 7, 8, 9, 10, 1 }, @src(), "ring wrapped move one right", .{});

        for (0..10) |i| l.set(@intCast(i), @intCast(i + 1));
        l.move_one_displace(9, 0);
        try expectListEqual(L, l, &.{ 10, 1, 2, 3, 4, 5, 6, 7, 8, 9 }, @src(), "ring wrapped move one left", .{});
    }
}

fn runFixedDifferential(
    comptime ELEM: type,
    comptime FIELD_LAYOUT: FieldLayout,
    comptime INDEX_LAYOUT: IndexLayout,
    comptime CAP: usize,
    comptime ROOT_OFFSET: usize,
    comptime NUM_OPS: usize,
    seed: u64,
) !void {
    const Model = ListNotAllocatedAdvanced(ELEM, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const Tested = ListNotAllocatedAdvanced(ELEM, FIELD_LAYOUT, INDEX_LAYOUT);
    const Src = SliceImmutableAdvanced(ELEM, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const IDX = Model.LIST_DEF.IDX;

    var model_buf: [CAP]ELEM = undefined;
    var model = Model.from_slice_set_empty(model_buf[0..]);

    const GAP_PREFIX: usize = if (INDEX_LAYOUT == .GAP_BUFFER) Tested.IMPL.HEADER_UNITS else 0;
    var tested_buf: [CAP + GAP_PREFIX]ELEM = undefined;
    const BITS = if (FIELD_LAYOUT == .PACKED_BITS) @bitSizeOf(ELEM) else 1;
    const BACKING_BITS = if (FIELD_LAYOUT == .PACKED_BITS) @bitSizeOf(Tested.IMPL.BACKING_INT) else 1;
    const BLOCKS = if (FIELD_LAYOUT == .PACKED_BITS) (CAP * BITS + BACKING_BITS - 1) / BACKING_BITS else 1;
    var tested_blocks: [BLOCKS + GAP_PREFIX]Tested.IMPL.BACKING_INT = undefined;
    if (comptime FIELD_LAYOUT == .PACKED_BITS) {
        tested_blocks = @splat(0);
    }
    var tested = if (comptime INDEX_LAYOUT == .GAP_BUFFER) blk: {
        if (comptime FIELD_LAYOUT == .PACKED_BITS) {
            break :blk Tested.from_packed_slice_with_header_set_empty(tested_blocks[0..], CAP);
        }
        break :blk Tested.from_slice_with_header_set_empty(tested_buf[0..], CAP);
    } else if (comptime FIELD_LAYOUT == .PACKED_BITS)
        Tested.from_packed_slice_set_empty(tested_blocks[0..])
    else
        Tested.from_slice_set_empty(tested_buf[0..]);
    if (comptime INDEX_LAYOUT == .RING_BUFFER) {
        tested.root_offset = @intCast(ROOT_OFFSET % CAP);
    }
    try Test.expect_true_src(tested.get_cap() >= CAP, @src(), "fixed test capacity must be at least CAP", .{});

    var rand_impl = Root.Rand.create_new_default_prng_seeded_from_num(seed);
    const rand = rand_impl.random();
    const desc = "fixed differential {s}/{s}/{s} failed at op {d}";
    const desc_args = .{ @typeName(ELEM), @tagName(FIELD_LAYOUT), @tagName(INDEX_LAYOUT) };

    var op_i: usize = 0;
    while (op_i < NUM_OPS) : (op_i += 1) {
        const len: usize = @intCast(model.get_len());
        const op = rand.intRangeAtMost(u8, 0, 21);
        switch (op) {
            0 => if (len < CAP) {
                const v = randomElement(ELEM, rand);
                model.append_one_assume_cap(v);
                tested.append_one_assume_cap(v);
            },
            1 => if (len < CAP) {
                const v = randomElement(ELEM, rand);
                model.prepend_one_assume_cap(v);
                tested.prepend_one_assume_cap(v);
            },
            2 => if (len < CAP) {
                const idx: IDX = @intCast(rand.intRangeAtMost(usize, 0, len));
                const v = randomElement(ELEM, rand);
                model.insert_one_assume_cap(idx, v);
                tested.insert_one_assume_cap(idx, v);
            },
            3 => if (len > 0) {
                const idx: IDX = @intCast(rand.intRangeAtMost(usize, 0, len - 1));
                const a = model.remove_one(idx);
                const b = tested.remove_one(idx);
                try Test.expect_equal_src(a, b, @src(), desc, desc_args ++ .{op_i});
            },
            4 => if (len > 0 and comptime INDEX_LAYOUT != .GAP_BUFFER) {
                const idx: IDX = @intCast(rand.intRangeAtMost(usize, 0, len - 1));
                const a = model.swap_remove_one(idx);
                const b = tested.swap_remove_one(idx);
                try Test.expect_equal_src(a, b, @src(), desc, desc_args ++ .{op_i});
            },
            5 => if (len > 0) {
                const start = rand.intRangeAtMost(usize, 0, len - 1);
                const count = rand.intRangeAtMost(usize, 1, len - start);
                model.delete_count(@intCast(start), @intCast(count));
                tested.delete_count(@intCast(start), @intCast(count));
            },
            6 => if (len > 0 and comptime INDEX_LAYOUT != .GAP_BUFFER) {
                const start = rand.intRangeAtMost(usize, 0, len - 1);
                const count = rand.intRangeAtMost(usize, 1, len - start);
                model.swap_delete_count(@intCast(start), @intCast(count));
                tested.swap_delete_count(@intCast(start), @intCast(count));
            },
            7 => if (len > 0) {
                const idx: IDX = @intCast(rand.intRangeAtMost(usize, 0, len - 1));
                const v = randomElement(ELEM, rand);
                model.set(idx, v);
                tested.set(idx, v);
            },
            8 => {
                model.reverse();
                tested.reverse();
            },
            9 => {
                const delta = rand.intRangeAtMost(i64, -20, 20);
                model.rotate(delta);
                tested.rotate(delta);
            },
            10 => if (len > 1) {
                const start = rand.intRangeAtMost(usize, 0, len - 2);
                const end = rand.intRangeAtMost(usize, start + 1, len);
                const count = rand.intRangeAtMost(usize, 0, len * 2);
                model.rotate_range_right(@intCast(start), @intCast(end), @intCast(count));
                tested.rotate_range_right(@intCast(start), @intCast(end), @intCast(count));
            },
            11 => if (len > 1) {
                const old_idx = rand.intRangeAtMost(usize, 0, len - 1);
                const new_idx = rand.intRangeAtMost(usize, 0, len - 1);
                if (old_idx != new_idx) {
                    model.move_one_displace(@intCast(old_idx), @intCast(new_idx));
                    tested.move_one_displace(@intCast(old_idx), @intCast(new_idx));
                }
            },
            12 => if (len > 1) {
                const old_start = rand.intRangeAtMost(usize, 0, len - 1);
                const block_len = rand.intRangeAtMost(usize, 1, len - old_start);
                const old_end = old_start + block_len;
                const new_start = rand.intRangeAtMost(usize, 0, len - block_len);
                if (new_start != old_start) {
                    model.move_block_displace(@intCast(old_start), @intCast(old_end), @intCast(new_start));
                    tested.move_block_displace(@intCast(old_start), @intCast(old_end), @intCast(new_start));
                }
            },
            13 => if (len > 1) {
                const idx_a = rand.intRangeAtMost(usize, 0, len - 1);
                const idx_b = rand.intRangeAtMost(usize, 0, len - 1);
                model.swap(@intCast(idx_a), @intCast(idx_b));
                tested.swap(@intCast(idx_a), @intCast(idx_b));
            },
            14 => if (len > 0) {
                const start = rand.intRangeAtMost(usize, 0, len);
                const end = rand.intRangeAtMost(usize, start, len);
                const v = randomElement(ELEM, rand);
                model.memset_range(v, @intCast(start), @intCast(end));
                tested.memset_range(v, @intCast(start), @intCast(end));
            },
            15 => if (len < CAP) {
                var vals: [8]ELEM = undefined;
                const max_n = @min(vals.len, CAP - len);
                const n = rand.intRangeAtMost(usize, 0, max_n);
                for (vals[0..n]) |*v| v.* = randomElement(ELEM, rand);
                const src = Src.from_slice_const_keep_data(vals[0..n]);
                model.append_many_assume_cap(src);
                tested.append_many_assume_cap(src);
            },
            16 => if (len < CAP) {
                var vals: [8]ELEM = undefined;
                const max_n = @min(vals.len, CAP - len);
                const n = rand.intRangeAtMost(usize, 0, max_n);
                for (vals[0..n]) |*v| v.* = randomElement(ELEM, rand);
                const src = Src.from_slice_const_keep_data(vals[0..n]);
                model.prepend_many_assume_cap(src);
                tested.prepend_many_assume_cap(src);
            },
            17 => if (len < CAP) {
                var vals: [8]ELEM = undefined;
                const max_n = @min(vals.len, CAP - len);
                const n = rand.intRangeAtMost(usize, 0, max_n);
                for (vals[0..n]) |*v| v.* = randomElement(ELEM, rand);
                const src = Src.from_slice_const_keep_data(vals[0..n]);
                const idx: IDX = @intCast(rand.intRangeAtMost(usize, 0, len));
                model.insert_many_assume_cap(idx, src);
                tested.insert_many_assume_cap(idx, src);
            },
            18 => {
                model.clear();
                tested.clear();
            },
            19 => if (comptime isSortable(ELEM)) {
                model.insertion_sort_implicit();
                tested.insertion_sort_implicit();
            },
            20 => if (comptime isSortable(ELEM)) {
                model.quicksort_implicit();
                tested.quicksort_implicit();
            },
            21 => if (comptime isSortable(ELEM)) {
                model.heapsort_implicit();
                tested.heapsort_implicit();
            },
            else => unreachable,
        }

        try expectListsEqual(Model, Tested, model, tested, @src(), desc, desc_args ++ .{op_i});
    }
}

test "ListSlice -> fixed-buffer differential (ring wrap and packed ring wrap)" {
    @setEvalBranchQuota(1_000_000);
    const SplitItem = struct { a: u32, b: u16, c: u8 };
    const PackedItem = packed struct { a: u3, b: u2, c: u1 };
    try runFixedDifferential(u32, .WHOLE_STRUCTS, .RING_BUFFER, 37, 31, 400, 0xabcdef0123456789);
    try runFixedDifferential(u32, .WHOLE_STRUCTS, .RING_BUFFER, 16, 15, 250, 0x0123456789abcdef);
    try runFixedDifferential(u32, .WHOLE_STRUCTS, .RING_BUFFER, 16, 0, 250, 0x1111111111111111);
    try runFixedDifferential(SplitItem, .SPLIT_FIELDS, .RING_BUFFER, 23, 20, 300, 0x2222222222222222);
    try runFixedDifferential(u5, .PACKED_BITS, .SERIAL_INDEXES, 100, 0, 350, 0x3333333333333333);
    try runFixedDifferential(u5, .PACKED_BITS, .RING_BUFFER, 100, 97, 400, 0x4444444444444444);
    try runFixedDifferential(u3, .PACKED_BITS, .RING_BUFFER, 47, 40, 350, 0x5555555555555555);
    try runFixedDifferential(bool, .PACKED_BITS, .RING_BUFFER, 130, 129, 300, 0x6666666666666666);
    try runFixedDifferential(PackedItem, .PACKED_BITS, .RING_BUFFER, 70, 67, 300, 0x7777777777777777);
    try runFixedDifferential(u32, .WHOLE_STRUCTS, .GAP_BUFFER, 37, 0, 500, 0x8888888888888888);
    try runFixedDifferential(SplitItem, .SPLIT_FIELDS, .GAP_BUFFER, 23, 0, 400, 0x9999999999999999);
    try runFixedDifferential(u5, .PACKED_BITS, .GAP_BUFFER, 100, 0, 500, 0xaaaaaaaaaaaaaaaa);
    try runFixedDifferential(u3, .PACKED_BITS, .GAP_BUFFER, 47, 0, 400, 0xbbbbbbbbbbbbbbbb);
    try runFixedDifferential(bool, .PACKED_BITS, .GAP_BUFFER, 130, 0, 350, 0xcccccccccccccccc);
    try runFixedDifferential(PackedItem, .PACKED_BITS, .GAP_BUFFER, 70, 0, 400, 0xdddddddddddddddd);
}

test "ListSlice -> ring buffer capacity changes preserve logical contents" {
    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .RING_BUFFER);
    var buf: [16]u32 = @splat(0);
    var list = L.from_slice_set_empty(buf[0..]);
    list.set_root_cap(8);
    list.root_offset = 6;
    for (0..5) |i| list.append_one_assume_cap(@intCast(i + 1));
    try expectListEqual(L, list, &.{ 1, 2, 3, 4, 5 }, @src(), "ring cap change setup", .{});

    list.set_root_cap(10);
    try Test.expect_equal_src(list.get_cap(), 10, @src(), "ring set_root_cap increases cap", .{});
    try Test.expect_equal_src(list.root_offset, 0, @src(), "ring set_root_cap normalizes offset", .{});
    try expectListEqual(L, list, &.{ 1, 2, 3, 4, 5 }, @src(), "ring set_root_cap preserves contents", .{});

    list.incr_root_cap(3);
    try Test.expect_equal_src(list.get_cap(), 13, @src(), "ring incr_root_cap", .{});
    try expectListEqual(L, list, &.{ 1, 2, 3, 4, 5 }, @src(), "ring incr_root_cap preserves contents", .{});

    list.decr_root_cap(4);
    try Test.expect_equal_src(list.get_cap(), 9, @src(), "ring decr_root_cap", .{});
    try expectListEqual(L, list, &.{ 1, 2, 3, 4, 5 }, @src(), "ring decr_root_cap preserves contents", .{});

    {
        // Shrinking a wrapped ring must normalize the wrapping layout first.
        var buf2: [16]u32 = @splat(0);
        var wrapped = L.from_slice_set_empty(buf2[0..]);
        wrapped.set_root_cap(9);
        wrapped.root_offset = 7;
        for (0..5) |i| wrapped.append_one_assume_cap(@intCast(i + 1));
        try expectListEqual(L, wrapped, &.{ 1, 2, 3, 4, 5 }, @src(), "ring wrapped shrink setup", .{});
        wrapped.decr_root_cap(3);
        try Test.expect_equal_src(wrapped.get_cap(), 6, @src(), "ring decr_root_cap wrapped", .{});
        try Test.expect_equal_src(wrapped.root_offset, 0, @src(), "ring decr_root_cap wrapped normalizes", .{});
        try expectListEqual(L, wrapped, &.{ 1, 2, 3, 4, 5 }, @src(), "ring decr_root_cap wrapped preserves contents", .{});
    }

    list.decr_root_cap_clamped(100);
    try Test.expect_equal_src(list.get_cap(), 0, @src(), "ring decr_root_cap_clamped", .{});
    try Test.expect_equal_src(list.get_len(), 0, @src(), "ring decr_root_cap_clamped clamps len", .{});

    {
        const Item = struct { a: u32, b: u16 };
        const LS = ListNotAllocatedAdvanced(Item, .SPLIT_FIELDS, .SERIAL_INDEXES);
        var sbuf: [12]Item = undefined;
        var split = LS.from_slice_set_empty(sbuf[0..]);
        for (0..5) |i| split.append_one_assume_cap(.{ .a = @intCast(i + 1), .b = @intCast(i + 21) });
        split.set_root_cap(8);
        for (0..5) |i| {
            const v = split.get(@intCast(i));
            try Test.expect_equal_src(v.a, @as(u32, @intCast(i + 1)), @src(), "split serial shrink a {d}", .{i});
            try Test.expect_equal_src(v.b, @as(u16, @intCast(i + 21)), @src(), "split serial shrink b {d}", .{i});
        }
        split.incr_root_cap(4);
        for (0..5) |i| {
            const v = split.get(@intCast(i));
            try Test.expect_equal_src(v.a, @as(u32, @intCast(i + 1)), @src(), "split serial grow a {d}", .{i});
            try Test.expect_equal_src(v.b, @as(u16, @intCast(i + 21)), @src(), "split serial grow b {d}", .{i});
        }
    }

    {
        const Item = struct { a: u32, b: u16 };
        const LS = ListNotAllocatedAdvanced(Item, .SPLIT_FIELDS, .RING_BUFFER);
        var sbuf: [12]Item = undefined;
        var split = LS.from_slice_set_empty(sbuf[0..]);
        split.set_root_cap(8);
        split.root_offset = 6;
        for (0..5) |i| split.append_one_assume_cap(.{ .a = @intCast(i + 1), .b = @intCast(i + 11) });
        split.set_root_cap(10);
        try Test.expect_equal_src(split.root_offset, 0, @src(), "ring split set_root_cap normalizes", .{});
        for (0..5) |i| {
            const v = split.get(@intCast(i));
            try Test.expect_equal_src(v.a, @as(u32, @intCast(i + 1)), @src(), "ring split cap change a {d}", .{i});
            try Test.expect_equal_src(v.b, @as(u16, @intCast(i + 11)), @src(), "ring split cap change b {d}", .{i});
        }
    }

    {
        const LP = ListNotAllocatedAdvanced(u3, .PACKED_BITS, .RING_BUFFER);
        var blocks: [4]usize = @splat(0);
        var packed_list = LP.from_packed_slice_set_empty(blocks[0..]);
        packed_list.set_root_cap(12);
        packed_list.root_offset = 10;
        for (0..5) |i| packed_list.append_one_assume_cap(@intCast(i + 1));
        try expectListEqual(LP, packed_list, &.{ 1, 2, 3, 4, 5 }, @src(), "packed ring cap change setup", .{});

        packed_list.set_root_cap(20);
        try Test.expect_equal_src(packed_list.get_cap(), 20, @src(), "packed ring set_root_cap", .{});
        try Test.expect_equal_src(packed_list.root_offset, 0, @src(), "packed ring set_root_cap normalizes", .{});
        try expectListEqual(LP, packed_list, &.{ 1, 2, 3, 4, 5 }, @src(), "packed ring set_root_cap preserves contents", .{});

        packed_list.decr_root_cap(16);
        try Test.expect_equal_src(packed_list.get_cap(), 4, @src(), "packed ring decr_root_cap", .{});
        try Test.expect_equal_src(packed_list.get_len(), 4, @src(), "packed ring decr_root_cap clamps len", .{});
        try expectListEqual(LP, packed_list, &.{ 1, 2, 3, 4 }, @src(), "packed ring decr_root_cap keeps prefix", .{});
    }
}

test "ListSlice -> packed bits backing slices and references" {
    @setEvalBranchQuota(500_000);
    const alloc = std.testing.allocator;

    {
        const L = ListNotAllocatedAdvanced(u5, .PACKED_BITS, .SERIAL_INDEXES);
        var one_block: [1]usize = @splat(0);
        var list = L.from_packed_slice_set_empty(one_block[0..]);
        try Test.expect_equal_src(list.get_cap(), 12, @src(), "u5 one-block capacity", .{});
        try Test.expect_equal_src(list.get_len(), 0, @src(), "u5 set_empty len", .{});

        var two_blocks: [2]usize = @splat(0);
        var full = L.from_packed_slice_keep_data(two_blocks[0..]);
        try Test.expect_equal_src(full.get_cap(), 25, @src(), "u5 two-block capacity", .{});
        try Test.expect_equal_src(full.get_len(), 25, @src(), "u5 keep_data len", .{});
        for (0..25) |i| full.set(@intCast(i), @intCast(i % 32));
        for (0..25) |i| {
            try Test.expect_equal_src(full.get(@intCast(i)), @as(u5, @intCast(i % 32)), @src(), "u5 keep_data value {d}", .{i});
        }
    }

    {
        const L = ListNotAllocatedAdvanced(u5, .PACKED_BITS, .RING_BUFFER);
        var blocks: [4]usize = @splat(0);
        var base = L.from_packed_slice_set_empty(blocks[0..]);
        base.set_root_cap(37);
        base.root_offset = 30;
        for (0..25) |i| base.append_one_assume_cap(@intCast(i + 1));
        try expectListEqual(L, base, blk: {
            var expected: [25]u5 = undefined;
            for (0..25) |i| expected[i] = @intCast(i + 1);
            break :blk expected[0..];
        }, @src(), "packed ring slice base", .{});

        var s = base.slice(3, 17);
        try Test.expect_equal_src(s.get_len(), 14, @src(), "packed ring slice len", .{});
        for (0..14) |i| {
            try Test.expect_equal_src(s.get(@intCast(i)), @as(u5, @intCast(i + 4)), @src(), "packed ring slice value {d}", .{i});
        }
        s.set(0, 31);
        try Test.expect_equal_src(base.get(3), @as(u5, 31), @src(), "packed ring slice write through", .{});

        s.prepend_one_assume_cap(30);
        try Test.expect_equal_src(s.get_len(), 15, @src(), "packed ring slice prepend len", .{});
        try Test.expect_equal_src(s.get(0), @as(u5, 30), @src(), "packed ring slice prepend value", .{});
        try Test.expect_equal_src(s.get(1), @as(u5, 31), @src(), "packed ring slice prepend keeps old first", .{});

        s.append_one_assume_cap(29);
        try Test.expect_equal_src(s.get(15), @as(u5, 29), @src(), "packed ring slice append value", .{});

        s.insert_one_assume_cap(2, 28);
        try Test.expect_equal_src(s.get(2), @as(u5, 28), @src(), "packed ring slice insert value", .{});

        const first = s.split_off_slice_from_start(4);
        try Test.expect_equal_src(first.get_len(), 4, @src(), "packed ring split off first len", .{});
        for (0..4) |i| {
            const expected: u5 = switch (i) {
                0 => 30,
                1 => 31,
                2 => 28,
                3 => 5,
                else => unreachable,
            };
            try Test.expect_equal_src(first.get(@intCast(i)), expected, @src(), "packed ring split off first value {d}", .{i});
        }
        try Test.expect_equal_src(s.get_len(), 13, @src(), "packed ring split off rest len", .{});

        const last = s.split_off_slice_from_end_const(2);
        try Test.expect_equal_src(last.get_len(), 2, @src(), "packed ring split off last len", .{});
        try Test.expect_equal_src(s.get_len(), 11, @src(), "packed ring split off rest len 2", .{});

        const const_slice = base.slice_const(4, 12);
        for (0..8) |i| {
            try Test.expect_equal_src(const_slice.get(@intCast(i)), base.get(@intCast(i + 4)), @src(), "packed ring const slice {d}", .{i});
        }
    }

    {
        const L = ListAllocatedAdvanced(u5, .PACKED_BITS, .SERIAL_INDEXES);
        const blocks = try alloc.alloc(usize, 3);
        @memset(blocks, 0);
        var list = L.from_allocated_packed_slice_keep_data(blocks, {});
        try Test.expect_equal_src(list.get_len(), 38, @src(), "allocated packed backing len", .{});
        list.set_len_unchecked(8);
        for (0..8) |i| list.set(@intCast(i), @intCast(31 - i));
        for (0..8) |i| {
            try Test.expect_equal_src(list.get(@intCast(i)), @as(u5, @intCast(31 - i)), @src(), "allocated packed backing value {d}", .{i});
        }
        list.free(alloc);
    }
}

test "ListSlice -> ring/packed copy, filtering, and iteration" {
    const Ring = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .RING_BUFFER);
    const RingSlice = SliceMutableAdvanced(u32, .WHOLE_STRUCTS, .RING_BUFFER);
    const PackedRing = ListNotAllocatedAdvanced(u5, .PACKED_BITS, .RING_BUFFER);
    const Serial = ListAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const PackedSerial = ListAllocatedAdvanced(u5, .PACKED_BITS, .SERIAL_INDEXES);
    const alloc = std.testing.allocator;

    {
        var buf: [10]u32 = @splat(0);
        var ring = Ring.from_slice_set_empty(buf[0..]);
        ring.root_offset = 7;
        for (0..8) |i| ring.append_one_assume_cap(@intCast(i + 1));

        var dest_buf: [16]u32 = @splat(0);
        var dest = Serial.from_allocated_slice_set_empty(dest_buf[0..], {});
        dest.set_len_unchecked(16);
        ring.copy_entire_self_to_dest_range(&dest, 3);
        for (0..8) |i| {
            try Test.expect_equal_src(dest.get(@intCast(i + 3)), @as(u32, @intCast(i + 1)), @src(), "ring copy to serial {d}", .{i});
        }

        var ring_dest_buf: [16]u32 = @splat(0);
        var ring_dest = Ring.from_slice_set_empty(ring_dest_buf[0..]);
        ring_dest.set_len_unchecked(16);
        ring.copy_entire_self_to_dest_start(&ring_dest);
        try expectListEqual(RingSlice, ring_dest.slice_from_start(8), &.{ 1, 2, 3, 4, 5, 6, 7, 8 }, @src(), "ring copy to ring", .{});

        // Ordered and swap filtered deletes across the wrap point.
        var filtered_buf: [10]u32 = @splat(0);
        var filtered = Ring.from_slice_set_empty(filtered_buf[0..]);
        filtered.root_offset = 8;
        for (0..8) |i| filtered.append_one_assume_cap(@intCast(i));
        const F = struct {
            fn isEven(list: Ring, idx: u32, _: void, _: void) bool {
                return list.get(idx) % 2 == 0;
            }
        };
        try Test.expect_equal_src(filtered.delete_filtered({}, {}, .RUNTIME_FN_PTR, F.isEven, {}), 4, @src(), "ring delete_filtered count", .{});
        try expectListEqual(Ring, filtered, &.{ 1, 3, 5, 7 }, @src(), "ring delete_filtered contents", .{});

        // Iteration order must follow logical order, not physical storage order.
        const Ctx = struct {
            values: [8]u32 = undefined,
            len: usize = 0,
        };
        const Iter = struct {
            fn record(list: Ring, idx: u32, ctx: *Ctx, _: void) void {
                ctx.values[ctx.len] = list.get(idx);
                ctx.len += 1;
            }
        };
        var ctx = Ctx{};
        try Test.expect_equal_src(filtered.for_each_with_context(8, &ctx, Iter.record), 4, @src(), "ring for_each count", .{});
        try Test.expect_slices_equal_t_src(u32, &.{ 1, 3, 5, 7 }, ctx.values[0..ctx.len], @src(), "ring for_each order", .{});

        ctx.len = 0;
        try Test.expect_equal_src(filtered.for_each_reverse_with_context(8, &ctx, Iter.record), 4, @src(), "ring for_each reverse count", .{});
        try Test.expect_slices_equal_t_src(u32, &.{ 7, 5, 3, 1 }, ctx.values[0..ctx.len], @src(), "ring for_each reverse order", .{});
    }

    {
        var blocks: [4]usize = @splat(0);
        var src = PackedRing.from_packed_slice_set_empty(blocks[0..]);
        src.set_root_cap(20);
        src.root_offset = 17;
        for (0..16) |i| src.append_one_assume_cap(@intCast((i * 3) % 32));

        var dest = PackedSerial.allocate_new(16, alloc);
        defer dest.free_if_non_zero(alloc);
        dest.set_len_unchecked(16);
        src.copy_entire_self_to_dest_start(&dest);
        try expectListsEqual(PackedRing, PackedSerial, src, dest, @src(), "packed ring copy to packed serial", .{});

        src.reverse();
        var expected: [16]u5 = undefined;
        for (0..16) |i| expected[i] = @intCast(((15 - i) * 3) % 32);
        try expectListEqual(PackedRing, src, expected[0..], @src(), "packed ring reverse", .{});

        src.insertion_sort_implicit();
        for (0..15) |i| {
            try Test.expect_true_src(src.get(@intCast(i)) <= src.get(@intCast(i + 1)), @src(), "packed ring sorted order {d}", .{i});
        }
        const search_val = src.get(5);
        const found = src.binary_search_implicit(search_val);
        try Test.expect_true_src(found != null and src.get(found.?) == search_val, @src(), "packed ring binary search", .{});
    }
}

test "ListSlice -> packed bits signed enum and integer bit patterns" {
    @setEvalBranchQuota(200_000);
    const alloc = std.testing.allocator;

    {
        const E = enum(i4) { neg_low = -8, neg_one = -1, zero = 0, pos_one = 1, pos_high = 7 };
        const L = ListAllocatedAdvanced(E, .PACKED_BITS, .SERIAL_INDEXES);
        try Test.expect_equal_src(L.LIST_DEF.FIELD_LAYOUT, .PACKED_BITS, @src(), "signed enum stays packed", .{});
        var list = L.allocate_new(8, alloc);
        defer list.free_if_non_zero(alloc);
        const values = [_]E{ .neg_low, .neg_one, .zero, .pos_one, .pos_high, .neg_low, .pos_high };
        for (values) |v| list.append_one(v, alloc);
        for (values, 0..) |v, i| {
            try Test.expect_equal_src(list.get(@intCast(i)), v, @src(), "signed enum packed get {d}", .{i});
        }

        const LR = ListAllocatedAdvanced(E, .PACKED_BITS, .RING_BUFFER);
        var ring = LR.allocate_new(5, alloc);
        defer ring.free_if_non_zero(alloc);
        ring.root_offset = 4;
        for (values) |v| ring.append_one(v, alloc);
        for (values, 0..) |v, i| {
            try Test.expect_equal_src(ring.get(@intCast(i)), v, @src(), "signed enum packed ring get {d}", .{i});
        }
    }

    {
        const L = ListAllocatedAdvanced(i3, .PACKED_BITS, .SERIAL_INDEXES);
        var list = L.allocate_new(16, alloc);
        defer list.free_if_non_zero(alloc);
        const values = [_]i3{ -4, -3, -2, -1, 0, 1, 2, 3, -4, 3 };
        for (values) |v| list.append_one(v, alloc);
        for (values, 0..) |v, i| {
            try Test.expect_equal_src(list.get(@intCast(i)), v, @src(), "signed int packed get {d}", .{i});
        }
        list.reverse();
        for (values, 0..) |_, i| {
            try Test.expect_equal_src(list.get(@intCast(i)), values[values.len - 1 - i], @src(), "signed int packed reversed get {d}", .{i});
        }
    }
}

test "ListSlice -> std reader/writer with ring and packed layouts" {
    const alloc = std.testing.allocator;

    {
        // Non-1-byte ring elements exercise partial element reads and writes.
        const Ring = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .RING_BUFFER);
        var buf: [8]u32 = @splat(0);
        var list = Ring.from_slice_set_empty(buf[0..]);
        list.root_offset = 6;
        const values = [_]u32{ 0x01020304, 0x11121314, 0x21222324, 0x31323334, 0x41424344, 0x51525354 };
        for (values) |v| list.append_one_assume_cap(v);

        var expected_bytes: [values.len * @sizeOf(u32)]u8 = undefined;
        for (values, 0..) |v, i| {
            const bytes: [@sizeOf(u32)]u8 = @bitCast(v);
            @memcpy(expected_bytes[i * @sizeOf(u32) ..][0..@sizeOf(u32)], bytes[0..]);
        }

        var read_buffer: [3]u8 = undefined;
        var reader = list.std_reader(read_buffer[0..]);
        var actual_bytes: [expected_bytes.len]u8 = undefined;
        var pos: usize = 0;
        while (pos < actual_bytes.len) {
            const chunk = @min(3, actual_bytes.len - pos);
            try reader.interface().readSliceAll(actual_bytes[pos..][0..chunk]);
            pos += chunk;
        }
        try Test.expect_slices_equal_t_src(u8, expected_bytes[0..], actual_bytes[0..], @src(), "ring std_reader partial bytes", .{});

        const RingAlloc = ListAllocatedAdvanced(u32, .WHOLE_STRUCTS, .RING_BUFFER);
        var written = RingAlloc.allocate_new(4, alloc);
        defer written.free_if_non_zero(alloc);
        written.root_offset = 3;
        var write_buffer: [5]u8 = undefined;
        var writer = written.std_writer_with_alloc(write_buffer[0..], alloc, .GROW_BY_100_PERCENT);
        pos = 0;
        while (pos < expected_bytes.len) {
            const chunk = @min(3, expected_bytes.len - pos);
            try writer.interface().writeAll(expected_bytes[pos..][0..chunk]);
            pos += chunk;
        }
        try writer.interface().flush();
        try Test.expect_equal_src(written.get_len(), @as(u32, @intCast(values.len)), @src(), "ring std_writer len", .{});
        for (values, 0..) |v, i| {
            try Test.expect_equal_src(written.get(@intCast(i)), v, @src(), "ring std_writer value {d}", .{i});
        }
    }

    {
        const Ring = ListNotAllocatedAdvanced(u5, .PACKED_BITS, .RING_BUFFER);
        var buf: [4]usize = @splat(0);
        var list = Ring.from_packed_slice_set_empty(buf[0..]);
        list.set_root_cap(20);
        list.root_offset = 17;
        const values = [_]u5{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 };
        for (values) |v| list.append_one_assume_cap(v);

        var read_buffer: [2]u8 = undefined;
        var reader = list.std_reader(read_buffer[0..]);
        var actual_bytes: [values.len]u8 = undefined;
        var pos: usize = 0;
        while (pos < actual_bytes.len) {
            const chunk = @min(2, actual_bytes.len - pos);
            try reader.interface().readSliceAll(actual_bytes[pos..][0..chunk]);
            pos += chunk;
        }
        for (values, 0..) |v, i| {
            try Test.expect_equal_src(actual_bytes[i], @as(u8, @intCast(v)), @src(), "packed ring std_reader value {d}", .{i});
        }

        const RingAlloc = ListAllocatedAdvanced(u5, .PACKED_BITS, .RING_BUFFER);
        var written = RingAlloc.allocate_new(16, alloc);
        defer written.free_if_non_zero(alloc);
        written.root_offset = 13;
        var write_buffer: [3]u8 = undefined;
        var writer = written.std_writer_with_alloc(write_buffer[0..], alloc, .GROW_BY_100_PERCENT);
        pos = 0;
        while (pos < values.len) {
            const chunk = @min(2, values.len - pos);
            var chunk_bytes: [2]u8 = undefined;
            for (0..chunk) |i| chunk_bytes[i] = @intCast(values[pos + i]);
            try writer.interface().writeAll(chunk_bytes[0..chunk]);
            pos += chunk;
        }
        try writer.interface().flush();
        try Test.expect_equal_src(written.get_len(), @as(u32, @intCast(values.len)), @src(), "packed ring std_writer len", .{});
        for (values, 0..) |v, i| {
            try Test.expect_equal_src(written.get(@intCast(i)), v, @src(), "packed ring std_writer value {d}", .{i});
        }
    }
}

test "ListSlice -> memset_cap writes beyond the current length" {
    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    var buf: [8]u32 = @splat(0);
    var list = L.from_slice_set_empty(buf[0..]);
    list.set_len_unchecked(3);
    list.set(0, 1);
    list.set(1, 2);
    list.set(2, 3);
    list.memset_cap(7);
    try Test.expect_equal_src(list.get_len(), 3, @src(), "serial memset_cap keeps len", .{});
    try expectListEqual(L, list, &.{ 7, 7, 7 }, @src(), "serial memset_cap within len", .{});
    list.set_len_to_cap();
    try expectListEqual(L, list, &.{ 7, 7, 7, 7, 7, 7, 7, 7 }, @src(), "serial memset_cap entire cap", .{});

    const R = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .RING_BUFFER);
    var rbuf: [8]u32 = @splat(0);
    var ring = R.from_slice_set_empty(rbuf[0..]);
    ring.root_offset = 6;
    ring.set_len_unchecked(2);
    ring.set(0, 1);
    ring.set(1, 2);
    ring.memset_cap(9);
    try Test.expect_equal_src(ring.get_len(), 2, @src(), "ring memset_cap keeps len", .{});
    try expectListEqual(R, ring, &.{ 9, 9 }, @src(), "ring memset_cap within len", .{});
    ring.set_len_to_cap();
    try expectListEqual(R, ring, &.{ 9, 9, 9, 9, 9, 9, 9, 9 }, @src(), "ring memset_cap entire cap", .{});

    const Item = struct { a: u32, b: u16 };
    const S = ListNotAllocatedAdvanced(Item, .SPLIT_FIELDS, .SERIAL_INDEXES);
    var sbuf: [8]Item = undefined;
    var split = S.from_slice_set_empty(sbuf[0..]);
    split.set_len_unchecked(2);
    split.memset_field_cap(.a, 0xAAAA);
    split.set_len_to_cap();
    for (0..8) |i| {
        try Test.expect_equal_src(split.get(@intCast(i)).a, @as(u32, 0xAAAA), @src(), "split memset_field_cap a {d}", .{i});
    }
}

test "ListSlice -> packed bits capacity rounds to whole backing blocks" {
    @setEvalBranchQuota(200_000);
    const alloc = std.testing.allocator;

    {
        // `u2` and `u4` have integral elements-per-block; `bool` covers `u1`.
        const L = ListAllocatedAdvanced(u2, .PACKED_BITS, .SERIAL_INDEXES);
        const epb = L.IMPL.BACKING_BITS / L.IMPL.BITS;
        var list = L.allocate_new(41, alloc);
        defer list.free_if_non_zero(alloc);
        try Test.expect_equal_src(list.get_cap(), @as(u32, @intCast(((41 + epb - 1) / epb) * epb)), @src(), "u2 allocate_new rounded cap", .{});
        try Test.expect_equal_src(list.get_cap() % epb, 0, @src(), "u2 allocate_new cap multiple", .{});

        list.resize_capacity_exact(17, alloc);
        try Test.expect_equal_src(list.get_cap(), @as(u32, @intCast(((17 + epb - 1) / epb) * epb)), @src(), "u2 resize exact rounded cap", .{});

        list.resize_capacity_exact(200, alloc);
        try Test.expect_equal_src(list.get_cap(), @as(u32, @intCast(((200 + epb - 1) / epb) * epb)), @src(), "u2 grow exact rounded cap", .{});
        try Test.expect_equal_src(list.get_cap() % epb, 0, @src(), "u2 grow cap multiple", .{});
    }

    {
        const L = ListAllocatedAdvanced(u4, .PACKED_BITS, .RING_BUFFER);
        const epb = L.IMPL.BACKING_BITS / L.IMPL.BITS;
        var list = L.allocate_new_set_len(9, alloc);
        defer list.free_if_non_zero(alloc);
        try Test.expect_equal_src(list.get_len(), 9, @src(), "u4 allocate_new_set_len len", .{});
        try Test.expect_equal_src(list.get_cap(), @as(u32, @intCast(((9 + epb - 1) / epb) * epb)), @src(), "u4 allocate_new_set_len rounded cap", .{});
    }

    {
        const L = ListAllocatedAdvanced(bool, .PACKED_BITS, .RING_BUFFER);
        const epb = L.IMPL.BACKING_BITS / L.IMPL.BITS;
        var list = L.allocate_new(5, alloc);
        defer list.free_if_non_zero(alloc);
        try Test.expect_equal_src(list.get_cap(), @as(u32, @intCast(epb)), @src(), "bool allocate_new rounded cap", .{});
    }
}

test "ListSlice -> packed bits blockwise moves" {
    @setEvalBranchQuota(500_000);
    const CAP: usize = 128;
    const Model = ListNotAllocatedAdvanced(u2, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const PackedSerial = ListNotAllocatedAdvanced(u2, .PACKED_BITS, .SERIAL_INDEXES);
    const PackedRing = ListNotAllocatedAdvanced(u2, .PACKED_BITS, .RING_BUFFER);
    const epb = PackedSerial.IMPL.BACKING_BITS / PackedSerial.IMPL.BITS;
    try Test.expect_equal_src(CAP % epb, 0, @src(), "packed blockwise test capacity", .{});

    const Case = struct { old_start: u32, old_end: u32, new_start: u32 };
    const cases = [_]Case{
        .{ .old_start = 5, .old_end = 37, .new_start = 37 },
        .{ .old_start = 5, .old_end = 69, .new_start = 37 },
        .{ .old_start = 32, .old_end = 96, .new_start = 64 },
        .{ .old_start = 37, .old_end = 69, .new_start = 5 },
        .{ .old_start = 37, .old_end = 101, .new_start = 5 },
        .{ .old_start = 64, .old_end = 128, .new_start = 32 },
    };

    var model_buf: [CAP]u2 = undefined;
    var serial_blocks: [CAP * @bitSizeOf(u2) / @bitSizeOf(usize)]usize = @splat(0);
    var ring_blocks: [CAP * @bitSizeOf(u2) / @bitSizeOf(usize)]usize = @splat(0);
    var model = Model.from_slice_set_empty(model_buf[0..]);
    var serial = PackedSerial.from_packed_slice_set_empty(serial_blocks[0..]);
    var ring = PackedRing.from_packed_slice_set_empty(ring_blocks[0..]);
    try Test.expect_equal_src(serial.get_cap(), @as(u32, CAP), @src(), "packed blockwise serial cap", .{});
    try Test.expect_equal_src(ring.get_cap(), @as(u32, CAP), @src(), "packed blockwise ring cap", .{});
    ring.root_offset = 101;

    for (cases) |case| {
        model.set_len_to_cap();
        serial.set_len_to_cap();
        ring.set_len_to_cap();
        for (0..CAP) |i| {
            const v: u2 = @intCast(i % 4);
            model.set(@intCast(i), v);
            serial.set(@intCast(i), v);
            ring.set(@intCast(i), v);
        }
        try expectListsEqual(Model, PackedSerial, model, serial, @src(), "packed blockwise setup serial", .{});
        try expectListsEqual(Model, PackedRing, model, ring, @src(), "packed blockwise setup ring", .{});

        if (case.new_start > case.old_start) {
            model.move_block_right_overwrite(case.old_start, case.old_end, case.new_start);
            serial.move_block_right_overwrite(case.old_start, case.old_end, case.new_start);
            ring.move_block_right_overwrite(case.old_start, case.old_end, case.new_start);
        } else {
            model.move_block_left_overwrite(case.old_start, case.old_end, case.new_start);
            serial.move_block_left_overwrite(case.old_start, case.old_end, case.new_start);
            ring.move_block_left_overwrite(case.old_start, case.old_end, case.new_start);
        }

        try expectListsEqual(Model, PackedSerial, model, serial, @src(), "packed blockwise serial move", .{});
        try expectListsEqual(Model, PackedRing, model, ring, @src(), "packed blockwise ring move", .{});
    }
}

test "ListSlice -> GAP_BUFFER basic (all field layouts)" {
    {
        const L = ListAllocatedAdvanced(u32, .WHOLE_STRUCTS, .GAP_BUFFER);
        var list = L.allocate_new(8, std.testing.allocator);
        defer list.free(std.testing.allocator);
        for (0..5) |i| list.append_one(@intCast(i + 1), std.testing.allocator);
        try expectListEqual(L, list, &.{ 1, 2, 3, 4, 5 }, @src(), "gap whole append", .{});
        list.insert_one(2, 99, std.testing.allocator);
        try expectListEqual(L, list, &.{ 1, 2, 99, 3, 4, 5 }, @src(), "gap whole insert", .{});
        _ = list.remove_one(0);
        try expectListEqual(L, list, &.{ 2, 99, 3, 4, 5 }, @src(), "gap whole remove", .{});
        list.prepend_one(7, std.testing.allocator);
        try expectListEqual(L, list, &.{ 7, 2, 99, 3, 4, 5 }, @src(), "gap whole prepend", .{});
        list.delete_range(1, 3);
        try expectListEqual(L, list, &.{ 7, 3, 4, 5 }, @src(), "gap whole delete range", .{});
        _ = list.swap_remove_one(1);
        try Test.expect_equal_src(list.get_len(), 3, @src(), "gap whole swap remove len", .{});
    }
    {
        const Item = struct { a: u32, b: u16, c: u8 };
        const L = ListNotAllocatedAdvanced(Item, .SPLIT_FIELDS, .GAP_BUFFER);
        const P = L.IMPL.HEADER_UNITS;
        var buf: [16 + P]Item = undefined;
        var list = L.from_slice_with_header_set_empty(buf[0..], 16);
        for (0..6) |i| list.append_one_assume_cap(.{ .a = @intCast(i + 1), .b = @intCast(i + 10), .c = @intCast(i) });
        try Test.expect_equal_src(list.get(2).a, 3, @src(), "gap split get a", .{});
        try Test.expect_equal_src(list.get(2).b, 12, @src(), "gap split get b", .{});
        list.insert_one_assume_cap(1, .{ .a = 99, .b = 98, .c = 97 });
        try Test.expect_equal_src(list.get(1).a, 99, @src(), "gap split insert a", .{});
        try Test.expect_equal_src(list.get(2).a, 2, @src(), "gap split insert shifted", .{});
        _ = list.remove_one(1);
        try Test.expect_equal_src(list.get(1).a, 2, @src(), "gap split remove", .{});
    }
    {
        const PackedItem = packed struct { a: u3, b: u2, c: u1 };
        const L = ListNotAllocatedAdvanced(PackedItem, .PACKED_BITS, .GAP_BUFFER);
        const P = L.IMPL.HEADER_UNITS;
        const BLOCKS = (20 * @bitSizeOf(PackedItem) + @bitSizeOf(L.IMPL.BACKING_INT) - 1) / @bitSizeOf(L.IMPL.BACKING_INT);
        var buf: [BLOCKS + P]L.IMPL.BACKING_INT = @splat(0);
        var list = L.from_packed_slice_with_header_set_empty(buf[0..], 20);
        for (0..10) |i| list.append_one_assume_cap(.{ .a = @intCast(i % 8), .b = @intCast(i % 4), .c = @intCast(i % 2) });
        try Test.expect_equal_src(list.get(3).a, 3, @src(), "gap packed get a", .{});
        try Test.expect_equal_src(list.get(3).b, 3, @src(), "gap packed get b", .{});
        list.insert_one_assume_cap(2, .{ .a = 7, .b = 3, .c = 1 });
        try Test.expect_equal_src(list.get(2).a, 7, @src(), "gap packed insert", .{});
        try Test.expect_equal_src(list.get(3).a, 2, @src(), "gap packed insert shifted", .{});
        _ = list.remove_one(2);
        try Test.expect_equal_src(list.get(2).a, 2, @src(), "gap packed remove", .{});
    }
}

test "ListSlice -> GAP_BUFFER owned-not-allocated capacity changes" {
    {
        const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .GAP_BUFFER);
        const P = L.IMPL.HEADER_UNITS;
        var buf: [32 + P]u32 = undefined;
        var list = L.from_slice_with_header_set_empty(buf[0..], 16);
        for (0..6) |i| list.append_one_assume_cap(@intCast(i + 1));
        try expectListEqual(L, list, &.{ 1, 2, 3, 4, 5, 6 }, @src(), "gap nalloc setup", .{});
        list.set_root_cap(8);
        try expectListEqual(L, list, &.{ 1, 2, 3, 4, 5, 6 }, @src(), "gap nalloc grow", .{});
        list.append_one_assume_cap(7);
        list.append_one_assume_cap(8);
        try expectListEqual(L, list, &.{ 1, 2, 3, 4, 5, 6, 7, 8 }, @src(), "gap nalloc append", .{});
        list.decr_root_cap(3);
        try expectListEqual(L, list, &.{ 1, 2, 3, 4, 5 }, @src(), "gap nalloc shrink truncates", .{});
        list.incr_root_cap(2);
        list.append_one_assume_cap(6);
        try expectListEqual(L, list, &.{ 1, 2, 3, 4, 5, 6 }, @src(), "gap nalloc grow again", .{});
    }
    {
        const Item = struct { a: u32, b: u16, c: u8 };
        const L = ListNotAllocatedAdvanced(Item, .SPLIT_FIELDS, .GAP_BUFFER);
        const P = L.IMPL.HEADER_UNITS;
        var buf: [40 + P]Item = undefined;
        var list = L.from_slice_with_header_set_empty(buf[0..], 32);
        for (0..6) |i| list.append_one_assume_cap(.{ .a = @intCast(i + 1), .b = @intCast(i + 11), .c = @intCast(i) });
        list.set_root_cap(16);
        try Test.expect_equal_src(list.get(5).a, 6, @src(), "gap split nalloc grow a", .{});
        try Test.expect_equal_src(list.get(5).b, 16, @src(), "gap split nalloc grow b", .{});
        list.decr_root_cap(4);
        try Test.expect_equal_src(list.get_len(), 6, @src(), "gap split nalloc shrink len", .{});
        try Test.expect_equal_src(list.get(5).c, 5, @src(), "gap split nalloc shrink c", .{});
    }
    {
        const Item = packed struct { a: u3, b: u2, c: u1 };
        const L = ListNotAllocatedAdvanced(Item, .PACKED_BITS, .GAP_BUFFER);
        const P = L.IMPL.HEADER_UNITS;
        const BITS = @bitSizeOf(Item);
        const BB = @bitSizeOf(L.IMPL.BACKING_INT);
        const BLOCKS = (80 * BITS + BB - 1) / BB;
        var buf: [BLOCKS + P]L.IMPL.BACKING_INT = @splat(0);
        var list = L.from_packed_slice_with_header_set_empty(buf[0..], 80);
        for (0..10) |i| list.append_one_assume_cap(.{ .a = @intCast(i % 8), .b = @intCast(i % 4), .c = @intCast(i % 2) });
        list.set_root_cap(40);
        try Test.expect_equal_src(list.get(9).a, 1, @src(), "gap packed nalloc grow a", .{});
        try Test.expect_equal_src(list.get(9).b, 1, @src(), "gap packed nalloc grow b", .{});
        list.decr_root_cap(30);
        try Test.expect_equal_src(list.get_len(), 10, @src(), "gap packed nalloc shrink len", .{});
        try Test.expect_equal_src(list.get(9).c, 1, @src(), "gap packed nalloc shrink c", .{});
    }
}

test "ListSlice -> GAP_BUFFER referenced mutable views and split slices" {
    const L = ListAllocatedAdvanced(u32, .WHOLE_STRUCTS, .GAP_BUFFER);
    const alloc = std.testing.allocator;
    var list = L.allocate_new(16, alloc);
    defer list.free(std.testing.allocator);
    for (0..8) |i| list.append_one(@intCast(i + 1), alloc);
    var view = list.slice(2, 6);
    try expectListEqual(L, list, &.{ 1, 2, 3, 4, 5, 6, 7, 8 }, @src(), "gap view setup", .{});
    view.set(0, 99);
    try Test.expect_equal_src(list.get(2), 99, @src(), "gap view set visible to owner", .{});
    view.reverse();
    try expectListEqual(L, list, &.{ 1, 2, 6, 5, 4, 99, 7, 8 }, @src(), "gap view reverse", .{});
    const gs_before = L.IMPL.header(list).gap_start;
    const ge_before = L.IMPL.header(list).gap_end;
    view.move_block_left_overwrite(1, 3, 0);
    try expectListEqual(L, list, &.{ 1, 2, 5, 4, 4, 99, 7, 8 }, @src(), "gap view move block", .{});
    try Test.expect_equal_src(L.IMPL.header(list).gap_start, gs_before, @src(), "gap view leaves gap_start", .{});
    try Test.expect_equal_src(L.IMPL.header(list).gap_end, ge_before, @src(), "gap view leaves gap_end", .{});

    // The whole-struct 2-run API is available for wholegap and must be in order.
    const split = list.zig_split_slices_in_order(0, list.get_len());
    var rebuilt: [8]u32 = undefined;
    var n: usize = 0;
    for (split[0]) |v| {
        rebuilt[n] = v;
        n += 1;
    }
    for (split[1]) |v| {
        rebuilt[n] = v;
        n += 1;
    }
    try Test.expect_equal_src(n, 8, @src(), "gap split slices count", .{});
    const expected_split = [_]u32{ 1, 2, 5, 4, 4, 99, 7, 8 };
    for (rebuilt[0..8], expected_split, 0..) |v, e, i| {
        try Test.expect_equal_src(v, e, @src(), "gap split slices order {d}", .{i});
    }
}

test "ListSlice -> GAP_BUFFER swap delete preserves multiset (single and range)" {
    const L = ListAllocatedAdvanced(u32, .WHOLE_STRUCTS, .GAP_BUFFER);
    const alloc = std.testing.allocator;
    var list = L.allocate_new(16, alloc);
    defer list.free(std.testing.allocator);
    for (0..10) |i| list.append_one(@intCast(i), alloc);
    // Move the gap to the middle without changing contents: insert then remove.
    list.insert_one(2, 999, alloc);
    _ = list.remove_one(2);
    try expectListEqual(L, list, &.{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 }, @src(), "gap swap setup", .{});

    const removed = list.swap_remove_one(4);
    try Test.expect_equal_src(removed, 4, @src(), "gap swap single removed", .{});
    try Test.expect_equal_src(list.get_len(), 9, @src(), "gap swap single len", .{});
    var counts: [16]u8 = @splat(0);
    for (0..list.get_len()) |i| counts[list.get(@intCast(i))] += 1;
    for (0..10) |v| {
        if (v == 4) continue;
        try Test.expect_equal_src(counts[v], 1, @src(), "gap swap single multiset {d}", .{v});
    }

    // Rebuild and force the tier-3 same-side source path: gap after 2 elements,
    // delete a range in B longer than the whole A run.
    var list2 = L.allocate_new(16, alloc);
    defer list2.free(std.testing.allocator);
    for (0..10) |i| list2.append_one(@intCast(i), alloc);
    list2.insert_one(2, 999, alloc);
    _ = list2.remove_one(2);
    list2.swap_delete_count(3, 5);
    try Test.expect_equal_src(list2.get_len(), 5, @src(), "gap swap range len", .{});
    var counts2: [16]u8 = @splat(0);
    for (0..list2.get_len()) |i| counts2[list2.get(@intCast(i))] += 1;
    const kept = [_]u32{ 0, 1, 2, 8, 9 };
    for (kept) |v| try Test.expect_equal_src(counts2[v], 1, @src(), "gap swap range kept {d}", .{v});
    for (3..8) |v| try Test.expect_equal_src(counts2[v], 0, @src(), "gap swap range removed {d}", .{v});
}

test "ListSlice -> std reader/writer with GAP_BUFFER" {
    const alloc = std.testing.allocator;
    const values = [_]u32{ 0x01020304, 0x11121314, 0x21222324, 0x31323334, 0x41424344, 0x51525354 };

    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .GAP_BUFFER);
    const P = L.IMPL.HEADER_UNITS;
    var buf: [16 + P]u32 = undefined;
    var list = L.from_slice_with_header_set_empty(buf[0..], 16);
    for (values) |v| list.append_one_assume_cap(v);

    var expected_bytes: [values.len * @sizeOf(u32)]u8 = undefined;
    for (values, 0..) |v, i| {
        const bytes: [@sizeOf(u32)]u8 = @bitCast(v);
        @memcpy(expected_bytes[i * @sizeOf(u32) ..][0..@sizeOf(u32)], bytes[0..]);
    }

    var read_buffer: [3]u8 = undefined;
    var reader = list.std_reader(read_buffer[0..]);
    var actual_bytes: [expected_bytes.len]u8 = undefined;
    var pos: usize = 0;
    while (pos < actual_bytes.len) {
        const chunk = @min(3, actual_bytes.len - pos);
        try reader.interface().readSliceAll(actual_bytes[pos..][0..chunk]);
        pos += chunk;
    }
    try Test.expect_slices_equal_t_src(u8, expected_bytes[0..], actual_bytes[0..], @src(), "gap std_reader partial bytes", .{});

    const LAlloc = ListAllocatedAdvanced(u32, .WHOLE_STRUCTS, .GAP_BUFFER);
    var written = LAlloc.allocate_new(4, alloc);
    defer written.free_if_non_zero(alloc);
    var write_buffer: [5]u8 = undefined;
    var writer = written.std_writer_with_alloc(write_buffer[0..], alloc, .GROW_BY_100_PERCENT);
    pos = 0;
    while (pos < expected_bytes.len) {
        const chunk = @min(3, expected_bytes.len - pos);
        try writer.interface().writeAll(expected_bytes[pos..][0..chunk]);
        pos += chunk;
    }
    try writer.interface().flush();
    try Test.expect_equal_src(written.get_len(), @as(u32, @intCast(values.len)), @src(), "gap std_writer len", .{});
    for (values, 0..) |v, i| {
        try Test.expect_equal_src(written.get(@intCast(i)), v, @src(), "gap std_writer value {d}", .{i});
    }
}

test "ListSlice -> GAP_BUFFER u8 header alignment, set_len, and reference metadata" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .GAP_BUFFER);
    const P = L.IMPL.HEADER_UNITS;
    var buf: [64 + P]u8 = undefined;
    var list = L.from_slice_with_header_set_empty(buf[0..], 64);
    for (0..10) |i| list.append_one_assume_cap(@intCast(0xA0 + i));
    list.insert_one_assume_cap(3, 0xEE);
    _ = list.remove_one(3);
    try Test.expect_equal_src(list.get(0), 0xA0, @src(), "gap u8 first", .{});
    try Test.expect_equal_src(list.get(9), 0xA9, @src(), "gap u8 last", .{});
    list.set_len(15);
    try Test.expect_equal_src(list.get_len(), 15, @src(), "gap u8 set_len grow", .{});
    list.set_len(4);
    try Test.expect_equal_src(list.get_len(), 4, @src(), "gap u8 set_len shrink", .{});
    try Test.expect_equal_src(list.get(3), 0xA3, @src(), "gap u8 shrink keeps prefix", .{});

    var view = list.slice(1, 3);
    view.set(0, 0x11);
    try Test.expect_equal_src(list.get(1), 0x11, @src(), "gap u8 reference set", .{});
    view.set_len(1);
    try Test.expect_equal_src(view.get_len(), 1, @src(), "gap u8 reference set_len", .{});
    try Test.expect_equal_src(list.get_len(), 4, @src(), "gap u8 reference len isolated", .{});
    view.clear();
    try Test.expect_equal_src(view.get_len(), 0, @src(), "gap u8 reference clear", .{});
    try Test.expect_equal_src(list.get_len(), 4, @src(), "gap u8 reference clear isolated", .{});
    const cview = list.slice_const(0, list.get_len());
    try Test.expect_equal_src(cview.get(0), 0xA0, @src(), "gap u8 const view read 0", .{});
    try Test.expect_equal_src(cview.get(3), 0xA3, @src(), "gap u8 const view read 3", .{});
}

test "ListSlice -> GAP_BUFFER remove_range into a serial list" {
    const L = ListAllocatedAdvanced(u32, .WHOLE_STRUCTS, .GAP_BUFFER);
    const D = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    var dest_buf: [8]u32 = undefined;
    var dest = D.from_slice_set_empty(dest_buf[0..]);
    var list = L.allocate_new(16, std.testing.allocator);
    defer list.free(std.testing.allocator);
    for (0..8) |i| list.append_one(@intCast(i), std.testing.allocator);
    list.insert_one(3, 99, std.testing.allocator);
    _ = list.remove_one(3);
    list.remove_range(2, 5, &dest);
    try expectListEqual(D, dest, &.{ 2, 3, 4 }, @src(), "gap remove_range dest", .{});
    try expectListEqual(L, list, &.{ 0, 1, 5, 6, 7 }, @src(), "gap remove_range source", .{});
}

test "ListSlice -> GAP_BUFFER external keep_data constructors" {
    {
        const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .GAP_BUFFER);
        const P = L.IMPL.HEADER_UNITS;
        var buf: [8 + P]u32 = undefined;
        for (0..8) |i| buf[P + i] = @intCast(i + 1);
        var list = L.from_slice_with_header_keep_data(buf[0..], 8);
        try Test.expect_equal_src(list.get_len(), 8, @src(), "gap keep_data len", .{});
        try Test.expect_equal_src(list.get_cap(), 8, @src(), "gap keep_data cap", .{});
        try Test.expect_equal_src(list.get(7), 8, @src(), "gap keep_data last", .{});
        _ = list.remove_one(0);
        list.insert_one_assume_cap(0, 99);
        try Test.expect_equal_src(list.get(0), 99, @src(), "gap keep_data insert", .{});
        try Test.expect_equal_src(list.get(7), 8, @src(), "gap keep_data shifted", .{});
    }
    {
        const Item = packed struct { a: u3, b: u2, c: u1 };
        const L = ListNotAllocatedAdvanced(Item, .PACKED_BITS, .GAP_BUFFER);
        const P = L.IMPL.HEADER_UNITS;
        const BB = @bitSizeOf(L.IMPL.BACKING_INT);
        const BLOCKS = (16 * @bitSizeOf(Item) + BB - 1) / BB;
        var buf: [BLOCKS + P]L.IMPL.BACKING_INT = @splat(0);
        var list = L.from_packed_slice_with_header_keep_data(buf[0..], 16);
        list.set_len(16);
        list.set(0, .{ .a = 1, .b = 2, .c = 1 });
        list.set(1, .{ .a = 3, .b = 0, .c = 0 });
        try Test.expect_equal_src(list.get_len(), 16, @src(), "gap packed keep_data len", .{});
        try Test.expect_equal_src(list.get(0).a, 1, @src(), "gap packed keep_data a", .{});
        try Test.expect_equal_src(list.get(1).a, 3, @src(), "gap packed keep_data b", .{});
    }
}

test "ListSlice -> GAP_BUFFER randomized swap delete preserves multiset" {
    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .GAP_BUFFER);
    const P = L.IMPL.HEADER_UNITS;
    var buf: [64 + P]u32 = undefined;
    var list = L.from_slice_with_header_set_empty(buf[0..], 64);
    var rand_impl = Root.Rand.create_new_default_prng_seeded_from_num(0x13579bdf2468ace0);
    const rand = rand_impl.random();

    var iter: usize = 0;
    while (iter < 400) : (iter += 1) {
        list.clear();
        const len = rand.intRangeAtMost(usize, 1, 40);
        for (0..len) |i| list.append_one_assume_cap(@intCast(i));
        // Move the gap to a random logical position without changing contents.
        const gap_pos = rand.intRangeAtMost(usize, 0, len);
        if (gap_pos < len) {
            list.insert_one_assume_cap(@intCast(gap_pos), 1000);
            _ = list.remove_one(@intCast(gap_pos));
        } else {
            list.append_one_assume_cap(1000);
            _ = list.remove_one(@intCast(len));
        }
        try Test.expect_equal_src(list.get_len(), @as(u32, @intCast(len)), @src(), "gap rand swap len setup", .{});

        var expected: [40]u32 = undefined;
        for (0..len) |i| expected[i] = @intCast(i);
        var removed_count: usize = 1;
        if (rand.boolean()) {
            const idx = rand.intRangeAtMost(usize, 0, len - 1);
            const removed = list.swap_remove_one(@intCast(idx));
            try Test.expect_equal_src(removed, expected[idx], @src(), "gap rand swap removed", .{});
            var w: usize = idx;
            while (w + 1 < len) : (w += 1) expected[w] = expected[w + 1];
        } else {
            const s = rand.intRangeAtMost(usize, 0, len - 1);
            const c = rand.intRangeAtMost(usize, 1, len - s);
            removed_count = c;
            list.swap_delete_count(@intCast(s), @intCast(c));
            const e = s + c;
            var w: usize = s;
            var r: usize = e;
            while (r < len) : ({
                w += 1;
                r += 1;
            }) expected[w] = expected[r];
        }
        const new_len = len - removed_count;
        try Test.expect_equal_src(list.get_len(), @as(u32, @intCast(new_len)), @src(), "gap rand swap result len", .{});
        var counts: [64]u8 = @splat(0);
        for (0..list.get_len()) |i| counts[list.get(@intCast(i))] += 1;
        for (0..len) |v| {
            var expected_count: u8 = 0;
            for (expected[0..new_len]) |expected_val| {
                if (expected_val == v) expected_count += 1;
            }
            try Test.expect_equal_src(counts[v], expected_count, @src(), "gap rand swap multiset {d}", .{v});
        }
    }
}

fn testMemsetDomains(comptime layout: IndexLayout) !void {
    const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, layout);
    const P = if (layout == .GAP_BUFFER) L.IMPL.HEADER_UNITS else 0;
    var buf: [8 + P]u32 = @splat(0xCC);
    var list = if (comptime layout == .GAP_BUFFER)
        L.from_slice_with_header_set_empty(buf[0..], 8)
    else
        L.from_slice_set_empty(buf[0..]);
    if (comptime layout == .RING_BUFFER) list.root_offset = 6;
    for (0..4) |i| list.append_one_assume_cap(@intCast(i));
    if (comptime layout == .GAP_BUFFER) {
        list.insert_one_assume_cap(2, 99);
        try Test.expect_equal_src(list.remove_one(2), @as(u32, 99), @src(), "gap memset setup", .{});
    }
    list.memset_range(9, 1, 3);
    try expectListEqual(L, list, &.{ 0, 9, 9, 3 }, @src(), "memset_range logical data {s}", .{@tagName(layout)});
    // Normalize free space to the end before checking it through logical indexes.
    list.set_len_to_cap();
    list.set_len(4);
    list.memset_unused(7);
    try expectListEqual(L, list, &.{ 0, 9, 9, 3 }, @src(), "memset_unused preserves data {s}", .{@tagName(layout)});
    list.set_len_to_cap();
    try expectListEqual(L, list, &.{ 0, 9, 9, 3, 7, 7, 7, 7 }, @src(), "memset_unused initializes only free space {s}", .{@tagName(layout)});
    list.set_len(4);
    list.memset_len(4);
    list.set_len_to_cap();
    try expectListEqual(L, list, &.{ 4, 4, 4, 4, 7, 7, 7, 7 }, @src(), "memset_len leaves unused values alone {s}", .{@tagName(layout)});
    list.set_len(4);
    list.memset_cap(5);
    try Test.expect_equal_src(list.get_len(), @as(u32, 4), @src(), "memset_cap preserves len {s}", .{@tagName(layout)});
    list.set_len_to_cap();
    try expectListEqual(L, list, &.{ 5, 5, 5, 5, 5, 5, 5, 5 }, @src(), "memset_cap covers allocation {s}", .{@tagName(layout)});
}

fn testPackedMemsetDomains(comptime ELEM: type, comptime layout: IndexLayout, initial: [4]ELEM, len_val: ELEM, unused_val: ELEM) !void {
    const L = ListAllocatedAdvanced(ELEM, .PACKED_BITS, layout);
    const alloc = std.testing.allocator;
    var list = L.allocate_new(40, alloc);
    defer list.free_if_non_zero(alloc);
    if (comptime layout == .RING_BUFFER) list.root_offset = 17;
    for (initial) |v| list.append_one(v, alloc);
    if (comptime layout == .GAP_BUFFER) {
        list.insert_one(2, unused_val, alloc);
        _ = list.remove_one(2);
    }
    // Normalize free space to the end before checking it through logical indexes.
    list.set_len_to_cap();
    list.set_len(initial.len);
    list.memset_unused(unused_val);
    list.set_len_to_cap();
    const cap: usize = @intCast(list.get_cap());
    for (0..cap) |i| {
        const expected = if (i < initial.len) initial[i] else unused_val;
        try Test.expect_equal_src(list.get(@intCast(i)), expected, @src(), "packed memset_unused {s}/{s} {d}", .{ @typeName(ELEM), @tagName(layout), i });
    }
    list.set_len(initial.len);
    list.memset_len(len_val);
    list.set_len_to_cap();
    for (0..cap) |i| {
        const expected = if (i < initial.len) len_val else unused_val;
        try Test.expect_equal_src(list.get(@intCast(i)), expected, @src(), "packed memset_len {s}/{s} {d}", .{ @typeName(ELEM), @tagName(layout), i });
    }
    list.set_len(initial.len);
    list.memset_cap(len_val);
    try Test.expect_equal_src(list.get_len(), @as(u32, initial.len), @src(), "packed memset_cap len {s}/{s}", .{ @typeName(ELEM), @tagName(layout) });
    list.set_len_to_cap();
    for (0..cap) |i| try Test.expect_equal_src(list.get(@intCast(i)), len_val, @src(), "packed memset_cap {s}/{s} {d}", .{ @typeName(ELEM), @tagName(layout), i });
}

test "ListSlice -> memset data, unused, and capacity domains" {
    try testMemsetDomains(.SERIAL_INDEXES);
    try testMemsetDomains(.RING_BUFFER);
    try testMemsetDomains(.GAP_BUFFER);
    try testPackedMemsetDomains(u5, .SERIAL_INDEXES, .{ 0, 1, 2, 3 }, 1, 30);
    try testPackedMemsetDomains(u5, .RING_BUFFER, .{ 0, 1, 2, 3 }, 1, 30);
    try testPackedMemsetDomains(u5, .GAP_BUFFER, .{ 0, 1, 2, 3 }, 1, 30);
    try testPackedMemsetDomains(bool, .SERIAL_INDEXES, .{ false, true, false, true }, true, false);
    try testPackedMemsetDomains(bool, .RING_BUFFER, .{ false, true, false, true }, true, false);
    try testPackedMemsetDomains(bool, .GAP_BUFFER, .{ false, true, false, true }, true, false);
}

test "ListSlice -> zero capacity never accesses backing headers" {
    inline for (.{ IndexLayout.SERIAL_INDEXES, IndexLayout.RING_BUFFER, IndexLayout.GAP_BUFFER }) |layout| {
        const L = ListAllocatedAdvanced(u32, .WHOLE_STRUCTS, layout);
        const alloc = std.testing.allocator;
        var list = L.allocate_new_set_len(0, alloc);
        defer list.free_if_non_zero(alloc);
        try Test.expect_equal_src(list.get_cap(), @as(u32, 0), @src(), "zero init cap {s}", .{@tagName(layout)});
        try Test.expect_equal_src(list.get_len(), @as(u32, 0), @src(), "zero init len {s}", .{@tagName(layout)});
        list.set_len_unchecked(0);
        list.memset_cap(1);
        list.memset_unused(1);
        list.clear();
        try Test.expect_equal_src(list.get_len(), @as(u32, 0), @src(), "zero init remains empty {s}", .{@tagName(layout)});
    }
    {
        const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .GAP_BUFFER);
        const P = L.IMPL.HEADER_UNITS;
        var buf: [8 + P]u32 = @splat(0);
        var list = L.from_slice_with_header_set_empty(buf[0..], 8);
        for (0..4) |i| list.append_one_assume_cap(@intCast(i));
        list.set_root_cap(0);
        try Test.expect_equal_src(list.get_cap(), @as(u32, 0), @src(), "gap fixed shrink to zero cap", .{});
        try Test.expect_equal_src(list.get_len(), @as(u32, 0), @src(), "gap fixed shrink to zero len", .{});
        list.memset_cap(1);
        list.memset_unused(1);
    }
}

test "ListSlice -> generic header backing constructors" {
    const alloc = std.testing.allocator;
    {
        const L = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .GAP_BUFFER);
        const C = SliceImmutableAdvanced(u32, .WHOLE_STRUCTS, .GAP_BUFFER);
        const P = L.IMPL.HEADER_UNITS;
        var buf: [P + 10]u32 = @splat(0);
        for (0..4) |i| buf[P + i] = @intCast(i + 11);
        const list = L.from_slice_with_header_keep_data(buf[0..], 4);
        try expectListEqual(L, list, &.{ 11, 12, 13, 14 }, @src(), "header keep_data", .{});
        try Test.expect_equal_src(L.IMPL.header(list).total_len, @as(u32, 4), @src(), "header keep_data total_len", .{});
        const const_view = C.from_slice_with_header_const_keep_data(buf[0..], 4);
        for (0..4) |i| try Test.expect_equal_src(const_view.get(@intCast(i)), @as(u32, @intCast(i + 11)), @src(), "header const keep_data {d}", .{i});

        var empty = L.from_slice_with_header_set_empty(buf[0..], 6);
        try Test.expect_equal_src(empty.get_cap(), @as(u32, 6), @src(), "header set_empty cap with trailing bytes", .{});
        for (0..6) |i| empty.append_one_assume_cap(@intCast(i));
        try Test.expect_equal_src(L.IMPL.header(empty).total_len, @as(u32, 6), @src(), "header set_empty total_len", .{});
    }
    {
        const L = ListNotAllocatedAdvanced(u5, .PACKED_BITS, .GAP_BUFFER);
        const C = SliceImmutableAdvanced(u5, .PACKED_BITS, .GAP_BUFFER);
        const P = L.IMPL.HEADER_UNITS;
        var buf: [P + 3]L.IMPL.BACKING_INT = @splat(0);
        var list = L.from_packed_slice_with_header_set_empty(buf[0..], 20);
        for (0..20) |i| list.append_one_assume_cap(@intCast(i % 32));
        for (0..20) |i| try Test.expect_equal_src(list.get(@intCast(i)), @as(u5, @intCast(i % 32)), @src(), "packed header values {d}", .{i});
        const const_view = C.from_packed_slice_with_header_const_keep_data(buf[0..], 20);
        try Test.expect_equal_src(const_view.get(19), @as(u5, 19), @src(), "packed const header initialized", .{});
    }
    {
        const L = ListAllocatedAdvanced(u32, .WHOLE_STRUCTS, .GAP_BUFFER);
        const units = L.IMPL.total_allocation_units(8);
        const mem = try alloc.alloc(u32, units);
        var list = L.from_allocated_slice_with_header_set_empty(mem, 8, {});
        defer list.free_if_non_zero(alloc);
        for (0..8) |i| list.append_one_assume_cap(@intCast(i));
        try expectListEqual(L, list, &.{ 0, 1, 2, 3, 4, 5, 6, 7 }, @src(), "allocated header backing", .{});
    }
}

test "ListSlice -> small IDX packed and ring arithmetic" {
    const L = ListSlice(.{ .ELEM = u3, .IDX = u8, .FIELD_LAYOUT = .PACKED_BITS, .INDEX_LAYOUT = .RING_BUFFER, .OWNERSHIP = .OWNED_NOT_ALLOCATED, .ALLOC_SOURCE = .PASSED_ALLOCATOR_INTERFACE });
    var blocks: [11]L.IMPL.BACKING_INT = @splat(0);
    var list = L.from_packed_slice_set_empty(blocks[0..]);
    list.set_root_cap(200);
    list.root_offset = 150;
    var expected: [200]u3 = undefined;
    for (0..199) |i| {
        expected[i] = @intCast(i % 8);
        list.append_one_assume_cap(expected[i]);
    }
    for (0..199) |i| try Test.expect_equal_src(list.get(@intCast(i)), expected[i], @src(), "small IDX packed ring initial {d}", .{i});
    list.prepend_one_assume_cap(7);
    for (0..199) |i| expected[i + 1] = @intCast(i % 8);
    expected[0] = 7;
    for (0..200) |i| try Test.expect_equal_src(list.get(@intCast(i)), expected[i], @src(), "small IDX ring prepend {d}", .{i});
    _ = list.remove_one(150);
    for (150..199) |i| expected[i] = expected[i + 1];
    list.insert_one_assume_cap(100, 3);
    var i: usize = 199;
    while (i > 100) : (i -= 1) expected[i] = expected[i - 1];
    expected[100] = 3;
    for (0..200) |j| try Test.expect_equal_src(list.get(@intCast(j)), expected[j], @src(), "small IDX ring edits {d}", .{j});

    const G = ListSlice(.{ .ELEM = u3, .IDX = u8, .FIELD_LAYOUT = .PACKED_BITS, .INDEX_LAYOUT = .GAP_BUFFER, .OWNERSHIP = .OWNED_NOT_ALLOCATED, .ALLOC_SOURCE = .PASSED_ALLOCATOR_INTERFACE });
    const P = G.IMPL.HEADER_UNITS;
    var gap_blocks: [11 + P]G.IMPL.BACKING_INT = @splat(0);
    var gap = G.from_packed_slice_with_header_set_empty(gap_blocks[0..], 200);
    for (0..150) |j| gap.append_one_assume_cap(@intCast(j % 8));
    gap.insert_one_assume_cap(100, 5);
    for (0..151) |j| {
        const want: u3 = if (j < 100) @intCast(j % 8) else if (j == 100) 5 else @intCast((j - 1) % 8);
        try Test.expect_equal_src(gap.get(@intCast(j)), want, @src(), "small IDX packed gap {d}", .{j});
    }
}

fn testGapOverlappingCopy(comptime ELEM: type, comptime layout: FieldLayout, values: [6]ELEM) !void {
    const L = ListAllocatedAdvanced(ELEM, layout, .GAP_BUFFER);
    const alloc = std.testing.allocator;
    var list = L.allocate_new(8, alloc);
    defer list.free_if_non_zero(alloc);
    for (values) |v| list.append_one(v, alloc);
    list.insert_one_assume_cap(2, values[0]);
    _ = list.remove_one(2);
    list.copy_self_range_to_dest_range(0, 4, &list, 1);
    try expectListEqual(L, list, &.{ values[0], values[0], values[1], values[2], values[3], values[5] }, @src(), "gap overlapping copy {s}/{s}", .{ @typeName(ELEM), @tagName(layout) });
}

test "ListSlice -> overlapping and split-field copies" {
    const Split = struct { a: u32, b: u16 };
    const Packed = packed struct { a: u3, b: u2, c: u1 };
    try testGapOverlappingCopy(u32, .WHOLE_STRUCTS, .{ 0, 1, 2, 3, 4, 5 });
    try testGapOverlappingCopy(Split, .SPLIT_FIELDS, .{ .{ .a = 0, .b = 10 }, .{ .a = 1, .b = 11 }, .{ .a = 2, .b = 12 }, .{ .a = 3, .b = 13 }, .{ .a = 4, .b = 14 }, .{ .a = 5, .b = 15 } });
    try testGapOverlappingCopy(Packed, .PACKED_BITS, .{ .{ .a = 0, .b = 0, .c = 0 }, .{ .a = 1, .b = 1, .c = 1 }, .{ .a = 2, .b = 2, .c = 0 }, .{ .a = 3, .b = 3, .c = 1 }, .{ .a = 4, .b = 0, .c = 0 }, .{ .a = 5, .b = 1, .c = 1 } });
    {
        const L = ListNotAllocatedAdvanced(Split, .SPLIT_FIELDS, .SERIAL_INDEXES);
        const values = [_]Split{ .{ .a = 1, .b = 2 }, .{ .a = 3, .b = 4 }, .{ .a = 5, .b = 6 } };
        var src_buf: [3]Split = undefined;
        var dst_buf: [5]Split = undefined;
        var src = L.from_slice_set_empty(src_buf[0..]);
        for (values) |v| src.append_one_assume_cap(v);
        var dst = L.from_slice_set_empty(dst_buf[0..]);
        dst.set_len_unchecked(5);
        src.copy_entire_self_to_dest_range(&dst, 1);
        for (0..3) |i| {
            try Test.expect_equal_src(dst.get(@intCast(i + 1)), values[i], @src(), "serial split copy {d}", .{i});
        }
    }
}

test "ListSlice -> ring shorter-side ordered edits" {
    const CAP = 24;
    const R = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .RING_BUFFER);
    const S = ListNotAllocatedAdvanced(u32, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    var ring_buf: [CAP]u32 = undefined;
    var model_buf: [CAP]u32 = undefined;
    var ring = R.from_slice_set_empty(ring_buf[0..]);
    var model = S.from_slice_set_empty(model_buf[0..]);
    for (1..11) |idx| {
        ring.clear();
        model.clear();
        ring.root_offset = CAP - 5;
        for (0..12) |i| {
            ring.append_one_assume_cap(@intCast(i));
            model.append_one_assume_cap(@intCast(i));
        }
        ring.insert_many_assume_cap(@intCast(idx), model.slice_const(0, 2));
        const expected_len = 14;
        try Test.expect_equal_src(ring.get_len(), @as(u32, expected_len), @src(), "ring insert len {d}", .{idx});
        for (0..expected_len) |i| {
            const expected: u32 = if (i < idx) @intCast(i) else if (i < idx + 2) @intCast(i - idx) else @intCast(i - 2);
            try Test.expect_equal_src(ring.get(@intCast(i)), expected, @src(), "ring insert idx {d} elem {d}", .{ idx, i });
        }
    }
    for (1..9) |start| {
        const max_count = @min(4, 12 - start);
        for (1..max_count + 1) |count| {
            ring.clear();
            ring.root_offset = CAP - 5;
            for (0..12) |i| ring.append_one_assume_cap(@intCast(i));
            ring.delete_count(@intCast(start), @intCast(count));
            const expected_len = 12 - count;
            try Test.expect_equal_src(ring.get_len(), @as(u32, @intCast(expected_len)), @src(), "ring delete len {d}/{d}", .{ start, count });
            for (0..expected_len) |i| {
                const expected: u32 = if (i < start) @intCast(i) else @intCast(i + count);
                try Test.expect_equal_src(ring.get(@intCast(i)), expected, @src(), "ring delete {d}/{d} elem {d}", .{ start, count, i });
            }
        }
    }
}
