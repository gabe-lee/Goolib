//! Canonical serializer/deserializer support for `ListSlice_ByteReaderWriter`.
//!
//! `ListSlice_ByteReaderWriter` is the sole authority for how values move between memory and
//! the byte buffer and for the errors those operations return: every read and write performed
//! by the automatic codecs and by the methods below is routed through its
//! `read`/`write` machinery (via its typed operations) using strict read settings.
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
//! Automatic struct fields (including fields whose `SERIAL.fields` entry is an `OpEncoding`)
//! are encoded in declaration order first, followed by manually handled fields in `SERIAL.fields`
//! order so custom deserializers can depend on every automatic field. Pointer
//! graphs preserve shared single-item pointers
//! and cycles; pointers into another recorded object or slice are rejected.
//!
//! Types may define a whole-type `SERIAL.serialize`/`SERIAL.deserialize` pair or per-field
//! `SERIAL.fields` entries. Each `SERIAL.fields` entry may be either a handler namespace with
//! `serialize`/`deserialize` functions or an `OpEncoding` value that runs the automatic codec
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
//!
//! `SERIAL` is optional: a type without `SERIAL`, with an empty `SERIAL`, or with a
//! version-only `SERIAL` uses the automatic codec. `SERIAL.fields` is optional and an explicitly
//! empty `fields` namespace needs no special boilerplate.
//!
//! Root schema versioning is opt-in and out-of-band via the `VersioningMode` argument on the
//! root APIs; it is not negotiated or auto-detected and nested fields are never versioned.
//! A versioned PLAIN payload is `le32(version) || existing_payload`. In protected modes the four
//! prefix bytes are part of the payload length: HMAC authenticates (but does not encrypt) them,
//! and AEAD encrypts and authenticates them. Protected deserialization authenticates/decrypts
//! the whole payload before reading the version. Peers must agree on versioning, compatible
//! version chains, and identical migration semantics; there is no negotiation, validation of
//! peer procedures, or fallback to unversioned decoding.
//!
//! Version migration uses the explicitly tracked migration context: newly allocated destination
//! data is recorded against the destination generation and retained old allocations must be
//! moved with `migration.transfer(...)`; untransferred old allocations are freed after each
//! successful step. Automatic rollback covers tracked data allocations and temporary root shells
//! only; it does not run arbitrary type destructors, release external resources, or undo external
//! side effects. Temporary root shells cannot be transferred, so migration code must rebuild or
//! remap any pointers that refer to a historical root object. On error `dest` is partially
//! initialized and invalid. The reported source version is available only after complete success.
//! #### License: Zlib

const std = @import("std");
const build = @import("builtin");
const Root = @import("./_root.zig");
const BRW = @import("./ListSlice_ByteReaderWriter.zig");
const OpEncoding = BRW.OpEncoding;
const AllocSource = Root.Allocator.AllocSource;
const AllocAdapter = Root.Allocator.AllocatorAdapter;
const PowerOf2 = Root.Math.PowerOf2;
const Assert = Root.Assert;
const assert_with_reason = Assert.assert_with_reason;

pub const SerializerDef = BRW.SerializerDef;
pub const DeserializerDef = BRW.DeserializerDef;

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
    SERIALIZER_UNSUPPORTED_VERSION,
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

pub const VersioningMode = enum {
    NO_VERSIONING,
    USE_VERSIONING,
};

pub const VersionDeserializeResult = struct {
    source_version: u32,
    target_version: u32,

    pub fn migrated(self: @This()) bool {
        return self.source_version != self.target_version;
    }
};

pub fn DeserializeResult(comptime versioning: VersioningMode) type {
    return if (versioning == .USE_VERSIONING) VersionDeserializeResult else void;
}

/// Built-in HMAC implementations. Their types match `std.crypto.auth.hmac.Hmac(...)`
/// directly: `mac_length`, `init(key)`, `update(bytes)`, and `final(out)`.
pub const HashAlgorithm = enum(u8) {
    HMAC_MD5 = 0,
    HMAC_SHA_1 = 1,
    HMAC_SHA_224 = 2,
    HMAC_SHA_256 = 3,
    HMAC_SHA_384 = 4,
    HMAC_SHA_512 = 5,
    HMAC_SHA3_128 = 6,
    HMAC_SHA3_256 = 7,
    HMAC_BLAKE2S_128 = 8,
    HMAC_BLAKE2S_160 = 9,
    HMAC_BLAKE2S_224 = 10,
    HMAC_BLAKE2S_256 = 11,
    HMAC_BLAKE2B_128 = 12,
    HMAC_BLAKE2B_160 = 13,
    HMAC_BLAKE2B_256 = 14,
    HMAC_BLAKE2B_384 = 15,
    HMAC_BLAKE2B_512 = 16,
    HMAC_BLAKE3_256 = 17,

    pub const IMPLS = [_]type{
        std.crypto.auth.hmac.HmacMd5,
        std.crypto.auth.hmac.HmacSha1,
        std.crypto.auth.hmac.sha2.HmacSha224,
        std.crypto.auth.hmac.sha2.HmacSha256,
        std.crypto.auth.hmac.sha2.HmacSha384,
        std.crypto.auth.hmac.sha2.HmacSha512,
        Root.Crypto.HMAC_Adapters.KMac128Fixed,
        Root.Crypto.HMAC_Adapters.KMac256Fixed,
        Root.Crypto.HMAC_Adapters.Blake2sFixed_128,
        Root.Crypto.HMAC_Adapters.Blake2sFixed_160,
        Root.Crypto.HMAC_Adapters.Blake2sFixed_224,
        Root.Crypto.HMAC_Adapters.Blake2sFixed_256,
        Root.Crypto.HMAC_Adapters.Blake2bFixed_128,
        Root.Crypto.HMAC_Adapters.Blake2bFixed_160,
        Root.Crypto.HMAC_Adapters.Blake2bFixed_256,
        Root.Crypto.HMAC_Adapters.Blake2bFixed_384,
        Root.Crypto.HMAC_Adapters.Blake2bFixed_512,
        Root.Crypto.HMAC_Adapters.Blake3Fixed_256,
    };

    pub fn Type(comptime self: @This()) type {
        return IMPLS[@intCast(@backingInt(self))];
    }
};

/// Built-in AEAD implementations matching the `std.crypto.aead` contract:
/// `key_length`, `nonce_length`, `tag_length`, `encrypt(...)`, `decrypt(...)`.
pub const EncryptAlgorithm = enum(u8) {
    AES_128_GCM = 0,
    AES_256_GCM = 1,
    AES_128_GCM_SIV = 2,
    AES_256_GCM_SIV = 3,
    AES_128_OCB = 4,
    AES_256_OCB = 5,
    AES_128_CCM_8 = 6,
    AES_128_CCM_16 = 7,
    AES_256_CCM_8 = 8,
    AES_256_CCM_16 = 9,
    AEGIS_128_X4 = 10,
    AEGIS_128_X2 = 11,
    AEGIS_128_L = 12,
    AEGIS_256_X4 = 13,
    AEGIS_256_X2 = 14,
    AEGIS_256 = 15,
    AEGIS_128_X4_256 = 16,
    AEGIS_128_X2_256 = 17,
    AEGIS_128_L_256 = 18,
    AEGIS_256_X4_256 = 19,
    AEGIS_256_X2_256 = 20,
    AEGIS_256_256 = 21,
    ASCON_AEAD_128 = 22,
    ISAP_A_128_A = 23,
    CHACHA20_POLY1305 = 24,
    CHACHA12_POLY1305 = 25,
    CHACHA8_POLY1305 = 26,
    XCHACHA20_POLY1305 = 27,
    XCHACHA12_POLY1305 = 28,
    XCHACHA8_POLY1305 = 29,
    XSALSA20_POLY1305 = 30,

    pub const IMPLS = [_]type{
        std.crypto.aead.aes_gcm.Aes128Gcm,
        std.crypto.aead.aes_gcm.Aes256Gcm,
        std.crypto.aead.aes_gcm_siv.Aes128GcmSiv,
        std.crypto.aead.aes_gcm_siv.Aes256GcmSiv,
        std.crypto.aead.aes_ocb.Aes128Ocb,
        std.crypto.aead.aes_ocb.Aes256Ocb,
        std.crypto.aead.aes_ccm.Aes128Ccm8,
        std.crypto.aead.aes_ccm.Aes128Ccm16,
        std.crypto.aead.aes_ccm.Aes256Ccm8,
        std.crypto.aead.aes_ccm.Aes256Ccm16,
        std.crypto.aead.aegis.Aegis128X4,
        std.crypto.aead.aegis.Aegis128X2,
        std.crypto.aead.aegis.Aegis128L,
        std.crypto.aead.aegis.Aegis256X4,
        std.crypto.aead.aegis.Aegis256X2,
        std.crypto.aead.aegis.Aegis256,
        std.crypto.aead.aegis.Aegis128X4_256,
        std.crypto.aead.aegis.Aegis128X2_256,
        std.crypto.aead.aegis.Aegis128L_256,
        std.crypto.aead.aegis.Aegis256X4_256,
        std.crypto.aead.aegis.Aegis256X2_256,
        std.crypto.aead.aegis.Aegis256_256,
        std.crypto.aead.ascon.AsconAead128,
        std.crypto.aead.isap.IsapA128A,
        std.crypto.aead.chacha_poly.ChaCha20Poly1305,
        std.crypto.aead.chacha_poly.ChaCha12Poly1305,
        std.crypto.aead.chacha_poly.ChaCha8Poly1305,
        std.crypto.aead.chacha_poly.XChaCha20Poly1305,
        std.crypto.aead.chacha_poly.XChaCha12Poly1305,
        std.crypto.aead.chacha_poly.XChaCha8Poly1305,
        std.crypto.aead.salsa_poly.XSalsa20Poly1305,
    };

    pub fn Type(comptime self: @This()) type {
        return IMPLS[@intCast(@backingInt(self))];
    }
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

fn write_encoded(rw: anytype, comptime T: type, comptime ENCODE: OpEncoding, ptr: *const T) anyerror!void {
    _ = try rw.write_type(T, ENCODE, ptr);
}

fn write_encoded_n(rw: anytype, comptime T: type, comptime ENCODE: OpEncoding, count: usize, ptr: [*]const T) anyerror!void {
    if (count == 0) return;
    _ = try rw.write_n_types(T, ENCODE, count, ptr);
}

fn can_bulk_transcode(comptime T: type, comptime ENCODE: OpEncoding) bool {
    if (comptime has_custom_whole_serial(T)) return false;
    switch (@typeInfo(T)) {
        .bool, .int, .float, .@"enum" => {},
        else => return false,
    }
    // Fixed-width usize/isize values have a 64-bit wire representation on every host.
    if (comptime (T == usize or T == isize) and !ENCODE.is_varint() and @sizeOf(T) != 8) return false;
    return true;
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
    AUTO,
    WHOLE,
    FIELDS,
};

const SerialInfo = struct {
    kind: SerialKind = .AUTO,
    field_names: []const [:0]const u8 = &.{},
};

const VersionInfo = struct {
    version: u32,
    prev: type,
    next: type,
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
    _ = comptime validate_version_declarations(T);

    const has_ser = @hasDecl(S, "serialize");
    const has_deser = @hasDecl(S, "deserialize");
    const has_fields = @hasDecl(S, "fields");
    if (has_ser != has_deser) {
        @compileError("`SERIAL` on type `" ++ @typeName(T) ++ "` must define both `serialize` and `deserialize` (or neither)");
    }
    if (has_ser and has_fields) {
        @compileError("`SERIAL` on type `" ++ @typeName(T) ++ "` cannot define both whole-type `serialize`/`deserialize` and `fields`; choose one");
    }
    if (has_ser) {
        return .{ .kind = .WHOLE };
    }
    if (!has_fields) {
        return .{ .kind = .AUTO };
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
        } else if (@TypeOf(H) != OpEncoding) {
            @compileError("`SERIAL.fields." ++ name ++ "` on type `" ++ @typeName(T) ++ "` must be a handler namespace type or an `OpEncoding` value");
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

const version_decl_names = [_][]const u8{
    "VERSION",
    "PREV_VER",
    "NEXT_VER",
    "upgrade_from_prev",
    "downgrade_to_prev",
};

fn validate_version_declarations(comptime T: type) bool {
    if (comptime !has_type_decl(T, "SERIAL")) return false;
    const S = @field(T, "SERIAL");
    if (comptime @TypeOf(S) != type) {
        @compileError("`SERIAL` declaration on type `" ++ @typeName(T) ++ "` must be a type namespace (a struct of declarations)");
    }
    comptime var present: usize = 0;
    inline for (version_decl_names) |name| {
        if (@hasDecl(S, name)) present += 1;
    }
    if (present == 0) return false;
    if (present != version_decl_names.len) {
        comptime var missing: []const u8 = "";
        inline for (version_decl_names) |name| {
            if (!@hasDecl(S, name)) {
                if (missing.len != 0) missing = missing ++ ", ";
                missing = missing ++ "`" ++ name ++ "`";
            }
        }
        @compileError("`SERIAL` on type `" ++ @typeName(T) ++ "` has incomplete version declarations; missing " ++ missing ++ " (all of `VERSION`, `PREV_VER`, `NEXT_VER`, `upgrade_from_prev`, `downgrade_to_prev` are required)");
    }
    if (comptime @TypeOf(S.VERSION) != u32) {
        @compileError("`" ++ @typeName(T) ++ ".SERIAL.VERSION` must have type `u32`, got `" ++ @typeName(@TypeOf(S.VERSION)) ++ "`");
    }
    if (comptime @TypeOf(S.PREV_VER) != type) {
        @compileError("`" ++ @typeName(T) ++ ".SERIAL.PREV_VER` must be a type, got `" ++ @typeName(@TypeOf(S.PREV_VER)) ++ "`");
    }
    if (comptime @TypeOf(S.NEXT_VER) != type) {
        @compileError("`" ++ @typeName(T) ++ ".SERIAL.NEXT_VER` must be a type, got `" ++ @typeName(@TypeOf(S.NEXT_VER)) ++ "`");
    }
    if (comptime @typeInfo(@TypeOf(S.upgrade_from_prev)) != .@"fn") {
        @compileError("`" ++ @typeName(T) ++ ".SERIAL.upgrade_from_prev` must be a function");
    }
    if (comptime @typeInfo(@TypeOf(S.downgrade_to_prev)) != .@"fn") {
        @compileError("`" ++ @typeName(T) ++ ".SERIAL.downgrade_to_prev` must be a function");
    }
    return true;
}

fn version_info(comptime T: type) VersionInfo {
    if (comptime !validate_version_declarations(T)) {
        @compileError("versioning requires all five declarations (`VERSION`, `PREV_VER`, `NEXT_VER`, `upgrade_from_prev`, `downgrade_to_prev`) in `" ++ @typeName(T) ++ ".SERIAL`");
    }
    const S = @field(T, "SERIAL");
    return .{
        .version = S.VERSION,
        .prev = S.PREV_VER,
        .next = S.NEXT_VER,
    };
}

fn validate_version_chain(comptime RootT: type) void {
    comptime {
        @setEvalBranchQuota(100_000);
        const MAX_CHAIN = 1024;
        var seen_types: [MAX_CHAIN]type = undefined;
        var seen_versions: [MAX_CHAIN]u32 = undefined;
        var seen_len: usize = 0;

        if (!validate_version_declarations(RootT)) {
            @compileError("versioned root type `" ++ @typeName(RootT) ++ "` must declare all five version declarations in its `SERIAL` namespace");
        }
        const root_info = version_info(RootT);
        seen_types[seen_len] = RootT;
        seen_versions[seen_len] = root_info.version;
        seen_len += 1;

        // Walk toward older versions.
        var cur_t = RootT;
        var cur_info = root_info;
        while (true) {
            const prev_t = cur_info.prev;
            if (prev_t == void) break;
            var type_seen: usize = 0;
            while (type_seen < seen_len) : (type_seen += 1) {
                if (seen_types[type_seen] == prev_t) {
                    @compileError("version chain on `" ++ @typeName(RootT) ++ "` repeats type `" ++ @typeName(prev_t) ++ "` (cycle or duplicate link)");
                }
            }
            if (!validate_version_declarations(prev_t)) {
                @compileError("linked version type `" ++ @typeName(prev_t) ++ "` in chain on `" ++ @typeName(RootT) ++ "` must declare all five version declarations in its `SERIAL` namespace");
            }
            const prev_info = version_info(prev_t);
            var version_seen: usize = 0;
            while (version_seen < seen_len) : (version_seen += 1) {
                if (seen_versions[version_seen] == prev_info.version) {
                    @compileError("version chain on `" ++ @typeName(RootT) ++ "` repeats version " ++ std.fmt.comptimePrint("{d}", .{prev_info.version}) ++ " (type `" ++ @typeName(prev_t) ++ "` conflicts with `" ++ @typeName(seen_types[version_seen]) ++ "`)");
                }
            }
            if (prev_info.version >= cur_info.version) {
                @compileError("version chain on `" ++ @typeName(RootT) ++ "` is not increasing from `" ++ @typeName(prev_t) ++ "` version " ++ std.fmt.comptimePrint("{d}", .{prev_info.version}) ++ " to `" ++ @typeName(cur_t) ++ "` version " ++ std.fmt.comptimePrint("{d}", .{cur_info.version}));
            }
            if (prev_info.next != cur_t) {
                @compileError("non-reciprocal version link on `" ++ @typeName(RootT) ++ "`: `" ++ @typeName(prev_t) ++ ".SERIAL.NEXT_VER` must be `" ++ @typeName(cur_t) ++ "`, got `" ++ @typeName(prev_info.next) ++ "`");
            }
            if (seen_len >= MAX_CHAIN) {
                @compileError("version chain on `" ++ @typeName(RootT) ++ "` exceeds " ++ std.fmt.comptimePrint("{d}", .{MAX_CHAIN}) ++ " linked types");
            }
            seen_types[seen_len] = prev_t;
            seen_versions[seen_len] = prev_info.version;
            seen_len += 1;
            cur_t = prev_t;
            cur_info = prev_info;
        }

        // Walk toward newer versions.
        cur_t = RootT;
        cur_info = root_info;
        while (true) {
            const next_t = cur_info.next;
            if (next_t == void) break;
            var type_seen: usize = 0;
            while (type_seen < seen_len) : (type_seen += 1) {
                if (seen_types[type_seen] == next_t) {
                    @compileError("version chain on `" ++ @typeName(RootT) ++ "` repeats type `" ++ @typeName(next_t) ++ "` (cycle or duplicate link)");
                }
            }
            if (!validate_version_declarations(next_t)) {
                @compileError("linked version type `" ++ @typeName(next_t) ++ "` in chain on `" ++ @typeName(RootT) ++ "` must declare all five version declarations in its `SERIAL` namespace");
            }
            const next_info = version_info(next_t);
            var version_seen: usize = 0;
            while (version_seen < seen_len) : (version_seen += 1) {
                if (seen_versions[version_seen] == next_info.version) {
                    @compileError("version chain on `" ++ @typeName(RootT) ++ "` repeats version " ++ std.fmt.comptimePrint("{d}", .{next_info.version}) ++ " (type `" ++ @typeName(next_t) ++ "` conflicts with `" ++ @typeName(seen_types[version_seen]) ++ "`)");
                }
            }
            if (next_info.version <= cur_info.version) {
                @compileError("version chain on `" ++ @typeName(RootT) ++ "` is not increasing from `" ++ @typeName(cur_t) ++ "` version " ++ std.fmt.comptimePrint("{d}", .{cur_info.version}) ++ " to `" ++ @typeName(next_t) ++ "` version " ++ std.fmt.comptimePrint("{d}", .{next_info.version}));
            }
            if (next_info.prev != cur_t) {
                @compileError("non-reciprocal version link on `" ++ @typeName(RootT) ++ "`: `" ++ @typeName(next_t) ++ ".SERIAL.PREV_VER` must be `" ++ @typeName(cur_t) ++ "`, got `" ++ @typeName(next_info.prev) ++ "`");
            }
            if (seen_len >= MAX_CHAIN) {
                @compileError("version chain on `" ++ @typeName(RootT) ++ "` exceeds " ++ std.fmt.comptimePrint("{d}", .{MAX_CHAIN}) ++ " linked types");
            }
            seen_types[seen_len] = next_t;
            seen_versions[seen_len] = next_info.version;
            seen_len += 1;
            cur_t = next_t;
            cur_info = next_info;
        }
    }
}

fn has_custom_whole_serial(comptime T: type) bool {
    return comptime get_serial_info(T).kind == .WHOLE;
}

fn serial_info_for(comptime T: type) SerialInfo {
    return comptime get_serial_info(T);
}

const FieldHandler = union(enum) {
    MANUAL: void,
    ENCODING_ALIAS: OpEncoding,
};

fn serial_field_handler(comptime ParentT: type, comptime ser: SerialInfo, comptime field_name: [:0]const u8) ?FieldHandler {
    inline for (ser.field_names) |cname| {
        if (std.mem.eql(u8, cname, field_name)) {
            const F = @field(@field(ParentT, "SERIAL"), "fields");
            const H = @field(F, cname);
            if (@TypeOf(H) == OpEncoding) return .{ .ENCODING_ALIAS = H };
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
    encoding: OpEncoding = .LITTLE_ENDIAN,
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
    // Automatic fields (including OpEncoding fields) stay in declaration order.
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
    const max_name_len = comptime blk: {
        var max_len: usize = 0;
        for (names) |ename| max_len = @max(max_len, ename.len);
        break :blk max_len;
    };
    const len = try state.read_usize_varint();
    if (len > max_name_len) return error.SERIALIZER_INVALID_ERROR_NAME;
    var buf: [max_name_len]u8 = undefined;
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
    owner_version: u32,
};

fn write_version_prefix(rw: anytype, comptime RootT: type) anyerror!void {
    var version: u32 = comptime version_info(RootT).version;
    try write_encoded(rw, u32, .LITTLE_ENDIAN, &version);
}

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

fn check_mode_config(comptime DEF: SerializerDef, comptime mode: SerialMode, comptime DIR: DataDir) void {
    if (comptime is_plain_mode(mode)) return;
    const RW_DEF = DEF.RW_DEF;
    const LIST_DEF = DEF.LIST_DEF;

    if (comptime !RW_DEF.FORCE_STRICT_READS) {
        @compileError("HMAC and AEAD serialization modes require `ReaderWriterDef.FORCE_STRICT_READS = true`");
    }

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

fn serialize_object_protected(
    comptime DEF: SerializerDef,
    comptime mode: SerialMode,
    mode_init: SerialModeInit(mode, .SERIALIZE),
    comptime versioning: VersioningMode,
    rw: *DEF.ByteReaderWriter(),
    comptime RootT: type,
    root_ptr: *anyopaque,
    options: SerializeOptions,
    comptime TEMP_ALLOC_SOURCE: AllocSource,
    temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE),
    passed_temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE).PassedAlloc,
) anyerror!void {
    const State = SerialState(DEF);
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
        const root_result = if (comptime versioning == .USE_VERSIONING) blk: {
            comptime validate_version_chain(RootT);
            write_version_prefix(rw, RootT) catch |err| break :blk @as(anyerror!void, err);
            break :blk state.run_root(RootT, root_ptr);
        } else state.run_root(RootT, root_ptr);
        root_result catch |err| {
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

fn deserialize_object_protected(
    comptime DEF: DeserializerDef,
    comptime mode: SerialMode,
    mode_init: SerialModeInit(mode, .DESERIALIZE),
    comptime versioning: VersioningMode,
    rw: *DEF.ByteReaderWriter(),
    comptime RootT: type,
    comptime root_align_bytes: usize,
    dest_ptr: *anyopaque,
    options: DeserializeOptions,
    comptime DATA_ALLOC_SOURCE: AllocSource,
    data_alloc: AllocAdapter(DATA_ALLOC_SOURCE),
    passed_data_alloc: AllocAdapter(DATA_ALLOC_SOURCE).PassedAlloc,
    comptime TEMP_ALLOC_SOURCE: AllocSource,
    temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE),
    passed_temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE).PassedAlloc,
) anyerror!DeserializeResult(versioning) {
    const State = DeserialState(DEF);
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
    const result = blk: {
        defer rw.restore_limits(limit_snap);
        rw.lower_limit = @intCast(payload_start);
        rw.upper_limit = @intCast(payload_end);
        break :blk deserialize_with_state(DEF, versioning, &state, RootT, root_align_bytes, dest_ptr) catch |err| {
            state.rollback_allocations();
            rw.local_read_pos = @intCast(header_start);
            if (comptime has_write) rw.local_write_pos = initial_write_pos;
            if (comptime has_tracker) rw.write_extent = initial_extent;
            return err;
        };
    };
    rw.local_read_pos = @intCast(frame_end);
    if (comptime has_write) rw.local_write_pos = initial_write_pos;
    if (comptime has_tracker) rw.write_extent = initial_extent;
    return result;
}

/// Serializes a root value with the requested protection mode.
///
/// `versioning` (`VersioningMode`) is out-of-band with `mode` and the root type. With
/// `.USE_VERSIONING` the root type must declare a complete `SERIAL` version chain, and a
/// four-byte little-endian version prefix
/// (`le32(version)`) is written at the start of the payload before the existing root encoding, so
/// the versioned PLAIN payload is `le32(version) || existing_payload`. In protected modes those
/// four bytes are part of the payload length, HMAC authentication (but not encryption), and AEAD
/// encryption/authentication. Peers must agree out-of-band on versioning, compatible version
/// chains, and identical migration semantics; there is no negotiation, fingerprinting, or
/// fallback. Nested fields never receive version prefixes.
///
/// In protected modes the payload limits are installed only immediately before invoking the root
/// codec and are restored exactly via `defer` afterward (including error paths). Each custom
/// codec invocation also snapshots and restores its received limits, so temporary tightening does
/// not leak into a parent codec. Serialization owns the buffer tail within
/// the caller's initial upper bound: payload capacity in the initial bounds is zeroed before the
/// codec and the final list length is truncated to the frame end.
pub fn serialize_root_object(
    comptime DEF: SerializerDef,
    rw: *DEF.ByteReaderWriter(),
    src_ptr: anytype,
    comptime mode: SerialMode,
    mode_init: SerialModeInit(mode, .SERIALIZE),
    comptime versioning: VersioningMode,
    options: SerializeOptions,
    comptime TEMP_ALLOC_SOURCE: AllocSource,
    temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE),
    passed_temp_alloc: AllocAdapter(TEMP_ALLOC_SOURCE).PassedAlloc,
) anyerror!void {
    comptime check_mode_config(DEF, mode, .SERIALIZE);
    const SER_DEF = DEF.with_temp_alloc_source(TEMP_ALLOC_SOURCE);
    const info = @typeInfo(@TypeOf(src_ptr));
    if (info != .pointer or info.pointer.size != .one) {
        @compileError("serialize expects a pointer to the root value (for example `&value` or `ptr`), got `" ++ @typeName(@TypeOf(src_ptr)) ++ "`");
    }
    const RootT = info.pointer.child;
    const root_ptr = opaque_value_ptr(src_ptr);
    if (comptime is_plain_mode(mode)) {
        const State = SerialState(SER_DEF);
        var state = State.init(rw, temp_alloc, passed_temp_alloc, options);
        defer state.deinit();
        if (comptime versioning == .USE_VERSIONING) {
            comptime validate_version_chain(RootT);
            try write_version_prefix(rw, RootT);
        }
        try state.run_root(RootT, root_ptr);
        return;
    }
    try serialize_object_protected(SER_DEF, mode, mode_init, versioning, rw, RootT, root_ptr, options, TEMP_ALLOC_SOURCE, temp_alloc, passed_temp_alloc);
}

/// Deserializes a root value with the requested protection mode.
///
/// `versioning` (`VersioningMode`) is out-of-band with `mode` and the root type. With
/// `.USE_VERSIONING` the payload starts with a four-byte little-endian version prefix that is
/// authenticated/decrypted with the rest of the payload before it is inspected. An exact version match decodes directly into `dest`; any
/// other declared version decodes into a temporary matching type and migrates one adjacent edge
/// at a time until it reaches the requested root type. The returned result reports the stream and
/// target versions only after complete success; with `.NO_VERSIONING`, deserialization returns
/// `void`.
///
/// Migration data allocations are tracked for rollback and ownership; old allocations must be
/// retained with `migration.transfer(...)` or they are freed after each successful step. Rollback
/// covers tracked data allocations and temporary root shells only, not arbitrary destructors,
/// external resources, or external side effects. Temporary root shells cannot be transferred, so
/// migrations must rebuild/remap pointers that refer to a historical root object. On error `dest`
/// is partially initialized and must not be used.
///
/// In protected modes the complete frame is bounded-filled and its footer/tag copied before any
/// payload limits are installed. HMAC verification / AEAD decryption happens over the entire
/// payload range before the root codec runs. Payload limits are installed only immediately before
/// invoking the root codec and restored exactly via `defer`. On success the read position advances
/// past the complete frame; on codec error it is restored to the frame start and tracked
/// allocations are rolled back. Exact payload consumption is a codec/schema contract: any
/// unconsumed bytes remain inside the authenticated/decrypted payload and cannot escape the
/// payload bounds.
pub fn deserialize_root_object(
    comptime DEF: SerializerDef,
    rw: *DEF.ByteReaderWriter(),
    dest_ptr: anytype,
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
) anyerror!DeserializeResult(versioning) {
    comptime check_mode_config(DEF, mode, .DESERIALIZE);
    const DES_DEF = DEF.with_alloc_source(DATA_ALLOC_SOURCE).with_temp_alloc_source(TEMP_ALLOC_SOURCE);
    const info = @typeInfo(@TypeOf(dest_ptr));
    if (info != .pointer or info.pointer.size != .one) {
        @compileError("deserialize expects a pointer to the destination value (for example `&value`), got `" ++ @typeName(@TypeOf(dest_ptr)) ++ "`");
    }
    const RootT = info.pointer.child;
    const root_align_bytes = comptime info.pointer.attrs.@"align" orelse @alignOf(RootT);
    const dest_ptr_opq: *anyopaque = @ptrCast(@alignCast(dest_ptr));
    if (comptime is_plain_mode(mode)) {
        const State = DeserialState(DES_DEF);
        var state = State.init(rw, data_alloc, passed_data_alloc, temp_alloc, passed_temp_alloc, options);
        defer state.deinit();
        return deserialize_with_state(DES_DEF, versioning, &state, RootT, root_align_bytes, dest_ptr_opq) catch |err| {
            state.rollback_allocations();
            return err;
        };
    }
    return try deserialize_object_protected(DES_DEF, mode, mode_init, versioning, rw, RootT, root_align_bytes, dest_ptr_opq, options, DATA_ALLOC_SOURCE, data_alloc, passed_data_alloc, TEMP_ALLOC_SOURCE, temp_alloc, passed_temp_alloc);
}

pub fn Serializer(comptime DEF: SerializerDef) type {
    const State = SerialState(DEF);
    const RW = DEF.ByteReaderWriter();
    return struct {
        const Self = @This();
        pub const StateType = State;
        state: *State,

        pub inline fn rw(self: Self) *RW {
            return self.state.rw;
        }
        pub inline fn byte_reader_writer(self: Self) *RW {
            return self.state.rw;
        }
        pub inline fn writer(self: Self) *RW {
            return self.state.rw;
        }
        pub inline fn options(self: Self) *const SerializeOptions {
            return &self.state.options;
        }
        pub inline fn serialize(self: Self, value: anytype) anyerror!void {
            const info = @typeInfo(@TypeOf(value));
            if (info != .pointer or info.pointer.size != .one) {
                @compileError("Serializer.serialize expects a pointer to a value, got `" ++ @typeName(@TypeOf(value)) ++ "`");
            }
            const T = info.pointer.child;
            try self.state.run_value(T, opaque_value_ptr(value), .LITTLE_ENDIAN);
        }
        pub inline fn write(self: Self, comptime USAGE: RW.DefWriteOpUsage, comptime ELEM: RW.DefOpElem, comptime QUANT: RW.DefWriteOpQuantity, count: RW.DefWriteOpCountOrVoid(QUANT), comptime LOC: RW.DefOpLocation, offset: RW.DefOpOffset(LOC), comptime ENC: RW.DefOpEncoding, comptime EXTRA: RW.DefExtraWriteSettings, comptime ADV: RW.DefWriteOpAdvance, comptime GROW: RW.DefWriteOpGrow, src: RW.WriteOpSrc(USAGE, ELEM.Type())) anyerror!RW.WriteOpResult(USAGE, ELEM, ENC) {
            return self.rw().write_op(USAGE, ELEM, QUANT, count, LOC, offset, ENC, EXTRA, ADV, GROW, src);
        }
        pub inline fn write_pos(self: Self) RW.IDX {
            return self.rw().local_write_pos;
        }
        pub inline fn abs_write_pos(self: Self) RW.IDX {
            return self.rw().abs_write_pos();
        }
        pub inline fn err_info(self: Self) ?RW.ErrorInfo {
            return self.rw().err_info;
        }
        //*********
        // WRITE
        //*********
        pub inline fn write_n_bytes(self: Self, count: anytype, src: [*]const u8) anyerror!void {
            return self.rw().write_n_bytes(count, src);
        }
        pub inline fn write_up_to_n_bytes(self: Self, count: anytype, src: [*]const u8) anyerror!RW.IDX {
            return self.rw().write_up_to_n_bytes(count, src);
        }
        pub inline fn write_type(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncoding, src: *const T) anyerror!RW.BytesElements {
            return self.rw().write_type(T, ENCODE, src);
        }
        pub inline fn write_up_to_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncoding, count: usize, src: [*]const T) anyerror!RW.BytesElements {
            return self.rw().write_up_to_n_types(T, ENCODE, count, src);
        }
        pub inline fn write_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncoding, count: usize, src: [*]const T) anyerror!RW.BytesElements {
            return self.rw().write_n_types(T, ENCODE, count, src);
        }
        //*********
        // SET
        //*********
        pub inline fn set_n_bytes(self: Self, count: anytype, src: [*]const u8) anyerror!void {
            return self.rw().set_n_bytes(count, src);
        }
        pub inline fn set_up_to_n_bytes(self: Self, count: anytype, src: [*]const u8) anyerror!RW.IDX {
            return self.rw().set_up_to_n_bytes(count, src);
        }
        pub inline fn set_type(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncoding, src: *const T) anyerror!RW.BytesElements {
            return self.rw().set_type(T, ENCODE, src);
        }
        pub inline fn set_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncoding, count: usize, src: [*]const T) anyerror!RW.BytesElements {
            return self.rw().set_n_types(T, ENCODE, count, src);
        }
        pub inline fn set_up_to_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncoding, count: usize, src: [*]const T) anyerror!RW.BytesElements {
            return self.rw().set_up_to_n_types(T, ENCODE, count, src);
        }
        //*********
        // SKIP
        //*********
        pub inline fn skip_n_bytes(self: Self, count: anytype) anyerror!void {
            return self.rw().skip_write_n_bytes(count);
        }
        pub inline fn skip_up_to_n_bytes(self: Self, count: anytype) @TypeOf(self.rw().skip_write_up_to_n_bytes(count)) {
            return self.rw().skip_write_up_to_n_bytes(count);
        }
        pub inline fn skip_type(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncodingSkip) anyerror!RW.BytesElements {
            return self.rw().skip_write_type(T, ENCODE);
        }
        pub inline fn skip_up_to_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncodingSkip, count: usize) anyerror!RW.BytesElements {
            return self.rw().skip_write_up_to_n_types(T, ENCODE, count);
        }
        pub inline fn skip_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncodingSkip, count: usize) anyerror!RW.BytesElements {
            return self.rw().skip_write_n_types(T, ENCODE, count);
        }
        /// Advances the write position forward to the next `alignment`-aligned byte position on
        /// the data buffer. Returns the number of bytes skipped.
        pub inline fn skip_to_align(self: Self, alignment: usize) anyerror!RW.IDX {
            return self.rw().skip_write_to_align(alignment);
        }
        //*********
        // VIEW
        //*********
        pub inline fn view_n_bytes(self: Self, count: anytype) anyerror!RW.ByteView {
            return self.rw().view_write_n_bytes(count);
        }
        pub inline fn view_up_to_n_bytes(self: Self, count: anytype) anyerror!RW.ByteView {
            return self.rw().view_write_up_to_n_bytes(count);
        }
        pub inline fn view_up_to_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncodingSkip, count: anytype) anyerror!RW.ElemViewContigOrByteView(T, ENCODE) {
            return self.rw().view_write_up_to_n_types(T, ENCODE, count);
        }
        pub inline fn view_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncodingSkip, count: anytype) anyerror!RW.ElemViewContigOrByteView(T, ENCODE) {
            return self.rw().view_write_n_types(T, ENCODE, count);
        }
        //*********
        // VIEW ADVANCE
        //*********
        pub inline fn view_advance_n_bytes(self: Self, count: anytype) anyerror!RW.ByteView {
            return self.rw().view_advance_write_n_bytes(count);
        }
        pub inline fn view_advance_up_to_n_bytes(self: Self, count: anytype) anyerror!RW.ByteView {
            return self.rw().view_advance_write_up_to_n_bytes(count);
        }
        pub inline fn view_advance_up_to_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncodingSkip, count: anytype) anyerror!RW.ElemViewContigOrByteView(T, ENCODE) {
            return self.rw().view_advance_write_up_to_n_types(T, ENCODE, count);
        }
        pub inline fn view_advance_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncodingSkip, count: anytype) anyerror!RW.ElemViewContigOrByteView(T, ENCODE) {
            return self.rw().view_advance_write_n_types(T, ENCODE, count);
        }
        //*********
        // SEEK
        //*********
        pub inline fn seek_absolute(self: Self, pos: anytype, comptime CLAMP: RW.DefSeekClamp) anyerror!RW.SIDX {
            return self.rw().seek_write_absolute(pos, CLAMP);
        }
        pub inline fn seek(self: Self, comptime ORIGIN: RW.DefSeekOrigin, offset: anytype, comptime CLAMP: RW.DefSeekClamp) anyerror!RW.SIDX {
            return self.rw().seek_write(ORIGIN, offset, CLAMP);
        }
        pub inline fn seek_forward(self: Self, comptime ORIGIN: RW.DefSeekOrigin, offset: anytype, comptime CLAMP: RW.DefSeekClamp) anyerror!RW.SIDX {
            return self.rw().seek_write_forward(ORIGIN, offset, CLAMP);
        }
        pub inline fn seek_backward(self: Self, comptime ORIGIN: RW.DefSeekOrigin, offset: anytype, comptime CLAMP: RW.DefSeekClamp) anyerror!RW.SIDX {
            return self.rw().seek_write_backward(ORIGIN, offset, CLAMP);
        }
    };
}

pub fn SerialState(comptime DEF: SerializerDef) type {
    const RW = DEF.ByteReaderWriter();
    const TempAlloc = AllocAdapter(DEF.TEMP_ALLOC_SOURCE);
    return struct {
        const Self = @This();
        const Serial = Serializer(DEF);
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

        fn serializer(self: *Self) Serial {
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

        fn push_value(self: *Self, comptime T: type, ptr: *anyopaque, comptime ENCODE: OpEncoding) anyerror!void {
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

        fn run_value(self: *Self, comptime T: type, ptr: *anyopaque, comptime ENCODE: OpEncoding) anyerror!void {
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

        fn step_for(comptime T: type, comptime ENCODE: OpEncoding) *const fn (state: *anyopaque, frame: *Frame) anyerror!bool {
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

        fn step_impl(comptime T: type, comptime ENCODE: OpEncoding, state: *Self, frame: *Frame) anyerror!bool {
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
                            _ = try state.rw.write_type(u8, .LITTLE_ENDIAN, &marker);
                            frame.index = 1;
                            try state.push_value(opt.child, @ptrCast(@constCast(payload)), ENCODE);
                            return false;
                        } else {
                            marker = 0;
                            _ = try state.rw.write_type(u8, .LITTLE_ENDIAN, &marker);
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
                            _ = try state.rw.write_type(u8, .LITTLE_ENDIAN, &tag);
                            frame.index = 1;
                            try state.push_value(eu.payload, @ptrCast(@constCast(payload)), ENCODE);
                            return false;
                        } else |err| {
                            tag = 1;
                            _ = try state.rw.write_type(u8, .LITTLE_ENDIAN, &tag);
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
                    const p = const_ptr(T, frame);
                    if (comptime can_bulk_transcode(arr.child, ENCODE)) {
                        try write_encoded_n(state.rw, arr.child, ENCODE, arr.len, @ptrCast(p));
                        return true;
                    }
                    if (frame.index >= arr.len) return true;
                    const idx = frame.index;
                    frame.index = idx + 1;
                    try state.push_value(arr.child, @ptrCast(@constCast(&p.*[idx])), ENCODE);
                    return false;
                },
                .vector => |vec| {
                    const p = const_ptr(T, frame);
                    if (comptime can_bulk_transcode(vec.child, ENCODE)) {
                        const lanes: [vec.len]vec.child = p.*;
                        try write_encoded_n(state.rw, vec.child, ENCODE, vec.len, &lanes);
                        return true;
                    }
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
                                _ = try state.rw.write_type(u8, .LITTLE_ENDIAN, &marker);
                                var id_val = id;
                                _ = try state.rw.write_type(usize, .VARINT, &id_val);
                                return true;
                            }
                            if (state.is_inside_extent(addr)) return error.SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED;
                            _ = try state.add_node(addr, comptime type_token(ptr.child));
                            try state.add_extent_for(addr, @sizeOf(ptr.child));
                            var marker: u8 = SER_BYTE_NEW;
                            _ = try state.rw.write_type(u8, .LITTLE_ENDIAN, &marker);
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
                                const elem_size = @sizeOf(ptr.child);
                                if (elem_size > 0) {
                                    const extent_len = std.math.add(usize, slice_val.len, @intFromBool(ptr.sentinel_ptr != null)) catch return error.SERIALIZER_SLICE_ELEMENT_LIMIT_EXCEEDED;
                                    const total = std.math.mul(usize, extent_len, elem_size) catch return error.SERIALIZER_SLICE_ELEMENT_LIMIT_EXCEEDED;
                                    try state.add_extent_for(@intFromPtr(slice_val.ptr), total);
                                }
                                frame.aux = slice_val.len;
                                frame.index = 0;
                                frame.flags |= 1;
                            }
                            if ((frame.flags & 1) == 0) return false;
                            const len = frame.aux;
                            if (comptime can_bulk_transcode(ptr.child, ENCODE)) {
                                const slice_val = p.*;
                                try write_encoded_n(state.rw, ptr.child, ENCODE, len, slice_val.ptr);
                                return true;
                            }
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
                                if (@sizeOf(ptr.child) > 0) {
                                    const extent_len = std.math.add(usize, len, 1) catch return error.SERIALIZER_SLICE_ELEMENT_LIMIT_EXCEEDED;
                                    const total = std.math.mul(usize, extent_len, @sizeOf(ptr.child)) catch return error.SERIALIZER_SLICE_ELEMENT_LIMIT_EXCEEDED;
                                    try state.add_extent_for(@intFromPtr(mp), total);
                                }
                                var len_val = len;
                                _ = try state.rw.write_type(usize, .VARINT, &len_val);
                                frame.aux = len;
                                frame.index = 0;
                                frame.flags |= 1;
                            }
                            if ((frame.flags & 1) == 0) return false;
                            if (comptime can_bulk_transcode(ptr.child, ENCODE)) {
                                const mp = p.*;
                                try write_encoded_n(state.rw, ptr.child, ENCODE, frame.aux, mp);
                                return true;
                            }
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

pub fn Deserializer(comptime DDEF: DeserializerDef) type {
    const State = DeserialState(DDEF);
    const RW = DDEF.ByteReaderWriter();
    const ALLOC = DDEF.ALLOC_SOURCE;
    const Adapter = AllocAdapter(ALLOC);
    return struct {
        const Self = @This();
        pub const StateType = State;
        state: *State,

        pub inline fn rw(self: Self) *RW {
            return self.state.rw;
        }
        pub inline fn byte_reader_writer(self: Self) *RW {
            return self.state.rw;
        }
        pub inline fn reader(self: Self) *RW {
            return self.state.rw;
        }
        pub inline fn options(self: Self) *const DeserializeOptions {
            return &self.state.options;
        }
        pub inline fn deserialize(self: Self, value: anytype) anyerror!void {
            const info = @typeInfo(@TypeOf(value));
            if (comptime info != .pointer or info.pointer.size != .one) {
                @compileError("Deserializer.deserialize expects a pointer to a value, got `" ++ @typeName(@TypeOf(value)) ++ "`");
            }
            const T = info.pointer.child;
            try self.state.run_value(T, @ptrCast(@alignCast(value)), .LITTLE_ENDIAN);
        }

        pub inline fn alloc_raw(self: Self, comptime align_bytes: usize, byte_len: usize) anyerror![]u8 {
            return self.state.alloc_tracked(align_bytes, byte_len);
        }
        pub inline fn create(self: Self, comptime T: type) anyerror!*T {
            const align_bytes = comptime @max(@alignOf(T), 1);
            const slice = try self.alloc_types_with_align(T, 1, align_bytes);
            return &slice[0];
        }
        pub inline fn destroy(self: Self, comptime T: type, ptr: *T) void {
            _ = @sizeOf(T);
            self.state.free_tracked(@intFromPtr(ptr), 1);
        }
        pub inline fn allocator_adapter(self: Self) Adapter {
            return self.state.alloc_adapter;
        }
        pub inline fn passed_alloc(self: Self) Adapter.PassedAlloc {
            return self.state.passed_alloc;
        }
        pub inline fn alloc_bytes(self: Self, byte_len: usize) anyerror![]u8 {
            return self.state.alloc_tracked(1, byte_len);
        }
        pub inline fn alloc_types(self: Self, comptime T: type, count: usize) anyerror![]T {
            return self.state.alloc_types_aligned(T, count, @alignOf(T));
        }
        pub inline fn alloc_types_with_align(self: Self, comptime T: type, count: usize, comptime align_bytes: usize) anyerror![]T {
            return self.state.alloc_types_aligned(T, count, align_bytes);
        }
        pub inline fn free_bytes(self: Self, bytes: []u8) void {
            self.state.free_tracked(@intFromPtr(bytes.ptr), bytes.len);
        }
        pub inline fn free_types(self: Self, comptime T: type, values: []T) void {
            _ = @sizeOf(T);
            self.state.free_tracked(@intFromPtr(values.ptr), values.len);
        }

        /// Strict read settings for values with non-cannonical representations.
        pub const STRICT_READ: RW.DefExtraReadSettings = .{ .strict_booleans = true, .strict_varints = true, .strict_non_byte_width_ints = true };

        pub inline fn read(self: Self, comptime USAGE: RW.DefReadOpUsage, comptime ELEM: RW.DefOpElem, comptime QUANT: RW.DefReadOpQuantity, count: RW.DefReadOpDelimOrCount(QUANT, ELEM.Type()), comptime LOC: RW.DefOpLocation, offset: RW.DefOpOffset(LOC), comptime ENC: RW.DefOpEncoding, comptime EXTRA: RW.DefExtraReadSettings, comptime ADV: RW.DefReadOpAdvance, comptime STREAM: RW.DefReadOpStreamIn, dest: RW.ReadOpDest(USAGE, ELEM.Type())) anyerror!RW.ReadOpResult(USAGE, ELEM, ENC) {
            return self.rw().read(USAGE, ELEM, QUANT, count, LOC, offset, ENC, EXTRA, ADV, STREAM, dest);
        }
        pub inline fn read_pos(self: Self) @TypeOf(self.rw().local_read_pos) {
            return self.rw().local_read_pos;
        }
        pub inline fn abs_read_pos(self: Self) @TypeOf(self.rw().local_read_pos) {
            return self.rw().abs_read_pos();
        }

        pub inline fn err_info(self: Self) ?RW.ErrorInfo {
            return self.rw().err_info;
        }
        pub inline fn pointer_node_count(self: Self) usize {
            return self.state.nodes.len;
        }
        pub inline fn pointer_node_address(self: Self, id: usize) ?usize {
            if (id < self.state.nodes.len) return @intFromPtr(self.state.nodes.items()[id].ptr);
            return null;
        }
        //*********
        // READ
        //*********
        pub inline fn read_n_bytes(self: Self, count: anytype, dest: [*]u8) anyerror!void {
            return self.rw().read_n_bytes(count, dest);
        }
        pub inline fn read_up_to_n_bytes(self: Self, count: anytype, dest: [*]u8) anyerror!RW.IDX {
            return self.rw().read_up_to_n_bytes(count, dest);
        }
        pub inline fn read_type(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncoding, dest: *T) anyerror!RW.BytesElements {
            return self.rw().read_type(T, ENCODE, dest);
        }
        pub inline fn read_up_to_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncoding, count: usize, dest: [*]T) anyerror!RW.BytesElements {
            return self.rw().read_up_to_n_types(T, ENCODE, count, dest);
        }
        pub inline fn read_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncoding, count: usize, dest: [*]T) anyerror!RW.BytesElements {
            return self.rw().read_n_types(T, ENCODE, count, dest);
        }
        //*********
        // PEEK
        //*********
        pub inline fn peek_n_bytes(self: Self, count: anytype, dest: [*]u8) anyerror!void {
            return self.rw().peek_n_bytes(count, dest);
        }
        pub inline fn peek_up_to_n_bytes(self: Self, count: anytype, dest: [*]u8) anyerror!RW.IDX {
            return self.rw().peek_up_to_n_bytes(count, dest);
        }
        pub inline fn peek_type(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncoding, dest: *T) anyerror!RW.BytesElements {
            return self.rw().peek_type(T, ENCODE, dest);
        }
        pub inline fn peek_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncoding, count: usize, dest: [*]T) anyerror!RW.BytesElements {
            return self.rw().peek_n_types(T, ENCODE, count, dest);
        }
        pub inline fn peek_up_to_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncoding, count: usize, dest: [*]T) anyerror!RW.BytesElements {
            return self.rw().peek_up_to_n_types(T, ENCODE, count, dest);
        }
        //*********
        // SKIP
        //*********
        pub inline fn skip_n_bytes(self: Self, count: anytype) anyerror!void {
            return self.rw().skip_read_n_bytes(count);
        }
        pub inline fn skip_up_to_n_bytes(self: Self, count: anytype) anyerror!RW.IDX {
            return self.rw().skip_read_up_to_n_bytes(count);
        }
        pub inline fn skip_type(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncodingSkip) anyerror!RW.BytesElements {
            return self.rw().skip_read_type(T, ENCODE);
        }
        pub inline fn skip_up_to_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncodingSkip, count: usize) anyerror!RW.BytesElements {
            return self.rw().skip_read_up_to_n_types(T, ENCODE, count);
        }
        pub inline fn skip_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncodingSkip, count: usize) anyerror!RW.BytesElements {
            return self.rw().skip_read_n_types(T, ENCODE, count);
        }
        /// Advances the read position forward to the next `alignment`-aligned byte position on
        /// the data buffer. Returns the number of bytes skipped.
        pub inline fn skip_to_align(self: Self, alignment: usize) anyerror!RW.IDX {
            return self.rw().skip_read_to_align(alignment);
        }
        //*********
        // VIEW
        //*********
        pub inline fn view_n_bytes(self: Self, count: anytype) anyerror!RW.ByteView {
            return self.rw().view_read_n_bytes(count);
        }
        pub inline fn view_up_to_n_bytes(self: Self, count: anytype) anyerror!RW.ByteView {
            return self.rw().view_read_up_to_n_bytes(count);
        }
        pub inline fn view_up_to_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncodingSkip, count: anytype) anyerror!RW.ElemViewContigOrByteView(T, ENCODE) {
            return self.rw().view_read_up_to_n_types(T, ENCODE, count);
        }
        pub inline fn view_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncodingSkip, count: anytype) anyerror!RW.ElemViewContigOrByteView(T, ENCODE) {
            return self.rw().view_read_n_types(T, ENCODE, count);
        }
        //*********
        // VIEW ADVANCE
        //*********
        pub inline fn view_advance_n_bytes(self: Self, count: anytype) anyerror!RW.ByteView {
            return self.rw().view_advance_read_n_bytes(count);
        }
        pub inline fn view_advance_up_to_n_bytes(self: Self, count: anytype) anyerror!RW.ByteView {
            return self.rw().view_advance_read_up_to_n_bytes(count);
        }
        pub inline fn view_advance_up_to_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncodingSkip, count: anytype) anyerror!RW.ElemViewContigOrByteView(T, ENCODE) {
            return self.rw().view_advance_read_up_to_n_types(T, ENCODE, count);
        }
        pub inline fn view_advance_n_types(self: Self, comptime T: type, comptime ENCODE: RW.DefOpEncodingSkip, count: anytype) anyerror!RW.ElemViewContigOrByteView(T, ENCODE) {
            return self.rw().view_advance_read_n_types(T, ENCODE, count);
        }
        //*********
        // SEEK
        //*********
        pub inline fn seek_absolute(self: Self, pos: anytype, comptime CLAMP: RW.DefSeekClamp) anyerror!RW.SIDX {
            return self.rw().seek_read_absolute(pos, CLAMP);
        }
        pub inline fn seek(self: Self, comptime ORIGIN: RW.DefSeekOrigin, offset: anytype, comptime CLAMP: RW.DefSeekClamp) anyerror!RW.SIDX {
            return self.rw().seek_read(ORIGIN, offset, CLAMP);
        }
        pub inline fn seek_forward(self: Self, comptime ORIGIN: RW.DefSeekOrigin, offset: anytype, comptime CLAMP: RW.DefSeekClamp) anyerror!RW.SIDX {
            return self.rw().seek_read_forward(ORIGIN, offset, CLAMP);
        }
        pub inline fn seek_backward(self: Self, comptime ORIGIN: RW.DefSeekOrigin, offset: anytype, comptime CLAMP: RW.DefSeekClamp) anyerror!RW.SIDX {
            return self.rw().seek_read_backward(ORIGIN, offset, CLAMP);
        }
    };
}

pub fn DeserialState(comptime DDEF: DeserializerDef) type {
    const RW = DDEF.ByteReaderWriter();
    const ALLOC = DDEF.ALLOC_SOURCE;
    const Adapter = AllocAdapter(ALLOC);
    const TempAlloc = AllocAdapter(DDEF.TEMP_ALLOC_SOURCE);
    return struct {
        const Self = @This();
        const Deserial = Deserializer(DDEF);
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
        active_owner_version: u32 = 0,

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

        pub inline fn deserializer(self: *Self) Deserial {
            return .{ .state = self };
        }

        const STREAM_IN: RW.DefReadOpStreamIn = if (RW.DefReadOpStreamIn == void) {} else RW.DefReadOpStreamIn.stream_in_extra_data_if_needed;

        inline fn read_encoded(self: *Self, comptime T: type, comptime ENCODE: OpEncoding, dest: *T) anyerror!void {
            _ = try self.rw.read(.COPY, .types(T), .EXACTLY, 1, .AT_READ_POS, {}, ENCODE, Deserial.STRICT_READ, .ADVANCE_READ_POS, STREAM_IN, RW.ReadOpDest(.COPY, T).to_dest_single(dest));
        }

        inline fn read_encoded_n(self: *Self, comptime T: type, comptime ENCODE: OpEncoding, count: usize, dest: [*]T) anyerror!void {
            if (count == 0) return;
            _ = try self.rw.read(.COPY, .types(T), .EXACTLY, count, .AT_READ_POS, {}, ENCODE, Deserial.STRICT_READ, .ADVANCE_READ_POS, STREAM_IN, RW.ReadOpDest(.COPY, T).to_dest(dest));
        }

        inline fn read_usize_varint(self: *Self) anyerror!usize {
            var len: usize = undefined;
            try self.read_encoded(usize, .VARINT, &len);
            return len;
        }

        inline fn read_length_checked(self: *Self) anyerror!usize {
            const len = try self.read_usize_varint();
            if (len > self.options.max_slice_elements) return error.SERIALIZER_SLICE_ELEMENT_LIMIT_EXCEEDED;
            return len;
        }

        inline fn check_depth(self: *Self) anyerror!void {
            if (self.stack.len + self.custom_depth >= self.options.max_depth) return error.SERIALIZER_DEPTH_LIMIT_EXCEEDED;
        }

        fn alloc_tracked(self: *Self, comptime align_bytes: usize, byte_len: usize) anyerror![]u8 {
            if (byte_len == 0) return @as([]u8, &.{});
            if (byte_len > self.options.max_alloc_bytes) return error.SERIALIZER_ALLOCATION_LIMIT_EXCEEDED;
            if (self.allocated_bytes > self.options.max_alloc_bytes - byte_len) return error.SERIALIZER_ALLOCATION_LIMIT_EXCEEDED;
            const align_obj = comptime std.mem.Alignment.fromByteUnits(align_bytes);
            const pow2 = comptime PowerOf2.from_std_align(align_obj);
            const raw = self.alloc_adapter.alloc_raw_native(byte_len, pow2, self.passed_alloc) orelse return error.OutOfMemory;
            self.allocs.append(.{
                .ptr = raw,
                .len = byte_len,
                .alignment_bytes = align_bytes,
                .owner_version = self.active_owner_version,
            }) catch |e| {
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

        fn free_record_at(self: *Self, index: usize) void {
            const rec = self.allocs.items_const()[index];
            const pow2 = PowerOf2.from_std_align(std.mem.Alignment.fromByteUnits(rec.alignment_bytes));
            self.alloc_adapter.free_raw_native(rec.ptr[0..rec.len], pow2, self.passed_alloc);
            if (self.allocated_bytes >= rec.len) self.allocated_bytes -= rec.len;
            var j = index;
            while (j + 1 < self.allocs.len) : (j += 1) {
                self.allocs.all_ptr()[j] = self.allocs.all_ptr()[j + 1];
            }
            self.allocs.len -= 1;
        }

        fn free_tracked(self: *Self, ptr_addr: usize, len: usize) void {
            _ = len;
            const list = self.allocs.items_const();
            for (list, 0..) |rec, i| {
                if (@intFromPtr(rec.ptr) == ptr_addr) {
                    self.free_record_at(i);
                    return;
                }
            }
        }

        fn rollback_allocations(self: *Self) void {
            var i = self.allocs.len;
            while (i > 0) {
                i -= 1;
                self.free_record_at(i);
            }
            self.allocs.len = 0;
            self.allocated_bytes = 0;
        }

        fn free_generation(self: *Self, owner_version: u32) void {
            var i = self.allocs.len;
            while (i > 0) {
                i -= 1;
                if (self.allocs.items_const()[i].owner_version == owner_version) {
                    self.free_record_at(i);
                }
            }
        }

        fn transfer_tracked(self: *Self, from_version: u32, to_version: u32, ptr_addr: usize) void {
            const list = self.allocs.items();
            for (list) |*rec| {
                if (@intFromPtr(rec.ptr) == ptr_addr) {
                    if (rec.owner_version == to_version) return;
                    assert_with_reason(
                        rec.owner_version == from_version,
                        @src(),
                        "version migration transfer of allocation at 0x{x} owned by version {d}, expected {d} or {d}",
                        .{ ptr_addr, rec.owner_version, from_version, to_version },
                    );
                    rec.owner_version = to_version;
                    return;
                }
            }
            assert_with_reason(false, @src(), "version migration transfer of untracked allocation at 0x{x}", .{ptr_addr});
        }

        fn alloc_temp_root(self: *Self, comptime T: type) anyerror!*T {
            if (comptime DDEF.TEMP_ALLOC_SOURCE.CAN_NEVER_ALLOCATE()) return error.SERIALIZER_SCRATCH_ALLOCATOR_REQUIRED;
            const byte_len = comptime @max(@sizeOf(T), 1);
            const align_bytes = comptime @max(@alignOf(T), 1);
            const pow2 = comptime PowerOf2.from_std_align(std.mem.Alignment.fromByteUnits(align_bytes));
            const raw = self.temp_alloc.alloc_raw_native(byte_len, pow2, self.passed_temp_alloc) orelse return error.OutOfMemory;
            return @ptrCast(@alignCast(raw));
        }

        fn free_temp_root(self: *Self, comptime T: type, ptr: *T) void {
            const byte_len = comptime @max(@sizeOf(T), 1);
            const align_bytes = comptime @max(@alignOf(T), 1);
            const pow2 = comptime PowerOf2.from_std_align(std.mem.Alignment.fromByteUnits(align_bytes));
            const raw: [*]u8 = @ptrCast(ptr);
            self.temp_alloc.free_raw_native(raw[0..byte_len], pow2, self.passed_temp_alloc);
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

        fn push_value(self: *Self, comptime T: type, ptr: *anyopaque, comptime ENCODE: OpEncoding) anyerror!void {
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

        inline fn run_value(self: *Self, comptime T: type, ptr: *anyopaque, comptime ENCODE: OpEncoding) anyerror!void {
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

        fn run_root_result(self: *Self, comptime RootT: type, comptime root_align_bytes: usize, root_ptr: *anyopaque) anyerror!void {
            if (self.options.max_pointer_nodes == 0) return error.SERIALIZER_POINTER_NODE_LIMIT_EXCEEDED;
            try self.nodes.append(.{
                .ptr = root_ptr,
                .type_token = comptime type_token(RootT),
                .alignment_bytes = root_align_bytes,
                .byte_len = @sizeOf(RootT),
            });
            try self.run_value(RootT, root_ptr, .LITTLE_ENDIAN);
        }

        inline fn step_for(comptime T: type, comptime ENCODE: OpEncoding) *const fn (state: *anyopaque, frame: *Frame) anyerror!bool {
            return &struct {
                fn step(state_opaque: *anyopaque, frame: *Frame) anyerror!bool {
                    const state: *Self = @ptrCast(@alignCast(state_opaque));
                    return step_impl(T, ENCODE, state, frame);
                }
            }.step;
        }

        inline fn ptr_mut(comptime T: type, frame: *Frame) *T {
            return @ptrCast(@alignCast(frame.ptr));
        }

        inline fn ptr_const(comptime T: type, frame: *Frame) *const T {
            return @ptrCast(@alignCast(frame.ptr));
        }

        inline fn current_slice_ptr(comptime SliceT: type, frame: *Frame) [*]slice_child(SliceT) {
            const sp = ptr_mut(SliceT, frame);
            return @ptrCast(@constCast(sp.*.ptr));
        }

        fn step_impl(comptime T: type, comptime ENCODE: OpEncoding, state: *Self, frame: *Frame) anyerror!bool {
            switch (@typeInfo(T)) {
                .void => return true,
                .bool => {
                    const p = ptr_mut(T, frame);
                    try state.read_encoded(bool, ENCODE, p);
                    return true;
                },
                .int => {
                    const p = ptr_mut(T, frame);
                    if (comptime T == usize) {
                        if (comptime ENCODE.is_varint()) {
                            try state.read_encoded(usize, ENCODE, p);
                        } else {
                            var raw: u64 = undefined;
                            try state.read_encoded(u64, ENCODE, &raw);
                            if (raw > std.math.maxInt(usize)) return error.SERIALIZER_NON_CANONICAL_INTEGER;
                            p.* = @intCast(raw);
                        }
                    } else if (comptime T == isize) {
                        if (comptime ENCODE.is_varint()) {
                            try state.read_encoded(isize, ENCODE, p);
                        } else {
                            var raw: i64 = undefined;
                            try state.read_encoded(i64, ENCODE, &raw);
                            if (raw < std.math.minInt(isize) or raw > std.math.maxInt(isize)) return error.SERIALIZER_NON_CANONICAL_INTEGER;
                            p.* = @intCast(raw);
                        }
                    } else {
                        try state.read_encoded(T, ENCODE, p);
                    }
                    return true;
                },
                .float => {
                    const p = ptr_mut(T, frame);
                    try state.read_encoded(T, ENCODE, p);
                    return true;
                },
                .@"enum" => {
                    const p = ptr_mut(T, frame);
                    try state.read_encoded(T, ENCODE, p);
                    return true;
                },
                .optional => |opt| {
                    if (frame.index == 0) {
                        var b: u8 = undefined;
                        try state.read_encoded(u8, .LITTLE_ENDIAN, &b);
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
                        try state.read_encoded(u8, .LITTLE_ENDIAN, &tag);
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
                    const p = ptr_mut(T, frame);
                    if (comptime can_bulk_transcode(arr.child, ENCODE)) {
                        try state.read_encoded_n(arr.child, ENCODE, arr.len, @ptrCast(p));
                    } else if (frame.index < arr.len) {
                        const idx = frame.index;
                        frame.index = idx + 1;
                        try state.push_value(arr.child, @ptrCast(&p.*[idx]), ENCODE);
                        return false;
                    }
                    if (arr.sentinel_ptr != null) {
                        const sentinel = comptime arr.sentinel().?;
                        const full: *[arr.len + 1]arr.child = @ptrCast(@alignCast(p));
                        full[arr.len] = sentinel;
                    }
                    return true;
                },
                .vector => |vec| {
                    const p = ptr_mut(T, frame);
                    if (comptime can_bulk_transcode(vec.child, ENCODE)) {
                        var lanes: [vec.len]vec.child = undefined;
                        try state.read_encoded_n(vec.child, ENCODE, vec.len, &lanes);
                        p.* = lanes;
                        return true;
                    }
                    var v: T = undefined;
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
                    try state.read_encoded(tag_type, ENCODE, &tag_val);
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
                            try state.read_encoded(u8, .LITTLE_ENDIAN, &marker);
                            if (marker == SER_BYTE_SEEN) {
                                const id = try state.read_usize_varint();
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
                            if (comptime can_bulk_transcode(ptr.child, ENCODE)) {
                                if (frame.aux > 0) {
                                    const raw = current_slice_ptr(T, frame);
                                    try state.read_encoded_n(ptr.child, ENCODE, frame.aux, raw);
                                }
                                return true;
                            }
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
                            if (comptime can_bulk_transcode(ptr.child, ENCODE)) {
                                if (frame.aux > 0) {
                                    const mp = p.*;
                                    const raw: [*]ptr.child = @ptrCast(@constCast(mp));
                                    try state.read_encoded_n(ptr.child, ENCODE, frame.aux, raw);
                                }
                                return true;
                            }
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

/// Explicit ownership-tracking migration context passed to version migration callbacks.
///
/// `alloc_*`/`create` methods allocate tracked data that belongs to the destination generation.
/// `transfer` moves a tracked old allocation to the destination generation without copying it.
/// `*_temp*` methods allocate temporary scratch memory that is freed when the context is
/// deinitialized (or earlier via `free_temp_*`).
pub fn VersionMigration(comptime DDEF: DeserializerDef) type {
    const State = DeserialState(DDEF);
    const TempAllocs = grow_array(AllocRecord, 16, DDEF.TEMP_ALLOC_SOURCE);
    return struct {
        const Self = @This();
        state: *State,
        from_version: u32,
        to_version: u32,
        temp_allocs: TempAllocs,

        fn init(state: *State, from_version: u32, to_version: u32) Self {
            return .{
                .state = state,
                .from_version = from_version,
                .to_version = to_version,
                .temp_allocs = TempAllocs.init(state.temp_alloc, state.passed_temp_alloc),
            };
        }

        fn free_temp_record(self: *Self, rec: AllocRecord) void {
            const pow2 = PowerOf2.from_std_align(std.mem.Alignment.fromByteUnits(rec.alignment_bytes));
            self.state.temp_alloc.free_raw_native(rec.ptr[0..rec.len], pow2, self.state.passed_temp_alloc);
        }

        pub fn deinit(self: *Self) void {
            var i = self.temp_allocs.len;
            while (i > 0) {
                i -= 1;
                self.free_temp_record(self.temp_allocs.items_const()[i]);
            }
            self.temp_allocs.deinit();
        }

        pub fn alloc_raw(self: *Self, comptime align_bytes: usize, byte_len: usize) anyerror![]u8 {
            return self.state.alloc_tracked(align_bytes, byte_len);
        }

        pub fn create(self: *Self, comptime T: type) anyerror!*T {
            const align_bytes = comptime @max(@alignOf(T), 1);
            const slice = try self.alloc_types_with_align(T, 1, align_bytes);
            return &slice[0];
        }

        pub fn destroy(self: *Self, comptime T: type, ptr: *T) void {
            _ = @sizeOf(T);
            self.state.free_tracked(@intFromPtr(ptr), 1);
        }

        pub fn alloc_bytes(self: *Self, byte_len: usize) anyerror![]u8 {
            return self.state.alloc_tracked(1, byte_len);
        }

        pub fn alloc_types(self: *Self, comptime T: type, count: usize) anyerror![]T {
            return self.state.alloc_types_aligned(T, count, @alignOf(T));
        }

        pub fn alloc_types_with_align(self: *Self, comptime T: type, count: usize, comptime align_bytes: usize) anyerror![]T {
            return self.state.alloc_types_aligned(T, count, align_bytes);
        }

        pub fn free_bytes(self: *Self, bytes: []u8) void {
            self.state.free_tracked(@intFromPtr(bytes.ptr), bytes.len);
        }

        pub fn free_types(self: *Self, comptime T: type, values: []T) void {
            _ = @sizeOf(T);
            self.state.free_tracked(@intFromPtr(values.ptr), values.len);
        }

        /// Transfers tracked ownership of a single-item pointer or slice allocation from the source
        /// generation to the destination generation without copying. Repeated transfers within the
        /// same step are idempotent and zero-length slices are returned unchanged. Passing a
        /// nonempty allocation that is not tracked by the source (or an unrelated) generation is a
        /// programmer error. Static/external pointers must not be passed here.
        ///
        /// Note: directly assigning a tracked old pointer without `transfer` is a contract
        /// violation because the old allocation is freed after this step succeeds.
        pub fn transfer(self: *Self, value: anytype) @TypeOf(value) {
            const V = @TypeOf(value);
            const info = @typeInfo(V);
            if (comptime info != .pointer) {
                @compileError("VersionMigration.transfer supports only single-item pointers and slices, got `" ++ @typeName(V) ++ "`");
            }
            switch (comptime info.pointer.size) {
                .one => {
                    self.state.transfer_tracked(self.from_version, self.to_version, @intFromPtr(value));
                },
                .slice => {
                    if (value.len == 0) return value;
                    self.state.transfer_tracked(self.from_version, self.to_version, @intFromPtr(value.ptr));
                },
                else => @compileError("VersionMigration.transfer supports only single-item pointers and slices, got `" ++ @typeName(V) ++ "`"),
            }
            return value;
        }

        fn free_temp_tracked(self: *Self, ptr_addr: usize) void {
            const list = self.temp_allocs.items_const();
            for (list, 0..) |rec, i| {
                if (@intFromPtr(rec.ptr) == ptr_addr) {
                    self.free_temp_record(rec);
                    var j = i;
                    while (j + 1 < self.temp_allocs.len) : (j += 1) {
                        self.temp_allocs.all_ptr()[j] = self.temp_allocs.all_ptr()[j + 1];
                    }
                    self.temp_allocs.len -= 1;
                    return;
                }
            }
            assert_with_reason(false, @src(), "free of untracked temporary migration allocation at 0x{x}", .{ptr_addr});
        }

        pub fn alloc_temp_raw(self: *Self, comptime align_bytes: usize, byte_len: usize) anyerror![]u8 {
            if (byte_len == 0) return @as([]u8, &.{});
            if (comptime DDEF.TEMP_ALLOC_SOURCE.CAN_NEVER_ALLOCATE()) return error.SERIALIZER_SCRATCH_ALLOCATOR_REQUIRED;
            const align_obj = comptime std.mem.Alignment.fromByteUnits(align_bytes);
            const pow2 = comptime PowerOf2.from_std_align(align_obj);
            const raw = self.state.temp_alloc.alloc_raw_native(byte_len, pow2, self.state.passed_temp_alloc) orelse return error.OutOfMemory;
            self.temp_allocs.append(.{
                .ptr = raw,
                .len = byte_len,
                .alignment_bytes = align_bytes,
                .owner_version = 0,
            }) catch |e| {
                self.state.temp_alloc.free_raw_native(raw[0..byte_len], pow2, self.state.passed_temp_alloc);
                return e;
            };
            return raw[0..byte_len];
        }

        pub fn alloc_temp_bytes(self: *Self, byte_len: usize) anyerror![]u8 {
            return self.alloc_temp_raw(1, byte_len);
        }

        pub fn alloc_temp_types(self: *Self, comptime T: type, count: usize) anyerror![]T {
            if (count == 0) return &[_]T{};
            const byte_len = std.math.mul(usize, count, @sizeOf(T)) catch return error.OutOfMemory;
            const actual_len = if (byte_len == 0) @as(usize, 1) else byte_len;
            const align_bytes = comptime @max(@alignOf(T), 1);
            const mem = try self.alloc_temp_raw(align_bytes, actual_len);
            const ptr: [*]T = @ptrCast(@alignCast(mem.ptr));
            return ptr[0..count];
        }

        pub fn create_temp(self: *Self, comptime T: type) anyerror!*T {
            const slice = try self.alloc_temp_types(T, 1);
            return &slice[0];
        }

        pub fn free_temp_bytes(self: *Self, bytes: []u8) void {
            if (bytes.len == 0) return;
            self.free_temp_tracked(@intFromPtr(bytes.ptr));
        }

        pub fn free_temp_types(self: *Self, comptime T: type, values: []T) void {
            _ = @sizeOf(T);
            if (values.len == 0) return;
            self.free_temp_tracked(@intFromPtr(values.ptr));
        }
    };
}

fn VersionOps(comptime DDEF: DeserializerDef) type {
    const State = DeserialState(DDEF);
    return struct {
        version: u32,
        decode_temp: *const fn (*State) anyerror!*anyopaque,
        alloc_temp: *const fn (*State) anyerror!*anyopaque,
        free_temp: *const fn (*State, *anyopaque) void,
        upgrade_from_prev: ?*const fn (*State, *anyopaque, *anyopaque) anyerror!void,
        downgrade_to_prev: ?*const fn (*State, *anyopaque, *anyopaque) anyerror!void,
        prev_ops: ?*const fn () *const VersionOps(DDEF),
        next_ops: ?*const fn () *const VersionOps(DDEF),
    };
}

fn version_ops(comptime DDEF: DeserializerDef, comptime T: type) *const VersionOps(DDEF) {
    const Ops = VersionOps(DDEF);
    const State = DeserialState(DDEF);
    const Impl = struct {
        fn decodeTemp(state: *State) anyerror!*anyopaque {
            const ptr = try state.alloc_temp_root(T);
            errdefer state.free_temp_root(T, ptr);
            const prev_owner = state.active_owner_version;
            state.active_owner_version = comptime version_info(T).version;
            defer state.active_owner_version = prev_owner;
            try state.run_root_result(T, @alignOf(T), @ptrCast(ptr));
            return @ptrCast(ptr);
        }

        fn allocTemp(state: *State) anyerror!*anyopaque {
            const ptr = try state.alloc_temp_root(T);
            return @ptrCast(ptr);
        }

        fn freeTemp(state: *State, ptr: *anyopaque) void {
            const typed: *T = @ptrCast(@alignCast(ptr));
            state.free_temp_root(T, typed);
        }

        fn migrateUpgrade(state: *State, src: *anyopaque, dst: *anyopaque) anyerror!void {
            const Prev = comptime version_info(T).prev;
            const prev_ptr: *const Prev = @ptrCast(@alignCast(src));
            const self_ptr: *T = @ptrCast(@alignCast(dst));
            const from_ver = comptime version_info(Prev).version;
            const to_ver = comptime version_info(T).version;
            const prev_owner = state.active_owner_version;
            state.active_owner_version = to_ver;
            defer state.active_owner_version = prev_owner;
            var migration = VersionMigration(DDEF).init(state, from_ver, to_ver);
            defer migration.deinit();
            try @field(T, "SERIAL").upgrade_from_prev(prev_ptr, self_ptr, DDEF, &migration);
        }

        fn migrateDowngrade(state: *State, src: *anyopaque, dst: *anyopaque) anyerror!void {
            const Prev = comptime version_info(T).prev;
            const self_ptr: *const T = @ptrCast(@alignCast(src));
            const prev_ptr: *Prev = @ptrCast(@alignCast(dst));
            const from_ver = comptime version_info(T).version;
            const to_ver = comptime version_info(Prev).version;
            const prev_owner = state.active_owner_version;
            state.active_owner_version = to_ver;
            defer state.active_owner_version = prev_owner;
            var migration = VersionMigration(DDEF).init(state, from_ver, to_ver);
            defer migration.deinit();
            try @field(T, "SERIAL").downgrade_to_prev(self_ptr, prev_ptr, DDEF, &migration);
        }

        fn prevOps() *const Ops {
            return version_ops(DDEF, comptime version_info(T).prev);
        }

        fn nextOps() *const Ops {
            return version_ops(DDEF, comptime version_info(T).next);
        }

        const ops: Ops = .{
            .version = version_info(T).version,
            .decode_temp = &decodeTemp,
            .alloc_temp = &allocTemp,
            .free_temp = &freeTemp,
            .upgrade_from_prev = if (version_info(T).prev != void) &migrateUpgrade else null,
            .downgrade_to_prev = if (version_info(T).prev != void) &migrateDowngrade else null,
            .prev_ops = if (version_info(T).prev != void) &prevOps else null,
            .next_ops = if (version_info(T).next != void) &nextOps else null,
        };
    };
    return &Impl.ops;
}

fn deserialize_with_state(
    comptime DDEF: DeserializerDef,
    comptime versioning: VersioningMode,
    state: *DeserialState(DDEF),
    comptime RootT: type,
    comptime root_align_bytes: usize,
    dest_ptr: *anyopaque,
) anyerror!DeserializeResult(versioning) {
    if (comptime versioning == .USE_VERSIONING) {
        return try deserialize_versioned_root(DDEF, state, RootT, root_align_bytes, dest_ptr);
    } else {
        try state.run_root_result(RootT, root_align_bytes, dest_ptr);
        return;
    }
}

fn deserialize_versioned_root(
    comptime DDEF: DeserializerDef,
    state: *DeserialState(DDEF),
    comptime RootT: type,
    comptime root_align_bytes: usize,
    dest_ptr: *anyopaque,
) anyerror!VersionDeserializeResult {
    comptime validate_version_chain(RootT);
    var source_version: u32 = undefined;
    try state.read_encoded(u32, .LITTLE_ENDIAN, &source_version);
    const target_version = comptime version_info(RootT).version;
    if (source_version == target_version) {
        const prev_owner = state.active_owner_version;
        state.active_owner_version = target_version;
        defer state.active_owner_version = prev_owner;
        try state.run_root_result(RootT, root_align_bytes, dest_ptr);
        return .{ .source_version = source_version, .target_version = target_version };
    }

    const Ops = VersionOps(DDEF);
    var ops = version_ops(DDEF, RootT);
    if (source_version < target_version) {
        while (ops.version > source_version) {
            const prev_fn = ops.prev_ops orelse return error.SERIALIZER_UNSUPPORTED_VERSION;
            ops = prev_fn();
            if (ops.version < source_version) return error.SERIALIZER_UNSUPPORTED_VERSION;
        }
    } else {
        while (ops.version < source_version) {
            const next_fn = ops.next_ops orelse return error.SERIALIZER_UNSUPPORTED_VERSION;
            ops = next_fn();
            if (ops.version > source_version) return error.SERIALIZER_UNSUPPORTED_VERSION;
        }
    }
    if (ops.version != source_version) return error.SERIALIZER_UNSUPPORTED_VERSION;

    const source_root = try ops.decode_temp(state);
    var current_ops: *const Ops = ops;
    var current_ptr: *anyopaque = source_root;
    var current_is_temp: bool = true;
    errdefer {
        if (current_is_temp) current_ops.free_temp(state, current_ptr);
    }

    while (current_ops.version != target_version) {
        const is_upgrade = current_ops.version < target_version;
        const adjacent_ops = if (is_upgrade)
            (current_ops.next_ops orelse return error.SERIALIZER_UNSUPPORTED_VERSION)()
        else
            (current_ops.prev_ops orelse return error.SERIALIZER_UNSUPPORTED_VERSION)();
        const next_is_temp = adjacent_ops.version != target_version;
        var next_ptr: *anyopaque = undefined;
        if (next_is_temp) {
            next_ptr = try adjacent_ops.alloc_temp(state);
        } else {
            next_ptr = dest_ptr;
        }
        {
            errdefer if (next_is_temp) adjacent_ops.free_temp(state, next_ptr);
            if (is_upgrade) {
                const upgrade_fn = adjacent_ops.upgrade_from_prev orelse return error.SERIALIZER_UNSUPPORTED_VERSION;
                try upgrade_fn(state, current_ptr, next_ptr);
            } else {
                const downgrade_fn = current_ops.downgrade_to_prev orelse return error.SERIALIZER_UNSUPPORTED_VERSION;
                try downgrade_fn(state, current_ptr, next_ptr);
            }
        }
        state.free_generation(current_ops.version);
        if (current_is_temp) {
            current_ops.free_temp(state, current_ptr);
        }
        current_ops = adjacent_ops;
        current_ptr = next_ptr;
        current_is_temp = next_is_temp;
    }

    for (state.allocs.items_const()) |rec| {
        assert_with_reason(
            rec.owner_version == target_version,
            @src(),
            "versioned deserialization left a data allocation owned by version {d}, expected target version {d}",
            .{ rec.owner_version, target_version },
        );
    }
    return .{ .source_version = source_version, .target_version = target_version };
}
