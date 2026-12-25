//! Canonical serializer/deserializer support for `ListSlice_ByteReaderWriter`.
//!
//! `ListSlice_ByteReaderWriter` is the sole authority for how values move between memory and
//! the byte buffer and for the errors those operations return: every read and write performed
//! by the automatic codecs and by the convenience methods below is routed through its
//! `read_op`/`write_op` machinery (via its typed helper methods) using strict read settings.
//! This module is only a structural wrapper: it walks whole types deeply, preserves pointer
//! graphs, enforces structural limits, and frames protected payloads with HMAC or AEAD.
//!
//! Automatic codecs support primitives, aggregates, tagged unions, optionals, error unions,
//! slices, and single-item pointers. Integers and floats use fixed-width little-endian
//! canonical wire form (`usize`/`isize` always occupy 64 bits; non-byte-width types like
//! `u3`/`u24`/`u129`/`f80` use exactly `ceil(bits/8)` bytes, and types whose width is not a
//! multiple of 8 are read strictly — their unused high bits must be zero), bools are
//! single 0/1 bytes, exhaustive enum tags are validated, and lengths and pointer ids use the
//! ByteReaderWriter varint encoding (least-significant 7-bit group first, any bit width) read
//! and written strictly: minimal encodings only, no bits beyond the type's width.
//! Automatic struct fields (including fields whose `SERIAL.fields` entry is an `EncodingAlias`)
//! are encoded in declaration order first, followed by manually handled fields in `SERIAL.fields`
//! order so custom deserializers can depend on every automatic field. Pointer
//! graphs preserve shared single-item pointers
//! and cycles; pointers into another recorded object or slice are rejected.
//!
//! Types may define a whole-type `SERIAL.serialize`/`SERIAL.deserialize` pair or per-field
//! `SERIAL.fields` entries. Each `SERIAL.fields` entry may be either a handler namespace with
//! `serialize`/`deserialize` functions or an `EncodingAlias` value that runs the automatic codec
//! for that field using the selected encoding. Encoding aliases apply to automatic scalar leaves;
//! structural markers, lengths, and pointer ids retain their canonical wire forms. Custom handlers
//! run with a depth budget and have their reader/writer limits restored after each invocation.
//! They receive direct access to the reader/writer for flexibility, so these safeguards are not a
//! security boundary: malicious code can still mutate cursors or the backing list directly.
//!
//! Root values can optionally use HMAC or AEAD framing. Protected deserialization authenticates
//! or decrypts the complete payload before invoking a codec. The only direct ListSlice access
//! outside of ByteReaderWriter operations is zeroing (and truncating the final length of) the
//! frame's payload area during protected serialization, plus reading/writing the raw payload
//! byte ranges handed to the HMAC/AEAD primitives.
//! #### License: Zlib

const std = @import("std");
const build = @import("builtin");
const Root = @import("./_root.zig");
const BRW = @import("./ListSlice_ByteReaderWriter.zig");
const EncodingAlias = BRW.EncodingAlias;
const AllocSource = Root.Allocator.AllocSource;
const AllocAdapter = Root.Allocator.AllocatorAdapter;
const PowerOf2 = Root.Math.PowerOf2;
const Assert = Root.Assert;
const assert_with_reason = Assert.assert_with_reason;

comptime {
    if (build.is_test) {
        _ = @import("./ListSlice_Serializer_Tests.zig");
    }
}

pub const SerializerError = error{
    SERIALIZER_INVALID_OPTIONAL_BYTE,
    SERIALIZER_INVALID_UNION_TAG,
    SERIALIZER_INVALID_ERROR_UNION_TAG,
    SERIALIZER_INVALID_ERROR_NAME,
    SERIALIZER_INVALID_POINTER_ID,
    SERIALIZER_INVALID_POINTER_MARKER,
    SERIALIZER_NON_CANONICAL_INTEGER,
    SERIALIZER_DEPTH_LIMIT_EXCEEDED,
    SERIALIZER_POINTER_NODE_LIMIT_EXCEEDED,
    SERIALIZER_SLICE_ELEMENT_LIMIT_EXCEEDED,
    SERIALIZER_ALLOCATION_LIMIT_EXCEEDED,
    SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED,
    SERIALIZER_POINTER_TYPE_MISMATCH,
    SERIALIZER_POINTER_ALIGNMENT_MISMATCH,
    SERIALIZER_SCRATCH_ALLOCATOR_REQUIRED,
    SERIALIZER_HASH_MISMATCH,
    SERIALIZER_AUTHENTICATION_FAILED,
    SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED,
    SERIALIZER_FRAME_OUT_OF_BOUNDS,
    SERIALIZER_INVALID_FRAME_LENGTH,
    SERIALIZER_TRUNCATED_FRAME,
};

pub const SerializeOptions = struct {
    max_depth: usize = 1024,
    max_pointer_nodes: usize = 65536,
    max_slice_elements: usize = 16 * 1024 * 1024,
    max_alloc_bytes: usize = std.math.maxInt(usize),
    /// Maximum size in bytes of a complete protected frame (header + payload + footer/tag).
    /// This option is used by HMAC and AEAD modes and is ignored in PLAIN mode.
    max_serial_length: usize = std.math.maxInt(usize),
};

pub const DeserializeOptions = struct {
    max_depth: usize = 1024,
    max_pointer_nodes: usize = 65536,
    max_slice_elements: usize = 16 * 1024 * 1024,
    max_alloc_bytes: usize = std.math.maxInt(usize),
    /// Maximum size in bytes of a complete protected frame (header + payload + footer/tag).
    /// This option is used by HMAC and AEAD modes and is ignored in PLAIN mode.
    max_serial_length: usize = std.math.maxInt(usize),
};

/// Built-in HMAC implementations. Their types match `std.crypto.auth.hmac.Hmac(...)`
/// directly: `mac_length`, `init(key)`, `update(bytes)`, and `final(out)`.
pub const HashAlgorithm = enum(u8) {
    HMAC_SHA256,
    HMAC_SHA384,
    HMAC_SHA512,

    pub const IMPLS = [_]type{
        std.crypto.auth.hmac.sha2.HmacSha256,
        std.crypto.auth.hmac.sha2.HmacSha384,
        std.crypto.auth.hmac.sha2.HmacSha512,
    };

    pub fn Type(comptime self: @This()) type {
        return IMPLS[@intCast(@backingInt(self))];
    }

    pub const SHA256 = HashAlgorithm.HMAC_SHA256;
    pub const SHA384 = HashAlgorithm.HMAC_SHA384;
    pub const SHA512 = HashAlgorithm.HMAC_SHA512;
    pub const SHA2_256 = HashAlgorithm.HMAC_SHA256;
    pub const SHA2_384 = HashAlgorithm.HMAC_SHA384;
    pub const SHA2_512 = HashAlgorithm.HMAC_SHA512;
    pub const HMAC_SHA_256 = HashAlgorithm.HMAC_SHA256;
    pub const HMAC_SHA_384 = HashAlgorithm.HMAC_SHA384;
    pub const HMAC_SHA_512 = HashAlgorithm.HMAC_SHA512;
};

/// Built-in AEAD implementations matching the `std.crypto.aead` contract:
/// `key_length`, `nonce_length`, `tag_length`, `encrypt(...)`, `decrypt(...)`.
pub const EncryptAlgorithm = enum(u8) {
    AES_128_GCM,
    AES_256_GCM,
    CHACHA20_POLY1305,
    XCHACHA20_POLY1305,

    pub const IMPLS = [_]type{
        std.crypto.aead.aes_gcm.Aes128Gcm,
        std.crypto.aead.aes_gcm.Aes256Gcm,
        std.crypto.aead.chacha_poly.ChaCha20Poly1305,
        std.crypto.aead.chacha_poly.XChaCha20Poly1305,
    };

    pub fn Type(comptime self: @This()) type {
        return IMPLS[@intCast(@backingInt(self))];
    }

    pub const AES128_GCM = EncryptAlgorithm.AES_128_GCM;
    pub const AES256_GCM = EncryptAlgorithm.AES_256_GCM;
    pub const CHACHA_POLY1305 = EncryptAlgorithm.CHACHA20_POLY1305;
    pub const CHA_CHA_20_POLY_1305 = EncryptAlgorithm.CHACHA20_POLY1305;
    pub const XCHACHA_POLY1305 = EncryptAlgorithm.XCHACHA20_POLY1305;
    pub const XCHA_CHA_20_POLY_1305 = EncryptAlgorithm.XCHACHA20_POLY1305;
};

/// Protection mode for the root value. The mode and algorithm selection are comptime and
/// out-of-band: no mode/algorithm bytes are written into the frame, so both sides must agree.
///
/// Wire layouts (all integer fields are fixed little-endian u64):
/// - PLAIN: `plaintext`
/// - HMAC: `<initializer u64><plaintext_len u64><plaintext><mac[mac_length]>`
///   HMAC input is `le64(initializer) || le64(plaintext_len) || plaintext`.
/// - AEAD: `<nonce[nonce_length]><encrypted_len u64><ciphertext><tag[tag_length]>`
///   The AEAD AAD is exactly the 8-byte LE `encrypted_len`; ciphertext length equals plaintext
///   length, and std AEAD in-place aliasing of plaintext/ciphertext is used.
///
/// Protected serialization requires a read+write ByteReaderWriter with lower limits, a
/// `.TRACK_HIGHEST_WRITTEN` write-extent tracker, contiguous `.SERIAL_INDEXES` storage, no
/// `READS_REMOVE`, and (for growable writers) `FILL_NEWLY_ALLOCATED_BYTES = 0`. Protected
/// deserialization additionally requires upper limits, and AEAD also requires mutable storage
/// and read+write capability.
pub const SerialMode = union(enum) {
    PLAIN: void,
    HMAC: HashAlgorithm,
    HMAC_CUSTOM: type,
    AEAD: EncryptAlgorithm,
    AEAD_CUSTOM: type,
};

pub const DataDir = enum {
    SERIALIZE,
    DESERIALIZE,
};

pub const SERIALIZE = DataDir.SERIALIZE;
pub const DESERIALIZE = DataDir.DESERIALIZE;

/// Returns the runtime-mode-initialization struct for the selected mode and direction.
pub fn SerialModeInit(comptime MODE: SerialMode, comptime DIR: DataDir) type {
    return switch (comptime DIR) {
        .SERIALIZE => switch (comptime MODE) {
            .PLAIN => void,
            .HMAC, .HMAC_CUSTOM => struct {
                init_val: u64,
                secret_key: []const u8,
            },
            .AEAD, .AEAD_CUSTOM => struct {
                init_vector: []const u8,
                secret_key: []const u8,
            },
        },
        .DESERIALIZE => switch (comptime MODE) {
            .PLAIN => void,
            .HMAC, .HMAC_CUSTOM, .AEAD, .AEAD_CUSTOM => struct {
                secret_key: []const u8,
            },
        },
    };
}

fn write_encoded(rw: anytype, comptime T: type, comptime ENCODE: EncodingAlias, ptr: *const T) anyerror!void {
    if (comptime ENCODE.is_varint()) {
        _ = try rw.write_type(T, ENCODE, ptr);
    } else {
        try rw.write_type(T, ENCODE, ptr);
    }
}

fn opaque_value_ptr(value: anytype) *anyopaque {
    const raw: *const anyopaque = @ptrCast(@alignCast(value));
    return @constCast(raw);
}

fn slice_child(comptime S: type) type {
    return @typeInfo(S).pointer.child;
}

const SER_BYTE_NEW: u8 = 1;
const SER_BYTE_SEEN: u8 = 0;

fn has_type_decl(comptime T: type, comptime name: []const u8) bool {
    return switch (@typeInfo(T)) {
        .@"struct", .@"union", .@"enum", .@"opaque" => @hasDecl(T, name),
        else => false,
    };
}

const SerialKind = enum {
    NONE,
    WHOLE,
    FIELDS,
};

const SerialInfo = struct {
    kind: SerialKind = .NONE,
    field_names: []const [:0]const u8 = &.{},
};

fn find_struct_field_index(comptime T: type, comptime name: []const u8) ?usize {
    const info = @typeInfo(T).@"struct";
    inline for (info.field_names, 0..) |fname, i| {
        if (std.mem.eql(u8, fname, name)) return i;
    }
    return null;
}

fn find_union_field_index(comptime T: type, comptime name: []const u8) ?usize {
    const info = @typeInfo(T).@"union";
    inline for (info.field_names, 0..) |fname, i| {
        if (std.mem.eql(u8, fname, name)) return i;
    }
    return null;
}

fn validate_serial_namespace(comptime S: type, comptime owner: type) void {
    const s_info = @typeInfo(S);
    if (s_info != .@"struct") {
        @compileError("`SERIAL` on type `" ++ @typeName(owner) ++ "` must be a struct namespace type, got `" ++ @typeName(S) ++ "`");
    }
    if (s_info.@"struct".field_names.len != 0) {
        @compileError("`SERIAL` on type `" ++ @typeName(owner) ++ "` must be a static namespace with no runtime fields");
    }
}

fn get_serial_info(comptime T: type) SerialInfo {
    if (comptime !has_type_decl(T, "SERIAL")) return .{};
    const S = @field(T, "SERIAL");
    if (@TypeOf(S) != type) {
        @compileError("`SERIAL` declaration on type `" ++ @typeName(T) ++ "` must be a type namespace (a struct of declarations)");
    }
    comptime validate_serial_namespace(S, T);

    const has_ser = @hasDecl(S, "serialize");
    const has_deser = @hasDecl(S, "deserialize");
    const has_fields = @hasDecl(S, "fields");
    if (has_ser != has_deser) {
        @compileError("`SERIAL` on type `" ++ @typeName(T) ++ "` must define both `serialize` and `deserialize` (or neither)");
    }
    if (has_ser and has_fields) {
        @compileError("`SERIAL` on type `" ++ @typeName(T) ++ "` cannot define both whole-type `serialize`/`deserialize` and `fields`; choose one");
    }
    if (!has_ser and !has_fields) {
        @compileError("`SERIAL` on type `" ++ @typeName(T) ++ "` must define either `serialize`/`deserialize` or `fields`");
    }
    if (has_ser) {
        return .{ .kind = .WHOLE };
    }

    const F = @field(S, "fields");
    if (@TypeOf(F) != type) {
        @compileError("`SERIAL.fields` on type `" ++ @typeName(T) ++ "` must be a type namespace");
    }
    const f_info = @typeInfo(F);
    if (f_info != .@"struct") {
        @compileError("`SERIAL.fields` on type `" ++ @typeName(T) ++ "` must be a struct namespace type");
    }
    if (f_info.@"struct".field_names.len != 0) {
        @compileError("`SERIAL.fields` on type `" ++ @typeName(T) ++ "` must be a static namespace with no runtime fields");
    }
    const names = f_info.@"struct".decl_names;
    inline for (names) |name| {
        const H = @field(F, name);
        if (@TypeOf(H) == type) {
            comptime validate_serial_namespace(H, T);
            const has_hs = @hasDecl(H, "serialize");
            const has_hd = @hasDecl(H, "deserialize");
            if (has_hs != has_hd or !has_hs) {
                @compileError("`SERIAL.fields." ++ name ++ "` on type `" ++ @typeName(T) ++ "` must define both `serialize` and `deserialize`");
            }
        } else if (@TypeOf(H) != EncodingAlias) {
            @compileError("`SERIAL.fields." ++ name ++ "` on type `" ++ @typeName(T) ++ "` must be a handler namespace type or an `EncodingAlias` value");
        }
        switch (@typeInfo(T)) {
            .@"struct" => |si| {
                const idx = find_struct_field_index(T, name) orelse @compileError("`SERIAL.fields` on type `" ++ @typeName(T) ++ "` references unknown or non-runtime field `" ++ name ++ "`");
                if (si.field_attrs[idx].@"comptime") {
                    @compileError("`SERIAL.fields` on type `" ++ @typeName(T) ++ "` references comptime field `" ++ name ++ "`");
                }
                if (si.layout == .@"packed") {
                    @compileError("packed struct `" ++ @typeName(T) ++ "` cannot use field-level `SERIAL.fields." ++ name ++ "` handlers; use a whole-type `SERIAL` override");
                }
            },
            .@"union" => |ui| {
                if (ui.layout != .auto or ui.tag_type == null) {
                    @compileError("union `" ++ @typeName(T) ++ "` can only use `SERIAL.fields` when it is a tagged auto union");
                }
                _ = find_union_field_index(T, name) orelse @compileError("`SERIAL.fields` on union `" ++ @typeName(T) ++ "` references unknown variant `" ++ name ++ "`");
            },
            else => @compileError("`SERIAL.fields` is not supported for type `" ++ @typeName(T) ++ "`; use a whole-type `SERIAL` override"),
        }
    }
    return .{ .kind = .FIELDS, .field_names = names };
}

fn has_custom_whole_serial(comptime T: type) bool {
    return comptime get_serial_info(T).kind == .WHOLE;
}

fn serial_info_for(comptime T: type) SerialInfo {
    return comptime get_serial_info(T);
}

const FieldHandler = union(enum) {
    MANUAL: void,
    ENCODING_ALIAS: EncodingAlias,
};

fn serial_field_handler(comptime ParentT: type, comptime ser: SerialInfo, comptime field_name: [:0]const u8) ?FieldHandler {
    inline for (ser.field_names) |cname| {
        if (std.mem.eql(u8, cname, field_name)) {
            const F = @field(@field(ParentT, "SERIAL"), "fields");
            const H = @field(F, cname);
            if (@TypeOf(H) == EncodingAlias) return .{ .ENCODING_ALIAS = H };
            return .MANUAL;
        }
    }
    return null;
}

const FieldMode = enum {
    AUTO,
    MANUAL,
    ENCODING_ALIAS,
};

const FieldPlan = struct {
    name: [:0]const u8,
    typ: type,
    mode: FieldMode = .AUTO,
    encoding: EncodingAlias = .LITTLE_ENDIAN,
};

fn struct_field_plan_count(comptime T: type) usize {
    const si = @typeInfo(T).@"struct";
    var count: usize = 0;
    inline for (si.field_names, si.field_attrs) |_, attr| {
        if (attr.@"comptime") continue;
        count += 1;
    }
    return count;
}

fn struct_field_plan(comptime T: type) [struct_field_plan_count(T)]FieldPlan {
    const si = @typeInfo(T).@"struct";
    const ser = serial_info_for(T);
    const total = comptime struct_field_plan_count(T);
    var result: [total]FieldPlan = undefined;
    comptime var out_idx: usize = 0;
    // Automatic fields (including EncodingAlias fields) stay in declaration order.
    inline for (si.field_names, si.field_types, si.field_attrs) |fname, ftype, attr| {
        if (attr.@"comptime") continue;
        if (comptime serial_field_handler(T, ser, fname)) |handler| {
            switch (handler) {
                .MANUAL => continue,
                .ENCODING_ALIAS => |enc| {
                    result[out_idx] = .{
                        .name = fname,
                        .typ = ftype,
                        .mode = .ENCODING_ALIAS,
                        .encoding = enc,
                    };
                    out_idx += 1;
                },
            }
        } else {
            result[out_idx] = .{ .name = fname, .typ = ftype };
            out_idx += 1;
        }
    }
    // Manual custom fields follow in SERIAL.fields declaration order.
    inline for (ser.field_names) |cname| {
        const handler = comptime serial_field_handler(T, ser, cname).?;
        if (handler == .MANUAL) {
            const fi = find_struct_field_index(T, cname).?;
            result[out_idx] = .{ .name = cname, .typ = si.field_types[fi], .mode = .MANUAL };
            out_idx += 1;
        }
    }
    return result;
}

fn type_token(comptime T: type) u64 {
    comptime var h: u64 = 14695981039346656037;
    const name = @typeName(T);
    for (name) |c| {
        h ^= c;
        h *%= 1099511628211;
    }
    return h;
}

fn write_error_value(state: anytype, err: anyerror) anyerror!void {
    const rw = state.rw;
    const name = @errorName(err);
    var len: usize = name.len;
    _ = try rw.write_type(usize, .VARINT, &len);
    const RW_IDX = @TypeOf(rw.local_write_pos);
    const count = std.math.cast(RW_IDX, name.len) orelse return error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE;
    try rw.write_n_bytes(count, name.ptr);
}

fn read_error_value(comptime E: type, state: anytype, out: *E) anyerror!void {
    if (comptime E == anyerror) {
        @compileError("cannot automatically deserialize `anyerror`; use a custom `SERIAL` handler with an explicit error set");
    }
    const info = @typeInfo(E).error_set;
    const names = info.error_names orelse @compileError("cannot automatically deserialize `anyerror`; use a custom `SERIAL` handler with an explicit error set");
    const len = try state.read_length_checked();
    if (len > 1024) return error.SERIALIZER_INVALID_ERROR_NAME;
    var buf: [1024]u8 = undefined;
    const RW_IDX = @TypeOf(state.rw.local_read_pos);
    const count = std.math.cast(RW_IDX, len) orelse return error.BYTE_READER_OUT_OF_DATA;
    try state.rw.read_n_bytes(count, &buf);
    const name = buf[0..len];
    inline for (names) |ename| {
        if (std.mem.eql(u8, name, ename)) {
            out.* = @field(E, ename);
            return;
        }
    }
    return error.SERIALIZER_INVALID_ERROR_NAME;
}

fn grow_array(comptime T: type, comptime INLINE_CAP: usize, comptime ALLOC_SOURCE: AllocSource) type {
    return struct {
        const Self = @This();
        const Alloc = AllocAdapter(ALLOC_SOURCE);
        const ALIGN = PowerOf2.align_of_type(T);
        inline_buf: [INLINE_CAP]T = undefined,
        len: usize = 0,
        heap: ?[]T = null,
        allocator: Alloc = .{},
        passed_alloc: Alloc.PassedAlloc = Alloc.NilPassedAlloc,

        fn init(allocator: Alloc, passed_alloc: Alloc.PassedAlloc) Self {
            return .{ .allocator = allocator, .passed_alloc = passed_alloc };
        }

        fn free_heap(self: *Self, h: []T) void {
            const bytes: []u8 = @as([*]u8, @ptrCast(h.ptr))[0 .. h.len * @sizeOf(T)];
            self.allocator.free_raw_native(bytes, ALIGN, self.passed_alloc);
        }

        fn deinit(self: *Self) void {
            if (self.heap) |h| {
                self.free_heap(h);
                self.heap = null;
            }
            self.len = 0;
        }

        fn capacity(self: *const Self) usize {
            if (self.heap) |h| return h.len;
            return INLINE_CAP;
        }

        fn all_ptr(self: *Self) [*]T {
            if (self.heap) |h| return h.ptr;
            return &self.inline_buf;
        }

        fn items(self: *Self) []T {
            return self.all_ptr()[0..self.len];
        }

        fn items_const(self: *const Self) []const T {
            if (self.heap) |h| return h[0..self.len];
            return self.inline_buf[0..self.len];
        }

        fn ensure_capacity(self: *Self, need: usize) anyerror!void {
            if (need <= self.capacity()) return;
            if (comptime ALLOC_SOURCE.CAN_NEVER_ALLOCATE()) return error.SERIALIZER_SCRATCH_ALLOCATOR_REQUIRED;
            var new_cap: usize = if (self.heap) |h| h.len * 2 else INLINE_CAP * 2;
            if (new_cap == 0) new_cap = 1;
            while (new_cap < need) {
                if (new_cap > std.math.maxInt(usize) / 2) return error.OutOfMemory;
                new_cap *= 2;
            }
            const byte_len = std.math.mul(usize, new_cap, @sizeOf(T)) catch return error.OutOfMemory;
            const raw = self.allocator.alloc_raw_native(byte_len, ALIGN, self.passed_alloc) orelse return error.OutOfMemory;
            const new_mem: []T = @as([*]T, @ptrCast(@alignCast(raw)))[0..new_cap];
            const old_len = self.len;
            if (old_len > 0) {
                @memcpy(new_mem[0..old_len], self.items_const());
            }
            if (self.heap) |h| self.free_heap(h);
            self.heap = new_mem;
        }

        fn append(self: *Self, item: T) anyerror!void {
            try self.ensure_capacity(self.len + 1);
            const p = self.all_ptr();
            p[self.len] = item;
            self.len += 1;
        }

        fn pop(self: *Self) T {
            self.len -= 1;
            return self.all_ptr()[self.len];
        }
    };
}

const Frame = struct {
    step: *const fn (state: *anyopaque, frame: *Frame) anyerror!bool = undefined,
    ptr: *anyopaque,
    index: usize = 0,
    aux: usize = 0,
    aux_ptr: ?*anyopaque = null,
    flags: u32 = 0,
};

const Extent = struct {
    start: usize,
    end: usize,
};

const SerNode = struct {
    addr: usize,
    id: usize,
    type_token: u64,
};

const DeserNode = struct {
    ptr: *anyopaque,
    type_token: u64,
    alignment_bytes: usize,
    byte_len: usize,
};

const AllocRecord = struct {
    ptr: [*]u8,
    len: usize,
    alignment_bytes: usize,
};

fn is_plain_mode(comptime mode: SerialMode) bool {
    return switch (mode) {
        .PLAIN => true,
        else => false,
    };
}

fn is_aead_mode(comptime mode: SerialMode) bool {
    return switch (mode) {
        .AEAD, .AEAD_CUSTOM => true,
        else => false,
    };
}

fn hmac_type_for(comptime mode: SerialMode) type {
    return switch (mode) {
        .HMAC => |alg| alg.Type(),
        .HMAC_CUSTOM => |T| T,
        else => @compileError("mode is not an HMAC mode"),
    };
}

fn aead_type_for(comptime mode: SerialMode) type {
    return switch (mode) {
        .AEAD => |alg| alg.Type(),
        .AEAD_CUSTOM => |T| T,
        else => @compileError("mode is not an AEAD mode"),
    };
}

fn validate_hmac_type(comptime H: type, comptime label: []const u8) void {
    if (comptime !@hasDecl(H, "mac_length")) {
        @compileError(label ++ " type `" ++ @typeName(H) ++ "` must declare `mac_length`");
    }
    const mac_len = H.mac_length;
    const mac_len_info = @typeInfo(@TypeOf(mac_len));
    if (comptime !(mac_len_info == .comptime_int or mac_len_info == .int)) {
        @compileError(label ++ " type `" ++ @typeName(H) ++ "` must have an integer comptime `mac_length`");
    }
    if (comptime !(mac_len > 0)) {
        @compileError(label ++ " type `" ++ @typeName(H) ++ "` must have `mac_length > 0`");
    }
    if (comptime !@hasDecl(H, "init")) {
        @compileError(label ++ " type `" ++ @typeName(H) ++ "` must declare `init(key: []const u8)`");
    }
    if (comptime @TypeOf(H.init) != fn ([]const u8) H) {
        @compileError(label ++ " type `" ++ @typeName(H) ++ "` must declare `init(key: []const u8) " ++ @typeName(H) ++ "`");
    }
    if (comptime !@hasDecl(H, "update")) {
        @compileError(label ++ " type `" ++ @typeName(H) ++ "` must declare `update(bytes: []const u8) void`");
    }
    if (comptime @TypeOf(H.update) != fn (*H, []const u8) void) {
        @compileError(label ++ " type `" ++ @typeName(H) ++ "` must declare `update(self: *" ++ @typeName(H) ++ ", bytes: []const u8) void`");
    }
    if (comptime !@hasDecl(H, "final")) {
        @compileError(label ++ " type `" ++ @typeName(H) ++ "` must declare `final(out)`");
    }
    const FinalFn = fn (*H, *[mac_len]u8) void;
    if (comptime @TypeOf(H.final) != FinalFn) {
        @compileError(label ++ " type `" ++ @typeName(H) ++ "` must declare `final(self: *" ++ @typeName(H) ++ ", out: *[mac_length]u8) void`");
    }
}

fn validate_aead_type(comptime A: type, comptime label: []const u8) void {
    if (comptime !@hasDecl(A, "key_length")) @compileError(label ++ " type `" ++ @typeName(A) ++ "` must declare `key_length`");
    if (comptime !@hasDecl(A, "nonce_length")) @compileError(label ++ " type `" ++ @typeName(A) ++ "` must declare `nonce_length`");
    if (comptime !@hasDecl(A, "tag_length")) @compileError(label ++ " type `" ++ @typeName(A) ++ "` must declare `tag_length`");
    if (comptime !(A.key_length > 0)) @compileError(label ++ " type `" ++ @typeName(A) ++ "` must have `key_length > 0`");
    if (comptime !(A.nonce_length > 0)) @compileError(label ++ " type `" ++ @typeName(A) ++ "` must have `nonce_length > 0`");
    if (comptime !(A.tag_length > 0)) @compileError(label ++ " type `" ++ @typeName(A) ++ "` must have `tag_length > 0`");
    if (comptime !@hasDecl(A, "encrypt")) @compileError(label ++ " type `" ++ @typeName(A) ++ "` must declare `encrypt`");
    if (comptime !@hasDecl(A, "decrypt")) @compileError(label ++ " type `" ++ @typeName(A) ++ "` must declare `decrypt`");
    const EncryptFn = fn ([]u8, *[A.tag_length]u8, []const u8, []const u8, [A.nonce_length]u8, [A.key_length]u8) void;
    const DecryptFn = fn ([]u8, []const u8, [A.tag_length]u8, []const u8, [A.nonce_length]u8, [A.key_length]u8) std.crypto.errors.AuthenticationError!void;
    if (comptime @TypeOf(A.encrypt) != EncryptFn) {
        @compileError(label ++ " type `" ++ @typeName(A) ++ "` must declare `encrypt(c, tag, m, ad, nonce, key) void` matching the std.crypto.aead contract");
    }
    if (comptime @TypeOf(A.decrypt) != DecryptFn) {
        @compileError(label ++ " type `" ++ @typeName(A) ++ "` must declare `decrypt(m, c, tag, ad, nonce, key) AuthenticationError!void` matching the std.crypto.aead contract");
    }
}

fn check_mode_config(comptime DEF: anytype, comptime mode: SerialMode, comptime DIR: DataDir) void {
    if (comptime is_plain_mode(mode)) return;
    const RW_DEF = DEF.RW_DEF;
    const LIST_DEF = DEF.LIST_DEF;

    if (comptime LIST_DEF.INDEX_LAYOUT != .SERIAL_INDEXES) {
        @compileError("HMAC and AEAD serialization modes require a contiguous ListSlice with `INDEX_LAYOUT == .SERIAL_INDEXES`; `.RING_BUFFER` and `.GAP_BUFFER` are not supported");
    }
    if (comptime RW_DEF.READS_REMOVE_BYTES_FROM_START_OF_LIST) {
        @compileError("HMAC and AEAD serialization modes reject `READS_REMOVE_BYTES_FROM_START_OF_LIST = true`");
    }
    if (comptime !RW_DEF.INCLUDE_LOWER_LIMIT) {
        @compileError("HMAC and AEAD serialization modes require `ReaderWriterDef.INCLUDE_LOWER_LIMIT = true`");
    }
    if (comptime DIR == .DESERIALIZE and !RW_DEF.INCLUDE_UPPER_LIMIT) {
        @compileError("HMAC and AEAD deserialization requires `ReaderWriterDef.INCLUDE_UPPER_LIMIT = true`");
    }

    const is_reader = switch (comptime RW_DEF.MODE) {
        .READER_FIXED, .READER_WITH_SOURCE_STREAM, .READER_WRITER_FIXED, .READER_WRITER_WITH_GROW_ALLOCATOR => true,
        else => false,
    };
    const is_writer = switch (comptime RW_DEF.MODE) {
        .WRITER_FIXED, .WRITER_WITH_GROW_ALLOCATOR, .READER_WRITER_FIXED, .READER_WRITER_WITH_GROW_ALLOCATOR => true,
        else => false,
    };
    const aead = comptime is_aead_mode(mode);
    if (comptime aead) {
        if (comptime !(is_reader and is_writer)) {
            @compileError("AEAD serialization and deserialization require a ByteReaderWriter with both read and write capability (`.READER_WRITER_FIXED` or `.READER_WRITER_WITH_GROW_ALLOCATOR`)");
        }
        if (comptime LIST_DEF.OWNERSHIP == .REFERENCED_IMMUTABLE) {
            @compileError("AEAD serialization and deserialization require a mutable ListSlice; `REFERENCED_IMMUTABLE` is not supported");
        }
    } else {
        if (comptime DIR == .SERIALIZE) {
            if (comptime !(is_reader and is_writer)) {
                @compileError("HMAC serialization requires a ByteReaderWriter with both read and write capability (for writing the payload and reading it back for hashing)");
            }
        } else {
            if (comptime !is_reader) {
                @compileError("HMAC deserialization requires a ByteReaderWriter with read capability");
            }
        }
    }

    if (comptime DIR == .SERIALIZE) {
        if (comptime RW_DEF.INCLUDE_WRITE_EXTENT_TRACKER != .TRACK_HIGHEST_WRITTEN) {
            @compileError("HMAC and AEAD serialization require `ReaderWriterDef.INCLUDE_WRITE_EXTENT_TRACKER = .TRACK_HIGHEST_WRITTEN`");
        }
        const growable = switch (comptime RW_DEF.MODE) {
            .WRITER_WITH_GROW_ALLOCATOR, .READER_WRITER_WITH_GROW_ALLOCATOR => true,
            else => false,
        };
        if (comptime growable) {
            const fill = RW_DEF.FILL_NEWLY_ALLOCATED_BYTES;
            if (comptime fill == null or fill.? != 0) {
                @compileError("HMAC and AEAD serialization with a growable writer requires `ReaderWriterDef.FILL_NEWLY_ALLOCATED_BYTES = 0`");
            }
        }
    }

    switch (comptime mode) {
        .HMAC => |alg| validate_hmac_type(alg.Type(), "HMAC algorithm"),
        .HMAC_CUSTOM => |T| validate_hmac_type(T, "HMAC_CUSTOM type"),
        .AEAD => |alg| validate_aead_type(alg.Type(), "AEAD algorithm"),
        .AEAD_CUSTOM => |T| validate_aead_type(T, "AEAD custom type"),
        .PLAIN => {},
    }
}

fn add_checked_usize(comptime err: anyerror, a: usize, b: usize) anyerror!usize {
    return std.math.add(usize, a, b) catch return err;
}

fn check_cast_list_index(comptime IDX: type, value: usize) anyerror!IDX {
    return std.math.cast(IDX, value) orelse return error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED;
}

fn list_slice_const_at(rw: anytype, start: usize, end: usize) []const u8 {
    return rw.list.zig_slice_const(@intCast(start), @intCast(end));
}

fn list_slice_mut_at(rw: anytype, start: usize, end: usize) []u8 {
    return rw.list.zig_slice(@intCast(start), @intCast(end));
}

fn list_set_len(rw: anytype, new_len: usize) void {
    rw.list.set_len(@intCast(new_len));
}

fn write_frame_bytes_at_local(rw: anytype, local_pos: usize, bytes: []const u8) anyerror!void {
    const RW_IDX = @TypeOf(rw.absolute_base_pos);
    const abs_pos: RW_IDX = rw.absolute_base_pos + @as(RW_IDX, @intCast(local_pos));
    _ = try rw.seek_write_absolute(abs_pos, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
    try rw.write_n_bytes(@intCast(bytes.len), bytes.ptr);
}

fn ensure_frame_bytes_readable(rw: anytype, local_end: usize) anyerror!void {
    const RW_IDX = @TypeOf(rw.local_read_pos);
    const end_idx: RW_IDX = try check_cast_list_index(RW_IDX, local_end);
    rw.bounded_fill_read_to(end_idx) catch |err| switch (err) {
        error.BYTE_READER_OUT_OF_DATA => return error.SERIALIZER_TRUNCATED_FRAME,
        else => return err,
    };
}

fn write_protected_footer(rw: anytype, payload_end: usize, frame_end: usize, footer: []const u8) anyerror!void {
    rw.local_write_pos = @intCast(payload_end);
    try rw.write_n_bytes(@intCast(footer.len), footer.ptr);
    list_set_len(rw, frame_end);
}

fn serialize_root_protected(
    comptime DEF: anytype,
    comptime mode: SerialMode,
    mode_init: SerialModeInit(mode, .SERIALIZE),
    rw: *DEF.ByteReaderWriter(),
    comptime RootT: type,
    root_ptr: *anyopaque,
    options: SerializeOptions,
    comptime TEMP_ALLOC_SOURCE: AllocSource,
    temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE),
    passed_temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE).PassedAlloc,
) anyerror!void {
    const State = ser_state_for(DEF);
    const RW_DEF = DEF.RW_DEF;
    const RW_IDX = if (DEF.RW_DEF.INDEX_TYPE_OVERRIDE) |T| T else DEF.LIST_DEF.IDX;
    const is_aead = comptime is_aead_mode(mode);
    const AeadTy = if (comptime is_aead) aead_type_for(mode) else void;
    const HashTy = if (comptime is_aead) void else hmac_type_for(mode);
    const header_len: usize = comptime if (is_aead) AeadTy.nonce_length + 8 else 16;
    const footer_len: usize = comptime if (is_aead) AeadTy.tag_length else HashTy.mac_length;
    const min_frame_len = comptime std.math.add(usize, header_len, footer_len) catch unreachable;
    const has_upper = comptime RW_DEF.INCLUDE_UPPER_LIMIT;
    const growable = comptime switch (RW_DEF.MODE) {
        .WRITER_WITH_GROW_ALLOCATOR, .READER_WRITER_WITH_GROW_ALLOCATOR => true,
        else => false,
    };

    const limit_snap = rw.snapshot_limits();
    const initial_lower: usize = @intCast(rw.lower_limit);
    const physical_upper: usize = if (comptime growable) std.math.maxInt(usize) else @intCast(rw.list.get_cap());
    const initial_upper: usize = if (comptime has_upper)
        @min(@as(usize, @intCast(rw.upper_limit)), physical_upper)
    else
        physical_upper;
    const initial_extent = rw.write_extent;
    const initial_write_pos = rw.local_write_pos;
    const initial_read_pos = rw.local_read_pos;
    errdefer {
        rw.write_extent = initial_extent;
        rw.local_write_pos = initial_write_pos;
        rw.local_read_pos = initial_read_pos;
    }

    if (options.max_serial_length < min_frame_len) return error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED;
    const max_payload_by_serial = options.max_serial_length - min_frame_len;

    const header_start: usize = @intCast(rw.local_write_pos);
    if (header_start < initial_lower) return error.SERIALIZER_FRAME_OUT_OF_BOUNDS;
    const header_end = try add_checked_usize(error.SERIALIZER_FRAME_OUT_OF_BOUNDS, header_start, header_len);
    if (header_end < header_start) return error.SERIALIZER_FRAME_OUT_OF_BOUNDS;
    const min_frame_end = try add_checked_usize(error.SERIALIZER_FRAME_OUT_OF_BOUNDS, header_start, min_frame_len);
    if (min_frame_end > initial_upper) return error.SERIALIZER_FRAME_OUT_OF_BOUNDS;

    const max_payload_by_upper = initial_upper - min_frame_end;
    const max_payload_len = @min(max_payload_by_serial, max_payload_by_upper);

    // Reserve the fixed-size header area. This must fit the writer's initial bounds.
    _ = try check_cast_list_index(RW_IDX, header_end);
    try rw.skip_write_n_bytes(@intCast(header_len));
    const payload_start: usize = @intCast(rw.local_write_pos);
    const cap_now: usize = @intCast(rw.list.get_cap());
    const zero_end = @min(cap_now, initial_upper);
    if (zero_end > payload_start) {
        const zero_bytes = rw.list.zig_slice_within_cap(@intCast(payload_start), @intCast(zero_end));
        @memset(zero_bytes, 0);
    }

    rw.write_extent = @intCast(payload_start);

    var state = State.init(rw, temp_alloc, passed_temp_alloc, options);
    defer state.deinit();

    {
        defer rw.restore_limits(limit_snap);
        rw.lower_limit = @intCast(payload_start);
        if (comptime has_upper) {
            const upper_pos = try add_checked_usize(error.SERIALIZER_FRAME_OUT_OF_BOUNDS, payload_start, max_payload_len);
            rw.upper_limit = @intCast(@min(initial_upper, upper_pos));
        }
        state.run_root(RootT, root_ptr) catch |err| {
            if (err == error.BYTE_WRITER_WRITE_BEYOND_UPPER_LIMIT or err == error.BYTE_WRITER_SEEK_WRITE_BEYOND_UPPER_LIMIT) {
                if (max_payload_by_serial < max_payload_by_upper) return error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED;
            }
            return err;
        };
    }

    const raw_extent: usize = @intCast(rw.write_extent);
    const payload_end = @max(raw_extent, payload_start);
    const payload_len = payload_end - payload_start;
    if (payload_len > max_payload_len) return error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED;
    const frame_end = try add_checked_usize(error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED, payload_end, footer_len);
    if (frame_end > initial_upper) return error.SERIALIZER_FRAME_OUT_OF_BOUNDS;
    const frame_len = (try add_checked_usize(error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED, header_len, payload_len)) + footer_len;
    if (frame_len > options.max_serial_length) return error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED;

    var header_buf: [header_len]u8 = undefined;
    if (comptime is_aead) {
        assert_with_reason(mode_init.init_vector.len == AeadTy.nonce_length, @src(), "AEAD nonce/init_vector length must be {d}, got {d}", .{ AeadTy.nonce_length, mode_init.init_vector.len });
        @memcpy(header_buf[0..AeadTy.nonce_length], mode_init.init_vector);
        std.mem.writeInt(u64, header_buf[AeadTy.nonce_length..][0..8], @intCast(payload_len), .little);
    } else {
        std.mem.writeInt(u64, header_buf[0..8], mode_init.init_val, .little);
        std.mem.writeInt(u64, header_buf[8..16], @intCast(payload_len), .little);
    }

    // Patch the header with limits restored to the outer caller's state.
    try write_frame_bytes_at_local(rw, header_start, &header_buf);
    rw.local_write_pos = @intCast(payload_end);

    if (comptime is_aead) {
        assert_with_reason(mode_init.secret_key.len == AeadTy.key_length, @src(), "AEAD secret_key length must be {d}, got {d}", .{ AeadTy.key_length, mode_init.secret_key.len });
        var key: [AeadTy.key_length]u8 = undefined;
        @memcpy(&key, mode_init.secret_key);
        var nonce: [AeadTy.nonce_length]u8 = undefined;
        @memcpy(&nonce, header_buf[0..AeadTy.nonce_length]);
        var tag: [AeadTy.tag_length]u8 = undefined;
        const ad = header_buf[AeadTy.nonce_length..][0..8];
        const payload = list_slice_mut_at(rw, payload_start, payload_end);
        AeadTy.encrypt(payload, &tag, payload, ad, nonce, key);
        try write_protected_footer(rw, payload_end, frame_end, &tag);
    } else {
        const payload = list_slice_const_at(rw, payload_start, payload_end);
        var hasher = HashTy.init(mode_init.secret_key);
        hasher.update(header_buf[0..8]);
        hasher.update(header_buf[8..16]);
        hasher.update(payload);
        var mac: [HashTy.mac_length]u8 = undefined;
        hasher.final(&mac);
        try write_protected_footer(rw, payload_end, frame_end, &mac);
    }
    rw.local_read_pos = initial_read_pos;
}

fn deserialize_root_protected(
    comptime DEF: anytype,
    comptime mode: SerialMode,
    mode_init: SerialModeInit(mode, .DESERIALIZE),
    rw: *DEF.ByteReaderWriter(),
    comptime RootT: type,
    dest_ptr: *anyopaque,
    options: DeserializeOptions,
    comptime DATA_ALLOC_SOURCE: AllocSource,
    data_alloc: AllocAdapter(DATA_ALLOC_SOURCE),
    passed_data_alloc: AllocAdapter(DATA_ALLOC_SOURCE).PassedAlloc,
    comptime TEMP_ALLOC_SOURCE: AllocSource,
    temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE),
    passed_temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE).PassedAlloc,
) anyerror!void {
    const State = deser_state_for(DEF);
    const is_aead = comptime is_aead_mode(mode);
    const AeadTy = if (comptime is_aead) aead_type_for(mode) else void;
    const HashTy = if (comptime is_aead) void else hmac_type_for(mode);
    const header_len: usize = comptime if (is_aead) AeadTy.nonce_length + 8 else 16;
    const footer_len: usize = comptime if (is_aead) AeadTy.tag_length else HashTy.mac_length;
    const min_frame_len = comptime std.math.add(usize, header_len, footer_len) catch unreachable;

    const RW_DEF = DEF.RW_DEF;
    const has_write = comptime switch (RW_DEF.MODE) {
        .READER_WRITER_FIXED, .READER_WRITER_WITH_GROW_ALLOCATOR, .WRITER_FIXED, .WRITER_WITH_GROW_ALLOCATOR => true,
        else => false,
    };
    const has_tracker = comptime RW_DEF.INCLUDE_WRITE_EXTENT_TRACKER != .NO_WRITE_EXTENT_TRACKER;
    const limit_snap = rw.snapshot_limits();
    const initial_lower: usize = @intCast(rw.lower_limit);
    const initial_upper: usize = @intCast(rw.upper_limit);
    const initial_write_pos: if (has_write) @TypeOf(rw.local_write_pos) else void = if (comptime has_write) rw.local_write_pos else {};
    const initial_extent: if (has_tracker) @TypeOf(rw.write_extent) else void = if (comptime has_tracker) rw.write_extent else {};
    const header_start: usize = @intCast(rw.local_read_pos);
    if (header_start < initial_lower) return error.SERIALIZER_FRAME_OUT_OF_BOUNDS;
    if (options.max_serial_length < min_frame_len) return error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED;
    const max_payload_len = options.max_serial_length - min_frame_len;

    const header_end = try add_checked_usize(error.SERIALIZER_FRAME_OUT_OF_BOUNDS, header_start, header_len);
    if (header_end > initial_upper) return error.SERIALIZER_FRAME_OUT_OF_BOUNDS;
    _ = try check_cast_list_index(@TypeOf(rw.local_read_pos), header_end);
    try ensure_frame_bytes_readable(rw, header_end);

    var header_copy: [header_len]u8 = undefined;
    @memcpy(&header_copy, list_slice_const_at(rw, header_start, header_end));
    var payload_len: usize = undefined;
    var nonce_buf: if (is_aead) [AeadTy.nonce_length]u8 else void = if (comptime is_aead) undefined else {};
    var ad_buf: if (is_aead) [8]u8 else void = if (comptime is_aead) undefined else {};

    if (comptime is_aead) {
        @memcpy(&nonce_buf, header_copy[0..AeadTy.nonce_length]);
        @memcpy(&ad_buf, header_copy[AeadTy.nonce_length..][0..8]);
        const len_u64 = std.mem.readInt(u64, header_copy[AeadTy.nonce_length..][0..8], .little);
        if (len_u64 > std.math.maxInt(usize)) return error.SERIALIZER_INVALID_FRAME_LENGTH;
        payload_len = @intCast(len_u64);
    } else {
        const len_u64 = std.mem.readInt(u64, header_copy[8..16], .little);
        if (len_u64 > std.math.maxInt(usize)) return error.SERIALIZER_INVALID_FRAME_LENGTH;
        payload_len = @intCast(len_u64);
    }
    if (payload_len > max_payload_len) return error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED;

    const payload_start = header_end;
    const payload_end = try add_checked_usize(error.SERIALIZER_INVALID_FRAME_LENGTH, payload_start, payload_len);
    const frame_end = try add_checked_usize(error.SERIALIZER_INVALID_FRAME_LENGTH, payload_end, footer_len);
    if (frame_end > initial_upper) return error.SERIALIZER_FRAME_OUT_OF_BOUNDS;
    _ = try check_cast_list_index(@TypeOf(rw.local_read_pos), frame_end);
    try ensure_frame_bytes_readable(rw, frame_end);

    const stored_footer = list_slice_const_at(rw, payload_end, frame_end);
    if (comptime is_aead) {
        var tag: [AeadTy.tag_length]u8 = undefined;
        @memcpy(&tag, stored_footer[0..AeadTy.tag_length]);
        assert_with_reason(mode_init.secret_key.len == AeadTy.key_length, @src(), "AEAD secret_key length must be {d}, got {d}", .{ AeadTy.key_length, mode_init.secret_key.len });
        var key: [AeadTy.key_length]u8 = undefined;
        @memcpy(&key, mode_init.secret_key);
        const payload = list_slice_mut_at(rw, payload_start, payload_end);
        AeadTy.decrypt(payload, payload, tag, &ad_buf, nonce_buf, key) catch {
            return error.SERIALIZER_AUTHENTICATION_FAILED;
        };
    } else {
        const stored_mac = stored_footer[0..HashTy.mac_length].*;
        const payload = list_slice_const_at(rw, payload_start, payload_end);
        var hasher = HashTy.init(mode_init.secret_key);
        hasher.update(header_copy[0..8]);
        hasher.update(header_copy[8..16]);
        hasher.update(payload);
        var computed: [HashTy.mac_length]u8 = undefined;
        hasher.final(&computed);
        if (!std.crypto.timing_safe.eql([HashTy.mac_length]u8, computed, stored_mac)) {
            return error.SERIALIZER_HASH_MISMATCH;
        }
    }

    var state = State.init(rw, data_alloc, passed_data_alloc, temp_alloc, passed_temp_alloc, options);
    defer state.deinit();

    rw.local_read_pos = @intCast(payload_start);
    {
        defer rw.restore_limits(limit_snap);
        rw.lower_limit = @intCast(payload_start);
        rw.upper_limit = @intCast(payload_end);
        state.run_root_result(RootT, dest_ptr) catch |err| {
            state.rollback_allocations();
            rw.local_read_pos = @intCast(header_start);
            if (comptime has_write) rw.local_write_pos = initial_write_pos;
            if (comptime has_tracker) rw.write_extent = initial_extent;
            return err;
        };
    }
    rw.local_read_pos = @intCast(frame_end);
    if (comptime has_write) rw.local_write_pos = initial_write_pos;
    if (comptime has_tracker) rw.write_extent = initial_extent;
}

/// Serializes a root value with the requested protection mode.
///
/// In protected modes the payload limits are installed only immediately before invoking the root
/// codec and are restored exactly via `defer` afterward (including error paths). Each custom
/// codec invocation also snapshots and restores its received limits, so temporary tightening does
/// not leak into a parent codec. Serialization owns the buffer tail within
/// the caller's initial upper bound: payload capacity in the initial bounds is zeroed before the
/// codec and the final list length is truncated to the frame end.
pub fn serialize_root(
    comptime DEF: anytype,
    rw: *DEF.ByteReaderWriter(),
    value: anytype,
    comptime mode: SerialMode,
    mode_init: SerialModeInit(mode, .SERIALIZE),
    options: SerializeOptions,
    comptime TEMP_ALLOC_SOURCE: AllocSource,
    temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE),
    passed_temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE).PassedAlloc,
) anyerror!void {
    comptime check_mode_config(DEF, mode, .SERIALIZE);
    const SER_DEF = DEF.with_temp_alloc_source(TEMP_ALLOC_SOURCE);
    const info = @typeInfo(@TypeOf(value));
    if (info != .pointer or info.pointer.size != .one) {
        @compileError("serialize expects a pointer to the root value (for example `&value` or `ptr`), got `" ++ @typeName(@TypeOf(value)) ++ "`");
    }
    const RootT = info.pointer.child;
    const root_ptr = opaque_value_ptr(value);
    if (comptime is_plain_mode(mode)) {
        const State = ser_state_for(SER_DEF);
        var state = State.init(rw, temp_alloc, passed_temp_alloc, options);
        defer state.deinit();
        try state.run_root(RootT, root_ptr);
        return;
    }
    try serialize_root_protected(SER_DEF, mode, mode_init, rw, RootT, root_ptr, options, TEMP_ALLOC_SOURCE, temp_alloc, passed_temp_alloc);
}

/// Deserializes a root value with the requested protection mode.
///
/// In protected modes the complete frame is bounded-filled and its footer/tag copied before any
/// payload limits are installed. HMAC verification / AEAD decryption happens over the entire
/// payload range before the root codec runs. Payload limits are installed only immediately before
/// invoking the root codec and restored exactly via `defer`. On success the read position advances
/// past the complete frame; on codec error it is restored to the frame start and tracked
/// allocations are rolled back. Exact payload consumption is a codec/schema contract: any
/// unconsumed bytes remain inside the authenticated/decrypted payload and cannot escape the
/// payload bounds.
pub fn deserialize_root(
    comptime DDEF: anytype,
    rw: *DDEF.ByteReaderWriter(),
    dest: anytype,
    comptime mode: SerialMode,
    mode_init: SerialModeInit(mode, .DESERIALIZE),
    options: DeserializeOptions,
    comptime DATA_ALLOC_SOURCE: AllocSource,
    data_alloc: AllocAdapter(DATA_ALLOC_SOURCE),
    passed_data_alloc: AllocAdapter(DATA_ALLOC_SOURCE).PassedAlloc,
    comptime TEMP_ALLOC_SOURCE: AllocSource,
    temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE),
    passed_temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE).PassedAlloc,
) anyerror!void {
    comptime check_mode_config(DDEF, mode, .DESERIALIZE);
    const DES_DEF = DDEF.with_alloc_source(DATA_ALLOC_SOURCE).with_temp_alloc_source(TEMP_ALLOC_SOURCE);
    const info = @typeInfo(@TypeOf(dest));
    if (info != .pointer or info.pointer.size != .one) {
        @compileError("deserialize expects a pointer to the destination value (for example `&value`), got `" ++ @typeName(@TypeOf(dest)) ++ "`");
    }
    const RootT = info.pointer.child;
    const dest_ptr: *anyopaque = @ptrCast(@alignCast(dest));
    if (comptime is_plain_mode(mode)) {
        const State = deser_state_for(DES_DEF);
        var state = State.init(rw, data_alloc, passed_data_alloc, temp_alloc, passed_temp_alloc, options);
        defer state.deinit();
        state.run_root_result(RootT, dest_ptr) catch |err| {
            state.rollback_allocations();
            return err;
        };
        return;
    }
    try deserialize_root_protected(DES_DEF, mode, mode_init, rw, RootT, dest_ptr, options, DATA_ALLOC_SOURCE, data_alloc, passed_data_alloc, TEMP_ALLOC_SOURCE, temp_alloc, passed_temp_alloc);
}

pub fn serializer_for(comptime DEF: anytype) type {
    const State = ser_state_for(DEF);
    const RW = DEF.ByteReaderWriter();
    return struct {
        const Self = @This();
        pub const StateType = State;
        state: *State,

        pub fn rw(self: Self) *RW {
            return self.state.rw;
        }
        pub fn byte_reader_writer(self: Self) *RW {
            return self.state.rw;
        }
        pub fn writer(self: Self) *RW {
            return self.state.rw;
        }
        pub fn options(self: Self) *const SerializeOptions {
            return &self.state.options;
        }
        pub fn serialize(self: Self, value: anytype) anyerror!void {
            const info = @typeInfo(@TypeOf(value));
            if (info != .pointer or info.pointer.size != .one) {
                @compileError("Serializer.serialize expects a pointer to a value, got `" ++ @typeName(@TypeOf(value)) ++ "`");
            }
            const T = info.pointer.child;
            try self.state.run_value(T, opaque_value_ptr(value), .LITTLE_ENDIAN);
        }

        fn write_value(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, v: T) anyerror!void {
            var tmp = v;
            if (comptime ENCODE.is_varint()) {
                _ = try self.rw().write_type(T, ENCODE, &tmp);
            } else {
                try self.rw().write_type(T, ENCODE, &tmp);
            }
        }
        /// Writes a full byte slice via the ByteReaderWriter `write_n_bytes` operation, narrowing the
        /// slice length to the reader/writer index type.
        fn write_slice(self: Self, bytes: []const u8) anyerror!void {
            const RW_IDX = @TypeOf(self.rw().local_write_pos);
            const count = std.math.cast(RW_IDX, bytes.len) orelse return error.BYTE_WRITER_OUT_OF_SPACE_TO_WRITE;
            try self.rw().write_n_bytes(count, bytes.ptr);
        }
        pub fn write_string(self: Self, s: []const u8) anyerror!void {
            try self.write_length(s.len);
            try self.write_slice(s);
        }
        /// Writes a single canonical bool byte (0 or 1).
        pub fn write_bool(self: Self, v: bool) anyerror!void {
            try self.write_value(bool, .LITTLE_ENDIAN, v);
        }
        /// Writes an enum value in the selected encoding. The tag is validated by construction.
        pub fn write_enum(self: Self, comptime E: type, comptime ENCODE: RW.DefEncodingAlias, v: E) anyerror!void {
            try self.write_value(E, ENCODE, v);
        }
        pub fn write_float(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, v: T) anyerror!void {
            try self.write_value(T, ENCODE, v);
        }
        pub fn write_bytes(self: Self, bytes: []const u8) anyerror!void {
            return self.write_slice(bytes);
        }
        pub fn write_byte(self: Self, v: u8) anyerror!void {
            try self.write_value(u8, .LITTLE_ENDIAN, v);
        }
        pub fn write_u8(self: Self, v: u8) anyerror!void {
            try self.write_value(u8, .LITTLE_ENDIAN, v);
        }
        pub fn write_u16(self: Self, comptime ENCODE: RW.DefEncodingAlias, v: u16) anyerror!void {
            try self.write_value(u16, ENCODE, v);
        }
        pub fn write_u32(self: Self, comptime ENCODE: RW.DefEncodingAlias, v: u32) anyerror!void {
            try self.write_value(u32, ENCODE, v);
        }
        pub fn write_u64(self: Self, comptime ENCODE: RW.DefEncodingAlias, v: u64) anyerror!void {
            try self.write_value(u64, ENCODE, v);
        }
        pub fn write_i8(self: Self, v: i8) anyerror!void {
            try self.write_value(i8, .LITTLE_ENDIAN, v);
        }
        pub fn write_i16(self: Self, comptime ENCODE: RW.DefEncodingAlias, v: i16) anyerror!void {
            try self.write_value(i16, ENCODE, v);
        }
        pub fn write_i32(self: Self, comptime ENCODE: RW.DefEncodingAlias, v: i32) anyerror!void {
            try self.write_value(i32, ENCODE, v);
        }
        pub fn write_i64(self: Self, comptime ENCODE: RW.DefEncodingAlias, v: i64) anyerror!void {
            try self.write_value(i64, ENCODE, v);
        }
        pub fn write_f32(self: Self, comptime ENCODE: RW.DefEncodingAlias, v: f32) anyerror!void {
            try self.write_value(f32, ENCODE, v);
        }
        pub fn write_f64(self: Self, comptime ENCODE: RW.DefEncodingAlias, v: f64) anyerror!void {
            try self.write_value(f64, ENCODE, v);
        }

        pub fn write_op(self: Self, comptime USAGE: RW.DefWriteOpUsage, comptime ELEM: RW.DefOpElem, comptime QUANT: RW.DefWriteOpQuantity, count: RW.DefWriteOpCountOrVoid(QUANT), comptime LOC: RW.DefOpLocation, offset: RW.DefOpOffset(LOC), comptime ENC: RW.DefOpEncoding, comptime EXTRA: RW.DefExtraWriteSettings, comptime ADV: RW.DefWriteOpAdvance, comptime GROW: RW.DefWriteOpGrow, src: RW.WriteOpSrc(USAGE, ELEM.Type())) anyerror!RW.WriteOpResult(USAGE, ELEM, ENC) {
            return self.rw().write_op(USAGE, ELEM, QUANT, count, LOC, offset, ENC, EXTRA, ADV, GROW, src);
        }
        pub fn write_pos(self: Self) @TypeOf(self.rw().local_write_pos) {
            return self.rw().local_write_pos;
        }
        pub fn read_pos(self: Self) @TypeOf(self.rw().local_read_pos) {
            return self.rw().local_read_pos;
        }
        pub fn write_seek_absolute(self: Self, pos: anytype, comptime CLAMP: RW.DefSeekClamp) @TypeOf(self.rw().seek_write_absolute(pos, CLAMP)) {
            return self.rw().seek_write_absolute(pos, CLAMP);
        }
        pub fn write_seek(self: Self, comptime ORIGIN: RW.DefSeekOrigin, offset: anytype, comptime CLAMP: RW.DefSeekClamp) @TypeOf(self.rw().seek_write(ORIGIN, offset, CLAMP)) {
            return self.rw().seek_write(ORIGIN, offset, CLAMP);
        }

        /// Writes an integer value of any type in the selected encoding. `usize`/`isize` use
        /// their canonical 64-bit fixed-width form for byte-order encodings, and their natural
        /// width for varint encodings.
        pub fn write_int(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, v: T) anyerror!void {
            if (comptime !ENCODE.is_varint()) {
                if (T == usize) {
                    var raw: u64 = @intCast(v);
                    try self.rw().write_type(u64, ENCODE, &raw);
                    return;
                }
                if (T == isize) {
                    var raw: u64 = @bitCast(@as(i64, @intCast(v)));
                    try self.rw().write_type(u64, ENCODE, &raw);
                    return;
                }
            }
            try self.write_value(T, ENCODE, v);
        }
        /// Writes a value of any type as a varint (any bit width; the maximum encoded length
        /// is determined by `T` itself).
        pub fn write_varint(self: Self, comptime T: type, v: T) anyerror!void {
            try self.write_value(T, .VARINT, v);
        }
        /// Writes a usize length prefix as a strict varint.
        pub fn write_length(self: Self, v: usize) anyerror!void {
            try self.write_varint(usize, v);
        }
        pub fn err_info(self: Self) ?RW.ErrorInfo {
            return self.rw().err_info;
        }
        pub fn write_n_bytes(self: Self, count: anytype, src: [*]const u8) anyerror!void {
            return self.rw().write_n_bytes(count, src);
        }
        pub fn write_up_to_n_bytes(self: Self, count: anytype, src: [*]const u8) @TypeOf(self.rw().write_up_to_n_bytes(count, src)) {
            return self.rw().write_up_to_n_bytes(count, src);
        }
        pub fn write_type(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, src: *const T) RW.TypedSingleResult(ENCODE) {
            return self.rw().write_type(T, ENCODE, src);
        }
        pub fn write_up_to_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, count: usize, src: [*]const T) RW.TypedCountResult(ENCODE) {
            return self.rw().write_up_to_n_types(T, ENCODE, count, src);
        }
        pub fn write_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, count: usize, src: [*]const T) RW.TypedCountResult(ENCODE) {
            return self.rw().write_n_types(T, ENCODE, count, src);
        }
        pub fn set_n_bytes(self: Self, count: anytype, src: [*]const u8) anyerror!void {
            return self.rw().set_n_bytes(count, src);
        }
        pub fn set_type(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, src: *const T) RW.TypedSingleResult(ENCODE) {
            return self.rw().set_type(T, ENCODE, src);
        }
        pub fn set_up_to_n_bytes(self: Self, count: anytype, src: [*]const u8) @TypeOf(self.rw().set_up_to_n_bytes(count, src)) {
            return self.rw().set_up_to_n_bytes(count, src);
        }
        pub fn set_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, count: usize, src: [*]const T) RW.TypedCountResult(ENCODE) {
            return self.rw().set_n_types(T, ENCODE, count, src);
        }
        pub fn skip_write_n_bytes(self: Self, count: anytype) anyerror!void {
            return self.rw().skip_write_n_bytes(count);
        }
        pub fn skip_write_up_to_n_bytes(self: Self, count: anytype) @TypeOf(self.rw().skip_write_up_to_n_bytes(count)) {
            return self.rw().skip_write_up_to_n_bytes(count);
        }
        pub fn skip_write_type(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias) RW.TypedSingleResult(ENCODE) {
            return self.rw().skip_write_type(T, ENCODE);
        }
        pub fn skip_write_up_to_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, count: usize) RW.TypedCountResult(ENCODE) {
            return self.rw().skip_write_up_to_n_types(T, ENCODE, count);
        }
        pub fn skip_write_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, count: usize) RW.TypedCountResult(ENCODE) {
            return self.rw().skip_write_n_types(T, ENCODE, count);
        }
        /// Advances the write position forward to the next `alignment`-aligned byte position on
        /// the data buffer. Returns the number of bytes skipped.
        pub fn skip_write_to_align(self: Self, alignment: usize) @TypeOf(self.rw().skip_write_to_align(alignment)) {
            return self.rw().skip_write_to_align(alignment);
        }
        pub fn view_write_n_bytes(self: Self, count: anytype) @TypeOf(self.rw().view_write_n_bytes(count)) {
            return self.rw().view_write_n_bytes(count);
        }
        pub fn view_write_up_to_n_bytes(self: Self, count: anytype) @TypeOf(self.rw().view_write_up_to_n_bytes(count)) {
            return self.rw().view_write_up_to_n_bytes(count);
        }
        pub fn view_advance_write_n_bytes(self: Self, count: anytype) @TypeOf(self.rw().view_advance_write_n_bytes(count)) {
            return self.rw().view_advance_write_n_bytes(count);
        }
        pub fn seek_write_absolute(self: Self, pos: anytype, comptime CLAMP: RW.DefSeekClamp) @TypeOf(self.rw().seek_write_absolute(pos, CLAMP)) {
            return self.rw().seek_write_absolute(pos, CLAMP);
        }
        pub fn seek_write(self: Self, comptime ORIGIN: RW.DefSeekOrigin, offset: anytype, comptime CLAMP: RW.DefSeekClamp) @TypeOf(self.rw().seek_write(ORIGIN, offset, CLAMP)) {
            return self.rw().seek_write(ORIGIN, offset, CLAMP);
        }
        pub fn seek_write_forward(self: Self, comptime ORIGIN: RW.DefSeekOrigin, offset: anytype, comptime CLAMP: RW.DefSeekClamp) @TypeOf(self.rw().seek_write_forward(ORIGIN, offset, CLAMP)) {
            return self.rw().seek_write_forward(ORIGIN, offset, CLAMP);
        }
        pub fn seek_write_backward(self: Self, comptime ORIGIN: RW.DefSeekOrigin, offset: anytype, comptime CLAMP: RW.DefSeekClamp) @TypeOf(self.rw().seek_write_backward(ORIGIN, offset, CLAMP)) {
            return self.rw().seek_write_backward(ORIGIN, offset, CLAMP);
        }
    };
}

pub fn ser_state_for(comptime DEF: anytype) type {
    const RW = DEF.ByteReaderWriter();
    const TempAlloc = AllocAdapter(DEF.TEMP_ALLOC_SOURCE);
    return struct {
        const Self = @This();
        const Serializer = serializer_for(DEF);
        const NodeList = grow_array(SerNode, 64, DEF.TEMP_ALLOC_SOURCE);
        const ExtentList = grow_array(Extent, 64, DEF.TEMP_ALLOC_SOURCE);
        const FrameStack = grow_array(Frame, 128, DEF.TEMP_ALLOC_SOURCE);

        rw: *RW,
        temp_alloc: TempAlloc,
        passed_temp_alloc: TempAlloc.PassedAlloc,
        options: SerializeOptions,
        nodes: NodeList,
        extents: ExtentList,
        stack: FrameStack,
        next_node_id: usize = 1,
        custom_depth: usize = 0,

        fn init(rw: *RW, temp_alloc: TempAlloc, passed_temp_alloc: TempAlloc.PassedAlloc, options: SerializeOptions) Self {
            return .{
                .rw = rw,
                .temp_alloc = temp_alloc,
                .passed_temp_alloc = passed_temp_alloc,
                .options = options,
                .nodes = NodeList.init(temp_alloc, passed_temp_alloc),
                .extents = ExtentList.init(temp_alloc, passed_temp_alloc),
                .stack = FrameStack.init(temp_alloc, passed_temp_alloc),
            };
        }

        fn deinit(self: *Self) void {
            self.nodes.deinit();
            self.extents.deinit();
            self.stack.deinit();
        }

        fn serializer(self: *Self) Serializer {
            return .{ .state = self };
        }

        fn check_depth(self: *Self) anyerror!void {
            if (self.stack.len + self.custom_depth >= self.options.max_depth) return error.SERIALIZER_DEPTH_LIMIT_EXCEEDED;
        }

        fn lookup_node(self: *Self, addr: usize, tok: u64) ?usize {
            for (self.nodes.items_const()) |n| {
                if (n.addr == addr and n.type_token == tok) return n.id;
            }
            return null;
        }

        fn is_inside_extent(self: *Self, addr: usize) bool {
            for (self.extents.items_const()) |e| {
                if (addr >= e.start and addr < e.end) return true;
            }
            return false;
        }

        fn add_node(self: *Self, addr: usize, tok: u64) anyerror!usize {
            if (self.nodes.len >= self.options.max_pointer_nodes) return error.SERIALIZER_POINTER_NODE_LIMIT_EXCEEDED;
            const id = self.next_node_id;
            try self.nodes.append(.{ .addr = addr, .id = id, .type_token = tok });
            self.next_node_id += 1;
            return id;
        }

        fn add_extent_for(self: *Self, addr: usize, size: usize) anyerror!void {
            if (size == 0) return;
            const end = std.math.add(usize, addr, size) catch return;
            try self.extents.append(.{ .start = addr, .end = end });
        }

        fn invoke_custom_whole(self: *Self, comptime T: type, ptr: *anyopaque) anyerror!void {
            try self.check_depth();
            const limit_snap = self.rw.snapshot_limits();
            defer self.rw.restore_limits(limit_snap);
            self.custom_depth += 1;
            defer self.custom_depth -= 1;
            const S = @field(T, "SERIAL");
            const p: *const T = @ptrCast(@alignCast(ptr));
            try S.serialize(p, DEF, self.serializer());
        }

        fn invoke_custom_field(self: *Self, comptime ParentT: type, comptime FieldT: type, comptime field_name: [:0]const u8, field_ptr: *const FieldT, parent_ptr: *const ParentT) anyerror!void {
            try self.check_depth();
            const limit_snap = self.rw.snapshot_limits();
            defer self.rw.restore_limits(limit_snap);
            self.custom_depth += 1;
            defer self.custom_depth -= 1;
            const F = @field(@field(ParentT, "SERIAL"), "fields");
            const H = @field(F, field_name);
            try H.serialize(field_ptr, parent_ptr, DEF, self.serializer());
        }

        fn push_value(self: *Self, comptime T: type, ptr: *anyopaque, comptime ENCODE: EncodingAlias) anyerror!void {
            if (comptime has_custom_whole_serial(T)) {
                try self.invoke_custom_whole(T, ptr);
                return;
            }
            try self.check_depth();
            try self.stack.append(.{
                .step = step_for(T, ENCODE),
                .ptr = ptr,
            });
        }

        fn run_value(self: *Self, comptime T: type, ptr: *anyopaque, comptime ENCODE: EncodingAlias) anyerror!void {
            const base = self.stack.len;
            try self.push_value(T, ptr, ENCODE);
            try self.run_stack(base);
        }

        fn run_stack(self: *Self, base: usize) anyerror!void {
            while (self.stack.len > base) {
                const top_idx = self.stack.len - 1;
                var frame_ptr = &self.stack.items()[top_idx];
                const done = try frame_ptr.step(@ptrCast(self), frame_ptr);
                if (done) {
                    _ = self.stack.pop();
                }
            }
        }

        fn run_root(self: *Self, comptime RootT: type, root_ptr: *anyopaque) anyerror!void {
            if (self.options.max_pointer_nodes == 0) return error.SERIALIZER_POINTER_NODE_LIMIT_EXCEEDED;
            try self.nodes.append(.{ .addr = @intFromPtr(root_ptr), .id = 0, .type_token = comptime type_token(RootT) });
            try self.add_extent_for(@intFromPtr(root_ptr), @sizeOf(RootT));
            try self.run_value(RootT, root_ptr, .LITTLE_ENDIAN);
        }

        fn step_for(comptime T: type, comptime ENCODE: EncodingAlias) *const fn (state: *anyopaque, frame: *Frame) anyerror!bool {
            return &struct {
                fn step(state_opaque: *anyopaque, frame: *Frame) anyerror!bool {
                    const state: *Self = @ptrCast(@alignCast(state_opaque));
                    return step_impl(T, ENCODE, state, frame);
                }
            }.step;
        }

        fn const_ptr(comptime T: type, frame: *Frame) *const T {
            return @ptrCast(@alignCast(frame.ptr));
        }

        fn mut_ptr(comptime T: type, frame: *Frame) *T {
            return @ptrCast(@alignCast(frame.ptr));
        }

        fn step_impl(comptime T: type, comptime ENCODE: EncodingAlias, state: *Self, frame: *Frame) anyerror!bool {
            switch (@typeInfo(T)) {
                .void => return true,
                .bool => {
                    const p = const_ptr(T, frame);
                    try write_encoded(state.rw, bool, ENCODE, p);
                    return true;
                },
                .int => {
                    const p = const_ptr(T, frame);
                    if (comptime T == usize) {
                        if (comptime ENCODE.is_varint()) {
                            try write_encoded(state.rw, usize, ENCODE, p);
                        } else {
                            const raw: u64 = @intCast(p.*);
                            try write_encoded(state.rw, u64, ENCODE, &raw);
                        }
                    } else if (comptime T == isize) {
                        if (comptime ENCODE.is_varint()) {
                            try write_encoded(state.rw, isize, ENCODE, p);
                        } else {
                            const raw: u64 = @bitCast(@as(i64, @intCast(p.*)));
                            try write_encoded(state.rw, u64, ENCODE, &raw);
                        }
                    } else {
                        try write_encoded(state.rw, T, ENCODE, p);
                    }
                    return true;
                },
                .float => {
                    const p = const_ptr(T, frame);
                    try write_encoded(state.rw, T, ENCODE, p);
                    return true;
                },
                .@"enum" => {
                    const p = const_ptr(T, frame);
                    try write_encoded(state.rw, T, ENCODE, p);
                    return true;
                },
                .optional => |opt| {
                    if (frame.index == 0) {
                        const p = const_ptr(T, frame);
                        var marker: u8 = undefined;
                        if (p.*) |*payload| {
                            marker = 1;
                            try state.rw.write_type(u8, .LITTLE_ENDIAN, &marker);
                            frame.index = 1;
                            try state.push_value(opt.child, @ptrCast(@constCast(payload)), ENCODE);
                            return false;
                        } else {
                            marker = 0;
                            try state.rw.write_type(u8, .LITTLE_ENDIAN, &marker);
                            return true;
                        }
                    }
                    return frame.index == 1;
                },
                .error_union => |eu| {
                    if (frame.index == 0) {
                        const p = const_ptr(T, frame);
                        var tag: u8 = undefined;
                        if (p.*) |*payload| {
                            tag = 0;
                            try state.rw.write_type(u8, .LITTLE_ENDIAN, &tag);
                            frame.index = 1;
                            try state.push_value(eu.payload, @ptrCast(@constCast(payload)), ENCODE);
                            return false;
                        } else |err| {
                            tag = 1;
                            try state.rw.write_type(u8, .LITTLE_ENDIAN, &tag);
                            try write_error_value(state, err);
                            return true;
                        }
                    }
                    return frame.index == 1;
                },
                .error_set => {
                    const p = const_ptr(T, frame);
                    const err: anyerror = p.*;
                    try write_error_value(state, err);
                    return true;
                },
                .array => |arr| {
                    if (frame.index >= arr.len) return true;
                    const p = const_ptr(T, frame);
                    const idx = frame.index;
                    frame.index = idx + 1;
                    try state.push_value(arr.child, @ptrCast(@constCast(&p.*[idx])), ENCODE);
                    return false;
                },
                .vector => |vec| {
                    const p = const_ptr(T, frame);
                    const v = p.*;
                    inline for (0..vec.len) |i| {
                        var lane = v[i];
                        try state.run_value(vec.child, @ptrCast(&lane), ENCODE);
                    }
                    return true;
                },
                .@"struct" => |si| {
                    if (si.layout == .@"packed") {
                        const p = const_ptr(T, frame);
                        inline for (si.field_names, si.field_attrs) |fname, attr| {
                            if (attr.@"comptime") continue;
                            const fval = @field(p.*, fname);
                            const F = @TypeOf(fval);
                            var tmp: F = fval;
                            try state.run_value(F, @ptrCast(&tmp), ENCODE);
                        }
                        return true;
                    }
                    const plan = comptime struct_field_plan(T);
                    const idx = frame.index;
                    if (idx >= plan.len) return true;
                    const p = const_ptr(T, frame);
                    frame.index = idx + 1;
                    inline for (plan, 0..) |fp, i| {
                        if (idx == i) {
                            const field_ptr: *const fp.typ = &@field(p.*, fp.name);
                            switch (fp.mode) {
                                .AUTO => try state.push_value(fp.typ, @ptrCast(@constCast(field_ptr)), ENCODE),
                                .ENCODING_ALIAS => try state.push_value(fp.typ, @ptrCast(@constCast(field_ptr)), fp.encoding),
                                .MANUAL => try state.invoke_custom_field(T, fp.typ, fp.name, field_ptr, p),
                            }
                            return false;
                        }
                    }
                    return true;
                },
                .@"union" => |ui| {
                    if (ui.layout != .auto or ui.tag_type == null) {
                        @compileError("automatic serialization does not support untagged/extern/packed union type `" ++ @typeName(T) ++ "`; define a whole-type `SERIAL` override");
                    }
                    if (frame.index == 1) return true;
                    const tag_type = ui.tag_type.?;
                    const p = const_ptr(T, frame);
                    const active = std.meta.activeTag(p.*);
                    const active_int = @backingInt(active);
                    // Encode tag value using the enum codec (the tag is valid by construction).
                    try write_encoded(state.rw, tag_type, ENCODE, &active);
                    inline for (ui.field_names, ui.field_types) |fname, ftype| {
                        const variant_tag = @field(tag_type, fname);
                        if (active_int == @backingInt(variant_tag)) {
                            const field_ptr: *const ftype = &@field(p.*, fname);
                            if (comptime serial_field_handler(T, serial_info_for(T), fname)) |handler| {
                                switch (handler) {
                                    .MANUAL => {
                                        try state.invoke_custom_field(T, ftype, fname, field_ptr, p);
                                        return true;
                                    },
                                    .ENCODING_ALIAS => |enc| {
                                        frame.index = 1;
                                        try state.push_value(ftype, @ptrCast(@constCast(field_ptr)), enc);
                                        return false;
                                    },
                                }
                            }
                            frame.index = 1;
                            try state.push_value(ftype, @ptrCast(@constCast(field_ptr)), ENCODE);
                            return false;
                        }
                    }
                    unreachable;
                },
                .pointer => |ptr| {
                    if (ptr.attrs.@"volatile" or (ptr.attrs.@"addrspace" != null and ptr.attrs.@"addrspace".? != .generic)) {
                        @compileError("automatic serialization does not support volatile or address-space pointer type `" ++ @typeName(T) ++ "`; define a custom `SERIAL` handler");
                    }
                    switch (ptr.size) {
                        .one => {
                            if (frame.index == 1) return true;
                            const p = const_ptr(T, frame);
                            const target = p.*;
                            const addr = @intFromPtr(target);
                            if (state.lookup_node(addr, comptime type_token(ptr.child))) |id| {
                                var marker: u8 = SER_BYTE_SEEN;
                                try state.rw.write_type(u8, .LITTLE_ENDIAN, &marker);
                                var id_val = id;
                                _ = try state.rw.write_type(usize, .VARINT, &id_val);
                                return true;
                            }
                            if (state.is_inside_extent(addr)) return error.SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED;
                            _ = try state.add_node(addr, comptime type_token(ptr.child));
                            try state.add_extent_for(addr, @sizeOf(ptr.child));
                            var marker: u8 = SER_BYTE_NEW;
                            try state.rw.write_type(u8, .LITTLE_ENDIAN, &marker);
                            frame.index = 1;
                            try state.push_value(ptr.child, @ptrCast(@constCast(target)), ENCODE);
                            return false;
                        },
                        .slice => {
                            const p = const_ptr(T, frame);
                            if (frame.index == 0) {
                                const slice_val = p.*;
                                if (slice_val.len > state.options.max_slice_elements) return error.SERIALIZER_SLICE_ELEMENT_LIMIT_EXCEEDED;
                                var len_val = slice_val.len;
                                _ = try state.rw.write_type(usize, .VARINT, &len_val);
                                if (slice_val.len > 0) {
                                    const elem_size = @sizeOf(ptr.child);
                                    if (elem_size > 0) {
                                        const total = std.math.mul(usize, slice_val.len, elem_size) catch return error.SERIALIZER_SLICE_ELEMENT_LIMIT_EXCEEDED;
                                        try state.add_extent_for(@intFromPtr(slice_val.ptr), total);
                                    }
                                }
                                frame.aux = slice_val.len;
                                frame.index = 0;
                                frame.flags |= 1;
                            }
                            if ((frame.flags & 1) == 0) return false;
                            const len = frame.aux;
                            if (frame.index >= len) return true;
                            const idx = frame.index;
                            frame.index = idx + 1;
                            const slice_val = p.*;
                            try state.push_value(ptr.child, @ptrCast(@constCast(&slice_val[idx])), ENCODE);
                            return false;
                        },
                        .many => {
                            if (ptr.sentinel_ptr == null) {
                                @compileError("automatic serialization does not support unsized many-pointer type `" ++ @typeName(T) ++ "`; use a slice or define a custom `SERIAL` handler");
                            }
                            const p = const_ptr(T, frame);
                            const sentinel = comptime ptr.sentinel().?;
                            if (frame.index == 0 and (frame.flags & 1) == 0) {
                                const mp = p.*;
                                var len: usize = 0;
                                while (len <= state.options.max_slice_elements) : (len += 1) {
                                    if (mp[len] == sentinel) break;
                                } else return error.SERIALIZER_SLICE_ELEMENT_LIMIT_EXCEEDED;
                                if (len > state.options.max_slice_elements) return error.SERIALIZER_SLICE_ELEMENT_LIMIT_EXCEEDED;
                                if (len > 0 and @sizeOf(ptr.child) > 0) {
                                    const total = std.math.mul(usize, len, @sizeOf(ptr.child)) catch return error.SERIALIZER_SLICE_ELEMENT_LIMIT_EXCEEDED;
                                    try state.add_extent_for(@intFromPtr(mp), total);
                                }
                                var len_val = len;
                                _ = try state.rw.write_type(usize, .VARINT, &len_val);
                                frame.aux = len;
                                frame.index = 0;
                                frame.flags |= 1;
                            }
                            if ((frame.flags & 1) == 0) return false;
                            if (frame.index >= frame.aux) return true;
                            const idx = frame.index;
                            frame.index = idx + 1;
                            const mp = p.*;
                            try state.push_value(ptr.child, @ptrCast(@constCast(&mp[idx])), ENCODE);
                            return false;
                        },
                        .c => @compileError("automatic serialization does not support C pointer type `" ++ @typeName(T) ++ "`; define a custom `SERIAL` handler"),
                    }
                },
                else => {
                    @compileError("automatic serialization does not support type `" ++ @typeName(T) ++ "`; define a whole-type `SERIAL` override or a `SERIAL.fields` handler");
                },
            }
        }
    };
}

pub fn deserializer_for(comptime DDEF: anytype) type {
    const State = deser_state_for(DDEF);
    const RW = DDEF.ByteReaderWriter();
    const ALLOC = DDEF.ALLOC_SOURCE;
    const Adapter = AllocAdapter(ALLOC);
    return struct {
        const Self = @This();
        pub const StateType = State;
        state: *State,

        pub fn rw(self: Self) *RW {
            return self.state.rw;
        }
        pub fn byte_reader_writer(self: Self) *RW {
            return self.state.rw;
        }
        pub fn reader(self: Self) *RW {
            return self.state.rw;
        }
        pub fn options(self: Self) *const DeserializeOptions {
            return &self.state.options;
        }
        pub fn deserialize(self: Self, value: anytype) anyerror!void {
            const info = @typeInfo(@TypeOf(value));
            if (info != .pointer or info.pointer.size != .one) {
                @compileError("Deserializer.deserialize expects a pointer to a value, got `" ++ @typeName(@TypeOf(value)) ++ "`");
            }
            const T = info.pointer.child;
            try self.state.run_value(T, @ptrCast(@alignCast(value)), .LITTLE_ENDIAN);
        }

        pub fn alloc_raw(self: Self, comptime align_bytes: usize, byte_len: usize) anyerror![]u8 {
            return self.state.alloc_tracked(align_bytes, byte_len);
        }
        pub fn create(self: Self, comptime T: type) anyerror!*T {
            const align_bytes = comptime @max(@alignOf(T), 1);
            const slice = try self.alloc_types_with_align(T, 1, align_bytes);
            return &slice[0];
        }
        pub fn destroy(self: Self, comptime T: type, ptr: *T) void {
            _ = @sizeOf(T);
            self.state.free_tracked(@intFromPtr(ptr), 1);
        }
        pub fn allocator_adapter(self: Self) Adapter {
            return self.state.alloc_adapter;
        }
        pub fn passed_alloc(self: Self) Adapter.PassedAlloc {
            return self.state.passed_alloc;
        }
        pub fn alloc_bytes(self: Self, byte_len: usize) anyerror![]u8 {
            return self.state.alloc_tracked(1, byte_len);
        }
        pub fn alloc_types(self: Self, comptime T: type, count: usize) anyerror![]T {
            return self.state.alloc_types_aligned(T, count, @alignOf(T));
        }
        pub fn alloc_types_with_align(self: Self, comptime T: type, count: usize, comptime align_bytes: usize) anyerror![]T {
            return self.state.alloc_types_aligned(T, count, align_bytes);
        }
        pub fn free_bytes(self: Self, bytes: []u8) void {
            self.state.free_tracked(@intFromPtr(bytes.ptr), bytes.len);
        }
        pub fn free_types(self: Self, comptime T: type, values: []T) void {
            _ = @sizeOf(T);
            self.state.free_tracked(@intFromPtr(values.ptr), values.len);
        }

        /// The strict read settings used by every Serializer read: bool bytes must be 0/1,
        /// varints must be minimal with no bits beyond the target type's width, and
        /// non-byte-width fixed-width values must keep their unused high bits zero (they are
        /// truncated away when lenient). Reads that depend on these settings dispatch directly
        /// to `read_op`; all other reads are canonical by default and forward to the matching
        /// ByteReaderWriter helper methods.
        pub const STRICT_READ: RW.DefExtraReadSettings = .{ .strict_booleans = true, .strict_varints = true, .strict_non_byte_width_ints = true };

        /// True when reading elements of `T` with `ENCODE` depends on the strict extra read
        /// settings: every varint encoding, any bool leaf element, and any type whose
        /// fixed-width wire form carries unused padding bits (non-byte-width integers,
        /// enums, and packed types).
        fn needs_strict_read(comptime T: type, comptime ENCODE: RW.DefEncodingAlias) bool {
            if (comptime ENCODE.is_varint()) return true;
            if (comptime RW.typed_wire_padding_bits(T) != 0) return true;
            return switch (@typeInfo(T)) {
                .bool => true,
                .array => |ARR| needs_strict_read(ARR.child, ENCODE),
                .vector => |VEC| needs_strict_read(VEC.child, ENCODE),
                else => false,
            };
        }

        pub fn read_scalar(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias) anyerror!T {
            switch (@typeInfo(T)) {
                .bool, .int, .float, .@"enum" => return self.read_value(T, ENCODE),
                else => @compileError("read_scalar does not support type `" ++ @typeName(T) ++ "`"),
            }
        }
        pub fn read_byte(self: Self) anyerror!u8 {
            return self.read_value(u8, .LITTLE_ENDIAN);
        }
        pub fn read_bool(self: Self) anyerror!bool {
            return self.read_value(bool, .LITTLE_ENDIAN);
        }
        pub fn read_float(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias) anyerror!T {
            return self.read_value(T, ENCODE);
        }
        pub fn read_enum(self: Self, comptime E: type, comptime ENCODE: RW.DefEncodingAlias) anyerror!E {
            return self.read_value(E, ENCODE);
        }
        /// Reads a full byte slice via the ByteReaderWriter `read_n_bytes` operation, narrowing the
        /// slice length to the reader/writer index type.
        fn read_slice(self: Self, buf: []u8) anyerror!void {
            const RW_IDX = @TypeOf(self.rw().local_read_pos);
            const count = std.math.cast(RW_IDX, buf.len) orelse return error.BYTE_READER_OUT_OF_DATA;
            try self.rw().read_n_bytes(count, buf.ptr);
        }
        pub fn read_bytes(self: Self, buf: []u8) anyerror!void {
            return self.read_slice(buf);
        }
        pub fn read_u8(self: Self) anyerror!u8 {
            return self.read_value(u8, .LITTLE_ENDIAN);
        }
        pub fn read_u16(self: Self, comptime ENCODE: RW.DefEncodingAlias) anyerror!u16 {
            return self.read_value(u16, ENCODE);
        }
        pub fn read_u32(self: Self, comptime ENCODE: RW.DefEncodingAlias) anyerror!u32 {
            return self.read_value(u32, ENCODE);
        }
        pub fn read_u64(self: Self, comptime ENCODE: RW.DefEncodingAlias) anyerror!u64 {
            return self.read_value(u64, ENCODE);
        }
        pub fn read_i8(self: Self) anyerror!i8 {
            return self.read_value(i8, .LITTLE_ENDIAN);
        }
        pub fn read_i16(self: Self, comptime ENCODE: RW.DefEncodingAlias) anyerror!i16 {
            return self.read_value(i16, ENCODE);
        }
        pub fn read_i32(self: Self, comptime ENCODE: RW.DefEncodingAlias) anyerror!i32 {
            return self.read_value(i32, ENCODE);
        }
        pub fn read_i64(self: Self, comptime ENCODE: RW.DefEncodingAlias) anyerror!i64 {
            return self.read_value(i64, ENCODE);
        }
        pub fn read_f32(self: Self, comptime ENCODE: RW.DefEncodingAlias) anyerror!f32 {
            return self.read_value(f32, ENCODE);
        }
        pub fn read_f64(self: Self, comptime ENCODE: RW.DefEncodingAlias) anyerror!f64 {
            return self.read_value(f64, ENCODE);
        }

        pub fn read_op(self: Self, comptime USAGE: RW.DefReadOpUsage, comptime ELEM: RW.DefOpElem, comptime QUANT: RW.DefReadOpQuantity, count: RW.DefReadOpDelimOrCount(QUANT, ELEM.Type()), comptime LOC: RW.DefOpLocation, offset: RW.DefOpOffset(LOC), comptime ENC: RW.DefOpEncoding, comptime EXTRA: RW.DefExtraReadSettings, comptime ADV: RW.DefReadOpAdvance, comptime STREAM: RW.DefReadOpStreamIn, dest: RW.ReadOpDest(USAGE, ELEM.Type())) anyerror!RW.ReadOpResult(USAGE, ELEM, ENC) {
            return self.rw().read_op(USAGE, ELEM, QUANT, count, LOC, offset, ENC, EXTRA, ADV, STREAM, dest);
        }
        pub fn read_pos(self: Self) @TypeOf(self.rw().local_read_pos) {
            return self.rw().local_read_pos;
        }
        pub fn write_pos(self: Self) @TypeOf(self.rw().local_write_pos) {
            return self.rw().local_write_pos;
        }
        pub fn read_seek_absolute(self: Self, pos: anytype, comptime CLAMP: RW.DefSeekClamp) @TypeOf(self.rw().seek_read_absolute(pos, CLAMP)) {
            return self.rw().seek_read_absolute(pos, CLAMP);
        }
        pub fn read_seek(self: Self, comptime ORIGIN: RW.DefSeekOrigin, offset: anytype, comptime CLAMP: RW.DefSeekClamp) @TypeOf(self.rw().seek_read(ORIGIN, offset, CLAMP)) {
            return self.rw().seek_read(ORIGIN, offset, CLAMP);
        }

        /// Reads an integer value of any type in the selected encoding, using strict settings.
        /// `usize`/`isize` use their canonical 64-bit fixed-width form (range-checked on narrow
        /// platforms) for byte-order encodings, and their natural width for varint encodings.
        pub fn read_int(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias) anyerror!T {
            if (comptime !ENCODE.is_varint()) {
                if (T == usize) {
                    const raw = try self.read_value(u64, ENCODE);
                    if (raw > std.math.maxInt(usize)) return error.SERIALIZER_NON_CANONICAL_INTEGER;
                    return @intCast(raw);
                }
                if (T == isize) {
                    const raw = try self.read_value(i64, ENCODE);
                    if (raw < std.math.minInt(isize) or raw > std.math.maxInt(isize)) return error.SERIALIZER_NON_CANONICAL_INTEGER;
                    return @intCast(raw);
                }
            }
            return self.read_value(T, ENCODE);
        }
        /// Reads a value of any type as a strict varint (any bit width; the maximum accepted
        /// length is determined by `T` itself).
        pub fn read_varint(self: Self, comptime T: type) anyerror!T {
            return self.read_value(T, .VARINT);
        }
        /// Reads a strict varint usize length prefix and checks it against the structural
        /// slice element limit.
        pub fn read_length(self: Self) anyerror!usize {
            return self.state.read_length_checked();
        }
        pub fn err_info(self: Self) ?RW.ErrorInfo {
            return self.rw().err_info;
        }
        pub fn pointer_node_count(self: Self) usize {
            return self.state.nodes.len;
        }
        pub fn pointer_node_address(self: Self, id: usize) ?usize {
            if (id < self.state.nodes.len) return @intFromPtr(self.state.nodes.items()[id].ptr);
            return null;
        }
        pub fn read_n_bytes(self: Self, count: anytype, dest: [*]u8) anyerror!void {
            return self.rw().read_n_bytes(count, dest);
        }
        pub fn read_up_to_n_bytes(self: Self, count: anytype, dest: [*]u8) @TypeOf(self.rw().read_up_to_n_bytes(count, dest)) {
            return self.rw().read_up_to_n_bytes(count, dest);
        }
        fn read_value(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias) anyerror!T {
            var out: T = undefined;
            if (comptime needs_strict_read(T, ENCODE)) {
                _ = try self.state.read_strict_op(T, ENCODE, .EXACTLY, 1, @ptrCast(&out), .ADVANCE_READ_POS);
            } else {
                try self.rw().read_type(T, ENCODE, &out);
            }
            return out;
        }
        pub fn read_type(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, dest: *T) RW.TypedSingleResult(ENCODE) {
            if (comptime needs_strict_read(T, ENCODE)) {
                const res = try self.state.read_strict_op(T, ENCODE, .EXACTLY, 1, @ptrCast(dest), .ADVANCE_READ_POS);
                if (comptime ENCODE.is_varint()) return res.bytes;
            } else {
                return self.rw().read_type(T, ENCODE, dest);
            }
        }
        pub fn read_up_to_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, count: usize, dest: [*]T) RW.TypedCountResult(ENCODE) {
            if (comptime needs_strict_read(T, ENCODE)) {
                const res = try self.state.read_strict_op(T, ENCODE, .UP_TO, count, dest, .ADVANCE_READ_POS);
                if (comptime ENCODE.is_varint()) return res;
                return res.elems;
            }
            return self.rw().read_up_to_n_types(T, ENCODE, count, dest);
        }
        pub fn read_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, count: usize, dest: [*]T) RW.TypedCountResult(ENCODE) {
            if (comptime needs_strict_read(T, ENCODE)) {
                const res = try self.state.read_strict_op(T, ENCODE, .EXACTLY, count, dest, .ADVANCE_READ_POS);
                if (comptime ENCODE.is_varint()) return res;
                return res.elems;
            }
            return self.rw().read_n_types(T, ENCODE, count, dest);
        }
        pub fn peek_n_bytes(self: Self, count: anytype, dest: [*]u8) anyerror!void {
            return self.rw().peek_n_bytes(count, dest);
        }
        pub fn peek_type(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, dest: *T) RW.TypedSingleResult(ENCODE) {
            if (comptime needs_strict_read(T, ENCODE)) {
                const res = try self.state.read_strict_op(T, ENCODE, .EXACTLY, 1, @ptrCast(dest), .KEEP_SAME_READ_POS);
                if (comptime ENCODE.is_varint()) return res.bytes;
            } else {
                return self.rw().peek_type(T, ENCODE, dest);
            }
        }
        pub fn peek_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, count: usize, dest: [*]T) RW.TypedCountResult(ENCODE) {
            if (comptime needs_strict_read(T, ENCODE)) {
                const res = try self.state.read_strict_op(T, ENCODE, .EXACTLY, count, dest, .KEEP_SAME_READ_POS);
                if (comptime ENCODE.is_varint()) return res;
                return res.elems;
            }
            return self.rw().peek_n_types(T, ENCODE, count, dest);
        }
        pub fn peek_up_to_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, count: usize, dest: [*]T) RW.TypedCountResult(ENCODE) {
            if (comptime needs_strict_read(T, ENCODE)) {
                const res = try self.state.read_strict_op(T, ENCODE, .UP_TO, count, dest, .KEEP_SAME_READ_POS);
                if (comptime ENCODE.is_varint()) return res;
                return res.elems;
            }
            return self.rw().peek_up_to_n_types(T, ENCODE, count, dest);
        }
        pub fn skip_read_n_bytes(self: Self, count: anytype) anyerror!void {
            return self.rw().skip_read_n_bytes(count);
        }
        pub fn skip_read_up_to_n_bytes(self: Self, count: anytype) @TypeOf(self.rw().skip_read_up_to_n_bytes(count)) {
            return self.rw().skip_read_up_to_n_bytes(count);
        }
        pub fn skip_read_type(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias) RW.TypedSingleResult(ENCODE) {
            return self.rw().skip_read_type(T, ENCODE);
        }
        pub fn skip_read_up_to_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, count: usize) RW.TypedCountResult(ENCODE) {
            return self.rw().skip_read_up_to_n_types(T, ENCODE, count);
        }
        pub fn skip_read_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, count: usize) RW.TypedCountResult(ENCODE) {
            return self.rw().skip_read_n_types(T, ENCODE, count);
        }
        /// Advances the read position forward to the next `alignment`-aligned byte position on
        /// the data buffer. Returns the number of bytes skipped.
        pub fn skip_read_to_align(self: Self, alignment: usize) @TypeOf(self.rw().skip_read_to_align(alignment)) {
            return self.rw().skip_read_to_align(alignment);
        }
        pub fn view_read_n_bytes(self: Self, count: anytype) @TypeOf(self.rw().view_read_n_bytes(count)) {
            return self.rw().view_read_n_bytes(count);
        }
        pub fn view_read_up_to_n_bytes(self: Self, count: anytype) @TypeOf(self.rw().view_read_up_to_n_bytes(count)) {
            return self.rw().view_read_up_to_n_bytes(count);
        }
        pub fn view_advance_read_n_bytes(self: Self, count: anytype) @TypeOf(self.rw().view_advance_read_n_bytes(count)) {
            return self.rw().view_advance_read_n_bytes(count);
        }
        pub fn seek_read_absolute(self: Self, pos: anytype, comptime CLAMP: RW.DefSeekClamp) @TypeOf(self.rw().seek_read_absolute(pos, CLAMP)) {
            return self.rw().seek_read_absolute(pos, CLAMP);
        }
        pub fn seek_read(self: Self, comptime ORIGIN: RW.DefSeekOrigin, offset: anytype, comptime CLAMP: RW.DefSeekClamp) @TypeOf(self.rw().seek_read(ORIGIN, offset, CLAMP)) {
            return self.rw().seek_read(ORIGIN, offset, CLAMP);
        }
        pub fn seek_read_forward(self: Self, comptime ORIGIN: RW.DefSeekOrigin, offset: anytype, comptime CLAMP: RW.DefSeekClamp) @TypeOf(self.rw().seek_read_forward(ORIGIN, offset, CLAMP)) {
            return self.rw().seek_read_forward(ORIGIN, offset, CLAMP);
        }
        pub fn seek_read_backward(self: Self, comptime ORIGIN: RW.DefSeekOrigin, offset: anytype, comptime CLAMP: RW.DefSeekClamp) @TypeOf(self.rw().seek_read_backward(ORIGIN, offset, CLAMP)) {
            return self.rw().seek_read_backward(ORIGIN, offset, CLAMP);
        }
    };
}

pub fn deser_state_for(comptime DDEF: anytype) type {
    const RW = DDEF.ByteReaderWriter();
    const ALLOC = DDEF.ALLOC_SOURCE;
    const Adapter = AllocAdapter(ALLOC);
    const TempAlloc = AllocAdapter(DDEF.TEMP_ALLOC_SOURCE);
    return struct {
        const Self = @This();
        const Deserializer = deserializer_for(DDEF);
        const NodeList = grow_array(DeserNode, 64, DDEF.TEMP_ALLOC_SOURCE);
        const AllocList = grow_array(AllocRecord, 64, DDEF.TEMP_ALLOC_SOURCE);
        const FrameStack = grow_array(Frame, 128, DDEF.TEMP_ALLOC_SOURCE);

        rw: *RW,
        alloc_adapter: Adapter,
        passed_alloc: Adapter.PassedAlloc,
        temp_alloc: TempAlloc,
        passed_temp_alloc: TempAlloc.PassedAlloc,
        options: DeserializeOptions,
        nodes: NodeList,
        allocs: AllocList,
        stack: FrameStack,
        next_node_id: usize = 1,
        custom_depth: usize = 0,
        allocated_bytes: usize = 0,

        fn init(rw: *RW, adapter: Adapter, passed_alloc: Adapter.PassedAlloc, temp_alloc: TempAlloc, passed_temp_alloc: TempAlloc.PassedAlloc, options: DeserializeOptions) Self {
            return .{
                .rw = rw,
                .alloc_adapter = adapter,
                .passed_alloc = passed_alloc,
                .temp_alloc = temp_alloc,
                .passed_temp_alloc = passed_temp_alloc,
                .options = options,
                .nodes = NodeList.init(temp_alloc, passed_temp_alloc),
                .allocs = AllocList.init(temp_alloc, passed_temp_alloc),
                .stack = FrameStack.init(temp_alloc, passed_temp_alloc),
            };
        }

        fn deinit(self: *Self) void {
            self.nodes.deinit();
            self.allocs.deinit();
            self.stack.deinit();
        }

        pub fn deserializer(self: *Self) Deserializer {
            return .{ .state = self };
        }

        const STREAM_IN: RW.DefReadOpStreamIn = if (RW.DefReadOpStreamIn == void) {} else RW.DefReadOpStreamIn.stream_in_extra_data_if_needed;

        /// Performs a typed read with the Serializer's strict settings by dispatching directly
        /// to the ByteReaderWriter `read_op`. Used wherever the extra read settings matter:
        /// varint encodings, bool leaf elements, and types whose fixed-width wire form carries
        /// unused padding bits (non-byte-width integers, enums, and packed types). All other
        /// typed reads (fixed-width, fully-consumed wire bytes) are canonical by default and
        /// go through the matching ByteReaderWriter helper methods instead.
        fn read_strict_op(self: *Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, comptime QUANT: RW.DefReadOpQuantity, count: usize, dest: [*]T, comptime ADVANCE: RW.DefReadOpAdvance) anyerror!RW.BytesElements {
            return self.rw.read_op(.COPY, .types(T), QUANT, count, .AT_READ_POS, {}, ENCODE.op_encoding(), Deserializer.STRICT_READ, ADVANCE, STREAM_IN, RW.ReadOpDest(.COPY, T).to_dest(dest));
        }

        /// Reads one codec scalar of type `T` with Serializer strictness: varints, bool
        /// elements, and types with unused wire padding bits dispatch directly to `read_op`;
        /// everything else forwards to `read_type`.
        fn read_codec_scalar(self: *Self, comptime T: type, comptime ENCODE: RW.DefEncodingAlias, dest: *T) anyerror!void {
            if (comptime Deserializer.needs_strict_read(T, ENCODE)) {
                _ = try self.read_strict_op(T, ENCODE, .EXACTLY, 1, @ptrCast(dest), .ADVANCE_READ_POS);
            } else {
                try self.rw.read_type(T, ENCODE, dest);
            }
        }

        /// Reads a strict varint length prefix and checks it against the structural
        /// slice element limit. Varint decoding itself is owned by the ByteReaderWriter.
        pub fn read_length_checked(self: *Self) anyerror!usize {
            var len: usize = undefined;
            _ = try self.read_strict_op(usize, .VARINT, .EXACTLY, 1, @ptrCast(&len), .ADVANCE_READ_POS);
            if (len > self.options.max_slice_elements) return error.SERIALIZER_SLICE_ELEMENT_LIMIT_EXCEEDED;
            return len;
        }

        fn check_depth(self: *Self) anyerror!void {
            if (self.stack.len + self.custom_depth >= self.options.max_depth) return error.SERIALIZER_DEPTH_LIMIT_EXCEEDED;
        }

        fn alloc_tracked(self: *Self, comptime align_bytes: usize, byte_len: usize) anyerror![]u8 {
            if (byte_len == 0) return @as([]u8, &.{});
            if (byte_len > self.options.max_alloc_bytes) return error.SERIALIZER_ALLOCATION_LIMIT_EXCEEDED;
            if (self.allocated_bytes > self.options.max_alloc_bytes - byte_len) return error.SERIALIZER_ALLOCATION_LIMIT_EXCEEDED;
            const align_obj = comptime std.mem.Alignment.fromByteUnits(align_bytes);
            const pow2 = comptime PowerOf2.from_std_align(align_obj);
            const raw = self.alloc_adapter.alloc_raw_native(byte_len, pow2, self.passed_alloc) orelse return error.OutOfMemory;
            self.allocs.append(.{ .ptr = raw, .len = byte_len, .alignment_bytes = align_bytes }) catch |e| {
                self.alloc_adapter.free_raw_native(raw[0..byte_len], pow2, self.passed_alloc);
                return e;
            };
            self.allocated_bytes += byte_len;
            return raw[0..byte_len];
        }

        fn alloc_types_aligned(self: *Self, comptime T: type, count: usize, comptime align_bytes: usize) anyerror![]T {
            if (count == 0) return &[_]T{};
            const byte_len = std.math.mul(usize, count, @sizeOf(T)) catch return error.SERIALIZER_ALLOCATION_LIMIT_EXCEEDED;
            const actual_len = if (byte_len == 0) @as(usize, 1) else byte_len;
            const mem = try self.alloc_tracked(@max(align_bytes, @alignOf(T)), actual_len);
            const ptr: [*]T = @ptrCast(@alignCast(mem.ptr));
            return ptr[0..count];
        }

        fn free_tracked(self: *Self, ptr_addr: usize, len: usize) void {
            _ = len;
            const list = self.allocs.items();
            for (list, 0..) |rec, i| {
                if (@intFromPtr(rec.ptr) == ptr_addr) {
                    const pow2 = PowerOf2.from_std_align(std.mem.Alignment.fromByteUnits(rec.alignment_bytes));
                    self.alloc_adapter.free_raw_native(rec.ptr[0..rec.len], pow2, self.passed_alloc);
                    if (self.allocated_bytes >= rec.len) self.allocated_bytes -= rec.len;
                    var j = i;
                    while (j + 1 < self.allocs.len) : (j += 1) {
                        self.allocs.all_ptr()[j] = self.allocs.all_ptr()[j + 1];
                    }
                    self.allocs.len -= 1;
                    return;
                }
            }
        }

        fn rollback_allocations(self: *Self) void {
            var i = self.allocs.len;
            while (i > 0) {
                i -= 1;
                const rec = self.allocs.items_const()[i];
                const pow2 = PowerOf2.from_std_align(std.mem.Alignment.fromByteUnits(rec.alignment_bytes));
                self.alloc_adapter.free_raw_native(rec.ptr[0..rec.len], pow2, self.passed_alloc);
            }
            self.allocs.len = 0;
            self.allocated_bytes = 0;
        }

        fn lookup_node(self: *Self, id: usize) ?*DeserNode {
            // Node ids are sequential starting at 0; the node table stores them in order.
            if (id < self.nodes.len) return &self.nodes.items()[id];
            return null;
        }

        fn add_node(self: *Self, ptr: *anyopaque, tok: u64, alignment_bytes: usize, byte_len: usize) anyerror!usize {
            if (self.nodes.len >= self.options.max_pointer_nodes) return error.SERIALIZER_POINTER_NODE_LIMIT_EXCEEDED;
            const id = self.next_node_id;
            try self.nodes.append(.{
                .ptr = ptr,
                .type_token = tok,
                .alignment_bytes = alignment_bytes,
                .byte_len = byte_len,
            });
            self.next_node_id += 1;
            return id;
        }

        fn invoke_custom_whole(self: *Self, comptime T: type, ptr: *anyopaque) anyerror!void {
            try self.check_depth();
            const limit_snap = self.rw.snapshot_limits();
            defer self.rw.restore_limits(limit_snap);
            self.custom_depth += 1;
            defer self.custom_depth -= 1;
            const S = @field(T, "SERIAL");
            const p: *T = @ptrCast(@alignCast(ptr));
            try S.deserialize(p, DDEF, self.deserializer());
        }

        fn invoke_custom_field(self: *Self, comptime ParentT: type, comptime FieldT: type, comptime field_name: [:0]const u8, field_ptr: *FieldT, parent_ptr: *ParentT) anyerror!void {
            try self.check_depth();
            const limit_snap = self.rw.snapshot_limits();
            defer self.rw.restore_limits(limit_snap);
            self.custom_depth += 1;
            defer self.custom_depth -= 1;
            const F = @field(@field(ParentT, "SERIAL"), "fields");
            const H = @field(F, field_name);
            try H.deserialize(field_ptr, parent_ptr, DDEF, self.deserializer());
        }

        fn push_value(self: *Self, comptime T: type, ptr: *anyopaque, comptime ENCODE: EncodingAlias) anyerror!void {
            if (comptime has_custom_whole_serial(T)) {
                try self.invoke_custom_whole(T, ptr);
                return;
            }
            try self.check_depth();
            try self.stack.append(.{
                .step = step_for(T, ENCODE),
                .ptr = ptr,
            });
        }

        fn run_value(self: *Self, comptime T: type, ptr: *anyopaque, comptime ENCODE: EncodingAlias) anyerror!void {
            const base = self.stack.len;
            try self.push_value(T, ptr, ENCODE);
            try self.run_stack(base);
        }

        fn run_stack(self: *Self, base: usize) anyerror!void {
            while (self.stack.len > base) {
                const top_idx = self.stack.len - 1;
                var frame_ptr = &self.stack.items()[top_idx];
                const done = try frame_ptr.step(@ptrCast(self), frame_ptr);
                if (done) {
                    _ = self.stack.pop();
                }
            }
        }

        fn run_root_result(self: *Self, comptime RootT: type, root_ptr: *anyopaque) anyerror!void {
            if (self.options.max_pointer_nodes == 0) return error.SERIALIZER_POINTER_NODE_LIMIT_EXCEEDED;
            const align_bytes = comptime @alignOf(RootT);
            try self.nodes.append(.{
                .ptr = root_ptr,
                .type_token = comptime type_token(RootT),
                .alignment_bytes = align_bytes,
                .byte_len = @sizeOf(RootT),
            });
            try self.run_value(RootT, root_ptr, .LITTLE_ENDIAN);
        }

        fn step_for(comptime T: type, comptime ENCODE: EncodingAlias) *const fn (state: *anyopaque, frame: *Frame) anyerror!bool {
            return &struct {
                fn step(state_opaque: *anyopaque, frame: *Frame) anyerror!bool {
                    const state: *Self = @ptrCast(@alignCast(state_opaque));
                    return step_impl(T, ENCODE, state, frame);
                }
            }.step;
        }

        fn ptr_mut(comptime T: type, frame: *Frame) *T {
            return @ptrCast(@alignCast(frame.ptr));
        }

        fn ptr_const(comptime T: type, frame: *Frame) *const T {
            return @ptrCast(@alignCast(frame.ptr));
        }

        fn current_slice_ptr(comptime SliceT: type, frame: *Frame) [*]slice_child(SliceT) {
            const sp = ptr_mut(SliceT, frame);
            return @ptrCast(@constCast(sp.*.ptr));
        }

        fn step_impl(comptime T: type, comptime ENCODE: EncodingAlias, state: *Self, frame: *Frame) anyerror!bool {
            switch (@typeInfo(T)) {
                .void => return true,
                .bool => {
                    const p = ptr_mut(T, frame);
                    try state.read_codec_scalar(bool, ENCODE, p);
                    return true;
                },
                .int => {
                    const p = ptr_mut(T, frame);
                    if (comptime T == usize) {
                        if (comptime ENCODE.is_varint()) {
                            try state.read_codec_scalar(usize, ENCODE, p);
                        } else {
                            var raw: u64 = undefined;
                            try state.read_codec_scalar(u64, ENCODE, &raw);
                            if (raw > std.math.maxInt(usize)) return error.SERIALIZER_NON_CANONICAL_INTEGER;
                            p.* = @intCast(raw);
                        }
                    } else if (comptime T == isize) {
                        if (comptime ENCODE.is_varint()) {
                            try state.read_codec_scalar(isize, ENCODE, p);
                        } else {
                            var raw: i64 = undefined;
                            try state.read_codec_scalar(i64, ENCODE, &raw);
                            if (raw < std.math.minInt(isize) or raw > std.math.maxInt(isize)) return error.SERIALIZER_NON_CANONICAL_INTEGER;
                            p.* = @intCast(raw);
                        }
                    } else {
                        try state.read_codec_scalar(T, ENCODE, p);
                    }
                    return true;
                },
                .float => {
                    const p = ptr_mut(T, frame);
                    try state.read_codec_scalar(T, ENCODE, p);
                    return true;
                },
                .@"enum" => {
                    const p = ptr_mut(T, frame);
                    try state.read_codec_scalar(T, ENCODE, p);
                    return true;
                },
                .optional => |opt| {
                    if (frame.index == 0) {
                        var b: u8 = undefined;
                        try state.rw.read_type(u8, .LITTLE_ENDIAN, &b);
                        if (b == 0) {
                            const p = ptr_mut(T, frame);
                            p.* = null;
                            return true;
                        }
                        if (b != 1) return error.SERIALIZER_INVALID_OPTIONAL_BYTE;
                        const p = ptr_mut(T, frame);
                        p.* = @as(opt.child, undefined);
                        frame.index = 1;
                        if (p.*) |*payload| {
                            try state.push_value(opt.child, @ptrCast(payload), ENCODE);
                        } else unreachable;
                        return false;
                    }
                    return frame.index == 1;
                },
                .error_union => |eu| {
                    if (frame.index == 0) {
                        var tag: u8 = undefined;
                        try state.rw.read_type(u8, .LITTLE_ENDIAN, &tag);
                        const p = ptr_mut(T, frame);
                        if (tag == 0) {
                            p.* = @as(eu.payload, undefined);
                            frame.index = 1;
                            if (p.*) |*payload| {
                                try state.push_value(eu.payload, @ptrCast(payload), ENCODE);
                            } else |_| unreachable;
                            return false;
                        }
                        if (tag != 1) return error.SERIALIZER_INVALID_ERROR_UNION_TAG;
                        var err_val: eu.error_set = undefined;
                        try read_error_value(eu.error_set, state, &err_val);
                        p.* = err_val;
                        return true;
                    }
                    return frame.index == 1;
                },
                .error_set => {
                    const p = ptr_mut(T, frame);
                    var err_val: T = undefined;
                    try read_error_value(T, state, &err_val);
                    p.* = err_val;
                    return true;
                },
                .array => |arr| {
                    if (frame.index < arr.len) {
                        const p = ptr_mut(T, frame);
                        const idx = frame.index;
                        frame.index = idx + 1;
                        try state.push_value(arr.child, @ptrCast(&p.*[idx]), ENCODE);
                        return false;
                    }
                    if (arr.sentinel_ptr != null) {
                        const sentinel = comptime arr.sentinel().?;
                        const p = ptr_mut(T, frame);
                        const full: *[arr.len + 1]arr.child = @ptrCast(@alignCast(p));
                        full[arr.len] = sentinel;
                    }
                    return true;
                },
                .vector => |vec| {
                    const p = ptr_mut(T, frame);
                    var v = p.*;
                    inline for (0..vec.len) |i| {
                        var lane: vec.child = undefined;
                        try state.run_value(vec.child, @ptrCast(&lane), ENCODE);
                        v[i] = lane;
                    }
                    p.* = v;
                    return true;
                },
                .@"struct" => |si| {
                    if (si.layout == .@"packed") {
                        const p = ptr_mut(T, frame);
                        inline for (si.field_names, si.field_types, si.field_attrs) |fname, ftype, attr| {
                            if (attr.@"comptime") continue;
                            var tmp: ftype = undefined;
                            try state.run_value(ftype, @ptrCast(&tmp), ENCODE);
                            @field(p.*, fname) = tmp;
                        }
                        return true;
                    }
                    const plan = comptime struct_field_plan(T);
                    const idx = frame.index;
                    if (idx >= plan.len) return true;
                    const p = ptr_mut(T, frame);
                    frame.index = idx + 1;
                    inline for (plan, 0..) |fp, i| {
                        if (idx == i) {
                            const field_ptr: *fp.typ = &@field(p.*, fp.name);
                            switch (fp.mode) {
                                .AUTO => try state.push_value(fp.typ, @ptrCast(field_ptr), ENCODE),
                                .ENCODING_ALIAS => try state.push_value(fp.typ, @ptrCast(field_ptr), fp.encoding),
                                .MANUAL => try state.invoke_custom_field(T, fp.typ, fp.name, field_ptr, p),
                            }
                            return false;
                        }
                    }
                    return true;
                },
                .@"union" => |ui| {
                    if (ui.layout != .auto or ui.tag_type == null) {
                        @compileError("automatic deserialization does not support untagged/extern/packed union type `" ++ @typeName(T) ++ "`; define a whole-type `SERIAL` override");
                    }
                    if (frame.index == 1) return true;
                    const tag_type = ui.tag_type.?;
                    var tag_val: tag_type = undefined;
                    try state.read_codec_scalar(tag_type, ENCODE, &tag_val);
                    const tag_int = @backingInt(tag_val);
                    const p = ptr_mut(T, frame);
                    inline for (ui.field_names, ui.field_types) |fname, ftype| {
                        const variant_tag = @field(tag_type, fname);
                        if (tag_int == @backingInt(variant_tag)) {
                            p.* = @unionInit(T, fname, undefined);
                            const field_ptr: *ftype = &@field(p.*, fname);
                            if (comptime serial_field_handler(T, serial_info_for(T), fname)) |handler| {
                                switch (handler) {
                                    .MANUAL => {
                                        try state.invoke_custom_field(T, ftype, fname, field_ptr, p);
                                        return true;
                                    },
                                    .ENCODING_ALIAS => |enc| {
                                        frame.index = 1;
                                        try state.push_value(ftype, @ptrCast(field_ptr), enc);
                                        return false;
                                    },
                                }
                            }
                            frame.index = 1;
                            try state.push_value(ftype, @ptrCast(field_ptr), ENCODE);
                            return false;
                        }
                    }
                    return error.SERIALIZER_INVALID_UNION_TAG;
                },
                .pointer => |ptr| {
                    if (ptr.attrs.@"volatile" or (ptr.attrs.@"addrspace" != null and ptr.attrs.@"addrspace".? != .generic)) {
                        @compileError("automatic deserialization does not support volatile or address-space pointer type `" ++ @typeName(T) ++ "`; define a custom `SERIAL` handler");
                    }
                    switch (ptr.size) {
                        .one => {
                            if (frame.index == 1) return true;
                            const requested_align_bytes = comptime ptr.attrs.@"align" orelse @alignOf(ptr.child);
                            const alloc_align_bytes = comptime @max(requested_align_bytes, @alignOf(ptr.child));
                            const p = ptr_mut(T, frame);
                            var marker: u8 = undefined;
                            try state.rw.read_type(u8, .LITTLE_ENDIAN, &marker);
                            if (marker == SER_BYTE_SEEN) {
                                var id: usize = undefined;
                                _ = try state.read_strict_op(usize, .VARINT, .EXACTLY, 1, @ptrCast(&id), .ADVANCE_READ_POS);
                                if (id >= state.nodes.len) return error.SERIALIZER_INVALID_POINTER_ID;
                                const node = &state.nodes.items()[id];
                                if (node.type_token != comptime type_token(ptr.child)) return error.SERIALIZER_POINTER_TYPE_MISMATCH;
                                if (requested_align_bytes > node.alignment_bytes) return error.SERIALIZER_POINTER_ALIGNMENT_MISMATCH;
                                const typed: *ptr.child = @ptrCast(@alignCast(node.ptr));
                                p.* = @ptrCast(@alignCast(typed));
                                return true;
                            }
                            if (marker != SER_BYTE_NEW) return error.SERIALIZER_INVALID_POINTER_MARKER;
                            const byte_len = if (@sizeOf(ptr.child) == 0) 1 else @sizeOf(ptr.child);
                            const mem = try state.alloc_tracked(alloc_align_bytes, byte_len);
                            const alloc_ptr: *ptr.child = @ptrCast(@alignCast(mem.ptr));
                            _ = try state.add_node(@ptrCast(alloc_ptr), comptime type_token(ptr.child), alloc_align_bytes, byte_len);
                            p.* = @ptrCast(@alignCast(alloc_ptr));
                            frame.index = 1;
                            try state.push_value(ptr.child, @ptrCast(alloc_ptr), ENCODE);
                            return false;
                        },
                        .slice => {
                            const p = ptr_mut(T, frame);
                            if (frame.index == 0 and (frame.flags & 1) == 0) {
                                const len = try state.read_length_checked();
                                const elem_align = comptime ptr.attrs.@"align" orelse @alignOf(ptr.child);
                                const is_sentinel = ptr.sentinel_ptr != null;
                                const prefix_len = if (is_sentinel) (std.math.add(usize, len, 1) catch return error.SERIALIZER_ALLOCATION_LIMIT_EXCEEDED) else len;
                                const suffix = if (ptr.sentinel_ptr != null) ptr.sentinel().? else undefined;
                                if (prefix_len == 0) {
                                    p.* = @as(T, &.{});
                                } else {
                                    const byte_len = std.math.mul(usize, prefix_len, @sizeOf(ptr.child)) catch return error.SERIALIZER_ALLOCATION_LIMIT_EXCEEDED;
                                    const mem = try state.alloc_tracked(@max(elem_align, @alignOf(ptr.child)), if (byte_len == 0) 1 else byte_len);
                                    const raw: [*]ptr.child = @ptrCast(@alignCast(mem.ptr));
                                    if (ptr.sentinel_ptr != null) {
                                        raw[len] = suffix;
                                        const slice: T = raw[0..len :suffix];
                                        p.* = slice;
                                    } else {
                                        p.* = raw[0..len];
                                    }
                                }
                                frame.aux = len;
                                frame.index = 0;
                                frame.flags |= 1;
                            }
                            if ((frame.flags & 1) == 0) return false;
                            if (frame.index >= frame.aux) {
                                if (ptr.sentinel_ptr != null and frame.aux > 0) {
                                    const raw = current_slice_ptr(T, frame);
                                    raw[frame.aux] = comptime ptr.sentinel().?;
                                }
                                return true;
                            }
                            const idx = frame.index;
                            frame.index = idx + 1;
                            const raw = current_slice_ptr(T, frame);
                            try state.push_value(ptr.child, @ptrCast(&raw[idx]), ENCODE);
                            return false;
                        },
                        .many => {
                            if (ptr.sentinel_ptr == null) {
                                @compileError("automatic deserialization does not support unsized many-pointer type `" ++ @typeName(T) ++ "`; use a slice or define a custom `SERIAL` handler");
                            }
                            const p = ptr_mut(T, frame);
                            if (frame.index == 0 and (frame.flags & 1) == 0) {
                                const len = try state.read_length_checked();
                                const elem_align = comptime ptr.attrs.@"align" orelse @alignOf(ptr.child);
                                const prefix_len = std.math.add(usize, len, 1) catch return error.SERIALIZER_ALLOCATION_LIMIT_EXCEEDED;
                                const suffix = comptime ptr.sentinel().?;
                                const byte_len = std.math.mul(usize, prefix_len, @sizeOf(ptr.child)) catch return error.SERIALIZER_ALLOCATION_LIMIT_EXCEEDED;
                                const mem = try state.alloc_tracked(@max(elem_align, @alignOf(ptr.child)), if (byte_len == 0) 1 else byte_len);
                                const raw: [*]ptr.child = @ptrCast(@alignCast(mem.ptr));
                                raw[len] = suffix;
                                p.* = @ptrCast(raw);
                                frame.aux = len;
                                frame.index = 0;
                                frame.flags |= 1;
                            }
                            if ((frame.flags & 1) == 0) return false;
                            if (frame.index >= frame.aux) {
                                const mp = p.*;
                                const raw: [*]ptr.child = @ptrCast(@constCast(mp));
                                raw[frame.aux] = comptime ptr.sentinel().?;
                                return true;
                            }
                            const idx = frame.index;
                            frame.index = idx + 1;
                            const mp = p.*;
                            const mutable_base: [*]ptr.child = @ptrCast(@constCast(mp));
                            try state.push_value(ptr.child, @ptrCast(&mutable_base[idx]), ENCODE);
                            return false;
                        },
                        .c => @compileError("automatic deserialization does not support C pointer type `" ++ @typeName(T) ++ "`; define a custom `SERIAL` handler"),
                    }
                },
                else => {
                    @compileError("automatic deserialization does not support type `" ++ @typeName(T) ++ "`; define a whole-type `SERIAL` override or a `SERIAL.fields` handler");
                },
            }
        }
    };
}
