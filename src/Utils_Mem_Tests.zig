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
const Mem = Root.Utils.Mem;

const MAX_TOTAL = 512;
const CANARY_PAD = 8;
const CANARY_BYTE: u8 = 0xFF;

const Split = struct {
    a: usize,
    b: usize,
};

fn fill_pattern(buf: []u8, logical_start: usize, seed: usize) void {
    for (buf, 0..) |*byte, i| {
        const logical_i = logical_start + i;
        // Keep the generated values in 0..249 so they can never collide with CANARY_BYTE.
        byte.* = @intCast((logical_i *% 73 +% seed +% (logical_i >> 5)) % 250);
    }
}

fn verify_case(
    comptime NUM_SRCS: Mem.MemCopySpecialSrc,
    comptime NUM_DSTS: Mem.MemCopySpecialDst,
    comptime REV: Mem.MemCopySpecialRev,
    src_1_len: usize,
    src_2_len: usize,
    dst_1_len: usize,
    dst_2_len: usize,
) !void {
    const src_2_reg_len = if (comptime NUM_SRCS == ._2_SOURCES) src_2_len else 0;
    const dst_2_reg_len = if (comptime NUM_DSTS == ._2_DESTS) dst_2_len else 0;
    const total_src = src_1_len + src_2_reg_len;
    const total_dst = dst_1_len + dst_2_reg_len;
    try testing.expectEqual(total_src, total_dst);
    try testing.expect(total_src <= MAX_TOTAL);

    const STORAGE_LEN = MAX_TOTAL + 2 * CANARY_PAD;
    var src_1_storage: [STORAGE_LEN]u8 = undefined;
    var src_2_storage: [STORAGE_LEN]u8 = undefined;
    var dst_1_storage: [STORAGE_LEN]u8 = undefined;
    var dst_2_storage: [STORAGE_LEN]u8 = undefined;
    @memset(src_1_storage[0..], CANARY_BYTE);
    @memset(src_2_storage[0..], CANARY_BYTE);
    @memset(dst_1_storage[0..], CANARY_BYTE);
    @memset(dst_2_storage[0..], CANARY_BYTE);

    const src_1_slice = src_1_storage[CANARY_PAD .. CANARY_PAD + src_1_len];
    const src_2_slice = src_2_storage[CANARY_PAD .. CANARY_PAD + src_2_reg_len];
    const dst_1_slice = dst_1_storage[CANARY_PAD .. CANARY_PAD + dst_1_len];
    const dst_2_slice = dst_2_storage[CANARY_PAD .. CANARY_PAD + dst_2_reg_len];
    const seed = src_1_len *% 13 +% dst_1_len *% 7;
    fill_pattern(src_1_slice, 0, seed);
    fill_pattern(src_2_slice, src_1_len, seed);

    const src_2_ptr: if (NUM_SRCS == ._2_SOURCES) [*]const u8 else void = if (comptime NUM_SRCS == ._2_SOURCES) src_2_slice.ptr else undefined;
    const src_2_len_arg: if (NUM_SRCS == ._2_SOURCES) usize else void = if (comptime NUM_SRCS == ._2_SOURCES) src_2_len else undefined;
    const dst_2_ptr: if (NUM_DSTS == ._2_DESTS) [*]u8 else void = if (comptime NUM_DSTS == ._2_DESTS) dst_2_slice.ptr else undefined;
    const dst_2_len_arg: if (NUM_DSTS == ._2_DESTS) usize else void = if (comptime NUM_DSTS == ._2_DESTS) dst_2_len else undefined;

    Mem.memcopy_special(
        NUM_SRCS,
        src_1_slice.ptr,
        src_1_len,
        src_2_ptr,
        src_2_len_arg,
        NUM_DSTS,
        dst_1_slice.ptr,
        dst_1_len,
        dst_2_ptr,
        dst_2_len_arg,
        REV,
    );

    for (0..total_dst) |i| {
        const src_idx = switch (REV) {
            .SAME_ORDER => i,
            .REVERSE => total_src - 1 - i,
        };
        const expected = if (comptime NUM_SRCS == ._2_SOURCES)
            (if (src_idx < src_1_len) src_1_slice[src_idx] else src_2_slice[src_idx - src_1_len])
        else
            src_1_slice[src_idx];
        const actual = if (comptime NUM_DSTS == ._2_DESTS)
            (if (i < dst_1_len) dst_1_slice[i] else dst_2_slice[i - dst_1_len])
        else
            dst_1_slice[i];
        try testing.expectEqual(expected, actual);
    }

    // Nothing outside of the supplied regions should have been touched.
    for (dst_1_storage[0..CANARY_PAD]) |byte| try testing.expectEqual(CANARY_BYTE, byte);
    for (dst_1_storage[CANARY_PAD + dst_1_len ..]) |byte| try testing.expectEqual(CANARY_BYTE, byte);
    for (dst_2_storage[0..CANARY_PAD]) |byte| try testing.expectEqual(CANARY_BYTE, byte);
    for (dst_2_storage[CANARY_PAD + dst_2_reg_len ..]) |byte| try testing.expectEqual(CANARY_BYTE, byte);
    for (src_1_storage[0..CANARY_PAD]) |byte| try testing.expectEqual(CANARY_BYTE, byte);
    for (src_1_storage[CANARY_PAD + src_1_len ..]) |byte| try testing.expectEqual(CANARY_BYTE, byte);
    for (src_2_storage[0..CANARY_PAD]) |byte| try testing.expectEqual(CANARY_BYTE, byte);
    for (src_2_storage[CANARY_PAD + src_2_reg_len ..]) |byte| try testing.expectEqual(CANARY_BYTE, byte);
}

test "Utils_Mem -> memcopy_special 1 source 1 dest" {
    const lengths = [_]usize{
        0,  1,  2,  3,  4,  5,  7,  8,  9,  15, 16,  17,  23,  24,
        25, 31, 32, 33, 47, 48, 49, 63, 64, 65, 127, 128, 129, 257,
    };
    for (lengths) |len| {
        inline for ([_]Mem.MemCopySpecialRev{ .SAME_ORDER, .REVERSE }) |rev| {
            try verify_case(._1_SOURCE, ._1_DEST, rev, len, 0, len, 0);
        }
    }
}

test "Utils_Mem -> memcopy_special 2 sources 1 dest" {
    const splits = [_]Split{
        .{ .a = 0, .b = 0 },    .{ .a = 0, .b = 1 },     .{ .a = 1, .b = 0 },
        .{ .a = 1, .b = 1 },    .{ .a = 1, .b = 2 },     .{ .a = 2, .b = 1 },
        .{ .a = 3, .b = 5 },    .{ .a = 5, .b = 3 },     .{ .a = 7, .b = 8 },
        .{ .a = 8, .b = 7 },    .{ .a = 15, .b = 17 },   .{ .a = 17, .b = 15 },
        .{ .a = 16, .b = 16 },  .{ .a = 16, .b = 17 },   .{ .a = 17, .b = 16 },
        .{ .a = 0, .b = 255 },  .{ .a = 255, .b = 0 },   .{ .a = 31, .b = 100 },
        .{ .a = 100, .b = 31 }, .{ .a = 127, .b = 129 }, .{ .a = 129, .b = 127 },
    };
    for (splits) |split| {
        const total = split.a + split.b;
        inline for ([_]Mem.MemCopySpecialRev{ .SAME_ORDER, .REVERSE }) |rev| {
            try verify_case(._2_SOURCES, ._1_DEST, rev, split.a, split.b, total, 0);
        }
    }
}

test "Utils_Mem -> memcopy_special 1 source 2 dests" {
    const splits = [_]Split{
        .{ .a = 0, .b = 0 },    .{ .a = 0, .b = 1 },     .{ .a = 1, .b = 0 },
        .{ .a = 1, .b = 1 },    .{ .a = 1, .b = 2 },     .{ .a = 2, .b = 1 },
        .{ .a = 3, .b = 5 },    .{ .a = 5, .b = 3 },     .{ .a = 7, .b = 8 },
        .{ .a = 8, .b = 7 },    .{ .a = 15, .b = 17 },   .{ .a = 17, .b = 15 },
        .{ .a = 16, .b = 16 },  .{ .a = 16, .b = 17 },   .{ .a = 17, .b = 16 },
        .{ .a = 0, .b = 255 },  .{ .a = 255, .b = 0 },   .{ .a = 31, .b = 100 },
        .{ .a = 100, .b = 31 }, .{ .a = 127, .b = 129 }, .{ .a = 129, .b = 127 },
    };
    for (splits) |split| {
        const total = split.a + split.b;
        inline for ([_]Mem.MemCopySpecialRev{ .SAME_ORDER, .REVERSE }) |rev| {
            try verify_case(._1_SOURCE, ._2_DESTS, rev, total, 0, split.a, split.b);
        }
    }
}

test "Utils_Mem -> memcopy_special 2 sources 2 dests small exhaustive splits" {
    var total: usize = 0;
    while (total <= 17) : (total += 1) {
        var src_split: usize = 0;
        while (src_split <= total) : (src_split += 1) {
            var dst_split: usize = 0;
            while (dst_split <= total) : (dst_split += 1) {
                inline for ([_]Mem.MemCopySpecialRev{ .SAME_ORDER, .REVERSE }) |rev| {
                    try verify_case(
                        ._2_SOURCES,
                        ._2_DESTS,
                        rev,
                        src_split,
                        total - src_split,
                        dst_split,
                        total - dst_split,
                    );
                }
            }
        }
    }
}

test "Utils_Mem -> memcopy_special 2 sources 2 dests boundary and SIMD-sized regions" {
    const totals = [_]usize{ 31, 32, 33, 63, 64, 65, 127, 128, 129, 257 };
    for (totals) |total| {
        const splits = [_]usize{
            0,         1,         2,         7,         8,
            15,        16,        17,        total / 2, total - 16,
            total - 8, total - 2, total - 1, total,
        };
        for (splits) |src_split| {
            inline for ([_]Mem.MemCopySpecialRev{ .SAME_ORDER, .REVERSE }) |rev| {
                // Exercise both the aligned fast paths and the segmented general paths.
                try verify_case(._2_SOURCES, ._2_DESTS, rev, src_split, total - src_split, total - src_split, src_split);
                try verify_case(._2_SOURCES, ._2_DESTS, rev, src_split, total - src_split, src_split, total - src_split);
            }
            for (splits) |dst_split| {
                inline for ([_]Mem.MemCopySpecialRev{ .SAME_ORDER, .REVERSE }) |rev| {
                    try verify_case(._2_SOURCES, ._2_DESTS, rev, src_split, total - src_split, dst_split, total - dst_split);
                }
            }
        }
    }
}

