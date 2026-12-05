//! Zig bindings for the zlib compression library public interface.
//!
//! The raw translated header is available as `C` for escape-hatch use.  The
//! public surface follows the rest of Goolib: PascalCase types, snake_case
//! methods, enums/flags for C constants, slices for contiguous buffers, and
//! conversions between wrapper types and their C ABI counterparts.
//!
//! ### License: Zlib
//! ### Dependency Licenses:
//! - zlib: (Zlib) https://github.com/madler/zlib/blob/develop/LICENSE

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

/// std imports
const Allocator = std.mem.Allocator;
const math = std.math;

/// Goolib imports
const Root = @import("./_root.zig");
const CONFIG = Root.CONFIG;
const Cast = Root.Cast;
const Common = Root.CommonTypes;
const Test = Root.Testing;
const AllocatorModule = Root.Allocator;

const dummy_alloc = AllocatorModule.Dummy.allocator_panic_free_noop;
const num_cast = Cast.num_cast;

comptime {
    if (build.is_test) {
        _ = @import("./Compression_ZLib_Tests.zig");
    }
}

/// The zlib license:
///
/// Copyright (C) 1995-2024 Jean-loup Gailly and Mark Adler
///
/// This software is provided 'as-is', without any express or implied
/// warranty.  In no event will the authors be held liable for any damages
/// arising from the use of this software.
///
/// Permission is granted to anyone to use this software for any purpose,
/// including commercial applications, and to alter it and redistribute it
/// freely, subject to the following restrictions:
///
/// 1. The origin of this software must not be misrepresented; you must not
///    claim that you wrote the original software. If you use this software
///    in a product, an acknowledgment in the product documentation would be
///    appreciated but is not required.
/// 2. Altered source versions must be plainly marked as such, and must not be
///    misrepresented as being the original software.
/// 3. This notice may not be removed or altered from any source distribution.
///
/// Jean-loup Gailly        Mark Adler
/// jloup@gzip.org          madler@alumni.caltech.edu
pub const C = @import("zlib_c");

const c_non_opaque_conversions = Cast.c_non_opaque_conversions;
const c_enum_conversions = Cast.c_enum_conversions;

fn c_opaque_conversions(comptime ZIG_TYPE: type, comptime C_TYPE: type) type {
    const Opaque = Cast.c_opaque_conversions(ZIG_TYPE, C_TYPE);
    return struct {
        pub const to_c = Opaque.to_c_ptr;
        pub const from_c = Opaque.from_c_ptr;
        pub const to_c_ptr = Opaque.to_c_ptr;
        pub const to_c_ptr_const = Opaque.to_c_ptr_const;
        pub const from_c_ptr = Opaque.from_c_ptr;
        pub const from_c_ptr_const = Opaque.from_c_ptr_const;
    };
}

// -----------------------------------------------------------------------------
// Primitive types
// -----------------------------------------------------------------------------
pub const Byte = u8;
pub const UInt = c_uint;
pub const ULong = c_ulong;
pub const Int = c_int;
pub const Size = usize;

/// C ABI allocation callback used when a custom zlib allocator is installed.
pub const AllocFn = ?*const fn (opaque_ptr: ?*anyopaque, items: UInt, size: UInt) callconv(.c) ?*anyopaque;
/// C ABI deallocation callback used when a custom zlib allocator is installed.
pub const FreeFn = ?*const fn (opaque_ptr: ?*anyopaque, address: ?*anyopaque) callconv(.c) void;

// -----------------------------------------------------------------------------
// Enums and flags
// -----------------------------------------------------------------------------

/// Return codes used by almost every zlib entry point.
pub const Status = enum(c_int) {
    OK = C.Z_OK,
    STREAM_END = C.Z_STREAM_END,
    NEED_DICT = C.Z_NEED_DICT,
    ERRNO = C.Z_ERRNO,
    STREAM_ERROR = C.Z_STREAM_ERROR,
    DATA_ERROR = C.Z_DATA_ERROR,
    MEM_ERROR = C.Z_MEM_ERROR,
    BUF_ERROR = C.Z_BUF_ERROR,
    VERSION_ERROR = C.Z_VERSION_ERROR,
    _,

    pub const to_c = c_enum_conversions(Status, c_int).to_c;
    pub const from_c = c_enum_conversions(Status, c_int).from_c;

    pub fn is_error(self: Status) bool {
        return @backingInt(self) < 0;
    }

    pub fn is_ok(self: Status) bool {
        return @backingInt(self) >= 0;
    }
};

/// Flush behavior passed to `deflate` and `inflate`.
pub const Flush = enum(c_int) {
    NO_FLUSH = C.Z_NO_FLUSH,
    PARTIAL_FLUSH = C.Z_PARTIAL_FLUSH,
    SYNC_FLUSH = C.Z_SYNC_FLUSH,
    FULL_FLUSH = C.Z_FULL_FLUSH,
    FINISH = C.Z_FINISH,
    BLOCK = C.Z_BLOCK,
    TREES = C.Z_TREES,
    _,

    pub const to_c = c_enum_conversions(Flush, c_int).to_c;
    pub const from_c = c_enum_conversions(Flush, c_int).from_c;
};

/// Compression level.  Values 2 through 8 are also valid but are intentionally
/// left to the non-exhaustive `_` tag.
pub const CompressionLevel = enum(c_int) {
    DEFAULT = C.Z_DEFAULT_COMPRESSION,
    NONE = C.Z_NO_COMPRESSION,
    BEST_SPEED = C.Z_BEST_SPEED,
    BEST_COMPRESSION = C.Z_BEST_COMPRESSION,
    _,

    pub const to_c = c_enum_conversions(CompressionLevel, c_int).to_c;
    pub const from_c = c_enum_conversions(CompressionLevel, c_int).from_c;

    /// Returns a level clamped to the range accepted by zlib.
    pub fn from_int(level: c_int) CompressionLevel {
        return @fromBackingInt(@intCast(std.math.clamp(level, -1, 9)));
    }
};

/// Compression strategy.
pub const Strategy = enum(c_int) {
    DEFAULT = C.Z_DEFAULT_STRATEGY,
    FILTERED = C.Z_FILTERED,
    HUFFMAN_ONLY = C.Z_HUFFMAN_ONLY,
    RLE = C.Z_RLE,
    FIXED = C.Z_FIXED,
    _,

    pub const to_c = c_enum_conversions(Strategy, c_int).to_c;
    pub const from_c = c_enum_conversions(Strategy, c_int).from_c;
};

/// Compression method.  DEFLATED is the only method zlib implements.
pub const Method = enum(c_int) {
    DEFLATED = C.Z_DEFLATED,
    _,

    pub const to_c = c_enum_conversions(Method, c_int).to_c;
    pub const from_c = c_enum_conversions(Method, c_int).from_c;
};

/// Heuristic used inside a deflate stream to classify the data.
pub const DataType = enum(c_int) {
    BINARY = C.Z_BINARY,
    TEXT = C.Z_TEXT,
    UNKNOWN = C.Z_UNKNOWN,
    _,

    pub const ASCII: DataType = .TEXT;

    pub const to_c = c_enum_conversions(DataType, c_int).to_c;
    pub const from_c = c_enum_conversions(DataType, c_int).from_c;
};

/// Conventional window size in bits.
pub const DEFAULT_WINDOW_BITS: c_int = 15;
pub const MAX_WINDOW_BITS: c_int = C.MAX_WBITS;
pub const DEFAULT_MEMORY_LEVEL: c_int = 8;
pub const DEFAULT_COMPRESSION: CompressionLevel = .DEFAULT;

/// Data type values can also carry the "gzip/zlib header present" bit.
pub const DATA_TYPE_BIT_HEADER: c_int = 64;

// -----------------------------------------------------------------------------
// Stream types
// -----------------------------------------------------------------------------

/// Zig wrapper around `z_stream`.
///
/// All fields intentionally mirror the C layout.  Use `to_c`/`from_c` when a
/// raw translated C pointer is needed.
pub const Stream = extern struct {
    next_in: ?[*]u8 = null,
    avail_in: UInt = 0,
    total_in: ULong = 0,
    next_out: ?[*]u8 = null,
    avail_out: UInt = 0,
    total_out: ULong = 0,
    msg: ?[*:0]const u8 = null,
    state: ?*anyopaque = null,
    zalloc: AllocFn = null,
    zfree: FreeFn = null,
    opaque_ptr: ?*anyopaque = null,
    data_type: c_int = 0,
    adler: ULong = 0,
    reserved: ULong = 0,

    pub const to_c = c_non_opaque_conversions(Stream, C.z_stream).to_c;
    pub const from_c = c_non_opaque_conversions(Stream, C.z_stream).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Stream, C.z_stream).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Stream, C.z_stream).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Stream, C.z_stream).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Stream, C.z_stream).from_c_ptr_const;

    pub fn init() Stream {
        return .{};
    }

    pub fn set_input(stream: *Stream, input: []const u8) void {
        stream.next_in = if (input.len == 0) null else @constCast(input.ptr);
        stream.avail_in = num_cast(input.len, UInt);
    }

    pub fn set_output(stream: *Stream, output: []u8) void {
        stream.next_out = if (output.len == 0) null else output.ptr;
        stream.avail_out = num_cast(output.len, UInt);
    }

    pub fn input_bytes_remaining(stream: *const Stream) usize {
        return @intCast(stream.avail_in);
    }

    pub fn output_bytes_remaining(stream: *const Stream) usize {
        return @intCast(stream.avail_out);
    }

    pub fn output_bytes_used(stream: *const Stream) usize {
        return @intCast(stream.total_out);
    }

    pub fn deflate_init(stream: *Stream, level: CompressionLevel) Status {
        return Status.from_c(C.deflateInit_(stream.to_c_ptr(), level.to_c(), C.ZLIB_VERSION, @sizeOf(C.z_stream)));
    }

    pub fn deflate_init_with(stream: *Stream, level: CompressionLevel, method: Method, window_bits: c_int, memory_level: c_int, strategy: Strategy) Status {
        return Status.from_c(C.deflateInit2_(stream.to_c_ptr(), level.to_c(), method.to_c(), window_bits, memory_level, strategy.to_c(), C.ZLIB_VERSION, @sizeOf(C.z_stream)));
    }

    pub fn deflate(stream: *Stream, flush: Flush) Status {
        return Status.from_c(C.deflate(stream.to_c_ptr(), flush.to_c()));
    }

    pub fn deflate_end(stream: *Stream) Status {
        return Status.from_c(C.deflateEnd(stream.to_c_ptr()));
    }

    pub fn deflate_reset(stream: *Stream) Status {
        return Status.from_c(C.deflateReset(stream.to_c_ptr()));
    }

    pub fn deflate_reset_keep(stream: *Stream) Status {
        return Status.from_c(C.deflateResetKeep(stream.to_c_ptr()));
    }

    pub fn deflate_copy(destination: *Stream, source: *const Stream) Status {
        return Status.from_c(C.deflateCopy(destination.to_c_ptr(), @constCast(source.to_c_ptr_const())));
    }

    pub fn deflate_params(stream: *Stream, level: CompressionLevel, strategy: Strategy) Status {
        return Status.from_c(C.deflateParams(stream.to_c_ptr(), level.to_c(), strategy.to_c()));
    }

    pub fn deflate_tune(stream: *Stream, good_length: c_int, max_lazy: c_int, nice_length: c_int, max_chain: c_int) Status {
        return Status.from_c(C.deflateTune(stream.to_c_ptr(), good_length, max_lazy, nice_length, max_chain));
    }

    pub fn deflate_bound(stream: *const Stream, source_length: usize) usize {
        return @intCast(C.deflateBound(@constCast(stream.to_c_ptr_const()), num_cast(source_length, ULong)));
    }

    pub fn deflate_bound_z(stream: *const Stream, source_length: usize) usize {
        return C.deflateBound_z(@constCast(stream.to_c_ptr_const()), source_length);
    }

    pub fn deflate_pending(stream: *Stream, pending_bytes: *c_uint, pending_bits: *c_int) Status {
        return Status.from_c(C.deflatePending(stream.to_c_ptr(), pending_bytes, pending_bits));
    }

    pub fn deflate_used(stream: *Stream, bits: *c_int) Status {
        return Status.from_c(C.deflateUsed(stream.to_c_ptr(), bits));
    }

    pub fn deflate_prime(stream: *Stream, bits: c_int, value: c_int) Status {
        return Status.from_c(C.deflatePrime(stream.to_c_ptr(), bits, value));
    }

    pub fn deflate_set_dictionary(stream: *Stream, dictionary: []const u8) Status {
        return Status.from_c(C.deflateSetDictionary(stream.to_c_ptr(), if (dictionary.len == 0) null else dictionary.ptr, num_cast(dictionary.len, UInt)));
    }

    pub fn deflate_get_dictionary(stream: *Stream, dictionary: []u8, dictionary_length: *c_uint) Status {
        return Status.from_c(C.deflateGetDictionary(stream.to_c_ptr(), if (dictionary.len == 0) null else dictionary.ptr, dictionary_length));
    }

    pub fn deflate_set_header(stream: *Stream, header: *GzHeader) Status {
        return Status.from_c(C.deflateSetHeader(stream.to_c_ptr(), header.to_c_ptr()));
    }

    pub fn inflate_init(stream: *Stream) Status {
        return Status.from_c(C.inflateInit_(stream.to_c_ptr(), C.ZLIB_VERSION, @sizeOf(C.z_stream)));
    }

    pub fn inflate_init_with(stream: *Stream, window_bits: c_int) Status {
        return Status.from_c(C.inflateInit2_(stream.to_c_ptr(), window_bits, C.ZLIB_VERSION, @sizeOf(C.z_stream)));
    }

    pub fn inflate(stream: *Stream, flush: Flush) Status {
        return Status.from_c(C.inflate(stream.to_c_ptr(), flush.to_c()));
    }

    pub fn inflate_end(stream: *Stream) Status {
        return Status.from_c(C.inflateEnd(stream.to_c_ptr()));
    }

    pub fn inflate_reset(stream: *Stream) Status {
        return Status.from_c(C.inflateReset(stream.to_c_ptr()));
    }

    pub fn inflate_reset2(stream: *Stream, window_bits: c_int) Status {
        return Status.from_c(C.inflateReset2(stream.to_c_ptr(), window_bits));
    }

    pub fn inflate_reset_keep(stream: *Stream) Status {
        return Status.from_c(C.inflateResetKeep(stream.to_c_ptr()));
    }

    pub fn inflate_copy(destination: *Stream, source: *const Stream) Status {
        return Status.from_c(C.inflateCopy(destination.to_c_ptr(), @constCast(source.to_c_ptr_const())));
    }

    pub fn inflate_sync(stream: *Stream) Status {
        return Status.from_c(C.inflateSync(stream.to_c_ptr()));
    }

    pub fn inflate_prime(stream: *Stream, bits: c_int, value: c_int) Status {
        return Status.from_c(C.inflatePrime(stream.to_c_ptr(), bits, value));
    }

    pub fn inflate_mark(stream: *Stream) c_long {
        return C.inflateMark(stream.to_c_ptr());
    }

    pub fn inflate_set_dictionary(stream: *Stream, dictionary: []const u8) Status {
        return Status.from_c(C.inflateSetDictionary(stream.to_c_ptr(), if (dictionary.len == 0) null else dictionary.ptr, num_cast(dictionary.len, UInt)));
    }

    pub fn inflate_get_dictionary(stream: *Stream, dictionary: []u8, dictionary_length: *c_uint) Status {
        return Status.from_c(C.inflateGetDictionary(stream.to_c_ptr(), if (dictionary.len == 0) null else dictionary.ptr, dictionary_length));
    }

    pub fn inflate_set_header(stream: *Stream, header: *GzHeader) Status {
        return Status.from_c(C.inflateGetHeader(stream.to_c_ptr(), header.to_c_ptr()));
    }

    pub fn inflate_sync_point(stream: *Stream) c_int {
        return C.inflateSyncPoint(stream.to_c_ptr());
    }

    pub fn inflate_validate(stream: *Stream, check: bool) Status {
        return Status.from_c(C.inflateValidate(stream.to_c_ptr(), @intFromBool(check)));
    }

    pub fn inflate_undermine(stream: *Stream, length: c_int) Status {
        return Status.from_c(C.inflateUndermine(stream.to_c_ptr(), length));
    }

    pub fn inflate_codes_used(stream: *Stream) c_ulong {
        return C.inflateCodesUsed(stream.to_c_ptr());
    }

    pub fn inflate_back_init(stream: *Stream, window_bits: c_int, window: []u8) Status {
        return Status.from_c(C.inflateBackInit_(stream.to_c_ptr(), window_bits, window.ptr, C.ZLIB_VERSION, @sizeOf(C.z_stream)));
    }

    pub fn inflate_back(stream: *Stream, in_fn: C.in_func, in_desc: ?*anyopaque, out_fn: C.out_func, out_desc: ?*anyopaque) Status {
        return Status.from_c(C.inflateBack(stream.to_c_ptr(), in_fn, in_desc, out_fn, out_desc));
    }

    pub fn inflate_back_end(stream: *Stream) Status {
        return Status.from_c(C.inflateBackEnd(stream.to_c_ptr()));
    }
};

/// Zig wrapper around `gz_header`.
pub const GzHeader = extern struct {
    text: c_int = 0,
    time: ULong = 0,
    xflags: c_int = 0,
    os: c_int = 0,
    extra: ?[*]u8 = null,
    extra_len: UInt = 0,
    extra_max: UInt = 0,
    name: ?[*]u8 = null,
    name_max: UInt = 0,
    comment: ?[*]u8 = null,
    comm_max: UInt = 0,
    hcrc: c_int = 0,
    done: c_int = 0,

    pub const to_c = c_non_opaque_conversions(GzHeader, C.gz_header).to_c;
    pub const from_c = c_non_opaque_conversions(GzHeader, C.gz_header).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(GzHeader, C.gz_header).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(GzHeader, C.gz_header).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(GzHeader, C.gz_header).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(GzHeader, C.gz_header).from_c_ptr_const;
};

/// Opaque gzip file handle.
pub const GzFile = opaque {
    pub const to_c = c_opaque_conversions(GzFile, C.struct_gzFile_s).to_c;
    pub const to_c_ptr = c_opaque_conversions(GzFile, C.struct_gzFile_s).to_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(GzFile, C.struct_gzFile_s).to_c_ptr_const;

    pub fn from_c(file: C.gzFile) ?*GzFile {
        if (file == null) return null;
        return @ptrCast(file);
    }

    pub fn from_c_ptr(file: *C.struct_gzFile_s) *GzFile {
        return @ptrCast(file);
    }

    pub fn open(path: [:0]const u8, mode: [:0]const u8) ?*GzFile {
        return GzFile.from_c(C.gzopen(path.ptr, mode.ptr));
    }

    pub fn open_fd(fd: c_int, mode: [:0]const u8) ?*GzFile {
        return GzFile.from_c(C.gzdopen(fd, mode.ptr));
    }

    pub fn close(file: *GzFile) Status {
        return Status.from_c(C.gzclose(file.to_c_ptr()));
    }

    pub fn close_read(file: *GzFile) Status {
        return Status.from_c(C.gzclose_r(file.to_c_ptr()));
    }

    pub fn close_write(file: *GzFile) Status {
        return Status.from_c(C.gzclose_w(file.to_c_ptr()));
    }

    pub fn read(file: *GzFile, buffer: []u8) c_int {
        return C.gzread(file.to_c_ptr(), buffer.ptr, num_cast(buffer.len, c_uint));
    }

    pub fn read_all(file: *GzFile, buffer: []u8) usize {
        return @intCast(C.gzfread(buffer.ptr, 1, buffer.len, file.to_c_ptr()));
    }

    pub fn write(file: *GzFile, buffer: []const u8) c_int {
        return C.gzwrite(file.to_c_ptr(), buffer.ptr, num_cast(buffer.len, c_uint));
    }

    pub fn write_all(file: *GzFile, buffer: []const u8) usize {
        return @intCast(C.gzfwrite(buffer.ptr, 1, buffer.len, file.to_c_ptr()));
    }

    pub fn puts(file: *GzFile, text: [:0]const u8) c_int {
        return C.gzputs(file.to_c_ptr(), text.ptr);
    }

    pub fn gets(file: *GzFile, buffer: []u8) ?[]u8 {
        const result = C.gzgets(file.to_c_ptr(), buffer.ptr, num_cast(buffer.len, c_int));
        if (result == null) return null;
        return std.mem.sliceTo(buffer, 0);
    }

    pub fn putc(file: *GzFile, byte: u8) c_int {
        return C.gzputc(file.to_c_ptr(), byte);
    }

    pub fn getc(file: *GzFile) c_int {
        return C.gzgetc(file.to_c_ptr());
    }

    pub fn getc_legacy(file: *GzFile) c_int {
        return C.gzgetc_(file.to_c_ptr());
    }

    /// Formats using Zig's format syntax, then writes the result through
    /// zlib's printf-style gzip writer.
    pub fn printf(file: *GzFile, comptime format: []const u8, args: anytype) c_int {
        var buffer: [4096]u8 = undefined;
        const text = std.fmt.bufPrintZ(&buffer, format, args) catch return -1;
        return C.gzprintf(file.to_c_ptr(), "%s", text.ptr);
    }

    pub fn vprintf(file: *GzFile, format: [:0]const u8, args: C.va_list) c_int {
        var mutable_args = args;
        return C.gzvprintf(file.to_c_ptr(), format.ptr, @ptrCast(&mutable_args));
    }

    pub fn ungetc(file: *GzFile, byte: u8) c_int {
        return C.gzungetc(byte, file.to_c_ptr());
    }

    pub fn flush(file: *GzFile, flush_mode: Flush) Status {
        return Status.from_c(C.gzflush(file.to_c_ptr(), flush_mode.to_c()));
    }

    pub fn rewind(file: *GzFile) Status {
        return Status.from_c(C.gzrewind(file.to_c_ptr()));
    }

    pub fn is_eof(file: *GzFile) bool {
        return C.gzeof(file.to_c_ptr()) != 0;
    }

    pub fn is_direct(file: *GzFile) bool {
        return C.gzdirect(file.to_c_ptr()) != 0;
    }

    pub fn set_params(file: *GzFile, level: CompressionLevel, strategy: Strategy) Status {
        return Status.from_c(C.gzsetparams(file.to_c_ptr(), level.to_c(), strategy.to_c()));
    }

    pub fn set_buffer_size(file: *GzFile, size: c_uint) Status {
        return Status.from_c(C.gzbuffer(file.to_c_ptr(), size));
    }

    pub fn seek(file: *GzFile, offset_bytes: c_longlong, whence: c_int) c_longlong {
        return C.gzseek(file.to_c_ptr(), offset_bytes, whence);
    }

    pub fn tell(file: *GzFile) c_longlong {
        return C.gztell(file.to_c_ptr());
    }

    pub fn offset(file: *GzFile) c_longlong {
        return C.gzoffset(file.to_c_ptr());
    }

    pub fn clear_error(file: *GzFile) void {
        C.gzclearerr(file.to_c_ptr());
    }

    pub fn get_error(file: *GzFile, error_number: *c_int) ?[*:0]const u8 {
        return @ptrCast(C.gzerror(file.to_c_ptr(), error_number));
    }
};

// -----------------------------------------------------------------------------
// Module-level functions
// -----------------------------------------------------------------------------

pub fn version() []const u8 {
    return std.mem.span(@as([*:0]const u8, @ptrCast(C.zlibVersion())));
}

pub fn compile_flags() ULong {
    return C.zlibCompileFlags();
}

pub fn error_string(status: Status) ?[*:0]const u8 {
    return @ptrCast(C.zError(status.to_c()));
}

/// Returns the maximum compressed size for `source_length` bytes of input.
pub fn compress_bound(source_length: usize) usize {
    return @intCast(C.compressBound(num_cast(source_length, ULong)));
}

/// Size-t based variant of `compress_bound`.
pub fn compress_bound_z(source_length: usize) usize {
    return C.compressBound_z(source_length);
}

/// Size-t based variant of `compress`.
pub fn compress_z(destination: []u8, source: []const u8) ![]u8 {
    var destination_length: usize = destination.len;
    const status = Status.from_c(C.compress_z(destination.ptr, &destination_length, source.ptr, source.len));
    if (status != .OK) return error.CompressionFailed;
    return destination[0..destination_length];
}

/// Size-t based variant of `compress2`.
pub fn compress2_z(destination: []u8, source: []const u8, level: CompressionLevel) ![]u8 {
    var destination_length: usize = destination.len;
    const status = Status.from_c(C.compress2_z(destination.ptr, &destination_length, source.ptr, source.len, level.to_c()));
    if (status != .OK) return error.CompressionFailed;
    return destination[0..destination_length];
}

/// Compresses `source` into the caller-provided `destination`.
///
/// Returns the populated prefix of `destination`.
pub fn compress(destination: []u8, source: []const u8) ![]u8 {
    var destination_length: C.uLongf = num_cast(destination.len, C.uLongf);
    const status = Status.from_c(C.compress(destination.ptr, &destination_length, source.ptr, num_cast(source.len, C.uLong)));
    if (status != .OK) return error.CompressionFailed;
    return destination[0..@intCast(destination_length)];
}

/// Compresses `source` using an explicit compression level.
pub fn compress2(destination: []u8, source: []const u8, level: CompressionLevel) ![]u8 {
    var destination_length: C.uLongf = num_cast(destination.len, C.uLongf);
    const status = Status.from_c(C.compress2(destination.ptr, &destination_length, source.ptr, num_cast(source.len, C.uLong), level.to_c()));
    if (status != .OK) return error.CompressionFailed;
    return destination[0..@intCast(destination_length)];
}

/// Decompresses `source` into the caller-provided `destination`.
///
/// Returns the populated prefix of `destination`.
pub fn uncompress(destination: []u8, source: []const u8) ![]u8 {
    var destination_length: C.uLongf = num_cast(destination.len, C.uLongf);
    const status = Status.from_c(C.uncompress(destination.ptr, &destination_length, source.ptr, num_cast(source.len, C.uLong)));
    if (status != .OK) return error.DecompressionFailed;
    return destination[0..@intCast(destination_length)];
}

/// Decompresses `source` and also reports how many compressed bytes were used.
pub fn uncompress2(destination: []u8, source: []const u8) !struct { data: []u8, consumed: usize } {
    var destination_length: C.uLongf = num_cast(destination.len, C.uLongf);
    var source_length: C.uLong = num_cast(source.len, C.uLong);
    const status = Status.from_c(C.uncompress2(destination.ptr, &destination_length, source.ptr, &source_length));
    if (status != .OK) return error.DecompressionFailed;
    return .{
        .data = destination[0..@intCast(destination_length)],
        .consumed = @intCast(source_length),
    };
}

/// Size-t based variant of `uncompress`.
pub fn uncompress_z(destination: []u8, source: []const u8) ![]u8 {
    var destination_length: usize = destination.len;
    const status = Status.from_c(C.uncompress_z(destination.ptr, &destination_length, source.ptr, source.len));
    if (status != .OK) return error.DecompressionFailed;
    return destination[0..destination_length];
}

/// Size-t based variant of `uncompress2`.
pub fn uncompress2_z(destination: []u8, source: []const u8) !struct { data: []u8, consumed: usize } {
    var destination_length: usize = destination.len;
    var source_length: usize = source.len;
    const status = Status.from_c(C.uncompress2_z(destination.ptr, &destination_length, source.ptr, &source_length));
    if (status != .OK) return error.DecompressionFailed;
    return .{
        .data = destination[0..destination_length],
        .consumed = source_length,
    };
}

/// Convenience allocator-backed one-shot compression.
pub fn compress_alloc(allocator: Allocator, source: []const u8, level: CompressionLevel) ![]u8 {
    const destination = try allocator.alloc(u8, compress_bound(source.len));
    errdefer allocator.free(destination);
    const result = try compress2(destination, source, level);
    return allocator.realloc(destination, result.len);
}

/// Convenience allocator-backed one-shot decompression.  The caller supplies
/// the expected maximum output size because zlib streams do not carry it.
pub fn uncompress_alloc(allocator: Allocator, destination_capacity: usize, source: []const u8) ![]u8 {
    const destination = try allocator.alloc(u8, destination_capacity);
    errdefer allocator.free(destination);
    const result = try uncompress(destination, source);
    return allocator.realloc(destination, result.len);
}

pub fn adler32(initial: u32, data: []const u8) u32 {
    return @intCast(C.adler32(initial, data.ptr, num_cast(data.len, UInt)));
}

pub fn adler32_z(initial: u32, data: []const u8) u32 {
    return @intCast(C.adler32_z(initial, data.ptr, data.len));
}

pub fn crc32(initial: u32, data: []const u8) u32 {
    return @intCast(C.crc32(initial, data.ptr, num_cast(data.len, UInt)));
}

pub fn crc32_z(initial: u32, data: []const u8) u32 {
    return @intCast(C.crc32_z(initial, data.ptr, data.len));
}

pub fn crc32_combine(first: u32, second: u32, second_length: usize) u32 {
    return @intCast(C.crc32_combine(first, second, num_cast(second_length, c_longlong)));
}

pub fn crc32_combine_op(first: u32, second: u32, operator: u32) u32 {
    return @intCast(C.crc32_combine_op(first, second, operator));
}

pub fn crc32_combine_gen(second_length: usize) u32 {
    return @intCast(C.crc32_combine_gen(num_cast(second_length, c_longlong)));
}

/// Returns the 256-entry CRC lookup table owned by zlib.
pub fn crc_table() []const C.z_crc_t {
    const table = C.get_crc_table();
    if (table == null) return &.{};
    return table[0..256];
}

pub fn adler32_combine(first: u32, second: u32, second_length: usize) u32 {
    return @intCast(C.adler32_combine(first, second, num_cast(second_length, c_longlong)));
}

pub const Version = struct {
    pub fn string() []const u8 {
        return version();
    }

    pub fn get_compile_flags() ULong {
        return compile_flags();
    }
};

test "ZLib -> exported declarations are present" {
    std.testing.refAllDecls(@This());
    inline for (.{ Stream, GzFile, GzHeader }) |T| {
        std.testing.refAllDecls(T);
    }
    inline for (.{ Status, Flush, CompressionLevel, Strategy, Method, DataType }) |E| {
        inline for (@typeInfo(E).@"enum".field_names) |field_name| {
            _ = @backingInt(@field(E, field_name));
        }
    }
}

// Keep aliases last so `std.testing.refAllDecls` can see all public names.
pub const Deflate = Stream;
pub const Inflate = Stream;
pub const ZStream = Stream;
pub const Error = Status;
