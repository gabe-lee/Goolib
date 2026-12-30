const std = @import("std");
const Root = @import("./_root.zig");
const BRW = @import("./ListSlice_ByteReaderWriter.zig");
const ByteReaderWriter = BRW.ByteReaderWriter;
const AllocSource = Root.Allocator.AllocSource;
const AllocAdapter = Root.Allocator.AllocatorAdapter;
const ListNotAllocatedAdvanced = Root.ListSlice.ListNotAllocatedAdvanced;
const PowerOf2 = Root.Math.PowerOf2;

const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_WRITER_FIXED, .FORCE_STRICT_READS = true });

const NoTempSource = AllocSource.never_allocates();
const NoTempAdapter = AllocAdapter(NoTempSource);

fn TestBuf(comptime CAP: usize) type {
    return struct {
        buf: [CAP]u8 = undefined,
        list: L = undefined,
        rw: RW = undefined,

        fn init(self: *@This()) void {
            self.list = L.from_slice_set_empty(self.buf[0..]);
            self.rw = RW.init(&self.list, {}, {}, .{});
        }
        fn bytes(self: *@This()) []const u8 {
            return self.list.zig_slice(0, self.list.get_len());
        }
    };
}

fn deserAdapter() AllocAdapter(AllocSource.passed_allocator_interface()) {
    return AllocAdapter(AllocSource.passed_allocator_interface()).new({});
}

const CustomWhole = struct {
    x: u16,
    y: u16,
    hidden: u32,
    pub const SERIAL = struct {
        pub fn serialize(self: *const CustomWhole, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
            const sum = self.x + self.y;
            _ = try ser.write_type(u16, .LITTLE_ENDIAN, &sum);
        }
        pub fn deserialize(self: *CustomWhole, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
            var sum: u16 = undefined;
            _ = try de.read_type(u16, .LITTLE_ENDIAN, &sum);
            self.x = sum;
            self.y = 0;
            self.hidden = 99;
        }
    };
};

const CustomFieldParent = struct {
    auto_a: u8,
    manual_b: u16,
    pub const SERIAL = struct {
        pub const fields = struct {
            pub const manual_b = struct {
                pub fn serialize(self: *const u16, parent: *const CustomFieldParent, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
                    _ = parent;
                    const value = self.* + 1;
                    _ = try ser.write_type(u16, .LITTLE_ENDIAN, &value);
                }
                pub fn deserialize(self: *u16, parent: *CustomFieldParent, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
                    _ = parent;
                    var value: u16 = undefined;
                    _ = try de.read_type(u16, .LITTLE_ENDIAN, &value);
                    self.* = value - 1;
                }
            };
        };
    };
};

test "Serializer -> primitives and canonical bytes" {
    var t = TestBuf(256){};
    t.init();
    const value = struct {
        a: u16 = 0x1234,
        b: i8 = -2,
        c: bool = true,
        f: f32 = -0.0,
        s: []const u8 = "hi",
    }{};
    try t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    const expected = [_]u8{
        0x34, 0x12,
        0xFE, 0x01,
        0x00, 0x00,
        0x00, 0x80,
        0x02, 'h',
        'i',
    };
    try std.testing.expectEqualSlices(u8, &expected, t.bytes());

    var decoded: @TypeOf(value) = undefined;
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    var reader = RW.init(&t.list, {}, {}, .{});
    reader.local_write_pos = 0;
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(value.a, decoded.a);
    try std.testing.expectEqual(value.b, decoded.b);
    try std.testing.expectEqual(value.c, decoded.c);
    try std.testing.expectEqual(@as(u32, @bitCast(value.f)), @as(u32, @bitCast(decoded.f)));
    try std.testing.expectEqualStrings("hi", decoded.s);
}

test "Serializer -> auto aggregates and enums" {
    const E = enum(u8) { A = 1, B = 7 };
    const U = union(E) { A: u16, B: void };
    const S = struct {
        e: E,
        u: U,
        arr: [3]u16,
        opt: ?u8,
        vu: union(enum) { none: void, num: i32 },
        vec: @Vector(3, i16),
    };
    const value = S{
        .e = .B,
        .u = .{ .A = 0xBEEF },
        .arr = .{ 1, 2, 3 },
        .opt = 9,
        .vu = .{ .num = -5 },
        .vec = .{ 1, -2, 3 },
    };
    var t = TestBuf(512){};
    t.init();
    try t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    var decoded: S = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    reader.local_write_pos = 0;
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u8, 7), @backingInt(decoded.e));
    try std.testing.expectEqual(@as(u16, 0xBEEF), decoded.u.A);
    try std.testing.expectEqualSlices(u16, &value.arr, &decoded.arr);
    try std.testing.expectEqual(@as(?u8, 9), decoded.opt);
    try std.testing.expectEqual(@as(i32, -5), decoded.vu.num);
    try std.testing.expectEqual(value.vec, decoded.vec);
}

test "Serializer -> pointers, cycles, sharing, interior error" {
    const Node = struct {
        val: u32,
        next: ?*@This(),
    };
    var root = Node{ .val = 1, .next = null };
    var child = Node{ .val = 2, .next = &root };
    root.next = &child;

    var t = TestBuf(512){};
    t.init();
    try t.rw.serialize(&root, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    var decoded = Node{ .val = 0, .next = null };
    var reader = RW.init(&t.list, {}, {}, .{});
    reader.local_write_pos = 0;
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u32, 1), decoded.val);
    const c = decoded.next.?;
    try std.testing.expectEqual(@as(u32, 2), c.val);
    try std.testing.expectEqual(&decoded, c.next.?);

    // Shared DAG/alias preservation.
    const Shared = struct { a: *const u32, b: *const u32 };
    var num: u32 = 123;
    const shared = Shared{ .a = &num, .b = &num };
    var t2 = TestBuf(256){};
    t2.init();
    try t2.rw.serialize(&shared, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena2 = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena2.deinit();
    var dec_shared: Shared = undefined;
    var r2 = RW.init(&t2.list, {}, {}, .{});
    r2.local_write_pos = 0;
    try r2.deserialize(&dec_shared, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena2.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(dec_shared.a, dec_shared.b);
    try std.testing.expectEqual(@as(u32, 123), dec_shared.a.*);

    // Interior pointer must fail.
    const WithArr = struct { arr: [4]u8, ptr: *const u8 };
    var wa = WithArr{ .arr = .{ 1, 2, 3, 4 }, .ptr = undefined };
    wa.ptr = &wa.arr[2];
    var t3 = TestBuf(256){};
    t3.init();
    try std.testing.expectError(error.SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED, t3.rw.serialize(&wa, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {}));
}

test "Serializer -> custom SERIAL whole type and fields" {
    const value = CustomWhole{ .x = 4, .y = 5, .hidden = 7 };
    var t = TestBuf(128){};
    t.init();
    try t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &[_]u8{ 9, 0 }, t.bytes());
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    var decoded: CustomWhole = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    reader.local_write_pos = 0;
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u16, 9), decoded.x);
    try std.testing.expectEqual(@as(u32, 99), decoded.hidden);

    const field_value = CustomFieldParent{ .auto_a = 0xAB, .manual_b = 0x0102 };
    var tf = TestBuf(128){};
    tf.init();
    try tf.rw.serialize(&field_value, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    // auto_a first, then custom manual_b (+1 -> 0x0103) little endian.
    try std.testing.expectEqualSlices(u8, &[_]u8{ 0xAB, 0x03, 0x01 }, tf.bytes());
    var decoded_field: CustomFieldParent = undefined;
    var rf = RW.init(&tf.list, {}, {}, .{});
    rf.local_write_pos = 0;
    try rf.deserialize(&decoded_field, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u8, 0xAB), decoded_field.auto_a);
    try std.testing.expectEqual(@as(u16, 0x0102), decoded_field.manual_b);
}

test "Serializer -> error handling and limits" {
    var t = TestBuf(128){};
    t.init();
    const S = struct { a: []const u8 };
    const val = S{ .a = "abc" };
    try t.rw.serialize(&val, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    // Single byte invalid bool test via manual data.
    var t2 = TestBuf(8){};
    t2.init();
    var list2 = L.from_slice_set_empty(t2.buf[0..]);
    list2.append_one_assume_cap(2);
    var r2 = RW.init(&list2, {}, {}, .{});
    var b: bool = false;
    try std.testing.expectError(error.BYTE_READER_INVALID_BOOL_VALUE, r2.deserialize(&b, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));

    // Max depth limit on nested optional chain.
    var t3 = TestBuf(128){};
    t3.init();
    var x: ?u8 = 1;
    try std.testing.expectError(error.SERIALIZER_DEPTH_LIMIT_EXCEEDED, t3.rw.serialize(&x, .{ .PLAIN = {} }, {}, .{ .max_depth = 1 }, NoTempSource, NoTempAdapter{}, {}));
}

const TestErr = error{ Foo, Bar };
const TestEnum = enum(u8) { Alpha = 2, Beta = 9 };
const TestUnion = union(enum) { none: void, num: i32, tagged: TestEnum };

const PackedS = packed struct { a: u3, b: i5, c: bool };
const ExternS = extern struct { a: u8, b: u32 };
const CompS = struct {
    comptime only_type: u8 = 3,
    a: u8,
    _pad: // regular struct padding; positional fields only
    u16,
};

test "Serializer -> non-byte ints, floats, bool, enum, optional, errors" {
    var t = TestBuf(1024){};
    t.init();
    const S = struct {
        u3v: u3 = 5,
        i5v: i5 = -7,
        f16v: f16 = std.math.inf(f16),
        f64v: f64 = -0.0,
        f80v: f80 = 1.5,
        boolv: bool = false,
        enumv: TestEnum = .Beta,
        optv: ?u16 = null,
        errv: TestErr!u16 = 55,
        err2: TestErr!u16 = error.Bar,
    };
    const val = S{};
    try t.rw.serialize(&val, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec: S = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    reader.local_write_pos = 0;
    try reader.deserialize(&dec, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(val.u3v, dec.u3v);
    try std.testing.expectEqual(val.i5v, dec.i5v);
    try std.testing.expectEqual(@as(u16, @bitCast(val.f16v)), @as(u16, @bitCast(dec.f16v)));
    try std.testing.expectEqual(@as(u64, @bitCast(val.f64v)), @as(u64, @bitCast(dec.f64v)));
    try std.testing.expectEqual(@as(u80, @bitCast(val.f80v)), @as(u80, @bitCast(dec.f80v)));
    try std.testing.expectEqual(val.boolv, dec.boolv);
    try std.testing.expectEqual(val.enumv, dec.enumv);
    try std.testing.expectEqual(@as(?u16, null), dec.optv);
    try std.testing.expectEqual(@as(u16, 55), dec.errv);
    try std.testing.expectEqual(TestErr.Bar, dec.err2);

    // NaN payload preservation.
    const nan_bits: u32 = 0x7fc12345;
    const nan_val: f32 = @bitCast(nan_bits);
    var tn = TestBuf(32){};
    tn.init();
    try tn.rw.serialize(&nan_val, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var got_nan: f32 = 0;
    var rn = RW.init(&tn.list, {}, {}, .{});
    rn.local_write_pos = 0;
    try rn.deserialize(&got_nan, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(nan_bits, @as(u32, @bitCast(got_nan)));

    // Non-canonical u3 high bits rejected.
    var tbad = TestBuf(8){};
    tbad.init();
    var list_bad = L.from_slice_set_empty(tbad.buf[0..]);
    list_bad.append_one_assume_cap(0xFF);
    var rbad = RW.init(&list_bad, {}, {}, .{});
    var u3out: u3 = 0;
    try std.testing.expectError(error.BYTE_READER_NON_CANONICAL_PADDING_BITS, rbad.deserialize(&u3out, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));

    // Invalid bool, optional, enum bytes.
    inline for (.{
        .{ bool, @as(u8, 2), "BYTE_READER_INVALID_BOOL_VALUE" },
        .{ ?u8, @as(u8, 2), "SERIALIZER_INVALID_OPTIONAL_BYTE" },
        .{ TestEnum, @as(u8, 3), "BYTE_READER_INVALID_ENUM_VALUE" },
    }) |case| {
        _ = case[2];
        var tb = TestBuf(8){};
        tb.init();
        var lb = L.from_slice_set_empty(tb.buf[0..]);
        lb.append_one_assume_cap(case[1]);
        var rb = RW.init(&lb, {}, {}, .{});
        var out: case[0] = undefined;
        const res = rb.deserialize(&out, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
        try std.testing.expect(std.meta.isError(res));
    }
}

test "Serializer -> packed, extern, tuple, sentinel arrays/slices/many pointers" {
    var t = TestBuf(512){};
    t.init();
    const ps = PackedS{ .a = 5, .b = -3, .c = true };
    try t.rw.serialize(&ps, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var r = RW.init(&t.list, {}, {}, .{});
    var dec_ps: PackedS = undefined;
    try r.deserialize(&dec_ps, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(ps.a, dec_ps.a);
    try std.testing.expectEqual(ps.b, dec_ps.b);
    try std.testing.expectEqual(ps.c, dec_ps.c);

    var t2 = TestBuf(512){};
    t2.init();
    const es = ExternS{ .a = 0x12, .b = 0x3456789A };
    try t2.rw.serialize(&es, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var r2 = RW.init(&t2.list, {}, {}, .{});
    var dec_es: ExternS = undefined;
    try r2.deserialize(&dec_es, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(es.a, dec_es.a);
    try std.testing.expectEqual(es.b, dec_es.b);

    const tup = .{ @as(u8, 1), @as(u16, 2), @as(i32, -3) };
    var t3 = TestBuf(512){};
    t3.init();
    try t3.rw.serialize(&tup, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var r3 = RW.init(&t3.list, {}, {}, .{});
    var dec_tup: @TypeOf(tup) = undefined;
    try r3.deserialize(&dec_tup, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(tup[0], dec_tup[0]);
    try std.testing.expectEqual(tup[1], dec_tup[1]);
    try std.testing.expectEqual(tup[2], dec_tup[2]);

    const Sent = struct {
        arr: [3:0]u8,
        slice: [:0]const u8,
        many: [*:0]const u8,
        empty: []const u8,
        empty_mut: []u8,
    };
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const many_buf = [_:0]u8{ 'x', 'y' };
    const mut_empty: []u8 = &.{};
    const sent = Sent{
        .arr = .{ 1, 2, 3 },
        .slice = "abc",
        .many = &many_buf,
        .empty = "",
        .empty_mut = mut_empty,
    };
    var t4 = TestBuf(512){};
    t4.init();
    try t4.rw.serialize(&sent, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var r4 = RW.init(&t4.list, {}, {}, .{});
    var dec: Sent = undefined;
    try r4.deserialize(&dec, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &sent.arr, &dec.arr);
    try std.testing.expectEqualStrings("abc", dec.slice);
    try std.testing.expectEqual(@as(u8, 0), dec.slice[dec.slice.len]);
    try std.testing.expectEqualStrings("xy", dec.many[0..2]);
    try std.testing.expectEqual(@as(u8, 0), dec.many[2]);
    try std.testing.expectEqual(@as(usize, 0), dec.empty.len);
    try std.testing.expectEqual(@as(usize, 0), dec.empty_mut.len);
}

const RecTree = struct { v: u8, children: []RecTree };

test "Serializer -> error sets, unions, custom union field, error union invalid" {
    var t = TestBuf(256){};
    t.init();
    const err_val: TestErr = error.Foo;
    try t.rw.serialize(&err_val, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &[_]u8{ 3, 'F', 'o', 'o' }, t.bytes());
    var r = RW.init(&t.list, {}, {}, .{});
    var dec_err: TestErr = error.Bar;
    try r.deserialize(&dec_err, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(TestErr.Foo, dec_err);

    var t2 = TestBuf(256){};
    t2.init();
    const uval = TestUnion{ .tagged = .Beta };
    try t2.rw.serialize(&uval, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var r2 = RW.init(&t2.list, {}, {}, .{});
    var dec_u: TestUnion = undefined;
    try r2.deserialize(&dec_u, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(TestEnum.Beta, dec_u.tagged);

    // Error union invalid tag byte.
    var t3 = TestBuf(8){};
    t3.init();
    var l3 = L.from_slice_set_empty(t3.buf[0..]);
    l3.append_one_assume_cap(2);
    var r3 = RW.init(&l3, {}, {}, .{});
    var eu_out: TestErr!u8 = undefined;
    try std.testing.expectError(error.SERIALIZER_INVALID_ERROR_UNION_TAG, r3.deserialize(&eu_out, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));

    // Unknown error name.
    var t4 = TestBuf(16){};
    t4.init();
    var l4 = L.from_slice_set_empty(t4.buf[0..]);
    l4.append_one_assume_cap(3);
    for ("Baz") |b| l4.append_one_assume_cap(b);
    var r4 = RW.init(&l4, {}, {}, .{});
    var e4: TestErr = error.Bar;
    try std.testing.expectError(error.SERIALIZER_INVALID_ERROR_NAME, r4.deserialize(&e4, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));
}

test "Serializer -> pointer validation, alignment, rollback, limits, deep stack" {
    const Node = struct {
        val: u32,
        next: ?*@This(),
    };
    // Aligned pointer round trip.
    var aligned_val: u32 align(32) = 77;
    const AP = *align(32) u32;
    var ap: AP = &aligned_val;
    var ta = TestBuf(128){};
    ta.init();
    try ta.rw.serialize(&ap, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec_ap: AP = undefined;
    var ra = RW.init(&ta.list, {}, {}, .{});
    try ra.deserialize(&dec_ap, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u32, 77), dec_ap.*);
    try std.testing.expectEqual(@as(usize, 0), @intFromPtr(dec_ap) % 32);

    // Crafted SEEN id out of range and pointer marker.
    inline for (.{ [_]u8{ 0, 5 }, [_]u8{9} }) |wire| {
        var tb = TestBuf(8){};
        tb.init();
        var lb = L.from_slice_set_empty(tb.buf[0..]);
        for (wire) |b| lb.append_one_assume_cap(b);
        var rb = RW.init(&lb, {}, {}, .{});
        var p_out: *u32 = undefined;
        try std.testing.expectError(if (wire.len == 2) error.SERIALIZER_INVALID_POINTER_ID else error.SERIALIZER_INVALID_POINTER_MARKER, rb.deserialize(&p_out, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));
    }

    // Type mismatch on a crafted SEEN id referring to a different pointer type. The serializer
    // itself rejects this unsafe address-only alias before producing an invalid graph.
    const AliasMismatch = struct { a: *u32, b: *u64 };
    var tbad = TestBuf(128){};
    tbad.init();
    const alias_wire = [_]u8{ 1, 4, 3, 2, 1, 0, 1 };
    for (alias_wire) |b| tbad.list.append_one_assume_cap(b);
    var rbad = RW.init(&tbad.list, {}, {}, .{});
    var dec_am: AliasMismatch = undefined;
    try std.testing.expectError(error.SERIALIZER_POINTER_TYPE_MISMATCH, rbad.deserialize(&dec_am, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));

    // Rollback on max allocation bytes exceeded leaves no leaks.
    const Data = struct { a: *u32, b: []u32 };
    var n1: u32 = 5;
    var arr_vals = [_]u32{ 1, 2, 3 };
    var data = Data{ .a = &n1, .b = arr_vals[0..] };
    var tr = TestBuf(256){};
    tr.init();
    try tr.rw.serialize(&data, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var rr = RW.init(&tr.list, {}, {}, .{});
    var dec_data: Data = undefined;
    try std.testing.expectError(error.SERIALIZER_ALLOCATION_LIMIT_EXCEEDED, rr.deserialize(&dec_data, .{ .PLAIN = {} }, {}, .{ .max_alloc_bytes = 4 }, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));

    // Deep linked list with depth and scratch limits.
    var nodes: [100]Node = undefined;
    for (&nodes, 0..) |*n, i| {
        n.* = .{ .val = @intCast(i), .next = if (i + 1 < nodes.len) &nodes[i + 1] else null };
    }
    var td_fail = TestBuf(4096){};
    td_fail.init();
    try std.testing.expectError(error.SERIALIZER_DEPTH_LIMIT_EXCEEDED, td_fail.rw.serialize(&nodes[0], .{ .PLAIN = {} }, {}, .{ .max_depth = 20 }, NoTempSource, NoTempAdapter{}, {}));
    var td = TestBuf(4096){};
    td.init();
    var scratch_buf = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer scratch_buf.deinit();
    const TempSource = AllocSource.passed_allocator_interface();
    const TempAdapter = AllocAdapter(TempSource);
    try BRW.Serial.serialize_root_object(RW.SERIALIZER_DEF(TempSource), &td.rw, &nodes[0], .{ .PLAIN = {} }, {}, .{ .max_depth = 500 }, TempSource, TempAdapter.new({}), scratch_buf.allocator());
    var rd = RW.init(&td.list, {}, {}, .{});
    var dec_nodes: Node = undefined;
    try BRW.Serial.deserialize_root_object(RW.SERIALIZER_DEF(TempSource), &rd, &dec_nodes, .{ .PLAIN = {} }, {}, .{ .max_depth = 500 }, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), TempSource, TempAdapter.new({}), scratch_buf.allocator());
    var cur: ?*Node = &dec_nodes;
    var expected_v: u32 = 0;
    while (cur) |cn| : (expected_v += 1) {
        try std.testing.expectEqual(expected_v, cn.val);
        cur = cn.next;
    }
    try std.testing.expectEqual(@as(u32, 100), expected_v);

    // Serializer pointer table overflow without scratch.
    var small_nodes: [80]Node = undefined;
    for (&small_nodes, 0..) |*n, i| {
        n.* = .{ .val = @intCast(i), .next = if (i + 1 < small_nodes.len) &small_nodes[i + 1] else null };
    }
    var ts = TestBuf(4096){};
    ts.init();
    try std.testing.expectError(error.SERIALIZER_SCRATCH_ALLOCATOR_REQUIRED, ts.rw.serialize(&small_nodes[0], .{ .PLAIN = {} }, {}, .{ .max_depth = 500, .max_pointer_nodes = 200 }, NoTempSource, NoTempAdapter{}, {}));
}

test "Serializer -> READS_REMOVE mode and growth mode determinism" {
    const LAlloc = Root.ListSlice.ListAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const RWRemove = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_FIXED, .READS_REMOVE_BYTES_FROM_START_OF_LIST = true });
    const RWGrow = ByteReaderWriter(LAlloc.LIST_DEF, .{ .MODE = .WRITER_WITH_GROW_ALLOCATOR });
    const RWAllocRead = ByteReaderWriter(LAlloc.LIST_DEF, .{ .MODE = .READER_FIXED });

    const V = struct { a: u32, s: []const u8 };
    const val = V{ .a = 0x11223344, .s = "remove" };
    var buf: [256]u8 = undefined;
    var list = L.from_slice_set_empty(buf[0..]);
    var wr = RW.init(&list, {}, {}, .{});
    try wr.serialize(&val, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    const written = list.get_len();
    try std.testing.expectEqualSlices(u8, list.zig_slice(0, written), list.zig_slice(0, written));

    // deterministic repeated serialization
    var buf2: [256]u8 = undefined;
    var list2 = L.from_slice_set_empty(buf2[0..]);
    var wr2 = RW.init(&list2, {}, {}, .{});
    try wr2.serialize(&val, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, list.zig_slice(0, written), list2.zig_slice(0, list2.get_len()));

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    // Remove-mode reader over a copy.
    var remove_buf: [256]u8 = undefined;
    var rlist = L.from_slice_set_empty(remove_buf[0..]);
    for (list.zig_slice(0, written)) |b| rlist.append_one_assume_cap(b);
    var remove_r = RWRemove.init(&rlist, {}, {}, .{});
    var dec: V = undefined;
    try remove_r.deserialize(&dec, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(val.a, dec.a);
    try std.testing.expectEqualStrings("remove", dec.s);
    try std.testing.expectEqual(@as(usize, 0), rlist.get_len());

    // Growth writer.
    const alloc = std.testing.allocator;
    var glist = LAlloc.allocate_new(4, alloc);
    defer glist.free(alloc);
    var gw = RWGrow.init(&glist, alloc, {}, .{});
    try gw.serialize(&val, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena2 = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena2.deinit();
    var dec_g: V = undefined;
    var gr = RWAllocRead.init(&glist, {}, {}, .{});
    try gr.deserialize(&dec_g, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena2.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(val.a, dec_g.a);
    try std.testing.expectEqualStrings("remove", dec_g.s);
}

test "Serializer -> zst, empty, max slice, allocator sources, never allocates" {
    const Z = struct {};
    const zval = Z{};
    var tz = TestBuf(32){};
    tz.init();
    try tz.rw.serialize(&zval, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(usize, 0), tz.list.get_len());

    const with_zero_slice = struct { items: []Z, n: u8 };
    const data = with_zero_slice{ .items = @as([]Z, &.{}).*[0..0], .n = 5 };
    _ = data;

    // Max slice elements exceeds limit.
    var ts = TestBuf(256){};
    ts.init();
    const long: []const u8 = "abcdefghij";
    try ts.rw.serialize(&long, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var rs = RW.init(&ts.list, {}, {}, .{});
    var dec_s: []const u8 = undefined;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectError(error.SERIALIZER_SLICE_ELEMENT_LIMIT_EXCEEDED, rs.deserialize(&dec_s, .{ .PLAIN = {} }, {}, .{ .max_slice_elements = 3 }, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));

    // Never allocates works for no-allocation values and fails for pointer allocation.
    const NeverAdapter = AllocAdapter(AllocSource.never_allocates());
    var tn = TestBuf(64){};
    tn.init();
    const prim = @as(u32, 0xCAFEBABE);
    try tn.rw.serialize(&prim, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var rn = RW.init(&tn.list, {}, {}, .{});
    var dec_prim: u32 = 0;
    try rn.deserialize(&dec_prim, .{ .PLAIN = {} }, {}, .{}, AllocSource.never_allocates(), NeverAdapter.new({}), {}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(prim, dec_prim);

    var ptr_val: u32 = 3;
    var pp: *u32 = &ptr_val;
    var tp = TestBuf(64){};
    tp.init();
    try tp.rw.serialize(&pp, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var rp = RW.init(&tp.list, {}, {}, .{});
    var dec_pp: *u32 = undefined;
    try std.testing.expectError(error.OutOfMemory, rp.deserialize(&dec_pp, .{ .PLAIN = {} }, {}, .{}, AllocSource.never_allocates(), NeverAdapter.new({}), {}, NoTempSource, NoTempAdapter{}, {}));

    // Cached allocator interface source.
    const CachedAdapter = AllocAdapter(AllocSource.cached_allocator_interface());
    const ca = CachedAdapter.new(std.testing.allocator);
    var tc = TestBuf(128){};
    tc.init();
    try tc.rw.serialize(&pp, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var rc = RW.init(&tc.list, {}, {}, .{});
    var dec_cp: *u32 = undefined;
    try rc.deserialize(&dec_cp, .{ .PLAIN = {} }, {}, .{}, AllocSource.cached_allocator_interface(), ca, {}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u32, 3), dec_cp.*);
    ca.free_raw_native(@as([*]u8, @ptrCast(dec_cp))[0..@sizeOf(u32)], PowerOf2.align_of_type(u32), {});
}

const CustomTaggedUnion = union(enum) {
    plain: u8,
    special: u16,
    pub const SERIAL = struct {
        pub const fields = struct {
            pub const special = struct {
                pub fn serialize(self: *const u16, parent: *const CustomTaggedUnion, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
                    _ = parent;
                    const value = self.* ^ 0xFFFF;
                    _ = try ser.write_type(u16, .LITTLE_ENDIAN, &value);
                }
                pub fn deserialize(self: *u16, parent: *CustomTaggedUnion, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
                    _ = parent;
                    var value: u16 = undefined;
                    _ = try de.read_type(u16, .LITTLE_ENDIAN, &value);
                    self.* = value ^ 0xFFFF;
                }
            };
        };
    };
};

const CustomUnionParent = struct {
    u: CustomTaggedUnion,
};

const GroupedFields = struct {
    a: u16,
    b: u16,
    pub const SERIAL = struct {
        pub const fields = struct {
            pub const a = struct {
                pub fn serialize(self: *const u16, parent: *const GroupedFields, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
                    _ = try ser.write_type(u16, .LITTLE_ENDIAN, self);
                    _ = try ser.write_type(u16, .LITTLE_ENDIAN, &parent.b);
                }
                pub fn deserialize(self: *u16, parent: *GroupedFields, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
                    _ = try de.read_type(u16, .LITTLE_ENDIAN, self);
                    _ = try de.read_type(u16, .LITTLE_ENDIAN, &parent.b);
                }
            };
            pub const b = struct {
                pub fn serialize(self: *const u16, parent: *const GroupedFields, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
                    _ = self;
                    _ = parent;
                    _ = ser;
                }
                pub fn deserialize(self: *u16, parent: *GroupedFields, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
                    _ = self;
                    _ = parent;
                    _ = de;
                }
            };
        };
    };
};

const WrapperCustom = struct {
    x: u16,
    pub const SERIAL = struct {
        pub fn serialize(self: *const WrapperCustom, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
            const bytes = [_]u8{ @intCast(self.x & 0xff), @intCast(self.x >> 8) };
            try ser.write_n_bytes(2, &bytes);
            _ = try ser.write_up_to_n_bytes(0, &bytes);
            _ = try ser.write_type(u16, .LE, &self.x);
            _ = try ser.seek_absolute(2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
        }
        pub fn deserialize(self: *WrapperCustom, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
            var b: [2]u8 = undefined;
            try de.read_n_bytes(2, &b);
            self.x = b[0] | (@as(u16, b[1]) << 8);
            var tmp: u16 = 0;
            _ = try de.read_type(u16, .LE, &tmp);
            _ = try de.seek_absolute(2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
        }
    };
};

const RecursiveCustom = struct {
    next: ?*RecursiveCustom,
    pub const SERIAL = struct {
        pub fn serialize(self: *const RecursiveCustom, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
            try ser.serialize(&self.next);
        }
        pub fn deserialize(self: *RecursiveCustom, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
            try de.deserialize(&self.next);
        }
    };
};

test "Serializer -> defs, custom union/group/self-cycle, recursive slices, wrappers" {
    const SFromDef = RW.SERIALIZER_DEF(NoTempSource).Serializer();
    const DDef = RW.DESERIALIZER_DEF(AllocSource.passed_allocator_interface(), NoTempSource);
    try std.testing.expect(RW.Serializer(NoTempSource) == SFromDef);
    try std.testing.expect(DDef.Deserializer() == RW.Deserializer(AllocSource.passed_allocator_interface(), NoTempSource));
    try std.testing.expect(DDef.Serializer() == RW.Serializer(NoTempSource));
    try std.testing.expect(@TypeOf(RW.LIST_SLICE_DEF) == @TypeOf(L.LIST_DEF));

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();

    // Custom union field.
    var t = TestBuf(128){};
    t.init();
    const cu = CustomUnionParent{ .u = .{ .special = 0x1234 } };
    try t.rw.serialize(&cu, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    // tag byte (enum variant index 1) then custom payload (~0x1234 little endian)
    try std.testing.expectEqualSlices(u8, &[_]u8{ 1, 0xCB, 0xED }, t.bytes());
    var r = RW.init(&t.list, {}, {}, .{});
    var dec_cu: CustomUnionParent = undefined;
    try r.deserialize(&dec_cu, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u16, 0x1234), dec_cu.u.special);

    // Grouped fields after automatic fields, ordered by SERIAL.fields declaration order.
    var tg = TestBuf(128){};
    tg.init();
    const gf = GroupedFields{ .a = 1, .b = 2 };
    try tg.rw.serialize(&gf, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &[_]u8{ 1, 0, 2, 0 }, tg.bytes());
    var rg = RW.init(&tg.list, {}, {}, .{});
    var dec_gf: GroupedFields = undefined;
    try rg.deserialize(&dec_gf, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u16, 1), dec_gf.a);
    try std.testing.expectEqual(@as(u16, 2), dec_gf.b);

    // Custom whole-type root self-cycle.
    var rc = RecursiveCustom{ .next = null };
    rc.next = &rc;
    var trc = TestBuf(64){};
    trc.init();
    try trc.rw.serialize(&rc, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &[_]u8{ 1, 0, 0 }, trc.bytes());
    var rrc = RW.init(&trc.list, {}, {}, .{});
    var dec_rc: RecursiveCustom = .{ .next = null };
    try rrc.deserialize(&dec_rc, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(&dec_rc, dec_rc.next.?);

    // Recursive slice.
    var leaf_children: [0]RecTree = .{};
    const leaf = RecTree{ .v = 1, .children = leaf_children[0..] };
    var mid_children = [1]RecTree{leaf};
    const mid = RecTree{ .v = 2, .children = mid_children[0..] };
    var root_children = [1]RecTree{mid};
    var root = RecTree{ .v = 3, .children = root_children[0..] };
    var tt = TestBuf(256){};
    tt.init();
    try tt.rw.serialize(&root, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var rt = RW.init(&tt.list, {}, {}, .{});
    var dec_tree: RecTree = undefined;
    try rt.deserialize(&dec_tree, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u8, 3), dec_tree.v);
    try std.testing.expectEqual(@as(usize, 1), dec_tree.children.len);
    try std.testing.expectEqual(@as(u8, 2), dec_tree.children[0].v);
    try std.testing.expectEqual(@as(u8, 1), dec_tree.children[0].children[0].v);

    // Alignment mismatch on SEEN.
    const AlignMismatch = struct { a: *align(8) u32, b: *align(16) u32 };
    var anum: u32 align(16) = 9;
    var am = AlignMismatch{ .a = @ptrCast(&anum), .b = @ptrCast(&anum) };
    var ta = TestBuf(128){};
    ta.init();
    try ta.rw.serialize(&am, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var ra = RW.init(&ta.list, {}, {}, .{});
    var dec_am: AlignMismatch = undefined;
    try std.testing.expectError(error.SERIALIZER_POINTER_ALIGNMENT_MISMATCH, ra.deserialize(&dec_am, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));

    // Overlong length varint.
    var tl = TestBuf(8){};
    tl.init();
    var ll = L.from_slice_set_empty(tl.buf[0..]);
    ll.append_one_assume_cap(0x80);
    ll.append_one_assume_cap(0x00);
    var rl = RW.init(&ll, {}, {}, .{});
    var slice_out: []const u8 = undefined;
    try std.testing.expectError(error.BYTE_READER_OVERLONG_VARINT, rl.deserialize(&slice_out, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));

    const wc = WrapperCustom{ .x = 0x2211 };
    var tw = TestBuf(64){};
    tw.init();
    try tw.rw.serialize(&wc, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var rwdec = RW.init(&tw.list, {}, {}, .{});
    var dec_wc: WrapperCustom = .{ .x = 0 };
    try rwdec.deserialize(&dec_wc, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u16, 0x2211), dec_wc.x);
}

const OpWrapperCustom = struct {
    x: u16,
    pub const SERIAL = struct {
        pub fn serialize(self: *const OpWrapperCustom, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
            const bytes = [_]u8{ @intCast(self.x & 0xff), @intCast(self.x >> 8) };
            const res = try ser.write(.COPY, .bytes(), .EXACTLY, bytes.len, .AT_WRITE_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_WRITE_POS, {}, .{ .src = &bytes });
            if (res.bytes != 2) return error.Unexpected;
            const x: u16 = @intCast(self.x);
            _ = try ser.write_type(u16, .VARINT, &x);
            _ = try ser.view_up_to_n_types(u16, .STATIC_LEN, 0);
            _ = try ser.view_n_types(u16, .STATIC_LEN, 0);
            _ = try ser.view_advance_up_to_n_types(u16, .STATIC_LEN, 0);
            _ = try ser.view_advance_n_types(u16, .STATIC_LEN, 0);
        }
        pub fn deserialize(self: *OpWrapperCustom, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
            var buf: [2]u8 = undefined;
            const res = try de.read(.COPY, .bytes(), .EXACTLY, 2, .AT_READ_POS, {}, .native_endian_byte_order, .{}, .ADVANCE_READ_POS, {}, .{ .dest = &buf });
            if (res.bytes != 2) return error.Unexpected;
            self.x = buf[0] | (@as(u16, buf[1]) << 8);
            var v: u16 = undefined;
            _ = try de.read_type(u16, .VARINT, &v);
            if (v != self.x) return error.Unexpected;
            _ = try de.view_up_to_n_types(u16, .STATIC_LEN, 0);
            _ = try de.view_n_types(u16, .STATIC_LEN, 0);
            _ = try de.view_advance_up_to_n_types(u16, .STATIC_LEN, 0);
            _ = try de.view_advance_n_types(u16, .STATIC_LEN, 0);
        }
    };
};

const TestNativeGlobalAlloc = struct {
    pub fn alloc_raw_native(size: usize, alignment: std.mem.Alignment) ?[*]u8 {
        return std.heap.page_allocator.rawAlloc(size, alignment, @returnAddress());
    }
    pub fn free_raw_native(memory: []u8, alignment: std.mem.Alignment) void {
        std.heap.page_allocator.rawFree(memory, alignment, @returnAddress());
    }
    pub fn resize_raw_native(memory: []u8, new_len: usize, alignment: std.mem.Alignment) bool {
        return std.heap.page_allocator.rawResize(memory, alignment, new_len, @returnAddress());
    }
    pub fn remap_raw_native(memory: []u8, new_len: usize, alignment: std.mem.Alignment) ?[*]u8 {
        return std.heap.page_allocator.rawRemap(memory, alignment, new_len, @returnAddress());
    }
};

const TestNativeInstanceAlloc = struct {
    backing: std.mem.Allocator,
    pub fn alloc_raw_native(self: *TestNativeInstanceAlloc, size: usize, alignment: std.mem.Alignment) ?[*]u8 {
        return self.backing.rawAlloc(size, alignment, @returnAddress());
    }
    pub fn free_raw_native(self: *TestNativeInstanceAlloc, memory: []u8, alignment: std.mem.Alignment) void {
        self.backing.rawFree(memory, alignment, @returnAddress());
    }
    pub fn resize_raw_native(self: *TestNativeInstanceAlloc, memory: []u8, new_len: usize, alignment: std.mem.Alignment) bool {
        return self.backing.rawResize(memory, alignment, new_len, @returnAddress());
    }
    pub fn remap_raw_native(self: *TestNativeInstanceAlloc, memory: []u8, new_len: usize, alignment: std.mem.Alignment) ?[*]u8 {
        return self.backing.rawRemap(memory, alignment, new_len, @returnAddress());
    }
};

var test_comptime_iface_alloc: std.mem.Allocator = std.heap.page_allocator;
var test_native_instance_alloc: TestNativeInstanceAlloc = .{ .backing = std.heap.page_allocator };

test "Serializer -> op wrappers and remaining allocator sources" {
    var t = TestBuf(64){};
    t.init();
    const oc = OpWrapperCustom{ .x = 0x1234 };
    try t.rw.serialize(&oc, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var r = RW.init(&t.list, {}, {}, .{});
    var dec_oc: OpWrapperCustom = undefined;
    try r.deserialize(&dec_oc, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u16, 0x1234), dec_oc.x);

    const V = struct { a: u32, s: []const u8 };
    const val = V{ .a = 77, .s = "abc" };
    var tv = TestBuf(128){};
    tv.init();
    try tv.rw.serialize(&val, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});

    // comptime allocator interface pointer
    {
        const Source = AllocSource.comptime_allocator_interface_ptr(&test_comptime_iface_alloc);
        const Adapter = AllocAdapter(Source);
        var rv = RW.init(&tv.list, {}, {}, .{});
        var dec: V = undefined;
        try rv.deserialize(&dec, .{ .PLAIN = {} }, {}, .{}, Source, Adapter.new({}), {}, NoTempSource, NoTempAdapter{}, {});
        try std.testing.expectEqual(val.a, dec.a);
        try std.testing.expectEqualStrings("abc", dec.s);
        std.heap.page_allocator.free(@constCast(dec.s));
    }
    // compliant global allocator
    {
        const Source = AllocSource.compliant_global_allocator(TestNativeGlobalAlloc);
        const Adapter = AllocAdapter(Source);
        var rv = RW.init(&tv.list, {}, {}, .{});
        var dec: V = undefined;
        try rv.deserialize(&dec, .{ .PLAIN = {} }, {}, .{}, Source, Adapter.new({}), {}, NoTempSource, NoTempAdapter{}, {});
        try std.testing.expectEqual(val.a, dec.a);
        try std.testing.expectEqualStrings("abc", dec.s);
        std.heap.page_allocator.free(@constCast(dec.s));
    }
    // compliant instantiated cached pointer
    {
        const Source = AllocSource.compliant_instantiated_allocator_cached_ptr(TestNativeInstanceAlloc);
        const Adapter = AllocAdapter(Source);
        var rv = RW.init(&tv.list, {}, {}, .{});
        var dec: V = undefined;
        try rv.deserialize(&dec, .{ .PLAIN = {} }, {}, .{}, Source, Adapter.new(&test_native_instance_alloc), {}, NoTempSource, NoTempAdapter{}, {});
        try std.testing.expectEqual(val.a, dec.a);
        try std.testing.expectEqualStrings("abc", dec.s);
        std.heap.page_allocator.free(@constCast(dec.s));
    }
    // compliant instantiated passed pointer
    {
        const Source = AllocSource.compliant_instantiated_allocator_passed_ptr(TestNativeInstanceAlloc);
        const Adapter = AllocAdapter(Source);
        var rv = RW.init(&tv.list, {}, {}, .{});
        var dec: V = undefined;
        try rv.deserialize(&dec, .{ .PLAIN = {} }, {}, .{}, Source, Adapter.new({}), &test_native_instance_alloc, NoTempSource, NoTempAdapter{}, {});
        try std.testing.expectEqual(val.a, dec.a);
        try std.testing.expectEqualStrings("abc", dec.s);
        std.heap.page_allocator.free(@constCast(dec.s));
    }
    // compliant instantiated comptime pointer
    {
        const Source = AllocSource.compliant_instantiated_allocator_comptime_ptr(TestNativeInstanceAlloc, &test_native_instance_alloc);
        const Adapter = AllocAdapter(Source);
        var rv = RW.init(&tv.list, {}, {}, .{});
        var dec: V = undefined;
        try rv.deserialize(&dec, .{ .PLAIN = {} }, {}, .{}, Source, Adapter.new({}), {}, NoTempSource, NoTempAdapter{}, {});
        try std.testing.expectEqual(val.a, dec.a);
        try std.testing.expectEqualStrings("abc", dec.s);
        std.heap.page_allocator.free(@constCast(dec.s));
    }
}

test "Serializer -> slice backing interior and pointer to array" {
    var arr = [_]u8{ 1, 2, 3 };
    const Hold = struct { data: []u8, p: *const u8 };
    var hold = Hold{ .data = arr[0..], .p = &arr[1] };
    var t = TestBuf(128){};
    t.init();
    try std.testing.expectError(error.SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED, t.rw.serialize(&hold, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {}));

    var arr2 = [_]u32{ 5, 6 };
    var ptr: *[2]u32 = &arr2;
    var t2 = TestBuf(128){};
    t2.init();
    try t2.rw.serialize(&ptr, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec_ptr: *[2]u32 = undefined;
    var r2 = RW.init(&t2.list, {}, {}, .{});
    try r2.deserialize(&dec_ptr, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u32, &arr2, dec_ptr);
}

const ProtectedL = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
const ProtectedRW = ByteReaderWriter(ProtectedL.LIST_DEF, .{
    .MODE = .READER_WRITER_FIXED,
    .INCLUDE_LOWER_LIMIT = true,
    .INCLUDE_UPPER_LIMIT = true,
    .INCLUDE_WRITE_EXTENT_TRACKER = .TRACK_HIGHEST_WRITTEN,
    .FORCE_STRICT_READS = true,
});

test "Serializer -> protected HMAC roundtrip and tamper detection" {
    const V = struct { a: u32, s: []const u8 };
    const val = V{ .a = 0x11223344, .s = "hello" };
    var buf: [256]u8 = undefined;
    @memset(&buf, 0);
    var list = ProtectedL.from_slice_set_empty(buf[0..]);
    var wr = ProtectedRW.init(&list, {}, {}, .{});
    const mode = BRW.SerialMode{ .HMAC = .HMAC_SHA_256 };
    const mode_init = BRW.SerialModeInit(mode, .SERIALIZE){
        .init_val = 0x0102030405060708,
        .secret_key = "secret-key",
    };
    try wr.serialize(&val, mode, mode_init, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(usize, 16 + 10 + 32), list.get_len());

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec: V = undefined;
    var rd = ProtectedRW.init(&list, {}, {}, .{});
    const dmode_init = BRW.SerialModeInit(mode, .DESERIALIZE){
        .secret_key = "secret-key",
    };
    try rd.deserialize(&dec, mode, dmode_init, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(val.a, dec.a);
    try std.testing.expectEqualStrings("hello", dec.s);
    try std.testing.expectEqual(@as(usize, list.get_len()), @as(usize, rd.local_read_pos));

    // Tamper payload.
    var tbuf = buf;
    tbuf[16] ^= 0x01;
    var list_bad = ProtectedL.from_slice_set_empty(tbuf[0..]);
    list_bad.set_len(16 + 10 + 32);
    var rd_bad = ProtectedRW.init(&list_bad, {}, {}, .{});
    try std.testing.expectError(error.SERIALIZER_HASH_MISMATCH, rd_bad.deserialize(&dec, mode, dmode_init, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));
}

test "Serializer -> protected AEAD roundtrip and tamper detection" {
    const V = struct { a: u32, s: []const u8 };
    const val = V{ .a = 0xCAFEBABE, .s = "aead-data" };
    var buf: [256]u8 = undefined;
    @memset(&buf, 0);
    var list = ProtectedL.from_slice_set_empty(buf[0..]);
    var wr = ProtectedRW.init(&list, {}, {}, .{});
    const mode = BRW.SerialMode{ .AEAD = .AES_256_GCM };
    const nonce = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 };
    const key: [32]u8 = @splat(0x42);
    const mode_init = BRW.SerialModeInit(mode, .SERIALIZE){
        .init_vector = &nonce,
        .secret_key = &key,
    };
    try wr.serialize(&val, mode, mode_init, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(usize, 12 + 8 + 14 + 16), list.get_len());

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec: V = undefined;
    var rd = ProtectedRW.init(&list, {}, {}, .{});
    const dmode_init = BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = &key };
    try rd.deserialize(&dec, mode, dmode_init, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(val.a, dec.a);
    try std.testing.expectEqualStrings("aead-data", dec.s);

    var tbuf = buf;
    tbuf[20] ^= 0x01;
    var list_bad = ProtectedL.from_slice_set_empty(tbuf[0..]);
    list_bad.set_len(12 + 8 + 14 + 16);
    var rd_bad = ProtectedRW.init(&list_bad, {}, {}, .{});
    try std.testing.expectError(error.SERIALIZER_AUTHENTICATION_FAILED, rd_bad.deserialize(&dec, mode, dmode_init, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));
}

test "Serializer -> protected HMAC exact layout and digest" {
    const V = struct { a: u32 };
    const val = V{ .a = 0x11223344 };
    var buf: [128]u8 = undefined;
    @memset(&buf, 0);
    var list = ProtectedL.from_slice_set_empty(buf[0..]);
    var wr = ProtectedRW.init(&list, {}, {}, .{});
    const mode = BRW.SerialMode{ .HMAC = .HMAC_SHA_256 };
    const init_val: u64 = 0x0102030405060708;
    const key = "known-key";
    try wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = init_val, .secret_key = key }, .{}, NoTempSource, NoTempAdapter{}, {});

    var expected: [16 + 4 + 32]u8 = undefined;
    std.mem.writeInt(u64, expected[0..8], init_val, .little);
    std.mem.writeInt(u64, expected[8..16], 4, .little);
    expected[16..20].* = .{ 0x44, 0x33, 0x22, 0x11 };
    var hasher = std.crypto.auth.hmac.sha2.HmacSha256.init(key);
    hasher.update(expected[0..16]);
    hasher.update(expected[16..20]);
    hasher.final(expected[20..52]);
    try std.testing.expectEqualSlices(u8, &expected, buf[0..52]);
    try std.testing.expectEqual(@as(usize, 52), list.get_len());
}

test "Serializer -> HMAC read-only deserialization and custom modes" {
    const V = struct { a: u16, b: u8 };
    const val = V{ .a = 0xBEEF, .b = 7 };
    const ReadOnlyRW = ByteReaderWriter(ProtectedL.LIST_DEF, .{
        .MODE = .READER_FIXED,
        .INCLUDE_LOWER_LIMIT = true,
        .INCLUDE_UPPER_LIMIT = true,
        .FORCE_STRICT_READS = true,
    });
    var buf: [128]u8 = undefined;
    @memset(&buf, 0);
    var list = ProtectedL.from_slice_set_empty(buf[0..]);
    var wr = ProtectedRW.init(&list, {}, {}, .{});
    const mode = BRW.SerialMode{ .HMAC_CUSTOM = std.crypto.auth.hmac.sha2.HmacSha256 };
    try wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 99, .secret_key = "k" }, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec: V = undefined;
    var rd = ReadOnlyRW.init(&list, {}, {}, .{ .lower_limit = 0, .upper_limit = @intCast(list.get_len()) });
    try rd.deserialize(&dec, mode, BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = "k" }, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(val.a, dec.a);
    try std.testing.expectEqual(val.b, dec.b);
    try std.testing.expectEqual(@as(usize, list.get_len()), @as(usize, rd.local_read_pos));
    try std.testing.expectEqual(@as(usize, 0), @as(usize, rd.lower_limit));
    try std.testing.expectEqual(@as(usize, list.get_len()), @as(usize, rd.upper_limit));
}

const GrowL = Root.ListSlice.ListAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
const GrowRW = ByteReaderWriter(GrowL.LIST_DEF, .{
    .MODE = .READER_WRITER_WITH_GROW_ALLOCATOR,
    .GROWTH_CHUNK_SIZE = 8,
    .FILL_NEWLY_ALLOCATED_BYTES = 0,
    .INCLUDE_LOWER_LIMIT = true,
    .INCLUDE_UPPER_LIMIT = true,
    .INCLUDE_WRITE_EXTENT_TRACKER = .TRACK_HIGHEST_WRITTEN,
    .FORCE_STRICT_READS = true,
});

const GapCustom = struct {
    a: u8 = 0,
    b: u8 = 0,
    pub const SERIAL = struct {
        pub fn serialize(self: *const GapCustom, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
            _ = self;
            const a: u8 = 0xAA;
            _ = try ser.write_type(u8, .LITTLE_ENDIAN, &a);
            try ser.skip_n_bytes(3);
            const b: u8 = 0xBB;
            _ = try ser.write_type(u8, .LITTLE_ENDIAN, &b);
        }
        pub fn deserialize(self: *GapCustom, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
            _ = try de.read_type(u8, .LITTLE_ENDIAN, &self.a);
            try de.skip_n_bytes(3);
            _ = try de.read_type(u8, .LITTLE_ENDIAN, &self.b);
        }
    };
};

test "Serializer -> growable protected modes zero gaps deterministically" {
    const alloc = std.testing.allocator;
    var list = GrowL.allocate_new(4, alloc);
    defer list.free(alloc);
    var wr = GrowRW.init(&list, alloc, {}, .{});
    const mode = BRW.SerialMode{ .HMAC = .HMAC_SHA_256 };
    const val = GapCustom{};
    try wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 1, .secret_key = "key" }, .{}, NoTempSource, NoTempAdapter{}, {});
    // Header 16 + payload 5 + mac 32.
    try std.testing.expectEqual(@as(usize, 53), @as(usize, list.get_len()));
    try std.testing.expectEqual(@as(u8, 0xAA), list.get(16));
    try std.testing.expectEqual(@as(u8, 0), list.get(17));
    try std.testing.expectEqual(@as(u8, 0), list.get(18));
    try std.testing.expectEqual(@as(u8, 0), list.get(19));
    try std.testing.expectEqual(@as(u8, 0xBB), list.get(20));

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var rd = GrowRW.init(&list, alloc, {}, .{});
    var dec = GapCustom{};
    try rd.deserialize(&dec, mode, BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = "key" }, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u8, 0xAA), dec.a);
    try std.testing.expectEqual(@as(u8, 0xBB), dec.b);

    // Growable AEAD.
    const amode = BRW.SerialMode{ .AEAD = .XCHACHA20_POLY1305 };
    var alist = GrowL.allocate_new(4, alloc);
    defer alist.free(alloc);
    var aw = GrowRW.init(&alist, alloc, {}, .{});
    const nonce: [24]u8 = @splat(1);
    const key: [32]u8 = @splat(0x11);
    try aw.serialize(&val, amode, BRW.SerialModeInit(amode, .SERIALIZE){ .init_vector = &nonce, .secret_key = &key }, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(usize, 24 + 8 + 5 + 16), @as(usize, alist.get_len()));
    var ard = GrowRW.init(&alist, alloc, {}, .{});
    var adec = GapCustom{};
    try ard.deserialize(&adec, amode, BRW.SerialModeInit(amode, .DESERIALIZE){ .secret_key = &key }, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u8, 0xAA), adec.a);
    try std.testing.expectEqual(@as(u8, 0xBB), adec.b);
}

const LimitProbe = struct {
    expect_lower: u32 = 0,
    expect_upper: u32 = 0,
    observed_lower: u32 = 0,
    observed_upper: u32 = 0,
    pub const SERIAL = struct {
        pub fn serialize(self: *const LimitProbe, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
            const rw = ser.byte_reader_writer();
            if (@as(u32, @intCast(rw.lower_limit)) != self.expect_lower) return error.UnexpectedLowerLimit;
            if (self.expect_upper != 0 and @as(u32, @intCast(rw.upper_limit)) != self.expect_upper) return error.UnexpectedUpperLimit;
            const snap = rw.snapshot_limits();
            rw.lower_limit += 1;
            rw.upper_limit -= 1;
            rw.restore_limits(snap);
            const value: u8 = 7;
            _ = try ser.write_type(u8, .LITTLE_ENDIAN, &value);
        }
        pub fn deserialize(self: *LimitProbe, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
            const rw = de.byte_reader_writer();
            self.observed_lower = @intCast(rw.lower_limit);
            self.observed_upper = @intCast(rw.upper_limit);
            var value: u8 = undefined;
            _ = try de.read_type(u8, .LITTLE_ENDIAN, &value);
        }
    };
};

test "Serializer -> payload limits active only around codec and restored" {
    var buf: [256]u8 = undefined;
    @memset(&buf, 0);
    var list = ProtectedL.from_slice_set_empty(buf[0..]);
    // Initial caller bounds [2, 100], frame starts at write pos 2.
    var wr = ProtectedRW.init(&list, {}, {}, .{ .lower_limit = 2, .upper_limit = 100 });
    wr.local_write_pos = 2;
    const mode = BRW.SerialMode{ .HMAC = .HMAC_SHA_256 };
    // Header 16 -> payload_start 18. One-byte payload. Upper passed to codec leaves
    // footer room: 100 - footer(32) = 68.
    const val = LimitProbe{ .expect_lower = 18, .expect_upper = 68 };
    try wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 5, .secret_key = "key" }, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u32, 2), @as(u32, @intCast(wr.lower_limit)));
    try std.testing.expectEqual(@as(u32, 100), @as(u32, @intCast(wr.upper_limit)));
    try std.testing.expectEqual(@as(usize, 18 + 1 + 32), @as(usize, wr.local_write_pos));

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var rd = ProtectedRW.init(&list, {}, {}, .{ .lower_limit = 2, .upper_limit = 80 });
    rd.local_read_pos = 2;
    const dec = LimitProbe{};
    var dec_val = dec;
    try rd.deserialize(&dec_val, mode, BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = "key" }, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u32, 18), dec_val.observed_lower);
    try std.testing.expectEqual(@as(u32, 19), dec_val.observed_upper);
    try std.testing.expectEqual(@as(u32, 2), @as(u32, @intCast(rd.lower_limit)));
    try std.testing.expectEqual(@as(u32, 80), @as(u32, @intCast(rd.upper_limit)));
    try std.testing.expectEqual(@as(usize, 18 + 1 + 32), @as(usize, rd.local_read_pos));
}

const HeaderAttack = struct {
    pub const SERIAL = struct {
        pub fn serialize(self: *const HeaderAttack, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
            _ = self;
            const rw = ser.byte_reader_writer();
            _ = try rw.seek_write_absolute(0, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
            const value: u8 = 1;
            _ = try ser.write_type(u8, .LITTLE_ENDIAN, &value);
        }
        pub fn deserialize(self: *HeaderAttack, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
            _ = self;
            var value: u8 = undefined;
            _ = try de.read_type(u8, .LITTLE_ENDIAN, &value);
        }
    };
};

test "Serializer -> protected codec cannot escape payload limits and limits restore on error" {
    var buf: [256]u8 = undefined;
    @memset(&buf, 0xEE);
    var list = ProtectedL.from_slice_set_empty(buf[0..]);
    var wr = ProtectedRW.init(&list, {}, {}, .{ .lower_limit = 2, .upper_limit = 100 });
    wr.local_write_pos = 2;
    const mode = BRW.SerialMode{ .HMAC = .HMAC_SHA_256 };
    const val = HeaderAttack{};
    try std.testing.expectError(error.BYTE_WRITER_SEEK_WRITE_BEFORE_LOWER_LIMIT, wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 1, .secret_key = "key" }, .{}, NoTempSource, NoTempAdapter{}, {}));
    try std.testing.expectEqual(@as(u32, 2), @as(u32, @intCast(wr.lower_limit)));
    try std.testing.expectEqual(@as(u32, 100), @as(u32, @intCast(wr.upper_limit)));
    try std.testing.expectEqual(@as(usize, 2), @as(usize, wr.local_write_pos));
    try std.testing.expectEqual(@as(usize, 0), @as(usize, wr.write_extent));
    // Bytes below the frame start remain untouched.
    try std.testing.expectEqualSlices(u8, &[_]u8{ 0xEE, 0xEE }, buf[0..2]);
}

test "Serializer -> protected serialization clips zeroing to initial bounds and truncates old tail" {
    var buf: [256]u8 = undefined;
    @memset(&buf, 0xEE);
    var list = ProtectedL.from_slice_set_empty(buf[0..]);
    // Pretend old data len is larger than the new frame.
    list.set_len(200);
    var wr = ProtectedRW.init(&list, {}, {}, .{ .lower_limit = 8, .upper_limit = 64 });
    wr.local_write_pos = 8;
    const val = @as(u8, 0x5A);
    const mode = BRW.SerialMode{ .HMAC = .HMAC_SHA_256 };
    try wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 3, .secret_key = "key" }, .{}, NoTempSource, NoTempAdapter{}, {});
    // 8-byte prefix + 16 header + 1 payload + 32 footer = 57.
    try std.testing.expectEqual(@as(usize, 57), @as(usize, list.get_len()));
    try std.testing.expectEqual(@as(usize, 8 + 16 + 1 + 32), @as(usize, wr.local_write_pos));
    // Prefix before header stays untouched.
    for (buf[0..8]) |b| try std.testing.expectEqual(@as(u8, 0xEE), b);
    // Payload tail up to upper is zeroed; beyond initial upper untouched.
    try std.testing.expectEqual(@as(u8, 0x5A), buf[8 + 16]);
    for (buf[8 + 49 .. 64]) |b| try std.testing.expectEqual(@as(u8, 0), b);
    for (buf[64..100]) |b| try std.testing.expectEqual(@as(u8, 0xEE), b);
}

test "Serializer -> protected max_serial_length, truncation and tampered length" {
    const V = struct { a: u32 };
    const val = V{ .a = 1 };
    var buf: [128]u8 = undefined;
    @memset(&buf, 0);
    var list = ProtectedL.from_slice_set_empty(buf[0..]);
    var wr = ProtectedRW.init(&list, {}, {}, .{});
    const mode = BRW.SerialMode{ .HMAC = .HMAC_SHA_256 };
    try std.testing.expectError(error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED, wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 1, .secret_key = "key" }, .{ .max_serial_length = 47 }, NoTempSource, NoTempAdapter{}, {}));
    try std.testing.expectEqual(@as(usize, 0), @as(usize, list.get_len()));
    try std.testing.expectError(error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED, wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 1, .secret_key = "key" }, .{ .max_serial_length = 51 }, NoTempSource, NoTempAdapter{}, {}));
    list.set_len(0);
    wr = ProtectedRW.init(&list, {}, {}, .{});
    try wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 1, .secret_key = "key" }, .{ .max_serial_length = 52 }, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(usize, 52), @as(usize, list.get_len()));

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec: V = undefined;
    var rd = ProtectedRW.init(&list, {}, {}, .{});
    try std.testing.expectError(error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED, rd.deserialize(&dec, mode, BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = "key" }, .{ .max_serial_length = 51 }, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));

    // Truncated frame.
    list.set_len(30);
    var rtrunc = ProtectedRW.init(&list, {}, {}, .{});
    try std.testing.expectError(error.SERIALIZER_TRUNCATED_FRAME, rtrunc.deserialize(&dec, mode, BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = "key" }, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));

    // Tampered plaintext length: huge length rejected before fill.
    list.set_len(52);
    buf[8..16].* = .{ 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF };
    var lbad = ProtectedL.from_slice_set_empty(buf[0..]);
    lbad.set_len(52);
    var rbad = ProtectedRW.init(&lbad, {}, {}, .{ .lower_limit = 0, .upper_limit = 52 });
    try std.testing.expectError(error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED, rbad.deserialize(&dec, mode, BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = "key" }, .{ .max_serial_length = 52 }, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));
}

test "Serializer -> HMAC deserialization streams from source and AEAD custom roundtrip" {
    const V = struct { a: u32, b: u8 };
    const val = V{ .a = 0x01020304, .b = 9 };
    var frame_buf: [128]u8 = undefined;
    @memset(&frame_buf, 0);
    var frame_list = ProtectedL.from_slice_set_empty(frame_buf[0..]);
    var fw = ProtectedRW.init(&frame_list, {}, {}, .{});
    const hmode = BRW.SerialMode{ .HMAC = .HMAC_SHA_512 };
    try fw.serialize(&val, hmode, BRW.SerialModeInit(hmode, .SERIALIZE){ .init_val = 42, .secret_key = "stream-key" }, .{}, NoTempSource, NoTempAdapter{}, {});
    const frame_len: usize = @intCast(frame_list.get_len());
    var frame_copy: [128]u8 = undefined;
    @memcpy(frame_copy[0..frame_len], frame_list.zig_slice(0, frame_list.get_len()));

    const LA = Root.ListSlice.ListAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
    const StreamRW = ByteReaderWriter(LA.LIST_DEF, .{
        .MODE = .READER_WITH_SOURCE_STREAM,
        .GROWTH_CHUNK_SIZE = 4,
        .INCLUDE_LOWER_LIMIT = true,
        .INCLUDE_UPPER_LIMIT = true,
        .FORCE_STRICT_READS = true,
    });
    const alloc = std.testing.allocator;
    var source_reader = std.Io.Reader.fixed(frame_copy[0..frame_len]);
    var list = LA.allocate_new(0, alloc);
    defer list.free(alloc);
    var rd = StreamRW.init(&list, alloc, &source_reader, .{ .upper_limit = @intCast(frame_len) });
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec: V = undefined;
    try rd.deserialize(&dec, hmode, BRW.SerialModeInit(hmode, .DESERIALIZE){ .secret_key = "stream-key" }, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(val.a, dec.a);
    try std.testing.expectEqual(val.b, dec.b);
    try std.testing.expectEqual(frame_len, @as(usize, rd.local_read_pos));
    try std.testing.expectEqual(@as(usize, 0), @as(usize, rd.lower_limit));
    try std.testing.expectEqual(frame_len, @as(usize, rd.upper_limit));

    // AEAD_CUSTOM with a std type and XChaCha nonce length.
    const amode = BRW.SerialMode{ .AEAD_CUSTOM = std.crypto.aead.chacha_poly.XChaCha20Poly1305 };
    var abuf: [256]u8 = undefined;
    @memset(&abuf, 0);
    var alist = ProtectedL.from_slice_set_empty(abuf[0..]);
    var aw = ProtectedRW.init(&alist, {}, {}, .{});
    const nonce: [24]u8 = @splat(7);
    const key: [32]u8 = @splat(9);
    try aw.serialize(&val, amode, BRW.SerialModeInit(amode, .SERIALIZE){ .init_vector = &nonce, .secret_key = &key }, .{}, NoTempSource, NoTempAdapter{}, {});
    var adec_v: V = undefined;
    var ard = ProtectedRW.init(&alist, {}, {}, .{});
    try ard.deserialize(&adec_v, amode, BRW.SerialModeInit(amode, .DESERIALIZE){ .secret_key = &key }, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(val.a, adec_v.a);
    try std.testing.expectEqual(val.b, adec_v.b);
}

const AuthProbe = struct {
    touched: bool = false,
    pub const SERIAL = struct {
        pub fn serialize(self: *const AuthProbe, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
            _ = self;
            const value: u8 = 1;
            _ = try ser.write_type(u8, .LITTLE_ENDIAN, &value);
        }
        pub fn deserialize(self: *AuthProbe, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
            _ = de;
            self.touched = true;
            return error.ShouldNotRun;
        }
    };
};

test "Serializer -> deserialization auth failure occurs before codec and preserves limits" {
    var buf: [128]u8 = undefined;
    @memset(&buf, 0);
    var list = ProtectedL.from_slice_set_empty(buf[0..]);
    var wr = ProtectedRW.init(&list, {}, {}, .{});
    const mode = BRW.SerialMode{ .HMAC = .HMAC_SHA_256 };
    const val = AuthProbe{};
    try wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 4, .secret_key = "key" }, .{}, NoTempSource, NoTempAdapter{}, {});
    const len: usize = @intCast(list.get_len());
    // Corrupt MAC byte.
    buf[len - 1] ^= 0x80;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec = AuthProbe{};
    var rd = ProtectedRW.init(&list, {}, {}, .{ .lower_limit = 0, .upper_limit = @intCast(len) });
    try std.testing.expectError(error.SERIALIZER_HASH_MISMATCH, rd.deserialize(&dec, mode, BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = "key" }, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));
    try std.testing.expectEqual(false, dec.touched);
    try std.testing.expectEqual(@as(usize, 0), @as(usize, rd.local_read_pos));
    try std.testing.expectEqual(@as(usize, 0), @as(usize, rd.lower_limit));
    try std.testing.expectEqual(len, @as(usize, rd.upper_limit));
}

test "Serializer -> protected serialization supports lower-only writer limits" {
    const LowerOnlyRW = ByteReaderWriter(ProtectedL.LIST_DEF, .{
        .MODE = .READER_WRITER_FIXED,
        .INCLUDE_LOWER_LIMIT = true,
        .INCLUDE_UPPER_LIMIT = false,
        .INCLUDE_WRITE_EXTENT_TRACKER = .TRACK_HIGHEST_WRITTEN,
        .FORCE_STRICT_READS = true,
    });
    const val = @as(u16, 0x1234);
    var buf: [128]u8 = undefined;
    @memset(&buf, 0);
    var list = ProtectedL.from_slice_set_empty(buf[0..]);
    var wr = LowerOnlyRW.init(&list, {}, {}, .{ .lower_limit = 2 });
    wr.local_write_pos = 2;
    const mode = BRW.SerialMode{ .HMAC = .HMAC_SHA_256 };
    try wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 1, .secret_key = "key" }, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u32, 2), @as(u32, @intCast(wr.lower_limit)));
    // Prefix untouched; frame is 16 header + 2 payload + 32 mac = 50 bytes.
    try std.testing.expectEqual(@as(usize, 2 + 50), @as(usize, list.get_len()));
    try std.testing.expectEqualSlices(u8, &[_]u8{ 0, 0 }, buf[0..2]);
    try std.testing.expectEqual(@as(usize, 52), @as(usize, wr.local_write_pos));
}

test "Serializer -> large non-byte integers roundtrip and reject high bits" {
    const V = struct {
        u129v: u129,
        i130v: i130,
        u256v: u256,
    };
    const value = V{
        .u129v = std.math.maxInt(u129),
        .i130v = std.math.minInt(i130),
        .u256v = std.math.maxInt(u256),
    };
    var t = TestBuf(256){};
    t.init();
    try t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var decoded: V = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(value.u129v, decoded.u129v);
    try std.testing.expectEqual(value.i130v, decoded.i130v);
    try std.testing.expectEqual(value.u256v, decoded.u256v);

    var bad = TestBuf(32){};
    bad.init();
    const zero: u129 = 0;
    try bad.rw.serialize(&zero, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u32, 17), bad.list.get_len());
    bad.buf[16] = 0x02;
    var bad_reader = RW.init(&bad.list, {}, {}, .{});
    var out: u129 = undefined;
    try std.testing.expectError(error.BYTE_READER_NON_CANONICAL_PADDING_BITS, bad_reader.deserialize(&out, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));
}

test "Serializer -> equal-address nested objects and many-pointer interiors are rejected safely" {
    const FirstField = struct {
        value: u32,
        ptr: *const u32,
    };
    var value = FirstField{ .value = 42, .ptr = undefined };
    value.ptr = &value.value;
    var t = TestBuf(128){};
    t.init();
    try std.testing.expectError(error.SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED, t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {}));

    const ManyHolder = struct {
        data: [*:0]const u8,
        ptr: *const u8,
    };
    var array: [3:0]u8 = .{ 1, 2, 3 };
    const holder = ManyHolder{ .data = &array, .ptr = &array[1] };
    var tm = TestBuf(128){};
    tm.init();
    try std.testing.expectError(error.SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED, tm.rw.serialize(&holder, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {}));
}

const OrderedCustomFields = struct {
    first: u16,
    third: u16,
    second: u8,
    fourth: u8,

    pub const SERIAL = struct {
        pub const fields = struct {
            // Custom handlers intentionally use a different order than the struct fields.
            pub const third = struct {
                pub fn serialize(self: *const u16, parent: *const OrderedCustomFields, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
                    const value = self.* + @as(u16, parent.second);
                    _ = try ser.write_type(u16, .LITTLE_ENDIAN, &value);
                }
                pub fn deserialize(self: *u16, parent: *OrderedCustomFields, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
                    // This is valid because every automatic field is decoded before custom fields.
                    var value: u16 = undefined;
                    _ = try de.read_type(u16, .LITTLE_ENDIAN, &value);
                    self.* = value - @as(u16, parent.second);
                }
            };
            pub const first = struct {
                pub fn serialize(self: *const u16, parent: *const OrderedCustomFields, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
                    _ = parent;
                    const value = self.* + 1;
                    _ = try ser.write_type(u16, .LITTLE_ENDIAN, &value);
                }
                pub fn deserialize(self: *u16, parent: *OrderedCustomFields, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
                    _ = parent;
                    var value: u16 = undefined;
                    _ = try de.read_type(u16, .LITTLE_ENDIAN, &value);
                    self.* = value - 1;
                }
            };
        };
    };
};

test "Serializer -> automatic fields precede custom fields in SERIAL.fields order" {
    const value = OrderedCustomFields{ .first = 0x0102, .second = 0xAA, .third = 0x7530, .fourth = 0xBB };
    var t = TestBuf(32){};
    t.init();
    try t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    // Automatic second/fourth, then custom third/first in SERIAL.fields declaration order.
    try std.testing.expectEqualSlices(u8, &[_]u8{ 0xAA, 0xBB, 0xDA, 0x75, 0x03, 0x01 }, t.bytes());
    var decoded: OrderedCustomFields = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(value.first, decoded.first);
    try std.testing.expectEqual(value.second, decoded.second);
    try std.testing.expectEqual(value.third, decoded.third);
    try std.testing.expectEqual(value.fourth, decoded.fourth);
}

const LimitTamperChild = struct {
    pub const SERIAL = struct {
        pub fn serialize(self: *const LimitTamperChild, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
            _ = self;
            const rw = ser.byte_reader_writer();
            rw.lower_limit = 0;
            rw.upper_limit = std.math.maxInt(@TypeOf(rw.upper_limit));
        }
        pub fn deserialize(self: *LimitTamperChild, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
            _ = self;
            const rw = de.byte_reader_writer();
            rw.lower_limit = 0;
            rw.upper_limit = std.math.maxInt(@TypeOf(rw.upper_limit));
        }
    };
};

const LimitCheckChild = struct {
    value: u8,

    fn check_limits(rw: anytype) anyerror!void {
        if (rw.lower_limit != 2 or rw.upper_limit != 16) return error.CUSTOM_LIMITS_NOT_RESTORED;
    }

    pub const SERIAL = struct {
        pub fn serialize(self: *const LimitCheckChild, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
            try check_limits(ser.byte_reader_writer());
            _ = try ser.write_type(u8, .LITTLE_ENDIAN, &self.value);
        }
        pub fn deserialize(self: *LimitCheckChild, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
            try check_limits(de.byte_reader_writer());
            _ = try de.read_type(u8, .LITTLE_ENDIAN, &self.value);
        }
    };
};

test "Serializer -> custom codec limit changes are scoped to each invocation" {
    const LimitedRW = ByteReaderWriter(L.LIST_DEF, .{
        .MODE = .READER_WRITER_FIXED,
        .INCLUDE_LOWER_LIMIT = true,
        .INCLUDE_UPPER_LIMIT = true,
    });
    const Parent = struct {
        tamper: LimitTamperChild,
        check: LimitCheckChild,
    };
    const value = Parent{ .tamper = .{}, .check = .{ .value = 0x5A } };
    var buf: [32]u8 = @splat(0);
    var list = L.from_slice_set_empty(buf[0..]);
    var writer = LimitedRW.init(&list, {}, {}, .{ .lower_limit = 2, .upper_limit = 16 });
    writer.local_write_pos = 2;
    try writer.serialize(&value, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u8, 0x5A), buf[2]);
    try std.testing.expectEqual(@as(u32, 2), writer.lower_limit);
    try std.testing.expectEqual(@as(u32, 16), writer.upper_limit);

    var decoded: Parent = undefined;
    var reader = LimitedRW.init(&list, {}, {}, .{ .lower_limit = 2, .upper_limit = 16 });
    reader.local_read_pos = 2;
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(value.check.value, decoded.check.value);
    try std.testing.expectEqual(@as(u32, 2), reader.lower_limit);
    try std.testing.expectEqual(@as(u32, 16), reader.upper_limit);
}

const AlignCustom = struct {
    a: u16,
    b: u16,
    pub const SERIAL = struct {
        pub fn serialize(self: *const AlignCustom, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
            _ = try ser.write_type(u16, .LITTLE_ENDIAN, &self.a);
            _ = try ser.skip_to_align(4);
            _ = try ser.write_type(u16, .LITTLE_ENDIAN, &self.b);
        }
        pub fn deserialize(self: *AlignCustom, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
            _ = try de.read_type(u16, .LITTLE_ENDIAN, &self.a);
            _ = try de.skip_to_align(4);
            _ = try de.read_type(u16, .LITTLE_ENDIAN, &self.b);
        }
    };
};

test "Serializer -> align conveniences forward to the ByteReaderWriter" {
    var t = TestBuf(16){};
    t.init();
    @memset(&t.buf, 0);
    const value = AlignCustom{ .a = 0x0102, .b = 0x0304 };
    try t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    // u16 at 0..2, two align pad bytes to reach position 4, u16 at 4..6.
    try std.testing.expectEqualSlices(u8, &[_]u8{ 0x02, 0x01, 0x00, 0x00, 0x04, 0x03 }, t.bytes());

    var reader = RW.init(&t.list, {}, {}, .{});
    reader.local_write_pos = 0;
    var decoded: AlignCustom = undefined;
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(value.a, decoded.a);
    try std.testing.expectEqual(value.b, decoded.b);
}

const OpEncodingFields = struct {
    auto_le: u16,
    manual: u16,
    be: u16,
    varint: u32,
    zigzag: i16,
    nested: struct {
        a: u16,
        arr: [2]u16,
    },
    list: []const u16,

    pub const SERIAL = struct {
        pub const fields = struct {
            pub const manual = struct {
                pub fn serialize(self: *const u16, parent: *const OpEncodingFields, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
                    _ = parent;
                    const value = self.* + 1;
                    _ = try ser.write_type(u16, .LITTLE_ENDIAN, &value);
                }
                pub fn deserialize(self: *u16, parent: *OpEncodingFields, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
                    _ = parent;
                    var value: u16 = undefined;
                    _ = try de.read_type(u16, .LITTLE_ENDIAN, &value);
                    self.* = value - 1;
                }
            };
            pub const be = BRW.OpEncoding.BIG_ENDIAN;
            pub const varint = BRW.OpEncoding.VARINT;
            pub const zigzag = BRW.OpEncoding.VARINT_ZIGZAG;
            pub const nested = BRW.OpEncoding.BIG_ENDIAN;
            pub const list = BRW.OpEncoding.BIG_ENDIAN;
        };
    };
};

const OpEncodingUnion = union(enum) {
    small: u8,
    big: u16,

    pub const SERIAL = struct {
        pub const fields = struct {
            pub const big = BRW.OpEncoding.BIG_ENDIAN;
        };
    };
};

test "Serializer -> SERIAL.fields accepts OpEncoding values" {
    const nums = [_]u16{ 0x0708, 0x090A };
    const value = OpEncodingFields{
        .auto_le = 0x1234,
        .manual = 0x0010,
        .be = 0x1234,
        .varint = 300,
        .zigzag = -2,
        .nested = .{ .a = 0x0102, .arr = .{ 0x0304, 0x0506 } },
        .list = &nums,
    };
    var t = TestBuf(128){};
    t.init();
    try t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    const expected = [_]u8{
        0x34, 0x12,
        0x12, 0x34,
        0xAC, 0x02,
        0x03, 0x01,
        0x02, 0x03,
        0x04, 0x05,
        0x06, 0x02,
        0x07, 0x08,
        0x09, 0x0A,
        0x11, 0x00,
    };
    try std.testing.expectEqualSlices(u8, &expected, t.bytes());

    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    var decoded: OpEncodingFields = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(value.auto_le, decoded.auto_le);
    try std.testing.expectEqual(value.manual, decoded.manual);
    try std.testing.expectEqual(value.be, decoded.be);
    try std.testing.expectEqual(value.varint, decoded.varint);
    try std.testing.expectEqual(value.zigzag, decoded.zigzag);
    try std.testing.expectEqual(value.nested.a, decoded.nested.a);
    try std.testing.expectEqualSlices(u16, &value.nested.arr, &decoded.nested.arr);
    try std.testing.expectEqualSlices(u16, value.list, decoded.list);

    const union_value = OpEncodingUnion{ .big = 0x1234 };
    var tu = TestBuf(16){};
    tu.init();
    try tu.rw.serialize(&union_value, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &[_]u8{ 1, 0x12, 0x34 }, tu.bytes());
    var decoded_union: OpEncodingUnion = undefined;
    var union_reader = RW.init(&tu.list, {}, {}, .{});
    try union_reader.deserialize(&decoded_union, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u16, 0x1234), decoded_union.big);
}

test "Serializer -> automatic reads are strict without FORCE_STRICT_READS" {
    const PlainRW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_WRITER_FIXED });
    const VarintValue = struct {
        value: u32,
        pub const SERIAL = struct {
            pub const fields = struct {
                pub const value = BRW.OpEncoding.VARINT;
            };
        };
    };
    const cases = .{
        .{ bool, @as([]const u8, &[_]u8{2}), error.BYTE_READER_INVALID_BOOL_VALUE },
        .{ u3, @as([]const u8, &[_]u8{0xFF}), error.BYTE_READER_NON_CANONICAL_PADDING_BITS },
        .{ [2]bool, @as([]const u8, &[_]u8{ 1, 2 }), error.BYTE_READER_INVALID_BOOL_VALUE },
        .{ [2]u3, @as([]const u8, &[_]u8{ 1, 0xFF }), error.BYTE_READER_NON_CANONICAL_PADDING_BITS },
        .{ VarintValue, @as([]const u8, &[_]u8{ 0x80, 0x00 }), error.BYTE_READER_OVERLONG_VARINT },
    };
    inline for (cases) |case| {
        var buf: [8]u8 = undefined;
        var list = L.from_slice_set_empty(buf[0..]);
        for (case[1]) |b| list.append_one_assume_cap(b);
        var reader = PlainRW.init(&list, {}, {}, .{});
        var out: case[0] = undefined;
        try std.testing.expectError(case[2], reader.deserialize(&out, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));
    }

    // Error names are length-delimited strings, not slices subject to the element budget.
    var t = TestBuf(16){};
    t.init();
    const err_val: TestErr = error.Foo;
    try t.rw.serialize(&err_val, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var reader = PlainRW.init(&t.list, {}, {}, .{});
    var decoded: TestErr = undefined;
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .{ .max_slice_elements = 0 }, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(TestErr.Foo, decoded);
}

test "Serializer -> over-aligned root aliases retain destination alignment" {
    const OverAlignedRoot = struct {
        value: u32,
        self: ?*align(32) @This(),
    };
    var root: OverAlignedRoot align(32) = .{ .value = 77, .self = null };
    root.self = &root;
    var t = TestBuf(64){};
    t.init();
    try t.rw.serialize(&root, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});

    var decoded: OverAlignedRoot align(32) = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u32, 77), decoded.value);
    try std.testing.expectEqual(&decoded, decoded.self.?);
}

test "Serializer -> sentinel elements belong to recorded slice extents" {
    const SliceHolder = struct {
        data: [:0]const u8,
        ptr: *const u8,
    };
    var slice_array: [2:0]u8 = .{ 1, 2 };
    const slice_holder = SliceHolder{ .data = &slice_array, .ptr = &slice_array[2] };
    var ts = TestBuf(64){};
    ts.init();
    try std.testing.expectError(error.SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED, ts.rw.serialize(&slice_holder, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {}));

    const ManyHolder = struct {
        data: [*:0]const u8,
        ptr: *const u8,
    };
    var many_array: [2:0]u8 = .{ 3, 4 };
    const many_holder = ManyHolder{ .data = &many_array, .ptr = &many_array[2] };
    var tm = TestBuf(64){};
    tm.init();
    try std.testing.expectError(error.SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED, tm.rw.serialize(&many_holder, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {}));
}

test "Serializer -> bulk scalar aggregates preserve canonical bytes" {
    const Bulk = struct {
        bools: @Vector(3, bool),
        narrow: @Vector(2, u3),
        values: [2]u16,
    };
    const value = Bulk{
        .bools = .{ true, false, true },
        .narrow = .{ 5, 2 },
        .values = .{ 0x1234, 0xABCD },
    };
    var t = TestBuf(32){};
    t.init();
    try t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &[_]u8{ 1, 0, 1, 5, 2, 0x34, 0x12, 0xCD, 0xAB }, t.bytes());

    var decoded: Bulk = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(value.bools, decoded.bools);
    try std.testing.expectEqual(value.narrow, decoded.narrow);
    try std.testing.expectEqualSlices(u16, &value.values, &decoded.values);
}

test "Serializer -> foreign-endian scalar arrays match scalar reference including tails" {
    const ForeignArrays = struct {
        ints: [21]u32,
        floats: [21]f32,
        pub const SERIAL = struct {
            pub const fields = struct {
                pub const ints = BRW.OpEncoding.FOREIGN_ENDIAN;
                pub const floats = BRW.OpEncoding.FOREIGN_ENDIAN;
            };
        };
    };
    var value: ForeignArrays = undefined;
    for (&value.ints, 0..) |*v, i| {
        v.* = @as(u32, @intCast(i)) *% 0x9E3779B1 +% 0x12345678;
    }
    for (&value.floats, 0..) |*v, i| {
        const bits: u32 = switch (i) {
            0 => 0x80000000,
            1 => 0x7FC12345,
            else => @as(u32, @intCast(i)) *% 0x00020301 +% 0x3F800000,
        };
        v.* = @bitCast(bits);
    }

    var vectorized = TestBuf(512){};
    vectorized.init();
    try vectorized.rw.serialize(&value, .{ .PLAIN = {} }, {}, .{}, NoTempSource, NoTempAdapter{}, {});
    var scalar = TestBuf(512){};
    scalar.init();
    for (&value.ints) |*v| _ = try scalar.rw.write_type(u32, .FOREIGN_ENDIAN, v);
    for (&value.floats) |*v| _ = try scalar.rw.write_type(f32, .FOREIGN_ENDIAN, v);
    try std.testing.expectEqualSlices(u8, scalar.bytes(), vectorized.bytes());

    var decoded: ForeignArrays = undefined;
    var reader = RW.init(&vectorized.list, {}, {}, .{});
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u32, &value.ints, &decoded.ints);
    for (&value.floats, &decoded.floats) |expected, actual| {
        try std.testing.expectEqual(@as(u32, @bitCast(expected)), @as(u32, @bitCast(actual)));
    }
}
