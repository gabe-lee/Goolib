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
const Growth = Common.GrowthModel;
const FuncParamType = Common.FuncParamType;
const ErrorBehavior = Common.ErrorBehavior;
const AllocErr = Utils.Alloc.AllocErr;
const AllocSource = Root.Allocator.AllocSource;
const AllocAdapter = Root.Allocator.AllocatorAdapter;
const Endian = std.lang.Endian;
const SourceLoc = std.lang.SourceLocation;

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
const Order = GLS.Order;
const TraverserError = GLS.TraverserError;
const FindOneMode = GLS.FindOneMode;

pub const ByteReaderWriterMode = enum {
    /// Read data range `[0..list.get_len()]`, and stop when the end is reached
    READER_FIXED,
    /// Read data, but when the end is reached, attempt to fill the list
    /// with more data from th source stream `std.Io.Reader`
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
};

pub const ErrKind = enum {
    NONE,
    OUT_OF_DATA,
    UNEXPECTED_BYTES,
    INVALID_BOOL,
    INVALID_ENUM_TAG,
    INTEGER_OVERFLOW,
    STREAM_TOO_LONG,
    SCOPE_OVERFLOW,
    SCOPE_NOT_CONSUMED,
    NONZERO_PADDING,
    REFILL_FAILED,
    IO_FAILED,
    BUFFER_FULL, // useful if the same Diag is reused for writers
};

pub const Op = enum {
    NONE,
    TAKE,
    VIEW,
    READ,
    READ_EXACT,
    PEEK,
    SKIP,
    EXPECT,
    ALIGN,
    READ_INT,
    READ_STRUCT,
    READ_ENUM,
    READ_LEB128,
    SCOPE_BEGIN,
    SCOPE_END,
    REFILL,
    SEEK,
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
};

pub fn ByteReaderWriter(comptime LIST_DEF: ListDef, comptime RW_DEF: ReaderWriterDef) type {
    ct_assert_with_reason(LIST_DEF.ELEM == u8, @src(), "ByteReaderWriter is not compatible with any element type that is not `u8`, got `{s}`", .{@typeName(LIST_DEF.ELEM)});
    ct_assert_with_reason(LIST_DEF.OWNERSHIP == .OWNED_ALLOCATED or (RW_DEF.MODE != .READER_WITH_SOURCE_STREAM and RW_DEF.MODE != .READER_WRITER_WITH_GROW_ALLOCATOR and RW_DEF.MODE != .WRITER_WITH_GROW_ALLOCATOR), @src(), "cannot use a mode that grows the backing list when the backing list is not `.OWNED_ALLOCATED`, got `{s}`", .{@tagName(LIST_DEF.OWNERSHIP)});
    if (comptime RW_DEF.INDEX_TYPE_OVERRIDE) |IDX_OVER| ct_assert_with_reason(Type.type_is_unsigned_int(IDX_OVER), @src(), "override index type MUST be an unsigned integer type, got type `{s}`", .{@typeName(IDX_OVER)});
    return struct {
        const Self = @This();
        const List = ListSlice(LIST_DEF);
        const LIDX = LIST_DEF.IDX;
        const IDX = if (RW_DEF.INDEX_TYPE_OVERRIDE) |IDX_OVR| IDX_OVR else LIST_DEF.IDX;
        const GROWTH = RW_DEF.GROWTH_CHUNK_SIZE;
        const FORCE_READ_BEFORE_WRITE = RW_DEF.ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR;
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

        list: *List,
        /// Absolute position that the local read/write position are offset from.
        /// Propagated to child reader/writers. Acts as an absolute marker into the
        /// original data, regardless of streaming, read-discard mode, or sub-readers/sub-writers
        /// over slices of the original data.
        absolute_base_pos: IDX = 0,
        local_read_pos: if (READ) IDX else void = if (READ) 0 else {},
        local_write_pos: if (WRITE) IDX else void = if (WRITE) 0 else {},
        passed_alloc: PassedAlloc = PASSED_ALLOC_NIL,
        /// If in `.READER_WITH_SOURCE_STREAM` mode, this is the source std.Io.Reader
        /// that will be drawn from to fill the list with more data if there is not enough to read from.
        source_stream: SourceStream = SOURCE_STREAM_NIL,
        endian: Endian = .little,
        err_info: ?ErrorInfo = null,

        pub const ErrorInfo = struct {
            /// absolute byte offset the error occured at
            offset: IDX = 0,

            /// Coarse error classification
            err_kind: ErrKind = .NONE,

            /// What operation caused the error.
            op: Op = .NONE,

            /// Bytes the operation needed in order to succeed
            expected_len: IDX = 0,

            /// Bytes actually available at the failure point
            available_len: IDX = 0,

            /// Exact byte sequence expected for content checks.
            expected_bytes: []const u8 = "",

            /// Inline copy of the bytes actually found.
            got_bytes: SavedBytes = .{},

            /// Raw scalar value for value reads/writes
            got_value: u64 = 0,

            /// Underlying error, if any
            cause: ?anyerror = null,

            pub const SavedBytes = struct {
                bytes: [ERR_SAVED_BYTES]u8 = @splat(0),
                len: u8 = 0,

                pub fn slice(self: *const SavedBytes) []const u8 {
                    return self.bytes[0..self.len];
                }

                pub fn from(src: []const u8) SavedBytes {
                    var out: SavedBytes = .{};
                    const n = @min(src.len, ERR_SAVED_BYTES);
                    @memcpy(out.bytes[0..n], src[0..n]);
                    out.len = @intCast(n);
                    return out;
                }
            };
        };

        pub const InitExtraOpts = struct {
            endian: Endian = .little,
            absolute_base_position: IDX = 0,
        };

        fn assert_read(comptime src: SourceLoc) void {
            ct_assert_with_reason(READ, src, "not in a read mode", .{});
        }
        fn assert_write(comptime src: SourceLoc) void {
            ct_assert_with_reason(WRITE, src, "not in a write mode", .{});
        }
        fn assert_can_grow(comptime src: SourceLoc) void {
            ct_assert_with_reason(CAN_GROW, src, "not in a growble mode", .{});
        }

        pub fn init(list: *List, passed_alloc: PassedAlloc, source_stream: SourceStream, extra: InitExtraOpts) Self {
            return Self{
                .list = list,
                .passed_alloc = passed_alloc,
                .source_stream = source_stream,
                .absolute_base_pos = extra.absolute_base_position,
                .endian = extra.endian,
            };
        }

        fn make_error(self: *Self, op: Op, kind: ErrKind, external_err: ?anyerror) void {
            // TODO
        }

        fn fill_from_stream(self: *Self, min_bytes: IDX, comptime REQUIRE_MIN: bool) anyerror!void {
            // TODO
        }

        inline fn available_to_read_without_stream_in(self: *const Self) IDX {
            return num_cast(self.list.get_len() - num_cast(self.local_read_pos, LIDX), IDX);
        }

        inline fn read_n_to_dest(self: *Self, start: IDX, n: IDX, dest: [*]u8) void {
            return self.read_to_dest(start, start + n, dest);
        }

        fn read_to_dest(self: *Self, start: IDX, end_excl: IDX, dest: [*]u8) void {
            const read_start = num_cast(self.local_read_pos, LIDX);
            const read_end = read_start + num_cast(bytes, LIDX);
            const slices = self.list.zig_split_slices_in_order_const(read_start, read_end);
            @memcpy(dest[0..slices[0].len], slices[0]);
            if (comptime SECOND_SLICE) {
                if (slices[1].len > 0) {
                    @memcpy(dest[slices[0].len..(slices[0].len + slices[1].len)], slices[1]);
                }
            }
        }

        inline fn advance_read_pos(self: *Self, count: IDX) void {
            if (comptime READS_REMOVE_BYTES) {
                self.list.delete_range(0, num_cast(count, LIDX));
                self.absolute_base_pos += count;
            } else {
                self.local_read_pos += count;
            }
        }

        pub fn read_n(self: *Self, bytes: IDX, dest: [*]u8) anyerror!void {
            assert_read(@src());
            const available_now = self.available_to_read_without_stream_in();
            if (available_now < bytes) {
                if (comptime HAS_SOURCE_STREAM) {
                    const extra_needed = bytes - available_now;
                    self.fill_from_stream(extra_needed, true) catch |e| {
                        self.make_error(.READ_EXACT, .OUT_OF_DATA, e);
                        return e;
                    };
                } else {
                    self.make_error(.READ_EXACT, .OUT_OF_DATA, null);
                    return error.BYTE_READER_OUT_OF_DATA;
                }
            }
            if (comptime FORCE_READ_BEFORE_WRITE) {
                // CHECKPOINT
                // TODO Check if read would exceed write pos.
            }
            self.read_n_to_dest(self.local_read_pos, bytes, dest);
            self.advance_read_pos(bytes);
        }
    };
}
