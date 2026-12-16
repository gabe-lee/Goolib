// //! //TODO Documentation
// //! #### License: Zlib

// // zlib license
// //
// // Copyright (c) 2025-2026, Gabriel Lee Anderson <gla.ander@gmail.com>
// //
// // This software is provided 'as-is', without any express or implied
// // warranty. In no event will the authors be held liable for any damages
// // arising from the use of this software.
// //
// // Permission is granted to anyone to use this software for any purpose,
// // including commercial applications, and to alter it and redistribute it
// // freely, subject to the following restrictions:
// //
// // 1. The origin of this software must not be misrepresented; you must not
// //    claim that you wrote the original software. If you use this software
// //    in a product, an acknowledgment in the product documentation would be
// //    appreciated but is not required.
// // 2. Altered source versions must be plainly marked as such, and must not be
// //    misrepresented as being the original software.

// const std = @import("std");
// const build = @import("builtin");

// /// std imports
// const Allocator = std.mem.Allocator;
// const DEBUG = std.debug.print;
// const math = std.math;

// /// Goolib imports
// const Root = @import("./_root.zig");
// const Cast = Root.Cast;
// const Type = Root.Types;
// const Math = Root.Math;
// const PowerOf2 = Math.PowerOf2;
// const KindInfo = Type.KindInfo;
// const Assert = Root.Assert;
// const Utils = Root.Utils;
// const Common = Root.CommonTypes;
// const Test = Root.Testing;
// const dummy_alloc = Root.Allocator.Dummy.allocator_panic_free_noop;
// const Random = std.Random;
// const Io = std.Io;
// const Growth = Common.GrowthModel;
// const FuncParamType = Common.FuncParamType;
// const ErrorBehavior = Common.ErrorBehavior;
// const AllocErr = Utils.Alloc.AllocErr;
// const AllocSource = Root.Allocator.AllocSource;
// const AllocAdapter = Root.Allocator.AllocatorAdapter;
// const Endian = std.lang.Endian;
// const SourceLoc = std.lang.SourceLocation;

// const assert_with_reason = Assert.assert_with_reason;
// const assert_with_reason_debug_only = Assert.assert_with_reason_debug_only;
// const assert_unreachable = Assert.assert_unreachable;
// const assert_unreachable_err = Assert.assert_unreachable_err;
// const assert_unreachable_err_always_panic = Assert.assert_unreachable_err_always_panic;
// const ct_assert_with_reason = Assert.ct_assert_with_reason;
// const ct_assert_with_reason_debug_only = Assert.ct_assert_with_reason_debug_only;
// const ct_assert_unreachable = Assert.ct_assert_unreachable;
// const ct_assert_unreachable_err = Assert.ct_assert_unreachable_err;
// const num_cast = Cast.num_cast;
// const real_type_of = Type.real_type_of;
// const real_type = Type.real_type;
// const real_cast = Cast.real_cast;
// const kind_info = KindInfo.get_kind_info;

// const GLS = Root.ListSlice;
// const ListDef = GLS.ListDef;
// const ListSlice = GLS.ListSlice;
// const QuicksortSettings = GLS.QuicksortSettings;
// const AllocMode = GLS.AllocMode;
// const GrowthMode = GLS.GrowthMode;
// const ReturnMode = GLS.ReturnMode;
// const DeleteMode = GLS.DeleteMode;
// const DeleteReturnMode = GLS.DeleteReturnMode;
// const FilterMode = GLS.FilterMode;
// const TrackMaxStackMode = GLS.TrackMaxStackMode;
// const TraverserError = GLS.TraverserError;
// const FindOneMode = GLS.FindOneMode;

// pub const ByteReaderWriterMode = enum {
//     /// Read data range `[0..list.get_len()]`, and stop when the end is reached
//     READER_FIXED,
//     /// Read data, but when the end is reached, attempt to fill the list
//     /// with more data from the source stream `std.Io.Reader`
//     READER_WITH_SOURCE_STREAM,
//     /// Write data in the range `[0..list.get_cap()]`, disallow writing beyond cap.
//     /// This will grow the list data len for writes beyond `list.get_len()`
//     WRITER_FIXED,
//     /// Write data unbounded, and when the end is reached, grow the list in chunks to support
//     /// further writes.
//     WRITER_WITH_GROW_ALLOCATOR,
//     /// Both a read cursor and write cursor. Read in the range `[0..list.get_len()]`,
//     /// and write in the range `[0..list.get_cap()]` (growing list data len if needed)
//     READER_WRITER_FIXED,
//     /// Both a read cursor and write cursor. Read in range `[0..list.get_len()]`,
//     /// and write unbounded. When the end is reached, grow the list in chunks to support
//     /// further writes.
//     ///
//     /// Because there is no clear logical way to automatically combine the manual writes and
//     /// a source stream `std.Io.Reader` like `.READER_WITH_SOURCE_STREAM` mode, if you want to manually write
//     /// AND have a source stream, you must manually write in the source stream data.
//     READER_WRITER_WITH_GROW_ALLOCATOR,

//     pub fn to_fixed(comptime self: ByteReaderWriterMode) ByteReaderWriterMode {
//         return switch (comptime self) {
//             .READER_WITH_SOURCE_STREAM => .READER_FIXED,
//             .READER_WRITER_WITH_GROW_ALLOCATOR => .READER_WRITER_FIXED,
//             .WRITER_WITH_GROW_ALLOCATOR => .WRITER_FIXED,
//             else => self,
//         };
//     }
// };

// pub const ErrKind = enum {
//     NONE,
//     UNEXPECTED_BYTES,
//     INVALID_BOOL,
//     INVALID_ENUM_TAG,
//     INTEGER_OVERFLOW,
//     STREAM_TOO_LONG,
//     SCOPE_OVERFLOW,
//     SCOPE_NOT_CONSUMED,
//     NONZERO_PADDING,
//     REFILL_FAILED,
//     IO_FAILED,
//     BUFFER_FULL, // useful if the same Diag is reused for writers
//     //
//     OUT_OF_DATA,
//     STREAM_READ_ERROR,
//     READ_BEYOND_WRITE_POS,
//     SEEK_BEFORE_DATA_START,
//     SEEK_BEYOND_DATA_END,
// };

// pub const Op = enum {
//     NONE,
//     READ_N,
//     READ_UP_TO_N,
//     PEEK_N,
//     PEEK_UP_TO_N,
//     SKIP_READ_N,
//     SKIP_READ_UP_TO_N,
//     SKIP_READ_TO_ALIGN,
//     SUB_READ_N,
//     SUB_READ_UP_TO_N,
//     SUB_READ_WRITE_N_FROM_READ_POS,
//     SUB_READ_WRITE_UP_TO_N_FROM_READ_POS,
// };

// pub const ReaderWriterDef = struct {
//     /// The mode to operate in
//     MODE: ByteReaderWriterMode,
//     /// If in one of the READER + WRITER modes, this forces the read cursor to remain under the write cursor
//     /// at all times. Attempting to read/seek beyond the write cursor will stop early,
//     /// and attempting to seek the write cursor backward to before the read cursor will force the read cursor to
//     /// chang its position (this can lead to unintended side effects)
//     ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR: bool = false,
//     /// In modes that grow the list, the list will grow by AT LEAST this many bytes at a time,
//     /// and AT MOST grow by `EXTRA_SPACE_REQUIRED_FOR_WRITE + GROWTH_CHUNK_SIZE`
//     GROWTH_CHUNK_SIZE: comptime_int = 256,
//     /// How many bytes errors copy over into a fixed size buffer on the ErrorInfo struct
//     ERROR_INFO_SAVED_BYTES: comptime_int = 8,
//     /// If set to true, all read operations physically remove the bytes read from the
//     /// beginning of the backing list. Seeking the read position backward is impossible.
//     ///
//     /// A ListSlice in `.RING_BUFFER` mode will have better performance with this setting.
//     READS_REMOVE_BYTES_FROM_START_OF_LIST: bool = false,
//     /// Override the index type from the ListSlice with a different index type for the ByteReaderWriter
//     INDEX_TYPE_OVERRIDE: ?type = null,

//     pub fn to_sub_reader(comptime self: ReaderWriterDef) ReaderWriterDef {
//         return ReaderWriterDef{
//             .MODE = .READER_FIXED,
//             .ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR = false,
//             .GROWTH_CHUNK_SIZE = 0,
//             .ERROR_INFO_SAVED_BYTES = self.ERROR_INFO_SAVED_BYTES,
//             .READS_REMOVE_BYTES_FROM_START_OF_LIST = false,
//             .INDEX_TYPE_OVERRIDE = self.INDEX_TYPE_OVERRIDE,
//         };
//     }

//     pub fn to_sub_writer(comptime self: ReaderWriterDef) ReaderWriterDef {
//         return ReaderWriterDef{
//             .MODE = .WRITER_FIXED,
//             .ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR = false,
//             .GROWTH_CHUNK_SIZE = 0,
//             .ERROR_INFO_SAVED_BYTES = self.ERROR_INFO_SAVED_BYTES,
//             .READS_REMOVE_BYTES_FROM_START_OF_LIST = false,
//             .INDEX_TYPE_OVERRIDE = self.INDEX_TYPE_OVERRIDE,
//         };
//     }

//     pub fn to_sub_reader_writer(comptime self: ReaderWriterDef) ReaderWriterDef {
//         return ReaderWriterDef{
//             .MODE = .READER_WRITER_FIXED,
//             .ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR = self.ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR,
//             .GROWTH_CHUNK_SIZE = 0,
//             .ERROR_INFO_SAVED_BYTES = self.ERROR_INFO_SAVED_BYTES,
//             .READS_REMOVE_BYTES_FROM_START_OF_LIST = false,
//             .INDEX_TYPE_OVERRIDE = self.INDEX_TYPE_OVERRIDE,
//         };
//     }
// };

// pub fn ByteReaderWriter(comptime LIST_DEF: ListDef, comptime RW_DEF: ReaderWriterDef) type {
//     ct_assert_with_reason(LIST_DEF.ELEM == u8, @src(), "ByteReaderWriter is not compatible with any element type that is not `u8`, got `{s}`", .{@typeName(LIST_DEF.ELEM)});
//     ct_assert_with_reason(LIST_DEF.OWNERSHIP == .OWNED_ALLOCATED or (RW_DEF.MODE != .READER_WITH_SOURCE_STREAM and RW_DEF.MODE != .READER_WRITER_WITH_GROW_ALLOCATOR and RW_DEF.MODE != .WRITER_WITH_GROW_ALLOCATOR), @src(), "cannot use a mode that grows the backing list when the backing list is not `.OWNED_ALLOCATED`, got mode `{s}` with ownership `{s}`", .{ @tagName(RW_DEF.MODE), @tagName(LIST_DEF.OWNERSHIP) });
//     ct_assert_with_reason((RW_DEF.MODE != .READER_WRITER_FIXED and RW_DEF.MODE != .READER_WRITER_WITH_GROW_ALLOCATOR and RW_DEF.MODE != .WRITER_FIXED and RW_DEF.MODE != .WRITER_WITH_GROW_ALLOCATOR) or (LIST_DEF.OWNERSHIP != .REFERENCED_IMMUTABLE), @src(), "cannot use a mode that writes to the list when the backing list is `.REFERENCED_IMMUTABLE`, got mode `{s}`", .{@tagName(RW_DEF.MODE)});
//     if (comptime RW_DEF.INDEX_TYPE_OVERRIDE) |IDX_OVER| ct_assert_with_reason(Type.type_is_unsigned_int(IDX_OVER), @src(), "override index type MUST be an unsigned integer type, got type `{s}`", .{@typeName(IDX_OVER)});
//     return struct {
//         const Self = @This();
//         const List = ListSlice(LIST_DEF);
//         const LIDX = LIST_DEF.IDX;
//         const IDX = if (RW_DEF.INDEX_TYPE_OVERRIDE) |IDX_OVR| IDX_OVR else LIST_DEF.IDX;
//         const SIDX = @Int(.signed, @min(@bitSizeOf(IDX) + 1, @bitSizeOf(usize)));
//         const GROWTH = RW_DEF.GROWTH_CHUNK_SIZE;
//         const FORCE_READ_BEFORE_WRITE = READ and WRITE and RW_DEF.ENFORCE_READ_CURSOR_BEFORE_WRITE_CURSOR;
//         const READS_REMOVE_BYTES = RW_DEF.READS_REMOVE_BYTES_FROM_START_OF_LIST;
//         const ERR_SAVED_BYTES = RW_DEF.ERROR_INFO_SAVED_BYTES;
//         const READ = switch (RW_DEF.MODE) {
//             .READER_FIXED, .READER_WITH_SOURCE_STREAM, .READER_WRITER_FIXED, .READER_WRITER_WITH_GROW_ALLOCATOR => true,
//             else => false,
//         };
//         const WRITE = switch (RW_DEF.MODE) {
//             .READER_WRITER_FIXED, .READER_WRITER_WITH_GROW_ALLOCATOR, .WRITER_FIXED, .WRITER_WITH_GROW_ALLOCATOR => true,
//             else => false,
//         };
//         const CAN_GROW = switch (RW_DEF.MODE) {
//             .READER_WITH_SOURCE_STREAM, .READER_WRITER_WITH_GROW_ALLOCATOR, .WRITER_WITH_GROW_ALLOCATOR => true,
//             else => false,
//         };
//         const SECOND_SLICE = LIST_DEF.INDEX_LAYOUT != .SERIAL_INDEXES;
//         const HAS_SOURCE_STREAM = RW_DEF.MODE == .READER_WITH_SOURCE_STREAM;
//         const SourceStream = if (HAS_SOURCE_STREAM) *std.Io.Reader else void;
//         const SOURCE_STREAM_NIL: SourceStream = if (HAS_SOURCE_STREAM) undefined else {};
//         const PassedAlloc = if (CAN_GROW) List.Alloc.PassedAlloc else void;
//         const PASSED_ALLOC_NIL: PassedAlloc = if (CAN_GROW) List.Alloc.NilPassedAlloc else {};

//         /// The backing data itself. This may be the original data or a sub-slice of the original data.
//         list: *List,
//         /// Absolute position that the local read/write position are offset from.
//         /// Propagated to child reader/writers. Acts as an absolute marker into the
//         /// original data, regardless of streaming, read-discard mode, or sub-readers/sub-writers
//         /// over slices of the original data.
//         absolute_base_pos: IDX = 0,
//         /// Local read position relative to the List/Slice index 0 (this may not be relative to the
//         /// actual start of the original data if using mode `.READS_REMOVE_BYTES_FROM_START_OF_LIST` or if
//         /// this reader is a sub-reader of another)
//         local_read_pos: if (READ) IDX else void = if (READ) 0 else {},
//         /// Local write position relative to the List/Slice index 0 (this may not be relative to the
//         /// actual start of the original data if using mode `.READS_REMOVE_BYTES_FROM_START_OF_LIST` or if
//         /// this writer is a sub-writer of another)
//         local_write_pos: if (WRITE) IDX else void = if (WRITE) 0 else {},
//         /// The 'passed allocator' type needed by the ListSlice, if any. It is cached here for ergonomics,
//         /// the user must be aware of what methods may grow the list and allocate.
//         passed_alloc: PassedAlloc = PASSED_ALLOC_NIL,
//         /// If in `.READER_WITH_SOURCE_STREAM` mode, this is the source std.Io.Reader
//         /// that will be drawn from to fill the list with more data if there is not enough to read from.
//         source_stream: SourceStream = SOURCE_STREAM_NIL,
//         /// The endianness the read data from the source in.
//         read_endian: Endian = .little,
//         /// The endianness to write data to the dest in.
//         write_endian: Endian = .little,
//         /// Info about any error that occured during the previous operation. It gets reset at the
//         /// beginning of each new operation, but is safe to copy.
//         err_info: ?ErrorInfo = null,

//         const SubReaderList = List.SliceConst;
//         const SubWriterList = List.Slice;
//         const SubReader = if (READ) ByteReaderWriter(SubReaderList, RW_DEF.to_sub_reader()) else void;
//         const SubWriter = if (WRITE) ByteReaderWriter(SubWriterList, RW_DEF.to_sub_writer()) else void;
//         const SubReaderWriter = if (READ and WRITE) ByteReaderWriter(SubWriterList, RW_DEF.to_sub_reader_writer()) else void;

//         pub const ErrorInfo = struct {
//             /// absolute byte offset the error occured at
//             offset: IDX = 0,

//             /// Coarse error classification
//             err_kind: ErrKind = .NONE,

//             /// What operation caused the error.
//             op: Op = .NONE,

//             /// Bytes the operation needed in order to succeed
//             required_len: IDX = 0,

//             /// Bytes actually available at the failure point
//             available_len: IDX = 0,

//             /// Exact byte sequence expected for content checks.
//             expected_bytes: []const u8 = "",

//             /// Inline copy of the bytes actually found.
//             found_bytes: SavedBytes = .{},

//             /// Underlying error
//             err: anyerror = null,

//             pub const SavedBytes = struct {
//                 bytes: [ERR_SAVED_BYTES]u8 = @splat(0),
//                 len: u8 = 0,

//                 pub fn slice(self: *const SavedBytes) []const u8 {
//                     return self.bytes[0..self.len];
//                 }

//                 pub fn from(src: [2][]const u8) SavedBytes {
//                     var out: SavedBytes = .{};
//                     const n1: usize = @min(src[0].len, ERR_SAVED_BYTES);
//                     @memcpy(out.bytes[0..n1], src[0][0..n1]);
//                     out.len = @intCast(n1);
//                     if (comptime SECOND_SLICE) {
//                         const lim2: usize = ERR_SAVED_BYTES - n1;
//                         const n2: usize = @min(src[1].len, lim2);
//                         @memcpy(out.bytes[n1 .. n1 + n2], src[1][0..n2]);
//                         out.len += @intCast(n2);
//                     }
//                     return out;
//                 }
//             };
//         };

//         pub const InitExtraOpts = struct {
//             endian: Endian = .little,
//             absolute_base_position: IDX = 0,
//         };

//         inline fn clear_err(self: *Self) void {
//             self.err_info = null;
//         }

//         inline fn assert_read(comptime src: SourceLoc) void {
//             ct_assert_with_reason(READ, src, "not in a read mode", .{});
//         }
//         inline fn assert_write(comptime src: SourceLoc) void {
//             ct_assert_with_reason(WRITE, src, "not in a write mode", .{});
//         }
//         inline fn assert_can_grow(comptime src: SourceLoc) void {
//             ct_assert_with_reason(CAN_GROW, src, "not in a growble mode", .{});
//         }
//         inline fn assert_no_read_remove(comptime src: SourceLoc) void {
//             ct_assert_with_reason(!READ or !READS_REMOVE_BYTES, src, "not available when read operations remove bytes from the beginning of the list", .{});
//         }
//         inline fn assert_stream_in(comptime src: SourceLoc) void {
//             ct_assert_with_reason(HAS_SOURCE_STREAM, src, "only available in `.READER_WITH_SOURCE_STREAM` mode when a std.Io.Reader source is given to stream additional data in as needed", .{});
//         }

//         inline fn abs_read(self: Self) IDX {
//             return self.absolute_base_pos + self.local_read_pos;
//         }

//         inline fn abs_write(self: Self) IDX {
//             return self.absolute_base_pos + self.local_write_pos;
//         }

//         pub fn init(list: *List, passed_alloc: PassedAlloc, source_stream: SourceStream, extra: InitExtraOpts) Self {
//             return Self{
//                 .list = list,
//                 .passed_alloc = passed_alloc,
//                 .source_stream = source_stream,
//                 .absolute_base_pos = extra.absolute_base_position,
//                 .endian = extra.endian,
//             };
//         }

//         inline fn make_error(self: *Self, offset: IDX, op: Op, kind: ErrKind, avalable_len: IDX, required_len: IDX, expected_bytes: ?[]const u8, found_bytes: [2][]const u8, err: anyerror, comptime PAYLOAD: type) anyerror!PAYLOAD {
//             if (self.err_info == null) {
//                 self.err_info = ErrorInfo{
//                     .err = err,
//                     .err_kind = kind,
//                     .op = op,
//                     .offset = offset,
//                     .available_len = avalable_len,
//                     .required_len = required_len,
//                     .expected_bytes = if (expected_bytes) |exp| exp else &.{},
//                     .found_bytes = .from(found_bytes),
//                 };
//                 return err;
//             }
//         }

//         const ErrorAndCount = struct {
//             err: ?anyerror = null,
//             count: IDX = 0,

//             pub fn new_err(e: anyerror) ErrorAndCount {
//                 return ErrorAndCount{ .err = e };
//             }
//             pub fn new_err_count(e: anyerror, cnt: IDX) ErrorAndCount {
//                 return ErrorAndCount{ .err = e, .count = cnt };
//             }
//             pub fn new_count(cnt: IDX) ErrorAndCount {
//                 return ErrorAndCount{ .count = cnt };
//             }

//             pub fn has_err(self: ErrorAndCount) bool {
//                 return self.err != null;
//             }
//         };

//         fn fill_from_stream(self: *Self, want_bytes: IDX) ErrorAndCount {
//             if (self.list.get_unused_space() < num_cast(want_bytes, LIDX)) {
//                 const grow = want_bytes + RW_DEF.GROWTH_CHUNK_SIZE;
//                 self.list.grow(self.list.get_len() + grow, .GROW_EXACT_NEEDED, self.passed_alloc);
//             }
//             const unused_slices = self.list.zig_split_slices_in_order_unused();
//             const need_read_1 = @min(num_cast(unused_slices[0].len, IDX), want_bytes);
//             const need_read_2 = want_bytes - need_read_1;
//             const got_read_1 = @as(*std.Io.Reader, self.source_stream).readSliceShort(unused_slices[0][0..need_read_1]) catch |e| return .new_err(e);
//             self.list.incr_len_unchecked(@intCast(got_read_1));
//             const got_read_2 = if (got_read_1 == need_read_1 and need_read_2 > 0) (@as(*std.Io.Reader, self.source_stream).readSliceShort(unused_slices[1][0..need_read_2]) catch |e| return .new_err_count(e, got_read_1)) else 0;
//             self.list.incr_len_unchecked(@intCast(got_read_2));
//             const got_read = num_cast(got_read_1 + got_read_2, IDX);
//             return .new_count(got_read);
//         }

//         inline fn available_to_read_without_stream_in(self: *const Self) IDX {
//             return num_cast(self.list.get_len() - num_cast(self.local_read_pos, LIDX), IDX);
//         }

//         fn copy_to_dest(comptime USE_SIMD: bool, comptime SECOND_SLICE_POSSIBLE: bool, noalias src_1: [*]const u8, len_1: usize, noalias src_2: [*]const u8, len_2: usize, noalias dst: [*]u8, comptime REVERSE: bool) void {
//             std.simd.reverseOrder(vec: anytype)
//             if (comptime REVERSE) {
//                 if (comptime USE_SIMD) {
//                     const total_len = len_1 + len_2;
//                     const src_vec_1: [*]align(1) const @Vector(SIMD_SIZE, u8) = @ptrCast(src_1);
//                     const vec_len_1 = len_1 >> SIMD_COUNT_SHIFT;
//                     const vec_scalar_len_1 = len_1 & ~SIMD_SUB_COUNT_MASK;
//                     const src_scalar_1: [*]align(1) const @Vector(SIMD_SIZE, u8) = @ptrCast(src_1 + vec_scalar_len_1);
//                     const scalar_len_1 = len_1 & SIMD_SUB_COUNT_MASK;
//                     const dst_vec_1_offset = total_len - vec_scalar_len_1;
//                     const dst_vec_1: [*]align(1) @Vector(SIMD_SIZE, u8) = @ptrCast(dst + dst_vec_1_offset);
//                     const dst_scalar_1_offset = dst_vec_1_offset - scalar_len_1;
//                     const dst_scalar_1: [*]align(1) @Vector(SIMD_SIZE, u8) = @ptrCast(dst + dst_scalar_1_offset);
//                     var s: usize = 0;
//                     var d: usize = vec_len_1;
//                     while (s < vec_len_1) {
//                         d -= 1;
//                         dst_vec_1[d] = @shuffle(u8, src_vec_1[s], undefined, SIMD_REV_MASK);
//                         s += 1;
//                     }
//                     s = 0;
//                     d = scalar_len_1;
//                     while (s < scalar_len_1) {
//                         d -= 1;
//                         dst_scalar_1[d] = src_scalar_1[s];
//                         s += 1;
//                     }
//                     if (comptime SECOND_SLICE_POSSIBLE) {
//                         const src_vec_2: [*]align(1) const @Vector(SIMD_SIZE, u8) = @ptrCast(src_2);
//                         const vec_len_2 = len_2 >> SIMD_COUNT_SHIFT;
//                         const vec_scalar_len_2 = len_2 & ~SIMD_SUB_COUNT_MASK;
//                         const src_scalar_2: [*]align(1) const @Vector(SIMD_SIZE, u8) = @ptrCast(src_2 + vec_scalar_len_2);
//                         const scalar_len_2 = len_2 & SIMD_SUB_COUNT_MASK;
//                         const dst_vec_2_offset = dst_scalar_1_offset - vec_scalar_len_2;
//                         const dst_vec_2: [*]align(1) @Vector(SIMD_SIZE, u8) = @ptrCast(dst + dst_vec_2_offset);
//                         const dst_scalar_2: [*]align(1) @Vector(SIMD_SIZE, u8) = @ptrCast(dst);
//                         s = 0;
//                         d = vec_len_2;
//                         while (s < vec_len_2) {
//                             d -= 1;
//                             dst_vec_2[d] = @shuffle(u8, src_vec_2[s], undefined, SIMD_REV_MASK);
//                             s += 1;
//                         }
//                         s = 0;
//                         d = scalar_len_2;
//                         while (s < scalar_len_2) {
//                             d -= 1;
//                             dst_scalar_2[d] = src_scalar_2[s];
//                             s += 1;
//                         }
//                     }
//                 } else {
//                     var d: usize = len_1 + len_2;
//                     var s: usize = 0;
//                     while (s < len_1) {
//                         d -= 1;
//                         dst[d] = src_1[s];
//                         s += 1;
//                     }
//                     s = 0;
//                     while (s < len_2) {
//                         d -= 1;
//                         dst[d] = src_2[s];
//                     }
//                 }
//             } else {
//                 @memcpy(dst[0..len_1], src_1[0..len_1]);
//                 if (comptime SECOND_SLICE_POSSIBLE) {
//                     if (len_2 > 0) {
//                         @memcpy(dst[len_1..(len_1 + len_2)], src_2[0..len_2]);
//                     }
//                 }
//             }
//         }

//         inline fn read_to_dest(self: *Self, count: IDX, dest: [*]u8) void {
//             const slices = self.get_read_slices(count);
//             copy_to_dest(slices[0].ptr, slices[0].len, slices[1].ptr, slices[1].len, dest);
//         }

//         fn read_to_type(self: *Self, comptime T: type, dest: *T, comptime REVERSE: bool) void {
//             const read_start = num_cast(self.local_read_pos, LIDX);
//             if (comptime SECOND_SLICE) {
//                 const read_end = read_start + @sizeOf(T);
//                 const slices = self.list.zig_split_slices_in_order_const(read_start, read_end);
//                 const dest_bytes: [*]u8 = @ptrCast(@alignCast(dest));
//                 copy_to_dest(slices[0].ptr, slices[0].len, slices[1].ptr, slices[1].len, dest_bytes);
//             } else {
//                 const src_byte_ptr: *const u8 = self.list.get_ptr_const(read_start);
//                 const src: *align(1) const T = @ptrCast(@alignCast(src_byte_ptr));
//                 dest.* = src.*;
//             }
//         }

//         inline fn get_read_slices(self: *const Self, count: IDX) [2][]const u8 {
//             const read_start = num_cast(self.local_read_pos, LIDX);
//             const read_end = read_start + num_cast(count, LIDX);
//             return self.list.zig_split_slices_in_order_const(read_start, read_end);
//         }

//         inline fn advance_read_pos(self: *Self, count: IDX) void {
//             if (comptime READS_REMOVE_BYTES) {
//                 self.list.delete_range(0, num_cast(count, LIDX));
//                 self.absolute_base_pos += count;
//                 self.local_write_pos -= count;
//                 self.local_read_pos = 0;
//             } else {
//                 self.local_read_pos += count;
//             }
//         }

//         fn read_op_internal(self: *Self, byte_count: IDX, dest: [*]u8, comptime OP: Op, comptime USAGE: Copy, comptime EXACT: Exact, comptime ADVANCE: Advance) anyerror!(if (USAGE == .SUB_READ_BYTES) struct { SubReader, IDX } else if (USAGE == .SUB_READ_WRITE_BYTES) struct { SubReaderWriter, IDX } else IDX) {
//             const OUT = anyerror!(if (USAGE == .SUB_READ_BYTES) struct { SubReader, IDX } else IDX);
//             self.err_info = null;
//             const available_now = self.available_to_read_without_stream_in();
//             if (available_now < byte_count) {
//                 if (comptime HAS_SOURCE_STREAM) {
//                     const extra_needed = byte_count - available_now;
//                     // Even if mode is .SKIP_BYTES, we still need to put the real bytes from the stream
//                     // into the backing list so they exist if we ever seek backward to check them
//                     const fill_result = self.fill_from_stream(extra_needed, true);
//                     if (fill_result.err) |e| {
//                         return self.make_error(self.abs_read(), OP, .STREAM_READ_ERROR, available_now, byte_count, null, self.get_read_slices(available_now), e, OUT);
//                     }
//                     if (comptime EXACT == .EXACT_BYTES_REQUIRED) {
//                         if (fill_result.count < extra_needed) {
//                             return self.make_error(self.abs_read(), OP, .OUT_OF_DATA, available_now + fill_result.count, byte_count, null, self.get_read_slices(available_now + fill_result.count), Error.BYTE_READER_OUT_OF_DATA, OUT);
//                         }
//                     }
//                 } else if (comptime EXACT == .EXACT_BYTES_REQUIRED) {
//                     return self.make_error(self.abs_read(), OP, .OUT_OF_DATA, available_now, byte_count, null, self.get_read_slices(available_now), Error.BYTE_READER_OUT_OF_DATA, OUT);
//                 }
//             }
//             if (comptime FORCE_READ_BEFORE_WRITE) {
//                 if (self.local_read_pos + byte_count > self.local_write_pos) {
//                     return self.make_error(self.abs_read(), OP, .READ_BEYOND_WRITE_POS, self.local_write_pos - self.local_read_pos, byte_count, null, self.get_read_slices(self.local_write_pos - self.local_read_pos), Error.BYTE_READER_READ_BEYOND_WRITE_POS, IDX);
//                 }
//             }
//             const read_count = if (comptime EXACT == .EXACT_BYTES_REQUIRED) byte_count else @min(self.available_to_read_without_stream_in(), byte_count);
//             if (comptime USAGE == .COPY_BYTES) {
//                 self.read_n_to_dest(self.local_read_pos, read_count, dest);
//             } else if (comptime USAGE == .SUB_READ_BYTES) {
//                 const sub = SubReader{
//                     .list = self.list.slice_const(@intCast(self.local_read_pos), num_cast(self.local_read_pos, LIDX) + num_cast(read_count, LIDX)),
//                     .absolute_base_pos = self.absolute_base_pos + self.local_read_pos,
//                     .read_endian = self.read_endian,
//                 };
//                 self.advance_read_pos(read_count);
//                 return .{ sub, read_count };
//             } else if (comptime USAGE == .SUB_READ_WRITE_BYTES) {
//                 const sub = SubReaderWriter{
//                     .list = self.list.slice(@intCast(self.local_read_pos), num_cast(self.local_read_pos, LIDX) + num_cast(read_count, LIDX)),
//                     .absolute_base_pos = self.absolute_base_pos + self.local_read_pos,
//                     .read_endian = self.read_endian,
//                     .write_endian = self.write_endian,
//                 };
//                 self.advance_read_pos(read_count);
//                 return .{ sub, read_count };
//             }
//             if (comptime ADVANCE == .ADVANCE_READ_POS) {
//                 self.advance_read_pos(read_count);
//             }
//             return read_count;
//         }

//         /// Seeks the read position to the specified absolute position relative to the very start of the original data.
//         /// Returns the true byte offset from the current read position for cases where the
//         /// origin wasn't the read position and/or the seek was clamped
//         pub inline fn seek_read_absolute(self: *Self, absolute_position: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
//             assert_read(@src());
//             const safe_abs_position = if (self.absolute_base_pos > absolute_position) blk: {
//                 if (comptime CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) {
//                     break :blk self.absolute_base_pos;
//                 } else {
//                     return self.make_error(self.abs_read(), .SEEK_READ_ABSOLUTE, .SEEK_BEFORE_DATA_START, self.local_read_pos, self.local_read_pos + (self.absolute_base_pos - absolute_position), null, .{ &.{}, &.{} }, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, void);
//                 }
//             } else absolute_position;
//             const offset = safe_abs_position - self.absolute_base_pos;
//             return self.seek_read_forward(.FROM_START_OF_DATA, offset);
//         }

//         /// Seeks the read position to the specified offset from the designated origin. Direction can be
//         /// positive or negative. Returns the true byte offset from the current read position for cases where the
//         /// origin wasn't the read position and/or the seek was clamped
//         pub inline fn seek_read(self: *Self, comptime ORIGIN: SeekOrigin, offset: SIDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
//             assert_read(@src());
//             if (offset < 0) {
//                 const abs_off = @as(IDX, @intCast(@abs(offset)));
//                 return self.seek_read_backward(ORIGIN, abs_off, CLAMP);
//             } else {
//                 const off = @as(IDX, @intCast(offset));
//                 return self.seek_read_forward(ORIGIN, off, CLAMP);
//             }
//         }

//         /// Seeks the read position to the specified offset forward from the designated origin.
//         /// Returns the true byte offset from the current read position for cases where the
//         /// origin wasn't the read position and/or the seek was clamped
//         pub fn seek_read_forward(self: *Self, comptime ORIGIN: SeekOrigin, offset: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
//             assert_read(@src());
//             const list_len: IDX = @intCast(self.list.get_len());
//             const origin = switch (comptime ORIGIN) {
//                 .FROM_START_OF_DATA => 0,
//                 .FROM_READ_POS => self.local_read_pos,
//                 .FROM_WRITE_POS => self.local_write_pos,
//                 .FROM_END_OF_DATA => list_len,
//             };
//             const signed_old_read_pos = num_cast(self.local_read_pos, SIDX);
//             var target: IDX = origin + offset;
//             if (target == self.local_read_pos) return 0;
//             if (comptime FORCE_READ_BEFORE_WRITE) {
//                 if (target > self.local_write_pos) {
//                     if (comptime CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) {
//                         target = self.local_write_pos;
//                     } else {
//                         return self.make_error(self.abs_read(), .SEEK_READ_FORWARD, .READ_BEYOND_WRITE_POS, target - self.local_read_pos, self.local_write_pos - self.local_read_pos, null, .{ &.{}, &.{} }, Error.BYTE_READER_SEEK_READ_BEYOND_WRITE_POS, SIDX);
//                     }
//                 }
//             } else if (target > list_len) {
//                 if (comptime HAS_SOURCE_STREAM) {
//                     const extra_needed = target - list_len;
//                     const result = self.fill_from_stream(extra_needed);
//                     if (result.err) |e| {
//                         return self.make_error(self.abs_read(), .SEEK_READ_FORWARD, .STREAM_READ_ERROR, target - self.local_read_pos, list_len - self.local_read_pos, null, .{ &.{}, &.{} }, e, SIDX);
//                     }
//                     if (result.count < extra_needed) {
//                         if (comptime CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) {
//                             target = list_len + result.count;
//                         } else {
//                             return self.make_error(self.abs_read(), .SEEK_READ_FORWARD, .SEEK_BEYOND_DATA_END, target - self.local_read_pos, (list_len + result.count) - self.local_read_pos, null, .{ &.{}, &.{} }, Error.BYTE_READER_SEEK_READ_BEYOND_DATA_END, SIDX);
//                         }
//                     }
//                 } else {
//                     if (comptime CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) {
//                         target = list_len;
//                     } else {
//                         return self.make_error(self.abs_read(), .SEEK_READ_FORWARD, .SEEK_BEYOND_DATA_END, target - self.local_read_pos, list_len - self.local_read_pos, null, .{ &.{}, &.{} }, Error.BYTE_READER_SEEK_READ_BEYOND_DATA_END, SIDX);
//                     }
//                 }
//             }
//             if (comptime READS_REMOVE_BYTES) {
//                 const delta_to_target = target - self.local_read_pos;
//                 self.advance_read_pos(delta_to_target);
//             } else {
//                 self.local_read_pos = target;
//             }
//             const final_delta = num_cast(target, SIDX) - signed_old_read_pos;
//             return final_delta;
//         }

//         /// Seeks the read position to the specified offset backward from the designated origin.
//         /// Returns the true byte offset from the current read position for cases where the
//         /// origin wasn't the read position and/or the seek was clamped
//         pub inline fn seek_read_backward(self: *Self, comptime ORIGIN: SeekOrigin, offset: IDX, comptime CLAMP: SeekClamp) anyerror!SIDX {
//             assert_read(@src());
//             const list_len: IDX = @intCast(self.list.get_len());
//             const origin = switch (comptime ORIGIN) {
//                 .FROM_START_OF_DATA => 0,
//                 .FROM_READ_POS => self.local_read_pos,
//                 .FROM_WRITE_POS => self.local_write_pos,
//                 .FROM_END_OF_DATA => list_len,
//             };
//             const safe_offset = if (offset > origin) blk: {
//                 if (comptime CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) {
//                     break :blk origin;
//                 } else {
//                     return self.make_error(self.abs_read(), .SEEK_READ_BACKWARD, .SEEK_BEFORE_DATA_START, self.local_read_pos, self.local_read_pos + (offset - origin), null, .{ &.{}, &.{} }, Error.BYTE_READER_SEEK_READ_BEFORE_DATA_START, SIDX);
//                 }
//             } else offset;
//             const signed_old_read_pos = num_cast(self.local_read_pos, SIDX);
//             var target: IDX = origin - safe_offset;
//             if (target == self.local_read_pos) return 0;
//             if (comptime FORCE_READ_BEFORE_WRITE) {
//                 if (target > self.local_write_pos) {
//                     if (comptime CLAMP == .CLAMP_SEEK_WITHIN_LIMITS) {
//                         target = self.local_write_pos;
//                     } else {
//                         return self.make_error(self.abs_read(), .SEEK_READ_FORWARD, .READ_BEYOND_WRITE_POS, target - self.local_read_pos, self.local_write_pos - self.local_read_pos, null, .{ &.{}, &.{} }, Error.BYTE_READER_SEEK_READ_BEYOND_WRITE_POS, SIDX);
//                     }
//                 }
//             }
//             if (comptime READS_REMOVE_BYTES) {
//                 const delta_to_target = target - self.local_read_pos;
//                 self.advance_read_pos(delta_to_target);
//             } else {
//                 self.local_read_pos = target;
//             }
//             const final_delta = num_cast(target, SIDX) - signed_old_read_pos;
//             return final_delta;
//         }

//         /// Reads exactly `count` bytes from the data into the destination, and advances the
//         /// read position. Never performs partial reads. Endianness is ignored.
//         pub inline fn read_n(self: *Self, count: IDX, dest: [*]u8) anyerror!void {
//             assert_read(@src());
//             _ = try self.read_op_internal(count, dest, .READ_N, .COPY_BYTES, .EXACT_BYTES_REQUIRED, .ADVANCE_READ_POS);
//         }
//         /// Reads exactly `count` bytes from the data into the destination, and advances the
//         /// read position. Never performs partial reads. Endianness is ignored.
//         pub inline fn read_type(self: *Self, comptime T: type) anyerror!void {
//             assert_read(@src());
//             _ = try self.read_op_internal(count, dest, .READ_N, .COPY_BYTES, .EXACT_BYTES_REQUIRED, .ADVANCE_READ_POS);
//         }
//         /// Reads up to `count` bytes from the data into the destination, and advances the
//         /// read position. Partial reads are possible, and returns the number of bytes read. Endianness is ignored.
//         pub inline fn read_up_to_n(self: *Self, count: IDX, dest: [*]u8) anyerror!IDX {
//             assert_read(@src());
//             return self.read_op_internal(count, dest, .READ_UP_TO_N, .COPY_BYTES, .UP_TO_N_BYTES, .ADVANCE_READ_POS);
//         }
//         /// Reads exactly `count` bytes from the data into the destination, without advancing
//         /// the read position. Never performs partial reads. Endianness is ignored.
//         pub inline fn peek_n(self: *Self, count: IDX, dest: [*]u8) anyerror!void {
//             assert_read(@src());
//             _ = try self.read_op_internal(count, dest, .PEEK_N, .COPY_BYTES, .EXACT_BYTES_REQUIRED, .KEEP_SAME_READ_POS);
//         }
//         /// Reads up to `count` bytes from the data into the destination, without advancing
//         /// the read position. Partial reads are possible, and returns the number of bytes read. Endianness is ignored.
//         pub inline fn peek_up_to_n(self: *Self, count: IDX, dest: [*]u8) anyerror!IDX {
//             assert_read(@src());
//             return self.read_op_internal(count, dest, .PEEK_UP_TO_N, .COPY_BYTES, .UP_TO_N_BYTES, .KEEP_SAME_READ_POS);
//         }
//         /// Skips exactly `count` bytes to read in the data, and advances the
//         /// read position. Never performs partial skips.
//         pub inline fn skip_read_n(self: *Self, count: IDX) anyerror!void {
//             assert_read(@src());
//             _ = try self.read_op_internal(count, undefined, .SKIP_READ_N, .SKIP_BYTES, .EXACT_BYTES_REQUIRED, .KEEP_SAME_READ_POS);
//         }
//         /// Reads up to `count` bytes to read in the data, and advances the
//         /// read position. Partial skips are possible, and returns the number of bytes skipped.
//         pub inline fn skip_read_up_to_n(self: *Self, count: IDX) anyerror!IDX {
//             assert_read(@src());
//             return self.read_op_internal(count, undefined, .SKIP_READ_UP_TO_N, .SKIP_BYTES, .UP_TO_N_BYTES, .KEEP_SAME_READ_POS);
//         }
//         /// Starts a sub-reader that can read exactly `count` bytes from a sub-slice of the data, and advances the
//         /// read position. Never makes partial sub-readers.
//         pub inline fn sub_read_n(self: *Self, count: IDX) anyerror!SubReader {
//             assert_read(@src());
//             assert_no_read_remove(@src());
//             const sub: SubReader, _ = try self.read_op_internal(count, undefined, .SUB_READ_N, .SUB_READ_BYTES, .EXACT_BYTES_REQUIRED, .ADVANCE_READ_POS);
//             return sub;
//         }
//         /// Starts a sub-reader that can read up to `count` bytes from a sub-slice of the data, and advances the
//         /// read position. Partial sub-readers are possible, and returns the number of bytes the sub-reader can read.
//         pub inline fn sub_read_up_to_n(self: *Self, count: IDX) anyerror!struct { SubReader, IDX } {
//             assert_read(@src());
//             assert_no_read_remove(@src());
//             return self.read_op_internal(count, undefined, .SUB_READ_UP_TO_N, .SUB_READ_BYTES, .UP_TO_N_BYTES, .ADVANCE_READ_POS);
//         }
//         /// Starts a sub-reader-writer that can read/write exactly `count` bytes from a sub-slice of the data, starting from the current read position,
//         /// and advances the read position. Never makes partial sub-reader-writers. Write position and read position both
//         /// initialize at the start of the slice.
//         pub inline fn sub_read_write_n_from_read_pos(self: *Self, count: IDX) anyerror!SubReaderWriter {
//             assert_read(@src());
//             assert_write(@src());
//             assert_no_read_remove(@src());
//             const sub: SubReaderWriter, _ = try self.read_op_internal(count, undefined, .SUB_READ_WRITE_N_FROM_READ_POS, .SUB_READ_WRITE_BYTES, .EXACT_BYTES_REQUIRED, .ADVANCE_READ_POS);
//             return sub;
//         }
//         /// Starts a sub-reader-writer that can read/write up to `count` bytes from a sub-slice of the data, starting from the current read position,
//         /// and advances the read position. Partial sub-readers are possible, and returns the number of bytes the sub-reader-writer can access. Write position and read position both
//         /// initialize at the start of the slice.
//         pub inline fn sub_read_write_up_to_n_from_read_pos(self: *Self, count: IDX) anyerror!struct { SubReaderWriter, IDX } {
//             assert_read(@src());
//             assert_write(@src());
//             assert_no_read_remove(@src());
//             return self.read_op_internal(count, undefined, .SUB_READ_WRITE_UP_TO_N_FROM_READ_POS, .SUB_READ_WRITE_BYTES, .UP_TO_N_BYTES, .ADVANCE_READ_POS);
//         }
//     };
// }

// pub const Error = error{
//     BYTE_READER_OUT_OF_DATA,
//     BYTE_READER_READ_BEYOND_WRITE_POS,
//     BYTE_READER_SEEK_READ_BEFORE_DATA_START,
//     BYTE_READER_SEEK_READ_BEYOND_DATA_END,
//     BYTE_READER_SEEK_READ_BEYOND_WRITE_POS,
//     BYTE_READER_SEEK_WRITE_BEFORE_DATA_START,
//     BYTE_READER_SEEK_WRITE_BEYOND_DATA_END,
//     BYTE_READER_SEEK_WRITE_BEFORE_READ_POS,
// };

// const Order = enum {
//     REVERSE,
//     SAME_ORDER,
// };

// const SIMD_SIZE = if (std.simd.suggestVectorLength(u8)) |LEN| LEN else 0;
// const USE_SIMD = SIMD_SIZE >= 4;
// const SimdVec = if (USE_SIMD) @Vector(SIMD_SIZE, u8) else void;
// const SIMD_ALIGN = if (USE_SIMD) @alignOf(SimdVec) else 1;
// const SIMD_SUB_ALIGN_MASK = if (USE_SIMD) (SIMD_ALIGN - 1) else 0;
// const SIMD_COUNT_SHIFT: comptime_int = if (USE_SIMD) @ctz(SIMD_SIZE) else 0;
// const SIMD_SUB_COUNT_MASK: comptime_int = if (USE_SIMD) SIMD_SIZE - 1 else 0;
// const SimdRev = if (USE_SIMD) @Vector(SIMD_SIZE, i32) else void;
// const SIMD_REV_MASK: SimdRev = if (USE_SIMD) make: {
//     var arr: [SIMD_SIZE]i32 align(@alignOf(SimdRev)) = undefined;
//     var i: usize = 0;
//     var n: i32 = SIMD_SIZE;
//     while (i < SIMD_SIZE) {
//         n -= 1;
//         arr[i] = n;
//         i += 1;
//     }
//     break :make @as(SimdRev, @bitCast(arr));
// } else {};

// const Advance = enum {
//     ADVANCE_READ_POS,
//     KEEP_SAME_READ_POS,
// };

// const Exact = enum {
//     EXACT_BYTES_REQUIRED,
//     UP_TO_N_BYTES,
// };

// const Copy = enum {
//     COPY_BYTES,
//     SKIP_BYTES,
//     SUB_READ_BYTES,
//     SUB_READ_WRITE_BYTES,
// };

// pub const SeekOrigin = enum {
//     FROM_READ_POS,
//     FROM_WRITE_POS,
//     FROM_START_OF_DATA,
//     FROM_END_OF_DATA,
// };

// pub const SeekClamp = enum {
//     CLAMP_SEEK_WITHIN_LIMITS,
//     RETURN_ERROR_IF_SEEK_BEYOND_LIMITS,
// };
