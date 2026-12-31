//! Byte-oriented reading, writing, seeking, and typed views over a `ListSlice` of `u8`.
//!
//! `ByteReaderWriter` is specialized by list and cursor configuration. The `read_op`/`write_op`
//! APIs expose the full operation model; helper methods such as `read_n_bytes`, `peek_type`, and
//! `write_n_types` cover common cases with an `OpEncoding` selecting fixed-width byte order
//! or varint encoding. Reads and writes can be constrained by independent
//! lower/upper local-position limits. Returned views alias the backing list and can be invalidated
//! by later list mutation, growth, or read-discard operations.
//!
//! Typed varints in this module encode the least-significant 7-bit group first with a
//! continuation bit on every group but the last (the same group order as ULEB128/LEB128),
//! generalized to ANY element bit width: the maximum varint byte count for a type is
//! `ceil(value_bits / 7)`, so integer, float, bool, enum, packed struct/union, and pointer
//! (including slice) element types of any width — including types wider than 128 bits — all
//! have exact varint support. Zero-sized typed values consume no bytes; exact/up-to operations
//! can process their requested element count, while byte-range-until operations produce zero
//! elements because no count can be inferred.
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
    READ_N_BYTES,
    READ_N_TYPES,
    READ_TYPE,
    READ_UP_TO_N_BYTES,
    READ_UP_TO_N_TYPES,
    PEEK_N_BYTES,
    PEEK_N_TYPES,
    PEEK_TYPE,
    PEEK_UP_TO_N_BYTES,
    PEEK_UP_TO_N_TYPES,
    SKIP_READ_N_BYTES,
    SKIP_READ_N_TYPES,
    SKIP_READ_UP_TO_N_BYTES,
    SKIP_READ_UP_TO_N_TYPES,
    SKIP_READ_TYPE,
    SKIP_READ_TO_ALIGN,
    VIEW_READ_N_BYTES,
    VIEW_READ_N_TYPES,
    VIEW_READ_N_TYPES_VARINT,
    VIEW_READ_UP_TO_N_BYTES,
    VIEW_READ_UP_TO_N_TYPES,
    VIEW_READ_UP_TO_N_TYPES_VARINT,
    VIEW_ADVANCE_READ_N_BYTES,
    VIEW_ADVANCE_READ_N_TYPES,
    VIEW_ADVANCE_READ_N_TYPES_VARINT,
    VIEW_ADVANCE_READ_UP_TO_N_BYTES,
    VIEW_ADVANCE_READ_UP_TO_N_TYPES,
    VIEW_ADVANCE_READ_UP_TO_N_TYPES_VARINT,
    WRITE_OP,
    SEEK_WRITE_ABSOLUTE,
    SEEK_WRITE,
    SEEK_WRITE_FORWARD,
    SEEK_WRITE_BACKWARD,
    WRITE_N_BYTES,
    WRITE_N_TYPES,
    WRITE_TYPE,
    WRITE_UP_TO_N_BYTES,
    WRITE_UP_TO_N_TYPES,
    SET_N_BYTES,
    SET_N_TYPES,
    SET_TYPE,
    SET_UP_TO_N_BYTES,
    SET_UP_TO_N_TYPES,
    SKIP_WRITE_N_BYTES,
    SKIP_WRITE_N_TYPES,
    SKIP_WRITE_UP_TO_N_BYTES,
    SKIP_WRITE_UP_TO_N_TYPES,
    SKIP_WRITE_TYPE,
    SKIP_WRITE_TO_ALIGN,
    VIEW_WRITE_N_BYTES,
    VIEW_WRITE_N_TYPES,
    VIEW_WRITE_N_TYPES_VARINT,
    VIEW_WRITE_UP_TO_N_BYTES,
    VIEW_WRITE_UP_TO_N_TYPES,
    VIEW_WRITE_UP_TO_N_TYPES_VARINT,
    VIEW_ADVANCE_WRITE_N_BYTES,
    VIEW_ADVANCE_WRITE_N_TYPES,
    VIEW_ADVANCE_WRITE_N_TYPES_VARINT,
    VIEW_ADVANCE_WRITE_UP_TO_N_BYTES,
    VIEW_ADVANCE_WRITE_UP_TO_N_TYPES,
    VIEW_ADVANCE_WRITE_UP_TO_N_TYPES_VARINT,
};

pub const SerializerError = Serial.SerializerError;
pub const SerializeOptions = Serial.SerializeOptions;
pub const DeserializeOptions = Serial.DeserializeOptions;
pub const VersioningMode = Serial.VersioningMode;
pub const VersionDeserializeResult = Serial.VersionDeserializeResult;
pub const DeserializeResult = Serial.DeserializeResult;
pub const SerialMode = Serial.SerialMode;
pub const SerialModeInit = Serial.SerialModeInit;
pub const DataDir = Serial.DataDir;
pub const HashAlgorithm = Serial.HashAlgorithm;
pub const EncryptAlgorithm = Serial.EncryptAlgorithm;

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
    /// A byte decoded as a `bool` was neither 0 nor 1 while using
    /// `ExtraReadSettings.strict_booleans`.
    BYTE_READER_INVALID_BOOL_VALUE,
    /// A tag decoded for an exhaustive enum type is not one of its declared values.
    BYTE_READER_INVALID_ENUM_VALUE,
    /// A fixed-width encoded value used padding bits (bits above the type's value width) that
    /// are not zero.
    BYTE_READER_NON_CANONICAL_PADDING_BITS,
    /// A varint used more bytes than its minimal encoding while using
    /// `ExtraReadSettings.strict_varints`.
    BYTE_READER_OVERLONG_VARINT,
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
    /// Bits of in-memory storage occupied by one leaf value (always a multiple of 8).
    UINT_SIZE_BITS: u16 = 8,
    /// In-memory storage bytes occupied by one leaf value.
    UINT_SIZE_BYTES: usize = 1,
    /// Exact number of bits that carry the leaf value. Types whose value width is smaller than
    /// their storage width (u12, u24, u129, f80, enum(u12), packed struct(u24), ...) have
    /// undefined padding bits in storage; canonical encodings carry only these value bits.
    UINT_VALUE_BITS: u16 = 8,
    /// Canonical wire bytes per leaf value: `ceil(UINT_VALUE_BITS / 8)`.
    UINT_WIRE_BYTES: usize = 1,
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
        .int => |INT| .{
            .CAN_TREAT_AS_UINT = true,
            .UINT_SIZE_BITS = @intCast(@sizeOf(T) * 8),
            .UINT_SIZE_BYTES = @sizeOf(T),
            .UINT_VALUE_BITS = @intCast(INT.bits),
            .UINT_WIRE_BYTES = (INT.bits + 7) / 8,
            .UINT_ELEM_COUNT = 1,
        },
        .float => |FLT| .{
            .CAN_TREAT_AS_UINT = true,
            .UINT_SIZE_BITS = @intCast(@sizeOf(T) * 8),
            .UINT_SIZE_BYTES = @sizeOf(T),
            .UINT_VALUE_BITS = @intCast(FLT.bits),
            .UINT_WIRE_BYTES = (FLT.bits + 7) / 8,
            .UINT_ELEM_COUNT = 1,
        },
        .bool => .{
            .CAN_TREAT_AS_UINT = true,
            .UINT_SIZE_BITS = 8,
            .UINT_SIZE_BYTES = 1,
            .UINT_VALUE_BITS = 8,
            .UINT_WIRE_BYTES = 1,
            .UINT_ELEM_COUNT = 1,
        },
        .@"enum" => |ENM| typed_as_uint_info_leaf(ENM.tag_type),
        .@"struct" => |STRUCT| if (STRUCT.layout == .@"packed") typed_as_uint_info_leaf(STRUCT.backing_integer.?) else .{},
        .@"union" => |UNION| if (UNION.layout == .@"packed") typed_as_uint_info_leaf(UNION.backing_integer.?) else .{},
        .pointer => |PTR| .{
            .CAN_TREAT_AS_UINT = true,
            .UINT_SIZE_BITS = @intCast(@sizeOf(usize) * 8),
            .UINT_SIZE_BYTES = @sizeOf(usize),
            .UINT_VALUE_BITS = @intCast(@sizeOf(usize) * 8),
            .UINT_WIRE_BYTES = @sizeOf(usize),
            .UINT_ELEM_COUNT = if (PTR.size == .slice) 2 else 1,
        },
        else => .{},
    };
}

/// How one element of type `T` moves between memory and its canonical wire form for the
/// fixed-width (non-varint) encodings.
const TypedIoKind = enum {
    /// Whole in-memory storage bytes are the wire bytes: each leaf value fills its entire
    /// storage and needs no per-value validation on read. Plain (non-packed) structs and
    /// unions are raw storage copies as well.
    PLAIN_MEMCPY,
    /// The leaf value uses fewer bits than its in-memory storage (u12, u24, u129, f80,
    /// enum(u12), packed struct(u24), ...) and/or needs per-value validation (bools,
    /// exhaustive enums). The wire form uses exactly `ceil(value_bits/8)` bytes per leaf.
    /// Little-endian order carries the value in the low bits of the last wire byte,
    /// big-endian order carries it left-aligned in the first wire bytes. The unused bits
    /// above the value width must be zero when `ExtraReadSettings.strict_non_byte_width_ints`
    /// is set, and are truncated away otherwise; bool bytes are validated (or converted via
    /// `val > 0` when `ExtraReadSettings.strict_booleans` is false), and exhaustive enum
    /// tags are validated against the declared values.
    CANONICAL,
};

const TypedIoInfo = struct {
    kind: TypedIoKind,
    /// The scalar leaf type whose value repeats `elem_count` times inside one element of `T`.
    leaf: type,
    /// Number of leaf values inside one element of `T` (arrays and vectors flatten fully).
    elem_count: usize,
    /// Exact value bits carried by one leaf.
    value_bits: u16,
    /// Canonical wire bytes per leaf value.
    leaf_wire_bytes: usize,
    /// In-memory storage bytes per leaf value (also the stride between leaves).
    leaf_storage_bytes: usize,
    is_bool: bool,
    /// True when the leaf is an exhaustive enum that does not cover every bit pattern of its
    /// tag type, so decoded tags must be validated before constructing the enum value.
    enum_needs_validation: bool,
    /// Total canonical wire bytes for one element of `T`.
    wire_bytes: usize,
    /// True when reads must validate or convert each leaf value (bools and enums).
    needs_read_checks: bool,
    /// True for "narrow" types — leaf value width smaller than the in-memory storage width
    /// (u12, u24, u129, f80, enum(u12), packed struct(u24), ...) — where a storage copy
    /// would emit too many bytes plus undefined padding bits, so writes must mask each leaf
    /// value into its canonical wire form instead.
    needs_write_masking: bool,
};

fn scalar_leaf_type(comptime T: type) type {
    return switch (@typeInfo(T)) {
        .array => |ARR| scalar_leaf_type(ARR.child),
        .vector => |VEC| scalar_leaf_type(VEC.child),
        else => T,
    };
}

/// True when `E` is an exhaustive enum that does not declare every possible bit pattern of its
/// tag type, so some bit patterns cannot be converted into a valid enum value.
fn enum_needs_validation(comptime E: type) bool {
    const ENM = @typeInfo(E).@"enum";
    if (ENM.mode == .nonexhaustive) return false;
    const tag_bits: usize = @intCast(@typeInfo(ENM.tag_type).int.bits);
    if (tag_bits >= 64) return true;
    const total_patterns: usize = @as(usize, 1) << @intCast(tag_bits);
    return ENM.field_names.len != total_patterns;
}

fn typed_io_info(comptime T: type) TypedIoInfo {
    const AS_UINT: TypedAsUintInfo = comptime typed_as_uint_info(T);
    const LEAF = scalar_leaf_type(T);
    const leaf_storage_bits: usize = AS_UINT.UINT_SIZE_BITS;
    const is_bool = @typeInfo(LEAF) == .bool;
    const is_enum = @typeInfo(LEAF) == .@"enum";
    const needs_enum_validation = is_enum and comptime enum_needs_validation(LEAF);
    const narrow = AS_UINT.CAN_TREAT_AS_UINT and AS_UINT.UINT_VALUE_BITS != leaf_storage_bits;
    const kind: TypedIoKind = if (narrow or is_bool or needs_enum_validation) .CANONICAL else .PLAIN_MEMCPY;
    const leaf_wire: usize = if (kind == .CANONICAL) AS_UINT.UINT_WIRE_BYTES else AS_UINT.UINT_SIZE_BYTES;
    const elem_count = AS_UINT.UINT_ELEM_COUNT;
    return .{
        .kind = kind,
        .leaf = LEAF,
        .elem_count = elem_count,
        .value_bits = AS_UINT.UINT_VALUE_BITS,
        .leaf_wire_bytes = leaf_wire,
        .leaf_storage_bytes = AS_UINT.UINT_SIZE_BYTES,
        .is_bool = is_bool,
        .enum_needs_validation = needs_enum_validation,
        .wire_bytes = if (kind == .CANONICAL) leaf_wire * elem_count else @sizeOf(T),
        .needs_read_checks = kind == .CANONICAL,
        .needs_write_masking = narrow,
    };
}

/// Full-width scalar integers and floats can be byte-swapped in SIMD-sized groups. Narrow
/// values are excluded because their storage bytes are not their canonical wire bytes.
fn can_bulk_reverse_scalar(comptime T: type) bool {
    return switch (@typeInfo(T)) {
        .int => |info| info.bits >= 8 and @sizeOf(T) * 8 == info.bits,
        .float => |info| info.bits >= 16 and @sizeOf(T) * 8 == info.bits,
        .bool => @sizeOf(T) == 1,
        .@"enum" => blk: {
            const info = typed_as_uint_info(T);
            break :blk info.CAN_TREAT_AS_UINT and info.UINT_VALUE_BITS >= 8 and info.UINT_VALUE_BITS == @sizeOf(T) * 8;
        },
        else => false,
    };
}

fn ScalarStorageUint(comptime T: type) type {
    return switch (@typeInfo(T)) {
        .bool => u8,
        .int, .@"enum" => @Int(.unsigned, @sizeOf(T) * 8),
        else => @Int(.unsigned, @bitSizeOf(T)),
    };
}

fn ReverseScalarInfo(comptime T: type) type {
    const UInt = ScalarStorageUint(T);
    const SUGGESTED_LANES = std.simd.suggestVectorLength(UInt) orelse 1;
    return struct {
        const VecU = @Vector(SUGGESTED_LANES, UInt);
        const LANES = SUGGESTED_LANES;
    };
}

/// Small canonical values whose wire and storage strides match can be processed directly in
/// unsigned byte/word vectors. Wider narrow values require gather/pack shuffles instead.
fn can_chunk_canonical_scalar(comptime T: type) bool {
    const IO = typed_io_info(T);
    if (IO.kind != .CANONICAL or IO.elem_count != 1) return false;
    if (IO.leaf_wire_bytes != IO.leaf_storage_bytes or IO.leaf_wire_bytes > 2) return false;
    return switch (@typeInfo(T)) {
        .bool, .int, .@"enum" => true,
        else => false,
    };
}

fn can_chunk_narrow_write(comptime T: type) bool {
    return can_chunk_canonical_scalar(T) and typed_io_info(T).needs_write_masking;
}

fn canonical_needs_sign_extension(comptime T: type) bool {
    const IO = typed_io_info(T);
    if (IO.value_bits == IO.leaf_wire_bytes * 8) return false;
    return switch (@typeInfo(T)) {
        .int => |info| info.signedness == .signed,
        .@"enum" => |info| @typeInfo(info.tag_type).int.signedness == .signed,
        else => false,
    };
}

/// The unsigned integer type carrying exactly a leaf type's value bits.
fn LeafUint(comptime LEAF: type) type {
    const info: TypedAsUintInfo = comptime typed_as_uint_info(LEAF);
    return @Int(.unsigned, info.UINT_VALUE_BITS);
}

/// Reads a leaf value's exact value bits. Undefined storage padding bits of narrow types
/// never participate. The source may be unaligned (leaf values are walked through
/// `[*]align(1)` views of element storage).
inline fn leaf_as_uint(comptime LEAF: type, src: *align(1) const LEAF) LeafUint(LEAF) {
    return switch (@typeInfo(LEAF)) {
        .int => |INT| if (INT.signedness == .signed)
            @bitCast(src.*)
        else
            src.*,
        .float => @bitCast(src.*),
        .bool => @intFromBool(src.*),
        .@"enum" => |ENM| blk: {
            const backing: ENM.tag_type = @backingInt(src.*);
            break :blk if (@typeInfo(ENM.tag_type).int.signedness == .signed)
                @bitCast(backing)
            else
                @as(LeafUint(LEAF), backing);
        },
        .@"struct", .@"union" => @bitCast(src.*),
        else => @compileError("cannot convert type `" ++ @typeName(LEAF) ++ "` to an unsigned integer value"),
    };
}

/// Writes a leaf value from its exact value bits. Storage padding bits of narrow types are
/// left as-is (they are not part of the value). The destination may be unaligned (leaf
/// values are written through `[*]align(1)` views of element storage).
inline fn uint_as_leaf(comptime LEAF: type, raw: LeafUint(LEAF), dest: *align(1) LEAF) void {
    switch (@typeInfo(LEAF)) {
        .int => |INT| {
            if (INT.signedness == .signed) {
                dest.* = @bitCast(raw);
            } else {
                dest.* = raw;
            }
        },
        .float => dest.* = @bitCast(raw),
        .bool => dest.* = raw != 0,
        .@"enum" => dest.* = enum_from_uint(LEAF, raw),
        .@"struct", .@"union" => dest.* = @bitCast(raw),
        else => @compileError("cannot convert an unsigned integer value to type `" ++ @typeName(LEAF) ++ "`"),
    }
}

inline fn enum_from_uint(comptime E: type, raw: LeafUint(E)) E {
    const TAG = @typeInfo(E).@"enum".tag_type;
    if (@typeInfo(TAG).int.signedness == .signed) {
        return @fromBackingInt(@intCast(@as(TAG, @bitCast(raw))));
    }
    return @fromBackingInt(@intCast(@as(TAG, raw)));
}

/// True when `tag` (a leaf-uint view of an enum tag) matches one of `E`'s declared values.
fn is_valid_enum_tag(comptime E: type, tag: LeafUint(E)) bool {
    const ENM = @typeInfo(E).@"enum";
    const tag_val: ENM.tag_type = if (@typeInfo(ENM.tag_type).int.signedness == .signed)
        @bitCast(tag)
    else
        @as(ENM.tag_type, @intCast(tag));
    inline for (ENM.field_values) |fval| {
        const fv: ENM.tag_type = @intCast(fval);
        if (tag_val == fv) return true;
    }
    return false;
}

const EndianAlias = enum(std.meta.Tag(std.lang.Endian)) {
    little = @backingInt(Endian.little),
    big = @backingInt(Endian.big),

    pub const native: EndianAlias = @fromBackingInt(@backingInt(Endian.native));
    pub const foreign: EndianAlias = @fromBackingInt(@backingInt(Endian.foreign));
    pub const BE: EndianAlias = @fromBackingInt(@backingInt(Endian.big));
    pub const LE: EndianAlias = @fromBackingInt(@backingInt(Endian.little));
    pub const BIG_ENDIAN: EndianAlias = @fromBackingInt(@backingInt(Endian.big));
    pub const LITTLE_ENDIAN: EndianAlias = @fromBackingInt(@backingInt(Endian.little));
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

pub const OpEncodingSkip = enum(u8) {
    STATIC_LEN,
    VARINT,

    pub fn ENCODE(comptime self: OpEncodingSkip) OpEncoding {
        return if (comptime self == .VARINT) OpEncoding.VARINT else OpEncoding.NATIVE_ENDIAN;
    }
};

/// The single encoding selection used by every typed helper method (`read_type`, `write_n_types`,
/// `peek_type`, `set_type`, etc.), by `read_op`/`write_op`, and by the Serializer conveniences
/// built on top of them. `LITTLE_ENDIAN`/`BIG_ENDIAN` select fixed-width byte order, while
/// `VARINT`/`VARINT_ZIGZAG` select the variable-length encoding: least-significant 7-bit group
/// first with a continuation bit on every group but the last (the same group order as ULEB128),
/// generalized to element types of ANY bit width — integer, float, bool, enum, packed
/// struct/union, and pointer (including slice) — with the maximum encoded byte count determined
/// by the input type as `ceil(value_bits / 7)`.
pub const OpEncoding = enum(u8) {
    LITTLE_ENDIAN = 0,
    BIG_ENDIAN = 1,
    VARINT = 2,
    VARINT_ZIGZAG = 3,

    pub const NATIVE_ENDIAN: OpEncoding = if (Endian.native == .little) OpEncoding.LITTLE_ENDIAN else OpEncoding.BIG_ENDIAN;
    pub const FOREIGN_ENDIAN: OpEncoding = if (Endian.native == .little) OpEncoding.BIG_ENDIAN else OpEncoding.LITTLE_ENDIAN;
    pub const BE: OpEncoding = OpEncoding.BIG_ENDIAN;
    pub const LE: OpEncoding = OpEncoding.LITTLE_ENDIAN;
    pub const NE: OpEncoding = OpEncoding.NATIVE_ENDIAN;
    pub const FE: OpEncoding = OpEncoding.FOREIGN_ENDIAN;
    pub const CANONICAL: OpEncoding = OpEncoding.LITTLE_ENDIAN;
    pub const NATIVE: OpEncoding = OpEncoding.NATIVE_ENDIAN;
    pub const FOREIGN: OpEncoding = OpEncoding.FOREIGN_ENDIAN;
    pub const LITTLE: OpEncoding = OpEncoding.LITTLE_ENDIAN;
    pub const BIG: OpEncoding = OpEncoding.BIG_ENDIAN;
    pub const ZIGZAG: OpEncoding = OpEncoding.VARINT_ZIGZAG;

    pub const LITTLE_ENDIAN_BYTE_ORDER: OpEncoding = OpEncoding.LITTLE_ENDIAN;
    pub const BIG_ENDIAN_BYTE_ORDER: OpEncoding = OpEncoding.BIG_ENDIAN;
    pub const VARINT_ENCODING: OpEncoding = OpEncoding.VARINT;
    pub const VARINT_ZIGZAG_ENCODING: OpEncoding = OpEncoding.VARINT_ZIGZAG;
    pub const little_endian_byte_order: OpEncoding = OpEncoding.LITTLE_ENDIAN_BYTE_ORDER;
    pub const big_endian_byte_order: OpEncoding = OpEncoding.BIG_ENDIAN_BYTE_ORDER;
    pub const native_endian_byte_order: OpEncoding = if (Endian.native == .little) OpEncoding.LITTLE_ENDIAN_BYTE_ORDER else OpEncoding.BIG_ENDIAN_BYTE_ORDER;
    pub const foreign_endian_byte_order: OpEncoding = if (Endian.foreign == .little) OpEncoding.LITTLE_ENDIAN_BYTE_ORDER else OpEncoding.BIG_ENDIAN_BYTE_ORDER;
    pub const varint_encoding: OpEncoding = OpEncoding.VARINT_ENCODING;
    pub const varint_zigzag_encoding: OpEncoding = OpEncoding.VARINT_ZIGZAG_ENCODING;

    pub inline fn is_varint(comptime self: OpEncoding) bool {
        return switch (comptime self) {
            .VARINT, .VARINT_ZIGZAG => true,
            else => false,
        };
    }
    /// The fixed byte order for a non-varint encoding.
    pub inline fn endian_alias(comptime self: OpEncoding) EndianAlias {
        return switch (comptime self) {
            .LITTLE_ENDIAN => EndianAlias.little,
            .BIG_ENDIAN => EndianAlias.big,
            else => @compileError("encoding `" ++ @tagName(self) ++ "` is a varint encoding and has no fixed byte order"),
        };
    }
    /// The varint mode for a varint encoding.
    pub inline fn varint_mode(comptime self: OpEncoding) ReadVarintMode {
        return switch (comptime self) {
            .VARINT => .VARINT,
            .VARINT_ZIGZAG => .VARINT_ZIGZAG,
            else => @compileError("encoding `" ++ @tagName(self) ++ "` is a fixed byte-order encoding and has no varint mode"),
        };
    }
};

/// Extra comptime settings for read operations. The typed helper methods use the lenient
/// defaults, and callers that need other settings dispatch directly to `read_op`.
/// The default value is the lenient configuration.
pub const ExtraReadSettings = struct {
    /// When true, a byte decoded as a `bool` element MUST be exactly 0 or 1, or the read
    /// returns `Error.BYTE_READER_INVALID_BOOL_VALUE`. When false, any byte is converted to
    /// a boolean via `byte > 0`.
    strict_booleans: bool = false,
    /// When true, varint elements MUST use a minimal (non-overlong) encoding and MUST NOT set
    /// any bits beyond the target type's value width; violations return
    /// `Error.BYTE_READER_OVERLONG_VARINT` or `Error.BYTE_READER_VARINT_TOO_LARGE_FOR_TARGET_TYPE`.
    /// When false, bits beyond the target width are ignored (the decoded value is truncated to
    /// the target width) and overlong encodings are allowed.
    strict_varints: bool = false,
    /// When true, fixed-width (little/big endian) encoded values of types whose bit width is
    /// not a multiple of 8 (u3, u21, u129, enum(u12), packed struct(u20), ...) MUST keep the
    /// unused bits above the type's value width in their last wire byte zero, or the read
    /// returns `Error.BYTE_READER_NON_CANONICAL_PADDING_BITS`. When false, those unused bits
    /// can be anything: they are ignored and the decoded value is truncated to the type's
    /// value width, so no integer overflow can occur. Types whose wire bytes are fully
    /// consumed (u24 uses exactly 3 bytes, f80 exactly 10) have no unused wire bits and are
    /// unaffected by this setting.
    strict_non_byte_width_ints: bool = false,
    /// When true, the operation TRUSTS that its start and end positions are always valid, for
    /// skipping limit checks in a trusted hot serialization loop with guaranteed conditions.
    /// Every check that would return an error for a start position before the data start /
    /// lower limit / write cursor, or an end position beyond the data end / upper limit /
    /// write cursor (including a count or computed end position that overflows the index
    /// type), is replaced with an assertion that the violation does not occur. Every branch
    /// that would clamp a position back into range (clamped `OpLocation`s and silent
    /// re-clamps against limits) is replaced with an assertion that clamping is not needed.
    /// A violated guarantee trips the assertion instead of returning an error (and is
    /// unchecked undefined behavior in release-fast/release-small builds). The partial
    /// semantics of `.UP_TO` and `.UNTIL_*` quantities (stopping early at the available
    /// data, limits, or delimiters) are unaffected.
    op_never_clamps_or_exceeds_limits: bool = false,
    /// When true, the source stream is trusted to always provide the full number of bytes an
    /// operation requires. Only meaningful in `.READER_WITH_SOURCE_STREAM` mode for ops that
    /// stream in extra data; using it anywhere else is a compile error. Both the stream
    /// read-error check and the short-fill check after every bounded fill are replaced with a
    /// single assertion that the stream provided all needed bytes. Unbounded
    /// `.UNTIL_END_OF_DATA` fills are unaffected, since reaching the end of the stream is
    /// their purpose.
    read_never_exhausts_stream: bool = false,

    pub inline fn need_strict_booleans(comptime self: ExtraReadSettings, comptime FORCE: bool) bool {
        return FORCE or self.strict_booleans;
    }
    pub inline fn need_strict_varints(comptime self: ExtraReadSettings, comptime FORCE: bool) bool {
        return FORCE or self.strict_varints;
    }
    pub inline fn need_strict_non_byte_width_ints(comptime self: ExtraReadSettings, comptime FORCE: bool) bool {
        return FORCE or self.strict_non_byte_width_ints;
    }
};

/// Extra comptime settings for write operations. These settings mark trusted
/// conditions that let hot serialization loops skip validity checks.
pub const ExtraWriteSettings = struct {
    /// When true, the operation TRUSTS that its start and end positions are always valid, for
    /// skipping limit checks in a trusted hot serialization loop with guaranteed conditions.
    /// Every check that would return an error for a start position before the data start /
    /// lower limit / read cursor, or an end position beyond the buffer capacity / upper
    /// limit / read cursor (including a count or computed end position that overflows the
    /// index type), is replaced with an assertion that the violation does not occur. Every
    /// branch that would clamp a position back into range (clamped `OpLocation`s and silent
    /// re-clamps against limits) is replaced with an assertion that clamping is not needed.
    /// A violated guarantee trips the assertion instead of returning an error (and is
    /// unchecked undefined behavior in release-fast/release-small builds). The partial
    /// semantics of `.UP_TO` and `.UNTIL_*` quantities (stopping early at the available
    /// space, limits, or read position) are unaffected.
    op_never_clamps_or_exceeds_limits: bool = false,
    /// When true, allocations that grow the backing list for writes are trusted to always
    /// succeed in reserving the needed number of bytes. Only meaningful in grow-capable
    /// writer modes (`.WRITER_WITH_GROW_ALLOCATOR`/`.READER_WRITER_WITH_GROW_ALLOCATOR`) for
    /// ops that grow the buffer; using it anywhere else is a compile error. The growth call
    /// uses the error-returning list growth API and its failure branch is replaced with an
    /// assertion that the allocation did not fail.
    buffer_growth_never_fails: bool = false,
};

pub const ReadOpUsage = enum {
    COPY,
    IGNORE,
    VIEW,

    pub const copy = ReadOpUsage.COPY;
    pub const ignore = ReadOpUsage.IGNORE;
    pub const view = ReadOpUsage.VIEW;
};

pub const WriteOpUsage = enum {
    COPY,
    IGNORE,
    VIEW,

    pub const copy = WriteOpUsage.COPY;
    pub const ignore = WriteOpUsage.IGNORE;
    pub const view = WriteOpUsage.VIEW;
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

pub const WriteExtentTracker = enum {
    NO_WRITE_EXTENT_TRACKER,
    /// Tracks the greatest end position of copy/set writes. Seeks, skips, and views do not
    /// advance this extent; call `mark_written` after filling a write view.
    TRACK_HIGHEST_WRITTEN,
    /// Tracks the greatest position reached by a write, skip, view, or write-cursor seek.
    TRACK_HIGHEST_SEEKED_OR_WRITTEN,
};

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
    INCLUDE_LOWER_LIMIT: bool = false,
    /// If `true`, the ByteReaderWriter contains an additional upper-limit position, above which no operations can access for either reads or writes.
    /// This limit is separate from any other limits such as the write position (in some modes) or end of data,
    ///  and instead represents an upper bound of a slice of a reader-writer
    INCLUDE_UPPER_LIMIT: bool = false,
    /// If not set to `NO_WRITE_EXTENT_TRACKER`, the ByteReaderWriter will always track the highest
    /// offset that data was written to, and in `TRACK_HIGHEST_SEEKED_OR_WRITTEN` mode, also the highest point
    /// ever seeked to. This is useful when defering serializaion to some external function and there is no hard guarantee that
    /// the write position at the end of the function will actually be the end of the data it wrote.
    INCLUDE_WRITE_EXTENT_TRACKER: WriteExtentTracker = .NO_WRITE_EXTENT_TRACKER,
    /// If set to `true`, this overrides the `ExtraReadSettings.strict_booleans`, `ExtraReadSettings.strict_varints`, and `ExtraReadSettings.strict_non_byte_width_ints`
    /// to be interpreted as `true`. This is required for Serializers in AEAD and HMAC modes.
    FORCE_STRICT_READS: bool = false,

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
};

fn raw_byte_reader_writer_type(comptime LIST_DEF: ListDef, comptime RW_DEF: ReaderWriterDef) type {
    return ByteReaderWriter(LIST_DEF, RW_DEF);
}

pub const SerializerDef = struct {
    LIST_DEF: ListDef,
    RW_DEF: ReaderWriterDef,
    TEMP_ALLOC_SOURCE: AllocSource,

    pub fn ByteReaderWriter(comptime self: @This()) type {
        return raw_byte_reader_writer_type(self.LIST_DEF, self.RW_DEF);
    }

    pub fn Serializer(comptime self: @This()) type {
        return Serial.Serializer(self);
    }

    pub fn with_temp_alloc_source(comptime self: @This(), comptime temp_alloc_source: AllocSource) SerializerDef {
        return .{
            .LIST_DEF = self.LIST_DEF,
            .RW_DEF = self.RW_DEF,
            .TEMP_ALLOC_SOURCE = temp_alloc_source,
        };
    }

    pub fn with_alloc_source(comptime self: @This(), comptime alloc_source: AllocSource) DeserializerDef {
        return .{
            .LIST_DEF = self.LIST_DEF,
            .RW_DEF = self.RW_DEF,
            .ALLOC_SOURCE = alloc_source,
            .TEMP_ALLOC_SOURCE = self.TEMP_ALLOC_SOURCE,
        };
    }
};

pub const DeserializerDef = struct {
    LIST_DEF: ListDef,
    RW_DEF: ReaderWriterDef,
    ALLOC_SOURCE: AllocSource,
    TEMP_ALLOC_SOURCE: AllocSource,

    pub fn asSerializerDef(comptime self: @This()) SerializerDef {
        return .{
            .LIST_DEF = self.LIST_DEF,
            .RW_DEF = self.RW_DEF,
            .TEMP_ALLOC_SOURCE = self.TEMP_ALLOC_SOURCE,
        };
    }

    pub fn ByteReaderWriter(comptime self: @This()) type {
        return raw_byte_reader_writer_type(self.LIST_DEF, self.RW_DEF);
    }

    pub fn Serializer(comptime self: @This()) type {
        return Serial.Serializer(self.asSerializerDef());
    }

    pub fn Deserializer(comptime self: @This()) type {
        return Serial.Deserializer(self);
    }

    pub fn VersionMigration(comptime self: @This()) type {
        return Serial.VersionMigration(self);
    }

    pub fn with_temp_alloc_source(comptime self: @This(), comptime temp_alloc_source: AllocSource) DeserializerDef {
        return .{
            .LIST_DEF = self.LIST_DEF,
            .RW_DEF = self.RW_DEF,
            .ALLOC_SOURCE = self.ALLOC_SOURCE,
            .TEMP_ALLOC_SOURCE = temp_alloc_source,
        };
    }

    pub fn with_alloc_source(comptime self: @This(), comptime alloc_source: AllocSource) DeserializerDef {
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
    ct_assert_with_reason(LIST_DEF.OWNERSHIP == .OWNED_ALLOCATED or (RW_DEF.MODE != .READER_WITH_SOURCE_STREAM and RW_DEF.MODE != .READER_WRITER_WITH_GROW_ALLOCATOR and RW_DEF.MODE != .WRITER_WITH_GROW_ALLOCATOR), @src(), "cannot use a mode that grows the backing list when the backing list is not `.OWNED_ALLOCATED`, got mode `{s}` with ownership `{s}`", .{ @tagName(RW_DEF.MODE), @tagName(LIST_DEF.OWNERSHIP) });
    ct_assert_with_reason((RW_DEF.MODE != .READER_WRITER_FIXED and RW_DEF.MODE != .READER_WRITER_WITH_GROW_ALLOCATOR and RW_DEF.MODE != .WRITER_FIXED and RW_DEF.MODE != .WRITER_WITH_GROW_ALLOCATOR) or (LIST_DEF.OWNERSHIP != .REFERENCED_IMMUTABLE), @src(), "cannot use a mode that writes to the list when the backing list is `.REFERENCED_IMMUTABLE`, got mode `{s}`", .{@tagName(RW_DEF.MODE)});
    if (comptime RW_DEF.INDEX_TYPE_OVERRIDE) |IDX_OVER| ct_assert_with_reason(Type.type_is_unsigned_int(IDX_OVER), @src(), "override index type MUST be an unsigned integer type, got type `{s}`", .{@typeName(IDX_OVER)});
    return struct {
        const Self = @This();
        pub const List = ListSlice(LIST_DEF);
        pub const LIDX = LIST_DEF.IDX;
        pub const IDX = if (RW_DEF.INDEX_TYPE_OVERRIDE) |IDX_OVR| IDX_OVR else LIST_DEF.IDX;
        pub const SIDX = @Int(.signed, @min(@bitSizeOf(IDX) + 1, @bitSizeOf(usize)));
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
        const HAS_LOWER_LIMIT = RW_DEF.INCLUDE_LOWER_LIMIT;
        const HAS_UPPER_LIMIT = RW_DEF.INCLUDE_UPPER_LIMIT;
        const INCLUDE_WRITE_EXTENT_TRACKER = RW_DEF.INCLUDE_WRITE_EXTENT_TRACKER;
        const TRACK_WRITE_EXTENT = RW_DEF.INCLUDE_WRITE_EXTENT_TRACKER != .NO_WRITE_EXTENT_TRACKER;
        const FORCE_STRICT_READS = RW_DEF.FORCE_STRICT_READS;
        const FILL_NEWLY_ALLOCATED_BYTES = RW_DEF.FILL_NEWLY_ALLOCATED_BYTES;
        const PassedAlloc = if (CAN_GROW) List.Alloc.PassedAlloc else void;
        const PASSED_ALLOC_NIL: PassedAlloc = if (CAN_GROW) List.Alloc.NilPassedAlloc else {};

        pub fn SERIALIZER_DEF(comptime temp_alloc_source: AllocSource) SerializerDef {
            return .{
                .LIST_DEF = LIST_DEF,
                .RW_DEF = RW_DEF,
                .TEMP_ALLOC_SOURCE = temp_alloc_source,
            };
        }
        pub const LIST_SLICE_DEF: ListDef = LIST_DEF;
        pub const DefExtraReadSettings = ExtraReadSettings;
        pub const DefExtraWriteSettings = ExtraWriteSettings;
        pub const DefSeekClamp = SeekClamp;
        pub const DefSeekOrigin = SeekOrigin;
        pub const DefReadOpUsage = ReadOpUsage;
        pub const DefWriteOpUsage = WriteOpUsage;
        pub const DefOpElem = OpElem;
        pub const DefReadOpQuantity = ReadOpQuantity;
        pub const DefWriteOpQuantity = WriteOpQuantity;
        pub const DefOpLocation = OpLocation;
        pub const DefOpEncoding = OpEncoding;
        pub const DefOpEncodingSkip = OpEncodingSkip;
        pub const DefReadOpAdvance = ReadOpAdvance;
        pub const DefWriteOpAdvance = WriteOpAdvance;
        pub const DefReadOpStreamIn = ReadOpStreamIn(HAS_SOURCE_STREAM);
        pub const DefWriteOpGrow = WriteOpGrow(CAN_GROW);
        pub const DefReadOpDelimOrCount = ReadOpDelimOrCount;
        pub const DefWriteOpCountOrVoid = WriteOpCountOrVoid;
        pub const DefOpOffset = OpOffset;

        pub fn Serializer(comptime TEMP_ALLOC_SOURCE: AllocSource) type {
            return Serial.Serializer(SERIALIZER_DEF(TEMP_ALLOC_SOURCE));
        }

        pub fn DESERIALIZER_DEF(comptime alloc_source: AllocSource, comptime temp_alloc_source: AllocSource) DeserializerDef {
            return SERIALIZER_DEF(temp_alloc_source).with_alloc_source(alloc_source);
        }

        pub fn Deserializer(comptime ALLOC_SOURCE: AllocSource, comptime TEMP_ALLOC_SOURCE: AllocSource) type {
            return Serial.Deserializer(SERIALIZER_DEF(TEMP_ALLOC_SOURCE).with_alloc_source(ALLOC_SOURCE));
        }

        /// The backing data itself.
        list: if (List.IS_REFERENCE) List else *List,
        /// Absolute position that the local read/write position are offset from.
        /// Acts as an absolute marker into the original data, regardless of streaming,
        /// read-discard mode, or lower/upper limits over slices of the original data.
        absolute_base_pos: IDX = 0,
        /// If present, this is an inclusive local lower limit position for operating on a constrained
        /// slice of bytes. No operation can read or write any bytes below this local position.
        /// Limits are in the same local coordinate space as `local_read_pos`/`local_write_pos`
        /// (adjusted by `READS_REMOVE_BYTES_FROM_START_OF_LIST` as the absolute base advances).
        /// Serializer custom-codec invocations snapshot and restore this value automatically.
        /// Manual scoped changes can use `snapshot_limits`/`restore_limits` directly.
        lower_limit: if (HAS_LOWER_LIMIT) IDX else void = if (HAS_LOWER_LIMIT) 0 else {},
        /// If present, this is an exclusive local upper limit position for operating on a constrained
        /// slice of bytes. No operation can read or write any bytes at or above this local position.
        /// Serializer custom-codec invocations snapshot and restore this value automatically.
        /// Manual scoped changes can use `snapshot_limits`/`restore_limits` directly.
        upper_limit: if (HAS_UPPER_LIMIT) IDX else void = if (HAS_UPPER_LIMIT) math.maxInt(IDX) else {},
        /// Local read position relative to the List/Slice index 0 (this may not be relative to the
        /// actual start of the original data if using mode `.READS_REMOVE_BYTES_FROM_START_OF_LIST`)
        local_read_pos: if (READ) IDX else void = if (READ) 0 else {},
        /// Local write position relative to the List/Slice index 0 (this may not be relative to the
        /// actual start of the original data if using mode `.READS_REMOVE_BYTES_FROM_START_OF_LIST`)
        local_write_pos: if (WRITE) IDX else void = if (WRITE) 0 else {},
        /// When a mode tracks the write extents, this value represents either the highest location ever written to,
        /// or the highest location written OR seeked to, depending on mode.
        write_extent: if (TRACK_WRITE_EXTENT) IDX else void = if (TRACK_WRITE_EXTENT) 0 else {},
        /// The 'passed allocator' type needed by the ListSlice, if any. It is cached here for ergonomics,
        /// the user must be aware of what methods may grow the list and allocate.
        passed_alloc: PassedAlloc = PASSED_ALLOC_NIL,
        /// If in `.READER_WITH_SOURCE_STREAM` mode, this is the source std.Io.Reader
        /// that will be drawn from to fill the list with more data if there is not enough to read from.
        source_stream: SourceStream = SOURCE_STREAM_NIL,
        /// Info about any error that occured during the previous operation. It gets reset at the
        /// beginning of each new operation, but is safe to copy.
        err_info: ?ErrorInfo = null,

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
            /// Local lower limit of accessible positions (inclusive). Only used when `HAS_LOWER_LIMIT` is true.
            lower_limit: IDX = 0,
            /// Local upper limit (exclusive) of accessible positions. Only used when `HAS_UPPER_LIMIT` is true.
            upper_limit: IDX = math.maxInt(IDX),
        };

        /// Snapshot of the runtime lower/upper limit fields. Restoring a snapshot restores the
        /// exact previous limits, including on error paths via `defer`.
        pub const LimitSnapshot = struct {
            lower_limit: if (HAS_LOWER_LIMIT) IDX else void,
            upper_limit: if (HAS_UPPER_LIMIT) IDX else void,
        };

        /// Captures the current runtime limits. Lower limits are inclusive and upper limits are
        /// exclusive, both in the local coordinate space of this ByteReaderWriter.
        pub inline fn snapshot_limits(self: *const Self) LimitSnapshot {
            var snap: LimitSnapshot = undefined;
            if (comptime HAS_LOWER_LIMIT) snap.lower_limit = self.lower_limit;
            if (comptime HAS_UPPER_LIMIT) snap.upper_limit = self.upper_limit;
            return snap;
        }

        /// Restores a previously captured limit snapshot exactly.
        pub inline fn restore_limits(self: *Self, snap: LimitSnapshot) void {
            if (comptime HAS_LOWER_LIMIT) self.lower_limit = snap.lower_limit;
            if (comptime HAS_UPPER_LIMIT) self.upper_limit = snap.upper_limit;
        }

        pub const ErrSavedBytes = struct {
            bytes: [ERR_SAVED_BYTES]u8 = @splat(0),
            len: usize = 0,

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

                const l1 = if (comptime SECOND_SLICE) @min(src[1].len, ERR_SAVED_BYTES) else 0;
                const lim_l2: usize = ERR_SAVED_BYTES - l1;
                const l2: usize = @min(src[0].len, lim_l2);
                last.len = l1 + l2;
                if (comptime SECOND_SLICE) {
                    if (l1 > 0) {
                        @memcpy(last.bytes[l2..last.len], src[1][(src[1].len - l1)..src[1].len]);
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

        pub const ErrInfoExtraOverlongVarint = struct {
            current_abs_read_pos: IDX,
            current_read_pos: IDX,
            requested_read_pos: IDX,
            read_pos_of_bad_elem: IDX,
            elem_idx_of_bad_elem: IDX,
            found_varint_bytes: IDX,
            minimal_varint_bytes: IDX,
        };

        /// Diagnostics for a wire byte (or decoded byte of a value) that breaks the canonical
        /// value encoding rules for bools, exhaustive enums, or padding bits of fixed-width
        /// types whose value width is not a multiple of 8.
        pub const ErrInfoExtraNonCanonicalValue = struct {
            current_abs_read_pos: IDX,
            current_read_pos: IDX,
            requested_read_pos: IDX,
            read_pos_of_bad_elem: IDX,
            elem_idx_of_bad_elem: IDX,
            /// For bool errors: the byte that was neither 0 nor 1.
            /// For padding errors: the last wire byte, whose bits above `value_bits_in_found_byte` must be zero.
            /// For enum errors: the lowest byte of the invalid tag value.
            found_byte: u8,
            /// How many low bits of `found_byte` belong to the value. Bits above it must be zero.
            value_bits_in_found_byte: u8,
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
            OVERLONG_VARINT: ErrInfoExtraOverlongVarint,
            INVALID_BOOL_VALUE: ErrInfoExtraNonCanonicalValue,
            INVALID_ENUM_VALUE: ErrInfoExtraNonCanonicalValue,
            NON_CANONICAL_PADDING_BITS: ErrInfoExtraNonCanonicalValue,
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
            pub inline fn overlong_varint(info: ErrInfoExtraOverlongVarint) ErrInfoExtra {
                return ErrInfoExtra{ .OVERLONG_VARINT = info };
            }
            pub inline fn invalid_bool_value(info: ErrInfoExtraNonCanonicalValue) ErrInfoExtra {
                return ErrInfoExtra{ .INVALID_BOOL_VALUE = info };
            }
            pub inline fn invalid_enum_value(info: ErrInfoExtraNonCanonicalValue) ErrInfoExtra {
                return ErrInfoExtra{ .INVALID_ENUM_VALUE = info };
            }
            pub inline fn non_canonical_padding_bits(info: ErrInfoExtraNonCanonicalValue) ErrInfoExtra {
                return ErrInfoExtra{ .NON_CANONICAL_PADDING_BITS = info };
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
        ///
        /// `mode`/`mode_init` select plain, HMAC (`HMAC`/`HMAC_CUSTOM`), or AEAD
        /// (`AEAD`/`AEAD_CUSTOM`) root framing. Protected modes require a contiguous mutable
        /// configuration as checked at compile time; see `ListSlice_Serializer.zig`.
        ///
        /// `versioning` (`VersioningMode`) is out-of-band with `mode` and the root type. With
        /// `.USE_VERSIONING` the root type must declare a complete `SERIAL` version chain
        /// (`VERSION`, `PREV_VER`, `NEXT_VER`, `upgrade_from_prev`, `downgrade_to_prev`) and a
        /// four-byte little-endian version prefix is written at the start of the payload. In
        /// protected modes the prefix is included in the payload length and HMAC/AEAD coverage.
        /// No negotiation or fallback exists.
        pub fn serialize(
            self: *Self,
            value: anytype,
            comptime mode: SerialMode,
            mode_init: SerialModeInit(mode, .SERIALIZE),
            comptime versioning: VersioningMode,
            options: SerializeOptions,
            comptime TEMP_ALLOC_SOURCE: AllocSource,
            temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE),
            passed_temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE).PassedAlloc,
        ) anyerror!void {
            if (comptime !WRITE) @compileError("serialize requires a ByteReaderWriter mode with write support");
            try Serial.serialize_root_object(SERIALIZER_DEF(TEMP_ALLOC_SOURCE), self, value, mode, mode_init, versioning, options, TEMP_ALLOC_SOURCE, temp_alloc, passed_temp_alloc);
        }

        /// Deserializes directly into `dest` (a pointer to the destination value) so object and
        /// root addresses stay stable for self-referential pointers. Default pointer/slice
        /// allocations use `data_alloc` with `passed_data_alloc`; internal traversal tables use
        /// `temp_alloc` with `passed_temp_alloc`. On error all context-tracked allocations are
        /// freed. On success, ownership of decoded allocations is left to the caller.
        ///
        /// `mode`/`mode_init` must match the framing used during serialization. HMAC/AEAD modes
        /// verify/decrypt before invoking the root codec and advance the read position past the
        /// complete frame only on success. On codec error the read position is restored to the
        /// frame start and all context-tracked allocations are rolled back.
        ///
        /// `versioning` (`VersioningMode`) is out-of-band with `mode` and the root type. With
        /// `.USE_VERSIONING` the payload's four-byte little-endian version prefix is read after
        /// authentication/decryption: an exact match decodes directly into `dest`, otherwise the
        /// matching declared type is decoded into scratch and migrated one adjacent edge at a
        /// time. The returned `DeserializeResult(.USE_VERSIONING)` (source and target versions)
        /// is valid only on success. With `.NO_VERSIONING`, deserialization returns `void`.
        pub fn deserialize(
            self: *Self,
            dest: anytype,
            comptime mode: SerialMode,
            mode_init: SerialModeInit(mode, .DESERIALIZE),
            comptime versioning: VersioningMode,
            options: DeserializeOptions,
            comptime DATA_ALLOC_SOURCE: AllocSource,
            data_alloc: AllocAdapter(DATA_ALLOC_SOURCE),
            passed_data_alloc: AllocAdapter(DATA_ALLOC_SOURCE).PassedAlloc,
            comptime TEMP_ALLOC_SOURCE: AllocSource,
            temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE),
            passed_temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE).PassedAlloc,
        ) anyerror!Serial.DeserializeResult(versioning) {
            if (comptime !READ) @compileError("deserialize requires a ByteReaderWriter mode with read support");
            return try Serial.deserialize_root_object(SERIALIZER_DEF(TEMP_ALLOC_SOURCE), self, dest, mode, mode_init, versioning, options, DATA_ALLOC_SOURCE, data_alloc, passed_data_alloc, TEMP_ALLOC_SOURCE, temp_alloc, passed_temp_alloc);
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

        pub const ByteView = if (List.IS_MUTABLE) (if (SECOND_SLICE) [2][]u8 else []u8) else (if (SECOND_SLICE) [2][]const u8 else []const u8);
        /// A view of elements of type `T` directly over the byte buffer. The elements are only
        /// guaranteed to be aligned to 1 byte, not to `@alignOf(T)`.
        pub fn ElemViewContig(comptime T: type) type {
            return if (List.IS_MUTABLE) []align(1) T else []align(1) const T;
        }
        pub fn ElemViewContigOrByteView(comptime T: type, comptime ENCODE: OpEncodingSkip) type {
            return switch (comptime ENCODE) {
                .STATIC_LEN => ElemViewContig(T),
                .VARINT => ByteView,
            };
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
            if (comptime List.IS_REFERENCE) return .new_count(0);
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

        /// Ensures that at least `local_end` bytes are present in the list without moving the read
        /// cursor. In source-stream modes this performs a bounded fill from the source, capped by
        /// the active upper limit; otherwise it returns `BYTE_READER_OUT_OF_DATA` if the list is
        /// shorter than `local_end`.
        pub fn bounded_fill_read_to(self: *Self, local_end: IDX) anyerror!void {
            assert_read(@src());
            if (comptime HAS_UPPER_LIMIT) {
                if (local_end > self.upper_limit) return Error.BYTE_READER_READ_BEYOND_UPPER_LIMIT;
            }
            const len_now: IDX = @intCast(self.list.get_len());
            if (len_now >= local_end) return;
            const need: IDX = local_end - len_now;
            if (comptime HAS_SOURCE_STREAM) {
                const fill_result = self.fill_from_stream_bounded(need);
                if (fill_result.err) |e| return e;
                if (fill_result.count < need) return Error.BYTE_READER_OUT_OF_DATA;
                return;
            }
            return Error.BYTE_READER_OUT_OF_DATA;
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
                        .LITTLE_ENDIAN, .BIG_ENDIAN => if (comptime @sizeOf(T) == 1) BytesElementsElemViewSplit(T) else BytesElementsElemViewContig(T),
                        .VARINT, .VARINT_ZIGZAG => BytesElementsByteView,
                    },
                },
            };
        }
        pub inline fn WriteOpResult(comptime USAGE: WriteOpUsage, comptime ELEM: OpElem, comptime ENC: OpEncoding) type {
            return switch (comptime USAGE) {
                .COPY, .IGNORE => BytesElements,
                .VIEW => switch (comptime ELEM) {
                    .BYTES => BytesElementsByteView,
                    .TYPES => |T| switch (comptime ENC) {
                        .LITTLE_ENDIAN, .BIG_ENDIAN => if (comptime @sizeOf(T) == 1) BytesElementsElemViewSplit(T) else BytesElementsElemViewContig(T),
                        .VARINT, .VARINT_ZIGZAG => BytesElementsByteView,
                    },
                },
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
                overlong_varint: ErrInfoExtraOverlongVarint,
                invalid_bool: ErrInfoExtraNonCanonicalValue,
                invalid_enum: ErrInfoExtraNonCanonicalValue,
                non_canonical_padding: ErrInfoExtraNonCanonicalValue,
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

        /// Loads one fixed-width element of type `T` at `start_pos` encoded with the absolute
        /// wire byte order `WIRE_ENDIAN` (`.little` means little-endian wire bytes on every
        /// host, NOT the host-relative copy order). `PLAIN_MEMCPY` kinds copy the whole
        /// storage bytes verbatim, deriving the host-relative copy/reversal order from
        /// `WIRE_ENDIAN`; `CANONICAL` kinds assemble each leaf from its exact value bits.
        /// Non-byte-width padding bits, bool bytes, and varint encodings follow the
        /// strictness selected by `EXTRA` (padding bits are rejected when
        /// `strict_non_byte_width_ints` is set and truncated away otherwise); exhaustive enum
        /// tags are always validated.
        fn load_static_value_at(self: *Self, comptime T: type, start_pos: IDX, comptime WIRE_ENDIAN: EndianAlias, comptime STREAM_IN: bool, comptime EXTRA: ExtraReadSettings) ReadValueOutcome(T) {
            const IO: TypedIoInfo = comptime typed_io_info(T);
            const WIRE: IDX = @intCast(IO.wire_bytes);
            if (comptime HAS_UPPER_LIMIT) {
                if (start_pos > self.upper_limit or WIRE > self.upper_limit - start_pos) return .{ .out_of_limit = {} };
            }
            const len_now: IDX = @intCast(self.list.get_len());
            const available: IDX = if (start_pos < len_now) len_now - start_pos else 0;
            if (available < WIRE) {
                if (comptime HAS_SOURCE_STREAM and STREAM_IN) {
                    const need = WIRE - available;
                    const fill_result = self.fill_from_stream_bounded(need);
                    if (comptime EXTRA.read_never_exhausts_stream) {
                        assert_with_reason(fill_result.err == null and fill_result.count >= need, @src(), "read_never_exhausts_stream is set but the source stream failed to provide all {d} bytes needed for a typed read (got {d}, err: {any})", .{ need, fill_result.count, fill_result.err });
                    } else {
                        if (fill_result.err) |e| return .{ .stream_error = e };
                        if (fill_result.count < need) return .{ .out_of_data = {} };
                    }
                } else {
                    return .{ .out_of_data = {} };
                }
            }
            if (comptime IO.kind == .PLAIN_MEMCPY) {
                var tmp: T = undefined;
                // Storage copies are host-relative: the wire bytes match native storage order
                // only when the requested wire endianness equals the host's native endianness.
                const ORDER: Order = comptime WIRE_ENDIAN.order_to_native();
                if (comptime ORDER == .SAME_ORDER) {
                    self.read_to_dest_at(start_pos, WIRE, @ptrCast(&tmp), .SAME_ORDER);
                } else {
                    self.read_to_type(T, &tmp, start_pos, .READ_OP, ORDER) catch unreachable;
                }
                return .{ .value = .{ .v = tmp, .bytes = WIRE } };
            }
            const LEAF = IO.leaf;
            const LEAF_WIRE: usize = IO.leaf_wire_bytes;
            const LEAF_WIRE_IDX: IDX = @intCast(LEAF_WIRE);
            const WIRE_INT = @Int(.unsigned, LEAF_WIRE * 8);
            const PAD: u16 = @intCast((LEAF_WIRE * 8) - IO.value_bits);
            // Little-endian wire carries the value right-aligned (the padding bits are the
            // high bits of the last wire byte); big-endian wire carries it left-aligned (the
            // padding bits are the low bits of the last wire byte). Both orders place the
            // padding in the last wire byte, which `buf[bad_byte]` holds after the ordered
            // copy below (the copy reverses big-endian wire bytes into `buf`).
            const ASSEMBLE: Order = if (comptime WIRE_ENDIAN == .little) .SAME_ORDER else .REVERSE;
            const bad_byte: usize = if (WIRE_ENDIAN == .little) LEAF_WIRE - 1 else 0;
            const value_bits_in_bad_byte: u8 = if (PAD == 0) 8 else @intCast(8 - PAD);
            var tmp: T = undefined;
            const leaf_ptrs: [*]align(1) LEAF = @ptrCast(&tmp);
            var pos: IDX = start_pos;
            var leaf_idx: usize = 0;
            while (leaf_idx < IO.elem_count) : (leaf_idx += 1) {
                var buf: [LEAF_WIRE]u8 = undefined;
                self.read_to_dest_at(pos, LEAF_WIRE_IDX, @ptrCast(&buf), ASSEMBLE);
                // Assemble the wire bits byte-by-byte: a typed load would read the integer's
                // full padded storage size (e.g. 4 bytes for a u24) past the wire bytes.
                var wire_raw: WIRE_INT = 0;
                {
                    var byte_idx: usize = 0;
                    while (byte_idx < LEAF_WIRE) : (byte_idx += 1) {
                        const shift: std.math.Log2Int(WIRE_INT) = @intCast(byte_idx * 8);
                        wire_raw |= @as(WIRE_INT, buf[byte_idx]) << shift;
                    }
                }
                if (comptime PAD != 0 and EXTRA.need_strict_non_byte_width_ints(FORCE_STRICT_READS)) {
                    const in_limit = if (WIRE_ENDIAN == .little)
                        (wire_raw >> @intCast(IO.value_bits)) == 0
                    else
                        (wire_raw & @as(WIRE_INT, @intCast((@as(usize, 1) << @intCast(PAD)) - 1))) == 0;
                    if (!in_limit) {
                        return .{ .non_canonical_padding = .{
                            .current_abs_read_pos = self.absolute_base_pos + self.local_read_pos,
                            .current_read_pos = self.local_read_pos,
                            .requested_read_pos = start_pos,
                            .read_pos_of_bad_elem = pos,
                            .elem_idx_of_bad_elem = @intCast(leaf_idx),
                            .found_byte = buf[bad_byte],
                            .value_bits_in_found_byte = value_bits_in_bad_byte,
                        } };
                    }
                }
                // In lenient mode the unused bits above the value width are ignored: the
                // value extraction below truncates to the leaf's value width, so a
                // non-canonical high byte can never overflow the destination.
                if (comptime IO.is_bool) {
                    const b: u8 = @truncate(wire_raw);
                    if (comptime EXTRA.need_strict_booleans(FORCE_STRICT_READS)) {
                        if (b > 1) {
                            return .{ .invalid_bool = .{
                                .current_abs_read_pos = self.absolute_base_pos + self.local_read_pos,
                                .current_read_pos = self.local_read_pos,
                                .requested_read_pos = start_pos,
                                .read_pos_of_bad_elem = pos,
                                .elem_idx_of_bad_elem = @intCast(leaf_idx),
                                .found_byte = b,
                                .value_bits_in_found_byte = 8,
                            } };
                        }
                    }
                    leaf_ptrs[leaf_idx] = b != 0;
                } else if (comptime IO.enum_needs_validation) {
                    const tag = if (WIRE_ENDIAN == .little)
                        @as(LeafUint(LEAF), @truncate(wire_raw))
                    else
                        @as(LeafUint(LEAF), @truncate(wire_raw >> @intCast(PAD)));
                    if (!is_valid_enum_tag(LEAF, tag)) {
                        return .{ .invalid_enum = .{
                            .current_abs_read_pos = self.absolute_base_pos + self.local_read_pos,
                            .current_read_pos = self.local_read_pos,
                            .requested_read_pos = start_pos,
                            .read_pos_of_bad_elem = pos,
                            .elem_idx_of_bad_elem = @intCast(leaf_idx),
                            .found_byte = @truncate(tag),
                            .value_bits_in_found_byte = 8,
                        } };
                    }
                    leaf_ptrs[leaf_idx] = enum_from_uint(LEAF, tag);
                } else {
                    const value = if (WIRE_ENDIAN == .little)
                        @as(LeafUint(LEAF), @truncate(wire_raw))
                    else
                        @as(LeafUint(LEAF), @truncate(wire_raw >> @intCast(PAD)));
                    uint_as_leaf(LEAF, value, &leaf_ptrs[leaf_idx]);
                }
                pos += LEAF_WIRE_IDX;
            }
            return .{ .value = .{ .v = tmp, .bytes = pos - start_pos } };
        }

        /// Reads small canonical scalar values in suggested SIMD chunks. Validation failures
        /// rerun only the current chunk through `load_static_value_at`, preserving exact errors
        /// and diagnostics. Valid chunks are stored as their native integer representation.
        fn read_canonical_scalars(
            self: *Self,
            comptime T: type,
            dest: [*]T,
            count: IDX,
            start_pos: IDX,
            comptime WIRE_ENDIAN: EndianAlias,
            comptime EXTRA: ExtraReadSettings,
            comptime OP: Op,
        ) anyerror!void {
            const IO = typed_io_info(T);
            const INFO = ReverseScalarInfo(T);
            const UInt = ScalarStorageUint(T);
            const Shift = std.math.Log2Int(UInt);
            const VecShift = @Vector(INFO.LANES, Shift);
            const ValidBits = @Int(.unsigned, INFO.LANES);
            const STORAGE_BITS = IO.leaf_wire_bytes * 8;
            const PAD: UInt = @intCast(STORAGE_BITS - IO.value_bits);
            const VALUE_MASK: UInt = if (PAD == 0) math.maxInt(UInt) else (@as(UInt, 1) << @intCast(IO.value_bits)) - 1;
            const PAD_MASK: UInt = if (PAD == 0) 0 else (@as(UInt, 1) << @intCast(PAD)) - 1;
            const T_SIZE: IDX = @intCast(IO.leaf_wire_bytes);
            const LANES: IDX = @intCast(INFO.LANES);
            const CHUNK_BYTES: IDX = LANES * T_SIZE;
            var i: IDX = 0;

            if (comptime can_chunk_canonical_scalar(T) and INFO.LANES > 1) {
                while (count - i >= LANES) : (i += LANES) {
                    var raw: INFO.VecU = undefined;
                    self.read_to_dest_at(start_pos + i * T_SIZE, CHUNK_BYTES, @ptrCast(&raw), .SAME_ORDER);
                    if (comptime WIRE_ENDIAN.order_to_native() == .REVERSE) {
                        raw = @byteSwap(raw);
                    }
                    var invalid_bits: ValidBits = 0;
                    var values = raw;
                    if (comptime IO.is_bool) {
                        if (comptime EXTRA.need_strict_booleans(FORCE_STRICT_READS)) {
                            const invalid = raw > @as(INFO.VecU, @splat(1));
                            invalid_bits |= @bitCast(invalid);
                        }
                        values = @select(UInt, raw != @as(INFO.VecU, @splat(0)), @as(INFO.VecU, @splat(1)), @as(INFO.VecU, @splat(0)));
                    } else {
                        if (comptime PAD != 0) {
                            if (comptime WIRE_ENDIAN == .little) {
                                if (comptime EXTRA.need_strict_non_byte_width_ints(FORCE_STRICT_READS)) {
                                    const invalid = (raw >> @as(VecShift, @splat(@intCast(IO.value_bits)))) != @as(INFO.VecU, @splat(0));
                                    invalid_bits |= @bitCast(invalid);
                                }
                                values = raw & @as(INFO.VecU, @splat(VALUE_MASK));
                            } else {
                                if (comptime EXTRA.need_strict_non_byte_width_ints(FORCE_STRICT_READS)) {
                                    const invalid = (raw & @as(INFO.VecU, @splat(PAD_MASK))) != @as(INFO.VecU, @splat(0));
                                    invalid_bits |= @bitCast(invalid);
                                }
                                values = raw >> @as(VecShift, @splat(@intCast(PAD)));
                            }
                        }
                        if (comptime IO.enum_needs_validation) {
                            const ENM = @typeInfo(T).@"enum";
                            var valid_bits: ValidBits = 0;
                            inline for (ENM.field_values) |fval| {
                                const fv: ENM.tag_type = @intCast(fval);
                                const tag: UInt = if (@typeInfo(ENM.tag_type).int.signedness == .signed)
                                    @intCast(@as(LeafUint(T), @bitCast(fv)))
                                else
                                    @intCast(fv);
                                const matches = values == @as(INFO.VecU, @splat(tag));
                                valid_bits |= @bitCast(matches);
                            }
                            if (valid_bits != math.maxInt(ValidBits)) invalid_bits = 1;
                        }
                        if (comptime canonical_needs_sign_extension(T)) {
                            const SIGN_BIT: UInt = @as(UInt, 1) << @intCast(IO.value_bits - 1);
                            const SIGN_MASK: UInt = math.maxInt(UInt) ^ VALUE_MASK;
                            const negative = (values & @as(INFO.VecU, @splat(SIGN_BIT))) != @as(INFO.VecU, @splat(0));
                            values = @select(UInt, negative, values | @as(INFO.VecU, @splat(SIGN_MASK)), values);
                        }
                    }
                    if (invalid_bits != 0) break;
                    const dest_vec: *align(1) INFO.VecU = @ptrCast(dest + @as(usize, @intCast(i)));
                    dest_vec.* = values;
                }
            }

            while (i < count) : (i += 1) {
                const loaded = self.load_static_value_at(T, start_pos + i * T_SIZE, WIRE_ENDIAN, false, EXTRA);
                switch (loaded) {
                    .value => |v| dest[@intCast(i)] = v.v,
                    .stream_error => |e| return self.make_error(OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), counts_from(i * T_SIZE, i), void),
                    .invalid_bool => |info| return self.make_error(OP, Error.BYTE_READER_INVALID_BOOL_VALUE, .invalid_bool_value(info), counts_from(i * T_SIZE, i), void),
                    .invalid_enum => |info| return self.make_error(OP, Error.BYTE_READER_INVALID_ENUM_VALUE, .invalid_enum_value(info), counts_from(i * T_SIZE, i), void),
                    .non_canonical_padding => |info| return self.make_error(OP, Error.BYTE_READER_NON_CANONICAL_PADDING_BITS, .non_canonical_padding_bits(info), counts_from(i * T_SIZE, i), void),
                    .varint_too_large, .overlong_varint => unreachable,
                    .out_of_data, .out_of_limit, .out_of_write => return self.make_error(OP, Error.BYTE_READER_OUT_OF_DATA, .out_of_data_to_read(.from(self, start_pos + i * T_SIZE, 1, 0, false, 0)), counts_from(i * T_SIZE, i), void),
                }
            }
        }

        /// Decodes one varint element of type `T` starting at `start_pos`: least-significant
        /// 7-bit group first with a continuation bit on every group but the last (the same
        /// group order as ULEB128), generalized to any element bit width so the maximum
        /// accepted length is `ceil(value_bits / 7)` bytes, as determined by `T` itself.
        /// With `ExtraReadSettings.strict_varints` the encoding must be minimal (no trailing
        /// zero group) and must not set any bits beyond the element type's value width;
        /// otherwise those bits are ignored (the decoded value is truncated to the value width)
        /// and overlong encodings are accepted.
        fn load_varint_value_at(self: *Self, comptime T: type, comptime MODE: ReadTypedMode, start_pos: IDX, limit_pos: ?IDX, comptime STREAM_IN: bool, comptime EXTRA: ExtraReadSettings) ReadValueOutcome(T) {
            const effective_limit: ?IDX = if (comptime HAS_UPPER_LIMIT) blk: {
                if (limit_pos) |lim| break :blk @min(lim, self.upper_limit);
                break :blk self.upper_limit;
            } else limit_pos;
            const AS_UINT: TypedAsUintInfo = comptime typed_as_uint_info(T);
            const INT = @Int(.unsigned, AS_UINT.UINT_VALUE_BITS);
            const VALUE_BITS: usize = AS_UINT.UINT_VALUE_BITS;
            const MAX_VARINT_BYTES: usize = @max((VALUE_BITS + 6) / 7, 1);
            var tmp: T = undefined;
            const tmp_ints: [*]align(1) INT = @ptrCast(&tmp);
            var pos: IDX = start_pos;
            var prim_idx: usize = 0;
            while (prim_idx < AS_UINT.UINT_ELEM_COUNT) : (prim_idx += 1) {
                var raw: INT = 0;
                var bytes_for_elem: usize = 0;
                var last_data: u8 = 0;
                elem: while (true) {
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
                            if (comptime EXTRA.read_never_exhausts_stream) {
                                assert_with_reason(fill_result.err == null and fill_result.count >= 1, @src(), "read_never_exhausts_stream is set but the source stream failed to provide a byte needed for a varint read (got {d}, err: {any})", .{ fill_result.count, fill_result.err });
                            } else {
                                if (fill_result.err) |e| return .{ .stream_error = e };
                                if (fill_result.count < 1) return .{ .out_of_data = {} };
                            }
                        } else {
                            return .{ .out_of_data = {} };
                        }
                    }
                    const byte: u8 = self.list.get_many_item_ptr_const(num_cast(pos, LIDX))[0];
                    const data: u8 = byte & VARINT_DATA;
                    bytes_for_elem += 1;
                    if (comptime EXTRA.need_strict_varints(FORCE_STRICT_READS)) {
                        if (bytes_for_elem > MAX_VARINT_BYTES) {
                            return .{ .varint_too_large = .{
                                .current_abs_read_pos = self.absolute_base_pos + self.local_read_pos,
                                .current_read_pos = self.local_read_pos,
                                .requested_read_pos = start_pos,
                                .read_pos_of_bad_elem = pos,
                                .elem_idx_of_bad_elem = @intCast(prim_idx),
                                .max_varint_bytes_for_type = @intCast(MAX_VARINT_BYTES),
                                .found_varint_bytes_for_type = @intCast(bytes_for_elem),
                                .max_value_of_last_varint_byte = 0x7f,
                                .found_value_of_last_varint_byte = data,
                            } };
                        }
                        const bits_before: usize = (bytes_for_elem - 1) * 7;
                        if (bits_before + 7 > VALUE_BITS) {
                            const allowed: u8 = @intCast((@as(usize, 1) << @intCast(VALUE_BITS - bits_before)) - 1);
                            if (data > allowed) {
                                return .{ .varint_too_large = .{
                                    .current_abs_read_pos = self.absolute_base_pos + self.local_read_pos,
                                    .current_read_pos = self.local_read_pos,
                                    .requested_read_pos = start_pos,
                                    .read_pos_of_bad_elem = pos,
                                    .elem_idx_of_bad_elem = @intCast(prim_idx),
                                    .max_varint_bytes_for_type = @intCast(MAX_VARINT_BYTES),
                                    .found_varint_bytes_for_type = @intCast(bytes_for_elem),
                                    .max_value_of_last_varint_byte = allowed,
                                    .found_value_of_last_varint_byte = data,
                                } };
                            }
                        }
                    }
                    if (VALUE_BITS > 0) {
                        const bits_before: usize = (bytes_for_elem - 1) * 7;
                        if (bits_before < VALUE_BITS) {
                            const shift: std.math.Log2Int(INT) = @intCast(bits_before);
                            if (comptime EXTRA.need_strict_varints(FORCE_STRICT_READS)) {
                                raw |= @as(INT, @intCast(data)) << shift;
                            } else {
                                raw |= @as(INT, @truncate(data)) << shift;
                            }
                        }
                    }
                    last_data = data;
                    pos += 1;
                    if ((byte & VARINT_CONTINUE) != VARINT_CONTINUE) break :elem;
                }
                if (comptime EXTRA.need_strict_varints(FORCE_STRICT_READS)) {
                    // A minimal LEB128 encoding never ends on a zero 7-bit group: the last
                    // group always contributes at least one value bit.
                    if (bytes_for_elem > 1 and last_data == 0) {
                        return .{ .overlong_varint = .{
                            .current_abs_read_pos = self.absolute_base_pos + self.local_read_pos,
                            .current_read_pos = self.local_read_pos,
                            .requested_read_pos = start_pos,
                            .read_pos_of_bad_elem = pos - 1,
                            .elem_idx_of_bad_elem = @intCast(prim_idx),
                            .found_varint_bytes = @intCast(bytes_for_elem),
                            .minimal_varint_bytes = varint_encoded_len_raw(INT, raw),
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
                        .VARINT, .VARINT_ZIGZAG => .{
                            .bytes = bytes,
                            .elems = elems,
                            .view = self.get_byte_view_at(start_pos, bytes),
                            .offset_from_original_pos_to_start_pos = offset_from_original_pos_to_start_pos,
                        },
                        .LITTLE_ENDIAN, .BIG_ENDIAN => if (comptime @sizeOf(T) == 1) .{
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

        /// Grows the backing list so writes can reach `required_end`. When `GROWTH_NEVER_FAILS`
        /// is set (`ExtraWriteSettings.buffer_growth_never_fails`), the growth allocation is
        /// trusted to always reserve the needed bytes: the error-returning list growth API is
        /// used and its failure branch is an assertion that the allocation did not fail.
        inline fn grow_write_range(self: *Self, required_end: IDX, comptime GROWTH_NEVER_FAILS: bool) void {
            if (comptime CAN_GROW) {
                const cap_now = num_cast(self.list.get_cap(), IDX);
                if (required_end > cap_now) {
                    var target: IDX = required_end +| num_cast(GROWTH, IDX);
                    if (comptime HAS_UPPER_LIMIT) {
                        target = @min(target, self.upper_limit);
                        if (target < required_end) target = required_end;
                    }
                    if (comptime GROWTH_NEVER_FAILS) {
                        self.list.grow_capacity_if_needed_might_error(target, .GROW_EXACT_NEEDED, self.passed_alloc) catch |e| {
                            assert_unreachable(@src(), "buffer_growth_never_fails is set but growing the backing list capacity to {d} bytes failed with error {s}", .{ target, @errorName(e) });
                        };
                    } else {
                        self.list.grow_capacity_if_needed(target, .GROW_EXACT_NEEDED, self.passed_alloc);
                    }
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
            const src_bytes: [*]const u8 = @ptrCast(src);
            const leaf_bytes: usize = AS_UINT.UINT_SIZE_BYTES;
            var leaf_idx: usize = 0;
            while (leaf_idx < AS_UINT.UINT_ELEM_COUNT) : (leaf_idx += 1) {
                var buf: [leaf_bytes]u8 = undefined;
                const off = leaf_idx * leaf_bytes;
                var byte_idx: usize = 0;
                while (byte_idx < leaf_bytes) : (byte_idx += 1) {
                    buf[byte_idx] = src_bytes[off + leaf_bytes - 1 - byte_idx];
                }
                self.write_to_dest_at(write_pos + num_cast(off, IDX), @ptrCast(&buf), num_cast(leaf_bytes, IDX));
            }
        }

        /// Writes full-width scalar values in reverse wire order. Each suggested SIMD chunk is
        /// byte-swapped as one vector; the final partial chunk uses the existing scalar codec.
        fn write_reversed_scalars(self: *Self, comptime T: type, src: [*]const T, count: IDX, write_pos: IDX) void {
            const INFO = ReverseScalarInfo(T);
            const LANES: IDX = @intCast(INFO.LANES);
            const T_SIZE: IDX = @intCast(@sizeOf(T));
            const CHUNK_BYTES: IDX = LANES * T_SIZE;
            var i: IDX = 0;
            if (comptime INFO.LANES > 1) {
                while (count - i >= LANES) : (i += LANES) {
                    const src_vec: *align(1) const INFO.VecU = @ptrCast(src + @as(usize, @intCast(i)));
                    var swapped: INFO.VecU = @byteSwap(src_vec.*);
                    self.write_to_dest_at(write_pos + i * T_SIZE, @ptrCast(&swapped), CHUNK_BYTES);
                }
            }
            while (i < count) : (i += 1) {
                self.write_from_type(T, &src[@intCast(i)], write_pos + i * T_SIZE, .REVERSE);
            }
        }

        /// Writes small narrow scalar values in suggested SIMD chunks. Source padding is masked
        /// before applying the canonical wire shift/order; tails retain the scalar codec.
        fn write_narrow_scalars(self: *Self, comptime T: type, src: [*]const T, count: IDX, write_pos: IDX, comptime WIRE_ENDIAN: EndianAlias) void {
            const IO = typed_io_info(T);
            const INFO = ReverseScalarInfo(T);
            const UInt = ScalarStorageUint(T);
            const Shift = std.math.Log2Int(UInt);
            const VecShift = @Vector(INFO.LANES, Shift);
            const PAD: UInt = @intCast((IO.leaf_wire_bytes * 8) - IO.value_bits);
            const VALUE_MASK: UInt = (@as(UInt, 1) << @intCast(IO.value_bits)) - 1;
            const LANES: IDX = @intCast(INFO.LANES);
            const T_SIZE: IDX = @intCast(IO.leaf_wire_bytes);
            const CHUNK_BYTES: IDX = LANES * T_SIZE;
            var i: IDX = 0;
            if (comptime INFO.LANES > 1) {
                while (count - i >= LANES) : (i += LANES) {
                    const src_vec: *align(1) const INFO.VecU = @ptrCast(src + @as(usize, @intCast(i)));
                    const values = src_vec.* & @as(INFO.VecU, @splat(VALUE_MASK));
                    var wire_values = values;
                    if (comptime WIRE_ENDIAN == .big) {
                        wire_values = values << @as(VecShift, @splat(@intCast(PAD)));
                    }
                    if (comptime WIRE_ENDIAN.order_to_native() == .REVERSE) {
                        wire_values = @byteSwap(wire_values);
                    }
                    self.write_to_dest_at(write_pos + i * T_SIZE, @ptrCast(&wire_values), CHUNK_BYTES);
                }
            }
            while (i < count) : (i += 1) {
                _ = self.write_narrow_elem_at(T, &src[@intCast(i)], write_pos + i * T_SIZE, WIRE_ENDIAN);
            }
        }

        /// Writes one element of a "narrow" type (leaf value width smaller than its in-memory
        /// storage width, so a storage copy would emit too many bytes plus undefined padding
        /// bits — see `TypedIoInfo.needs_write_masking`) at `write_pos`, encoding from the
        /// extracted value bits instead of storage bytes to produce the canonical wire form.
        /// Uses the absolute wire byte order `WIRE_ENDIAN` (`.little` emits little-endian
        /// wire bytes on every host, NOT the host-relative copy order): `.little` carries the
        /// value zero-extended into `ceil(value_bits/8)` wire bytes (padding bits zero),
        /// `.big` carries it left-aligned (shifted up by the padding, so the padding bits are
        /// the low bits of the last wire byte). Undefined storage padding bits never reach
        /// the wire. Returns the bytes written.
        fn write_narrow_elem_at(self: *Self, comptime T: type, src: *const T, write_pos: IDX, comptime WIRE_ENDIAN: EndianAlias) IDX {
            const IO: TypedIoInfo = comptime typed_io_info(T);
            const LEAF = IO.leaf;
            const LEAF_WIRE: usize = IO.leaf_wire_bytes;
            const WIRE_INT = @Int(.unsigned, LEAF_WIRE * 8);
            const PAD: u16 = @intCast((LEAF_WIRE * 8) - IO.value_bits);
            const leaf_ptrs: [*]align(1) const LEAF = @ptrCast(src);
            var buf: [LEAF_WIRE]u8 = undefined;
            var pos = write_pos;
            var leaf_idx: usize = 0;
            while (leaf_idx < IO.elem_count) : (leaf_idx += 1) {
                const value = leaf_as_uint(LEAF, &leaf_ptrs[leaf_idx]);
                var wire_raw: WIRE_INT = @intCast(value);
                if (comptime WIRE_ENDIAN == .big) {
                    if (comptime PAD != 0) wire_raw = @as(WIRE_INT, value) << @intCast(PAD);
                }
                if (LEAF_WIRE > 0) {
                    var byte_idx: usize = 0;
                    while (byte_idx < LEAF_WIRE) : (byte_idx += 1) {
                        const shift: std.math.Log2Int(WIRE_INT) = @intCast(if (WIRE_ENDIAN == .little) byte_idx * 8 else (LEAF_WIRE - 1 - byte_idx) * 8);
                        buf[byte_idx] = @truncate(wire_raw >> shift);
                    }
                    self.write_to_dest_at(pos, @ptrCast(&buf), @intCast(LEAF_WIRE));
                }
                pos += @intCast(LEAF_WIRE);
            }
            return pos - write_pos;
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
            const INT = @Int(.unsigned, AS_UINT.UINT_VALUE_BITS);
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

        /// Encodes one element of type `T` as varint bytes at `write_pos`: least-significant
        /// 7-bit group first with a continuation bit on every group but the last (the same
        /// group order as ULEB128), generalized to any element bit width so the maximum
        /// encoded length is `ceil(value_bits / 7)`. Each leaf value contributes exactly its
        /// value bits; undefined storage padding bits of non-byte-width types never reach
        /// the wire.
        fn write_varint_elem_at(self: *Self, comptime T: type, comptime MODE: ReadTypedMode, src: *const T, write_pos: IDX) IDX {
            const AS_UINT: TypedAsUintInfo = comptime typed_as_uint_info(T);
            const INT = @Int(.unsigned, AS_UINT.UINT_VALUE_BITS);
            const MAX_PRIM_BYTES: usize = @intCast(@max((AS_UINT.UINT_VALUE_BITS + 6) / 7, 1));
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
                    const shift: std.math.Log2Int(INT) = @intCast(byte_idx * 7);
                    const chunk: u8 = @intCast((raw >> shift) & 0x7f);
                    tmp[byte_idx] = chunk | (if (byte_idx + 1 < num_bytes) VARINT_CONTINUE else 0);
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
            const MAX_PRIM_BYTES: usize = @intCast(@max((AS_UINT.UINT_VALUE_BITS + 6) / 7, 1));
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
                        .VARINT, .VARINT_ZIGZAG => .{
                            .bytes = bytes,
                            .elems = elems,
                            .view = self.get_byte_view_at(view_start, bytes),
                            .offset_from_original_pos_to_start_pos = offset_from_original_pos_to_start_pos,
                        },
                        .LITTLE_ENDIAN, .BIG_ENDIAN => if (comptime @sizeOf(T) == 1) .{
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
            };
        }

        inline fn apply_write_op_advance(self: *Self, start_pos: IDX, bytes: IDX) void {
            self.local_write_pos = start_pos + bytes;
        }

        inline fn record_written_extent(self: *Self, start_pos: IDX, bytes: IDX) void {
            if (comptime TRACK_WRITE_EXTENT) {
                if (comptime INCLUDE_WRITE_EXTENT_TRACKER == .TRACK_HIGHEST_WRITTEN) {
                    if (bytes > 0) {
                        const end_pos = start_pos + bytes;
                        if (end_pos > self.write_extent) self.write_extent = end_pos;
                    }
                }
            }
        }

        /// Marks a byte range as written without moving the write cursor. Use this after filling
        /// a mutable view returned by `view_write_*` when `INCLUDE_WRITE_EXTENT_TRACKER` is
        /// `.TRACK_HIGHEST_WRITTEN`; view operations alone cannot know whether their bytes were
        /// actually modified and therefore do not advance the extent. The range must be within
        /// the current list length and active upper limit. Other tracker modes already account
        /// for view operations.
        pub inline fn mark_written(self: *Self, start_pos: IDX, bytes: IDX) void {
            assert_write(@src());
            if (comptime TRACK_WRITE_EXTENT) {
                assert_with_reason(start_pos <= math.maxInt(IDX) - bytes, @src(), "written range end overflows the index type: start={d}, bytes={d}", .{ start_pos, bytes });
                const end_pos = start_pos + bytes;
                assert_with_reason(end_pos <= self.list.get_len(), @src(), "written range end {d} exceeds list length {d}", .{ end_pos, self.list.get_len() });
                if (comptime HAS_UPPER_LIMIT) {
                    assert_with_reason(end_pos <= self.upper_limit, @src(), "written range end {d} exceeds upper limit {d}", .{ end_pos, self.upper_limit });
                }
                self.record_written_extent(start_pos, bytes);
            }
        }

        inline fn record_write_op_extent(self: *Self, start_pos: IDX, bytes: IDX, comptime USAGE: WriteOpUsage) void {
            if (comptime TRACK_WRITE_EXTENT) {
                const is_non_write = comptime USAGE == .IGNORE or USAGE == .VIEW;
                switch (comptime INCLUDE_WRITE_EXTENT_TRACKER) {
                    .NO_WRITE_EXTENT_TRACKER => {},
                    .TRACK_HIGHEST_WRITTEN => {
                        // Forward skips/views over bytes that are never subsequently written do not
                        // extend the highest-written payload extent.
                        if (!is_non_write) self.record_written_extent(start_pos, bytes);
                    },
                    .TRACK_HIGHEST_SEEKED_OR_WRITTEN => {
                        if (bytes > 0) {
                            const end_pos = start_pos + bytes;
                            if (end_pos > self.write_extent) self.write_extent = end_pos;
                        }
                    },
                }
            }
        }

        inline fn record_seeked_extent(self: *Self, pos: IDX) void {
            if (comptime INCLUDE_WRITE_EXTENT_TRACKER == .TRACK_HIGHEST_SEEKED_OR_WRITTEN) {
                if (pos > self.write_extent) self.write_extent = pos;
            }
        }

        fn read_impl(
            self: *Self,
            comptime OP: Op,
            comptime USAGE: ReadOpUsage,
            comptime ELEM: OpElem,
            comptime QUANT: ReadOpQuantity,
            count_or_delimiter_or_void: ReadOpDelimOrCount(QUANT, ELEM.Type()),
            comptime LOC: OpLocation,
            offset_or_void: OpOffset(LOC),
            comptime ENC: OpEncoding,
            comptime EXTRA: ExtraReadSettings,
            comptime ADVANCE: ReadOpAdvance,
            comptime STREAM: ReadOpStreamIn(HAS_SOURCE_STREAM),
            dest: ReadOpDest(USAGE, ELEM.Type()),
        ) anyerror!ReadOpResult(USAGE, ELEM, ENC) {
            const RESULT = ReadOpResult(USAGE, ELEM, ENC);
            const T = ELEM.Type();
            const T_IO: TypedIoInfo = comptime typed_io_info(T);
            const T_SIZE: IDX = @intCast(T_IO.wire_bytes);
            const AS_UINT: TypedAsUintInfo = comptime typed_as_uint_info(T);
            const RAW_VARINT = ENC == .VARINT or ENC == .VARINT_ZIGZAG;
            // Varint encoding on byte elements is just a static 1-byte encoding.
            const IS_VARINT = RAW_VARINT and ELEM != .BYTES;
            const IS_STATIC_LEN = !IS_VARINT;
            // Reads must validate every canonical kind: narrow types plus bools and
            // exhaustive enums whose tags need checking (writes only mask narrow types,
            // see `NARROW_WRITE` in `write_op_impl`).
            const CANON_STATIC = IS_STATIC_LEN and T_IO.kind == .CANONICAL;
            const VARINT_MODE: ReadTypedMode = if (ENC == .VARINT_ZIGZAG) .VARINT_ZIGZAG else .VARINT;
            const ORDER: Order = if (comptime ELEM == .BYTES or IS_VARINT) .SAME_ORDER else switch (comptime ENC) {
                .LITTLE_ENDIAN => EndianAlias.little.order_to_native(),
                .BIG_ENDIAN => EndianAlias.big.order_to_native(),
                .VARINT, .VARINT_ZIGZAG => .SAME_ORDER,
            };
            // The absolute wire byte order selected by `ENC`, independent of the host's
            // native byte order. `ORDER` above is host-relative (it only says whether a
            // native-storage copy needs byte reversal), so it equals the wire order solely
            // on little-endian hosts. The value-level canonical codec
            // (`load_static_value_at`) assembles value bits itself, so it must receive the
            // wire order directly: passing the host-relative `ORDER` there inverts
            // narrow-type fixed-width encodings on big-endian hosts.
            const WIRE_ENDIAN: EndianAlias = if (comptime ELEM == .BYTES or IS_VARINT) EndianAlias.native else ENC.endian_alias();
            const STREAM_IN = HAS_SOURCE_STREAM and STREAM == .STREAM_IN_EXTRA_DATA_IF_NEEDED;
            const LOC_BASE: OpLocation = comptime LOC.unclamped();
            const IS_CLAMPED: bool = comptime LOC.is_clamped();
            const SKIP_LIMIT_CHECKS = EXTRA.op_never_clamps_or_exceeds_limits;
            const STREAM_NEVER_EXHAUSTS = EXTRA.read_never_exhausts_stream and STREAM_IN;
            const IS_SEEK_OP = switch (comptime OP) {
                .SEEK_READ_ABSOLUTE, .SEEK_READ, .SEEK_READ_FORWARD, .SEEK_READ_BACKWARD => true,
                else => false,
            };

            assert_read(@src());
            if (comptime QUANT == .UNTIL_WRITE_POSITION) assert_write(@src());
            if (comptime LOC_BASE == .AT_WRITE_POS or LOC_BASE == .AT_OFFSET_FROM_WRITE_POS or LOC_BASE == .AT_POS_OFFSET_FROM_WRITE_POS or LOC_BASE == .AT_NEG_OFFSET_FROM_WRITE_POS) {
                assert_write(@src());
            }
            if (comptime USAGE == .VIEW and ADVANCE == .ADVANCE_READ_POS) assert_no_read_remove(@src());
            if (comptime IS_VARINT) {
                ct_assert_with_reason(AS_UINT.CAN_TREAT_AS_UINT, @src(), "cannot read a VarInt encoding into type `{s}` because it can't be converted to an unsigned integer, or array of unsigned integers", .{@typeName(T)});
            }
            ct_assert_with_reason(!EXTRA.read_never_exhausts_stream or STREAM_IN, @src(), "ExtraReadSettings.read_never_exhausts_stream requires `.READER_WITH_SOURCE_STREAM` mode and an op that streams in extra data (`ReadOpStreamIn.stream_in_extra_data_if_needed`)", .{});
            self.err_info = null;
            if (comptime IS_STATIC_LEN and ORDER == .REVERSE and !AS_UINT.CAN_TREAT_AS_UINT) {
                return self.make_error(OP, Error.BYTE_READER_REVERSE_ENDIAN_UNSUPPORTED_TYPE, .reverse_endian_unsupported_type(), .{}, RESULT);
            }
            const count_idx: IDX = if (comptime QUANT == .EXACTLY)
                std.math.cast(IDX, count_or_delimiter_or_void) orelse {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the exact read count {d} does not fit the index type {s}", .{ count_or_delimiter_or_void, @typeName(IDX) });
                    }
                    return self.make_error(OP, Error.BYTE_READER_OUT_OF_DATA, .no_extra_info(), .{}, RESULT);
                }
            else if (comptime QUANT == .UP_TO)
                std.math.cast(IDX, count_or_delimiter_or_void) orelse math.maxInt(IDX)
            else
                0;

            var dest_ptr: if (USAGE == .COPY) [*]T else void = if (comptime USAGE == .COPY) dest.dest else {};

            const original_read_pos: IDX = self.local_read_pos;
            const abs_base: IDX = self.absolute_base_pos;
            const requested_start_pos: i128 = switch (comptime LOC_BASE) {
                .AT_ABSOLUTE_INDEX => blk: {
                    const abs_pos: IDX = @intCast(offset_or_void);
                    if (abs_base > abs_pos) {
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read start absolute position {d} is before the reader's absolute base position {d}", .{ abs_pos, abs_base });
                        } else if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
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
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read start offset {d} from the read position {d} is before the start of the data", .{ off, self.local_read_pos });
                            } else if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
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
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read start offset -{d} from the read position {d} is before the start of the data", .{ abs_off, self.local_read_pos });
                        } else if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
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
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read start offset {d} from the write position {d} is before the start of the data", .{ off, self.local_write_pos });
                            } else if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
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
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read start offset -{d} from the write position {d} is before the start of the data", .{ abs_off, self.local_write_pos });
                        } else if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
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
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read start offset {d} from the data end {d} is before the start of the data", .{ off, list_len_now });
                            } else if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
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
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read start offset -{d} from the data end {d} is before the start of the data", .{ abs_off, list_len_now });
                        } else if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
                            return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, .seek_read_before_data_start(.seek_from_end(self, -num_cast(abs_off, SIDX))), .{}, RESULT);
                        }
                    }
                    break :blk @as(i128, @intCast(list_len_now)) - @as(i128, @intCast(abs_off));
                },
                else => comptime unreachable,
            };

            var start_pos_i: i128 = requested_start_pos;
            if (comptime IS_CLAMPED) {
                if (start_pos_i < 0) {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read start position {d} is negative and would be clamped to the start of the data", .{start_pos_i});
                    }
                    start_pos_i = 0;
                }
            }
            if (comptime HAS_LOWER_LIMIT) {
                const lower_i: i128 = @intCast(self.lower_limit);
                if (start_pos_i < lower_i) {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read start position {d} is below the lower limit {d}", .{ start_pos_i, self.lower_limit });
                    } else if (comptime IS_CLAMPED) {
                        start_pos_i = lower_i;
                    } else {
                        return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEFORE_LOWER_LIMIT, .lower_limit_violation(self.limit_violation_info(false, requested_start_pos, self.lower_limit)), .{}, RESULT);
                    }
                }
            }
            if (comptime HAS_UPPER_LIMIT) {
                const upper_i: i128 = @intCast(self.upper_limit);
                if (start_pos_i > upper_i) {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read start position {d} is beyond the upper limit {d}", .{ start_pos_i, self.upper_limit });
                    } else if (comptime IS_CLAMPED) {
                        start_pos_i = upper_i;
                    } else {
                        return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(false, requested_start_pos, self.upper_limit)), .{}, RESULT);
                    }
                }
            }

            if (comptime FORCE_READ_BEFORE_WRITE) {
                const write_pos_i: i128 = @intCast(self.local_write_pos);
                if (start_pos_i > write_pos_i) {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read start position {d} is beyond the write position {d}", .{ start_pos_i, write_pos_i });
                    } else if (comptime IS_CLAMPED) {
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
                    if (comptime STREAM_NEVER_EXHAUSTS) {
                        assert_with_reason(fill_result.err == null and fill_result.count >= need, @src(), "read_never_exhausts_stream is set but the source stream failed to provide all {d} bytes needed to reach the read start position (got {d}, err: {any})", .{ need, fill_result.count, fill_result.err });
                    } else {
                        if (fill_result.err) |e| {
                            return self.make_error(OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), .{}, RESULT);
                        }
                        if (fill_result.count < need) {
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read start position {d} is beyond the data end {d} even after the source stream provided {d} bytes", .{ start_pos_i, initial_len, fill_result.count });
                            } else if (comptime IS_CLAMPED) {
                                start_pos_i = @as(i128, @intCast(initial_len)) + @as(i128, @intCast(fill_result.count));
                            } else {
                                const bad_start_pos: IDX = @intCast(start_pos_i);
                                return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEYOND_DATA_END, .seek_read_beyond_data_end(.seek_from_absolute(self, self.absolute_base_pos + bad_start_pos, 0)), .{}, RESULT);
                            }
                        }
                    }
                } else {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read start position {d} is beyond the data end {d}", .{ start_pos_i, initial_len });
                    } else if (comptime IS_CLAMPED) {
                        start_pos_i = @intCast(initial_len);
                    } else {
                        const bad_start_pos: IDX = @intCast(start_pos_i);
                        return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEYOND_DATA_END, .seek_read_beyond_data_end(.seek_from_absolute(self, self.absolute_base_pos + bad_start_pos, 0)), .{}, RESULT);
                    }
                }
            }
            if (comptime HAS_LOWER_LIMIT) {
                const lower_i: i128 = @intCast(self.lower_limit);
                if (start_pos_i < lower_i) {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read start position {d} would be clamped up to the lower limit {d}", .{ start_pos_i, self.lower_limit });
                    }
                    start_pos_i = lower_i;
                }
            }
            const start_pos: IDX = @intCast(start_pos_i);
            const offset_from_original_pos_to_start_pos: SIDX = num_cast(start_pos, SIDX) - num_cast(original_read_pos, SIDX);

            var limit_pos: IDX = undefined;
            if (comptime QUANT == .UNTIL_ABSOLUTE_POSITION) {
                const abs_limit: IDX = std.math.cast(IDX, count_or_delimiter_or_void) orelse {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read-until absolute position {d} does not fit the index type {s}", .{ count_or_delimiter_or_void, @typeName(IDX) });
                    }
                    return self.make_error(OP, Error.BYTE_READER_OUT_OF_DATA, .no_extra_info(), .{}, RESULT);
                };
                if (abs_limit < abs_base) {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read-until absolute position {d} is before the reader's absolute base position {d}", .{ abs_limit, abs_base });
                    }
                    return self.make_error(OP, Error.BYTE_READER_LIMIT_BEFORE_START, .read_limit_before_start(.abs_limit_under_start(self, start_pos, abs_limit)), .{}, RESULT);
                }
                limit_pos = abs_limit - abs_base;
                if (limit_pos < start_pos) {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read-until position {d} is before the read start position {d}", .{ limit_pos, start_pos });
                    }
                    return self.make_error(OP, Error.BYTE_READER_LIMIT_BEFORE_START, .read_limit_before_start(.abs_limit_under_start(self, start_pos, abs_limit)), .{}, RESULT);
                }
                if (comptime HAS_UPPER_LIMIT) {
                    if (limit_pos > self.upper_limit) {
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read-until position {d} is beyond the upper limit {d}", .{ limit_pos, self.upper_limit });
                        }
                        return self.make_error(OP, Error.BYTE_READER_SEEK_READ_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(false, @intCast(limit_pos), self.upper_limit)), .{}, RESULT);
                    }
                }
            }
            if (comptime QUANT == .UNTIL_WRITE_POSITION) {
                limit_pos = self.local_write_pos;
                if (comptime HAS_UPPER_LIMIT) limit_pos = @min(limit_pos, self.upper_limit);
                if (start_pos > limit_pos) {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read start position {d} is beyond the write position {d}", .{ start_pos, self.local_write_pos });
                    }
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
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read start position {d} is beyond the data end {d}", .{ start_pos, limit_pos });
                    }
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
                                if (match_pos > self.local_write_pos or T_SIZE > self.local_write_pos - match_pos) {
                                    failed = true;
                                    break;
                                }
                            }
                            const loaded = self.load_static_value_at(T, match_pos, WIRE_ENDIAN, STREAM_IN, EXTRA);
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
                                .invalid_bool => |info| return self.make_error(OP, Error.BYTE_READER_INVALID_BOOL_VALUE, .invalid_bool_value(info), counts_from(candidate_pos - start_pos, candidate_elems), RESULT),
                                .invalid_enum => |info| return self.make_error(OP, Error.BYTE_READER_INVALID_ENUM_VALUE, .invalid_enum_value(info), counts_from(candidate_pos - start_pos, candidate_elems), RESULT),
                                .non_canonical_padding => |info| return self.make_error(OP, Error.BYTE_READER_NON_CANONICAL_PADDING_BITS, .non_canonical_padding_bits(info), counts_from(candidate_pos - start_pos, candidate_elems), RESULT),
                                .varint_too_large, .overlong_varint => unreachable,
                            }
                        } else {
                            const loaded = self.load_varint_value_at(T, VARINT_MODE, match_pos, null, STREAM_IN, EXTRA);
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
                                .overlong_varint => |info| return self.make_error(OP, Error.BYTE_READER_OVERLONG_VARINT, .overlong_varint(info), counts_from(candidate_pos - start_pos, candidate_elems), RESULT),
                                .invalid_bool, .invalid_enum, .non_canonical_padding => unreachable,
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
                            if (comptime CANON_STATIC) {
                                try self.read_canonical_scalars(T, dest_ptr, total_elems, start_pos, WIRE_ENDIAN, EXTRA, OP);
                            } else if (comptime ORDER == .SAME_ORDER) {
                                self.read_to_dest_at(start_pos, total_bytes, @ptrCast(dest_ptr), .SAME_ORDER);
                            } else if (comptime can_bulk_reverse_scalar(T)) {
                                try self.read_reversed_scalars(T, dest_ptr, total_elems, start_pos, OP);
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
                                const loaded = self.load_varint_value_at(T, VARINT_MODE, copy_pos, null, false, EXTRA);
                                switch (loaded) {
                                    .value => |v| {
                                        dest_ptr[@intCast(i)] = v.v;
                                        copy_pos += v.bytes;
                                    },
                                    .stream_error => |e| return self.make_error(OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), counts_from(copy_pos - start_pos, i), RESULT),
                                    .varint_too_large => |info| return self.make_error(OP, Error.BYTE_READER_VARINT_TOO_LARGE_FOR_TARGET_TYPE, .varint_too_large(info), counts_from(copy_pos - start_pos, i), RESULT),
                                    .overlong_varint => |info| return self.make_error(OP, Error.BYTE_READER_OVERLONG_VARINT, .overlong_varint(info), counts_from(copy_pos - start_pos, i), RESULT),
                                    .invalid_bool, .invalid_enum, .non_canonical_padding => unreachable,
                                    else => {
                                        if (comptime SKIP_LIMIT_CHECKS) {
                                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but a pre-validated varint copy load at position {d} ran out of data", .{copy_pos});
                                        }
                                        return self.make_error(OP, Error.BYTE_READER_OUT_OF_DATA, .out_of_data_to_read(.from(self, copy_pos, 1, 0, false, 0)), counts_from(copy_pos - start_pos, i), RESULT);
                                    },
                                }
                            }
                        }
                    }
                }
            } else if (comptime IS_STATIC_LEN and (QUANT == .EXACTLY or QUANT == .UNTIL_ABSOLUTE_POSITION or QUANT == .UNTIL_WRITE_POSITION or QUANT == .UNTIL_END_OF_DATA)) {
                var end_pos: IDX = start_pos;
                if (comptime QUANT == .EXACTLY) {
                    const n_elems: IDX = count_idx;
                    const n_bytes = std.math.mul(IDX, n_elems, T_SIZE) catch {
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but {d} elements of {d} bytes each overflows the index type {s}", .{ n_elems, T_SIZE, @typeName(IDX) });
                        }
                        return self.make_error(OP, Error.BYTE_READER_OUT_OF_DATA, .no_extra_info(), .{}, RESULT);
                    };
                    end_pos = std.math.add(IDX, start_pos, n_bytes) catch {
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read end position {d} + {d} bytes overflows the index type {s}", .{ start_pos, n_bytes, @typeName(IDX) });
                        }
                        return self.make_error(OP, Error.BYTE_READER_OUT_OF_DATA, .no_extra_info(), .{}, RESULT);
                    };
                    total_elems = n_elems;
                    total_bytes = n_bytes;
                    if (comptime HAS_UPPER_LIMIT) {
                        if (end_pos > self.upper_limit) {
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read end position {d} is beyond the upper limit {d}", .{ end_pos, self.upper_limit });
                            }
                            return self.make_error(OP, Error.BYTE_READER_READ_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(false, @intCast(end_pos), self.upper_limit)), .{}, RESULT);
                        }
                    }
                    if (comptime FORCE_READ_BEFORE_WRITE) {
                        if (end_pos > self.local_write_pos) {
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read end position {d} is beyond the write position {d}", .{ end_pos, self.local_write_pos });
                            }
                            const available: IDX = if (self.local_write_pos > start_pos) self.local_write_pos - start_pos else 0;
                            return self.make_error(OP, Error.BYTE_READER_READ_BEYOND_WRITE_POS, .read_beyond_write_position(self.read_beyond_write_info(start_pos, n_bytes, available)), .{}, RESULT);
                        }
                    }
                    const len_now: IDX = @intCast(self.list.get_len());
                    if (end_pos > len_now) {
                        if (comptime HAS_SOURCE_STREAM and STREAM_IN) {
                            const need = end_pos - len_now;
                            const fill_result = self.fill_from_stream_bounded(need);
                            if (comptime STREAM_NEVER_EXHAUSTS) {
                                assert_with_reason(fill_result.err == null and fill_result.count >= need, @src(), "read_never_exhausts_stream is set but the source stream failed to provide all {d} needed bytes (got {d}, err: {any})", .{ need, fill_result.count, fill_result.err });
                            } else {
                                if (fill_result.err) |e| {
                                    return self.make_error(OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), .{}, RESULT);
                                }
                                if (fill_result.count < need) {
                                    if (comptime SKIP_LIMIT_CHECKS) {
                                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read end position {d} is beyond the data end {d} even after the source stream provided {d} bytes", .{ end_pos, len_now, fill_result.count });
                                    }
                                    const have: IDX = if (len_now + fill_result.count > start_pos) (len_now + fill_result.count) - start_pos else 0;
                                    return self.make_error(OP, Error.BYTE_READER_OUT_OF_DATA, .out_of_data_to_read(.from(self, start_pos, n_bytes, have, true, fill_result.count)), .{}, RESULT);
                                }
                            }
                        } else {
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read end position {d} is beyond the data end {d}", .{ end_pos, len_now });
                            }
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
                    // A byte range carries no element-count information for zero-sized types.
                    const n_elems: IDX = if (comptime T_SIZE == 0) 0 else @divFloor(available_bytes, T_SIZE);
                    total_elems = n_elems;
                    total_bytes = n_elems * T_SIZE;
                    end_pos = start_pos + total_bytes;
                }
                if (comptime USAGE == .COPY) {
                    if (total_bytes > 0) {
                        if (comptime CANON_STATIC) {
                            try self.read_canonical_scalars(T, dest_ptr, total_elems, start_pos, WIRE_ENDIAN, EXTRA, OP);
                        } else if (comptime ORDER == .SAME_ORDER) {
                            self.read_to_dest_at(start_pos, total_bytes, @ptrCast(dest_ptr), .SAME_ORDER);
                        } else if (comptime can_bulk_reverse_scalar(T)) {
                            try self.read_reversed_scalars(T, dest_ptr, total_elems, start_pos, OP);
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
                const max_elems: IDX = if (comptime has_max_elems) count_idx else 0;
                var delim_val: T = undefined;
                if (comptime is_delim) delim_val = count_or_delimiter_or_void;
                const has_byte_limit = comptime IS_VARINT and (QUANT == .UNTIL_ABSOLUTE_POSITION or QUANT == .UNTIL_WRITE_POSITION or QUANT == .UNTIL_END_OF_DATA);
                const byte_limit: ?IDX = if (comptime has_byte_limit) limit_pos else null;

                if (comptime is_exact and IS_VARINT) {
                    const min_per_elem: IDX = @intCast(@max(AS_UINT.UINT_ELEM_COUNT, 1));
                    const low_bytes = std.math.mul(IDX, max_elems, min_per_elem) catch {
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but {d} varint elements of at least {d} bytes each overflows the index type {s}", .{ max_elems, min_per_elem, @typeName(IDX) });
                        }
                        return self.make_error(OP, Error.BYTE_READER_OUT_OF_DATA, .no_extra_info(), .{}, RESULT);
                    };
                    const low_end = std.math.add(IDX, start_pos, low_bytes) catch {
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read end position {d} + {d} bytes overflows the index type {s}", .{ start_pos, low_bytes, @typeName(IDX) });
                        }
                        return self.make_error(OP, Error.BYTE_READER_OUT_OF_DATA, .no_extra_info(), .{}, RESULT);
                    };
                    if (comptime HAS_UPPER_LIMIT) {
                        if (low_end > self.upper_limit) {
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read end position {d} is beyond the upper limit {d}", .{ low_end, self.upper_limit });
                            }
                            return self.make_error(OP, Error.BYTE_READER_READ_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(false, @intCast(low_end), self.upper_limit)), .{}, RESULT);
                        }
                    }
                    if (comptime FORCE_READ_BEFORE_WRITE) {
                        if (low_end > self.local_write_pos) {
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read end position {d} is beyond the write position {d}", .{ low_end, self.local_write_pos });
                            }
                            const available: IDX = if (self.local_write_pos > start_pos) self.local_write_pos - start_pos else 0;
                            return self.make_error(OP, Error.BYTE_READER_READ_BEYOND_WRITE_POS, .read_beyond_write_position(self.read_beyond_write_info(start_pos, low_bytes, available)), .{}, RESULT);
                        }
                    }
                    const len_now: IDX = @intCast(self.list.get_len());
                    if (low_end > len_now) {
                        if (comptime HAS_SOURCE_STREAM and STREAM_IN) {
                            const need = low_end - len_now;
                            const fill_result = self.fill_from_stream_bounded(need);
                            if (comptime STREAM_NEVER_EXHAUSTS) {
                                assert_with_reason(fill_result.err == null and fill_result.count >= need, @src(), "read_never_exhausts_stream is set but the source stream failed to provide all {d} needed bytes (got {d}, err: {any})", .{ need, fill_result.count, fill_result.err });
                            } else {
                                if (fill_result.err) |e| {
                                    return self.make_error(OP, Error.BYTE_READER_STREAM_ERROR, .stream_read_error(e), .{}, RESULT);
                                }
                                if (fill_result.count < need) {
                                    if (comptime SKIP_LIMIT_CHECKS) {
                                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read end position {d} is beyond the data end {d} even after the source stream provided {d} bytes", .{ low_end, len_now, fill_result.count });
                                    }
                                    const have: IDX = if (len_now + fill_result.count > start_pos) (len_now + fill_result.count) - start_pos else 0;
                                    return self.make_error(OP, Error.BYTE_READER_OUT_OF_DATA, .out_of_data_to_read(.from(self, start_pos, low_bytes, have, true, fill_result.count)), .{}, RESULT);
                                }
                            }
                        } else {
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the read end position {d} is beyond the data end {d}", .{ low_end, len_now });
                            }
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
                            if (cur_pos > self.local_write_pos or T_SIZE > self.local_write_pos - cur_pos) {
                                stop_reason = .OUT_OF_WRITE;
                                break;
                            }
                        }
                        const loaded = self.load_static_value_at(T, cur_pos, WIRE_ENDIAN, STREAM_IN, EXTRA);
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
                            .invalid_bool => |info| return self.make_error(OP, Error.BYTE_READER_INVALID_BOOL_VALUE, .invalid_bool_value(info), counts_from(total_bytes, total_elems), RESULT),
                            .invalid_enum => |info| return self.make_error(OP, Error.BYTE_READER_INVALID_ENUM_VALUE, .invalid_enum_value(info), counts_from(total_bytes, total_elems), RESULT),
                            .non_canonical_padding => |info| return self.make_error(OP, Error.BYTE_READER_NON_CANONICAL_PADDING_BITS, .non_canonical_padding_bits(info), counts_from(total_bytes, total_elems), RESULT),
                            .varint_too_large, .overlong_varint => unreachable,
                        }
                    } else {
                        const loaded = self.load_varint_value_at(T, VARINT_MODE, cur_pos, byte_limit, STREAM_IN, EXTRA);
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
                            .overlong_varint => |info| return self.make_error(OP, Error.BYTE_READER_OVERLONG_VARINT, .overlong_varint(info), counts_from(total_bytes, total_elems), RESULT),
                            .invalid_bool, .invalid_enum, .non_canonical_padding => unreachable,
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
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the exact read of {d} elements stopped early after {d} elements", .{ max_elems, total_elems });
                        }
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

        pub fn read(
            self: *Self,
            comptime USAGE: ReadOpUsage,
            comptime ELEM: OpElem,
            comptime QUANT: ReadOpQuantity,
            count_or_delimiter_or_void: ReadOpDelimOrCount(QUANT, ELEM.Type()),
            comptime LOC: OpLocation,
            offset_or_void: OpOffset(LOC),
            comptime ENC: OpEncoding,
            comptime EXTRA: ExtraReadSettings,
            comptime ADVANCE: ReadOpAdvance,
            comptime STREAM: ReadOpStreamIn(HAS_SOURCE_STREAM),
            dest: ReadOpDest(USAGE, ELEM.Type()),
        ) anyerror!ReadOpResult(USAGE, ELEM, ENC) {
            return self.read_impl(.READ_OP, USAGE, ELEM, QUANT, count_or_delimiter_or_void, LOC, offset_or_void, ENC, EXTRA, ADVANCE, STREAM, dest);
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
            comptime EXTRA: ExtraWriteSettings,
            comptime ADVANCE: WriteOpAdvance,
            comptime GROW: WriteOpGrow(CAN_GROW),
            src: WriteOpSrc(USAGE, ELEM.Type()),
        ) anyerror!WriteOpResult(USAGE, ELEM, ENC) {
            const RESULT = WriteOpResult(USAGE, ELEM, ENC);
            const T = ELEM.Type();
            const T_IO: TypedIoInfo = comptime typed_io_info(T);
            const T_SIZE: IDX = @intCast(T_IO.wire_bytes);
            const AS_UINT: TypedAsUintInfo = comptime typed_as_uint_info(T);
            const RAW_VARINT = ENC == .VARINT or ENC == .VARINT_ZIGZAG;
            const IS_VARINT = RAW_VARINT and ELEM != .BYTES;
            const IS_STATIC_LEN = !IS_VARINT;
            // Writes only need special handling for narrow types: bools and exhaustive
            // enums are always stored in valid form, so plain storage copies suffice for
            // them (reads still validate them, see `CANON_STATIC` in `read_impl`).
            const NARROW_WRITE = IS_STATIC_LEN and T_IO.needs_write_masking;
            const VARINT_MODE: ReadTypedMode = if (ENC == .VARINT_ZIGZAG) .VARINT_ZIGZAG else .VARINT;
            const ORDER: Order = if (comptime ELEM == .BYTES or IS_VARINT) .SAME_ORDER else switch (comptime ENC) {
                .LITTLE_ENDIAN => EndianAlias.little.order_to_native(),
                .BIG_ENDIAN => EndianAlias.big.order_to_native(),
                .VARINT, .VARINT_ZIGZAG => .SAME_ORDER,
            };
            // The absolute wire byte order selected by `ENC`, independent of the host's
            // native byte order (see the matching constant in `read_impl`: the value-level
            // narrow-type codec `write_narrow_elem_at` needs the wire order itself, while
            // the storage-copy paths above need the host-relative `ORDER`).
            const WIRE_ENDIAN: EndianAlias = if (comptime ELEM == .BYTES or IS_VARINT) EndianAlias.native else ENC.endian_alias();
            const GROW_ALLOWED = CAN_GROW and GROW == .GROW_BUFFER_IF_NEEDED;
            const SKIP_LIMIT_CHECKS = EXTRA.op_never_clamps_or_exceeds_limits;
            const GROWTH_NEVER_FAILS = EXTRA.buffer_growth_never_fails and GROW_ALLOWED;
            const LOC_BASE: OpLocation = comptime LOC.unclamped();
            const IS_CLAMPED: bool = comptime LOC.is_clamped();
            const LOC_USES_READ_POS = switch (comptime LOC_BASE) {
                .AT_READ_POS, .AT_OFFSET_FROM_READ_POS, .AT_POS_OFFSET_FROM_READ_POS, .AT_NEG_OFFSET_FROM_READ_POS => true,
                else => false,
            };

            assert_write(@src());
            if (comptime QUANT == .UNTIL_READ_POSITION) assert_read(@src());
            if (comptime LOC_USES_READ_POS) assert_read(@src());
            if (comptime IS_VARINT) {
                ct_assert_with_reason(AS_UINT.CAN_TREAT_AS_UINT, @src(), "cannot write a VarInt encoding from type `{s}` because it can't be converted to an unsigned integer, or array of unsigned integers", .{@typeName(T)});
            }
            ct_assert_with_reason(!EXTRA.buffer_growth_never_fails or GROW_ALLOWED, @src(), "ExtraWriteSettings.buffer_growth_never_fails requires a growable writer mode and an op that grows the buffer (`WriteOpGrow.grow_buffer_if_needed`)", .{});
            self.err_info = null;
            if (comptime IS_STATIC_LEN and ORDER == .REVERSE and !AS_UINT.CAN_TREAT_AS_UINT) {
                return self.make_error(OP, Error.BYTE_WRITER_REVERSE_ENDIAN_UNSUPPORTED_TYPE, .reverse_endian_unsupported_type(), .{}, RESULT);
            }
            const count_idx: IDX = if (comptime QUANT == .EXACTLY)
                std.math.cast(IDX, count_or_void) orelse {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the exact write count {d} does not fit the index type {s}", .{ count_or_void, @typeName(IDX) });
                    }
                    return self.make_error(OP, Error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE, .no_extra_info(), .{}, RESULT);
                }
            else if (comptime QUANT == .UP_TO)
                std.math.cast(IDX, count_or_void) orelse math.maxInt(IDX)
            else
                0;

            var src_ptr: if (USAGE == .COPY) [*]const T else void = if (comptime USAGE == .COPY) src.src else {};

            const original_write_pos: IDX = self.local_write_pos;
            const abs_base: IDX = self.absolute_base_pos;
            const requested_start_pos: i128 = switch (comptime LOC_BASE) {
                .AT_ABSOLUTE_INDEX => blk: {
                    const abs_pos: IDX = @intCast(offset_or_void);
                    if (abs_base > abs_pos) {
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write start absolute position {d} is before the writer's absolute base position {d}", .{ abs_pos, abs_base });
                        } else if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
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
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write start offset {d} from the read position {d} is before the start of the data", .{ off, self.local_read_pos });
                            } else if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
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
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write start offset -{d} from the read position {d} is before the start of the data", .{ abs_off, self.local_read_pos });
                        } else if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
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
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write start offset {d} from the write position {d} is before the start of the data", .{ off, self.local_write_pos });
                            } else if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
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
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write start offset -{d} from the write position {d} is before the start of the data", .{ abs_off, self.local_write_pos });
                        } else if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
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
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write start offset {d} from the data end {d} is before the start of the data", .{ off, list_len_now });
                            } else if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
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
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write start offset -{d} from the data end {d} is before the start of the data", .{ abs_off, list_len_now });
                        } else if (comptime !IS_CLAMPED and !HAS_LOWER_LIMIT) {
                            return self.make_error(OP, Error.BYTE_WRITER_SEEK_WRITE_BEFORE_DATA_START, .seek_write_before_data_start(.seek_from_end(self, -num_cast(abs_off, SIDX))), .{}, RESULT);
                        }
                    }
                    break :blk @as(i128, @intCast(list_len_now)) - @as(i128, @intCast(abs_off));
                },
                else => comptime unreachable,
            };

            var start_pos_i: i128 = requested_start_pos;
            if (comptime IS_CLAMPED) {
                if (start_pos_i < 0) {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write start position {d} is negative and would be clamped to the start of the data", .{start_pos_i});
                    }
                    start_pos_i = 0;
                }
            }
            if (comptime HAS_LOWER_LIMIT) {
                const lower_i: i128 = @intCast(self.lower_limit);
                if (start_pos_i < lower_i) {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write start position {d} is below the lower limit {d}", .{ start_pos_i, self.lower_limit });
                    } else if (comptime IS_CLAMPED) {
                        start_pos_i = lower_i;
                    } else {
                        return self.make_error(OP, Error.BYTE_WRITER_SEEK_WRITE_BEFORE_LOWER_LIMIT, .lower_limit_violation(self.limit_violation_info(true, requested_start_pos, self.lower_limit)), .{}, RESULT);
                    }
                }
            }
            if (comptime HAS_UPPER_LIMIT) {
                const upper_i: i128 = @intCast(self.upper_limit);
                if (start_pos_i > upper_i) {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write start position {d} is beyond the upper limit {d}", .{ start_pos_i, self.upper_limit });
                    } else if (comptime IS_CLAMPED) {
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
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write start position {d} is before the read position {d}", .{ start_pos_i, read_pos_i });
                    } else if (comptime IS_CLAMPED) {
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
                } else if (comptime SKIP_LIMIT_CHECKS) {
                    return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write start position {d} is beyond the buffer capacity {d}", .{ start_pos_i, initial_cap });
                } else if (comptime IS_CLAMPED) {
                    start_pos_i = @intCast(initial_cap);
                } else {
                    const bad_start_pos: IDX = if (start_pos_i > max_idx_i) math.maxInt(IDX) else @intCast(start_pos_i);
                    return self.make_error(OP, Error.BYTE_WRITER_SEEK_WRITE_BEYOND_DATA_END, .seek_write_beyond_data_end(.seek_from_absolute(self, self.absolute_base_pos + bad_start_pos, 0)), .{}, RESULT);
                }
            }
            if (start_pos_i > max_idx_i) {
                if (comptime SKIP_LIMIT_CHECKS) {
                    return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write start position {d} does not fit the index type {s}", .{ start_pos_i, @typeName(IDX) });
                } else if (comptime IS_CLAMPED) {
                    start_pos_i = max_idx_i;
                } else {
                    return self.make_error(OP, Error.BYTE_WRITER_SEEK_WRITE_BEYOND_DATA_END, .seek_write_beyond_data_end(.seek_from_absolute(self, self.absolute_base_pos + math.maxInt(IDX), 0)), .{}, RESULT);
                }
            }
            if (comptime HAS_LOWER_LIMIT) {
                const lower_i: i128 = @intCast(self.lower_limit);
                if (start_pos_i < lower_i) {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write start position {d} would be clamped up to the lower limit {d}", .{ start_pos_i, self.lower_limit });
                    }
                    start_pos_i = lower_i;
                }
            }
            const start_pos: IDX = @intCast(start_pos_i);
            const force_read_to: ?IDX = if (comptime FORCE_READ_BEFORE_WRITE) (if (force_read_to_requested) start_pos else null) else null;
            const offset_from_original_pos_to_start_pos: SIDX = num_cast(start_pos, SIDX) - num_cast(original_write_pos, SIDX);

            var limit_pos: IDX = undefined;
            if (comptime QUANT == .UNTIL_ABSOLUTE_POSITION) {
                const abs_limit: IDX = std.math.cast(IDX, count_or_void) orelse {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write-until absolute position {d} does not fit the index type {s}", .{ count_or_void, @typeName(IDX) });
                    }
                    return self.make_error(OP, Error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE, .no_extra_info(), .{}, RESULT);
                };
                if (abs_limit < abs_base) {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write-until absolute position {d} is before the writer's absolute base position {d}", .{ abs_limit, abs_base });
                    }
                    return self.make_error(OP, Error.BYTE_WRITER_LIMIT_BEFORE_START, .no_extra_info(), .{}, RESULT);
                }
                limit_pos = abs_limit - abs_base;
                if (limit_pos < start_pos) {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write-until position {d} is before the write start position {d}", .{ limit_pos, start_pos });
                    }
                    return self.make_error(OP, Error.BYTE_WRITER_LIMIT_BEFORE_START, .no_extra_info(), .{}, RESULT);
                }
                if (comptime HAS_UPPER_LIMIT) {
                    if (limit_pos > self.upper_limit) {
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write-until position {d} is beyond the upper limit {d}", .{ limit_pos, self.upper_limit });
                        }
                        return self.make_error(OP, Error.BYTE_WRITER_WRITE_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(true, @intCast(limit_pos), self.upper_limit)), .{}, RESULT);
                    }
                }
            }
            if (comptime QUANT == .UNTIL_READ_POSITION) {
                limit_pos = self.local_read_pos;
                if (comptime HAS_UPPER_LIMIT) limit_pos = @min(limit_pos, self.upper_limit);
                if (start_pos > limit_pos) {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write start position {d} is beyond the read position {d}", .{ start_pos, self.local_read_pos });
                    }
                    return self.make_error(OP, Error.BYTE_WRITER_LIMIT_BEFORE_START, .no_extra_info(), .{}, RESULT);
                }
            }
            if (comptime QUANT == .UNTIL_END_OF_FREE_SPACE) {
                limit_pos = num_cast(self.list.get_cap(), IDX);
                if (comptime HAS_UPPER_LIMIT) limit_pos = @min(limit_pos, self.upper_limit);
                if (start_pos > limit_pos) {
                    if (comptime SKIP_LIMIT_CHECKS) {
                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write start position {d} is beyond the end of free space {d}", .{ start_pos, limit_pos });
                    }
                    return self.make_error(OP, Error.BYTE_WRITER_LIMIT_BEFORE_START, .no_extra_info(), .{}, RESULT);
                }
            }

            const is_zero_length = switch (comptime QUANT) {
                .EXACTLY, .UP_TO => count_or_void == 0,
                .UNTIL_END_OF_FREE_SPACE, .UNTIL_READ_POSITION, .UNTIL_ABSOLUTE_POSITION => limit_pos == start_pos,
            };

            if (is_zero_length) {
                if (comptime (ADVANCE == .ADVANCE_WRITE_POS and INCLUDE_WRITE_EXTENT_TRACKER == .TRACK_HIGHEST_SEEKED_OR_WRITTEN)) {
                    self.record_seeked_extent(start_pos);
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
                    const n_elems: IDX = count_idx;
                    const n_bytes = std.math.mul(IDX, n_elems, T_SIZE) catch {
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but {d} elements of {d} bytes each overflows the index type {s}", .{ n_elems, T_SIZE, @typeName(IDX) });
                        }
                        return self.make_error(OP, Error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE, .no_extra_info(), .{}, RESULT);
                    };
                    end_pos = std.math.add(IDX, start_pos, n_bytes) catch {
                        if (comptime SKIP_LIMIT_CHECKS) {
                            return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write end position {d} + {d} bytes overflows the index type {s}", .{ start_pos, n_bytes, @typeName(IDX) });
                        }
                        return self.make_error(OP, Error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE, .no_extra_info(), .{}, RESULT);
                    };
                    total_elems = n_elems;
                    total_bytes = n_bytes;
                    if (comptime HAS_UPPER_LIMIT) {
                        if (end_pos > self.upper_limit) {
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write end position {d} is beyond the upper limit {d}", .{ end_pos, self.upper_limit });
                            }
                            return self.make_error(OP, Error.BYTE_WRITER_WRITE_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(true, @intCast(end_pos), self.upper_limit)), .{}, RESULT);
                        }
                    }
                    if (end_pos > cap_now) {
                        if (comptime GROW_ALLOWED) {
                            self.grow_write_range(end_pos, GROWTH_NEVER_FAILS);
                        } else {
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write end position {d} is beyond the buffer capacity {d}", .{ end_pos, cap_now });
                            }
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
                    // A byte range carries no element-count information for zero-sized types.
                    const n_elems: IDX = if (comptime T_SIZE == 0) 0 else @divFloor(available_bytes, T_SIZE);
                    total_elems = n_elems;
                    total_bytes = n_elems * T_SIZE;
                    end_pos = start_pos + total_bytes;
                    if (end_pos > cap_now) {
                        if (comptime GROW_ALLOWED) {
                            self.grow_write_range(end_pos, GROWTH_NEVER_FAILS);
                        }
                    }
                }
                if (total_bytes > 0) {
                    self.ensure_write_len(end_pos);
                    if (comptime USAGE == .COPY) {
                        if (comptime ELEM == .BYTES or (ORDER == .SAME_ORDER and !NARROW_WRITE)) {
                            self.write_to_dest_at(start_pos, @ptrCast(src_ptr), total_bytes);
                        } else if (comptime !NARROW_WRITE and can_bulk_reverse_scalar(T)) {
                            self.write_reversed_scalars(T, src_ptr, total_elems, start_pos);
                        } else if (comptime !NARROW_WRITE) {
                            var i: IDX = 0;
                            while (i < total_elems) : (i += 1) {
                                self.write_from_type(T, &src_ptr[@intCast(i)], start_pos + i * T_SIZE, ORDER);
                            }
                        } else if (comptime can_chunk_narrow_write(T)) {
                            self.write_narrow_scalars(T, src_ptr, total_elems, start_pos, WIRE_ENDIAN);
                        } else {
                            var i: IDX = 0;
                            while (i < total_elems) : (i += 1) {
                                _ = self.write_narrow_elem_at(T, &src_ptr[@intCast(i)], start_pos + i * T_SIZE, WIRE_ENDIAN);
                            }
                        }
                    }
                }
            } else if (comptime IS_STATIC_LEN) {
                const max_elems: IDX = count_idx;
                const cap_now: IDX = num_cast(self.list.get_cap(), IDX);
                var n_elems = max_elems;
                if (comptime !GROW_ALLOWED and T_SIZE != 0) {
                    const available_bytes: IDX = if (cap_now > start_pos) cap_now - start_pos else 0;
                    const fit_elems: IDX = @divFloor(available_bytes, T_SIZE);
                    if (n_elems > fit_elems) n_elems = fit_elems;
                }
                if (comptime HAS_UPPER_LIMIT and T_SIZE != 0) {
                    const available_upper: IDX = if (self.upper_limit > start_pos) self.upper_limit - start_pos else 0;
                    const fit_elems: IDX = @divFloor(available_upper, T_SIZE);
                    if (n_elems > fit_elems) n_elems = fit_elems;
                }
                if (comptime T_SIZE != 0) {
                    const fit_idx: IDX = @divFloor(math.maxInt(IDX) - start_pos, T_SIZE);
                    if (n_elems > fit_idx) n_elems = fit_idx;
                }
                total_elems = n_elems;
                total_bytes = n_elems * T_SIZE;
                const end_pos = start_pos + total_bytes;
                if (end_pos > cap_now) {
                    if (comptime GROW_ALLOWED) {
                        self.grow_write_range(end_pos, GROWTH_NEVER_FAILS);
                    }
                }
                if (total_bytes > 0) {
                    self.ensure_write_len(end_pos);
                    if (comptime USAGE == .COPY) {
                        if (comptime ELEM == .BYTES or (ORDER == .SAME_ORDER and !NARROW_WRITE)) {
                            self.write_to_dest_at(start_pos, @ptrCast(src_ptr), total_bytes);
                        } else if (comptime !NARROW_WRITE and can_bulk_reverse_scalar(T)) {
                            self.write_reversed_scalars(T, src_ptr, total_elems, start_pos);
                        } else if (comptime !NARROW_WRITE) {
                            var i: IDX = 0;
                            while (i < total_elems) : (i += 1) {
                                self.write_from_type(T, &src_ptr[@intCast(i)], start_pos + i * T_SIZE, ORDER);
                            }
                        } else if (comptime can_chunk_narrow_write(T)) {
                            self.write_narrow_scalars(T, src_ptr, total_elems, start_pos, WIRE_ENDIAN);
                        } else {
                            var i: IDX = 0;
                            while (i < total_elems) : (i += 1) {
                                _ = self.write_narrow_elem_at(T, &src_ptr[@intCast(i)], start_pos + i * T_SIZE, WIRE_ENDIAN);
                            }
                        }
                    }
                }
            } else {
                const has_max_elems = QUANT == .EXACTLY or QUANT == .UP_TO;
                const max_elems: IDX = if (comptime has_max_elems) count_idx else 0;
                const has_byte_limit = QUANT == .UNTIL_ABSOLUTE_POSITION or QUANT == .UNTIL_READ_POSITION or QUANT == .UNTIL_END_OF_FREE_SPACE;
                const StopReason = enum { NONE, OUT_OF_SPACE, AT_LIMIT };
                var stop_reason: StopReason = .NONE;

                if (comptime USAGE == .COPY) {
                    if (comptime QUANT == .EXACTLY) {
                        const min_per_elem: IDX = @intCast(@max(AS_UINT.UINT_ELEM_COUNT, 1));
                        const low_bytes = std.math.mul(IDX, max_elems, min_per_elem) catch {
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but {d} varint elements of at least {d} bytes each overflows the index type {s}", .{ max_elems, min_per_elem, @typeName(IDX) });
                            }
                            return self.make_error(OP, Error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE, .no_extra_info(), .{}, RESULT);
                        };
                        const low_end = std.math.add(IDX, start_pos, low_bytes) catch {
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write end position {d} + {d} bytes overflows the index type {s}", .{ start_pos, low_bytes, @typeName(IDX) });
                            }
                            return self.make_error(OP, Error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE, .no_extra_info(), .{}, RESULT);
                        };
                        if (comptime HAS_UPPER_LIMIT) {
                            if (low_end > self.upper_limit) {
                                if (comptime SKIP_LIMIT_CHECKS) {
                                    return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write end position {d} is beyond the upper limit {d}", .{ low_end, self.upper_limit });
                                }
                                return self.make_error(OP, Error.BYTE_WRITER_WRITE_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(true, @intCast(low_end), self.upper_limit)), .{}, RESULT);
                            }
                        }
                        if (comptime !GROW_ALLOWED) {
                            const cap_now: IDX = num_cast(self.list.get_cap(), IDX);
                            if (low_end > cap_now) {
                                if (comptime SKIP_LIMIT_CHECKS) {
                                    return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write end position {d} is beyond the buffer capacity {d}", .{ low_end, cap_now });
                                }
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
                        const next_end = std.math.add(IDX, cur_pos, span) catch {
                            if (comptime SKIP_LIMIT_CHECKS and QUANT == .EXACTLY) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write end position {d} + {d} bytes overflows the index type {s}", .{ cur_pos, span, @typeName(IDX) });
                            } else if (comptime QUANT == .EXACTLY) {
                                self.record_written_extent(start_pos, total_bytes);
                                return self.make_error(OP, Error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE, .no_extra_info(), written_counts_from(total_bytes, total_elems), RESULT);
                            }
                            stop_reason = .OUT_OF_SPACE;
                            break;
                        };
                        if (comptime has_byte_limit) {
                            if (next_end > limit_pos) {
                                stop_reason = .AT_LIMIT;
                                break;
                            }
                        }
                        if (comptime HAS_UPPER_LIMIT) {
                            if (next_end > self.upper_limit) {
                                if (comptime QUANT == .EXACTLY) {
                                    if (comptime SKIP_LIMIT_CHECKS) {
                                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write end position {d} is beyond the upper limit {d}", .{ next_end, self.upper_limit });
                                    }
                                    self.record_written_extent(start_pos, total_bytes);
                                    return self.make_error(OP, Error.BYTE_WRITER_WRITE_BEYOND_UPPER_LIMIT, .upper_limit_violation(self.limit_violation_info(true, @intCast(next_end), self.upper_limit)), written_counts_from(total_bytes, total_elems), RESULT);
                                }
                                stop_reason = .AT_LIMIT;
                                break;
                            }
                        }
                        if (comptime (GROW_ALLOWED and QUANT != .UNTIL_END_OF_FREE_SPACE)) {
                            const cap_now: IDX = num_cast(self.list.get_cap(), IDX);
                            if (next_end > cap_now) self.grow_write_range(next_end, GROWTH_NEVER_FAILS);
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
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the exact write of {d} varint elements stopped early after {d} elements", .{ max_elems, total_elems });
                            }
                            self.record_written_extent(start_pos, total_bytes);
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
                                    if (comptime SKIP_LIMIT_CHECKS) {
                                        return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the write end position {d} is beyond the upper limit {d}", .{ next_end, self.upper_limit });
                                    }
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
                            if (comptime SKIP_LIMIT_CHECKS) {
                                return assert_unreachable(@src(), "op_never_clamps_or_exceeds_limits is set but the exact skip/view of {d} varint elements stopped early after {d} elements", .{ max_elems, total_elems });
                            }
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
                            if (end_pos > cap_now) self.grow_write_range(end_pos, GROWTH_NEVER_FAILS);
                        }
                        if (end_pos <= num_cast(self.list.get_cap(), IDX)) {
                            self.ensure_write_len(end_pos);
                        }
                    }
                }
            }

            self.record_write_op_extent(start_pos, total_bytes, USAGE);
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
            comptime EXTRA: ExtraWriteSettings,
            comptime ADVANCE: WriteOpAdvance,
            comptime GROW: WriteOpGrow(CAN_GROW),
            src: WriteOpSrc(USAGE, ELEM.Type()),
        ) anyerror!WriteOpResult(USAGE, ELEM, ENC) {
            return self.write_op_impl(.WRITE_OP, USAGE, ELEM, QUANT, count_or_void, LOC, offset_or_void, ENC, EXTRA, ADVANCE, GROW, src);
        }

        /// Reads full-width scalar values from reverse wire order. Input is gathered through
        /// the normal split-slice copy path, byte-swapped in suggested SIMD chunks, and stored
        /// directly into the destination; the final partial chunk uses the scalar codec.
        fn read_reversed_scalars(self: *Self, comptime T: type, dest: [*]T, count: IDX, read_pos: IDX, comptime OP: Op) anyerror!void {
            const INFO = ReverseScalarInfo(T);
            const LANES: IDX = @intCast(INFO.LANES);
            const T_SIZE: IDX = @intCast(@sizeOf(T));
            const CHUNK_BYTES: IDX = LANES * T_SIZE;
            var i: IDX = 0;
            if (comptime INFO.LANES > 1) {
                while (count - i >= LANES) : (i += LANES) {
                    var raw: INFO.VecU = undefined;
                    self.read_to_dest_at(read_pos + i * T_SIZE, CHUNK_BYTES, @ptrCast(&raw), .SAME_ORDER);
                    const swapped: INFO.VecU = @byteSwap(raw);
                    const dest_vec: *align(1) INFO.VecU = @ptrCast(dest + @as(usize, @intCast(i)));
                    dest_vec.* = swapped;
                }
            }
            while (i < count) : (i += 1) {
                try self.read_to_type(T, &dest[@intCast(i)], read_pos + i * T_SIZE, OP, .REVERSE);
            }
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
            const dest_bytes: [*]u8 = @ptrCast(dest);
            const leaf_bytes: usize = AS_UINT.UINT_SIZE_BYTES;
            var leaf_idx: usize = 0;
            while (leaf_idx < AS_UINT.UINT_ELEM_COUNT) : (leaf_idx += 1) {
                const off = leaf_idx * leaf_bytes;
                self.read_to_dest_at(
                    read_pos + num_cast(off, IDX),
                    num_cast(leaf_bytes, IDX),
                    dest_bytes + off,
                    .REVERSE,
                );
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
                if (comptime TRACK_WRITE_EXTENT) {
                    self.write_extent = if (self.write_extent > count) self.write_extent - count else 0;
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
            const res = try self.read_impl(.SEEK_READ_ABSOLUTE, .IGNORE, .bytes(), .EXACTLY, 0, LOC, @as(usize, @intCast(absolute_position)), .native_endian_byte_order, .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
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
            const res = try self.read_impl(OP, .IGNORE, .bytes(), .EXACTLY, 0, LOC, @as(usize, @intCast(offset)), .native_endian_byte_order, .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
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
            const res = try self.read_impl(OP, .IGNORE, .bytes(), .EXACTLY, 0, LOC, loc_offset, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.offset_from_original_pos_to_start_pos;
        }

        /// Reads exactly `count` bytes from the data into the destination, and advances the
        /// read position. Never performs partial reads. Endianness is ignored.
        pub inline fn read_n_bytes(self: *Self, count: IDX, dest: [*]u8) anyerror!void {
            assert_read(@src());
            _ = try self.read_impl(.READ_N_BYTES, .COPY, .bytes(), .EXACTLY, @intCast(count), .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, u8).to_dest(dest));
        }
        /// Reads up to `count` bytes from the data into the destination, and advances the
        /// read position. Partial reads are possible, and returns the number of bytes read. Endianness is ignored.
        pub inline fn read_up_to_n_bytes(self: *Self, count: IDX, dest: [*]u8) anyerror!IDX {
            assert_read(@src());
            const res = try self.read_impl(.READ_UP_TO_N_BYTES, .COPY, .bytes(), .UP_TO, @intCast(count), .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, u8).to_dest(dest));
            return res.bytes;
        }
        /// Number of unused bits above the value width in the last wire byte of a fixed-width
        /// (little/big endian) encoding of `T`. Nonzero only for types whose leaf bit width is
        /// not a multiple of 8 (u3, u21, u129, enum(u12), packed struct(u20), ...); types whose
        /// wire bytes are fully consumed (u24 in 3 bytes, f80 in 10, every byte-width type)
        /// return 0. Reads of types with nonzero padding follow
        /// `ExtraReadSettings.strict_non_byte_width_ints`.
        pub fn typed_wire_padding_bits(comptime T: type) u16 {
            const IO: TypedIoInfo = comptime typed_io_info(T);
            return @intCast((IO.leaf_wire_bytes * 8) - IO.value_bits);
        }
        /// Reads exactly one element of type `T` from the data into the destination, and
        /// advances the read position. Fixed-width encodings use the canonical wire form
        /// (see `typed_io_info`); varint encodings read as many bytes as the value needs.
        /// Never performs partial reads.
        pub inline fn read_type(self: *Self, comptime T: type, comptime ENCODE: OpEncoding, dest: *T) anyerror!BytesElements {
            assert_read(@src());
            return self.read_impl(.READ_TYPE, .COPY, .types(T), .EXACTLY, 1, .AT_READ_POS, {}, ENCODE, .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest_single(dest));
        }
        /// Reads up to `count` elements of type `T` from the data into the destination, and advances the
        /// read position. Never performs partial reads of individual elements, but may stop before `count` elements
        /// are read if there is not enough data. Errors cache the counts in `err_info`.
        pub inline fn read_up_to_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncoding, count: usize, dest: [*]T) anyerror!BytesElements {
            assert_read(@src());
            return self.read_impl(.READ_UP_TO_N_TYPES, .COPY, .types(T), .UP_TO, count, .AT_READ_POS, {}, ENCODE, .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest(dest));
        }
        /// Reads exactly `count` elements of type `T` from the data into the destination, and advances the
        /// read position. Never performs partial reads of individual elements.
        /// Does not advance the read position on error.
        pub inline fn read_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncoding, count: usize, dest: [*]T) anyerror!BytesElements {
            assert_read(@src());
            return self.read_impl(.READ_N_TYPES, .COPY, .types(T), .EXACTLY, count, .AT_READ_POS, {}, ENCODE, .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest(dest));
        }
        /// Reads exactly `count` bytes from the data into the destination, without advancing
        /// the read position. Never performs partial reads. Endianness is ignored.
        pub inline fn peek_n_bytes(self: *Self, count: IDX, dest: [*]u8) anyerror!void {
            assert_read(@src());
            _ = try self.read_impl(.PEEK_N_BYTES, .COPY, .bytes(), .EXACTLY, @intCast(count), .AT_READ_POS, {}, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, u8).to_dest(dest));
        }
        /// Reads exactly one element of type `T` from the data into the destination, without advancing
        /// the read position. Never performs partial reads. It CAN fill in partial values to the destination
        /// even if an error occurs.
        pub inline fn peek_type(self: *Self, comptime T: type, comptime ENCODE: OpEncoding, dest: *T) anyerror!BytesElements {
            assert_read(@src());
            return self.read_impl(.PEEK_TYPE, .COPY, .types(T), .EXACTLY, 1, .AT_READ_POS, {}, ENCODE, .{}, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest_single(dest));
        }
        /// Reads up to `count` bytes from the data into the destination, without advancing
        /// the read position. Partial reads are possible, and returns the number of bytes read. Endianness is ignored.
        pub inline fn peek_up_to_n_bytes(self: *Self, count: IDX, dest: [*]u8) anyerror!IDX {
            assert_read(@src());
            const res = try self.read_impl(.PEEK_UP_TO_N_BYTES, .COPY, .bytes(), .UP_TO, @intCast(count), .AT_READ_POS, {}, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, u8).to_dest(dest));
            return res.bytes;
        }
        /// Reads exactly `count` elements of type `T` from the data into the destination, without advancing
        /// the read position. Never performs partial reads of individual elements.
        pub inline fn peek_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncoding, count: usize, dest: [*]T) anyerror!BytesElements {
            assert_read(@src());
            return self.read_impl(.PEEK_N_TYPES, .COPY, .types(T), .EXACTLY, count, .AT_READ_POS, {}, ENCODE, .{}, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest(dest));
        }
        /// Reads up to `count` elements of type `T` from the data into the destination, without advancing
        /// the read position. Never performs partial reads of individual elements, and stops before `count`
        /// elements are read if there is not enough data.
        pub inline fn peek_up_to_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncoding, count: usize, dest: [*]T) anyerror!BytesElements {
            assert_read(@src());
            return self.read_impl(.PEEK_UP_TO_N_TYPES, .COPY, .types(T), .UP_TO, count, .AT_READ_POS, {}, ENCODE, .{}, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, ReadOpDest(.COPY, T).to_dest(dest));
        }
        /// Skips exactly `count` bytes to read in the data, and advances the
        /// read position. Never performs partial skips.
        pub inline fn skip_read_n_bytes(self: *Self, count: IDX) anyerror!void {
            assert_read(@src());
            _ = try self.read_impl(.SKIP_READ_N_BYTES, .IGNORE, .bytes(), .EXACTLY, @intCast(count), .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
        }
        /// Reads up to `count` bytes to read in the data, and advances the
        /// read position. Partial skips are possible, and returns the number of bytes skipped.
        pub inline fn skip_read_up_to_n_bytes(self: *Self, count: IDX) anyerror!IDX {
            assert_read(@src());
            const res = try self.read_impl(.SKIP_READ_UP_TO_N_BYTES, .IGNORE, .bytes(), .UP_TO, @intCast(count), .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.bytes;
        }
        /// Skips exactly one element of type `T` in the data, and advances the read position.
        /// Fixed-width encodings skip the element's canonical wire bytes; varint encodings
        /// skip as many bytes as the encoded value needs. Never advances the read position
        /// if an error occurs.
        pub inline fn skip_read_type(self: *Self, comptime T: type, comptime ENCODE: OpEncoding) anyerror!BytesElements {
            assert_read(@src());
            const OP_ENC: OpEncoding = comptime if (ENCODE.is_varint()) .VARINT_ENCODING else .native_endian_byte_order;
            return self.read_impl(.SKIP_READ_TYPE, .IGNORE, .types(T), .EXACTLY, 1, .AT_READ_POS, {}, OP_ENC, .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
        }
        /// Skips up to `count` elements of type `T` in the data, and advances the read position by that amount.
        /// Never performs partial skips of individual elements, and stops before `count` elements are skipped
        /// if there is not enough data.
        pub inline fn skip_read_up_to_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncoding, count: usize) anyerror!BytesElements {
            assert_read(@src());
            const OP_ENC: OpEncoding = comptime if (ENCODE.is_varint()) .VARINT_ENCODING else .native_endian_byte_order;
            return self.read_impl(.SKIP_READ_UP_TO_N_TYPES, .IGNORE, .types(T), .UP_TO, count, .AT_READ_POS, {}, OP_ENC, .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
        }
        /// Skips exactly `count` elements of type `T` in the data, and advances the read position by that amount.
        /// Never performs partial skips of individual elements and does not advance the read position on error.
        pub inline fn skip_read_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncoding, count: usize) anyerror!BytesElements {
            assert_read(@src());
            const OP_ENC: OpEncoding = comptime if (ENCODE.is_varint()) .VARINT_ENCODING else .native_endian_byte_order;
            return self.read_impl(.SKIP_READ_N_TYPES, .IGNORE, .types(T), .EXACTLY, count, .AT_READ_POS, {}, OP_ENC, .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
        }
        /// Advances the read position forward to the next byte position on the data buffer that
        /// is aligned to `alignment` bytes, measured from local position 0 (the start of the
        /// underlying list data). If the read position is already aligned, no bytes are skipped.
        /// `alignment` may be any value greater than zero; it does not need to be a power of two.
        /// Never advances the read position if an error occurs. Returns the number of bytes skipped.
        pub inline fn skip_read_to_align(self: *Self, alignment: usize) anyerror!IDX {
            assert_read(@src());
            assert_with_reason(alignment > 0, @src(), "alignment must be greater than zero", .{});
            const pos: usize = @intCast(self.local_read_pos);
            const rem = pos % alignment;
            const skip = if (rem == 0) 0 else alignment - rem;
            const count: IDX = std.math.cast(IDX, skip) orelse return self.make_error(.SKIP_READ_TO_ALIGN, Error.BYTE_READER_OUT_OF_DATA, .no_extra_info(), .{}, IDX);
            const res = try self.read_impl(.SKIP_READ_TO_ALIGN, .IGNORE, .bytes(), .EXACTLY, count, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.bytes;
        }
        /// Returns a slice (or 2 logical slices) of exactly `count` bytes directly in the data buffer, starting from the read position,
        /// without advancing the read position
        ///
        /// If reads remove bytes from buffer, future reads will invalidate the view.
        pub inline fn view_read_n_bytes(self: *Self, count: IDX) anyerror!ByteView {
            assert_read(@src());
            const res = try self.read_impl(.VIEW_READ_N_BYTES, .VIEW, .bytes(), .EXACTLY, @intCast(count), .AT_READ_POS, {}, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of up to `count` bytes directly in the data buffer, starting from the read position,
        /// without advancing the read position
        ///
        /// If reads remove bytes from buffer, future reads will invalidate the view.
        pub inline fn view_read_up_to_n_bytes(self: *Self, count: IDX) anyerror!ByteView {
            assert_read(@src());
            const res = try self.read_impl(.VIEW_READ_UP_TO_N_BYTES, .VIEW, .bytes(), .UP_TO, @intCast(count), .AT_READ_POS, {}, .native_endian_byte_order, .{}, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a contiguous view of up to `count` elements of type `T` directly in the data buffer, starting
        /// from the read position, without advancing the read position. Only complete elements are included.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        /// If reads remove bytes from buffer, future reads will invalidate the view.
        pub inline fn view_read_up_to_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncodingSkip, count: usize) anyerror!ElemViewContigOrByteView(T, ENCODE) {
            assert_read(@src());
            if (comptime ENCODE == .STATIC_LEN) assert_no_second_slice(@src());
            const res = try self.read_impl(.VIEW_READ_UP_TO_N_TYPES, .VIEW, .types(T), .UP_TO, count, .AT_READ_POS, {}, ENCODE.ENCODE(), .{}, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a contiguous view of exactly `count` elements of type `T` directly in the data buffer, starting
        /// from the read position, without advancing the read position.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        /// If reads remove bytes from buffer, future reads will invalidate the view.
        pub inline fn view_read_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncodingSkip, count: usize) anyerror!ElemViewContigOrByteView(T, ENCODE) {
            assert_read(@src());
            if (comptime ENCODE == .STATIC_LEN) assert_no_second_slice(@src());
            const res = try self.read_impl(.VIEW_READ_N_TYPES, .VIEW, .types(T), .EXACTLY, count, .AT_READ_POS, {}, ENCODE.ENCODE(), .{}, .KEEP_SAME_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of exactly `count` bytes directly in the data buffer, starting from the read position,
        /// and advances the read position.
        pub inline fn view_advance_read_n_bytes(self: *Self, count: IDX) anyerror!ByteView {
            assert_read(@src());
            assert_no_read_remove(@src());
            const res = try self.read_impl(.VIEW_ADVANCE_READ_N_BYTES, .VIEW, .bytes(), .EXACTLY, @intCast(count), .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of up to `count` bytes directly in the data buffer, starting from the read position,
        /// and advances the read position.
        pub inline fn view_advance_read_up_to_n_bytes(self: *Self, count: IDX) anyerror!ByteView {
            assert_read(@src());
            assert_no_read_remove(@src());
            const res = try self.read_impl(.VIEW_ADVANCE_READ_UP_TO_N_BYTES, .VIEW, .bytes(), .UP_TO, @intCast(count), .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a contiguous view of up to `count` elements of type `T` directly in the data buffer, starting
        /// from the read position, and advances the read position by the bytes viewed. Only complete elements are
        /// included.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        pub inline fn view_advance_read_up_to_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncodingSkip, count: usize) anyerror!ElemViewContigOrByteView(T, ENCODE) {
            assert_read(@src());
            if (comptime ENCODE == .STATIC_LEN) assert_no_second_slice(@src());
            assert_no_read_remove(@src());
            const res = try self.read_impl(.VIEW_ADVANCE_READ_UP_TO_N_TYPES, .VIEW, .types(T), .UP_TO, count, .AT_READ_POS, {}, ENCODE.ENCODE(), .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }
        /// Returns a contiguous view of exactly `count` elements of type `T` directly in the data buffer, starting
        /// from the read position, and advances the read position by the bytes viewed. Does not advance the read
        /// position on error.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        pub inline fn view_advance_read_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncodingSkip, count: usize) anyerror!ElemViewContigOrByteView(T, ENCODE) {
            assert_read(@src());
            if (comptime ENCODE == .STATIC_LEN) assert_no_second_slice(@src());
            assert_no_read_remove(@src());
            const res = try self.read_impl(.VIEW_ADVANCE_READ_N_TYPES, .VIEW, .types(T), .EXACTLY, count, .AT_READ_POS, {}, ENCODE.ENCODE(), .{}, .ADVANCE_READ_POS, DEFAULT_STREAM_IN, {});
            return res.view;
        }

        /// Seeks the write position to the specified absolute position relative to the very start of the original data.
        /// Returns the true byte offset from the current write position for cases where the
        /// origin wasn't the write position and/or the seek was clamped
        pub inline fn seek_write_absolute(self: *Self, absolute_position: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
            assert_write(@src());
            const BASE_LOC: OpLocation = .AT_ABSOLUTE_INDEX;
            const LOC: OpLocation = comptime if (CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) BASE_LOC.clamped() else BASE_LOC;
            const res = try self.write_op_impl(.SEEK_WRITE_ABSOLUTE, .IGNORE, .bytes(), .EXACTLY, 0, LOC, @as(usize, @intCast(absolute_position)), .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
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
            const res = try self.write_op_impl(OP, .IGNORE, .bytes(), .EXACTLY, 0, LOC, @as(usize, @intCast(offset)), .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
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
            const res = try self.write_op_impl(OP, .IGNORE, .bytes(), .EXACTLY, 0, LOC, loc_offset, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.offset_from_original_pos_to_start_pos;
        }

        /// Writes exactly `count` bytes from the source into the data, and advances the
        /// write position. Never performs partial writes. Endianness is ignored.
        pub inline fn write_n_bytes(self: *Self, count: IDX, src: [*]const u8) anyerror!void {
            assert_write(@src());
            _ = try self.write_op_impl(.WRITE_N_BYTES, .COPY, .bytes(), .EXACTLY, @intCast(count), .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, u8).from_src(src));
        }
        /// Writes up to `count` bytes from the source into the data, and advances the
        /// write position. Partial writes are possible, and returns the number of bytes written. Endianness is ignored.
        pub inline fn write_up_to_n_bytes(self: *Self, count: IDX, src: [*]const u8) anyerror!IDX {
            assert_write(@src());
            const res = try self.write_op_impl(.WRITE_UP_TO_N_BYTES, .COPY, .bytes(), .UP_TO, @intCast(count), .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, u8).from_src(src));
            return res.bytes;
        }
        /// Writes exactly one element of type `T` from the source into the data, and advances the
        /// write position. Never performs partial writes. Fixed-width encodings use the canonical
        /// wire form (zero padding bits); varint encodings write as many bytes as the value needs.
        pub inline fn write_type(self: *Self, comptime T: type, comptime ENCODE: OpEncoding, src: *const T) anyerror!BytesElements {
            assert_write(@src());
            return self.write_op_impl(.WRITE_TYPE, .COPY, .types(T), .EXACTLY, 1, .AT_WRITE_POS, {}, ENCODE, .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src_single(src));
        }
        /// Writes up to `count` elements of type `T` from the source into the data, and advances the
        /// write position. Never performs partial writes of individual elements, but may stop before `count` elements
        /// are written if there is not enough free space. Errors cache the counts in `err_info`.
        pub inline fn write_up_to_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncoding, count: usize, src: [*]const T) anyerror!BytesElements {
            assert_write(@src());
            return self.write_op_impl(.WRITE_UP_TO_N_TYPES, .COPY, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, ENCODE, .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src(src));
        }
        /// Writes exactly `count` elements of type `T` from the source into the data, and advances the
        /// write position. Never performs partial writes of individual elements.
        /// Does not advance the write position on error.
        pub inline fn write_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncoding, count: usize, src: [*]const T) anyerror!BytesElements {
            assert_write(@src());
            return self.write_op_impl(.WRITE_N_TYPES, .COPY, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, ENCODE, .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src(src));
        }

        /// Writes exactly `count` bytes from the source into the data, without advancing
        /// the write position. Never performs partial writes. Endianness is ignored.
        pub inline fn set_n_bytes(self: *Self, count: IDX, src: [*]const u8) anyerror!void {
            assert_write(@src());
            _ = try self.write_op_impl(.SET_N_BYTES, .COPY, .bytes(), .EXACTLY, @intCast(count), .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, u8).from_src(src));
        }
        /// Writes exactly one element of type `T` from the source into the data, without advancing
        /// the write position. Never performs partial writes.
        pub inline fn set_type(self: *Self, comptime T: type, comptime ENCODE: OpEncoding, src: *const T) anyerror!BytesElements {
            assert_write(@src());
            return self.write_op_impl(.SET_TYPE, .COPY, .types(T), .EXACTLY, 1, .AT_WRITE_POS, {}, ENCODE, .{}, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src_single(src));
        }
        /// Writes up to `count` bytes from the source into the data, without advancing
        /// the write position. Partial writes are possible, and returns the number of bytes written. Endianness is ignored.
        pub inline fn set_up_to_n_bytes(self: *Self, count: IDX, src: [*]const u8) anyerror!IDX {
            assert_write(@src());
            const res = try self.write_op_impl(.SET_UP_TO_N_BYTES, .COPY, .bytes(), .UP_TO, @intCast(count), .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, u8).from_src(src));
            return res.bytes;
        }
        /// Writes exactly `count` elements of type `T` from the source into the data, without advancing
        /// the write position. Never performs partial writes of individual elements.
        pub inline fn set_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncoding, count: usize, src: [*]const T) anyerror!BytesElements {
            assert_write(@src());
            return self.write_op_impl(.SET_N_TYPES, .COPY, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, ENCODE, .{}, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src(src));
        }
        /// Writes up to `count` elements of type `T` from the source into the data, without advancing
        /// the write position. Never performs partial writes of individual elements, and stops before `count`
        /// elements are written if there is not enough free space.
        pub inline fn set_up_to_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncoding, count: usize, src: [*]const T) anyerror!BytesElements {
            assert_write(@src());
            return self.write_op_impl(.SET_UP_TO_N_TYPES, .COPY, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, ENCODE, .{}, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, WriteOpSrc(.COPY, T).from_src(src));
        }

        /// Advances the write position by exactly `count` bytes without writing data. Never performs partial skips.
        pub inline fn skip_write_n_bytes(self: *Self, count: IDX) anyerror!void {
            assert_write(@src());
            _ = try self.write_op_impl(.SKIP_WRITE_N_BYTES, .IGNORE, .bytes(), .EXACTLY, @intCast(count), .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
        }
        /// Advances the write position by up to `count` bytes without writing data. Returns the number of bytes skipped.
        pub inline fn skip_write_up_to_n_bytes(self: *Self, count: IDX) anyerror!IDX {
            assert_write(@src());
            const res = try self.write_op_impl(.SKIP_WRITE_UP_TO_N_BYTES, .IGNORE, .bytes(), .UP_TO, @intCast(count), .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.bytes;
        }
        /// Advances the write position over exactly one element of type `T` without writing data.
        /// Fixed-width encodings advance by the element's canonical wire bytes; varint encodings
        /// advance over the bytes of an existing varint-encoded element already in the data.
        pub inline fn skip_write_type(self: *Self, comptime T: type, comptime ENCODE: OpEncodingSkip) anyerror!BytesElements {
            return self.write_op_impl(.SKIP_WRITE_TYPE, .IGNORE, .types(T), .EXACTLY, 1, .AT_WRITE_POS, {}, ENCODE.ENCODE(), .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
        }
        /// Advances the write position by up to `count` elements of type `T`. Stops on whole elements.
        pub inline fn skip_write_up_to_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncodingSkip, count: usize) anyerror!BytesElements {
            assert_write(@src());
            return self.write_op_impl(.SKIP_WRITE_UP_TO_N_TYPES, .IGNORE, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, ENCODE.ENCODE(), .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
        }
        /// Advances the write position by exactly `count` elements of type `T`.
        pub inline fn skip_write_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncodingSkip, count: usize) anyerror!BytesElements {
            assert_write(@src());
            return self.write_op_impl(.SKIP_WRITE_N_TYPES, .IGNORE, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, ENCODE.ENCODE(), .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
        }
        /// Advances the write position forward to the next byte position on the data buffer
        /// that is aligned to `alignment` bytes, measured from local position 0 (the start of
        /// the underlying list data). If the write position is already aligned, no bytes are
        /// skipped. `alignment` may be any value greater than zero; it does not need to be a
        /// power of two. Growable writers grow the list to fit the skipped bytes; fixed writers
        /// error if the aligned position exceeds the list capacity. Returns the number of bytes skipped.
        pub inline fn skip_write_to_align(self: *Self, alignment: usize) anyerror!IDX {
            assert_write(@src());
            assert_with_reason(alignment > 0, @src(), "alignment must be greater than zero", .{});
            const pos: usize = @intCast(self.local_write_pos);
            const rem = pos % alignment;
            const skip = if (rem == 0) 0 else alignment - rem;
            const count: IDX = std.math.cast(IDX, skip) orelse return self.make_error(.SKIP_WRITE_TO_ALIGN, Error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE, .no_extra_info(), .{}, IDX);
            const res = try self.write_op_impl(.SKIP_WRITE_TO_ALIGN, .IGNORE, .bytes(), .EXACTLY, count, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.bytes;
        }

        /// Returns a slice (or 2 logical slices) of exactly `count` bytes directly in the data buffer, starting from the write position,
        /// without advancing the write position.
        pub inline fn view_write_n_bytes(self: *Self, count: IDX) anyerror!ByteView {
            assert_write(@src());
            const res = try self.write_op_impl(.VIEW_WRITE_N_BYTES, .VIEW, .bytes(), .EXACTLY, @intCast(count), .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of up to `count` bytes directly in the data buffer, starting from the write position,
        /// without advancing the write position.
        pub inline fn view_write_up_to_n_bytes(self: *Self, count: IDX) anyerror!ByteView {
            assert_write(@src());
            const res = try self.write_op_impl(.VIEW_WRITE_UP_TO_N_BYTES, .VIEW, .bytes(), .UP_TO, @intCast(count), .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a contiguous view of up to `count` elements of type `T` directly in the data buffer, starting
        /// from the write position, without advancing the write position.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        pub inline fn view_write_up_to_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncodingSkip, count: usize) anyerror!ElemViewContigOrByteView(T, ENCODE) {
            assert_write(@src());
            if (comptime ENCODE == .STATIC_LEN) assert_no_second_slice(@src());
            const res = try self.write_op_impl(.VIEW_WRITE_UP_TO_N_TYPES, .VIEW, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, ENCODE.ENCODE(), .{}, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a contiguous view of exactly `count` elements of type `T` directly in the data buffer, starting
        /// from the write position, without advancing the write position.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        pub inline fn view_write_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncodingSkip, count: usize) anyerror!ElemViewContigOrByteView(T, ENCODE) {
            assert_write(@src());
            if (comptime ENCODE == .STATIC_LEN) assert_no_second_slice(@src());
            const res = try self.write_op_impl(.VIEW_WRITE_N_TYPES, .VIEW, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, ENCODE.ENCODE(), .{}, .KEEP_SAME_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of exactly `count` bytes directly in the data buffer, starting from the write position,
        /// and advances the write position.
        pub inline fn view_advance_write_n_bytes(self: *Self, count: IDX) anyerror!ByteView {
            assert_write(@src());
            const res = try self.write_op_impl(.VIEW_ADVANCE_WRITE_N_BYTES, .VIEW, .bytes(), .EXACTLY, @intCast(count), .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a slice (or 2 logical slices) of up to `count` bytes directly in the data buffer, starting from the write position,
        /// and advances the write position.
        pub inline fn view_advance_write_up_to_n_bytes(self: *Self, count: IDX) anyerror!ByteView {
            assert_write(@src());
            const res = try self.write_op_impl(.VIEW_ADVANCE_WRITE_UP_TO_N_BYTES, .VIEW, .bytes(), .UP_TO, @intCast(count), .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a contiguous view of up to `count` elements of type `T` directly in the data buffer, starting
        /// from the write position, and advances the write position by the bytes viewed.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        pub inline fn view_advance_write_up_to_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncodingSkip, count: usize) anyerror!ElemViewContigOrByteView(T, ENCODE) {
            assert_write(@src());
            if (comptime ENCODE == .STATIC_LEN) assert_no_second_slice(@src());
            const res = try self.write_op_impl(.VIEW_ADVANCE_WRITE_UP_TO_N_TYPES, .VIEW, .types(T), .UP_TO, count, .AT_WRITE_POS, {}, ENCODE.ENCODE(), .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
        /// Returns a contiguous view of exactly `count` elements of type `T` directly in the data buffer, starting
        /// from the write position, and advances the write position by the bytes viewed.
        ///
        /// Requires an underlying list that can return a single contiguous slice.
        pub inline fn view_advance_write_n_types(self: *Self, comptime T: type, comptime ENCODE: OpEncodingSkip, count: usize) anyerror!ElemViewContigOrByteView(T, ENCODE) {
            assert_write(@src());
            if (comptime ENCODE == .STATIC_LEN) assert_no_second_slice(@src());
            const res = try self.write_op_impl(.VIEW_ADVANCE_WRITE_N_TYPES, .VIEW, .types(T), .EXACTLY, count, .AT_WRITE_POS, {}, ENCODE.ENCODE(), .{}, .ADVANCE_WRITE_POS, DEFAULT_GROW, {});
            return res.view;
        }
    };
}
