//! Sanity-check tests for the `ezi_code` dependency wrapper in `Text_EziCode.zig`.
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
const EziCode = @import("./Text_EziCode.zig");

const expect = std.testing.expect;
const expectEqual = std.testing.expectEqual;
const expectEqualSlices = std.testing.expectEqualSlices;
const expectEqualStrings = std.testing.expectEqualStrings;

const ezi = EziCode.ezi;

test "EziCode -> dependency is available" {
    try expect(@hasDecl(ezi, "utf8"));
    try expect(@hasDecl(ezi, "unicode"));
    try expect(@hasDecl(ezi, "slices"));
}

test "EziCode -> utf8 encode and decode round trip" {
    var buf: [4]u8 = undefined;
    const written = try ezi.utf8.encodeCodePoint(0x00E9, &buf);
    try expectEqual(@as(u3, 2), written);
    try expectEqualSlices(u8, &.{ 0xC3, 0xA9 }, buf[0..written]);

    const decoded = try ezi.utf8.validateAndDecodeCodePointBytes(&buf, 0);
    try expectEqual(@as(u21, 0x00E9), decoded.code_point);
    try expectEqual(@as(u3, 2), decoded.len);

    try std.testing.expectError(error.InvalidContinuationByte, ezi.utf8.validateAndDecodeCodePointBytes(&.{ 0xC3, 0x28 }, 0));
}

test "EziCode -> unicode properties and casing" {
    const properties = ezi.unicode.properties;
    const casing = ezi.unicode.casing;

    try expect(properties.isAlphabetic('A'));
    try expect(!properties.isAlphabetic('1'));
    try expect(properties.isDecimalDigit('7'));
    try expect(!properties.isDecimalDigit('x'));

    try expectEqual(@as(u21, 'A'), casing.toUpperCase('a'));
    try expectEqual(@as(u21, 'z'), casing.toLowerCase('Z'));

    const upper = try casing.upperSimpleUtf8Alloc(std.testing.allocator, "Hello, world!");
    defer std.testing.allocator.free(upper);
    try expectEqualStrings("HELLO, WORLD!", upper);
}

test "EziCode -> unicode normalization NFD/NFC" {
    const allocator = std.testing.allocator;
    const normalization = ezi.unicode.normalization;

    const e_acute = [_]u21{0x00E9};
    const nfd = try normalization.nfd(allocator, &e_acute);
    defer allocator.free(nfd);
    try expectEqualSlices(u21, &.{ 0x0065, 0x0301 }, nfd);

    const nfc = try normalization.nfc(allocator, nfd);
    defer allocator.free(nfc);
    try expectEqualSlices(u21, &.{0x00E9}, nfc);
}

test "EziCode -> grapheme segmentation" {
    const segmentation = ezi.unicode.segmentation;

    try expectEqual(@as(usize, 5), segmentation.countGraphemes("hello"));
    // "e" + combining acute accent forms one grapheme cluster.
    try expectEqual(@as(usize, 2), segmentation.countGraphemes("e\xCC\x81a"));

    var iter = segmentation.iterator("e\xCC\x81a");
    var count: usize = 0;
    while (iter.next()) |cluster| {
        count += 1;
        if (count == 1) {
            try expectEqualStrings("e\xCC\x81", cluster);
        } else if (count == 2) {
            try expectEqualStrings("a", cluster);
        }
    }
    try expectEqual(@as(usize, 2), count);
}
