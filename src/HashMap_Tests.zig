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
const SwissTable = @import("./HashMap_SwissTable.zig");
const Root = @import("./_root.zig");
const AllocModule = Root.Allocator;
const AllocSource = AllocModule.AllocSource;
const PointerModule = Root.Pointer;
const PointerSource = PointerModule.PointerSource;
const PowerOf2 = Root.Math.PowerOf2;

/// A compliant allocator whose pointer source is a `.STATIC_RESOLVER`. Handles
/// are `u32` offsets into a static buffer, so the map cannot store plain native
/// pointers and has to go through the resolver-backed wrapper surface.
const HASH_MAP_RESOLVER_HEAP_SIZE = 64 * 1_024;
var hash_map_resolver_heap: [HASH_MAP_RESOLVER_HEAP_SIZE]u8 align(64) = undefined;

fn hashMapResolverResolve(local: u32) usize {
    return @intFromPtr(&hash_map_resolver_heap[0]) + local;
}
fn hashMapResolverIncrement(local: u32, byte_offset: usize) u32 {
    return local + @as(u32, @intCast(byte_offset));
}
fn hashMapResolverDecrement(local: u32, byte_offset: usize) u32 {
    return local - @as(u32, @intCast(byte_offset));
}

const HASH_MAP_RESOLVER = PointerModule.StaticAddressResolver{
    .FUNCS = .{ .U32 = .{
        .HAS_NULL_VALUE = true,
        .NULL_VALUE = std.math.maxInt(u32),
        .RESOLVE = hashMapResolverResolve,
        .INCREMENT = hashMapResolverIncrement,
        .DECREMENT = hashMapResolverDecrement,
    } },
    .ADDRESS_GRANULARITY = ._1,
};

const ResolverTestAlloc = struct {
    bump: usize = 0,

    pub const POINTER_SOURCE = PointerSource.static_address_resolver(HASH_MAP_RESOLVER);
    pub const PointerU8 = PointerModule.Pointer(u8, POINTER_SOURCE);
    pub const NullablePointerU8 = PointerModule.NullablePointer(u8, POINTER_SOURCE);

    pub fn alloc_raw_wrapper(self: *ResolverTestAlloc, len: usize, alignment: PowerOf2) NullablePointerU8 {
        const aligned = std.mem.alignForward(usize, self.bump, alignment.value_as_type(usize));
        const end = aligned + len;
        if (end > hash_map_resolver_heap.len) return NullablePointerU8.new_null();
        self.bump = end;
        return NullablePointerU8.new_from(@intCast(aligned));
    }
    pub fn free_raw_wrapper(self: *ResolverTestAlloc, ptr: PointerU8, len: usize, alignment: PowerOf2) void {
        _ = self;
        _ = ptr;
        _ = len;
        _ = alignment;
    }
    pub fn resize_raw_wrapper(self: *ResolverTestAlloc, ptr: PointerU8, old_len: usize, new_len: usize, alignment: PowerOf2) bool {
        _ = self;
        _ = ptr;
        _ = old_len;
        _ = new_len;
        _ = alignment;
        return false;
    }
    pub fn remap_raw_wrapper(self: *ResolverTestAlloc, ptr: PointerU8, old_len: usize, new_len: usize, alignment: PowerOf2) NullablePointerU8 {
        _ = self;
        _ = ptr;
        _ = old_len;
        _ = new_len;
        _ = alignment;
        return NullablePointerU8.new_null();
    }
};

var resolver_test_alloc: ResolverTestAlloc = .{};

const PASSED_ALLOC_SOURCE = AllocSource.passed_allocator_interface();
const RESOLVER_ALLOC_SOURCE = AllocSource.compliant_instantiated_allocator_passed_ptr(ResolverTestAlloc);

fn hash_i32(key: i32) u64 {
    var h: u64 = @bitCast(@as(i64, key));
    h ^= h >> 33;
    h *%= 0xff51afd7ed558ccd;
    h ^= h >> 33;
    h *%= 0xc4ceb9fe1a85ec53;
    h ^= h >> 33;
    return h;
}

fn hash_zero(_: i32) u64 {
    return 0;
}

fn equal_i32(a: i32, b: i32) bool {
    return a == b;
}

const Map = SwissTable.SwissHashMap(i32, i32, hash_i32, equal_i32, .{}, PASSED_ALLOC_SOURCE);
const MapScalar = SwissTable.SwissHashMap(i32, i32, hash_i32, equal_i32, .{ .OVERRIDE_SIMD_LANE_COUNT = 1 }, PASSED_ALLOC_SOURCE);
const MapColliding = SwissTable.SwissHashMap(i32, i32, hash_zero, equal_i32, .{}, PASSED_ALLOC_SOURCE);
const MapHalfLoad = SwissTable.SwissHashMap(i32, i32, hash_i32, equal_i32, .{
    .OVERRIDE_MAX_LOAD_PERCENT = .fraction(1, 2),
}, PASSED_ALLOC_SOURCE);
const MapResolver = SwissTable.SwissHashMap(i32, i32, hash_i32, equal_i32, .{}, RESOLVER_ALLOC_SOURCE);

fn testInsertContainsGet(comptime M: type, alloc: M.PassedAlloc) !void {
    var map: M = .{};
    defer map.uninit(alloc);

    try std.testing.expect(!map.contains(0));
    try std.testing.expectEqual(@as(?i32, null), map.remove_key_if_exists(0));

    for (0..200) |i| {
        const key: i32 = @intCast(i);
        map.insert(key, key * 10, alloc);
        try std.testing.expect(map.contains(key));
        try std.testing.expectEqual(i + 1, map.len);
    }

    for (0..200) |i| {
        const key: i32 = @intCast(i);
        const idx = map.insert_key_get_idx(key, alloc);
        try std.testing.expectEqual(key, map.keys_list.get_at_index(@intCast(idx)));
        try std.testing.expectEqual(@as(i32, @intCast(i * 10)), map.val_list.get_at_index(@intCast(idx)));
    }

    try std.testing.expectEqual(@as(u64, 200), map.len);
}

test "SwissHashMap -> insert, contains, get (simd)" {
    try testInsertContainsGet(Map, std.testing.allocator);
    try testInsertContainsGet(MapHalfLoad, std.testing.allocator);
}

test "SwissHashMap -> insert, contains, get (scalar)" {
    try testInsertContainsGet(MapScalar, std.testing.allocator);
}

test "SwissHashMap -> insert, contains, get (static resolver)" {
    resolver_test_alloc = .{};
    try testInsertContainsGet(MapResolver, &resolver_test_alloc);
}

test "SwissHashMap -> duplicate key overwrites value and does not grow len" {
    const alloc = std.testing.allocator;
    var map: Map = .{};
    defer map.uninit(alloc);

    map.insert(7, 1, alloc);
    map.insert(7, 2, alloc);
    map.insert(7, 3, alloc);

    try std.testing.expectEqual(@as(u64, 1), map.len);
    const idx = map.insert_key_get_idx(7, alloc);
    try std.testing.expectEqual(@as(i32, 3), map.val_list.get_at_index(@intCast(idx)));

    try std.testing.expectEqual(@as(?i32, 3), map.remove_key_if_exists(7));
    try std.testing.expectEqual(@as(?i32, null), map.remove_key_if_exists(7));
    try std.testing.expectEqual(@as(u64, 0), map.len);
}

fn testRemoveLeavesTombstones(comptime M: type, alloc: M.PassedAlloc) !void {
    var map: M = .{};
    defer map.uninit(alloc);

    for (0..256) |i| {
        const key: i32 = @intCast(i);
        map.insert(key, key, alloc);
    }

    // Removing half of the entries leaves DELETED cells behind. Lookups for the
    // remaining keys must keep probing past those tombstones.
    for (0..256) |i| {
        if (i % 2 != 0) continue;
        const key: i32 = @intCast(i);
        try std.testing.expectEqual(@as(?i32, key), map.remove_key_if_exists(key));
        try std.testing.expect(!map.contains(key));
    }

    try std.testing.expectEqual(@as(u64, 128), map.len);

    for (0..256) |i| {
        const key: i32 = @intCast(i);
        if (i % 2 == 0) {
            try std.testing.expect(!map.contains(key));
            try std.testing.expectEqual(@as(?i32, null), map.remove_key_if_exists(key));
        } else {
            try std.testing.expect(map.contains(key));
            const idx = map.insert_key_get_idx(key, alloc);
            try std.testing.expectEqual(key, map.val_list.get_at_index(@intCast(idx)));
        }
    }

    for (0..256) |i| {
        const key: i32 = @intCast(i);
        if (i % 2 != 0) try std.testing.expectEqual(@as(?i32, key), map.remove_key_if_exists(key));
    }

    try std.testing.expectEqual(@as(u64, 0), map.len);

    // Reinsert everything after the table has been emptied through tombstones.
    for (0..256) |i| {
        const key: i32 = @intCast(i);
        map.insert(key, key + 1, alloc);
    }
    for (0..256) |i| {
        const key: i32 = @intCast(i);
        const idx = map.insert_key_get_idx(key, alloc);
        try std.testing.expectEqual(key + 1, map.val_list.get_at_index(@intCast(idx)));
    }
}

test "SwissHashMap -> remove keeps probe chains valid (simd)" {
    try testRemoveLeavesTombstones(Map, std.testing.allocator);
}

test "SwissHashMap -> remove keeps probe chains valid (scalar)" {
    try testRemoveLeavesTombstones(MapScalar, std.testing.allocator);
}

test "SwissHashMap -> remove keeps probe chains valid (static resolver)" {
    resolver_test_alloc = .{};
    try testRemoveLeavesTombstones(MapResolver, &resolver_test_alloc);
}

test "SwissHashMap -> every key collides on the same h1/h2" {
    const alloc = std.testing.allocator;
    var map: MapColliding = .{};
    defer map.uninit(alloc);

    for (0..200) |i| {
        const key: i32 = @intCast(i);
        map.insert(key, key * 2, alloc);
    }

    for (0..200) |i| {
        const key: i32 = @intCast(i);
        try std.testing.expect(map.contains(key));
        const idx = map.insert_key_get_idx(key, alloc);
        try std.testing.expectEqual(key * 2, map.val_list.get_at_index(@intCast(idx)));
    }

    for (0..200) |i| {
        if (i % 3 != 0) continue;
        const key: i32 = @intCast(i);
        try std.testing.expectEqual(@as(?i32, key * 2), map.remove_key_if_exists(key));
    }

    for (0..200) |i| {
        const key: i32 = @intCast(i);
        try std.testing.expectEqual(i % 3 != 0, map.contains(key));
    }
}

test "SwissHashMap -> grow" {
    const alloc = std.testing.allocator;
    var map: Map = .{};
    defer map.uninit(alloc);

    map.grow(1000, alloc);
    try std.testing.expect(map.cap >= 1000);

    for (0..1000) |i| {
        const key: i32 = @intCast(i);
        map.insert(key, key, alloc);
    }
    for (0..1000) |i| {
        const key: i32 = @intCast(i);
        try std.testing.expect(map.contains(key));
    }
}

test "SwissHashMap -> miscellaneous public API" {
    const alloc = std.testing.allocator;
    var map: Map = .{};
    defer map.uninit(alloc);

    map.grow(64, alloc);

    const hash_1 = Map.hash(1);
    const parts_1 = Map.hash_parts(1);
    try std.testing.expectEqual(parts_1.code, Map.hash_to_parts(hash_1).code);
    try std.testing.expectEqual(parts_1.state, Map.hash_to_parts(hash_1).state);
    try std.testing.expect(Map.keys_equal(1, 1));

    map.insert_hash_parts_assume_cap(1, 10, Map.hash_parts(1));
    map.insert_hash_parts(2, 20, Map.hash_parts(2), alloc);
    map.insert_hash_assume_cap(3, 30, Map.hash(3));
    map.insert_hash(4, 40, Map.hash(4), alloc);
    map.insert_assume_cap(5, 50);

    map.insert_key_hash_parts_get_ptr_assume_cap(6, Map.hash_parts(6)).* = 60;
    map.insert_key_hash_parts_get_ptr(7, Map.hash_parts(7), alloc).* = 70;
    map.insert_key_hash_get_ptr_assume_cap(8, Map.hash(8)).* = 80;
    map.insert_key_hash_get_ptr(9, Map.hash(9), alloc).* = 90;
    map.insert_key_get_ptr_assume_cap(10).* = 100;
    map.insert_key_get_ptr(11, alloc).* = 110;

    map.val_list.set_at_index(@intCast(map.insert_key_hash_parts_get_idx_assume_cap(12, Map.hash_parts(12))), 120);
    map.val_list.set_at_index(@intCast(map.insert_key_hash_parts_get_idx(13, Map.hash_parts(13), alloc)), 130);
    map.val_list.set_at_index(@intCast(map.insert_key_hash_get_idx_assume_cap(14, Map.hash(14))), 140);
    map.val_list.set_at_index(@intCast(map.insert_key_hash_get_idx(15, Map.hash(15), alloc)), 150);
    map.val_list.set_at_index(@intCast(map.insert_key_get_idx_assume_cap(16)), 160);
    map.val_list.set_at_index(@intCast(map.insert_key_get_idx(17, alloc)), 170);

    try std.testing.expect(map.contains_hash_parts(1, Map.hash_parts(1)));
    try std.testing.expect(map.contains_hash(2, Map.hash(2)));
    try std.testing.expect(map.contains(3));
    try std.testing.expect(map.contains_hash_parts(12, Map.hash_parts(12)));
    try std.testing.expectEqual(@as(i32, 170), map.val_list.get_at_index(@intCast(map.insert_key_get_idx(17, alloc))));

    try std.testing.expectEqual(@as(i32, 10), map.remove_key_hash_parts(1, Map.hash_parts(1)));
    try std.testing.expectEqual(@as(i32, 20), map.remove_key_hash(2, Map.hash(2)));
    try std.testing.expectEqual(@as(i32, 30), map.remove_key(3));
    try std.testing.expectEqual(@as(?i32, 40), map.remove_key_hash_parts_if_exists(4, Map.hash_parts(4)));
    try std.testing.expectEqual(@as(?i32, 50), map.remove_key_hash_if_exists(5, Map.hash(5)));
    try std.testing.expectEqual(@as(?i32, 60), map.remove_key_if_exists(6));

    map.delete_key_hash_parts(7, Map.hash_parts(7));
    map.delete_key_hash(8, Map.hash(8));
    map.delete_key(9);

    try std.testing.expect(map.delete_key_hash_parts_report_existed(10, Map.hash_parts(10)));
    try std.testing.expect(map.delete_key_hash_report_existed(11, Map.hash(11)));
    try std.testing.expect(map.delete_key_report_existed(12));
    try std.testing.expect(!map.delete_key_report_existed(9999));
}

fn testGetters(comptime M: type, alloc: M.PassedAlloc) !void {
    var map: M = .{};
    defer map.uninit(alloc);

    // Optional getters report absence on a completely empty map.
    try std.testing.expectEqual(@as(?i32, null), map.get_if_exists(0));
    try std.testing.expectEqual(@as(?i32, null), map.get_if_exists_key_hash(0, M.hash(0)));
    try std.testing.expectEqual(@as(?i32, null), map.get_if_exists_key_hash_parts(0, M.hash_parts(0)));
    try std.testing.expectEqual(@as(?*i32, null), map.get_ptr_if_exists(0));
    try std.testing.expectEqual(@as(?*i32, null), map.get_ptr_if_exists_key_hash(0, M.hash(0)));
    try std.testing.expectEqual(@as(?*i32, null), map.get_ptr_if_exists_key_hash_parts(0, M.hash_parts(0)));
    try std.testing.expectEqual(@as(?*const i32, null), map.get_ptr_const_if_exists(0));
    try std.testing.expectEqual(@as(?*const i32, null), map.get_ptr_const_if_exists_key_hash(0, M.hash(0)));
    try std.testing.expectEqual(@as(?*const i32, null), map.get_ptr_const_if_exists_key_hash_parts(0, M.hash_parts(0)));

    for (0..300) |i| {
        const key: i32 = @intCast(i);
        map.insert(key, key * 3, alloc);
    }

    // Every getter variant agrees on keys that are present.
    for (0..300) |i| {
        const key: i32 = @intCast(i);
        const expected: i32 = key * 3;

        try std.testing.expectEqual(expected, map.get(key));
        try std.testing.expectEqual(expected, map.get_key_hash(key, M.hash(key)));
        try std.testing.expectEqual(expected, map.get_key_hash_parts(key, M.hash_parts(key)));

        try std.testing.expectEqual(@as(?i32, expected), map.get_if_exists(key));
        try std.testing.expectEqual(@as(?i32, expected), map.get_if_exists_key_hash(key, M.hash(key)));
        try std.testing.expectEqual(@as(?i32, expected), map.get_if_exists_key_hash_parts(key, M.hash_parts(key)));

        try std.testing.expectEqual(expected, map.get_ptr(key).*);
        try std.testing.expectEqual(expected, map.get_ptr_key_hash(key, M.hash(key)).*);
        try std.testing.expectEqual(expected, map.get_ptr_key_hash_parts(key, M.hash_parts(key)).*);

        try std.testing.expectEqual(@as(?*i32, map.get_ptr(key)), map.get_ptr_if_exists(key));
        try std.testing.expectEqual(@as(?*i32, map.get_ptr_key_hash(key, M.hash(key))), map.get_ptr_if_exists_key_hash(key, M.hash(key)));
        try std.testing.expectEqual(@as(?*i32, map.get_ptr_key_hash_parts(key, M.hash_parts(key))), map.get_ptr_if_exists_key_hash_parts(key, M.hash_parts(key)));

        try std.testing.expectEqual(expected, map.get_ptr_const(key).*);
        try std.testing.expectEqual(expected, map.get_ptr_const_key_hash(key, M.hash(key)).*);
        try std.testing.expectEqual(expected, map.get_ptr_const_key_hash_parts(key, M.hash_parts(key)).*);

        try std.testing.expectEqual(@as(?*const i32, map.get_ptr_const(key)), map.get_ptr_const_if_exists(key));
        try std.testing.expectEqual(@as(?*const i32, map.get_ptr_const_key_hash(key, M.hash(key))), map.get_ptr_const_if_exists_key_hash(key, M.hash(key)));
        try std.testing.expectEqual(@as(?*const i32, map.get_ptr_const_key_hash_parts(key, M.hash_parts(key))), map.get_ptr_const_if_exists_key_hash_parts(key, M.hash_parts(key)));
    }

    // The returned pointer is the slot the key actually lives in.
    for ([_]i32{ 0, 7, 150, 299 }) |key| {
        const idx = map.insert_key_get_idx(key, alloc);
        try std.testing.expectEqual(&map.val_list.ptr_many_never_null()[@intCast(idx)], map.get_ptr(key));
        try std.testing.expectEqual(key * 3, map.val_list.get_at_index(@intCast(idx)));
    }

    // Missing keys in a non-empty map (probe chains must end at an EMPTY cell).
    for ([_]i32{ -1, -50, 1000, 5000, 123456 }) |key| {
        try std.testing.expectEqual(@as(?i32, null), map.get_if_exists(key));
        try std.testing.expectEqual(@as(?*i32, null), map.get_ptr_if_exists(key));
        try std.testing.expectEqual(@as(?*const i32, null), map.get_ptr_const_if_exists(key));
    }

    // Overwriting through a pointer is observable through every getter.
    map.get_ptr(42).* = -1;
    map.get_ptr_if_exists(43).?.* = -2;
    map.get_ptr_key_hash(44, M.hash(44)).* = -3;
    map.get_ptr_key_hash_parts(45, M.hash_parts(45)).* = -4;
    map.get_ptr_if_exists_key_hash(46, M.hash(46)).?.* = -5;
    map.get_ptr_if_exists_key_hash_parts(47, M.hash_parts(47)).?.* = -6;
    try std.testing.expectEqual(@as(i32, -1), map.get(42));
    try std.testing.expectEqual(@as(i32, -2), map.get_if_exists(43).?);
    try std.testing.expectEqual(@as(i32, -3), map.get_ptr(44).*);
    try std.testing.expectEqual(@as(i32, -4), map.get_ptr_const_if_exists(45).?.*);
    try std.testing.expectEqual(@as(i32, -5), map.get(46));
    try std.testing.expectEqual(@as(i32, -6), map.get_ptr_const(47).*);

    // Restore the original values so the tombstone checks below can compare them.
    map.get_ptr(42).* = 42 * 3;
    map.get_ptr(43).* = 43 * 3;
    map.get_ptr(44).* = 44 * 3;
    map.get_ptr(45).* = 45 * 3;
    map.get_ptr(46).* = 46 * 3;
    map.get_ptr(47).* = 47 * 3;

    // Getters must keep probing past tombstones left by removal.
    for (0..300) |i| {
        if (i % 2 == 0) _ = map.remove_key_if_exists(@intCast(i));
    }
    try std.testing.expectEqual(@as(u64, 150), map.len);
    for (0..300) |i| {
        const key: i32 = @intCast(i);
        if (i % 2 == 0) {
            try std.testing.expectEqual(@as(?i32, null), map.get_if_exists(key));
            try std.testing.expectEqual(@as(?*i32, null), map.get_ptr_if_exists(key));
            try std.testing.expectEqual(@as(?*const i32, null), map.get_ptr_const_if_exists(key));
        } else {
            try std.testing.expectEqual(key * 3, map.get(key));
            try std.testing.expectEqual(key * 3, map.get_ptr_const(key).*);
            try std.testing.expectEqual(@as(?i32, key * 3), map.get_if_exists_key_hash(key, M.hash(key)));
            try std.testing.expectEqual(@as(?i32, key * 3), map.get_if_exists_key_hash_parts(key, M.hash_parts(key)));
        }
    }

    // Reinserting a removed key makes it visible to the getters again.
    for (0..300) |i| {
        if (i % 2 != 0) continue;
        const key: i32 = @intCast(i);
        map.insert(key, key * 5, alloc);
        try std.testing.expectEqual(key * 5, map.get(key));
    }
}

test "SwissHashMap -> getters (simd)" {
    try testGetters(Map, std.testing.allocator);
    try testGetters(MapHalfLoad, std.testing.allocator);
}

test "SwissHashMap -> getters (scalar)" {
    try testGetters(MapScalar, std.testing.allocator);
}

test "SwissHashMap -> getters (static resolver)" {
    resolver_test_alloc = .{};
    try testGetters(MapResolver, &resolver_test_alloc);
}

test "SwissHashMap -> getters with identical h1/h2" {
    try testGetters(MapColliding, std.testing.allocator);
}
