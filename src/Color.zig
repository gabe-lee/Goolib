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
const build = @import("builtin");

const Root = @import("./_root.zig");
const Types = Root.Types;
const Assert = Root.Assert;
const Math = Root.Math;
const math = std.math;
const NATIVE_ENDIAN = std.lang.Endian.native;

const assert_with_reason = Assert.assert_with_reason;
const ct_assert_with_reason = Assert.ct_assert_with_reason;
const num_cast = Root.Cast.num_cast;

comptime {
    if (build.is_test) {
        _ = @import("./Color_Tests.zig");
    }
}

/// The order of color channels in packed color types
/// - MSB -> LSB
///
/// The integer values here are in sync with `SDL3.SDL_PackedOrder`
/// so the two can be directly converted from one to the other
pub const SDL_ChannelOrder = enum(c_uint) {
    // NONE = 0,
    _RGB = 1,
    RGB_ = 2,
    ARGB = 3,
    RGBA = 4,
    _BGR = 5,
    BGR_ = 6,
    ABGR = 7,
    BGRA = 8,
};

pub const Channel = enum(u8) {
    red,
    green,
    blue,
    alpha,
    depth,
    _,

    pub inline fn to_index(self: Channel) u8 {
        return @backingInt(self);
    }
    pub inline fn from_index(idx: u8) Channel {
        return @fromBackingInt(@intCast(idx));
    }
};

pub const ChannelLayout = enum {
    R,
    A,
    RA,
    AR,
    RG,
    GR,
    RGB,
    BGR,
    RGBA,
    ARGB,
    BGRA,
    ABGR,

    pub fn ChannelEnum(comptime self: ChannelLayout) type {
        return switch (comptime self) {
            .R => Channel_R,
            .A => Channel_A,
            .RA => Channel_RA,
            .AR => Channel_AR,
            .RG => Channel_RG,
            .GR => Channel_GR,
            .RGB => Channel_RGB,
            .BGR => Channel_BGR,
            .RGBA => Channel_RGBA,
            .ARGB => Channel_ARGB,
            .BGRA => Channel_BGRA,
            .ABGR => Channel_ABGR,
        };
    }
};
pub const Channel_R = enum(u8) {
    R = 0,
};
pub const Channel_A = enum(u8) {
    A = 0,
};
pub const Channel_AR = enum(u8) {
    A = 0,
    R = 1,
};
pub const Channel_RA = enum(u8) {
    R = 0,
    A = 1,
};
pub const Channel_GR = enum(u8) {
    G = 0,
    R = 1,
};
pub const Channel_RG = enum(u8) {
    R = 0,
    G = 1,
};
pub const Channel_RGB = enum(u8) {
    R = 0,
    G = 1,
    B = 2,
};
pub const Channel_BGR = enum(u8) {
    B = 0,
    G = 1,
    R = 2,
};
pub const Channel_RGBA = enum(u8) {
    R = 0,
    G = 1,
    B = 2,
    A = 3,
};
pub const Channel_BGRA = enum(u8) {
    B = 0,
    G = 1,
    R = 2,
    A = 3,
};
pub const Channel_ARGB = enum(u8) {
    A = 0,
    R = 1,
    G = 2,
    B = 3,
};
pub const Channel_ABGR = enum(u8) {
    A = 0,
    B = 1,
    G = 2,
    R = 3,
};

pub fn Color(comptime T: type, comptime LAYOUT: ChannelLayout) type {
    return ColorAdvanced(LAYOUT.ChannelEnum(), .whole_types(.{ .storage_type = T }), .ENUM_VAL_ORDER_IS_ADDRESS_ORDER, .{});
}

pub const StorageWorkingInfoWhole = struct {
    /// type stored in color for each value
    storage_type: type = u8,
    /// optional float type that complex calculations upgrade to for math.
    working_float: ?type = f32,
    /// minimum value for each channel. If `null`, a cannonical value is chosen (0 for u8, 0.0 for f32, etc.)
    storage_min_val: ?CTVal = null,
    /// maximum value for each channel. If `null`, a cannonical value is chosen (255 for u8, 1.0 for f32, etc.)
    storage_max_val: ?CTVal = null,
};

pub const StorageWorkingInfoPacked = struct {
    /// type stored for the entire color. Must be an unsigned integer type aligned to a power of 2 that is at least 8 (u8, u16, u32, u64, etc.)
    ///
    /// Individual channels can still be signed, and will be bitcast to their signed value when needed.
    total_storage_type: type = u32,
    /// optional float type that complex calculations upgrade to for math
    working_float: ?type = f32,
    /// Whether color channels are signed or unsigned
    channel_signedness: std.lang.Signedness = .unsigned,
};

pub const CTVal = union(enum) {
    INT: comptime_int,
    FLOAT: comptime_float,

    pub fn int(comptime val: comptime_int) CTVal {
        return CTVal{ .INT = val };
    }
    pub fn float(comptime val: comptime_float) CTVal {
        return CTVal{ .FLOAT = val };
    }

    pub fn Type(comptime self: CTVal) type {
        switch (comptime self) {
            .INT => comptime_int,
            .FLOAT => comptime_float,
        }
    }
    pub fn compatable_target(comptime self: CTVal, comptime T: type) bool {
        return switch (@typeInfo(T)) {
            .int => switch (self) {
                .INT => |v| math.minInt(T) <= v and v <= math.maxInt(T),
                .FLOAT => false,
            },
            .float => switch (self) {
                .INT => false,
                .FLOAT => true,
            },
        };
    }
    pub fn same_type_less_than_or_equal(comptime self: CTVal, comptime other: CTVal) bool {
        return switch (self) {
            .INT => |self_v| switch (other) {
                .INT => |other_v| self_v <= other_v,
                .FLOAT => false,
            },
            .FLOAT => |self_v| switch (other) {
                .INT => false,
                .FLOAT => |other_v| self_v <= other_v,
            },
        };
    }
    pub fn unwrap(comptime self: CTVal) self.Type() {
        return switch (comptime self) {
            .INT => |V| V,
            .FLOAT => |V| V,
        };
    }
};

pub fn ChannelPacking(comptime CHANNELS: type) type {
    ct_assert_with_reason(Types.type_is_enum(CHANNELS) and Types.all_enum_values_start_from_zero_with_no_gaps(CHANNELS), @src(), "All color channel tage must have values starting from 0 and increasing to the max value with no gaps", .{});
    return union(enum) {
        const Self = @This();

        WHOLE_TYPES: StorageWorkingInfoWhole,
        PACKED_BITS: PackingLayout,

        pub fn whole_types(comptime types: StorageWorkingInfoWhole) Self {
            return Self{ .WHOLE_TYPES = types };
        }
        pub fn packed_bits(comptime packing: PackingLayout) Self {
            return Self{ .PACKED_BITS = packing };
        }

        pub const CHANNEL_COUNT = Types.enum_defined_field_count(CHANNELS);
        pub const ChannelBits = create: {
            const types: [CHANNEL_COUNT]type = @splat(comptime_int);
            const attrs: [CHANNEL_COUNT]std.lang.Type.Struct.FieldAttributes = @splat(.{});
            break :create @Struct(.auto, null, @typeInfo(CHANNELS).@"enum".field_names, &types, &attrs);
        };
        pub const PackingLayout = struct {
            storage_info: StorageWorkingInfoPacked,
            channel_bit_sizes: ChannelBits,
        };
    };
}

pub const ChannelOrder = enum {
    ENUM_VAL_ORDER_IS_ADDRESS_ORDER,
    ENUM_VAL_ORDER_IS_REVERSE_ADDRESS_ORDER,
    ENUM_VAL_ORDER_IS_HOST_ENDIAN_LSB_TO_MSB_ORDER,
    ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER,
};

fn ct_assert_x_minus_y_is_greater_than_or_equal_to_z(comptime src: ?std.lang.SourceLocation, comptime x: comptime_int, comptime y: comptime_int, comptime z: comptime_int) void {
    ct_assert_with_reason(x - y >= z, src, "adding n ({d}) bits to the current value ({d}) would exceed the limit for the storage int ({d})", .{ y, z, x });
}

fn ct_assert_x_is_less_than_or_equal_to_y_started_at_z(comptime src: ?std.lang.SourceLocation, comptime x: comptime_int, comptime y: comptime_int, comptime z: comptime_int) void {
    ct_assert_with_reason(x <= y, src, "subtracting n ({d}) bits from the current value ({d}) would drop below 0: exceeds the limit for the storage int ({d})", .{ x, y, z });
}

pub const ExtraOptions = struct {
    DISABLE_SIMD: bool = false,
};

/// Common separable blend modes. `normal` simply takes the source color.
pub const BlendMode = enum {
    normal,
    multiply,
    screen,
    overlay,
    darken,
    lighten,
    color_dodge,
    color_burn,
    hard_light,
    soft_light,
    difference,
    exclusion,
    add,
    subtract,
};

pub fn ColorAdvanced(comptime CHANNELS: type, comptime CHANNEL_PACKING: ChannelPacking(CHANNELS), comptime CHANNEL_ORDER: ChannelOrder, comptime EXTRA: ExtraOptions) type {
    ct_assert_with_reason(Types.type_is_enum(CHANNELS), @src(), "type `CHANNELS_ENUM` must be an enum type, got type `{s}`", .{@typeName(CHANNELS)});
    ct_assert_with_reason(Types.enum_is_exhaustive(CHANNELS), @src(), "type `CHANNELS_ENUM` must be an exhaustive enum type", .{@typeName(CHANNELS)});
    ct_assert_with_reason(Types.all_enum_values_start_from_zero_with_no_gaps(CHANNELS), @src(), "type `CHANNELS_ENUM` must be an enum type with all tags starting from value 0 to the max tag value, with no gaps", .{@typeName(CHANNELS)});
    const CH_INFO = @typeInfo(CHANNELS).@"enum";
    const CHANNEL_COUNT_ = Types.enum_defined_field_count(CHANNELS);
    ct_assert_with_reason(CHANNEL_COUNT_ <= 256, @src(), "a maximum of 256 color channels are supported", .{});
    const CHANNEL_BACKING_INT = CH_INFO.tag_type;
    const MASK_INT = if (CHANNEL_PACKING == .PACKED_BITS) CHANNEL_PACKING.PACKED_BITS.storage_info.total_storage_type else void;
    const MASK_INT_LOG_2 = if (CHANNEL_PACKING == .PACKED_BITS) math.Log2Int(MASK_INT) else void;
    const CHANNEL_BIT_INDEXES_: if (CHANNEL_PACKING == .PACKED_BITS) [CHANNEL_COUNT_]MASK_INT_LOG_2 else void, const CHANNEL_MASKS_: if (CHANNEL_PACKING == .PACKED_BITS) [CHANNEL_COUNT_]MASK_INT else void, const CHANNEL_TYPES_: if (CHANNEL_PACKING == .PACKED_BITS) [CHANNEL_COUNT_]type else void, const WIDEST_PACKED_BITS: if (CHANNEL_PACKING == .PACKED_BITS) u16 else void = comptime create: {
        var indexes: if (CHANNEL_PACKING == .PACKED_BITS) [CHANNEL_COUNT_]MASK_INT_LOG_2 else void = if (CHANNEL_PACKING == .PACKED_BITS) undefined else {};
        var masks: if (CHANNEL_PACKING == .PACKED_BITS) [CHANNEL_COUNT_]MASK_INT else void = if (CHANNEL_PACKING == .PACKED_BITS) undefined else {};
        var types: if (CHANNEL_PACKING == .PACKED_BITS) [CHANNEL_COUNT_]type else void = if (CHANNEL_PACKING == .PACKED_BITS) undefined else {};
        var widest_packed: if (CHANNEL_PACKING == .PACKED_BITS) u16 else void = if (CHANNEL_PACKING == .PACKED_BITS) 0 else {};
        switch (CHANNEL_PACKING) {
            .WHOLE_TYPES => {},
            .PACKED_BITS => |PACK| {
                const max_bit_count: comptime_int = @bitSizeOf(PACK.storage_info.total_storage_type);
                const PACK_PROTO = struct {
                    fn pack_low_to_high(comptime indexes_: *[CHANNEL_COUNT_]MASK_INT_LOG_2, comptime masks_: *[CHANNEL_COUNT_]MASK_INT, comptime types_: *[CHANNEL_COUNT_]type, comptime widest: *u16) void {
                        var bit_idx: comptime_int = 0;
                        for (0..CHANNEL_COUNT_) |i| {
                            const chan_raw: CHANNEL_BACKING_INT = @intCast(i);
                            const chan: CHANNELS = @fromBackingInt(chan_raw);
                            const chan_bits: comptime_int = @field(PACK.channel_bit_sizes, @tagName(chan));
                            ct_assert_with_reason(chan_bits > 0, @src(), "channel bits for packed color channels must be >= 1, got {d}", .{chan_bits});
                            const chan_int = @Int(PACK.storage_info.channel_signedness, @intCast(chan_bits));
                            ct_assert_x_minus_y_is_greater_than_or_equal_to_z(@src(), max_bit_count, chan_bits, bit_idx);
                            const mask: MASK_INT = if (chan_bits == max_bit_count) math.maxInt(MASK_INT) else ((@as(MASK_INT, 1) << @intCast(chan_bits)) - 1) << @intCast(bit_idx);
                            indexes_[i] = bit_idx;
                            masks_[i] = mask;
                            types_[i] = chan_int;
                            bit_idx += chan_bits;
                            widest.* = @max(widest.*, chan_bits);
                        }
                    }
                    fn pack_high_to_low(comptime indexes_: *[CHANNEL_COUNT_]MASK_INT_LOG_2, comptime masks_: *[CHANNEL_COUNT_]MASK_INT, comptime types_: *[CHANNEL_COUNT_]type, comptime widest: *u16) void {
                        var bit_idx: comptime_int = max_bit_count;
                        for (0..CHANNEL_COUNT_) |i| {
                            const chan_raw: CHANNEL_BACKING_INT = @intCast(i);
                            const chan: CHANNELS = @fromBackingInt(chan_raw);
                            const chan_bits: comptime_int = @field(PACK.channel_bit_sizes, @tagName(chan));
                            ct_assert_with_reason(chan_bits > 0, @src(), "channel bits for packed color channels must be >= 1, got {d}", .{chan_bits});
                            const chan_int = @Int(PACK.storage_info.channel_signedness, @intCast(chan_bits));
                            ct_assert_x_is_less_than_or_equal_to_y_started_at_z(@src(), chan_bits, bit_idx, max_bit_count);
                            bit_idx -= chan_bits;
                            const mask: MASK_INT = if (chan_bits == max_bit_count) math.maxInt(MASK_INT) else ((@as(MASK_INT, 1) << @intCast(chan_bits)) - 1) << @intCast(bit_idx);
                            indexes_[i] = bit_idx;
                            masks_[i] = mask;
                            types_[i] = chan_int;
                            widest.* = @max(widest.*, chan_bits);
                        }
                    }
                };
                switch (CHANNEL_ORDER) {
                    .ENUM_VAL_ORDER_IS_ADDRESS_ORDER => switch (NATIVE_ENDIAN) {
                        .little => PACK_PROTO.pack_low_to_high(&indexes, &masks, &types, &widest_packed),
                        .big => PACK_PROTO.pack_high_to_low(&indexes, &masks, &types, &widest_packed),
                    },
                    .ENUM_VAL_ORDER_IS_REVERSE_ADDRESS_ORDER => switch (NATIVE_ENDIAN) {
                        .little => PACK_PROTO.pack_high_to_low(&indexes, &masks, &types, &widest_packed),
                        .big => PACK_PROTO.pack_low_to_high(&indexes, &masks, &types, &widest_packed),
                    },
                    .ENUM_VAL_ORDER_IS_HOST_ENDIAN_LSB_TO_MSB_ORDER => PACK_PROTO.pack_low_to_high(&indexes, &masks, &types, &widest_packed),
                    .ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER => PACK_PROTO.pack_high_to_low(&indexes, &masks, &types, &widest_packed),
                }
            },
        }
        break :create .{ indexes, masks, types, widest_packed };
    };
    const TOTAL_TYPE: type, const WIDE_CHAN_TYPE: type, const WORK_TYPE: type = comptime check: {
        switch (CHANNEL_PACKING) {
            .PACKED_BITS => |PACK| {
                ct_assert_with_reason(Types.type_is_unsigned_int_aligned(PACK.storage_info.total_storage_type), @src(), "in `.PACKE_BITS` mode the type used to store the entire color must be an unsigned integer type with a bit size that is a power-of-2 between 8 and 256  (u8, u16, u32, u64, usize, u128, u256), got type `{s}`", .{@typeName(PACK.storage_info.total_storage_type)});
                ct_assert_with_reason(@bitSizeOf(PACK.storage_info.total_storage_type) <= 256, @src(), "in `.PACKED_BITS` mode, the storage type must have a bit size <= 256, got {d}", .{@bitSizeOf(PACK.storage_info.total_storage_type)});
                if (PACK.storage_info.working_float) |FLOAT| {
                    ct_assert_with_reason(Types.type_is_float(FLOAT), @src(), "when an optional working type is provided, it MUST be a float type. If you want math directly on the storage type, leave it null. got type `{s}`", .{@typeName(FLOAT)});
                    break :check .{ PACK.storage_info.total_storage_type, @Int(PACK.storage_info.channel_signedness, @bitSizeOf(PACK.storage_info.total_storage_type)), FLOAT };
                }
                break :check .{ PACK.storage_info.total_storage_type, @Int(PACK.storage_info.channel_signedness, @bitSizeOf(PACK.storage_info.total_storage_type)), @Int(PACK.storage_info.channel_signedness, @intCast(WIDEST_PACKED_BITS)) };
            },
            .WHOLE_TYPES => |WHOLE| {
                ct_assert_with_reason(Types.type_is_numeric_not_comptime(WHOLE.storage_type), @src(), "in `.WHOLE_TYPES` mode the type used to store each color channel must be a numeric type, got type `{s}`", .{@typeName(WHOLE.storage_type)});
                if (WHOLE.storage_min_val) |CTMIN| {
                    ct_assert_with_reason(CTMIN.compatable_target(WHOLE.storage_type), @src(), "a min value of {} is not compatible with storage type {s}", .{ CTMIN, @typeName(WHOLE.storage_type) });
                }
                if (WHOLE.storage_max_val) |CTMAX| {
                    ct_assert_with_reason(CTMAX.compatable_target(WHOLE.storage_type), @src(), "a max value of {} is not compatible with storage type {s}", .{ CTMAX, @typeName(WHOLE.storage_type) });
                }
                if (WHOLE.storage_min_val != null and WHOLE.storage_max_val != null) {
                    ct_assert_with_reason(WHOLE.storage_min_val.?.same_type_less_than_or_equal(WHOLE.storage_max_val.?), @src(), "the provided minimum value {} was not less than or equal the maximum value {}", .{ WHOLE.storage_min_val.?, WHOLE.storage_max_val.? });
                }
                if (WHOLE.working_float) |FLOAT| {
                    ct_assert_with_reason(Types.type_is_float(FLOAT), @src(), "when an optional working type is provided, it MUST be a float type. If you want math directly on the storage type, leave it null. got type `{s}`", .{@typeName(FLOAT)});
                    break :check .{ [CHANNEL_COUNT_]WHOLE.storage_type, WHOLE.storage_type, FLOAT };
                }
                break :check .{ [CHANNEL_COUNT_]WHOLE.storage_type, WHOLE.storage_type, WHOLE.storage_type };
            },
        }
    };

    return extern struct {
        const Self = @This();

        raw: Raw = if (IS_PACKED) 0 else @splat(0),

        pub const CHANNEL_COUNT = CHANNEL_COUNT_;
        pub const CHANNEL_COUNT_MINUS_ONE = CHANNEL_COUNT - 1;
        pub const TOTAL_SIZE = @sizeOf(Self);
        pub const ZERO = Self{};
        pub const MAX: Self = make: {
            var out: Self = .{};
            for (0..CHANNEL_COUNT) |i| {
                const chan = idx_to_chan(i);
                out.set(chan, canonical_channel_max(chan));
            }
            break :make out;
        };
        pub const MAX_FLOAT: FloatColor = make: {
            var out: FloatColor = .{};
            for (0..CHANNEL_COUNT) |i| {
                const chan = idx_to_chan(i);
                out.set(chan, num_cast(canonical_channel_max(chan), FloatType));
            }
            break :make out;
        };
        pub const MIN: Self = make: {
            var out: Self = .{};
            for (0..CHANNEL_COUNT) |i| {
                const chan = idx_to_chan(i);
                out.set(chan, canonical_channel_min(chan));
            }
            break :make out;
        };
        pub const MIN_FLOAT: FloatColor = make: {
            var out: FloatColor = .{};
            for (0..CHANNEL_COUNT) |i| {
                const chan = idx_to_chan(i);
                out.set(chan, num_cast(canonical_channel_min(chan), FloatType));
            }
            break :make out;
        };
        pub const HAS_WORKING_FLOAT: bool = switch (CHANNEL_PACKING) {
            .WHOLE_TYPES => |WHOLE| WHOLE.working_float != null,
            .PACKED_BITS => |PACK| PACK.storage_info.working_float != null,
        };
        pub const WideChannelType = WIDE_CHAN_TYPE;
        pub const ChannelVec = @Vector(CHANNEL_COUNT, WideChannelType);
        pub const CHANNEL_VEC_ALIGN = @alignOf(ChannelVec);
        pub const WorkType: type = WORK_TYPE;
        pub const WorkColor = ColorAdvanced(CHANNELS, .whole_types(StorageWorkingInfoWhole{ .storage_type = WorkType }), CHANNEL_ORDER, EXTRA);
        pub const WorkVec = @Vector(CHANNEL_COUNT, WorkType);
        pub const WORK_VEC_ALIGN = @alignOf(WorkVec);
        pub const FloatType = if (HAS_WORKING_FLOAT) WorkType else if (STORED_AS_FLOAT) WideChannelType else f32;
        pub const FloatColor = ColorAdvanced(CHANNELS, .whole_types(StorageWorkingInfoWhole{ .storage_type = FloatType }), CHANNEL_ORDER, EXTRA);
        pub const FloatVec = @Vector(CHANNEL_COUNT, FloatType);
        pub const FLOAT_VEC_ALIGN = @alignOf(FloatVec);
        pub const VAL_RANGES_FLOAT: FloatColor = make: {
            var out: FloatColor = .{};
            for (0..CHANNEL_COUNT) |i| {
                const chan = idx_to_chan(i);
                const min_f: FloatType = num_cast(MIN.get(chan), FloatType);
                const max_f: FloatType = num_cast(MAX.get(chan), FloatType);
                out.set(chan, max_f - min_f);
            }
            break :make out;
        };
        const NO_SIMD = EXTRA.DISABLE_SIMD;
        const NORM_ZERO: FloatType = 0.0;
        pub const CHANNEL_ZERO: WideChannelType = 0;
        pub const ColorChannel = CHANNELS;
        pub const ColorChannelBackingInt = CHANNEL_BACKING_INT;
        pub const TYPE = WideChannelType;
        pub const CHANNEL_TYPE = WideChannelType;
        pub const ByteSize = TOTAL_SIZE;
        pub const BYTE_SIZE = TOTAL_SIZE;
        pub const Raw = TOTAL_TYPE;
        pub const IS_PACKED = CHANNEL_PACKING == .PACKED_BITS;
        pub const IS_SIGNED = switch (CHANNEL_PACKING) {
            .WHOLE_TYPES => |WHOLE| switch (@typeInfo(WHOLE.storage_type)) {
                .int => |INT| INT.signedness == .signed,
                .float => true,
                else => unreachable,
            },
            .PACKED_BITS => |PACK| PACK.storage_info.channel_signedness == .signed,
        };
        pub const STORED_AS_FLOAT = switch (CHANNEL_PACKING) {
            .WHOLE_TYPES => |WHOLE| switch (@typeInfo(WHOLE.storage_type)) {
                .int => false,
                .float => true,
                else => unreachable,
            },
            .PACKED_BITS => false,
        };

        const MaskInt = MASK_INT;
        const CHAN_TYPES = CHANNEL_TYPES_;
        const CHAN_INDEXES = CHANNEL_BIT_INDEXES_;
        const CHAN_MASKS = CHANNEL_MASKS_;

        pub inline fn ChannelType(comptime chan: ColorChannel) type {
            switch (comptime CHANNEL_PACKING) {
                .WHOLE_TYPES => return WIDE_CHAN_TYPE,
                .PACKED_BITS => return CHAN_TYPES[@backingInt(chan)],
            }
        }
        inline fn chan_index(comptime chan: ColorChannel) u8 {
            assert_packed(@src());
            return CHAN_INDEXES[@backingInt(chan)];
        }
        inline fn chan_mask(comptime chan: ColorChannel) MaskInt {
            assert_packed(@src());
            return CHAN_MASKS[@backingInt(chan)];
        }
        inline fn chan_index_rt(chan: ColorChannel) u8 {
            assert_packed(@src());
            return CHAN_INDEXES[@backingInt(chan)];
        }
        inline fn chan_mask_rt(chan: ColorChannel) MaskInt {
            assert_packed(@src());
            return CHAN_MASKS[@backingInt(chan)];
        }
        inline fn assert_packed(comptime src: ?std.lang.SourceLocation) void {
            ct_assert_with_reason(IS_PACKED, src, "cannot use thie method when the mode is not .PACKED_BITS", .{});
        }
        inline fn backing_int_to_chan(int: ColorChannelBackingInt) ColorChannel {
            return @fromBackingInt(int);
        }
        inline fn idx_to_chan(idx: usize) ColorChannel {
            return @fromBackingInt(@as(ColorChannelBackingInt, @intCast(idx)));
        }

        fn canonical_channel_min(comptime chan: ColorChannel) ChannelType(chan) {
            const C = ChannelType(chan);
            return switch (comptime CHANNEL_PACKING) {
                .WHOLE_TYPES => |WHOLE| if (WHOLE.storage_min_val) |MIN_| MIN_.unwrap() else switch (@typeInfo(C)) {
                    .int => math.minInt(C),
                    .float => 0.0,
                    else => unreachable,
                },
                .PACKED_BITS => switch (@typeInfo(C)) {
                    .int => math.minInt(C),
                    else => unreachable,
                },
            };
        }
        fn canonical_channel_max(comptime chan: ColorChannel) ChannelType(chan) {
            const C = ChannelType(chan);
            return switch (comptime CHANNEL_PACKING) {
                .WHOLE_TYPES => |WHOLE| if (WHOLE.storage_max_val) |MAX_| MAX_.unwrap() else switch (@typeInfo(C)) {
                    .int => math.maxInt(C),
                    .float => 1.0,
                    else => unreachable,
                },
                .PACKED_BITS => switch (@typeInfo(C)) {
                    .int => math.maxInt(C),
                    else => unreachable,
                },
            };
        }
        fn has_canonical_unit_range() bool {
            return switch (comptime CHANNEL_PACKING) {
                .WHOLE_TYPES => |WHOLE| switch (@typeInfo(WHOLE.storage_type)) {
                    .float => backend: {
                        const min_v = MIN.get(idx_to_chan(0));
                        const max_v = MAX.get(idx_to_chan(0));
                        break :backend min_v == 0.0 and max_v == 1.0;
                    },
                    else => false,
                },
                .PACKED_BITS => false,
            };
        }

        pub fn get_work_color(self: Self) WorkColor {
            if (comptime !IS_PACKED and WorkType == WideChannelType) return self;
            if (comptime NO_SIMD or IS_PACKED) {
                var out: WorkColor = .{};
                inline for (0..CHANNEL_COUNT) |c| {
                    const chan = idx_to_chan(c);
                    out.set(chan, num_cast(self.get(chan), WorkType));
                }
                return out;
            } else {
                const self_vec: ChannelVec = @bitCast(self.raw);
                const float_vec: WorkVec = num_cast(self_vec, WorkVec);
                return WorkColor{ .raw = @bitCast(float_vec) };
            }
        }
        pub fn from_work_color(in: WorkColor) Self {
            if (comptime !IS_PACKED and WorkType == WideChannelType) return in;
            if (comptime NO_SIMD or IS_PACKED) {
                var out: Self = .{};
                inline for (0..CHANNEL_COUNT) |c| {
                    const chan = idx_to_chan(c);
                    out.set(chan, num_cast(in.get(chan), ChannelType(chan)));
                }
                return out;
            } else {
                const work_vec: WorkVec = @bitCast(in.raw);
                const self_vec: ChannelVec = num_cast(work_vec, ChannelVec);
                return Self{ .raw = @bitCast(self_vec) };
            }
        }
        pub fn get_float_color(self: Self) FloatColor {
            if (comptime !IS_PACKED and FloatType == WideChannelType) return self;
            if (comptime NO_SIMD or IS_PACKED) {
                var out: FloatColor = .{};
                inline for (0..CHANNEL_COUNT) |c| {
                    const chan = idx_to_chan(c);
                    out.set(chan, num_cast(self.get(chan), FloatType));
                }
                return out;
            } else {
                const self_vec: ChannelVec = @bitCast(self.raw);
                const out_vec: FloatVec = num_cast(self_vec, FloatVec);
                return FloatColor{ .raw = @bitCast(out_vec) };
            }
        }
        pub fn from_float_color(in: FloatColor) Self {
            if (comptime !IS_PACKED and FloatType == WideChannelType) return in;
            if (comptime NO_SIMD or IS_PACKED) {
                var out: Self = .{};
                inline for (0..CHANNEL_COUNT) |c| {
                    const chan = idx_to_chan(c);
                    out.set(chan, num_cast(in.get(chan), ChannelType(chan)));
                }
                return out;
            } else {
                const in_vec: FloatVec = @bitCast(in.raw);
                const self_vec: ChannelVec = num_cast(in_vec, ChannelVec);
                return Self{ .raw = @bitCast(self_vec) };
            }
        }
        pub inline fn get_float_norm_color(self: Self) FloatColor {
            return self.get_float_norm_color_special(FloatType);
        }
        pub fn get_float_norm_color_special(self: Self, comptime NewFloatType: type) ColorAdvanced(CHANNELS, .whole_types(StorageWorkingInfoWhole{ .storage_type = NewFloatType }), CHANNEL_ORDER, EXTRA) {
            if (comptime !IS_PACKED and NewFloatType == WideChannelType and has_canonical_unit_range()) return self;
            const NewFloatColor = ColorAdvanced(CHANNELS, .whole_types(StorageWorkingInfoWhole{ .storage_type = NewFloatType }), CHANNEL_ORDER, EXTRA);
            if (comptime NO_SIMD or IS_PACKED) {
                var out: NewFloatColor = .{};
                inline for (0..CHANNEL_COUNT) |c| {
                    const chan = idx_to_chan(c);
                    out.set(chan, num_cast(self.get_normalized(chan), NewFloatType));
                }
                return out;
            } else {
                const NewFloatVec = @Vector(CHANNEL_COUNT, NewFloatType);
                const self_vec: ChannelVec = @bitCast(self.raw);
                const float_vec: NewFloatVec = num_cast(self_vec, NewFloatVec);
                const min_vec: ChannelVec = comptime @bitCast(MIN.raw);
                const max_vec: ChannelVec = comptime @bitCast(MAX.raw);
                const min_vec_f: NewFloatVec = comptime num_cast(min_vec, NewFloatVec);
                const max_vec_f: NewFloatVec = comptime num_cast(max_vec, NewFloatVec);
                const range_vec_f: NewFloatVec = max_vec_f - min_vec_f;
                return NewFloatColor{ .raw = @bitCast((float_vec - min_vec_f) / range_vec_f) };
            }
        }
        pub fn from_float_norm_color(in: FloatColor) Self {
            if (comptime !IS_PACKED and FloatType == WideChannelType and has_canonical_unit_range()) return in;
            if (comptime NO_SIMD or IS_PACKED) {
                var out: Self = .{};
                inline for (0..CHANNEL_COUNT) |c| {
                    const chan = idx_to_chan(c);
                    out.set_normalized(chan, num_cast(in.get(chan), FloatType));
                }
                return out;
            } else {
                const norm_vec: FloatVec = @bitCast(in.raw);
                const min_vec_f: FloatVec = comptime @bitCast(MIN_FLOAT.raw);
                const max_vec_f: FloatVec = comptime @bitCast(MAX_FLOAT.raw);
                const range_vec_f: FloatVec = max_vec_f - min_vec_f;
                const float_vec: FloatVec = (norm_vec * range_vec_f) + min_vec_f;
                const self_vec: ChannelVec = num_cast(float_vec, ChannelVec);
                return Self{ .raw = @bitCast(self_vec) };
            }
        }

        pub fn has_channel(comptime chan: []const u8) bool {
            return @hasField(CHANNELS, chan);
        }
        pub fn has_all_channels(comptime chans: []const []const u8) bool {
            inline for (chans) |chan| {
                if (!@hasField(CHANNELS, chan)) return false;
            }
            return true;
        }

        pub fn get(self: Self, comptime chan: ColorChannel) ChannelType(chan) {
            switch (comptime CHANNEL_PACKING) {
                .WHOLE_TYPES => {
                    switch (comptime CHANNEL_ORDER) {
                        .ENUM_VAL_ORDER_IS_ADDRESS_ORDER => return self.raw[@intCast(@backingInt(chan))],
                        .ENUM_VAL_ORDER_IS_REVERSE_ADDRESS_ORDER => return self.raw[@intCast(CHANNEL_COUNT_MINUS_ONE - @backingInt(chan))],
                        .ENUM_VAL_ORDER_IS_HOST_ENDIAN_LSB_TO_MSB_ORDER => switch (NATIVE_ENDIAN) {
                            .little => return self.raw[@intCast(@backingInt(chan))],
                            .big => return self.raw[@intCast(CHANNEL_COUNT_MINUS_ONE - @backingInt(chan))],
                        },
                        .ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER => switch (NATIVE_ENDIAN) {
                            .little => return self.raw[@intCast(CHANNEL_COUNT_MINUS_ONE - @backingInt(chan))],
                            .big => return self.raw[@intCast(@backingInt(chan))],
                        },
                    }
                },
                .PACKED_BITS => |PACK| {
                    const idx = comptime chan_index(chan);
                    const mask = comptime chan_mask(chan);
                    const out = comptime ChannelType(chan);
                    const chan_raw = (self.raw & mask) >> @intCast(idx);
                    switch (PACK.storage_info.channel_signedness) {
                        .signed => return @as(out, @bitCast(@as(@Int(.unsigned, @bitSizeOf(out)), @truncate(chan_raw)))),
                        .unsigned => return @as(out, @truncate(chan_raw)),
                    }
                },
            }
        }
        pub inline fn get_wide(self: Self, comptime chan: ColorChannel) WideChannelType {
            return num_cast(self.get(chan), WideChannelType);
        }
        pub fn get_rt(self: Self, chan: ColorChannel) WideChannelType {
            switch (comptime CHANNEL_PACKING) {
                .WHOLE_TYPES => {
                    switch (comptime CHANNEL_ORDER) {
                        .ENUM_VAL_ORDER_IS_ADDRESS_ORDER => return self.raw[@intCast(@backingInt(chan))],
                        .ENUM_VAL_ORDER_IS_REVERSE_ADDRESS_ORDER => return self.raw[@intCast(CHANNEL_COUNT_MINUS_ONE - @backingInt(chan))],
                        .ENUM_VAL_ORDER_IS_HOST_ENDIAN_LSB_TO_MSB_ORDER => switch (NATIVE_ENDIAN) {
                            .little => return self.raw[@intCast(@backingInt(chan))],
                            .big => return self.raw[@intCast(CHANNEL_COUNT_MINUS_ONE - @backingInt(chan))],
                        },
                        .ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER => switch (NATIVE_ENDIAN) {
                            .little => return self.raw[@intCast(CHANNEL_COUNT_MINUS_ONE - @backingInt(chan))],
                            .big => return self.raw[@intCast(@backingInt(chan))],
                        },
                    }
                },
                .PACKED_BITS => |PACK| {
                    const idx = chan_index_rt(chan);
                    const mask = chan_mask_rt(chan);
                    const chan_raw = (self.raw & mask) >> @intCast(idx);
                    switch (PACK.storage_info.channel_signedness) {
                        .signed => {
                            inline for (0..CHANNEL_COUNT) |i| {
                                const c = idx_to_chan(i);
                                if (@backingInt(chan) == @backingInt(c)) {
                                    const C = ChannelType(c);
                                    const U = @Int(.unsigned, @bitSizeOf(C));
                                    const narrow: C = @bitCast(@as(U, @truncate(chan_raw)));
                                    return num_cast(narrow, WideChannelType);
                                }
                            }
                            unreachable;
                        },
                        .unsigned => return @as(WideChannelType, @truncate(chan_raw)),
                    }
                },
            }
        }
        pub fn get_normalized(self: Self, comptime chan: ColorChannel) FloatType {
            const F = FloatType;
            const val = self.get(chan);
            const range_f = comptime VAL_RANGES_FLOAT.get(chan);
            const min = comptime MIN.get(chan);
            const val_f = num_cast(val, F);
            const min_f = comptime num_cast(min, F);
            return (val_f - min_f) / range_f;
        }
        pub inline fn get_float(self: Self, comptime chan: ColorChannel) FloatType {
            return num_cast(self.get(chan), FloatType);
        }
        pub fn get_normalized_rt(self: Self, chan: ColorChannel) FloatType {
            const F = FloatType;
            const val = self.get_rt(chan);
            const range_f = VAL_RANGES_FLOAT.get_rt(chan);
            const min = MIN.get_rt(chan);
            const val_f = num_cast(val, F);
            const min_f = num_cast(min, F);
            return (val_f - min_f) / range_f;
        }
        pub inline fn get_float_rt(self: Self, chan: ColorChannel) FloatType {
            return num_cast(self.get_rt(chan), FloatType);
        }
        pub fn with_set(self: Self, comptime chan: ColorChannel, val: ChannelType(chan)) Self {
            var new_self = self;
            switch (comptime CHANNEL_PACKING) {
                .WHOLE_TYPES => |WHOLE| {
                    const max_val: ?ChannelType(chan) = comptime if (WHOLE.storage_max_val) |MAX_| @as(ChannelType(chan), MAX_.unwrap()) else null;
                    const min_val: ?ChannelType(chan) = comptime if (WHOLE.storage_min_val) |MIN_| @as(ChannelType(chan), MIN_.unwrap()) else null;
                    const v2 = if (max_val) |MAX_| @min(val, MAX_) else val;
                    const v3 = if (min_val) |MIN_| @max(v2, MIN_) else v2;
                    switch (comptime CHANNEL_ORDER) {
                        .ENUM_VAL_ORDER_IS_ADDRESS_ORDER => new_self.raw[@intCast(@backingInt(chan))] = v3,
                        .ENUM_VAL_ORDER_IS_REVERSE_ADDRESS_ORDER => new_self.raw[@intCast(CHANNEL_COUNT_MINUS_ONE - @backingInt(chan))] = v3,
                        .ENUM_VAL_ORDER_IS_HOST_ENDIAN_LSB_TO_MSB_ORDER => switch (NATIVE_ENDIAN) {
                            .little => new_self.raw[@intCast(@backingInt(chan))] = v3,
                            .big => new_self.raw[@intCast(CHANNEL_COUNT_MINUS_ONE - @backingInt(chan))] = v3,
                        },
                        .ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER => switch (NATIVE_ENDIAN) {
                            .little => new_self.raw[@intCast(CHANNEL_COUNT_MINUS_ONE - @backingInt(chan))] = v3,
                            .big => new_self.raw[@intCast(@backingInt(chan))] = v3,
                        },
                    }
                },
                .PACKED_BITS => |PACK| {
                    const idx = comptime chan_index(chan);
                    const mask = comptime chan_mask(chan);
                    const in = comptime ChannelType(chan);
                    const chan_raw_shifted: MASK_INT = switch (PACK.storage_info.channel_signedness) {
                        .signed => @as(MASK_INT, @intCast(@as(@Int(.unsigned, @bitSizeOf(in)), @bitCast(val)))) << @intCast(idx),
                        .unsigned => @as(MASK_INT, @intCast(val)) << @intCast(idx),
                    };
                    new_self.raw &= ~mask;
                    new_self.raw |= chan_raw_shifted;
                },
            }
            return new_self;
        }
        pub inline fn set(self: *Self, comptime chan: ColorChannel, val: ChannelType(chan)) void {
            self.* = self.with_set(chan, val);
        }
        pub fn with_set_normalized(self: Self, comptime chan: ColorChannel, val_norm: FloatType) Self {
            const F = FloatType;
            const C = ChannelType(chan);
            const range_f = comptime VAL_RANGES_FLOAT.get(chan);
            const min = comptime MIN.get(chan);
            const min_f = comptime num_cast(min, F);
            const val_f = (val_norm * range_f) + min_f;
            const val = num_cast(val_f, C);
            return self.with_set(chan, val);
        }
        pub inline fn set_normalized(self: *Self, comptime chan: ColorChannel, val_norm: FloatType) void {
            self.* = self.with_set_normalized(chan, val_norm);
        }
        pub fn with_set_float(self: Self, comptime chan: ColorChannel, val_float: FloatType) Self {
            const C = ChannelType(chan);
            const val = num_cast(val_float, C);
            return self.with_set(chan, val);
        }
        pub fn set_float(self: *Self, comptime chan: ColorChannel, val_float: FloatType) void {
            self.* = self.with_set_float(chan, val_float);
        }

        pub fn with_set_rt(self: Self, chan: ColorChannel, val: WideChannelType) Self {
            var new_self = self;
            switch (comptime CHANNEL_PACKING) {
                .WHOLE_TYPES => |WHOLE| {
                    const max_val: ?WideChannelType = comptime if (WHOLE.storage_max_val) |MAX_| @as(WideChannelType, MAX_.unwrap()) else null;
                    const min_val: ?WideChannelType = comptime if (WHOLE.storage_min_val) |MIN_| @as(WideChannelType, MIN_.unwrap()) else null;
                    const v2 = if (max_val) |MAX_| @min(val, MAX_) else val;
                    const v3 = if (min_val) |MIN_| @max(v2, MIN_) else v2;
                    switch (comptime CHANNEL_ORDER) {
                        .ENUM_VAL_ORDER_IS_ADDRESS_ORDER => new_self.raw[@intCast(@backingInt(chan))] = v3,
                        .ENUM_VAL_ORDER_IS_REVERSE_ADDRESS_ORDER => new_self.raw[@intCast(CHANNEL_COUNT_MINUS_ONE - @backingInt(chan))] = v3,
                        .ENUM_VAL_ORDER_IS_HOST_ENDIAN_LSB_TO_MSB_ORDER => switch (NATIVE_ENDIAN) {
                            .little => new_self.raw[@intCast(@backingInt(chan))] = v3,
                            .big => new_self.raw[@intCast(CHANNEL_COUNT_MINUS_ONE - @backingInt(chan))] = v3,
                        },
                        .ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER => switch (NATIVE_ENDIAN) {
                            .little => new_self.raw[@intCast(CHANNEL_COUNT_MINUS_ONE - @backingInt(chan))] = v3,
                            .big => new_self.raw[@intCast(@backingInt(chan))] = v3,
                        },
                    }
                },
                .PACKED_BITS => {
                    const idx = chan_index_rt(chan);
                    const mask = chan_mask_rt(chan);
                    inline for (0..CHANNEL_COUNT) |i| {
                        const c = idx_to_chan(i);
                        if (@backingInt(chan) == @backingInt(c)) {
                            const C = ChannelType(c);
                            const U = @Int(.unsigned, @bitSizeOf(C));
                            const val_narrow: C = num_cast(val, C);
                            const chan_raw_shifted: MASK_INT = @as(MASK_INT, @intCast(@as(U, @bitCast(val_narrow)))) << @intCast(idx);
                            new_self.raw &= ~mask;
                            new_self.raw |= chan_raw_shifted;
                            return new_self;
                        }
                    }
                    unreachable;
                },
            }
            return new_self;
        }
        pub inline fn set_rt(self: *Self, chan: ColorChannel, val: WideChannelType) void {
            self.* = self.with_set_rt(chan, val);
        }
        pub fn with_set_normalized_rt(self: Self, chan: ColorChannel, val_norm: FloatType) Self {
            const F = FloatType;
            const range_f = VAL_RANGES_FLOAT.get_rt(chan);
            const min = MIN.get_rt(chan);
            const min_f = num_cast(min, F);
            const val_f = (val_norm * range_f) + min_f;
            const val = num_cast(val_f, WideChannelType);
            return self.with_set_rt(chan, val);
        }
        pub inline fn set_normalized_rt(self: *Self, chan: ColorChannel, val_norm: FloatType) void {
            self.* = self.with_set_normalized_rt(chan, val_norm);
        }
        pub fn with_set_float_rt(self: Self, chan: ColorChannel, val_float: FloatType) Self {
            const val = num_cast(val_float, WideChannelType);
            return self.with_set_rt(chan, val);
        }
        pub fn set_float_rt(self: *Self, chan: ColorChannel, val_float: FloatType) void {
            self.* = self.with_set_float_rt(chan, val_float);
        }

        pub fn swizzle_in_channel_enum_val_order(self: Self, comptime channel_selection: [CHANNEL_COUNT]ColorChannel) Self {
            var out: Self = .{};
            inline for (0..CHANNEL_COUNT) |i| {
                const out_chan = comptime @as(ColorChannel, @fromBackingInt(@as(ColorChannelBackingInt, @intCast(i))));
                const in_chan = channel_selection[i];
                const out_type = ChannelType(out_chan);
                out.set(out_chan, num_cast(self.get(in_chan), out_type));
            }
            return out;
        }
        pub fn swizzle_in_channel_enum_val_order_rt(self: Self, channel_selection: [CHANNEL_COUNT]ColorChannel) Self {
            var out: Self = .{};
            inline for (0..CHANNEL_COUNT) |i| {
                const out_chan = @as(ColorChannel, @fromBackingInt(@as(ColorChannelBackingInt, @intCast(i))));
                const in_chan = channel_selection[i];
                out.set_rt(out_chan, self.get_rt(in_chan));
            }
            return out;
        }

        pub const FieldStruct: type = create: {
            switch (CHANNEL_PACKING) {
                .WHOLE_TYPES => |WHOLE| {
                    const types: [CHANNEL_COUNT]type = @splat(WHOLE.storage_type);
                    const attrs: [CHANNEL_COUNT]std.lang.Type.Struct.FieldAttributes = @splat(std.lang.Type.Struct.FieldAttributes{ .default_value_ptr = &@as(WHOLE.storage_type, 0) });
                    break :create @Struct(.auto, null, CH_INFO.field_names, &types, &attrs);
                },
                .PACKED_BITS => {
                    var types: [CHANNEL_COUNT]type = undefined;
                    var attrs: [CHANNEL_COUNT]std.lang.Type.Struct.FieldAttributes = undefined;
                    for (CH_INFO.field_values) |idx| {
                        types[idx] = ChannelType(@as(ColorChannel, @fromBackingInt(idx)));
                        attrs[idx] = std.lang.Type.Struct.FieldAttributes{ .default_value_ptr = &@as(types[idx], 0) };
                    }
                    break :create @Struct(.@"packed", null, CH_INFO.field_names, &types, &attrs);
                },
            }
        };
        pub const FieldStructNoPacked: type = create: {
            switch (CHANNEL_PACKING) {
                .WHOLE_TYPES => |WHOLE| {
                    const types: [CHANNEL_COUNT]type = @splat(WHOLE.storage_type);
                    const attrs: [CHANNEL_COUNT]std.lang.Type.Struct.FieldAttributes = @splat(std.lang.Type.Struct.FieldAttributes{ .default_value_ptr = &@as(WHOLE.storage_type, 0) });
                    break :create @Struct(.auto, null, CH_INFO.field_names, &types, &attrs);
                },
                .PACKED_BITS => {
                    var types: [CHANNEL_COUNT]type = undefined;
                    var attrs: [CHANNEL_COUNT]std.lang.Type.Struct.FieldAttributes = undefined;
                    for (CH_INFO.field_values) |idx| {
                        types[idx] = ChannelType(@as(ColorChannel, @fromBackingInt(idx)));
                        attrs[idx] = std.lang.Type.Struct.FieldAttributes{ .default_value_ptr = &@as(types[idx], 0) };
                    }
                    break :create @Struct(.auto, null, CH_INFO.field_names, &types, &attrs);
                },
            }
        };
        pub const FieldStructNormalized: type = create: {
            const types: [CHANNEL_COUNT]type = @splat(FloatType);
            const attrs: [CHANNEL_COUNT]std.lang.Type.Struct.FieldAttributes = @splat(std.lang.Type.Struct.FieldAttributes{ .default_value_ptr = &NORM_ZERO });
            break :create @Struct(.auto, null, CH_INFO.field_names, &types, &attrs);
        };

        pub fn new(vals: FieldStruct) Self {
            var out = Self{};
            inline for (CH_INFO.field_names, CH_INFO.field_values) |field, idx| {
                const chan = comptime idx_to_chan(idx);
                out.set(chan, @field(vals, field));
            }
            return out;
        }
        pub fn new_from_never_packed(vals: FieldStructNoPacked) Self {
            var out = Self{};
            inline for (CH_INFO.field_names, CH_INFO.field_values) |field, idx| {
                const chan = comptime idx_to_chan(idx);
                out.set(chan, @field(vals, field));
            }
            return out;
        }
        pub fn new_from_normalized(vals: FieldStructNormalized) Self {
            var out = Self{};
            inline for (CH_INFO.field_names, CH_INFO.field_values) |field, idx| {
                const chan = comptime idx_to_chan(idx);
                out.set_normalized(chan, @field(vals, field));
            }
            return out;
        }

        pub fn new_same_val_all_channels(val: WideChannelType) Self {
            switch (comptime CHANNEL_PACKING) {
                .WHOLE_TYPES => return Self{ .raw = @splat(val) },
                .PACKED_BITS => {
                    var out = Self{};
                    inline for (CH_INFO.field_values) |idx| {
                        const chan = comptime idx_to_chan(idx);
                        const narrow_type = ChannelType(chan);
                        const val_narrow: narrow_type = num_cast(val, narrow_type);
                        out.set(chan, val_narrow);
                    }
                    return out;
                },
            }
        }
        pub fn new_same_val_all_channels_normalized(val_norm: FloatType) Self {
            const val_norm_clamped: FloatType = @min(1.0, @max(0.0, val_norm));
            var out = Self{};
            inline for (0..CHANNEL_COUNT) |i| {
                out.set_normalized(idx_to_chan(i), val_norm_clamped);
            }
            return out;
        }

        pub fn get_field_struct(self: Self) FieldStruct {
            var out = FieldStruct{};
            inline for (CH_INFO.field_names, CH_INFO.field_values) |field, idx| {
                const chan = comptime idx_to_chan(idx);
                @field(out, field) = self.get(chan);
            }
            return out;
        }
        pub fn get_field_struct_never_packed(self: Self) FieldStructNoPacked {
            var out = FieldStructNoPacked{};
            inline for (CH_INFO.field_names, CH_INFO.field_values) |field, idx| {
                const chan = comptime idx_to_chan(idx);
                @field(out, field) = self.get(chan);
            }
            return out;
        }
        pub fn get_field_struct_normalized(self: Self) FieldStructNormalized {
            var out = FieldStructNormalized{};
            inline for (CH_INFO.field_names, CH_INFO.field_values) |field, idx| {
                const chan = comptime idx_to_chan(idx);
                @field(out, field) = self.get_normalized(chan);
            }
            return out;
        }

        pub fn convert_complete(self: Self, comptime NEW_CHANNELS: type, comptime NEW_CHANNEL_PACKING: ChannelPacking(NEW_CHANNELS), comptime NEW_CHANNEL_ORDER: ChannelOrder) ColorAdvanced(NEW_CHANNELS, NEW_CHANNEL_PACKING, NEW_CHANNEL_ORDER, EXTRA) {
            if (comptime NEW_CHANNELS == CHANNELS and NEW_CHANNEL_ORDER == CHANNEL_ORDER) return self.convert_type(NEW_CHANNEL_PACKING);
            const New = ColorAdvanced(NEW_CHANNELS, NEW_CHANNEL_PACKING, NEW_CHANNEL_ORDER, EXTRA);
            var new_color = New{};
            inline for (CH_INFO.field_names, CH_INFO.field_values) |this_field, this_idx| {
                inline for (@typeInfo(NEW_CHANNELS).@"enum".field_names, @typeInfo(NEW_CHANNELS).@"enum".field_values) |new_field, new_idx| {
                    if (comptime std.mem.eql(u8, this_field, new_field)) {
                        const this_chan = comptime idx_to_chan(this_idx);
                        const new_chan = comptime New.idx_to_chan(new_idx);
                        new_color.set_normalized(new_chan, num_cast(self.get_normalized(this_chan), New.FloatType));
                    }
                }
            }
            return new_color;
        }
        pub fn convert_type(self: Self, comptime NEW_CHANNEL_PACKING: ChannelPacking(CHANNELS)) ColorAdvanced(CHANNELS, NEW_CHANNEL_PACKING, CHANNEL_ORDER, EXTRA) {
            const New = ColorAdvanced(CHANNELS, NEW_CHANNEL_PACKING, CHANNEL_ORDER, EXTRA);
            if (comptime NO_SIMD) {
                var out: New = .{};
                inline for (0..CHANNEL_COUNT) |c| {
                    const chan = idx_to_chan(c);
                    out.set_normalized(chan, num_cast(self.get_normalized(chan), New.FloatType));
                }
                return out;
            } else {
                const norm_color: New.FloatColor = self.get_float_norm_color_special(New.FloatType);
                return New.from_float_norm_color(norm_color);
            }
        }

        /// Linear interpolation on each channel
        pub fn lerp(self: Self, other: Self, percent: FloatType) Self {
            if (comptime NO_SIMD or IS_PACKED) {
                const self_float = self.get_float_color();
                const other_float = other.get_float_color();
                var out: Self = .{};
                inline for (0..CHANNEL_COUNT) |c| {
                    const chan = idx_to_chan(c);
                    out.set_float(chan, Math.lerp(self_float.get(chan), other_float.get(chan), percent));
                }
                return out;
            } else {
                const self_vec: FloatVec = @bitCast(self.get_float_color().raw);
                const other_vec: FloatVec = @bitCast(other.get_float_color().raw);
                const percent_vec: FloatVec = @splat(percent);
                const out_vec: FloatVec = Math.lerp(self_vec, other_vec, percent_vec);
                return Self.from_float_color(FloatColor{ .raw = @bitCast(out_vec) });
            }
        }
        /// A 'bilinear' interp on each channel using pre-computed constant, linear, and quadratic terms, first normalizing the fields
        ///
        /// Each channel takes only 2 fused-multiply-adds (FMA or @mulAdd())
        pub fn normalized_bilinear_interp_from_precomputed_terms(constant: Self, linear: Self, quadratic: Self, percent: FloatType) Self {
            var out = Self{};
            inline for (0..CHANNEL_COUNT) |c| {
                const chan = idx_to_chan(c);
                const cnst = constant.get_normalized(chan);
                const lin = linear.get_normalized(chan);
                const quad = quadratic.get_normalized(chan);
                const x = @mulAdd(FloatType, @mulAdd(FloatType, quad, percent, lin), percent, cnst);
                out.set_normalized(chan, x);
            }
            return out;
        }
        /// Compatibility wrapper for the previous name. Interpolates normalized channel values
        /// using the constant term (`self`), linear term, and quadratic term.
        pub fn bilinear_interp_from_terms(self: Self, linear: Self, quadratic: Self, percent: FloatType) Self {
            return Self.normalized_bilinear_interp_from_precomputed_terms(self, linear, quadratic, percent);
        }
        pub const PrecomputedConstLinearQuadratic = struct {
            cnst: FloatColor = .{},
            lin: FloatColor = .{},
            quad: FloatColor = .{},

            pub fn bilinear_interp_float(self: PrecomputedConstLinearQuadratic, percent: FloatType) FloatColor {
                if (comptime NO_SIMD or IS_PACKED) {
                    var out = FloatColor{};
                    inline for (0..CHANNEL_COUNT) |c| {
                        const chan = idx_to_chan(c);
                        const cnst = self.cnst.get(chan);
                        const lin = self.lin.get(chan);
                        const quad = self.quad.get(chan);
                        const x = @mulAdd(FloatType, @mulAdd(FloatType, quad, percent, lin), percent, cnst);
                        out.set(chan, x);
                    }
                    return out;
                } else {
                    const cnst_vec: FloatVec = @bitCast(self.cnst.raw);
                    const lin_vec: FloatVec = @bitCast(self.lin.raw);
                    const quad_vec: FloatVec = @bitCast(self.quad.raw);
                    const percent_vec: FloatVec = @splat(percent);
                    const out_vec: FloatVec = @mulAdd(FloatVec, @mulAdd(FloatVec, quad_vec, percent_vec, lin_vec), percent_vec, cnst_vec);
                    return FloatColor{ .raw = @bitCast(out_vec) };
                }
            }
            pub fn bilinear_interp(self: PrecomputedConstLinearQuadratic, percent: FloatType) Self {
                if (comptime NO_SIMD or IS_PACKED) {
                    var out = Self{};
                    inline for (0..CHANNEL_COUNT) |c| {
                        const chan = idx_to_chan(c);
                        const cnst = self.cnst.get(chan);
                        const lin = self.lin.get(chan);
                        const quad = self.quad.get(chan);
                        const x = @mulAdd(FloatType, @mulAdd(FloatType, quad, percent, lin), percent, cnst);
                        out.set(chan, num_cast(x, Self.ChannelType(chan)));
                    }
                    return out;
                } else {
                    const cnst_vec: FloatVec = @bitCast(self.cnst.raw);
                    const lin_vec: FloatVec = @bitCast(self.lin.raw);
                    const quad_vec: FloatVec = @bitCast(self.quad.raw);
                    const percent_vec: FloatVec = @splat(percent);
                    const out_vec: FloatVec = @mulAdd(FloatVec, @mulAdd(FloatVec, quad_vec, percent_vec, lin_vec), percent_vec, cnst_vec);
                    return Self.from_float_color(FloatColor{ .raw = @bitCast(out_vec) });
                }
            }
        };
        /// This pre-computes the expenive part of an approximate sRGB interpolation (gamma = 2.0)
        pub fn precompute_approximate_srgb_interp_components(self: Self, other: Self) PrecomputedConstLinearQuadratic {
            if (comptime NO_SIMD or IS_PACKED) {
                var out: PrecomputedConstLinearQuadratic = .{};
                inline for (0..CHANNEL_COUNT) |c| {
                    const chan = idx_to_chan(c);
                    const self_val = num_cast(self.get(chan), FloatType);
                    const other_val = num_cast(other.get(chan), FloatType);
                    const mid_val: FloatType = @sqrt(0.5 * ((self_val * self_val) + (other_val * other_val)));
                    out.cnst.set(chan, self_val);
                    out.lin.set(chan, (4.0 * mid_val) - (3.0 * self_val) - other_val);
                    out.quad.set(chan, (2.0 * self_val) - (4.0 * mid_val) + (2.0 * other_val));
                }
                return out;
            } else {
                const self_vec: FloatVec = @bitCast(self.get_float_color().raw);
                const other_vec: FloatVec = @bitCast(other.get_float_color().raw);
                const half_vec: FloatVec = @splat(0.5);
                const vec_4_0: FloatVec = @splat(4.0);
                const vec_3_0: FloatVec = @splat(3.0);
                const vec_2_0: FloatVec = @splat(2.0);
                const mid_vec: FloatVec = @sqrt(half_vec * ((self_vec * self_vec) + (other_vec * other_vec)));
                const lin_vec: FloatVec = (vec_4_0 * mid_vec) - (vec_3_0 * self_vec) - other_vec;
                const quad_vec: FloatVec = (vec_2_0 * self_vec) - (vec_4_0 * mid_vec) + (vec_2_0 * other_vec);
                return PrecomputedConstLinearQuadratic{
                    .cnst = FloatColor{ .raw = @bitCast(self_vec) },
                    .lin = FloatColor{ .raw = @bitCast(lin_vec) },
                    .quad = FloatColor{ .raw = @bitCast(quad_vec) },
                };
            }
        }
        /// This pre-computes the expenive part of a pre-multiplied alpha interp
        pub fn precompute_premultiplied_alpha_interp_components(self: Self, other: Self, comptime alpha_channel: ColorChannel) PrecomputedConstLinearQuadratic {
            const self_alpha = self.get_float(alpha_channel);
            const other_alpha = other.get_float(alpha_channel);
            const alpha_delta = other_alpha - self_alpha;
            if (comptime NO_SIMD or IS_PACKED) {
                var out: PrecomputedConstLinearQuadratic = .{};
                inline for (0..CHANNEL_COUNT) |c| {
                    const chan = idx_to_chan(c);
                    if (chan == alpha_channel) {
                        out.cnst.set(chan, self_alpha);
                        out.lin.set(chan, alpha_delta);
                        out.quad.set(chan, 0.0);
                    } else {
                        const self_val = self.get_float(chan);
                        const other_val = other.get_float(chan);
                        const color_delta = other_val - self_val;
                        out.cnst.set(chan, self_val * self_alpha);
                        out.lin.set(chan, (self_val * alpha_delta) + (color_delta * self_alpha));
                        out.quad.set(chan, color_delta * alpha_delta);
                    }
                }
                return out;
            } else {
                const self_alpha_vec: FloatVec = @splat(self_alpha);
                const alpha_delta_vec: FloatVec = @splat(alpha_delta);
                const self_vec: FloatVec = @bitCast(self.get_float_color().raw);
                const other_vec: FloatVec = @bitCast(other.get_float_color().raw);
                const color_delta_vec: FloatVec = other_vec - self_vec;
                const cnst_vec: FloatVec = self_vec * self_alpha_vec;
                const lin_vec: FloatVec = (self_vec * alpha_delta_vec) + (color_delta_vec * self_alpha_vec);
                const quad_vec: FloatVec = color_delta_vec * alpha_delta_vec;
                var out = PrecomputedConstLinearQuadratic{
                    .cnst = FloatColor{ .raw = @bitCast(cnst_vec) },
                    .lin = FloatColor{ .raw = @bitCast(lin_vec) },
                    .quad = FloatColor{ .raw = @bitCast(quad_vec) },
                };
                out.cnst.set(alpha_channel, self_alpha);
                out.lin.set(alpha_channel, alpha_delta);
                out.quad.set(alpha_channel, 0.0);
                return out;
            }
        }
        pub fn median_of_3_channels(self: Self, chan_a: ColorChannel, chan_b: ColorChannel, chan_c: ColorChannel) WideChannelType {
            return Math.median_of_3(WideChannelType, self.get_rt(chan_a), self.get_rt(chan_b), self.get_rt(chan_c));
        }
        /// returns `color.chan_b - color.chan_a`
        pub fn channel_delta(self: Self, chan_a: CHANNELS, chan_b: CHANNELS) WideChannelType {
            return self.get_rt(chan_b) - self.get_rt(chan_a);
        }
        /// Converts the color to tightly packed BGRA bytes, using the full 0-255 range.
        pub fn to_bgra_u8_raw(self: Self) [4]u8 {
            return [4]u8{
                if (comptime has_channel("B")) Math.normalized_float_to_int(self.get_normalized(.B), u8) else 255,
                if (comptime has_channel("G")) Math.normalized_float_to_int(self.get_normalized(.G), u8) else 255,
                if (comptime has_channel("R")) Math.normalized_float_to_int(self.get_normalized(.R), u8) else 255,
                if (comptime has_channel("A")) Math.normalized_float_to_int(self.get_normalized(.A), u8) else 255,
            };
        }

        // ------------------------------------------------------------------
        // Channel requirements and validation helpers
        // ------------------------------------------------------------------

        /// Compile-time assertion that this color type has a channel with `name`.
        pub inline fn require_channel(comptime name: []const u8) void {
            ct_assert_with_reason(has_channel(name), @src(), "color type `{s}` does not have a `{s}` channel", .{ @typeName(Self), name });
        }
        /// Compile-time assertion that this color type has every channel in `names`.
        pub inline fn require_channels(comptime names: []const []const u8) void {
            inline for (names) |name| require_channel(name);
        }
        pub inline fn require_rgb() void {
            require_channels(&.{ "R", "G", "B" });
        }
        pub inline fn require_rgba() void {
            require_channels(&.{ "R", "G", "B", "A" });
        }

        fn channel_lane_index(comptime chan: ColorChannel) usize {
            return switch (comptime CHANNEL_ORDER) {
                .ENUM_VAL_ORDER_IS_ADDRESS_ORDER => @intCast(@backingInt(chan)),
                .ENUM_VAL_ORDER_IS_REVERSE_ADDRESS_ORDER => @intCast(CHANNEL_COUNT_MINUS_ONE - @backingInt(chan)),
                .ENUM_VAL_ORDER_IS_HOST_ENDIAN_LSB_TO_MSB_ORDER => switch (NATIVE_ENDIAN) {
                    .little => @intCast(@backingInt(chan)),
                    .big => @intCast(CHANNEL_COUNT_MINUS_ONE - @backingInt(chan)),
                },
                .ENUM_VAL_ORDER_IS_HOST_ENDIAN_MSB_TO_LSB_ORDER => switch (NATIVE_ENDIAN) {
                    .little => @intCast(CHANNEL_COUNT_MINUS_ONE - @backingInt(chan)),
                    .big => @intCast(@backingInt(chan)),
                },
            };
        }
        fn lanes_for_channels(comptime names: []const []const u8) @Vector(CHANNEL_COUNT, bool) {
            var mask: @Vector(CHANNEL_COUNT, bool) = @splat(false);
            inline for (names) |name| {
                inline for (0..CHANNEL_COUNT) |i| {
                    const chan = idx_to_chan(i);
                    if (comptime std.mem.eql(u8, @tagName(chan), name)) {
                        mask[comptime channel_lane_index(chan)] = true;
                    }
                }
            }
            return mask;
        }
        fn lanes_for_channels_enum(comptime chans: []const ColorChannel) @Vector(CHANNEL_COUNT, bool) {
            var mask: @Vector(CHANNEL_COUNT, bool) = @splat(false);
            inline for (chans) |chan| {
                mask[comptime channel_lane_index(chan)] = true;
            }
            return mask;
        }
        fn normalized_vec(self: Self) FloatVec {
            return @bitCast(self.get_float_norm_color().raw);
        }
        fn from_normalized_vec(vec: FloatVec) Self {
            return Self.from_float_norm_color(FloatColor{ .raw = @bitCast(vec) });
        }
        fn raw_float_vec(self: Self) FloatVec {
            return @bitCast(self.get_float_color().raw);
        }
        fn from_raw_float_vec(vec: FloatVec) Self {
            return Self.from_float_color(FloatColor{ .raw = @bitCast(vec) });
        }
        fn luminance_weights_vec() FloatVec {
            var weights: FloatVec = @splat(0);
            weights[comptime channel_lane_index(.R)] = 0.2126;
            weights[comptime channel_lane_index(.G)] = 0.7152;
            weights[comptime channel_lane_index(.B)] = 0.0722;
            return weights;
        }

        // ------------------------------------------------------------------
        // HSL / HSV
        // ------------------------------------------------------------------

        /// Hue in degrees `[0, 360)`, saturation and lightness in `[0, 1]`.
        pub const HSL = struct {
            h: FloatType = 0,
            s: FloatType = 0,
            l: FloatType = 0,
        };
        /// Hue in degrees `[0, 360)`, saturation and value in `[0, 1]`.
        pub const HSV = struct {
            h: FloatType = 0,
            s: FloatType = 0,
            v: FloatType = 0,
        };

        inline fn wrap_hue(hue: FloatType) FloatType {
            var h = hue;
            while (h < 0) h += 360;
            while (h >= 360) h -= 360;
            return h;
        }
        fn hue_from_rgb(r: FloatType, g: FloatType, b: FloatType, max_c: FloatType, delta: FloatType) FloatType {
            if (delta == 0) return 0;
            var hue = if (max_c == r)
                (g - b) / delta
            else if (max_c == g)
                (b - r) / delta + 2
            else
                (r - g) / delta + 4;
            if (hue < 0) hue += 6;
            if (hue >= 6) hue -= 6;
            return hue * 60;
        }
        fn rgb_to_hsl(r: FloatType, g: FloatType, b: FloatType) HSL {
            const max_c = @max(r, @max(g, b));
            const min_c = @min(r, @min(g, b));
            const delta = max_c - min_c;
            const l = (max_c + min_c) * 0.5;
            const denom = 1 - @abs(2 * l - 1);
            const s = if (delta == 0 or denom <= 0) 0 else delta / denom;
            return .{ .h = hue_from_rgb(r, g, b, max_c, delta), .s = Math.clamp_0_to_1(s), .l = Math.clamp_0_to_1(l) };
        }
        fn hsl_to_rgb(hsl: HSL) [3]FloatType {
            const h = wrap_hue(hsl.h);
            const s = Math.clamp_0_to_1(hsl.s);
            const l = Math.clamp_0_to_1(hsl.l);
            const c = (1 - @abs(2 * l - 1)) * s;
            const hp = h / 60;
            const sector: u8 = @intFromFloat(@floor(hp));
            const hp_mod_2 = hp - 2 * @floor(hp / 2);
            const x = c * (1 - @abs(hp_mod_2 - 1));
            const m = l - c * 0.5;
            const rgb = switch (sector) {
                0 => [3]FloatType{ c, x, 0 },
                1 => [3]FloatType{ x, c, 0 },
                2 => [3]FloatType{ 0, c, x },
                3 => [3]FloatType{ 0, x, c },
                4 => [3]FloatType{ x, 0, c },
                else => [3]FloatType{ c, 0, x },
            };
            return .{ Math.clamp_0_to_1(rgb[0] + m), Math.clamp_0_to_1(rgb[1] + m), Math.clamp_0_to_1(rgb[2] + m) };
        }
        fn rgb_to_hsv(r: FloatType, g: FloatType, b: FloatType) HSV {
            const max_c = @max(r, @max(g, b));
            const min_c = @min(r, @min(g, b));
            const delta = max_c - min_c;
            const s = if (max_c <= 0) 0 else delta / max_c;
            return .{ .h = hue_from_rgb(r, g, b, max_c, delta), .s = Math.clamp_0_to_1(s), .v = Math.clamp_0_to_1(max_c) };
        }
        fn hsv_to_rgb(hsv: HSV) [3]FloatType {
            const h = wrap_hue(hsv.h);
            const s = Math.clamp_0_to_1(hsv.s);
            const v = Math.clamp_0_to_1(hsv.v);
            const c = v * s;
            const hp = h / 60;
            const sector: u8 = @intFromFloat(@floor(hp));
            const hp_mod_2 = hp - 2 * @floor(hp / 2);
            const x = c * (1 - @abs(hp_mod_2 - 1));
            const m = v - c;
            const rgb = switch (sector) {
                0 => [3]FloatType{ c, x, 0 },
                1 => [3]FloatType{ x, c, 0 },
                2 => [3]FloatType{ 0, c, x },
                3 => [3]FloatType{ 0, x, c },
                4 => [3]FloatType{ x, 0, c },
                else => [3]FloatType{ c, 0, x },
            };
            return .{ Math.clamp_0_to_1(rgb[0] + m), Math.clamp_0_to_1(rgb[1] + m), Math.clamp_0_to_1(rgb[2] + m) };
        }

        pub fn to_hsl(self: Self) HSL {
            require_rgb();
            return rgb_to_hsl(self.get_normalized(.R), self.get_normalized(.G), self.get_normalized(.B));
        }
        pub fn to_hsv(self: Self) HSV {
            require_rgb();
            return rgb_to_hsv(self.get_normalized(.R), self.get_normalized(.G), self.get_normalized(.B));
        }
        /// Replaces the RGB channels with the given HSL value, preserving all other channels.
        pub fn with_hsl(self: Self, hsl: HSL) Self {
            require_rgb();
            const rgb = hsl_to_rgb(hsl);
            var out = self;
            out.set_normalized(.R, rgb[0]);
            out.set_normalized(.G, rgb[1]);
            out.set_normalized(.B, rgb[2]);
            return out;
        }
        /// Replaces the RGB channels with the given HSV value, preserving all other channels.
        pub fn with_hsv(self: Self, hsv: HSV) Self {
            require_rgb();
            const rgb = hsv_to_rgb(hsv);
            var out = self;
            out.set_normalized(.R, rgb[0]);
            out.set_normalized(.G, rgb[1]);
            out.set_normalized(.B, rgb[2]);
            return out;
        }
        /// Creates an opaque color from HSL. If the color has an alpha channel it is set to 1.
        pub fn from_hsl(hsl: HSL) Self {
            require_rgb();
            var out = Self{};
            const rgb = hsl_to_rgb(hsl);
            out.set_normalized(.R, rgb[0]);
            out.set_normalized(.G, rgb[1]);
            out.set_normalized(.B, rgb[2]);
            if (comptime has_channel("A")) out.set_normalized(.A, 1);
            return out;
        }
        /// Creates a color from HSL and an explicit alpha value.
        pub fn from_hsla(hsl: HSL, alpha: FloatType) Self {
            require_rgba();
            var out = Self.from_hsl(hsl);
            out.set_normalized(.A, Math.clamp_0_to_1(alpha));
            return out;
        }
        /// Creates an opaque color from HSV. If the color has an alpha channel it is set to 1.
        pub fn from_hsv(hsv: HSV) Self {
            require_rgb();
            var out = Self{};
            const rgb = hsv_to_rgb(hsv);
            out.set_normalized(.R, rgb[0]);
            out.set_normalized(.G, rgb[1]);
            out.set_normalized(.B, rgb[2]);
            if (comptime has_channel("A")) out.set_normalized(.A, 1);
            return out;
        }
        /// Creates a color from HSV and an explicit alpha value.
        pub fn from_hsva(hsv: HSV, alpha: FloatType) Self {
            require_rgba();
            var out = Self.from_hsv(hsv);
            out.set_normalized(.A, Math.clamp_0_to_1(alpha));
            return out;
        }
        pub fn with_hue(self: Self, hue: FloatType) Self {
            var hsl = self.to_hsl();
            hsl.h = wrap_hue(hue);
            return self.with_hsl(hsl);
        }
        pub fn with_saturation(self: Self, saturation: FloatType) Self {
            var hsl = self.to_hsl();
            hsl.s = Math.clamp_0_to_1(saturation);
            return self.with_hsl(hsl);
        }
        pub fn with_lightness(self: Self, lightness: FloatType) Self {
            var hsl = self.to_hsl();
            hsl.l = Math.clamp_0_to_1(lightness);
            return self.with_hsl(hsl);
        }
        pub fn with_value(self: Self, value: FloatType) Self {
            var hsv = self.to_hsv();
            hsv.v = Math.clamp_0_to_1(value);
            return self.with_hsv(hsv);
        }
        pub fn rotate_hue(self: Self, degrees: FloatType) Self {
            var hsl = self.to_hsl();
            hsl.h = wrap_hue(hsl.h + degrees);
            return self.with_hsl(hsl);
        }
        pub fn lighten(self: Self, amount: FloatType) Self {
            var hsl = self.to_hsl();
            hsl.l = Math.clamp_0_to_1(hsl.l + amount);
            return self.with_hsl(hsl);
        }
        pub fn darken(self: Self, amount: FloatType) Self {
            var hsl = self.to_hsl();
            hsl.l = Math.clamp_0_to_1(hsl.l - amount);
            return self.with_hsl(hsl);
        }
        pub fn saturate(self: Self, amount: FloatType) Self {
            var hsl = self.to_hsl();
            hsl.s = Math.clamp_0_to_1(hsl.s + amount);
            return self.with_hsl(hsl);
        }
        pub fn desaturate(self: Self, amount: FloatType) Self {
            var hsl = self.to_hsl();
            hsl.s = Math.clamp_0_to_1(hsl.s - amount);
            return self.with_hsl(hsl);
        }

        // ------------------------------------------------------------------
        // Blending / compositing
        // ------------------------------------------------------------------

        fn soft_light_d(base: FloatType) FloatType {
            if (base <= 0.25) return ((16 * base - 12) * base + 4) * base;
            return @sqrt(base);
        }
        fn blend_component(mode: BlendMode, base: FloatType, src: FloatType) FloatType {
            const result: FloatType = switch (mode) {
                .normal => src,
                .multiply => base * src,
                .screen => 1 - (1 - base) * (1 - src),
                .overlay => if (base <= 0.5) 2 * base * src else 1 - 2 * (1 - base) * (1 - src),
                .darken => @min(base, src),
                .lighten => @max(base, src),
                .color_dodge => if (src >= 1) 1 else @min(1, base / (1 - src)),
                .color_burn => if (src <= 0) 0 else 1 - @min(1, (1 - base) / src),
                .hard_light => if (src <= 0.5) 2 * base * src else 1 - 2 * (1 - base) * (1 - src),
                .soft_light => if (src <= 0.5)
                    base - (1 - 2 * src) * base * (1 - base)
                else
                    base + (2 * src - 1) * (soft_light_d(base) - base),
                .difference => @abs(base - src),
                .exclusion => base + src - 2 * base * src,
                .add => base + src,
                .subtract => base - src,
            };
            return Math.clamp_0_to_1(result);
        }
        fn blend_component_vec(mode: BlendMode, base: FloatVec, src: FloatVec) FloatVec {
            const zero: FloatVec = @splat(0);
            const one: FloatVec = @splat(1);
            const half: FloatVec = @splat(0.5);
            const quarter: FloatVec = @splat(0.25);
            const two: FloatVec = @splat(2);
            const sixteen: FloatVec = @splat(16);
            const twelve: FloatVec = @splat(12);
            const four: FloatVec = @splat(4);
            const soft_d = @select(FloatType, base <= quarter, ((sixteen * base - twelve) * base + four) * base, @sqrt(base));
            const result: FloatVec = switch (mode) {
                .normal => src,
                .multiply => base * src,
                .screen => one - (one - base) * (one - src),
                .overlay => @select(FloatType, base <= half, two * base * src, one - two * (one - base) * (one - src)),
                .darken => @min(base, src),
                .lighten => @max(base, src),
                .color_dodge => @select(FloatType, src >= one, one, @min(one, base / (one - src))),
                .color_burn => @select(FloatType, src <= zero, zero, one - @min(one, (one - base) / src)),
                .hard_light => @select(FloatType, src <= half, two * base * src, one - two * (one - base) * (one - src)),
                .soft_light => @select(FloatType, src <= half, base - (one - two * src) * base * (one - base), base + (two * src - one) * (soft_d - base)),
                .difference => @abs(base - src),
                .exclusion => base + src - two * base * src,
                .add => base + src,
                .subtract => base - src,
            };
            return @min(@max(result, zero), one);
        }
        /// Blends the RGB channels of `self` (base) and `other` (blend source).
        /// Other channels, including alpha, are copied from `self`.
        pub fn blend(self: Self, other: Self, mode: BlendMode) Self {
            require_rgb();
            if (comptime NO_SIMD or IS_PACKED) {
                var out = self;
                out.set_normalized(.R, blend_component(mode, self.get_normalized(.R), other.get_normalized(.R)));
                out.set_normalized(.G, blend_component(mode, self.get_normalized(.G), other.get_normalized(.G)));
                out.set_normalized(.B, blend_component(mode, self.get_normalized(.B), other.get_normalized(.B)));
                return out;
            } else {
                const base = self.normalized_vec();
                const src = other.normalized_vec();
                const blended = blend_component_vec(mode, base, src);
                const result = @select(FloatType, comptime lanes_for_channels(&.{ "R", "G", "B" }), blended, base);
                return Self.from_normalized_vec(result);
            }
        }
        /// Source-over alpha compositing of `source` onto `self` (destination).
        /// The RGB blend function `mode` is applied before alpha compositing.
        pub fn blend_over(self: Self, source: Self, mode: BlendMode) Self {
            require_rgba();
            const dst_a = self.get_normalized(.A);
            const src_a = source.get_normalized(.A);
            const out_a = src_a + dst_a * (1 - src_a);
            if (comptime NO_SIMD or IS_PACKED) {
                var out = self;
                inline for ([_]ColorChannel{ .R, .G, .B }) |chan| {
                    const base = self.get_normalized(chan);
                    const blended = blend_component(mode, base, source.get_normalized(chan));
                    const premul = blended * src_a + base * dst_a * (1 - src_a);
                    out.set_normalized(chan, if (out_a <= 0) 0 else Math.clamp_0_to_1(premul / out_a));
                }
                out.set_normalized(.A, Math.clamp_0_to_1(out_a));
                return out;
            } else {
                const base = self.normalized_vec();
                const src = source.normalized_vec();
                const blended = blend_component_vec(mode, base, src);
                const src_a_vec: FloatVec = @splat(src_a);
                const dst_a_vec: FloatVec = @splat(dst_a);
                const premul = blended * src_a_vec + base * dst_a_vec * (@as(FloatVec, @splat(1)) - src_a_vec);
                const normalized = @select(FloatType, @as(@Vector(CHANNEL_COUNT, bool), @splat(out_a > 0)), premul / @as(FloatVec, @splat(out_a)), @as(FloatVec, @splat(0)));
                const result = @select(FloatType, comptime lanes_for_channels(&.{ "R", "G", "B" }), normalized, base);
                var out = Self.from_normalized_vec(result);
                out.set_normalized(.A, Math.clamp_0_to_1(out_a));
                return out;
            }
        }
        /// Returns `self` with its non-alpha channels multiplied by alpha.
        pub fn premultiply_alpha(self: Self) Self {
            require_channel("A");
            const alpha = self.get_normalized(.A);
            if (comptime NO_SIMD or IS_PACKED) {
                var out = self;
                inline for (0..CHANNEL_COUNT) |i| {
                    const chan = idx_to_chan(i);
                    if (comptime !std.mem.eql(u8, @tagName(chan), "A")) {
                        out.set_normalized(chan, self.get_normalized(chan) * alpha);
                    }
                }
                return out;
            } else {
                const vec = self.normalized_vec();
                const alpha_vec: FloatVec = @splat(alpha);
                const result = @select(FloatType, comptime lanes_for_channels(&.{"A"}), vec, vec * alpha_vec);
                return Self.from_normalized_vec(result);
            }
        }
        /// Divides the non-alpha channels by alpha, undoing premultiplied alpha.
        pub fn unpremultiply_alpha(self: Self) Self {
            require_channel("A");
            const alpha = self.get_normalized(.A);
            if (comptime NO_SIMD or IS_PACKED) {
                var out = self;
                inline for (0..CHANNEL_COUNT) |i| {
                    const chan = idx_to_chan(i);
                    if (comptime !std.mem.eql(u8, @tagName(chan), "A")) {
                        out.set_normalized(chan, if (alpha <= 0) 0 else self.get_normalized(chan) / alpha);
                    }
                }
                return out;
            } else {
                const vec = self.normalized_vec();
                const inverse: FloatVec = @splat(if (alpha <= 0) 0 else 1 / alpha);
                const result = @select(FloatType, comptime lanes_for_channels(&.{"A"}), vec, vec * inverse);
                return Self.from_normalized_vec(result);
            }
        }

        // ------------------------------------------------------------------
        // Alpha / opacity
        // ------------------------------------------------------------------

        pub inline fn get_alpha(self: Self) FloatType {
            require_channel("A");
            return self.get_normalized(.A);
        }
        pub fn with_alpha(self: Self, alpha: FloatType) Self {
            require_channel("A");
            var out = self;
            out.set_normalized(.A, Math.clamp_0_to_1(alpha));
            return out;
        }
        pub fn is_opaque(self: Self) bool {
            if (comptime has_channel("A")) return self.get_normalized(.A) >= 1;
            return true;
        }
        pub fn is_transparent(self: Self) bool {
            if (comptime has_channel("A")) return self.get_normalized(.A) <= 0;
            return false;
        }

        // ------------------------------------------------------------------
        // Luminance, grayscale, gamma, and contrast
        // ------------------------------------------------------------------

        /// Rec. 709 luminance in the color's current (encoded) value space.
        pub fn luminance(self: Self) FloatType {
            require_rgb();
            if (comptime NO_SIMD or IS_PACKED) {
                return 0.2126 * self.get_normalized(.R) +
                    0.7152 * self.get_normalized(.G) +
                    0.0722 * self.get_normalized(.B);
            } else {
                return @reduce(.Add, self.normalized_vec() * luminance_weights_vec());
            }
        }
        fn srgb_to_linear_component(value: FloatType) FloatType {
            if (value <= 0.04045) return value / 12.92;
            const base = @max((value + 0.055) / 1.055, 0);
            return @exp2(@log2(base) * 2.4);
        }
        fn linear_to_srgb_component(value: FloatType) FloatType {
            if (value <= 0.0031308) return value * 12.92;
            const base = @max(value, 0);
            return 1.055 * @exp2(@log2(base) * (1.0 / 2.4)) - 0.055;
        }
        fn srgb_to_linear_vec(vec: FloatVec) FloatVec {
            const linear = vec / @as(FloatVec, @splat(12.92));
            const curved_input = @max((vec + @as(FloatVec, @splat(0.055))) / @as(FloatVec, @splat(1.055)), @as(FloatVec, @splat(0)));
            const curved = @exp2(@log2(curved_input) * @as(FloatVec, @splat(2.4)));
            return @select(FloatType, vec <= @as(FloatVec, @splat(0.04045)), linear, curved);
        }
        fn linear_to_srgb_vec(vec: FloatVec) FloatVec {
            const linear = vec * @as(FloatVec, @splat(12.92));
            const curved_input = @max(vec, @as(FloatVec, @splat(0)));
            const curved = @as(FloatVec, @splat(1.055)) * @exp2(@log2(curved_input) * @as(FloatVec, @splat(1.0 / 2.4))) - @as(FloatVec, @splat(0.055));
            return @select(FloatType, vec <= @as(FloatVec, @splat(0.0031308)), linear, curved);
        }
        fn gamma_vec(vec: FloatVec, exponent: FloatType) FloatVec {
            const input = @max(vec, @as(FloatVec, @splat(0)));
            const curved = @exp2(@log2(input) * @as(FloatVec, @splat(exponent)));
            return @select(FloatType, vec <= @as(FloatVec, @splat(0)), @as(FloatVec, @splat(0)), curved);
        }
        /// Converts the RGB channels from sRGB to linear light.
        pub fn to_linear(self: Self) Self {
            require_rgb();
            if (comptime NO_SIMD or IS_PACKED) {
                var out = self;
                out.set_normalized(.R, srgb_to_linear_component(self.get_normalized(.R)));
                out.set_normalized(.G, srgb_to_linear_component(self.get_normalized(.G)));
                out.set_normalized(.B, srgb_to_linear_component(self.get_normalized(.B)));
                return out;
            } else {
                const vec = self.normalized_vec();
                return Self.from_normalized_vec(@select(FloatType, comptime lanes_for_channels(&.{ "R", "G", "B" }), srgb_to_linear_vec(vec), vec));
            }
        }
        /// Converts the RGB channels from linear light to sRGB.
        pub fn to_srgb(self: Self) Self {
            require_rgb();
            if (comptime NO_SIMD or IS_PACKED) {
                var out = self;
                out.set_normalized(.R, linear_to_srgb_component(self.get_normalized(.R)));
                out.set_normalized(.G, linear_to_srgb_component(self.get_normalized(.G)));
                out.set_normalized(.B, linear_to_srgb_component(self.get_normalized(.B)));
                return out;
            } else {
                const vec = self.normalized_vec();
                return Self.from_normalized_vec(@select(FloatType, comptime lanes_for_channels(&.{ "R", "G", "B" }), linear_to_srgb_vec(vec), vec));
            }
        }
        /// Applies a standard display-gamma correction to the RGB channels.
        pub fn adjust_gamma(self: Self, gamma: FloatType) Self {
            require_rgb();
            const exponent = 1 / gamma;
            if (comptime NO_SIMD or IS_PACKED) {
                var out = self;
                inline for ([_]ColorChannel{ .R, .G, .B }) |chan| {
                    const value = self.get_normalized(chan);
                    out.set_normalized(chan, if (value <= 0) 0 else @exp2(@log2(value) * exponent));
                }
                return out;
            } else {
                const vec = self.normalized_vec();
                return Self.from_normalized_vec(@select(FloatType, comptime lanes_for_channels(&.{ "R", "G", "B" }), gamma_vec(vec, exponent), vec));
            }
        }
        /// WCAG relative luminance, calculated from linearized sRGB channels.
        pub fn relative_luminance(self: Self) FloatType {
            require_rgb();
            if (comptime NO_SIMD or IS_PACKED) {
                return 0.2126 * srgb_to_linear_component(self.get_normalized(.R)) +
                    0.7152 * srgb_to_linear_component(self.get_normalized(.G)) +
                    0.0722 * srgb_to_linear_component(self.get_normalized(.B));
            } else {
                return @reduce(.Add, srgb_to_linear_vec(self.normalized_vec()) * luminance_weights_vec());
            }
        }
        /// WCAG contrast ratio between two colors, from 1 to 21.
        pub fn contrast_ratio(self: Self, other: Self) FloatType {
            const a = self.relative_luminance();
            const b = other.relative_luminance();
            const lighter = @max(a, b);
            const darker = @min(a, b);
            return (lighter + 0.05) / (darker + 0.05);
        }
        /// Replaces the RGB channels with their perceived luminance.
        pub fn to_grayscale(self: Self) Self {
            const l = self.luminance();
            if (comptime NO_SIMD or IS_PACKED) {
                var out = self;
                out.set_normalized(.R, l);
                out.set_normalized(.G, l);
                out.set_normalized(.B, l);
                return out;
            } else {
                const vec = self.normalized_vec();
                const result = @select(FloatType, comptime lanes_for_channels(&.{ "R", "G", "B" }), @as(FloatVec, @splat(l)), vec);
                return Self.from_normalized_vec(result);
            }
        }

        // ------------------------------------------------------------------
        // General manipulation helpers
        // ------------------------------------------------------------------

        /// Clamps every channel to its normalized `[0, 1]` range.
        pub fn clamped(self: Self) Self {
            if (comptime NO_SIMD or IS_PACKED) {
                var out = self;
                inline for (0..CHANNEL_COUNT) |i| {
                    const chan = idx_to_chan(i);
                    out.set_normalized(chan, Math.clamp_0_to_1(self.get_normalized(chan)));
                }
                return out;
            } else {
                const vec = self.normalized_vec();
                return Self.from_normalized_vec(@min(@max(vec, @as(FloatVec, @splat(0))), @as(FloatVec, @splat(1))));
            }
        }
        /// Inverts every channel in normalized space.
        pub fn invert(self: Self) Self {
            if (comptime NO_SIMD or IS_PACKED) {
                var out = self;
                inline for (0..CHANNEL_COUNT) |i| {
                    const chan = idx_to_chan(i);
                    out.set_normalized(chan, 1 - self.get_normalized(chan));
                }
                return out;
            } else {
                return Self.from_normalized_vec(@as(FloatVec, @splat(1)) - self.normalized_vec());
            }
        }
        /// Inverts only the RGB channels, preserving alpha and any other channels.
        pub fn invert_rgb(self: Self) Self {
            require_rgb();
            if (comptime NO_SIMD or IS_PACKED) {
                var out = self;
                inline for ([_]ColorChannel{ .R, .G, .B }) |chan| {
                    out.set_normalized(chan, 1 - self.get_normalized(chan));
                }
                return out;
            } else {
                const vec = self.normalized_vec();
                return Self.from_normalized_vec(@select(FloatType, comptime lanes_for_channels(&.{ "R", "G", "B" }), @as(FloatVec, @splat(1)) - vec, vec));
            }
        }

        // ------------------------------------------------------------------
        // Interpolation
        // ------------------------------------------------------------------

        /// Bilinear interpolation from four corner colors. `tx`/`ty` are
        /// horizontal/vertical percentages across the 2x2 block.
        pub fn bilinear_interp(top_left: Self, top_right: Self, bottom_left: Self, bottom_right: Self, percent_x: FloatType, percent_y: FloatType) Self {
            const top = top_left.lerp(top_right, percent_x);
            const bottom = bottom_left.lerp(bottom_right, percent_x);
            return top.lerp(bottom, percent_y);
        }
        /// Barycentric interpolation of three colors. The weights are not
        /// normalized automatically.
        pub fn barycentric_interp(a: Self, b: Self, c: Self, weight_a: FloatType, weight_b: FloatType, weight_c: FloatType) Self {
            if (comptime NO_SIMD or IS_PACKED) {
                var out = Self{};
                inline for (0..CHANNEL_COUNT) |i| {
                    const chan = idx_to_chan(i);
                    out.set_float(chan, a.get_float(chan) * weight_a + b.get_float(chan) * weight_b + c.get_float(chan) * weight_c);
                }
                return out;
            } else {
                const result = a.raw_float_vec() * @as(FloatVec, @splat(weight_a)) +
                    b.raw_float_vec() * @as(FloatVec, @splat(weight_b)) +
                    c.raw_float_vec() * @as(FloatVec, @splat(weight_c));
                return Self.from_raw_float_vec(result);
            }
        }
        /// Smoothstep interpolation between `self` and `other`.
        pub fn smooth_lerp(self: Self, other: Self, percent: FloatType) Self {
            const t = Math.clamp_0_to_1(percent);
            return self.lerp(other, t * t * (3 - 2 * t));
        }

        pub const BoolVec = @Vector(CHANNEL_COUNT, bool);

        const BinaryOp = enum {
            add,
            subtract,
            multiply,
            divide,
        };
        const ScalarOp = enum {
            add,
            subtract,
            subtract_from,
            multiply,
            divide,
            divide_inverse,
        };
        const CompareOp = enum {
            greater_than,
            less_than,
            greater_than_or_equal,
            less_than_or_equal,
            equal,
            not_equal,
        };

        inline fn apply_binary_op(comptime op: BinaryOp, a: anytype, b: @TypeOf(a)) @TypeOf(a) {
            return switch (op) {
                .add => a + b,
                .subtract => a - b,
                .multiply => a * b,
                .divide => a / b,
            };
        }
        inline fn apply_scalar_op(comptime op: ScalarOp, a: anytype, b: @TypeOf(a)) @TypeOf(a) {
            return switch (op) {
                .add => a + b,
                .subtract => a - b,
                .subtract_from => b - a,
                .multiply => a * b,
                .divide => a / b,
                .divide_inverse => b / a,
            };
        }
        inline fn compare_values(comptime op: CompareOp, a: anytype, b: @TypeOf(a)) bool {
            return switch (op) {
                .greater_than => a > b,
                .less_than => a < b,
                .greater_than_or_equal => a >= b,
                .less_than_or_equal => a <= b,
                .equal => a == b,
                .not_equal => a != b,
            };
        }

        fn apply_binary(self: Self, other: Self, comptime op: BinaryOp) Self {
            if (comptime IS_PACKED) {
                var out = Self{};
                inline for (0..CHANNEL_COUNT) |c| {
                    const chan = idx_to_chan(c);
                    const a: FloatType = self.get_float(chan);
                    const b: FloatType = other.get_float(chan);
                    out.set_float(chan, apply_binary_op(op, a, b));
                }
                return out;
            }
            const a = self.get_work_color();
            const b = other.get_work_color();
            if (comptime NO_SIMD) {
                var out = Self{};
                inline for (0..CHANNEL_COUNT) |c| {
                    const chan = idx_to_chan(c);
                    const result = apply_binary_op(op, a.get(chan), b.get(chan));
                    out.set(chan, num_cast(result, ChannelType(chan)));
                }
                return out;
            } else {
                const a_vec: WorkVec = @bitCast(a.raw);
                const b_vec: WorkVec = @bitCast(b.raw);
                const result_vec = apply_binary_op(op, a_vec, b_vec);
                return Self.from_work_color(WorkColor{ .raw = @bitCast(result_vec) });
            }
        }
        fn apply_scalar(self: Self, val: WideChannelType, comptime op: ScalarOp) Self {
            if (comptime IS_PACKED) {
                var out = Self{};
                inline for (0..CHANNEL_COUNT) |c| {
                    const chan = idx_to_chan(c);
                    const a: FloatType = self.get_float(chan);
                    const b: FloatType = num_cast(val, FloatType);
                    out.set_float(chan, apply_scalar_op(op, a, b));
                }
                return out;
            }
            const a = self.get_work_color();
            const b: WorkType = num_cast(val, WorkType);
            if (comptime NO_SIMD) {
                var out = Self{};
                inline for (0..CHANNEL_COUNT) |c| {
                    const chan = idx_to_chan(c);
                    const result = apply_scalar_op(op, a.get(chan), b);
                    out.set(chan, num_cast(result, ChannelType(chan)));
                }
                return out;
            } else {
                const a_vec: WorkVec = @bitCast(a.raw);
                const b_vec: WorkVec = @splat(b);
                const result_vec = apply_scalar_op(op, a_vec, b_vec);
                return Self.from_work_color(WorkColor{ .raw = @bitCast(result_vec) });
            }
        }
        fn apply_negate(self: Self) Self {
            if (comptime IS_PACKED) {
                var out = Self{};
                inline for (0..CHANNEL_COUNT) |c| {
                    const chan = idx_to_chan(c);
                    out.set_float(chan, -self.get_float(chan));
                }
                return out;
            }
            const a = self.get_work_color();
            if (comptime NO_SIMD) {
                var out = Self{};
                inline for (0..CHANNEL_COUNT) |c| {
                    const chan = idx_to_chan(c);
                    out.set(chan, num_cast(-a.get(chan), ChannelType(chan)));
                }
                return out;
            } else {
                const a_vec: WorkVec = @bitCast(a.raw);
                return Self.from_work_color(WorkColor{ .raw = @bitCast(-a_vec) });
            }
        }
        fn compare_color(self: Self, other: Self, comptime op: CompareOp) BoolVec {
            var out: BoolVec = undefined;
            inline for (0..CHANNEL_COUNT) |c| {
                const chan = idx_to_chan(c);
                out[c] = compare_values(op, self.get(chan), other.get(chan));
            }
            return out;
        }
        fn compare_scalar(self: Self, val: WideChannelType, comptime op: CompareOp) BoolVec {
            var out: BoolVec = undefined;
            inline for (0..CHANNEL_COUNT) |c| {
                const chan = idx_to_chan(c);
                out[c] = compare_values(op, self.get_wide(chan), val);
            }
            return out;
        }

        /// Adds each channel to the matching channel of the other color
        pub fn add(self: Self, other: Self) Self {
            return self.apply_binary(other, .add);
        }
        /// Adds value to each channel
        pub fn add_scalar(self: Self, val: WideChannelType) Self {
            return self.apply_scalar(val, .add);
        }
        /// Subtracts each channel by the matching channel of the other color
        pub fn subtract(self: Self, other: Self) Self {
            return self.apply_binary(other, .subtract);
        }
        /// Subtracts value from each channel (chan = chan - val)
        pub fn subtract_scalar(self: Self, val: WideChannelType) Self {
            return self.apply_scalar(val, .subtract);
        }
        /// Subtract channel value from scalar value (chan = val - chan)
        pub fn subtract_from_scalar(self: Self, val: WideChannelType) Self {
            return self.apply_scalar(val, .subtract_from);
        }
        /// Multiplies each channel by the matching channel of the other color
        pub fn multiply(self: Self, other: Self) Self {
            return self.apply_binary(other, .multiply);
        }
        /// Multiplies each channel by value
        pub fn multiply_scalar(self: Self, val: WideChannelType) Self {
            return self.apply_scalar(val, .multiply);
        }
        /// Divides each channel by the matching channel of the other color
        pub fn divide(self: Self, other: Self) Self {
            return self.apply_binary(other, .divide);
        }
        /// Divides each channel by value (chan = chan / val)
        pub fn divide_scalar(self: Self, val: WideChannelType) Self {
            return self.apply_scalar(val, .divide);
        }
        /// Divides value by each channel (chan = val / chan)
        pub fn divide_scalar_inverse(self: Self, val: WideChannelType) Self {
            return self.apply_scalar(val, .divide_inverse);
        }
        /// Negates each channel (only works with channel types that can be negative)
        pub fn negate(self: Self) Self {
            return self.apply_negate();
        }

        pub fn greater_than(self: Self, other: Self) BoolVec {
            return self.compare_color(other, .greater_than);
        }
        pub fn greater_than_scalar(self: Self, val: WideChannelType) BoolVec {
            return self.compare_scalar(val, .greater_than);
        }
        pub fn less_than(self: Self, other: Self) BoolVec {
            return self.compare_color(other, .less_than);
        }
        pub fn less_than_scalar(self: Self, val: WideChannelType) BoolVec {
            return self.compare_scalar(val, .less_than);
        }
        pub fn greater_than_or_equal(self: Self, other: Self) BoolVec {
            return self.compare_color(other, .greater_than_or_equal);
        }
        pub fn greater_than_or_equal_scalar(self: Self, val: WideChannelType) BoolVec {
            return self.compare_scalar(val, .greater_than_or_equal);
        }
        pub fn less_than_or_equal(self: Self, other: Self) BoolVec {
            return self.compare_color(other, .less_than_or_equal);
        }
        pub fn less_than_or_equal_scalar(self: Self, val: WideChannelType) BoolVec {
            return self.compare_scalar(val, .less_than_or_equal);
        }
        pub fn equals_by_channel(self: Self, other: Self) BoolVec {
            return self.compare_color(other, .equal);
        }
        pub fn equals_by_channel_scalar(self: Self, val: WideChannelType) BoolVec {
            return self.compare_scalar(val, .equal);
        }
        pub fn not_equal_by_channel(self: Self, other: Self) BoolVec {
            return self.compare_color(other, .not_equal);
        }
        pub fn not_equal_by_channel_scalar(self: Self, val: WideChannelType) BoolVec {
            return self.compare_scalar(val, .not_equal);
        }
        pub fn equals(self: Self, other: Self) bool {
            inline for (0..CHANNEL_COUNT) |c| {
                const chan = idx_to_chan(c);
                if (self.get(chan) != other.get(chan)) return false;
            }
            return true;
        }
        pub fn not_equal(self: Self, other: Self) bool {
            return !self.equals(other);
        }
        pub fn implicit_equals(self: Self, other: Self) bool {
            const INT = Types.UnsignedIntegerWithSameSize(Self);
            const self_int: INT = @bitCast(self);
            const other_int: INT = @bitCast(other);
            return self_int == other_int;
        }
        pub fn implicit_not_equals(self: Self, other: Self) bool {
            const INT = Types.UnsignedIntegerWithSameSize(Self);
            const self_int: INT = @bitCast(self);
            const other_int: INT = @bitCast(other);
            return self_int != other_int;
        }
        pub fn implicit_greater_than(self: Self, other: Self) bool {
            const INT = Types.UnsignedIntegerWithSameSize(Self);
            const self_int: INT = @bitCast(self);
            const other_int: INT = @bitCast(other);
            return self_int > other_int;
        }
        pub fn implicit_less_than(self: Self, other: Self) bool {
            const INT = Types.UnsignedIntegerWithSameSize(Self);
            const self_int: INT = @bitCast(self);
            const other_int: INT = @bitCast(other);
            return self_int < other_int;
        }
        pub fn implicit_greater_than_or_equal(self: Self, other: Self) bool {
            const INT = Types.UnsignedIntegerWithSameSize(Self);
            const self_int: INT = @bitCast(self);
            const other_int: INT = @bitCast(other);
            return self_int >= other_int;
        }
        pub fn implicit_less_than_or_equal(self: Self, other: Self) bool {
            const INT = Types.UnsignedIntegerWithSameSize(Self);
            const self_int: INT = @bitCast(self);
            const other_int: INT = @bitCast(other);
            return self_int <= other_int;
        }
    };
}
