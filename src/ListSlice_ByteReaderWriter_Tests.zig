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
    try rw.read_n(3, &out);
    try Test.expect_slices_equal_t_src(u8, out[0..3], data[0..3], @src(), "read_n bytes", .{});
    try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "read_n advances", .{});

    try rw.peek_n(2, &out);
    try Test.expect_slices_equal_t_src(u8, out[0..2], data[3..5], @src(), "peek_n bytes", .{});
    try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "peek_n does not advance", .{});

    const read_count = try rw.read_up_to_n(10, &out);
    try Test.expect_equal_src(read_count, 2, @src(), "read_up_to_n count", .{});
    try Test.expect_slices_equal_t_src(u8, out[0..2], data[3..5], @src(), "read_up_to_n bytes", .{});
    try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "read_up_to_n advances", .{});

    const peek_count = try rw.peek_up_to_n(4, &out);
    try Test.expect_equal_src(peek_count, 0, @src(), "peek_up_to_n at end count", .{});
    try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "peek_up_to_n at end pos", .{});

    _ = try rw.seek_read_absolute(1, .CLAMP_SEEK_WITHIN_LIMITS);
    try rw.skip_read_n(2);
    try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "skip_read_n advances", .{});
    try rw.read_n(1, &out);
    try Test.expect_equal_src(out[0], 40, @src(), "read after skip_read_n", .{});

    const skipped = try rw.skip_read_up_to_n(10);
    try Test.expect_equal_src(skipped, 1, @src(), "skip_read_up_to_n count", .{});
    try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "skip_read_up_to_n advances", .{});

    try Test.expect_specific_err_union_src(rw.read_n(1, &out), Error.BYTE_READER_OUT_OF_DATA, @src(), "read_n out of data", .{});
    try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "read_n error preserves pos", .{});
    try Test.expect_true_src(rw.err_info != null, @src(), "read_n error recorded", .{});
    try Test.expect_equal_src(rw.err_info.?.op, Op.READ_N, @src(), "read_n error op", .{});
    try Test.expect_equal_src(rw.err_info.?.err_kind, BRW.ErrKind.OUT_OF_DATA_TO_READ, @src(), "read_n error kind", .{});

    try Test.expect_specific_err_union_src(rw.skip_read_n(1), Error.BYTE_READER_OUT_OF_DATA, @src(), "skip_read_n out of data", .{});
    try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "skip_read_n error preserves pos", .{});
    try Test.expect_equal_src(rw.err_info.?.op, Op.SKIP_READ_N, @src(), "skip_read_n error op", .{});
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
    try rw.read_type(u16, .NATIVE_ENDIAN, &v);
    try Test.expect_equal_src(v, @as(u16, 0x1234), @src(), "native endian u16", .{});
    try Test.expect_equal_src(rw.local_read_pos, 2, @src(), "read_type advances", .{});
    try rw.read_type(u16, .BIG_ENDIAN, &v);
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
        try rrw.read_type(u16, .BIG_ENDIAN, &rv);
        try Test.expect_equal_src(rv, @as(u16, 0x1234), @src(), "ring big endian u16", .{});
    }

    {
        const Arr = [10]u32;
        var abuf: [48]u8 = undefined;
        var alist = L.from_slice_set_empty(abuf[0..]);
        for (1..11) |i| appendBeU32(&alist, @intCast(i));
        var arw = RW.init(&alist, {}, {}, .{});
        var arr: Arr = undefined;
        try arw.read_type(Arr, .BIG_ENDIAN, &arr);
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
        try rrw.read_type(@TypeOf(arr), .BIG_ENDIAN, &arr);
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
        try Test.expect_equal_src(prw.err_info.?.err_kind, BRW.ErrKind.REVERSE_ENDIAN_UNSUPPORTED_TYPE, @src(), "unsupported reverse error kind", .{});
        try Test.expect_equal_src(prw.local_read_pos, 0, @src(), "unsupported reverse preserves pos", .{});
        try prw.read_type(Pair, .NATIVE_ENDIAN, &pair);
        try Test.expect_equal_src(pair.a, @as(u16, 1), @src(), "same-order struct field a", .{});
        try Test.expect_equal_src(pair.b, @as(u16, 2), @src(), "same-order struct field b", .{});
    }

    // peek_type must not advance, and skip_read_type must advance.
    var pbuf: [8]u8 = undefined;
    var plist = L.from_slice_set_empty(pbuf[0..]);
    for (data) |b| plist.append_one_assume_cap(b);
    var prw = RW.init(&plist, {}, {}, .{});
    var pv: u16 = 0;
    try prw.peek_type(u16, .NATIVE_ENDIAN, &pv);
    try Test.expect_equal_src(pv, @as(u16, 0x1234), @src(), "peek_type value", .{});
    try Test.expect_equal_src(prw.local_read_pos, 0, @src(), "peek_type preserves pos", .{});
    try prw.skip_read_type(u16);
    try Test.expect_equal_src(prw.local_read_pos, 2, @src(), "skip_read_type advances", .{});
}

test "ByteReaderWriter -> varints, overflow, skip, and sub readers" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });

    // u16 40000, u8 255, i16 -2 (zigzag), an overflowing u8 varint, then an overlong u8 varint.
    const data = [_]u8{ 0x82, 0xB8, 0x40, 0x81, 0x7F, 0x03, 0x82, 0x00, 0x80, 0x80, 0x00 };
    var buf: [16]u8 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    for (data) |b| list.append_one_assume_cap(b);
    var rw = RW.init(&list, {}, {}, .{});

    var v16: u16 = 0;
    const peeked = try rw.peek_type_varint(u16, .VARINT, &v16);
    try Test.expect_equal_src(peeked, 3, @src(), "peek_type_varint count", .{});
    try Test.expect_equal_src(v16, @as(u16, 40000), @src(), "peek_type_varint value", .{});
    try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "peek_type_varint preserves pos", .{});

    const n1 = try rw.read_type_varint(u16, .VARINT, &v16);
    try Test.expect_equal_src(n1, 3, @src(), "u16 varint byte count", .{});
    try Test.expect_equal_src(v16, @as(u16, 40000), @src(), "u16 varint value", .{});
    try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "u16 varint advances", .{});

    var v8: u8 = 0;
    const n2 = try rw.read_type_varint(u8, .VARINT, &v8);
    try Test.expect_equal_src(n2, 2, @src(), "u8 varint byte count", .{});
    try Test.expect_equal_src(v8, @as(u8, 255), @src(), "u8 varint value", .{});

    var vi: i16 = 0;
    const n3 = try rw.read_type_varint(i16, .VARINT_ZIGZAG, &vi);
    try Test.expect_equal_src(n3, 1, @src(), "zigzag varint byte count", .{});
    try Test.expect_equal_src(vi, @as(i16, -2), @src(), "zigzag varint value", .{});
    try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "varints advance", .{});

    try Test.expect_specific_err_union_src(rw.read_type_varint(u8, .VARINT, &v8), Error.BYTE_READER_VARINT_TOO_LARGE_FOR_TARGET_TYPE, @src(), "u8 varint overflow", .{});
    try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "varint overflow preserves pos", .{});
    _ = try rw.seek_read_absolute(8, .CLAMP_SEEK_WITHIN_LIMITS);
    try Test.expect_specific_err_union_src(rw.skip_read_type_varint(u8), Error.BYTE_READER_VARINT_TOO_LARGE_FOR_TARGET_TYPE, @src(), "skip overlong varint", .{});
    try Test.expect_equal_src(rw.local_read_pos, 8, @src(), "skip overlong varint preserves pos", .{});

    _ = try rw.seek_read_absolute(0, .CLAMP_SEEK_WITHIN_LIMITS);
    const skipped = try rw.skip_read_type_varint(u16);
    try Test.expect_equal_src(skipped, 3, @src(), "skip_read_type_varint count", .{});
    try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "skip_read_type_varint advances", .{});

    const sub_result = try rw.sub_read_type_varint(u8);
    try Test.expect_equal_src(sub_result[1], 2, @src(), "sub_read_type_varint count", .{});
    try Test.expect_equal_src(sub_result[0].list.get_len(), 2, @src(), "sub_read_type_varint slice len", .{});
    try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "sub_read_type_varint advances parent", .{});
    var sub = sub_result[0];
    var sv: u8 = 0;
    _ = try sub.read_type_varint(u8, .VARINT, &sv);
    try Test.expect_equal_src(sv, @as(u8, 255), @src(), "sub varint value", .{});

    {
        var abuf: [4]u8 = undefined;
        var alist = L.from_slice_set_empty(abuf[0..]);
        for ([_]u8{ 1, 2 }) |b| alist.append_one_assume_cap(b);
        var arw = RW.init(&alist, {}, {}, .{});
        var arr: [2]u8 = .{ 0, 0 };
        const an = try arw.read_type_varint([2]u8, .VARINT, &arr);
        try Test.expect_equal_src(an, 2, @src(), "array varint count", .{});
        try Test.expect_slices_equal_t_src(u8, &arr, &.{ 1, 2 }, @src(), "array varint values", .{});
    }
}

test "ByteReaderWriter -> reads and varints across ring buffer wrap" {
    {
        const LR = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .RING_BUFFER);
        const RWR = ByteReaderWriter(LR.LIST_DEF, .{ .MODE = .READER_FIXED });
        var buf: [8]u8 = undefined;
        const data = [_]u8{ 0x82, 0xB8, 0x40, 0xAA, 0xBB };
        var list = LR.from_slice_set_empty(buf[0..]);
        list.root_offset = 7;
        for (data) |b| list.append_one_assume_cap(b);
        var rw = RWR.init(&list, {}, {}, .{});

        var v: u16 = 0;
        const n = try rw.read_type_varint(u16, .VARINT, &v);
        try Test.expect_equal_src(n, 3, @src(), "ring varint count", .{});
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
        try rw.read_n(4, &out);
        try Test.expect_slices_equal_t_src(u8, out[0..4], data[0..4], @src(), "ring read_n crosses wrap", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "ring read_n advances", .{});
    }
}

test "ByteReaderWriter -> source stream fills reads, varints, and seeks" {
    const LA = ListAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(LA.LIST_DEF, .{ .MODE = .READER_WITH_SOURCE_STREAM, .GROWTH_CHUNK_SIZE = 4 });
    const alloc = std.testing.allocator;

    {
        const source = [_]u8{ 0xB8, 0x40 };
        var source_reader = std.Io.Reader.fixed(&source);
        var list = LA.allocate_new(1, alloc);
        defer list.free(alloc);
        list.append_one(0x82, alloc);
        var rw = RW.init(&list, alloc, &source_reader, .{});
        var v: u16 = 0;
        const n = try rw.read_type_varint(u16, .VARINT, &v);
        try Test.expect_equal_src(n, 3, @src(), "stream varint count", .{});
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
        try rw.read_n(3, &out);
        try Test.expect_slices_equal_t_src(u8, out[0..3], source[0..3], @src(), "stream read_n bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "stream read_n advances", .{});

        const count = try rw.read_up_to_n(10, &out);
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

test "ByteReaderWriter -> sub readers and sub reader-writers" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });
    const RWRW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_WRITER_FIXED });

    const data = [_]u8{ 0x82, 0xB8, 0x40, 1, 2, 3, 4, 5, 6, 7, 8, 9 };
    var buf: [16]u8 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    for (data) |b| list.append_one_assume_cap(b);

    {
        var rw = RW.init(&list, {}, {}, .{});
        var sub_n = try rw.sub_read_n(4);
        try Test.expect_equal_src(sub_n.list.get_len(), 4, @src(), "sub_read_n len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "sub_read_n parent advances", .{});
        var out: [4]u8 = undefined;
        try sub_n.read_n(4, &out);
        try Test.expect_slices_equal_t_src(u8, &out, data[0..4], @src(), "sub_read_n bytes", .{});
    }
    {
        var rw = RW.init(&list, {}, {}, .{});
        var up_result = try rw.sub_read_up_to_n(20);
        try Test.expect_equal_src(up_result[1], data.len, @src(), "sub_read_up_to_n count", .{});
        try Test.expect_equal_src(up_result[0].list.get_len(), data.len, @src(), "sub_read_up_to_n len", .{});
        try Test.expect_equal_src(rw.local_read_pos, data.len, @src(), "sub_read_up_to_n parent advances", .{});
    }
    {
        var rw = RW.init(&list, {}, {}, .{});
        var sub_t = try rw.sub_read_type(u16);
        try Test.expect_equal_src(sub_t.list.get_len(), 2, @src(), "sub_read_type len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 2, @src(), "sub_read_type parent advances", .{});
    }
    {
        var rw = RW.init(&list, {}, {}, .{});
        var var_result = try rw.sub_read_type_varint(u16);
        try Test.expect_equal_src(var_result[1], 3, @src(), "sub_read_type_varint count", .{});
        try Test.expect_equal_src(var_result[0].list.get_len(), 3, @src(), "sub_read_type_varint len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "sub_read_type_varint parent advances", .{});
        var v: u16 = 0;
        _ = try var_result[0].read_type_varint(u16, .VARINT, &v);
        try Test.expect_equal_src(v, @as(u16, 40000), @src(), "sub_read_type_varint value", .{});
    }
    {
        var rw = RWRW.init(&list, {}, {}, .{});
        var sub_n = try rw.sub_read_write_n_from_read_pos(5);
        try Test.expect_equal_src(sub_n.list.get_len(), 5, @src(), "sub_read_write_n len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "sub_read_write_n parent advances", .{});
        var out: [5]u8 = undefined;
        try sub_n.read_n(5, &out);
        try Test.expect_slices_equal_t_src(u8, &out, data[0..5], @src(), "sub_read_write_n bytes", .{});
    }
    {
        var rw = RWRW.init(&list, {}, {}, .{});
        var sub_t = try rw.sub_read_write_type(u16);
        try Test.expect_equal_src(sub_t.list.get_len(), 2, @src(), "sub_read_write_type len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 2, @src(), "sub_read_write_type parent advances", .{});
    }
    {
        var rw = RWRW.init(&list, {}, {}, .{});
        var var_result = try rw.sub_read_write_type_varint(u16);
        try Test.expect_equal_src(var_result[1], 3, @src(), "sub_read_write_type_varint count", .{});
        try Test.expect_equal_src(var_result[0].list.get_len(), 3, @src(), "sub_read_write_type_varint len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "sub_read_write_type_varint parent advances", .{});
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
        try Test.expect_specific_err_union_src(fw.read_n(3, &out), Error.BYTE_READER_READ_BEYOND_WRITE_POS, @src(), "enforced read beyond write pos", .{});
        try Test.expect_equal_src(fw.err_info.?.op, Op.READ_N, @src(), "enforced read error op", .{});
        try Test.expect_specific_err_union_src(fw.seek_read_backward(.FROM_END_OF_DATA, 0, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS), Error.BYTE_READER_SEEK_READ_BEYOND_WRITE_POS, @src(), "enforced backward seek beyond write pos", .{});
        try Test.expect_equal_src(fw.err_info.?.op, Op.SEEK_READ_BACKWARD, @src(), "enforced backward seek error op", .{});
        _ = try fw.seek_read_forward(.FROM_START_OF_DATA, 5, .CLAMP_SEEK_WITHIN_LIMITS);
        try Test.expect_equal_src(fw.local_read_pos, 2, @src(), "enforced forward seek clamps to write pos", .{});
    }
}

test "ByteReaderWriter -> typed up-to-n operations, views, and partial results" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });
    const RWRW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_WRITER_FIXED });

    const fixed_data = [_]u8{ 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0xAA };
    var fixed_buf: [16]u8 = undefined;
    var fixed_list = L.from_slice_set_empty(fixed_buf[0..]);
    for (fixed_data) |b| fixed_list.append_one_assume_cap(b);

    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        var vals: [5]u16 = undefined;
        const n = try rw.read_up_to_n_types(u16, .BIG_ENDIAN, 5, &vals);
        try Test.expect_equal_src(n, 3, @src(), "read_up_to_n_types partial count", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 0x1122), @src(), "read_up_to_n_types elem 0", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 0x3344), @src(), "read_up_to_n_types elem 1", .{});
        try Test.expect_equal_src(vals[2], @as(u16, 0x5566), @src(), "read_up_to_n_types elem 2", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "read_up_to_n_types advances", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        var vals: [5]u16 = undefined;
        const n = try rw.peek_up_to_n_types(u16, .BIG_ENDIAN, 5, &vals);
        try Test.expect_equal_src(n, 3, @src(), "peek_up_to_n_types partial count", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 0x3344), @src(), "peek_up_to_n_types elem 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "peek_up_to_n_types preserves pos", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        const n = try rw.skip_read_up_to_n_types(u16, 5);
        try Test.expect_equal_src(n, 3, @src(), "skip_read_up_to_n_types partial count", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "skip_read_up_to_n_types advances", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        const res = try rw.sub_read_up_to_n_types(u16, 5);
        try Test.expect_equal_src(res[1], 3, @src(), "sub_read_up_to_n_types count", .{});
        try Test.expect_equal_src(res[0].list.get_len(), 6, @src(), "sub_read_up_to_n_types len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "sub_read_up_to_n_types advances", .{});
    }
    {
        var rw = RWRW.init(&fixed_list, {}, {}, .{});
        const res = try rw.sub_read_write_up_to_n_types_from_read_pos(u16, 5);
        try Test.expect_equal_src(res[1], 3, @src(), "sub_read_write_up_to_n_types count", .{});
        try Test.expect_equal_src(res[0].list.get_len(), 6, @src(), "sub_read_write_up_to_n_types len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 6, @src(), "sub_read_write_up_to_n_types advances", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        const view = try rw.view_read_up_to_n_types(u16, 2);
        try Test.expect_equal_src(view.len, 2, @src(), "view_read_up_to_n_types len", .{});
        const view_bytes: [*]const u8 = @ptrCast(view.ptr);
        try Test.expect_slices_equal_t_src(u8, view_bytes[0..4], fixed_data[0..4], @src(), "view_read_up_to_n_types bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_read_up_to_n_types preserves pos", .{});
        const adv_view = try rw.view_advance_read_up_to_n_types(u16, 2);
        try Test.expect_equal_src(adv_view.len, 2, @src(), "view_advance_read_up_to_n_types len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "view_advance_read_up_to_n_types advances", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        const v1 = try rw.view_read_n(3);
        try Test.expect_slices_equal_t_src(u8, v1[0..3], fixed_data[0..3], @src(), "view_read_n bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_read_n preserves pos", .{});
        const v2 = try rw.view_read_up_to_n(100);
        try Test.expect_slices_equal_t_src(u8, v2, fixed_data[0..], @src(), "view_read_up_to_n bytes", .{});
        const v3 = try rw.view_advance_read_n(3);
        try Test.expect_slices_equal_t_src(u8, v3[0..3], fixed_data[0..3], @src(), "view_advance_read_n bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 3, @src(), "view_advance_read_n advances", .{});
        const v4 = try rw.view_advance_read_up_to_n(100);
        try Test.expect_slices_equal_t_src(u8, v4, fixed_data[3..], @src(), "view_advance_read_up_to_n bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, fixed_data.len, @src(), "view_advance_read_up_to_n advances", .{});
    }

    // Varints: u16 40000, u16 300, then an incomplete trailing varint.
    const varint_data = [_]u8{ 0x82, 0xB8, 0x40, 0x82, 0x2C, 0x80 };
    var varint_buf: [16]u8 = undefined;
    var varint_list = L.from_slice_set_empty(varint_buf[0..]);
    for (varint_data) |b| varint_list.append_one_assume_cap(b);

    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        var vals: [5]u16 = undefined;
        const res = try rw.read_up_to_n_types_varint(u16, .VARINT, 5, &vals);
        try Test.expect_equal_src(res.elems, 2, @src(), "read_up_to_n_types_varint elems", .{});
        try Test.expect_equal_src(res.bytes, 5, @src(), "read_up_to_n_types_varint bytes", .{});
        try Test.expect_equal_src(vals[0], @as(u16, 40000), @src(), "read_up_to_n_types_varint val 0", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 300), @src(), "read_up_to_n_types_varint val 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "read_up_to_n_types_varint advances", .{});
    }
    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        var vals: [5]u16 = undefined;
        const res = try rw.peek_up_to_n_types_varint(u16, .VARINT, 5, &vals);
        try Test.expect_equal_src(res.elems, 2, @src(), "peek_up_to_n_types_varint elems", .{});
        try Test.expect_equal_src(res.bytes, 5, @src(), "peek_up_to_n_types_varint bytes", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 300), @src(), "peek_up_to_n_types_varint val 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "peek_up_to_n_types_varint preserves pos", .{});
    }
    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        const res = try rw.skip_read_up_to_n_types_varint(u16, 5);
        try Test.expect_equal_src(res.elems, 2, @src(), "skip_read_up_to_n_types_varint elems", .{});
        try Test.expect_equal_src(res.bytes, 5, @src(), "skip_read_up_to_n_types_varint bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "skip_read_up_to_n_types_varint advances", .{});
    }
    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        const res = try rw.sub_read_up_to_n_types_varint(u16, 5);
        try Test.expect_equal_src(res[1].elems, 2, @src(), "sub_read_up_to_n_types_varint elems", .{});
        try Test.expect_equal_src(res[1].bytes, 5, @src(), "sub_read_up_to_n_types_varint bytes", .{});
        try Test.expect_equal_src(res[0].list.get_len(), 5, @src(), "sub_read_up_to_n_types_varint len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "sub_read_up_to_n_types_varint advances", .{});
    }
    {
        var rw = RWRW.init(&varint_list, {}, {}, .{});
        const res = try rw.sub_read_write_up_to_n_types_varint_from_read_pos(u16, 5);
        try Test.expect_equal_src(res[1].elems, 2, @src(), "sub_read_write_up_to_n_types_varint elems", .{});
        try Test.expect_equal_src(res[0].list.get_len(), 5, @src(), "sub_read_write_up_to_n_types_varint len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "sub_read_write_up_to_n_types_varint advances", .{});
    }
    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        const view = try rw.view_read_up_to_n_types_varint(u16, 5);
        try Test.expect_slices_equal_t_src(u8, view, varint_data[0..5], @src(), "view_read_up_to_n_types_varint bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_read_up_to_n_types_varint preserves pos", .{});
        const adv_view = try rw.view_advance_read_up_to_n_types_varint(u16, 5);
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
        const view = try rrw.view_read_up_to_n_types_varint(u16, 5);
        try Test.expect_equal_src(view[0].len + view[1].len, 5, @src(), "ring varint view total len", .{});
        try Test.expect_slices_equal_t_src(u8, view[0], varint_data[0..view[0].len], @src(), "ring varint view first slice", .{});
        try Test.expect_slices_equal_t_src(u8, view[1], varint_data[view[0].len..5], @src(), "ring varint view second slice", .{});
        try Test.expect_equal_src(rrw.local_read_pos, 0, @src(), "ring varint view preserves pos", .{});
    }
}

test "ByteReaderWriter -> exact n types operations and error position preservation" {
    const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED });
    const RWRW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_WRITER_FIXED });

    const fixed_data = [_]u8{ 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0xAA };
    var fixed_buf: [16]u8 = undefined;
    var fixed_list = L.from_slice_set_empty(fixed_buf[0..]);
    for (fixed_data) |b| fixed_list.append_one_assume_cap(b);

    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        var vals: [4]u16 = undefined;
        try Test.expect_equal_src(try rw.read_n_types(u16, .BIG_ENDIAN, 2, &vals), 2, @src(), "read_n_types count", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 0x3344), @src(), "read_n_types val 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "read_n_types advances", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        var vals: [4]u16 = undefined;
        try Test.expect_equal_src(try rw.peek_n_types(u16, .BIG_ENDIAN, 2, &vals), 2, @src(), "peek_n_types count", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 0x3344), @src(), "peek_n_types val 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "peek_n_types preserves pos", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        try Test.expect_equal_src(try rw.skip_read_n_types(u16, 2), 2, @src(), "skip_read_n_types count", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "skip_read_n_types advances", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        const res = try rw.sub_read_n_types(u16, 2);
        try Test.expect_equal_src(res[1], 2, @src(), "sub_read_n_types count", .{});
        try Test.expect_equal_src(res[0].list.get_len(), 4, @src(), "sub_read_n_types len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "sub_read_n_types advances", .{});
    }
    {
        var rw = RWRW.init(&fixed_list, {}, {}, .{});
        const res = try rw.sub_read_write_n_types_from_read_pos(u16, 2);
        try Test.expect_equal_src(res[1], 2, @src(), "sub_read_write_n_types count", .{});
        try Test.expect_equal_src(res[0].list.get_len(), 4, @src(), "sub_read_write_n_types len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 4, @src(), "sub_read_write_n_types advances", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        const view = try rw.view_read_n_types(u16, 2);
        try Test.expect_equal_src(view.len, 2, @src(), "view_read_n_types len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_read_n_types preserves pos", .{});
        const adv_view = try rw.view_advance_read_n_types(u16, 2);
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
        try Test.expect_specific_err_union_src(rw.skip_read_n_types(u16, 4), Error.BYTE_READER_OUT_OF_DATA, @src(), "skip_read_n_types partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "skip_read_n_types error preserves pos", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        try Test.expect_specific_err_union_src(rw.sub_read_n_types(u16, 4), Error.BYTE_READER_OUT_OF_DATA, @src(), "sub_read_n_types partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "sub_read_n_types error preserves pos", .{});
    }
    {
        var rw = RWRW.init(&fixed_list, {}, {}, .{});
        try Test.expect_specific_err_union_src(rw.sub_read_write_n_types_from_read_pos(u16, 4), Error.BYTE_READER_OUT_OF_DATA, @src(), "sub_read_write_n_types partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "sub_read_write_n_types error preserves pos", .{});
    }
    {
        var rw = RW.init(&fixed_list, {}, {}, .{});
        try Test.expect_specific_err_union_src(rw.view_read_n_types(u16, 4), Error.BYTE_READER_OUT_OF_DATA, @src(), "view_read_n_types partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_read_n_types error preserves pos", .{});
        try Test.expect_specific_err_union_src(rw.view_advance_read_n_types(u16, 4), Error.BYTE_READER_OUT_OF_DATA, @src(), "view_advance_read_n_types partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_advance_read_n_types error preserves pos", .{});
    }

    const varint_data = [_]u8{ 0x82, 0xB8, 0x40, 0x82, 0x2C, 0x80 };
    var varint_buf: [16]u8 = undefined;
    var varint_list = L.from_slice_set_empty(varint_buf[0..]);
    for (varint_data) |b| varint_list.append_one_assume_cap(b);

    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        var vals: [4]u16 = undefined;
        const res = try rw.read_n_types_varint(u16, .VARINT, 2, &vals);
        try Test.expect_equal_src(res.elems, 2, @src(), "read_n_types_varint elems", .{});
        try Test.expect_equal_src(res.bytes, 5, @src(), "read_n_types_varint bytes", .{});
        try Test.expect_equal_src(vals[1], @as(u16, 300), @src(), "read_n_types_varint val 1", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "read_n_types_varint advances", .{});
    }
    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        var vals: [4]u16 = undefined;
        const res = try rw.peek_n_types_varint(u16, .VARINT, 2, &vals);
        try Test.expect_equal_src(res.elems, 2, @src(), "peek_n_types_varint elems", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "peek_n_types_varint preserves pos", .{});
    }
    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        const res = try rw.skip_read_n_types_varint(u16, 2);
        try Test.expect_equal_src(res.bytes, 5, @src(), "skip_read_n_types_varint bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "skip_read_n_types_varint advances", .{});
    }
    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        const res = try rw.sub_read_n_types_varint(u16, 2);
        try Test.expect_equal_src(res[1].elems, 2, @src(), "sub_read_n_types_varint elems", .{});
        try Test.expect_equal_src(res[0].list.get_len(), 5, @src(), "sub_read_n_types_varint len", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "sub_read_n_types_varint advances", .{});
    }
    {
        var rw = RWRW.init(&varint_list, {}, {}, .{});
        const res = try rw.sub_read_write_n_types_varint_from_read_pos(u16, 2);
        try Test.expect_equal_src(res[1].bytes, 5, @src(), "sub_read_write_n_types_varint bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "sub_read_write_n_types_varint advances", .{});
    }
    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        const view = try rw.view_read_n_types_varint(u16, 2);
        try Test.expect_slices_equal_t_src(u8, view, varint_data[0..5], @src(), "view_read_n_types_varint bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_read_n_types_varint preserves pos", .{});
        const adv_view = try rw.view_advance_read_n_types_varint(u16, 2);
        try Test.expect_slices_equal_t_src(u8, adv_view, varint_data[0..5], @src(), "view_advance_read_n_types_varint bytes", .{});
        try Test.expect_equal_src(rw.local_read_pos, 5, @src(), "view_advance_read_n_types_varint advances", .{});
    }
    {
        var rw = RW.init(&varint_list, {}, {}, .{});
        var vals: [4]u16 = undefined;
        try Test.expect_specific_err_union_src(rw.read_n_types_varint(u16, .VARINT, 3, &vals), Error.BYTE_READER_OUT_OF_DATA, @src(), "read_n_types_varint partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "read_n_types_varint error preserves pos", .{});
        try Test.expect_specific_err_union_src(rw.peek_n_types_varint(u16, .VARINT, 3, &vals), Error.BYTE_READER_OUT_OF_DATA, @src(), "peek_n_types_varint partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "peek_n_types_varint error preserves pos", .{});
        try Test.expect_specific_err_union_src(rw.skip_read_n_types_varint(u16, 3), Error.BYTE_READER_OUT_OF_DATA, @src(), "skip_read_n_types_varint partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "skip_read_n_types_varint error preserves pos", .{});
        try Test.expect_specific_err_union_src(rw.sub_read_n_types_varint(u16, 3), Error.BYTE_READER_OUT_OF_DATA, @src(), "sub_read_n_types_varint partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "sub_read_n_types_varint error preserves pos", .{});
        try Test.expect_specific_err_union_src(rw.view_read_n_types_varint(u16, 3), Error.BYTE_READER_OUT_OF_DATA, @src(), "view_read_n_types_varint partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_read_n_types_varint error preserves pos", .{});
        try Test.expect_specific_err_union_src(rw.view_advance_read_n_types_varint(u16, 3), Error.BYTE_READER_OUT_OF_DATA, @src(), "view_advance_read_n_types_varint partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "view_advance_read_n_types_varint error preserves pos", .{});
    }
    {
        var rw = RWRW.init(&varint_list, {}, {}, .{});
        try Test.expect_specific_err_union_src(rw.sub_read_write_n_types_varint_from_read_pos(u16, 3), Error.BYTE_READER_OUT_OF_DATA, @src(), "sub_read_write_n_types_varint partial error", .{});
        try Test.expect_equal_src(rw.local_read_pos, 0, @src(), "sub_read_write_n_types_varint error preserves pos", .{});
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
    try rw.read_n(2, &out);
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
    try rw.read_n(1, &out);
    try Test.expect_equal_src(out[0], 5, @src(), "remove-mode read after seek", .{});
    try Test.expect_equal_src(list.get_len(), 0, @src(), "remove-mode list consumed", .{});
}
