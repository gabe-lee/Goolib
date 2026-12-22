//! Serializer/deserializer support for ByteReaderWriter.
//! #### License: Zlib

const std = @import("std");
const build = @import("builtin");
const Root = @import("./_root.zig");
const AllocSource = Root.Allocator.AllocSource;
const AllocAdapter = Root.Allocator.AllocatorAdapter;
const PowerOf2 = Root.Math.PowerOf2;

comptime {
    if (build.is_test) {
        _ = @import("./ListSlice_Serializer_Tests.zig");
    }
}

pub const SerializerError = error{
    InvalidBoolByte,
    InvalidOptionalByte,
    InvalidEnumValue,
    InvalidUnionTag,
    InvalidErrorUnionTag,
    InvalidErrorName,
    InvalidPointerId,
    InvalidPointerMarker,
    InvalidLengthVarint,
    NonCanonicalInteger,
    DepthLimitExceeded,
    PointerNodeLimitExceeded,
    SliceElementLimitExceeded,
    AllocationLimitExceeded,
    InteriorPointerNotSupported,
    PointerTypeMismatch,
    PointerAlignmentMismatch,
    ScratchAllocatorRequired,
    UnsupportedType,
};

pub const SerialError = SerializerError;

pub const SerializeOptions = struct {
    max_depth: usize = 1024,
    max_pointer_nodes: usize = 65536,
    max_slice_elements: usize = 16 * 1024 * 1024,
    max_alloc_bytes: usize = std.math.maxInt(usize),
    scratch_allocator: ?std.mem.Allocator = null,
    /// Alias for `scratch_allocator`.
    scratch: ?std.mem.Allocator = null,
};

pub const DeserializeOptions = struct {
    max_depth: usize = 1024,
    max_pointer_nodes: usize = 65536,
    max_slice_elements: usize = 16 * 1024 * 1024,
    max_alloc_bytes: usize = std.math.maxInt(usize),
    scratch_allocator: ?std.mem.Allocator = null,
    /// Alias for `scratch_allocator`.
    scratch: ?std.mem.Allocator = null,
};

fn opaqueValuePtr(value: anytype) *anyopaque {
    const raw: *const anyopaque = @ptrCast(@alignCast(value));
    return @constCast(raw);
}

fn SliceChild(comptime S: type) type {
    return @typeInfo(S).pointer.child;
}

const SER_BYTE_NEW: u8 = 1;
const SER_BYTE_SEEN: u8 = 0;

fn hasTypeDecl(comptime T: type, comptime name: []const u8) bool {
    return switch (@typeInfo(T)) {
        .@"struct", .@"union", .@"enum", .@"opaque" => @hasDecl(T, name),
        else => false,
    };
}

const SerialKind = enum {
    none,
    whole,
    fields,
};

const SerialInfo = struct {
    kind: SerialKind = .none,
    field_names: []const [:0]const u8 = &.{},
};

fn findStructFieldIndex(comptime T: type, comptime name: []const u8) ?usize {
    const info = @typeInfo(T).@"struct";
    inline for (info.field_names, 0..) |fname, i| {
        if (std.mem.eql(u8, fname, name)) return i;
    }
    return null;
}

fn findUnionFieldIndex(comptime T: type, comptime name: []const u8) ?usize {
    const info = @typeInfo(T).@"union";
    inline for (info.field_names, 0..) |fname, i| {
        if (std.mem.eql(u8, fname, name)) return i;
    }
    return null;
}

fn validateSerialNamespace(comptime S: type, comptime owner: type) void {
    const s_info = @typeInfo(S);
    if (s_info != .@"struct") {
        @compileError("`SERIAL` on type `" ++ @typeName(owner) ++ "` must be a struct namespace type, got `" ++ @typeName(S) ++ "`");
    }
    if (s_info.@"struct".field_names.len != 0) {
        @compileError("`SERIAL` on type `" ++ @typeName(owner) ++ "` must be a static namespace with no runtime fields");
    }
}

fn getSerialInfo(comptime T: type) SerialInfo {
    if (comptime !hasTypeDecl(T, "SERIAL")) return .{};
    const S = @field(T, "SERIAL");
    if (@TypeOf(S) != type) {
        @compileError("`SERIAL` declaration on type `" ++ @typeName(T) ++ "` must be a type namespace (a struct of declarations)");
    }
    comptime validateSerialNamespace(S, T);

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
        return .{ .kind = .whole };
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
        if (@TypeOf(H) != type) {
            @compileError("`SERIAL.fields." ++ name ++ "` on type `" ++ @typeName(T) ++ "` must be a handler namespace type");
        }
        comptime validateSerialNamespace(H, T);
        const has_hs = @hasDecl(H, "serialize");
        const has_hd = @hasDecl(H, "deserialize");
        if (has_hs != has_hd or !has_hs) {
            @compileError("`SERIAL.fields." ++ name ++ "` on type `" ++ @typeName(T) ++ "` must define both `serialize` and `deserialize`");
        }
        switch (@typeInfo(T)) {
            .@"struct" => |si| {
                const idx = findStructFieldIndex(T, name) orelse @compileError("`SERIAL.fields` on type `" ++ @typeName(T) ++ "` references unknown or non-runtime field `" ++ name ++ "`");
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
                _ = findUnionFieldIndex(T, name) orelse @compileError("`SERIAL.fields` on union `" ++ @typeName(T) ++ "` references unknown variant `" ++ name ++ "`");
            },
            else => @compileError("`SERIAL.fields` is not supported for type `" ++ @typeName(T) ++ "`; use a whole-type `SERIAL` override"),
        }
    }
    return .{ .kind = .fields, .field_names = names };
}

fn hasCustomWholeSerial(comptime T: type) bool {
    return comptime getSerialInfo(T).kind == .whole;
}

fn serialInfoFor(comptime T: type) SerialInfo {
    return comptime getSerialInfo(T);
}

const FieldPlan = struct {
    name: [:0]const u8,
    typ: type,
    custom: bool,
};

fn structFieldPlanCount(comptime T: type) usize {
    const si = @typeInfo(T).@"struct";
    const ser = serialInfoFor(T);
    var count: usize = 0;
    inline for (si.field_names, si.field_attrs, 0..) |fname, attr, i| {
        if (attr.@"comptime") continue;
        var is_custom = false;
        inline for (ser.field_names) |cname| {
            if (std.mem.eql(u8, fname, cname)) is_custom = true;
        }
        _ = i;
        if (!is_custom) count += 1;
    }
    return count + ser.field_names.len;
}

fn structFieldPlan(comptime T: type) [structFieldPlanCount(T)]FieldPlan {
    const si = @typeInfo(T).@"struct";
    const ser = serialInfoFor(T);
    const total = comptime structFieldPlanCount(T);
    var result: [total]FieldPlan = undefined;
    comptime var out_idx: usize = 0;
    inline for (si.field_names, si.field_types, si.field_attrs) |fname, ftype, attr| {
        if (attr.@"comptime") continue;
        var is_custom = false;
        inline for (ser.field_names) |cname| {
            if (std.mem.eql(u8, fname, cname)) is_custom = true;
        }
        if (!is_custom) {
            result[out_idx] = .{ .name = fname, .typ = ftype, .custom = false };
            out_idx += 1;
        }
    }
    inline for (ser.field_names) |cname| {
        const fi = findStructFieldIndex(T, cname).?;
        result[out_idx] = .{ .name = cname, .typ = si.field_types[fi], .custom = true };
        out_idx += 1;
    }
    return result;
}

fn hasCustomFieldHandler(comptime T: type, comptime field_name: [:0]const u8) bool {
    const ser = serialInfoFor(T);
    inline for (ser.field_names) |cname| {
        if (std.mem.eql(u8, cname, field_name)) return true;
    }
    return false;
}

fn typeToken(comptime T: type) u64 {
    comptime var h: u64 = 14695981039346656037;
    const name = @typeName(T);
    for (name) |c| {
        h ^= c;
        h *%= 1099511628211;
    }
    return h;
}

fn intCanonicalBits(comptime T: type) struct { bits: u16, bytes: usize } {
    if (comptime T == usize) return .{ .bits = 64, .bytes = 8 };
    if (comptime T == isize) return .{ .bits = 64, .bytes = 8 };
    const bits = @typeInfo(T).int.bits;
    return .{ .bits = bits, .bytes = (@as(usize, bits) + 7) / 8 };
}

fn writeRawLittle(comptime bits: u16, state: anytype, raw: anytype) anyerror!void {
    const nbytes = (@as(usize, bits) + 7) / 8;
    if (nbytes == 0) return;
    if (nbytes <= 16) {
        var buf: [16]u8 = undefined;
        var i: usize = 0;
        while (i < nbytes) : (i += 1) {
            buf[i] = @truncate(raw >> @intCast(i * 8));
        }
        try state.writeBytes(buf[0..nbytes]);
        return;
    }
    var i: usize = 0;
    while (i < nbytes) {
        var tmp: [16]u8 = undefined;
        const chunk = @min(@as(usize, 16), nbytes - i);
        var j: usize = 0;
        while (j < chunk) : (j += 1) {
            tmp[j] = @truncate(raw >> @intCast((i + j) * 8));
        }
        try state.writeBytes(tmp[0..chunk]);
        i += chunk;
    }
}

fn readRawLittle(comptime bits: u16, comptime U: type, state: anytype) anyerror!U {
    const nbytes = (@as(usize, bits) + 7) / 8;
    if (nbytes == 0) return 0;
    if (nbytes <= 16) {
        var buf: [16]u8 = undefined;
        try state.readBytes(buf[0..nbytes]);
        var raw: U = 0;
        var i: usize = 0;
        while (i < nbytes) : (i += 1) {
            raw |= @as(U, @truncate(buf[i])) << @intCast(i * 8);
        }
        return raw;
    }
    var raw: U = 0;
    var i: usize = 0;
    while (i < nbytes) {
        var tmp: [16]u8 = undefined;
        const chunk = @min(@as(usize, 16), nbytes - i);
        try state.readBytes(tmp[0..chunk]);
        var j: usize = 0;
        while (j < chunk) : (j += 1) {
            raw |= @as(U, @truncate(tmp[j])) << @intCast((i + j) * 8);
        }
        i += chunk;
    }
    return raw;
}

pub fn writeIntCanonical(comptime T: type, state: anytype, value: T) anyerror!void {
    if (comptime T == usize) {
        const raw: u64 = @intCast(value);
        try writeRawLittle(64, state, raw);
        return;
    }
    if (comptime T == isize) {
        const raw: u64 = @bitCast(@as(i64, @intCast(value)));
        try writeRawLittle(64, state, raw);
        return;
    }
    const ii = @typeInfo(T).int;
    const bits = ii.bits;
    if (bits == 0) return;
    const U = @Int(.unsigned, bits);
    const raw: U = if (ii.signedness == .signed) @bitCast(value) else value;
    try writeRawLittle(bits, state, raw);
}

pub fn readIntCanonical(comptime T: type, state: anytype) anyerror!T {
    if (comptime T == usize) {
        const raw = try readRawLittle(64, u64, state);
        if (raw > std.math.maxInt(usize)) return error.NonCanonicalInteger;
        return @intCast(raw);
    }
    if (comptime T == isize) {
        const raw = try readRawLittle(64, u64, state);
        const signed: i64 = @bitCast(raw);
        if (signed < std.math.minInt(isize) or signed > std.math.maxInt(isize)) return error.NonCanonicalInteger;
        return @intCast(signed);
    }
    const ii = @typeInfo(T).int;
    const bits = ii.bits;
    if (bits == 0) return 0;
    const U = @Int(.unsigned, bits);
    const raw = try readRawLittle(bits, U, state);
    if (ii.signedness == .signed) {
        return @bitCast(raw);
    }
    return raw;
}

// Non-byte-width integer decoding needs access to the raw last byte. This variant
// is used by the state readers so the high-bit canonical check can be performed.
pub fn readIntCanonicalChecked(comptime T: type, state: anytype) anyerror!T {
    if (comptime T == usize or T == isize) return readIntCanonical(T, state);
    const ii = @typeInfo(T).int;
    const bits = ii.bits;
    if (bits == 0) return 0;
    if (bits % 8 == 0) return readIntCanonical(T, state);
    const nbytes = (@as(usize, bits) + 7) / 8;
    var buf: [16]u8 = undefined;
    if (nbytes > 16) return error.UnsupportedType;
    try state.readBytes(buf[0..nbytes]);
    const rem: usize = bits % 8;
    const mask: u8 = @intCast((@as(usize, 1) << @intCast(rem)) - 1);
    if ((buf[nbytes - 1] & ~mask) != 0) return error.NonCanonicalInteger;
    const U = @Int(.unsigned, bits);
    var raw: U = 0;
    var i: usize = 0;
    while (i < nbytes) : (i += 1) {
        raw |= @as(U, @truncate(buf[i])) << @intCast(i * 8);
    }
    if (ii.signedness == .signed) return @bitCast(raw);
    return raw;
}

pub fn writeFloatCanonical(comptime T: type, state: anytype, value: T) anyerror!void {
    const bits = @typeInfo(T).float.bits;
    const U = @Int(.unsigned, bits);
    const raw: U = @bitCast(value);
    try writeRawLittle(bits, state, raw);
}

pub fn readFloatCanonical(comptime T: type, state: anytype) anyerror!T {
    const bits = @typeInfo(T).float.bits;
    const U = @Int(.unsigned, bits);
    const raw = try readRawLittle(bits, U, state);
    return @bitCast(raw);
}

pub fn writeBoolCanonical(state: anytype, value: bool) anyerror!void {
    try state.writeByte(if (value) 1 else 0);
}

pub fn readBoolCanonical(state: anytype) anyerror!bool {
    const b = try state.readByte();
    return switch (b) {
        0 => false,
        1 => true,
        else => error.InvalidBoolByte,
    };
}

pub fn writeEnumCanonical(comptime E: type, state: anytype, value: E) anyerror!void {
    const tag_type = @typeInfo(E).@"enum".tag_type;
    const raw: tag_type = @intCast(@backingInt(value));
    try writeIntCanonical(tag_type, state, raw);
}

pub fn readEnumCanonical(comptime E: type, state: anytype) anyerror!E {
    const info = @typeInfo(E).@"enum";
    const tag_type = info.tag_type;
    const raw = try readIntCanonicalChecked(tag_type, state);
    inline for (info.field_names, info.field_values) |fname, fval| {
        const fv: tag_type = @intCast(fval);
        if (raw == fv) return @field(E, fname);
    }
    return error.InvalidEnumValue;
}

pub fn writeUleb128(state: anytype, value_in: usize) anyerror!void {
    var value: u64 = @intCast(value_in);
    var buf: [10]u8 = undefined;
    var len: usize = 0;
    while (true) {
        var b: u8 = @intCast(value & 0x7f);
        value >>= 7;
        if (value != 0) b |= 0x80;
        buf[len] = b;
        len += 1;
        if (value == 0) break;
    }
    try state.writeBytes(buf[0..len]);
}

pub fn readUleb128(state: anytype) anyerror!usize {
    var result: u64 = 0;
    var count: usize = 0;
    var shift: u6 = 0;
    while (true) {
        const b = try state.readByte();
        if (count >= 10) return error.InvalidLengthVarint;
        const data: u64 = b & 0x7f;
        if (count == 9 and data > 1) return error.InvalidLengthVarint;
        result |= data << shift;
        count += 1;
        if ((b & 0x80) == 0) {
            if (count > 1 and data == 0) return error.InvalidLengthVarint;
            if (result > std.math.maxInt(usize)) return error.InvalidLengthVarint;
            return @intCast(result);
        }
        if (count >= 10) return error.InvalidLengthVarint;
        shift += 7;
    }
}

pub fn writeErrorValue(state: anytype, err: anyerror) anyerror!void {
    const name = @errorName(err);
    try writeUleb128(state, name.len);
    try state.writeBytes(name);
}

pub fn readErrorValue(comptime E: type, state: anytype, out: *E) anyerror!void {
    if (comptime E == anyerror) {
        @compileError("cannot automatically deserialize `anyerror`; use a custom `SERIAL` handler with an explicit error set");
    }
    const info = @typeInfo(E).error_set;
    const names = info.error_names orelse @compileError("cannot automatically deserialize `anyerror`; use a custom `SERIAL` handler with an explicit error set");
    const len = try state.readLengthChecked();
    if (len > 1024) return error.InvalidErrorName;
    var buf: [1024]u8 = undefined;
    try state.readBytes(buf[0..len]);
    const name = buf[0..len];
    inline for (names) |ename| {
        if (std.mem.eql(u8, name, ename)) {
            out.* = @field(E, ename);
            return;
        }
    }
    return error.InvalidErrorName;
}

fn GrowArray(comptime T: type, comptime INLINE_CAP: usize) type {
    return struct {
        const Self = @This();
        inline_buf: [INLINE_CAP]T = undefined,
        len: usize = 0,
        heap: ?[]T = null,
        allocator: ?std.mem.Allocator = null,

        fn init(allocator: ?std.mem.Allocator) Self {
            return .{ .allocator = allocator };
        }

        fn deinit(self: *Self) void {
            if (self.heap) |h| {
                if (self.allocator) |a| a.free(h);
                self.heap = null;
            }
            self.len = 0;
        }

        fn capacity(self: *const Self) usize {
            if (self.heap) |h| return h.len;
            return INLINE_CAP;
        }

        fn allPtr(self: *Self) [*]T {
            if (self.heap) |h| return h.ptr;
            return &self.inline_buf;
        }

        fn items(self: *Self) []T {
            return self.allPtr()[0..self.len];
        }

        fn itemsConst(self: *const Self) []const T {
            if (self.heap) |h| return h[0..self.len];
            return self.inline_buf[0..self.len];
        }

        fn ensureCapacity(self: *Self, need: usize) anyerror!void {
            if (need <= self.capacity()) return;
            const alloc = self.allocator orelse return error.ScratchAllocatorRequired;
            var new_cap: usize = if (self.heap) |h| h.len * 2 else INLINE_CAP * 2;
            if (new_cap == 0) new_cap = 1;
            while (new_cap < need) {
                if (new_cap > std.math.maxInt(usize) / 2) return error.OutOfMemory;
                new_cap *= 2;
            }
            const new_mem = alloc.alloc(T, new_cap) catch return error.OutOfMemory;
            const old_len = self.len;
            if (old_len > 0) {
                @memcpy(new_mem[0..old_len], self.itemsConst());
            }
            if (self.heap) |h| alloc.free(h);
            self.heap = new_mem;
        }

        fn append(self: *Self, item: T) anyerror!void {
            try self.ensureCapacity(self.len + 1);
            const p = self.allPtr();
            p[self.len] = item;
            self.len += 1;
        }

        fn pop(self: *Self) T {
            self.len -= 1;
            return self.allPtr()[self.len];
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

pub fn serializeRoot(comptime DEF: anytype, rw: *DEF.ByteReaderWriter(), value: anytype, options: SerializeOptions) anyerror!void {
    const State = SerStateFor(DEF);
    const info = @typeInfo(@TypeOf(value));
    if (info != .pointer or info.pointer.size != .one) {
        @compileError("serialize expects a pointer to the root value (for example `&value` or `ptr`), got `" ++ @typeName(@TypeOf(value)) ++ "`");
    }
    const RootT = info.pointer.child;
    var state = State.init(rw, options);
    defer state.deinit();
    try state.runRoot(RootT, opaqueValuePtr(value));
}

pub fn deserializeRoot(comptime DDEF: anytype, rw: *DDEF.ByteReaderWriter(), allocator: AllocAdapter(DDEF.ALLOC_SOURCE), passed_alloc: AllocAdapter(DDEF.ALLOC_SOURCE).PassedAlloc, dest: anytype, options: DeserializeOptions) anyerror!void {
    const State = DeserStateFor(DDEF);
    const info = @typeInfo(@TypeOf(dest));
    if (info != .pointer or info.pointer.size != .one) {
        @compileError("deserialize expects a pointer to the destination value (for example `&value`), got `" ++ @typeName(@TypeOf(dest)) ++ "`");
    }
    const RootT = info.pointer.child;
    var state = State.init(rw, allocator, passed_alloc, options);
    state.setupInternalAllocator();
    defer state.deinit();
    state.runRootResult(RootT, @ptrCast(@alignCast(dest))) catch |err| {
        state.rollbackAllocations();
        return err;
    };
}

pub fn SerializerFor(comptime DEF: anytype) type {
    const State = SerStateFor(DEF);
    const RW = DEF.ByteReaderWriter();
    return struct {
        const Self = @This();
        pub const StateType = State;
        state: *State,

        pub fn rw(self: Self) *RW {
            return self.state.rw;
        }
        pub fn byteReaderWriter(self: Self) *RW {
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
            try self.state.runValue(T, opaqueValuePtr(value));
        }

        pub fn writeByte(self: Self, v: u8) anyerror!void {
            try self.state.writeByte(v);
        }
        pub fn writeBytes(self: Self, bytes: []const u8) anyerror!void {
            try self.state.writeBytes(bytes);
        }
        pub fn writeBool(self: Self, v: bool) anyerror!void {
            try writeBoolCanonical(self.state, v);
        }
        pub fn writeInt(self: Self, comptime T: type, v: T) anyerror!void {
            try writeIntCanonical(T, self.state, v);
        }
        pub fn writeU8(self: Self, v: u8) anyerror!void {
            try writeIntCanonical(u8, self.state, v);
        }
        pub fn writeU16(self: Self, v: u16) anyerror!void {
            try writeIntCanonical(u16, self.state, v);
        }
        pub fn writeU32(self: Self, v: u32) anyerror!void {
            try writeIntCanonical(u32, self.state, v);
        }
        pub fn writeU64(self: Self, v: u64) anyerror!void {
            try writeIntCanonical(u64, self.state, v);
        }
        pub fn writeI8(self: Self, v: i8) anyerror!void {
            try writeIntCanonical(i8, self.state, v);
        }
        pub fn writeI16(self: Self, v: i16) anyerror!void {
            try writeIntCanonical(i16, self.state, v);
        }
        pub fn writeI32(self: Self, v: i32) anyerror!void {
            try writeIntCanonical(i32, self.state, v);
        }
        pub fn writeI64(self: Self, v: i64) anyerror!void {
            try writeIntCanonical(i64, self.state, v);
        }
        pub fn writeFloat(self: Self, comptime T: type, v: T) anyerror!void {
            try writeFloatCanonical(T, self.state, v);
        }
        pub fn writeF32(self: Self, v: f32) anyerror!void {
            try writeFloatCanonical(f32, self.state, v);
        }
        pub fn writeF64(self: Self, v: f64) anyerror!void {
            try writeFloatCanonical(f64, self.state, v);
        }
        pub fn writeEnum(self: Self, comptime E: type, v: E) anyerror!void {
            try writeEnumCanonical(E, self.state, v);
        }
        pub fn writeVarint(self: Self, v: u64) anyerror!void {
            try writeUleb128(self.state, @intCast(v));
        }
        pub fn writeLength(self: Self, v: usize) anyerror!void {
            try writeUleb128(self.state, v);
        }
        pub fn writeString(self: Self, s: []const u8) anyerror!void {
            try writeUleb128(self.state, s.len);
            try self.state.writeBytes(s);
        }
        pub fn write_string(self: Self, s: []const u8) anyerror!void {
            try self.writeString(s);
        }
        pub fn write_bool(self: Self, v: bool) anyerror!void {
            try writeBoolCanonical(self.state, v);
        }
        pub fn write_enum(self: Self, comptime E: type, v: E) anyerror!void {
            try writeEnumCanonical(E, self.state, v);
        }
        pub fn write_float(self: Self, comptime T: type, v: T) anyerror!void {
            try writeFloatCanonical(T, self.state, v);
        }
        pub fn write_bytes(self: Self, bytes: []const u8) anyerror!void {
            try self.state.writeBytes(bytes);
        }
        pub fn write_byte(self: Self, v: u8) anyerror!void {
            try self.state.writeByte(v);
        }
        pub fn write_u8(self: Self, v: u8) anyerror!void {
            try writeIntCanonical(u8, self.state, v);
        }
        pub fn write_u16(self: Self, v: u16) anyerror!void {
            try writeIntCanonical(u16, self.state, v);
        }
        pub fn write_u32(self: Self, v: u32) anyerror!void {
            try writeIntCanonical(u32, self.state, v);
        }
        pub fn write_u64(self: Self, v: u64) anyerror!void {
            try writeIntCanonical(u64, self.state, v);
        }
        pub fn write_i8(self: Self, v: i8) anyerror!void {
            try writeIntCanonical(i8, self.state, v);
        }
        pub fn write_i16(self: Self, v: i16) anyerror!void {
            try writeIntCanonical(i16, self.state, v);
        }
        pub fn write_i32(self: Self, v: i32) anyerror!void {
            try writeIntCanonical(i32, self.state, v);
        }
        pub fn write_i64(self: Self, v: i64) anyerror!void {
            try writeIntCanonical(i64, self.state, v);
        }
        pub fn write_f32(self: Self, v: f32) anyerror!void {
            try writeFloatCanonical(f32, self.state, v);
        }
        pub fn write_f64(self: Self, v: f64) anyerror!void {
            try writeFloatCanonical(f64, self.state, v);
        }

        pub fn write_op(self: Self, comptime USAGE: RW.DefWriteOpUsage, comptime ELEM: RW.DefOpElem, comptime QUANT: RW.DefWriteOpQuantity, count: RW.DefWriteOpCountOrVoid(QUANT), comptime LOC: RW.DefOpLocation, offset: RW.DefOpOffset(LOC), comptime ENC: RW.DefOpEncoding, comptime ADV: RW.DefWriteOpAdvance, comptime GROW: RW.DefWriteOpGrow, src: RW.WriteOpSrc(USAGE, ELEM.Type())) anyerror!RW.WriteOpResult(USAGE, ELEM, ENC) {
            return self.rw().write_op(USAGE, ELEM, QUANT, count, LOC, offset, ENC, ADV, GROW, src);
        }
        pub fn writeOp(self: Self, comptime USAGE: RW.DefWriteOpUsage, comptime ELEM: RW.DefOpElem, comptime QUANT: RW.DefWriteOpQuantity, count: RW.DefWriteOpCountOrVoid(QUANT), comptime LOC: RW.DefOpLocation, offset: RW.DefOpOffset(LOC), comptime ENC: RW.DefOpEncoding, comptime ADV: RW.DefWriteOpAdvance, comptime GROW: RW.DefWriteOpGrow, src: RW.WriteOpSrc(USAGE, ELEM.Type())) anyerror!RW.WriteOpResult(USAGE, ELEM, ENC) {
            return self.write_op(USAGE, ELEM, QUANT, count, LOC, offset, ENC, ADV, GROW, src);
        }
        pub fn writeN(self: Self, count: anytype, src: [*]const u8) anyerror!void {
            return self.rw().write_n(count, src);
        }
        pub fn writeUpToN(self: Self, count: anytype, src: [*]const u8) @TypeOf(self.rw().write_up_to_n(count, src)) {
            return self.rw().write_up_to_n(count, src);
        }
        pub fn writeType(self: Self, comptime T: type, comptime ENDIAN: RW.DefEndianAlias, src: *const T) anyerror!void {
            return self.rw().write_type(T, ENDIAN, src);
        }
        pub fn writePos(self: Self) @TypeOf(self.rw().local_write_pos) {
            return self.rw().local_write_pos;
        }
        pub fn readPos(self: Self) @TypeOf(self.rw().local_read_pos) {
            return self.rw().local_read_pos;
        }
        pub fn errInfo(self: Self) ?RW.ErrorInfo {
            return self.rw().err_info;
        }
        pub fn writeSeekAbsolute(self: Self, pos: anytype, comptime CLAMP: RW.DefSeekClamp) @TypeOf(self.rw().seek_write_absolute(pos, CLAMP)) {
            return self.rw().seek_write_absolute(pos, CLAMP);
        }
        pub fn writeSeek(self: Self, comptime ORIGIN: RW.DefSeekOrigin, offset: anytype, comptime CLAMP: RW.DefSeekClamp) @TypeOf(self.rw().seek_write(ORIGIN, offset, CLAMP)) {
            return self.rw().seek_write(ORIGIN, offset, CLAMP);
        }

        pub fn write_int(self: Self, comptime T: type, v: T) anyerror!void {
            try writeIntCanonical(T, self.state, v);
        }
        pub fn write_varint(self: Self, v: u64) anyerror!void {
            try writeUleb128(self.state, @intCast(v));
        }
        pub fn write_length(self: Self, v: usize) anyerror!void {
            try writeUleb128(self.state, v);
        }
        pub fn err_info(self: Self) ?RW.ErrorInfo {
            return self.rw().err_info;
        }
        pub fn write_n(self: Self, count: anytype, src: [*]const u8) anyerror!void {
            return self.rw().write_n(count, src);
        }
        pub fn write_up_to_n(self: Self, count: anytype, src: [*]const u8) @TypeOf(self.rw().write_up_to_n(count, src)) {
            return self.rw().write_up_to_n(count, src);
        }
        pub fn write_type(self: Self, comptime T: type, comptime ENDIAN: RW.DefEndianAlias, src: *const T) anyerror!void {
            return self.rw().write_type(T, ENDIAN, src);
        }
        pub fn write_up_to_n_types(self: Self, comptime T: type, comptime ENDIAN: RW.DefEndianAlias, count: usize, src: [*]const T) @TypeOf(self.rw().write_up_to_n_types(T, ENDIAN, count, src)) {
            return self.rw().write_up_to_n_types(T, ENDIAN, count, src);
        }
        pub fn write_n_types(self: Self, comptime T: type, comptime ENDIAN: RW.DefEndianAlias, count: usize, src: [*]const T) @TypeOf(self.rw().write_n_types(T, ENDIAN, count, src)) {
            return self.rw().write_n_types(T, ENDIAN, count, src);
        }
        pub fn write_type_varint(self: Self, comptime T: type, comptime MODE: RW.DefReadVarintMode, src: *const T) @TypeOf(self.rw().write_type_varint(T, MODE, src)) {
            return self.rw().write_type_varint(T, MODE, src);
        }
        pub fn write_up_to_n_types_varint(self: Self, comptime T: type, comptime MODE: RW.DefReadVarintMode, count: usize, src: [*]const T) anyerror!RW.BytesElements {
            return self.rw().write_up_to_n_types_varint(T, MODE, count, src);
        }
        pub fn write_n_types_varint(self: Self, comptime T: type, comptime MODE: RW.DefReadVarintMode, count: usize, src: [*]const T) anyerror!RW.BytesElements {
            return self.rw().write_n_types_varint(T, MODE, count, src);
        }
        pub fn set_n(self: Self, count: anytype, src: [*]const u8) anyerror!void {
            return self.rw().set_n(count, src);
        }
        pub fn set_type(self: Self, comptime T: type, comptime ENDIAN: RW.DefEndianAlias, src: *const T) anyerror!void {
            return self.rw().set_type(T, ENDIAN, src);
        }
        pub fn set_type_varint(self: Self, comptime T: type, comptime MODE: RW.DefReadVarintMode, src: *const T) @TypeOf(self.rw().set_type_varint(T, MODE, src)) {
            return self.rw().set_type_varint(T, MODE, src);
        }
        pub fn set_up_to_n(self: Self, count: anytype, src: [*]const u8) @TypeOf(self.rw().set_up_to_n(count, src)) {
            return self.rw().set_up_to_n(count, src);
        }
        pub fn set_n_types(self: Self, comptime T: type, comptime ENDIAN: RW.DefEndianAlias, count: usize, src: [*]const T) @TypeOf(self.rw().set_n_types(T, ENDIAN, count, src)) {
            return self.rw().set_n_types(T, ENDIAN, count, src);
        }
        pub fn skip_write_n(self: Self, count: anytype) anyerror!void {
            return self.rw().skip_write_n(count);
        }
        pub fn skip_write_up_to_n(self: Self, count: anytype) @TypeOf(self.rw().skip_write_up_to_n(count)) {
            return self.rw().skip_write_up_to_n(count);
        }
        pub fn skip_write_type(self: Self, comptime T: type) anyerror!void {
            return self.rw().skip_write_type(T);
        }
        pub fn skip_write_type_varint(self: Self, comptime T: type) @TypeOf(self.rw().skip_write_type_varint(T)) {
            return self.rw().skip_write_type_varint(T);
        }
        pub fn sub_write_n(self: Self, count: anytype) @TypeOf(self.rw().sub_write_n(count)) {
            return self.rw().sub_write_n(count);
        }
        pub fn sub_write_up_to_n(self: Self, count: anytype) @TypeOf(self.rw().sub_write_up_to_n(count)) {
            return self.rw().sub_write_up_to_n(count);
        }
        pub fn sub_write_type(self: Self, comptime T: type) @TypeOf(self.rw().sub_write_type(T)) {
            return self.rw().sub_write_type(T);
        }
        pub fn view_write_n(self: Self, count: anytype) @TypeOf(self.rw().view_write_n(count)) {
            return self.rw().view_write_n(count);
        }
        pub fn view_write_up_to_n(self: Self, count: anytype) @TypeOf(self.rw().view_write_up_to_n(count)) {
            return self.rw().view_write_up_to_n(count);
        }
        pub fn view_advance_write_n(self: Self, count: anytype) @TypeOf(self.rw().view_advance_write_n(count)) {
            return self.rw().view_advance_write_n(count);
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

pub fn SerStateFor(comptime DEF: anytype) type {
    const RW = DEF.ByteReaderWriter();
    return struct {
        const Self = @This();
        const Serializer = SerializerFor(DEF);
        const NodeList = GrowArray(SerNode, 64);
        const ExtentList = GrowArray(Extent, 64);
        const FrameStack = GrowArray(Frame, 128);

        rw: *RW,
        options: SerializeOptions,
        nodes: NodeList,
        extents: ExtentList,
        stack: FrameStack,
        next_node_id: usize = 1,
        custom_depth: usize = 0,

        fn init(rw: *RW, options: SerializeOptions) Self {
            return .{
                .rw = rw,
                .options = options,
                .nodes = NodeList.init(options.scratch_allocator orelse options.scratch),
                .extents = ExtentList.init(options.scratch_allocator orelse options.scratch),
                .stack = FrameStack.init(options.scratch_allocator orelse options.scratch),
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

        pub fn writeByte(self: *Self, b: u8) anyerror!void {
            var buf: [1]u8 = .{b};
            try self.rw.write_n(1, &buf);
        }

        pub fn writeBytes(self: *Self, bytes: []const u8) anyerror!void {
            if (bytes.len == 0) return;
            try self.rw.write_n(@intCast(bytes.len), bytes.ptr);
        }

        fn checkDepth(self: *Self) anyerror!void {
            if (self.stack.len + self.custom_depth >= self.options.max_depth) return error.DepthLimitExceeded;
        }

        fn lookupNode(self: *Self, addr: usize) ?usize {
            for (self.nodes.itemsConst()) |n| {
                if (n.addr == addr) return n.id;
            }
            return null;
        }

        fn isInsideExtent(self: *Self, addr: usize) bool {
            for (self.extents.itemsConst()) |e| {
                if (addr >= e.start and addr < e.end) return true;
            }
            return false;
        }

        fn addNode(self: *Self, addr: usize) anyerror!usize {
            if (self.nodes.len >= self.options.max_pointer_nodes) return error.PointerNodeLimitExceeded;
            const id = self.next_node_id;
            try self.nodes.append(.{ .addr = addr, .id = id });
            self.next_node_id += 1;
            return id;
        }

        fn addExtentFor(self: *Self, addr: usize, size: usize) anyerror!void {
            if (size == 0) return;
            const end = std.math.add(usize, addr, size) catch return;
            try self.extents.append(.{ .start = addr, .end = end });
        }

        fn invokeCustomWhole(self: *Self, comptime T: type, ptr: *anyopaque) anyerror!void {
            try self.checkDepth();
            self.custom_depth += 1;
            defer self.custom_depth -= 1;
            const S = @field(T, "SERIAL");
            const p: *const T = @ptrCast(@alignCast(ptr));
            try S.serialize(p, DEF, self.serializer());
        }

        fn invokeCustomField(self: *Self, comptime ParentT: type, comptime FieldT: type, comptime field_name: [:0]const u8, field_ptr: *const FieldT, parent_ptr: *const ParentT) anyerror!void {
            try self.checkDepth();
            self.custom_depth += 1;
            defer self.custom_depth -= 1;
            const F = @field(@field(ParentT, "SERIAL"), "fields");
            const H = @field(F, field_name);
            try H.serialize(field_ptr, parent_ptr, DEF, self.serializer());
        }

        fn pushValue(self: *Self, comptime T: type, ptr: *anyopaque) anyerror!void {
            if (comptime hasCustomWholeSerial(T)) {
                try self.invokeCustomWhole(T, ptr);
                return;
            }
            try self.checkDepth();
            try self.stack.append(.{
                .step = stepFor(T),
                .ptr = ptr,
            });
        }

        fn runValue(self: *Self, comptime T: type, ptr: *anyopaque) anyerror!void {
            const base = self.stack.len;
            try self.pushValue(T, ptr);
            try self.runStack(base);
        }

        fn runStack(self: *Self, base: usize) anyerror!void {
            while (self.stack.len > base) {
                const top_idx = self.stack.len - 1;
                var frame_ptr = &self.stack.items()[top_idx];
                const done = try frame_ptr.step(@ptrCast(self), frame_ptr);
                if (done) {
                    _ = self.stack.pop();
                }
            }
        }

        fn runRoot(self: *Self, comptime RootT: type, root_ptr: *anyopaque) anyerror!void {
            if (self.options.max_pointer_nodes == 0) return error.PointerNodeLimitExceeded;
            try self.nodes.append(.{ .addr = @intFromPtr(root_ptr), .id = 0 });
            try self.addExtentFor(@intFromPtr(root_ptr), @sizeOf(RootT));
            try self.runValue(RootT, root_ptr);
        }

        fn stepFor(comptime T: type) *const fn (state: *anyopaque, frame: *Frame) anyerror!bool {
            return &struct {
                fn step(state_opaque: *anyopaque, frame: *Frame) anyerror!bool {
                    const state: *Self = @ptrCast(@alignCast(state_opaque));
                    return stepImpl(T, state, frame);
                }
            }.step;
        }

        fn constPtr(comptime T: type, frame: *Frame) *const T {
            return @ptrCast(@alignCast(frame.ptr));
        }

        fn mutPtr(comptime T: type, frame: *Frame) *T {
            return @ptrCast(@alignCast(frame.ptr));
        }

        fn stepImpl(comptime T: type, state: *Self, frame: *Frame) anyerror!bool {
            switch (@typeInfo(T)) {
                .void => return true,
                .bool => {
                    const p = constPtr(T, frame);
                    try writeBoolCanonical(state, p.*);
                    return true;
                },
                .int => {
                    const p = constPtr(T, frame);
                    try writeIntCanonical(T, state, p.*);
                    return true;
                },
                .float => {
                    const p = constPtr(T, frame);
                    try writeFloatCanonical(T, state, p.*);
                    return true;
                },
                .@"enum" => {
                    const p = constPtr(T, frame);
                    try writeEnumCanonical(T, state, p.*);
                    return true;
                },
                .optional => |opt| {
                    if (frame.index == 0) {
                        const p = constPtr(T, frame);
                        if (p.*) |*payload| {
                            try state.writeByte(1);
                            frame.index = 1;
                            try state.pushValue(opt.child, @ptrCast(@constCast(payload)));
                            return false;
                        } else {
                            try state.writeByte(0);
                            return true;
                        }
                    }
                    return frame.index == 1;
                },
                .error_union => |eu| {
                    if (frame.index == 0) {
                        const p = constPtr(T, frame);
                        if (p.*) |*payload| {
                            try state.writeByte(0);
                            frame.index = 1;
                            try state.pushValue(eu.payload, @ptrCast(@constCast(payload)));
                            return false;
                        } else |err| {
                            try state.writeByte(1);
                            try writeErrorValue(state, err);
                            return true;
                        }
                    }
                    return frame.index == 1;
                },
                .error_set => {
                    const p = constPtr(T, frame);
                    const err: anyerror = p.*;
                    try writeErrorValue(state, err);
                    return true;
                },
                .array => |arr| {
                    if (frame.index >= arr.len) return true;
                    const p = constPtr(T, frame);
                    const idx = frame.index;
                    frame.index = idx + 1;
                    try state.pushValue(arr.child, @ptrCast(@constCast(&p.*[idx])));
                    return false;
                },
                .vector => |vec| {
                    const p = constPtr(T, frame);
                    const v = p.*;
                    inline for (0..vec.len) |i| {
                        var lane = v[i];
                        try state.runValue(vec.child, @ptrCast(&lane));
                    }
                    return true;
                },
                .@"struct" => |si| {
                    if (si.layout == .@"packed") {
                        const p = constPtr(T, frame);
                        inline for (si.field_names, si.field_attrs) |fname, attr| {
                            if (attr.@"comptime") continue;
                            const fval = @field(p.*, fname);
                            const F = @TypeOf(fval);
                            var tmp: F = fval;
                            try state.runValue(F, @ptrCast(&tmp));
                        }
                        return true;
                    }
                    const plan = comptime structFieldPlan(T);
                    const idx = frame.index;
                    if (idx >= plan.len) return true;
                    const p = constPtr(T, frame);
                    frame.index = idx + 1;
                    inline for (plan, 0..) |fp, i| {
                        if (idx == i) {
                            if (fp.custom) {
                                const field_ptr: *const fp.typ = &@field(p.*, fp.name);
                                try state.invokeCustomField(T, fp.typ, fp.name, field_ptr, p);
                            } else {
                                const field_ptr: *const fp.typ = &@field(p.*, fp.name);
                                try state.pushValue(fp.typ, @ptrCast(@constCast(field_ptr)));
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
                    const p = constPtr(T, frame);
                    const active = std.meta.activeTag(p.*);
                    const active_int = @backingInt(active);
                    // Encode tag value using enum codec.
                    try writeEnumCanonical(tag_type, state, active);
                    inline for (ui.field_names, ui.field_types) |fname, ftype| {
                        const variant_tag = @field(tag_type, fname);
                        if (active_int == @backingInt(variant_tag)) {
                            const field_ptr: *const ftype = &@field(p.*, fname);
                            if (comptime hasCustomFieldHandler(T, fname)) {
                                try state.invokeCustomField(T, ftype, fname, field_ptr, p);
                                return true;
                            }
                            frame.index = 1;
                            try state.pushValue(ftype, @ptrCast(@constCast(field_ptr)));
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
                            const p = constPtr(T, frame);
                            const target = p.*;
                            const addr = @intFromPtr(target);
                            if (state.lookupNode(addr)) |id| {
                                try state.writeByte(SER_BYTE_SEEN);
                                try writeUleb128(state, id);
                                return true;
                            }
                            if (state.isInsideExtent(addr)) return error.InteriorPointerNotSupported;
                            _ = try state.addNode(addr);
                            try state.addExtentFor(addr, @sizeOf(ptr.child));
                            try state.writeByte(SER_BYTE_NEW);
                            frame.index = 1;
                            try state.pushValue(ptr.child, @ptrCast(@constCast(target)));
                            return false;
                        },
                        .slice => {
                            const p = constPtr(T, frame);
                            if (frame.index == 0) {
                                const slice_val = p.*;
                                if (slice_val.len > state.options.max_slice_elements) return error.SliceElementLimitExceeded;
                                try writeUleb128(state, slice_val.len);
                                if (slice_val.len > 0) {
                                    const elem_size = @sizeOf(ptr.child);
                                    if (elem_size > 0) {
                                        const total = std.math.mul(usize, slice_val.len, elem_size) catch return error.SliceElementLimitExceeded;
                                        try state.addExtentFor(@intFromPtr(slice_val.ptr), total);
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
                            try state.pushValue(ptr.child, @ptrCast(@constCast(&slice_val[idx])));
                            return false;
                        },
                        .many => {
                            if (ptr.sentinel_ptr == null) {
                                @compileError("automatic serialization does not support unsized many-pointer type `" ++ @typeName(T) ++ "`; use a slice or define a custom `SERIAL` handler");
                            }
                            const p = constPtr(T, frame);
                            const sentinel = comptime ptr.sentinel().?;
                            if (frame.index == 0 and (frame.flags & 1) == 0) {
                                const mp = p.*;
                                var len: usize = 0;
                                while (len <= state.options.max_slice_elements) : (len += 1) {
                                    if (mp[len] == sentinel) break;
                                } else return error.SliceElementLimitExceeded;
                                if (len > state.options.max_slice_elements) return error.SliceElementLimitExceeded;
                                try writeUleb128(state, len);
                                frame.aux = len;
                                frame.index = 0;
                                frame.flags |= 1;
                            }
                            if ((frame.flags & 1) == 0) return false;
                            if (frame.index >= frame.aux) return true;
                            const idx = frame.index;
                            frame.index = idx + 1;
                            const mp = p.*;
                            try state.pushValue(ptr.child, @ptrCast(@constCast(&mp[idx])));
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

pub fn DeserializerFor(comptime DDEF: anytype) type {
    const State = DeserStateFor(DDEF);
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
        pub fn byteReaderWriter(self: Self) *RW {
            return self.state.rw;
        }
        pub fn reader(self: Self) *RW {
            return self.state.rw;
        }
        pub fn options(self: Self) *const DeserializeOptions {
            return &self.state.options;
        }
        pub fn allocatorAdapter(self: Self) Adapter {
            return self.state.alloc_adapter;
        }
        pub fn passedAlloc(self: Self) Adapter.PassedAlloc {
            return self.state.passed_alloc;
        }
        pub fn deserialize(self: Self, value: anytype) anyerror!void {
            const info = @typeInfo(@TypeOf(value));
            if (info != .pointer or info.pointer.size != .one) {
                @compileError("Deserializer.deserialize expects a pointer to a value, got `" ++ @typeName(@TypeOf(value)) ++ "`");
            }
            const T = info.pointer.child;
            try self.state.runValue(T, @ptrCast(@alignCast(value)));
        }

        pub fn allocRaw(self: Self, comptime align_bytes: usize, byte_len: usize) anyerror![]u8 {
            return self.state.allocTracked(align_bytes, byte_len);
        }
        pub fn allocBytes(self: Self, byte_len: usize) anyerror![]u8 {
            return self.state.allocTracked(1, byte_len);
        }
        pub fn allocTypes(self: Self, comptime T: type, count: usize) anyerror![]T {
            return self.state.allocTypesAligned(T, count, @alignOf(T));
        }
        pub fn allocTypesWithAlign(self: Self, comptime T: type, count: usize, comptime align_bytes: usize) anyerror![]T {
            return self.state.allocTypesAligned(T, count, align_bytes);
        }
        pub fn create(self: Self, comptime T: type) anyerror!*T {
            const align_bytes = comptime @max(@alignOf(T), 1);
            const slice = try self.allocTypesWithAlign(T, 1, align_bytes);
            return &slice[0];
        }
        pub fn freeBytes(self: Self, bytes: []u8) void {
            self.state.freeTracked(@intFromPtr(bytes.ptr), bytes.len * @sizeOf(u8));
        }
        pub fn freeTypes(self: Self, comptime T: type, values: []T) void {
            _ = @sizeOf(T);
            self.state.freeTracked(@intFromPtr(values.ptr), values.len);
        }
        pub fn destroy(self: Self, comptime T: type, ptr: *T) void {
            _ = @sizeOf(T);
            self.state.freeTracked(@intFromPtr(ptr), 1);
        }
        pub fn allocator_adapter(self: Self) Adapter {
            return self.state.alloc_adapter;
        }
        pub fn passed_alloc(self: Self) Adapter.PassedAlloc {
            return self.state.passed_alloc;
        }
        pub fn alloc_bytes(self: Self, byte_len: usize) anyerror![]u8 {
            return self.state.allocTracked(1, byte_len);
        }
        pub fn alloc_types(self: Self, comptime T: type, count: usize) anyerror![]T {
            return self.state.allocTypesAligned(T, count, @alignOf(T));
        }
        pub fn alloc_types_with_align(self: Self, comptime T: type, count: usize, comptime align_bytes: usize) anyerror![]T {
            return self.state.allocTypesAligned(T, count, align_bytes);
        }
        pub fn free_bytes(self: Self, bytes: []u8) void {
            self.state.freeTracked(@intFromPtr(bytes.ptr), bytes.len);
        }
        pub fn free_types(self: Self, comptime T: type, values: []T) void {
            _ = @sizeOf(T);
            self.state.freeTracked(@intFromPtr(values.ptr), values.len);
        }

        pub fn readByte(self: Self) anyerror!u8 {
            return self.state.readByte();
        }
        pub fn readBytes(self: Self, buf: []u8) anyerror!void {
            try self.state.readBytes(buf);
        }
        pub fn readBool(self: Self) anyerror!bool {
            return readBoolCanonical(self.state);
        }
        pub fn readInt(self: Self, comptime T: type) anyerror!T {
            return readIntCanonicalChecked(T, self.state);
        }
        pub fn readU8(self: Self) anyerror!u8 {
            return readIntCanonicalChecked(u8, self.state);
        }
        pub fn readU16(self: Self) anyerror!u16 {
            return readIntCanonicalChecked(u16, self.state);
        }
        pub fn readU32(self: Self) anyerror!u32 {
            return readIntCanonicalChecked(u32, self.state);
        }
        pub fn readU64(self: Self) anyerror!u64 {
            return readIntCanonicalChecked(u64, self.state);
        }
        pub fn readI8(self: Self) anyerror!i8 {
            return readIntCanonicalChecked(i8, self.state);
        }
        pub fn readI16(self: Self) anyerror!i16 {
            return readIntCanonicalChecked(i16, self.state);
        }
        pub fn readI32(self: Self) anyerror!i32 {
            return readIntCanonicalChecked(i32, self.state);
        }
        pub fn readI64(self: Self) anyerror!i64 {
            return readIntCanonicalChecked(i64, self.state);
        }
        pub fn readFloat(self: Self, comptime T: type) anyerror!T {
            return readFloatCanonical(T, self.state);
        }
        pub fn readF32(self: Self) anyerror!f32 {
            return readFloatCanonical(f32, self.state);
        }
        pub fn readF64(self: Self) anyerror!f64 {
            return readFloatCanonical(f64, self.state);
        }
        pub fn readEnum(self: Self, comptime E: type) anyerror!E {
            return readEnumCanonical(E, self.state);
        }
        pub fn readVarint(self: Self) anyerror!u64 {
            return @intCast(try readUleb128(self.state));
        }
        pub fn readLength(self: Self) anyerror!usize {
            return self.state.readLengthChecked();
        }
        pub fn readScalar(self: Self, comptime T: type) anyerror!T {
            switch (@typeInfo(T)) {
                .bool => return readBoolCanonical(self.state),
                .int => return readIntCanonicalChecked(T, self.state),
                .float => return readFloatCanonical(T, self.state),
                .@"enum" => return readEnumCanonical(T, self.state),
                else => @compileError("readScalar does not support type `" ++ @typeName(T) ++ "`"),
            }
        }
        pub fn read_byte(self: Self) anyerror!u8 {
            return self.state.readByte();
        }
        pub fn read_bool(self: Self) anyerror!bool {
            return readBoolCanonical(self.state);
        }
        pub fn read_float(self: Self, comptime T: type) anyerror!T {
            return readFloatCanonical(T, self.state);
        }
        pub fn read_enum(self: Self, comptime E: type) anyerror!E {
            return readEnumCanonical(E, self.state);
        }
        pub fn read_bytes(self: Self, buf: []u8) anyerror!void {
            try self.state.readBytes(buf);
        }
        pub fn read_u8(self: Self) anyerror!u8 {
            return readIntCanonicalChecked(u8, self.state);
        }
        pub fn read_u16(self: Self) anyerror!u16 {
            return readIntCanonicalChecked(u16, self.state);
        }
        pub fn read_u32(self: Self) anyerror!u32 {
            return readIntCanonicalChecked(u32, self.state);
        }
        pub fn read_u64(self: Self) anyerror!u64 {
            return readIntCanonicalChecked(u64, self.state);
        }
        pub fn read_i8(self: Self) anyerror!i8 {
            return readIntCanonicalChecked(i8, self.state);
        }
        pub fn read_i16(self: Self) anyerror!i16 {
            return readIntCanonicalChecked(i16, self.state);
        }
        pub fn read_i32(self: Self) anyerror!i32 {
            return readIntCanonicalChecked(i32, self.state);
        }
        pub fn read_i64(self: Self) anyerror!i64 {
            return readIntCanonicalChecked(i64, self.state);
        }
        pub fn read_f32(self: Self) anyerror!f32 {
            return readFloatCanonical(f32, self.state);
        }
        pub fn read_f64(self: Self) anyerror!f64 {
            return readFloatCanonical(f64, self.state);
        }

        pub fn read_op(self: Self, comptime USAGE: RW.DefReadOpUsage, comptime ELEM: RW.DefOpElem, comptime QUANT: RW.DefReadOpQuantity, count: RW.DefReadOpDelimOrCount(QUANT, ELEM.Type()), comptime LOC: RW.DefOpLocation, offset: RW.DefOpOffset(LOC), comptime ENC: RW.DefOpEncoding, comptime ADV: RW.DefReadOpAdvance, comptime STREAM: RW.DefReadOpStreamIn, dest: RW.ReadOpDest(USAGE, ELEM.Type())) anyerror!RW.ReadOpResult(USAGE, ELEM, ENC) {
            return self.rw().read_op(USAGE, ELEM, QUANT, count, LOC, offset, ENC, ADV, STREAM, dest);
        }
        pub fn readOp(self: Self, comptime USAGE: RW.DefReadOpUsage, comptime ELEM: RW.DefOpElem, comptime QUANT: RW.DefReadOpQuantity, count: RW.DefReadOpDelimOrCount(QUANT, ELEM.Type()), comptime LOC: RW.DefOpLocation, offset: RW.DefOpOffset(LOC), comptime ENC: RW.DefOpEncoding, comptime ADV: RW.DefReadOpAdvance, comptime STREAM: RW.DefReadOpStreamIn, dest: RW.ReadOpDest(USAGE, ELEM.Type())) anyerror!RW.ReadOpResult(USAGE, ELEM, ENC) {
            return self.read_op(USAGE, ELEM, QUANT, count, LOC, offset, ENC, ADV, STREAM, dest);
        }
        pub fn readN(self: Self, count: anytype, dest: [*]u8) anyerror!void {
            return self.rw().read_n(count, dest);
        }
        pub fn readUpToN(self: Self, count: anytype, dest: [*]u8) @TypeOf(self.rw().read_up_to_n(count, dest)) {
            return self.rw().read_up_to_n(count, dest);
        }
        pub fn readType(self: Self, comptime T: type, comptime ENDIAN: RW.DefEndianAlias, dest: *T) anyerror!void {
            return self.rw().read_type(T, ENDIAN, dest);
        }
        pub fn peekN(self: Self, count: anytype, dest: [*]u8) anyerror!void {
            return self.rw().peek_n(count, dest);
        }
        pub fn skipReadN(self: Self, count: anytype) anyerror!void {
            return self.rw().skip_read_n(count);
        }
        pub fn readPos(self: Self) @TypeOf(self.rw().local_read_pos) {
            return self.rw().local_read_pos;
        }
        pub fn writePos(self: Self) @TypeOf(self.rw().local_write_pos) {
            return self.rw().local_write_pos;
        }
        pub fn errInfo(self: Self) ?RW.ErrorInfo {
            return self.rw().err_info;
        }
        pub fn readSeekAbsolute(self: Self, pos: anytype, comptime CLAMP: RW.DefSeekClamp) @TypeOf(self.rw().seek_read_absolute(pos, CLAMP)) {
            return self.rw().seek_read_absolute(pos, CLAMP);
        }
        pub fn readSeek(self: Self, comptime ORIGIN: RW.DefSeekOrigin, offset: anytype, comptime CLAMP: RW.DefSeekClamp) @TypeOf(self.rw().seek_read(ORIGIN, offset, CLAMP)) {
            return self.rw().seek_read(ORIGIN, offset, CLAMP);
        }

        pub fn read_int(self: Self, comptime T: type) anyerror!T {
            return readIntCanonicalChecked(T, self.state);
        }
        pub fn read_varint(self: Self) anyerror!u64 {
            return @intCast(try readUleb128(self.state));
        }
        pub fn read_length(self: Self) anyerror!usize {
            return self.state.readLengthChecked();
        }
        pub fn err_info(self: Self) ?RW.ErrorInfo {
            return self.rw().err_info;
        }
        pub fn pointerNodeCount(self: Self) usize {
            return self.state.nodes.len;
        }
        pub fn pointerNodeAddress(self: Self, id: usize) ?usize {
            if (id < self.state.nodes.len) return @intFromPtr(self.state.nodes.items()[id].ptr);
            return null;
        }
        pub fn read_n(self: Self, count: anytype, dest: [*]u8) anyerror!void {
            return self.rw().read_n(count, dest);
        }
        pub fn read_up_to_n(self: Self, count: anytype, dest: [*]u8) @TypeOf(self.rw().read_up_to_n(count, dest)) {
            return self.rw().read_up_to_n(count, dest);
        }
        pub fn read_type(self: Self, comptime T: type, comptime ENDIAN: RW.DefEndianAlias, dest: *T) anyerror!void {
            return self.rw().read_type(T, ENDIAN, dest);
        }
        pub fn read_up_to_n_types(self: Self, comptime T: type, comptime ENDIAN: RW.DefEndianAlias, count: usize, dest: [*]T) @TypeOf(self.rw().read_up_to_n_types(T, ENDIAN, count, dest)) {
            return self.rw().read_up_to_n_types(T, ENDIAN, count, dest);
        }
        pub fn read_n_types(self: Self, comptime T: type, comptime ENDIAN: RW.DefEndianAlias, count: usize, dest: [*]T) @TypeOf(self.rw().read_n_types(T, ENDIAN, count, dest)) {
            return self.rw().read_n_types(T, ENDIAN, count, dest);
        }
        pub fn read_type_varint(self: Self, comptime T: type, comptime MODE: RW.DefReadVarintMode, dest: *T) @TypeOf(self.rw().read_type_varint(T, MODE, dest)) {
            return self.rw().read_type_varint(T, MODE, dest);
        }
        pub fn peek_n(self: Self, count: anytype, dest: [*]u8) anyerror!void {
            return self.rw().peek_n(count, dest);
        }
        pub fn peek_n_types(self: Self, comptime T: type, comptime ENDIAN: RW.DefEndianAlias, count: usize, dest: [*]T) @TypeOf(self.rw().peek_n_types(T, ENDIAN, count, dest)) {
            return self.rw().peek_n_types(T, ENDIAN, count, dest);
        }
        pub fn skip_read_n(self: Self, count: anytype) anyerror!void {
            return self.rw().skip_read_n(count);
        }
        pub fn skip_read_up_to_n(self: Self, count: anytype) @TypeOf(self.rw().skip_read_up_to_n(count)) {
            return self.rw().skip_read_up_to_n(count);
        }
        pub fn skip_read_type(self: Self, comptime T: type) anyerror!void {
            return self.rw().skip_read_type(T);
        }
        pub fn skip_read_type_varint(self: Self, comptime T: type) @TypeOf(self.rw().skip_read_type_varint(T)) {
            return self.rw().skip_read_type_varint(T);
        }
        pub fn sub_read_n(self: Self, count: anytype) @TypeOf(self.rw().sub_read_n(count)) {
            return self.rw().sub_read_n(count);
        }
        pub fn sub_read_up_to_n(self: Self, count: anytype) @TypeOf(self.rw().sub_read_up_to_n(count)) {
            return self.rw().sub_read_up_to_n(count);
        }
        pub fn sub_read_type(self: Self, comptime T: type) @TypeOf(self.rw().sub_read_type(T)) {
            return self.rw().sub_read_type(T);
        }
        pub fn view_read_n(self: Self, count: anytype) @TypeOf(self.rw().view_read_n(count)) {
            return self.rw().view_read_n(count);
        }
        pub fn view_read_up_to_n(self: Self, count: anytype) @TypeOf(self.rw().view_read_up_to_n(count)) {
            return self.rw().view_read_up_to_n(count);
        }
        pub fn view_advance_read_n(self: Self, count: anytype) @TypeOf(self.rw().view_advance_read_n(count)) {
            return self.rw().view_advance_read_n(count);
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

pub fn DeserStateFor(comptime DDEF: anytype) type {
    const RW = DDEF.ByteReaderWriter();
    const ALLOC = DDEF.ALLOC_SOURCE;
    const Adapter = AllocAdapter(ALLOC);
    return struct {
        const Self = @This();
        const Deserializer = DeserializerFor(DDEF);
        const NodeList = GrowArray(DeserNode, 64);
        const AllocList = GrowArray(AllocRecord, 64);
        const FrameStack = GrowArray(Frame, 128);

        rw: *RW,
        alloc_adapter: Adapter,
        passed_alloc: Adapter.PassedAlloc,
        options: DeserializeOptions,
        nodes: NodeList,
        allocs: AllocList,
        stack: FrameStack,
        next_node_id: usize = 1,
        custom_depth: usize = 0,
        allocated_bytes: usize = 0,
        internal_alloc: ?std.mem.Allocator = null,

        fn init(rw: *RW, adapter: Adapter, passed_alloc: Adapter.PassedAlloc, options: DeserializeOptions) Self {
            return .{
                .rw = rw,
                .alloc_adapter = adapter,
                .passed_alloc = passed_alloc,
                .options = options,
                .nodes = NodeList.init(options.scratch_allocator orelse options.scratch),
                .allocs = AllocList.init(options.scratch_allocator orelse options.scratch),
                .stack = FrameStack.init(options.scratch_allocator orelse options.scratch),
            };
        }

        fn deinit(self: *Self) void {
            self.nodes.deinit();
            self.allocs.deinit();
            self.stack.deinit();
        }

        const InternalVTable = struct {
            fn alloc(ctx: *anyopaque, len: usize, alignment: std.mem.Alignment, ret_addr: usize) ?[*]u8 {
                _ = ret_addr;
                const self: *Self = @ptrCast(@alignCast(ctx));
                return self.alloc_adapter.alloc_raw_native(len, PowerOf2.from_std_align(alignment), self.passed_alloc);
            }
            fn resize(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) bool {
                _ = ret_addr;
                const self: *Self = @ptrCast(@alignCast(ctx));
                return self.alloc_adapter.resize_raw_native(memory, new_len, PowerOf2.from_std_align(alignment), self.passed_alloc);
            }
            fn remap(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, new_len: usize, ret_addr: usize) ?[*]u8 {
                _ = ret_addr;
                const self: *Self = @ptrCast(@alignCast(ctx));
                return self.alloc_adapter.remap_raw_native(memory, new_len, PowerOf2.from_std_align(alignment), self.passed_alloc);
            }
            fn free(ctx: *anyopaque, memory: []u8, alignment: std.mem.Alignment, ret_addr: usize) void {
                _ = ret_addr;
                const self: *Self = @ptrCast(@alignCast(ctx));
                self.alloc_adapter.free_raw_native(memory, PowerOf2.from_std_align(alignment), self.passed_alloc);
            }
            const VTABLE: std.mem.Allocator.VTable = .{
                .alloc = alloc,
                .resize = resize,
                .remap = remap,
                .free = free,
            };
        };

        fn setupInternalAllocator(self: *Self) void {
            if ((self.options.scratch_allocator orelse self.options.scratch) != null) return;
            if (comptime Adapter.ACCEPTS_NATIVE_POINTERS) {
                const iface = std.mem.Allocator{
                    .ptr = @ptrCast(self),
                    .vtable = &InternalVTable.VTABLE,
                };
                self.internal_alloc = iface;
                self.nodes.allocator = iface;
                self.allocs.allocator = iface;
                self.stack.allocator = iface;
            }
        }

        pub fn deserializer(self: *Self) Deserializer {
            return .{ .state = self };
        }

        pub fn readByte(self: *Self) anyerror!u8 {
            var buf: [1]u8 = undefined;
            try self.rw.read_n(1, &buf);
            return buf[0];
        }

        pub fn readBytes(self: *Self, buf: []u8) anyerror!void {
            if (buf.len == 0) return;
            try self.rw.read_n(@intCast(buf.len), buf.ptr);
        }

        pub fn readLengthChecked(self: *Self) anyerror!usize {
            const len = try readUleb128(self);
            if (len > self.options.max_slice_elements) return error.SliceElementLimitExceeded;
            return len;
        }

        fn checkDepth(self: *Self) anyerror!void {
            if (self.stack.len + self.custom_depth >= self.options.max_depth) return error.DepthLimitExceeded;
        }

        fn allocTracked(self: *Self, comptime align_bytes: usize, byte_len: usize) anyerror![]u8 {
            if (byte_len == 0) return @as([]u8, &.{});
            if (byte_len > self.options.max_alloc_bytes) return error.AllocationLimitExceeded;
            if (self.allocated_bytes > self.options.max_alloc_bytes - byte_len) return error.AllocationLimitExceeded;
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

        fn allocTypesAligned(self: *Self, comptime T: type, count: usize, comptime align_bytes: usize) anyerror![]T {
            if (count == 0) return &[_]T{};
            const byte_len = std.math.mul(usize, count, @sizeOf(T)) catch return error.AllocationLimitExceeded;
            const actual_len = if (byte_len == 0) @as(usize, 1) else byte_len;
            const mem = try self.allocTracked(@max(align_bytes, @alignOf(T)), actual_len);
            const ptr: [*]T = @ptrCast(@alignCast(mem.ptr));
            return ptr[0..count];
        }

        fn freeTracked(self: *Self, ptr_addr: usize, len: usize) void {
            _ = len;
            const list = self.allocs.items();
            for (list, 0..) |rec, i| {
                if (@intFromPtr(rec.ptr) == ptr_addr) {
                    const pow2 = PowerOf2.from_std_align(std.mem.Alignment.fromByteUnits(rec.alignment_bytes));
                    self.alloc_adapter.free_raw_native(rec.ptr[0..rec.len], pow2, self.passed_alloc);
                    if (self.allocated_bytes >= rec.len) self.allocated_bytes -= rec.len;
                    var j = i;
                    while (j + 1 < self.allocs.len) : (j += 1) {
                        self.allocs.allPtr()[j] = self.allocs.allPtr()[j + 1];
                    }
                    self.allocs.len -= 1;
                    return;
                }
            }
        }

        fn rollbackAllocations(self: *Self) void {
            var i = self.allocs.len;
            while (i > 0) {
                i -= 1;
                const rec = self.allocs.itemsConst()[i];
                const pow2 = PowerOf2.from_std_align(std.mem.Alignment.fromByteUnits(rec.alignment_bytes));
                self.alloc_adapter.free_raw_native(rec.ptr[0..rec.len], pow2, self.passed_alloc);
            }
            self.allocs.len = 0;
            self.allocated_bytes = 0;
        }

        fn lookupNode(self: *Self, id: usize) ?*DeserNode {
            // Node ids are sequential starting at 0; the node table stores them in order.
            if (id < self.nodes.len) return &self.nodes.items()[id];
            return null;
        }

        fn addNode(self: *Self, ptr: *anyopaque, tok: u64, alignment_bytes: usize, byte_len: usize) anyerror!usize {
            if (self.nodes.len >= self.options.max_pointer_nodes) return error.PointerNodeLimitExceeded;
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

        fn invokeCustomWhole(self: *Self, comptime T: type, ptr: *anyopaque) anyerror!void {
            try self.checkDepth();
            self.custom_depth += 1;
            defer self.custom_depth -= 1;
            const S = @field(T, "SERIAL");
            const p: *T = @ptrCast(@alignCast(ptr));
            try S.deserialize(p, DDEF, self.deserializer());
        }

        fn invokeCustomField(self: *Self, comptime ParentT: type, comptime FieldT: type, comptime field_name: [:0]const u8, field_ptr: *FieldT, parent_ptr: *ParentT) anyerror!void {
            try self.checkDepth();
            self.custom_depth += 1;
            defer self.custom_depth -= 1;
            const F = @field(@field(ParentT, "SERIAL"), "fields");
            const H = @field(F, field_name);
            try H.deserialize(field_ptr, parent_ptr, DDEF, self.deserializer());
        }

        fn pushValue(self: *Self, comptime T: type, ptr: *anyopaque) anyerror!void {
            if (comptime hasCustomWholeSerial(T)) {
                try self.invokeCustomWhole(T, ptr);
                return;
            }
            try self.checkDepth();
            try self.stack.append(.{
                .step = stepFor(T),
                .ptr = ptr,
            });
        }

        fn runValue(self: *Self, comptime T: type, ptr: *anyopaque) anyerror!void {
            const base = self.stack.len;
            try self.pushValue(T, ptr);
            try self.runStack(base);
        }

        fn runStack(self: *Self, base: usize) anyerror!void {
            while (self.stack.len > base) {
                const top_idx = self.stack.len - 1;
                var frame_ptr = &self.stack.items()[top_idx];
                const done = try frame_ptr.step(@ptrCast(self), frame_ptr);
                if (done) {
                    _ = self.stack.pop();
                }
            }
        }

        fn runRootResult(self: *Self, comptime RootT: type, root_ptr: *anyopaque) anyerror!void {
            if (self.options.max_pointer_nodes == 0) return error.PointerNodeLimitExceeded;
            const align_bytes = comptime @alignOf(RootT);
            try self.nodes.append(.{
                .ptr = root_ptr,
                .type_token = comptime typeToken(RootT),
                .alignment_bytes = align_bytes,
                .byte_len = @sizeOf(RootT),
            });
            try self.runValue(RootT, root_ptr);
        }

        fn stepFor(comptime T: type) *const fn (state: *anyopaque, frame: *Frame) anyerror!bool {
            return &struct {
                fn step(state_opaque: *anyopaque, frame: *Frame) anyerror!bool {
                    const state: *Self = @ptrCast(@alignCast(state_opaque));
                    return stepImpl(T, state, frame);
                }
            }.step;
        }

        fn ptrMut(comptime T: type, frame: *Frame) *T {
            return @ptrCast(@alignCast(frame.ptr));
        }

        fn ptrConst(comptime T: type, frame: *Frame) *const T {
            return @ptrCast(@alignCast(frame.ptr));
        }

        fn currentSlicePtr(comptime SliceT: type, frame: *Frame) [*]SliceChild(SliceT) {
            const sp = ptrMut(SliceT, frame);
            return @ptrCast(@constCast(sp.*.ptr));
        }

        fn stepImpl(comptime T: type, state: *Self, frame: *Frame) anyerror!bool {
            switch (@typeInfo(T)) {
                .void => return true,
                .bool => {
                    const p = ptrMut(T, frame);
                    p.* = try readBoolCanonical(state);
                    return true;
                },
                .int => {
                    const p = ptrMut(T, frame);
                    p.* = try readIntCanonicalChecked(T, state);
                    return true;
                },
                .float => {
                    const p = ptrMut(T, frame);
                    p.* = try readFloatCanonical(T, state);
                    return true;
                },
                .@"enum" => {
                    const p = ptrMut(T, frame);
                    p.* = try readEnumCanonical(T, state);
                    return true;
                },
                .optional => |opt| {
                    if (frame.index == 0) {
                        const b = try state.readByte();
                        if (b == 0) {
                            const p = ptrMut(T, frame);
                            p.* = null;
                            return true;
                        }
                        if (b != 1) return error.InvalidOptionalByte;
                        const p = ptrMut(T, frame);
                        p.* = @as(opt.child, undefined);
                        frame.index = 1;
                        if (p.*) |*payload| {
                            try state.pushValue(opt.child, @ptrCast(payload));
                        } else unreachable;
                        return false;
                    }
                    return frame.index == 1;
                },
                .error_union => |eu| {
                    if (frame.index == 0) {
                        const tag = try state.readByte();
                        const p = ptrMut(T, frame);
                        if (tag == 0) {
                            p.* = @as(eu.payload, undefined);
                            frame.index = 1;
                            if (p.*) |*payload| {
                                try state.pushValue(eu.payload, @ptrCast(payload));
                            } else |_| unreachable;
                            return false;
                        }
                        if (tag != 1) return error.InvalidErrorUnionTag;
                        var err_val: eu.error_set = undefined;
                        try readErrorValue(eu.error_set, state, &err_val);
                        p.* = err_val;
                        return true;
                    }
                    return frame.index == 1;
                },
                .error_set => {
                    const p = ptrMut(T, frame);
                    var err_val: T = undefined;
                    try readErrorValue(T, state, &err_val);
                    p.* = err_val;
                    return true;
                },
                .array => |arr| {
                    if (frame.index < arr.len) {
                        const p = ptrMut(T, frame);
                        const idx = frame.index;
                        frame.index = idx + 1;
                        try state.pushValue(arr.child, @ptrCast(&p.*[idx]));
                        return false;
                    }
                    if (arr.sentinel_ptr != null) {
                        const sentinel = comptime arr.sentinel().?;
                        const p = ptrMut(T, frame);
                        const full: *[arr.len + 1]arr.child = @ptrCast(@alignCast(p));
                        full[arr.len] = sentinel;
                    }
                    return true;
                },
                .vector => |vec| {
                    const p = ptrMut(T, frame);
                    var v = p.*;
                    inline for (0..vec.len) |i| {
                        var lane: vec.child = undefined;
                        try state.runValue(vec.child, @ptrCast(&lane));
                        v[i] = lane;
                    }
                    p.* = v;
                    return true;
                },
                .@"struct" => |si| {
                    if (si.layout == .@"packed") {
                        const p = ptrMut(T, frame);
                        inline for (si.field_names, si.field_types, si.field_attrs) |fname, ftype, attr| {
                            if (attr.@"comptime") continue;
                            var tmp: ftype = undefined;
                            try state.runValue(ftype, @ptrCast(&tmp));
                            @field(p.*, fname) = tmp;
                        }
                        return true;
                    }
                    const plan = comptime structFieldPlan(T);
                    const idx = frame.index;
                    if (idx >= plan.len) return true;
                    const p = ptrMut(T, frame);
                    frame.index = idx + 1;
                    inline for (plan, 0..) |fp, i| {
                        if (idx == i) {
                            const field_ptr: *fp.typ = &@field(p.*, fp.name);
                            if (fp.custom) {
                                try state.invokeCustomField(T, fp.typ, fp.name, field_ptr, p);
                            } else {
                                try state.pushValue(fp.typ, @ptrCast(field_ptr));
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
                    const tag_val = try readEnumCanonical(tag_type, state);
                    const tag_int = @backingInt(tag_val);
                    const p = ptrMut(T, frame);
                    inline for (ui.field_names, ui.field_types) |fname, ftype| {
                        const variant_tag = @field(tag_type, fname);
                        if (tag_int == @backingInt(variant_tag)) {
                            p.* = @unionInit(T, fname, undefined);
                            const field_ptr: *ftype = &@field(p.*, fname);
                            if (comptime hasCustomFieldHandler(T, fname)) {
                                try state.invokeCustomField(T, ftype, fname, field_ptr, p);
                                return true;
                            }
                            frame.index = 1;
                            try state.pushValue(ftype, @ptrCast(field_ptr));
                            return false;
                        }
                    }
                    return error.InvalidUnionTag;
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
                            const p = ptrMut(T, frame);
                            const marker = try state.readByte();
                            if (marker == SER_BYTE_SEEN) {
                                const id = try readUleb128(state);
                                if (id >= state.nodes.len) return error.InvalidPointerId;
                                const node = &state.nodes.items()[id];
                                if (node.type_token != comptime typeToken(ptr.child)) return error.PointerTypeMismatch;
                                if (requested_align_bytes > node.alignment_bytes) return error.PointerAlignmentMismatch;
                                const typed: *ptr.child = @ptrCast(@alignCast(node.ptr));
                                p.* = @ptrCast(@alignCast(typed));
                                return true;
                            }
                            if (marker != SER_BYTE_NEW) return error.InvalidPointerMarker;
                            const byte_len = if (@sizeOf(ptr.child) == 0) 1 else @sizeOf(ptr.child);
                            const mem = try state.allocTracked(alloc_align_bytes, byte_len);
                            const alloc_ptr: *ptr.child = @ptrCast(@alignCast(mem.ptr));
                            _ = try state.addNode(@ptrCast(alloc_ptr), comptime typeToken(ptr.child), alloc_align_bytes, byte_len);
                            p.* = @ptrCast(@alignCast(alloc_ptr));
                            frame.index = 1;
                            try state.pushValue(ptr.child, @ptrCast(alloc_ptr));
                            return false;
                        },
                        .slice => {
                            const p = ptrMut(T, frame);
                            if (frame.index == 0 and (frame.flags & 1) == 0) {
                                const len = try state.readLengthChecked();
                                const elem_align = comptime ptr.attrs.@"align" orelse @alignOf(ptr.child);
                                const is_sentinel = ptr.sentinel_ptr != null;
                                const prefix_len = if (is_sentinel) (std.math.add(usize, len, 1) catch return error.AllocationLimitExceeded) else len;
                                const suffix = if (ptr.sentinel_ptr != null) ptr.sentinel().? else undefined;
                                if (prefix_len == 0) {
                                    p.* = @as(T, &.{});
                                } else {
                                    const byte_len = std.math.mul(usize, prefix_len, @sizeOf(ptr.child)) catch return error.AllocationLimitExceeded;
                                    const mem = try state.allocTracked(@max(elem_align, @alignOf(ptr.child)), if (byte_len == 0) 1 else byte_len);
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
                                    const raw = currentSlicePtr(T, frame);
                                    raw[frame.aux] = comptime ptr.sentinel().?;
                                }
                                return true;
                            }
                            const idx = frame.index;
                            frame.index = idx + 1;
                            const raw = currentSlicePtr(T, frame);
                            try state.pushValue(ptr.child, @ptrCast(&raw[idx]));
                            return false;
                        },
                        .many => {
                            if (ptr.sentinel_ptr == null) {
                                @compileError("automatic deserialization does not support unsized many-pointer type `" ++ @typeName(T) ++ "`; use a slice or define a custom `SERIAL` handler");
                            }
                            const p = ptrMut(T, frame);
                            if (frame.index == 0 and (frame.flags & 1) == 0) {
                                const len = try state.readLengthChecked();
                                const elem_align = comptime ptr.attrs.@"align" orelse @alignOf(ptr.child);
                                const prefix_len = std.math.add(usize, len, 1) catch return error.AllocationLimitExceeded;
                                const suffix = comptime ptr.sentinel().?;
                                const byte_len = std.math.mul(usize, prefix_len, @sizeOf(ptr.child)) catch return error.AllocationLimitExceeded;
                                const mem = try state.allocTracked(@max(elem_align, @alignOf(ptr.child)), if (byte_len == 0) 1 else byte_len);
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
                            try state.pushValue(ptr.child, @ptrCast(&mutable_base[idx]));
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
