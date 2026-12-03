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
const CM = Root.Color;
const Color = CM.Color;
const ColorAdvanced = CM.ColorAdvanced;
const ChannelPacking = CM.ChannelPacking;
const ChannelOrder = CM.ChannelOrder;
const Channel_RGB = CM.Channel_RGB;
const Channel_BGR = CM.Channel_BGR;
const Channel_RGBA = CM.Channel_RGBA;
const Channel_ARGB = CM.Channel_ARGB;
const Channel_ABGR = CM.Channel_ABGR;
const Channel_BGRA = CM.Channel_BGRA;

fn PackedU32(comptime CHANNELS: type, comptime ORDER: ChannelOrder, comptime BITS: anytype) type {
    var bits: ChannelPacking(CHANNELS).ChannelBits = undefined;
    inline for (@typeInfo(CHANNELS).@"enum".field_names) |name| {
        @field(bits, name) = @field(BITS, name);
    }
    return ColorAdvanced(CHANNELS, .packed_bits(.{
        .storage_info = .{ .total_storage_type = u32 },
        .channel_bit_sizes = bits,
    }), ORDER, .{});
}

test "ColorAdvanced packed channel orders" {
    {
        const T = PackedU32(Channel_BGR, .ENUM_VAL_ORDER_IS_HOST_ENDIAN_LSB_TO_MSB_ORDER, .{ .R = 8, .G = 8, .B = 8 });
        var c = T{};
        c.set(.R, 0x12);
        c.set(.G, 0x34);
        c.set(.B, 0x56);
        try testing.expectEqual(@as(u32, 0x00123456), c.raw);
    }
    {
        const T = PackedU32(Channel_RGB, .ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER, .{ .R = 8, .G = 8, .B = 8 });
        var c = T{};
        c.set(.R, 0x12);
        c.set(.G, 0x34);
        c.set(.B, 0x56);
        try testing.expectEqual(@as(u32, 0x12345600), c.raw);
    }
    {
        const T = PackedU32(Channel_ARGB, .ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER, .{ .A = 8, .R = 8, .G = 8, .B = 8 });
        var c = T{};
        c.set(.A, 0xAA);
        c.set(.R, 0x12);
        c.set(.G, 0x34);
        c.set(.B, 0x56);
        try testing.expectEqual(@as(u32, 0xAA123456), c.raw);
    }
    {
        const T = PackedU32(Channel_RGBA, .ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER, .{ .R = 8, .G = 8, .B = 8, .A = 8 });
        var c = T{};
        c.set(.A, 0xAA);
        c.set(.R, 0x12);
        c.set(.G, 0x34);
        c.set(.B, 0x56);
        try testing.expectEqual(@as(u32, 0x123456AA), c.raw);
    }
    {
        const T = PackedU32(Channel_RGB, .ENUM_VAL_ORDER_IS_HOST_ENDIAN_LSB_TO_MSB_ORDER, .{ .R = 8, .G = 8, .B = 8 });
        var c = T{};
        c.set(.R, 0x12);
        c.set(.G, 0x34);
        c.set(.B, 0x56);
        try testing.expectEqual(@as(u32, 0x00563412), c.raw);
    }
    {
        const T = PackedU32(Channel_BGR, .ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER, .{ .R = 8, .G = 8, .B = 8 });
        var c = T{};
        c.set(.R, 0x12);
        c.set(.G, 0x34);
        c.set(.B, 0x56);
        try testing.expectEqual(@as(u32, 0x56341200), c.raw);
    }
    {
        const T = PackedU32(Channel_ABGR, .ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER, .{ .A = 8, .R = 8, .G = 8, .B = 8 });
        var c = T{};
        c.set(.A, 0xAA);
        c.set(.R, 0x12);
        c.set(.G, 0x34);
        c.set(.B, 0x56);
        try testing.expectEqual(@as(u32, 0xAA563412), c.raw);
    }
    {
        const T = PackedU32(Channel_BGRA, .ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER, .{ .B = 8, .G = 8, .R = 8, .A = 8 });
        var c = T{};
        c.set(.A, 0xAA);
        c.set(.R, 0x12);
        c.set(.G, 0x34);
        c.set(.B, 0x56);
        try testing.expectEqual(@as(u32, 0x563412AA), c.raw);
    }
}

test "ColorAdvanced packed channels and conversions" {
    const PackLayout = ChannelPacking(Channel_RGBA).PackingLayout{
        .storage_info = .{ .total_storage_type = u32 },
        .channel_bit_sizes = .{ .R = 8, .G = 8, .B = 8, .A = 8 },
    };
    const P = ColorAdvanced(Channel_RGBA, .packed_bits(PackLayout), .ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER, .{});
    var c = P{};
    c.set(.R, 0x12);
    c.set(.G, 0x34);
    c.set(.B, 0x56);
    c.set(.A, 0x78);
    try testing.expectEqual(@as(u32, 0x12345678), c.raw);
    try testing.expectEqual(@as(u8, 0x12), c.get(.R));
    try testing.expectEqual(@as(u8, 0x34), c.get(.G));
    try testing.expectEqual(@as(u8, 0x56), c.get(.B));
    try testing.expectEqual(@as(u8, 0x78), c.get(.A));
    try testing.expectEqual(@as(u8, 255), P.MAX_VALS.get(.R));
    try testing.expectEqual(@as(u8, 0), P.MIN_VALS.get(.R));
    const half = P.new_same_val_all_channels(0x80);
    try testing.expectEqual(@as(u32, 0x80808080), half.raw);
    const sum = c.add(half);
    try testing.expectEqual(@as(u8, 0x92), sum.get(.R));
    const from_fields = P.new(.{ .R = 1, .G = 2, .B = 3, .A = 4 });
    try testing.expectEqual(@as(u32, 0x01020304), from_fields.raw);
    const fields = from_fields.get_field_struct();
    try testing.expectEqual(@as(u8, 1), fields.R);
    try testing.expectEqual(@as(u8, 2), fields.G);
    try testing.expectEqual(@as(u8, 3), fields.B);
    try testing.expectEqual(@as(u8, 4), fields.A);
    const from_never_packed = P.new_from_never_packed(.{ .R = 5, .G = 6, .B = 7, .A = 8 });
    try testing.expectEqual(@as(u32, 0x05060708), from_never_packed.raw);
    const never_packed_fields = from_never_packed.get_field_struct_never_packed();
    try testing.expectEqual(@as(u8, 5), never_packed_fields.R);
    try testing.expectEqual(@as(u8, 8), never_packed_fields.A);
    const from_norm = P.new_from_normalized(.{ .R = 0, .G = 0, .B = 1, .A = 1 });
    try testing.expectEqual(@as(u32, 0x0000FFFF), from_norm.raw);
    const norm_fields = from_norm.get_field_struct_normalized();
    try testing.expectEqual(@as(f32, 0), norm_fields.R);
    try testing.expectEqual(@as(f32, 0), norm_fields.G);
    try testing.expectEqual(@as(f32, 1), norm_fields.B);
    try testing.expectEqual(@as(f32, 1), norm_fields.A);
    const whole = c.convert_type(.whole_types(.{ .storage_type = u8 }));
    try testing.expectEqual(@as(u8, 0x12), whole.get(.R));
    const back = whole.convert_type(.packed_bits(PackLayout));
    try testing.expectEqual(c.raw, back.raw);

    const SignedLayout = ChannelPacking(Channel_RGBA).PackingLayout{
        .storage_info = .{ .total_storage_type = u32, .channel_signedness = .signed },
        .channel_bit_sizes = .{ .R = 8, .G = 8, .B = 8, .A = 8 },
    };
    const S = ColorAdvanced(Channel_RGBA, .packed_bits(SignedLayout), .ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER, .{});
    try testing.expectEqual(@as(i8, -128), S.MIN_VALS.get(.R));
    try testing.expectEqual(@as(i8, 127), S.MAX_VALS.get(.R));
    var s = S{};
    s.set(.R, -1);
    s.set(.G, 127);
    s.set(.B, -128);
    s.set(.A, 0);
    try testing.expectEqual(@as(i8, -1), s.get(.R));
    try testing.expectEqual(@as(i8, 127), s.get(.G));
    try testing.expectEqual(@as(i8, -128), s.get(.B));
    try testing.expectEqual(@as(i8, 0), s.get(.A));
    try testing.expectEqual(@as(i32, -1), s.get_rt(.R));
    try testing.expectEqual(@as(i32, 127), s.get_rt(.G));
    try testing.expectEqual(@as(i32, -128), s.get_rt(.B));
    try testing.expectEqual(@as(i32, 0), s.get_rt(.A));

    const NarrowLayout = ChannelPacking(Channel_RGB).PackingLayout{
        .storage_info = .{ .total_storage_type = u16 },
        .channel_bit_sizes = .{ .R = 5, .G = 6, .B = 5 },
    };
    const N = ColorAdvanced(Channel_RGB, .packed_bits(NarrowLayout), .ENUM_VAL_ORDER_IS_HOST_ENDIAN_LSB_TO_MSB_ORDER, .{});
    var n = N{};
    var runtime_chan: Channel_RGB = .R;
    n.set_rt(runtime_chan, 0x1F);
    try testing.expectEqual(@as(u5, 0x1F), n.get(.R));
    try testing.expectEqual(@as(u6, 0), n.get(.G));
    try testing.expectEqual(@as(u5, 0), n.get(.B));
    runtime_chan = .G;
    n.set_rt(runtime_chan, 0x3F);
    try testing.expectEqual(@as(u5, 0x1F), n.get(.R));
    try testing.expectEqual(@as(u6, 0x3F), n.get(.G));
    try testing.expectEqual(@as(u5, 0), n.get(.B));
    runtime_chan = .B;
    n.set_rt(runtime_chan, 0x1F);
    try testing.expectEqual(@as(u16, 0xFFFF), n.raw);

    const runtime_signed_chan: Channel_RGBA = .R;
    s.set_rt(runtime_signed_chan, -1);
    try testing.expectEqual(@as(i32, -1), s.get_rt(runtime_signed_chan));

    const Arr = Color(u8, .ARGB);
    var a = Arr{};
    a.set(.A, 1);
    a.set(.R, 2);
    a.set(.G, 3);
    a.set(.B, 4);
    try testing.expectEqualSlices(u8, &.{ 1, 2, 3, 4 }, &a.raw);
    try testing.expectEqual(@as(u8, 2), a.get(.R));
    try testing.expectEqual(@as(u8, 1), a.get(.A));
    try testing.expectEqualSlices(u8, &.{ 4, 3, 2, 1 }, &a.to_bgra_u8_raw());
    const a_as_rgba = a.convert_complete(Channel_RGBA, .whole_types(.{ .storage_type = u8 }), .ENUM_VAL_ORDER_IS_ADDRESS_ORDER);
    try testing.expectEqual(@as(u8, 2), a_as_rgba.get(.R));
    try testing.expectEqual(@as(u8, 3), a_as_rgba.get(.G));
    try testing.expectEqual(@as(u8, 4), a_as_rgba.get(.B));
    try testing.expectEqual(@as(u8, 1), a_as_rgba.get(.A));
    const a_as_packed = a.convert_complete(Channel_RGBA, .packed_bits(PackLayout), .ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER);
    try testing.expectEqual(@as(u32, 0x02030401), a_as_packed.raw);

    const F = Color(f32, .RGBA);
    var f = F.new_same_val_all_channels(0.0);
    f.set(.R, 2.0);
    f.set(.G, -4.0);
    try testing.expectEqual(@as(f32, 2.0), f.get(.R));
    try testing.expectEqual(@as(f32, -4.0), f.get(.G));
    const f2 = f.multiply_scalar(2.0);
    try testing.expectEqual(@as(f32, 4.0), f2.get(.R));
    try testing.expectEqual(@as(f32, -8.0), f2.get(.G));
    const lerped = f.lerp(f2, 0.5);
    try testing.expectEqual(@as(f32, 3.0), lerped.get(.R));
    try testing.expectEqual(@as(f32, -6.0), lerped.get(.G));
    const cmp = f.greater_than_scalar(0.0);
    try testing.expect(cmp[@backingInt(Channel_RGBA.R)]);
    try testing.expect(!cmp[@backingInt(Channel_RGBA.G)]);

    const NoSimd = ColorAdvanced(Channel_RGBA, .whole_types(.{ .storage_type = f32 }), .ENUM_VAL_ORDER_IS_ADDRESS_ORDER, .{ .DISABLE_SIMD = true });
    const nsf = NoSimd.new_same_val_all_channels(1.0);
    const nsf_sum = nsf.add(nsf);
    try testing.expectEqual(@as(f32, 2.0), nsf_sum.get(.R));
    const nsf_lerp = nsf.lerp(nsf_sum, 0.5);
    try testing.expectEqual(@as(f32, 1.5), nsf_lerp.get(.R));
}
