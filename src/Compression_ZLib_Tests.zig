//! Tests for the zlib wrapper in `ZLib.zig`.
//!
//! ### License: Zlib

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
const ZLib = @import("./Compression_ZLib.zig");

const expect = std.testing.expect;
const expectEqual = std.testing.expectEqual;
const expectEqualStrings = std.testing.expectEqualStrings;

test "ZLib -> version is available" {
    const version = ZLib.version();
    try expect(version.len >= 3);
    try expect(version[0] == '1');
    try expectEqualStrings("1.3.2", version);
    try expect(ZLib.compile_flags() != 0);
}

test "ZLib -> adler32 and crc32 match known values" {
    try expectEqual(@as(u32, 1), ZLib.adler32(1, ""));
    try expectEqual(@as(u32, 0x11E60398), ZLib.adler32(1, "Wikipedia"));
    try expectEqual(@as(u32, 0xCBF43926), ZLib.crc32(0, "123456789"));
    try expectEqual(@as(u32, 0xCBF43926), ZLib.crc32_combine(ZLib.crc32(0, "1234"), ZLib.crc32(0, "56789"), 5));
}

test "ZLib -> one-shot compression round trip" {
    const source =
        "The quick brown fox jumps over the lazy dog. " ++
        "The quick brown fox jumps over the lazy dog. " ++
        "The quick brown fox jumps over the lazy dog. " ++
        "The quick brown fox jumps over the lazy dog. " ++
        "The quick brown fox jumps over the lazy dog. " ++
        "The quick brown fox jumps over the lazy dog. " ++
        "The quick brown fox jumps over the lazy dog. " ++
        "The quick brown fox jumps over the lazy dog. ";
    var compressed_buffer: [1024]u8 = undefined;
    const compressed = try ZLib.compress2(&compressed_buffer, source, .BEST_COMPRESSION);
    try expect(compressed.len < source.len);

    var decompressed_buffer: [4096]u8 = undefined;
    const decompressed = try ZLib.uncompress(&decompressed_buffer, compressed);
    try expectEqualStrings(source, decompressed);

    const result = try ZLib.uncompress2(&decompressed_buffer, compressed);
    try expectEqualStrings(source, result.data);
    try expectEqual(compressed.len, result.consumed);
}

test "ZLib -> streaming deflate/inflate" {
    const source =
        "streaming zlib data streaming zlib data streaming zlib data " ++
        "streaming zlib data streaming zlib data streaming zlib data " ++
        "streaming zlib data streaming zlib data streaming zlib data " ++
        "streaming zlib data streaming zlib data streaming zlib data ";

    var compressed_buffer: [2048]u8 = undefined;
    var deflate_stream = ZLib.Stream.init();
    try expectEqual(ZLib.Status.OK, deflate_stream.deflate_init(.BEST_SPEED));
    defer _ = deflate_stream.deflate_end();

    deflate_stream.set_input(source);
    deflate_stream.set_output(&compressed_buffer);
    try expectEqual(ZLib.Status.STREAM_END, deflate_stream.deflate(.FINISH));
    const compressed_len: usize = @intCast(deflate_stream.output_bytes_used());
    try expect(compressed_len > 0);

    var decompressed_buffer: [4096]u8 = undefined;
    var inflate_stream = ZLib.Stream.init();
    try expectEqual(ZLib.Status.OK, inflate_stream.inflate_init());
    defer _ = inflate_stream.inflate_end();

    inflate_stream.set_input(compressed_buffer[0..compressed_len]);
    inflate_stream.set_output(&decompressed_buffer);
    try expectEqual(ZLib.Status.STREAM_END, inflate_stream.inflate(.FINISH));
    try expectEqualStrings(source, decompressed_buffer[0..@intCast(inflate_stream.output_bytes_used())]);
}

test "ZLib -> gzip file write and read" {
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();

    var path_buffer: [std.fs.max_path_bytes]u8 = undefined;
    const path = try std.mem.printSentinel(&path_buffer, ".zig-cache/tmp/{s}/zlib_binding_test.gz", .{tmp.sub_path}, 0);

    {
        const file = ZLib.GzFile.open(path, "wb") orelse return error.TestUnexpectedResult;
        try expect(file.write("hello zlib") > 0);
        try expectEqual(ZLib.Status.OK, file.close());
    }

    {
        const file = ZLib.GzFile.open(path, "rb") orelse return error.TestUnexpectedResult;
        defer _ = file.close();
        var buffer: [64]u8 = undefined;
        const count = file.read(&buffer);
        try expect(count > 0);
        try expectEqualStrings("hello zlib", buffer[0..@intCast(count)]);
        try expect(file.is_eof());
    }
}

test "ZLib -> size_t variants and checksum helpers" {
    const source =
        "size_t zlib helpers size_t zlib helpers size_t zlib helpers " ++
        "size_t zlib helpers size_t zlib helpers size_t zlib helpers ";

    try expectEqual(ZLib.adler32(1, source), ZLib.adler32_z(1, source));
    try expectEqual(ZLib.crc32(0, source), ZLib.crc32_z(0, source));
    try expectEqual(@as(usize, 256), ZLib.crc_table().len);

    var compressed: [512]u8 = undefined;
    const encoded = try ZLib.compress_z(&compressed, source);
    var decompressed: [512]u8 = undefined;
    const decoded = try ZLib.uncompress_z(&decompressed, encoded);
    try expectEqualStrings(source, decoded);

    const first = ZLib.crc32(0, "1234");
    const second = ZLib.crc32(0, "56789");
    const op = ZLib.crc32_combine_gen(5);
    try expectEqual(ZLib.crc32_combine(first, second, 5), ZLib.crc32_combine_op(first, second, op));
}

test "ZLib -> bound helper is pessimistic enough" {
    const source =
        "01234567890123456789012345678901234567890123456789" ++
        "01234567890123456789012345678901234567890123456789" ++
        "01234567890123456789012345678901234567890123456789" ++
        "01234567890123456789012345678901234567890123456789";
    var compressed_buffer: [2048]u8 = undefined;
    const bound = ZLib.compress_bound(source.len);
    try expect(bound >= source.len);
    const compressed = try ZLib.compress(compressed_buffer[0..@min(bound, compressed_buffer.len)], source);
    try expect(compressed.len <= bound);
}
