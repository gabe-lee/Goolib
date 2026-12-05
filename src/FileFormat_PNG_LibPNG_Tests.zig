//! Tests for the libpng wrapper in `LibPNG.zig`.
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
const LibPNG = @import("./FileFormat_PNG_LibPNG.zig");

const expect = std.testing.expect;
const expectEqual = std.testing.expectEqual;
const expectEqualSlices = std.testing.expectEqualSlices;
const expectApproxEqAbs = std.testing.expectApproxEqAbs;

test "LibPNG -> version is available" {
    try expect(LibPNG.version_number() != 0);
    try expect(LibPNG.version_string().len >= 3);
    try expect(std.mem.startsWith(u8, LibPNG.version_string(), "1.6."));
    try expectEqual(@as(u32, 1_06_59), LibPNG.LIBPNG_VERSION_NUMBER);
}

test "LibPNG -> signature helpers" {
    const signature = [8]u8{ 0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n' };
    try expect(LibPNG.check_signature(&signature));
    try expect(!LibPNG.check_signature("not a png"));
    try expectEqual(@as(u32, 0x01020304), LibPNG.get_uint_32(&.{ 1, 2, 3, 4 }));
    try expectEqual(@as(u16, 0x0102), LibPNG.get_uint_16(&.{ 1, 2 }));
    var out: [4]u8 = undefined;
    LibPNG.save_uint_32(&out, 0xA1B2C3D4);
    try expectEqualSlices(u8, &.{ 0xA1, 0xB2, 0xC3, 0xD4 }, &out);
}

test "LibPNG -> simplified RGBA encode/decode round trip" {
    const width = 4;
    const height = 3;
    const stride: c_int = width * 4;

    var pixels: [width * height * 4]u8 = undefined;
    for (0..height) |y| {
        for (0..width) |x| {
            const index = (y * width + x) * 4;
            pixels[index + 0] = @intCast((x * 60 + y * 10) & 0xFF);
            pixels[index + 1] = @intCast((y * 70 + x * 5) & 0xFF);
            pixels[index + 2] = @intCast((x * y * 30) & 0xFF);
            pixels[index + 3] = @intCast(255 - x * 10 - y * 5);
        }
    }

    var encoded: [4096]u8 = undefined;
    var writer = LibPNG.Image.init(.RGBA);
    writer.width = width;
    writer.height = height;
    defer writer.deinit();
    const encoded_len = writer.write_to_memory(&encoded, true, &pixels, stride, null) orelse {
        return error.TestUnexpectedResult;
    };
    try expect(encoded_len > 8);
    try expect(LibPNG.check_signature(encoded[0..encoded_len]));

    var reader = LibPNG.Image.init(.RGBA);
    defer reader.deinit();
    try expect(reader.begin_read_from_memory(encoded[0..encoded_len]));
    try expectEqual(@as(u32, width), reader.width);
    try expectEqual(@as(u32, height), reader.height);

    var decoded: [width * height * 4]u8 = undefined;
    try expect(reader.finish_read(null, &decoded, stride, null));
    try expectEqualSlices(u8, &pixels, &decoded);
}

test "LibPNG -> low level context and info lifecycle" {
    var context: ?*LibPNG.Context = LibPNG.Context.create_read(null, null, null);
    try expect(context != null);

    var info: ?*LibPNG.Info = context.?.create_info();
    try expect(info != null);

    var end_info: ?*LibPNG.Info = context.?.create_info();
    try expect(end_info != null);

    LibPNG.Context.destroy_read(&context, &info, &end_info);
    try expect(context == null);
    try expect(info == null);
    try expect(end_info == null);
}

test "LibPNG -> ancillary metadata set/get round trips" {
    var context: ?*LibPNG.Context = LibPNG.Context.create_read(null, null, null);
    try expect(context != null);
    var info: ?*LibPNG.Info = context.?.create_info();
    try expect(info != null);
    var end_info: ?*LibPNG.Info = null;
    defer LibPNG.Context.destroy_read(&context, &info, &end_info);

    info.?.set_gAMA(context.?, 0.45455);
    try expect(info.?.get_gAMA(context.?) != null);

    info.?.set_pHYs(context.?, 3780, 3780, .METER);
    const physical = info.?.get_pHYs(context.?) orelse return error.TestUnexpectedResult;
    try expectEqual(@as(u32, 3780), physical.x);
    try expectEqual(LibPNG.ResolutionUnit.METER, physical.unit);

    info.?.set_oFFs(context.?, -12, 34, .PIXEL);
    const offset = info.?.get_oFFs(context.?) orelse return error.TestUnexpectedResult;
    try expectEqual(@as(i32, -12), offset.x);
    try expectEqual(@as(i32, 34), offset.y);
}

test "LibPNG -> enum helpers report channel layout" {
    try expectEqual(@as(u8, 4), LibPNG.ColorType.RGBA.channel_count());
    try expectEqual(@as(u8, 2), LibPNG.ColorType.GRAY_ALPHA.channel_count());
    try expectEqual(@as(u8, 1), LibPNG.ColorType.GRAY.channel_count());
    try expect(LibPNG.ColorType.RGBA.has_alpha());
    try expect(!LibPNG.ColorType.RGB.has_alpha());
    try expectEqual(LibPNG.ColorType.from_int(6), .RGBA);
    try expectEqual(@as(c_int, 3), LibPNG.ColorType.PALETTE.to_int());
}
