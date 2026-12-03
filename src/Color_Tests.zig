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

test "ColorAdvanced -> packed channel orders" {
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

test "ColorAdvanced -> packed channels and conversions" {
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
    try testing.expectEqual(@as(u8, 255), P.MAX.get(.R));
    try testing.expectEqual(@as(u8, 0), P.MIN.get(.R));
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
    try testing.expectEqual(@as(i8, -128), S.MIN.get(.R));
    try testing.expectEqual(@as(i8, 127), S.MAX.get(.R));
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

fn expectRGBA(color: anytype, r: f32, g: f32, b: f32, a: f32) !void {
    try testing.expectApproxEqAbs(r, color.get(.R), 1e-5);
    try testing.expectApproxEqAbs(g, color.get(.G), 1e-5);
    try testing.expectApproxEqAbs(b, color.get(.B), 1e-5);
    try testing.expectApproxEqAbs(a, color.get(.A), 1e-5);
}

test "Color -> utilities HSL and HSV" {
    const F = Color(f32, .RGBA);

    const red = F.from_hsl(.{ .h = 0, .s = 1, .l = 0.5 });
    try expectRGBA(red, 1, 0, 0, 1);
    try testing.expectApproxEqAbs(@as(f32, 0), red.to_hsl().h, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 1), red.to_hsl().s, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0.5), red.to_hsl().l, 1e-5);

    const green = F.from_hsl(.{ .h = 120, .s = 1, .l = 0.5 });
    try expectRGBA(green, 0, 1, 0, 1);
    const blue = F.from_hsl(.{ .h = 240, .s = 1, .l = 0.5 });
    try expectRGBA(blue, 0, 0, 1, 1);

    const hsl = F.HSL{ .h = 210, .s = 0.4, .l = 0.6 };
    const from_hsl = F.from_hsl(hsl);
    const back = from_hsl.to_hsl();
    try testing.expectApproxEqAbs(hsl.h, back.h, 1e-4);
    try testing.expectApproxEqAbs(hsl.s, back.s, 1e-5);
    try testing.expectApproxEqAbs(hsl.l, back.l, 1e-5);

    const rotated = from_hsl.with_alpha(0.25).rotate_hue(30);
    try testing.expectApproxEqAbs(@as(f32, 240), rotated.to_hsl().h, 1e-4);
    try testing.expectApproxEqAbs(@as(f32, 0.25), rotated.get_alpha(), 1e-5);

    const lighter = from_hsl.lighten(0.1);
    const darker = from_hsl.darken(0.1);
    const more_saturated = from_hsl.saturate(0.1);
    const less_saturated = from_hsl.desaturate(0.1);
    try testing.expectApproxEqAbs(@as(f32, 0.7), lighter.to_hsl().l, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0.5), darker.to_hsl().l, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0.5), more_saturated.to_hsl().s, 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0.3), less_saturated.to_hsl().s, 1e-5);

    const hue_twisted = from_hsl.with_hue(120).with_saturation(1).with_lightness(0.5);
    try expectRGBA(hue_twisted, 0, 1, 0, 1);

    const hsv = F.HSV{ .h = 60, .s = 1, .v = 1 };
    const from_hsv = F.from_hsv(hsv);
    try expectRGBA(from_hsv, 1, 1, 0, 1);
    const hsv_back = from_hsv.to_hsv();
    try testing.expectApproxEqAbs(hsv.h, hsv_back.h, 1e-5);
    try testing.expectApproxEqAbs(hsv.s, hsv_back.s, 1e-5);
    try testing.expectApproxEqAbs(hsv.v, hsv_back.v, 1e-5);
    const value_halved = from_hsv.with_value(0.5);
    try expectRGBA(value_halved, 0.5, 0.5, 0, 1);

    const hsl_alpha = F.from_hsla(hsl, 0.4);
    try testing.expectApproxEqAbs(@as(f32, 0.4), hsl_alpha.get_alpha(), 1e-5);
    const hsv_alpha = F.from_hsva(hsv, 0.6);
    try testing.expectApproxEqAbs(@as(f32, 0.6), hsv_alpha.get_alpha(), 1e-5);

    const RGB = Color(f32, .RGB);
    const rgb_only = RGB.from_hsl(.{ .h = 0, .s = 1, .l = 0.5 });
    try testing.expectApproxEqAbs(@as(f32, 1), rgb_only.get(.R), 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0), rgb_only.get(.G), 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 0), rgb_only.get(.B), 1e-5);
    try testing.expect(rgb_only.is_opaque());
    try testing.expect(!rgb_only.is_transparent());
}

test "Color -> utilities blending and alpha compositing" {
    const F = Color(f32, .RGBA);
    const a = F.new_from_normalized(.{ .R = 0.5, .G = 0.25, .B = 0.75, .A = 1 });
    const b = F.new_from_normalized(.{ .R = 0.5, .G = 0.5, .B = 0.25, .A = 1 });

    try expectRGBA(a.blend(b, .normal), 0.5, 0.5, 0.25, 1);
    try expectRGBA(a.blend(b, .multiply), 0.25, 0.125, 0.1875, 1);
    try expectRGBA(a.blend(b, .screen), 0.75, 0.625, 0.8125, 1);
    try expectRGBA(a.blend(b, .darken), 0.5, 0.25, 0.25, 1);
    try expectRGBA(a.blend(b, .lighten), 0.5, 0.5, 0.75, 1);
    try expectRGBA(a.blend(b, .add), 1, 0.75, 1, 1);
    try expectRGBA(a.blend(b, .subtract), 0, 0, 0.5, 1);
    try expectRGBA(a.blend(b, .difference), 0, 0.25, 0.5, 1);
    try expectRGBA(a.blend(b, .exclusion), 0.5, 0.5, 0.625, 1);

    const dst = F.new_from_normalized(.{ .R = 1, .G = 0, .B = 0, .A = 1 });
    const src = F.new_from_normalized(.{ .R = 0, .G = 0, .B = 1, .A = 0.5 });
    try expectRGBA(dst.blend_over(src, .normal), 0.5, 0, 0.5, 1);

    const half_dst = F.new_from_normalized(.{ .R = 1, .G = 0, .B = 0, .A = 0.5 });
    const over_half = half_dst.blend_over(src, .normal);
    try testing.expectApproxEqAbs(@as(f32, 0.75), over_half.get_alpha(), 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 1.0 / 3.0), over_half.get(.R), 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 2.0 / 3.0), over_half.get(.B), 1e-5);

    const premul_src = F.new_from_normalized(.{ .R = 0.8, .G = 0.4, .B = 0.2, .A = 0.5 });
    const premul = premul_src.premultiply_alpha();
    try expectRGBA(premul, 0.4, 0.2, 0.1, 0.5);
    try expectRGBA(premul.unpremultiply_alpha(), 0.8, 0.4, 0.2, 0.5);

    try testing.expect(!premul.is_opaque());
    try testing.expect(!premul.is_transparent());
    try testing.expect(premul.with_alpha(0).is_transparent());
    try testing.expect(premul.with_alpha(1).is_opaque());
    try testing.expectApproxEqAbs(@as(f32, 0.25), premul.with_alpha(0.25).get_alpha(), 1e-5);
}

test "Color -> utilities luminance, contrast, gamma, and manipulation" {
    const F = Color(f32, .RGBA);
    const black = F.new_from_normalized(.{ .R = 0, .G = 0, .B = 0, .A = 1 });
    const white = F.new_from_normalized(.{ .R = 1, .G = 1, .B = 1, .A = 1 });
    const red = F.new_from_normalized(.{ .R = 1, .G = 0, .B = 0, .A = 1 });

    try testing.expectApproxEqAbs(@as(f32, 0), black.luminance(), 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 1), white.luminance(), 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 0.2126), red.luminance(), 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 21), white.contrast_ratio(black), 1e-5);
    try expectRGBA(red.to_grayscale(), 0.2126, 0.2126, 0.2126, 1);

    const mid = F.new_from_normalized(.{ .R = 0.5, .G = 0.5, .B = 0.5, .A = 1 });
    const linear = mid.to_linear();
    try testing.expectApproxEqAbs(@as(f32, 0.21404114), linear.get(.R), 1e-6);
    try expectRGBA(linear.to_srgb(), 0.5, 0.5, 0.5, 1);
    try testing.expectApproxEqAbs(@as(f32, 0.7297401), mid.adjust_gamma(2.2).get(.R), 1e-5);

    const out_of_range = F.new_from_normalized(.{ .R = 1.2, .G = -0.2, .B = 0.5, .A = 0.5 });
    try expectRGBA(out_of_range.clamped(), 1, 0, 0.5, 0.5);

    const inv = F.new_from_normalized(.{ .R = 0.25, .G = 0.5, .B = 1, .A = 0.25 });
    try expectRGBA(inv.invert_rgb(), 0.75, 0.5, 0, 0.25);
    try expectRGBA(inv.invert(), 0.75, 0.5, 0, 0.75);
}

test "Color -> utilities interpolation" {
    const F = Color(f32, .RGBA);
    const tl = F.new_from_normalized(.{ .R = 1, .G = 0, .B = 0, .A = 1 });
    const tr = F.new_from_normalized(.{ .R = 0, .G = 1, .B = 0, .A = 1 });
    const bl = F.new_from_normalized(.{ .R = 0, .G = 0, .B = 1, .A = 1 });
    const br = F.new_from_normalized(.{ .R = 1, .G = 1, .B = 1, .A = 1 });

    try expectRGBA(F.bilinear_interp(tl, tr, bl, br, 0.5, 0.5), 0.5, 0.5, 0.5, 1);

    const bary = F.barycentric_interp(tl, tr, bl, 1.0 / 3.0, 1.0 / 3.0, 1.0 / 3.0);
    try testing.expectApproxEqAbs(@as(f32, 1.0 / 3.0), bary.get(.R), 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 1.0 / 3.0), bary.get(.G), 1e-5);
    try testing.expectApproxEqAbs(@as(f32, 1.0 / 3.0), bary.get(.B), 1e-5);

    const smooth = tl.smooth_lerp(tr, 0.25);
    try testing.expectApproxEqAbs(@as(f32, 0.15625), smooth.get(.G), 1e-5);
}

test "Color -> utilities scalar fallback" {
    const F = ColorAdvanced(Channel_RGBA, .whole_types(.{ .storage_type = f32 }), .ENUM_VAL_ORDER_IS_ADDRESS_ORDER, .{ .DISABLE_SIMD = true });
    const a = F.new_from_normalized(.{ .R = 0.5, .G = 0.25, .B = 0.75, .A = 0.5 });
    const b = F.new_from_normalized(.{ .R = 0.5, .G = 0.5, .B = 0.25, .A = 1 });

    try expectRGBA(a.blend(b, .multiply), 0.25, 0.125, 0.1875, 0.5);
    try expectRGBA(a.clamped(), 0.5, 0.25, 0.75, 0.5);
    try expectRGBA(a.invert_rgb(), 0.5, 0.75, 0.25, 0.5);
    try testing.expectApproxEqAbs(@as(f32, 0.33925), a.luminance(), 1e-6);
    const premul = a.premultiply_alpha();
    try expectRGBA(premul, 0.25, 0.125, 0.375, 0.5);
    try expectRGBA(premul.unpremultiply_alpha(), 0.5, 0.25, 0.75, 0.5);

    const interp = F.barycentric_interp(a, b, a, 0.5, 0.5, 0);
    try expectRGBA(interp, 0.5, 0.375, 0.5, 0.75);
}
