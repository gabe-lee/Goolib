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

comptime {
    if (build.is_test) {
        _ = @import("./ListSlice_ByteReaderWriter_Tests.zig");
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

pub const ErrKind = enum {
    NONE,
    OUT_OF_SPACE_TO_WRITE,
    OUT_OF_DATA_TO_READ,
    STREAM_READ_ERROR,
    READ_BEYOND_WRITE_POS,
    SEEK_BEFORE_DATA_START,
    SEEK_BEYOND_DATA_END,
    SEEK_READ_AFTER_WRITE,
    SEEK_WRITE_BEFORE_READ,
    VARINT_TOO_LARGE,
    REVERSE_ENDIAN_UNSUPPORTED_TYPE,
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
};

pub const Error = error{
    BYTE_REAER_WRITER_UNKNOWN_ERROR,
    BYTE_READER_OUT_OF_DATA,
    BYTE_READER_READ_BEYOND_WRITE_POS,
    BYTE_READER_SEEK_READ_BEFORE_DATA_START,
    BYTE_READER_SEEK_READ_BEYOND_DATA_END,
    BYTE_READER_SEEK_READ_BEYOND_WRITE_POS,
    BYTE_READER_SEEK_WRITE_BEFORE_DATA_START,
    BYTE_READER_SEEK_WRITE_BEYOND_DATA_END,
    BYTE_READER_SEEK_WRITE_BEFORE_READ_POS,
    BYTE_READER_VARINT_TOO_LARGE_FOR_TARGET_TYPE,
    BYTE_READER_REVERSE_ENDIAN_UNSUPPORTED_TYPE,
    BYTE_READER_LIMIT_BEFORE_START,
    BYTE_READER_STREAM_ERROR,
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

    pub const read = ReadOpUsage.COPY;
    pub const ignore = ReadOpUsage.IGNORE;
    pub const view = ReadOpUsage.VIEW;
    pub const make_sub_reader_for = ReadOpUsage.MAKE_SUB_READER_FOR;
    pub const make_sub_reader_writer_for = ReadOpUsage.MAKE_SUB_READER_WRITER_FOR;
};

pub const ReadOpLocation = enum {
    AT_ABSOLUTE_INDEX,
    AT_READ_POS,
    AT_OFFSET_FROM_READ_POS,
    AT_POS_OFFSET_FROM_READ_POS,
    AT_NEG_OFFSET_FROM_READ_POS,
    AT_DATA_START,
    AT_OFFSET_FROM_DATA_START,
    AT_WRITE_POS,
    AT_OFFSET_FROM_WRITE_POS,
    AT_POS_OFFSET_FROM_WRITE_POS,
    AT_NEG_OFFSET_FROM_WRITE_POS,
    AT_DATA_END,
    AT_OFFSET_FROM_DATA_END,
    AT_POS_OFFSET_FROM_DATA_END,
    AT_NEG_OFFSET_FROM_DATA_END,

    pub const at_absolute_position = ReadOpLocation.AT_ABSOLUTE_INDEX;
    pub const at_read_pos = ReadOpLocation.AT_READ_POS;
    pub const at_offset_from_read_pos = ReadOpLocation.AT_OFFSET_FROM_READ_POS;
    pub const at_positive_offset_from_read_pos = ReadOpLocation.AT_POS_OFFSET_FROM_READ_POS;
    pub const at_negative_offset_from_read_pos = ReadOpLocation.AT_NEG_OFFSET_FROM_READ_POS;
    pub const at_data_start = ReadOpLocation.AT_DATA_START;
    pub const at_offset_from_data_start = ReadOpLocation.AT_OFFSET_FROM_DATA_START;
    pub const at_write_pos = ReadOpLocation.AT_WRITE_POS;
    pub const at_offset_from_write_pos = ReadOpLocation.AT_OFFSET_FROM_WRITE_POS;
    pub const at_positive_offset_from_write_pos = ReadOpLocation.AT_POS_OFFSET_FROM_WRITE_POS;
    pub const at_negative_offset_from_write_pos = ReadOpLocation.AT_NEG_OFFSET_FROM_WRITE_POS;
    pub const at_data_end = ReadOpLocation.AT_DATA_END;
    pub const at_offset_from_data_end = ReadOpLocation.AT_OFFSET_FROM_DATA_END;
    pub const at_positive_offset_from_data_end = ReadOpLocation.AT_POS_OFFSET_FROM_DATA_END;
    pub const at_negative_offset_from_data_end = ReadOpLocation.AT_NEG_OFFSET_FROM_DATA_END;
};

pub fn ReadOpOffset(comptime LOC: ReadOpLocation) type {
    switch (comptime LOC) {
        .AT_DATA_END, .AT_DATA_START, .AT_READ_POS, .AT_WRITE_POS => void,
        .AT_ABSOLUTE_INDEX, .AT_NEG_OFFSET_FROM_DATA_END, .AT_NEG_OFFSET_FROM_READ_POS, .AT_NEG_OFFSET_FROM_WRITE_POS, .AT_OFFSET_FROM_DATA_START, .AT_POS_OFFSET_FROM_DATA_END, .AT_POS_OFFSET_FROM_READ_POS, .AT_POS_OFFSET_FROM_WRITE_POS => usize,
        .AT_OFFSET_FROM_DATA_END, .AT_OFFSET_FROM_READ_POS, .AT_OFFSET_FROM_WRITE_POS => isize,
    }
}

pub const ReadOpQuantity = enum {
    EXACTLY,
    UP_TO,
    UNTIL_DELIMITER_INCLUDED,
    UNTIL_DELIMITER_EXCLUDED,
    UNTIL_DELIMITER_PATTERN_INCLUDED,
    UNTIL_DELIMITER_PATTERN_EXCLUDED,
    UNTIL_END_OF_DATA,
    UNTIL_END_OF_DATA,
    UNTIL_WRITE_POSITION,
    UNTIL_ABSOLUTE_POSITION,

    pub const exactly = ReadOpQuantity.EXACTLY;
    pub const up_to = ReadOpQuantity.UP_TO;
    pub const until_delimiter_included = ReadOpQuantity.UNTIL_DELIMITER_INCLUDED;
    pub const until_delimiter_excluded = ReadOpQuantity.UNTIL_DELIMITER_EXCLUDED;
    pub const until_delimiter_pattern_included = ReadOpQuantity.UNTIL_DELIMITER_PATTERN_INCLUDED;
    pub const until_delimiter_pattern_excluded = ReadOpQuantity.UNTIL_DELIMITER_PATTERN_EXCLUDED;
    pub const until_end_of_data_no_stream_in = ReadOpQuantity.UNTIL_END_OF_DATA;
    pub const until_end_of_data_allow_stream_in = ReadOpQuantity.UNTIL_END_OF_DATA;
    pub const until_write_position = ReadOpQuantity.UNTIL_WRITE_POSITION;
    pub const until_absolute_position = ReadOpQuantity.UNTIL_ABSOLUTE_POSITION;
};

pub const ReadOpElem = union(enum) {
    BYTES: void,
    TYPES: type,

    pub inline fn bytes() ReadOpElem {
        return ReadOpElem{ .BYTES = {} };
    }
    pub inline fn types(comptime T: type) ReadOpElem {
        return ReadOpElem{ .TYPES = T };
    }

    inline fn Type(comptime self: ReadOpElem) type {
        return switch (comptime self) {
            .BYTES => u8,
            .TYPES => |T| T,
        };
    }
};

pub const ReadOpEncoding = enum {
    WITH_NO_ENCODING,
    WITH_LITTLE_ENDIAN_BYTE_ORDER,
    WITH_BIG_ENDIAN_BYTE_ORDER,
    WITH_VARINT_ENCODING,
    WITH_VARINT_ZIGZAG_ENCODING,

    pub const with_no_encoding = ReadOpEncoding.WITH_NO_ENCODING;
    pub const with_little_endian_byte_order = ReadOpEncoding.WITH_LITTLE_ENDIAN_BYTE_ORDER;
    pub const with_big_endian_byte_order = ReadOpEncoding.WITH_BIG_ENDIAN_BYTE_ORDER;
    pub const with_native_endian_byte_order = if (Endian.native == .little) ReadOpEncoding.WITH_LITTLE_ENDIAN_BYTE_ORDER else ReadOpEncoding.WITH_BIG_ENDIAN_BYTE_ORDER;
    pub const with_foreign_endian_byte_order = if (Endian.foreign == .little) ReadOpEncoding.WITH_LITTLE_ENDIAN_BYTE_ORDER else ReadOpEncoding.WITH_BIG_ENDIAN_BYTE_ORDER;
    pub const with_varint_encoding = ReadOpEncoding.WITH_VARINT_ENCODING;
    pub const with_varint_zigzag_encoding = ReadOpEncoding.WITH_VARINT_ZIGZAG_ENCODING;
};

pub fn ReadOpDelimOrCount(comptime QUANT: ReadOpQuantity, comptime T: type) type {
    return switch (comptime QUANT) {
        .EXACTLY, .UP_TO, .UNTIL_ABSOLUTE_POSITION => usize,
        .UNTIL_DELIMITER_EXCLUDED, .UNTIL_DELIMITER_INCLUDED => T,
        .UNTIL_DELIMITER_PATTERN_EXCLUDED, .UNTIL_DELIMITER_PATTERN_INCLUDED => []const T,
        .UNTIL_END_OF_DATA, .UNTIL_WRITE_POSITION => void,
    };
}

pub const ReadOpAdvance = enum {
    AND_ADVANCE_READ_POS,
    BUT_KEEP_SAME_READ_POS,

    pub const and_advance_read_pos = ReadOpAdvance.AND_ADVANCE_READ_POS;
    pub const but_keep_same_read_pos = ReadOpAdvance.BUT_KEEP_SAME_READ_POS;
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

    pub fn to_sub_reader(comptime self: ReaderWriterDef) ReaderWriterDef {
        return ReaderWriterDef{
            .MODE = .READER_FIXED,
            .ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR = false,
            .GROWTH_CHUNK_SIZE = 0,
            .ERROR_INFO_SAVED_BYTES = self.ERROR_INFO_SAVED_BYTES,
            .READS_REMOVE_BYTES_FROM_START_OF_LIST = false,
            .INDEX_TYPE_OVERRIDE = self.INDEX_TYPE_OVERRIDE,
        };
    }

    pub fn to_sub_writer(comptime self: ReaderWriterDef) ReaderWriterDef {
        return ReaderWriterDef{
            .MODE = .WRITER_FIXED,
            .ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR = false,
            .GROWTH_CHUNK_SIZE = 0,
            .ERROR_INFO_SAVED_BYTES = self.ERROR_INFO_SAVED_BYTES,
            .READS_REMOVE_BYTES_FROM_START_OF_LIST = false,
            .INDEX_TYPE_OVERRIDE = self.INDEX_TYPE_OVERRIDE,
        };
    }

    pub fn to_sub_reader_writer(comptime self: ReaderWriterDef) ReaderWriterDef {
        return ReaderWriterDef{
            .MODE = .READER_WRITER_FIXED,
            .ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR = self.ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR,
            .GROWTH_CHUNK_SIZE = 0,
            .ERROR_INFO_SAVED_BYTES = self.ERROR_INFO_SAVED_BYTES,
            .READS_REMOVE_BYTES_FROM_START_OF_LIST = false,
            .INDEX_TYPE_OVERRIDE = self.INDEX_TYPE_OVERRIDE,
        };
    }
};

pub fn ByteReaderWriter(comptime LIST_DEF: ListDef, comptime RW_DEF: ReaderWriterDef) type {
    ct_assert_with_reason(LIST_DEF.ELEM == u8, @src(), "ByteReaderWriter is not compatible with any element type that is not `u8`, got `{s}`", .{@typeName(LIST_DEF.ELEM)});
    ct_assert_with_reason(LIST_DEF.OWNERSHIP == .OWNED_ALLOCATED or (RW_DEF.MODE != .READER_WITH_SOURCE_STREAM and RW_DEF.MODE != .READER_WRITER_WITH_GROW_ALLOCATOR and RW_DEF.MODE != .WRITER_WITH_GROW_ALLOCATOR), @src(), "cannot use a mode that grows the backing list when the backing list is not `.OWNED_ALLOCATED`, got mode `{s}` with ownership `{s}`", .{ @tagName(RW_DEF.MODE), @tagName(LIST_DEF.OWNERSHIP) });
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
        const PassedAlloc = if (CAN_GROW) List.Alloc.PassedAlloc else void;
        const PASSED_ALLOC_NIL: PassedAlloc = if (CAN_GROW) List.Alloc.NilPassedAlloc else {};

        /// The backing data itself. This may be the original data or a sub-slice of the original data.
        list: if (List.IS_REFERENCE) List else *List,
        /// Absolute position that the local read/write position are offset from.
        /// Propagated to child reader/writers. Acts as an absolute marker into the
        /// original data, regardless of streaming, read-discard mode, or sub-readers/sub-writers
        /// over slices of the original data.
        absolute_base_pos: IDX = 0,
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
        /// Info about any error that occured during the previous operation. It gets reset at the
        /// beginning of each new operation, but is safe to copy.
        err_info: ?ErrorInfo = null,

        const SubReaderListDef = List.SliceConst.LIST_DEF;
        const SubWriterListDef = List.Slice.LIST_DEF;
        const SubReader = if (READ) ByteReaderWriter(SubReaderListDef, RW_DEF.to_sub_reader()) else void;
        const SubWriter = if (WRITE) ByteReaderWriter(SubWriterListDef, RW_DEF.to_sub_writer()) else void;
        const SubReaderWriter = if (READ and WRITE) ByteReaderWriter(SubWriterListDef, RW_DEF.to_sub_reader_writer()) else void;

        pub const ErrorInfo = struct {
            /// What operation caused the error.
            op: Op = .NONE,
            /// The error as reported by the method
            err: Error = Error.BYTE_REAER_WRITER_UNKNOWN_ERROR,
            /// Extra info depending on the error type
            info: ErrInfoExtra = .no_extra_info(),
            /// Extra info about how many bytes/elements were read/written
            /// before the error occured
            count: ErrInfoBytesElems = .{},
        };

        pub const InitExtraOpts = struct {
            absolute_base_position: IDX = 0,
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
                    .base_abs_pos_of_reader = self.absolute_base_pos,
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
                    .base_abs_pos_of_reader = self.absolute_base_pos,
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
                    .base_abs_pos_of_reader = self.absolute_base_pos,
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
                    .base_abs_pos_of_reader = self.absolute_base_pos,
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
                    .base_abs_pos_of_reader = self.absolute_base_pos,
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
                    .requested_read_limit = abs_limit - self.absolute_base_pos,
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
                    .requested_read_pos_abs = start + self.absolute_base_pos,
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
            READ_LIMIT_BEFORE_START: ErrInfoExtraReadLimBeforeStart,
            VARINT_TOO_LARGE: ErrInfoExtraLargeVarint,
            REVERSE_ENDIAN_UNSUPPORTED_TYPE: void,

            pub inline fn no_extra_info() ErrInfoExtra {
                return ErrInfoExtra{ .NONE = {} };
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

        pub inline fn abs_read_pos(self: Self) IDX {
            assert_read(@src());
            return self.absolute_base_pos + self.local_read_pos;
        }

        pub inline fn abs_write_pos(self: Self) IDX {
            assert_write(@src());
            return self.absolute_base_pos + self.local_write_pos;
        }

        pub fn init(list: *List, passed_alloc: PassedAlloc, source_stream: SourceStream, extra: InitExtraOpts) Self {
            return Self{
                .list = if (comptime List.IS_REFERENCE) list.* else list,
                .passed_alloc = passed_alloc,
                .source_stream = source_stream,
                .absolute_base_pos = extra.absolute_base_position,
            };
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
        };
        pub const BytesElementsByteView = struct {
            bytes: IDX,
            elems: IDX,
            view: ByteView,
        };
        pub fn BytesElementsElemViewContig(comptime T: type) type {
            return struct {
                bytes: IDX,
                elems: IDX,
                view: ElemViewContig(T),
            };
        }
        pub fn BytesElementsElemViewSplit(comptime T: type) type {
            return struct {
                bytes: IDX,
                elems: IDX,
                view: ElemViewSplit(T),
            };
        }
        pub const BytesElementsSubReader = struct {
            bytes: IDX,
            elems: IDX,
            sub_reader: SubReader,
        };

        pub const BytesElementsSubReaderWriter = struct {
            bytes: IDX,
            elems: IDX,
            sub_reader_writer: SubReaderWriter,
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
            if (self.list.get_unused_space() < num_cast(want_bytes, LIDX)) {
                const grow = want_bytes + RW_DEF.GROWTH_CHUNK_SIZE;
                self.list.grow(self.list.get_len() + grow, .GROW_EXACT_NEEDED, self.passed_alloc);
            }
            const unused_slices = self.list.zig_split_slices_in_order_unused();
            const need_read_1 = @min(num_cast(unused_slices[0].len, IDX), want_bytes);
            const need_read_2 = want_bytes - need_read_1;
            const got_read_1 = @as(*std.Io.Reader, self.source_stream).readSliceShort(unused_slices[0][0..need_read_1]) catch |e| return .new_err(e);
            self.list.incr_len_unchecked(@intCast(got_read_1));
            const got_read_2 = if (got_read_1 == need_read_1 and need_read_2 > 0) (@as(*std.Io.Reader, self.source_stream).readSliceShort(unused_slices[1][0..need_read_2]) catch |e| return .new_err_count(e, @intCast(got_read_1))) else 0;
            self.list.incr_len_unchecked(@intCast(got_read_2));
            const got_read = num_cast(got_read_1 + got_read_2, IDX);
            return .new_count(got_read);
        }

        fn fill_from_stream_unbounded(self: *Self) ErrorAndCount {
            var result = ErrorAndCount{};
            var last_result_count: IDX = RW_DEF.GROWTH_CHUNK_SIZE;
            while (result.err == null and last_result_count >= RW_DEF.GROWTH_CHUNK_SIZE) {
                const this_result = self.fill_from_stream_bounded(1);
                result.err = this_result.err;
                result.count += this_result.count;
                last_result_count = this_result.count;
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

        fn read_typed_op_internal(self: *Self, comptime T: type, dest: *T, comptime MODE: ReadTypedMode, comptime OP: Op, comptime USAGE: ReadUsage, comptime ADVANCE: Advance, comptime ORDER: Order) anyerror!(if (USAGE == .SUB_READ_BYTES) struct { SubReader, IDX } else if (USAGE == .SUB_READ_WRITE_BYTES) struct { SubReaderWriter, IDX } else IDX) {
            return self.read_typed_op_at(0, T, dest, MODE, OP, USAGE, ADVANCE, ORDER);
        }

        fn read_typed_op_at(self: *Self, offset: IDX, comptime T: type, dest: *T, comptime MODE: ReadTypedMode, comptime OP: Op, comptime USAGE: ReadUsage, comptime ADVANCE: Advance, comptime ORDER: Order) anyerror!(if (USAGE == .SUB_READ_BYTES) struct { SubReader, IDX } else if (USAGE == .SUB_READ_WRITE_BYTES) struct { SubReaderWriter, IDX } else IDX) {
            const RET = if (USAGE == .SUB_READ_BYTES) struct { SubReader, IDX } else if (USAGE == .SUB_READ_WRITE_BYTES) struct { SubReaderWriter, IDX } else IDX;
            self.err_info = null;
            const read_pos = self.local_read_pos + offset;
            const abs_pos = self.absolute_base_pos + read_pos;
            const total_available = self.available_to_read_without_stream_in();
            const available_now: IDX = if (offset <= total_available) total_available - offset else 0;
            var total_byte_count: IDX = @intCast(@sizeOf(T));
            const AS_UINT: TypedAsUintInfo = comptime typed_as_uint_info(T);
            if (comptime MODE == .STATIC_LEN and USAGE == .COPY_BYTES and ORDER == .REVERSE and !AS_UINT.CAN_TREAT_AS_UINT) {
                return self.make_error(abs_pos, OP, .REVERSE_ENDIAN_UNSUPPORTED_TYPE, 0, total_byte_count, null, .{ &.{}, &.{} }, Error.BYTE_READER_REVERSE_ENDIAN_UNSUPPORTED_TYPE, RET);
            }
            if (comptime MODE == .STATIC_LEN) {
                if (available_now < total_byte_count) {
                    if (comptime HAS_SOURCE_STREAM) {
                        const extra_needed = total_byte_count - available_now;
                        // Even if mode is .SKIP_BYTES, we still need to put the real bytes from the stream
                        // into the backing list so they exist if we ever seek backward to check them
                        const fill_result = self.fill_from_stream_bounded(extra_needed);
                        if (fill_result.err) |e| {
                            const filled = available_now + fill_result.count;
                            return self.make_error(abs_pos, OP, .STREAM_READ_ERROR, filled, total_byte_count, null, self.get_read_slices_from(read_pos, filled), e, RET);
                        }
                        if (fill_result.count < extra_needed) {
                            const filled = available_now + fill_result.count;
                            return self.make_error(abs_pos, OP, .OUT_OF_DATA_TO_READ, filled, total_byte_count, null, self.get_read_slices_from(read_pos, filled), Error.BYTE_READER_OUT_OF_DATA, RET);
                        }
                    } else {
                        return self.make_error(abs_pos, OP, .OUT_OF_DATA_TO_READ, available_now, total_byte_count, null, self.get_read_slices_from(read_pos, available_now), Error.BYTE_READER_OUT_OF_DATA, RET);
                    }
                }
            } else { // VARINTs
                // For varints, we need to check bytes one-by-one for both finding the total bytes, and
                // for writing into the destination. If the mode is .COPY_BYTES, we will do this
                // simultaneously to minimize cache misses, but we will only finalize the write
                // if no error occurs.
                ct_assert_with_reason(AS_UINT.CAN_TREAT_AS_UINT, @src(), "cannot read a VarInt encoding into type `{s}` because it can't be converted to an unigned integer, or array of unsigned integers", .{@typeName(T)});
                total_byte_count = 0;
                var available_remaining = available_now;
                const INT = @Int(.unsigned, AS_UINT.UINT_SIZE_BITS);
                const MAX_VARINT_BYTES: usize = (AS_UINT.UINT_SIZE_BITS + 6) / 7;
                var dest_ints: if (USAGE == .COPY_BYTES) [*]align(1) INT else void = if (comptime USAGE == .COPY_BYTES) @ptrCast(dest) else {};
                var elem_count: usize = 0;
                while (elem_count < AS_UINT.UINT_ELEM_COUNT) : (elem_count += 1) {
                    var raw: INT = 0;
                    var bytes_for_elem: usize = 0;
                    while (true) {
                        if (available_remaining < 1) {
                            if (comptime HAS_SOURCE_STREAM) {
                                const fill_result = self.fill_from_stream_bounded(1);
                                if (fill_result.err) |e| {
                                    return self.make_error(abs_pos + total_byte_count, OP, .STREAM_READ_ERROR, available_now + total_byte_count, total_byte_count + 1, null, self.get_read_slices_from(read_pos, total_byte_count), e, RET);
                                }
                                if (fill_result.count < 1) {
                                    return self.make_error(abs_pos + total_byte_count, OP, .OUT_OF_DATA_TO_READ, total_byte_count, total_byte_count + 1, null, self.get_read_slices_from(read_pos, total_byte_count), Error.BYTE_READER_OUT_OF_DATA, RET);
                                }
                                available_remaining += fill_result.count;
                            } else {
                                return self.make_error(abs_pos + total_byte_count, OP, .OUT_OF_DATA_TO_READ, total_byte_count, total_byte_count + 1, null, self.get_read_slices_from(read_pos, total_byte_count), Error.BYTE_READER_OUT_OF_DATA, RET);
                            }
                        }
                        const byte: u8 = self.list.get_many_item_ptr_const(num_cast(read_pos + total_byte_count, LIDX))[0];
                        const data: INT = @intCast(byte & VARINT_DATA);
                        const max_val: INT = comptime math.maxInt(INT);
                        const max_high: INT = max_val >> 7;
                        const max_low: INT = max_val & 0x7f;
                        if (raw > max_high or (raw == max_high and data > max_low)) {
                            return self.make_error(abs_pos + total_byte_count, OP, .VARINT_TOO_LARGE, available_now, total_byte_count, null, .{ &.{}, &.{} }, Error.BYTE_READER_VARINT_TOO_LARGE_FOR_TARGET_TYPE, RET);
                        }
                        raw = (raw << 7) | data;
                        total_byte_count += 1;
                        available_remaining -= 1;
                        bytes_for_elem += 1;
                        if ((byte & VARINT_CONTINUE) != VARINT_CONTINUE) break;
                        if (bytes_for_elem >= MAX_VARINT_BYTES) {
                            return self.make_error(abs_pos + total_byte_count, OP, .VARINT_TOO_LARGE, available_now, total_byte_count, null, .{ &.{}, &.{} }, Error.BYTE_READER_VARINT_TOO_LARGE_FOR_TARGET_TYPE, RET);
                        }
                    }
                    if (comptime MODE == .VARINT_ZIGZAG) {
                        raw = Math.zig_zag_decode(INT, raw);
                    }
                    if (comptime USAGE == .COPY_BYTES) {
                        dest_ints[0] = raw;
                        dest_ints += 1;
                    }
                }
            }
            if (comptime FORCE_READ_BEFORE_WRITE) {
                if (read_pos + total_byte_count > self.local_write_pos) {
                    const available_under_write: IDX = if (self.local_write_pos > read_pos) self.local_write_pos - read_pos else 0;
                    return self.make_error(abs_pos, OP, .READ_BEYOND_WRITE_POS, available_under_write, total_byte_count, null, self.get_read_slices_from(read_pos, available_under_write), Error.BYTE_READER_READ_BEYOND_WRITE_POS, RET);
                }
            }
            if (comptime USAGE == .COPY_BYTES) {
                switch (comptime MODE) {
                    .STATIC_LEN => try self.read_to_type(T, dest, read_pos, OP, ORDER),
                    .VARINT, .VARINT_ZIGZAG => {
                        // We already copied simultaneously with size check
                    },
                }
            } else if (comptime USAGE == .SUB_READ_BYTES) {
                const sub = SubReader{
                    .list = self.list.slice_const(@intCast(read_pos), num_cast(read_pos, LIDX) + num_cast(total_byte_count, LIDX)),
                    .absolute_base_pos = abs_pos,
                };
                self.advance_read_pos(offset + total_byte_count);
                return .{ sub, total_byte_count };
            } else if (comptime USAGE == .SUB_READ_WRITE_BYTES) {
                const sub = SubReaderWriter{
                    .list = self.list.slice(@intCast(read_pos), num_cast(read_pos, LIDX) + num_cast(total_byte_count, LIDX)),
                    .absolute_base_pos = abs_pos,
                };
                self.advance_read_pos(offset + total_byte_count);
                return .{ sub, total_byte_count };
            }
            if (comptime ADVANCE == .ADVANCE_READ_POS) {
                self.advance_read_pos(offset + total_byte_count);
            }
            return total_byte_count;
        }

        inline fn ReadOpDest(comptime USAGE: ReadOpUsage, comptime T: type) type {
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

        inline fn ReadOpResult(comptime USAGE: ReadOpUsage, comptime ELEM: ReadOpElem, comptime ENC: ReadOpEncoding) type {
            return switch (comptime USAGE) {
                .COPY, .IGNORE => BytesElements,
                .VIEW => switch (comptime ELEM) {
                    .BYTES => BytesElementsByteView,
                    .TYPES => |T| switch (comptime ENC) {
                        .WITH_NO_ENCODING, .WITH_LITTLE_ENDIAN_BYTE_ORDER, .WITH_BIG_ENDIAN_BYTE_ORDER => if (comptime @sizeOf(T) == 1) BytesElementsElemViewSplit(T) else BytesElementsElemViewContig(T),
                        .WITH_VARINT_ENCODING, .WITH_VARINT_ZIGZAG_ENCODING => BytesElementsByteView,
                    },
                },
                .MAKE_SUB_READER_FOR => BytesElementsSubReader,
                .MAKE_SUB_READER_WRITER_FOR => BytesElementsSubReaderWriter,
            };
        }

        pub fn read_op(
            self: *Self,
            comptime USAGE: ReadOpUsage,
            comptime ELEM: ReadOpElem,
            comptime QUANT: ReadOpQuantity,
            count_or_delimiter_or_void: ReadOpDelimOrCount(QUANT, ELEM.Type()),
            comptime LOC: ReadOpLocation,
            offset_or_void: ReadOpOffset(LOC),
            comptime ENC: ReadOpEncoding,
            comptime ADVANCE: ReadOpAdvance,
            comptime STREAM: ReadOpStreamIn(HAS_SOURCE_STREAM),
            dest: ReadOpDest(USAGE, ELEM.Type()),
        ) anyerror!ReadOpResult(USAGE, ELEM, ENC) {
            assert_read(@src());
            const DEST = ReadOpDest(USAGE, ELEM.Type());
            const RESULT = ReadOpResult(USAGE, ELEM, ENC);
            const T = ELEM.Type();
            const T_SIZE = @sizeOf(T);
            const AS_UINT = typed_as_uint_info(T);
            const IS_VARINT = ENC == .WITH_VARINT_ENCODING or ENC == .WITH_VARINT_ZIGZAG_ENCODING;
            const SIZE_1 = @sizeOf(T) == 1;
            const STREAM_IN = HAS_SOURCE_STREAM and STREAM == .STREAM_IN_EXTRA_DATA_IF_NEEDED;
            if (comptime QUANT == .UNTIL_WRITE_POSITION) {
                assert_write(@src());
            }
            var result: RESULT = undefined;
            var d: DEST = dest;
            var available_bytes: IDX = undefined;
            var available_elems: IDX = undefined;
            var start_pos: IDX = undefined;
            var read_pos: IDX = undefined;
            var limit_pos: IDX = undefined;
            var limited_bytes: IDX = undefined;
            var limited_elems: IDX = undefined;
            to_stage: switch (comptime ReadOpStage.GET_START_POSITION) {
                .GET_START_POSITION => {
                    start_pos = switch (comptime LOC) {
                        .AT_ABSOLUTE_INDEX => check: {
                            const abs_pos: IDX = @intCast(offset_or_void);
                            if (self.absolute_base_pos > abs_pos) {
                                return self.make_error(.READ_OP, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, .seek_read_before_data_start(.seek_from_absolute(self, abs_pos, 0)), .{}, RESULT);
                            }
                            break :check abs_pos - self.absolute_base_pos;
                        },
                        .AT_READ_POS => self.local_read_pos,
                        .AT_OFFSET_FROM_READ_POS => check: {
                            if (offset_or_void < 0) {
                                const abs_off: IDX = @intCast(@abs(offset_or_void));
                                if (abs_off > self.local_read_pos) {
                                    return self.make_error(.READ_OP, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, .seek_read_before_data_start(.seek_from_read(self, offset_or_void)), .{}, RESULT);
                                }
                                break :check self.local_read_pos - abs_off;
                            } else {
                                const off: IDX = @intCast(offset_or_void);
                                const new_pos = self.local_read_pos + off;
                                if (comptime FORCE_READ_BEFORE_WRITE) {
                                    if (new_pos > self.local_write_pos) {
                                        return self.make_error(.READ_OP, Error.BYTE_READER_SEEK_READ_BEYOND_WRITE_POS, .seek_read_after_write(.seek_from_read(self, offset_or_void)), .{}, RESULT);
                                    }
                                }
                                break :check new_pos;
                            }
                        },
                        .AT_POS_OFFSET_FROM_READ_POS => check: {
                            const off: IDX = @intCast(offset_or_void);
                            const new_pos = self.local_read_pos + off;
                            if (comptime FORCE_READ_BEFORE_WRITE) {
                                if (new_pos > self.local_write_pos) {
                                    return self.make_error(.READ_OP, Error.BYTE_READER_SEEK_READ_BEYOND_WRITE_POS, .seek_read_after_write(.seek_from_read(self, offset_or_void)), .{}, RESULT);
                                }
                            }
                            break :check new_pos;
                        },
                        .AT_NEG_OFFSET_FROM_READ_POS => check: {
                            const abs_off: IDX = @intCast(@abs(offset_or_void));
                            if (abs_off > self.local_read_pos) {
                                return self.make_error(.READ_OP, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, .seek_read_before_data_start(.seek_from_read(self, offset_or_void)), .{}, RESULT);
                            }
                            break :check self.local_read_pos - abs_off;
                        },
                        .AT_DATA_START => 0,
                        .AT_OFFSET_FROM_DATA_START => check: {
                            const off: IDX = @intCast(offset_or_void);
                            if (comptime FORCE_READ_BEFORE_WRITE) {
                                if (off > self.local_write_pos) {
                                    return self.make_error(.READ_OP, Error.BYTE_READER_SEEK_READ_BEYOND_WRITE_POS, .seek_read_after_write(.seek_from_start(self, @intCast(offset_or_void))), .{}, RESULT);
                                }
                            }
                            break :check off;
                        },
                        .AT_WRITE_POS => check: {
                            assert_write(@src());
                            break :check self.local_write_pos;
                        },
                        .AT_OFFSET_FROM_WRITE_POS => check: {
                            assert_write(@src());
                            if (offset_or_void < 0) {
                                const abs_off: IDX = @intCast(@abs(offset_or_void));
                                if (abs_off > self.local_write_pos) {
                                    return self.make_error(.READ_OP, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, .seek_read_before_data_start(.seek_from_write(self, offset_or_void)), .{}, RESULT);
                                }
                                break :check self.local_write_pos - abs_off;
                            } else {
                                const off: IDX = @intCast(offset_or_void);
                                const new_pos = self.local_write_pos + off;
                                if (comptime FORCE_READ_BEFORE_WRITE) {
                                    if (new_pos > self.local_write_pos) {
                                        return self.make_error(.READ_OP, Error.BYTE_READER_SEEK_READ_BEYOND_WRITE_POS, .seek_read_after_write(.seek_from_write(self, @intCast(offset_or_void))), .{}, RESULT);
                                    }
                                }
                                break :check new_pos;
                            }
                        },
                        .AT_POS_OFFSET_FROM_WRITE_POS => check: {
                            assert_write(@src());
                            const off: IDX = @intCast(offset_or_void);
                            const new_pos = self.local_write_pos + off;
                            if (comptime FORCE_READ_BEFORE_WRITE) {
                                if (new_pos > self.local_write_pos) {
                                    return self.make_error(.READ_OP, Error.BYTE_READER_SEEK_READ_BEYOND_WRITE_POS, .seek_read_after_write(.seek_from_write(self, @intCast(offset_or_void))), .{}, RESULT);
                                }
                            }
                            break :check new_pos;
                        },
                        .AT_NEG_OFFSET_FROM_WRITE_POS => check: {
                            assert_write(@src());
                            const abs_off: IDX = @intCast(@abs(offset_or_void));
                            if (abs_off > self.local_write_pos) {
                                return self.make_error(.READ_OP, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, .seek_read_before_data_start(.seek_from_write(self, offset_or_void)), .{}, RESULT);
                            }
                            break :check self.local_write_pos - abs_off;
                        },
                        .AT_DATA_END => @intCast(self.list.get_len()),
                        .AT_OFFSET_FROM_DATA_END => check: {
                            const list_len: IDX = self.list.get_len();
                            if (offset_or_void < 0) {
                                const abs_off: IDX = @intCast(@abs(offset_or_void));
                                if (abs_off > self.list_len) {
                                    return self.make_error(.READ_OP, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, .seek_read_before_data_start(.seek_from_end(self, offset_or_void)), .{}, RESULT);
                                }
                                break :check list_len - abs_off;
                            } else {
                                const off: IDX = @intCast(offset_or_void);
                                const new_pos = list_len + off;
                                if (comptime FORCE_READ_BEFORE_WRITE) {
                                    if (new_pos > self.local_write_pos) {
                                        return self.make_error(.READ_OP, Error.BYTE_READER_SEEK_READ_BEYOND_WRITE_POS, .seek_read_after_write(.seek_from_end(self, @intCast(offset_or_void))), .{}, RESULT);
                                    }
                                }
                                break :check new_pos;
                            }
                        },
                        .AT_POS_OFFSET_FROM_DATA_END => check: {
                            const list_len: IDX = self.list.get_len();
                            const off: IDX = @intCast(offset_or_void);
                            const new_pos = list_len + off;
                            if (comptime FORCE_READ_BEFORE_WRITE) {
                                if (new_pos > self.local_write_pos) {
                                    return self.make_error(.READ_OP, Error.BYTE_READER_SEEK_READ_BEYOND_WRITE_POS, .seek_read_after_write(.seek_from_end(self, @intCast(offset_or_void))), .{}, RESULT);
                                }
                            }
                            break :check new_pos;
                        },
                        .AT_NEG_OFFSET_FROM_DATA_END => check: {
                            const list_len: IDX = self.list.get_len();
                            const abs_off: IDX = @intCast(@abs(offset_or_void));
                            if (abs_off > self.list_len) {
                                return self.make_error(.READ_OP, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, .seek_read_before_data_start(.seek_from_end(self, offset_or_void)), .{}, RESULT);
                            }
                            break :check list_len - abs_off;
                        },
                    };
                    read_pos = start_pos;
                    continue :to_stage .CHECK_FOR_ZERO_LENGTH_OP;
                },
                .CHECK_FOR_ZERO_LENGTH_OP => {
                    if (comptime QUANT == .EXACTLY or QUANT == .UP_TO) {
                        if (count_or_delimiter_or_void == 0) {
                            continue :to_stage .BUILD_RESULT;
                        }
                    }
                    continue :to_stage .GET_LIMIT_POSITION;
                },
                .GET_LIMIT_POSITION => {
                    if (comptime QUANT == .UNTIL_ABSOLUTE_POSITION) {
                        if (offset_or_void < self.absolute_base_pos) {
                            return self.make_error(.READ_OP, Error.BYTE_READER_LIMIT_BEFORE_START, .read_limit_before_start(.abs_limit_under_start(self, start_pos, offset_or_void)), .{}, RESULT);
                        }
                        limit_pos = offset_or_void - self.absolute_base_pos;
                    }
                    if (comptime QUANT == .UNTIL_WRITE_POSITION) {
                        if (comptime !FORCE_READ_BEFORE_WRITE) {
                            if (start_pos > self.local_write_pos) {
                                return self.make_error(.READ_OP, Error.BYTE_READER_LIMIT_BEFORE_START, .read_limit_before_start(.write_pos_limit_under_start(self, start_pos)), .{}, RESULT);
                            }
                        }
                        limit_pos = self.local_write_pos;
                    }
                    if (comptime QUANT == .UNTIL_END_OF_DATA) {
                        const list_len: IDX = @intCast(self.list.get_len());
                        if (start_pos > self.list_len) {
                            return self.make_error(.READ_OP, Error.BYTE_READER_LIMIT_BEFORE_START, .read_limit_before_start(.data_end_limit_under_start(self, start_pos)), .{}, RESULT);
                        }
                        limit_pos = list_len;
                    }
                    if (comptime QUANT == .UNTIL_END_OF_DATA) {
                        const fill_result = self.fill_from_stream_unbounded();
                        available_bytes += fill_result.count;
                        if (fill_result.err) |e| {
                            return self.make_error(.READ_OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), .{}, RESULT);
                        }
                        const list_len: IDX = @intCast(self.list.get_len());
                        if (start_pos > self.list_len) {
                            return self.make_error(.READ_OP, Error.BYTE_READER_LIMIT_BEFORE_START, .read_limit_before_start(.data_end_limit_under_start(self, start_pos)), .{}, RESULT);
                        }
                        available_elems = @divFloor(available_bytes, T_SIZE);
                        limit_pos = list_len;
                    }
                    if (comptime IS_VARINT) continue :to_stage .COUNT_FILL_AND_COPY_VARINTS;
                    switch (comptime QUANT) {
                        .EXACTLY => {
                            result.bytes = T_SIZE * count_or_delimiter_or_void;
                            if (available_bytes < result.bytes) {
                                if (comptime STREAM_IN) {
                                    const extra_needed = result.bytes - available_bytes;
                                    // Even if we are not copying the bytes, we still need to put the real bytes from the stream
                                    // into the backing list so they exist correctly
                                    const fill_result = self.fill_from_stream_bounded(extra_needed);
                                    if (fill_result.err) |e| {
                                        available_bytes += fill_result.count;
                                        return self.make_error(.READ_OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), .{}, RESULT);
                                    }
                                    if (fill_result.count < extra_needed) {
                                        available_bytes += fill_result.count;
                                        return self.make_error(.READ_OP, Error.BYTE_READER_OUT_OF_DATA, .out_of_data_to_read(.from(self, start_pos, result.bytes, available_bytes, true, fill_result.count)), .{}, RESULT);
                                    }
                                } else {
                                    return self.make_error(.READ_OP, Error.BYTE_READER_OUT_OF_DATA, .out_of_data_to_read(.from(self, start_pos, result.bytes, available_bytes, false, 0)), .{}, RESULT);
                                }
                            }
                            available_elems = @divFloor(available_bytes, T_SIZE);
                        },
                        .UP_TO => {},
                        .UNTIL_ABSOLUTE_POSITION => {},
                        .UNTIL_DELIMITER_EXCLUDED => {},
                        .UNTIL_DELIMITER_INCLUDED => {},
                        .UNTIL_DELIMITER_PATTERN_EXCLUDED => {},
                        .UNTIL_DELIMITER_PATTERN_INCLUDED => {},
                        .UNTIL_END_OF_DATA => {},
                        .UNTIL_WRITE_POSITION => {},
                    }
                },
                .CHECK_AND_FILL_REQUIRED_BYTES => {
                    available_bytes = self.available_to_read_without_stream_in_from(start_pos);
                    available_elems = @divFloor(available_bytes, T_SIZE);
                },
                .COUNT_FILL_AND_COPY_VARINTS => {},
                .COPY_WHOLE_ELEMS => {},
                .BUILD_RESULT => {},
                .ADVANCE_READ_POS => {},
                .RETURN_RESULT => {},
            }
            // var total_bytes: IDX = switch (comptime QUANT) {
            //     .EXACTLY => if (comptime IS_VARINT) (
            //         // if (comptime SIZE_1) count_or_delimiter else
            //     )
            // };
        }

        fn read_to_type(self: *Self, comptime T: type, dest: *T, read_pos: IDX, comptime OP: Op, comptime ORDER: Order) anyerror!void {
            const total_bytes: IDX = @intCast(@sizeOf(T));
            if (comptime ORDER == .SAME_ORDER) {
                self.read_to_dest_at(read_pos, total_bytes, @ptrCast(dest), .SAME_ORDER);
                return;
            }
            const AS_UINT: TypedAsUintInfo = comptime typed_as_uint_info(T);
            if (comptime !AS_UINT.CAN_TREAT_AS_UINT) {
                return self.make_error(self.absolute_base_pos + read_pos, OP, .REVERSE_ENDIAN_UNSUPPORTED_TYPE, 0, total_bytes, null, .{ &.{}, &.{} }, Error.BYTE_READER_REVERSE_ENDIAN_UNSUPPORTED_TYPE, void);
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
                self.local_read_pos = 0;
            } else {
                self.local_read_pos += count;
            }
        }

        fn read_op_internal(self: *Self, byte_count: IDX, dest: [*]u8, comptime OP: Op, comptime USAGE: ReadUsage, comptime EXACT: Exact, comptime ADVANCE: Advance) anyerror!(if (USAGE == .SUB_READ_BYTES) struct { SubReader, IDX } else if (USAGE == .SUB_READ_WRITE_BYTES) struct { SubReaderWriter, IDX } else IDX) {
            const RET = if (USAGE == .SUB_READ_BYTES) struct { SubReader, IDX } else if (USAGE == .SUB_READ_WRITE_BYTES) struct { SubReaderWriter, IDX } else IDX;
            self.err_info = null;
            const available_now = self.available_to_read_without_stream_in();
            if (available_now < byte_count) {
                if (comptime HAS_SOURCE_STREAM) {
                    const extra_needed = byte_count - available_now;
                    // Even if mode is .SKIP_BYTES, we still need to put the real bytes from the stream
                    // into the backing list so they exist if we ever seek backward to check them
                    const fill_result = self.fill_from_stream_bounded(extra_needed);
                    if (fill_result.err) |e| {
                        const filled = available_now + fill_result.count;
                        return self.make_error(self.abs_read(), OP, .STREAM_READ_ERROR, filled, byte_count, null, self.get_read_slices(filled), e, RET);
                    }
                    if (comptime EXACT == .EXACT_BYTES_REQUIRED) {
                        if (fill_result.count < extra_needed) {
                            const filled = available_now + fill_result.count;
                            return self.make_error(self.abs_read(), OP, .OUT_OF_DATA_TO_READ, filled, byte_count, null, self.get_read_slices(filled), Error.BYTE_READER_OUT_OF_DATA, RET);
                        }
                    }
                } else if (comptime EXACT == .EXACT_BYTES_REQUIRED) {
                    return self.make_error(self.abs_read(), OP, .OUT_OF_DATA_TO_READ, available_now, byte_count, null, self.get_read_slices(available_now), Error.BYTE_READER_OUT_OF_DATA, RET);
                }
            }
            if (comptime FORCE_READ_BEFORE_WRITE) {
                if (self.local_read_pos + byte_count > self.local_write_pos) {
                    return self.make_error(self.abs_read(), OP, .READ_BEYOND_WRITE_POS, self.local_write_pos - self.local_read_pos, byte_count, null, self.get_read_slices(self.local_write_pos - self.local_read_pos), Error.BYTE_READER_READ_BEYOND_WRITE_POS, RET);
                }
            }
            const read_count = if (comptime EXACT == .EXACT_BYTES_REQUIRED) byte_count else @min(self.available_to_read_without_stream_in(), byte_count);
            if (comptime USAGE == .COPY_BYTES) {
                self.read_to_dest(read_count, dest, .SAME_ORDER);
            } else if (comptime USAGE == .SUB_READ_BYTES) {
                const sub = SubReader{
                    .list = self.list.slice_const(@intCast(self.local_read_pos), num_cast(self.local_read_pos, LIDX) + num_cast(read_count, LIDX)),
                    .absolute_base_pos = self.absolute_base_pos + self.local_read_pos,
                };
                self.advance_read_pos(read_count);
                return .{ sub, read_count };
            } else if (comptime USAGE == .SUB_READ_WRITE_BYTES) {
                const sub = SubReaderWriter{
                    .list = self.list.slice(@intCast(self.local_read_pos), num_cast(self.local_read_pos, LIDX) + num_cast(read_count, LIDX)),
                    .absolute_base_pos = self.absolute_base_pos + self.local_read_pos,
                };
                self.advance_read_pos(read_count);
                return .{ sub, read_count };
            }
            if (comptime ADVANCE == .ADVANCE_READ_POS) {
                self.advance_read_pos(read_count);
            }
            return read_count;
        }

        /// Seeks the read position to the specified absolute position relative to the very start of the original data.
        /// Returns the true byte offset from the current read position for cases where the
        /// origin wasn't the read position and/or the seek was clamped
        pub inline fn seek_read_absolute(self: *Self, absolute_position: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
            assert_read(@src());
            self.err_info = null;
            const safe_abs_position = if (self.absolute_base_pos > absolute_position) blk: {
                if (comptime CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) {
                    break :blk self.absolute_base_pos;
                } else {
                    return self.make_error(self.abs_read(), .SEEK_READ_ABSOLUTE, .SEEK_BEFORE_DATA_START, self.local_read_pos, self.local_read_pos + (self.absolute_base_pos - absolute_position), null, .{ &.{}, &.{} }, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, SIDX);
                }
            } else absolute_position;
            const offset = safe_abs_position - self.absolute_base_pos;
            return self.seek_read_forward_internal(.SEEK_READ_ABSOLUTE, .FROM_START_OF_DATA, offset, CLAMP);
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
            self.err_info = null;
            const list_len: IDX = @intCast(self.list.get_len());
            const origin = switch (comptime ORIGIN) {
                .FROM_START_OF_DATA => 0,
                .FROM_READ_POS => self.local_read_pos,
                .FROM_WRITE_POS => self.local_write_pos,
                .FROM_END_OF_DATA => list_len,
            };
            const signed_old_read_pos = num_cast(self.local_read_pos, SIDX);
            var target: IDX = origin + offset;
            if (target == self.local_read_pos) return 0;
            if (comptime FORCE_READ_BEFORE_WRITE) {
                if (target > self.local_write_pos) {
                    if (comptime CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) {
                        target = self.local_write_pos;
                    } else {
                        return self.make_error(self.abs_read(), OP, .READ_BEYOND_WRITE_POS, target - self.local_read_pos, self.local_write_pos - self.local_read_pos, null, .{ &.{}, &.{} }, Error.BYTE_READER_SEEK_READ_BEYOND_WRITE_POS, SIDX);
                    }
                }
            } else if (target > list_len) {
                if (comptime HAS_SOURCE_STREAM) {
                    const extra_needed = target - list_len;
                    const result = self.fill_from_stream_bounded(extra_needed);
                    if (result.err) |e| {
                        return self.make_error(self.abs_read(), OP, .STREAM_READ_ERROR, target - self.local_read_pos, list_len - self.local_read_pos, null, .{ &.{}, &.{} }, e, SIDX);
                    }
                    if (result.count < extra_needed) {
                        if (comptime CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) {
                            target = list_len + result.count;
                        } else {
                            return self.make_error(self.abs_read(), OP, .SEEK_BEYOND_DATA_END, target - self.local_read_pos, (list_len + result.count) - self.local_read_pos, null, .{ &.{}, &.{} }, Error.BYTE_READER_SEEK_READ_BEYOND_DATA_END, SIDX);
                        }
                    }
                } else {
                    if (comptime CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) {
                        target = list_len;
                    } else {
                        return self.make_error(self.abs_read(), OP, .SEEK_BEYOND_DATA_END, target - self.local_read_pos, list_len - self.local_read_pos, null, .{ &.{}, &.{} }, Error.BYTE_READER_SEEK_READ_BEYOND_DATA_END, SIDX);
                    }
                }
            }
            if (comptime READS_REMOVE_BYTES) {
                const delta_to_target = target - self.local_read_pos;
                self.advance_read_pos(delta_to_target);
            } else {
                self.local_read_pos = target;
            }
            const final_delta = num_cast(target, SIDX) - signed_old_read_pos;
            return final_delta;
        }

        /// Seeks the read position to the specified offset backward from the designated origin.
        /// Returns the true byte offset from the current read position for cases where the
        /// origin wasn't the read position and/or the seek was clamped
        pub inline fn seek_read_backward(self: *Self, comptime ORIGIN: SeekOrigin, offset: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
            assert_read(@src());
            return self.seek_read_backward_internal(.SEEK_READ_BACKWARD, ORIGIN, offset, CLAMP);
        }

        fn seek_read_backward_internal(self: *Self, comptime OP: Op, comptime ORIGIN: SeekOrigin, offset: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
            self.err_info = null;
            const list_len: IDX = @intCast(self.list.get_len());
            const origin = switch (comptime ORIGIN) {
                .FROM_START_OF_DATA => 0,
                .FROM_READ_POS => self.local_read_pos,
                .FROM_WRITE_POS => self.local_write_pos,
                .FROM_END_OF_DATA => list_len,
            };
            const safe_offset = if (offset > origin) blk: {
                if (comptime CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) {
                    break :blk origin;
                } else {
                    return self.make_error(self.abs_read(), OP, .SEEK_BEFORE_DATA_START, self.local_read_pos, self.local_read_pos + (offset - origin), null, .{ &.{}, &.{} }, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, SIDX);
                }
            } else offset;
            const signed_old_read_pos = num_cast(self.local_read_pos, SIDX);
            var target: IDX = origin - safe_offset;
            if (target == self.local_read_pos) return 0;
            if (comptime FORCE_READ_BEFORE_WRITE) {
                if (target > self.local_write_pos) {
                    if (comptime CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) {
                        target = self.local_write_pos;
                    } else {
                        return self.make_error(self.abs_read(), OP, .READ_BEYOND_WRITE_POS, target - self.local_read_pos, self.local_write_pos - self.local_read_pos, null, .{ &.{}, &.{} }, Error.BYTE_READER_SEEK_READ_BEYOND_WRITE_POS, SIDX);
                    }
                }
            }
            if (comptime READS_REMOVE_BYTES) {
                const delta_to_target = target - self.local_read_pos;
                self.advance_read_pos(delta_to_target);
            } else {
                self.local_read_pos = target;
            }
            const final_delta = num_cast(target, SIDX) - signed_old_read_pos;
            return final_delta;
        }

        /// Reads exactly `count` bytes from the data into the destination, and advances the
        /// read position. Never performs partial reads. Endianness is ignored.
        pub inline fn read_n(self: *Self, count: IDX, dest: [*]u8) anyerror!void {
            assert_read(@src());
            _ = try self.read_op_internal(count, dest, .READ_N, .COPY_BYTES, .EXACT_BYTES_REQUIRED, .ADVANCE_READ_POS);
        }
        /// Reads up to `count` bytes from the data into the destination, and advances the
        /// read position. Partial reads are possible, and returns the number of bytes read. Endianness is ignored.
        pub inline fn read_up_to_n(self: *Self, count: IDX, dest: [*]u8) anyerror!IDX {
            assert_read(@src());
            return self.read_op_internal(count, dest, .READ_UP_TO_N, .COPY_BYTES, .UP_TO_N_BYTES, .ADVANCE_READ_POS);
        }
        /// Reads exactly `@sizeOf(T)` bytes from the data into the destination, and advances the
        /// read position. Never performs partial reads. Reverses the byte order for native endian if needed
        pub inline fn read_type(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, dest: *T) anyerror!void {
            assert_read(@src());
            _ = try self.read_typed_op_internal(T, dest, .STATIC_LEN, .READ_TYPE, .COPY_BYTES, .ADVANCE_READ_POS, DATA_ENDIAN.order_to_native());
        }
        /// Reads up to `count * @sizeOf(T)` bytes from the data into the destination, and advances the
        /// read position. Never performs partial reads of individual elements, but may stop before `count` elements
        /// are read if there is not enough data. Reverses the byte order for native endian if needed.
        /// Returns the number of elements read. Errors cache the number of elements read in `err_info`.
        pub inline fn read_up_to_n_types(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, count: usize, dest: [*]T) anyerror!IDX {
            assert_read(@src());
            var d = dest;
            var bytes: IDX = 0;
            for (0..count) |i| {
                const b = self.read_typed_op_internal(T, @ptrCast(d), .STATIC_LEN, .READ_UP_TO_N_TYPES, .COPY_BYTES, .ADVANCE_READ_POS, DATA_ENDIAN.order_to_native()) catch |e| {
                    if (e == Error.BYTE_READER_OUT_OF_DATA) {
                        self.err_info = null;
                        return @intCast(i);
                    }
                    if (self.err_info) |*info| {
                        info.elements_read = @intCast(i);
                        info.bytes_read = bytes;
                    }
                    return e;
                };
                bytes += b;
                d += 1;
            }
            return @intCast(count);
        }
        /// Reads exactly `count * @sizeOf(T)` bytes from the data into the destination, and advances the
        /// read position. Never performs partial reads of individual elements. Reverses the byte order for
        /// native endian if needed. Returns the number of elements read. Does not advance the read position on error.
        pub inline fn read_n_types(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, count: usize, dest: [*]T) anyerror!IDX {
            assert_read(@src());
            var d = dest;
            var bytes: IDX = 0;
            for (0..count) |_| {
                const b = try self.read_typed_op_at(bytes, T, @ptrCast(d), .STATIC_LEN, .READ_N_TYPES, .COPY_BYTES, .KEEP_SAME_READ_POS, DATA_ENDIAN.order_to_native());
                bytes += b;
                d += 1;
            }
            self.advance_read_pos(bytes);
            return @intCast(count);
        }
        /// Reads as many bytes from the data into the destination as needed for varint encoding, and advances the
        /// read position by that amount. Never advances the read position if an error occurs, but it CAN fill in partial values to the destination.
        /// Returns the number of bytes read.
        pub inline fn read_type_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, dest: *T) anyerror!IDX {
            assert_read(@src());
            return self.read_typed_op_internal(T, dest, MODE.to_typed_mode(), .READ_TYPE_VARINT, .COPY_BYTES, .ADVANCE_READ_POS, .SAME_ORDER);
        }
        /// Reads as many bytes from the data into the destination as needed for varint encoding of `count` elements of type `T`, and advances the
        /// read position by that amount. Only advances the read position by whole elements that did not error, but it CAN fill in partial values to the destination.
        /// Returns the number of elements and bytes read. May stop before `count` elements are read if there is not enough data.
        /// Errors cache the number of elements/bytes read in `err_info`.
        pub inline fn read_up_to_n_types_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, count: usize, dest: [*]T) anyerror!BytesElements {
            assert_read(@src());
            var d = dest;
            var bytes: IDX = 0;
            for (0..count) |i| {
                const b = self.read_typed_op_internal(T, @ptrCast(d), MODE.to_typed_mode(), .READ_UP_TO_N_TYPES_VARINT, .COPY_BYTES, .ADVANCE_READ_POS, .SAME_ORDER) catch |e| {
                    if (e == Error.BYTE_READER_OUT_OF_DATA) {
                        self.err_info = null;
                        return BytesElements{ .bytes = bytes, .elems = @intCast(i) };
                    }
                    if (self.err_info) |*info| {
                        info.elements_read = @intCast(i);
                        info.bytes_read = bytes;
                    }
                    return e;
                };
                bytes += b;
                d += 1;
            }
            return BytesElements{
                .bytes = bytes,
                .elems = @intCast(count),
            };
        }
        /// Reads exactly `count` varint-encoded elements of type `T` from the data into the destination, and
        /// advances the read position by that amount. Never performs partial reads of individual elements and
        /// does not advance the read position on error. Returns the number of elements and bytes read.
        pub inline fn read_n_types_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, count: usize, dest: [*]T) anyerror!BytesElements {
            assert_read(@src());
            var d = dest;
            var bytes: IDX = 0;
            for (0..count) |_| {
                const b = try self.read_typed_op_at(bytes, T, @ptrCast(d), MODE.to_typed_mode(), .READ_N_TYPES_VARINT, .COPY_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER);
                bytes += b;
                d += 1;
            }
            self.advance_read_pos(bytes);
            return BytesElements{
                .bytes = bytes,
                .elems = @intCast(count),
            };
        }
        /// Reads exactly `count` bytes from the data into the destination, without advancing
        /// the read position. Never performs partial reads. Endianness is ignored.
        pub inline fn peek_n(self: *Self, count: IDX, dest: [*]u8) anyerror!void {
            assert_read(@src());
            _ = try self.read_op_internal(count, dest, .PEEK_N, .COPY_BYTES, .EXACT_BYTES_REQUIRED, .KEEP_SAME_READ_POS);
        }
        /// Reads exactly `@sizeOf(T)` bytes from the data into the destination, without advancing
        /// the read position. Never performs partial reads. Reverses the byte order for native endian if needed
        pub inline fn peek_type(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, dest: *T) anyerror!void {
            assert_read(@src());
            _ = try self.read_typed_op_internal(T, dest, .STATIC_LEN, .PEEK_TYPE, .COPY_BYTES, .KEEP_SAME_READ_POS, DATA_ENDIAN.order_to_native());
        }
        /// Reads as many bytes from the data into the destination as needed for varint encoding, without advancing
        /// the read position. It CAN fill in partial values to the destination even if an error occurs.
        /// Returns the number of bytes peeked.
        pub inline fn peek_type_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, dest: *T) anyerror!IDX {
            assert_read(@src());
            return self.read_typed_op_internal(T, dest, MODE.to_typed_mode(), .PEEK_TYPE_VARINT, .COPY_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER);
        }
        /// Reads up to `count` bytes from the data into the destination, without advancing
        /// the read position. Partial reads are possible, and returns the number of bytes read. Endianness is ignored.
        pub inline fn peek_up_to_n(self: *Self, count: IDX, dest: [*]u8) anyerror!IDX {
            assert_read(@src());
            return self.read_op_internal(count, dest, .PEEK_UP_TO_N, .COPY_BYTES, .UP_TO_N_BYTES, .KEEP_SAME_READ_POS);
        }
        /// Reads exactly `count * @sizeOf(T)` bytes from the data into the destination, without advancing
        /// the read position. Never performs partial reads of individual elements. Reverses the byte order
        /// for native endian if needed. Returns the number of elements read.
        pub inline fn peek_n_types(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, count: usize, dest: [*]T) anyerror!IDX {
            assert_read(@src());
            var d = dest;
            var bytes: IDX = 0;
            for (0..count) |_| {
                const b = try self.read_typed_op_at(bytes, T, @ptrCast(d), .STATIC_LEN, .PEEK_N_TYPES, .COPY_BYTES, .KEEP_SAME_READ_POS, DATA_ENDIAN.order_to_native());
                bytes += b;
                d += 1;
            }
            return @intCast(count);
        }
        /// Reads exactly `count` varint-encoded elements of type `T` from the data into the destination,
        /// without advancing the read position. Never performs partial reads of individual elements.
        /// Returns the number of elements and bytes read.
        pub inline fn peek_n_types_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, count: usize, dest: [*]T) anyerror!BytesElements {
            assert_read(@src());
            var d = dest;
            var bytes: IDX = 0;
            for (0..count) |_| {
                const b = try self.read_typed_op_at(bytes, T, @ptrCast(d), MODE.to_typed_mode(), .PEEK_N_TYPES_VARINT, .COPY_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER);
                bytes += b;
                d += 1;
            }
            return BytesElements{
                .bytes = bytes,
                .elems = @intCast(count),
            };
        }
        /// Reads up to `count * @sizeOf(T)` bytes from the data into the destination, without advancing
        /// the read position. Never performs partial reads of individual elements, and stops before `count`
        /// elements are read if there is not enough data. Reverses the byte order for native endian if needed.
        /// Returns the number of elements read.
        pub inline fn peek_up_to_n_types(self: *Self, comptime T: type, comptime DATA_ENDIAN: EndianAlias, count: usize, dest: [*]T) anyerror!IDX {
            assert_read(@src());
            var d = dest;
            var bytes: IDX = 0;
            for (0..count) |i| {
                const b = self.read_typed_op_at(bytes, T, @ptrCast(d), .STATIC_LEN, .PEEK_UP_TO_N_TYPES, .COPY_BYTES, .KEEP_SAME_READ_POS, DATA_ENDIAN.order_to_native()) catch |e| {
                    if (e == Error.BYTE_READER_OUT_OF_DATA) {
                        self.err_info = null;
                        return @intCast(i);
                    }
                    if (self.err_info) |*info| {
                        info.elements_read = @intCast(i);
                        info.bytes_read = bytes;
                    }
                    return e;
                };
                bytes += b;
                d += 1;
            }
            return @intCast(count);
        }
        /// Reads as many bytes from the data into the destination as needed for varint encoding of up to `count`
        /// elements of type `T`, without advancing the read position. Never performs partial reads of individual
        /// elements, and stops before `count` elements are read if there is not enough data.
        /// Returns the number of elements and bytes read.
        pub inline fn peek_up_to_n_types_varint(self: *Self, comptime T: type, comptime MODE: ReadVarintMode, count: usize, dest: [*]T) anyerror!BytesElements {
            assert_read(@src());
            var d = dest;
            var bytes: IDX = 0;
            for (0..count) |i| {
                const b = self.read_typed_op_at(bytes, T, @ptrCast(d), MODE.to_typed_mode(), .PEEK_UP_TO_N_TYPES_VARINT, .COPY_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER) catch |e| {
                    if (e == Error.BYTE_READER_OUT_OF_DATA) {
                        self.err_info = null;
                        return BytesElements{ .bytes = bytes, .elems = @intCast(i) };
                    }
                    if (self.err_info) |*info| {
                        info.elements_read = @intCast(i);
                        info.bytes_read = bytes;
                    }
                    return e;
                };
                bytes += b;
                d += 1;
            }
            return BytesElements{
                .bytes = bytes,
                .elems = @intCast(count),
            };
        }
        /// Skips exactly `count` bytes to read in the data, and advances the
        /// read position. Never performs partial skips.
        pub inline fn skip_read_n(self: *Self, count: IDX) anyerror!void {
            assert_read(@src());
            _ = try self.read_op_internal(count, undefined, .SKIP_READ_N, .SKIP_BYTES, .EXACT_BYTES_REQUIRED, .ADVANCE_READ_POS);
        }
        /// Reads up to `count` bytes to read in the data, and advances the
        /// read position. Partial skips are possible, and returns the number of bytes skipped.
        pub inline fn skip_read_up_to_n(self: *Self, count: IDX) anyerror!IDX {
            assert_read(@src());
            return self.read_op_internal(count, undefined, .SKIP_READ_UP_TO_N, .SKIP_BYTES, .UP_TO_N_BYTES, .ADVANCE_READ_POS);
        }
        /// Skips exactly `@sizeOf(T)` bytes in the data, and advances the
        /// read position. Never advances the read position if an error occurs.
        pub inline fn skip_read_type(self: *Self, comptime T: type) anyerror!void {
            assert_read(@src());
            _ = try self.read_typed_op_internal(T, undefined, .STATIC_LEN, .SKIP_READ_TYPE, .SKIP_BYTES, .ADVANCE_READ_POS, .SAME_ORDER);
        }
        /// Skips as many bytes in the data as needed for varint encoding, and advances the
        /// read position by that amount. Never advances the read position if an error occurs.
        /// Returns the number of bytes skipped.
        pub inline fn skip_read_type_varint(self: *Self, comptime T: type) anyerror!IDX {
            assert_read(@src());
            return self.read_typed_op_internal(T, undefined, .VARINT, .SKIP_READ_TYPE_VARINT, .SKIP_BYTES, .ADVANCE_READ_POS, .SAME_ORDER);
        }
        /// Skips up to `count * @sizeOf(T)` bytes in the data, and advances the read position by that amount.
        /// Never performs partial skips of individual elements, and stops before `count` elements are skipped
        /// if there is not enough data. Returns the number of elements skipped.
        pub inline fn skip_read_up_to_n_types(self: *Self, comptime T: type, count: usize) anyerror!IDX {
            assert_read(@src());
            var bytes: IDX = 0;
            for (0..count) |i| {
                const b = self.read_typed_op_internal(T, undefined, .STATIC_LEN, .SKIP_READ_UP_TO_N_TYPES, .SKIP_BYTES, .ADVANCE_READ_POS, .SAME_ORDER) catch |e| {
                    if (e == Error.BYTE_READER_OUT_OF_DATA) {
                        self.err_info = null;
                        return @intCast(i);
                    }
                    if (self.err_info) |*info| {
                        info.elements_read = @intCast(i);
                        info.bytes_read = bytes;
                    }
                    return e;
                };
                bytes += b;
            }
            return @intCast(count);
        }
        /// Skips as many bytes in the data as needed for varint encoding of up to `count` elements of type `T`,
        /// and advances the read position by that amount. Never performs partial skips of individual elements,
        /// and stops before `count` elements are skipped if there is not enough data.
        /// Returns the number of elements and bytes skipped.
        pub inline fn skip_read_up_to_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!BytesElements {
            assert_read(@src());
            var bytes: IDX = 0;
            for (0..count) |i| {
                const b = self.read_typed_op_internal(T, undefined, .VARINT, .SKIP_READ_UP_TO_N_TYPES_VARINT, .SKIP_BYTES, .ADVANCE_READ_POS, .SAME_ORDER) catch |e| {
                    if (e == Error.BYTE_READER_OUT_OF_DATA) {
                        self.err_info = null;
                        return BytesElements{ .bytes = bytes, .elems = @intCast(i) };
                    }
                    if (self.err_info) |*info| {
                        info.elements_read = @intCast(i);
                        info.bytes_read = bytes;
                    }
                    return e;
                };
                bytes += b;
            }
            return BytesElements{
                .bytes = bytes,
                .elems = @intCast(count),
            };
        }
        /// Skips exactly `count * @sizeOf(T)` bytes in the data, and advances the read position by that amount.
        /// Never performs partial skips of individual elements and does not advance the read position on error.
        /// Returns the number of elements skipped.
        pub inline fn skip_read_n_types(self: *Self, comptime T: type, count: usize) anyerror!IDX {
            assert_read(@src());
            var bytes: IDX = 0;
            for (0..count) |_| {
                const b = try self.read_typed_op_at(bytes, T, undefined, .STATIC_LEN, .SKIP_READ_N_TYPES, .SKIP_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER);
                bytes += b;
            }
            self.advance_read_pos(bytes);
            return @intCast(count);
        }
        /// Skips exactly `count` varint-encoded elements of type `T` in the data, and advances the read position
        /// by that amount. Never performs partial skips of individual elements and does not advance the read
        /// position on error. Returns the number of elements and bytes skipped.
        pub inline fn skip_read_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!BytesElements {
            assert_read(@src());
            var bytes: IDX = 0;
            for (0..count) |_| {
                const b = try self.read_typed_op_at(bytes, T, undefined, .VARINT, .SKIP_READ_N_TYPES_VARINT, .SKIP_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER);
                bytes += b;
            }
            self.advance_read_pos(bytes);
            return BytesElements{
                .bytes = bytes,
                .elems = @intCast(count),
            };
        }
        /// Starts a sub-reader that can read exactly `count` bytes from a sub-slice of the data, and advances the
        /// read position. Never makes partial sub-readers.
        pub inline fn sub_read_n(self: *Self, count: IDX) anyerror!SubReader {
            assert_read(@src());
            assert_no_read_remove(@src());
            const sub: SubReader, _ = try self.read_op_internal(count, undefined, .SUB_READ_N, .SUB_READ_BYTES, .EXACT_BYTES_REQUIRED, .ADVANCE_READ_POS);
            return sub;
        }
        /// Starts a sub-reader that can read up to `count` bytes from a sub-slice of the data, and advances the
        /// read position. Partial sub-readers are possible, and returns the number of bytes the sub-reader can read.
        pub inline fn sub_read_up_to_n(self: *Self, count: IDX) anyerror!struct { SubReader, IDX } {
            assert_read(@src());
            assert_no_read_remove(@src());
            return self.read_op_internal(count, undefined, .SUB_READ_UP_TO_N, .SUB_READ_BYTES, .UP_TO_N_BYTES, .ADVANCE_READ_POS);
        }
        /// Starts a sub-reader that can read exactly `@sizeOf(T)` bytes in the data, and advances the
        /// read position. Never makes partial sub-readers.
        pub inline fn sub_read_type(self: *Self, comptime T: type) anyerror!SubReader {
            assert_read(@src());
            assert_no_read_remove(@src());
            const sub: SubReader, _ = try self.read_typed_op_internal(T, undefined, .STATIC_LEN, .SUB_READ_TYPE, .SUB_READ_BYTES, .ADVANCE_READ_POS, .SAME_ORDER);
            return sub;
        }
        /// Starts a sub-reader that can read as many bytes in the data as needed for varint encoding, and advances the
        /// read position by that amount. Never makes partial sub-readers.
        pub inline fn sub_read_type_varint(self: *Self, comptime T: type) anyerror!struct { SubReader, IDX } {
            assert_read(@src());
            assert_no_read_remove(@src());
            return self.read_typed_op_internal(T, undefined, .VARINT, .SUB_READ_TYPE_VARINT, .SUB_READ_BYTES, .ADVANCE_READ_POS, .SAME_ORDER);
        }
        /// Starts a sub-reader that can read up to `count` elements of type `T` from a sub-slice of the data, and
        /// advances the read position. Partial sub-readers are possible, and stop on whole elements if there is not
        /// enough data. Returns the number of elements the sub-reader can read.
        pub inline fn sub_read_up_to_n_types(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReader, IDX } {
            assert_read(@src());
            assert_no_read_remove(@src());
            const start = self.local_read_pos;
            var bytes: IDX = 0;
            var elems: usize = 0;
            loop: for (0..count) |i| {
                const b = self.read_typed_op_internal(T, undefined, .STATIC_LEN, .SUB_READ_UP_TO_N_TYPES, .CHECK_BYTES, .ADVANCE_READ_POS, .SAME_ORDER) catch |e| {
                    if (e == Error.BYTE_READER_OUT_OF_DATA) {
                        self.err_info = null;
                        break :loop;
                    }
                    if (self.err_info) |*info| {
                        info.elements_read = @intCast(i);
                        info.bytes_read = bytes;
                    }
                    return e;
                };
                bytes += b;
                elems += 1;
            }
            const sub = SubReader{
                .list = self.list.slice_const(@intCast(start), num_cast(start, LIDX) + num_cast(bytes, LIDX)),
                .absolute_base_pos = self.absolute_base_pos + start,
            };
            return .{ sub, @intCast(elems) };
        }
        /// Starts a sub-reader that can read up to `count` varint-encoded elements of type `T` from a sub-slice of
        /// the data, and advances the read position. Partial sub-readers are possible, and stop on whole elements if
        /// there is not enough data. Returns the number of elements and bytes the sub-reader can read.
        pub inline fn sub_read_up_to_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReader, BytesElements } {
            assert_read(@src());
            assert_no_read_remove(@src());
            const start = self.local_read_pos;
            var bytes: IDX = 0;
            var elems: usize = 0;
            loop: for (0..count) |i| {
                const b = self.read_typed_op_internal(T, undefined, .VARINT, .SUB_READ_UP_TO_N_TYPES_VARINT, .CHECK_BYTES, .ADVANCE_READ_POS, .SAME_ORDER) catch |e| {
                    if (e == Error.BYTE_READER_OUT_OF_DATA) {
                        self.err_info = null;
                        break :loop;
                    }
                    if (self.err_info) |*info| {
                        info.elements_read = @intCast(i);
                        info.bytes_read = bytes;
                    }
                    return e;
                };
                bytes += b;
                elems += 1;
            }
            const sub = SubReader{
                .list = self.list.slice_const(@intCast(start), num_cast(start, LIDX) + num_cast(bytes, LIDX)),
                .absolute_base_pos = self.absolute_base_pos + start,
            };
            return .{ sub, BytesElements{ .bytes = bytes, .elems = @intCast(elems) } };
        }
        /// Starts a sub-reader that can read exactly `count` elements of type `T` from a sub-slice of the data, and
        /// advances the read position. Never makes partial sub-readers and does not advance the read position on
        /// error. Returns the number of elements the sub-reader can read.
        pub inline fn sub_read_n_types(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReader, IDX } {
            assert_read(@src());
            assert_no_read_remove(@src());
            const start = self.local_read_pos;
            var bytes: IDX = 0;
            for (0..count) |_| {
                const b = try self.read_typed_op_at(bytes, T, undefined, .STATIC_LEN, .SUB_READ_N_TYPES, .CHECK_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER);
                bytes += b;
            }
            const sub = SubReader{
                .list = self.list.slice_const(@intCast(start), num_cast(start, LIDX) + num_cast(bytes, LIDX)),
                .absolute_base_pos = self.absolute_base_pos + start,
            };
            self.advance_read_pos(bytes);
            return .{ sub, @intCast(count) };
        }
        /// Starts a sub-reader that can read exactly `count` varint-encoded elements of type `T` from a sub-slice
        /// of the data, and advances the read position. Never makes partial sub-readers and does not advance the
        /// read position on error. Returns the number of elements and bytes the sub-reader can read.
        pub inline fn sub_read_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReader, BytesElements } {
            assert_read(@src());
            assert_no_read_remove(@src());
            const start = self.local_read_pos;
            var bytes: IDX = 0;
            for (0..count) |_| {
                const b = try self.read_typed_op_at(bytes, T, undefined, .VARINT, .SUB_READ_N_TYPES_VARINT, .CHECK_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER);
                bytes += b;
            }
            const sub = SubReader{
                .list = self.list.slice_const(@intCast(start), num_cast(start, LIDX) + num_cast(bytes, LIDX)),
                .absolute_base_pos = self.absolute_base_pos + start,
            };
            self.advance_read_pos(bytes);
            return .{ sub, BytesElements{ .bytes = bytes, .elems = @intCast(count) } };
        }
        /// Starts a sub-reader-writer that can read/write exactly `count` bytes from a sub-slice of the data, starting from the current read position,
        /// and advances the read position. Never makes partial sub-reader-writers. Write position and read position both
        /// initialize at the start of the slice.
        pub inline fn sub_read_write_n_from_read_pos(self: *Self, count: IDX) anyerror!SubReaderWriter {
            assert_read(@src());
            assert_write(@src());
            assert_no_read_remove(@src());
            const sub: SubReaderWriter, _ = try self.read_op_internal(count, undefined, .SUB_READ_WRITE_N_FROM_READ_POS, .SUB_READ_WRITE_BYTES, .EXACT_BYTES_REQUIRED, .ADVANCE_READ_POS);
            return sub;
        }
        /// Starts a sub-reader-writer that can read/write up to `count` bytes from a sub-slice of the data, starting from the current read position,
        /// and advances the read position. Partial sub-readers are possible, and returns the number of bytes the sub-reader-writer can access. Write position and read position both
        /// initialize at the start of the slice.
        pub inline fn sub_read_write_up_to_n_from_read_pos(self: *Self, count: IDX) anyerror!struct { SubReaderWriter, IDX } {
            assert_read(@src());
            assert_write(@src());
            assert_no_read_remove(@src());
            return self.read_op_internal(count, undefined, .SUB_READ_WRITE_UP_TO_N_FROM_READ_POS, .SUB_READ_WRITE_BYTES, .UP_TO_N_BYTES, .ADVANCE_READ_POS);
        }
        /// Starts a sub-reader-writer that can read/write up to `count` elements of type `T` from a sub-slice of the
        /// data, starting from the current read position, and advances the read position. Partial sub-reader-writers
        /// are possible, and stop on whole elements if there is not enough data. Returns the number of elements the
        /// sub-reader-writer can access. Write position and read position both initialize at the start of the slice.
        pub inline fn sub_read_write_up_to_n_types_from_read_pos(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReaderWriter, IDX } {
            assert_read(@src());
            assert_write(@src());
            assert_no_read_remove(@src());
            const start = self.local_read_pos;
            var bytes: IDX = 0;
            var elems: usize = 0;
            loop: for (0..count) |i| {
                const b = self.read_typed_op_internal(T, undefined, .STATIC_LEN, .SUB_READ_WRITE_UP_TO_N_TYPES_FROM_READ_POS, .CHECK_BYTES, .ADVANCE_READ_POS, .SAME_ORDER) catch |e| {
                    if (e == Error.BYTE_READER_OUT_OF_DATA) {
                        self.err_info = null;
                        break :loop;
                    }
                    if (self.err_info) |*info| {
                        info.elements_read = @intCast(i);
                        info.bytes_read = bytes;
                    }
                    return e;
                };
                bytes += b;
                elems += 1;
            }
            const sub = SubReaderWriter{
                .list = self.list.slice(@intCast(start), num_cast(start, LIDX) + num_cast(bytes, LIDX)),
                .absolute_base_pos = self.absolute_base_pos + start,
            };
            return .{ sub, @intCast(elems) };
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
            const start = self.local_read_pos;
            var bytes: IDX = 0;
            var elems: usize = 0;
            loop: for (0..count) |i| {
                const b = self.read_typed_op_internal(T, undefined, .VARINT, .SUB_READ_WRITE_UP_TO_N_TYPES_VARINT_FROM_READ_POS, .CHECK_BYTES, .ADVANCE_READ_POS, .SAME_ORDER) catch |e| {
                    if (e == Error.BYTE_READER_OUT_OF_DATA) {
                        self.err_info = null;
                        break :loop;
                    }
                    if (self.err_info) |*info| {
                        info.elements_read = @intCast(i);
                        info.bytes_read = bytes;
                    }
                    return e;
                };
                bytes += b;
                elems += 1;
            }
            const sub = SubReaderWriter{
                .list = self.list.slice(@intCast(start), num_cast(start, LIDX) + num_cast(bytes, LIDX)),
                .absolute_base_pos = self.absolute_base_pos + start,
            };
            return .{ sub, BytesElements{ .bytes = bytes, .elems = @intCast(elems) } };
        }
        /// Starts a sub-reader-writer that can read/write exactly `count` elements of type `T` from a sub-slice of
        /// the data, starting from the current read position, and advances the read position. Never makes partial
        /// sub-reader-writers and does not advance the read position on error. Returns the number of elements the
        /// sub-reader-writer can access. Write position and read position both initialize at the start of the slice.
        pub inline fn sub_read_write_n_types_from_read_pos(self: *Self, comptime T: type, count: usize) anyerror!struct { SubReaderWriter, IDX } {
            assert_read(@src());
            assert_write(@src());
            assert_no_read_remove(@src());
            const start = self.local_read_pos;
            var bytes: IDX = 0;
            for (0..count) |_| {
                const b = try self.read_typed_op_at(bytes, T, undefined, .STATIC_LEN, .SUB_READ_WRITE_N_TYPES_FROM_READ_POS, .CHECK_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER);
                bytes += b;
            }
            const sub = SubReaderWriter{
                .list = self.list.slice(@intCast(start), num_cast(start, LIDX) + num_cast(bytes, LIDX)),
                .absolute_base_pos = self.absolute_base_pos + start,
            };
            self.advance_read_pos(bytes);
            return .{ sub, @intCast(count) };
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
            const start = self.local_read_pos;
            var bytes: IDX = 0;
            for (0..count) |_| {
                const b = try self.read_typed_op_at(bytes, T, undefined, .VARINT, .SUB_READ_WRITE_N_TYPES_VARINT_FROM_READ_POS, .CHECK_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER);
                bytes += b;
            }
            const sub = SubReaderWriter{
                .list = self.list.slice(@intCast(start), num_cast(start, LIDX) + num_cast(bytes, LIDX)),
                .absolute_base_pos = self.absolute_base_pos + start,
            };
            self.advance_read_pos(bytes);
            return .{ sub, BytesElements{ .bytes = bytes, .elems = @intCast(count) } };
        }
        /// Starts a sub-reader-writer that can read/write exactly `@sizeOf(T)` bytes in the data, starting from the current read position, and advances the
        /// read position. Never makes partial sub-readers.
        pub inline fn sub_read_write_type(self: *Self, comptime T: type) anyerror!SubReaderWriter {
            assert_read(@src());
            assert_write(@src());
            assert_no_read_remove(@src());
            const sub: SubReaderWriter, _ = try self.read_typed_op_internal(T, undefined, .STATIC_LEN, .SUB_READ_WRITE_TYPE, .SUB_READ_WRITE_BYTES, .ADVANCE_READ_POS, .SAME_ORDER);
            return sub;
        }
        /// Starts a sub-reader-writer that can read as many bytes in the data as needed for varint encoding, starting from the current read position, and advances the
        /// read position by that amount. Never makes partial sub-readers.
        /// Returns the number of bytes the sub-reader can read.
        pub inline fn sub_read_write_type_varint(self: *Self, comptime T: type) anyerror!struct { SubReaderWriter, IDX } {
            assert_read(@src());
            assert_write(@src());
            assert_no_read_remove(@src());
            return self.read_typed_op_internal(T, undefined, .VARINT, .SUB_READ_WRITE_TYPE_VARINT, .SUB_READ_WRITE_BYTES, .ADVANCE_READ_POS, .SAME_ORDER);
        }
        /// Returns a slice (or 2 logical slices) of exactly `count` bytes directly in the data buffer, starting from the read position,
        /// without advancing the read position
        ///
        /// If reads remove bytes from buffer, future reads will invalidate the view.
        pub inline fn view_read_n(self: *Self, count: IDX) anyerror!ByteView {
            assert_read(@src());
            _ = try self.read_op_internal(count, undefined, .VIEW_READ_N, .CHECK_BYTES, .EXACT_BYTES_REQUIRED, .KEEP_SAME_READ_POS);
            return self.get_read_byte_view(count);
        }
        /// Returns a slice (or 2 logical slices) of up to `count` bytes directly in the data buffer, starting from the read position,
        /// without advancing the read position
        ///
        /// If reads remove bytes from buffer, future reads will invalidate the view.
        pub inline fn view_read_up_to_n(self: *Self, count: IDX) anyerror!ByteView {
            assert_read(@src());
            const n: IDX = try self.read_op_internal(count, undefined, .VIEW_READ_UP_TO_N, .CHECK_BYTES, .UP_TO_N_BYTES, .KEEP_SAME_READ_POS);
            return self.get_read_byte_view(n);
        }
        /// Returns a contiguous view of up to `count` elements of type `T` directly in the data buffer, starting
        /// from the read position, without advancing the read position. Only complete elements are included.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        /// If reads remove bytes from buffer, future reads will invalidate the view.
        pub inline fn view_read_up_to_n_types(self: *Self, comptime T: type, count: usize) anyerror!ElemViewContig(T) {
            assert_read(@src());
            assert_no_second_slice(@src());
            var bytes: IDX = 0;
            var elems: usize = 0;
            loop: for (0..count) |_| {
                const b = self.read_typed_op_at(bytes, T, undefined, .STATIC_LEN, .VIEW_READ_UP_TO_N_TYPES, .CHECK_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER) catch |e| {
                    if (e == Error.BYTE_READER_OUT_OF_DATA) {
                        self.err_info = null;
                        break :loop;
                    }
                    return e;
                };
                bytes += b;
                elems += 1;
            }
            return self.get_read_elem_view(T, bytes, elems);
        }
        /// Returns a contiguous view of exactly `count` elements of type `T` directly in the data buffer, starting
        /// from the read position, without advancing the read position.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        /// If reads remove bytes from buffer, future reads will invalidate the view.
        pub inline fn view_read_n_types(self: *Self, comptime T: type, count: usize) anyerror!ElemViewContig(T) {
            assert_read(@src());
            assert_no_second_slice(@src());
            var bytes: IDX = 0;
            for (0..count) |_| {
                const b = try self.read_typed_op_at(bytes, T, undefined, .STATIC_LEN, .VIEW_READ_N_TYPES, .CHECK_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER);
                bytes += b;
            }
            return self.get_read_elem_view(T, bytes, count);
        }
        /// Returns a slice (or 2 logical slices) of the encoded bytes for up to `count` varint-encoded elements
        /// of type `T` directly in the data buffer, starting from the read position, without advancing the read
        /// position. Only complete elements are included. The view is of the raw varint-encoded bytes.
        ///
        /// If reads remove bytes from buffer, future reads will invalidate the view.
        pub inline fn view_read_up_to_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!ByteView {
            assert_read(@src());
            var bytes: IDX = 0;
            loop: for (0..count) |_| {
                const b = self.read_typed_op_at(bytes, T, undefined, .VARINT, .VIEW_READ_UP_TO_N_TYPES_VARINT, .CHECK_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER) catch |e| {
                    if (e == Error.BYTE_READER_OUT_OF_DATA) {
                        self.err_info = null;
                        break :loop;
                    }
                    return e;
                };
                bytes += b;
            }
            return self.get_read_byte_view(bytes);
        }
        /// Returns a slice (or 2 logical slices) of the encoded bytes for exactly `count` varint-encoded
        /// elements of type `T` directly in the data buffer, starting from the read position, without advancing
        /// the read position. The view is of the raw varint-encoded bytes.
        ///
        /// If reads remove bytes from buffer, future reads will invalidate the view.
        pub inline fn view_read_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!ByteView {
            assert_read(@src());
            var bytes: IDX = 0;
            for (0..count) |_| {
                const b = try self.read_typed_op_at(bytes, T, undefined, .VARINT, .VIEW_READ_N_TYPES_VARINT, .CHECK_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER);
                bytes += b;
            }
            return self.get_read_byte_view(bytes);
        }
        /// Returns a slice (or 2 logical slices) of exactly `count` bytes directly in the data buffer, starting from the read position,
        /// and advances the read position.
        pub inline fn view_advance_read_n(self: *Self, count: IDX) anyerror!ByteView {
            assert_read(@src());
            assert_no_read_remove(@src());
            _ = try self.read_op_internal(count, undefined, .VIEW_ADVANCE_READ_N, .CHECK_BYTES, .EXACT_BYTES_REQUIRED, .KEEP_SAME_READ_POS);
            const view = self.get_read_byte_view(count);
            self.advance_read_pos(count);
            return view;
        }
        /// Returns a slice (or 2 logical slices) of up to `count` bytes directly in the data buffer, starting from the read position,
        /// and advances the read position.
        pub inline fn view_advance_read_up_to_n(self: *Self, count: IDX) anyerror!ByteView {
            assert_read(@src());
            assert_no_read_remove(@src());
            const n: IDX = try self.read_op_internal(count, undefined, .VIEW_ADVANCE_READ_UP_TO_N, .CHECK_BYTES, .UP_TO_N_BYTES, .KEEP_SAME_READ_POS);
            const view = self.get_read_byte_view(n);
            self.advance_read_pos(n);
            return view;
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
            var bytes: IDX = 0;
            var elems: usize = 0;
            loop: for (0..count) |_| {
                const b = self.read_typed_op_at(bytes, T, undefined, .STATIC_LEN, .VIEW_ADVANCE_READ_UP_TO_N_TYPES, .CHECK_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER) catch |e| {
                    if (e == Error.BYTE_READER_OUT_OF_DATA) {
                        self.err_info = null;
                        break :loop;
                    }
                    return e;
                };
                bytes += b;
                elems += 1;
            }
            const view = self.get_read_elem_view(T, bytes, elems);
            self.advance_read_pos(bytes);
            return view;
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
            var bytes: IDX = 0;
            for (0..count) |_| {
                const b = try self.read_typed_op_at(bytes, T, undefined, .STATIC_LEN, .VIEW_ADVANCE_READ_N_TYPES, .CHECK_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER);
                bytes += b;
            }
            const view = self.get_read_elem_view(T, bytes, count);
            self.advance_read_pos(bytes);
            return view;
        }
        /// Returns a slice (or 2 logical slices) of the encoded bytes for up to `count` varint-encoded elements
        /// of type `T` directly in the data buffer, starting from the read position, and advances the read
        /// position by the bytes viewed. Only complete elements are included. The view is of the raw
        /// varint-encoded bytes.
        pub inline fn view_advance_read_up_to_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!ByteView {
            assert_read(@src());
            assert_no_read_remove(@src());
            var bytes: IDX = 0;
            loop: for (0..count) |_| {
                const b = self.read_typed_op_at(bytes, T, undefined, .VARINT, .VIEW_ADVANCE_READ_UP_TO_N_TYPES_VARINT, .CHECK_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER) catch |e| {
                    if (e == Error.BYTE_READER_OUT_OF_DATA) {
                        self.err_info = null;
                        break :loop;
                    }
                    return e;
                };
                bytes += b;
            }
            const view = self.get_read_byte_view(bytes);
            self.advance_read_pos(bytes);
            return view;
        }
        /// Returns a slice (or 2 logical slices) of the encoded bytes for exactly `count` varint-encoded elements
        /// of type `T` directly in the data buffer, starting from the read position, and advances the read
        /// position by the bytes viewed. Does not advance the read position on error. The view is of the raw
        /// varint-encoded bytes.
        pub inline fn view_advance_read_n_types_varint(self: *Self, comptime T: type, count: usize) anyerror!ByteView {
            assert_read(@src());
            assert_no_read_remove(@src());
            var bytes: IDX = 0;
            for (0..count) |_| {
                const b = try self.read_typed_op_at(bytes, T, undefined, .VARINT, .VIEW_ADVANCE_READ_N_TYPES_VARINT, .CHECK_BYTES, .KEEP_SAME_READ_POS, .SAME_ORDER);
                bytes += b;
            }
            const view = self.get_read_byte_view(bytes);
            self.advance_read_pos(bytes);
            return view;
        }
    };
}
