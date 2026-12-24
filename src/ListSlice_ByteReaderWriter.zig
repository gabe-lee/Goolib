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

const std = @import("std");
const build = @import("builtin");

/// std imports
const Allocator = std.mem.Allocator;
const DEBUG = std.debug.print;
const math = std.math;

/// Goolib imports
const Root = @import("./_root.zig");
const Cast = Root.Cast;
const Type = Root.Types;
const Math = Root.Math;
const PowerOf2 = Math.PowerOf2;
const KindInfo = Type.KindInfo;
const Assert = Root.Assert;
const Utils = Root.Utils;
const Common = Root.CommonTypes;
const Test = Root.Testing;
const dummy_alloc = Root.Allocator.Dummy.allocator_panic_free_noop;
const Random = std.Random;
const Io = std.Io;
const StdReader = std.Io.Reader;
const StdWriter = std.Io.Writer;
const Growth = Common.GrowthModel;
const FuncParamType = Common.FuncParamType;
const ErrorBehavior = Common.ErrorBehavior;
const AllocErr = Utils.Alloc.AllocErr;
const AllocSource = Root.Allocator.AllocSource;
const AllocAdapter = Root.Allocator.AllocatorAdapter;
const Endian = std.lang.Endian;
const SourceLoc = std.lang.SourceLocation;

pub const Serial = @import("./ListSlice_Serializer.zig");

comptime {
    if (build.is_test) {
        _ = @import("./ListSlice_ByteReaderWriter_Tests.zig");
        _ = @import("./ListSlice_Serializer.zig");
    }
}

const assert_with_reason = Assert.assert_with_reason;
const assert_with_reason_debug_only = Assert.assert_with_reason_debug_only;
const assert_unreachable = Assert.assert_unreachable;
const assert_unreachable_err = Assert.assert_unreachable_err;
const assert_unreachable_err_always_panic = Assert.assert_unreachable_err_always_panic;
const ct_assert_with_reason = Assert.ct_assert_with_reason;
const ct_assert_with_reason_debug_only = Assert.ct_assert_with_reason_debug_only;
const ct_assert_unreachable = Assert.ct_assert_unreachable;
const ct_assert_unreachable_err = Assert.ct_assert_unreachable_err;
const num_cast = Cast.num_cast;
const real_type_of = Type.real_type_of;
const real_type = Type.real_type;
const real_cast = Cast.real_cast;
const kind_info = KindInfo.get_kind_info;

const GLS = Root.ListSlice;
const ListDef = GLS.ListDef;
const ListSlice = GLS.ListSlice;
const QuicksortSettings = GLS.QuicksortSettings;
const AllocMode = GLS.AllocMode;
const GrowthMode = GLS.GrowthMode;
const ReturnMode = GLS.ReturnMode;
const DeleteMode = GLS.DeleteMode;
const DeleteReturnMode = GLS.DeleteReturnMode;
const FilterMode = GLS.FilterMode;
const TrackMaxStackMode = GLS.TrackMaxStackMode;
const TraverserError = GLS.TraverserError;
const FindOneMode = GLS.FindOneMode;

pub const ByteReaderWriterMode = enum {
    /// Read data range `[0..list.get_len()]`, and stop when the end is reached
    READER_FIXED,
    /// Read data, but when the end is reached, attempt to fill the list
    /// with more data from the source stream `std.Io.Reader`
    READER_WITH_SOURCE_STREAM,
    /// Write data in the range `[0..list.get_cap()]`, disallow writing beyond cap.
    /// This will grow the list data len for writes beyond `list.get_len()`
    WRITER_FIXED,
    /// Write data unbounded, and when the end is reached, grow the list in chunks to support
    /// further writes.
    WRITER_WITH_GROW_ALLOCATOR,
    /// Both a read cursor and write cursor. Read in the range `[0..list.get_len()]`,
    /// and write in the range `[0..list.get_cap()]` (growing list data len if needed)
    READER_WRITER_FIXED,
    /// Both a read cursor and write cursor. Read in range `[0..list.get_len()]`,
    /// and write unbounded. When the end is reached, grow the list in chunks to support
    /// further writes.
    ///
    /// Because there is no clear logical way to automatically combine the manual writes and
    /// a source stream `std.Io.Reader` like `.READER_WITH_SOURCE_STREAM` mode, if you want to manually write
    /// AND have a source stream, you must manually write in the source stream data.
    READER_WRITER_WITH_GROW_ALLOCATOR,

    pub fn to_fixed(comptime self: ByteReaderWriterMode) ByteReaderWriterMode {
        return switch (comptime self) {
            .READER_WITH_SOURCE_STREAM => .READER_FIXED,
            .READER_WRITER_WITH_GROW_ALLOCATOR => .READER_WRITER_FIXED,
            .WRITER_WITH_GROW_ALLOCATOR => .WRITER_FIXED,
            else => self,
        };
    }
};

pub const Op = enum(u8) {
    NONE,
    READ_OP,
    SEEK_READ_ABSOLUTE,
    SEEK_READ,
    SEEK_READ_FORWARD,
    SEEK_READ_BACKWARD,
    READ_N,
    READ_N_TYPES,
    READ_TYPE,
    READ_UP_TO_N_TYPES,
    READ_N_TYPES_VARINT,
    READ_TYPE_VARINT,
    READ_UP_TO_N_TYPES_VARINT,
    READ_UP_TO_N,
    PEEK_N,
    PEEK_N_TYPES,
    PEEK_TYPE,
    PEEK_N_TYPES_VARINT,
    PEEK_TYPE_VARINT,
    PEEK_UP_TO_N,
    PEEK_UP_TO_N_TYPES,
    PEEK_UP_TO_N_TYPES_VARINT,
    SKIP_READ_N,
    SKIP_READ_N_TYPES,
    SKIP_READ_UP_TO_N,
    SKIP_READ_N_TYPES_VARINT,
    SKIP_READ_UP_TO_N_TYPES,
    SKIP_READ_UP_TO_N_TYPES_VARINT,
    SKIP_READ_TO_ALIGN,
    SKIP_READ_TYPE,
    SKIP_READ_TYPE_VARINT,
    SUB_READ_N,
    SUB_READ_N_TYPES,
    SUB_READ_UP_TO_N,
    SUB_READ_N_TYPES_VARINT,
    SUB_READ_UP_TO_N_TYPES,
    SUB_READ_UP_TO_N_TYPES_VARINT,
    SUB_READ_TYPE,
    SUB_READ_TYPE_VARINT,
    SUB_READ_WRITE_N_FROM_READ_POS,
    SUB_READ_WRITE_N_TYPES_FROM_READ_POS,
    SUB_READ_WRITE_UP_TO_N_FROM_READ_POS,
    SUB_READ_WRITE_N_TYPES_VARINT_FROM_READ_POS,
    SUB_READ_WRITE_UP_TO_N_TYPES_FROM_READ_POS,
    SUB_READ_WRITE_UP_TO_N_TYPES_VARINT_FROM_READ_POS,
    SUB_READ_WRITE_TYPE,
    SUB_READ_WRITE_TYPE_VARINT,
    VIEW_READ_N,
    VIEW_READ_N_TYPES,
    VIEW_READ_N_TYPES_VARINT,
    VIEW_READ_UP_TO_N,
    VIEW_READ_UP_TO_N_TYPES,
    VIEW_READ_UP_TO_N_TYPES_VARINT,
    VIEW_ADVANCE_READ_N,
    VIEW_ADVANCE_READ_N_TYPES,
    VIEW_ADVANCE_READ_N_TYPES_VARINT,
    VIEW_ADVANCE_READ_UP_TO_N,
    VIEW_ADVANCE_READ_UP_TO_N_TYPES,
    VIEW_ADVANCE_READ_UP_TO_N_TYPES_VARINT,
    WRITE_OP,
    SEEK_WRITE_ABSOLUTE,
    SEEK_WRITE,
    SEEK_WRITE_FORWARD,
    SEEK_WRITE_BACKWARD,
    WRITE_N,
    WRITE_N_TYPES,
    WRITE_TYPE,
    WRITE_UP_TO_N_TYPES,
    WRITE_N_TYPES_VARINT,
    WRITE_TYPE_VARINT,
    WRITE_UP_TO_N_TYPES_VARINT,
    WRITE_UP_TO_N,
    SET_N,
    SET_N_TYPES,
    SET_TYPE,
    SET_N_TYPES_VARINT,
    SET_TYPE_VARINT,
    SET_UP_TO_N,
    SET_UP_TO_N_TYPES,
    SET_UP_TO_N_TYPES_VARINT,
    SKIP_WRITE_N,
    SKIP_WRITE_N_TYPES,
    SKIP_WRITE_UP_TO_N,
    SKIP_WRITE_N_TYPES_VARINT,
    SKIP_WRITE_UP_TO_N_TYPES,
    SKIP_WRITE_UP_TO_N_TYPES_VARINT,
    SKIP_WRITE_TYPE,
    SKIP_WRITE_TYPE_VARINT,
    SUB_WRITE_N,
    SUB_WRITE_N_TYPES,
    SUB_WRITE_UP_TO_N,
    SUB_WRITE_N_TYPES_VARINT,
    SUB_WRITE_UP_TO_N_TYPES,
    SUB_WRITE_UP_TO_N_TYPES_VARINT,
    SUB_WRITE_TYPE,
    SUB_WRITE_TYPE_VARINT,
    SUB_READ_WRITE_N_FROM_WRITE_POS,
    SUB_READ_WRITE_N_TYPES_FROM_WRITE_POS,
    SUB_READ_WRITE_UP_TO_N_FROM_WRITE_POS,
    SUB_READ_WRITE_N_TYPES_VARINT_FROM_WRITE_POS,
    SUB_READ_WRITE_UP_TO_N_TYPES_FROM_WRITE_POS,
    SUB_READ_WRITE_UP_TO_N_TYPES_VARINT_FROM_WRITE_POS,
    SUB_READ_WRITE_TYPE_FROM_WRITE_POS,
    SUB_READ_WRITE_TYPE_VARINT_FROM_WRITE_POS,
    VIEW_WRITE_N,
    VIEW_WRITE_N_TYPES,
    VIEW_WRITE_N_TYPES_VARINT,
    VIEW_WRITE_UP_TO_N,
    VIEW_WRITE_UP_TO_N_TYPES,
    VIEW_WRITE_UP_TO_N_TYPES_VARINT,
    VIEW_ADVANCE_WRITE_N,
    VIEW_ADVANCE_WRITE_N_TYPES,
    VIEW_ADVANCE_WRITE_N_TYPES_VARINT,
    VIEW_ADVANCE_WRITE_UP_TO_N,
    VIEW_ADVANCE_WRITE_UP_TO_N_TYPES,
    VIEW_ADVANCE_WRITE_UP_TO_N_TYPES_VARINT,
};

pub const SerializerError = Serial.SerializerError;
pub const SerializeOptions = Serial.SerializeOptions;
pub const DeserializeOptions = Serial.DeserializeOptions;

pub const Error = error{
    BYTE_READER_WRITER_UNKNOWN_ERROR,
    BYTE_READER_OUT_OF_DATA,
    BYTE_WRITER_OUT_OF_SPACE_TO_WRITE,
    BYTE_READER_READ_BEYOND_WRITE_POS,
    BYTE_WRITER_WRITE_BEFORE_READ_POS,
    BYTE_READER_SEEK_READ_BEFORE_DATA_START,
    BYTE_READER_SEEK_READ_BEYOND_DATA_END,
    BYTE_READER_SEEK_READ_BEYOND_WRITE_POS,
    BYTE_WRITER_SEEK_WRITE_BEFORE_DATA_START,
    BYTE_WRITER_SEEK_WRITE_BEYOND_DATA_END,
    BYTE_WRITER_SEEK_WRITE_BEFORE_READ_POS,
    BYTE_READER_VARINT_TOO_LARGE_FOR_TARGET_TYPE,
    BYTE_READER_REVERSE_ENDIAN_UNSUPPORTED_TYPE,
    BYTE_WRITER_REVERSE_ENDIAN_UNSUPPORTED_TYPE,
    BYTE_READER_LIMIT_BEFORE_START,
    BYTE_WRITER_LIMIT_BEFORE_START,
    BYTE_READER_STREAM_ERROR,
    BYTE_READER_SEEK_READ_BEFORE_LOWER_LIMIT,
    BYTE_READER_SEEK_READ_BEYOND_UPPER_LIMIT,
    BYTE_READER_READ_BEYOND_UPPER_LIMIT,
    BYTE_WRITER_SEEK_WRITE_BEFORE_LOWER_LIMIT,
    BYTE_WRITER_SEEK_WRITE_BEYOND_UPPER_LIMIT,
    BYTE_WRITER_WRITE_BEYOND_UPPER_LIMIT,
};

const Order = Utils.Mem.MemCopySpecialRev;

const Advance = enum {
    ADVANCE_READ_POS,
    KEEP_SAME_READ_POS,
};

const Exact = enum {
    EXACT_BYTES_REQUIRED,
    UP_TO_N_BYTES,
};

const LowerLimit = enum {
    WITH_LOWER_LIMIT,
    INHERIT_LOWER_LIMIT,
};
const UpperLimit = enum {
    WITH_UPPER_LIMIT,
    INHERIT_UPPER_LIMIT,
};

const ReadUsage = enum {
    CHECK_BYTES,
    COPY_BYTES,
    SKIP_BYTES,
    SUB_READ_BYTES,
    SUB_READ_WRITE_BYTES,
};

pub const SeekOrigin = enum {
    ABSOLUTE_POS,
    FROM_READ_POS,
    FROM_WRITE_POS,
    FROM_START_OF_DATA,
    FROM_END_OF_DATA,
};

pub const SeekClamp = enum {
    CLAMP_SEEK_WITHIN_LIMITS,
    RETURN_ERROR_IF_SEEK_BEYOND_LIMITS,
};

const ReadTypedMode = enum(u8) {
    STATIC_LEN = 0,
    VARINT = 1,
    VARINT_ZIGZAG = 2,
};

const ReadVarintMode = enum(u8) {
    /// The normal varint algorithm (first 7 bits are data, last bit signals continuation)
    VARINT = 1,
    /// The varint algorithm (first 7 bits are data, last bit signals continuation), with the following additions:
    /// * Reading: unpack varint -> zig-zag decode raw integer
    /// * Writing: zig-zag encode raw integer -> pack varint
    ///
    /// ZigZag encoding maps small signed integers (or values with bit patterns that match small signed integers)
    /// into a bit pattern that produces a small unsigned integer. Only takes a few bitwise operations
    /// to encode/decode.
    VARINT_ZIGZAG = 2,

    pub inline fn to_typed_mode(comptime self: ReadVarintMode) ReadTypedMode {
        return @fromBackingInt(@backingInt(self));
    }
};

const ReadOpStage = enum {
    GET_START_POSITION,
    CHECK_FOR_ZERO_LENGTH_OP,
    GET_LIMIT_POSITION,
    CHECK_AND_FILL_REQUIRED_BYTES,
    COUNT_FILL_AND_COPY_VARINTS,
    COPY_STATIC_LEN_ELEMS,
    BUILD_RESULT,
    ADVANCE_READ_POS,
    RETURN_RESULT,
};

const VARINT_CONTINUE: u8 = 0b1000_0000;
const VARINT_DATA: u8 = 0b0111_1111;

const TypedAsUintInfo = struct {
    CAN_TREAT_AS_UINT: bool = false,
    UINT_SIZE_BITS: u16 = 8,
    UINT_SIZE_BYTES: usize = 1,
    UINT_ELEM_COUNT: usize = 1,
};

pub fn typed_as_uint_info(comptime T: type) TypedAsUintInfo {
    return switch (@typeInfo(T)) {
        .array => |ARR| blk: {
            var info = typed_as_uint_info(ARR.child);
            info.UINT_ELEM_COUNT *= ARR.len;
            break :blk info;
        },
        .vector => |VEC| blk: {
            var info = typed_as_uint_info(VEC.child);
            info.UINT_ELEM_COUNT *= VEC.len;
            break :blk info;
        },
        else => typed_as_uint_info_leaf(T),
    };
}

fn typed_as_uint_info_leaf(comptime T: type) TypedAsUintInfo {
    return switch (@typeInfo(T)) {
        .int, .float => .{
            .CAN_TREAT_AS_UINT = true,
            .UINT_SIZE_BITS = @intCast(@sizeOf(T) * 8),
            .UINT_SIZE_BYTES = @sizeOf(T),
            .UINT_ELEM_COUNT = 1,
        },
        .bool => .{
            .CAN_TREAT_AS_UINT = true,
            .UINT_SIZE_BITS = 8,
            .UINT_SIZE_BYTES = 1,
            .UINT_ELEM_COUNT = 1,
        },
        .@"enum" => .{
            .CAN_TREAT_AS_UINT = true,
            .UINT_SIZE_BITS = @intCast(@sizeOf(T) * 8),
            .UINT_SIZE_BYTES = @sizeOf(T),
            .UINT_ELEM_COUNT = 1,
        },
        .@"struct" => |STRUCT| if (STRUCT.layout == .@"packed") .{
            .CAN_TREAT_AS_UINT = true,
            .UINT_SIZE_BITS = @intCast(@sizeOf(STRUCT.backing_integer.?) * 8),
            .UINT_SIZE_BYTES = @sizeOf(STRUCT.backing_integer.?),
            .UINT_ELEM_COUNT = 1,
        } else .{},
        .@"union" => |UNION| if (UNION.layout == .@"packed") .{
            .CAN_TREAT_AS_UINT = true,
            .UINT_SIZE_BITS = @intCast(@sizeOf(UNION.backing_integer.?) * 8),
            .UINT_SIZE_BYTES = @sizeOf(UNION.backing_integer.?),
            .UINT_ELEM_COUNT = 1,
        } else .{},
        .pointer => |PTR| .{
            .CAN_TREAT_AS_UINT = true,
            .UINT_SIZE_BITS = @intCast(@sizeOf(usize) * 8),
            .UINT_SIZE_BYTES = @sizeOf(usize),
            .UINT_ELEM_COUNT = if (PTR.size == .slice) 2 else 1,
        },
        else => .{},
    };
}

const EndianAlias = enum(std.meta.Tag(std.lang.Endian)) {
    little = @backingInt(Endian.little),
    big = @backingInt(Endian.big),

    pub const native: EndianAlias = @fromBackingInt(@backingInt(Endian.native));
    pub const foreign: EndianAlias = @fromBackingInt(@backingInt(Endian.foreign));
    pub const BE: EndianAlias = @fromBackingInt(@backingInt(Endian.big));
    pub const LE: EndianAlias = @fromBackingInt(@backingInt(Endian.little));
    pub const BIG_ENDIAN: EndianAlias = @fromBackingInt(@backingInt(Endian.big));
    pub const LITTLE_ENIAN: EndianAlias = @fromBackingInt(@backingInt(Endian.little));
    pub const NATIVE_ENDIAN: EndianAlias = @fromBackingInt(@backingInt(Endian.native));
    pub const FOREIGN_ENDIAN: EndianAlias = @fromBackingInt(@backingInt(Endian.foreign));
    pub const IGNORE_ENDIAN: EndianAlias = @fromBackingInt(@backingInt(Endian.native));

    pub inline fn order(comptime self: EndianAlias, comptime other: EndianAlias) Order {
        return if (comptime self != other) .REVERSE else .SAME_ORDER;
    }
    pub inline fn order_to_native(comptime data: EndianAlias) Order {
        return if (comptime data != native) .REVERSE else .SAME_ORDER;
    }
};

pub const ReadOpUsage = enum {
    COPY,
    IGNORE,
    VIEW,
    MAKE_SUB_READER_FOR,
    MAKE_SUB_READER_WRITER_FOR,

    pub const copy = ReadOpUsage.COPY;
    pub const ignore = ReadOpUsage.IGNORE;
    pub const view = ReadOpUsage.VIEW;
    pub const make_sub_reader_for = ReadOpUsage.MAKE_SUB_READER_FOR;
    pub const make_sub_reader_writer_for = ReadOpUsage.MAKE_SUB_READER_WRITER_FOR;
};

pub const WriteOpUsage = enum {
    COPY,
    IGNORE,
    VIEW,
    MAKE_SUB_WRITER_FOR,
    MAKE_SUB_READER_WRITER_FOR,

    pub const copy = WriteOpUsage.COPY;
    pub const ignore = WriteOpUsage.IGNORE;
    pub const view = WriteOpUsage.VIEW;
    pub const make_sub_writer_for = WriteOpUsage.MAKE_SUB_WRITER_FOR;
    pub const make_sub_reader_writer_for = WriteOpUsage.MAKE_SUB_READER_WRITER_FOR;
};

pub const OpLocation = enum {
    AT_ABSOLUTE_INDEX,
    AT_ABSOLUTE_INDEX_CLAMPED,
    AT_READ_POS,
    AT_OFFSET_FROM_READ_POS,
    AT_OFFSET_FROM_READ_POS_CLAMPED,
    AT_POS_OFFSET_FROM_READ_POS,
    AT_POS_OFFSET_FROM_READ_POS_CLAMPED,
    AT_NEG_OFFSET_FROM_READ_POS,
    AT_NEG_OFFSET_FROM_READ_POS_CLAMPED,
    AT_DATA_START,
    AT_DATA_START_CLAMPED,
    AT_OFFSET_FROM_DATA_START,
    AT_OFFSET_FROM_DATA_START_CLAMPED,
    AT_WRITE_POS,
    AT_OFFSET_FROM_WRITE_POS,
    AT_OFFSET_FROM_WRITE_POS_CLAMPED,
    AT_POS_OFFSET_FROM_WRITE_POS,
    AT_POS_OFFSET_FROM_WRITE_POS_CLAMPED,
    AT_NEG_OFFSET_FROM_WRITE_POS,
    AT_NEG_OFFSET_FROM_WRITE_POS_CLAMPED,
    AT_DATA_END,
    AT_DATA_END_CLAMPED,
    AT_OFFSET_FROM_DATA_END,
    AT_OFFSET_FROM_DATA_END_CLAMPED,
    AT_POS_OFFSET_FROM_DATA_END,
    AT_POS_OFFSET_FROM_DATA_END_CLAMPED,
    AT_NEG_OFFSET_FROM_DATA_END,
    AT_NEG_OFFSET_FROM_DATA_END_CLAMPED,

    pub inline fn is_clamped(comptime self: OpLocation) bool {
        return switch (comptime self) {
            .AT_ABSOLUTE_INDEX_CLAMPED,
            .AT_OFFSET_FROM_READ_POS_CLAMPED,
            .AT_POS_OFFSET_FROM_READ_POS_CLAMPED,
            .AT_NEG_OFFSET_FROM_READ_POS_CLAMPED,
            .AT_DATA_START_CLAMPED,
            .AT_OFFSET_FROM_DATA_START_CLAMPED,
            .AT_OFFSET_FROM_WRITE_POS_CLAMPED,
            .AT_POS_OFFSET_FROM_WRITE_POS_CLAMPED,
            .AT_NEG_OFFSET_FROM_WRITE_POS_CLAMPED,
            .AT_DATA_END_CLAMPED,
            .AT_OFFSET_FROM_DATA_END_CLAMPED,
            .AT_POS_OFFSET_FROM_DATA_END_CLAMPED,
            .AT_NEG_OFFSET_FROM_DATA_END_CLAMPED,
            => true,
            else => false,
        };
    }

    pub inline fn unclamped(comptime self: OpLocation) OpLocation {
        return switch (comptime self) {
            .AT_ABSOLUTE_INDEX_CLAMPED => .AT_ABSOLUTE_INDEX,
            .AT_OFFSET_FROM_READ_POS_CLAMPED => .AT_OFFSET_FROM_READ_POS,
            .AT_POS_OFFSET_FROM_READ_POS_CLAMPED => .AT_POS_OFFSET_FROM_READ_POS,
            .AT_NEG_OFFSET_FROM_READ_POS_CLAMPED => .AT_NEG_OFFSET_FROM_READ_POS,
            .AT_DATA_START_CLAMPED => .AT_DATA_START,
            .AT_OFFSET_FROM_DATA_START_CLAMPED => .AT_OFFSET_FROM_DATA_START,
            .AT_OFFSET_FROM_WRITE_POS_CLAMPED => .AT_OFFSET_FROM_WRITE_POS,
            .AT_POS_OFFSET_FROM_WRITE_POS_CLAMPED => .AT_POS_OFFSET_FROM_WRITE_POS,
            .AT_NEG_OFFSET_FROM_WRITE_POS_CLAMPED => .AT_NEG_OFFSET_FROM_WRITE_POS,
            .AT_DATA_END_CLAMPED => .AT_DATA_END,
            .AT_OFFSET_FROM_DATA_END_CLAMPED => .AT_OFFSET_FROM_DATA_END,
            .AT_POS_OFFSET_FROM_DATA_END_CLAMPED => .AT_POS_OFFSET_FROM_DATA_END,
            .AT_NEG_OFFSET_FROM_DATA_END_CLAMPED => .AT_NEG_OFFSET_FROM_DATA_END,
            else => self,
        };
    }

    pub inline fn clamped(comptime self: OpLocation) OpLocation {
        return switch (comptime self) {
            .AT_ABSOLUTE_INDEX => .AT_ABSOLUTE_INDEX_CLAMPED,
            .AT_OFFSET_FROM_READ_POS => .AT_OFFSET_FROM_READ_POS_CLAMPED,
            .AT_POS_OFFSET_FROM_READ_POS => .AT_POS_OFFSET_FROM_READ_POS_CLAMPED,
            .AT_NEG_OFFSET_FROM_READ_POS => .AT_NEG_OFFSET_FROM_READ_POS_CLAMPED,
            .AT_DATA_START => .AT_DATA_START_CLAMPED,
            .AT_OFFSET_FROM_DATA_START => .AT_OFFSET_FROM_DATA_START_CLAMPED,
            .AT_OFFSET_FROM_WRITE_POS => .AT_OFFSET_FROM_WRITE_POS_CLAMPED,
            .AT_POS_OFFSET_FROM_WRITE_POS => .AT_POS_OFFSET_FROM_WRITE_POS_CLAMPED,
            .AT_NEG_OFFSET_FROM_WRITE_POS => .AT_NEG_OFFSET_FROM_WRITE_POS_CLAMPED,
            .AT_DATA_END => .AT_DATA_END_CLAMPED,
            .AT_OFFSET_FROM_DATA_END => .AT_OFFSET_FROM_DATA_END_CLAMPED,
            .AT_POS_OFFSET_FROM_DATA_END => .AT_POS_OFFSET_FROM_DATA_END_CLAMPED,
            .AT_NEG_OFFSET_FROM_DATA_END => .AT_NEG_OFFSET_FROM_DATA_END_CLAMPED,
            else => self,
        };
    }

    pub const at_absolute_position = OpLocation.AT_ABSOLUTE_INDEX;
    pub const at_absolute_position_clamped = OpLocation.AT_ABSOLUTE_INDEX_CLAMPED;
    pub const at_read_pos = OpLocation.AT_READ_POS;
    pub const at_offset_from_read_pos = OpLocation.AT_OFFSET_FROM_READ_POS;
    pub const at_offset_from_read_pos_clamped = OpLocation.AT_OFFSET_FROM_READ_POS_CLAMPED;
    pub const at_positive_offset_from_read_pos = OpLocation.AT_POS_OFFSET_FROM_READ_POS;
    pub const at_positive_offset_from_read_pos_clamped = OpLocation.AT_POS_OFFSET_FROM_READ_POS_CLAMPED;
    pub const at_negative_offset_from_read_pos = OpLocation.AT_NEG_OFFSET_FROM_READ_POS;
    pub const at_negative_offset_from_read_pos_clamped = OpLocation.AT_NEG_OFFSET_FROM_READ_POS_CLAMPED;
    pub const at_data_start = OpLocation.AT_DATA_START;
    pub const at_data_start_clamped = OpLocation.AT_DATA_START_CLAMPED;
    pub const at_offset_from_data_start = OpLocation.AT_OFFSET_FROM_DATA_START;
    pub const at_offset_from_data_start_clamped = OpLocation.AT_OFFSET_FROM_DATA_START_CLAMPED;
    pub const at_write_pos = OpLocation.AT_WRITE_POS;
    pub const at_offset_from_write_pos = OpLocation.AT_OFFSET_FROM_WRITE_POS;
    pub const at_offset_from_write_pos_clamped = OpLocation.AT_OFFSET_FROM_WRITE_POS_CLAMPED;
    pub const at_positive_offset_from_write_pos = OpLocation.AT_POS_OFFSET_FROM_WRITE_POS;
    pub const at_positive_offset_from_write_pos_clamped = OpLocation.AT_POS_OFFSET_FROM_WRITE_POS_CLAMPED;
    pub const at_negative_offset_from_write_pos = OpLocation.AT_NEG_OFFSET_FROM_WRITE_POS;
    pub const at_negative_offset_from_write_pos_clamped = OpLocation.AT_NEG_OFFSET_FROM_WRITE_POS_CLAMPED;
    pub const at_data_end = OpLocation.AT_DATA_END;
    pub const at_data_end_clamped = OpLocation.AT_DATA_END_CLAMPED;
    pub const at_offset_from_data_end = OpLocation.AT_OFFSET_FROM_DATA_END;
    pub const at_offset_from_data_end_clamped = OpLocation.AT_OFFSET_FROM_DATA_END_CLAMPED;
    pub const at_positive_offset_from_data_end = OpLocation.AT_POS_OFFSET_FROM_DATA_END;
    pub const at_positive_offset_from_data_end_clamped = OpLocation.AT_POS_OFFSET_FROM_DATA_END_CLAMPED;
    pub const at_negative_offset_from_data_end = OpLocation.AT_NEG_OFFSET_FROM_DATA_END;
    pub const at_negative_offset_from_data_end_clamped = OpLocation.AT_NEG_OFFSET_FROM_DATA_END_CLAMPED;
};

pub fn OpOffset(comptime LOC: OpLocation) type {
    return switch (comptime LOC) {
        .AT_DATA_END, .AT_DATA_END_CLAMPED, .AT_DATA_START, .AT_DATA_START_CLAMPED, .AT_READ_POS, .AT_WRITE_POS => void,
        .AT_ABSOLUTE_INDEX,
        .AT_ABSOLUTE_INDEX_CLAMPED,
        .AT_NEG_OFFSET_FROM_DATA_END,
        .AT_NEG_OFFSET_FROM_DATA_END_CLAMPED,
        .AT_NEG_OFFSET_FROM_READ_POS,
        .AT_NEG_OFFSET_FROM_READ_POS_CLAMPED,
        .AT_NEG_OFFSET_FROM_WRITE_POS,
        .AT_NEG_OFFSET_FROM_WRITE_POS_CLAMPED,
        .AT_OFFSET_FROM_DATA_START,
        .AT_OFFSET_FROM_DATA_START_CLAMPED,
        .AT_POS_OFFSET_FROM_DATA_END,
        .AT_POS_OFFSET_FROM_DATA_END_CLAMPED,
        .AT_POS_OFFSET_FROM_READ_POS,
        .AT_POS_OFFSET_FROM_READ_POS_CLAMPED,
        .AT_POS_OFFSET_FROM_WRITE_POS,
        .AT_POS_OFFSET_FROM_WRITE_POS_CLAMPED,
        => usize,
        .AT_OFFSET_FROM_DATA_END,
        .AT_OFFSET_FROM_DATA_END_CLAMPED,
        .AT_OFFSET_FROM_READ_POS,
        .AT_OFFSET_FROM_READ_POS_CLAMPED,
        .AT_OFFSET_FROM_WRITE_POS,
        .AT_OFFSET_FROM_WRITE_POS_CLAMPED,
        => isize,
    };
}

pub const ReadOpQuantity = enum {
    EXACTLY,
    UP_TO,
    UNTIL_DELIMITER_INCLUDED,
    UNTIL_DELIMITER_EXCLUDED,
    UNTIL_DELIMITER_PATTERN_INCLUDED,
    UNTIL_DELIMITER_PATTERN_EXCLUDED,
    UNTIL_END_OF_DATA,
    UNTIL_WRITE_POSITION,
    UNTIL_ABSOLUTE_POSITION,

    pub const exactly = ReadOpQuantity.EXACTLY;
    pub const up_to = ReadOpQuantity.UP_TO;
    pub const until_delimiter_included = ReadOpQuantity.UNTIL_DELIMITER_INCLUDED;
    pub const until_delimiter_excluded = ReadOpQuantity.UNTIL_DELIMITER_EXCLUDED;
    pub const until_delimiter_pattern_included = ReadOpQuantity.UNTIL_DELIMITER_PATTERN_INCLUDED;
    pub const until_delimiter_pattern_excluded = ReadOpQuantity.UNTIL_DELIMITER_PATTERN_EXCLUDED;
    pub const until_end_of_data = ReadOpQuantity.UNTIL_END_OF_DATA;
    pub const until_write_position = ReadOpQuantity.UNTIL_WRITE_POSITION;
    pub const until_absolute_position = ReadOpQuantity.UNTIL_ABSOLUTE_POSITION;
};

pub const WriteOpQuantity = enum {
    EXACTLY,
    UP_TO,
    UNTIL_END_OF_FREE_SPACE,
    UNTIL_READ_POSITION,
    UNTIL_ABSOLUTE_POSITION,

    pub const exactly = WriteOpQuantity.EXACTLY;
    pub const up_to = WriteOpQuantity.UP_TO;
    pub const until_end_of_free_space = WriteOpQuantity.UNTIL_END_OF_FREE_SPACE;
    pub const until_read_position = WriteOpQuantity.UNTIL_READ_POSITION;
    pub const until_absolute_position = WriteOpQuantity.UNTIL_ABSOLUTE_POSITION;
};

pub const OpElem = union(enum) {
    BYTES: void,
    TYPES: type,

    pub inline fn bytes() OpElem {
        return OpElem{ .BYTES = {} };
    }
    pub inline fn types(comptime T: type) OpElem {
        return OpElem{ .TYPES = T };
    }

    pub inline fn Type(comptime self: OpElem) type {
        return switch (comptime self) {
            .BYTES => u8,
            .TYPES => |T| T,
        };
    }
};

pub const OpEncoding = enum {
    NO_ENCODING,
    LITTLE_ENDIAN_BYTE_ORDER,
    BIG_ENDIAN_BYTE_ORDER,
    VARINT_ENCODING,
    VARINT_ZIGZAG_ENCODING,

    pub const no_encoding = OpEncoding.NO_ENCODING;
    pub const little_endian_byte_order = OpEncoding.LITTLE_ENDIAN_BYTE_ORDER;
    pub const big_endian_byte_order = OpEncoding.BIG_ENDIAN_BYTE_ORDER;
    pub const native_endian_byte_order = if (Endian.native == .little) OpEncoding.LITTLE_ENDIAN_BYTE_ORDER else OpEncoding.BIG_ENDIAN_BYTE_ORDER;
    pub const foreign_endian_byte_order = if (Endian.foreign == .little) OpEncoding.LITTLE_ENDIAN_BYTE_ORDER else OpEncoding.BIG_ENDIAN_BYTE_ORDER;
    pub const varint_encoding = OpEncoding.VARINT_ENCODING;
    pub const varint_zigzag_encoding = OpEncoding.VARINT_ZIGZAG_ENCODING;
};

pub fn ReadOpDelimOrCount(comptime QUANT: ReadOpQuantity, comptime T: type) type {
    return switch (comptime QUANT) {
        .EXACTLY, .UP_TO, .UNTIL_ABSOLUTE_POSITION => usize,
        .UNTIL_DELIMITER_EXCLUDED, .UNTIL_DELIMITER_INCLUDED => T,
        .UNTIL_DELIMITER_PATTERN_EXCLUDED, .UNTIL_DELIMITER_PATTERN_INCLUDED => []const T,
        .UNTIL_END_OF_DATA, .UNTIL_WRITE_POSITION => void,
    };
}

pub fn WriteOpCountOrVoid(comptime QUANT: WriteOpQuantity) type {
    return switch (comptime QUANT) {
        .EXACTLY, .UP_TO, .UNTIL_ABSOLUTE_POSITION => usize,
        .UNTIL_END_OF_FREE_SPACE, .UNTIL_READ_POSITION => void,
    };
}

pub const ReadOpAdvance = enum {
    ADVANCE_READ_POS,
    KEEP_SAME_READ_POS,

    pub const advance_read_pos = ReadOpAdvance.ADVANCE_READ_POS;
    pub const keep_same_read_pos = ReadOpAdvance.KEEP_SAME_READ_POS;
};

pub const WriteOpAdvance = enum {
    ADVANCE_WRITE_POS,
    KEEP_SAME_WRITE_POS,

    pub const advance_write_pos = WriteOpAdvance.ADVANCE_WRITE_POS;
    pub const keep_same_write_pos = WriteOpAdvance.KEEP_SAME_WRITE_POS;
};

pub fn ReadOpStreamIn(comptime ENABLE: bool) type {
    if (comptime ENABLE) {
        return enum {
            const SelfReadOpStreamIn = @This();
            STREAM_IN_EXTRA_DATA_IF_NEEDED,
            DO_NOT_STREAM_IN_DATA,

            pub const stream_in_extra_data_if_needed = SelfReadOpStreamIn.STREAM_IN_EXTRA_DATA_IF_NEEDED;
            pub const do_not_stream_in_data = SelfReadOpStreamIn.DO_NOT_STREAM_IN_DATA;
        };
    } else {
        return void;
    }
}

pub fn WriteOpGrow(comptime ENABLE: bool) type {
    if (comptime ENABLE) {
        return enum {
            const SelfWriteOpGrow = @This();
            GROW_BUFFER_IF_NEEDED,
            DO_NOT_GROW_BUFFER,

            pub const grow_buffer_if_needed = SelfWriteOpGrow.GROW_BUFFER_IF_NEEDED;
            pub const do_not_grow_buffer = SelfWriteOpGrow.DO_NOT_GROW_BUFFER;
        };
    } else {
        return void;
    }
}

pub const ReaderWriterDef = struct {
    /// The mode to operate in
    MODE: ByteReaderWriterMode,
    /// If in one of the READER + WRITER modes, this forces the read cursor to remain under the write cursor
    /// at all times. Attempting to read/seek beyond the write cursor will stop early,
    /// and attempting to seek the write cursor backward to before the read cursor will force the read cursor to
    /// chang its position (this can lead to unintended side effects)
    ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR: bool = false,
    /// In modes that grow the list, the list will grow by AT LEAST this many bytes at a time,
    /// and AT MOST grow by `EXTRA_SPACE_REQUIRED_FOR_WRITE + GROWTH_CHUNK_SIZE`
    GROWTH_CHUNK_SIZE: comptime_int = 256,
    /// How many bytes errors copy over into a fixed size buffer on the ErrorInfo struct
    ERROR_INFO_SAVED_BYTES: comptime_int = 8,
    /// If set to true, all read operations physically remove the bytes read from the
    /// beginning of the backing list. Seeking the read position backward is impossible.
    ///
    /// A ListSlice in `.RING_BUFFER` mode will have better performance with this setting.
    READS_REMOVE_BYTES_FROM_START_OF_LIST: bool = false,
    /// Override the index type from the ListSlice with a different index type for the ByteReaderWriter
    INDEX_TYPE_OVERRIDE: ?type = null,
    /// If non-null, in writer modes that can grow the list, newly allocated bytes will be filled
    /// with this byte value before any writes occur. This is ignored in modes that cannot allocate to grow the backing
    /// list for writing, and readers with a stream-in source.
    FILL_NEWLY_ALLOCATED_BYTES: ?u8 = null,
    /// If `true`, the ByteReaderWriter contains an additional lower-limit position, below which no operations can access for either reads or writes.
    /// This limit is separate from the `absolute_base_pos`, which is also a limit, and instead represents a lower bound of a slice of a reader-writer
    HAS_LOWER_LIMIT: bool = false,
    /// If `true`, the ByteReaderWriter contains an additional upper-limit position, above which no operations can access for either reads or writes.
    /// This limit is separate from any other limits such as the write position (in some modes) or end of data,
    ///  and instead represents an upper bound of a slice of a reader-writer
    HAS_UPPER_LIMIT: bool = false,
    /// Internal marker set on sub reader/writer definitions. Sub views may preserve growable or streaming
    /// modes while borrowing their parent's backing storage/state.
    IS_SUB: bool = false,

    fn sub_reader_mode(comptime mode: ByteReaderWriterMode) ByteReaderWriterMode {
        return switch (comptime mode) {
            .READER_WITH_SOURCE_STREAM => .READER_WITH_SOURCE_STREAM,
            else => .READER_FIXED,
        };
    }

    fn sub_writer_mode(comptime mode: ByteReaderWriterMode) ByteReaderWriterMode {
        return switch (comptime mode) {
            .WRITER_WITH_GROW_ALLOCATOR, .READER_WRITER_WITH_GROW_ALLOCATOR => .WRITER_WITH_GROW_ALLOCATOR,
            else => .WRITER_FIXED,
        };
    }

    fn sub_reader_writer_mode(comptime mode: ByteReaderWriterMode) ByteReaderWriterMode {
        return switch (comptime mode) {
            .READER_WRITER_WITH_GROW_ALLOCATOR => .READER_WRITER_WITH_GROW_ALLOCATOR,
            else => .READER_WRITER_FIXED,
        };
    }

    /// Check if invalid comptime options need to be fixed/normalized to prevent specialization bloat
    pub fn needs_fix(comptime self: ReaderWriterDef) bool {
        if (comptime (self.MODE == .READER_FIXED or self.MODE == .READER_WRITER_FIXED or self.MODE == .WRITER_FIXED) and self.GROWTH_CHUNK_SIZE > 0) return true;
        if (comptime self.MODE != .READER_FIXED and self.MODE != .READER_WITH_SOURCE_STREAM and self.MODE != .READER_WRITER_FIXED and self.MODE != .READER_WRITER_WITH_GROW_ALLOCATOR and self.READS_REMOVE_BYTES_FROM_START_OF_LIST) return true;
        if (comptime self.MODE != .WRITER_WITH_GROW_ALLOCATOR and self.MODE != .READER_WRITER_WITH_GROW_ALLOCATOR and self.FILL_NEWLY_ALLOCATED_BYTES != null) return true;
        const is_reader = switch (comptime self.MODE) {
            .READER_FIXED, .READER_WITH_SOURCE_STREAM, .READER_WRITER_FIXED, .READER_WRITER_WITH_GROW_ALLOCATOR => true,
            else => false,
        };
        const is_writer = switch (comptime self.MODE) {
            .WRITER_FIXED, .WRITER_WITH_GROW_ALLOCATOR, .READER_WRITER_FIXED, .READER_WRITER_WITH_GROW_ALLOCATOR => true,
            else => false,
        };
        if (comptime !(is_reader and is_writer) and self.ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR) return true;
        return false;
    }
    /// Normalize invalid comptime options to prevent specialization bloat
    pub fn fix(comptime self: ReaderWriterDef) ReaderWriterDef {
        var out = self;
        if (comptime (self.MODE == .READER_FIXED or self.MODE == .READER_WRITER_FIXED or self.MODE == .WRITER_FIXED) and self.GROWTH_CHUNK_SIZE > 0) {
            out.GROWTH_CHUNK_SIZE = 0;
        }
        if (comptime self.MODE != .READER_FIXED and self.MODE != .READER_WITH_SOURCE_STREAM and self.MODE != .READER_WRITER_FIXED and self.MODE != .READER_WRITER_WITH_GROW_ALLOCATOR and self.READS_REMOVE_BYTES_FROM_START_OF_LIST) {
            out.READS_REMOVE_BYTES_FROM_START_OF_LIST = false;
        }
        if (comptime self.MODE != .WRITER_WITH_GROW_ALLOCATOR and self.MODE != .READER_WRITER_WITH_GROW_ALLOCATOR and self.FILL_NEWLY_ALLOCATED_BYTES != null) {
            out.FILL_NEWLY_ALLOCATED_BYTES = null;
        }
        const is_reader = switch (comptime self.MODE) {
            .READER_FIXED, .READER_WITH_SOURCE_STREAM, .READER_WRITER_FIXED, .READER_WRITER_WITH_GROW_ALLOCATOR => true,
            else => false,
        };
        const is_writer = switch (comptime self.MODE) {
            .WRITER_FIXED, .WRITER_WITH_GROW_ALLOCATOR, .READER_WRITER_FIXED, .READER_WRITER_WITH_GROW_ALLOCATOR => true,
            else => false,
        };
        if (comptime !(is_reader and is_writer) and self.ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR) {
            out.ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR = false;
        }
        return out;
    }

    pub fn to_sub_reader(comptime self: ReaderWriterDef, comptime LOWER_LIMIT: LowerLimit, comptime UPPER_LIMIT: UpperLimit) ReaderWriterDef {
        return ReaderWriterDef{
            .MODE = sub_reader_mode(self.MODE),
            .ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR = false,
            .GROWTH_CHUNK_SIZE = if (self.MODE == .READER_WITH_SOURCE_STREAM) self.GROWTH_CHUNK_SIZE else 0,
            .ERROR_INFO_SAVED_BYTES = self.ERROR_INFO_SAVED_BYTES,
            .READS_REMOVE_BYTES_FROM_START_OF_LIST = false,
            .INDEX_TYPE_OVERRIDE = self.INDEX_TYPE_OVERRIDE,
            .FILL_NEWLY_ALLOCATED_BYTES = if (self.MODE == .READER_WITH_SOURCE_STREAM) self.FILL_NEWLY_ALLOCATED_BYTES else null,
            .HAS_LOWER_LIMIT = if (LOWER_LIMIT == .INHERIT_LOWER_LIMIT) self.HAS_LOWER_LIMIT else true,
            .HAS_UPPER_LIMIT = if (UPPER_LIMIT == .INHERIT_UPPER_LIMIT) self.HAS_UPPER_LIMIT else true,
            .IS_SUB = true,
        };
    }

    pub fn to_sub_writer(comptime self: ReaderWriterDef, comptime LOWER_LIMIT: LowerLimit, comptime UPPER_LIMIT: UpperLimit) ReaderWriterDef {
        return ReaderWriterDef{
            .MODE = sub_writer_mode(self.MODE),
            .ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR = false,
            .GROWTH_CHUNK_SIZE = if (sub_writer_mode(self.MODE) == .WRITER_WITH_GROW_ALLOCATOR) self.GROWTH_CHUNK_SIZE else 0,
            .ERROR_INFO_SAVED_BYTES = self.ERROR_INFO_SAVED_BYTES,
            .READS_REMOVE_BYTES_FROM_START_OF_LIST = false,
            .INDEX_TYPE_OVERRIDE = self.INDEX_TYPE_OVERRIDE,
            .FILL_NEWLY_ALLOCATED_BYTES = if (sub_writer_mode(self.MODE) == .WRITER_WITH_GROW_ALLOCATOR) self.FILL_NEWLY_ALLOCATED_BYTES else null,
            .HAS_LOWER_LIMIT = if (LOWER_LIMIT == .INHERIT_LOWER_LIMIT) self.HAS_LOWER_LIMIT else true,
            .HAS_UPPER_LIMIT = if (UPPER_LIMIT == .INHERIT_UPPER_LIMIT) self.HAS_UPPER_LIMIT else true,
            .IS_SUB = true,
        };
    }

    pub fn to_sub_reader_writer(comptime self: ReaderWriterDef, comptime LOWER_LIMIT: LowerLimit, comptime UPPER_LIMIT: UpperLimit) ReaderWriterDef {
        return ReaderWriterDef{
            .MODE = sub_reader_writer_mode(self.MODE),
            .ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR = self.ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR,
            .GROWTH_CHUNK_SIZE = if (sub_reader_writer_mode(self.MODE) == .READER_WRITER_WITH_GROW_ALLOCATOR) self.GROWTH_CHUNK_SIZE else 0,
            .ERROR_INFO_SAVED_BYTES = self.ERROR_INFO_SAVED_BYTES,
            .READS_REMOVE_BYTES_FROM_START_OF_LIST = false,
            .INDEX_TYPE_OVERRIDE = self.INDEX_TYPE_OVERRIDE,
            .FILL_NEWLY_ALLOCATED_BYTES = if (sub_reader_writer_mode(self.MODE) == .READER_WRITER_WITH_GROW_ALLOCATOR) self.FILL_NEWLY_ALLOCATED_BYTES else null,
            .HAS_LOWER_LIMIT = if (LOWER_LIMIT == .INHERIT_LOWER_LIMIT) self.HAS_LOWER_LIMIT else true,
            .HAS_UPPER_LIMIT = if (UPPER_LIMIT == .INHERIT_UPPER_LIMIT) self.HAS_UPPER_LIMIT else true,
            .IS_SUB = true,
        };
    }
};

fn rawByteReaderWriterType(comptime LIST_DEF: ListDef, comptime RW_DEF: ReaderWriterDef) type {
    return ByteReaderWriter(LIST_DEF, RW_DEF);
}

pub const ListSliceByteReaderWriterDef = struct {
    LIST_DEF: ListDef,
    RW_DEF: ReaderWriterDef,
    TEMP_ALLOC_SOURCE: AllocSource,

    pub fn ByteReaderWriter(comptime self: @This()) type {
        return rawByteReaderWriterType(self.LIST_DEF, self.RW_DEF);
    }

    pub fn Serializer(comptime self: @This()) type {
        return Serial.serializer_for(self);
    }

    pub fn with_temp_alloc_source(comptime self: @This(), comptime temp_alloc_source: AllocSource) ListSliceByteReaderWriterDef {
        return .{
            .LIST_DEF = self.LIST_DEF,
            .RW_DEF = self.RW_DEF,
            .TEMP_ALLOC_SOURCE = temp_alloc_source,
        };
    }

    pub fn with_alloc_source(comptime self: @This(), comptime alloc_source: AllocSource) ListSliceByteReaderWriterDeserializerDef {
        return .{
            .LIST_DEF = self.LIST_DEF,
            .RW_DEF = self.RW_DEF,
            .ALLOC_SOURCE = alloc_source,
            .TEMP_ALLOC_SOURCE = self.TEMP_ALLOC_SOURCE,
        };
    }
};

pub const ListSliceByteReaderWriterDeserializerDef = struct {
    LIST_DEF: ListDef,
    RW_DEF: ReaderWriterDef,
    ALLOC_SOURCE: AllocSource,
    TEMP_ALLOC_SOURCE: AllocSource,

    pub fn asSerializerDef(comptime self: @This()) ListSliceByteReaderWriterDef {
        return .{
            .LIST_DEF = self.LIST_DEF,
            .RW_DEF = self.RW_DEF,
            .TEMP_ALLOC_SOURCE = self.TEMP_ALLOC_SOURCE,
        };
    }

    pub fn ByteReaderWriter(comptime self: @This()) type {
        return rawByteReaderWriterType(self.LIST_DEF, self.RW_DEF);
    }

    pub fn Serializer(comptime self: @This()) type {
        return Serial.serializer_for(self.asSerializerDef());
    }

    pub fn Deserializer(comptime self: @This()) type {
        return Serial.deserializer_for(self);
    }

    pub fn with_temp_alloc_source(comptime self: @This(), comptime temp_alloc_source: AllocSource) ListSliceByteReaderWriterDeserializerDef {
        return .{
            .LIST_DEF = self.LIST_DEF,
            .RW_DEF = self.RW_DEF,
            .ALLOC_SOURCE = self.ALLOC_SOURCE,
            .TEMP_ALLOC_SOURCE = temp_alloc_source,
        };
    }

    pub fn with_alloc_source(comptime self: @This(), comptime alloc_source: AllocSource) ListSliceByteReaderWriterDeserializerDef {
        return .{
            .LIST_DEF = self.LIST_DEF,
            .RW_DEF = self.RW_DEF,
            .ALLOC_SOURCE = alloc_source,
            .TEMP_ALLOC_SOURCE = self.TEMP_ALLOC_SOURCE,
        };
    }
};

pub fn ByteReaderWriter(comptime LIST_DEF: ListDef, comptime RW_DEF: ReaderWriterDef) type {
    if (comptime RW_DEF.needs_fix()) return ByteReaderWriter(LIST_DEF, RW_DEF.fix());
    ct_assert_with_reason(LIST_DEF.ELEM == u8, @src(), "ByteReaderWriter is not compatible with any element type that is not `u8`, got `{s}`", .{@typeName(LIST_DEF.ELEM)});
    ct_assert_with_reason(LIST_DEF.OWNERSHIP == .OWNED_ALLOCATED or RW_DEF.IS_SUB or (RW_DEF.MODE != .READER_WITH_SOURCE_STREAM and RW_DEF.MODE != .READER_WRITER_WITH_GROW_ALLOCATOR and RW_DEF.MODE != .WRITER_WITH_GROW_ALLOCATOR), @src(), "cannot use a mode that grows the backing list when the backing list is not `.OWNED_ALLOCATED`, got mode `{s}` with ownership `{s}`", .{ @tagName(RW_DEF.MODE), @tagName(LIST_DEF.OWNERSHIP) });
    ct_assert_with_reason((RW_DEF.MODE != .READER_WRITER_FIXED and RW_DEF.MODE != .READER_WRITER_WITH_GROW_ALLOCATOR and RW_DEF.MODE != .WRITER_FIXED and RW_DEF.MODE != .WRITER_WITH_GROW_ALLOCATOR) or (LIST_DEF.OWNERSHIP != .REFERENCED_IMMUTABLE), @src(), "cannot use a mode that writes to the list when the backing list is `.REFERENCED_IMMUTABLE`, got mode `{s}`", .{@tagName(RW_DEF.MODE)});
    if (comptime RW_DEF.INDEX_TYPE_OVERRIDE) |IDX_OVER| ct_assert_with_reason(Type.type_is_unsigned_int(IDX_OVER), @src(), "override index type MUST be an unsigned integer type, got type `{s}`", .{@typeName(IDX_OVER)});
    return struct {
        const Self = @This();
        const List = ListSlice(LIST_DEF);
        const LIDX = LIST_DEF.IDX;
        const IDX = if (RW_DEF.INDEX_TYPE_OVERRIDE) |IDX_OVR| IDX_OVR else LIST_DEF.IDX;
        const SIDX = @Int(.signed, @min(@bitSizeOf(IDX) + 1, @bitSizeOf(usize)));
        const GROWTH = RW_DEF.GROWTH_CHUNK_SIZE;
        const FORCE_READ_BEFORE_WRITE = READ and WRITE and RW_DEF.ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR;
        const READS_REMOVE_BYTES = RW_DEF.READS_REMOVE_BYTES_FROM_START_OF_LIST;
        const ERR_SAVED_BYTES = RW_DEF.ERROR_INFO_SAVED_BYTES;
        const READ = switch (RW_DEF.MODE) {
            .READER_FIXED, .READER_WITH_SOURCE_STREAM, .READER_WRITER_FIXED, .READER_WRITER_WITH_GROW_ALLOCATOR => true,
            else => false,
        };
        const WRITE = switch (RW_DEF.MODE) {
            .READER_WRITER_FIXED, .READER_WRITER_WITH_GROW_ALLOCATOR, .WRITER_FIXED, .WRITER_WITH_GROW_ALLOCATOR => true,
            else => false,
        };
        const CAN_GROW = switch (RW_DEF.MODE) {
            .READER_WITH_SOURCE_STREAM, .READER_WRITER_WITH_GROW_ALLOCATOR, .WRITER_WITH_GROW_ALLOCATOR => true,
            else => false,
        };
        const SECOND_SLICE = LIST_DEF.INDEX_LAYOUT != .SERIAL_INDEXES;
        const HAS_SOURCE_STREAM = RW_DEF.MODE == .READER_WITH_SOURCE_STREAM;
        const SourceStream = if (HAS_SOURCE_STREAM) *std.Io.Reader else void;
        const SOURCE_STREAM_NIL: SourceStream = if (HAS_SOURCE_STREAM) undefined else {};
        const DEFAULT_STREAM_IN: ReadOpStreamIn(HAS_SOURCE_STREAM) = if (HAS_SOURCE_STREAM) ReadOpStreamIn(true).stream_in_extra_data_if_needed else {};
        const DEFAULT_GROW: WriteOpGrow(CAN_GROW) = if (CAN_GROW) WriteOpGrow(true).GROW_BUFFER_IF_NEEDED else {};
        const HAS_LOWER_LIMIT = RW_DEF.HAS_LOWER_LIMIT;
        const HAS_UPPER_LIMIT = RW_DEF.HAS_UPPER_LIMIT;
        const FILL_NEWLY_ALLOCATED_BYTES = RW_DEF.FILL_NEWLY_ALLOCATED_BYTES;
        const BackingHooks = struct {
            ctx: *anyopaque,
            ensure_root_capacity: *const fn (ctx: *anyopaque, root_cap_needed: usize) void,
            refresh_writer_view: *const fn (ctx: *anyopaque, view_ptr: *anyopaque) void,
            refresh_reader_view: *const fn (ctx: *anyopaque, view_ptr: *anyopaque) void,
            sync_writer_view: *const fn (ctx: *anyopaque, view_ptr: *const anyopaque) void,
            fill_from_stream: *const fn (ctx: *anyopaque, want: usize) anyerror!usize,
        };
        inline fn read_op_encoding_from_endian(comptime DATA_ENDIAN: EndianAlias) OpEncoding {
            return if (DATA_ENDIAN == EndianAlias.little) OpEncoding.LITTLE_ENDIAN_BYTE_ORDER else OpEncoding.BIG_ENDIAN_BYTE_ORDER;
        }
        inline fn write_op_encoding_from_endian(comptime DATA_ENDIAN: EndianAlias) OpEncoding {
            return if (DATA_ENDIAN == EndianAlias.little) OpEncoding.LITTLE_ENDIAN_BYTE_ORDER else OpEncoding.BIG_ENDIAN_BYTE_ORDER;
        }
        const PassedAlloc = if (CAN_GROW) List.Alloc.PassedAlloc else void;
        const PASSED_ALLOC_NIL: PassedAlloc = if (CAN_GROW) List.Alloc.NilPassedAlloc else {};

        pub fn SERIALIZER_DEF(comptime temp_alloc_source: AllocSource) ListSliceByteReaderWriterDef {
            return .{
                .LIST_DEF = LIST_DEF,
                .RW_DEF = RW_DEF,
                .TEMP_ALLOC_SOURCE = temp_alloc_source,
            };
        }
        pub const LIST_SLICE_DEF: ListDef = LIST_DEF;
        pub const DefEndianAlias = EndianAlias;
        pub const DefSeekClamp = SeekClamp;
        pub const DefSeekOrigin = SeekOrigin;
        pub const DefReadOpUsage = ReadOpUsage;
        pub const DefWriteOpUsage = WriteOpUsage;
        pub const DefOpElem = OpElem;
        pub const DefReadOpQuantity = ReadOpQuantity;
        pub const DefWriteOpQuantity = WriteOpQuantity;
        pub const DefOpLocation = OpLocation;
        pub const DefOpEncoding = OpEncoding;
        pub const DefReadOpAdvance = ReadOpAdvance;
        pub const DefWriteOpAdvance = WriteOpAdvance;
        pub const DefReadOpStreamIn = ReadOpStreamIn(HAS_SOURCE_STREAM);
        pub const DefWriteOpGrow = WriteOpGrow(CAN_GROW);
        pub const DefReadVarintMode = ReadVarintMode;
        pub const DefReadOpDelimOrCount = ReadOpDelimOrCount;
        pub const DefWriteOpCountOrVoid = WriteOpCountOrVoid;
        pub const DefOpOffset = OpOffset;

        pub fn Serializer(comptime TEMP_ALLOC_SOURCE: AllocSource) type {
            return Serial.serializer_for(SERIALIZER_DEF(TEMP_ALLOC_SOURCE));
        }

        pub fn DESERIALIZER_DEF(comptime alloc_source: AllocSource, comptime temp_alloc_source: AllocSource) ListSliceByteReaderWriterDeserializerDef {
            return SERIALIZER_DEF(temp_alloc_source).with_alloc_source(alloc_source);
        }

        pub fn Deserializer(comptime ALLOC_SOURCE: AllocSource, comptime TEMP_ALLOC_SOURCE: AllocSource) type {
            return Serial.deserializer_for(SERIALIZER_DEF(TEMP_ALLOC_SOURCE).with_alloc_source(ALLOC_SOURCE));
        }

        /// The backing data itself. This may be the original data or a sub-slice of the original data.
        list: if (List.IS_REFERENCE) List else *List,
        /// Absolute position that the local read/write position are offset from.
        /// Propagated to child reader/writers. Acts as an absolute marker into the
        /// original data, regardless of streaming, read-discard mode, or sub-readers/sub-writers
        /// over slices of the original data.
        absolute_base_pos: IDX = 0,
        /// If present, this represents an additional local lower limit position of the reader/writer for operating on a constrained
        /// slice of bytes. No operation can read or write any bytes below this local position
        lower_limit: if (HAS_LOWER_LIMIT) IDX else void = if (HAS_LOWER_LIMIT) 0 else {},
        /// If present, this represents an additional local upper limit position of the reader/writer for operating on a constrained
        /// slice of bytes. No operation can read or write any bytes at or above this local position
        upper_limit: if (HAS_UPPER_LIMIT) IDX else void = if (HAS_UPPER_LIMIT) math.maxInt(IDX) else {},
        /// Local read position relative to the List/Slice index 0 (this may not be relative to the
        /// actual start of the original data if using mode `.READS_REMOVE_BYTES_FROM_START_OF_LIST` or if
        /// this reader is a sub-reader of another)
        local_read_pos: if (READ) IDX else void = if (READ) 0 else {},
        /// Local write position relative to the List/Slice index 0 (this may not be relative to the
        /// actual start of the original data if using mode `.READS_REMOVE_BYTES_FROM_START_OF_LIST` or if
        /// this writer is a sub-writer of another)
        local_write_pos: if (WRITE) IDX else void = if (WRITE) 0 else {},
        /// The 'passed allocator' type needed by the ListSlice, if any. It is cached here for ergonomics,
        /// the user must be aware of what methods may grow the list and allocate.
        passed_alloc: PassedAlloc = PASSED_ALLOC_NIL,
        /// If in `.READER_WITH_SOURCE_STREAM` mode, this is the source std.Io.Reader
        /// that will be drawn from to fill the list with more data if there is not enough to read from.
        source_stream: SourceStream = SOURCE_STREAM_NIL,
        /// For sub reader/writers over a reference slice, hooks into the parent that owns the backing list.
        /// This lets a sub-writer grow the parent's backing list and lets a sub-reader stream into it.
        backing_hooks: if (List.IS_REFERENCE) ?BackingHooks else void = if (List.IS_REFERENCE) null else {},
        /// Info about any error that occured during the previous operation. It gets reset at the
        /// beginning of each new operation, but is safe to copy.
        err_info: ?ErrorInfo = null,

        const SubReaderListDef = List.SliceConst.LIST_DEF;
        const SubWriterListDef = List.Slice.LIST_DEF;
        const SubReader = if (READ) ByteReaderWriter(SubReaderListDef, RW_DEF.to_sub_reader(.WITH_LOWER_LIMIT, .WITH_UPPER_LIMIT)) else void;
        const SubWriter = if (WRITE) ByteReaderWriter(SubWriterListDef, RW_DEF.to_sub_writer(.WITH_LOWER_LIMIT, .WITH_UPPER_LIMIT)) else void;
        const SubReaderWriter = if (READ and WRITE) ByteReaderWriter(SubWriterListDef, RW_DEF.to_sub_reader_writer(.WITH_LOWER_LIMIT, .WITH_UPPER_LIMIT)) else void;

        pub const ErrorInfo = struct {
            /// What operation caused the error.
            op: Op = .NONE,
            /// The error as reported by the method
            err: anyerror = Error.BYTE_READER_WRITER_UNKNOWN_ERROR,
            /// Extra info depending on the error type
            info: ErrInfoExtra = .no_extra_info(),
            /// Extra info about how many bytes/elements were read/written
            /// before the error occured
            count: ErrInfoBytesElems = .{},
        };

        pub const InitExtraOpts = struct {
            absolute_base_position: IDX = 0,
            /// Local lower limit of accessible positions. Only used when `HAS_LOWER_LIMIT` is true.
            lower_limit: IDX = 0,
            /// Local upper limit (exclusive) of accessible positions. Only used when `HAS_UPPER_LIMIT` is true.
            upper_limit: IDX = math.maxInt(IDX),
        };

        pub const ErrSavedBytes = struct {
            bytes: [ERR_SAVED_BYTES]u8 = @splat(0),
            len: u8 = 0,

            pub fn slice(self: *const ErrSavedBytes) []const u8 {
                return self.bytes[0..self.len];
            }

            pub fn first_last_from(src: [2][]const u8) [2]ErrSavedBytes {
                var first: ErrSavedBytes = .{};
                const f1: usize = @min(src[0].len, ERR_SAVED_BYTES);
                @memcpy(first.bytes[0..f1], src[0][0..f1]);
                first.len = @intCast(f1);
                if (comptime SECOND_SLICE) {
                    const lim_f2: usize = ERR_SAVED_BYTES - f1;
                    const f2: usize = @min(src[1].len, lim_f2);
                    @memcpy(first.bytes[f1 .. f1 + f2], src[1][0..f2]);
                    first.len += @intCast(f2);
                }
                var last: ErrSavedBytes = .{};

                const l1 = if (comptime SECOND_SLICE) blk: {
                    const l: usize = @min(src[1].len, ERR_SAVED_BYTES);
                    last.len = @intCast(f1);
                    break :blk l;
                } else 0;
                const lim_l2: usize = ERR_SAVED_BYTES - l1;
                const l2: usize = @min(src[0].len, lim_l2);
                last.len += @intCast(l2);
                if (comptime SECOND_SLICE) {
                    if (l1 > 0) {
                        @memcpy(last.bytes[l2..@intCast(last.len)], src[1][(src[1].len - l1)..src[1].len]);
                    }
                }
                if (l2 > 0) {
                    @memcpy(last.bytes[0..l2], src[0][(src[0].len - l2)..src[0].len]);
                }
                return .{ first, last };
            }
        };

        pub const ErrInfoExtraSeekR = struct {
            base_abs_pos_of_reader: IDX,
            current_read_pos: IDX,
            current_abs_read_pos: IDX,
            seek_origin_kind: SeekOrigin,
            seek_origin_pos: SIDX,
            abs_seek_origin_pos: SIDX,
            seek_offset_from_origin: SIDX,
            seek_final_pos: SIDX,
            abs_seek_final_pos: SIDX,

            pub inline fn seek_from_absolute(self: *const Self, abs_pos: IDX, offset: SIDX) ErrInfoExtraSeekR {
                return ErrInfoExtraSeekR{
                    .base_abs_pos_of_reader = self.absolute_base_pos,
                    .current_read_pos = self.local_read_pos,
                    .current_abs_read_pos = self.local_read_pos + self.absolute_base_pos,
                    .seek_origin_kind = .ABSOLUTE_POS,
                    .seek_origin_pos = num_cast(abs_pos, SIDX) - num_cast(self.absolute_base_pos, SIDX),
                    .abs_seek_origin_pos = @intCast(abs_pos),
                    .seek_offset_from_origin = offset,
                    .seek_final_pos = (num_cast(abs_pos, SIDX) - num_cast(self.absolute_base_pos, SIDX)) + offset,
                    .abs_seek_final_pos = num_cast(abs_pos, SIDX) + offset,
                };
            }

            pub inline fn seek_from_read(self: *const Self, offset: SIDX) ErrInfoExtraSeekR {
                return ErrInfoExtraSeekR{
                    .base_abs_pos_of_reader = self.absolute_base_pos,
                    .current_read_pos = self.local_read_pos,
                    .current_abs_read_pos = self.local_read_pos + self.absolute_base_pos,
                    .seek_origin_kind = .FROM_READ_POS,
                    .seek_origin_pos = @intCast(self.local_read_pos),
                    .abs_seek_origin_pos = num_cast(self.local_read_pos, SIDX) + num_cast(self.absolute_base_pos, SIDX),
                    .seek_offset_from_origin = offset,
                    .seek_final_pos = num_cast(self.local_read_pos, SIDX) + offset,
                    .abs_seek_final_pos = num_cast(self.local_read_pos, SIDX) + offset + num_cast(self.absolute_base_pos, SIDX),
                };
            }
            pub inline fn seek_from_write(self: *const Self, offset: SIDX) ErrInfoExtraSeekR {
                return ErrInfoExtraSeekR{
                    .base_abs_pos_of_reader = self.absolute_base_pos,
                    .current_read_pos = self.local_read_pos,
                    .current_abs_read_pos = self.local_read_pos + self.absolute_base_pos,
                    .seek_origin_kind = .FROM_WRITE_POS,
                    .seek_origin_pos = @intCast(self.local_write_pos),
                    .abs_seek_origin_pos = num_cast(self.local_write_pos, SIDX) + num_cast(self.absolute_base_pos, SIDX),
                    .seek_offset_from_origin = offset,
                    .seek_final_pos = num_cast(self.local_write_pos, SIDX) + offset,
                    .abs_seek_final_pos = num_cast(self.local_write_pos, SIDX) + offset + num_cast(self.absolute_base_pos, SIDX),
                };
            }
            pub inline fn seek_from_start(self: *const Self, offset: SIDX) ErrInfoExtraSeekR {
                return ErrInfoExtraSeekR{
                    .base_abs_pos_of_reader = self.absolute_base_pos,
                    .current_read_pos = self.local_read_pos,
                    .current_abs_read_pos = self.local_read_pos + self.absolute_base_pos,
                    .seek_origin_kind = .FROM_START_OF_DATA,
                    .seek_origin_pos = 0,
                    .abs_seek_origin_pos = num_cast(self.absolute_base_pos, SIDX),
                    .seek_offset_from_origin = offset,
                    .seek_final_pos = offset,
                    .abs_seek_final_pos = offset + num_cast(self.absolute_base_pos, SIDX),
                };
            }
            pub inline fn seek_from_end(self: *const Self, offset: SIDX) ErrInfoExtraSeekR {
                return ErrInfoExtraSeekR{
                    .base_abs_pos_of_reader = self.absolute_base_pos,
                    .current_read_pos = self.local_read_pos,
                    .current_abs_read_pos = self.local_read_pos + self.absolute_base_pos,
                    .seek_origin_kind = .FROM_END_OF_DATA,
                    .seek_origin_pos = @intCast(self.list.get_len()),
                    .abs_seek_origin_pos = num_cast(self.list.get_len(), SIDX) + num_cast(self.absolute_base_pos, SIDX),
                    .seek_offset_from_origin = offset,
                    .seek_final_pos = num_cast(self.list.get_len(), SIDX) + offset,
                    .abs_seek_final_pos = num_cast(self.list.get_len(), SIDX) + offset + num_cast(self.absolute_base_pos, SIDX),
                };
            }
        };
        pub const ErrInfoExtraSeekW = struct {
            base_abs_pos_of_writer: IDX,
            current_write_pos: IDX,
            current_abs_write_pos: IDX,
            seek_origin_kind: SeekOrigin,
            seek_origin_pos: SIDX,
            abs_seek_origin_pos: SIDX,
            seek_offset_from_origin: SIDX,
            seek_final_pos: SIDX,
            abs_seek_final_pos: SIDX,

            pub inline fn seek_from_absolute(self: *const Self, abs_pos: IDX, offset: SIDX) ErrInfoExtraSeekW {
                return ErrInfoExtraSeekW{
                    .base_abs_pos_of_writer = self.absolute_base_pos,
                    .current_write_pos = self.local_write_pos,
                    .current_abs_write_pos = self.local_write_pos + self.absolute_base_pos,
                    .seek_origin_kind = .ABSOLUTE_POS,
                    .seek_origin_pos = num_cast(abs_pos, SIDX) - num_cast(self.absolute_base_pos, SIDX),
                    .abs_seek_origin_pos = @intCast(abs_pos),
                    .seek_offset_from_origin = offset,
                    .seek_final_pos = (num_cast(abs_pos, SIDX) - num_cast(self.absolute_base_pos, SIDX)) + offset,
                    .abs_seek_final_pos = num_cast(abs_pos, SIDX) + offset,
                };
            }
            pub inline fn seek_from_read(self: *const Self, offset: SIDX) ErrInfoExtraSeekW {
                return ErrInfoExtraSeekW{
                    .base_abs_pos_of_writer = self.absolute_base_pos,
                    .current_write_pos = self.local_write_pos,
                    .current_abs_write_pos = self.local_write_pos + self.absolute_base_pos,
                    .seek_origin_kind = .FROM_READ_POS,
                    .seek_origin_pos = @intCast(self.local_read_pos),
                    .abs_seek_origin_pos = num_cast(self.local_read_pos, SIDX) + num_cast(self.absolute_base_pos, SIDX),
                    .seek_offset_from_origin = offset,
                    .seek_final_pos = num_cast(self.local_read_pos, SIDX) + offset,
                    .abs_seek_final_pos = num_cast(self.local_read_pos, SIDX) + offset + num_cast(self.absolute_base_pos, SIDX),
                };
            }
            pub inline fn seek_from_write(self: *const Self, offset: SIDX) ErrInfoExtraSeekW {
                return ErrInfoExtraSeekW{
                    .base_abs_pos_of_writer = self.absolute_base_pos,
                    .current_write_pos = self.local_write_pos,
                    .current_abs_write_pos = self.local_write_pos + self.absolute_base_pos,
                    .seek_origin_kind = .FROM_WRITE_POS,
                    .seek_origin_pos = @intCast(self.local_write_pos),
                    .abs_seek_origin_pos = num_cast(self.local_write_pos, SIDX) + num_cast(self.absolute_base_pos, SIDX),
                    .seek_offset_from_origin = offset,
                    .seek_final_pos = num_cast(self.local_write_pos, SIDX) + offset,
                    .abs_seek_final_pos = num_cast(self.local_write_pos, SIDX) + offset + num_cast(self.absolute_base_pos, SIDX),
                };
            }
            pub inline fn seek_from_start(self: *const Self, offset: SIDX) ErrInfoExtraSeekW {
                return ErrInfoExtraSeekW{
                    .base_abs_pos_of_writer = self.absolute_base_pos,
                    .current_write_pos = self.local_write_pos,
                    .current_abs_write_pos = self.local_write_pos + self.absolute_base_pos,
                    .seek_origin_kind = .FROM_START_OF_DATA,
                    .seek_origin_pos = 0,
                    .abs_seek_origin_pos = num_cast(self.absolute_base_pos, SIDX),
                    .seek_offset_from_origin = offset,
                    .seek_final_pos = offset,
                    .abs_seek_final_pos = offset + num_cast(self.absolute_base_pos, SIDX),
                };
            }
            pub inline fn seek_from_end(self: *const Self, offset: SIDX) ErrInfoExtraSeekW {
                return ErrInfoExtraSeekW{
                    .base_abs_pos_of_writer = self.absolute_base_pos,
                    .current_write_pos = self.local_write_pos,
                    .current_abs_write_pos = self.local_write_pos + self.absolute_base_pos,
                    .seek_origin_kind = .FROM_END_OF_DATA,
                    .seek_origin_pos = @intCast(self.list.get_len()),
                    .abs_seek_origin_pos = num_cast(self.list.get_len(), SIDX) + num_cast(self.absolute_base_pos, SIDX),
                    .seek_offset_from_origin = offset,
                    .seek_final_pos = num_cast(self.list.get_len(), SIDX) + offset,
                    .abs_seek_final_pos = num_cast(self.list.get_len(), SIDX) + offset + num_cast(self.absolute_base_pos, SIDX),
                };
            }
        };
        pub const ErrInfoExtraSeekRW = struct {
            base_abs_pos_of_reader_writer: IDX,
            current_write_pos: IDX,
            current_abs_write_pos: IDX,
            current_read_pos: IDX,
            current_abs_read_pos: IDX,
            seek_origin_kind: SeekOrigin,
            seek_origin_pos: SIDX,
            abs_seek_origin_pos: SIDX,
            seek_offset_from_origin: SIDX,
            seek_final_pos: SIDX,
            abs_seek_final_pos: SIDX,

            pub inline fn seek_from_absolute(self: *const Self, abs_pos: IDX, offset: SIDX) ErrInfoExtraSeekRW {
                return ErrInfoExtraSeekRW{
                    .base_abs_pos_of_reader_writer = self.absolute_base_pos,
                    .current_write_pos = self.local_write_pos,
                    .current_abs_write_pos = self.local_write_pos + self.absolute_base_pos,
                    .current_read_pos = self.local_read_pos,
                    .current_abs_read_pos = self.local_read_pos + self.absolute_base_pos,
                    .seek_origin_kind = .ABSOLUTE_POS,
                    .seek_origin_pos = num_cast(abs_pos, SIDX) - num_cast(self.absolute_base_pos, SIDX),
                    .abs_seek_origin_pos = @intCast(abs_pos),
                    .seek_offset_from_origin = offset,
                    .seek_final_pos = (num_cast(abs_pos, SIDX) - num_cast(self.absolute_base_pos, SIDX)) + offset,
                    .abs_seek_final_pos = num_cast(abs_pos, SIDX) + offset,
                };
            }

            pub inline fn seek_from_read(self: *const Self, offset: SIDX) ErrInfoExtraSeekRW {
                return ErrInfoExtraSeekRW{
                    .base_abs_pos_of_reader_writer = self.absolute_base_pos,
                    .current_write_pos = self.local_write_pos,
                    .current_abs_write_pos = self.local_write_pos + self.absolute_base_pos,
                    .current_read_pos = self.local_read_pos,
                    .current_abs_read_pos = self.local_read_pos + self.absolute_base_pos,
                    .seek_origin_kind = .FROM_READ_POS,
                    .seek_origin_pos = @intCast(self.local_read_pos),
                    .abs_seek_origin_pos = num_cast(self.local_read_pos, SIDX) + num_cast(self.absolute_base_pos, SIDX),
                    .seek_offset_from_origin = offset,
                    .seek_final_pos = num_cast(self.local_read_pos, SIDX) + offset,
                    .abs_seek_final_pos = num_cast(self.local_read_pos, SIDX) + offset + num_cast(self.absolute_base_pos, SIDX),
                };
            }
            pub inline fn seek_from_write(self: *const Self, offset: SIDX) ErrInfoExtraSeekRW {
                return ErrInfoExtraSeekRW{
                    .base_abs_pos_of_reader_writer = self.absolute_base_pos,
                    .current_write_pos = self.local_write_pos,
                    .current_abs_write_pos = self.local_write_pos + self.absolute_base_pos,
                    .current_read_pos = self.local_read_pos,
                    .current_abs_read_pos = self.local_read_pos + self.absolute_base_pos,
                    .seek_origin_kind = .FROM_WRITE_POS,
                    .seek_origin_pos = @intCast(self.local_write_pos),
                    .abs_seek_origin_pos = num_cast(self.local_write_pos, SIDX) + num_cast(self.absolute_base_pos, SIDX),
                    .seek_offset_from_origin = offset,
                    .seek_final_pos = num_cast(self.local_write_pos, SIDX) + offset,
                    .abs_seek_final_pos = num_cast(self.local_write_pos, SIDX) + offset + num_cast(self.absolute_base_pos, SIDX),
                };
            }
            pub inline fn seek_from_start(self: *const Self, offset: SIDX) ErrInfoExtraSeekRW {
                return ErrInfoExtraSeekRW{
                    .base_abs_pos_of_reader_writer = self.absolute_base_pos,
                    .current_write_pos = self.local_write_pos,
                    .current_abs_write_pos = self.local_write_pos + self.absolute_base_pos,
                    .current_read_pos = self.local_read_pos,
                    .current_abs_read_pos = self.local_read_pos + self.absolute_base_pos,
                    .seek_origin_kind = .FROM_START_OF_DATA,
                    .seek_origin_pos = 0,
                    .abs_seek_origin_pos = num_cast(self.absolute_base_pos, SIDX),
                    .seek_offset_from_origin = offset,
                    .seek_final_pos = offset,
                    .abs_seek_final_pos = offset + num_cast(self.absolute_base_pos, SIDX),
                };
            }
            pub inline fn seek_from_end(self: *const Self, offset: SIDX) ErrInfoExtraSeekRW {
                return ErrInfoExtraSeekRW{
                    .base_abs_pos_of_reader_writer = self.absolute_base_pos,
                    .current_write_pos = self.local_write_pos,
                    .current_abs_write_pos = self.local_write_pos + self.absolute_base_pos,
                    .current_read_pos = self.local_read_pos,
                    .current_abs_read_pos = self.local_read_pos + self.absolute_base_pos,
                    .seek_origin_kind = .FROM_END_OF_DATA,
                    .seek_origin_pos = @intCast(self.list.get_len()),
                    .abs_seek_origin_pos = num_cast(self.list.get_len(), SIDX) + num_cast(self.absolute_base_pos, SIDX),
                    .seek_offset_from_origin = offset,
                    .seek_final_pos = num_cast(self.list.get_len(), SIDX) + offset,
                    .abs_seek_final_pos = num_cast(self.list.get_len(), SIDX) + offset + num_cast(self.absolute_base_pos, SIDX),
                };
            }
        };
        pub const ErrInfoExtraReadLimBeforeStart = struct {
            current_abs_read_pos: IDX,
            current_read_pos: IDX,
            requested_read_pos: IDX,
            requested_read_pos_abs: IDX,
            requested_read_limit: IDX,
            requested_read_limit_abs: IDX,

            pub fn abs_limit_under_start(self: *const Self, start: IDX, abs_limit: IDX) ErrInfoExtraReadLimBeforeStart {
                return ErrInfoExtraReadLimBeforeStart{
                    .current_read_pos = self.local_read_pos,
                    .current_abs_read_pos = self.local_read_pos + self.absolute_base_pos,
                    .requested_read_pos = start,
                    .requested_read_pos_abs = start + self.absolute_base_pos,
                    .requested_read_limit = if (abs_limit >= self.absolute_base_pos) abs_limit - self.absolute_base_pos else 0,
                    .requested_read_limit_abs = abs_limit,
                };
            }
            pub fn write_pos_limit_under_start(self: *const Self, start: IDX) ErrInfoExtraReadLimBeforeStart {
                return ErrInfoExtraReadLimBeforeStart{
                    .current_read_pos = self.local_read_pos,
                    .current_abs_read_pos = self.local_read_pos + self.absolute_base_pos,
                    .requested_read_pos = start,
                    .requested_read_pos_abs = start + self.absolute_base_pos,
                    .requested_read_limit = self.local_write_pos,
                    .requested_read_limit_abs = self.local_write_pos + self.absolute_base_pos,
                };
            }
            pub fn data_end_limit_under_start(self: *const Self, start: IDX) ErrInfoExtraReadLimBeforeStart {
                return ErrInfoExtraReadLimBeforeStart{
                    .current_read_pos = self.local_read_pos,
                    .current_abs_read_pos = self.local_read_pos + self.absolute_base_pos,
                    .requested_read_pos = start,
                    .requested_read_pos_abs = start + self.absolute_base_pos,
                    .requested_read_limit = @intCast(self.list.get_len()),
                    .requested_read_limit_abs = num_cast(self.list.get_len(), IDX) + self.absolute_base_pos,
                };
            }
        };
        pub const ErrInfoExtraReadOutOfData = struct {
            current_abs_read_pos: IDX,
            current_read_pos: IDX,
            requested_read_pos: IDX,
            required_bytes_after_requested_read_pos: IDX,
            available_bytes_after_requested_read_pos: IDX,
            stream_in_bytes_allowed: bool = false,
            bytes_streamed_in_and_added_to_available: IDX = 0,
            first_available_bytes: ErrSavedBytes = .{},
            last_available_bytes: ErrSavedBytes = .{},

            pub fn from(self: *const Self, start: IDX, need: IDX, have: IDX, stream: bool, streamed_in: IDX) ErrInfoExtraReadOutOfData {
                const saved = ErrSavedBytes.first_last_from(self.list.zig_split_slices_in_order_const(start, start + have));
                return ErrInfoExtraReadOutOfData{
                    .current_read_pos = self.local_read_pos,
                    .current_abs_read_pos = self.local_read_pos + self.absolute_base_pos,
                    .requested_read_pos = start,
                    .required_bytes_after_requested_read_pos = need,
                    .available_bytes_after_requested_read_pos = have,
                    .stream_in_bytes_allowed = stream,
                    .bytes_streamed_in_and_added_to_available = streamed_in,
                    .first_available_bytes = saved[0],
                    .last_available_bytes = saved[1],
                };
            }
        };
        pub const ErrInfoExtraWriteOutOfSpace = struct {
            current_abs_write_pos: IDX,
            current_write_pos: IDX,
            requested_write_pos: IDX,
            required_bytes_after_requested_write_pos: IDX,
            available_bytes_after_requested_write_pos: IDX,
        };
        pub const ErrInfoExtraReadOutOfDataWriteLim = struct {
            current_abs_read_pos: IDX,
            current_read_pos: IDX,
            current_write_pos: IDX,
            requested_read_pos: IDX,
            required_bytes_after_requested_read_pos: IDX,
            available_bytes_after_requested_read_pos: IDX,
            first_available_bytes: ErrSavedBytes,
            last_available_bytes: ErrSavedBytes,
        };

        pub const ErrInfoExtraLimitViolation = struct {
            current_local_pos: IDX,
            current_abs_pos: IDX,
            requested_pos: i128,
            limit_pos: IDX,
        };

        pub const ErrInfoExtraLargeVarint = struct {
            current_abs_read_pos: IDX,
            current_read_pos: IDX,
            requested_read_pos: IDX,
            read_pos_of_bad_elem: IDX,
            elem_idx_of_bad_elem: IDX,
            max_varint_bytes_for_type: IDX,
            found_varint_bytes_for_type: IDX,
            max_value_of_last_varint_byte: u8,
            found_value_of_last_varint_byte: u8,
        };

        pub const ErrInfoExtra = union(enum) {
            NONE: void,
            OUT_OF_SPACE_TO_WRITE: ErrInfoExtraWriteOutOfSpace,
            OUT_OF_DATA_TO_READ: ErrInfoExtraReadOutOfData,
            STREAM_READ_ERROR: anyerror,
            READ_BEYOND_WRITE_POS: ErrInfoExtraReadOutOfDataWriteLim,
            SEEK_READ_BEFORE_DATA_START: ErrInfoExtraSeekR,
            SEEK_READ_BEYOND_DATA_END: ErrInfoExtraSeekR,
            SEEK_READ_AFTER_WRITE: ErrInfoExtraSeekRW,
            SEEK_WRITE_BEFORE_READ: ErrInfoExtraSeekRW,
            SEEK_WRITE_BEFORE_DATA_START: ErrInfoExtraSeekW,
            SEEK_WRITE_BEYOND_DATA_END: ErrInfoExtraSeekW,
            READ_LIMIT_BEFORE_START: ErrInfoExtraReadLimBeforeStart,
            VARINT_TOO_LARGE: ErrInfoExtraLargeVarint,
            REVERSE_ENDIAN_UNSUPPORTED_TYPE: void,
            LOWER_LIMIT_VIOLATION: ErrInfoExtraLimitViolation,
            UPPER_LIMIT_VIOLATION: ErrInfoExtraLimitViolation,

            pub inline fn no_extra_info() ErrInfoExtra {
                return ErrInfoExtra{ .NONE = {} };
            }
            pub inline fn lower_limit_violation(info: ErrInfoExtraLimitViolation) ErrInfoExtra {
                return ErrInfoExtra{ .LOWER_LIMIT_VIOLATION = info };
            }
            pub inline fn upper_limit_violation(info: ErrInfoExtraLimitViolation) ErrInfoExtra {
                return ErrInfoExtra{ .UPPER_LIMIT_VIOLATION = info };
            }
            pub inline fn out_of_space_to_write(info: ErrInfoExtraWriteOutOfSpace) ErrInfoExtra {
                return ErrInfoExtra{ .OUT_OF_SPACE_TO_WRITE = info };
            }
            pub inline fn out_of_data_to_read(info: ErrInfoExtraReadOutOfData) ErrInfoExtra {
                return ErrInfoExtra{ .OUT_OF_DATA_TO_READ = info };
            }
            pub inline fn stream_read_error(info: anyerror) ErrInfoExtra {
                return ErrInfoExtra{ .STREAM_READ_ERROR = info };
            }
            pub inline fn read_beyond_write_position(info: ErrInfoExtraReadOutOfDataWriteLim) ErrInfoExtra {
                return ErrInfoExtra{ .READ_BEYOND_WRITE_POS = info };
            }
            pub inline fn seek_read_before_data_start(info: ErrInfoExtraSeekR) ErrInfoExtra {
                return ErrInfoExtra{ .SEEK_READ_BEFORE_DATA_START = info };
            }
            pub inline fn seek_read_beyond_data_end(info: ErrInfoExtraSeekR) ErrInfoExtra {
                return ErrInfoExtra{ .SEEK_READ_BEYOND_DATA_END = info };
            }
            pub inline fn seek_read_after_write(info: ErrInfoExtraSeekRW) ErrInfoExtra {
                return ErrInfoExtra{ .SEEK_READ_AFTER_WRITE = info };
            }
            pub inline fn seek_write_before_read(info: ErrInfoExtraSeekRW) ErrInfoExtra {
                return ErrInfoExtra{ .SEEK_WRITE_BEFORE_READ = info };
            }
            pub inline fn seek_write_before_data_start(info: ErrInfoExtraSeekW) ErrInfoExtra {
                return ErrInfoExtra{ .SEEK_WRITE_BEFORE_DATA_START = info };
            }
            pub inline fn seek_write_beyond_data_end(info: ErrInfoExtraSeekW) ErrInfoExtra {
                return ErrInfoExtra{ .SEEK_WRITE_BEYOND_DATA_END = info };
            }
            pub inline fn read_limit_before_start(info: ErrInfoExtraReadLimBeforeStart) ErrInfoExtra {
                return ErrInfoExtra{ .READ_LIMIT_BEFORE_START = info };
            }
            pub inline fn varint_too_large(info: ErrInfoExtraLargeVarint) ErrInfoExtra {
                return ErrInfoExtra{ .VARINT_TOO_LARGE = info };
            }
            pub inline fn reverse_endian_unsupported_type() ErrInfoExtra {
                return ErrInfoExtra{ .REVERSE_ENDIAN_UNSUPPORTED_TYPE = {} };
            }
        };

        pub const ErrInfoBytesElems = struct {
            /// The number of bytes read before the error occured.
            /// ONLY tracks actual bytes returned or actual read
            /// position change (depending on the operation)
            bytes_read: IDX = 0,
            /// The number of typed elements read before the error occured.
            /// ONLY tracks actual elements returned or actual read
            /// position change (depending on the operation)
            elements_read: IDX = 0,
            /// The number of bytes written before the error occured.
            /// ONLY tracks actual bytes inserted or actual write
            /// position change (depending on the operation)
            bytes_written: IDX = 0,
            /// The number of typed elements written before the error occured.
            /// ONLY tracks actual elements inserted or actual write
            /// position change (depending on the operation)
            elements_written: IDX = 0,
        };

        fn cbEnsureRootCapacity(ctx: *anyopaque, root_cap_needed: usize) void {
            const parent: *Self = @ptrCast(@alignCast(ctx));
            parent.ensure_root_capacity_for_sub(num_cast(root_cap_needed, IDX));
        }

        fn cbRefreshWriterView(ctx: *anyopaque, view_ptr: *anyopaque) void {
            const parent: *Self = @ptrCast(@alignCast(ctx));
            const view: *List.Slice = @ptrCast(@alignCast(view_ptr));
            parent.copy_root_to_writer_view(view);
        }

        fn cbRefreshReaderView(ctx: *anyopaque, view_ptr: *anyopaque) void {
            const parent: *Self = @ptrCast(@alignCast(ctx));
            const view: *List.SliceConst = @ptrCast(@alignCast(view_ptr));
            parent.copy_root_to_reader_view(view);
        }

        fn cbSyncWriterView(ctx: *anyopaque, view_ptr: *const anyopaque) void {
            const parent: *Self = @ptrCast(@alignCast(ctx));
            const view: *const List.Slice = @ptrCast(@alignCast(view_ptr));
            parent.sync_backing_from_list(view.*);
        }

        fn cbFillFromStream(ctx: *anyopaque, want: usize) anyerror!usize {
            if (comptime HAS_SOURCE_STREAM) {
                const parent: *Self = @ptrCast(@alignCast(ctx));
                const res = parent.fill_from_stream_bounded(num_cast(want, IDX));
                if (res.err) |e| return e;
                return @intCast(res.count);
            }
            return 0;
        }

        inline fn make_backing_hooks(self: *Self) BackingHooks {
            return .{
                .ctx = @ptrCast(self),
                .ensure_root_capacity = &cbEnsureRootCapacity,
                .refresh_writer_view = &cbRefreshWriterView,
                .refresh_reader_view = &cbRefreshReaderView,
                .sync_writer_view = &cbSyncWriterView,
                .fill_from_stream = &cbFillFromStream,
            };
        }

        inline fn copy_root_to_writer_view(self: *Self, view: *List.Slice) void {
            view.root_ptr = self.list.root_ptr;
            view.root_cap = self.list.root_cap;
            if (comptime LIST_DEF.INDEX_LAYOUT != .SERIAL_INDEXES) {
                view.root_offset = self.list.root_offset;
            }
            view.alloc = self.list.alloc;
            if (comptime LIST_DEF.INDEX_LAYOUT == .GAP_BUFFER) {
                if (comptime List.IS_REFERENCE) {
                    view.gap_len = self.list.gap_len;
                } else {
                    view.gap_len = num_cast(self.list.get_unused_space(), LIDX);
                }
            }
        }

        inline fn copy_root_to_reader_view(self: *Self, view: *List.SliceConst) void {
            if (comptime @TypeOf(view.root_ptr) == @TypeOf(self.list.root_ptr)) {
                view.root_ptr = self.list.root_ptr;
            } else {
                view.root_ptr = self.list.root_ptr.to_const();
            }
            view.root_cap = self.list.root_cap;
            if (comptime LIST_DEF.INDEX_LAYOUT != .SERIAL_INDEXES) {
                view.root_offset = self.list.root_offset;
            }
            view.alloc = self.list.alloc;
            if (comptime LIST_DEF.INDEX_LAYOUT == .GAP_BUFFER) {
                if (comptime List.IS_REFERENCE) {
                    view.gap_len = self.list.gap_len;
                } else {
                    view.gap_len = num_cast(self.list.get_unused_space(), LIDX);
                }
            }
        }

        inline fn refresh_list_view_from_hooks(self: *Self) void {
            if (comptime List.IS_REFERENCE) {
                if (self.backing_hooks) |h| {
                    if (comptime List.IS_MUTABLE) {
                        h.refresh_writer_view(h.ctx, @ptrCast(&self.list));
                    } else {
                        h.refresh_reader_view(h.ctx, @ptrCast(&self.list));
                    }
                }
            }
        }

        inline fn notify_owner_view_changed(self: *Self) void {
            if (comptime List.IS_REFERENCE and List.IS_MUTABLE) {
                if (self.backing_hooks) |h| {
                    h.sync_writer_view(h.ctx, @ptrCast(&self.list));
                }
            }
        }

        fn ensure_root_capacity_for_sub(self: *Self, root_cap_needed: IDX) void {
            if (comptime List.IS_REFERENCE) {
                if (self.backing_hooks) |h| {
                    h.ensure_root_capacity(h.ctx, @intCast(root_cap_needed));
                    self.refresh_list_view_from_hooks();
                    return;
                }
                assert_with_reason(num_cast(self.list.root_cap, IDX) >= root_cap_needed, @src(), "referenced backing list cannot grow without a parent backing it", .{});
            } else if (comptime CAN_GROW) {
                const old_cap: IDX = num_cast(self.list.get_cap(), IDX);
                self.list.grow_capacity_if_needed(root_cap_needed, .GROW_EXACT_NEEDED, self.passed_alloc);
                self.fill_new_capacity_bytes(old_cap);
            } else {
                assert_with_reason(num_cast(self.list.get_cap(), IDX) >= root_cap_needed, @src(), "backing list cannot grow in fixed mode", .{});
            }
        }

        fn sync_backing_from_list(self: *Self, view: anytype) void {
            const child_ptr = view.root_ptr;
            if (comptime @TypeOf(self.list.root_ptr) == @TypeOf(child_ptr)) {
                self.list.root_ptr = child_ptr;
            } else if (comptime List.IS_MUTABLE) {
                self.list.root_ptr = child_ptr.to_mutable();
            } else {
                self.list.root_ptr = child_ptr.to_const();
            }
            self.list.root_cap = view.root_cap;
            if (comptime LIST_DEF.INDEX_LAYOUT != .SERIAL_INDEXES) {
                self.list.root_offset = view.root_offset;
            }
            if (comptime LIST_DEF.INDEX_LAYOUT == .GAP_BUFFER and List.IS_REFERENCE) {
                self.list.gap_len = view.gap_len;
            }
            const child_start_abs: IDX = num_cast(view.slice_offset, IDX);
            const parent_start_abs: IDX = if (comptime List.IS_REFERENCE) num_cast(self.list.slice_offset, IDX) else 0;
            const child_start_local: IDX = if (child_start_abs >= parent_start_abs) child_start_abs - parent_start_abs else 0;
            const desired_len: IDX = child_start_local + num_cast(view.data_len, IDX);
            if (desired_len > num_cast(self.list.data_len, IDX)) {
                self.list.data_len = num_cast(desired_len, LIDX);
                self.notify_owner_view_changed();
            }
        }

        /// Synchronize this parent reader/writer's backing list metadata from a child sub view.
        pub fn sync_from_sub(self: *Self, sub: anytype) void {
            self.sync_backing_from_list(sub.list);
        }

        pub fn sync_from_sub_writer(self: *Self, sub: anytype) void {
            self.sync_backing_from_list(sub.list);
        }

        pub fn sync_from_sub_reader(self: *Self, sub: anytype) void {
            self.sync_backing_from_list(sub.list);
        }

        pub fn update_from_sub(self: *Self, sub: anytype) void {
            self.sync_backing_from_list(sub.list);
        }

        pub fn update_from_sub_writer(self: *Self, sub: anytype) void {
            self.sync_backing_from_list(sub.list);
        }

        pub fn update_from_sub_reader(self: *Self, sub: anytype) void {
            self.sync_backing_from_list(sub.list);
        }

        inline fn clear_err(self: *Self) void {
            self.err_info = null;
        }

        inline fn assert_read(comptime src: SourceLoc) void {
            ct_assert_with_reason(READ, src, "not in a read mode", .{});
        }
        inline fn assert_write(comptime src: SourceLoc) void {
            ct_assert_with_reason(WRITE, src, "not in a write mode", .{});
        }
        inline fn assert_can_grow(comptime src: SourceLoc) void {
            ct_assert_with_reason(CAN_GROW, src, "not in a growble mode", .{});
        }
        inline fn assert_no_read_remove(comptime src: SourceLoc) void {
            ct_assert_with_reason(!READ or !READS_REMOVE_BYTES, src, "not available when read operations remove bytes from the beginning of the list", .{});
        }
        inline fn assert_stream_in(comptime src: SourceLoc) void {
            ct_assert_with_reason(HAS_SOURCE_STREAM, src, "only available in `.READER_WITH_SOURCE_STREAM` mode when a std.Io.Reader source is given to stream additional data in as needed", .{});
        }
        inline fn assert_no_second_slice(comptime src: SourceLoc) void {
            ct_assert_with_reason(!SECOND_SLICE, src, "not available when the underlying List cannot return a single contiguous slice of any arbitrary byte range, and must return 1-2 logical slices of bytes (.RING_BUFFER or .GAP_BUFFER)", .{});
        }

        inline fn abs_read(self: Self) IDX {
            return self.absolute_base_pos + self.local_read_pos;
        }

        inline fn abs_write(self: Self) IDX {
            return self.absolute_base_pos + self.local_write_pos;
        }

        inline fn limit_violation_info(self: *const Self, comptime IS_WRITE: bool, requested_pos: i128, limit_pos: IDX) ErrInfoExtraLimitViolation {
            const local_pos: IDX = if (comptime IS_WRITE) self.local_write_pos else self.local_read_pos;
            return .{
                .current_local_pos = local_pos,
                .current_abs_pos = self.absolute_base_pos + local_pos,
                .requested_pos = requested_pos,
                .limit_pos = limit_pos,
            };
        }

        pub inline fn abs_read_pos(self: Self) IDX {
            assert_read(@src());
            return self.absolute_base_pos + self.local_read_pos;
        }

        pub inline fn abs_write_pos(self: Self) IDX {
            assert_write(@src());
            return self.absolute_base_pos + self.local_write_pos;
        }

        inline fn seek_info_r(self: *const Self, comptime ORIGIN: SeekOrigin, offset: SIDX) ErrInfoExtraSeekR {
            return switch (comptime ORIGIN) {
                .ABSOLUTE_POS => ErrInfoExtraSeekR.seek_from_absolute(self, self.absolute_base_pos + self.local_read_pos, offset),
                .FROM_READ_POS => ErrInfoExtraSeekR.seek_from_read(self, offset),
                .FROM_WRITE_POS => ErrInfoExtraSeekR.seek_from_write(self, offset),
                .FROM_START_OF_DATA => ErrInfoExtraSeekR.seek_from_start(self, offset),
                .FROM_END_OF_DATA => ErrInfoExtraSeekR.seek_from_end(self, offset),
            };
        }

        inline fn seek_info_w(self: *const Self, comptime ORIGIN: SeekOrigin, offset: SIDX) ErrInfoExtraSeekW {
            return switch (comptime ORIGIN) {
                .ABSOLUTE_POS => ErrInfoExtraSeekW.seek_from_absolute(self, self.absolute_base_pos + self.local_write_pos, offset),
                .FROM_READ_POS => ErrInfoExtraSeekW.seek_from_read(self, offset),
                .FROM_WRITE_POS => ErrInfoExtraSeekW.seek_from_write(self, offset),
                .FROM_START_OF_DATA => ErrInfoExtraSeekW.seek_from_start(self, offset),
                .FROM_END_OF_DATA => ErrInfoExtraSeekW.seek_from_end(self, offset),
            };
        }

        inline fn seek_info_rw(self: *const Self, comptime ORIGIN: SeekOrigin, offset: SIDX) ErrInfoExtraSeekRW {
            return switch (comptime ORIGIN) {
                .ABSOLUTE_POS => ErrInfoExtraSeekRW.seek_from_absolute(self, self.absolute_base_pos + self.local_read_pos, offset),
                .FROM_READ_POS => ErrInfoExtraSeekRW.seek_from_read(self, offset),
                .FROM_WRITE_POS => ErrInfoExtraSeekRW.seek_from_write(self, offset),
                .FROM_START_OF_DATA => ErrInfoExtraSeekRW.seek_from_start(self, offset),
                .FROM_END_OF_DATA => ErrInfoExtraSeekRW.seek_from_end(self, offset),
            };
        }

        pub fn init(list: *List, passed_alloc: PassedAlloc, source_stream: SourceStream, extra: InitExtraOpts) Self {
            var result = Self{
                .list = if (comptime List.IS_REFERENCE) list.* else list,
                .passed_alloc = passed_alloc,
                .source_stream = source_stream,
                .absolute_base_pos = extra.absolute_base_position,
            };
            if (comptime HAS_LOWER_LIMIT) result.lower_limit = extra.lower_limit;
            if (comptime HAS_UPPER_LIMIT) result.upper_limit = extra.upper_limit;
            if (comptime HAS_LOWER_LIMIT and HAS_UPPER_LIMIT) {
                assert_with_reason(result.lower_limit <= result.upper_limit, @src(), "lower limit {d} must be <= upper limit {d}", .{ result.lower_limit, result.upper_limit });
            }
            return result;
        }

        /// Serializes `value` (a pointer to the root value) into this writer using the
        /// canonical deterministic format. The root object address is registered as pointer node 0.
        /// Pointer targets are deep-copied; shared references and cycles are preserved in the format.
        /// Internal traversal tables use the supplied temporary allocator.
        pub fn serialize(
            self: *Self,
            value: anytype,
            options: SerializeOptions,
            comptime TEMP_ALLOC_SOURCE: AllocSource,
            temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE),
            passed_temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE).PassedAlloc,
        ) anyerror!void {
            if (comptime !WRITE) @compileError("serialize requires a ByteReaderWriter mode with write support");
            try Serial.serialize_root(SERIALIZER_DEF(TEMP_ALLOC_SOURCE), self, value, options, TEMP_ALLOC_SOURCE, temp_alloc, passed_temp_alloc);
        }

        /// Deserializes directly into `dest` (a pointer to the destination value) so object and
        /// root addresses stay stable for self-referential pointers. Default pointer/slice
        /// allocations use `data_alloc` with `passed_data_alloc`; internal traversal tables use
        /// `temp_alloc` with `passed_temp_alloc`. On error all context-tracked allocations are
        /// freed. On success, ownership of decoded allocations is left to the caller.
        pub fn deserialize(
            self: *Self,
            dest: anytype,
            options: DeserializeOptions,
            comptime DATA_ALLOC_SOURCE: AllocSource,
            data_alloc: AllocAdapter(DATA_ALLOC_SOURCE),
            passed_data_alloc: AllocAdapter(DATA_ALLOC_SOURCE).PassedAlloc,
            comptime TEMP_ALLOC_SOURCE: AllocSource,
            temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE),
            passed_temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE).PassedAlloc,
        ) anyerror!void {
            if (comptime !READ) @compileError("deserialize requires a ByteReaderWriter mode with read support");
            try Serial.deserialize_root(SERIALIZER_DEF(TEMP_ALLOC_SOURCE), self, dest, options, DATA_ALLOC_SOURCE, data_alloc, passed_data_alloc, TEMP_ALLOC_SOURCE, temp_alloc, passed_temp_alloc);
        }

        pub inline fn make_error(self: *Self, op: Op, err: anyerror, info: ErrInfoExtra, counts: ErrInfoBytesElems, comptime PAYLOAD: type) anyerror!PAYLOAD {
            if (self.err_info == null) {
                self.err_info = ErrorInfo{
                    .op = op,
                    .err = err,
                    .info = info,
                    .count = counts,
                };
            }
            return err;
        }

        pub const BytesElements = struct {
            bytes: IDX,
            elems: IDX,
            offset_from_original_pos_to_start_pos: SIDX,
        };
        pub const BytesElementsByteView = struct {
            bytes: IDX,
            elems: IDX,
            view: ByteView,
            offset_from_original_pos_to_start_pos: SIDX,
        };
        pub fn BytesElementsElemViewContig(comptime T: type) type {
            return struct {
                bytes: IDX,
                elems: IDX,
                view: ElemViewContig(T),
                offset_from_original_pos_to_start_pos: SIDX,
            };
        }
        pub fn BytesElementsElemViewSplit(comptime T: type) type {
            return struct {
                bytes: IDX,
                elems: IDX,
                view: ElemViewSplit(T),
                offset_from_original_pos_to_start_pos: SIDX,
            };
        }
        pub const BytesElementsSubReader = struct {
            bytes: IDX,
            elems: IDX,
            sub_reader: SubReader,
            offset_from_original_pos_to_start_pos: SIDX,
        };
        pub const BytesElementsSubWriter = struct {
            bytes: IDX,
            elems: IDX,
            sub_reader: SubWriter,
            offset_from_original_pos_to_start_pos: SIDX,
        };

        pub const BytesElementsSubReaderWriter = struct {
            bytes: IDX,
            elems: IDX,
            sub_reader_writer: SubReaderWriter,
            offset_from_original_pos_to_start_pos: SIDX,
        };

        pub const ByteView = if (List.IS_MUTABLE) (if (SECOND_SLICE) [2][]u8 else []u8) else (if (SECOND_SLICE) [2][]const u8 else []const u8);
        /// A view of elements of type `T` directly over the byte buffer. The elements are only
        /// guaranteed to be aligned to 1 byte, not to `@alignOf(T)`.
        pub fn ElemViewContig(comptime T: type) type {
            return if (List.IS_MUTABLE) []align(1) T else []align(1) const T;
        }
        /// A view of elements of type `T` directly over the byte buffer. The elements are only
        /// guaranteed to be aligned to 1 byte, not to `@alignOf(T)`.
        pub fn ElemViewSplit(comptime T: type) type {
            ct_assert_with_reason(@sizeOf(T) == 1, @src(), "only available for elements that are 1 byte in size", .{});
            return if (List.IS_MUTABLE) (if (SECOND_SLICE) [2][]align(1) T else []align(1) T) else (if (SECOND_SLICE) [2][]align(1) const T else []align(1) const T);
        }

        const ErrorAndCount = struct {
            err: ?anyerror = null,
            count: IDX = 0,

            pub fn new_err(e: anyerror) ErrorAndCount {
                return ErrorAndCount{ .err = e };
            }
            pub fn new_err_count(e: anyerror, cnt: IDX) ErrorAndCount {
                return ErrorAndCount{ .err = e, .count = cnt };
            }
            pub fn new_count(cnt: IDX) ErrorAndCount {
                return ErrorAndCount{ .count = cnt };
            }

            pub fn has_err(self: ErrorAndCount) bool {
                return self.err != null;
            }
        };

        fn fill_from_stream_bounded(self: *Self, want_bytes: IDX) ErrorAndCount {
            if (comptime List.IS_REFERENCE) {
                if (self.backing_hooks) |h| {
                    const got = h.fill_from_stream(h.ctx, @intCast(want_bytes)) catch |e| return .new_err(e);
                    self.refresh_list_view_from_hooks();
                    if (got > 0) {
                        const old_len: IDX = @intCast(self.list.get_len());
                        const new_len: IDX = @min(old_len +| @as(IDX, @intCast(got)), num_cast(self.list.get_cap(), IDX));
                        if (new_len > old_len) {
                            self.list.data_len = num_cast(new_len, LIDX);
                            self.notify_owner_view_changed();
                        }
                    }
                    return .new_count(@intCast(got));
                }
                return .new_count(0);
            }
            var want = want_bytes;
            if (comptime HAS_UPPER_LIMIT) {
                const len_now: IDX = @intCast(self.list.get_len());
                if (len_now >= self.upper_limit) return .new_count(0);
                want = @min(want, self.upper_limit - len_now);
            }
            if (want == 0) return .new_count(0);
            if (self.list.get_unused_space() < num_cast(want, LIDX)) {
                var new_cap: IDX = num_cast(self.list.get_len(), IDX) +| want +| num_cast(RW_DEF.GROWTH_CHUNK_SIZE, IDX);
                if (comptime HAS_UPPER_LIMIT) new_cap = @min(new_cap, self.upper_limit);
                self.list.grow(@intCast(new_cap), .GROW_EXACT_NEEDED, self.passed_alloc);
            }
            const unused_slices = self.list.zig_split_slices_in_order_unused();
            const need_read_1 = @min(num_cast(unused_slices[0].len, IDX), want);
            const need_read_2 = want - need_read_1;
            const got_read_1 = @as(*std.Io.Reader, self.source_stream).readSliceShort(unused_slices[0][0..need_read_1]) catch |e| return .new_err(e);
            self.list.incr_len_unchecked(@intCast(got_read_1));
            const got_read_2 = if (got_read_1 == need_read_1 and need_read_2 > 0) (@as(*std.Io.Reader, self.source_stream).readSliceShort(unused_slices[1][0..need_read_2]) catch |e| return .new_err_count(e, @intCast(got_read_1))) else 0;
            self.list.incr_len_unchecked(@intCast(got_read_2));
            const got_read = num_cast(got_read_1 + got_read_2, IDX);
            return .new_count(got_read);
        }

        fn fill_from_stream_unbounded(self: *Self) ErrorAndCount {
            var result = ErrorAndCount{};
            const base_chunk: IDX = @max(GROWTH, 1);
            while (true) {
                var chunk: IDX = base_chunk;
                if (comptime HAS_UPPER_LIMIT) {
                    const len_now: IDX = @intCast(self.list.get_len());
                    if (len_now >= self.upper_limit) break;
                    chunk = @min(chunk, self.upper_limit - len_now);
                }
                const this_result = self.fill_from_stream_bounded(chunk);
                result.count += this_result.count;
                if (this_result.err) |e| {
                    result.err = e;
                    break;
                }
                if (this_result.count < chunk) break;
            }
            return result;
        }

        inline fn available_to_read_without_stream_in(self: *const Self) IDX {
            return num_cast(self.list.get_len(), IDX) - self.local_read_pos;
        }
        inline fn available_to_read_without_stream_in_from(self: *const Self, pos: IDX) IDX {
            return num_cast(self.list.get_len(), IDX) - pos;
        }

        inline fn copy_to_dest(noalias src_1: [*]const u8, len_1: usize, noalias src_2: [*]const u8, len_2: usize, noalias dst: [*]u8, comptime ORDER: Order) void {
            Utils.Mem.memcopy_special(if (SECOND_SLICE) ._2_SOURCES else ._1_SOURCE, src_1, len_1, if (SECOND_SLICE) src_2 else {}, if (SECOND_SLICE) len_2 else {}, ._1_DEST, dst, len_1 + (if (SECOND_SLICE) len_2 else 0), {}, {}, ORDER);
        }

        inline fn read_to_dest_at(self: *Self, read_pos: IDX, count: IDX, dest: [*]u8, comptime ORDER: Order) void {
            const slices = self.get_read_slices_from(read_pos, count);
            copy_to_dest(slices[0].ptr, slices[0].len, slices[1].ptr, slices[1].len, dest, ORDER);
        }
        inline fn read_to_dest(self: *Self, count: IDX, dest: [*]u8, comptime ORDER: Order) void {
            self.read_to_dest_at(self.local_read_pos, count, dest, ORDER);
        }

        inline fn get_read_byte_view(self: *const Self, bytes: IDX) ByteView {
            if (comptime List.IS_MUTABLE) {
                if (comptime SECOND_SLICE) {
                    return self.list.zig_split_slices_in_order(@intCast(self.local_read_pos), @intCast(self.local_read_pos + bytes));
                } else {
                    return self.list.zig_slice(@intCast(self.local_read_pos), @intCast(self.local_read_pos + bytes));
                }
            } else {
                if (comptime SECOND_SLICE) {
                    return self.list.zig_split_slices_in_order_const(@intCast(self.local_read_pos), @intCast(self.local_read_pos + bytes));
                } else {
                    return self.list.zig_slice_const(@intCast(self.local_read_pos), @intCast(self.local_read_pos + bytes));
                }
            }
        }
        inline fn get_read_elem_view(self: *const Self, comptime T: type, byte_count: IDX, elem_count: usize) ElemViewContig(T) {
            assert_no_second_slice(@src());
            const read_start = num_cast(self.local_read_pos, LIDX);
            const read_end = read_start + num_cast(byte_count, LIDX);
            if (comptime List.IS_MUTABLE) {
                const byte_slice = self.list.zig_slice(read_start, read_end);
                const elem_ptr: [*]align(1) T = @ptrCast(byte_slice.ptr);
                return elem_ptr[0..elem_count];
            } else {
                const byte_slice = self.list.zig_slice_const(read_start, read_end);
                const elem_ptr: [*]align(1) const T = @ptrCast(byte_slice.ptr);
                return elem_ptr[0..elem_count];
            }
        }
        inline fn get_write_byte_view(self: *const Self, bytes: IDX) ByteView {
            if (comptime List.IS_MUTABLE) {
                if (comptime SECOND_SLICE) {
                    return self.list.zig_split_slices_in_order(@intCast(self.local_write_pos), @intCast(self.local_write_pos + bytes));
                } else {
                    return self.list.zig_slice(@intCast(self.local_write_pos), @intCast(self.local_write_pos + bytes));
                }
            } else {
                if (comptime SECOND_SLICE) {
                    return self.list.zig_split_slices_in_order_const(@intCast(self.local_write_pos), @intCast(self.local_write_pos + bytes));
                } else {
                    return self.list.zig_slice_const(@intCast(self.local_write_pos), @intCast(self.local_write_pos + bytes));
                }
            }
        }

        pub inline fn ReadOpDest(comptime USAGE: ReadOpUsage, comptime T: type) type {
            return switch (comptime USAGE) {
                .COPY => struct {
                    const SelfReadOpDest = @This();
                    dest: [*]T,

                    pub inline fn to_dest(dest: [*]T) SelfReadOpDest {
                        return SelfReadOpDest{ .dest = dest };
                    }
                    pub inline fn to_dest_single(dest: *T) SelfReadOpDest {
                        return SelfReadOpDest{ .dest = @ptrCast(dest) };
                    }
                },
                else => void,
            };
        }

        pub inline fn ReadOpResult(comptime USAGE: ReadOpUsage, comptime ELEM: OpElem, comptime ENC: OpEncoding) type {
            return switch (comptime USAGE) {
                .COPY, .IGNORE => BytesElements,
                .VIEW => switch (comptime ELEM) {
                    .BYTES => BytesElementsByteView,
                    .TYPES => |T| switch (comptime ENC) {
                        .NO_ENCODING, .LITTLE_ENDIAN_BYTE_ORDER, .BIG_ENDIAN_BYTE_ORDER => if (comptime @sizeOf(T) == 1) BytesElementsElemViewSplit(T) else BytesElementsElemViewContig(T),
                        .VARINT_ENCODING, .VARINT_ZIGZAG_ENCODING => BytesElementsByteView,
                    },
                },
                .MAKE_SUB_READER_FOR => BytesElementsSubReader,
                .MAKE_SUB_READER_WRITER_FOR => BytesElementsSubReaderWriter,
            };
        }
        pub inline fn WriteOpResult(comptime USAGE: WriteOpUsage, comptime ELEM: OpElem, comptime ENC: OpEncoding) type {
            return switch (comptime USAGE) {
                .COPY, .IGNORE => BytesElements,
                .VIEW => switch (comptime ELEM) {
                    .BYTES => BytesElementsByteView,
                    .TYPES => |T| switch (comptime ENC) {
                        .NO_ENCODING, .LITTLE_ENDIAN_BYTE_ORDER, .BIG_ENDIAN_BYTE_ORDER => if (comptime @sizeOf(T) == 1) BytesElementsElemViewSplit(T) else BytesElementsElemViewContig(T),
                        .VARINT_ENCODING, .VARINT_ZIGZAG_ENCODING => BytesElementsByteView,
                    },
                },
                .MAKE_SUB_WRITER_FOR => BytesElementsSubWriter,
                .MAKE_SUB_READER_WRITER_FOR => BytesElementsSubReaderWriter,
            };
        }

        pub inline fn WriteOpSrc(comptime USAGE: WriteOpUsage, comptime T: type) type {
            return switch (comptime USAGE) {
                .COPY => struct {
                    const SelfWriteOpDest = @This();
                    src: [*]const T,

                    pub inline fn from_src(src: [*]const T) SelfWriteOpDest {
                        return SelfWriteOpDest{ .src = src };
                    }
                    pub inline fn from_src_single(src: *const T) SelfWriteOpDest {
                        return SelfWriteOpDest{ .src = @ptrCast(src) };
                    }
                },
                else => void,
            };
        }

        fn ReadValueOutcome(comptime T: type) type {
            return union(enum) {
                value: struct { v: T, bytes: IDX },
                out_of_data: void,
                out_of_limit: void,
                out_of_write: void,
                stream_error: anyerror,
                varint_too_large: ErrInfoExtraLargeVarint,
            };
        }

        inline fn counts_from(total_bytes: IDX, total_elems: IDX) ErrInfoBytesElems {
            return .{
                .bytes_read = total_bytes,
                .elements_read = total_elems,
            };
        }

        inline fn read_beyond_write_info(self: *const Self, read_pos: IDX, required_bytes: IDX, available_bytes: IDX) ErrInfoExtraReadOutOfDataWriteLim {
            const saved = ErrSavedBytes.first_last_from(self.get_read_slices_from(read_pos, available_bytes));
            return .{
                .current_abs_read_pos = self.absolute_base_pos + self.local_read_pos,
                .current_read_pos = self.local_read_pos,
                .current_write_pos = self.local_write_pos,
                .requested_read_pos = read_pos,
                .required_bytes_after_requested_read_pos = required_bytes,
                .available_bytes_after_requested_read_pos = available_bytes,
                .first_available_bytes = saved[0],
                .last_available_bytes = saved[1],
            };
        }

        fn load_static_value_at(self: *Self, comptime T: type, start_pos: IDX, comptime ORDER: Order, comptime STREAM_IN: bool) ReadValueOutcome(T) {
            const T_SIZE: IDX = @intCast(@sizeOf(T));
            if (comptime HAS_UPPER_LIMIT) {
                if (start_pos > self.upper_limit or T_SIZE > self.upper_limit - start_pos) return .{ .out_of_limit = {} };
            }
            const len_now: IDX = @intCast(self.list.get_len());
            const available: IDX = if (start_pos < len_now) len_now - start_pos else 0;
            if (available < T_SIZE) {
                if (comptime HAS_SOURCE_STREAM and STREAM_IN) {
                    const need = T_SIZE - available;
                    const fill_result = self.fill_from_stream_bounded(need);
                    if (fill_result.err) |e| return .{ .stream_error = e };
                    if (fill_result.count < need) return .{ .out_of_data = {} };
                } else {
                    return .{ .out_of_data = {} };
                }
            }
            var tmp: T = undefined;
            if (comptime ORDER == .SAME_ORDER) {
                self.read_to_dest_at(start_pos, T_SIZE, @ptrCast(&tmp), .SAME_ORDER);
            } else {
                self.read_to_type(T, &tmp, start_pos, .READ_OP, ORDER) catch unreachable;
            }
            return .{ .value = .{ .v = tmp, .bytes = T_SIZE } };
        }

        fn load_varint_value_at(self: *Self, comptime T: type, comptime MODE: ReadTypedMode, start_pos: IDX, limit_pos: ?IDX, comptime STREAM_IN: bool) ReadValueOutcome(T) {
            const effective_limit: ?IDX = if (comptime HAS_UPPER_LIMIT) blk: {
                if (limit_pos) |lim| break :blk @min(lim, self.upper_limit);
                break :blk self.upper_limit;
            } else limit_pos;
            const AS_UINT: TypedAsUintInfo = comptime typed_as_uint_info(T);
            const INT = @Int(.unsigned, AS_UINT.UINT_SIZE_BITS);
            const MAX_VARINT_BYTES: usize = (AS_UINT.UINT_SIZE_BITS + 6) / 7;
            var tmp: T = undefined;
            const tmp_ints: [*]align(1) INT = @ptrCast(&tmp);
            var pos: IDX = start_pos;
            var prim_idx: usize = 0;
            while (prim_idx < AS_UINT.UINT_ELEM_COUNT) : (prim_idx += 1) {
                var raw: INT = 0;
                var bytes_for_elem: usize = 0;
                while (true) {
                    if (effective_limit) |lim| {
                        if (pos >= lim) return .{ .out_of_limit = {} };
                    }
                    if (comptime FORCE_READ_BEFORE_WRITE) {
                        if (pos >= self.local_write_pos) return .{ .out_of_write = {} };
                    }
                    const len_now: IDX = @intCast(self.list.get_len());
                    if (pos >= len_now) {
                        if (comptime HAS_SOURCE_STREAM and STREAM_IN) {
                            const fill_result = self.fill_from_stream_bounded(1);
                            if (fill_result.err) |e| return .{ .stream_error = e };
                            if (fill_result.count < 1) return .{ .out_of_data = {} };
                        } else {
                            return .{ .out_of_data = {} };
                        }
                    }
                    const byte: u8 = self.list.get_many_item_ptr_const(num_cast(pos, LIDX))[0];
                    const data: INT = @intCast(byte & VARINT_DATA);
                    const max_val: INT = comptime math.maxInt(INT);
                    const max_high: INT = max_val >> 7;
                    const max_low: INT = max_val & 0x7f;
                    if (raw > max_high or (raw == max_high and data > max_low)) {
                        return .{ .varint_too_large = .{
                            .current_abs_read_pos = self.absolute_base_pos + self.local_read_pos,
                            .current_read_pos = self.local_read_pos,
                            .requested_read_pos = start_pos,
                            .read_pos_of_bad_elem = pos,
                            .elem_idx_of_bad_elem = @intCast(prim_idx),
                            .max_varint_bytes_for_type = @intCast(MAX_VARINT_BYTES),
                            .found_varint_bytes_for_type = @intCast(bytes_for_elem + 1),
                            .max_value_of_last_varint_byte = @intCast(max_low),
                            .found_value_of_last_varint_byte = @intCast(data),
                        } };
                    }
                    raw = (raw << 7) | data;
                    pos += 1;
                    bytes_for_elem += 1;
                    if ((byte & VARINT_CONTINUE) != VARINT_CONTINUE) break;
                    if (bytes_for_elem >= MAX_VARINT_BYTES) {
                        return .{ .varint_too_large = .{
                            .current_abs_read_pos = self.absolute_base_pos + self.local_read_pos,
                            .current_read_pos = self.local_read_pos,
                            .requested_read_pos = start_pos,
                            .read_pos_of_bad_elem = pos - 1,
                            .elem_idx_of_bad_elem = @intCast(prim_idx),
                            .max_varint_bytes_for_type = @intCast(MAX_VARINT_BYTES),
                            .found_varint_bytes_for_type = @intCast(bytes_for_elem),
                            .max_value_of_last_varint_byte = @intCast(max_low),
                            .found_value_of_last_varint_byte = @intCast(data),
                        } };
                    }
                }
                if (comptime MODE == .VARINT_ZIGZAG) {
                    raw = Math.zig_zag_decode(INT, raw);
                }
                tmp_ints[prim_idx] = raw;
            }
            return .{ .value = .{ .v = tmp, .bytes = pos - start_pos } };
        }

        inline fn get_byte_view_at(self: *const Self, read_pos: IDX, bytes: IDX) ByteView {
            if (comptime List.IS_MUTABLE) {
                if (comptime SECOND_SLICE) {
                    return self.list.zig_split_slices_in_order(@intCast(read_pos), @intCast(read_pos + bytes));
                } else {
                    return self.list.zig_slice(@intCast(read_pos), @intCast(read_pos + bytes));
                }
            } else {
                if (comptime SECOND_SLICE) {
                    return self.list.zig_split_slices_in_order_const(@intCast(read_pos), @intCast(read_pos + bytes));
                } else {
                    return self.list.zig_slice_const(@intCast(read_pos), @intCast(read_pos + bytes));
                }
            }
        }

        inline fn get_elem_view_contig_at(self: *const Self, comptime T: type, start_pos: IDX, byte_count: IDX, elem_count: usize) ElemViewContig(T) {
            assert_no_second_slice(@src());
            const read_start = num_cast(start_pos, LIDX);
            const read_end = read_start + num_cast(byte_count, LIDX);
            if (comptime List.IS_MUTABLE) {
                const byte_slice = self.list.zig_slice(read_start, read_end);
                const elem_ptr: [*]align(1) T = @ptrCast(byte_slice.ptr);
                return elem_ptr[0..elem_count];
            } else {
                const byte_slice = self.list.zig_slice_const(read_start, read_end);
                const elem_ptr: [*]align(1) const T = @ptrCast(byte_slice.ptr);
                return elem_ptr[0..elem_count];
            }
        }

        inline fn get_elem_view_split_at(self: *const Self, comptime T: type, start_pos: IDX, byte_count: IDX, elem_count: usize) ElemViewSplit(T) {
            ct_assert_with_reason(@sizeOf(T) == 1, @src(), "only available for elements that are 1 byte in size", .{});
            if (comptime List.IS_MUTABLE) {
                if (comptime SECOND_SLICE) {
                    const slices = self.list.zig_split_slices_in_order(@intCast(start_pos), @intCast(start_pos + byte_count));
                    const p0: [*]align(1) T = @ptrCast(slices[0].ptr);
                    const p1: [*]align(1) T = @ptrCast(slices[1].ptr);
                    return .{ p0[0..slices[0].len], p1[0..slices[1].len] };
                } else {
                    const bytes = self.list.zig_slice(@intCast(start_pos), @intCast(start_pos + byte_count));
                    const p: [*]align(1) T = @ptrCast(bytes.ptr);
                    return p[0..elem_count];
                }
            } else {
                if (comptime SECOND_SLICE) {
                    const slices = self.list.zig_split_slices_in_order_const(@intCast(start_pos), @intCast(start_pos + byte_count));
                    const p0: [*]align(1) const T = @ptrCast(slices[0].ptr);
                    const p1: [*]align(1) const T = @ptrCast(slices[1].ptr);
                    return .{ p0[0..slices[0].len], p1[0..slices[1].len] };
                } else {
                    const bytes = self.list.zig_slice_const(@intCast(start_pos), @intCast(start_pos + byte_count));
                    const p: [*]align(1) const T = @ptrCast(bytes.ptr);
                    return p[0..elem_count];
                }
            }
        }

        inline fn build_read_op_result(
            self: *Self,
            comptime USAGE: ReadOpUsage,
            comptime ELEM: OpElem,
            comptime ENC: OpEncoding,
            start_pos: IDX,
            bytes: IDX,
            elems: IDX,
            offset_from_original_pos_to_start_pos: SIDX,
        ) ReadOpResult(USAGE, ELEM, ENC) {
            return switch (comptime USAGE) {
                .COPY, .IGNORE => .{ .bytes = bytes, .elems = elems, .offset_from_original_pos_to_start_pos = offset_from_original_pos_to_start_pos },
                .VIEW => switch (comptime ELEM) {
                    .BYTES => .{
                        .bytes = bytes,
                        .elems = elems,
                        .view = self.get_byte_view_at(start_pos, bytes),
                        .offset_from_original_pos_to_start_pos = offset_from_original_pos_to_start_pos,
                    },
                    .TYPES => |T| switch (comptime ENC) {
                        .VARINT_ENCODING, .VARINT_ZIGZAG_ENCODING => .{
                            .bytes = bytes,
                            .elems = elems,
                            .view = self.get_byte_view_at(start_pos, bytes),
                            .offset_from_original_pos_to_start_pos = offset_from_original_pos_to_start_pos,
                        },
                        .NO_ENCODING, .LITTLE_ENDIAN_BYTE_ORDER, .BIG_ENDIAN_BYTE_ORDER => if (comptime @sizeOf(T) == 1) .{
                            .bytes = bytes,
                            .elems = elems,
                            .view = self.get_elem_view_split_at(T, start_pos, bytes, @intCast(elems)),
                            .offset_from_original_pos_to_start_pos = offset_from_original_pos_to_start_pos,
                        } else .{
                            .bytes = bytes,
                            .elems = elems,
                            .view = self.get_elem_view_contig_at(T, start_pos, bytes, @intCast(elems)),
                            .offset_from_original_pos_to_start_pos = offset_from_original_pos_to_start_pos,
                        },
                    },
                },
                .MAKE_SUB_READER_FOR => blk: {
                    var sub = SubReader{
                        .list = self.list.slice_const(@intCast(start_pos), num_cast(start_pos, LIDX) + num_cast(bytes, LIDX)),
                        .absolute_base_pos = self.absolute_base_pos + start_pos,
                        .lower_limit = 0,
                        .upper_limit = bytes,
                        .backing_hooks = self.make_backing_hooks(),
                    };
                    if (comptime HAS_SOURCE_STREAM) {
                        sub.source_stream = self.source_stream;
                        sub.passed_alloc = self.passed_alloc;
                    }
                    break :blk .{
                        .bytes = bytes,
                        .elems = elems,
                        .sub_reader = sub,
                        .offset_from_original_pos_to_start_pos = offset_from_original_pos_to_start_pos,
                    };
                },
                .MAKE_SUB_READER_WRITER_FOR => blk: {
                    var sub = SubReaderWriter{
                        .list = self.list.slice(@intCast(start_pos), num_cast(start_pos, LIDX) + num_cast(bytes, LIDX)),
                        .absolute_base_pos = self.absolute_base_pos + start_pos,
                        .lower_limit = 0,
                        .upper_limit = bytes,
                        .backing_hooks = self.make_backing_hooks(),
                    };
                    if (comptime CAN_GROW) sub.passed_alloc = self.passed_alloc;
                    break :blk .{
                        .bytes = bytes,
                        .elems = elems,
                        .sub_reader_writer = sub,
                        .offset_from_original_pos_to_start_pos = offset_from_original_pos_to_start_pos,
                    };
                },
            };
        }

        inline fn apply_read_op_advance(self: *Self, start_pos: IDX, bytes: IDX) void {
            const target = start_pos + bytes;
            if (comptime READS_REMOVE_BYTES) {
                if (target > self.local_read_pos) {
                    self.advance_read_pos(target - self.local_read_pos);
                } else if (target < self.local_read_pos) {
                    self.local_read_pos = target;
                }
            } else {
                self.local_read_pos = target;
            }
        }

        inline fn written_counts_from(total_bytes: IDX, total_elems: IDX) ErrInfoBytesElems {
            return .{
                .bytes_written = total_bytes,
                .elements_written = total_elems,
            };
        }

        inline fn write_out_of_space_info(self: *const Self, requested_pos: IDX, required_bytes: IDX, available_bytes: IDX) ErrInfoExtraWriteOutOfSpace {
            return .{
                .current_abs_write_pos = self.absolute_base_pos + self.local_write_pos,
                .current_write_pos = self.local_write_pos,
                .requested_write_pos = requested_pos,
                .required_bytes_after_requested_write_pos = required_bytes,
                .available_bytes_after_requested_write_pos = available_bytes,
            };
        }

        inline fn fill_new_capacity_bytes(self: *Self, old_cap: IDX) void {
            if (comptime FILL_NEWLY_ALLOCATED_BYTES) |fill_val| {
                const new_cap: IDX = num_cast(self.list.get_cap(), IDX);
                if (new_cap <= old_cap) return;
                const len_now: IDX = num_cast(self.list.get_len(), IDX);
                var skip: usize = @intCast(old_cap - len_now);
                const unused = self.list.zig_split_slices_in_order_unused();
                inline for (0..2) |i| {
                    const sl = unused[i];
                    if (skip >= sl.len) {
                        skip -= sl.len;
                    } else {
                        @memset(sl[skip..], fill_val);
                        skip = 0;
                    }
                }
            }
        }

        inline fn grow_write_range(self: *Self, required_end: IDX) void {
            if (comptime CAN_GROW) {
                const cap_now = num_cast(self.list.get_cap(), IDX);
                if (required_end > cap_now) {
                    var target: IDX = required_end +| num_cast(GROWTH, IDX);
                    if (comptime HAS_UPPER_LIMIT) {
                        target = @min(target, self.upper_limit);
                        if (target < required_end) target = required_end;
                    }
                    const root_target: IDX = if (comptime List.IS_REFERENCE) num_cast(self.list.slice_offset, IDX) +| target else target;
                    self.ensure_root_capacity_for_sub(root_target);
                    if (comptime List.IS_REFERENCE) self.refresh_list_view_from_hooks();
                    self.fill_new_capacity_bytes(cap_now);
                }
            }
        }

        inline fn ensure_write_len(self: *Self, end_pos: IDX) void {
            const old_len: IDX = num_cast(self.list.get_len(), IDX);
            if (end_pos > old_len) {
                self.list.set_len(num_cast(end_pos, LIDX));
                if (comptime FILL_NEWLY_ALLOCATED_BYTES) |fill_val| {
                    self.list.memset_range(fill_val, num_cast(old_len, LIDX), num_cast(end_pos, LIDX));
                }
                self.notify_owner_view_changed();
            }
        }

        inline fn write_to_dest_at(self: *Self, write_pos: IDX, src: [*]const u8, count: IDX) void {
            if (count == 0) return;
            const start = num_cast(write_pos, LIDX);
            const end = num_cast(write_pos + count, LIDX);
            const slices = self.list.zig_split_slices_in_order(start, end);
            const src_len: usize = @intCast(count);
            if (comptime SECOND_SLICE) {
                Utils.Mem.memcopy_special(._1_SOURCE, src, src_len, {}, {}, ._2_DESTS, slices[0].ptr, slices[0].len, slices[1].ptr, slices[1].len, .SAME_ORDER);
            } else {
                Utils.Mem.memcopy_special(._1_SOURCE, src, src_len, {}, {}, ._1_DEST, slices[0].ptr, slices[0].len, {}, {}, .SAME_ORDER);
            }
        }

        fn write_from_type(self: *Self, comptime T: type, src: *const T, write_pos: IDX, comptime ORDER: Order) void {
            const total_bytes: IDX = @intCast(@sizeOf(T));
            if (comptime ORDER == .SAME_ORDER) {
                self.write_to_dest_at(write_pos, @ptrCast(src), total_bytes);
                return;
            }
            const AS_UINT: TypedAsUintInfo = comptime typed_as_uint_info(T);
            const INT = @Int(.unsigned, AS_UINT.UINT_SIZE_BITS);
            const VEC = @Vector(AS_UINT.UINT_ELEM_COUNT, INT);
            var tmp: T = undefined;
            const src_vec: *align(1) const VEC = @ptrCast(src);
            const dst_vec: *align(1) VEC = @ptrCast(&tmp);
            dst_vec.* = @byteSwap(src_vec.*);
            self.write_to_dest_at(write_pos, @ptrCast(&tmp), total_bytes);
        }

        inline fn varint_encoded_len_raw(comptime INT: type, raw_in: INT) IDX {
            var raw = raw_in;
            var len: IDX = 1;
            while (true) {
                raw >>= 7;
                if (raw == 0) break;
                len += 1;
            }
            return len;
        }

        fn varint_elem_byte_len(self: *const Self, comptime T: type, comptime MODE: ReadTypedMode, src: *const T) IDX {
            _ = self;
            const AS_UINT: TypedAsUintInfo = comptime typed_as_uint_info(T);
            const INT = @Int(.unsigned, AS_UINT.UINT_SIZE_BITS);
            const src_ints: [*]align(1) const INT = @ptrCast(src);
            var total: IDX = 0;
            var prim_idx: usize = 0;
            while (prim_idx < AS_UINT.UINT_ELEM_COUNT) : (prim_idx += 1) {
                var raw: INT = src_ints[prim_idx];
                if (comptime MODE == .VARINT_ZIGZAG) {
                    raw = Math.zig_zag_encode(raw);
                }
                total += varint_encoded_len_raw(INT, raw);
            }
            return total;
        }

        fn write_varint_elem_at(self: *Self, comptime T: type, comptime MODE: ReadTypedMode, src: *const T, write_pos: IDX) IDX {
            const AS_UINT: TypedAsUintInfo = comptime typed_as_uint_info(T);
            const INT = @Int(.unsigned, AS_UINT.UINT_SIZE_BITS);
            const MAX_PRIM_BYTES: usize = @intCast((AS_UINT.UINT_SIZE_BITS + 6) / 7);
            const src_ints: [*]align(1) const INT = @ptrCast(src);
            var tmp: [MAX_PRIM_BYTES]u8 = undefined;
            var cur = write_pos;
            var prim_idx: usize = 0;
            while (prim_idx < AS_UINT.UINT_ELEM_COUNT) : (prim_idx += 1) {
                var raw: INT = src_ints[prim_idx];
                if (comptime MODE == .VARINT_ZIGZAG) {
                    raw = Math.zig_zag_encode(raw);
                }
                var num_bytes: usize = 1;
                var probe = raw;
                while (true) {
                    probe >>= 7;
                    if (probe == 0) break;
                    num_bytes += 1;
                }
                var byte_idx: usize = 0;
                while (byte_idx < num_bytes) : (byte_idx += 1) {
                    const chunks_left = num_bytes - 1 - byte_idx;
                    const shift: std.math.Log2Int(INT) = @intCast(chunks_left * 7);
                    const chunk: u8 = @intCast((raw >> shift) & 0x7f);
                    tmp[byte_idx] = chunk | (if (chunks_left > 0) VARINT_CONTINUE else 0);
                }
                self.write_to_dest_at(cur, @ptrCast(&tmp), @intCast(num_bytes));
                cur += @intCast(num_bytes);
            }
            return cur - write_pos;
        }

        const VarintScanResult = struct {
            span: IDX,
            complete: bool,
        };

        fn scan_existing_varint_elem_span(self: *const Self, comptime T: type, start_pos: IDX, limit_pos: IDX) VarintScanResult {
            const AS_UINT: TypedAsUintInfo = comptime typed_as_uint_info(T);
            const MAX_PRIM_BYTES: usize = @intCast((AS_UINT.UINT_SIZE_BITS + 6) / 7);
            const len_now: IDX = num_cast(self.list.get_len(), IDX);
            var pos = start_pos;
            var prim_idx: usize = 0;
            while (prim_idx < AS_UINT.UINT_ELEM_COUNT) : (prim_idx += 1) {
                var bytes_for_elem: usize = 0;
                while (true) {
                    if (pos >= limit_pos) return .{ .span = pos - start_pos, .complete = false };
                    var byte: u8 = 0;
                    if (pos < len_now) byte = self.list.get(num_cast(pos, LIDX));
                    pos += 1;
                    if ((byte & VARINT_CONTINUE) != VARINT_CONTINUE) break;
                    bytes_for_elem += 1;
                    if (bytes_for_elem >= MAX_PRIM_BYTES) break;
                }
            }
            return .{ .span = pos - start_pos, .complete = true };
        }

        inline fn build_write_op_result(
            self: *Self,
            comptime USAGE: WriteOpUsage,
            comptime ELEM: OpElem,
            comptime ENC: OpEncoding,
            start_pos: IDX,
            bytes: IDX,
            elems: IDX,
            offset_from_original_pos_to_start_pos: SIDX,
        ) WriteOpResult(USAGE, ELEM, ENC) {
            const view_start: IDX = if (bytes == 0) 0 else start_pos;
            return switch (comptime USAGE) {
                .COPY, .IGNORE => .{ .bytes = bytes, .elems = elems, .offset_from_original_pos_to_start_pos = offset_from_original_pos_to_start_pos },
                .VIEW => switch (comptime ELEM) {
                    .BYTES => .{
                        .bytes = bytes,
                        .elems = elems,
                        .view = self.get_byte_view_at(view_start, bytes),
                        .offset_from_original_pos_to_start_pos = offset_from_original_pos_to_start_pos,
                    },
                    .TYPES => |T| switch (comptime ENC) {
                        .VARINT_ENCODING, .VARINT_ZIGZAG_ENCODING => .{
                            .bytes = bytes,
                            .elems = elems,
                            .view = self.get_byte_view_at(view_start, bytes),
                            .offset_from_original_pos_to_start_pos = offset_from_original_pos_to_start_pos,
                        },
                        .NO_ENCODING, .LITTLE_ENDIAN_BYTE_ORDER, .BIG_ENDIAN_BYTE_ORDER => if (comptime @sizeOf(T) == 1) .{
                            .bytes = bytes,
                            .elems = elems,
                            .view = self.get_elem_view_split_at(T, view_start, bytes, @intCast(elems)),
                            .offset_from_original_pos_to_start_pos = offset_from_original_pos_to_start_pos,
                        } else .{
                            .bytes = bytes,
                            .elems = elems,
                            .view = self.get_elem_view_contig_at(T, view_start, bytes, @intCast(elems)),
                            .offset_from_original_pos_to_start_pos = offset_from_original_pos_to_start_pos,
                        },
                    },
                },
                .MAKE_SUB_WRITER_FOR => blk: {
                    var sub = SubWriter{
                        .list = self.list.slice(num_cast(start_pos, LIDX), num_cast(start_pos, LIDX) + num_cast(bytes, LIDX)),
                        .absolute_base_pos = self.absolute_base_pos + start_pos,
                        .lower_limit = 0,
                        .upper_limit = bytes,
                        .backing_hooks = self.make_backing_hooks(),
                    };
                    if (comptime CAN_GROW) sub.passed_alloc = self.passed_alloc;
                    break :blk .{
                        .bytes = bytes,
                        .elems = elems,
                        .sub_reader = sub,
                        .offset_from_original_pos_to_start_pos = offset_from_original_pos_to_start_pos,
                    };
                },
                .MAKE_SUB_READER_WRITER_FOR => blk: {
                    var sub = SubReaderWriter{
                        .list = self.list.slice(num_cast(start_pos, LIDX), num_cast(start_pos, LIDX) + num_cast(bytes, LIDX)),
                        .absolute_base_pos = self.absolute_base_pos + start_pos,
                        .lower_limit = 0,
                        .upper_limit = bytes,
                        .backing_hooks = self.make_backing_hooks(),
                    };
                    if (comptime CAN_GROW) sub.passed_alloc = self.passed_alloc;
                    break :blk .{
                        .bytes = bytes,
                        .elems = elems,
                        .sub_reader_writer = sub,
                        .offset_from_original_pos_to_start_pos = offset_from_original_pos_to_start_pos,
                    };
                },
            };
        }

        inline fn apply_write_op_advance(self: *Self, start_pos: IDX, bytes: IDX) void {
            self.local_write_pos = start_pos + bytes;
        }

        fn read_op_impl(
            self: *Self,
            comptime OP: Op,
            comptime USAGE: ReadOpUsage,
            comptime ELEM: OpElem,
            comptime QUANT: ReadOpQuantity,
            count_or_delimiter_or_void: ReadOpDelimOrCount(QUANT, ELEM.Type()),
            comptime LOC: OpLocation,
            offset_or_void: OpOffset(LOC),
            comptime ENC: OpEncoding,
            comptime ADVANCE: ReadOpAdvance,
            comptime STREAM: ReadOpStreamIn(HAS_SOURCE_STREAM),
            dest: ReadOpDest(USAGE, ELEM.Type()),
        ) anyerror!ReadOpResult(USAGE, ELEM, ENC) {
            const RESULT = ReadOpResult(USAGE, ELEM, ENC);
            const T = ELEM.Type();
            const T_SIZE: IDX = @intCast(@sizeOf(T));
            const AS_UINT: TypedAsUintInfo = comptime typed_as_uint_info(T);
            const RAW_VARINT = ENC == .VARINT_ENCODING or ENC == .VARINT_ZIGZAG_ENCODING;
            // Varint encoding on byte elements is just a static 1-byte encoding.
            const IS_VARINT = RAW_VARINT and ELEM != .BYTES;
            const IS_STATIC_LEN = !IS_VARINT;
            const VARINT_MODE: ReadTypedMode = if (ENC == .VARINT_ZIGZAG_ENCODING) .VARINT_ZIGZAG else .VARINT;
            const ORDER: Order = if (comptime ELEM == .BYTES or IS_VARINT) .SAME_ORDER else switch (comptime ENC) {
                .LITTLE_ENDIAN_BYTE_ORDER => EndianAlias.little.order_to_native(),
                .BIG_ENDIAN_BYTE_ORDER => EndianAlias.big.order_to_native(),
                .NO_ENCODING => .SAME_ORDER,
                .VARINT_ENCODING, .VARINT_ZIGZAG_ENCODING => .SAME_ORDER,
            };
            const STREAM_IN = HAS_SOURCE_STREAM and STREAM == .STREAM_IN_EXTRA_DATA_IF_NEEDED;
            const LOC_BASE: OpLocation = comptime LOC.unclamped();
            const IS_CLAMPED: bool = comptime LOC.is_clamped();
            const IS_SEEK_OP = switch (comptime OP) {
                .SEEK_READ_ABSOLUTE, .SEEK_READ, .SEEK_READ_FORWARD, .SEEK_READ_BACKWARD => true,
                else => false,
            };

            assert_read(@src());
            if (comptime QUANT == .UNTIL_WRITE_POSITION) assert_write(@src());
            if (comptime LOC_BASE == .AT_WRITE_POS or LOC_BASE == .AT_OFFSET_FROM_WRITE_POS or LOC_BASE == .AT_POS_OFFSET_FROM_WRITE_POS or LOC_BASE == .AT_NEG_OFFSET_FROM_WRITE_POS) {
                assert_write(@src());
            }
            if (comptime USAGE == .MAKE_SUB_READER_WRITER_FOR) assert_write(@src());
            if (comptime USAGE == .MAKE_SUB_READER_FOR or USAGE == .MAKE_SUB_READER_WRITER_FOR) assert_no_read_remove(@src());
            if (comptime USAGE == .VIEW and ADVANCE == .ADVANCE_READ_POS) assert_no_read_remove(@src());
            if (comptime IS_VARINT) {
                ct_assert_with_reason(AS_UINT.CAN_TREAT_AS_UINT, @src(), "cannot read a VarInt encoding into type `{s}` because it can't be converted to an unigned integer, or array of unsigned integers", .{@typeName(T)});
            }
            self.err_info = null;
            if (comptime List.IS_REFERENCE) self.refresh_list_view_from_hooks();
            if (comptime IS_STATIC_LEN and ORDER == .REVERSE and !AS_UINT.CAN_TREAT_AS_UINT) {
                return self.make_error(OP, Error.BYTE_READER_REVERSE_ENDIAN_UNSUPPORTED_TYPE, .reverse_endian_unsupported_type(), .{}, RESULT);
            }

            var dest_ptr: if (USAGE == .COPY) [*]T else void = if (comptime USAGE == .COPY) dest.dest else {};

            const original_read_pos: IDX = self.local_read_pos;
            const abs_base: IDX = self.absolute_base_pos;
            const requested_start_pos: i128 = switch (comptime LOC_BASE) {
                .AT_ABSOLUTE_INDEX => blk: {
                    const abs_pos: IDX = @intCast(offset_or_void);
                    if (abs_base > abs_pos) {
                        if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
                            return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, .seek_read_before_data_start(.seek_from_absolute(self, abs_pos, 0)), .{}, RESULT);
                        }
                    }
                    break :blk @as(i128, @intCast(abs_pos)) - @as(i128, @intCast(abs_base));
                },
                .AT_READ_POS => @as(i128, @intCast(self.local_read_pos)),
                .AT_OFFSET_FROM_READ_POS => blk: {
                    const off: isize = offset_or_void;
                    if (off < 0) {
                        const abs_off: IDX = @intCast(@abs(off));
                        if (abs_off > self.local_read_pos) {
                            if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
                                return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, .seek_read_before_data_start(.seek_from_read(self, num_cast(off, SIDX))), .{}, RESULT);
                            }
                        }
                    }
                    break :blk @as(i128, @intCast(self.local_read_pos)) + @as(i128, @intCast(off));
                },
                .AT_POS_OFFSET_FROM_READ_POS => @as(i128, @intCast(self.local_read_pos)) + @as(i128, @intCast(offset_or_void)),
                .AT_NEG_OFFSET_FROM_READ_POS => blk: {
                    const abs_off: IDX = @intCast(offset_or_void);
                    if (abs_off > self.local_read_pos) {
                        if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
                            return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, .seek_read_before_data_start(.seek_from_read(self, -num_cast(abs_off, SIDX))), .{}, RESULT);
                        }
                    }
                    break :blk @as(i128, @intCast(self.local_read_pos)) - @as(i128, @intCast(abs_off));
                },
                .AT_DATA_START => 0,
                .AT_OFFSET_FROM_DATA_START => @as(i128, @intCast(offset_or_void)),
                .AT_WRITE_POS => @as(i128, @intCast(self.local_write_pos)),
                .AT_OFFSET_FROM_WRITE_POS => blk: {
                    const off: isize = offset_or_void;
                    if (off < 0) {
                        const abs_off: IDX = @intCast(@abs(off));
                        if (abs_off > self.local_write_pos) {
                            if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
                                return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, .seek_read_before_data_start(.seek_from_write(self, num_cast(off, SIDX))), .{}, RESULT);
                            }
                        }
                    }
                    break :blk @as(i128, @intCast(self.local_write_pos)) + @as(i128, @intCast(off));
                },
                .AT_POS_OFFSET_FROM_WRITE_POS => @as(i128, @intCast(self.local_write_pos)) + @as(i128, @intCast(offset_or_void)),
                .AT_NEG_OFFSET_FROM_WRITE_POS => blk: {
                    const abs_off: IDX = @intCast(offset_or_void);
                    if (abs_off > self.local_write_pos) {
                        if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
                            return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, .seek_read_before_data_start(.seek_from_write(self, -num_cast(abs_off, SIDX))), .{}, RESULT);
                        }
                    }
                    break :blk @as(i128, @intCast(self.local_write_pos)) - @as(i128, @intCast(abs_off));
                },
                .AT_DATA_END => @as(i128, @intCast(self.list.get_len())),
                .AT_OFFSET_FROM_DATA_END => blk: {
                    const list_len_now: IDX = @intCast(self.list.get_len());
                    const off: isize = offset_or_void;
                    if (off < 0) {
                        const abs_off: IDX = @intCast(@abs(off));
                        if (abs_off > list_len_now) {
                            if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
                                return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, .seek_read_before_data_start(.seek_from_end(self, num_cast(off, SIDX))), .{}, RESULT);
                            }
                        }
                    }
                    break :blk @as(i128, @intCast(list_len_now)) + @as(i128, @intCast(off));
                },
                .AT_POS_OFFSET_FROM_DATA_END => blk: {
                    const list_len_now: IDX = @intCast(self.list.get_len());
                    break :blk @as(i128, @intCast(list_len_now)) + @as(i128, @intCast(offset_or_void));
                },
                .AT_NEG_OFFSET_FROM_DATA_END => blk: {
                    const list_len_now: IDX = @intCast(self.list.get_len());
                    const abs_off: IDX = @intCast(offset_or_void);
                    if (abs_off > list_len_now) {
                        if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
                            return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, .seek_read_before_data_start(.seek_from_end(self, -num_cast(abs_off, SIDX))), .{}, RESULT);
                        }
                    }
                    break :blk @as(i128, @intCast(list_len_now)) - @as(i128, @intCast(abs_off));
                },
                else => comptime unreachable,
            };

            var start_pos_i: i128 = requested_start_pos;
            if (comptime IS_CLAMPED) {
                if (start_pos_i < 0) start_pos_i = 0;
            }
            if (comptime HAS_LOWER_LIMIT) {
                const lower_i: i128 = @intCast(self.lower_limit);
                if (start_pos_i < lower_i) {
                    if (comptime IS_CLAMPED) {
                        start_pos_i = lower_i;
                    } else {
                        return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEFORE_LOWER_LIMIT, .lower_limit_violation(self.limit_violation_info(false, requested_start_pos, self.lower_limit)), .{}, RESULT);
                    }
                }
            }
            if (comptime HAS_UPPER_LIMIT) {
                const upper_i: i128 = @intCast(self.upper_limit);
                if (start_pos_i > upper_i) {
                    if (comptime IS_CLAMPED) {
                        start_pos_i = upper_i;
                    } else {
                        return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(false, requested_start_pos, self.upper_limit)), .{}, RESULT);
                    }
                }
            }

            if (comptime FORCE_READ_BEFORE_WRITE) {
                const write_pos_i: i128 = @intCast(self.local_write_pos);
                if (start_pos_i > write_pos_i) {
                    if (comptime IS_CLAMPED) {
                        start_pos_i = write_pos_i;
                    } else {
                        const bad_start_pos: IDX = @intCast(start_pos_i);
                        if (comptime IS_SEEK_OP) {
                            const seek_base_i: i128 = switch (comptime LOC_BASE) {
                                .AT_ABSOLUTE_INDEX, .AT_DATA_START, .AT_OFFSET_FROM_DATA_START => 0,
                                .AT_READ_POS, .AT_OFFSET_FROM_READ_POS, .AT_POS_OFFSET_FROM_READ_POS, .AT_NEG_OFFSET_FROM_READ_POS => @intCast(original_read_pos),
                                .AT_WRITE_POS, .AT_OFFSET_FROM_WRITE_POS, .AT_POS_OFFSET_FROM_WRITE_POS, .AT_NEG_OFFSET_FROM_WRITE_POS => @intCast(self.local_write_pos),
                                .AT_DATA_END, .AT_OFFSET_FROM_DATA_END, .AT_POS_OFFSET_FROM_DATA_END, .AT_NEG_OFFSET_FROM_DATA_END => @intCast(self.list.get_len()),
                                else => 0,
                            };
                            const seek_origin: SeekOrigin = switch (comptime LOC_BASE) {
                                .AT_ABSOLUTE_INDEX, .AT_DATA_START, .AT_OFFSET_FROM_DATA_START => .FROM_START_OF_DATA,
                                .AT_READ_POS, .AT_OFFSET_FROM_READ_POS, .AT_POS_OFFSET_FROM_READ_POS, .AT_NEG_OFFSET_FROM_READ_POS => .FROM_READ_POS,
                                .AT_WRITE_POS, .AT_OFFSET_FROM_WRITE_POS, .AT_POS_OFFSET_FROM_WRITE_POS, .AT_NEG_OFFSET_FROM_WRITE_POS => .FROM_WRITE_POS,
                                .AT_DATA_END, .AT_OFFSET_FROM_DATA_END, .AT_POS_OFFSET_FROM_DATA_END, .AT_NEG_OFFSET_FROM_DATA_END => .FROM_END_OF_DATA,
                                else => .FROM_START_OF_DATA,
                            };
                            const seek_delta: SIDX = @intCast(@as(i128, @intCast(bad_start_pos)) - seek_base_i);
                            return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEYOND_WRITE_POS, .seek_read_after_write(self.seek_info_rw(seek_origin, seek_delta)), .{}, RESULT);
                        }
                        return self.make_error(OP, Error.BYTE_READER_READ_BEYOND_WRITE_POS, .read_beyond_write_position(self.read_beyond_write_info(bad_start_pos, 0, 0)), .{}, RESULT);
                    }
                }
            }

            const initial_len: IDX = @intCast(self.list.get_len());
            if (start_pos_i > @as(i128, @intCast(initial_len))) {
                if (comptime HAS_SOURCE_STREAM and STREAM_IN) {
                    const max_idx_i: i128 = @intCast(math.maxInt(IDX));
                    const wanted: IDX = @intCast(@min(start_pos_i, max_idx_i));
                    const need = wanted - initial_len;
                    const fill_result = self.fill_from_stream_bounded(need);
                    if (fill_result.err) |e| {
                        return self.make_error(OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), .{}, RESULT);
                    }
                    if (fill_result.count < need) {
                        if (comptime IS_CLAMPED) {
                            start_pos_i = @as(i128, @intCast(initial_len)) + @as(i128, @intCast(fill_result.count));
                        } else {
                            const bad_start_pos: IDX = @intCast(start_pos_i);
                            return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEYOND_DATA_END, .seek_read_beyond_data_end(.seek_from_absolute(self, self.absolute_base_pos + bad_start_pos, 0)), .{}, RESULT);
                        }
                    }
                } else {
                    if (comptime IS_CLAMPED) {
                        start_pos_i = @intCast(initial_len);
                    } else {
                        const bad_start_pos: IDX = @intCast(start_pos_i);
                        return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEYOND_DATA_END, .seek_read_beyond_data_end(.seek_from_absolute(self, self.absolute_base_pos + bad_start_pos, 0)), .{}, RESULT);
                    }
                }
            }
            if (comptime HAS_LOWER_LIMIT) {
                const lower_i: i128 = @intCast(self.lower_limit);
                if (start_pos_i < lower_i) start_pos_i = lower_i;
            }
            const start_pos: IDX = @intCast(start_pos_i);
            const offset_from_original_pos_to_start_pos: SIDX = num_cast(start_pos, SIDX) - num_cast(original_read_pos, SIDX);

            var limit_pos: IDX = undefined;
            if (comptime QUANT == .UNTIL_ABSOLUTE_POSITION) {
                const abs_limit: IDX = @intCast(count_or_delimiter_or_void);
                if (abs_limit < abs_base) {
                    return self.make_error(OP, Error.BYTE_READER_LIMIT_BEFORE_START, .read_limit_before_start(.abs_limit_under_start(self, start_pos, abs_limit)), .{}, RESULT);
                }
                limit_pos = abs_limit - abs_base;
                if (limit_pos < start_pos) {
                    return self.make_error(OP, Error.BYTE_READER_LIMIT_BEFORE_START, .read_limit_before_start(.abs_limit_under_start(self, start_pos, abs_limit)), .{}, RESULT);
                }
                if (comptime HAS_UPPER_LIMIT) {
                    if (limit_pos > self.upper_limit) {
                        return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(false, @intCast(limit_pos), self.upper_limit)), .{}, RESULT);
                    }
                }
            }
            if (comptime QUANT == .UNTIL_WRITE_POSITION) {
                limit_pos = self.local_write_pos;
                if (comptime HAS_UPPER_LIMIT) limit_pos = @min(limit_pos, self.upper_limit);
                if (start_pos > limit_pos) {
                    return self.make_error(OP, Error.BYTE_READER_LIMIT_BEFORE_START, .read_limit_before_start(.write_pos_limit_under_start(self, start_pos)), .{}, RESULT);
                }
            }
            if (comptime QUANT == .UNTIL_END_OF_DATA) {
                if (comptime HAS_SOURCE_STREAM and STREAM_IN) {
                    const fill_result = self.fill_from_stream_unbounded();
                    if (fill_result.err) |e| {
                        return self.make_error(OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), .{}, RESULT);
                    }
                }
                limit_pos = @intCast(self.list.get_len());
                if (comptime HAS_UPPER_LIMIT) limit_pos = @min(limit_pos, self.upper_limit);
                if (start_pos > limit_pos) {
                    return self.make_error(OP, Error.BYTE_READER_LIMIT_BEFORE_START, .read_limit_before_start(.data_end_limit_under_start(self, start_pos)), .{}, RESULT);
                }
            }

            const is_zero_length = switch (comptime QUANT) {
                .EXACTLY, .UP_TO => count_or_delimiter_or_void == 0,
                .UNTIL_ABSOLUTE_POSITION, .UNTIL_WRITE_POSITION, .UNTIL_END_OF_DATA => limit_pos == start_pos,
                .UNTIL_DELIMITER_PATTERN_EXCLUDED, .UNTIL_DELIMITER_PATTERN_INCLUDED => count_or_delimiter_or_void.len == 0,
                .UNTIL_DELIMITER_INCLUDED, .UNTIL_DELIMITER_EXCLUDED => false,
            };

            if (is_zero_length) {
                const result = self.build_read_op_result(USAGE, ELEM, ENC, start_pos, 0, 0, offset_from_original_pos_to_start_pos);
                if (comptime ADVANCE == .ADVANCE_READ_POS) self.apply_read_op_advance(start_pos, 0);
                return result;
            }

            var total_bytes: IDX = 0;
            var total_elems: IDX = 0;

            if (comptime QUANT == .UNTIL_DELIMITER_PATTERN_INCLUDED or QUANT == .UNTIL_DELIMITER_PATTERN_EXCLUDED) {
                const pattern: []const T = count_or_delimiter_or_void;
                var candidate_pos: IDX = start_pos;
                var candidate_elems: IDX = 0;
                scan: while (true) {
                    var match_pos = candidate_pos;
                    var pattern_idx: usize = 0;
                    var first_span: IDX = 0;
                    var first_complete = false;
                    var failed = false;
                    while (pattern_idx < pattern.len) : (pattern_idx += 1) {
                        var val: T = undefined;
                        var span: IDX = 0;
                        if (comptime IS_STATIC_LEN) {
                            if (comptime FORCE_READ_BEFORE_WRITE) {
                                if (match_pos + T_SIZE > self.local_write_pos) {
                                    failed = true;
                                    break;
                                }
                            }
                            const loaded = self.load_static_value_at(T, match_pos, ORDER, STREAM_IN);
                            switch (loaded) {
                                .value => |v| {
                                    val = v.v;
                                    span = v.bytes;
                                },
                                .stream_error => |e| return self.make_error(OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), counts_from(candidate_pos - start_pos, candidate_elems), RESULT),
                                .out_of_data, .out_of_limit, .out_of_write => {
                                    failed = true;
                                    break;
                                },
                                .varint_too_large => unreachable,
                            }
                        } else {
                            const loaded = self.load_varint_value_at(T, VARINT_MODE, match_pos, null, STREAM_IN);
                            switch (loaded) {
                                .value => |v| {
                                    val = v.v;
                                    span = v.bytes;
                                },
                                .stream_error => |e| return self.make_error(OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), counts_from(candidate_pos - start_pos, candidate_elems), RESULT),
                                .out_of_data, .out_of_limit, .out_of_write => {
                                    failed = true;
                                    break;
                                },
                                .varint_too_large => |info| return self.make_error(OP, Error.BYTE_READER_VARINT_TOO_LARGE_FOR_TARGET_TYPE, .varint_too_large(info), counts_from(candidate_pos - start_pos, candidate_elems), RESULT),
                            }
                        }
                        if (pattern_idx == 0) {
                            first_span = span;
                            first_complete = true;
                        }
                        if (!std.meta.eql(val, pattern[pattern_idx])) {
                            failed = true;
                            break;
                        }
                        match_pos += span;
                    }
                    if (!failed and pattern_idx == pattern.len) {
                        if (comptime QUANT == .UNTIL_DELIMITER_PATTERN_INCLUDED) {
                            total_bytes = match_pos - start_pos;
                            total_elems = candidate_elems + @as(IDX, @intCast(pattern.len));
                        } else {
                            total_bytes = candidate_pos - start_pos;
                            total_elems = candidate_elems;
                        }
                        break :scan;
                    }
                    if (!first_complete) {
                        total_bytes = candidate_pos - start_pos;
                        total_elems = candidate_elems;
                        break :scan;
                    }
                    candidate_elems += 1;
                    candidate_pos += first_span;
                }
                if (comptime USAGE == .COPY) {
                    if (total_bytes > 0) {
                        if (comptime IS_STATIC_LEN) {
                            if (comptime ORDER == .SAME_ORDER) {
                                self.read_to_dest_at(start_pos, total_bytes, @ptrCast(dest_ptr), .SAME_ORDER);
                            } else {
                                var i: IDX = 0;
                                while (i < total_elems) : (i += 1) {
                                    try self.read_to_type(T, &dest_ptr[@intCast(i)], start_pos + i * T_SIZE, OP, ORDER);
                                }
                            }
                        } else {
                            var copy_pos = start_pos;
                            var i: IDX = 0;
                            while (i < total_elems) : (i += 1) {
                                const loaded = self.load_varint_value_at(T, VARINT_MODE, copy_pos, null, false);
                                switch (loaded) {
                                    .value => |v| {
                                        dest_ptr[@intCast(i)] = v.v;
                                        copy_pos += v.bytes;
                                    },
                                    .stream_error => |e| return self.make_error(OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), counts_from(copy_pos - start_pos, i), RESULT),
                                    .varint_too_large => |info| return self.make_error(OP, Error.BYTE_READER_VARINT_TOO_LARGE_FOR_TARGET_TYPE, .varint_too_large(info), counts_from(copy_pos - start_pos, i), RESULT),
                                    else => return self.make_error(OP, Error.BYTE_READER_OUT_OF_DATA, .out_of_data_to_read(.from(self, copy_pos, 1, 0, false, 0)), counts_from(copy_pos - start_pos, i), RESULT),
                                }
                            }
                        }
                    }
                }
            } else if (comptime IS_STATIC_LEN and (QUANT == .EXACTLY or QUANT == .UNTIL_ABSOLUTE_POSITION or QUANT == .UNTIL_WRITE_POSITION or QUANT == .UNTIL_END_OF_DATA)) {
                var end_pos: IDX = start_pos;
                if (comptime QUANT == .EXACTLY) {
                    const n_elems: IDX = @intCast(count_or_delimiter_or_void);
                    const n_bytes = n_elems * T_SIZE;
                    end_pos = start_pos + n_bytes;
                    total_elems = n_elems;
                    total_bytes = n_bytes;
                    if (comptime HAS_UPPER_LIMIT) {
                        if (end_pos > self.upper_limit) {
                            return self.make_error(OP, Error.BYTE_READER_READ_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(false, @intCast(end_pos), self.upper_limit)), .{}, RESULT);
                        }
                    }
                    if (comptime FORCE_READ_BEFORE_WRITE) {
                        if (end_pos > self.local_write_pos) {
                            const available: IDX = if (self.local_write_pos > start_pos) self.local_write_pos - start_pos else 0;
                            return self.make_error(OP, Error.BYTE_READER_READ_BEYOND_WRITE_POS, .read_beyond_write_position(self.read_beyond_write_info(start_pos, n_bytes, available)), .{}, RESULT);
                        }
                    }
                    const len_now: IDX = @intCast(self.list.get_len());
                    if (end_pos > len_now) {
                        if (comptime HAS_SOURCE_STREAM and STREAM_IN) {
                            const need = end_pos - len_now;
                            const fill_result = self.fill_from_stream_bounded(need);
                            if (fill_result.err) |e| {
                                return self.make_error(OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), .{}, RESULT);
                            }
                            if (fill_result.count < need) {
                                const have: IDX = if (len_now + fill_result.count > start_pos) (len_now + fill_result.count) - start_pos else 0;
                                return self.make_error(OP, Error.BYTE_READER_OUT_OF_DATA, .out_of_data_to_read(.from(self, start_pos, n_bytes, have, true, fill_result.count)), .{}, RESULT);
                            }
                        } else {
                            const have: IDX = if (len_now > start_pos) len_now - start_pos else 0;
                            return self.make_error(OP, Error.BYTE_READER_OUT_OF_DATA, .out_of_data_to_read(.from(self, start_pos, n_bytes, have, false, 0)), .{}, RESULT);
                        }
                    }
                } else {
                    var max_end = limit_pos;
                    if (comptime HAS_UPPER_LIMIT) {
                        if (max_end > self.upper_limit) max_end = self.upper_limit;
                    }
                    if (comptime FORCE_READ_BEFORE_WRITE) {
                        if (max_end > self.local_write_pos) max_end = self.local_write_pos;
                    }
                    const len_now: IDX = @intCast(self.list.get_len());
                    if (max_end > len_now) {
                        if (comptime HAS_SOURCE_STREAM and STREAM_IN) {
                            const need = max_end - len_now;
                            const fill_result = self.fill_from_stream_bounded(need);
                            if (fill_result.err) |e| {
                                return self.make_error(OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), .{}, RESULT);
                            }
                            const new_len = len_now + fill_result.count;
                            if (new_len < max_end) max_end = new_len;
                        } else {
                            max_end = len_now;
                        }
                    }
                    const available_bytes: IDX = if (max_end > start_pos) max_end - start_pos else 0;
                    const n_elems: IDX = @divFloor(available_bytes, T_SIZE);
                    total_elems = n_elems;
                    total_bytes = n_elems * T_SIZE;
                    end_pos = start_pos + total_bytes;
                }
                if (comptime USAGE == .COPY) {
                    if (total_bytes > 0) {
                        if (comptime ORDER == .SAME_ORDER) {
                            self.read_to_dest_at(start_pos, total_bytes, @ptrCast(dest_ptr), .SAME_ORDER);
                        } else {
                            var i: IDX = 0;
                            while (i < total_elems) : (i += 1) {
                                try self.read_to_type(T, &dest_ptr[@intCast(i)], start_pos + i * T_SIZE, OP, ORDER);
                            }
                        }
                    }
                }
            } else {
                const has_max_elems = QUANT == .EXACTLY or QUANT == .UP_TO;
                const is_exact = QUANT == .EXACTLY;
                const is_delim = QUANT == .UNTIL_DELIMITER_INCLUDED or QUANT == .UNTIL_DELIMITER_EXCLUDED;
                const delim_included = QUANT == .UNTIL_DELIMITER_INCLUDED;
                const max_elems: IDX = if (comptime has_max_elems) @intCast(count_or_delimiter_or_void) else 0;
                var delim_val: T = undefined;
                if (comptime is_delim) delim_val = count_or_delimiter_or_void;
                const has_byte_limit = comptime IS_VARINT and (QUANT == .UNTIL_ABSOLUTE_POSITION or QUANT == .UNTIL_WRITE_POSITION or QUANT == .UNTIL_END_OF_DATA);
                const byte_limit: ?IDX = if (comptime has_byte_limit) limit_pos else null;

                if (comptime is_exact and IS_VARINT) {
                    const min_per_elem: IDX = @intCast(@max(AS_UINT.UINT_ELEM_COUNT, 1));
                    const low_bytes = max_elems * min_per_elem;
                    const low_end = start_pos + low_bytes;
                    if (comptime HAS_UPPER_LIMIT) {
                        if (low_end > self.upper_limit) {
                            return self.make_error(OP, Error.BYTE_READER_READ_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(false, @intCast(low_end), self.upper_limit)), .{}, RESULT);
                        }
                    }
                    if (comptime FORCE_READ_BEFORE_WRITE) {
                        if (low_end > self.local_write_pos) {
                            const available: IDX = if (self.local_write_pos > start_pos) self.local_write_pos - start_pos else 0;
                            return self.make_error(OP, Error.BYTE_READER_READ_BEYOND_WRITE_POS, .read_beyond_write_position(self.read_beyond_write_info(start_pos, low_bytes, available)), .{}, RESULT);
                        }
                    }
                    const len_now: IDX = @intCast(self.list.get_len());
                    if (low_end > len_now) {
                        if (comptime HAS_SOURCE_STREAM and STREAM_IN) {
                            const need = low_end - len_now;
                            const fill_result = self.fill_from_stream_bounded(need);
                            if (fill_result.err) |e| {
                                return self.make_error(OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), .{}, RESULT);
                            }
                            if (fill_result.count < need) {
                                const have: IDX = if (len_now + fill_result.count > start_pos) (len_now + fill_result.count) - start_pos else 0;
                                return self.make_error(OP, Error.BYTE_READER_OUT_OF_DATA, .out_of_data_to_read(.from(self, start_pos, low_bytes, have, true, fill_result.count)), .{}, RESULT);
                            }
                        } else {
                            const have: IDX = if (len_now > start_pos) len_now - start_pos else 0;
                            return self.make_error(OP, Error.BYTE_READER_OUT_OF_DATA, .out_of_data_to_read(.from(self, start_pos, low_bytes, have, false, 0)), .{}, RESULT);
                        }
                    }
                }

                const StopReason = enum { NONE, OUT_OF_DATA, OUT_OF_WRITE, AT_LIMIT, DELIMITER };
                var stop_reason: StopReason = .NONE;
                var cur_pos: IDX = start_pos;
                while (true) {
                    if (comptime has_max_elems) {
                        if (total_elems >= max_elems) break;
                    }
                    if (comptime has_byte_limit) {
                        if (cur_pos >= limit_pos) {
                            stop_reason = .AT_LIMIT;
                            break;
                        }
                    }
                    var val: T = undefined;
                    var span: IDX = 0;
                    if (comptime IS_STATIC_LEN) {
                        if (comptime FORCE_READ_BEFORE_WRITE) {
                            if (cur_pos + T_SIZE > self.local_write_pos) {
                                stop_reason = .OUT_OF_WRITE;
                                break;
                            }
                        }
                        const loaded = self.load_static_value_at(T, cur_pos, ORDER, STREAM_IN);
                        switch (loaded) {
                            .value => |v| {
                                val = v.v;
                                span = v.bytes;
                            },
                            .stream_error => |e| return self.make_error(OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), counts_from(total_bytes, total_elems), RESULT),
                            .out_of_data => {
                                stop_reason = .OUT_OF_DATA;
                                break;
                            },
                            .out_of_limit => {
                                stop_reason = .AT_LIMIT;
                                break;
                            },
                            .out_of_write => {
                                stop_reason = .OUT_OF_WRITE;
                                break;
                            },
                            .varint_too_large => unreachable,
                        }
                    } else {
                        const loaded = self.load_varint_value_at(T, VARINT_MODE, cur_pos, byte_limit, STREAM_IN);
                        switch (loaded) {
                            .value => |v| {
                                val = v.v;
                                span = v.bytes;
                            },
                            .stream_error => |e| return self.make_error(OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), counts_from(total_bytes, total_elems), RESULT),
                            .out_of_data => {
                                stop_reason = .OUT_OF_DATA;
                                break;
                            },
                            .out_of_limit => {
                                stop_reason = .AT_LIMIT;
                                break;
                            },
                            .out_of_write => {
                                stop_reason = .OUT_OF_WRITE;
                                break;
                            },
                            .varint_too_large => |info| return self.make_error(OP, Error.BYTE_READER_VARINT_TOO_LARGE_FOR_TARGET_TYPE, .varint_too_large(info), counts_from(total_bytes, total_elems), RESULT),
                        }
                    }
                    var include_then_stop = false;
                    if (comptime is_delim) {
                        if (std.meta.eql(val, delim_val)) {
                            if (comptime delim_included) {
                                include_then_stop = true;
                            } else {
                                stop_reason = .DELIMITER;
                                break;
                            }
                        }
                    }
                    if (comptime USAGE == .COPY) {
                        dest_ptr[@intCast(total_elems)] = val;
                    }
                    cur_pos += span;
                    total_bytes += span;
                    total_elems += 1;
                    if (comptime is_delim) {
                        if (include_then_stop) {
                            stop_reason = .DELIMITER;
                            break;
                        }
                    }
                }
                if (comptime is_exact) {
                    if (total_elems < max_elems) {
                        if (comptime HAS_UPPER_LIMIT) {
                            if (stop_reason == .AT_LIMIT) {
                                return self.make_error(OP, Error.BYTE_READER_READ_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(false, @intCast(start_pos + total_bytes), self.upper_limit)), counts_from(total_bytes, total_elems), RESULT);
                            }
                        }
                        if (comptime FORCE_READ_BEFORE_WRITE) {
                            if (stop_reason == .OUT_OF_WRITE) {
                                const available: IDX = if (self.local_write_pos > start_pos) self.local_write_pos - start_pos else 0;
                                return self.make_error(OP, Error.BYTE_READER_READ_BEYOND_WRITE_POS, .read_beyond_write_position(self.read_beyond_write_info(start_pos, total_bytes + 1, available)), counts_from(total_bytes, total_elems), RESULT);
                            }
                        }
                        return self.make_error(OP, Error.BYTE_READER_OUT_OF_DATA, .out_of_data_to_read(.from(self, start_pos, total_bytes + 1, total_bytes, STREAM_IN, 0)), counts_from(total_bytes, total_elems), RESULT);
                    }
                }
            }

            const result = self.build_read_op_result(USAGE, ELEM, ENC, start_pos, total_bytes, total_elems, offset_from_original_pos_to_start_pos);
            if (comptime ADVANCE == .ADVANCE_READ_POS) self.apply_read_op_advance(start_pos, total_bytes);
            return result;
        }

        pub fn read_op(
            self: *Self,
            comptime USAGE: ReadOpUsage,
            comptime ELEM: OpElem,
            comptime QUANT: ReadOpQuantity,
            count_or_delimiter_or_void: ReadOpDelimOrCount(QUANT, ELEM.Type()),
            comptime LOC: OpLocation,
            offset_or_void: OpOffset(LOC),
            comptime ENC: OpEncoding,
            comptime ADVANCE: ReadOpAdvance,
            comptime STREAM: ReadOpStreamIn(HAS_SOURCE_STREAM),
            dest: ReadOpDest(USAGE, ELEM.Type()),
        ) anyerror!ReadOpResult(USAGE, ELEM, ENC) {
            return self.read_op_impl(.READ_OP, USAGE, ELEM, QUANT, count_or_delimiter_or_void, LOC, offset_or_void, ENC, ADVANCE, STREAM, dest);
        }

        fn write_op_impl(
            self: *Self,
            comptime OP: Op,
            comptime USAGE: WriteOpUsage,
            comptime ELEM: OpElem,
            comptime QUANT: WriteOpQuantity,
            count_or_void: WriteOpCountOrVoid(QUANT),
            comptime LOC: OpLocation,
            offset_or_void: OpOffset(LOC),
            comptime ENC: OpEncoding,
            comptime ADVANCE: WriteOpAdvance,
            comptime GROW: WriteOpGrow(CAN_GROW),
            src: WriteOpSrc(USAGE, ELEM.Type()),
        ) anyerror!WriteOpResult(USAGE, ELEM, ENC) {
            const RESULT = WriteOpResult(USAGE, ELEM, ENC);
            const T = ELEM.Type();
            const T_SIZE: IDX = @intCast(@sizeOf(T));
            const AS_UINT: TypedAsUintInfo = comptime typed_as_uint_info(T);
            const RAW_VARINT = ENC == .VARINT_ENCODING or ENC == .VARINT_ZIGZAG_ENCODING;
            const IS_VARINT = RAW_VARINT and ELEM != .BYTES;
            const IS_STATIC_LEN = !IS_VARINT;
            const VARINT_MODE: ReadTypedMode = if (ENC == .VARINT_ZIGZAG_ENCODING) .VARINT_ZIGZAG else .VARINT;
            const ORDER: Order = if (comptime ELEM == .BYTES or IS_VARINT) .SAME_ORDER else switch (comptime ENC) {
                .LITTLE_ENDIAN_BYTE_ORDER => EndianAlias.little.order_to_native(),
                .BIG_ENDIAN_BYTE_ORDER => EndianAlias.big.order_to_native(),
                .NO_ENCODING => .SAME_ORDER,
                .VARINT_ENCODING, .VARINT_ZIGZAG_ENCODING => .SAME_ORDER,
            };
            const GROW_ALLOWED = CAN_GROW and GROW == .GROW_BUFFER_IF_NEEDED;
            const LOC_BASE: OpLocation = comptime LOC.unclamped();
            const IS_CLAMPED: bool = comptime LOC.is_clamped();
            const LOC_USES_READ_POS = switch (comptime LOC_BASE) {
                .AT_READ_POS, .AT_OFFSET_FROM_READ_POS, .AT_POS_OFFSET_FROM_READ_POS, .AT_NEG_OFFSET_FROM_READ_POS => true,
                else => false,
            };

            assert_write(@src());
            if (comptime QUANT == .UNTIL_READ_POSITION) assert_read(@src());
            if (comptime LOC_USES_READ_POS) assert_read(@src());
            if (comptime USAGE == .MAKE_SUB_READER_WRITER_FOR) assert_read(@src());
            if (comptime USAGE == .MAKE_SUB_WRITER_FOR or USAGE == .MAKE_SUB_READER_WRITER_FOR) assert_no_read_remove(@src());
            if (comptime IS_VARINT) {
                ct_assert_with_reason(AS_UINT.CAN_TREAT_AS_UINT, @src(), "cannot write a VarInt encoding from type `{s}` because it can't be converted to an unsigned integer, or array of unsigned integers", .{@typeName(T)});
            }
            self.err_info = null;
            if (comptime List.IS_REFERENCE) self.refresh_list_view_from_hooks();
            if (comptime IS_STATIC_LEN and ORDER == .REVERSE and !AS_UINT.CAN_TREAT_AS_UINT) {
                return self.make_error(OP, Error.BYTE_WRITER_REVERSE_ENDIAN_UNSUPPORTED_TYPE, .reverse_endian_unsupported_type(), .{}, RESULT);
            }

            var src_ptr: if (USAGE == .COPY) [*]const T else void = if (comptime USAGE == .COPY) src.src else {};

            const original_write_pos: IDX = self.local_write_pos;
            const abs_base: IDX = self.absolute_base_pos;
            const requested_start_pos: i128 = switch (comptime LOC_BASE) {
                .AT_ABSOLUTE_INDEX => blk: {
                    const abs_pos: IDX = @intCast(offset_or_void);
                    if (abs_base > abs_pos) {
                        if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
                            return self.make_error(OP, Error.BYTE_WRITER_SEEK_WRITE_BEFORE_DATA_START, .seek_write_before_data_start(.seek_from_absolute(self, abs_pos, 0)), .{}, RESULT);
                        }
                    }
                    break :blk @as(i128, @intCast(abs_pos)) - @as(i128, @intCast(abs_base));
                },
                .AT_READ_POS => @as(i128, @intCast(self.local_read_pos)),
                .AT_OFFSET_FROM_READ_POS => blk: {
                    const off: isize = offset_or_void;
                    if (off < 0) {
                        const abs_off: IDX = @intCast(@abs(off));
                        if (abs_off > self.local_read_pos) {
                            if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
                                return self.make_error(OP, Error.BYTE_WRITER_SEEK_WRITE_BEFORE_DATA_START, .seek_write_before_data_start(.seek_from_read(self, num_cast(off, SIDX))), .{}, RESULT);
                            }
                        }
                    }
                    break :blk @as(i128, @intCast(self.local_read_pos)) + @as(i128, @intCast(off));
                },
                .AT_POS_OFFSET_FROM_READ_POS => @as(i128, @intCast(self.local_read_pos)) + @as(i128, @intCast(offset_or_void)),
                .AT_NEG_OFFSET_FROM_READ_POS => blk: {
                    const abs_off: IDX = @intCast(offset_or_void);
                    if (abs_off > self.local_read_pos) {
                        if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
                            return self.make_error(OP, Error.BYTE_WRITER_SEEK_WRITE_BEFORE_DATA_START, .seek_write_before_data_start(.seek_from_read(self, -num_cast(abs_off, SIDX))), .{}, RESULT);
                        }
                    }
                    break :blk @as(i128, @intCast(self.local_read_pos)) - @as(i128, @intCast(abs_off));
                },
                .AT_DATA_START => 0,
                .AT_OFFSET_FROM_DATA_START => @as(i128, @intCast(offset_or_void)),
                .AT_WRITE_POS => @as(i128, @intCast(self.local_write_pos)),
                .AT_OFFSET_FROM_WRITE_POS => blk: {
                    const off: isize = offset_or_void;
                    if (off < 0) {
                        const abs_off: IDX = @intCast(@abs(off));
                        if (abs_off > self.local_write_pos) {
                            if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
                                return self.make_error(OP, Error.BYTE_WRITER_SEEK_WRITE_BEFORE_DATA_START, .seek_write_before_data_start(.seek_from_write(self, num_cast(off, SIDX))), .{}, RESULT);
                            }
                        }
                    }
                    break :blk @as(i128, @intCast(self.local_write_pos)) + @as(i128, @intCast(off));
                },
                .AT_POS_OFFSET_FROM_WRITE_POS => @as(i128, @intCast(self.local_write_pos)) + @as(i128, @intCast(offset_or_void)),
                .AT_NEG_OFFSET_FROM_WRITE_POS => blk: {
                    const abs_off: IDX = @intCast(offset_or_void);
                    if (abs_off > self.local_write_pos) {
                        if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
                            return self.make_error(OP, Error.BYTE_WRITER_SEEK_WRITE_BEFORE_DATA_START, .seek_write_before_data_start(.seek_from_write(self, -num_cast(abs_off, SIDX))), .{}, RESULT);
                        }
                    }
                    break :blk @as(i128, @intCast(self.local_write_pos)) - @as(i128, @intCast(abs_off));
                },
                .AT_DATA_END => @as(i128, @intCast(self.list.get_len())),
                .AT_OFFSET_FROM_DATA_END => blk: {
                    const list_len_now: IDX = @intCast(self.list.get_len());
                    const off: isize = offset_or_void;
                    if (off < 0) {
                        const abs_off: IDX = @intCast(@abs(off));
                        if (abs_off > list_len_now) {
                            if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
                                return self.make_error(OP, Error.BYTE_WRITER_SEEK_WRITE_BEFORE_DATA_START, .seek_write_before_data_start(.seek_from_end(self, num_cast(off, SIDX))), .{}, RESULT);
                            }
                        }
                    }
                    break :blk @as(i128, @intCast(list_len_now)) + @as(i128, @intCast(off));
                },
                .AT_POS_OFFSET_FROM_DATA_END => blk: {
                    const list_len_now: IDX = @intCast(self.list.get_len());
                    break :blk @as(i128, @intCast(list_len_now)) + @as(i128, @intCast(offset_or_void));
                },
                .AT_NEG_OFFSET_FROM_DATA_END => blk: {
                    const list_len_now: IDX = @intCast(self.list.get_len());
                    const abs_off: IDX = @intCast(offset_or_void);
                    if (abs_off > list_len_now) {
                        if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
                            return self.make_error(OP, Error.BYTE_WRITER_SEEK_WRITE_BEFORE_DATA_START, .seek_write_before_data_start(.seek_from_end(self, -num_cast(abs_off, SIDX))), .{}, RESULT);
                        }
                    }
                    break :blk @as(i128, @intCast(list_len_now)) - @as(i128, @intCast(abs_off));
                },
                else => comptime unreachable,
            };

            var start_pos_i: i128 = requested_start_pos;
            if (comptime IS_CLAMPED) {
                if (start_pos_i < 0) start_pos_i = 0;
            }
            if (comptime HAS_LOWER_LIMIT) {
                const lower_i: i128 = @intCast(self.lower_limit);
                if (start_pos_i < lower_i) {
                    if (comptime IS_CLAMPED) {
                        start_pos_i = lower_i;
                    } else {
                        return self.make_error(OP, Error.BYTE_WRITER_SEEK_WRITE_BEFORE_LOWER_LIMIT, .lower_limit_violation(self.limit_violation_info(true, requested_start_pos, self.lower_limit)), .{}, RESULT);
                    }
                }
            }
            if (comptime HAS_UPPER_LIMIT) {
                const upper_i: i128 = @intCast(self.upper_limit);
                if (start_pos_i > upper_i) {
                    if (comptime IS_CLAMPED) {
                        start_pos_i = upper_i;
                    } else {
                        return self.make_error(OP, Error.BYTE_WRITER_SEEK_WRITE_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(true, requested_start_pos, self.upper_limit)), .{}, RESULT);
                    }
                }
            }

            var force_read_to_requested = false;
            if (comptime FORCE_READ_BEFORE_WRITE) {
                const read_pos_i: i128 = @intCast(self.local_read_pos);
                if (start_pos_i < read_pos_i) {
                    if (comptime IS_CLAMPED) {
                        force_read_to_requested = true;
                    } else {
                        const bad_start_pos: IDX = if (start_pos_i < 0) 0 else @intCast(start_pos_i);
                        const seek_base_i: i128 = switch (comptime LOC_BASE) {
                            .AT_ABSOLUTE_INDEX, .AT_DATA_START, .AT_OFFSET_FROM_DATA_START => 0,
                            .AT_READ_POS, .AT_OFFSET_FROM_READ_POS, .AT_POS_OFFSET_FROM_READ_POS, .AT_NEG_OFFSET_FROM_READ_POS => @intCast(self.local_read_pos),
                            .AT_WRITE_POS, .AT_OFFSET_FROM_WRITE_POS, .AT_POS_OFFSET_FROM_WRITE_POS, .AT_NEG_OFFSET_FROM_WRITE_POS => @intCast(self.local_write_pos),
                            .AT_DATA_END, .AT_OFFSET_FROM_DATA_END, .AT_POS_OFFSET_FROM_DATA_END, .AT_NEG_OFFSET_FROM_DATA_END => @intCast(self.list.get_len()),
                            else => 0,
                        };
                        const seek_origin: SeekOrigin = switch (comptime LOC_BASE) {
                            .AT_ABSOLUTE_INDEX, .AT_DATA_START, .AT_OFFSET_FROM_DATA_START => .FROM_START_OF_DATA,
                            .AT_READ_POS, .AT_OFFSET_FROM_READ_POS, .AT_POS_OFFSET_FROM_READ_POS, .AT_NEG_OFFSET_FROM_READ_POS => .FROM_READ_POS,
                            .AT_WRITE_POS, .AT_OFFSET_FROM_WRITE_POS, .AT_POS_OFFSET_FROM_WRITE_POS, .AT_NEG_OFFSET_FROM_WRITE_POS => .FROM_WRITE_POS,
                            .AT_DATA_END, .AT_OFFSET_FROM_DATA_END, .AT_POS_OFFSET_FROM_DATA_END, .AT_NEG_OFFSET_FROM_DATA_END => .FROM_END_OF_DATA,
                            else => .FROM_START_OF_DATA,
                        };
                        const seek_delta: SIDX = @intCast(@as(i128, @intCast(bad_start_pos)) - seek_base_i);
                        return self.make_error(OP, Error.BYTE_WRITER_SEEK_WRITE_BEFORE_READ_POS, .seek_write_before_read(self.seek_info_rw(seek_origin, seek_delta)), .{}, RESULT);
                    }
                }
            }

            const max_idx_i: i128 = @intCast(math.maxInt(IDX));
            const initial_cap: IDX = num_cast(self.list.get_cap(), IDX);
            if (start_pos_i > @as(i128, @intCast(initial_cap))) {
                if (comptime GROW_ALLOWED) {
                    // The range will be grown once the operation's required end is known.
                } else if (comptime IS_CLAMPED) {
                    start_pos_i = @intCast(initial_cap);
                } else {
                    const bad_start_pos: IDX = if (start_pos_i > max_idx_i) math.maxInt(IDX) else @intCast(start_pos_i);
                    return self.make_error(OP, Error.BYTE_WRITER_SEEK_WRITE_BEYOND_DATA_END, .seek_write_beyond_data_end(.seek_from_absolute(self, self.absolute_base_pos + bad_start_pos, 0)), .{}, RESULT);
                }
            }
            if (start_pos_i > max_idx_i) {
                if (comptime IS_CLAMPED) {
                    start_pos_i = max_idx_i;
                } else {
                    return self.make_error(OP, Error.BYTE_WRITER_SEEK_WRITE_BEYOND_DATA_END, .seek_write_beyond_data_end(.seek_from_absolute(self, self.absolute_base_pos + math.maxInt(IDX), 0)), .{}, RESULT);
                }
            }
            if (comptime HAS_LOWER_LIMIT) {
                const lower_i: i128 = @intCast(self.lower_limit);
                if (start_pos_i < lower_i) start_pos_i = lower_i;
            }
            const start_pos: IDX = @intCast(start_pos_i);
            const force_read_to: ?IDX = if (comptime FORCE_READ_BEFORE_WRITE) (if (force_read_to_requested) start_pos else null) else null;
            const offset_from_original_pos_to_start_pos: SIDX = num_cast(start_pos, SIDX) - num_cast(original_write_pos, SIDX);

            var limit_pos: IDX = undefined;
            if (comptime QUANT == .UNTIL_ABSOLUTE_POSITION) {
                const abs_limit: IDX = @intCast(count_or_void);
                if (abs_limit < abs_base) {
                    return self.make_error(OP, Error.BYTE_WRITER_LIMIT_BEFORE_START, .no_extra_info(), .{}, RESULT);
                }
                limit_pos = abs_limit - abs_base;
                if (limit_pos < start_pos) {
                    return self.make_error(OP, Error.BYTE_WRITER_LIMIT_BEFORE_START, .no_extra_info(), .{}, RESULT);
                }
                if (comptime HAS_UPPER_LIMIT) {
                    if (limit_pos > self.upper_limit) {
                        return self.make_error(OP, Error.BYTE_WRITER_WRITE_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(true, @intCast(limit_pos), self.upper_limit)), .{}, RESULT);
                    }
                }
            }
            if (comptime QUANT == .UNTIL_READ_POSITION) {
                limit_pos = self.local_read_pos;
                if (comptime HAS_UPPER_LIMIT) limit_pos = @min(limit_pos, self.upper_limit);
                if (start_pos > limit_pos) {
                    return self.make_error(OP, Error.BYTE_WRITER_LIMIT_BEFORE_START, .no_extra_info(), .{}, RESULT);
                }
            }
            if (comptime QUANT == .UNTIL_END_OF_FREE_SPACE) {
                limit_pos = num_cast(self.list.get_cap(), IDX);
                if (comptime HAS_UPPER_LIMIT) limit_pos = @min(limit_pos, self.upper_limit);
                if (start_pos > limit_pos) {
                    return self.make_error(OP, Error.BYTE_WRITER_LIMIT_BEFORE_START, .no_extra_info(), .{}, RESULT);
                }
            }

            const is_zero_length = switch (comptime QUANT) {
                .EXACTLY, .UP_TO => count_or_void == 0,
                .UNTIL_END_OF_FREE_SPACE, .UNTIL_READ_POSITION, .UNTIL_ABSOLUTE_POSITION => limit_pos == start_pos,
            };

            if (is_zero_length) {
                if (comptime USAGE == .MAKE_SUB_WRITER_FOR or USAGE == .MAKE_SUB_READER_WRITER_FOR) {
                    if (start_pos > num_cast(self.list.get_len(), IDX)) {
                        if (comptime GROW_ALLOWED) self.grow_write_range(start_pos);
                        if (start_pos <= num_cast(self.list.get_cap(), IDX)) self.ensure_write_len(start_pos);
                    }
                }
                const result = self.build_write_op_result(USAGE, ELEM, ENC, start_pos, 0, 0, offset_from_original_pos_to_start_pos);
                if (comptime ADVANCE == .ADVANCE_WRITE_POS) self.apply_write_op_advance(start_pos, 0);
                if (comptime FORCE_READ_BEFORE_WRITE) {
                    if (force_read_to) |target| {
                        if (self.local_read_pos > target) self.local_read_pos = target;
                    }
                }
                return result;
            }

            var total_bytes: IDX = 0;
            var total_elems: IDX = 0;

            if (comptime IS_STATIC_LEN and (QUANT == .EXACTLY or QUANT == .UNTIL_ABSOLUTE_POSITION or QUANT == .UNTIL_READ_POSITION or QUANT == .UNTIL_END_OF_FREE_SPACE)) {
                var end_pos: IDX = start_pos;
                const cap_now: IDX = num_cast(self.list.get_cap(), IDX);
                if (comptime QUANT == .EXACTLY) {
                    const n_elems: IDX = @intCast(count_or_void);
                    const n_bytes = n_elems * T_SIZE;
                    end_pos = start_pos + n_bytes;
                    total_elems = n_elems;
                    total_bytes = n_bytes;
                    if (comptime HAS_UPPER_LIMIT) {
                        if (end_pos > self.upper_limit) {
                            return self.make_error(OP, Error.BYTE_WRITER_WRITE_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(true, @intCast(end_pos), self.upper_limit)), .{}, RESULT);
                        }
                    }
                    if (end_pos > cap_now) {
                        if (comptime GROW_ALLOWED) {
                            self.grow_write_range(end_pos);
                        } else {
                            const available: IDX = if (cap_now > start_pos) cap_now - start_pos else 0;
                            return self.make_error(OP, Error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE, .out_of_space_to_write(self.write_out_of_space_info(start_pos, n_bytes, available)), .{}, RESULT);
                        }
                    }
                } else {
                    var max_end = limit_pos;
                    if (max_end > cap_now) {
                        if (comptime (GROW_ALLOWED and QUANT != .UNTIL_END_OF_FREE_SPACE)) {
                            // grown below to fit the rounded down end position
                        } else {
                            max_end = cap_now;
                        }
                    }
                    const available_bytes: IDX = if (max_end > start_pos) max_end - start_pos else 0;
                    const n_elems: IDX = @divFloor(available_bytes, T_SIZE);
                    total_elems = n_elems;
                    total_bytes = n_elems * T_SIZE;
                    end_pos = start_pos + total_bytes;
                    if (end_pos > cap_now) {
                        if (comptime GROW_ALLOWED) {
                            self.grow_write_range(end_pos);
                        }
                    }
                }
                if (total_bytes > 0) {
                    self.ensure_write_len(end_pos);
                    if (comptime USAGE == .COPY) {
                        if (comptime ELEM == .BYTES or ORDER == .SAME_ORDER) {
                            self.write_to_dest_at(start_pos, @ptrCast(src_ptr), total_bytes);
                        } else {
                            var i: IDX = 0;
                            while (i < total_elems) : (i += 1) {
                                self.write_from_type(T, &src_ptr[@intCast(i)], start_pos + i * T_SIZE, ORDER);
                            }
                        }
                    }
                }
            } else if (comptime IS_STATIC_LEN) {
                const max_elems: IDX = @intCast(count_or_void);
                const cap_now: IDX = num_cast(self.list.get_cap(), IDX);
                var n_elems = max_elems;
                if (comptime !GROW_ALLOWED) {
                    const available_bytes: IDX = if (cap_now > start_pos) cap_now - start_pos else 0;
                    const fit_elems: IDX = @divFloor(available_bytes, T_SIZE);
                    if (n_elems > fit_elems) n_elems = fit_elems;
                }
                if (comptime HAS_UPPER_LIMIT) {
                    const available_upper: IDX = if (self.upper_limit > start_pos) self.upper_limit - start_pos else 0;
                    const fit_elems: IDX = @divFloor(available_upper, T_SIZE);
                    if (n_elems > fit_elems) n_elems = fit_elems;
                }
                total_elems = n_elems;
                total_bytes = n_elems * T_SIZE;
                const end_pos = start_pos + total_bytes;
                if (end_pos > cap_now) {
                    if (comptime GROW_ALLOWED) {
                        self.grow_write_range(end_pos);
                    }
                }
                if (total_bytes > 0) {
                    self.ensure_write_len(end_pos);
                    if (comptime USAGE == .COPY) {
                        if (comptime ELEM == .BYTES or ORDER == .SAME_ORDER) {
                            self.write_to_dest_at(start_pos, @ptrCast(src_ptr), total_bytes);
                        } else {
                            var i: IDX = 0;
                            while (i < total_elems) : (i += 1) {
                                self.write_from_type(T, &src_ptr[@intCast(i)], start_pos + i * T_SIZE, ORDER);
                            }
                        }
                    }
                }
            } else {
                const has_max_elems = QUANT == .EXACTLY or QUANT == .UP_TO;
                const max_elems: IDX = if (comptime has_max_elems) @intCast(count_or_void) else 0;
                const has_byte_limit = QUANT == .UNTIL_ABSOLUTE_POSITION or QUANT == .UNTIL_READ_POSITION or QUANT == .UNTIL_END_OF_FREE_SPACE;
                const StopReason = enum { NONE, OUT_OF_SPACE, AT_LIMIT };
                var stop_reason: StopReason = .NONE;

                if (comptime USAGE == .COPY) {
                    if (comptime QUANT == .EXACTLY) {
                        const min_per_elem: IDX = @intCast(@max(AS_UINT.UINT_ELEM_COUNT, 1));
                        const low_bytes = max_elems * min_per_elem;
                        const low_end = start_pos + low_bytes;
                        if (comptime HAS_UPPER_LIMIT) {
                            if (low_end > self.upper_limit) {
                                return self.make_error(OP, Error.BYTE_WRITER_WRITE_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(true, @intCast(low_end), self.upper_limit)), .{}, RESULT);
                            }
                        }
                        if (comptime !GROW_ALLOWED) {
                            const cap_now: IDX = num_cast(self.list.get_cap(), IDX);
                            if (low_end > cap_now) {
                                const available: IDX = if (cap_now > start_pos) cap_now - start_pos else 0;
                                return self.make_error(OP, Error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE, .out_of_space_to_write(self.write_out_of_space_info(start_pos, low_bytes, available)), .{}, RESULT);
                            }
                        }
                    }
                    var cur_pos = start_pos;
                    while (true) {
                        if (comptime has_max_elems) {
                            if (total_elems >= max_elems) break;
                        }
                        if (comptime has_byte_limit) {
                            if (cur_pos >= limit_pos) {
                                stop_reason = .AT_LIMIT;
                                break;
                            }
                        }
                        const elem_src: *const T = &src_ptr[@intCast(total_elems)];
                        const span = self.varint_elem_byte_len(T, VARINT_MODE, elem_src);
                        const next_end = cur_pos + span;
                        if (comptime has_byte_limit) {
                            if (next_end > limit_pos) {
                                stop_reason = .AT_LIMIT;
                                break;
                            }
                        }
                        if (comptime HAS_UPPER_LIMIT) {
                            if (next_end > self.upper_limit) {
                                if (comptime QUANT == .EXACTLY) {
                                    return self.make_error(OP, Error.BYTE_WRITER_WRITE_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(true, @intCast(next_end), self.upper_limit)), written_counts_from(total_bytes, total_elems), RESULT);
                                }
                                stop_reason = .AT_LIMIT;
                                break;
                            }
                        }
                        if (comptime (GROW_ALLOWED and QUANT != .UNTIL_END_OF_FREE_SPACE)) {
                            const cap_now: IDX = num_cast(self.list.get_cap(), IDX);
                            if (next_end > cap_now) self.grow_write_range(next_end);
                        } else {
                            const cap_now: IDX = num_cast(self.list.get_cap(), IDX);
                            if (next_end > cap_now) {
                                stop_reason = .OUT_OF_SPACE;
                                break;
                            }
                        }
                        self.ensure_write_len(next_end);
                        _ = self.write_varint_elem_at(T, VARINT_MODE, elem_src, cur_pos);
                        cur_pos = next_end;
                        total_bytes += span;
                        total_elems += 1;
                    }
                    if (comptime QUANT == .EXACTLY) {
                        if (total_elems < max_elems) {
                            const cap_now: IDX = num_cast(self.list.get_cap(), IDX);
                            const available: IDX = if (cap_now > start_pos) cap_now - start_pos else 0;
                            return self.make_error(OP, Error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE, .out_of_space_to_write(self.write_out_of_space_info(start_pos, total_bytes + 1, available)), written_counts_from(total_bytes, total_elems), RESULT);
                        }
                    }
                } else {
                    const cap_now: IDX = num_cast(self.list.get_cap(), IDX);
                    var scan_limit: IDX = if (comptime has_byte_limit)
                        limit_pos
                    else if (comptime GROW_ALLOWED)
                        math.maxInt(IDX)
                    else
                        cap_now;
                    if (comptime HAS_UPPER_LIMIT) scan_limit = @min(scan_limit, self.upper_limit);
                    var cur_pos = start_pos;
                    while (true) {
                        if (comptime has_max_elems) {
                            if (total_elems >= max_elems) break;
                        }
                        if (comptime has_byte_limit) {
                            if (cur_pos >= limit_pos) {
                                stop_reason = .AT_LIMIT;
                                break;
                            }
                        }
                        const scanned = self.scan_existing_varint_elem_span(T, cur_pos, scan_limit);
                        if (!scanned.complete) {
                            stop_reason = .AT_LIMIT;
                            break;
                        }
                        const next_end = cur_pos + scanned.span;
                        if (comptime HAS_UPPER_LIMIT) {
                            if (next_end > self.upper_limit) {
                                if (comptime QUANT == .EXACTLY) {
                                    return self.make_error(OP, Error.BYTE_WRITER_WRITE_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(true, @intCast(next_end), self.upper_limit)), written_counts_from(total_bytes, total_elems), RESULT);
                                }
                                stop_reason = .AT_LIMIT;
                                break;
                            }
                        }
                        if (comptime (!GROW_ALLOWED or QUANT == .UNTIL_END_OF_FREE_SPACE)) {
                            if (next_end > cap_now) {
                                stop_reason = .OUT_OF_SPACE;
                                break;
                            }
                        }
                        cur_pos = next_end;
                        total_bytes += scanned.span;
                        total_elems += 1;
                    }
                    if (comptime QUANT == .EXACTLY) {
                        if (total_elems < max_elems) {
                            if (comptime HAS_UPPER_LIMIT) {
                                if (stop_reason == .AT_LIMIT and cur_pos >= self.upper_limit) {
                                    return self.make_error(OP, Error.BYTE_WRITER_WRITE_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(true, @intCast(cur_pos), self.upper_limit)), written_counts_from(total_bytes, total_elems), RESULT);
                                }
                            }
                            const available: IDX = if (cap_now > start_pos) cap_now - start_pos else 0;
                            return self.make_error(OP, Error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE, .out_of_space_to_write(self.write_out_of_space_info(start_pos, total_bytes + 1, available)), written_counts_from(total_bytes, total_elems), RESULT);
                        }
                    }
                    if (total_bytes > 0) {
                        const end_pos = start_pos + total_bytes;
                        if (comptime (GROW_ALLOWED and QUANT != .UNTIL_END_OF_FREE_SPACE)) {
                            if (end_pos > cap_now) self.grow_write_range(end_pos);
                        }
                        if (end_pos <= num_cast(self.list.get_cap(), IDX)) {
                            self.ensure_write_len(end_pos);
                        }
                    }
                }
            }

            const result = self.build_write_op_result(USAGE, ELEM, ENC, start_pos, total_bytes, total_elems, offset_from_original_pos_to_start_pos);
            if (comptime ADVANCE == .ADVANCE_WRITE_POS) self.apply_write_op_advance(start_pos, total_bytes);
            if (comptime FORCE_READ_BEFORE_WRITE) {
                if (force_read_to) |target| {
                    if (self.local_read_pos > target) self.local_read_pos = target;
                }
            }
            return result;
        }

        pub fn write_op(
            self: *Self,
            comptime USAGE: WriteOpUsage,
            comptime ELEM: OpElem,
            comptime QUANT: WriteOpQuantity,
            count_or_void: WriteOpCountOrVoid(QUANT),
            comptime LOC: OpLocation,
            offset_or_void: OpOffset(LOC),
            comptime ENC: OpEncoding,
            comptime ADVANCE: WriteOpAdvance,
            comptime GROW: WriteOpGrow(CAN_GROW),
            src: WriteOpSrc(USAGE, ELEM.Type()),
        ) anyerror!WriteOpResult(USAGE, ELEM, ENC) {
            return self.write_op_impl(.WRITE_OP, USAGE, ELEM, QUANT, count_or_void, LOC, offset_or_void, ENC, ADVANCE, GROW, src);
        }

        fn read_to_type(self: *Self, comptime T: type, dest: *T, read_pos: IDX, comptime OP: Op, comptime ORDER: Order) anyerror!void {
            const total_bytes: IDX = @intCast(@sizeOf(T));
            if (comptime ORDER == .SAME_ORDER) {
                self.read_to_dest_at(read_pos, total_bytes, @ptrCast(dest), .SAME_ORDER);
                return;
            }
            const AS_UINT: TypedAsUintInfo = comptime typed_as_uint_info(T);
            if (comptime !AS_UINT.CAN_TREAT_AS_UINT) {
                return self.make_error(OP, Error.BYTE_READER_REVERSE_ENDIAN_UNSUPPORTED_TYPE, .reverse_endian_unsupported_type(), .{}, void);
            }
            const INT = @Int(.unsigned, AS_UINT.UINT_SIZE_BITS);
            const VEC = @Vector(AS_UINT.UINT_ELEM_COUNT, INT);
            const read_start = num_cast(read_pos, LIDX);
            if (comptime !SECOND_SLICE) {
                const dest_vec: *align(@alignOf(T)) VEC = @ptrCast(@alignCast(dest));
                const src_vec: *align(1) const VEC = @ptrCast(@alignCast(self.list.get_many_item_ptr_const(read_start)));
                dest_vec.* = @byteSwap(src_vec.*);
            } else {
                const slices = self.list.zig_split_slices_in_order_const(read_start, read_start + @as(LIDX, @intCast(@sizeOf(T))));
                if (slices[1].len == 0) {
                    const dest_vec: *align(@alignOf(T)) VEC = @ptrCast(@alignCast(dest));
                    const src_vec: *align(1) const VEC = @ptrCast(@alignCast(self.list.get_many_item_ptr_const(read_start)));
                    dest_vec.* = @byteSwap(src_vec.*);
                } else {
                    const dest_bytes: [*]u8 = @ptrCast(dest);
                    const elem_bytes: usize = AS_UINT.UINT_SIZE_BYTES;
                    var elem_idx: usize = 0;
                    while (elem_idx < AS_UINT.UINT_ELEM_COUNT) : (elem_idx += 1) {
                        const byte_off = elem_idx * elem_bytes;
                        const elem_start: LIDX = read_start + @as(LIDX, @intCast(byte_off));
                        const elem_slices = self.list.zig_split_slices_in_order_const(elem_start, elem_start + @as(LIDX, @intCast(elem_bytes)));
                        copy_to_dest(elem_slices[0].ptr, elem_slices[0].len, elem_slices[1].ptr, elem_slices[1].len, dest_bytes + byte_off, .REVERSE);
                    }
                }
            }
        }

        inline fn get_read_slices_from(self: *const Self, read_pos: IDX, count: IDX) [2][]const u8 {
            const read_start = num_cast(read_pos, LIDX);
            const read_end = read_start + num_cast(count, LIDX);
            return self.list.zig_split_slices_in_order_const(read_start, read_end);
        }

        inline fn get_read_slices(self: *const Self, count: IDX) [2][]const u8 {
            return self.get_read_slices_from(self.local_read_pos, count);
        }

        inline fn advance_read_pos(self: *Self, count: IDX) void {
            if (comptime READS_REMOVE_BYTES) {
                self.list.delete_range(0, num_cast(count, LIDX));
                self.absolute_base_pos += count;
                if (comptime WRITE) {
                    if (self.local_write_pos >= count) {
                        self.local_write_pos -= count;
                    } else {
                        self.local_write_pos = 0;
                    }
                }
                if (comptime HAS_LOWER_LIMIT) {
                    self.lower_limit = if (self.lower_limit > count) self.lower_limit - count else 0;
                }
                if (comptime HAS_UPPER_LIMIT) {
                    self.upper_limit = if (self.upper_limit > count) self.upper_limit - count else 0;
                }
                self.local_read_pos = 0;
            } else {
                self.local_read_pos += count;
            }
        }

        /// Seeks the read position to the specified absolute position relative to the very start of the original data.
        /// Returns the true byte offset from the current read position for cases where the
        /// origin wasn't the read position and/or the seek was clamped
        pub inline fn seek_read_absolute(self: *Self, absolute_position: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
            assert_read(@src());
            const BASE_LOC: OpLocation = .AT_ABSOLUTE_INDEX;
            const LOC: OpLocation = comptime if (CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) BASE_LOC.clamped() else BASE_LOC;
            const res = try self.read_op_impl(.SEEK_READ_ABSOLUTE, .IGNORE, .bytes(), .EXACTLY, 0, LOC, @as(usize, @intCast(absolute_position)), .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.offset_from_original_pos_to_start_pos;
        }

        /// Seeks the read position to the specified offset from the designated origin. Direction can be
        /// positive or negative. Returns the true byte offset from the current read position for cases where the
        /// origin wasn't the read position and/or the seek was clamped
        pub inline fn seek_read(self: *Self, comptime ORIGIN: SeekOrigin, offset: SIDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
            assert_read(@src());
            if (offset < 0) {
                const abs_off = @as(IDX, @intCast(@abs(offset)));
                return self.seek_read_backward_internal(.SEEK_READ, ORIGIN, abs_off, CLAMP);
            } else {
                const off = @as(IDX, @intCast(offset));
                return self.seek_read_forward_internal(.SEEK_READ, ORIGIN, off, CLAMP);
            }
        }

        /// Seeks the read position to the specified offset forward from the designated origin.
        /// Returns the true byte offset from the current read position for cases where the
        /// origin wasn't the read position and/or the seek was clamped
        pub fn seek_read_forward(self: *Self, comptime ORIGIN: SeekOrigin, offset: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
            assert_read(@src());
            return self.seek_read_forward_internal(.SEEK_READ_FORWARD, ORIGIN, offset, CLAMP);
        }

        fn seek_read_forward_internal(self: *Self, comptime OP: Op, comptime ORIGIN: SeekOrigin, offset: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
            const BASE_LOC: OpLocation = comptime switch (ORIGIN) {
                .ABSOLUTE_POS, .FROM_START_OF_DATA => .AT_OFFSET_FROM_DATA_START,
                .FROM_READ_POS => .AT_POS_OFFSET_FROM_READ_POS,
                .FROM_WRITE_POS => .AT_POS_OFFSET_FROM_WRITE_POS,
                .FROM_END_OF_DATA => .AT_POS_OFFSET_FROM_DATA_END,
            };
            const LOC: OpLocation = comptime if (CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) BASE_LOC.clamped() else BASE_LOC;
            const res = try self.read_op_impl(OP, .IGNORE, .bytes(), .EXACTLY, 0, LOC, @as(usize, @intCast(offset)), .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.offset_from_original_pos_to_start_pos;
        }

        /// Seeks the read position to the specified offset backward from the designated origin.
        /// Returns the true byte offset from the current read position for cases where the
        /// origin wasn't the read position and/or the seek was clamped
        pub inline fn seek_read_backward(self: *Self, comptime ORIGIN: SeekOrigin, offset: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
            assert_read(@src());
            return self.seek_read_backward_internal(.SEEK_READ_BACKWARD, ORIGIN, offset, CLAMP);
        }

        fn seek_read_backward_internal(self: *Self, comptime OP: Op, comptime ORIGIN: SeekOrigin, offset: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
            const BASE_LOC: OpLocation = comptime switch (ORIGIN) {
                .ABSOLUTE_POS, .FROM_START_OF_DATA, .FROM_READ_POS => .AT_NEG_OFFSET_FROM_READ_POS,
                .FROM_WRITE_POS => .AT_NEG_OFFSET_FROM_WRITE_POS,
                .FROM_END_OF_DATA => .AT_NEG_OFFSET_FROM_DATA_END,
            };
            const LOC: OpLocation = comptime if (CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) BASE_LOC.clamped() else BASE_LOC;
            const loc_offset: usize = if (comptime (ORIGIN == .ABSOLUTE_POS or ORIGIN == .FROM_START_OF_DATA)) blk: {
                const local_read_pos: usize = @intCast(self.local_read_pos);
                break :blk local_read_pos +| @as(usize, @intCast(offset));
            } else @as(usize, @intCast(offset));
            const res = try self.read_op_impl(OP, .IGNORE, .bytes(), .EXACTLY, 0, LOC, loc_offset, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.offset_from_original_pos_to_start_pos;
        }

        /// Reads exactly `count` bytes from the data into the destination, and advances the
        /// read position. Never performs partial reads. Endianness is ignored.
        pub inline fn read_n(self: *Self, count: IDX, dest: [*]u8) anyerror!void {
            assert_read(@src());
            _ = try self.read_op_impl(.READ_N, .COPY, .bytes(), .EXACTLY, @intCast(count), .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, u8).to_dest(dest));
        }
        /// Reads up to `count` bytes from the data into the destination, and advances the
        /// read position. Partial reads are possible, and returns the number of bytes read. Endianness is ignored.
        pub inline fn read_up_to_n(self: *Self, count: IDX, dest: [*]u8) anyerror!IDX {
            assert_read(@src());
            const res = try self.read_op_impl(.READ_UP_TO_N, .COPY, .bytes(), .UP_TO, @intCast(count), .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, u8).to_dest(dest));
            return res.bytes;
        }
        /// Reads exactly `@sizeOf(T)` bytes from the data into the destination, and advances the
        /// read position. Never performs partial reads. Reverses the byte order for native endian if needed
        pub inline fn read_type(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, dest: *T) anyerror!void {
            assert_read(@src());
            const ENC = comptime read_op_encoding_from_endian(DATA_ENDIAN);
            _ = try self.read_op_impl(.READ_TYPE, .COPY, .types(T), .EXACTLY, 1, .AT_READ_POS, {}, ENC, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest_single(dest));
        }
        /// Reads up to `count * @sizeOf(T)` bytes from the data into the destination, and advances the
        /// read position. Never performs partial reads of individual elements, but may stop before `count` elements
        /// are read if there is not enough data. Reverses the byte order for native endian if needed.
        /// Returns the number of elements read. Errors cache the number of elements read in `err_info`.
        pub inline fn read_up_to_n_types(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, count: usize, dest: [*]T) anyerror!IDX {
            assert_read(@src());
            const ENC = comptime read_op_encoding_from_endian(DATA_ENDIAN);
            const res = try self.read_op_impl(.READ_UP_TO_N_TYPES, .COPY, .types(T), .UP_TO, count, .AT_READ_POS, {}, ENC, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest(dest));
            return res.elems;
        }
        /// Reads exactly `count * @sizeOf(T)` bytes from the data into the destination, and advances the
        /// read position. Never performs partial reads of individual elements. Reverses the byte order for
        /// native endian if needed. Returns the number of elements read. Does not advance the read position on error.
        pub inline fn read_n_types(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, count: usize, dest: [*]T) anyerror!IDX {
            assert_read(@src());
            const ENC = comptime read_op_encoding_from_endian(DATA_ENDIAN);
            const res = try self.read_op_impl(.READ_N_TYPES, .COPY, .types(T), .EXACTLY, count, .AT_READ_POS, {}, ENC, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest(dest));
            return res.elems;
        }
        /// Reads as many bytes from the data into the destination as needed for varint encoding, and advances the
        /// read position by that amount. Never advances the read position if an error occurs, but it CAN fill in partial values to the destination.
        /// Returns the number of bytes read.
        pub inline fn read_type_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, dest: *T) anyerror!IDX {
            assert_read(@src());
            const ENC: OpEncoding = switch (comptime MODE) {
                .VARINT => .VARINT_ENCODING,
                .VARINT_ZIGZAG => .VARINT_ZIGZAG_ENCODING,
            };
            const res = try self.read_op_impl(.READ_TYPE_VARINT, .COPY, .types(T), .EXACTLY, 1, .AT_READ_POS, {}, ENC, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest_single(dest));
            return res.bytes;
        }
        /// Reads as many bytes from the data into the destination as needed for varint encoding of `count` elements of type `T`, and advances the
        /// read position by that amount. Only advances the read position by whole elements that did not error, but it CAN fill in partial values to the destination.
        /// Returns the number of elements and bytes read. May stop before `count` elements are read if there is not enough data.
        /// Errors cache the number of elements/bytes read in `err_info`.
        pub inline fn read_up_to_n_types_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, count: usize, dest: [*]T) anyerror!BytesElements {
            assert_read(@src());
            const ENC: OpEncoding = switch (comptime MODE) {
                .VARINT => .VARINT_ENCODING,
                .VARINT_ZIGZAG => .VARINT_ZIGZAG_ENCODING,
            };
            const res = try self.read_op_impl(.READ_UP_TO_N_TYPES_VARINT, .COPY, .types(T), .UP_TO, count, .AT_READ_POS, {}, ENC, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest(dest));
            return BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos };
        }
        /// Reads exactly `count` varint-encoded elements of type `T` from the data into the destination, and
        /// advances the read position by that amount. Never performs partial reads of individual elements and
        /// does not advance the read position on error. Returns the number of elements and bytes read.
        pub inline fn read_n_types_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, count: usize, dest: [*]T) anyerror!BytesElements {
            assert_read(@src());
            const ENC: OpEncoding = switch (comptime MODE) {
                .VARINT => .VARINT_ENCODING,
                .VARINT_ZIGZAG => .VARINT_ZIGZAG_ENCODING,
            };
            const res = try self.read_op_impl(.READ_N_TYPES_VARINT, .COPY, .types(T), .EXACTLY, count, .AT_READ_POS, {}, ENC, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest(dest));
            return BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos };
        }
        /// Reads exactly `count` bytes from the data into the destination, without advancing
        /// the read position. Never performs partial reads. Endianness is ignored.
        pub inline fn peek_n(self: *Self, count: IDX, dest: [*]u8) anyerror!void {
            assert_read(@src());
            _ = try self.read_op_impl(.PEEK_N, .COPY, .bytes(), .EXACTLY, @intCast(count), .AT_READ_POS, {}, .NO_ENCODING, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, u8).to_dest(dest));
        }
        /// Reads exactly `@sizeOf(T)` bytes from the data into the destination, without advancing
        /// the read position. Never performs partial reads. Reverses the byte order for native endian if needed
        pub inline fn peek_type(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, dest: *T) anyerror!void {
            assert_read(@src());
            const ENC = comptime read_op_encoding_from_endian(DATA_ENDIAN);
            _ = try self.read_op_impl(.PEEK_TYPE, .COPY, .types(T), .EXACTLY, 1, .AT_READ_POS, {}, ENC, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest_single(dest));
        }
        /// Reads as many bytes from the data into the destination as needed for varint encoding, without advancing
        /// the read position. It CAN fill in partial values to the destination even if an error occurs.
        /// Returns the number of bytes peeked.
        pub inline fn peek_type_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, dest: *T) anyerror!IDX {
            assert_read(@src());
            const ENC: OpEncoding = switch (comptime MODE) {
                .VARINT => .VARINT_ENCODING,
                .VARINT_ZIGZAG => .VARINT_ZIGZAG_ENCODING,
            };
            const res = try self.read_op_impl(.PEEK_TYPE_VARINT, .COPY, .types(T), .EXACTLY, 1, .AT_READ_POS, {}, ENC, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest_single(dest));
            return res.bytes;
        }
        /// Reads up to `count` bytes from the data into the destination, without advancing
        /// the read position. Partial reads are possible, and returns the number of bytes read. Endianness is ignored.
        pub inline fn peek_up_to_n(self: *Self, count: IDX, dest: [*]u8) anyerror!IDX {
            assert_read(@src());
            const res = try self.read_op_impl(.PEEK_UP_TO_N, .COPY, .bytes(), .UP_TO, @intCast(count), .AT_READ_POS, {}, .NO_ENCODING, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, u8).to_dest(dest));
            return res.bytes;
        }
        /// Reads exactly `count * @sizeOf(T)` bytes from the data into the destination, without advancing
        /// the read position. Never performs partial reads of individual elements. Reverses the byte order
        /// for native endian if needed. Returns the number of elements read.
        pub inline fn peek_n_types(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, count: usize, dest: [*]T) anyerror!IDX {
            assert_read(@src());
            const ENC = comptime read_op_encoding_from_endian(DATA_ENDIAN);
            const res = try self.read_op_impl(.PEEK_N_TYPES, .COPY, .types(T), .EXACTLY, count, .AT_READ_POS, {}, ENC, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest(dest));
            return res.elems;
        }
        /// Reads exactly `count` varint-encoded elements of type `T` from the data into the destination,
        /// without advancing the read position. Never performs partial reads of individual elements.
        /// Returns the number of elements and bytes read.
        pub inline fn peek_n_types_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, count: usize, dest: [*]T) anyerror!BytesElements {
            assert_read(@src());
            const ENC: OpEncoding = switch (comptime MODE) {
                .VARINT => .VARINT_ENCODING,
                .VARINT_ZIGZAG => .VARINT_ZIGZAG_ENCODING,
            };
            const res = try self.read_op_impl(.PEEK_N_TYPES_VARINT, .COPY, .types(T), .EXACTLY, count, .AT_READ_POS, {}, ENC, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest(dest));
            return BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos };
        }
        /// Reads up to `count * @sizeOf(T)` bytes from the data into the destination, without advancing
        /// the read position. Never performs partial reads of individual elements, and stops before `count`
        /// elements are read if there is not enough data. Reverses the byte order for native endian if needed.
        /// Returns the number of elements read.
        pub inline fn peek_up_to_n_types(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, count: usize, dest: [*]T) anyerror!IDX {
            assert_read(@src());
            const ENC = comptime read_op_encoding_from_endian(DATA_ENDIAN);
            const res = try self.read_op_impl(.PEEK_UP_TO_N_TYPES, .COPY, .types(T), .UP_TO, count, .AT_READ_POS, {}, ENC, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest(dest));
            return res.elems;
        }
        /// Reads as many bytes from the data into the destination as needed for varint encoding of up to `count`
        /// elements of type `T`, without advancing the read position. Never performs partial reads of individual
        /// elements, and stops before `count` elements are read if there is not enough data.
        /// Returns the number of elements and bytes read.
        pub inline fn peek_up_to_n_types_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, count: usize, dest: [*]T) anyerror!BytesElements {
            assert_read(@src());
            const ENC: OpEncoding = switch (comptime MODE) {
                .VARINT => .VARINT_ENCODING,
                .VARINT_ZIGZAG => .VARINT_ZIGZAG_ENCODING,
            };
            const res = try self.read_op_impl(.PEEK_UP_TO_N_TYPES_VARINT, .COPY, .types(T), .UP_TO, count, .AT_READ_POS, {}, ENC, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest(dest));
            return BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos };
        }
        /// Skips exactly `count` bytes to read in the data, and advances the
        /// read position. Never performs partial skips.
        pub inline fn skip_read_n(self: *Self, count: IDX) anyerror!void {
            assert_read(@src());
            _ = try self.read_op_impl(.SKIP_READ_N, .IGNORE, .bytes(), .EXACTLY, @intCast(count), .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
        }
        /// Reads up to `count` bytes to read in the data, and advances the
        /// read position. Partial skips are possible, and returns the number of bytes skipped.
        pub inline fn skip_read_up_to_n(self: *Self, count: IDX) anyerror!IDX {
            assert_read(@src());
            const res = try self.read_op_impl(.SKIP_READ_UP_TO_N, .IGNORE, .bytes(), .UP_TO, @intCast(count), .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.bytes;
        }
        /// Skips exactly `@sizeOf(T)` bytes in the data, and advances the
        /// read position. Never advances the read position if an error occurs.
        pub inline fn skip_read_type(self: *Self, comptime T: type) anyerror!void {
            assert_read(@src());
            _ = try self.read_op_impl(.SKIP_READ_TYPE, .IGNORE, .types(T), .EXACTLY, 1, .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
        }
        /// Skips as many bytes in the data as needed for varint encoding, and advances the
        /// read position by that amount. Never advances the read position if an error occurs.
        /// Returns the number of bytes skipped.
        pub inline fn skip_read_type_varint(self: *Self, comptime T: type) anyerror!IDX {
            assert_read(@src());
            const res = try self.read_op_impl(.SKIP_READ_TYPE_VARINT, .IGNORE, .types(T), .EXACTLY, 1, .AT_READ_POS, {}, .VARINT_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.bytes;
        }
        /// Skips up to `count * @sizeOf(T)` bytes in the data, and advances the read position by that amount.
        /// Never performs partial skips of individual elements, and stops before `count` elements are skipped
        /// if there is not enough data. Returns the number of elements skipped.
        pub inline fn skip_read_up_to_n_types(self: *Self, comptime T: type, count: usize) anyerror!IDX {
            assert_read(@src());
            const res = try self.read_op_impl(.SKIP_READ_UP_TO_N_TYPES, .IGNORE, .types(T), .UP_TO, count, .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.elems;
        }
        /// Skips as many bytes in the data as needed for varint encoding of up to `count` elements of type `T`,
        /// and advances the read position by that amount. Never performs partial skips of individual elements,
        /// and stops before `count` elements are skipped if there is not enough data.
        /// Returns the number of elements and bytes skipped.
        pub inline fn skip_read_up_to_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!BytesElements {
            assert_read(@src());
            const res = try self.read_op_impl(.SKIP_READ_UP_TO_N_TYPES_VARINT, .IGNORE, .types(T), .UP_TO, count, .AT_READ_POS, {}, .VARINT_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos };
        }
        /// Skips exactly `count * @sizeOf(T)` bytes in the data, and advances the read position by that amount.
        /// Never performs partial skips of individual elements and does not advance the read position on error.
        /// Returns the number of elements skipped.
        pub inline fn skip_read_n_types(self: *Self, comptime T: type, count: usize) anyerror!IDX {
            assert_read(@src());
            const res = try self.read_op_impl(.SKIP_READ_N_TYPES, .IGNORE, .types(T), .EXACTLY, count, .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.elems;
        }
        /// Skips exactly `count` varint-encoded elements of type `T` in the data, and advances the read position
        /// by that amount. Never performs partial skips of individual elements and does not advance the read
        /// position on error. Returns the number of elements and bytes skipped.
        pub inline fn skip_read_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!BytesElements {
            assert_read(@src());
            const res = try self.read_op_impl(.SKIP_READ_N_TYPES_VARINT, .IGNORE, .types(T), .EXACTLY, count, .AT_READ_POS, {}, .VARINT_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos };
        }
        /// Starts a sub-reader that can read exactly `count` bytes from a sub-slice of the data, and advances the
        /// read position. Never makes partial sub-readers.
        pub inline fn sub_read_n(self: *Self, count: IDX) anyerror!SubReader {
            assert_read(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.SUB_READ_N, .MAKE_SUB_READER_FOR, .bytes(), .EXACTLY, @intCast(count), .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.sub_reader;
        }
        /// Starts a sub-reader that can read up to `count` bytes from a sub-slice of the data, and advances the
        /// read position. Partial sub-readers are possible, and returns the number of bytes the sub-reader can read.
        pub inline fn sub_read_up_to_n(self: *Self, count: IDX) anyerror!struct { SubReader, IDX } {
            assert_read(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.SUB_READ_UP_TO_N, .MAKE_SUB_READER_FOR, .bytes(), .UP_TO, @intCast(count), .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return .{ res.sub_reader, res.bytes };
        }
        /// Starts a sub-reader that can read exactly `@sizeOf(T)` bytes in the data, and advances the
        /// read position. Never makes partial sub-readers.
        pub inline fn sub_read_type(self: *Self, comptime T: type) anyerror!SubReader {
            assert_read(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.SUB_READ_TYPE, .MAKE_SUB_READER_FOR, .types(T), .EXACTLY, 1, .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.sub_reader;
        }
        /// Starts a sub-reader that can read as many bytes in the data as needed for varint encoding, and advances the
        /// read position by that amount. Never makes partial sub-readers.
        pub inline fn sub_read_type_varint(self: *Self, comptime T: type) anyerror!struct { SubReader, IDX } {
            assert_read(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.SUB_READ_TYPE_VARINT, .MAKE_SUB_READER_FOR, .types(T), .EXACTLY, 1, .AT_READ_POS, {}, .VARINT_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return .{ res.sub_reader, res.bytes };
        }
        /// Starts a sub-reader that can read up to `count` elements of type `T` from a sub-slice of the data, and
        /// advances the read position. Partial sub-readers are possible, and stop on whole elements if there is not
        /// enough data. Returns the number of elements the sub-reader can read.
        pub inline fn sub_read_up_to_n_types(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReader, IDX } {
            assert_read(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.SUB_READ_UP_TO_N_TYPES, .MAKE_SUB_READER_FOR, .types(T), .UP_TO, count, .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return .{ res.sub_reader, res.elems };
        }
        /// Starts a sub-reader that can read up to `count` varint-encoded elements of type `T` from a sub-slice of
        /// the data, and advances the read position. Partial sub-readers are possible, and stop on whole elements if
        /// there is not enough data. Returns the number of elements and bytes the sub-reader can read.
        pub inline fn sub_read_up_to_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReader, BytesElements } {
            assert_read(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.SUB_READ_UP_TO_N_TYPES_VARINT, .MAKE_SUB_READER_FOR, .types(T), .UP_TO, count, .AT_READ_POS, {}, .VARINT_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return .{ res.sub_reader, BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos } };
        }
        /// Starts a sub-reader that can read exactly `count` elements of type `T` from a sub-slice of the data, and
        /// advances the read position. Never makes partial sub-readers and does not advance the read position on
        /// error. Returns the number of elements the sub-reader can read.
        pub inline fn sub_read_n_types(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReader, IDX } {
            assert_read(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.SUB_READ_N_TYPES, .MAKE_SUB_READER_FOR, .types(T), .EXACTLY, count, .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return .{ res.sub_reader, res.elems };
        }
        /// Starts a sub-reader that can read exactly `count` varint-encoded elements of type `T` from a sub-slice
        /// of the data, and advances the read position. Never makes partial sub-readers and does not advance the
        /// read position on error. Returns the number of elements and bytes the sub-reader can read.
        pub inline fn sub_read_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReader, BytesElements } {
            assert_read(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.SUB_READ_N_TYPES_VARINT, .MAKE_SUB_READER_FOR, .types(T), .EXACTLY, count, .AT_READ_POS, {}, .VARINT_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return .{ res.sub_reader, BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos } };
        }
        /// Starts a sub-reader-writer that can read/write exactly `count` bytes from a sub-slice of the data, starting from the current read position,
        /// and advances the read position. Never makes partial sub-reader-writers. Write position and read position both
        /// initialize at the start of the slice.
        pub inline fn sub_read_write_n_from_read_pos(self: *Self, count: IDX) anyerror!SubReaderWriter {
            assert_read(@src());
            assert_write(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.SUB_READ_WRITE_N_FROM_READ_POS, .MAKE_SUB_READER_WRITER_FOR, .bytes(), .EXACTLY, @intCast(count), .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.sub_reader_writer;
        }
        /// Starts a sub-reader-writer that can read/write up to `count` bytes from a sub-slice of the data, starting from the current read position,
        /// and advances the read position. Partial sub-readers are possible, and returns the number of bytes the sub-reader-writer can access. Write position and read position both
        /// initialize at the start of the slice.
        pub inline fn sub_read_write_up_to_n_from_read_pos(self: *Self, count: IDX) anyerror!struct { SubReaderWriter, IDX } {
            assert_read(@src());
            assert_write(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.SUB_READ_WRITE_UP_TO_N_FROM_READ_POS, .MAKE_SUB_READER_WRITER_FOR, .bytes(), .UP_TO, @intCast(count), .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return .{ res.sub_reader_writer, res.bytes };
        }
        /// Starts a sub-reader-writer that can read/write up to `count` elements of type `T` from a sub-slice of the
        /// data, starting from the current read position, and advances the read position. Partial sub-reader-writers
        /// are possible, and stop on whole elements if there is not enough data. Returns the number of elements the
        /// sub-reader-writer can access. Write position and read position both initialize at the start of the slice.
        pub inline fn sub_read_write_up_to_n_types_from_read_pos(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReaderWriter, IDX } {
            assert_read(@src());
            assert_write(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.SUB_READ_WRITE_UP_TO_N_TYPES_FROM_READ_POS, .MAKE_SUB_READER_WRITER_FOR, .types(T), .UP_TO, count, .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return .{ res.sub_reader_writer, res.elems };
        }
        /// Starts a sub-reader-writer that can read/write up to `count` varint-encoded elements of type `T` from a
        /// sub-slice of the data, starting from the current read position, and advances the read position. Partial
        /// sub-reader-writers are possible, and stop on whole elements if there is not enough data. Returns the number
        /// of elements and bytes the sub-reader-writer can access. Write position and read position both initialize
        /// at the start of the slice.
        pub inline fn sub_read_write_up_to_n_types_varint_from_read_pos(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReaderWriter, BytesElements } {
            assert_read(@src());
            assert_write(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.SUB_READ_WRITE_UP_TO_N_TYPES_VARINT_FROM_READ_POS, .MAKE_SUB_READER_WRITER_FOR, .types(T), .UP_TO, count, .AT_READ_POS, {}, .VARINT_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return .{ res.sub_reader_writer, BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos } };
        }
        /// Starts a sub-reader-writer that can read/write exactly `count` elements of type `T` from a sub-slice of
        /// the data, starting from the current read position, and advances the read position. Never makes partial
        /// sub-reader-writers and does not advance the read position on error. Returns the number of elements the
        /// sub-reader-writer can access. Write position and read position both initialize at the start of the slice.
        pub inline fn sub_read_write_n_types_from_read_pos(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReaderWriter, IDX } {
            assert_read(@src());
            assert_write(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.SUB_READ_WRITE_N_TYPES_FROM_READ_POS, .MAKE_SUB_READER_WRITER_FOR, .types(T), .EXACTLY, count, .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return .{ res.sub_reader_writer, res.elems };
        }
        /// Starts a sub-reader-writer that can read/write exactly `count` varint-encoded elements of type `T` from
        /// a sub-slice of the data, starting from the current read position, and advances the read position. Never
        /// makes partial sub-reader-writers and does not advance the read position on error. Returns the number of
        /// elements and bytes the sub-reader-writer can access. Write position and read position both initialize at
        /// the start of the slice.
        pub inline fn sub_read_write_n_types_varint_from_read_pos(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReaderWriter, BytesElements } {
            assert_read(@src());
            assert_write(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.SUB_READ_WRITE_N_TYPES_VARINT_FROM_READ_POS, .MAKE_SUB_READER_WRITER_FOR, .types(T), .EXACTLY, count, .AT_READ_POS, {}, .VARINT_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return .{ res.sub_reader_writer, BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos } };
        }
        /// Starts a sub-reader-writer that can read/write exactly `@sizeOf(T)` bytes in the data, starting from the current read position, and advances the
        /// read position. Never makes partial sub-readers.
        pub inline fn sub_read_write_type(self: *Self, comptime T: type) anyerror!SubReaderWriter {
            assert_read(@src());
            assert_write(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.SUB_READ_WRITE_TYPE, .MAKE_SUB_READER_WRITER_FOR, .types(T), .EXACTLY, 1, .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.sub_reader_writer;
        }
        /// Starts a sub-reader-writer that can read as many bytes in the data as needed for varint encoding, starting from the current read position, and advances the
        /// read position by that amount. Never makes partial sub-readers.
        /// Returns the number of bytes the sub-reader can read.
        pub inline fn sub_read_write_type_varint(self: *Self, comptime T: type) anyerror!struct { SubReaderWriter, IDX } {
            assert_read(@src());
            assert_write(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.SUB_READ_WRITE_TYPE_VARINT, .MAKE_SUB_READER_WRITER_FOR, .types(T), .EXACTLY, 1, .AT_READ_POS, {}, .VARINT_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return .{ res.sub_reader_writer, res.bytes };
        }
        /// Returns a slice (or 2 logical slices) of exactly `count` bytes directly in the data buffer, starting from the read position,
        /// without advancing the read position
        ///
        /// If reads remove bytes from buffer, future reads will invalidate the view.
        pub inline fn view_read_n(self: *Self, count: IDX) anyerror!ByteView {
            assert_read(@src());
            const res = try self.read_op_impl(.VIEW_READ_N, .VIEW, .bytes(), .EXACTLY, @intCast(count), .AT_READ_POS, {}, .NO_ENCODING, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of up to `count` bytes directly in the data buffer, starting from the read position,
        /// without advancing the read position
        ///
        /// If reads remove bytes from buffer, future reads will invalidate the view.
        pub inline fn view_read_up_to_n(self: *Self, count: IDX) anyerror!ByteView {
            assert_read(@src());
            const res = try self.read_op_impl(.VIEW_READ_UP_TO_N, .VIEW, .bytes(), .UP_TO, @intCast(count), .AT_READ_POS, {}, .NO_ENCODING, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a contiguous view of up to `count` elements of type `T` directly in the data buffer, starting
        /// from the read position, without advancing the read position. Only complete elements are included.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        /// If reads remove bytes from buffer, future reads will invalidate the view.
        pub inline fn view_read_up_to_n_types(self: *Self, comptime T: type, count: usize) anyerror!ElemViewContig(T) {
            assert_read(@src());
            assert_no_second_slice(@src());
            const res = try self.read_op_impl(.VIEW_READ_UP_TO_N_TYPES, .VIEW, .types(T), .UP_TO, count, .AT_READ_POS, {}, .NO_ENCODING, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a contiguous view of exactly `count` elements of type `T` directly in the data buffer, starting
        /// from the read position, without advancing the read position.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        /// If reads remove bytes from buffer, future reads will invalidate the view.
        pub inline fn view_read_n_types(self: *Self, comptime T: type, count: usize) anyerror!ElemViewContig(T) {
            assert_read(@src());
            assert_no_second_slice(@src());
            const res = try self.read_op_impl(.VIEW_READ_N_TYPES, .VIEW, .types(T), .EXACTLY, count, .AT_READ_POS, {}, .NO_ENCODING, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of the encoded bytes for up to `count` varint-encoded elements
        /// of type `T` directly in the data buffer, starting from the read position, without advancing the read
        /// position. Only complete elements are included. The view is of the raw varint-encoded bytes.
        ///
        /// If reads remove bytes from buffer, future reads will invalidate the view.
        pub inline fn view_read_up_to_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!ByteView {
            assert_read(@src());
            const res = try self.read_op_impl(.VIEW_READ_UP_TO_N_TYPES_VARINT, .VIEW, .types(T), .UP_TO, count, .AT_READ_POS, {}, .VARINT_ENCODING, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of the encoded bytes for exactly `count` varint-encoded
        /// elements of type `T` directly in the data buffer, starting from the read position, without advancing
        /// the read position. The view is of the raw varint-encoded bytes.
        ///
        /// If reads remove bytes from buffer, future reads will invalidate the view.
        pub inline fn view_read_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!ByteView {
            assert_read(@src());
            const res = try self.read_op_impl(.VIEW_READ_N_TYPES_VARINT, .VIEW, .types(T), .EXACTLY, count, .AT_READ_POS, {}, .VARINT_ENCODING, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of exactly `count` bytes directly in the data buffer, starting from the read position,
        /// and advances the read position.
        pub inline fn view_advance_read_n(self: *Self, count: IDX) anyerror!ByteView {
            assert_read(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.VIEW_ADVANCE_READ_N, .VIEW, .bytes(), .EXACTLY, @intCast(count), .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of up to `count` bytes directly in the data buffer, starting from the read position,
        /// and advances the read position.
        pub inline fn view_advance_read_up_to_n(self: *Self, count: IDX) anyerror!ByteView {
            assert_read(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.VIEW_ADVANCE_READ_UP_TO_N, .VIEW, .bytes(), .UP_TO, @intCast(count), .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a contiguous view of up to `count` elements of type `T` directly in the data buffer, starting
        /// from the read position, and advances the read position by the bytes viewed. Only complete elements are
        /// included.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        pub inline fn view_advance_read_up_to_n_types(self: *Self, comptime T: type, count: usize) anyerror!ElemViewContig(T) {
            assert_read(@src());
            assert_no_second_slice(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.VIEW_ADVANCE_READ_UP_TO_N_TYPES, .VIEW, .types(T), .UP_TO, count, .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a contiguous view of exactly `count` elements of type `T` directly in the data buffer, starting
        /// from the read position, and advances the read position by the bytes viewed. Does not advance the read
        /// position on error.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        pub inline fn view_advance_read_n_types(self: *Self, comptime T: type, count: usize) anyerror!ElemViewContig(T) {
            assert_read(@src());
            assert_no_second_slice(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.VIEW_ADVANCE_READ_N_TYPES, .VIEW, .types(T), .EXACTLY, count, .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of the encoded bytes for up to `count` varint-encoded elements
        /// of type `T` directly in the data buffer, starting from the read position, and advances the read
        /// position by the bytes viewed. Only complete elements are included. The view is of the raw
        /// varint-encoded bytes.
        pub inline fn view_advance_read_up_to_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!ByteView {
            assert_read(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.VIEW_ADVANCE_READ_UP_TO_N_TYPES_VARINT, .VIEW, .types(T), .UP_TO, count, .AT_READ_POS, {}, .VARINT_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of the encoded bytes for exactly `count` varint-encoded elements
        /// of type `T` directly in the data buffer, starting from the read position, and advances the read
        /// position by the bytes viewed. Does not advance the read position on error. The view is of the raw
        /// varint-encoded bytes.
        pub inline fn view_advance_read_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!ByteView {
            assert_read(@src());
            assert_no_read_remove(@src());
            const res = try self.read_op_impl(.VIEW_ADVANCE_READ_N_TYPES_VARINT, .VIEW, .types(T), .EXACTLY, count, .AT_READ_POS, {}, .VARINT_ENCODING, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }

        /// Seeks the write position to the specified absolute position relative to the very start of the original data.
        /// Returns the true byte offset from the current write position for cases where the
        /// origin wasn't the write position and/or the seek was clamped
        pub inline fn seek_write_absolute(self: *Self, absolute_position: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
            assert_write(@src());
            const BASE_LOC: OpLocation = .AT_ABSOLUTE_INDEX;
            const LOC: OpLocation = comptime if (CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) BASE_LOC.clamped() else BASE_LOC;
            const res = try self.write_op_impl(.SEEK_WRITE_ABSOLUTE, .IGNORE, .bytes(), .EXACTLY, 0, LOC, @as(usize, @intCast(absolute_position)), .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.offset_from_original_pos_to_start_pos;
        }

        /// Seeks the write position to the specified offset from the designated origin. Direction can be
        /// positive or negative. Returns the true byte offset from the current write position for cases where the
        /// origin wasn't the write position and/or the seek was clamped
        pub inline fn seek_write(self: *Self, comptime ORIGIN: SeekOrigin, offset: SIDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
            assert_write(@src());
            if (offset < 0) {
                const abs_off = @as(IDX, @intCast(@abs(offset)));
                return self.seek_write_backward_internal(.SEEK_WRITE, ORIGIN, abs_off, CLAMP);
            } else {
                const off = @as(IDX, @intCast(offset));
                return self.seek_write_forward_internal(.SEEK_WRITE, ORIGIN, off, CLAMP);
            }
        }

        /// Seeks the write position to the specified offset forward from the designated origin.
        /// Returns the true byte offset from the current write position for cases where the
        /// origin wasn't the write position and/or the seek was clamped
        pub fn seek_write_forward(self: *Self, comptime ORIGIN: SeekOrigin, offset: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
            assert_write(@src());
            return self.seek_write_forward_internal(.SEEK_WRITE_FORWARD, ORIGIN, offset, CLAMP);
        }

        fn seek_write_forward_internal(self: *Self, comptime OP: Op, comptime ORIGIN: SeekOrigin, offset: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
            const BASE_LOC: OpLocation = comptime switch (ORIGIN) {
                .ABSOLUTE_POS, .FROM_START_OF_DATA => .AT_OFFSET_FROM_DATA_START,
                .FROM_READ_POS => .AT_POS_OFFSET_FROM_READ_POS,
                .FROM_WRITE_POS => .AT_POS_OFFSET_FROM_WRITE_POS,
                .FROM_END_OF_DATA => .AT_POS_OFFSET_FROM_DATA_END,
            };
            const LOC: OpLocation = comptime if (CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) BASE_LOC.clamped() else BASE_LOC;
            const res = try self.write_op_impl(OP, .IGNORE, .bytes(), .EXACTLY, 0, LOC, @as(usize, @intCast(offset)), .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.offset_from_original_pos_to_start_pos;
        }

        /// Seeks the write position to the specified offset backward from the designated origin.
        /// Returns the true byte offset from the current write position for cases where the
        /// origin wasn't the write position and/or the seek was clamped
        pub inline fn seek_write_backward(self: *Self, comptime ORIGIN: SeekOrigin, offset: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
            assert_write(@src());
            return self.seek_write_backward_internal(.SEEK_WRITE_BACKWARD, ORIGIN, offset, CLAMP);
        }

        fn seek_write_backward_internal(self: *Self, comptime OP: Op, comptime ORIGIN: SeekOrigin, offset: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
            const BASE_LOC: OpLocation = comptime switch (ORIGIN) {
                .ABSOLUTE_POS, .FROM_START_OF_DATA, .FROM_WRITE_POS => .AT_NEG_OFFSET_FROM_WRITE_POS,
                .FROM_READ_POS => .AT_NEG_OFFSET_FROM_READ_POS,
                .FROM_END_OF_DATA => .AT_NEG_OFFSET_FROM_DATA_END,
            };
            const LOC: OpLocation = comptime if (CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) BASE_LOC.clamped() else BASE_LOC;
            const loc_offset: usize = if (comptime (ORIGIN == .ABSOLUTE_POS or ORIGIN == .FROM_START_OF_DATA)) blk: {
                const local_write_pos: usize = @intCast(self.local_write_pos);
                break :blk local_write_pos +| @as(usize, @intCast(offset));
            } else @as(usize, @intCast(offset));
            const res = try self.write_op_impl(OP, .IGNORE, .bytes(), .EXACTLY, 0, LOC, loc_offset, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.offset_from_original_pos_to_start_pos;
        }

        /// Writes exactly `count` bytes from the source into the data, and advances the
        /// write position. Never performs partial writes. Endianness is ignored.
        pub inline fn write_n(self: *Self, count: IDX, src: [*]const u8) anyerror!void {
            assert_write(@src());
            _ = try self.write_op_impl(.WRITE_N, .COPY, .bytes(), .EXACTLY, @intCast(count), .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, u8).from_src(src));
        }
        /// Writes up to `count` bytes from the source into the data, and advances the
        /// write position. Partial writes are possible, and returns the number of bytes written. Endianness is ignored.
        pub inline fn write_up_to_n(self: *Self, count: IDX, src: [*]const u8) anyerror!IDX {
            assert_write(@src());
            const res = try self.write_op_impl(.WRITE_UP_TO_N, .COPY, .bytes(), .UP_TO, @intCast(count), .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, u8).from_src(src));
            return res.bytes;
        }
        /// Writes exactly `@sizeOf(T)` bytes from the source into the data, and advances the
        /// write position. Never performs partial writes. Reverses the byte order for native endian if needed
        pub inline fn write_type(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, src: *const T) anyerror!void {
            assert_write(@src());
            const ENC = comptime write_op_encoding_from_endian(DATA_ENDIAN);
            _ = try self.write_op_impl(.WRITE_TYPE, .COPY, .types(T), .EXACTLY, 1, .AT_WRITE_POS, {}, ENC, .ADVANCE_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src_single(src));
        }
        /// Writes up to `count * @sizeOf(T)` bytes from the source into the data, and advances the
        /// write position. Never performs partial writes of individual elements, but may stop before `count` elements
        /// are written if there is not enough free space. Reverses the byte order for native endian if needed.
        /// Returns the number of elements written. Errors cache the number of elements written in `err_info`.
        pub inline fn write_up_to_n_types(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, count: usize, src: [*]const T) anyerror!IDX {
            assert_write(@src());
            const ENC = comptime write_op_encoding_from_endian(DATA_ENDIAN);
            const res = try self.write_op_impl(.WRITE_UP_TO_N_TYPES, .COPY, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, ENC, .ADVANCE_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src(src));
            return res.elems;
        }
        /// Writes exactly `count * @sizeOf(T)` bytes from the source into the data, and advances the
        /// write position. Never performs partial writes of individual elements. Reverses the byte order for
        /// native endian if needed. Returns the number of elements written. Does not advance the write position on error.
        pub inline fn write_n_types(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, count: usize, src: [*]const T) anyerror!IDX {
            assert_write(@src());
            const ENC = comptime write_op_encoding_from_endian(DATA_ENDIAN);
            const res = try self.write_op_impl(.WRITE_N_TYPES, .COPY, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, ENC, .ADVANCE_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src(src));
            return res.elems;
        }
        /// Writes the source as varint-encoded bytes into the data, and advances the write position
        /// by the number of bytes written. Never advances the write position if an error occurs.
        /// Returns the number of bytes written.
        pub inline fn write_type_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, src: *const T) anyerror!IDX {
            assert_write(@src());
            const ENC: OpEncoding = switch (comptime MODE) {
                .VARINT => .VARINT_ENCODING,
                .VARINT_ZIGZAG => .VARINT_ZIGZAG_ENCODING,
            };
            const res = try self.write_op_impl(.WRITE_TYPE_VARINT, .COPY, .types(T), .EXACTLY, 1, .AT_WRITE_POS, {}, ENC, .ADVANCE_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src_single(src));
            return res.bytes;
        }
        /// Writes up to `count` varint-encoded elements of type `T` from the source into the data, and advances
        /// the write position by the number of bytes written. Stops before whole elements if there is not enough
        /// free space. Returns the number of elements and bytes written. May stop before `count` elements are written
        /// if there is not enough free space. Errors cache the number of elements/bytes written in `err_info`.
        pub inline fn write_up_to_n_types_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, count: usize, src: [*]const T) anyerror!BytesElements {
            assert_write(@src());
            const ENC: OpEncoding = switch (comptime MODE) {
                .VARINT => .VARINT_ENCODING,
                .VARINT_ZIGZAG => .VARINT_ZIGZAG_ENCODING,
            };
            const res = try self.write_op_impl(.WRITE_UP_TO_N_TYPES_VARINT, .COPY, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, ENC, .ADVANCE_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src(src));
            return BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos };
        }
        /// Writes exactly `count` varint-encoded elements of type `T` from the source into the data, and
        /// advances the write position by the number of bytes written. Never performs partial writes of individual
        /// elements and does not advance the write position on error. Returns the number of elements and bytes written.
        pub inline fn write_n_types_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, count: usize, src: [*]const T) anyerror!BytesElements {
            assert_write(@src());
            const ENC: OpEncoding = switch (comptime MODE) {
                .VARINT => .VARINT_ENCODING,
                .VARINT_ZIGZAG => .VARINT_ZIGZAG_ENCODING,
            };
            const res = try self.write_op_impl(.WRITE_N_TYPES_VARINT, .COPY, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, ENC, .ADVANCE_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src(src));
            return BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos };
        }

        /// Writes exactly `count` bytes from the source into the data, without advancing
        /// the write position. Never performs partial writes. Endianness is ignored.
        pub inline fn set_n(self: *Self, count: IDX, src: [*]const u8) anyerror!void {
            assert_write(@src());
            _ = try self.write_op_impl(.SET_N, .COPY, .bytes(), .EXACTLY, @intCast(count), .AT_WRITE_POS, {}, .NO_ENCODING, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, u8).from_src(src));
        }
        /// Writes exactly `@sizeOf(T)` bytes from the source into the data, without advancing
        /// the write position. Never performs partial writes. Reverses the byte order for native endian if needed
        pub inline fn set_type(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, src: *const T) anyerror!void {
            assert_write(@src());
            const ENC = comptime write_op_encoding_from_endian(DATA_ENDIAN);
            _ = try self.write_op_impl(.SET_TYPE, .COPY, .types(T), .EXACTLY, 1, .AT_WRITE_POS, {}, ENC, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src_single(src));
        }
        /// Writes the source as varint-encoded bytes into the data, without advancing the write position.
        /// Returns the number of bytes written.
        pub inline fn set_type_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, src: *const T) anyerror!IDX {
            assert_write(@src());
            const ENC: OpEncoding = switch (comptime MODE) {
                .VARINT => .VARINT_ENCODING,
                .VARINT_ZIGZAG => .VARINT_ZIGZAG_ENCODING,
            };
            const res = try self.write_op_impl(.SET_TYPE_VARINT, .COPY, .types(T), .EXACTLY, 1, .AT_WRITE_POS, {}, ENC, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src_single(src));
            return res.bytes;
        }
        /// Writes up to `count` bytes from the source into the data, without advancing
        /// the write position. Partial writes are possible, and returns the number of bytes written. Endianness is ignored.
        pub inline fn set_up_to_n(self: *Self, count: IDX, src: [*]const u8) anyerror!IDX {
            assert_write(@src());
            const res = try self.write_op_impl(.SET_UP_TO_N, .COPY, .bytes(), .UP_TO, @intCast(count), .AT_WRITE_POS, {}, .NO_ENCODING, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, u8).from_src(src));
            return res.bytes;
        }
        /// Writes exactly `count * @sizeOf(T)` bytes from the source into the data, without advancing
        /// the write position. Never performs partial writes of individual elements. Reverses the byte order
        /// for native endian if needed. Returns the number of elements written.
        pub inline fn set_n_types(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, count: usize, src: [*]const T) anyerror!IDX {
            assert_write(@src());
            const ENC = comptime write_op_encoding_from_endian(DATA_ENDIAN);
            const res = try self.write_op_impl(.SET_N_TYPES, .COPY, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, ENC, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src(src));
            return res.elems;
        }
        /// Writes exactly `count` varint-encoded elements of type `T` from the source into the data,
        /// without advancing the write position. Never performs partial writes of individual elements.
        /// Returns the number of elements and bytes written.
        pub inline fn set_n_types_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, count: usize, src: [*]const T) anyerror!BytesElements {
            assert_write(@src());
            const ENC: OpEncoding = switch (comptime MODE) {
                .VARINT => .VARINT_ENCODING,
                .VARINT_ZIGZAG => .VARINT_ZIGZAG_ENCODING,
            };
            const res = try self.write_op_impl(.SET_N_TYPES_VARINT, .COPY, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, ENC, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src(src));
            return BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos };
        }
        /// Writes up to `count * @sizeOf(T)` bytes from the source into the data, without advancing
        /// the write position. Never performs partial writes of individual elements, and stops before `count`
        /// elements are written if there is not enough free space. Reverses the byte order for native endian if needed.
        /// Returns the number of elements written.
        pub inline fn set_up_to_n_types(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, count: usize, src: [*]const T) anyerror!IDX {
            assert_write(@src());
            const ENC = comptime write_op_encoding_from_endian(DATA_ENDIAN);
            const res = try self.write_op_impl(.SET_UP_TO_N_TYPES, .COPY, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, ENC, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src(src));
            return res.elems;
        }
        /// Writes up to `count` varint-encoded elements of type `T` from the source into the data,
        /// without advancing the write position. Stops before whole elements if there is not enough free space.
        /// Returns the number of elements and bytes written.
        pub inline fn set_up_to_n_types_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, count: usize, src: [*]const T) anyerror!BytesElements {
            assert_write(@src());
            const ENC: OpEncoding = switch (comptime MODE) {
                .VARINT => .VARINT_ENCODING,
                .VARINT_ZIGZAG => .VARINT_ZIGZAG_ENCODING,
            };
            const res = try self.write_op_impl(.SET_UP_TO_N_TYPES_VARINT, .COPY, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, ENC, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src(src));
            return BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos };
        }

        /// Advances the write position by exactly `count` bytes without writing data. Never performs partial skips.
        pub inline fn skip_write_n(self: *Self, count: IDX) anyerror!void {
            assert_write(@src());
            _ = try self.write_op_impl(.SKIP_WRITE_N, .IGNORE, .bytes(), .EXACTLY, @intCast(count), .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
        }
        /// Advances the write position by up to `count` bytes without writing data. Returns the number of bytes skipped.
        pub inline fn skip_write_up_to_n(self: *Self, count: IDX) anyerror!IDX {
            assert_write(@src());
            const res = try self.write_op_impl(.SKIP_WRITE_UP_TO_N, .IGNORE, .bytes(), .UP_TO, @intCast(count), .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.bytes;
        }
        /// Advances the write position by exactly `@sizeOf(T)` bytes without writing data.
        pub inline fn skip_write_type(self: *Self, comptime T: type) anyerror!void {
            assert_write(@src());
            _ = try self.write_op_impl(.SKIP_WRITE_TYPE, .IGNORE, .types(T), .EXACTLY, 1, .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
        }
        /// Advances the write position over the bytes needed for a varint-encoded value of type `T`.
        /// Returns the number of bytes skipped.
        pub inline fn skip_write_type_varint(self: *Self, comptime T: type) anyerror!IDX {
            assert_write(@src());
            const res = try self.write_op_impl(.SKIP_WRITE_TYPE_VARINT, .IGNORE, .types(T), .EXACTLY, 1, .AT_WRITE_POS, {}, .VARINT_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.bytes;
        }
        /// Advances the write position by up to `count * @sizeOf(T)` bytes. Stops on whole elements.
        /// Returns the number of elements skipped.
        pub inline fn skip_write_up_to_n_types(self: *Self, comptime T: type, count: usize) anyerror!IDX {
            assert_write(@src());
            const res = try self.write_op_impl(.SKIP_WRITE_UP_TO_N_TYPES, .IGNORE, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.elems;
        }
        /// Advances the write position over up to `count` varint-encoded elements of type `T`.
        /// Returns the number of elements and bytes skipped.
        pub inline fn skip_write_up_to_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!BytesElements {
            assert_write(@src());
            const res = try self.write_op_impl(.SKIP_WRITE_UP_TO_N_TYPES_VARINT, .IGNORE, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, .VARINT_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos };
        }
        /// Advances the write position by exactly `count * @sizeOf(T)` bytes. Returns the number of elements skipped.
        pub inline fn skip_write_n_types(self: *Self, comptime T: type, count: usize) anyerror!IDX {
            assert_write(@src());
            const res = try self.write_op_impl(.SKIP_WRITE_N_TYPES, .IGNORE, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.elems;
        }
        /// Advances the write position over exactly `count` varint-encoded elements of type `T`.
        /// Returns the number of elements and bytes skipped.
        pub inline fn skip_write_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!BytesElements {
            assert_write(@src());
            const res = try self.write_op_impl(.SKIP_WRITE_N_TYPES_VARINT, .IGNORE, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, .VARINT_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos };
        }

        /// Starts a sub-writer that can write exactly `count` bytes in a sub-slice of the data, and advances the
        /// write position. Never makes partial sub-writers.
        pub inline fn sub_write_n(self: *Self, count: IDX) anyerror!SubWriter {
            assert_write(@src());
            const res = try self.write_op_impl(.SUB_WRITE_N, .MAKE_SUB_WRITER_FOR, .bytes(), .EXACTLY, @intCast(count), .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.sub_reader;
        }
        /// Starts a sub-writer that can write up to `count` bytes in a sub-slice of the data, and advances the
        /// write position. Returns the number of bytes the sub-writer can access.
        pub inline fn sub_write_up_to_n(self: *Self, count: IDX) anyerror!struct { SubWriter, IDX } {
            assert_write(@src());
            const res = try self.write_op_impl(.SUB_WRITE_UP_TO_N, .MAKE_SUB_WRITER_FOR, .bytes(), .UP_TO, @intCast(count), .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return .{ res.sub_reader, res.bytes };
        }
        /// Starts a sub-writer that can write exactly `@sizeOf(T)` bytes in a sub-slice of the data, and advances the
        /// write position. Never makes partial sub-writers.
        pub inline fn sub_write_type(self: *Self, comptime T: type) anyerror!SubWriter {
            assert_write(@src());
            const res = try self.write_op_impl(.SUB_WRITE_TYPE, .MAKE_SUB_WRITER_FOR, .types(T), .EXACTLY, 1, .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.sub_reader;
        }
        /// Starts a sub-writer over the bytes needed for a varint-encoded value of type `T`, and advances the
        /// write position. Returns the sub-writer and number of bytes it can access.
        pub inline fn sub_write_type_varint(self: *Self, comptime T: type) anyerror!struct { SubWriter, IDX } {
            assert_write(@src());
            const res = try self.write_op_impl(.SUB_WRITE_TYPE_VARINT, .MAKE_SUB_WRITER_FOR, .types(T), .EXACTLY, 1, .AT_WRITE_POS, {}, .VARINT_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return .{ res.sub_reader, res.bytes };
        }
        /// Starts a sub-writer that can write up to `count` elements of type `T` in a sub-slice of the data, and
        /// advances the write position. Returns the number of elements the sub-writer can access.
        pub inline fn sub_write_up_to_n_types(self: *Self, comptime T: type, count: usize) anyerror!struct { SubWriter, IDX } {
            assert_write(@src());
            const res = try self.write_op_impl(.SUB_WRITE_UP_TO_N_TYPES, .MAKE_SUB_WRITER_FOR, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return .{ res.sub_reader, res.elems };
        }
        /// Starts a sub-writer that can write up to `count` varint-encoded elements of type `T`, and advances the
        /// write position. Returns the number of elements and bytes the sub-writer can access.
        pub inline fn sub_write_up_to_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!struct { SubWriter, BytesElements } {
            assert_write(@src());
            const res = try self.write_op_impl(.SUB_WRITE_UP_TO_N_TYPES_VARINT, .MAKE_SUB_WRITER_FOR, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, .VARINT_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return .{ res.sub_reader, BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos } };
        }
        /// Starts a sub-writer that can write exactly `count` elements of type `T`, and advances the write position.
        /// Returns the number of elements the sub-writer can access.
        pub inline fn sub_write_n_types(self: *Self, comptime T: type, count: usize) anyerror!struct { SubWriter, IDX } {
            assert_write(@src());
            const res = try self.write_op_impl(.SUB_WRITE_N_TYPES, .MAKE_SUB_WRITER_FOR, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return .{ res.sub_reader, res.elems };
        }
        /// Starts a sub-writer that can write exactly `count` varint-encoded elements of type `T`, and advances the
        /// write position. Returns the number of elements and bytes the sub-writer can access.
        pub inline fn sub_write_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!struct { SubWriter, BytesElements } {
            assert_write(@src());
            const res = try self.write_op_impl(.SUB_WRITE_N_TYPES_VARINT, .MAKE_SUB_WRITER_FOR, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, .VARINT_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return .{ res.sub_reader, BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos } };
        }

        /// Starts a sub-reader-writer over exactly `count` bytes starting at the write position and advances the write position.
        pub inline fn sub_read_write_n_from_write_pos(self: *Self, count: IDX) anyerror!SubReaderWriter {
            assert_read(@src());
            assert_write(@src());
            const res = try self.write_op_impl(.SUB_READ_WRITE_N_FROM_WRITE_POS, .MAKE_SUB_READER_WRITER_FOR, .bytes(), .EXACTLY, @intCast(count), .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.sub_reader_writer;
        }
        /// Starts a sub-reader-writer over up to `count` bytes starting at the write position and advances the write position.
        pub inline fn sub_read_write_up_to_n_from_write_pos(self: *Self, count: IDX) anyerror!struct { SubReaderWriter, IDX } {
            assert_read(@src());
            assert_write(@src());
            const res = try self.write_op_impl(.SUB_READ_WRITE_UP_TO_N_FROM_WRITE_POS, .MAKE_SUB_READER_WRITER_FOR, .bytes(), .UP_TO, @intCast(count), .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return .{ res.sub_reader_writer, res.bytes };
        }
        /// Starts a sub-reader-writer over up to `count` elements of type `T` starting at the write position and advances the write position.
        pub inline fn sub_read_write_up_to_n_types_from_write_pos(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReaderWriter, IDX } {
            assert_read(@src());
            assert_write(@src());
            const res = try self.write_op_impl(.SUB_READ_WRITE_UP_TO_N_TYPES_FROM_WRITE_POS, .MAKE_SUB_READER_WRITER_FOR, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return .{ res.sub_reader_writer, res.elems };
        }
        /// Starts a sub-reader-writer over up to `count` varint-encoded elements of type `T` starting at the write position and advances the write position.
        pub inline fn sub_read_write_up_to_n_types_varint_from_write_pos(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReaderWriter, BytesElements } {
            assert_read(@src());
            assert_write(@src());
            const res = try self.write_op_impl(.SUB_READ_WRITE_UP_TO_N_TYPES_VARINT_FROM_WRITE_POS, .MAKE_SUB_READER_WRITER_FOR, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, .VARINT_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return .{ res.sub_reader_writer, BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos } };
        }
        /// Starts a sub-reader-writer over exactly `count` elements of type `T` starting at the write position and advances the write position.
        pub inline fn sub_read_write_n_types_from_write_pos(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReaderWriter, IDX } {
            assert_read(@src());
            assert_write(@src());
            const res = try self.write_op_impl(.SUB_READ_WRITE_N_TYPES_FROM_WRITE_POS, .MAKE_SUB_READER_WRITER_FOR, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return .{ res.sub_reader_writer, res.elems };
        }
        /// Starts a sub-reader-writer over exactly `count` varint-encoded elements of type `T` starting at the write position and advances the write position.
        pub inline fn sub_read_write_n_types_varint_from_write_pos(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReaderWriter, BytesElements } {
            assert_read(@src());
            assert_write(@src());
            const res = try self.write_op_impl(.SUB_READ_WRITE_N_TYPES_VARINT_FROM_WRITE_POS, .MAKE_SUB_READER_WRITER_FOR, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, .VARINT_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return .{ res.sub_reader_writer, BytesElements{ .bytes = res.bytes, .elems = res.elems, .offset_from_original_pos_to_start_pos = res.offset_from_original_pos_to_start_pos } };
        }
        /// Starts a sub-reader-writer over exactly `@sizeOf(T)` bytes starting at the write position and advances the write position.
        pub inline fn sub_read_write_type_from_write_pos(self: *Self, comptime T: type) anyerror!SubReaderWriter {
            assert_read(@src());
            assert_write(@src());
            const res = try self.write_op_impl(.SUB_READ_WRITE_TYPE_FROM_WRITE_POS, .MAKE_SUB_READER_WRITER_FOR, .types(T), .EXACTLY, 1, .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.sub_reader_writer;
        }
        /// Starts a sub-reader-writer over the bytes needed for a varint-encoded value of type `T` starting at the write position and advances the write position.
        pub inline fn sub_read_write_type_varint_from_write_pos(self: *Self, comptime T: type) anyerror!struct { SubReaderWriter, IDX } {
            assert_read(@src());
            assert_write(@src());
            const res = try self.write_op_impl(.SUB_READ_WRITE_TYPE_VARINT_FROM_WRITE_POS, .MAKE_SUB_READER_WRITER_FOR, .types(T), .EXACTLY, 1, .AT_WRITE_POS, {}, .VARINT_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return .{ res.sub_reader_writer, res.bytes };
        }

        /// Returns a slice (or 2 logical slices) of exactly `count` bytes directly in the data buffer, starting from the write position,
        /// without advancing the write position.
        pub inline fn view_write_n(self: *Self, count: IDX) anyerror!ByteView {
            assert_write(@src());
            const res = try self.write_op_impl(.VIEW_WRITE_N, .VIEW, .bytes(), .EXACTLY, @intCast(count), .AT_WRITE_POS, {}, .NO_ENCODING, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of up to `count` bytes directly in the data buffer, starting from the write position,
        /// without advancing the write position.
        pub inline fn view_write_up_to_n(self: *Self, count: IDX) anyerror!ByteView {
            assert_write(@src());
            const res = try self.write_op_impl(.VIEW_WRITE_UP_TO_N, .VIEW, .bytes(), .UP_TO, @intCast(count), .AT_WRITE_POS, {}, .NO_ENCODING, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a contiguous view of up to `count` elements of type `T` directly in the data buffer, starting
        /// from the write position, without advancing the write position.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        pub inline fn view_write_up_to_n_types(self: *Self, comptime T: type, count: usize) anyerror!ElemViewContig(T) {
            assert_write(@src());
            assert_no_second_slice(@src());
            const res = try self.write_op_impl(.VIEW_WRITE_UP_TO_N_TYPES, .VIEW, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, .NO_ENCODING, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a contiguous view of exactly `count` elements of type `T` directly in the data buffer, starting
        /// from the write position, without advancing the write position.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        pub inline fn view_write_n_types(self: *Self, comptime T: type, count: usize) anyerror!ElemViewContig(T) {
            assert_write(@src());
            assert_no_second_slice(@src());
            const res = try self.write_op_impl(.VIEW_WRITE_N_TYPES, .VIEW, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, .NO_ENCODING, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of the bytes for up to `count` varint-encoded elements of type `T`
        /// directly in the data buffer, starting from the write position, without advancing the write position.
        pub inline fn view_write_up_to_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!ByteView {
            assert_write(@src());
            const res = try self.write_op_impl(.VIEW_WRITE_UP_TO_N_TYPES_VARINT, .VIEW, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, .VARINT_ENCODING, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of the bytes for exactly `count` varint-encoded elements of type `T`
        /// directly in the data buffer, starting from the write position, without advancing the write position.
        pub inline fn view_write_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!ByteView {
            assert_write(@src());
            const res = try self.write_op_impl(.VIEW_WRITE_N_TYPES_VARINT, .VIEW, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, .VARINT_ENCODING, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of exactly `count` bytes directly in the data buffer, starting from the write position,
        /// and advances the write position.
        pub inline fn view_advance_write_n(self: *Self, count: IDX) anyerror!ByteView {
            assert_write(@src());
            const res = try self.write_op_impl(.VIEW_ADVANCE_WRITE_N, .VIEW, .bytes(), .EXACTLY, @intCast(count), .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of up to `count` bytes directly in the data buffer, starting from the write position,
        /// and advances the write position.
        pub inline fn view_advance_write_up_to_n(self: *Self, count: IDX) anyerror!ByteView {
            assert_write(@src());
            const res = try self.write_op_impl(.VIEW_ADVANCE_WRITE_UP_TO_N, .VIEW, .bytes(), .UP_TO, @intCast(count), .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a contiguous view of up to `count` elements of type `T` directly in the data buffer, starting
        /// from the write position, and advances the write position by the bytes viewed.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        pub inline fn view_advance_write_up_to_n_types(self: *Self, comptime T: type, count: usize) anyerror!ElemViewContig(T) {
            assert_write(@src());
            assert_no_second_slice(@src());
            const res = try self.write_op_impl(.VIEW_ADVANCE_WRITE_UP_TO_N_TYPES, .VIEW, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a contiguous view of exactly `count` elements of type `T` directly in the data buffer, starting
        /// from the write position, and advances the write position by the bytes viewed.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        pub inline fn view_advance_write_n_types(self: *Self, comptime T: type, count: usize) anyerror!ElemViewContig(T) {
            assert_write(@src());
            assert_no_second_slice(@src());
            const res = try self.write_op_impl(.VIEW_ADVANCE_WRITE_N_TYPES, .VIEW, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of the bytes for up to `count` varint-encoded elements of type `T`
        /// directly in the data buffer, starting from the write position, and advances the write position by the bytes viewed.
        pub inline fn view_advance_write_up_to_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!ByteView {
            assert_write(@src());
            const res = try self.write_op_impl(.VIEW_ADVANCE_WRITE_UP_TO_N_TYPES_VARINT, .VIEW, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, .VARINT_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of the bytes for exactly `count` varint-encoded elements of type `T`
        /// directly in the data buffer, starting from the write position, and advances the write position by the bytes viewed.
        pub inline fn view_advance_write_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!ByteView {
            assert_write(@src());
            const res = try self.write_op_impl(.VIEW_ADVANCE_WRITE_N_TYPES_VARINT, .VIEW, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, .VARINT_ENCODING, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
    };
}
