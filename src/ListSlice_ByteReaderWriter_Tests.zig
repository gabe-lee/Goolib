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

const Root = @import("./_root.zig");
const Test = Root.Testing;
const ListNotAllocatedAdvanced = Root.ListSlice.ListNotAllocatedAdvanced;
const ListAllocatedAdvanced = Root.ListSlice.ListAllocatedAdvanced;
const BRW = @import("./ListSlice_ByteReaderWriter.zig");
const ByteReaderWriter = BRW.ByteReaderWriter;
const Error = BRW.Error;
const Op = BRW.Op;

fn appendBeU32(list: anytype, value: u32) void {
    list.append_one_assume_cap(@intCast(value >> 24));
    list.append_one_assume_cap(@intCast((value >> 16) & 0xFF));
    list.append_one_assume_cap(@intCast((value >> 8) & 0xFF));
    list.append_one_assume_cap(@intCast(value & 0xFF));
}

test "ByteReaderWriter -> read, peek, skip, and bounds" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });

    var buf: [8]u8 = undefined;
    const data = [_]u8{ 10, 20, 30, 40, 50 };
    var list = L.from_slice_set_empty(buf[0..]);
    for (data) |b| list.append_one_assume_cap(b);
    var rw = RW.init(&list, {}, {}, .{});

    var out: [8]u8 = @splat(0xAA);
    try rw.read_n_bytes(3, &out);
    try Test.expect_slices_equal_t_src(u8, out[0..3], data[0..3], @src(), "read_n bytes", .{});
    try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "read_n advances", .{});

    try rw.peek_n_bytes(2, &out);
    try Test.expect_slices_equal_t_src(u8, out[0..2], data[3..5], @src(), "peek_n bytes", .{});
    try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "peek_n does not advance", .{});

    const read_count = try rw.read_up_to_n_bytes(10, &out);
    try Test.expect_equal_src(read_count, 2, @src(), "read_up_to_n count", .{});
    try Test.expect_slices_equal_t_src(u8, out[0..2], data[3..5], @src(), "read_up_to_n bytes", .{});
    try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "read_up_to_n advances", .{});

    const peek_count = try rw.peek_up_to_n_bytes(4, &out);
    try Test.expect_equal_src(peek_count, 0, @src(), "peek_up_to_n at end count", .{});
    try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "peek_up_to_n at end pos", .{});

    _ = try rw.seek_read_absolute(1, .CLAMP_SEEK_WITHIN_LIMITS);
    try rw.skip_read_n_bytes(2);
    try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "skip_read_n advances", .{});
    try rw.read_n_bytes(1, &out);
    try Test.expect_equal_src(out[0], 40, @src(), "read after skip_read_n", .{});

    const skipped = try rw.skip_read_up_to_n_bytes(10);
    try Test.expect_equal_src(skipped, 1, @src(), "skip_read_up_to_n count", .{});
    try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "skip_read_up_to_n advances", .{});

    try Test.expect_specific_err_union_src(rw.read_n_bytes(1, &out), Error.BYTE_READER_OUT_OF_DATA, @src(), "read_n out of data", .{});
    try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "read_n error preserves pos", .{});
    try Test.expect_true_src(rw.err_info != null, @src(), "read_n error recorded", .{});
    try Test.expect_equal_src(rw.err_info.?.op, Op.READ_N_BYTES, @src(), "read_n_bytes error op", .{});
    try Test.expect_equal_src(std.meta.activeTag(rw.err_info.?.info), .OUT_OF_DATA_TO_READ, @src(), "read_n error kind", .{});

    try Test.expect_specific_err_union_src(rw.skip_read_n_bytes(1), Error.BYTE_READER_OUT_OF_DATA, @src(), "skip_read_n out of data", .{});
    try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "skip_read_n error preserves pos", .{});
    try Test.expect_equal_src(rw.err_info.?.op, Op.SKIP_READ_N_BYTES, @src(), "skip_read_n_bytes error op", .{});
}

test "ByteReaderWriter -> typed reads and endianness across slices" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });

    var buf: [8]u8 = undefined;
    const data = [_]u8{ 0x34, 0x12, 0x12, 0x34 };
    var list = L.from_slice_set_empty(buf[0..]);
    for (data) |b| list.append_one_assume_cap(b);
    var rw = RW.init(&list, {}, {}, .{});

    var v: u16 = 0;
    _ = try rw.read_type(u16, .NATIVE_ENDIAN, &v);
    try Test.expect_equal_src(v, @as(u16, 0x1234), @src(), "native endian u16", .{});
    try Test.expect_equal_src(rw.local_read_pos, 2, @src(), "read_type advances", .{});
    _ = try rw.read_type(u16, .BIG_ENDIAN, &v);
    try Test.expect_equal_src(v, @as(u16, 0x1234), @src(), "big endian u16", .{});

    {
        const LR = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .RING_BUFFER);
        const RWR = ByteReaderWriter(LR.LIST_DEF, .{ .MODE = .READER_FIXED });
        var rbuf: [8]u8 = undefined;
        var rlist = LR.from_slice_set_empty(rbuf[0..]);
        rlist.root_offset = 7;
        for ([_]u8{ 0x12, 0x34 }) |b| rlist.append_one_assume_cap(b);
        var rrw = RWR.init(&rlist, {}, {}, .{});
        var rv: u16 = 0;
        _ = try rrw.read_type(u16, .BIG_ENDIAN, &rv);
        try Test.expect_equal_src(rv, @as(u16, 0x1234), @src(), "ring big endian u16", .{});
    }

    {
        const Arr = [10]u32;
        var abuf: [48]u8 = undefined;
        var alist = L.from_slice_set_empty(abuf[0..]);
        for (1..11) |i| appendBeU32(&alist, @intCast(i));
        var arw = RW.init(&alist, {}, {}, .{});
        var arr: Arr = undefined;
        _ = try arw.read_type(Arr, .BIG_ENDIAN, &arr);
        for (1..11) |i| {
            try Test.expect_equal_src(arr[i - 1], @as(u32, @intCast(i)), @src(), "serial array per-element swap", .{});
        }
    }

    {
        const LR = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .RING_BUFFER);
        const RWR = ByteReaderWriter(LR.LIST_DEF, .{ .MODE = .READER_FIXED });
        var rbuf: [64]u8 = undefined;
        var rlist = LR.from_slice_set_empty(rbuf[0..]);
        rlist.root_offset = 58;
        for (1..5) |i| appendBeU32(&rlist, @intCast(i));
        var rrw = RWR.init(&rlist, {}, {}, .{});
        var arr: [4]u32 = undefined;
        _ = try rrw.read_type(@TypeOf(arr), .BIG_ENDIAN, &arr);
        for (1..5) |i| {
            try Test.expect_equal_src(arr[i - 1], @as(u32, @intCast(i)), @src(), "ring array per-element swap", .{});
        }
    }

    {
        const Pair = struct { a: u16, b: u16 };
        var pbuf: [8]u8 = undefined;
        var plist = L.from_slice_set_empty(pbuf[0..]);
        for ([_]u8{ 0x01, 0x00, 0x02, 0x00 }) |b| plist.append_one_assume_cap(b);
        var prw = RW.init(&plist, {}, {}, .{});
        var pair: Pair = undefined;
        try Test.expect_specific_err_union_src(prw.read_type(Pair, .BIG_ENDIAN, &pair), Error.BYTE_READER_REVERSE_ENDIAN_UNSUPPORTED_TYPE, @src(), "unsupported reverse endian type", .{});
        try Test.expect_equal_src(prw.err_info.?.op, Op.READ_TYPE, @src(), "unsupported reverse op", .{});
        try Test.expect_equal_src(std.meta.activeTag(prw.err_info.?.info), .REVERSE_ENDIAN_UNSUPPORTED_TYPE, @src(), "unsupported reverse error kind", .{});
        try Test.expect_equal_src(prw.local_read_pos, 0, @src(), "unsupported reverse preserves pos", .{});
        _ = try prw.read_type(Pair, .NATIVE_ENDIAN, &pair);
        try Test.expect_equal_src(pair.a, @as(u16, 1), @src(), "same-order struct field a", .{});
        try Test.expect_equal_src(pair.b, @as(u16, 2), @src(), "same-order struct field b", .{});
    }

    // peek_type must not advance, and skip_read_type must advance.
    var pbuf: [8]u8 = undefined;
    var plist = L.from_slice_set_empty(pbuf[0..]);
    for (data) |b| plist.append_one_assume_cap(b);
    var prw = RW.init(&plist, {}, {}, .{});
    var pv: u16 = 0;
    _ = try prw.peek_type(u16, .NATIVE_ENDIAN, &pv);
    try Test.expect_equal_src(pv, @as(u16, 0x1234), @src(), "peek_type value", .{});
    try Test.expect_equal_src(prw.local_read_pos, 0, @src(), "peek_type preserves pos", .{});
    _ = try prw.skip_read_type(u16, .NATIVE_ENDIAN);
    try Test.expect_equal_src(prw.local_read_pos, 2, @src(), "skip_read_type advances", .{});
}

test "ByteReaderWriter -> varints, overflow, and skip" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });

    // u16 40000, u8 255, i16 -2 (zigzag), an overflowing u8 varint, then an overlong u8 varint.
    const data = [_]u8{ 0xC0, 0xB8, 0x02, 0xFF, 0x01, 0x03, 0x80, 0x82, 0x80, 0x80, 0x00 };
    var buf: [16]u8 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    for (data) |b| list.append_one_assume_cap(b);
    var rw = RW.init(&list, {}, {}, .{});

    var v16: u16 = 0;
    const peeked = try rw.peek_type(u16, .VARINT, &v16);
    try Test.expect_equal_src(peeked.bytes, 3, @src(), "peek_type_varint count", .{});
    try Test.expect_equal_src(v16, @as(u16, 40000), @src(), "peek_type_varint value", .{});
    try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "peek_type_varint preserves pos", .{});

    const n1 = try rw.read_type(u16, .VARINT, &v16);
    try Test.expect_equal_src(n1.bytes, 3, @src(), "u16 varint byte count", .{});
    try Test.expect_equal_src(v16, @as(u16, 40000), @src(), "u16 varint value", .{});
    try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "u16 varint advances", .{});

    var v8: u8 = 0;
    const n2 = try rw.read_type(u8, .VARINT, &v8);
    try Test.expect_equal_src(n2.bytes, 2, @src(), "u8 varint byte count", .{});
    try Test.expect_equal_src(v8, @as(u8, 255), @src(), "u8 varint value", .{});

    var vi: i16 = 0;
    const n3 = try rw.read_type(i16, .VARINT_ZIGZAG, &vi);
    try Test.expect_equal_src(n3.bytes, 1, @src(), "zigzag varint byte count", .{});
    try Test.expect_equal_src(vi, @as(i16, -2), @src(), "zigzag varint value", .{});
    try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "varints advance", .{});

    try Test.expect_specific_err_union_src(rw.read(.COPY, .types(u8), .EXACTLY, 1, .AT_READ_POS, {}, .VARINT_ENCODING, .{ .strict_varints = true }, .ADVANCE_READ_POS, {}, .{ .dest = @as([*]u8, @ptrCast(&v8)) }), Error.BYTE_READER_VARINT_TOO_LARGE_FOR_TARGET_TYPE, @src(), "u8 varint overflow", .{});
    try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "varint overflow preserves pos", .{});
    _ = try rw.seek_read_absolute(8, .CLAMP_SEEK_WITHIN_LIMITS);
    try Test.expect_specific_err_union_src(rw.read(.IGNORE, .types(u8), .EXACTLY, 1, .AT_READ_POS, {}, .VARINT_ENCODING, .{ .strict_varints = true }, .ADVANCE_READ_POS, {}, {}), Error.BYTE_READER_VARINT_TOO_LARGE_FOR_TARGET_TYPE, @src(), "skip overlong varint", .{});
    try Test.expect_equal_src(rw.local_read_pos, 8, @src(), "skip overlong varint preserves pos", .{});

    _ = try rw.seek_read_absolute(0, .CLAMP_SEEK_WITHIN_LIMITS);
    const skipped = try rw.skip_read_type(u16, .VARINT);
    try Test.expect_equal_src(skipped.bytes, 3, @src(), "skip_read_type_varint count", .{});
    try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "skip_read_type_varint advances", .{});

    {
        var abuf: [4]u8 = undefined;
        var alist = L.from_slice_set_empty(abuf[0..]);
        for ([_]u8{ 1, 2 }) |b| alist.append_one_assume_cap(b);
        var arw = RW.init(&alist, {}, {}, .{});
        var arr: [2]u8 = .{ 0, 0 };
        const an = try arw.read_type([2]u8, .VARINT, &arr);
        try Test.expect_equal_src(an.bytes, 2, @src(), "array varint count", .{});
        try Test.expect_slices_equal_t_src(u8, &arr, &.{ 1, 2 }, @src(), "array varint values", .{});
    }
}

test "ByteReaderWriter -> reads and varints across ring buffer wrap" {
    {
        const LR = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .RING_BUFFER);
        const RWR = ByteReaderWriter(LR.LIST_DEF, .{ .MODE = .READER_FIXED });
        var buf: [8]u8 = undefined;
        const data = [_]u8{ 0xC0, 0xB8, 0x02, 0xAA, 0xBB };
        var list = LR.from_slice_set_empty(buf[0..]);
        list.root_offset = 7;
        for (data) |b| list.append_one_assume_cap(b);
        var rw = RWR.init(&list, {}, {}, .{});

        var v: u16 = 0;
        const n = try rw.read_type(u16, .VARINT, &v);
        try Test.expect_equal_src(n.bytes, 3, @src(), "ring varint count", .{});
        try Test.expect_equal_src(v, @as(u16, 40000), @src(), "ring varint value", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "ring varint advances", .{});
    }

    {
        const LR = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .RING_BUFFER);
        const RWR = ByteReaderWriter(LR.LIST_DEF, .{ .MODE = .READER_FIXED });
        var buf: [8]u8 = undefined;
        const data = [_]u8{ 1, 2, 3, 4, 5 };
        var list = LR.from_slice_set_empty(buf[0..]);
        list.root_offset = 6;
        for (data) |b| list.append_one_assume_cap(b);
        var rw = RWR.init(&list, {}, {}, .{});

        var out: [5]u8 = @splat(0);
        try rw.read_n_bytes(4, &out);
        try Test.expect_slices_equal_t_src(u8, out[0..4], data[0..4], @src(), "ring read_n crosses wrap", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "ring read_n advances", .{});
    }
}

test "ByteReaderWriter -> source stream fills reads, varints, and seeks" {
    const LA = ListAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(LA.LIST_DEF, .{ .MODE = .READER_WITH_SOURCE_STREAM, .GROWTH_CHUNK_SIZE = 4 });
    const alloc = std.testing.allocator;

    {
        const source = [_]u8{ 0xB8, 0x02 };
        var source_reader = std.Io.Reader.fixed(&source);
        var list = LA.allocate_new(1, alloc);
        defer list.free(alloc);
        list.append_one(0xC0, alloc);
        var rw = RW.init(&list, alloc, &source_reader, .{});
        var v: u16 = 0;
        const n = try rw.read_type(u16, .VARINT, &v);
        try Test.expect_equal_src(n.bytes, 3, @src(), "stream varint count", .{});
        try Test.expect_equal_src(v, @as(u16, 40000), @src(), "stream varint value", .{});
        try Test.expect_equal_src(list.get_len(), 3, @src(), "stream varint filled list", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "stream varint advances", .{});
    }

    {
        const source = [_]u8{ 1, 2, 3, 4, 5 };
        var source_reader = std.Io.Reader.fixed(&source);
        var list = LA.allocate_new(1, alloc);
        defer list.free(alloc);
        var rw = RW.init(&list, alloc, &source_reader, .{});

        var out: [8]u8 = @splat(0);
        try rw.read_n_bytes(3, &out);
        try Test.expect_slices_equal_t_src(u8, out[0..3], source[0..3], @src(), "stream read_n bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "stream read_n advances", .{});

        const count = try rw.read_up_to_n_bytes(10, &out);
        try Test.expect_equal_src(count, 2, @src(), "stream read_up_to_n count", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..2], source[3..5], @src(), "stream read_up_to_n bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "stream read_up_to_n advances", .{});
    }

    {
        const source = [_]u8{ 3, 4 };
        var source_reader = std.Io.Reader.fixed(&source);
        var list = LA.allocate_new(2, alloc);
        defer list.free(alloc);
        list.append_one(1, alloc);
        list.append_one(2, alloc);
        var rw = RW.init(&list, alloc, &source_reader, .{});
        const delta = try rw.seek_read_forward(.FROM_START_OF_DATA, 4, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
        try Test.expect_equal_src(@as(i64, @intCast(delta)), 4, @src(), "stream seek delta", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "stream seek pos", .{});
        try Test.expect_equal_src(list.get_len(), 4, @src(), "stream seek filled list", .{});
    }
}

test "ByteReaderWriter -> seek operations, clamping, and errors" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });
    const RWRW = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .READER_WRITER_FIXED,
        .ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR = true,
    });

    const data = [_]u8{ 10, 20, 30, 40, 50, 60 };
    var buf: [8]u8 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    for (data) |b| list.append_one_assume_cap(b);
    var rw = RW.init(&list, {}, {}, .{});

    const d1 = try rw.seek_read_absolute(3, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    try Test.expect_equal_src(@as(i64, @intCast(d1)), 3, @src(), "seek absolute delta", .{});
    try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "seek absolute pos", .{});

    const d2 = try rw.seek_read(.FROM_READ_POS, -2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    try Test.expect_equal_src(@as(i64, @intCast(d2)), -2, @src(), "seek relative negative delta", .{});
    try Test.expect_equal_src(rw.local_read_pos, 1, @src(), "seek relative negative pos", .{});

    const d3 = try rw.seek_read_forward(.FROM_START_OF_DATA, 4, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    try Test.expect_equal_src(@as(i64, @intCast(d3)), 3, @src(), "seek forward delta", .{});
    try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "seek forward pos", .{});

    const d4 = try rw.seek_read(.FROM_END_OF_DATA, -3, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    try Test.expect_equal_src(@as(i64, @intCast(d4)), -1, @src(), "seek from end delta", .{});
    try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "seek from end pos", .{});

    _ = try rw.seek_read_forward(.FROM_READ_POS, 100, .CLAMP_SEEK_WITHIN_LIMITS);
    try Test.expect_equal_src(rw.local_read_pos, data.len, @src(), "seek forward clamps", .{});

    try Test.expect_specific_err_union_src(rw.seek_read_forward(.FROM_START_OF_DATA, 7, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS), Error.BYTE_READER_SEEK_READ_BEYOND_DATA_END, @src(), "seek forward beyond end", .{});
    try Test.expect_equal_src(rw.local_read_pos, data.len, @src(), "seek forward error preserves pos", .{});
    try Test.expect_equal_src(rw.err_info.?.op, Op.SEEK_READ_FORWARD, @src(), "seek forward error op", .{});

    try Test.expect_specific_err_union_src(rw.seek_read(.FROM_START_OF_DATA, 7, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS), Error.BYTE_READER_SEEK_READ_BEYOND_DATA_END, @src(), "seek beyond end via seek_read", .{});
    try Test.expect_equal_src(rw.err_info.?.op, Op.SEEK_READ, @src(), "seek_read error op", .{});

    _ = try rw.seek_read_backward(.FROM_READ_POS, 100, .CLAMP_SEEK_WITHIN_LIMITS);
    try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "seek backward clamps", .{});

    try Test.expect_specific_err_union_src(rw.seek_read_backward(.FROM_READ_POS, 1, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS), Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, @src(), "seek backward before start", .{});
    try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "seek backward error preserves pos", .{});
    try Test.expect_equal_src(rw.err_info.?.op, Op.SEEK_READ_BACKWARD, @src(), "seek backward error op", .{});

    try Test.expect_specific_err_union_src(rw.seek_read(.FROM_READ_POS, -1, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS), Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, @src(), "seek negative via seek_read", .{});
    try Test.expect_equal_src(rw.err_info.?.op, Op.SEEK_READ, @src(), "seek_read negative error op", .{});

    {
        var fw = RWRW.init(&list, {}, {}, .{});
        fw.local_write_pos = 2;
        var out: [4]u8 = undefined;
        try Test.expect_specific_err_union_src(fw.read_n_bytes(3, &out), Error.BYTE_READER_READ_BEYOND_WRITE_POS, @src(), "enforced read beyond write pos", .{});
        try Test.expect_equal_src(fw.err_info.?.op, Op.READ_N_BYTES, @src(), "enforced read error op", .{});
        try Test.expect_specific_err_union_src(fw.seek_read_backward(.FROM_END_OF_DATA, 0, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS), Error.BYTE_READER_SEEK_READ_BEYOND_WRITE_POS, @src(), "enforced backward seek beyond write pos", .{});
        try Test.expect_equal_src(fw.err_info.?.op, Op.SEEK_READ_BACKWARD, @src(), "enforced backward seek error op", .{});
        _ = try fw.seek_read_forward(.FROM_START_OF_DATA, 5, .CLAMP_SEEK_WITHIN_LIMITS);
        try Test.expect_equal_src(fw.local_read_pos, 2, @src(), "enforced forward seek clamps to write pos", .{});
    }
}

test "ByteReaderWriter -> typed up-to-n operations, views, and partial results" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });

    const fixed_data = [_]u8{ 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0xAA };
    var fixed_buf: [16]u8 = undefined;
    var fixed_list = L.from_slice_set_empty(fixed_buf[0..]);
    for (fixed_data) |b| fixed_list.append_one_assume_cap(b);

    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        var vals: [5]u16 = undefined;
        const n = try rw.read_up_to_n_types(u16, .BIG_ENDIAN, 5, &vals);
        try Test.expect_equal_src(n.elems, 3, @src(), "read_up_to_n_types partial count", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 0x1122), @src(), "read_up_to_n_types elem 0", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 0x3344), @src(), "read_up_to_n_types elem 1", .{});
        try Test.expect_equal_src(vals[2], @as(u16, 0x5566), @src(), "read_up_to_n_types elem 2", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "read_up_to_n_types advances", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        var vals: [5]u16 = undefined;
        const n = try rw.peek_up_to_n_types(u16, .BIG_ENDIAN, 5, &vals);
        try Test.expect_equal_src(n.elems, 3, @src(), "peek_up_to_n_types partial count", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 0x3344), @src(), "peek_up_to_n_types elem 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "peek_up_to_n_types preserves pos", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        const n = try rw.skip_read_up_to_n_types(u16, .NATIVE_ENDIAN, 5);
        try Test.expect_equal_src(n.elems, 3, @src(), "skip_read_up_to_n_types partial count", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "skip_read_up_to_n_types advances", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        const view = try rw.view_read_up_to_n_types(u16, .STATIC_LEN, 2);
        try Test.expect_equal_src(view.len, 2, @src(), "view_read_up_to_n_types len", .{});
        const view_bytes: [*]const u8 = @ptrCast(view.ptr);
        try Test.expect_slices_equal_t_src(u8, view_bytes[0..4], fixed_data[0..4], @src(), "view_read_up_to_n_types bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_read_up_to_n_types preserves pos", .{});
        const adv_view = try rw.view_advance_read_up_to_n_types(u16, .STATIC_LEN, 2);
        try Test.expect_equal_src(adv_view.len, 2, @src(), "view_advance_read_up_to_n_types len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "view_advance_read_up_to_n_types advances", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        const v1 = try rw.view_read_n_bytes(3);
        try Test.expect_slices_equal_t_src(u8, v1[0..3], fixed_data[0..3], @src(), "view_read_n bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_read_n preserves pos", .{});
        const v2 = try rw.view_read_up_to_n_bytes(100);
        try Test.expect_slices_equal_t_src(u8, v2, fixed_data[0..], @src(), "view_read_up_to_n bytes", .{});
        const v3 = try rw.view_advance_read_n_bytes(3);
        try Test.expect_slices_equal_t_src(u8, v3[0..3], fixed_data[0..3], @src(), "view_advance_read_n bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "view_advance_read_n advances", .{});
        const v4 = try rw.view_advance_read_up_to_n_bytes(100);
        try Test.expect_slices_equal_t_src(u8, v4, fixed_data[3..], @src(), "view_advance_read_up_to_n bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, fixed_data.len, @src(), "view_advance_read_up_to_n advances", .{});
    }

    // Varints: u16 40000, u16 300, then an incomplete trailing varint.
    const varint_data = [_]u8{ 0xC0, 0xB8, 0x02, 0xAC, 0x02, 0x80 };
    var varint_buf: [16]u8 = undefined;
    var varint_list = L.from_slice_set_empty(varint_buf[0..]);
    for (varint_data) |b| varint_list.append_one_assume_cap(b);

    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        var vals: [5]u16 = undefined;
        const res = try rw.read_up_to_n_types(u16, .VARINT, 5, &vals);
        try Test.expect_equal_src(res.elems, 2, @src(), "read_up_to_n_types_varint elems", .{});
        try Test.expect_equal_src(res.bytes, 5, @src(), "read_up_to_n_types_varint bytes", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 40000), @src(), "read_up_to_n_types_varint val 0", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 300), @src(), "read_up_to_n_types_varint val 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "read_up_to_n_types_varint advances", .{});
    }
    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        var vals: [5]u16 = undefined;
        const res = try rw.peek_up_to_n_types(u16, .VARINT, 5, &vals);
        try Test.expect_equal_src(res.elems, 2, @src(), "peek_up_to_n_types_varint elems", .{});
        try Test.expect_equal_src(res.bytes, 5, @src(), "peek_up_to_n_types_varint bytes", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 300), @src(), "peek_up_to_n_types_varint val 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "peek_up_to_n_types_varint preserves pos", .{});
    }
    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        const res = try rw.skip_read_up_to_n_types(u16, .VARINT, 5);
        try Test.expect_equal_src(res.elems, 2, @src(), "skip_read_up_to_n_types_varint elems", .{});
        try Test.expect_equal_src(res.bytes, 5, @src(), "skip_read_up_to_n_types_varint bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "skip_read_up_to_n_types_varint advances", .{});
    }
    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        const view = try rw.view_read_up_to_n_types(u16, .VARINT, 5);
        try Test.expect_slices_equal_t_src(u8, view, varint_data[0..5], @src(), "view_read_up_to_n_types_varint bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_read_up_to_n_types_varint preserves pos", .{});
        const adv_view = try rw.view_advance_read_up_to_n_types(u16, .VARINT, 5);
        try Test.expect_slices_equal_t_src(u8, adv_view, varint_data[0..5], @src(), "view_advance_read_up_to_n_types_varint bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "view_advance_read_up_to_n_types_varint advances", .{});
    }
    {
        const LR = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .RING_BUFFER);
        const RWR = ByteReaderWriter(LR.LIST_DEF, .{ .MODE = .READER_FIXED });
        var rbuf: [8]u8 = undefined;
        var rlist = LR.from_slice_set_empty(rbuf[0..]);
        rlist.root_offset = 7;
        for (varint_data) |b| rlist.append_one_assume_cap(b);
        var rrw = RWR.init(&rlist, {}, {}, .{});
        const view = try rrw.view_read_up_to_n_types(u16, .VARINT, 5);
        try Test.expect_equal_src(view[0].len + view[1].len, 5, @src(), "ring varint view total len", .{});
        try Test.expect_slices_equal_t_src(u8, view[0], varint_data[0..view[0].len], @src(), "ring varint view first slice", .{});
        try Test.expect_slices_equal_t_src(u8, view[1], varint_data[view[0].len..5], @src(), "ring varint view second slice", .{});
        try Test.expect_equal_src(rrw.local_read_pos, 0, @src(), "ring varint view preserves pos", .{});
    }
}

test "ByteReaderWriter -> exact n types operations and error position preservation" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });

    const fixed_data = [_]u8{ 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0xAA };
    var fixed_buf: [16]u8 = undefined;
    var fixed_list = L.from_slice_set_empty(fixed_buf[0..]);
    for (fixed_data) |b| fixed_list.append_one_assume_cap(b);

    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        var vals: [4]u16 = undefined;
        try Test.expect_equal_src((try rw.read_n_types(u16, .BIG_ENDIAN, 2, &vals)).elems, 2, @src(), "read_n_types count", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 0x3344), @src(), "read_n_types val 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "read_n_types advances", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        var vals: [4]u16 = undefined;
        try Test.expect_equal_src((try rw.peek_n_types(u16, .BIG_ENDIAN, 2, &vals)).elems, 2, @src(), "peek_n_types count", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 0x3344), @src(), "peek_n_types val 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "peek_n_types preserves pos", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        try Test.expect_equal_src((try rw.skip_read_n_types(u16, .NATIVE_ENDIAN, 2)).elems, 2, @src(), "skip_read_n_types count", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "skip_read_n_types advances", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        const view = try rw.view_read_n_types(u16, .STATIC_LEN, 2);
        try Test.expect_equal_src(view.len, 2, @src(), "view_read_n_types len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_read_n_types preserves pos", .{});
        const adv_view = try rw.view_advance_read_n_types(u16, .STATIC_LEN, 2);
        try Test.expect_equal_src(adv_view.len, 2, @src(), "view_advance_read_n_types len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "view_advance_read_n_types advances", .{});
    }

    // Exact operations fail on insufficient data and leave the read position unchanged.
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        var vals: [4]u16 = undefined;
        try Test.expect_specific_err_union_src(rw.read_n_types(u16, .BIG_ENDIAN, 4, &vals), Error.BYTE_READER_OUT_OF_DATA, @src(), "read_n_types partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "read_n_types error preserves pos", .{});
        try Test.expect_equal_src(rw.err_info.?.op, Op.READ_N_TYPES, @src(), "read_n_types error op", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        var vals: [4]u16 = undefined;
        try Test.expect_specific_err_union_src(rw.peek_n_types(u16, .BIG_ENDIAN, 4, &vals), Error.BYTE_READER_OUT_OF_DATA, @src(), "peek_n_types partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "peek_n_types error preserves pos", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        try Test.expect_specific_err_union_src(rw.skip_read_n_types(u16, .NATIVE_ENDIAN, 4), Error.BYTE_READER_OUT_OF_DATA, @src(), "skip_read_n_types partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "skip_read_n_types error preserves pos", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        try Test.expect_specific_err_union_src(rw.view_read_n_types(u16, .STATIC_LEN, 4), Error.BYTE_READER_OUT_OF_DATA, @src(), "view_read_n_types partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_read_n_types error preserves pos", .{});
        try Test.expect_specific_err_union_src(rw.view_advance_read_n_types(u16, .STATIC_LEN, 4), Error.BYTE_READER_OUT_OF_DATA, @src(), "view_advance_read_n_types partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_advance_read_n_types error preserves pos", .{});
    }

    const varint_data = [_]u8{ 0xC0, 0xB8, 0x02, 0xAC, 0x02, 0x80 };
    var varint_buf: [16]u8 = undefined;
    var varint_list = L.from_slice_set_empty(varint_buf[0..]);
    for (varint_data) |b| varint_list.append_one_assume_cap(b);

    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        var vals: [4]u16 = undefined;
        const res = try rw.read_n_types(u16, .VARINT, 2, &vals);
        try Test.expect_equal_src(res.elems, 2, @src(), "read_n_types_varint elems", .{});
        try Test.expect_equal_src(res.bytes, 5, @src(), "read_n_types_varint bytes", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 300), @src(), "read_n_types_varint val 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "read_n_types_varint advances", .{});
    }
    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        var vals: [4]u16 = undefined;
        const res = try rw.peek_n_types(u16, .VARINT, 2, &vals);
        try Test.expect_equal_src(res.elems, 2, @src(), "peek_n_types_varint elems", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "peek_n_types_varint preserves pos", .{});
    }
    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        const res = try rw.skip_read_n_types(u16, .VARINT, 2);
        try Test.expect_equal_src(res.bytes, 5, @src(), "skip_read_n_types_varint bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "skip_read_n_types_varint advances", .{});
    }
    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        const view = try rw.view_read_n_types(u16, .VARINT, 2);
        try Test.expect_slices_equal_t_src(u8, view, varint_data[0..5], @src(), "view_read_n_types_varint bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_read_n_types_varint preserves pos", .{});
        const adv_view = try rw.view_advance_read_n_types(u16, .VARINT, 2);
        try Test.expect_slices_equal_t_src(u8, adv_view, varint_data[0..5], @src(), "view_advance_read_n_types_varint bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "view_advance_read_n_types_varint advances", .{});
    }
    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        var vals: [4]u16 = undefined;
        try Test.expect_specific_err_union_src(rw.read_n_types(u16, .VARINT, 3, &vals), Error.BYTE_READER_OUT_OF_DATA, @src(), "read_n_types_varint partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "read_n_types_varint error preserves pos", .{});
        try Test.expect_specific_err_union_src(rw.peek_n_types(u16, .VARINT, 3, &vals), Error.BYTE_READER_OUT_OF_DATA, @src(), "peek_n_types_varint partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "peek_n_types_varint error preserves pos", .{});
        try Test.expect_specific_err_union_src(rw.skip_read_n_types(u16, .VARINT, 3), Error.BYTE_READER_OUT_OF_DATA, @src(), "skip_read_n_types_varint partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "skip_read_n_types_varint error preserves pos", .{});
        try Test.expect_specific_err_union_src(rw.view_read_n_types(u16, .VARINT, 3), Error.BYTE_READER_OUT_OF_DATA, @src(), "view_read_n_types_varint partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_read_n_types_varint error preserves pos", .{});
        try Test.expect_specific_err_union_src(rw.view_advance_read_n_types(u16, .VARINT, 3), Error.BYTE_READER_OUT_OF_DATA, @src(), "view_advance_read_n_types_varint partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_advance_read_n_types_varint error preserves pos", .{});
    }
}

test "ByteReaderWriter -> READS_REMOVE_BYTES behavior" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .READER_FIXED,
        .READS_REMOVE_BYTES_FROM_START_OF_LIST = true,
    });

    const data = [_]u8{ 1, 2, 3, 4, 5 };
    var buf: [8]u8 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    for (data) |b| list.append_one_assume_cap(b);
    var rw = RW.init(&list, {}, {}, .{});

    var out: [4]u8 = undefined;
    try rw.read_n_bytes(2, &out);
    try Test.expect_slices_equal_t_src(u8, out[0..2], data[0..2], @src(), "remove-mode read bytes", .{});
    try Test.expect_equal_src(list.get_len(), 3, @src(), "remove-mode list shortened", .{});
    try Test.expect_equal_src(rw.absolute_base_pos, 2, @src(), "remove-mode base advanced", .{});
    try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "remove-mode local pos reset", .{});
    try Test.expect_equal_src(list.get(0), 3, @src(), "remove-mode remaining data", .{});

    try Test.expect_specific_err_union_src(rw.seek_read_absolute(1, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS), Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, @src(), "remove-mode seek before base", .{});
    try Test.expect_equal_src(rw.err_info.?.op, Op.SEEK_READ_ABSOLUTE, @src(), "remove-mode seek error op", .{});

    const delta = try rw.seek_read_absolute(4, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    try Test.expect_equal_src(@as(i64, @intCast(delta)), 2, @src(), "remove-mode seek absolute delta", .{});
    try Test.expect_equal_src(rw.absolute_base_pos, 4, @src(), "remove-mode seek base advanced", .{});
    try Test.expect_equal_src(list.get_len(), 1, @src(), "remove-mode seek removed prefix", .{});
    try rw.read_n_bytes(1, &out);
    try Test.expect_equal_src(out[0], 5, @src(), "remove-mode read after seek", .{});
    try Test.expect_equal_src(list.get_len(), 0, @src(), "remove-mode list consumed", .{});
}

test "ByteReaderWriter -> generic read_op quantities and locations" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });
    const RWRW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_WRITER_FIXED });

    const data = [_]u8{ 0, 1, 2, 3, 4, 5, 6, 7 };
    var buf: [16]u8 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    for (data) |b| list.append_one_assume_cap(b);

    {
        var rw = RW.init(&list, {}, {}, .{});
        var out: [16]u8 = @splat(0xAA);

        const exact = try rw.read(.COPY, .bytes(), .EXACTLY, 3, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(exact.bytes, 3, @src(), "read_op exact bytes", .{});
        try Test.expect_equal_src(exact.elems, 3, @src(), "read_op exact elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..3], data[0..3], @src(), "read_op exact data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "read_op exact advances", .{});

        const kept = try rw.read(.COPY, .bytes(), .EXACTLY, 2, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(kept.bytes, 2, @src(), "read_op kept bytes", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[3..5], @src(), "read_op kept data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "read_op kept preserves pos", .{});

        const up = try rw.read(.COPY, .bytes(), .UP_TO, 100, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(up.bytes, 5, @src(), "read_op up_to bytes", .{});
        try Test.expect_equal_src(up.elems, 5, @src(), "read_op up_to elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..5], data[3..8], @src(), "read_op up_to data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 8, @src(), "read_op up_to advances", .{});

        const zero = try rw.read(.COPY, .bytes(), .UP_TO, 0, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(zero.bytes, 0, @src(), "read_op zero bytes", .{});
        try Test.expect_equal_src(zero.elems, 0, @src(), "read_op zero elems", .{});
        try Test.expect_equal_src(rw.local_read_pos, 8, @src(), "read_op zero preserves end pos", .{});

        _ = try rw.seek_read_absolute(1, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
        const to_end = try rw.read(.COPY, .bytes(), .UNTIL_END_OF_DATA, {}, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(to_end.bytes, 7, @src(), "read_op until end bytes", .{});
        try Test.expect_equal_src(to_end.elems, 7, @src(), "read_op until end elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..7], data[1..8], @src(), "read_op until end data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 8, @src(), "read_op until end advances", .{});
    }

    {
        var rw = RW.init(&list, {}, {}, .{});
        var vals: [5]u16 = @splat(0);

        const be = try rw.read(.COPY, .types(u16), .EXACTLY, 2, .AT_DATA_START, {}, .BIG_ENDIAN_BYTE_ORDER, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(be.bytes, 4, @src(), "read_op typed be bytes", .{});
        try Test.expect_equal_src(be.elems, 2, @src(), "read_op typed be elems", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 0x0001), @src(), "read_op typed be val 0", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 0x0203), @src(), "read_op typed be val 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "read_op typed kept pos", .{});

        const le = try rw.read(.COPY, .types(u16), .EXACTLY, 2, .AT_DATA_START, {}, .LITTLE_ENDIAN_BYTE_ORDER, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(le.elems, 2, @src(), "read_op typed le elems", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 0x0100), @src(), "read_op typed le val 0", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 0x0302), @src(), "read_op typed le val 1", .{});

        const upto = try rw.read(.COPY, .types(u16), .UP_TO, 5, .AT_READ_POS, {}, .BIG_ENDIAN_BYTE_ORDER, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(upto.elems, 4, @src(), "read_op typed up_to elems", .{});
        try Test.expect_equal_src(upto.bytes, 8, @src(), "read_op typed up_to bytes", .{});
        try Test.expect_equal_src(vals[3], @as(u16, 0x0607), @src(), "read_op typed up_to val 3", .{});
        try Test.expect_equal_src(rw.local_read_pos, 8, @src(), "read_op typed up_to advances", .{});

        rw.local_read_pos = 1;
        const tail = try rw.read(.COPY, .types(u16), .UNTIL_END_OF_DATA, {}, .AT_READ_POS, {}, .BIG_ENDIAN_BYTE_ORDER, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(tail.elems, 3, @src(), "read_op typed until end elems", .{});
        try Test.expect_equal_src(tail.bytes, 6, @src(), "read_op typed until end bytes", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 0x0102), @src(), "read_op typed until end val 0", .{});
        try Test.expect_equal_src(vals[2], @as(u16, 0x0506), @src(), "read_op typed until end val 2", .{});
        try Test.expect_equal_src(rw.local_read_pos, 7, @src(), "read_op typed until end advances", .{});
    }

    // Varint quantities, including stopping before a partial element at a byte limit.
    const vdata = [_]u8{ 0x01, 0xAC, 0x02, 0xC0, 0xB8, 0x02, 0x02 };
    var vbuf: [16]u8 = undefined;
    var vlist = L.from_slice_set_empty(vbuf[0..]);
    for (vdata) |b| vlist.append_one_assume_cap(b);

    {
        var rw = RW.init(&vlist, {}, {}, .{});
        var vals: [5]u16 = @splat(0);

        const exact = try rw.read(.COPY, .types(u16), .EXACTLY, 2, .AT_READ_POS, {}, .VARINT_ENCODING, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(exact.bytes, 3, @src(), "read_op varint exact bytes", .{});
        try Test.expect_equal_src(exact.elems, 2, @src(), "read_op varint exact elems", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 1), @src(), "read_op varint exact val 0", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 300), @src(), "read_op varint exact val 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "read_op varint exact advances", .{});

        const up = try rw.read(.COPY, .types(u16), .UP_TO, 5, .AT_READ_POS, {}, .VARINT_ENCODING, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(up.bytes, 4, @src(), "read_op varint up_to bytes", .{});
        try Test.expect_equal_src(up.elems, 2, @src(), "read_op varint up_to elems", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 40000), @src(), "read_op varint up_to val 0", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 2), @src(), "read_op varint up_to val 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 7, @src(), "read_op varint up_to advances", .{});
    }

    {
        var rw = RW.init(&vlist, {}, {}, .{});
        const ign = try rw.read(.IGNORE, .types(u16), .UNTIL_END_OF_DATA, {}, .AT_READ_POS, {}, .VARINT_ENCODING, .{}, .ADVANCE_READ_POS, {}, {});
        try Test.expect_equal_src(ign.bytes, 7, @src(), "read_op varint until end bytes", .{});
        try Test.expect_equal_src(ign.elems, 4, @src(), "read_op varint until end elems", .{});
        try Test.expect_equal_src(rw.local_read_pos, 7, @src(), "read_op varint until end advances", .{});

        _ = try rw.seek_read_absolute(0, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
        const partial = try rw.read(.IGNORE, .types(u16), .UNTIL_ABSOLUTE_POSITION, 2, .AT_READ_POS, {}, .VARINT_ENCODING, .{}, .ADVANCE_READ_POS, {}, {});
        try Test.expect_equal_src(partial.bytes, 1, @src(), "read_op varint limited bytes", .{});
        try Test.expect_equal_src(partial.elems, 1, @src(), "read_op varint limited elems", .{});
        try Test.expect_equal_src(rw.local_read_pos, 1, @src(), "read_op varint limited stops before partial", .{});
    }

    {
        var rw = RW.init(&list, {}, {}, .{});
        var out: [16]u8 = @splat(0);

        _ = try rw.read(.COPY, .bytes(), .EXACTLY, 2, .AT_ABSOLUTE_INDEX, 2, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out });
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[2..4], @src(), "read_op at absolute index", .{});

        _ = try rw.read(.COPY, .bytes(), .EXACTLY, 2, .AT_OFFSET_FROM_DATA_START, 6, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out });
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[6..8], @src(), "read_op at offset from data start", .{});

        const at_end = try rw.read(.COPY, .bytes(), .UP_TO, 4, .AT_DATA_END, {}, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(at_end.bytes, 0, @src(), "read_op at data end bytes", .{});
        try Test.expect_equal_src(at_end.elems, 0, @src(), "read_op at data end elems", .{});

        _ = try rw.read(.COPY, .bytes(), .EXACTLY, 2, .AT_OFFSET_FROM_DATA_END, -2, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out });
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[6..8], @src(), "read_op at signed offset from data end", .{});

        _ = try rw.read(.COPY, .bytes(), .EXACTLY, 2, .AT_NEG_OFFSET_FROM_DATA_END, 2, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out });
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[6..8], @src(), "read_op at negative offset from data end", .{});

        try Test.expect_specific_err_union_src(rw.read(.COPY, .bytes(), .EXACTLY, 1, .AT_POS_OFFSET_FROM_DATA_END, 2, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out }), Error.BYTE_READER_SEEK_READ_BEYOND_DATA_END, @src(), "read_op beyond data end", .{});
        try Test.expect_equal_src(rw.err_info.?.op, Op.READ_OP, @src(), "read_op beyond end error op", .{});
        try Test.expect_equal_src(std.meta.activeTag(rw.err_info.?.info), .SEEK_READ_BEYOND_DATA_END, @src(), "read_op beyond end error info", .{});

        rw.local_read_pos = 4;
        _ = try rw.read(.COPY, .bytes(), .EXACTLY, 2, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out });
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[4..6], @src(), "read_op at read pos", .{});

        _ = try rw.read(.COPY, .bytes(), .EXACTLY, 2, .AT_OFFSET_FROM_READ_POS, -1, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out });
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[3..5], @src(), "read_op at signed offset from read pos", .{});

        _ = try rw.read(.COPY, .bytes(), .EXACTLY, 2, .AT_POS_OFFSET_FROM_READ_POS, 2, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out });
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[6..8], @src(), "read_op at positive offset from read pos", .{});

        _ = try rw.read(.COPY, .bytes(), .EXACTLY, 2, .AT_NEG_OFFSET_FROM_READ_POS, 3, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out });
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[1..3], @src(), "read_op at negative offset from read pos", .{});

        try Test.expect_specific_err_union_src(rw.read(.COPY, .bytes(), .EXACTLY, 1, .AT_NEG_OFFSET_FROM_READ_POS, 5, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out }), Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, @src(), "read_op negative offset before read pos", .{});
        try Test.expect_equal_src(std.meta.activeTag(rw.err_info.?.info), .SEEK_READ_BEFORE_DATA_START, @src(), "read_op negative offset error info", .{});
        try Test.expect_specific_err_union_src(rw.read(.COPY, .bytes(), .EXACTLY, 1, .AT_OFFSET_FROM_READ_POS, -5, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out }), Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, @src(), "read_op signed offset before read pos", .{});

        rw.absolute_base_pos = 4;
        try Test.expect_specific_err_union_src(rw.read(.COPY, .bytes(), .EXACTLY, 1, .AT_ABSOLUTE_INDEX, 3, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out }), Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, @src(), "read_op absolute before base pos", .{});

        rw.absolute_base_pos = 0;
        rw.local_read_pos = 2;
        const to_abs = try rw.read(.COPY, .bytes(), .UNTIL_ABSOLUTE_POSITION, 5, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(to_abs.bytes, 3, @src(), "read_op until absolute bytes", .{});
        try Test.expect_equal_src(to_abs.elems, 3, @src(), "read_op until absolute elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..3], data[2..5], @src(), "read_op until absolute data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "read_op until absolute advances", .{});

        try Test.expect_specific_err_union_src(rw.read(.COPY, .bytes(), .UNTIL_ABSOLUTE_POSITION, 3, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out }), Error.BYTE_READER_LIMIT_BEFORE_START, @src(), "read_op absolute limit before read pos", .{});
        try Test.expect_equal_src(std.meta.activeTag(rw.err_info.?.info), .READ_LIMIT_BEFORE_START, @src(), "read_op absolute limit error info", .{});

        rw.absolute_base_pos = 4;
        rw.local_read_pos = 0;
        try Test.expect_specific_err_union_src(rw.read(.COPY, .bytes(), .UNTIL_ABSOLUTE_POSITION, 3, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out }), Error.BYTE_READER_LIMIT_BEFORE_START, @src(), "read_op absolute limit before base", .{});
    }

    {
        var rw = RWRW.init(&list, {}, {}, .{});
        var out: [16]u8 = @splat(0);
        rw.local_write_pos = 6;
        rw.local_read_pos = 2;

        _ = try rw.read(.COPY, .bytes(), .EXACTLY, 2, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out });
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[6..8], @src(), "read_op at write pos", .{});

        _ = try rw.read(.COPY, .bytes(), .EXACTLY, 2, .AT_OFFSET_FROM_WRITE_POS, -2, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out });
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[4..6], @src(), "read_op at signed offset from write pos", .{});

        _ = try rw.read(.COPY, .bytes(), .EXACTLY, 1, .AT_POS_OFFSET_FROM_WRITE_POS, 1, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(out[0], data[7], @src(), "read_op at positive offset from write pos", .{});

        _ = try rw.read(.COPY, .bytes(), .EXACTLY, 2, .AT_NEG_OFFSET_FROM_WRITE_POS, 2, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out });
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[4..6], @src(), "read_op at negative offset from write pos", .{});

        try Test.expect_specific_err_union_src(rw.read(.COPY, .bytes(), .EXACTLY, 1, .AT_NEG_OFFSET_FROM_WRITE_POS, 7, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out }), Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, @src(), "read_op negative offset before write pos", .{});

        rw.local_write_pos = 5;
        rw.local_read_pos = 1;
        const to_write = try rw.read(.COPY, .bytes(), .UNTIL_WRITE_POSITION, {}, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(to_write.bytes, 4, @src(), "read_op until write bytes", .{});
        try Test.expect_equal_src(to_write.elems, 4, @src(), "read_op until write elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..4], data[1..5], @src(), "read_op until write data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "read_op until write advances", .{});

        rw.local_read_pos = 6;
        try Test.expect_specific_err_union_src(rw.read(.COPY, .bytes(), .UNTIL_WRITE_POSITION, {}, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out }), Error.BYTE_READER_LIMIT_BEFORE_START, @src(), "read_op write limit before read pos", .{});
        try Test.expect_equal_src(std.meta.activeTag(rw.err_info.?.info), .READ_LIMIT_BEFORE_START, @src(), "read_op write limit error info", .{});
    }
}

test "ByteReaderWriter -> generic read_op delimiters and delimiter patterns" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });

    {
        const data = [_]u8{ 1, 2, 1, 2, 3, 1, 2, 2, 4, 5 };
        var buf: [16]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        for (data) |b| list.append_one_assume_cap(b);

        var rw = RW.init(&list, {}, {}, .{});
        var out: [16]u8 = @splat(0);

        const inc = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_INCLUDED, 2, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(inc.bytes, 2, @src(), "delimiter included bytes", .{});
        try Test.expect_equal_src(inc.elems, 2, @src(), "delimiter included elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[0..2], @src(), "delimiter included data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 2, @src(), "delimiter included advances", .{});

        const exc = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_EXCLUDED, 3, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(exc.bytes, 2, @src(), "delimiter excluded bytes", .{});
        try Test.expect_equal_src(exc.elems, 2, @src(), "delimiter excluded elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[2..4], @src(), "delimiter excluded data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "delimiter excluded advances", .{});

        const at_delim = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_INCLUDED, 3, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(at_delim.bytes, 1, @src(), "delimiter at cursor included bytes", .{});
        try Test.expect_equal_src(out[0], 3, @src(), "delimiter at cursor included data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "delimiter at cursor advances", .{});

        rw.local_read_pos = 0;
        const exc_at_start = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_EXCLUDED, 1, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(exc_at_start.bytes, 0, @src(), "delimiter at start excluded bytes", .{});
        try Test.expect_equal_src(exc_at_start.elems, 0, @src(), "delimiter at start excluded elems", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "delimiter at start excluded keeps pos", .{});

        const inc_at_start = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_INCLUDED, 1, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(inc_at_start.bytes, 1, @src(), "delimiter at start included bytes", .{});
        try Test.expect_equal_src(out[0], 1, @src(), "delimiter at start included data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 1, @src(), "delimiter at start included advances", .{});

        rw.local_read_pos = 0;
        const absent = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_EXCLUDED, 99, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(absent.bytes, data.len, @src(), "absent delimiter consumes all bytes", .{});
        try Test.expect_equal_src(absent.elems, data.len, @src(), "absent delimiter consumes all elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..data.len], data[0..], @src(), "absent delimiter data", .{});
        try Test.expect_equal_src(rw.local_read_pos, data.len, @src(), "absent delimiter advances to end", .{});
    }

    {
        const data = [_]u8{ 1, 2, 1, 2, 1, 3, 7, 1, 2, 1, 3, 9 };
        var buf: [16]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        for (data) |b| list.append_one_assume_cap(b);

        var rw = RW.init(&list, {}, {}, .{});
        var out: [16]u8 = @splat(0);
        const pattern = [_]u8{ 1, 2, 1, 3 };

        const excl = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_PATTERN_EXCLUDED, pattern[0..], .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(excl.bytes, 2, @src(), "pattern excluded overlapping bytes", .{});
        try Test.expect_equal_src(excl.elems, 2, @src(), "pattern excluded overlapping elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[0..2], @src(), "pattern excluded overlapping data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 2, @src(), "pattern excluded stops at match start", .{});

        rw.local_read_pos = 0;
        const incl = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_PATTERN_INCLUDED, pattern[0..], .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(incl.bytes, 6, @src(), "pattern included overlapping bytes", .{});
        try Test.expect_equal_src(incl.elems, 6, @src(), "pattern included overlapping elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..6], data[0..6], @src(), "pattern included overlapping data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "pattern included includes entire pattern", .{});

        rw.local_read_pos = 0;
        const at_start_excl = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_PATTERN_EXCLUDED, &.{ 1, 2 }, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(at_start_excl.bytes, 0, @src(), "pattern at start excluded bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "pattern at start excluded keeps pos", .{});

        const at_start_incl = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_PATTERN_INCLUDED, &.{ 1, 2 }, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(at_start_incl.bytes, 2, @src(), "pattern at start included bytes", .{});
        try Test.expect_equal_src(at_start_incl.elems, 2, @src(), "pattern at start included elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[0..2], @src(), "pattern at start included data", .{});

        rw.local_read_pos = 0;
        const absent = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_PATTERN_EXCLUDED, &.{ 9, 9 }, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(absent.bytes, data.len, @src(), "absent pattern consumes all bytes", .{});
        try Test.expect_equal_src(absent.elems, data.len, @src(), "absent pattern consumes all elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..data.len], data[0..], @src(), "absent pattern data", .{});
        try Test.expect_equal_src(rw.local_read_pos, data.len, @src(), "absent pattern advances to end", .{});

        rw.local_read_pos = 0;
        const empty_pattern: []const u8 = &.{};
        const empty_res = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_PATTERN_INCLUDED, empty_pattern, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(empty_res.bytes, 0, @src(), "empty pattern bytes", .{});
        try Test.expect_equal_src(empty_res.elems, 0, @src(), "empty pattern elems", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "empty pattern preserves pos", .{});
    }

    // Typed (multi-byte, big-endian) delimiters and patterns.
    {
        const data = [_]u8{ 0x00, 0x01, 0x00, 0x02, 0x00, 0x03, 0x00, 0x02, 0x00, 0x01 };
        var buf: [16]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        for (data) |b| list.append_one_assume_cap(b);

        var rw = RW.init(&list, {}, {}, .{});
        var vals: [8]u16 = @splat(0);

        const exc = try rw.read(.COPY, .types(u16), .UNTIL_DELIMITER_EXCLUDED, 2, .AT_READ_POS, {}, .BIG_ENDIAN_BYTE_ORDER, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(exc.bytes, 2, @src(), "typed delimiter excluded bytes", .{});
        try Test.expect_equal_src(exc.elems, 1, @src(), "typed delimiter excluded elems", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 1), @src(), "typed delimiter excluded val", .{});
        try Test.expect_equal_src(rw.local_read_pos, 2, @src(), "typed delimiter excluded advances", .{});

        const inc = try rw.read(.COPY, .types(u16), .UNTIL_DELIMITER_INCLUDED, 2, .AT_READ_POS, {}, .BIG_ENDIAN_BYTE_ORDER, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(inc.bytes, 2, @src(), "typed delimiter included bytes", .{});
        try Test.expect_equal_src(inc.elems, 1, @src(), "typed delimiter included elems", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 2), @src(), "typed delimiter included val", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "typed delimiter included advances", .{});

        rw.local_read_pos = 0;
        const pattern = [_]u16{ 2, 3 };
        const pat_excl = try rw.read(.COPY, .types(u16), .UNTIL_DELIMITER_PATTERN_EXCLUDED, pattern[0..], .AT_READ_POS, {}, .BIG_ENDIAN_BYTE_ORDER, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(pat_excl.bytes, 2, @src(), "typed pattern excluded bytes", .{});
        try Test.expect_equal_src(pat_excl.elems, 1, @src(), "typed pattern excluded elems", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 1), @src(), "typed pattern excluded val", .{});
        try Test.expect_equal_src(rw.local_read_pos, 2, @src(), "typed pattern excluded advances", .{});

        rw.local_read_pos = 0;
        const pat_incl = try rw.read(.COPY, .types(u16), .UNTIL_DELIMITER_PATTERN_INCLUDED, pattern[0..], .AT_READ_POS, {}, .BIG_ENDIAN_BYTE_ORDER, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(pat_incl.bytes, 6, @src(), "typed pattern included bytes", .{});
        try Test.expect_equal_src(pat_incl.elems, 3, @src(), "typed pattern included elems", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 1), @src(), "typed pattern included val 0", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 2), @src(), "typed pattern included val 1", .{});
        try Test.expect_equal_src(vals[2], @as(u16, 3), @src(), "typed pattern included val 2", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "typed pattern included advances", .{});
    }

    // Varint delimiters, varint patterns, and zigzag delimiters.
    {
        const data = [_]u8{ 0x09, 0x01, 0xAC, 0x02, 0x01, 0xAC, 0x02, 0x04 };
        var buf: [16]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        for (data) |b| list.append_one_assume_cap(b);

        var rw = RW.init(&list, {}, {}, .{});
        var vals: [8]u16 = @splat(0);

        const delim_excl = try rw.read(.COPY, .types(u16), .UNTIL_DELIMITER_EXCLUDED, 300, .AT_READ_POS, {}, .VARINT_ENCODING, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(delim_excl.bytes, 2, @src(), "varint delimiter excluded bytes", .{});
        try Test.expect_equal_src(delim_excl.elems, 2, @src(), "varint delimiter excluded elems", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 9), @src(), "varint delimiter excluded val 0", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 1), @src(), "varint delimiter excluded val 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 2, @src(), "varint delimiter excluded advances", .{});

        const delim_incl = try rw.read(.COPY, .types(u16), .UNTIL_DELIMITER_INCLUDED, 300, .AT_READ_POS, {}, .VARINT_ENCODING, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(delim_incl.bytes, 2, @src(), "varint delimiter included bytes", .{});
        try Test.expect_equal_src(delim_incl.elems, 1, @src(), "varint delimiter included elems", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 300), @src(), "varint delimiter included val", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "varint delimiter included advances", .{});

        rw.local_read_pos = 0;
        const pattern = [_]u16{ 1, 300 };
        const pat_excl = try rw.read(.COPY, .types(u16), .UNTIL_DELIMITER_PATTERN_EXCLUDED, pattern[0..], .AT_READ_POS, {}, .VARINT_ENCODING, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(pat_excl.bytes, 1, @src(), "varint pattern excluded bytes", .{});
        try Test.expect_equal_src(pat_excl.elems, 1, @src(), "varint pattern excluded elems", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 9), @src(), "varint pattern excluded val", .{});
        try Test.expect_equal_src(rw.local_read_pos, 1, @src(), "varint pattern excluded advances", .{});

        rw.local_read_pos = 0;
        const pat_incl = try rw.read(.COPY, .types(u16), .UNTIL_DELIMITER_PATTERN_INCLUDED, pattern[0..], .AT_READ_POS, {}, .VARINT_ENCODING, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(pat_incl.bytes, 4, @src(), "varint pattern included bytes", .{});
        try Test.expect_equal_src(pat_incl.elems, 3, @src(), "varint pattern included elems", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 9), @src(), "varint pattern included val 0", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 1), @src(), "varint pattern included val 1", .{});
        try Test.expect_equal_src(vals[2], @as(u16, 300), @src(), "varint pattern included val 2", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "varint pattern included advances", .{});
    }

    {
        const data = [_]u8{ 0x03, 0x0A, 0x01 };
        var buf: [8]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        for (data) |b| list.append_one_assume_cap(b);

        var rw = RW.init(&list, {}, {}, .{});
        var vals: [4]i16 = @splat(0);

        const excl = try rw.read(.COPY, .types(i16), .UNTIL_DELIMITER_EXCLUDED, 5, .AT_READ_POS, {}, .VARINT_ZIGZAG_ENCODING, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(excl.bytes, 1, @src(), "zigzag delimiter excluded bytes", .{});
        try Test.expect_equal_src(excl.elems, 1, @src(), "zigzag delimiter excluded elems", .{});
        try Test.expect_equal_src(vals[0], @as(i16, -2), @src(), "zigzag delimiter excluded val", .{});
        try Test.expect_equal_src(rw.local_read_pos, 1, @src(), "zigzag delimiter excluded advances", .{});

        const incl = try rw.read(.COPY, .types(i16), .UNTIL_DELIMITER_INCLUDED, 5, .AT_READ_POS, {}, .VARINT_ZIGZAG_ENCODING, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(incl.bytes, 1, @src(), "zigzag delimiter included bytes", .{});
        try Test.expect_equal_src(incl.elems, 1, @src(), "zigzag delimiter included elems", .{});
        try Test.expect_equal_src(vals[0], @as(i16, 5), @src(), "zigzag delimiter included val", .{});
        try Test.expect_equal_src(rw.local_read_pos, 2, @src(), "zigzag delimiter included advances", .{});
    }

    // Delimiters and patterns spanning a ring-buffer wrap.
    {
        const LR = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .RING_BUFFER);
        const RWR = ByteReaderWriter(LR.LIST_DEF, .{ .MODE = .READER_FIXED });
        const data = [_]u8{ 4, 5, 6, 1, 2, 3, 7, 8 };
        var buf: [10]u8 = undefined;
        var list = LR.from_slice_set_empty(buf[0..]);
        list.root_offset = 6;
        for (data) |b| list.append_one_assume_cap(b);

        var rw = RWR.init(&list, {}, {}, .{});
        var out: [16]u8 = @splat(0);

        const delim = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_EXCLUDED, 7, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(delim.bytes, 6, @src(), "ring delimiter bytes", .{});
        try Test.expect_equal_src(delim.elems, 6, @src(), "ring delimiter elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..6], data[0..6], @src(), "ring delimiter data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "ring delimiter advances", .{});

        rw.local_read_pos = 0;
        const pattern = [_]u8{ 1, 2, 3 };
        const pat_excl = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_PATTERN_EXCLUDED, pattern[0..], .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(pat_excl.bytes, 3, @src(), "ring pattern excluded bytes", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..3], data[0..3], @src(), "ring pattern excluded data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "ring pattern excluded advances", .{});

        rw.local_read_pos = 0;
        const pat_incl = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_PATTERN_INCLUDED, pattern[0..], .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(pat_incl.bytes, 6, @src(), "ring pattern included bytes", .{});
        try Test.expect_equal_src(pat_incl.elems, 6, @src(), "ring pattern included elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..6], data[0..6], @src(), "ring pattern included data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "ring pattern included advances", .{});
    }
}

test "ByteReaderWriter -> generic read_op usages and encodings" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });

    const data = [_]u8{ 10, 20, 30, 40, 50, 60, 70, 80 };
    var buf: [16]u8 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    for (data) |b| list.append_one_assume_cap(b);

    {
        var rw = RW.init(&list, {}, {}, .{});
        const ign = try rw.read(.IGNORE, .bytes(), .UNTIL_DELIMITER_EXCLUDED, 40, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, {});
        try Test.expect_equal_src(ign.bytes, 3, @src(), "read_op ignore delimiter bytes", .{});
        try Test.expect_equal_src(ign.elems, 3, @src(), "read_op ignore delimiter elems", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "read_op ignore advances", .{});

        const pattern = [_]u8{ 50, 60 };
        const vres = try rw.read(.VIEW, .bytes(), .UNTIL_DELIMITER_PATTERN_EXCLUDED, pattern[0..], .AT_READ_POS, {}, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, {});
        try Test.expect_equal_src(vres.bytes, 1, @src(), "read_op view pattern bytes", .{});
        try Test.expect_equal_src(vres.elems, 1, @src(), "read_op view pattern elems", .{});
        try Test.expect_slices_equal_t_src(u8, vres.view, data[3..4], @src(), "read_op view pattern data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "read_op view pattern preserves pos", .{});

        const vraw = try rw.read(.VIEW, .bytes(), .EXACTLY, 3, .AT_DATA_START, {}, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, {});
        try Test.expect_equal_src(vraw.bytes, 3, @src(), "read_op view bytes", .{});
        try Test.expect_slices_equal_t_src(u8, vraw.view, data[0..3], @src(), "read_op view bytes data", .{});

        const v8 = try rw.read(.VIEW, .types(u8), .EXACTLY, 3, .AT_DATA_START, {}, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, {});
        try Test.expect_equal_src(v8.bytes, 3, @src(), "read_op view u8 bytes", .{});
        try Test.expect_equal_src(v8.elems, 3, @src(), "read_op view u8 elems", .{});
        try Test.expect_equal_src(v8.view.len, 3, @src(), "read_op view u8 len", .{});
        try Test.expect_slices_equal_t_src(u8, v8.view, data[0..3], @src(), "read_op view u8 data", .{});

        rw.local_read_pos = 3;
        const vtype = try rw.read(.VIEW, .types(u16), .UNTIL_END_OF_DATA, {}, .AT_READ_POS, {}, .BIG_ENDIAN_BYTE_ORDER, .{}, .ADVANCE_READ_POS, {}, {});
        try Test.expect_equal_src(vtype.bytes, 4, @src(), "read_op view u16 until end bytes", .{});
        try Test.expect_equal_src(vtype.elems, 2, @src(), "read_op view u16 until end elems", .{});
        try Test.expect_equal_src(vtype.view.len, 2, @src(), "read_op view u16 len", .{});
        const vtype_bytes: [*]const u8 = @ptrCast(vtype.view.ptr);
        try Test.expect_slices_equal_t_src(u8, vtype_bytes[0..4], data[3..7], @src(), "read_op view u16 raw bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 7, @src(), "read_op view u16 until end advances", .{});
    }

    {
        var rw = RW.init(&list, {}, {}, .{});
        var out: [8]u8 = @splat(0);

        const rawv = try rw.read(.COPY, .bytes(), .EXACTLY, 2, .AT_READ_POS, {}, .VARINT_ENCODING, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(rawv.bytes, 2, @src(), "read_op bytes with varint encoding bytes", .{});
        try Test.expect_equal_src(rawv.elems, 2, @src(), "read_op bytes with varint encoding elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[0..2], @src(), "read_op bytes with varint encoding data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 2, @src(), "read_op bytes with varint encoding advances", .{});
    }

    {
        const zdata = [_]u8{ 0x03, 0x0A };
        var zbuf: [8]u8 = undefined;
        var zlist = L.from_slice_set_empty(zbuf[0..]);
        for (zdata) |b| zlist.append_one_assume_cap(b);

        var rw = RW.init(&zlist, {}, {}, .{});
        var vals: [4]i16 = @splat(0);

        const zres = try rw.read(.COPY, .types(i16), .EXACTLY, 2, .AT_READ_POS, {}, .VARINT_ZIGZAG_ENCODING, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(zres.bytes, 2, @src(), "read_op zigzag bytes", .{});
        try Test.expect_equal_src(zres.elems, 2, @src(), "read_op zigzag elems", .{});
        try Test.expect_equal_src(vals[0], @as(i16, -2), @src(), "read_op zigzag val 0", .{});
        try Test.expect_equal_src(vals[1], @as(i16, 5), @src(), "read_op zigzag val 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 2, @src(), "read_op zigzag advances", .{});

        const zview = try rw.read(.VIEW, .types(i16), .EXACTLY, 2, .AT_DATA_START, {}, .VARINT_ZIGZAG_ENCODING, .{}, .KEEP_SAME_READ_POS, {}, {});
        try Test.expect_equal_src(zview.bytes, 2, @src(), "read_op zigzag view bytes", .{});
        try Test.expect_equal_src(zview.elems, 2, @src(), "read_op zigzag view elems", .{});
        try Test.expect_slices_equal_t_src(u8, zview.view, zdata[0..], @src(), "read_op zigzag view data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 2, @src(), "read_op zigzag view preserves pos", .{});
    }
}

test "ByteReaderWriter -> generic read_op with source stream and remove mode" {
    const LA = ListAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW_STREAM = ByteReaderWriter(LA.LIST_DEF, .{
        .MODE = .READER_WITH_SOURCE_STREAM,
        .GROWTH_CHUNK_SIZE = 4,
    });
    const alloc = std.testing.allocator;

    {
        const source = [_]u8{ 2, 3, 9, 4, 5 };
        var source_reader = std.Io.Reader.fixed(&source);
        var list = LA.allocate_new(1, alloc);
        defer list.free(alloc);
        list.append_one(1, alloc);
        var rw = RW_STREAM.init(&list, alloc, &source_reader, .{});
        var out: [8]u8 = @splat(0);

        const delim = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_INCLUDED, 3, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, .STREAM_IN_EXTRA_DATA_IF_NEEDED, .{ .dest = &out });
        try Test.expect_equal_src(delim.bytes, 3, @src(), "stream delimiter bytes", .{});
        try Test.expect_equal_src(delim.elems, 3, @src(), "stream delimiter elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..3], &.{ 1, 2, 3 }, @src(), "stream delimiter data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "stream delimiter advances", .{});
        try Test.expect_equal_src(list.get_len(), 3, @src(), "stream delimiter filled list", .{});

        const rest = try rw.read(.COPY, .bytes(), .UP_TO, 10, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, .STREAM_IN_EXTRA_DATA_IF_NEEDED, .{ .dest = &out });
        try Test.expect_equal_src(rest.bytes, 3, @src(), "stream up_to bytes", .{});
        try Test.expect_equal_src(rest.elems, 3, @src(), "stream up_to elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..3], &.{ 9, 4, 5 }, @src(), "stream up_to data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "stream up_to advances", .{});
    }

    // Pattern spanning the already-buffered data and newly streamed data.
    {
        const source = [_]u8{ 3, 8, 7 };
        var source_reader = std.Io.Reader.fixed(&source);
        var list = LA.allocate_new(2, alloc);
        defer list.free(alloc);
        list.append_one(1, alloc);
        list.append_one(2, alloc);
        var rw = RW_STREAM.init(&list, alloc, &source_reader, .{});
        var out: [8]u8 = @splat(0);
        const pattern = [_]u8{ 2, 3 };

        const excl = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_PATTERN_EXCLUDED, pattern[0..], .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, .STREAM_IN_EXTRA_DATA_IF_NEEDED, .{ .dest = &out });
        try Test.expect_equal_src(excl.bytes, 1, @src(), "stream pattern excluded bytes", .{});
        try Test.expect_equal_src(excl.elems, 1, @src(), "stream pattern excluded elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..1], &.{1}, @src(), "stream pattern excluded data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 1, @src(), "stream pattern excluded advances", .{});
        try Test.expect_equal_src(list.get_len(), 3, @src(), "stream pattern filled list", .{});

        const incl = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_PATTERN_INCLUDED, pattern[0..], .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, .STREAM_IN_EXTRA_DATA_IF_NEEDED, .{ .dest = &out });
        try Test.expect_equal_src(incl.bytes, 2, @src(), "stream pattern included bytes", .{});
        try Test.expect_equal_src(incl.elems, 2, @src(), "stream pattern included elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..2], &.{ 2, 3 }, @src(), "stream pattern included data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "stream pattern included advances", .{});
    }

    // Explicitly opting out of streaming must leave the source untouched.
    {
        const source = [_]u8{ 5, 6 };
        var source_reader = std.Io.Reader.fixed(&source);
        var list = LA.allocate_new(2, alloc);
        defer list.free(alloc);
        list.append_one(1, alloc);
        list.append_one(2, alloc);
        var rw = RW_STREAM.init(&list, alloc, &source_reader, .{});
        var out: [8]u8 = @splat(0);

        const no_stream = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_INCLUDED, 9, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, .DO_NOT_STREAM_IN_DATA, .{ .dest = &out });
        try Test.expect_equal_src(no_stream.bytes, 2, @src(), "no-stream read bytes", .{});
        try Test.expect_equal_src(no_stream.elems, 2, @src(), "no-stream read elems", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..2], &.{ 1, 2 }, @src(), "no-stream read data", .{});
        try Test.expect_equal_src(list.get_len(), 2, @src(), "no-stream does not fill list", .{});

        var more: [2]u8 = undefined;
        try rw.read_n_bytes(2, &more);
        try Test.expect_slices_equal_t_src(u8, &more, &.{ 5, 6 }, @src(), "stream source remains after no-stream read", .{});
    }

    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW_REMOVE = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .READER_FIXED,
        .READS_REMOVE_BYTES_FROM_START_OF_LIST = true,
    });
    const data = [_]u8{ 1, 2, 3, 4, 5, 6 };
    var buf: [8]u8 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    for (data) |b| list.append_one_assume_cap(b);
    var rw = RW_REMOVE.init(&list, {}, {}, .{});
    var out: [8]u8 = @splat(0);

    const first = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_EXCLUDED, 4, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
    try Test.expect_equal_src(first.bytes, 3, @src(), "remove-mode read_op bytes", .{});
    try Test.expect_equal_src(first.elems, 3, @src(), "remove-mode read_op elems", .{});
    try Test.expect_slices_equal_t_src(u8, out[0..3], data[0..3], @src(), "remove-mode read_op data", .{});
    try Test.expect_equal_src(list.get_len(), 3, @src(), "remove-mode read_op list shortened", .{});
    try Test.expect_equal_src(list.get(0), 4, @src(), "remove-mode read_op leaves delimiter", .{});
    try Test.expect_equal_src(rw.absolute_base_pos, 3, @src(), "remove-mode read_op base advanced", .{});
    try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "remove-mode read_op local pos reset", .{});

    const second = try rw.read(.COPY, .bytes(), .EXACTLY, 2, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
    try Test.expect_equal_src(second.bytes, 2, @src(), "remove-mode read_op second bytes", .{});
    try Test.expect_slices_equal_t_src(u8, out[0..2], data[3..5], @src(), "remove-mode read_op second data", .{});
    try Test.expect_equal_src(list.get_len(), 1, @src(), "remove-mode read_op second list shortened", .{});
    try Test.expect_equal_src(list.get(0), 6, @src(), "remove-mode read_op second remaining data", .{});
    try Test.expect_equal_src(rw.absolute_base_pos, 5, @src(), "remove-mode read_op second base advanced", .{});
}

test "ByteReaderWriter -> generic read_op clamped locations and start offset" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });
    const RWRW = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .READER_WRITER_FIXED,
        .ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR = true,
    });

    const data = [_]u8{ 0, 1, 2, 3, 4, 5, 6, 7 };
    var buf: [16]u8 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    for (data) |b| list.append_one_assume_cap(b);

    {
        var rw = RW.init(&list, {}, {}, .{});
        var out: [8]u8 = @splat(0);
        rw.local_read_pos = 5;

        const back = try rw.read(.COPY, .bytes(), .EXACTLY, 2, .AT_NEG_OFFSET_FROM_DATA_END_CLAMPED, 100, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_slices_equal_t_src(u8, out[0..2], data[0..2], @src(), "clamped backward read data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 2, @src(), "clamped backward read advances from clamped start", .{});
        try Test.expect_equal_src(@as(i64, @intCast(back.offset_from_original_pos_to_start_pos)), -5, @src(), "clamped backward start offset", .{});

        rw.local_read_pos = 1;
        const back2 = try rw.read(.COPY, .bytes(), .EXACTLY, 1, .AT_OFFSET_FROM_READ_POS_CLAMPED, -10, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(out[0], data[0], @src(), "clamped signed backward read data", .{});
        try Test.expect_equal_src(@as(i64, @intCast(back2.offset_from_original_pos_to_start_pos)), -1, @src(), "clamped signed backward start offset", .{});

        rw.local_read_pos = 3;
        const fwd = try rw.read(.COPY, .bytes(), .UP_TO, 2, .AT_ABSOLUTE_INDEX_CLAMPED, 100, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(fwd.bytes, 0, @src(), "clamped forward at data end bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 8, @src(), "clamped forward advances to data end", .{});
        try Test.expect_equal_src(@as(i64, @intCast(fwd.offset_from_original_pos_to_start_pos)), 5, @src(), "clamped forward start offset", .{});
    }

    {
        var rw = RWRW.init(&list, {}, {}, .{});
        var out: [8]u8 = @splat(0);
        rw.local_write_pos = 6;
        rw.local_read_pos = 2;

        const fwd = try rw.read(.COPY, .bytes(), .UP_TO, 2, .AT_ABSOLUTE_INDEX_CLAMPED, 100, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(fwd.bytes, 0, @src(), "clamped to write pos bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "clamped to write pos advances", .{});
        try Test.expect_equal_src(@as(i64, @intCast(fwd.offset_from_original_pos_to_start_pos)), 4, @src(), "clamped to write pos offset", .{});

        rw.local_write_pos = 3;
        rw.local_read_pos = 2;
        const back = try rw.read(.COPY, .bytes(), .EXACTLY, 1, .AT_OFFSET_FROM_WRITE_POS_CLAMPED, -10, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(out[0], data[0], @src(), "clamped write-relative backward data", .{});
        try Test.expect_equal_src(@as(i64, @intCast(back.offset_from_original_pos_to_start_pos)), -2, @src(), "clamped write-relative backward offset", .{});
    }

    {
        const LA = ListAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
        const RW_STREAM = ByteReaderWriter(LA.LIST_DEF, .{
            .MODE = .READER_WITH_SOURCE_STREAM,
            .GROWTH_CHUNK_SIZE = 4,
        });
        const alloc = std.testing.allocator;

        const source = [_]u8{ 3, 4, 5, 6 };
        var source_reader = std.Io.Reader.fixed(&source);
        var stream_list = LA.allocate_new(2, alloc);
        defer stream_list.free(alloc);
        stream_list.append_one(1, alloc);
        stream_list.append_one(2, alloc);
        var rw = RW_STREAM.init(&stream_list, alloc, &source_reader, .{});
        var out: [8]u8 = @splat(0);

        const reached = try rw.read(.COPY, .bytes(), .EXACTLY, 1, .AT_OFFSET_FROM_DATA_END_CLAMPED, 2, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, .STREAM_IN_EXTRA_DATA_IF_NEEDED, .{ .dest = &out });
        try Test.expect_equal_src(out[0], 5, @src(), "clamped streamed start data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "clamped streamed start advances", .{});
        try Test.expect_equal_src(@as(i64, @intCast(reached.offset_from_original_pos_to_start_pos)), 4, @src(), "clamped streamed start offset", .{});
    }

    {
        const LA = ListAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
        const RW_STREAM = ByteReaderWriter(LA.LIST_DEF, .{
            .MODE = .READER_WITH_SOURCE_STREAM,
            .GROWTH_CHUNK_SIZE = 4,
        });
        const alloc = std.testing.allocator;

        const source = [_]u8{ 3, 4 };
        var source_reader = std.Io.Reader.fixed(&source);
        var stream_list = LA.allocate_new(2, alloc);
        defer stream_list.free(alloc);
        stream_list.append_one(1, alloc);
        stream_list.append_one(2, alloc);
        var rw = RW_STREAM.init(&stream_list, alloc, &source_reader, .{});
        var out: [8]u8 = @splat(0);

        const partial = try rw.read(.COPY, .bytes(), .UP_TO, 1, .AT_OFFSET_FROM_DATA_END_CLAMPED, 10, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, .STREAM_IN_EXTRA_DATA_IF_NEEDED, .{ .dest = &out });
        try Test.expect_equal_src(partial.bytes, 0, @src(), "clamped partial stream bytes", .{});
        try Test.expect_equal_src(stream_list.get_len(), 4, @src(), "clamped partial stream filled list", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "clamped partial stream clamps to reached end", .{});
        try Test.expect_equal_src(@as(i64, @intCast(partial.offset_from_original_pos_to_start_pos)), 4, @src(), "clamped partial stream start offset", .{});
    }
}

test "ByteReaderWriter -> write_op quantities, views, and ignore" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .WRITER_FIXED });
    const RRW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_WRITER_FIXED });
    const RR = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });

    {
        var buf: [16]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        var w = RW.init(&list, {}, {}, .{});
        const src = [_]u8{ 1, 2, 3, 4, 5, 6 };

        const exact = try w.write_op(.COPY, .bytes(), .EXACTLY, 3, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(exact.bytes, 3, @src(), "write_op exact bytes", .{});
        try Test.expect_equal_src(exact.elems, 3, @src(), "write_op exact elems", .{});
        try Test.expect_equal_src(w.local_write_pos, 3, @src(), "write_op exact advances", .{});
        try Test.expect_equal_src(list.get_len(), 3, @src(), "write_op exact grows len", .{});
        try Test.expect_slices_equal_t_src(u8, list.zig_slice(0, 3), src[0..3], @src(), "write_op exact data", .{});

        w.local_write_pos = 0;
        const until_abs = try w.write_op(.COPY, .bytes(), .UNTIL_ABSOLUTE_POSITION, 5, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(until_abs.bytes, 5, @src(), "write_op until abs bytes", .{});
        try Test.expect_slices_equal_t_src(u8, list.zig_slice(0, 5), src[0..5], @src(), "write_op until abs data", .{});

        var ign = RW.init(&list, {}, {}, .{});
        ign.local_write_pos = 5;
        const ig = try ign.write_op(.IGNORE, .types(u16), .EXACTLY, 2, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, {});
        try Test.expect_equal_src(ig.bytes, 4, @src(), "write_op ignore bytes", .{});
        try Test.expect_equal_src(ig.elems, 2, @src(), "write_op ignore elems", .{});
        try Test.expect_equal_src(ign.local_write_pos, 9, @src(), "write_op ignore advances", .{});
        try Test.expect_equal_src(list.get_len(), 9, @src(), "write_op ignore grows len", .{});
    }

    {
        var buf: [5]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        var w = RW.init(&list, {}, {}, .{});
        const src = [_]u8{ 1, 2, 3, 4, 5, 6 };
        const up = try w.write_op(.COPY, .bytes(), .UP_TO, 6, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(up.bytes, 5, @src(), "write_op up_to partial bytes", .{});
        try Test.expect_equal_src(up.elems, 5, @src(), "write_op up_to partial elems", .{});
        try Test.expect_equal_src(w.local_write_pos, 5, @src(), "write_op up_to partial advances", .{});
        try Test.expect_slices_equal_t_src(u8, list.zig_slice(0, 5), src[0..5], @src(), "write_op up_to partial data", .{});
    }

    {
        const free_src = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8, 9 };
        var buf: [7]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        var w = RW.init(&list, {}, {}, .{});
        const free = try w.write_op(.COPY, .bytes(), .UNTIL_END_OF_FREE_SPACE, {}, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &free_src });
        try Test.expect_equal_src(free.bytes, 7, @src(), "write_op until free bytes", .{});
        try Test.expect_equal_src(w.local_write_pos, 7, @src(), "write_op until free advances", .{});
        try Test.expect_slices_equal_t_src(u8, list.zig_slice(0, 7), free_src[0..7], @src(), "write_op until free data", .{});
    }

    {
        var buf: [12]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        const src = [_]u8{ 10, 20, 30, 40, 50, 60 };
        var w = RRW.init(&list, {}, {}, .{});
        const first = try w.write_op(.COPY, .bytes(), .EXACTLY, 6, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(first.bytes, 6, @src(), "write_op until read setup bytes", .{});
        w.local_write_pos = 0;
        w.local_read_pos = 4;
        const to_read = try w.write_op(.COPY, .bytes(), .UNTIL_READ_POSITION, {}, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, .{ .src = &[_]u8{ 7, 8, 9, 10 } });
        try Test.expect_equal_src(to_read.bytes, 4, @src(), "write_op until read bytes", .{});
        try Test.expect_slices_equal_t_src(u8, list.zig_slice(0, 4), &[_]u8{ 7, 8, 9, 10 }, @src(), "write_op until read data", .{});
    }

    {
        var buf: [16]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        var w = RW.init(&list, {}, {}, .{});
        const v = try w.write_op(.VIEW, .bytes(), .EXACTLY, 3, .AT_ABSOLUTE_INDEX, 10, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, {});
        try Test.expect_equal_src(v.bytes, 3, @src(), "write_op view unused bytes", .{});
        try Test.expect_equal_src(v.view.len, 3, @src(), "write_op view unused len", .{});
        try Test.expect_equal_src(v.offset_from_original_pos_to_start_pos, 10, @src(), "write_op view unused offset", .{});
        try Test.expect_equal_src(list.get_len(), 13, @src(), "write_op view extends len over garbage", .{});
        try Test.expect_equal_src(w.local_write_pos, 0, @src(), "write_op view keep pos", .{});

        v.view[0] = 0xAA;
        v.view[1] = 0xBB;
        v.view[2] = 0xCC;
        var r = RR.init(&list, {}, {}, .{});
        var out: [3]u8 = @splat(0);
        _ = try r.read(.COPY, .bytes(), .EXACTLY, 3, .AT_ABSOLUTE_INDEX, 10, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &out });
        try Test.expect_slices_equal_t_src(u8, &out, &[_]u8{ 0xAA, 0xBB, 0xCC }, @src(), "write_op view filled bytes readable", .{});

        const av = try w.write_op(.VIEW, .types(u16), .EXACTLY, 2, .AT_DATA_START, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, {});
        try Test.expect_equal_src(av.view.len, 2, @src(), "write_op view typed len", .{});
        try Test.expect_equal_src(w.local_write_pos, 4, @src(), "write_op view advance", .{});
        av.view[0] = 0x1234;
        av.view[1] = 0x5678;
        var typed_out: [2]u16 = @splat(0);
        var rt = RR.init(&list, {}, {}, .{});
        _ = try rt.read_n_types(u16, .NATIVE_ENDIAN, 2, &typed_out);
        try Test.expect_equal_src(typed_out[0], @as(u16, 0x1234), @src(), "write_op typed view value 0", .{});
        try Test.expect_equal_src(typed_out[1], @as(u16, 0x5678), @src(), "write_op typed view value 1", .{});
    }

    {
        var buf: [16]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        var w = RW.init(&list, {}, {}, .{});
        const v = [_]u16{ 300, 40000 };
        const wr = try w.write_op(.COPY, .types(u16), .EXACTLY, 2, .AT_DATA_START, {}, .VARINT_ENCODING, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &v });
        try Test.expect_equal_src(wr.bytes, 5, @src(), "write_op varint view setup bytes", .{});
        const vv = try w.write_op(.VIEW, .types(u16), .EXACTLY, 2, .AT_DATA_START, {}, .VARINT_ENCODING, .{}, .KEEP_SAME_WRITE_POS, {}, {});
        try Test.expect_equal_src(vv.bytes, 5, @src(), "write_op varint view bytes", .{});
        try Test.expect_equal_src(vv.elems, 2, @src(), "write_op varint view elems", .{});
        try Test.expect_slices_equal_t_src(u8, vv.view, list.zig_slice(0, 5), @src(), "write_op varint view data", .{});
    }
}

test "ByteReaderWriter -> write_op locations, clamping, errors, and cursor enforcement" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .WRITER_FIXED });
    const RRW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_WRITER_FIXED });
    const RRF = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .READER_WRITER_FIXED,
        .ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR = true,
    });

    const data = [_]u8{ 0, 1, 2, 3, 4, 5, 6, 7 };
    var buf: [12]u8 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    for (data) |b| list.append_one_assume_cap(b);
    const src = [_]u8{ 0xA0, 0xA1, 0xA2, 0xA3, 0xA4 };

    {
        var w = RW.init(&list, {}, {}, .{});
        _ = try w.write_op(.COPY, .bytes(), .EXACTLY, 2, .AT_ABSOLUTE_INDEX, 2, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_slices_equal_t_src(u8, list.zig_slice(2, 4), &[_]u8{ 0xA0, 0xA1 }, @src(), "write_op abs index", .{});

        _ = try w.write_op(.COPY, .bytes(), .EXACTLY, 1, .AT_OFFSET_FROM_DATA_START, 5, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(list.get(5), 0xA0, @src(), "write_op offset from data start", .{});

        _ = try w.write_op(.COPY, .bytes(), .EXACTLY, 2, .AT_DATA_END, {}, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(list.get_len(), 10, @src(), "write_op data end grows len", .{});
        try Test.expect_slices_equal_t_src(u8, list.zig_slice(8, 10), &[_]u8{ 0xA0, 0xA1 }, @src(), "write_op data end data", .{});

        _ = try w.write_op(.COPY, .bytes(), .EXACTLY, 2, .AT_OFFSET_FROM_DATA_END, -2, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_slices_equal_t_src(u8, list.zig_slice(8, 10), &[_]u8{ 0xA0, 0xA1 }, @src(), "write_op signed offset from data end", .{});

        _ = try w.write_op(.COPY, .bytes(), .EXACTLY, 1, .AT_NEG_OFFSET_FROM_DATA_END, 1, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(list.get(9), 0xA0, @src(), "write_op neg offset from data end", .{});

        w.local_write_pos = 5;
        _ = try w.write_op(.COPY, .bytes(), .EXACTLY, 1, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(list.get(5), 0xA0, @src(), "write_op at write pos", .{});
        _ = try w.write_op(.COPY, .bytes(), .EXACTLY, 1, .AT_OFFSET_FROM_WRITE_POS, -2, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(list.get(3), 0xA0, @src(), "write_op signed offset from write pos", .{});
        _ = try w.write_op(.COPY, .bytes(), .EXACTLY, 1, .AT_POS_OFFSET_FROM_WRITE_POS, 1, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(list.get(6), 0xA0, @src(), "write_op pos offset from write pos", .{});
        _ = try w.write_op(.COPY, .bytes(), .EXACTLY, 1, .AT_NEG_OFFSET_FROM_WRITE_POS, 2, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(list.get(3), 0xA0, @src(), "write_op neg offset from write pos", .{});

        const back = try w.write_op(.COPY, .bytes(), .EXACTLY, 1, .AT_NEG_OFFSET_FROM_DATA_END_CLAMPED, 100, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(list.get(0), 0xA0, @src(), "write_op clamped backward data", .{});
        try Test.expect_equal_src(@as(i64, @intCast(back.offset_from_original_pos_to_start_pos)), -5, @src(), "write_op clamped backward offset", .{});

        const fwd = try w.write_op(.COPY, .bytes(), .UP_TO, 1, .AT_ABSOLUTE_INDEX_CLAMPED, 100, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(fwd.bytes, 0, @src(), "write_op clamped forward at cap bytes", .{});
        try Test.expect_equal_src(w.local_write_pos, 12, @src(), "write_op clamped forward advances to cap", .{});

        const negative_delta = try w.write_op(.COPY, .bytes(), .EXACTLY, 1, .AT_OFFSET_FROM_DATA_START_CLAMPED, 0, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(negative_delta.bytes, 1, @src(), "write_op clamped zero start bytes", .{});
    }

    {
        var rw = RRW.init(&list, {}, {}, .{});
        rw.local_read_pos = 4;
        _ = try rw.write_op(.COPY, .bytes(), .EXACTLY, 2, .AT_OFFSET_FROM_READ_POS, -1, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_slices_equal_t_src(u8, list.zig_slice(3, 5), &[_]u8{ 0xA0, 0xA1 }, @src(), "write_op signed offset from read pos", .{});
        _ = try rw.write_op(.COPY, .bytes(), .EXACTLY, 1, .AT_POS_OFFSET_FROM_READ_POS, 2, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(list.get(6), 0xA0, @src(), "write_op pos offset from read pos", .{});
        _ = try rw.write_op(.COPY, .bytes(), .EXACTLY, 1, .AT_NEG_OFFSET_FROM_READ_POS, 3, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(list.get(1), 0xA0, @src(), "write_op neg offset from read pos", .{});
    }

    {
        var w = RW.init(&list, {}, {}, .{});
        w.local_write_pos = 5;
        try Test.expect_specific_err_union_src(w.write_op(.COPY, .bytes(), .EXACTLY, 1, .AT_NEG_OFFSET_FROM_WRITE_POS, 10, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &src }), Error.BYTE_WRITER_SEEK_WRITE_BEFORE_DATA_START, @src(), "write_op negative offset before start", .{});
        try Test.expect_equal_src(w.err_info.?.op, Op.WRITE_OP, @src(), "write_op before start op", .{});
        try Test.expect_equal_src(std.meta.activeTag(w.err_info.?.info), .SEEK_WRITE_BEFORE_DATA_START, @src(), "write_op before start info", .{});

        try Test.expect_specific_err_union_src(w.write_op(.COPY, .bytes(), .EXACTLY, 1, .AT_ABSOLUTE_INDEX, 20, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &src }), Error.BYTE_WRITER_SEEK_WRITE_BEYOND_DATA_END, @src(), "write_op beyond cap", .{});
        try Test.expect_equal_src(std.meta.activeTag(w.err_info.?.info), .SEEK_WRITE_BEYOND_DATA_END, @src(), "write_op beyond cap info", .{});

        w.local_write_pos = 8;
        try Test.expect_specific_err_union_src(w.write_op(.COPY, .bytes(), .EXACTLY, 5, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &src }), Error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE, @src(), "write_op out of space", .{});
        try Test.expect_equal_src(w.local_write_pos, 8, @src(), "write_op out of space preserves pos", .{});
        try Test.expect_equal_src(std.meta.activeTag(w.err_info.?.info), .OUT_OF_SPACE_TO_WRITE, @src(), "write_op out of space info", .{});
        try Test.expect_equal_src(w.err_info.?.count.bytes_written, 0, @src(), "write_op out of space counts", .{});

        w.local_write_pos = 4;
        try Test.expect_specific_err_union_src(w.write_op(.COPY, .bytes(), .UNTIL_ABSOLUTE_POSITION, 2, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &src }), Error.BYTE_WRITER_LIMIT_BEFORE_START, @src(), "write_op abs limit before start", .{});

        const Pair = struct { a: u16, b: u16 };
        const pairs = [_]Pair{.{ .a = 1, .b = 2 }};
        try Test.expect_specific_err_union_src(w.write_op(.COPY, .types(Pair), .EXACTLY, 1, .AT_WRITE_POS, {}, .BIG_ENDIAN_BYTE_ORDER, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &pairs }), Error.BYTE_WRITER_REVERSE_ENDIAN_UNSUPPORTED_TYPE, @src(), "write_op reverse endian unsupported", .{});
        try Test.expect_equal_src(std.meta.activeTag(w.err_info.?.info), .REVERSE_ENDIAN_UNSUPPORTED_TYPE, @src(), "write_op reverse endian info", .{});
    }

    {
        var wb = RW.init(&list, {}, {}, .{ .absolute_base_position = 4 });
        try Test.expect_specific_err_union_src(wb.write_op(.COPY, .bytes(), .EXACTLY, 1, .AT_ABSOLUTE_INDEX, 2, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &src }), Error.BYTE_WRITER_SEEK_WRITE_BEFORE_DATA_START, @src(), "write_op abs before base", .{});
        try Test.expect_equal_src(std.meta.activeTag(wb.err_info.?.info), .SEEK_WRITE_BEFORE_DATA_START, @src(), "write_op abs before base info", .{});
    }

    {
        var rw = RRW.init(&list, {}, {}, .{});
        rw.local_read_pos = 2;
        rw.local_write_pos = 5;
        try Test.expect_specific_err_union_src(rw.write_op(.COPY, .bytes(), .UNTIL_READ_POSITION, {}, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &src }), Error.BYTE_WRITER_LIMIT_BEFORE_START, @src(), "write_op read limit before start", .{});
    }

    {
        var fw = RRF.init(&list, {}, {}, .{});
        fw.local_read_pos = 4;
        fw.local_write_pos = 6;
        try Test.expect_specific_err_union_src(fw.write_op(.COPY, .bytes(), .EXACTLY, 1, .AT_ABSOLUTE_INDEX, 2, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &src }), Error.BYTE_WRITER_SEEK_WRITE_BEFORE_READ_POS, @src(), "write_op enforced before read", .{});
        try Test.expect_equal_src(std.meta.activeTag(fw.err_info.?.info), .SEEK_WRITE_BEFORE_READ, @src(), "write_op enforced before read info", .{});

        const clamped = try fw.write_op(.COPY, .bytes(), .EXACTLY, 1, .AT_ABSOLUTE_INDEX_CLAMPED, 2, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(clamped.bytes, 1, @src(), "write_op enforced clamped bytes", .{});
        try Test.expect_equal_src(fw.local_read_pos, 2, @src(), "write_op enforced clamped moves read cursor", .{});
        try Test.expect_equal_src(fw.local_write_pos, 3, @src(), "write_op enforced clamped advances write cursor", .{});
    }
}

test "ByteReaderWriter -> write_op and read_op round trips" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const W = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .WRITER_FIXED });
    const R = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });

    {
        var buf: [160]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        var w = W.init(&list, {}, {}, .{});

        const bytes = [_]u8{ 0xDE, 0xAD, 0xBE, 0xEF, 0x00, 0x11 };
        const wb = try w.write_op(.COPY, .bytes(), .EXACTLY, bytes.len, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &bytes });
        try Test.expect_equal_src(wb.bytes, bytes.len, @src(), "roundtrip write bytes count", .{});
        try Test.expect_equal_src(w.local_write_pos, 6, @src(), "roundtrip write bytes pos", .{});

        const u16s = [_]u16{ 0x0001, 0x0203, 0xFFFF };
        const w16 = try w.write_op(.COPY, .types(u16), .EXACTLY, u16s.len, .AT_WRITE_POS, {}, .BIG_ENDIAN_BYTE_ORDER, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &u16s });
        try Test.expect_equal_src(w16.bytes, 6, @src(), "roundtrip write u16 BE bytes", .{});
        try Test.expect_slices_equal_t_src(u8, list.zig_slice(6, 12), &[_]u8{ 0x00, 0x01, 0x02, 0x03, 0xFF, 0xFF }, @src(), "roundtrip write u16 BE encoding", .{});

        const u32s = [_]u32{ 0x11223344, 0x55667788 };
        _ = try w.write_op(.COPY, .types(u32), .EXACTLY, u32s.len, .AT_WRITE_POS, {}, .LITTLE_ENDIAN_BYTE_ORDER, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &u32s });
        try Test.expect_slices_equal_t_src(u8, list.zig_slice(12, 20), &[_]u8{ 0x44, 0x33, 0x22, 0x11, 0x88, 0x77, 0x66, 0x55 }, @src(), "roundtrip write u32 LE encoding", .{});

        const Arr = [3]u32;
        const arr: Arr = .{ 0x01020304, 0xA0B0C0D0, 0x00000001 };
        const arrs = [_]Arr{arr};
        _ = try w.write_op(.COPY, .types(Arr), .EXACTLY, 1, .AT_WRITE_POS, {}, .BIG_ENDIAN_BYTE_ORDER, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &arrs });
        try Test.expect_equal_src(w.local_write_pos, 32, @src(), "roundtrip write array pos", .{});

        var r = R.init(&list, {}, {}, .{});
        var got_bytes: [6]u8 = undefined;
        const rb = try r.read(.COPY, .bytes(), .EXACTLY, 6, .AT_ABSOLUTE_INDEX, 0, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &got_bytes });
        try Test.expect_slices_equal_t_src(u8, &got_bytes, &bytes, @src(), "roundtrip read bytes", .{});
        try Test.expect_equal_src(rb.offset_from_original_pos_to_start_pos, 0, @src(), "roundtrip read bytes offset", .{});
        try Test.expect_equal_src(r.local_read_pos, 6, @src(), "roundtrip read bytes pos", .{});

        var got_u16s: [3]u16 = @splat(0);
        const r16 = try r.read(.COPY, .types(u16), .EXACTLY, 3, .AT_READ_POS, {}, .BIG_ENDIAN_BYTE_ORDER, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &got_u16s });
        try Test.expect_equal_src(r16.bytes, 6, @src(), "roundtrip read u16 bytes", .{});
        try Test.expect_slices_equal_t_src(u16, &got_u16s, &u16s, @src(), "roundtrip read u16 values", .{});

        var got_u32s: [2]u32 = @splat(0);
        _ = try r.read_n_types(u32, .LE, 2, &got_u32s);
        try Test.expect_slices_equal_t_src(u32, &got_u32s, &u32s, @src(), "roundtrip read u32 values", .{});

        var got_arrs: [1]Arr = undefined;
        _ = try r.read(.COPY, .types(Arr), .EXACTLY, 1, .AT_READ_POS, {}, .BIG_ENDIAN_BYTE_ORDER, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &got_arrs });
        try Test.expect_slices_equal_t_src(u32, &got_arrs[0], &arr, @src(), "roundtrip read array values", .{});
    }

    {
        var buf: [256]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        var w = W.init(&list, {}, {}, .{});

        const v16 = [_]u16{ 40000, 300, 0, 1, 127, 128, 65535 };
        const wv = try w.write_op(.COPY, .types(u16), .EXACTLY, v16.len, .AT_WRITE_POS, {}, .VARINT_ENCODING, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &v16 });
        try Test.expect_equal_src(wv.bytes, 13, @src(), "roundtrip write varint bytes", .{});
        try Test.expect_equal_src(wv.elems, v16.len, @src(), "roundtrip write varint elems", .{});

        const zz = [_]i32{ 0, -1, 1, -2, 2, -123456, 123456, std.math.maxInt(i32), std.math.minInt(i32) };
        const wzz = try w.write_op(.COPY, .types(i32), .EXACTLY, zz.len, .AT_WRITE_POS, {}, .VARINT_ZIGZAG_ENCODING, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &zz });
        try Test.expect_equal_src(wzz.elems, zz.len, @src(), "roundtrip write zigzag elems", .{});

        const multi = [_][2]u16{ .{ 1, 300 }, .{ 40000, 65535 } };
        const wm = try w.write_op(.COPY, .types([2]u16), .EXACTLY, multi.len, .AT_WRITE_POS, {}, .VARINT_ENCODING, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &multi });
        try Test.expect_equal_src(wm.bytes, 9, @src(), "roundtrip write multi-primitive varint bytes", .{});
        try Test.expect_equal_src(wm.elems, 2, @src(), "roundtrip write multi-primitive varint elems", .{});
        const total_len = w.local_write_pos;

        var r = R.init(&list, {}, {}, .{});
        var got_v16: [7]u16 = @splat(0);
        const rv = try r.read_n_types(u16, .VARINT, 7, &got_v16);
        try Test.expect_equal_src(rv.bytes, 13, @src(), "roundtrip read varint bytes", .{});
        try Test.expect_equal_src(rv.elems, 7, @src(), "roundtrip read varint elems", .{});
        try Test.expect_slices_equal_t_src(u16, &got_v16, &v16, @src(), "roundtrip read varint values", .{});

        var got_zz: [9]i32 = @splat(0);
        const rzz = try r.read_n_types(i32, .VARINT_ZIGZAG, zz.len, &got_zz);
        try Test.expect_equal_src(rzz.elems, zz.len, @src(), "roundtrip read zigzag elems", .{});
        try Test.expect_slices_equal_t_src(i32, &got_zz, &zz, @src(), "roundtrip read zigzag values", .{});

        var got_multi: [2][2]u16 = @splat(@splat(0));
        const rm = try r.read_n_types([2]u16, .VARINT, 2, &got_multi);
        try Test.expect_equal_src(rm.bytes, 9, @src(), "roundtrip read multi-primitive varint bytes", .{});
        try Test.expect_slices_equal_t_src([2]u16, &got_multi, &multi, @src(), "roundtrip read multi-primitive varint values", .{});
        try Test.expect_equal_src(r.local_read_pos, total_len, @src(), "roundtrip varint reader consumed all", .{});

        // Generic read_op at the same location and encoding settings.
        var r2 = R.init(&list, {}, {}, .{});
        var two: [2]u16 = @splat(0);
        const r2res = try r2.read(.COPY, .types(u16), .EXACTLY, 2, .AT_ABSOLUTE_INDEX, 0, .VARINT_ENCODING, .{}, .KEEP_SAME_READ_POS, {}, .{ .dest = &two });
        try Test.expect_equal_src(r2res.bytes, 5, @src(), "roundtrip read_op varint bytes", .{});
        try Test.expect_slices_equal_t_src(u16, &two, v16[0..2], @src(), "roundtrip read_op varint values", .{});
    }

    {
        const LR = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .RING_BUFFER);
        const WR = ByteReaderWriter(LR.LIST_DEF, .{ .MODE = .WRITER_FIXED });
        const RR = ByteReaderWriter(LR.LIST_DEF, .{ .MODE = .READER_FIXED });
        var buf: [32]u8 = undefined;
        var list = LR.from_slice_set_empty(buf[0..]);
        list.root_offset = 29;
        var w = WR.init(&list, {}, {}, .{});

        const bytes = [_]u8{ 1, 2, 3, 4, 5 };
        _ = try w.write_op(.COPY, .bytes(), .EXACTLY, bytes.len, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &bytes });
        const u32s = [_]u32{ 0x11223344, 0x55667788 };
        _ = try w.write_op(.COPY, .types(u32), .EXACTLY, 2, .AT_WRITE_POS, {}, .BIG_ENDIAN_BYTE_ORDER, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &u32s });
        const v16 = [_]u16{ 300, 40000 };
        const wv = try w.write_op(.COPY, .types(u16), .EXACTLY, 2, .AT_WRITE_POS, {}, .VARINT_ENCODING, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &v16 });
        try Test.expect_equal_src(wv.bytes, 5, @src(), "ring roundtrip write varint bytes", .{});

        const view = try w.write_op(.VIEW, .bytes(), .EXACTLY, 4, .AT_ABSOLUTE_INDEX, 2, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, {}, {});
        try Test.expect_equal_src(view.view[0].len, 1, @src(), "ring write view split first", .{});
        try Test.expect_equal_src(view.view[1].len, 3, @src(), "ring write view split second", .{});

        var r = RR.init(&list, {}, {}, .{});
        var got_bytes: [5]u8 = undefined;
        _ = try r.read(.COPY, .bytes(), .EXACTLY, 5, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &got_bytes });
        try Test.expect_slices_equal_t_src(u8, &got_bytes, &bytes, @src(), "ring roundtrip read bytes", .{});

        var got_u32s: [2]u32 = @splat(0);
        _ = try r.read_n_types(u32, .BIG_ENDIAN, 2, &got_u32s);
        try Test.expect_slices_equal_t_src(u32, &got_u32s, &u32s, @src(), "ring roundtrip read u32", .{});

        var got_v16: [2]u16 = @splat(0);
        _ = try r.read_n_types(u16, .VARINT, 2, &got_v16);
        try Test.expect_slices_equal_t_src(u16, &got_v16, &v16, @src(), "ring roundtrip read varint", .{});
    }

    {
        const LG = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .GAP_BUFFER);
        const WG = ByteReaderWriter(LG.LIST_DEF, .{ .MODE = .WRITER_FIXED });
        const RG = ByteReaderWriter(LG.LIST_DEF, .{ .MODE = .READER_FIXED });
        var buf: [32]u8 = undefined;
        var list = LG.from_slice_set_empty(buf[0..]);
        var w = WG.init(&list, {}, {}, .{});
        const bytes = [_]u8{ 9, 8, 7, 6 };
        _ = try w.write_op(.COPY, .bytes(), .EXACTLY, 4, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &bytes });
        const u16s = [_]u16{ 0x1234, 0xABCD };
        _ = try w.write_op(.COPY, .types(u16), .EXACTLY, 2, .AT_WRITE_POS, {}, .BIG_ENDIAN_BYTE_ORDER, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &u16s });
        const v16 = [_]u16{ 40000, 300 };
        const wv = try w.write_op(.COPY, .types(u16), .EXACTLY, 2, .AT_WRITE_POS, {}, .VARINT_ENCODING, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &v16 });
        try Test.expect_equal_src(wv.bytes, 5, @src(), "gap roundtrip write varint bytes", .{});

        var r = RG.init(&list, {}, {}, .{});
        var got_bytes: [4]u8 = undefined;
        try r.read_n_bytes(4, &got_bytes);
        try Test.expect_slices_equal_t_src(u8, &got_bytes, &bytes, @src(), "gap roundtrip read bytes", .{});
        var got_u16s: [2]u16 = @splat(0);
        _ = try r.read_n_types(u16, .BIG_ENDIAN, 2, &got_u16s);
        try Test.expect_slices_equal_t_src(u16, &got_u16s, &u16s, @src(), "gap roundtrip read u16", .{});
        var got_v16: [2]u16 = @splat(0);
        _ = try r.read_n_types(u16, .VARINT, 2, &got_v16);
        try Test.expect_slices_equal_t_src(u16, &got_v16, &v16, @src(), "gap roundtrip read varint", .{});
    }
}

test "ByteReaderWriter -> write_op growth, partial varints, and errors" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .WRITER_FIXED });
    const RR = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });

    {
        var buf: [7]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        var w = RW.init(&list, {}, {}, .{});
        const vals = [_]u16{ 40000, 300, 40000 };
        const res = try w.write_op(.COPY, .types(u16), .UP_TO, 3, .AT_WRITE_POS, {}, .VARINT_ENCODING, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &vals });
        try Test.expect_equal_src(res.bytes, 5, @src(), "write_op varint up_to partial bytes", .{});
        try Test.expect_equal_src(res.elems, 2, @src(), "write_op varint up_to partial elems", .{});
        try Test.expect_equal_src(w.local_write_pos, 5, @src(), "write_op varint up_to partial advances", .{});

        var r = RR.init(&list, {}, {}, .{});
        var got: [3]u16 = @splat(0);
        const read = try r.read_up_to_n_types(u16, .VARINT, 3, &got);
        try Test.expect_equal_src(read.bytes, 5, @src(), "write_op varint up_to partial reads bytes", .{});
        try Test.expect_equal_src(read.elems, 2, @src(), "write_op varint up_to partial reads elems", .{});
        try Test.expect_slices_equal_t_src(u16, got[0..2], vals[0..2], @src(), "write_op varint up_to partial reads values", .{});
    }

    {
        var buf: [3]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        var w = RW.init(&list, {}, {}, .{});
        const vals = [_]u16{ 1, 40000 };
        try Test.expect_specific_err_union_src(w.write_op(.COPY, .types(u16), .EXACTLY, 2, .AT_WRITE_POS, {}, .VARINT_ENCODING, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &vals }), Error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE, @src(), "write_op exact varint out of space", .{});
        try Test.expect_equal_src(w.local_write_pos, 0, @src(), "write_op exact varint error preserves pos", .{});
        try Test.expect_equal_src(std.meta.activeTag(w.err_info.?.info), .OUT_OF_SPACE_TO_WRITE, @src(), "write_op exact varint error info", .{});
        try Test.expect_equal_src(w.err_info.?.count.bytes_written, 1, @src(), "write_op exact varint error bytes written", .{});
        try Test.expect_equal_src(w.err_info.?.count.elements_written, 1, @src(), "write_op exact varint error elems written", .{});
        try Test.expect_equal_src(list.get_len(), 1, @src(), "write_op exact varint partial len", .{});
        try Test.expect_equal_src(list.get(0), 1, @src(), "write_op exact varint partial data", .{});
    }

    {
        const LA = ListAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
        const WG = ByteReaderWriter(LA.LIST_DEF, .{
            .MODE = .WRITER_WITH_GROW_ALLOCATOR,
            .GROWTH_CHUNK_SIZE = 4,
        });
        const RG = ByteReaderWriter(LA.LIST_DEF, .{ .MODE = .READER_FIXED });
        const alloc = std.testing.allocator;
        var list = LA.allocate_new(1, alloc);
        defer list.free(alloc);
        var w = WG.init(&list, alloc, {}, .{});

        const bytes = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8, 9 };
        const wb = try w.write_op(.COPY, .bytes(), .EXACTLY, bytes.len, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, .GROW_BUFFER_IF_NEEDED, .{ .src = &bytes });
        try Test.expect_equal_src(wb.bytes, 9, @src(), "grow write_op bytes", .{});
        try Test.expect_equal_src(list.get_len(), 9, @src(), "grow write_op len", .{});
        try Test.expect_true_src(list.get_cap() >= 9, @src(), "grow write_op cap", .{});
        try Test.expect_true_src(list.get_cap() <= 13, @src(), "grow write_op cap chunk limit", .{});

        const u32s = [_]u32{ 0x11223344, 0x55667788, 0x99AABBCC };
        _ = try w.write_op(.COPY, .types(u32), .EXACTLY, 3, .AT_WRITE_POS, {}, .BIG_ENDIAN_BYTE_ORDER, .{}, .ADVANCE_WRITE_POS, .GROW_BUFFER_IF_NEEDED, .{ .src = &u32s });
        const zz = [_]i16{ -1, 32767, -32768, 0 };
        const wzz = try w.write_op(.COPY, .types(i16), .EXACTLY, zz.len, .AT_WRITE_POS, {}, .VARINT_ZIGZAG_ENCODING, .{}, .ADVANCE_WRITE_POS, .GROW_BUFFER_IF_NEEDED, .{ .src = &zz });
        try Test.expect_equal_src(wzz.elems, zz.len, @src(), "grow write_op zigzag elems", .{});
        try Test.expect_true_src(list.get_cap() >= list.get_len(), @src(), "grow write_op cap after varint", .{});

        var r = RG.init(&list, {}, {}, .{});
        var got_bytes: [9]u8 = undefined;
        try r.read_n_bytes(9, &got_bytes);
        try Test.expect_slices_equal_t_src(u8, &got_bytes, &bytes, @src(), "grow write_op read bytes", .{});
        var got_u32s: [3]u32 = @splat(0);
        _ = try r.read_n_types(u32, .BIG_ENDIAN, 3, &got_u32s);
        try Test.expect_slices_equal_t_src(u32, &got_u32s, &u32s, @src(), "grow write_op read u32", .{});
        var got_zz: [4]i16 = @splat(0);
        _ = try r.read_n_types(i16, .VARINT_ZIGZAG, zz.len, &got_zz);
        try Test.expect_slices_equal_t_src(i16, &got_zz, &zz, @src(), "grow write_op read zigzag", .{});
    }
}

test "ByteReaderWriter -> write helper aliases and symmetry" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .WRITER_FIXED });
    const RRW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_WRITER_FIXED });
    const RR = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });

    {
        var buf: [160]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        var w = RW.init(&list, {}, {}, .{});
        const bytes = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8 };
        const vals = [_]u16{ 0x1234, 0xABCD };
        const vvals = [_]u16{ 40000, 300 };

        try w.write_n_bytes(4, &bytes);
        try Test.expect_equal_src(w.local_write_pos, 4, @src(), "write_n advances", .{});
        const up = try w.write_up_to_n_bytes(2, &bytes);
        try Test.expect_equal_src(up, 2, @src(), "write_up_to_n count", .{});
        _ = try w.write_type(u16, .BIG_ENDIAN, &vals[0]);
        const up_types = try w.write_up_to_n_types(u16, .BIG_ENDIAN, 2, &vals);
        try Test.expect_equal_src(up_types.elems, 2, @src(), "write_up_to_n_types count", .{});
        const n_types = try w.write_n_types(u16, .BIG_ENDIAN, 2, &vals);
        try Test.expect_equal_src(n_types.elems, 2, @src(), "write_n_types count", .{});
        const tv = try w.write_type(u16, .VARINT, &vvals[0]);
        try Test.expect_equal_src(tv.bytes, 3, @src(), "write_type_varint bytes", .{});
        const upv = try w.write_up_to_n_types(u16, .VARINT, 2, &vvals);
        try Test.expect_equal_src(upv.elems, 2, @src(), "write_up_to_n_types_varint elems", .{});
        const nv = try w.write_n_types(u16, .VARINT, 2, &vvals);
        try Test.expect_equal_src(nv.bytes, 5, @src(), "write_n_types_varint bytes", .{});
        try Test.expect_equal_src(w.local_write_pos, 4 + 2 + 2 + 4 + 4 + 3 + 5 + 5, @src(), "write helpers advance", .{});

        const pos_before = w.local_write_pos;
        try w.set_n_bytes(2, &bytes);
        const set_up = try w.set_up_to_n_bytes(2, &bytes);
        try Test.expect_equal_src(set_up, 2, @src(), "set_up_to_n count", .{});
        _ = try w.set_type(u16, .BIG_ENDIAN, &vals[0]);
        const set_nt = try w.set_n_types(u16, .BIG_ENDIAN, 2, &vals);
        try Test.expect_equal_src(set_nt.elems, 2, @src(), "set_n_types count", .{});
        const set_upt = try w.set_up_to_n_types(u16, .BIG_ENDIAN, 2, &vals);
        try Test.expect_equal_src(set_upt.elems, 2, @src(), "set_up_to_n_types count", .{});
        const set_tv = try w.set_type(u16, .VARINT, &vvals[0]);
        try Test.expect_equal_src(set_tv.bytes, 3, @src(), "set_type_varint bytes", .{});
        const set_nv = try w.set_n_types(u16, .VARINT, 2, &vvals);
        try Test.expect_equal_src(set_nv.elems, 2, @src(), "set_n_types_varint elems", .{});
        const set_upv = try w.set_up_to_n_types(u16, .VARINT, 2, &vvals);
        try Test.expect_equal_src(set_upv.elems, 2, @src(), "set_up_to_n_types_varint elems", .{});
        try Test.expect_equal_src(w.local_write_pos, pos_before, @src(), "poke keeps write pos", .{});

        try Test.expect_equal_src(w.local_write_pos, pos_before, @src(), "write keep_pos keeps write pos", .{});

        var r = RR.init(&list, {}, {}, .{});
        var got: [2]u16 = @splat(0);
        _ = try r.seek_read_absolute(8, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
        _ = try r.read_n_types(u16, .BIG_ENDIAN, 2, &got);
        try Test.expect_equal_src(got[0], vals[0], @src(), "write helper roundtrip value 0", .{});
        try Test.expect_equal_src(got[1], vals[1], @src(), "write helper roundtrip value 1", .{});
    }

    {
        var buf: [32]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        var w = RRW.init(&list, {}, {}, .{});
        _ = try w.seek_write_absolute(4, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
        try Test.expect_equal_src(w.local_write_pos, 4, @src(), "seek_write_absolute pos", .{});
        _ = try w.seek_write(.FROM_START_OF_DATA, 2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
        try Test.expect_equal_src(w.local_write_pos, 2, @src(), "seek_write pos", .{});
        _ = try w.seek_write(.FROM_WRITE_POS, -1, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
        try Test.expect_equal_src(w.local_write_pos, 1, @src(), "seek_write negative pos", .{});
        _ = try w.seek_write_forward(.FROM_START_OF_DATA, 3, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
        try Test.expect_equal_src(w.local_write_pos, 3, @src(), "seek_write_forward pos", .{});
        _ = try w.seek_write_backward(.FROM_WRITE_POS, 2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
        try Test.expect_equal_src(w.local_write_pos, 1, @src(), "seek_write_backward pos", .{});

        var rw = RR.init(&list, {}, {}, .{});
        _ = try rw.seek_read_absolute(0, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    }

    {
        var buf: [64]u8 = undefined;
        @memset(&buf, 0);
        var list = L.from_slice_set_empty(buf[0..]);
        var w = RW.init(&list, {}, {}, .{});
        const bytes = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8 };
        try w.write_n_bytes(8, &bytes);
        _ = try w.seek_write_absolute(0, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
        try w.skip_write_n_bytes(1);
        _ = try w.skip_write_up_to_n_bytes(1);
        _ = try w.skip_write_type(u16, .STATIC_LEN);
        _ = try w.skip_write_type(u16, .VARINT);
        _ = try w.skip_write_up_to_n_types(u16, .STATIC_LEN, 1);
        _ = try w.skip_write_up_to_n_types(u16, .VARINT, 1);
        _ = try w.skip_write_n_types(u16, .STATIC_LEN, 1);
        _ = try w.skip_write_n_types(u16, .VARINT, 1);
        try Test.expect_true_src(w.local_write_pos > 0, @src(), "skip_write aliases advance", .{});
    }

    {
        var buf: [64]u8 = undefined;
        @memset(&buf, 0);
        var list = L.from_slice_set_empty(buf[0..]);
        var w = RW.init(&list, {}, {}, .{});
        _ = try w.view_write_n_bytes(2);
        _ = try w.view_write_up_to_n_bytes(2);
        _ = try w.view_write_up_to_n_types(u16, .STATIC_LEN, 1);
        _ = try w.view_write_n_types(u16, .STATIC_LEN, 1);
        _ = try w.view_write_up_to_n_types(u16, .VARINT, 1);
        _ = try w.view_write_n_types(u16, .VARINT, 1);
        try Test.expect_equal_src(w.local_write_pos, 0, @src(), "view_write keeps write pos", .{});

        _ = try w.view_advance_write_n_bytes(2);
        _ = try w.view_advance_write_up_to_n_bytes(2);
        _ = try w.view_advance_write_up_to_n_types(u16, .STATIC_LEN, 1);
        _ = try w.view_advance_write_n_types(u16, .STATIC_LEN, 1);
        _ = try w.view_advance_write_up_to_n_types(u16, .VARINT, 1);
        _ = try w.view_advance_write_n_types(u16, .VARINT, 1);
        try Test.expect_true_src(w.local_write_pos > 0, @src(), "view_advance_write aliases advance", .{});
    }
}

test "ByteReaderWriter -> FILL_NEWLY_ALLOCATED_BYTES fills growth and gaps" {
    const LA = ListAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const WG = ByteReaderWriter(LA.LIST_DEF, .{
        .MODE = .WRITER_WITH_GROW_ALLOCATOR,
        .GROWTH_CHUNK_SIZE = 4,
        .FILL_NEWLY_ALLOCATED_BYTES = 0xAA,
    });
    const alloc = std.testing.allocator;
    var list = LA.allocate_new(0, alloc);
    defer list.free(alloc);
    var w = WG.init(&list, alloc, {}, .{});

    const first = [_]u8{ 1, 2 };
    try w.write_n_bytes(2, &first);
    try Test.expect_equal_src(list.get_len(), 2, @src(), "fill write len", .{});
    try Test.expect_slices_equal_t_src(u8, list.zig_slice(0, 2), &first, @src(), "fill written bytes", .{});
    // Skip over new bytes; they should be filled rather than undefined.
    try w.skip_write_n_bytes(3);
    const got = list.zig_slice(0, 5);
    try Test.expect_equal_src(got[2], 0xAA, @src(), "fill skipped byte 2", .{});
    try Test.expect_equal_src(got[3], 0xAA, @src(), "fill skipped byte 3", .{});
    try Test.expect_equal_src(got[4], 0xAA, @src(), "fill skipped byte 4", .{});

    // Write past current length leaving a gap; the gap should be filled.
    const tail = [_]u8{9};
    _ = try w.write_op(.COPY, .bytes(), .EXACTLY, 1, .AT_ABSOLUTE_INDEX, 8, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, .GROW_BUFFER_IF_NEEDED, .{ .src = &tail });
    const all = list.zig_slice(0, 9);
    try Test.expect_equal_src(all[5], 0xAA, @src(), "fill gap byte 5", .{});
    try Test.expect_equal_src(all[6], 0xAA, @src(), "fill gap byte 6", .{});
    try Test.expect_equal_src(all[7], 0xAA, @src(), "fill gap byte 7", .{});
    try Test.expect_equal_src(all[8], 9, @src(), "fill tail byte 8", .{});
}

test "ByteReaderWriter -> lower and upper limits on reads" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .READER_FIXED,
        .INCLUDE_LOWER_LIMIT = true,
        .INCLUDE_UPPER_LIMIT = true,
    });
    const data = [_]u8{ 10, 11, 12, 13, 14, 15, 16, 17 };
    var buf: [8]u8 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    for (data) |b| list.append_one_assume_cap(b);
    var rw = RW.init(&list, {}, {}, .{ .lower_limit = 2, .upper_limit = 5 });

    try Test.expect_specific_err_union_src(rw.read_n_bytes(1, buf[0..1]), Error.BYTE_READER_SEEK_READ_BEFORE_LOWER_LIMIT, @src(), "read start below lower", .{});
    try Test.expect_specific_err_union_src(rw.seek_read_absolute(1, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS), Error.BYTE_READER_SEEK_READ_BEFORE_LOWER_LIMIT, @src(), "seek absolute below lower", .{});
    try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "failed read preserves pos", .{});

    _ = try rw.seek_read_absolute(1, .CLAMP_SEEK_WITHIN_LIMITS);
    try Test.expect_equal_src(rw.local_read_pos, 2, @src(), "clamped seek uses lower limit", .{});

    var out: [8]u8 = undefined;
    try rw.read_n_bytes(3, &out);
    try Test.expect_slices_equal_t_src(u8, out[0..3], data[2..5], @src(), "read within limits", .{});
    try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "read advances to upper", .{});

    try Test.expect_specific_err_union_src(rw.read_n_bytes(1, &out), Error.BYTE_READER_READ_BEYOND_UPPER_LIMIT, @src(), "read beyond upper", .{});
    try Test.expect_specific_err_union_src(rw.seek_read_absolute(6, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS), Error.BYTE_READER_SEEK_READ_BEYOND_UPPER_LIMIT, @src(), "seek absolute beyond upper", .{});

    _ = try rw.seek_read_absolute(7, .CLAMP_SEEK_WITHIN_LIMITS);
    try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "clamped seek uses upper limit", .{});
    _ = try rw.seek_read_backward(.FROM_READ_POS, 10, .CLAMP_SEEK_WITHIN_LIMITS);
    try Test.expect_equal_src(rw.local_read_pos, 2, @src(), "clamped backward seek uses lower limit", .{});
    const n = try rw.read_up_to_n_bytes(100, &out);
    try Test.expect_equal_src(n, 3, @src(), "read up to stops at upper", .{});

    rw.local_read_pos = 2;
    const limited = try rw.read(.COPY, .bytes(), .UP_TO, 100, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
    try Test.expect_equal_src(limited.bytes, 3, @src(), "read_op up to stops at upper", .{});
}

test "ByteReaderWriter -> lower and upper limits on writes" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .WRITER_FIXED,
        .INCLUDE_LOWER_LIMIT = true,
        .INCLUDE_UPPER_LIMIT = true,
    });
    const RWRW = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .READER_WRITER_FIXED,
        .INCLUDE_LOWER_LIMIT = true,
        .INCLUDE_UPPER_LIMIT = true,
    });
    var buf: [8]u8 = @splat(0);
    var list = L.from_slice_set_empty(buf[0..]);
    var w = RW.init(&list, {}, {}, .{ .lower_limit = 2, .upper_limit = 6 });

    const src = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8 };
    try Test.expect_specific_err_union_src(w.write_n_bytes(1, &src), Error.BYTE_WRITER_SEEK_WRITE_BEFORE_LOWER_LIMIT, @src(), "write start below lower", .{});
    try Test.expect_specific_err_union_src(w.seek_write_absolute(1, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS), Error.BYTE_WRITER_SEEK_WRITE_BEFORE_LOWER_LIMIT, @src(), "write seek below lower", .{});

    _ = try w.seek_write_absolute(1, .CLAMP_SEEK_WITHIN_LIMITS);
    try Test.expect_equal_src(w.local_write_pos, 2, @src(), "clamped write seek uses lower", .{});

    try w.write_n_bytes(4, &src);
    try Test.expect_slices_equal_t_src(u8, list.zig_slice(2, 6), src[0..4], @src(), "write within limits", .{});
    try Test.expect_specific_err_union_src(w.write_n_bytes(1, &src), Error.BYTE_WRITER_WRITE_BEYOND_UPPER_LIMIT, @src(), "write beyond upper", .{});
    try Test.expect_specific_err_union_src(w.seek_write_absolute(7, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS), Error.BYTE_WRITER_SEEK_WRITE_BEYOND_UPPER_LIMIT, @src(), "write seek beyond upper", .{});
    _ = try w.seek_write_absolute(7, .CLAMP_SEEK_WITHIN_LIMITS);
    try Test.expect_equal_src(w.local_write_pos, 6, @src(), "clamped write seek uses upper", .{});

    w.local_write_pos = 2;
    const up = try w.write_up_to_n_bytes(100, &src);
    try Test.expect_equal_src(up, 4, @src(), "write up to stops at upper", .{});
    try Test.expect_equal_src(w.local_write_pos, 6, @src(), "write up to advances to upper", .{});

    var rw = RWRW.init(&list, {}, {}, .{ .lower_limit = 2, .upper_limit = 6 });
    rw.local_write_pos = 2;
    try rw.write_n_bytes(4, &src);
    var out: [8]u8 = undefined;
    _ = try rw.seek_read_absolute(2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    try rw.read_n_bytes(4, &out);
    try Test.expect_slices_equal_t_src(u8, out[0..4], src[0..4], @src(), "read_write limits roundtrip", .{});
}

test "ByteReaderWriter -> growable writer respects upper limit" {
    const LA = ListAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const WG = ByteReaderWriter(LA.LIST_DEF, .{
        .MODE = .WRITER_WITH_GROW_ALLOCATOR,
        .GROWTH_CHUNK_SIZE = 16,
        .FILL_NEWLY_ALLOCATED_BYTES = 0x55,
        .INCLUDE_UPPER_LIMIT = true,
    });
    const alloc = std.testing.allocator;
    var list = LA.allocate_new(0, alloc);
    defer list.free(alloc);
    var w = WG.init(&list, alloc, {}, .{ .upper_limit = 8 });

    const big = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8, 9 };
    try Test.expect_specific_err_union_src(w.write_n_bytes(9, &big), Error.BYTE_WRITER_WRITE_BEYOND_UPPER_LIMIT, @src(), "grow writer exact beyond upper", .{});
    try Test.expect_equal_src(list.get_len(), 0, @src(), "grow writer error wrote nothing", .{});
    try Test.expect_true_src(list.get_cap() <= 8, @src(), "grow writer cap bounded by upper", .{});

    try w.write_n_bytes(6, &big);
    try Test.expect_equal_src(list.get_len(), 6, @src(), "grow writer within upper len", .{});
    try Test.expect_true_src(list.get_cap() <= 8, @src(), "grow writer cap still bounded", .{});
    const up = try w.write_up_to_n_bytes(10, &big);
    try Test.expect_equal_src(up, 2, @src(), "grow writer up_to stops at upper", .{});
    try Test.expect_equal_src(list.get_len(), 8, @src(), "grow writer up_to len", .{});
}

test "ByteReaderWriter -> write extent tracker" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW_WRITTEN = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .WRITER_FIXED,
        .INCLUDE_WRITE_EXTENT_TRACKER = .TRACK_HIGHEST_WRITTEN,
    });
    const RW_SEEKED_OR_WRITTEN = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .WRITER_FIXED,
        .INCLUDE_WRITE_EXTENT_TRACKER = .TRACK_HIGHEST_SEEKED_OR_WRITTEN,
    });
    var buf: [32]u8 = @splat(0);
    var list = L.from_slice_set_empty(buf[0..]);
    const data = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8 };

    var w = RW_WRITTEN.init(&list, {}, {}, .{});
    try w.write_n_bytes(4, &data);
    try Test.expect_equal_src(w.write_extent, 4, @src(), "written extent tracks write", .{});
    _ = try w.seek_write_absolute(10, .CLAMP_SEEK_WITHIN_LIMITS);
    try Test.expect_equal_src(w.write_extent, 4, @src(), "written extent ignores seek", .{});
    try w.write_n_bytes(2, &data);
    try Test.expect_equal_src(w.write_extent, 12, @src(), "written extent tracks later write", .{});
    _ = try w.seek_write_absolute(1, .CLAMP_SEEK_WITHIN_LIMITS);
    try w.set_n_bytes(1, &data);
    try Test.expect_equal_src(w.write_extent, 12, @src(), "written extent never decreases", .{});

    var sw = RW_SEEKED_OR_WRITTEN.init(&list, {}, {}, .{});
    try sw.write_n_bytes(2, &data);
    try Test.expect_equal_src(sw.write_extent, 2, @src(), "seeked_or_written extent tracks write", .{});
    _ = try sw.seek_write_absolute(10, .CLAMP_SEEK_WITHIN_LIMITS);
    try Test.expect_equal_src(sw.write_extent, 10, @src(), "seeked_or_written extent tracks seek", .{});
    _ = try sw.seek_write_backward(.FROM_WRITE_POS, 3, .CLAMP_SEEK_WITHIN_LIMITS);
    try Test.expect_equal_src(sw.write_extent, 10, @src(), "seeked_or_written extent ignores backward seek", .{});
    try sw.write_n_bytes(5, &data);
    try Test.expect_equal_src(sw.write_extent, 12, @src(), "seeked_or_written extent tracks write after backward seek", .{});
}

test "ByteReaderWriter -> limits across views, skips, seek, and until operations" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const R = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .READER_FIXED,
        .INCLUDE_LOWER_LIMIT = true,
        .INCLUDE_UPPER_LIMIT = true,
    });
    const W = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .WRITER_FIXED,
        .INCLUDE_LOWER_LIMIT = true,
        .INCLUDE_UPPER_LIMIT = true,
    });
    const data = [_]u8{ 0, 1, 2, 3, 4, 5, 6, 7 };
    var buf: [8]u8 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    for (data) |b| list.append_one_assume_cap(b);

    var r = R.init(&list, {}, {}, .{ .lower_limit = 2, .upper_limit = 6 });
    var out: [8]u8 = undefined;

    // Start is clamped to lower by clamped ops or errors unclamped.
    try Test.expect_specific_err_union_src(r.read(.VIEW, .bytes(), .EXACTLY, 4, .AT_ABSOLUTE_INDEX, 1, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, {}), Error.BYTE_READER_SEEK_READ_BEFORE_LOWER_LIMIT, @src(), "view below lower unclamped", .{});
    const v1 = try r.read(.VIEW, .bytes(), .EXACTLY, 4, .AT_ABSOLUTE_INDEX, 2, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, {});
    try Test.expect_slices_equal_t_src(u8, v1.view, data[2..6], @src(), "view within limits", .{});
    try Test.expect_specific_err_union_src(r.read(.VIEW, .bytes(), .EXACTLY, 5, .AT_ABSOLUTE_INDEX, 2, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, {}), Error.BYTE_READER_READ_BEYOND_UPPER_LIMIT, @src(), "view beyond upper", .{});
    const v2 = try r.read(.VIEW, .bytes(), .UP_TO, 100, .AT_ABSOLUTE_INDEX, 4, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, {}, {});
    try Test.expect_slices_equal_t_src(u8, v2.view, data[4..6], @src(), "view up to stops at upper", .{});
    try Test.expect_specific_err_union_src(r.peek_n_bytes(3, &out), Error.BYTE_READER_SEEK_READ_BEFORE_LOWER_LIMIT, @src(), "peek below lower", .{});
    _ = try r.seek_read_absolute(3, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    try Test.expect_specific_err_union_src(r.peek_n_bytes(4, &out), Error.BYTE_READER_READ_BEYOND_UPPER_LIMIT, @src(), "peek beyond upper", .{});
    try r.peek_n_bytes(3, &out);
    try Test.expect_slices_equal_t_src(u8, out[0..3], data[3..6], @src(), "peek within upper", .{});

    // Skips.
    _ = try r.seek_read_absolute(2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    try Test.expect_specific_err_union_src(r.skip_read_n_bytes(5), Error.BYTE_READER_READ_BEYOND_UPPER_LIMIT, @src(), "skip beyond upper", .{});
    const skipped = try r.skip_read_up_to_n_bytes(100);
    try Test.expect_equal_src(skipped, 4, @src(), "skip up to stops at upper", .{});

    // Until quantities respect upper.
    _ = try r.seek_read_absolute(2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    const ue = try r.read(.COPY, .bytes(), .UNTIL_END_OF_DATA, {}, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
    try Test.expect_equal_src(ue.bytes, 4, @src(), "until end of data clipped to upper", .{});
    _ = try r.seek_read_absolute(2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    try Test.expect_specific_err_union_src(r.read(.COPY, .bytes(), .UNTIL_ABSOLUTE_POSITION, 7, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out }), Error.BYTE_READER_SEEK_READ_BEYOND_UPPER_LIMIT, @src(), "until abs beyond upper", .{});
    _ = try r.seek_read_absolute(2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    const delim = [_]u8{6};
    const ud = try r.read(.COPY, .bytes(), .UNTIL_DELIMITER_PATTERN_EXCLUDED, &delim, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &out });
    try Test.expect_equal_src(ud.bytes, 4, @src(), "delimiter pattern scan stops at upper", .{});

    // Writes with limits.
    var wbuf: [8]u8 = @splat(0);
    var wlist = L.from_slice_set_empty(wbuf[0..]);
    var w = W.init(&wlist, {}, {}, .{ .lower_limit = 2, .upper_limit = 6 });
    try Test.expect_specific_err_union_src(w.seek_write_absolute(1, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS), Error.BYTE_WRITER_SEEK_WRITE_BEFORE_LOWER_LIMIT, @src(), "write seek below lower", .{});
    _ = try w.seek_write_absolute(2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    const wv = try w.view_write_n_bytes(4);
    try Test.expect_equal_src(wv.len, 4, @src(), "write view within upper", .{});
    try Test.expect_specific_err_union_src(w.view_write_n_bytes(5), Error.BYTE_WRITER_WRITE_BEYOND_UPPER_LIMIT, @src(), "write view beyond upper", .{});
    w.local_write_pos = 2;
    const wskip = try w.skip_write_up_to_n_bytes(100);
    try Test.expect_equal_src(wskip, 4, @src(), "write skip up to stops upper", .{});
    w.local_write_pos = 2;
    try Test.expect_specific_err_union_src(w.write_op(.COPY, .bytes(), .UNTIL_ABSOLUTE_POSITION, 7, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &data }), Error.BYTE_WRITER_WRITE_BEYOND_UPPER_LIMIT, @src(), "write until abs beyond upper", .{});
    w.local_write_pos = 2;
    const wfree = try w.write_op(.COPY, .bytes(), .UNTIL_END_OF_FREE_SPACE, {}, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &data });
    try Test.expect_equal_src(wfree.bytes, 4, @src(), "write until free space capped upper", .{});
}

test "ByteReaderWriter -> limit snapshots and stream bounded fill" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .READER_FIXED,
        .INCLUDE_LOWER_LIMIT = true,
        .INCLUDE_UPPER_LIMIT = true,
    });
    var buf: [8]u8 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    for (0..8) |i| list.append_one_assume_cap(@intCast(i));
    var rw = RW.init(&list, {}, {}, .{ .lower_limit = 2, .upper_limit = 6 });
    const snap = rw.snapshot_limits();
    rw.lower_limit = 3;
    rw.upper_limit = 5;
    rw.restore_limits(snap);
    try Test.expect_equal_src(rw.lower_limit, 2, @src(), "snapshot restores lower", .{});
    try Test.expect_equal_src(rw.upper_limit, 6, @src(), "snapshot restores upper", .{});

    const LA = ListAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const SRW = ByteReaderWriter(LA.LIST_DEF, .{
        .MODE = .READER_WITH_SOURCE_STREAM,
        .GROWTH_CHUNK_SIZE = 4,
        .INCLUDE_UPPER_LIMIT = true,
    });
    const alloc = std.testing.allocator;
    const source = [_]u8{ 10, 11, 12, 13, 14, 15 };
    var source_reader = std.Io.Reader.fixed(&source);
    var slist = LA.allocate_new(0, alloc);
    defer slist.free(alloc);
    var s = SRW.init(&slist, alloc, &source_reader, .{ .upper_limit = 4 });
    try s.bounded_fill_read_to(3);
    try Test.expect_equal_src(slist.get_len(), 3, @src(), "bounded fill header count", .{});
    try Test.expect_equal_src(s.local_read_pos, 0, @src(), "bounded fill keeps cursor", .{});
    try Test.expect_specific_err_union_src(s.bounded_fill_read_to(5), Error.BYTE_READER_READ_BEYOND_UPPER_LIMIT, @src(), "bounded fill respects upper", .{});
    try s.bounded_fill_read_to(4);
    try Test.expect_equal_src(slist.get_len(), 4, @src(), "bounded fill stops at upper", .{});
    var out: [4]u8 = undefined;
    try Test.expect_specific_err_union_src(s.skip_read_n_bytes(5), Error.BYTE_READER_READ_BEYOND_UPPER_LIMIT, @src(), "stream read beyond upper", .{});
    const n = try s.read_up_to_n_bytes(10, &out);
    try Test.expect_equal_src(n, 4, @src(), "stream read up to upper", .{});
    try Test.expect_slices_equal_t_src(u8, out[0..4], source[0..4], @src(), "stream bounded bytes", .{});
    try Test.expect_equal_src(slist.get_len(), 4, @src(), "stream did not pull past upper", .{});
}

test "ByteReaderWriter -> write extent tracker skip, seek, zero-length, growth, remove shift" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const WWritten = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .WRITER_FIXED,
        .INCLUDE_WRITE_EXTENT_TRACKER = .TRACK_HIGHEST_WRITTEN,
        .INCLUDE_LOWER_LIMIT = true,
        .INCLUDE_UPPER_LIMIT = true,
    });
    const WSeeked = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .WRITER_FIXED,
        .INCLUDE_WRITE_EXTENT_TRACKER = .TRACK_HIGHEST_SEEKED_OR_WRITTEN,
    });
    const RWR = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .READER_WRITER_FIXED,
        .READS_REMOVE_BYTES_FROM_START_OF_LIST = true,
        .INCLUDE_WRITE_EXTENT_TRACKER = .TRACK_HIGHEST_WRITTEN,
        .INCLUDE_LOWER_LIMIT = true,
        .INCLUDE_UPPER_LIMIT = true,
    });
    const LA = ListAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const WG = ByteReaderWriter(LA.LIST_DEF, .{
        .MODE = .WRITER_WITH_GROW_ALLOCATOR,
        .GROWTH_CHUNK_SIZE = 4,
        .FILL_NEWLY_ALLOCATED_BYTES = 0,
        .INCLUDE_WRITE_EXTENT_TRACKER = .TRACK_HIGHEST_WRITTEN,
    });
    var buf: [32]u8 = @splat(0);
    var list = L.from_slice_set_empty(buf[0..]);
    const data = [_]u8{ 1, 2, 3, 4, 5, 6 };

    var w = WWritten.init(&list, {}, {}, .{ .lower_limit = 0, .upper_limit = 32 });
    try w.write_n_bytes(2, &data);
    try Test.expect_equal_src(w.write_extent, 2, @src(), "tracker written baseline", .{});
    try w.skip_write_n_bytes(5);
    try Test.expect_equal_src(w.write_extent, 2, @src(), "written tracker ignores skip", .{});
    try w.write_n_bytes(1, &data);
    try Test.expect_equal_src(w.write_extent, 8, @src(), "written tracker next write includes gap", .{});
    _ = try w.seek_write_absolute(0, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    try w.set_n_bytes(1, &data);
    try Test.expect_equal_src(w.write_extent, 8, @src(), "written tracker rewrite no decrease", .{});
    try w.skip_write_n_bytes(0);
    try w.write_n_bytes(0, &data);
    try Test.expect_equal_src(w.write_extent, 8, @src(), "written tracker zero length no change", .{});
    const v = try w.view_write_n_bytes(20);
    try Test.expect_equal_src(v.len, 20, @src(), "view within bounds", .{});
    try Test.expect_equal_src(w.write_extent, 8, @src(), "written tracker ignores view", .{});
    @memset(v, 0xAB);
    w.mark_written(0, @intCast(v.len));
    try Test.expect_equal_src(w.write_extent, 20, @src(), "written tracker records committed view", .{});

    var sw = WSeeked.init(&list, {}, {}, .{});
    try sw.write_n_bytes(2, &data);
    try sw.skip_write_n_bytes(5);
    try Test.expect_equal_src(sw.write_extent, 7, @src(), "seeked written tracker tracks skip", .{});
    _ = try sw.seek_write_absolute(10, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    try Test.expect_equal_src(sw.write_extent, 10, @src(), "seeked written tracker tracks seek", .{});
    try sw.write_n_bytes(0, &data);
    _ = try sw.seek_write_absolute(6, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    const zw = try sw.write_op(.COPY, .bytes(), .EXACTLY, 0, .AT_ABSOLUTE_INDEX, 12, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &data });
    _ = zw;
    try Test.expect_equal_src(sw.write_extent, 12, @src(), "seeked written tracker tracks zero length at pos", .{});

    const alloc = std.testing.allocator;
    var glist = LA.allocate_new(2, alloc);
    defer glist.free(alloc);
    var gw = WG.init(&glist, alloc, {}, .{});
    try gw.write_n_bytes(2, &data);
    try gw.skip_write_n_bytes(2);
    try Test.expect_equal_src(glist.get_len(), 4, @src(), "growth skip len", .{});
    try Test.expect_equal_src(gw.write_extent, 2, @src(), "growth skip extent unchanged", .{});
    try Test.expect_equal_src(glist.get(2), 0, @src(), "growth fill zero byte 2", .{});
    try Test.expect_equal_src(glist.get(3), 0, @src(), "growth fill zero byte 3", .{});
    try gw.write_n_bytes(2, &data);
    try Test.expect_equal_src(gw.write_extent, 6, @src(), "growth tracker extent", .{});
    _ = try gw.seek_write_absolute(2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    try gw.set_n_bytes(1, &data);
    try Test.expect_equal_src(gw.write_extent, 6, @src(), "growth tracker rewrite", .{});

    var rbuf: [16]u8 = @splat(0);
    var rlist = L.from_slice_set_empty(rbuf[0..]);
    var rr = RWR.init(&rlist, {}, {}, .{ .lower_limit = 4, .upper_limit = 10 });
    rr.local_write_pos = 4;
    try rr.write_n_bytes(4, &data);
    try Test.expect_equal_src(rr.write_extent, 8, @src(), "remove tracker before read", .{});
    rr.local_read_pos = 4;
    var out: [2]u8 = undefined;
    try rr.read_n_bytes(2, &out);
    try Test.expect_equal_src(rr.lower_limit, 2, @src(), "remove shifts lower", .{});
    try Test.expect_equal_src(rr.upper_limit, 8, @src(), "remove shifts upper", .{});
    try Test.expect_equal_src(rr.write_extent, 6, @src(), "remove shifts write extent", .{});
    try Test.expect_equal_src(rr.local_write_pos, 6, @src(), "remove shifts write pos", .{});
    try Test.expect_equal_src(rr.local_read_pos, 0, @src(), "remove resets read pos", .{});
}

test "ByteReaderWriter -> error saved bytes preserve first and last split ranges" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .RING_BUFFER);
    const R = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .READER_FIXED,
        .ERROR_INFO_SAVED_BYTES = 8,
    });
    const src_0 = [_]u8{ 0, 1, 2, 3 };
    const src_1 = [_]u8{ 4, 5, 6, 7, 8, 9, 10, 11 };
    const saved = R.ErrSavedBytes.first_last_from(.{ &src_0, &src_1 });
    try std.testing.expectEqualSlices(u8, &[_]u8{ 0, 1, 2, 3, 4, 5, 6, 7 }, saved[0].slice());
    try std.testing.expectEqualSlices(u8, &[_]u8{ 4, 5, 6, 7, 8, 9, 10, 11 }, saved[1].slice());

    const long_0 = [_]u8{ 0, 1, 2, 3, 4, 5, 6, 7, 8, 9 };
    const short_1 = [_]u8{ 10, 11 };
    const saved_tail = R.ErrSavedBytes.first_last_from(.{ &long_0, &short_1 });
    try std.testing.expectEqualSlices(u8, &[_]u8{ 0, 1, 2, 3, 4, 5, 6, 7 }, saved_tail[0].slice());
    try std.testing.expectEqualSlices(u8, &[_]u8{ 4, 5, 6, 7, 8, 9, 10, 11 }, saved_tail[1].slice());

    const LargeR = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .READER_FIXED,
        .ERROR_INFO_SAVED_BYTES = 300,
    });
    var large: [300]u8 = undefined;
    for (&large, 0..) |*b, i| b.* = @truncate(i);
    const large_saved = LargeR.ErrSavedBytes.first_last_from(.{ &large, &.{} });
    try std.testing.expectEqual(@as(usize, large.len), large_saved[0].len);
    try std.testing.expectEqualSlices(u8, &large, large_saved[0].slice());
    try std.testing.expectEqualSlices(u8, &large, large_saved[1].slice());
}

test "ByteReaderWriter -> oversized counts and zero-sized types are safe" {
    const SmallL = Root.ListSlice.ListSlice(.{
        .ELEM = u8,
        .IDX = u8,
        .FIELD_LAYOUT = .WHOLE_STRUCTS,
        .INDEX_LAYOUT = .SERIAL_INDEXES,
        .OWNERSHIP = .OWNED_NOT_ALLOCATED,
        .ALLOC_SOURCE = .PASSED_ALLOCATOR_INTERFACE,
    });
    const R = ByteReaderWriter(SmallL.LIST_DEF, .{ .MODE = .READER_FIXED });
    const W = ByteReaderWriter(SmallL.LIST_DEF, .{ .MODE = .WRITER_FIXED });
    var buf = [_]u8{ 1, 0, 2, 0 };
    var list = SmallL.from_slice_set_empty(buf[0..]);
    list.set_len(buf.len);
    var r = R.init(&list, {}, {}, .{});
    var values: [2]u16 = .{ 0x0102, 0x0304 };
    var out: [2]u16 = undefined;

    // 128 u16s require 256 bytes, which cannot be represented by the u8 index type.
    try std.testing.expectError(error.BYTE_READER_OUT_OF_DATA, r.read_n_types(u16, .NATIVE_ENDIAN, 128, &out));
    try std.testing.expectEqual(@as(u8, 0), r.local_read_pos);
    try std.testing.expectError(error.BYTE_READER_OUT_OF_DATA, r.read_n_types(u16, .NATIVE_ENDIAN, std.math.maxInt(usize), &out));
    try std.testing.expectEqual(@as(u8, 2), (try r.read_up_to_n_types(u16, .NATIVE_ENDIAN, std.math.maxInt(usize), &out)).elems);

    var wlist = SmallL.from_slice_set_empty(buf[0..]);
    var w = W.init(&wlist, {}, {}, .{});
    try std.testing.expectError(error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE, w.write_n_types(u16, .NATIVE_ENDIAN, 128, &values));
    try std.testing.expectEqual(@as(u8, 0), w.local_write_pos);
    try std.testing.expectEqual(@as(u8, 2), (try w.write_up_to_n_types(u16, .NATIVE_ENDIAN, std.math.maxInt(usize), &values)).elems);

    var zout: [3]void = .{ {}, {}, {} };
    var zr = R.init(&list, {}, {}, .{});
    try std.testing.expectEqual(@as(u8, 3), (try zr.read_up_to_n_types(void, .NATIVE_ENDIAN, 3, &zout)).elems);
    const zuntil = try zr.read(.IGNORE, .types(void), .UNTIL_END_OF_DATA, {}, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, {});
    try std.testing.expectEqual(@as(u8, 0), zuntil.elems);

    var zwlist = SmallL.from_slice_set_empty(buf[0..]);
    var zw = W.init(&zwlist, {}, {}, .{});
    try std.testing.expectEqual(@as(u8, 3), (try zw.write_up_to_n_types(void, .NATIVE_ENDIAN, 3, &zout)).elems);
    const zw_until = try zw.write_op(.IGNORE, .types(void), .UNTIL_END_OF_FREE_SPACE, {}, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, {});
    try std.testing.expectEqual(@as(u8, 0), zw_until.elems);
    try std.testing.expectEqual(@as(u8, 0), zwlist.get_len());

    const SmallAllocL = Root.ListSlice.ListSlice(.{
        .ELEM = u8,
        .IDX = u8,
        .FIELD_LAYOUT = .WHOLE_STRUCTS,
        .INDEX_LAYOUT = .SERIAL_INDEXES,
        .OWNERSHIP = .OWNED_ALLOCATED,
        .ALLOC_SOURCE = .PASSED_ALLOCATOR_INTERFACE,
    });
    const GW = ByteReaderWriter(SmallAllocL.LIST_DEF, .{
        .MODE = .WRITER_WITH_GROW_ALLOCATOR,
        .GROWTH_CHUNK_SIZE = 4,
        .FILL_NEWLY_ALLOCATED_BYTES = 0,
    });
    var glist = SmallAllocL.allocate_new(0, std.testing.allocator);
    defer glist.free(std.testing.allocator);
    var gw = GW.init(&glist, std.testing.allocator, {}, .{});
    const grown = try gw.write_op(.IGNORE, .types(u16), .UP_TO, std.math.maxInt(usize), .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, .GROW_BUFFER_IF_NEEDED, {});
    try std.testing.expectEqual(@as(u8, 127), grown.elems);
    try std.testing.expectEqual(@as(u8, 254), grown.bytes);
    try std.testing.expectEqual(@as(u8, 254), glist.get_len());
}

const NarrowEnum = enum(u12) { A = 0, B = 0x0ABC };
const SignedNarrowEnum = enum(i5) { NEG = -7, POS = 6 };
const SparseEnum = enum(u8) { A = 1, B = 7 };
const NarrowPacked = packed struct(u24) { a: u12, b: u12 };

test "ByteReaderWriter -> canonical narrow types in both byte orders" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_WRITER_FIXED });

    var buf: [128]u8 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    var w = RW.init(&list, {}, {}, .{});
    var u12v: u12 = 0x0ABC;
    var u24v: u24 = 0xABCDEF;
    var u129v: u129 = std.math.maxInt(u129);
    var i130v: i130 = std.math.minInt(i130);
    var f80v: f80 = -1.5;
    var enumv: NarrowEnum = .B;
    var packedv: NarrowPacked = .{ .a = 0x123, .b = 0x456 };
    _ = try w.write_type(u12, .LITTLE_ENDIAN, &u12v);
    _ = try w.write_type(u12, .BIG_ENDIAN, &u12v);
    _ = try w.write_type(u24, .LITTLE_ENDIAN, &u24v);
    _ = try w.write_type(u24, .BIG_ENDIAN, &u24v);
    _ = try w.write_type(u129, .LITTLE_ENDIAN, &u129v);
    _ = try w.write_type(u129, .BIG_ENDIAN, &u129v);
    _ = try w.write_type(i130, .LITTLE_ENDIAN, &i130v);
    _ = try w.write_type(f80, .LITTLE_ENDIAN, &f80v);
    _ = try w.write_type(NarrowEnum, .LITTLE_ENDIAN, &enumv);
    _ = try w.write_type(NarrowPacked, .LITTLE_ENDIAN, &packedv);
    try Test.expect_equal_src(list.get_len(), 2 + 2 + 3 + 3 + 17 + 17 + 17 + 10 + 2 + 3, @src(), "narrow canonical wire sizes", .{});

    const bytes = list.zig_slice(0, list.get_len());
    try Test.expect_slices_equal_t_src(u8, bytes[0..2], &.{ 0xBC, 0x0A }, @src(), "u12 little-endian bytes", .{});
    try Test.expect_slices_equal_t_src(u8, bytes[2..4], &.{ 0xAB, 0xC0 }, @src(), "u12 big-endian bytes", .{});
    try Test.expect_slices_equal_t_src(u8, bytes[4..7], &.{ 0xEF, 0xCD, 0xAB }, @src(), "u24 little-endian bytes", .{});
    try Test.expect_slices_equal_t_src(u8, bytes[7..10], &.{ 0xAB, 0xCD, 0xEF }, @src(), "u24 big-endian bytes", .{});
    try Test.expect_slices_equal_t_src(u8, bytes[59..61], &.{ 0x00, 0x02 }, @src(), "i130 min little-endian last bytes", .{});
    try Test.expect_equal_src(bytes[26], 0x01, @src(), "u129 max last byte", .{});
    try Test.expect_slices_equal_t_src(u8, bytes[71..73], &.{ 0xBC, 0x0A }, @src(), "enum(u12) little-endian bytes", .{});
    try Test.expect_slices_equal_t_src(u8, bytes[73..76], &.{ 0x23, 0x61, 0x45 }, @src(), "packed struct(u24) little-endian bytes", .{});

    var r = RW.init(&list, {}, {}, .{});
    var got_u12: u12 = 0;
    var got_u24: u24 = 0;
    var got_u129: u129 = 0;
    var got_i130: i130 = 0;
    var got_f80: f80 = 0;
    var got_enum: NarrowEnum = .A;
    var got_packed: NarrowPacked = undefined;
    _ = try r.read_type(u12, .LITTLE_ENDIAN, &got_u12);
    _ = try r.read_type(u12, .BIG_ENDIAN, &got_u12);
    _ = try r.read_type(u24, .LITTLE_ENDIAN, &got_u24);
    _ = try r.read_type(u24, .BIG_ENDIAN, &got_u24);
    _ = try r.read_type(u129, .LITTLE_ENDIAN, &got_u129);
    _ = try r.read_type(u129, .BIG_ENDIAN, &got_u129);
    _ = try r.read_type(i130, .LITTLE_ENDIAN, &got_i130);
    _ = try r.read_type(f80, .LITTLE_ENDIAN, &got_f80);
    _ = try r.read_type(NarrowEnum, .LITTLE_ENDIAN, &got_enum);
    _ = try r.read_type(NarrowPacked, .LITTLE_ENDIAN, &got_packed);
    try Test.expect_equal_src(got_u12, u12v, @src(), "u12 roundtrip", .{});
    try Test.expect_equal_src(got_u24, u24v, @src(), "u24 roundtrip", .{});
    try Test.expect_equal_src(got_u129, u129v, @src(), "u129 roundtrip", .{});
    try Test.expect_equal_src(got_i130, i130v, @src(), "i130 roundtrip", .{});
    try Test.expect_equal_src(@as(u80, @bitCast(got_f80)), @as(u80, @bitCast(f80v)), @src(), "f80 roundtrip", .{});
    try Test.expect_equal_src(got_enum, enumv, @src(), "enum(u12) roundtrip", .{});
    try Test.expect_equal_src(got_packed.a, packedv.a, @src(), "packed a roundtrip", .{});
    try Test.expect_equal_src(got_packed.b, packedv.b, @src(), "packed b roundtrip", .{});
    try Test.expect_equal_src(r.local_read_pos, list.get_len(), @src(), "narrow reads consumed everything", .{});

    // Non-byte-width padding bits: strict reads reject nonzero unused padding bits (the
    // high bits of the last wire byte in little-endian order, the low bits of the last
    // wire byte in big-endian order); lenient reads ignore them and truncate the decoded
    // value to the type's value width.
    {
        var pbuf: [2]u8 = undefined;
        var plist = L.from_slice_set_empty(pbuf[0..]);
        plist.append_one_assume_cap(0xFF);
        plist.append_one_assume_cap(0xFF);
        var out: u12 = 0;
        var pr = RW.init(&plist, {}, {}, .{});
        _ = try pr.read_type(u12, .LITTLE_ENDIAN, &out);
        try Test.expect_equal_src(out, 0x0FFF, @src(), "lenient u12 read truncates unused high bits", .{});
        var pr2 = RW.init(&plist, {}, {}, .{});
        try Test.expect_specific_err_union_src(pr2.read(.COPY, .types(u12), .EXACTLY, 1, .AT_READ_POS, {}, .LITTLE_ENDIAN_BYTE_ORDER, .{ .strict_non_byte_width_ints = true }, .ADVANCE_READ_POS, {}, .{ .dest = @as([*]u12, @ptrCast(&out)) }), Error.BYTE_READER_NON_CANONICAL_PADDING_BITS, @src(), "strict u12 padding bits rejected", .{});

        // A u21 wire spans 3 bytes with 3 unused bits in the last byte: 0xFF there sets them.
        var qbuf: [3]u8 = undefined;
        var qlist = L.from_slice_set_empty(qbuf[0..]);
        qlist.append_one_assume_cap(0xFF);
        qlist.append_one_assume_cap(0xFF);
        qlist.append_one_assume_cap(0xFF);
        var qout: u21 = 0;
        var qr = RW.init(&qlist, {}, {}, .{});
        _ = try qr.read_type(u21, .LITTLE_ENDIAN, &qout);
        try Test.expect_equal_src(qout, 0x1FFFFF, @src(), "lenient u21 read truncates unused high bits", .{});
        var qr2 = RW.init(&qlist, {}, {}, .{});
        try Test.expect_specific_err_union_src(qr2.read(.COPY, .types(u21), .EXACTLY, 1, .AT_READ_POS, {}, .LITTLE_ENDIAN_BYTE_ORDER, .{ .strict_non_byte_width_ints = true }, .ADVANCE_READ_POS, {}, .{ .dest = @as([*]u21, @ptrCast(&qout)) }), Error.BYTE_READER_NON_CANONICAL_PADDING_BITS, @src(), "strict u21 padding bits rejected", .{});

        // Big-endian canonical carries the value left-aligned, so its padding bits are the
        // LOW bits of the last wire byte: `AB CF` carries the canonical 0x0ABC value bits
        // plus a nonzero pad nibble. The absolute wire order must hold on every host.
        var sbuf: [2]u8 = undefined;
        var slist = L.from_slice_set_empty(sbuf[0..]);
        slist.append_one_assume_cap(0xAB);
        slist.append_one_assume_cap(0xCF);
        var sout: u12 = 0;
        var sr = RW.init(&slist, {}, {}, .{});
        _ = try sr.read_type(u12, .BIG_ENDIAN, &sout);
        try Test.expect_equal_src(sout, 0x0ABC, @src(), "lenient big-endian u12 read truncates unused low bits", .{});
        var sr2 = RW.init(&slist, {}, {}, .{});
        try Test.expect_specific_err_union_src(sr2.read(.COPY, .types(u12), .EXACTLY, 1, .AT_READ_POS, {}, .BIG_ENDIAN_BYTE_ORDER, .{ .strict_non_byte_width_ints = true }, .ADVANCE_READ_POS, {}, .{ .dest = @as([*]u12, @ptrCast(&sout)) }), Error.BYTE_READER_NON_CANONICAL_PADDING_BITS, @src(), "strict big-endian u12 padding bits rejected", .{});
    }
    // Exhaustive enum tags are always validated, regardless of extra read settings.
    {
        var ebuf: [1]u8 = undefined;
        var elist = L.from_slice_set_empty(ebuf[0..]);
        elist.append_one_assume_cap(3);
        var er = RW.init(&elist, {}, {}, .{});
        var out: SparseEnum = .A;
        try Test.expect_specific_err_union_src(er.read_type(SparseEnum, .LITTLE_ENDIAN, &out), Error.BYTE_READER_INVALID_ENUM_VALUE, @src(), "sparse enum tag rejected", .{});
    }
}

test "ByteReaderWriter -> strict and lenient bool and varint reads" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });
    const Strict: BRW.ExtraReadSettings = .{ .strict_booleans = true, .strict_varints = true };

    // Bool: strict requires exactly 0 or 1; lenient converts any nonzero byte.
    {
        const data = [_]u8{ 0x02, 0x00, 0x01 };
        var buf: [8]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        for (data) |b| list.append_one_assume_cap(b);
        var rw = RW.init(&list, {}, {}, .{});
        var b: bool = false;
        try Test.expect_specific_err_union_src(rw.read(.COPY, .types(bool), .EXACTLY, 1, .AT_READ_POS, {}, .LITTLE_ENDIAN_BYTE_ORDER, .{ .strict_booleans = true }, .ADVANCE_READ_POS, {}, .{ .dest = @as([*]bool, @ptrCast(&b)) }), Error.BYTE_READER_INVALID_BOOL_VALUE, @src(), "strict bool rejects 2", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "strict bool error preserves pos", .{});
        _ = try rw.read_type(bool, .LITTLE_ENDIAN, &b);
        try Test.expect_true_src(b, @src(), "lenient bool converts 2 to true", .{});
        _ = try rw.read_type(bool, .LITTLE_ENDIAN, &b);
        try Test.expect_true_src(!b, @src(), "lenient bool 0 is false", .{});
        _ = try rw.read_type(bool, .LITTLE_ENDIAN, &b);
        try Test.expect_true_src(b, @src(), "lenient bool 1 is true", .{});
    }

    // Varints: lenient accepts overlong encodings and truncates bits beyond the type width.
    {
        const data = [_]u8{ 0x80, 0x00, 0x80, 0x02, 0xC0, 0xB8, 0x02 };
        var buf: [16]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        for (data) |b| list.append_one_assume_cap(b);
        var rw = RW.init(&list, {}, {}, .{});
        var v: u16 = 0;
        _ = try rw.read_type(u16, .VARINT, &v);
        try Test.expect_equal_src(v, 0, @src(), "lenient overlong varint decodes", .{});
        var v8: u8 = 0;
        _ = try rw.read_type(u8, .VARINT, &v8);
        try Test.expect_equal_src(v8, 0, @src(), "lenient varint truncates beyond width", .{});
        _ = try rw.read_type(u16, .VARINT, &v);
        try Test.expect_equal_src(v, 40000, @src(), "lenient multi-byte varint value", .{});

        var r2 = RW.init(&list, {}, {}, .{});
        try Test.expect_specific_err_union_src(r2.read(.COPY, .types(u16), .EXACTLY, 1, .AT_READ_POS, {}, .VARINT_ENCODING, Strict, .ADVANCE_READ_POS, {}, .{ .dest = @as([*]u16, @ptrCast(&v)) }), Error.BYTE_READER_OVERLONG_VARINT, @src(), "strict varint rejects overlong", .{});
        _ = try r2.seek_read_absolute(2, .CLAMP_SEEK_WITHIN_LIMITS);
        try Test.expect_specific_err_union_src(r2.read(.COPY, .types(u8), .EXACTLY, 1, .AT_READ_POS, {}, .VARINT_ENCODING, Strict, .ADVANCE_READ_POS, {}, .{ .dest = @as([*]u8, @ptrCast(&v8)) }), Error.BYTE_READER_VARINT_TOO_LARGE_FOR_TARGET_TYPE, @src(), "strict varint rejects bits beyond width", .{});
        _ = try r2.seek_read_absolute(4, .CLAMP_SEEK_WITHIN_LIMITS);
        _ = try r2.read(.COPY, .types(u16), .EXACTLY, 1, .AT_READ_POS, {}, .VARINT_ENCODING, Strict, .ADVANCE_READ_POS, {}, .{ .dest = @as([*]u16, @ptrCast(&v)) });
        try Test.expect_equal_src(v, 40000, @src(), "strict varint accepts minimal encoding", .{});
    }

    // Varints of any width: u129 uses at most ceil(129/7) = 19 bytes.
    {
        var wbuf: [32]u8 = undefined;
        var wlist = L.from_slice_set_empty(wbuf[0..]);
        const WRITER = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .WRITER_FIXED });
        var w = WRITER.init(&wlist, {}, {}, .{});
        var big: u129 = std.math.maxInt(u129);
        const written = try w.write_type(u129, .VARINT, &big);
        try Test.expect_equal_src(written.bytes, 19, @src(), "u129 max varint byte count", .{});
        var r = RW.init(&wlist, {}, {}, .{});
        var got: u129 = 0;
        _ = try r.read(.COPY, .types(u129), .EXACTLY, 1, .AT_READ_POS, {}, .VARINT_ENCODING, Strict, .ADVANCE_READ_POS, {}, .{ .dest = @as([*]u129, @ptrCast(&got)) });
        try Test.expect_equal_src(got, big, @src(), "u129 max varint roundtrip", .{});
    }
}

test "ByteReaderWriter -> skip to alignment on read and write positions" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_WRITER_FIXED });

    // Read side: skip forward to the next aligned local position, no-op when already aligned.
    {
        const data = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 };
        var buf: [16]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        for (data) |b| list.append_one_assume_cap(b);
        var rw = RW.init(&list, {}, {}, .{});
        var out: [8]u8 = undefined;

        try Test.expect_equal_src(try rw.skip_read_to_align(4), 0, @src(), "position 0 is already aligned", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "aligned skip keeps position 0", .{});
        _ = try rw.read_n_bytes(3, &out);
        try Test.expect_equal_src(try rw.skip_read_to_align(4), 1, @src(), "align 4 from position 3 skips 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "align 4 lands on position 4", .{});
        try Test.expect_equal_src(try rw.skip_read_to_align(2), 0, @src(), "align 2 from position 4 skips 0", .{});
        _ = try rw.read_n_bytes(1, &out);
        try Test.expect_equal_src(try rw.skip_read_to_align(8), 3, @src(), "align 8 from position 5 skips 3", .{});
        try Test.expect_equal_src(rw.local_read_pos, 8, @src(), "align 8 lands on position 8", .{});

        try Test.expect_specific_err_union_src(rw.skip_read_to_align(16), Error.BYTE_READER_OUT_OF_DATA, @src(), "align beyond data end errors", .{});
        try Test.expect_equal_src(rw.local_read_pos, 8, @src(), "failed align preserves position", .{});
        try Test.expect_equal_src(rw.err_info.?.op, Op.SKIP_READ_TO_ALIGN, @src(), "align error op", .{});
    }

    // Write side: fixed writers clamp at capacity, already-aligned positions stay put.
    {
        var buf: [16]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        var w = RW.init(&list, {}, {}, .{});
        const src_bytes = [_]u8{ 7, 7, 7 };

        try w.write_n_bytes(3, &src_bytes);
        try Test.expect_equal_src(try w.skip_write_to_align(4), 1, @src(), "write align 4 from position 3 skips 1", .{});
        try Test.expect_equal_src(w.local_write_pos, 4, @src(), "write align 4 lands on position 4", .{});
        try Test.expect_equal_src(try w.skip_write_to_align(4), 0, @src(), "write align 4 from position 4 skips 0", .{});
        try Test.expect_equal_src(try w.skip_write_to_align(16), 12, @src(), "write align 16 from position 4 skips 12", .{});
        try Test.expect_equal_src(w.local_write_pos, 16, @src(), "write align 16 lands on capacity", .{});
        try Test.expect_equal_src(list.get_len(), 16, @src(), "skipped write bytes extend the list length", .{});

        try Test.expect_specific_err_union_src(w.skip_write_to_align(32), Error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE, @src(), "fixed writer align beyond capacity errors", .{});
        try Test.expect_equal_src(w.err_info.?.op, Op.SKIP_WRITE_TO_ALIGN, @src(), "write align error op", .{});
    }

    // Non-power-of-two alignments are allowed.
    {
        const data = [_]u8{ 1, 2, 3, 4, 5, 6, 7 };
        var buf: [8]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        for (data) |b| list.append_one_assume_cap(b);
        var rw = RW.init(&list, {}, {}, .{});
        var out: [8]u8 = undefined;
        _ = try rw.read_n_bytes(4, &out);
        try Test.expect_equal_src(try rw.skip_read_to_align(3), 2, @src(), "align 3 from position 4 skips 2", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "align 3 lands on position 6", .{});
    }
}

test "ByteReaderWriter -> trusted extra settings skip read limit checks" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW_LIM = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .READER_FIXED,
        .INCLUDE_LOWER_LIMIT = true,
        .INCLUDE_UPPER_LIMIT = true,
    });
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });
    const RWRW = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .READER_WRITER_FIXED,
        .ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR = true,
    });
    const Trusted: BRW.ExtraReadSettings = .{ .op_never_clamps_or_exceeds_limits = true };
    const TrustedWrite: BRW.ExtraWriteSettings = .{ .op_never_clamps_or_exceeds_limits = true };

    // Valid reads against lower/upper limits behave identically with checks skipped.
    {
        const data = [_]u8{ 10, 11, 12, 13, 14, 15, 16, 17 };
        var buf: [8]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        for (data) |b| list.append_one_assume_cap(b);
        var rw = RW_LIM.init(&list, {}, {}, .{ .lower_limit = 2, .upper_limit = 6 });
        var out: [8]u8 = undefined;

        _ = try rw.seek_read_absolute(2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
        const exact = try rw.read(.COPY, .bytes(), .EXACTLY, 4, .AT_READ_POS, {}, .native_endian_byte_order, Trusted, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(exact.bytes, 4, @src(), "trusted exact read bytes", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..4], data[2..6], @src(), "trusted exact read data", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "trusted exact read advances to upper", .{});

        rw.local_read_pos = 2;
        const until = try rw.read(.COPY, .bytes(), .UNTIL_ABSOLUTE_POSITION, 6, .AT_READ_POS, {}, .native_endian_byte_order, Trusted, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(until.bytes, 4, @src(), "trusted until absolute bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "trusted until absolute advances", .{});

        const clamped = try rw.read(.COPY, .bytes(), .EXACTLY, 2, .AT_ABSOLUTE_INDEX_CLAMPED, 4, .native_endian_byte_order, Trusted, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(clamped.bytes, 2, @src(), "trusted clamped location bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "trusted clamped location advances without clamping", .{});

        const back = try rw.read(.COPY, .bytes(), .EXACTLY, 1, .AT_NEG_OFFSET_FROM_READ_POS_CLAMPED, 2, .native_endian_byte_order, Trusted, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(back.bytes, 1, @src(), "trusted clamped backward bytes", .{});
        try Test.expect_equal_src(out[0], data[4], @src(), "trusted clamped backward data", .{});

        rw.local_read_pos = 2;
        var v: u32 = 0;
        _ = try rw.read(.COPY, .types(u32), .EXACTLY, 1, .AT_READ_POS, {}, .BIG_ENDIAN_BYTE_ORDER, Trusted, .ADVANCE_READ_POS, {}, RW_LIM.ReadOpDest(.COPY, u32).to_dest_single(&v));
        try Test.expect_equal_src(v, @as(u32, 0x0C0D0E0F), @src(), "trusted typed read value", .{});

        try Test.expect_true_src(rw.err_info == null, @src(), "trusted reads record no errors", .{});
    }

    // Delimiter reads and reads ending exactly at the data end need no clamping or errors.
    {
        const data = [_]u8{ 10, 11, 12, 13, 14, 15, 16, 17 };
        var buf: [8]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        for (data) |b| list.append_one_assume_cap(b);
        var rw = RW.init(&list, {}, {}, .{});
        var out: [8]u8 = undefined;

        const delim = try rw.read(.COPY, .bytes(), .UNTIL_DELIMITER_INCLUDED, 13, .AT_READ_POS, {}, .native_endian_byte_order, Trusted, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(delim.bytes, 4, @src(), "trusted delimiter read bytes", .{});
        try Test.expect_equal_src(delim.elems, 4, @src(), "trusted delimiter read elems", .{});

        const tail = try rw.read(.COPY, .bytes(), .EXACTLY, 4, .AT_READ_POS, {}, .native_endian_byte_order, Trusted, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(tail.bytes, 4, @src(), "trusted read ends exactly at data end", .{});
        try Test.expect_equal_src(rw.local_read_pos, 8, @src(), "trusted read reaches data end", .{});
    }

    // Reads up to the enforced write cursor boundary are valid trusted positions.
    {
        var buf: [16]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        var rw = RWRW.init(&list, {}, {}, .{});
        const bytes = [_]u8{ 1, 2, 3, 4, 5, 6 };
        var out: [8]u8 = undefined;

        _ = try rw.write_op(.COPY, .bytes(), .EXACTLY, 4, .AT_WRITE_POS, {}, .native_endian_byte_order, TrustedWrite, .ADVANCE_WRITE_POS, {}, .{ .src = &bytes });
        _ = try rw.write_op(.COPY, .bytes(), .EXACTLY, 2, .AT_WRITE_POS, {}, .native_endian_byte_order, TrustedWrite, .ADVANCE_WRITE_POS, {}, .{ .src = &bytes });

        const exact = try rw.read(.COPY, .bytes(), .EXACTLY, 4, .AT_READ_POS, {}, .native_endian_byte_order, Trusted, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(exact.bytes, 4, @src(), "trusted enforced read to write pos boundary bytes", .{});
        const until_write = try rw.read(.COPY, .bytes(), .UNTIL_WRITE_POSITION, {}, .AT_READ_POS, {}, .native_endian_byte_order, Trusted, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(until_write.bytes, 2, @src(), "trusted read until write pos bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "trusted reads reach the write pos", .{});
        try Test.expect_slices_equal_t_src(u8, list.zig_slice(0, 6), &.{ 1, 2, 3, 4, 1, 2 }, @src(), "trusted read write roundtrip", .{});
    }
}

test "ByteReaderWriter -> trusted extra settings skip write limit checks" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const W_LIM = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .WRITER_FIXED,
        .INCLUDE_LOWER_LIMIT = true,
        .INCLUDE_UPPER_LIMIT = true,
    });
    const TrustedWrite: BRW.ExtraWriteSettings = .{ .op_never_clamps_or_exceeds_limits = true };

    var buf: [16]u8 = @splat(0);
    var list = L.from_slice_set_empty(buf[0..]);
    var w = W_LIM.init(&list, {}, {}, .{ .lower_limit = 2, .upper_limit = 6 });
    const src = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8 };

    _ = try w.seek_write_absolute(2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    const exact = try w.write_op(.COPY, .bytes(), .EXACTLY, 4, .AT_WRITE_POS, {}, .native_endian_byte_order, TrustedWrite, .ADVANCE_WRITE_POS, {}, .{ .src = &src });
    try Test.expect_equal_src(exact.bytes, 4, @src(), "trusted exact write bytes", .{});
    try Test.expect_equal_src(w.local_write_pos, 6, @src(), "trusted exact write advances to upper", .{});
    try Test.expect_slices_equal_t_src(u8, list.zig_slice(2, 6), src[0..4], @src(), "trusted exact write data", .{});

    const clamped = try w.write_op(.COPY, .bytes(), .EXACTLY, 2, .AT_ABSOLUTE_INDEX_CLAMPED, 4, .native_endian_byte_order, TrustedWrite, .ADVANCE_WRITE_POS, {}, .{ .src = &src });
    try Test.expect_equal_src(clamped.bytes, 2, @src(), "trusted clamped write bytes", .{});
    try Test.expect_equal_src(w.local_write_pos, 6, @src(), "trusted clamped write advances without clamping", .{});
    try Test.expect_slices_equal_t_src(u8, list.zig_slice(4, 6), src[0..2], @src(), "trusted clamped write data", .{});

    w.local_write_pos = 2;
    var v: u32 = 0x11223344;
    _ = try w.write_op(.COPY, .types(u32), .EXACTLY, 1, .AT_WRITE_POS, {}, .BIG_ENDIAN_BYTE_ORDER, TrustedWrite, .ADVANCE_WRITE_POS, {}, W_LIM.WriteOpSrc(.COPY, u32).from_src_single(&v));
    try Test.expect_equal_src(w.local_write_pos, 6, @src(), "trusted typed write advances to upper", .{});

    w.local_write_pos = 2;
    const vals = [_]u16{ 300, 300 };
    const varints = try w.write_op(.COPY, .types(u16), .EXACTLY, 2, .AT_WRITE_POS, {}, .VARINT_ENCODING, TrustedWrite, .ADVANCE_WRITE_POS, {}, .{ .src = &vals });
    try Test.expect_equal_src(varints.elems, 2, @src(), "trusted varint write elems", .{});
    try Test.expect_equal_src(varints.bytes, 4, @src(), "trusted varint write bytes", .{});
    try Test.expect_equal_src(w.local_write_pos, 6, @src(), "trusted varint write advances to upper", .{});
    try Test.expect_equal_src(list.get(2), 0xAC, @src(), "trusted varint write first byte", .{});

    const free = try w.write_op(.IGNORE, .bytes(), .UNTIL_END_OF_FREE_SPACE, {}, .AT_WRITE_POS, {}, .native_endian_byte_order, TrustedWrite, .KEEP_SAME_WRITE_POS, {}, {});
    try Test.expect_equal_src(free.bytes, 0, @src(), "trusted until free space at upper is zero length", .{});

    try Test.expect_true_src(w.err_info == null, @src(), "trusted writes record no errors", .{});
}

test "ByteReaderWriter -> trusted stream fills and growth settings" {
    const LA = ListAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const alloc = std.testing.allocator;

    // Stream reader that trusts the source to always provide the needed bytes.
    {
        const RS = ByteReaderWriter(LA.LIST_DEF, .{ .MODE = .READER_WITH_SOURCE_STREAM, .GROWTH_CHUNK_SIZE = 4 });
        const TrustedStream: BRW.ExtraReadSettings = .{ .op_never_clamps_or_exceeds_limits = true, .read_never_exhausts_stream = true };
        const source = [_]u8{ 1, 2, 3, 4, 5, 6, 0xC0, 0xB8, 0x02, 0xFF, 0x01, 0xAB, 0xCD };
        var source_reader = std.Io.Reader.fixed(&source);
        var list = LA.allocate_new(1, alloc);
        defer list.free(alloc);
        list.append_one(0x05, alloc);
        var rw = RS.init(&list, alloc, &source_reader, .{});
        var out: [8]u8 = undefined;

        const seek = try rw.read(.IGNORE, .bytes(), .EXACTLY, 0, .AT_POS_OFFSET_FROM_READ_POS, 3, .native_endian_byte_order, TrustedStream, .ADVANCE_READ_POS, .STREAM_IN_EXTRA_DATA_IF_NEEDED, {});
        try Test.expect_equal_src(@as(i64, @intCast(seek.offset_from_original_pos_to_start_pos)), 3, @src(), "trusted stream seek delta", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "trusted stream seek pos", .{});
        try Test.expect_equal_src(list.get_len(), 3, @src(), "trusted stream seek filled list", .{});

        const exact = try rw.read(.COPY, .bytes(), .EXACTLY, 4, .AT_READ_POS, {}, .native_endian_byte_order, TrustedStream, .ADVANCE_READ_POS, .STREAM_IN_EXTRA_DATA_IF_NEEDED, .{ .dest = &out });
        try Test.expect_equal_src(exact.bytes, 4, @src(), "trusted stream exact bytes", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..4], source[2..6], @src(), "trusted stream exact data", .{});

        var v: u16 = 0;
        _ = try rw.read(.COPY, .types(u16), .EXACTLY, 1, .AT_READ_POS, {}, .VARINT_ENCODING, TrustedStream, .ADVANCE_READ_POS, .STREAM_IN_EXTRA_DATA_IF_NEEDED, RS.ReadOpDest(.COPY, u16).to_dest_single(&v));
        try Test.expect_equal_src(v, @as(u16, 40000), @src(), "trusted stream varint value", .{});

        _ = try rw.read(.COPY, .types(u16), .EXACTLY, 1, .AT_READ_POS, {}, .VARINT_ENCODING, TrustedStream, .ADVANCE_READ_POS, .STREAM_IN_EXTRA_DATA_IF_NEEDED, RS.ReadOpDest(.COPY, u16).to_dest_single(&v));
        try Test.expect_equal_src(v, @as(u16, 255), @src(), "trusted stream second varint value", .{});

        var be: u16 = 0;
        _ = try rw.read(.COPY, .types(u16), .EXACTLY, 1, .AT_READ_POS, {}, .BIG_ENDIAN_BYTE_ORDER, TrustedStream, .ADVANCE_READ_POS, .STREAM_IN_EXTRA_DATA_IF_NEEDED, RS.ReadOpDest(.COPY, u16).to_dest_single(&be));
        try Test.expect_equal_src(be, @as(u16, 0xABCD), @src(), "trusted stream typed value", .{});
        try Test.expect_equal_src(rw.local_read_pos, 14, @src(), "trusted stream consumes everything", .{});
        try Test.expect_equal_src(list.get_len(), 14, @src(), "trusted stream list fully filled", .{});
        try Test.expect_true_src(rw.err_info == null, @src(), "trusted stream reads record no errors", .{});
    }

    // Growable writer that trusts growth allocations to always reserve the needed bytes.
    {
        const WG = ByteReaderWriter(LA.LIST_DEF, .{ .MODE = .WRITER_WITH_GROW_ALLOCATOR, .GROWTH_CHUNK_SIZE = 4 });
        const RG = ByteReaderWriter(LA.LIST_DEF, .{ .MODE = .READER_FIXED });
        const TrustedGrow: BRW.ExtraWriteSettings = .{ .op_never_clamps_or_exceeds_limits = true, .buffer_growth_never_fails = true };
        var list = LA.allocate_new(1, alloc);
        defer list.free(alloc);
        var w = WG.init(&list, alloc, {}, .{});

        const bytes = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8, 9 };
        const wb = try w.write_op(.COPY, .bytes(), .EXACTLY, bytes.len, .AT_WRITE_POS, {}, .native_endian_byte_order, TrustedGrow, .ADVANCE_WRITE_POS, .GROW_BUFFER_IF_NEEDED, .{ .src = &bytes });
        try Test.expect_equal_src(wb.bytes, 9, @src(), "trusted growth write bytes", .{});
        try Test.expect_equal_src(list.get_len(), 9, @src(), "trusted growth write len", .{});
        try Test.expect_true_src(list.get_cap() >= 9, @src(), "trusted growth write cap", .{});

        const vals = [_]u16{ 40000, 300 };
        const wv = try w.write_op(.COPY, .types(u16), .EXACTLY, vals.len, .AT_WRITE_POS, {}, .VARINT_ENCODING, TrustedGrow, .ADVANCE_WRITE_POS, .GROW_BUFFER_IF_NEEDED, .{ .src = &vals });
        try Test.expect_equal_src(wv.elems, 2, @src(), "trusted growth varint elems", .{});
        try Test.expect_equal_src(wv.bytes, 5, @src(), "trusted growth varint bytes", .{});

        var r = RG.init(&list, {}, {}, .{});
        var got: [9]u8 = undefined;
        try r.read_n_bytes(9, &got);
        try Test.expect_slices_equal_t_src(u8, &got, &bytes, @src(), "trusted growth read bytes", .{});
        var got_vals: [2]u16 = @splat(0);
        _ = try r.read_n_types(u16, .VARINT, 2, &got_vals);
        try Test.expect_slices_equal_t_src(u16, &got_vals, &vals, @src(), "trusted growth read varints", .{});
    }
}

test "ByteReaderWriter -> trusted settings across quantities, usages, and modes" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const LA = ListAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RR = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });
    const WW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .WRITER_FIXED });
    const RWRW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_WRITER_FIXED });
    const Trusted: BRW.ExtraReadSettings = .{ .op_never_clamps_or_exceeds_limits = true };
    const TrustedWrite: BRW.ExtraWriteSettings = .{ .op_never_clamps_or_exceeds_limits = true };
    const alloc = std.testing.allocator;

    const data = [_]u8{ 1, 0xAC, 0x02, 7, 0xC0, 0xB8, 0x02, 7 };
    var buf: [8]u8 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    for (data) |b| list.append_one_assume_cap(b);
    var out: [8]u8 = undefined;

    {
        var r = RR.init(&list, {}, {}, .{});
        const res = try r.read(.COPY, .bytes(), .UNTIL_END_OF_DATA, {}, .AT_READ_POS, {}, .native_endian_byte_order, Trusted, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(res.bytes, 8, @src(), "trusted until end of data bytes", .{});
        try Test.expect_equal_src(r.local_read_pos, 8, @src(), "trusted until end of data advances", .{});
    }
    {
        var r = RR.init(&list, {}, {}, .{});
        const res = try r.read(.COPY, .bytes(), .UNTIL_DELIMITER_EXCLUDED, 7, .AT_READ_POS, {}, .native_endian_byte_order, Trusted, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(res.bytes, 3, @src(), "trusted delimiter excluded bytes", .{});
    }
    {
        var r = RR.init(&list, {}, {}, .{});
        const pattern = [_]u8{ 0xAC, 0x02 };
        const res = try r.read(.COPY, .bytes(), .UNTIL_DELIMITER_PATTERN_EXCLUDED, pattern[0..], .AT_READ_POS, {}, .native_endian_byte_order, Trusted, .ADVANCE_READ_POS, {}, .{ .dest = &out });
        try Test.expect_equal_src(res.bytes, 1, @src(), "trusted delimiter pattern excluded bytes", .{});
    }
    {
        var r = RR.init(&list, {}, {}, .{});
        var vals: [4]u16 = @splat(0);
        const res = try r.read(.COPY, .types(u16), .UNTIL_DELIMITER_INCLUDED, 7, .AT_READ_POS, {}, .VARINT_ENCODING, Trusted, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(res.elems, 3, @src(), "trusted varint delimiter included elems", .{});
        try Test.expect_equal_src(res.bytes, 4, @src(), "trusted varint delimiter included bytes", .{});
    }
    {
        var r = RR.init(&list, {}, {}, .{});
        var vals: [8]u16 = @splat(0);
        const res = try r.read(.COPY, .types(u16), .UP_TO, 10, .AT_READ_POS, {}, .VARINT_ENCODING, Trusted, .ADVANCE_READ_POS, {}, .{ .dest = &vals });
        try Test.expect_equal_src(res.elems, 5, @src(), "trusted varint up to elems", .{});
        try Test.expect_equal_src(res.bytes, 8, @src(), "trusted varint up to bytes", .{});
    }
    {
        var r = RR.init(&list, {}, {}, .{});
        const viewed = try r.read(.VIEW, .bytes(), .EXACTLY, 3, .AT_READ_POS, {}, .native_endian_byte_order, Trusted, .KEEP_SAME_READ_POS, {}, {});
        try Test.expect_equal_src(viewed.bytes, 3, @src(), "trusted view bytes", .{});
        try Test.expect_slices_equal_t_src(u8, viewed.view, data[0..3], @src(), "trusted view data", .{});
        const skipped = try r.read(.IGNORE, .bytes(), .EXACTLY, 2, .AT_READ_POS, {}, .native_endian_byte_order, Trusted, .ADVANCE_READ_POS, {}, {});
        try Test.expect_equal_src(skipped.bytes, 2, @src(), "trusted skip bytes", .{});
    }

    // Fixed writer: up-to writes stop at capacity without errors; writes until the read position.
    {
        var wbuf: [8]u8 = undefined;
        var wlist = L.from_slice_set_empty(wbuf[0..]);
        var w = WW.init(&wlist, {}, {}, .{});
        const src = [_]u8{ 9, 9, 9, 9, 9, 9, 9, 9, 9, 9 };
        const up = try w.write_op(.COPY, .bytes(), .UP_TO, 10, .AT_WRITE_POS, {}, .native_endian_byte_order, TrustedWrite, .ADVANCE_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(up.bytes, 8, @src(), "trusted write up to stops at capacity", .{});
        try Test.expect_equal_src(w.local_write_pos, 8, @src(), "trusted write up to advances to capacity", .{});
    }
    {
        var wbuf: [8]u8 = undefined;
        var wlist = L.from_slice_set_empty(wbuf[0..]);
        var rw = RWRW.init(&wlist, {}, {}, .{});
        const src = [_]u8{ 5, 6, 7, 8 };
        var out2: [8]u8 = undefined;
        _ = try rw.write_op(.COPY, .bytes(), .EXACTLY, 4, .AT_WRITE_POS, {}, .native_endian_byte_order, TrustedWrite, .ADVANCE_WRITE_POS, {}, .{ .src = &src });
        _ = try rw.read(.COPY, .bytes(), .EXACTLY, 4, .AT_READ_POS, {}, .native_endian_byte_order, Trusted, .ADVANCE_READ_POS, {}, .{ .dest = &out2 });
        _ = try rw.seek_write_backward(.FROM_WRITE_POS, 2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
        const until_read = try rw.write_op(.COPY, .bytes(), .UNTIL_READ_POSITION, {}, .AT_WRITE_POS, {}, .native_endian_byte_order, TrustedWrite, .ADVANCE_WRITE_POS, {}, .{ .src = &src });
        try Test.expect_equal_src(until_read.bytes, 2, @src(), "trusted write until read position bytes", .{});
    }

    // Reader-writer with grow allocator: trusted growth writes and trusted reads round trip.
    {
        const RWG = ByteReaderWriter(LA.LIST_DEF, .{ .MODE = .READER_WRITER_WITH_GROW_ALLOCATOR, .GROWTH_CHUNK_SIZE = 4 });
        const TrustedGrow: BRW.ExtraWriteSettings = .{ .op_never_clamps_or_exceeds_limits = true, .buffer_growth_never_fails = true };
        var glist = LA.allocate_new(1, alloc);
        defer glist.free(alloc);
        var rwg = RWG.init(&glist, alloc, {}, .{});
        const vals = [_]u32{ 40000, 300 };
        const wv = try rwg.write_op(.COPY, .types(u32), .EXACTLY, vals.len, .AT_WRITE_POS, {}, .VARINT_ENCODING, TrustedGrow, .ADVANCE_WRITE_POS, .GROW_BUFFER_IF_NEEDED, .{ .src = &vals });
        try Test.expect_equal_src(wv.bytes, 5, @src(), "trusted reader-writer grow varint bytes", .{});
        var got: [2]u32 = @splat(0);
        const rv = try rwg.read(.COPY, .types(u32), .EXACTLY, 2, .AT_READ_POS, {}, .VARINT_ENCODING, Trusted, .ADVANCE_READ_POS, {}, .{ .dest = &got });
        try Test.expect_equal_src(rv.bytes, 5, @src(), "trusted reader-writer grow read varint bytes", .{});
        try Test.expect_slices_equal_t_src(u32, &got, &vals, @src(), "trusted reader-writer grow roundtrip", .{});
    }

    // Stream delimiter search that trusts the source to provide every scanned byte.
    {
        const RS = ByteReaderWriter(LA.LIST_DEF, .{ .MODE = .READER_WITH_SOURCE_STREAM, .GROWTH_CHUNK_SIZE = 4 });
        const TrustedStream: BRW.ExtraReadSettings = .{ .op_never_clamps_or_exceeds_limits = true, .read_never_exhausts_stream = true };
        const source = [_]u8{ 4, 5, 6, 9 };
        var source_reader = std.Io.Reader.fixed(&source);
        var slist = LA.allocate_new(2, alloc);
        defer slist.free(alloc);
        slist.append_one(2, alloc);
        slist.append_one(3, alloc);
        var rws = RS.init(&slist, alloc, &source_reader, .{});
        const res = try rws.read(.COPY, .bytes(), .UNTIL_DELIMITER_INCLUDED, 9, .AT_READ_POS, {}, .native_endian_byte_order, TrustedStream, .ADVANCE_READ_POS, .STREAM_IN_EXTRA_DATA_IF_NEEDED, .{ .dest = &out });
        try Test.expect_equal_src(res.bytes, 6, @src(), "trusted stream delimiter bytes", .{});
        try Test.expect_slices_equal_t_src(u8, out[0..6], &.{ 2, 3, 4, 5, 6, 9 }, @src(), "trusted stream delimiter data", .{});
    }
}

test "ByteReaderWriter -> chunked canonical scalars match scalar reference" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_WRITER_FIXED });
    const LANES = std.simd.suggestVectorLength(u8) orelse 1;
    const COUNT = LANES * 2 + 3;
    const Values = struct {
        bools: [COUNT]bool,
        unsigned_narrow: [COUNT]u3,
        signed_narrow: [COUNT]i5,
        words: [COUNT]u12,
        narrow_enums: [COUNT]NarrowEnum,
        signed_narrow_enums: [COUNT]SignedNarrowEnum,
        sparse_enums: [COUNT]SparseEnum,

        fn init() @This() {
            var self: @This() = undefined;
            for (0..COUNT) |i| {
                self.bools[i] = i % 3 == 0;
                self.unsigned_narrow[i] = @intCast((i * 5) % 8);
                self.signed_narrow[i] = @intCast(@as(isize, @intCast(i % 31)) - 15);
                self.words[i] = @intCast((i * 257) & 0x0FFF);
                self.narrow_enums[i] = if (i % 2 == 0) .A else .B;
                self.signed_narrow_enums[i] = if (i % 2 == 0) .NEG else .POS;
                self.sparse_enums[i] = if (i % 3 == 0) .A else .B;
            }
            return self;
        }
    };

    const Harness = struct {
        fn write_chunked(rw: *RW, values: *const Values, comptime ENC: BRW.OpEncoding) !void {
            _ = try rw.write_n_types(bool, ENC, COUNT, &values.bools);
            _ = try rw.write_n_types(u3, ENC, COUNT, &values.unsigned_narrow);
            _ = try rw.write_n_types(i5, ENC, COUNT, &values.signed_narrow);
            _ = try rw.write_n_types(u12, ENC, COUNT, &values.words);
            _ = try rw.write_n_types(NarrowEnum, ENC, COUNT, &values.narrow_enums);
            _ = try rw.write_n_types(SignedNarrowEnum, ENC, COUNT, &values.signed_narrow_enums);
            _ = try rw.write_n_types(SparseEnum, ENC, COUNT, &values.sparse_enums);
        }

        fn write_scalar(rw: *RW, values: *const Values, comptime ENC: BRW.OpEncoding) !void {
            for (&values.bools) |*v| _ = try rw.write_type(bool, ENC, v);
            for (&values.unsigned_narrow) |*v| _ = try rw.write_type(u3, ENC, v);
            for (&values.signed_narrow) |*v| _ = try rw.write_type(i5, ENC, v);
            for (&values.words) |*v| _ = try rw.write_type(u12, ENC, v);
            for (&values.narrow_enums) |*v| _ = try rw.write_type(NarrowEnum, ENC, v);
            for (&values.signed_narrow_enums) |*v| _ = try rw.write_type(SignedNarrowEnum, ENC, v);
            for (&values.sparse_enums) |*v| _ = try rw.write_type(SparseEnum, ENC, v);
        }

        fn read_strict(rw: *RW, comptime ENC: BRW.OpEncoding) !Values {
            const Strict: BRW.ExtraReadSettings = .{ .strict_booleans = true, .strict_non_byte_width_ints = true };
            var out: Values = undefined;
            _ = try rw.read(.COPY, .types(bool), .EXACTLY, COUNT, .AT_READ_POS, {}, ENC, Strict, .ADVANCE_READ_POS, {}, .{ .dest = &out.bools });
            _ = try rw.read(.COPY, .types(u3), .EXACTLY, COUNT, .AT_READ_POS, {}, ENC, Strict, .ADVANCE_READ_POS, {}, .{ .dest = &out.unsigned_narrow });
            _ = try rw.read(.COPY, .types(i5), .EXACTLY, COUNT, .AT_READ_POS, {}, ENC, Strict, .ADVANCE_READ_POS, {}, .{ .dest = &out.signed_narrow });
            _ = try rw.read(.COPY, .types(u12), .EXACTLY, COUNT, .AT_READ_POS, {}, ENC, Strict, .ADVANCE_READ_POS, {}, .{ .dest = &out.words });
            _ = try rw.read(.COPY, .types(NarrowEnum), .EXACTLY, COUNT, .AT_READ_POS, {}, ENC, Strict, .ADVANCE_READ_POS, {}, .{ .dest = &out.narrow_enums });
            _ = try rw.read(.COPY, .types(SignedNarrowEnum), .EXACTLY, COUNT, .AT_READ_POS, {}, ENC, Strict, .ADVANCE_READ_POS, {}, .{ .dest = &out.signed_narrow_enums });
            _ = try rw.read(.COPY, .types(SparseEnum), .EXACTLY, COUNT, .AT_READ_POS, {}, ENC, Strict, .ADVANCE_READ_POS, {}, .{ .dest = &out.sparse_enums });
            return out;
        }
    };

    const values = Values.init();
    inline for ([_]BRW.OpEncoding{ .LITTLE_ENDIAN, .BIG_ENDIAN }) |enc| {
        var chunked_buf: [1024]u8 = undefined;
        var chunked_list = L.from_slice_set_empty(chunked_buf[0..]);
        var chunked_writer = RW.init(&chunked_list, {}, {}, .{});
        try Harness.write_chunked(&chunked_writer, &values, enc);

        var scalar_buf: [1024]u8 = undefined;
        var scalar_list = L.from_slice_set_empty(scalar_buf[0..]);
        var scalar_writer = RW.init(&scalar_list, {}, {}, .{});
        try Harness.write_scalar(&scalar_writer, &values, enc);
        try std.testing.expectEqualSlices(u8, scalar_list.zig_slice(0, scalar_list.get_len()), chunked_list.zig_slice(0, chunked_list.get_len()));

        var reader = RW.init(&chunked_list, {}, {}, .{});
        const decoded = try Harness.read_strict(&reader, enc);
        try std.testing.expectEqualSlices(bool, &values.bools, &decoded.bools);
        try std.testing.expectEqualSlices(u3, &values.unsigned_narrow, &decoded.unsigned_narrow);
        try std.testing.expectEqualSlices(i5, &values.signed_narrow, &decoded.signed_narrow);
        try std.testing.expectEqualSlices(u12, &values.words, &decoded.words);
        try std.testing.expectEqualSlices(NarrowEnum, &values.narrow_enums, &decoded.narrow_enums);
        try std.testing.expectEqualSlices(SignedNarrowEnum, &values.signed_narrow_enums, &decoded.signed_narrow_enums);
        try std.testing.expectEqualSlices(SparseEnum, &values.sparse_enums, &decoded.sparse_enums);
    }
}

test "ByteReaderWriter -> chunked canonical validation preserves lenient values and exact errors" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });
    const LANES = std.simd.suggestVectorLength(u8) orelse 1;
    const COUNT = LANES * 2 + 3;
    const BAD = LANES + 1;
    const Strict: BRW.ExtraReadSettings = .{ .strict_booleans = true, .strict_non_byte_width_ints = true };

    // Lenient bool chunks normalize every nonzero byte without reading bool-vector storage.
    {
        var raw: [COUNT]u8 = undefined;
        for (&raw, 0..) |*v, i| v.* = switch (i % 4) {
            0 => 0,
            1 => 1,
            2 => 2,
            else => 0xFF,
        };
        var list = L.from_slice_set_empty(raw[0..]);
        list.set_len(raw.len);
        var reader = RW.init(&list, {}, {}, .{});
        var out: [COUNT]bool = undefined;
        _ = try reader.read_n_types(bool, .LITTLE_ENDIAN, COUNT, &out);
        for (raw, out) |byte, value| try std.testing.expectEqual(byte != 0, value);
    }

    // Lenient narrow reads discard every padding bit in both wire orders.
    inline for ([_]BRW.OpEncoding{ .LITTLE_ENDIAN, .BIG_ENDIAN }) |enc| {
        var raw: [COUNT]u8 = @splat(if (enc == .LITTLE_ENDIAN) 0xF8 else 0x1F);
        var list = L.from_slice_set_empty(raw[0..]);
        list.set_len(raw.len);
        var reader = RW.init(&list, {}, {}, .{});
        var out: [COUNT]u3 = undefined;
        _ = try reader.read_n_types(u3, enc, COUNT, &out);
        for (out) |value| try std.testing.expectEqual(@as(u3, 0), value);
    }

    // The second bool chunk fails: prior values are decoded, later values remain untouched,
    // and scalar fallback reports the original element index.
    {
        var raw: [COUNT]u8 = @splat(0);
        raw[BAD] = 2;
        var list = L.from_slice_set_empty(raw[0..]);
        list.set_len(raw.len);
        var reader = RW.init(&list, {}, {}, .{});
        var out: [COUNT]bool = @splat(true);
        try std.testing.expectError(error.BYTE_READER_INVALID_BOOL_VALUE, reader.read(.COPY, .types(bool), .EXACTLY, COUNT, .AT_READ_POS, {}, .LITTLE_ENDIAN, Strict, .ADVANCE_READ_POS, {}, .{ .dest = &out }));
        try std.testing.expectEqual(@as(u32, BAD), reader.err_info.?.count.elements_read);
        try std.testing.expectEqual(@as(u32, BAD), reader.err_info.?.count.bytes_read);
        try std.testing.expectEqual(false, out[0]);
        try std.testing.expectEqual(true, out[BAD + 1]);
        try std.testing.expectEqual(@as(u32, 0), reader.local_read_pos);
    }

    // Narrow padding failures use the high unused bits in little-endian order and the low
    // unused bits in big-endian order.
    inline for ([_]BRW.OpEncoding{ .LITTLE_ENDIAN, .BIG_ENDIAN }) |enc| {
        var raw: [COUNT]u8 = @splat(0);
        raw[BAD] = if (enc == .LITTLE_ENDIAN) 0x80 else 0x01;
        var list = L.from_slice_set_empty(raw[0..]);
        list.set_len(raw.len);
        var reader = RW.init(&list, {}, {}, .{});
        var out: [COUNT]u3 = @splat(7);
        try std.testing.expectError(error.BYTE_READER_NON_CANONICAL_PADDING_BITS, reader.read(.COPY, .types(u3), .EXACTLY, COUNT, .AT_READ_POS, {}, enc, Strict, .ADVANCE_READ_POS, {}, .{ .dest = &out }));
        try std.testing.expectEqual(@as(u32, BAD), reader.err_info.?.count.elements_read);
        try std.testing.expectEqual(@as(u32, BAD), reader.err_info.?.count.bytes_read);
        try std.testing.expectEqual(@as(u3, 7), out[BAD + 1]);
    }

    // Full-width and narrow exhaustive enums both fall back at the exact invalid tag.
    {
        var raw: [COUNT]u8 = @splat(1);
        raw[BAD] = 3;
        var list = L.from_slice_set_empty(raw[0..]);
        list.set_len(raw.len);
        var reader = RW.init(&list, {}, {}, .{});
        var out: [COUNT]SparseEnum = @splat(.B);
        try std.testing.expectError(error.BYTE_READER_INVALID_ENUM_VALUE, reader.read_n_types(SparseEnum, .LITTLE_ENDIAN, COUNT, &out));
        try std.testing.expectEqual(@as(u32, BAD), reader.err_info.?.count.elements_read);
        try std.testing.expectEqual(SparseEnum.B, out[BAD + 1]);
    }
    {
        var raw: [COUNT * 2]u8 = @splat(0);
        raw[BAD * 2] = 1;
        var list = L.from_slice_set_empty(raw[0..]);
        list.set_len(raw.len);
        var reader = RW.init(&list, {}, {}, .{});
        var out: [COUNT]NarrowEnum = @splat(.B);
        try std.testing.expectError(error.BYTE_READER_INVALID_ENUM_VALUE, reader.read_n_types(NarrowEnum, .LITTLE_ENDIAN, COUNT, &out));
        try std.testing.expectEqual(@as(u32, BAD), reader.err_info.?.count.elements_read);
        try std.testing.expectEqual(@as(u32, BAD * 2), reader.err_info.?.count.bytes_read);
        try std.testing.expectEqual(NarrowEnum.B, out[BAD + 1]);
    }
}
