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
const testing = std.testing;

const Root = @import("./_root.zig");
const Cast = Root.Cast;

const TestEnum = enum(u8) {
    a = 1,
    b = 2,
};

test "Cast -> num_cast converts numeric, bool, and enum values" {
    try testing.expectEqual(@as(f64, 3.0), Cast.num_cast(3, f64));
    try testing.expectEqual(@as(i32, -4), Cast.num_cast(-4.0, i32));
    try testing.expectEqual(@as(u8, 2), Cast.num_cast(TestEnum.b, u8));
    try testing.expectEqual(TestEnum.b, Cast.num_cast(2, TestEnum));
    try testing.expect(Cast.num_cast(1, bool));
    try testing.expect(!Cast.num_cast(0, bool));

    const ints: @Vector(4, i32) = .{ 1, 0, 3, -4 };
    const floats: @Vector(4, f32) = Cast.num_cast(ints, @Vector(4, f32));
    try testing.expectEqual(@as(f32, 1), floats[0]);
    try testing.expectEqual(@as(f32, 0), floats[1]);

    const bools: @Vector(4, bool) = Cast.num_cast(ints, @Vector(4, bool));
    try testing.expectEqual(true, bools[0]);
    try testing.expectEqual(false, bools[1]);
}

test "Cast -> num_cast converts pointer vectors to and from addresses" {
    var values: [4]u32 align(16) = .{ 1, 2, 3, 4 };
    const base: [*]u32 = @ptrCast(&values);
    const pointers: @Vector(4, [*]u32) = .{ base, base + 1, base + 2, base + 3 };

    const addresses: @Vector(4, usize) = Cast.num_cast(pointers, @Vector(4, usize));
    try testing.expectEqual(@intFromPtr(base), addresses[0]);

    const pointers_again: @Vector(4, [*]u32) = Cast.num_cast(addresses, @Vector(4, [*]u32));
    try testing.expectEqual(@intFromPtr(base), @intFromPtr(pointers_again[0]));
    try testing.expectEqual(@as(u32, 4), pointers_again[3][0]);

    const int_addresses: @Vector(4, i32) = .{ 16, 32, 48, 64 };
    const from_ints: @Vector(4, [*]u32) = Cast.num_cast(int_addresses, @Vector(4, [*]u32));
    try testing.expectEqual(@as(usize, 16), @intFromPtr(from_ints[0]));
}

test "Cast -> array and vector pointer casts preserve values" {
    var array: [4]f32 align(16) = .{ 1, 2, 3, 4 };
    const vector_pointer = Cast.array_to_vector_pointer(&array);
    const vector_pointer_const = Cast.array_to_vector_pointer_const(&array);
    try testing.expectEqual(@as(f32, 1), vector_pointer[0]);
    try testing.expectEqual(@as(f32, 4), vector_pointer_const[3]);

    var vector: @Vector(4, f32) = .{ 5, 6, 7, 8 };
    const array_pointer = Cast.vector_to_array_pointer(&vector);
    try testing.expectEqual(@as(f32, 5), array_pointer[0]);
    try testing.expectEqual(@as(f32, 8), array_pointer[3]);
}

test "Cast -> addr_cast handles optional slices, zero-sized elements, and null C pointers" {
    const Zero = struct {};

    var values: [4]u32 align(16) = .{ 10, 20, 30, 40 };
    const maybe_words: ?[]u32 = Cast.addr_cast(&values, ?[]u32);
    try testing.expect(maybe_words != null);
    try testing.expectEqual(@as(u32, 10), maybe_words.?[0]);

    const maybe_zero: ?[]Zero = Cast.addr_cast(&values, ?[]Zero);
    try testing.expect(maybe_zero != null);
    try testing.expectEqual(@as(usize, 0), maybe_zero.?.len);
    try testing.expectEqual(@as(usize, 0), Cast.addr_cast(@as([]u32, values[0..]), []Zero).len);

    const null_c: [*c]u32 = null;
    const null_slice: ?[]u32 = Cast.addr_cast(null_c, ?[]u32);
    try testing.expect(null_slice == null);
    const null_c_again: [*c]u32 = Cast.addr_cast(null_c, [*c]u32);
    try testing.expectEqual(@as(usize, 0), @intFromPtr(null_c_again));
}

test "Cast -> name_cast handles enums, ints, and errors" {
    try testing.expectEqualStrings("a", Cast.name_cast(TestEnum.a, null));
    try testing.expectEqualStrings("b", Cast.name_cast(@as(u8, 2), TestEnum));
    try testing.expectEqualStrings("TestError", Cast.name_cast(error.TestError, null));
}

test "Cast -> addr_cast reinterprets slice elements and lengths" {
    var values: [4]u32 align(8) = .{ 10, 20, 30, 40 };
    const words: []u32 = values[0..];

    const bytes: []u8 = Cast.addr_cast(words, []u8);
    try testing.expectEqual(@as(usize, 16), bytes.len);

    const words_again: []u32 = Cast.addr_cast(bytes, []u32);
    try testing.expectEqual(@as(usize, 4), words_again.len);
    try testing.expectEqualSlices(u32, words, words_again);
}

test "Cast -> elems_as_bytes and bytes_as_elems round-trip" {
    var values: [4]u32 align(16) = .{ 10, 20, 30, 40 };
    const elems: []u32 = values[0..];

    const bytes: []u8 = Cast.elems_as_bytes(elems);
    try testing.expectEqual(@as(usize, 16), bytes.len);

    const round_trip: []u32 = Cast.bytes_as_elems(bytes, .slice, u32);
    try testing.expectEqualSlices(u32, elems, round_trip);
}

test "Cast -> byte conversion preserves sentinel slices" {
    var buffer = [_:0]u8{ 1, 2, 3, 4 };
    const sentinel_slice: [:0]u8 = buffer[0.. :0];

    const bytes: [:0]u8 = Cast.elems_as_bytes(sentinel_slice);
    const round_trip: [:0]u8 = Cast.bytes_as_elems(bytes, .slice, u8);
    try testing.expectEqualSlices(u8, sentinel_slice, round_trip);
}

test "Cast -> memcopy_cast requires pointers and copies slice contents" {
    const value: u32 = 0x11223344;
    const value_bytes = std.mem.asBytes(&value);

    // A single-item pointer copies its pointed-to value.
    const from_ptr: [4]u8 = Cast.memcopy_cast_same_size(&value, [4]u8);
    try testing.expectEqualSlices(u8, value_bytes, std.mem.asBytes(&from_ptr));

    const value_again: u32 = Cast.memcopy_cast_same_size(&from_ptr, u32);
    try testing.expectEqual(value, value_again);

    // A many-item pointer copies exactly one pointed-to value.
    const many: [*]const u32 = @ptrCast(&value);
    const from_many: u32 = Cast.memcopy_cast_same_size(many, u32);
    try testing.expectEqual(value, from_many);

    // A pointer to a pointer copies the pointer value itself.
    const value_ptr: *const u32 = &value;
    const ptr_value: usize = Cast.memcopy_cast_same_size(&value_ptr, usize);
    try testing.expectEqual(@intFromPtr(&value), ptr_value);

    // A slice copies all of its bytes.
    const words: [2]u32 = .{ 0x01020304, 0x05060708 };
    const words_slice: []const u32 = &words;
    const all_word_bytes: [8]u8 = Cast.memcopy_cast_same_size(words_slice, [8]u8);
    try testing.expectEqualSlices(u8, std.mem.asBytes(&words), &all_word_bytes);

    // A pointer to a slice copies the slice descriptor itself.
    const slice_copy: []const u32 = Cast.memcopy_cast_same_size(&words_slice, []const u32);
    try testing.expectEqual(words_slice.ptr, slice_copy.ptr);
    try testing.expectEqual(words_slice.len, slice_copy.len);

    // Diff-size slices copy the minimum of their byte length and TO's size.
    const first_word: u32 = Cast.memcopy_cast_diff_size(words_slice, u32);
    try testing.expectEqual(words[0], first_word);
    const one_word: []const u32 = words[0..1];
    const widened: u64 = Cast.memcopy_cast_diff_size(one_word, u64);
    try testing.expectEqualSlices(u8, std.mem.asBytes(&words[0]), std.mem.asBytes(&widened)[0..@sizeOf(u32)]);

    // Diff-size pointers copy the minimum of the pointee size and TO's size.
    const small: u16 = 0xABCD;
    const small_bytes = std.mem.asBytes(&small);
    const narrowed: u8 = Cast.memcopy_cast_diff_size(&small, u8);
    try testing.expectEqual(small_bytes[0], narrowed);
    const widened_from_small: u32 = Cast.memcopy_cast_diff_size(&small, u32);
    try testing.expectEqualSlices(u8, small_bytes, std.mem.asBytes(&widened_from_small)[0..small_bytes.len]);
}

test "Cast -> num_cast converts length-one vectors to scalars" {
    const int_vec: @Vector(1, i32) = .{42};
    try testing.expectEqual(@as(u32, 42), Cast.num_cast(int_vec, u32));
    try testing.expectEqual(@as(f64, 42.0), Cast.num_cast(int_vec, f64));
    try testing.expect(Cast.num_cast(@as(@Vector(1, i32), .{1}), bool));
    try testing.expect(!Cast.num_cast(@as(@Vector(1, i32), .{0}), bool));

    const float_vec: @Vector(1, f32) = .{2.75};
    try testing.expectEqual(@as(u8, 2), Cast.num_cast(float_vec, u8));
    try testing.expectEqual(@as(f64, 2.75), Cast.num_cast(float_vec, f64));

    var value: u32 = 7;
    const addr_vec: @Vector(1, usize) = .{@intFromPtr(&value)};
    const ptr: *u32 = Cast.num_cast(addr_vec, *u32);
    try testing.expectEqual(@as(u32, 7), ptr.*);

    const enum_vec: @Vector(1, u8) = .{@backingInt(TestEnum.b)};
    try testing.expectEqual(TestEnum.b, Cast.num_cast(enum_vec, TestEnum));
}
