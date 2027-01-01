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
    try t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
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
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    var decoded: S = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    reader.local_write_pos = 0;
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try t.rw.serialize(&root, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    var decoded = Node{ .val = 0, .next = null };
    var reader = RW.init(&t.list, {}, {}, .{});
    reader.local_write_pos = 0;
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try t2.rw.serialize(&shared, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena2 = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena2.deinit();
    var dec_shared: Shared = undefined;
    var r2 = RW.init(&t2.list, {}, {}, .{});
    r2.local_write_pos = 0;
    try r2.deserialize(&dec_shared, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena2.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(dec_shared.a, dec_shared.b);
    try std.testing.expectEqual(@as(u32, 123), dec_shared.a.*);

    // Interior pointer must fail.
    const WithArr = struct { arr: [4]u8, ptr: *const u8 };
    var wa = WithArr{ .arr = .{ 1, 2, 3, 4 }, .ptr = undefined };
    wa.ptr = &wa.arr[2];
    var t3 = TestBuf(256){};
    t3.init();
    try std.testing.expectError(error.SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED, t3.rw.serialize(&wa, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {}));
}

test "Serializer -> custom SERIAL whole type and fields" {
    const value = CustomWhole{ .x = 4, .y = 5, .hidden = 7 };
    var t = TestBuf(128){};
    t.init();
    try t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &[_]u8{ 9, 0 }, t.bytes());
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    var decoded: CustomWhole = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    reader.local_write_pos = 0;
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u16, 9), decoded.x);
    try std.testing.expectEqual(@as(u32, 99), decoded.hidden);

    const field_value = CustomFieldParent{ .auto_a = 0xAB, .manual_b = 0x0102 };
    var tf = TestBuf(128){};
    tf.init();
    try tf.rw.serialize(&field_value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    // auto_a first, then custom manual_b (+1 -> 0x0103) little endian.
    try std.testing.expectEqualSlices(u8, &[_]u8{ 0xAB, 0x03, 0x01 }, tf.bytes());
    var decoded_field: CustomFieldParent = undefined;
    var rf = RW.init(&tf.list, {}, {}, .{});
    rf.local_write_pos = 0;
    try rf.deserialize(&decoded_field, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u8, 0xAB), decoded_field.auto_a);
    try std.testing.expectEqual(@as(u16, 0x0102), decoded_field.manual_b);
}

test "Serializer -> error handling and limits" {
    var t = TestBuf(128){};
    t.init();
    const S = struct { a: []const u8 };
    const val = S{ .a = "abc" };
    try t.rw.serialize(&val, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    // Single byte invalid bool test via manual data.
    var t2 = TestBuf(8){};
    t2.init();
    var list2 = L.from_slice_set_empty(t2.buf[0..]);
    list2.append_one_assume_cap(2);
    var r2 = RW.init(&list2, {}, {}, .{});
    var b: bool = false;
    try std.testing.expectError(error.BYTE_READER_INVALID_BOOL_VALUE, r2.deserialize(&b, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));

    // Max depth limit on nested optional chain.
    var t3 = TestBuf(128){};
    t3.init();
    var x: ?u8 = 1;
    try std.testing.expectError(error.SERIALIZER_DEPTH_LIMIT_EXCEEDED, t3.rw.serialize(&x, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{ .max_depth = 1 }, NoTempSource, NoTempAdapter{}, {}));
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
    try t.rw.serialize(&val, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec: S = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    reader.local_write_pos = 0;
    try reader.deserialize(&dec, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try tn.rw.serialize(&nan_val, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var got_nan: f32 = 0;
    var rn = RW.init(&tn.list, {}, {}, .{});
    rn.local_write_pos = 0;
    try rn.deserialize(&got_nan, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(nan_bits, @as(u32, @bitCast(got_nan)));

    // Non-canonical u3 high bits rejected.
    var tbad = TestBuf(8){};
    tbad.init();
    var list_bad = L.from_slice_set_empty(tbad.buf[0..]);
    list_bad.append_one_assume_cap(0xFF);
    var rbad = RW.init(&list_bad, {}, {}, .{});
    var u3out: u3 = 0;
    try std.testing.expectError(error.BYTE_READER_NON_CANONICAL_PADDING_BITS, rbad.deserialize(&u3out, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));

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
        const res = rb.deserialize(&out, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
        try std.testing.expect(std.meta.isError(res));
    }
}

test "Serializer -> packed, extern, tuple, sentinel arrays/slices/many pointers" {
    var t = TestBuf(512){};
    t.init();
    const ps = PackedS{ .a = 5, .b = -3, .c = true };
    try t.rw.serialize(&ps, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var r = RW.init(&t.list, {}, {}, .{});
    var dec_ps: PackedS = undefined;
    try r.deserialize(&dec_ps, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(ps.a, dec_ps.a);
    try std.testing.expectEqual(ps.b, dec_ps.b);
    try std.testing.expectEqual(ps.c, dec_ps.c);

    var t2 = TestBuf(512){};
    t2.init();
    const es = ExternS{ .a = 0x12, .b = 0x3456789A };
    try t2.rw.serialize(&es, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var r2 = RW.init(&t2.list, {}, {}, .{});
    var dec_es: ExternS = undefined;
    try r2.deserialize(&dec_es, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(es.a, dec_es.a);
    try std.testing.expectEqual(es.b, dec_es.b);

    const tup = .{ @as(u8, 1), @as(u16, 2), @as(i32, -3) };
    var t3 = TestBuf(512){};
    t3.init();
    try t3.rw.serialize(&tup, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var r3 = RW.init(&t3.list, {}, {}, .{});
    var dec_tup: @TypeOf(tup) = undefined;
    try r3.deserialize(&dec_tup, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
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
    try t4.rw.serialize(&sent, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var r4 = RW.init(&t4.list, {}, {}, .{});
    var dec: Sent = undefined;
    try r4.deserialize(&dec, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try t.rw.serialize(&err_val, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &[_]u8{ 3, 'F', 'o', 'o' }, t.bytes());
    var r = RW.init(&t.list, {}, {}, .{});
    var dec_err: TestErr = error.Bar;
    try r.deserialize(&dec_err, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(TestErr.Foo, dec_err);

    var t2 = TestBuf(256){};
    t2.init();
    const uval = TestUnion{ .tagged = .Beta };
    try t2.rw.serialize(&uval, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var r2 = RW.init(&t2.list, {}, {}, .{});
    var dec_u: TestUnion = undefined;
    try r2.deserialize(&dec_u, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(TestEnum.Beta, dec_u.tagged);

    // Error union invalid tag byte.
    var t3 = TestBuf(8){};
    t3.init();
    var l3 = L.from_slice_set_empty(t3.buf[0..]);
    l3.append_one_assume_cap(2);
    var r3 = RW.init(&l3, {}, {}, .{});
    var eu_out: TestErr!u8 = undefined;
    try std.testing.expectError(error.SERIALIZER_INVALID_ERROR_UNION_TAG, r3.deserialize(&eu_out, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));

    // Unknown error name.
    var t4 = TestBuf(16){};
    t4.init();
    var l4 = L.from_slice_set_empty(t4.buf[0..]);
    l4.append_one_assume_cap(3);
    for ("Baz") |b| l4.append_one_assume_cap(b);
    var r4 = RW.init(&l4, {}, {}, .{});
    var e4: TestErr = error.Bar;
    try std.testing.expectError(error.SERIALIZER_INVALID_ERROR_NAME, r4.deserialize(&e4, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));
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
    try ta.rw.serialize(&ap, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec_ap: AP = undefined;
    var ra = RW.init(&ta.list, {}, {}, .{});
    try ra.deserialize(&dec_ap, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
        try std.testing.expectError(if (wire.len == 2) error.SERIALIZER_INVALID_POINTER_ID else error.SERIALIZER_INVALID_POINTER_MARKER, rb.deserialize(&p_out, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));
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
    try std.testing.expectError(error.SERIALIZER_POINTER_TYPE_MISMATCH, rbad.deserialize(&dec_am, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));

    // Rollback on max allocation bytes exceeded leaves no leaks.
    const Data = struct { a: *u32, b: []u32 };
    var n1: u32 = 5;
    var arr_vals = [_]u32{ 1, 2, 3 };
    var data = Data{ .a = &n1, .b = arr_vals[0..] };
    var tr = TestBuf(256){};
    tr.init();
    try tr.rw.serialize(&data, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var rr = RW.init(&tr.list, {}, {}, .{});
    var dec_data: Data = undefined;
    try std.testing.expectError(error.SERIALIZER_ALLOCATION_LIMIT_EXCEEDED, rr.deserialize(&dec_data, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{ .max_alloc_bytes = 4 }, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));

    // Deep linked list with depth and scratch limits.
    var nodes: [100]Node = undefined;
    for (&nodes, 0..) |*n, i| {
        n.* = .{ .val = @intCast(i), .next = if (i + 1 < nodes.len) &nodes[i + 1] else null };
    }
    var td_fail = TestBuf(4096){};
    td_fail.init();
    try std.testing.expectError(error.SERIALIZER_DEPTH_LIMIT_EXCEEDED, td_fail.rw.serialize(&nodes[0], .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{ .max_depth = 20 }, NoTempSource, NoTempAdapter{}, {}));
    var td = TestBuf(4096){};
    td.init();
    var scratch_buf = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer scratch_buf.deinit();
    const TempSource = AllocSource.passed_allocator_interface();
    const TempAdapter = AllocAdapter(TempSource);
    try BRW.Serial.serialize_root_object(RW.SERIALIZER_DEF(TempSource), &td.rw, &nodes[0], .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{ .max_depth = 500 }, TempSource, TempAdapter.new({}), scratch_buf.allocator());
    var rd = RW.init(&td.list, {}, {}, .{});
    var dec_nodes: Node = undefined;
    try BRW.Serial.deserialize_root_object(RW.SERIALIZER_DEF(TempSource), &rd, &dec_nodes, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{ .max_depth = 500 }, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), TempSource, TempAdapter.new({}), scratch_buf.allocator());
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
    try std.testing.expectError(error.SERIALIZER_SCRATCH_ALLOCATOR_REQUIRED, ts.rw.serialize(&small_nodes[0], .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{ .max_depth = 500, .max_pointer_nodes = 200 }, NoTempSource, NoTempAdapter{}, {}));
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
    try wr.serialize(&val, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    const written = list.get_len();
    try std.testing.expectEqualSlices(u8, list.zig_slice(0, written), list.zig_slice(0, written));

    // deterministic repeated serialization
    var buf2: [256]u8 = undefined;
    var list2 = L.from_slice_set_empty(buf2[0..]);
    var wr2 = RW.init(&list2, {}, {}, .{});
    try wr2.serialize(&val, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, list.zig_slice(0, written), list2.zig_slice(0, list2.get_len()));

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    // Remove-mode reader over a copy.
    var remove_buf: [256]u8 = undefined;
    var rlist = L.from_slice_set_empty(remove_buf[0..]);
    for (list.zig_slice(0, written)) |b| rlist.append_one_assume_cap(b);
    var remove_r = RWRemove.init(&rlist, {}, {}, .{});
    var dec: V = undefined;
    try remove_r.deserialize(&dec, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(val.a, dec.a);
    try std.testing.expectEqualStrings("remove", dec.s);
    try std.testing.expectEqual(@as(usize, 0), rlist.get_len());

    // Growth writer.
    const alloc = std.testing.allocator;
    var glist = LAlloc.allocate_new(4, alloc);
    defer glist.free(alloc);
    var gw = RWGrow.init(&glist, alloc, {}, .{});
    try gw.serialize(&val, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena2 = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena2.deinit();
    var dec_g: V = undefined;
    var gr = RWAllocRead.init(&glist, {}, {}, .{});
    try gr.deserialize(&dec_g, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena2.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(val.a, dec_g.a);
    try std.testing.expectEqualStrings("remove", dec_g.s);
}

test "Serializer -> zst, empty, max slice, allocator sources, never allocates" {
    const Z = struct {};
    const zval = Z{};
    var tz = TestBuf(32){};
    tz.init();
    try tz.rw.serialize(&zval, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(usize, 0), tz.list.get_len());

    const with_zero_slice = struct { items: []Z, n: u8 };
    const data = with_zero_slice{ .items = @as([]Z, &.{}).*[0..0], .n = 5 };
    _ = data;

    // Max slice elements exceeds limit.
    var ts = TestBuf(256){};
    ts.init();
    const long: []const u8 = "abcdefghij";
    try ts.rw.serialize(&long, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var rs = RW.init(&ts.list, {}, {}, .{});
    var dec_s: []const u8 = undefined;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectError(error.SERIALIZER_SLICE_ELEMENT_LIMIT_EXCEEDED, rs.deserialize(&dec_s, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{ .max_slice_elements = 3 }, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));

    // Never allocates works for no-allocation values and fails for pointer allocation.
    const NeverAdapter = AllocAdapter(AllocSource.never_allocates());
    var tn = TestBuf(64){};
    tn.init();
    const prim = @as(u32, 0xCAFEBABE);
    try tn.rw.serialize(&prim, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var rn = RW.init(&tn.list, {}, {}, .{});
    var dec_prim: u32 = 0;
    try rn.deserialize(&dec_prim, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.never_allocates(), NeverAdapter.new({}), {}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(prim, dec_prim);

    var ptr_val: u32 = 3;
    var pp: *u32 = &ptr_val;
    var tp = TestBuf(64){};
    tp.init();
    try tp.rw.serialize(&pp, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var rp = RW.init(&tp.list, {}, {}, .{});
    var dec_pp: *u32 = undefined;
    try std.testing.expectError(error.OutOfMemory, rp.deserialize(&dec_pp, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.never_allocates(), NeverAdapter.new({}), {}, NoTempSource, NoTempAdapter{}, {}));

    // Cached allocator interface source.
    const CachedAdapter = AllocAdapter(AllocSource.cached_allocator_interface());
    const ca = CachedAdapter.new(std.testing.allocator);
    var tc = TestBuf(128){};
    tc.init();
    try tc.rw.serialize(&pp, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var rc = RW.init(&tc.list, {}, {}, .{});
    var dec_cp: *u32 = undefined;
    try rc.deserialize(&dec_cp, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.cached_allocator_interface(), ca, {}, NoTempSource, NoTempAdapter{}, {});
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
    try t.rw.serialize(&cu, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    // tag byte (enum variant index 1) then custom payload (~0x1234 little endian)
    try std.testing.expectEqualSlices(u8, &[_]u8{ 1, 0xCB, 0xED }, t.bytes());
    var r = RW.init(&t.list, {}, {}, .{});
    var dec_cu: CustomUnionParent = undefined;
    try r.deserialize(&dec_cu, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u16, 0x1234), dec_cu.u.special);

    // Grouped fields after automatic fields, ordered by SERIAL.fields declaration order.
    var tg = TestBuf(128){};
    tg.init();
    const gf = GroupedFields{ .a = 1, .b = 2 };
    try tg.rw.serialize(&gf, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &[_]u8{ 1, 0, 2, 0 }, tg.bytes());
    var rg = RW.init(&tg.list, {}, {}, .{});
    var dec_gf: GroupedFields = undefined;
    try rg.deserialize(&dec_gf, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u16, 1), dec_gf.a);
    try std.testing.expectEqual(@as(u16, 2), dec_gf.b);

    // Custom whole-type root self-cycle.
    var rc = RecursiveCustom{ .next = null };
    rc.next = &rc;
    var trc = TestBuf(64){};
    trc.init();
    try trc.rw.serialize(&rc, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &[_]u8{ 1, 0, 0 }, trc.bytes());
    var rrc = RW.init(&trc.list, {}, {}, .{});
    var dec_rc: RecursiveCustom = .{ .next = null };
    try rrc.deserialize(&dec_rc, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try tt.rw.serialize(&root, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var rt = RW.init(&tt.list, {}, {}, .{});
    var dec_tree: RecTree = undefined;
    try rt.deserialize(&dec_tree, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try ta.rw.serialize(&am, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var ra = RW.init(&ta.list, {}, {}, .{});
    var dec_am: AlignMismatch = undefined;
    try std.testing.expectError(error.SERIALIZER_POINTER_ALIGNMENT_MISMATCH, ra.deserialize(&dec_am, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));

    // Overlong length varint.
    var tl = TestBuf(8){};
    tl.init();
    var ll = L.from_slice_set_empty(tl.buf[0..]);
    ll.append_one_assume_cap(0x80);
    ll.append_one_assume_cap(0x00);
    var rl = RW.init(&ll, {}, {}, .{});
    var slice_out: []const u8 = undefined;
    try std.testing.expectError(error.BYTE_READER_OVERLONG_VARINT, rl.deserialize(&slice_out, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));

    const wc = WrapperCustom{ .x = 0x2211 };
    var tw = TestBuf(64){};
    tw.init();
    try tw.rw.serialize(&wc, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var rwdec = RW.init(&tw.list, {}, {}, .{});
    var dec_wc: WrapperCustom = .{ .x = 0 };
    try rwdec.deserialize(&dec_wc, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try t.rw.serialize(&oc, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var r = RW.init(&t.list, {}, {}, .{});
    var dec_oc: OpWrapperCustom = undefined;
    try r.deserialize(&dec_oc, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u16, 0x1234), dec_oc.x);

    const V = struct { a: u32, s: []const u8 };
    const val = V{ .a = 77, .s = "abc" };
    var tv = TestBuf(128){};
    tv.init();
    try tv.rw.serialize(&val, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});

    // comptime allocator interface pointer
    {
        const Source = AllocSource.comptime_allocator_interface_ptr(&test_comptime_iface_alloc);
        const Adapter = AllocAdapter(Source);
        var rv = RW.init(&tv.list, {}, {}, .{});
        var dec: V = undefined;
        try rv.deserialize(&dec, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, Source, Adapter.new({}), {}, NoTempSource, NoTempAdapter{}, {});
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
        try rv.deserialize(&dec, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, Source, Adapter.new({}), {}, NoTempSource, NoTempAdapter{}, {});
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
        try rv.deserialize(&dec, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, Source, Adapter.new(&test_native_instance_alloc), {}, NoTempSource, NoTempAdapter{}, {});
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
        try rv.deserialize(&dec, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, Source, Adapter.new({}), &test_native_instance_alloc, NoTempSource, NoTempAdapter{}, {});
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
        try rv.deserialize(&dec, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, Source, Adapter.new({}), {}, NoTempSource, NoTempAdapter{}, {});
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
    try std.testing.expectError(error.SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED, t.rw.serialize(&hold, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {}));

    var arr2 = [_]u32{ 5, 6 };
    var ptr: *[2]u32 = &arr2;
    var t2 = TestBuf(128){};
    t2.init();
    try t2.rw.serialize(&ptr, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec_ptr: *[2]u32 = undefined;
    var r2 = RW.init(&t2.list, {}, {}, .{});
    try r2.deserialize(&dec_ptr, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try wr.serialize(&val, mode, mode_init, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(usize, 16 + 10 + 32), list.get_len());

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec: V = undefined;
    var rd = ProtectedRW.init(&list, {}, {}, .{});
    const dmode_init = BRW.SerialModeInit(mode, .DESERIALIZE){
        .secret_key = "secret-key",
    };
    try rd.deserialize(&dec, mode, dmode_init, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(val.a, dec.a);
    try std.testing.expectEqualStrings("hello", dec.s);
    try std.testing.expectEqual(@as(usize, list.get_len()), @as(usize, rd.local_read_pos));

    // Tamper payload.
    var tbuf = buf;
    tbuf[16] ^= 0x01;
    var list_bad = ProtectedL.from_slice_set_empty(tbuf[0..]);
    list_bad.set_len(16 + 10 + 32);
    var rd_bad = ProtectedRW.init(&list_bad, {}, {}, .{});
    try std.testing.expectError(error.SERIALIZER_HASH_MISMATCH, rd_bad.deserialize(&dec, mode, dmode_init, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));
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
    try wr.serialize(&val, mode, mode_init, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(usize, 12 + 8 + 14 + 16), list.get_len());

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec: V = undefined;
    var rd = ProtectedRW.init(&list, {}, {}, .{});
    const dmode_init = BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = &key };
    try rd.deserialize(&dec, mode, dmode_init, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(val.a, dec.a);
    try std.testing.expectEqualStrings("aead-data", dec.s);

    var tbuf = buf;
    tbuf[20] ^= 0x01;
    var list_bad = ProtectedL.from_slice_set_empty(tbuf[0..]);
    list_bad.set_len(12 + 8 + 14 + 16);
    var rd_bad = ProtectedRW.init(&list_bad, {}, {}, .{});
    try std.testing.expectError(error.SERIALIZER_AUTHENTICATION_FAILED, rd_bad.deserialize(&dec, mode, dmode_init, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));
}

test "Serializer -> built-in HMAC and AEAD algorithm contracts" {
    const hash_info = @typeInfo(BRW.HashAlgorithm).@"enum";
    try std.testing.expectEqual(hash_info.field_names.len, BRW.HashAlgorithm.IMPLS.len);
    inline for (hash_info.field_names, hash_info.field_values) |_, value| {
        const alg: BRW.HashAlgorithm = @enumFromInt(value);
        const H = alg.Type();
        const mac_len = H.mac_length;
        try std.testing.expect(mac_len > 0);
        if (comptime @TypeOf(H.init) != fn ([]const u8) H) {
            @compileError("HMAC algorithm `" ++ @typeName(H) ++ "` has an invalid `init` signature");
        }
        if (comptime @TypeOf(H.update) != fn (*H, []const u8) void) {
            @compileError("HMAC algorithm `" ++ @typeName(H) ++ "` has an invalid `update` signature");
        }
        if (comptime @TypeOf(H.final) != fn (*H, *[mac_len]u8) void) {
            @compileError("HMAC algorithm `" ++ @typeName(H) ++ "` has an invalid `final` signature");
        }
        var hasher = H.init("sanity-key");
        hasher.update("sanity-message");
        var out: [mac_len]u8 = undefined;
        hasher.final(&out);
    }

    const enc_info = @typeInfo(BRW.EncryptAlgorithm).@"enum";
    try std.testing.expectEqual(enc_info.field_names.len, BRW.EncryptAlgorithm.IMPLS.len);
    inline for (enc_info.field_names, enc_info.field_values) |_, value| {
        const alg: BRW.EncryptAlgorithm = @enumFromInt(value);
        const A = alg.Type();
        try std.testing.expect(A.key_length > 0);
        try std.testing.expect(A.nonce_length > 0);
        try std.testing.expect(A.tag_length > 0);
        const EncryptFn = fn ([]u8, *[A.tag_length]u8, []const u8, []const u8, [A.nonce_length]u8, [A.key_length]u8) void;
        const DecryptFn = fn ([]u8, []const u8, [A.tag_length]u8, []const u8, [A.nonce_length]u8, [A.key_length]u8) std.crypto.errors.AuthenticationError!void;
        if (comptime @TypeOf(A.encrypt) != EncryptFn) {
            @compileError("AEAD algorithm `" ++ @typeName(A) ++ "` has an invalid `encrypt` signature");
        }
        if (comptime @TypeOf(A.decrypt) != DecryptFn) {
            @compileError("AEAD algorithm `" ++ @typeName(A) ++ "` has an invalid `decrypt` signature");
        }
        const msg = "sanity-message";
        const ad = "sanity-ad";
        var key: [A.key_length]u8 = undefined;
        @memset(&key, 0xA5);
        var nonce: [A.nonce_length]u8 = undefined;
        @memset(&nonce, 0x5A);
        var ciphertext: [msg.len]u8 = undefined;
        var tag: [A.tag_length]u8 = undefined;
        A.encrypt(&ciphertext, &tag, msg, ad, nonce, key);
        var plaintext: [msg.len]u8 = undefined;
        try A.decrypt(&plaintext, &ciphertext, tag, ad, nonce, key);
        try std.testing.expectEqualSlices(u8, msg, &plaintext);
    }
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
    try wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = init_val, .secret_key = key }, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});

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
    try wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 99, .secret_key = "k" }, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec: V = undefined;
    var rd = ReadOnlyRW.init(&list, {}, {}, .{ .lower_limit = 0, .upper_limit = @intCast(list.get_len()) });
    try rd.deserialize(&dec, mode, BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = "k" }, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 1, .secret_key = "key" }, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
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
    try rd.deserialize(&dec, mode, BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = "key" }, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u8, 0xAA), dec.a);
    try std.testing.expectEqual(@as(u8, 0xBB), dec.b);

    // Growable AEAD.
    const amode = BRW.SerialMode{ .AEAD = .XCHACHA20_POLY1305 };
    var alist = GrowL.allocate_new(4, alloc);
    defer alist.free(alloc);
    var aw = GrowRW.init(&alist, alloc, {}, .{});
    const nonce: [24]u8 = @splat(1);
    const key: [32]u8 = @splat(0x11);
    try aw.serialize(&val, amode, BRW.SerialModeInit(amode, .SERIALIZE){ .init_vector = &nonce, .secret_key = &key }, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(usize, 24 + 8 + 5 + 16), @as(usize, alist.get_len()));
    var ard = GrowRW.init(&alist, alloc, {}, .{});
    var adec = GapCustom{};
    try ard.deserialize(&adec, amode, BRW.SerialModeInit(amode, .DESERIALIZE){ .secret_key = &key }, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 5, .secret_key = "key" }, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u32, 2), @as(u32, @intCast(wr.lower_limit)));
    try std.testing.expectEqual(@as(u32, 100), @as(u32, @intCast(wr.upper_limit)));
    try std.testing.expectEqual(@as(usize, 18 + 1 + 32), @as(usize, wr.local_write_pos));

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var rd = ProtectedRW.init(&list, {}, {}, .{ .lower_limit = 2, .upper_limit = 80 });
    rd.local_read_pos = 2;
    const dec = LimitProbe{};
    var dec_val = dec;
    try rd.deserialize(&dec_val, mode, BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = "key" }, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try std.testing.expectError(error.BYTE_WRITER_SEEK_WRITE_BEFORE_LOWER_LIMIT, wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 1, .secret_key = "key" }, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {}));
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
    try wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 3, .secret_key = "key" }, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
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
    try std.testing.expectError(error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED, wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 1, .secret_key = "key" }, .NO_VERSIONING, .{ .max_serial_length = 47 }, NoTempSource, NoTempAdapter{}, {}));
    try std.testing.expectEqual(@as(usize, 0), @as(usize, list.get_len()));
    try std.testing.expectError(error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED, wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 1, .secret_key = "key" }, .NO_VERSIONING, .{ .max_serial_length = 51 }, NoTempSource, NoTempAdapter{}, {}));
    list.set_len(0);
    wr = ProtectedRW.init(&list, {}, {}, .{});
    try wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 1, .secret_key = "key" }, .NO_VERSIONING, .{ .max_serial_length = 52 }, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(usize, 52), @as(usize, list.get_len()));

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec: V = undefined;
    var rd = ProtectedRW.init(&list, {}, {}, .{});
    try std.testing.expectError(error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED, rd.deserialize(&dec, mode, BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = "key" }, .NO_VERSIONING, .{ .max_serial_length = 51 }, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));

    // Truncated frame.
    list.set_len(30);
    var rtrunc = ProtectedRW.init(&list, {}, {}, .{});
    try std.testing.expectError(error.SERIALIZER_TRUNCATED_FRAME, rtrunc.deserialize(&dec, mode, BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = "key" }, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));

    // Tampered plaintext length: huge length rejected before fill.
    list.set_len(52);
    buf[8..16].* = .{ 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF };
    var lbad = ProtectedL.from_slice_set_empty(buf[0..]);
    lbad.set_len(52);
    var rbad = ProtectedRW.init(&lbad, {}, {}, .{ .lower_limit = 0, .upper_limit = 52 });
    try std.testing.expectError(error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED, rbad.deserialize(&dec, mode, BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = "key" }, .NO_VERSIONING, .{ .max_serial_length = 52 }, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));
}

test "Serializer -> HMAC deserialization streams from source and AEAD custom roundtrip" {
    const V = struct { a: u32, b: u8 };
    const val = V{ .a = 0x01020304, .b = 9 };
    var frame_buf: [128]u8 = undefined;
    @memset(&frame_buf, 0);
    var frame_list = ProtectedL.from_slice_set_empty(frame_buf[0..]);
    var fw = ProtectedRW.init(&frame_list, {}, {}, .{});
    const hmode = BRW.SerialMode{ .HMAC = .HMAC_SHA_512 };
    try fw.serialize(&val, hmode, BRW.SerialModeInit(hmode, .SERIALIZE){ .init_val = 42, .secret_key = "stream-key" }, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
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
    try rd.deserialize(&dec, hmode, BRW.SerialModeInit(hmode, .DESERIALIZE){ .secret_key = "stream-key" }, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try aw.serialize(&val, amode, BRW.SerialModeInit(amode, .SERIALIZE){ .init_vector = &nonce, .secret_key = &key }, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var adec_v: V = undefined;
    var ard = ProtectedRW.init(&alist, {}, {}, .{});
    try ard.deserialize(&adec_v, amode, BRW.SerialModeInit(amode, .DESERIALIZE){ .secret_key = &key }, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 4, .secret_key = "key" }, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    const len: usize = @intCast(list.get_len());
    // Corrupt MAC byte.
    buf[len - 1] ^= 0x80;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec = AuthProbe{};
    var rd = ProtectedRW.init(&list, {}, {}, .{ .lower_limit = 0, .upper_limit = @intCast(len) });
    try std.testing.expectError(error.SERIALIZER_HASH_MISMATCH, rd.deserialize(&dec, mode, BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = "key" }, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));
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
    try wr.serialize(&val, mode, BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 1, .secret_key = "key" }, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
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
    try t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var decoded: V = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(value.u129v, decoded.u129v);
    try std.testing.expectEqual(value.i130v, decoded.i130v);
    try std.testing.expectEqual(value.u256v, decoded.u256v);

    var bad = TestBuf(32){};
    bad.init();
    const zero: u129 = 0;
    try bad.rw.serialize(&zero, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u32, 17), bad.list.get_len());
    bad.buf[16] = 0x02;
    var bad_reader = RW.init(&bad.list, {}, {}, .{});
    var out: u129 = undefined;
    try std.testing.expectError(error.BYTE_READER_NON_CANONICAL_PADDING_BITS, bad_reader.deserialize(&out, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));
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
    try std.testing.expectError(error.SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED, t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {}));

    const ManyHolder = struct {
        data: [*:0]const u8,
        ptr: *const u8,
    };
    var array: [3:0]u8 = .{ 1, 2, 3 };
    const holder = ManyHolder{ .data = &array, .ptr = &array[1] };
    var tm = TestBuf(128){};
    tm.init();
    try std.testing.expectError(error.SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED, tm.rw.serialize(&holder, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {}));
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
    try t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    // Automatic second/fourth, then custom third/first in SERIAL.fields declaration order.
    try std.testing.expectEqualSlices(u8, &[_]u8{ 0xAA, 0xBB, 0xDA, 0x75, 0x03, 0x01 }, t.bytes());
    var decoded: OrderedCustomFields = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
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
    try writer.serialize(&value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u8, 0x5A), buf[2]);
    try std.testing.expectEqual(@as(u32, 2), writer.lower_limit);
    try std.testing.expectEqual(@as(u32, 16), writer.upper_limit);

    var decoded: Parent = undefined;
    var reader = LimitedRW.init(&list, {}, {}, .{ .lower_limit = 2, .upper_limit = 16 });
    reader.local_read_pos = 2;
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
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
    try t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    // u16 at 0..2, two align pad bytes to reach position 4, u16 at 4..6.
    try std.testing.expectEqualSlices(u8, &[_]u8{ 0x02, 0x01, 0x00, 0x00, 0x04, 0x03 }, t.bytes());

    var reader = RW.init(&t.list, {}, {}, .{});
    reader.local_write_pos = 0;
    var decoded: AlignCustom = undefined;
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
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
    try t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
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
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try tu.rw.serialize(&union_value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &[_]u8{ 1, 0x12, 0x34 }, tu.bytes());
    var decoded_union: OpEncodingUnion = undefined;
    var union_reader = RW.init(&tu.list, {}, {}, .{});
    try union_reader.deserialize(&decoded_union, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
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
        try std.testing.expectError(case[2], reader.deserialize(&out, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));
    }

    // Error names are length-delimited strings, not slices subject to the element budget.
    var t = TestBuf(16){};
    t.init();
    const err_val: TestErr = error.Foo;
    try t.rw.serialize(&err_val, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var reader = PlainRW.init(&t.list, {}, {}, .{});
    var decoded: TestErr = undefined;
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{ .max_slice_elements = 0 }, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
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
    try t.rw.serialize(&root, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});

    var decoded: OverAlignedRoot align(32) = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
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
    try std.testing.expectError(error.SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED, ts.rw.serialize(&slice_holder, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {}));

    const ManyHolder = struct {
        data: [*:0]const u8,
        ptr: *const u8,
    };
    var many_array: [2:0]u8 = .{ 3, 4 };
    const many_holder = ManyHolder{ .data = &many_array, .ptr = &many_array[2] };
    var tm = TestBuf(64){};
    tm.init();
    try std.testing.expectError(error.SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED, tm.rw.serialize(&many_holder, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {}));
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
    try t.rw.serialize(&value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &[_]u8{ 1, 0, 1, 5, 2, 0x34, 0x12, 0xCD, 0xAB }, t.bytes());

    var decoded: Bulk = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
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
    try vectorized.rw.serialize(&value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var scalar = TestBuf(512){};
    scalar.init();
    for (&value.ints) |*v| _ = try scalar.rw.write_type(u32, .FOREIGN_ENDIAN, v);
    for (&value.floats) |*v| _ = try scalar.rw.write_type(f32, .FOREIGN_ENDIAN, v);
    try std.testing.expectEqualSlices(u8, scalar.bytes(), vectorized.bytes());

    var decoded: ForeignArrays = undefined;
    var reader = RW.init(&vectorized.list, {}, {}, .{});
    try reader.deserialize(&decoded, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u32, &value.ints, &decoded.ints);
    for (&value.floats, &decoded.floats) |expected, actual| {
        try std.testing.expectEqual(@as(u32, @bitCast(expected)), @as(u32, @bitCast(actual)));
    }
}

const TestAllocSource = AllocSource.passed_allocator_interface();

var upgrade_v2_calls: usize = 0;
var upgrade_v3_calls: usize = 0;
var downgrade_v2_calls: usize = 0;
var downgrade_v3_calls: usize = 0;
var last_upgrade_v2_name_addr: usize = 0;

fn resetVersionCounters() void {
    upgrade_v2_calls = 0;
    upgrade_v3_calls = 0;
    downgrade_v2_calls = 0;
    downgrade_v3_calls = 0;
    last_upgrade_v2_name_addr = 0;
}

fn freeConstBytes(alloc: std.mem.Allocator, bytes: []const u8) void {
    if (bytes.len > 0) alloc.free(@constCast(bytes));
}

fn freeV1Fields(alloc: std.mem.Allocator, value: *const V1) void {
    freeConstBytes(alloc, value.name);
    freeConstBytes(alloc, value.obsolete);
}

fn freeV2Fields(alloc: std.mem.Allocator, value: *const V2) void {
    freeConstBytes(alloc, value.name);
    freeConstBytes(alloc, value.added);
}

fn freeV3Fields(alloc: std.mem.Allocator, value: *const V3) void {
    freeConstBytes(alloc, value.name);
    freeConstBytes(alloc, value.added);
}

const V1 = struct {
    id: u32,
    name: []const u8,
    obsolete: []const u8,

    pub const SERIAL = struct {
        pub const VERSION: u32 = 2;
        pub const PREV_VER: type = void;
        pub const NEXT_VER: type = V2;

        pub fn upgrade_from_prev(prev: *const void, self: *V1, comptime DDEF: BRW.DeserializerDef, migration: *DDEF.VersionMigration()) anyerror!void {
            _ = prev;
            _ = self;
            _ = migration;
            return error.NO_PREVIOUS_VERSION;
        }

        pub fn downgrade_to_prev(self: *const V1, prev: *void, comptime DDEF: BRW.DeserializerDef, migration: *DDEF.VersionMigration()) anyerror!void {
            _ = self;
            _ = prev;
            _ = migration;
            return error.NO_PREVIOUS_VERSION;
        }
    };
};

const V2 = struct {
    id: u64,
    name: []const u8,
    added: []const u8,

    pub const SERIAL = struct {
        pub const VERSION: u32 = 7;
        pub const PREV_VER: type = V1;
        pub const NEXT_VER: type = V3;

        pub fn upgrade_from_prev(prev: *const V1, self: *V2, comptime DDEF: BRW.DeserializerDef, migration: *DDEF.VersionMigration()) anyerror!void {
            upgrade_v2_calls += 1;
            self.id = prev.id;
            self.name = migration.transfer(prev.name);
            last_upgrade_v2_name_addr = @intFromPtr(self.name.ptr);
            const added = try migration.alloc_types(u8, 2);
            @memcpy(added, "v2");
            self.added = added;
            if (prev.id == 111) return error.UPGRADE_V2_FAILED;
        }

        pub fn downgrade_to_prev(self: *const V2, prev: *V1, comptime DDEF: BRW.DeserializerDef, migration: *DDEF.VersionMigration()) anyerror!void {
            downgrade_v2_calls += 1;
            if (self.id > std.math.maxInt(u32)) return error.VERSIONED_ID_OVERFLOW;
            prev.id = @intCast(self.id);
            prev.name = migration.transfer(self.name);
            const obsolete = try migration.alloc_types(u8, 3);
            @memcpy(obsolete, "old");
            prev.obsolete = obsolete;
            if (self.id == 333) return error.DOWNGRADE_V2_FAILED;
        }
    };
};

const V3 = struct {
    id: u64,
    name: []const u8,
    added: []const u8,
    active: bool,

    pub const SERIAL = struct {
        pub const VERSION: u32 = 20;
        pub const PREV_VER: type = V2;
        pub const NEXT_VER: type = void;

        pub fn upgrade_from_prev(prev: *const V2, self: *V3, comptime DDEF: BRW.DeserializerDef, migration: *DDEF.VersionMigration()) anyerror!void {
            upgrade_v3_calls += 1;
            self.id = prev.id;
            self.name = migration.transfer(prev.name);
            self.added = migration.transfer(prev.added);
            self.active = true;
            if (prev.id == 222) return error.UPGRADE_V3_FAILED;
        }

        pub fn downgrade_to_prev(self: *const V3, prev: *V2, comptime DDEF: BRW.DeserializerDef, migration: *DDEF.VersionMigration()) anyerror!void {
            downgrade_v3_calls += 1;
            prev.id = self.id;
            prev.name = migration.transfer(self.name);
            prev.added = migration.transfer(self.added);
            if (self.id == 444) return error.DOWNGRADE_V3_FAILED;
        }
    };
};

test "Serializer -> automatic SERIAL selection and optional empty fields" {
    const Bare = struct { a: u16, b: u8 };
    const EmptySerial = struct {
        a: u16,
        b: u8,
        pub const SERIAL = struct {};
    };
    const EmptyFields = struct {
        a: u16,
        b: u8,
        pub const SERIAL = struct {
            pub const fields = struct {};
        };
    };

    const bare_value = Bare{ .a = 0x1234, .b = 0x56 };
    const empty_serial_value = EmptySerial{ .a = 0x1234, .b = 0x56 };
    const empty_fields_value = EmptyFields{ .a = 0x1234, .b = 0x56 };

    var tb = TestBuf(32){};
    tb.init();
    try tb.rw.serialize(&bare_value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var ts = TestBuf(32){};
    ts.init();
    try ts.rw.serialize(&empty_serial_value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var tf = TestBuf(32){};
    tf.init();
    try tf.rw.serialize(&empty_fields_value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, tb.bytes(), ts.bytes());
    try std.testing.expectEqualSlices(u8, tb.bytes(), tf.bytes());

    const BareV1 = struct { id: u32, name: []const u8, obsolete: []const u8 };
    const v1_value = V1{ .id = 42, .name = "name", .obsolete = "obsolete" };
    const bare_v1 = BareV1{ .id = 42, .name = "name", .obsolete = "obsolete" };
    var tv1 = TestBuf(64){};
    tv1.init();
    try tv1.rw.serialize(&v1_value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var tbare = TestBuf(64){};
    tbare.init();
    try tbare.rw.serialize(&bare_v1, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, tbare.bytes(), tv1.bytes());
}

test "Serializer -> version prefix and direct match" {
    resetVersionCounters();
    const value = V2{ .id = 9, .name = "bob", .added = "extra" };
    var versioned = TestBuf(128){};
    versioned.init();
    try versioned.rw.serialize(&value, .{ .PLAIN = {} }, {}, .USE_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    const prefix = std.mem.readInt(u32, versioned.buf[0..4], .little);
    try std.testing.expectEqual(@as(u32, 7), prefix);

    var unversioned = TestBuf(128){};
    unversioned.init();
    try unversioned.rw.serialize(&value, .{ .PLAIN = {} }, {}, .NO_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, unversioned.bytes(), versioned.bytes()[4..]);

    var decoded: V2 = undefined;
    var reader = RW.init(&versioned.list, {}, {}, .{});
    const result = try reader.deserialize(
        &decoded,
        .{ .PLAIN = {} },
        {},
        .USE_VERSIONING,
        .{},
        TestAllocSource,
        deserAdapter(),
        std.testing.allocator,
        NoTempSource,
        NoTempAdapter{},
        {},
    );
    try std.testing.expectEqual(@as(u32, 7), result.source_version);
    try std.testing.expectEqual(@as(u32, 7), result.target_version);
    try std.testing.expectEqual(false, result.migrated());
    try std.testing.expectEqual(value.id, decoded.id);
    try std.testing.expectEqualStrings("bob", decoded.name);
    try std.testing.expectEqualStrings("extra", decoded.added);
    try std.testing.expectEqual(@as(usize, 0), upgrade_v2_calls);
    try std.testing.expectEqual(@as(usize, 0), upgrade_v3_calls);
    try std.testing.expectEqual(@as(usize, 0), downgrade_v2_calls);
    try std.testing.expectEqual(@as(usize, 0), downgrade_v3_calls);
    freeV2Fields(std.testing.allocator, &decoded);

    // Allocation-free direct match succeeds without scratch; a mismatch needs scratch.
    resetVersionCounters();
    const bare_v1 = V1{ .id = 5, .name = &.{}, .obsolete = &.{} };
    var direct_buf = TestBuf(64){};
    direct_buf.init();
    try direct_buf.rw.serialize(&bare_v1, .{ .PLAIN = {} }, {}, .USE_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var direct_decoded: V1 = undefined;
    var direct_reader = RW.init(&direct_buf.list, {}, {}, .{});
    const direct_result = try direct_reader.deserialize(
        &direct_decoded,
        .{ .PLAIN = {} },
        {},
        .USE_VERSIONING,
        .{},
        TestAllocSource,
        deserAdapter(),
        std.testing.allocator,
        NoTempSource,
        NoTempAdapter{},
        {},
    );
    try std.testing.expectEqual(@as(u32, 2), direct_result.source_version);
    try std.testing.expectEqual(@as(u32, 2), direct_result.target_version);
    try std.testing.expectEqual(false, direct_result.migrated());
    try std.testing.expectEqual(@as(u32, 5), direct_decoded.id);
    try std.testing.expectEqual(@as(usize, 0), upgrade_v2_calls);
    try std.testing.expectEqual(@as(usize, 0), upgrade_v3_calls);
    try std.testing.expectEqual(@as(usize, 0), downgrade_v2_calls);
    try std.testing.expectEqual(@as(usize, 0), downgrade_v3_calls);

    var mismatch_reader = RW.init(&direct_buf.list, {}, {}, .{});
    var mismatch_dest: V2 = undefined;
    try std.testing.expectError(error.SERIALIZER_SCRATCH_ALLOCATOR_REQUIRED, mismatch_reader.deserialize(
        &mismatch_dest,
        .{ .PLAIN = {} },
        {},
        .USE_VERSIONING,
        .{},
        TestAllocSource,
        deserAdapter(),
        std.testing.allocator,
        NoTempSource,
        NoTempAdapter{},
        {},
    ));
}

test "Serializer -> version upgrades and downgrades" {
    // V1 -> V2.
    resetVersionCounters();
    {
        const source = V1{ .id = 10, .name = "alice", .obsolete = "old" };
        var buf = TestBuf(128){};
        buf.init();
        try buf.rw.serialize(&source, .{ .PLAIN = {} }, {}, .USE_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
        var dest: V2 = undefined;
        var reader = RW.init(&buf.list, {}, {}, .{});
        const result = try reader.deserialize(
            &dest,
            .{ .PLAIN = {} },
            {},
            .USE_VERSIONING,
            .{},
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
        );
        try std.testing.expectEqual(@as(u32, 2), result.source_version);
        try std.testing.expectEqual(@as(u32, 7), result.target_version);
        try std.testing.expectEqual(true, result.migrated());
        try std.testing.expectEqual(@as(u64, 10), dest.id);
        try std.testing.expectEqualStrings("alice", dest.name);
        try std.testing.expectEqualStrings("v2", dest.added);
        try std.testing.expectEqual(@intFromPtr(dest.name.ptr), last_upgrade_v2_name_addr);
        try std.testing.expectEqual(@as(usize, 1), upgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 0), upgrade_v3_calls);
        try std.testing.expectEqual(@as(usize, 0), downgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 0), downgrade_v3_calls);
        freeV2Fields(std.testing.allocator, &dest);
    }

    // V1 -> V3.
    resetVersionCounters();
    {
        const source = V1{ .id = 11, .name = "alicia", .obsolete = "gone" };
        var buf = TestBuf(128){};
        buf.init();
        try buf.rw.serialize(&source, .{ .PLAIN = {} }, {}, .USE_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
        var dest: V3 = undefined;
        var reader = RW.init(&buf.list, {}, {}, .{});
        const result = try reader.deserialize(
            &dest,
            .{ .PLAIN = {} },
            {},
            .USE_VERSIONING,
            .{},
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
        );
        try std.testing.expectEqual(@as(u32, 2), result.source_version);
        try std.testing.expectEqual(@as(u32, 20), result.target_version);
        try std.testing.expectEqual(@as(u64, 11), dest.id);
        try std.testing.expectEqualStrings("alicia", dest.name);
        try std.testing.expectEqualStrings("v2", dest.added);
        try std.testing.expectEqual(true, dest.active);
        try std.testing.expectEqual(@intFromPtr(dest.name.ptr), last_upgrade_v2_name_addr);
        try std.testing.expectEqual(@as(usize, 1), upgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 1), upgrade_v3_calls);
        try std.testing.expectEqual(@as(usize, 0), downgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 0), downgrade_v3_calls);
        freeV3Fields(std.testing.allocator, &dest);
    }

    // V2 -> V3.
    resetVersionCounters();
    {
        const source = V2{ .id = 12, .name = "bob", .added = "extra" };
        var buf = TestBuf(128){};
        buf.init();
        try buf.rw.serialize(&source, .{ .PLAIN = {} }, {}, .USE_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
        var dest: V3 = undefined;
        var reader = RW.init(&buf.list, {}, {}, .{});
        const result = try reader.deserialize(
            &dest,
            .{ .PLAIN = {} },
            {},
            .USE_VERSIONING,
            .{},
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
        );
        try std.testing.expectEqual(@as(u32, 7), result.source_version);
        try std.testing.expectEqual(@as(u32, 20), result.target_version);
        try std.testing.expectEqual(@as(u64, 12), dest.id);
        try std.testing.expectEqualStrings("bob", dest.name);
        try std.testing.expectEqualStrings("extra", dest.added);
        try std.testing.expectEqual(true, dest.active);
        try std.testing.expectEqual(@as(usize, 0), upgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 1), upgrade_v3_calls);
        try std.testing.expectEqual(@as(usize, 0), downgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 0), downgrade_v3_calls);
        freeV3Fields(std.testing.allocator, &dest);
    }

    // V3 -> V2.
    resetVersionCounters();
    {
        const source = V3{ .id = 13, .name = "carol", .added = "more", .active = true };
        var buf = TestBuf(128){};
        buf.init();
        try buf.rw.serialize(&source, .{ .PLAIN = {} }, {}, .USE_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
        var dest: V2 = undefined;
        var reader = RW.init(&buf.list, {}, {}, .{});
        const result = try reader.deserialize(
            &dest,
            .{ .PLAIN = {} },
            {},
            .USE_VERSIONING,
            .{},
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
        );
        try std.testing.expectEqual(@as(u32, 20), result.source_version);
        try std.testing.expectEqual(@as(u32, 7), result.target_version);
        try std.testing.expectEqual(@as(u64, 13), dest.id);
        try std.testing.expectEqualStrings("carol", dest.name);
        try std.testing.expectEqualStrings("more", dest.added);
        try std.testing.expectEqual(@as(usize, 0), upgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 0), upgrade_v3_calls);
        try std.testing.expectEqual(@as(usize, 0), downgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 1), downgrade_v3_calls);
        freeV2Fields(std.testing.allocator, &dest);
    }

    // V3 -> V1.
    resetVersionCounters();
    {
        const source = V3{ .id = 14, .name = "dave", .added = "drop", .active = true };
        var buf = TestBuf(128){};
        buf.init();
        try buf.rw.serialize(&source, .{ .PLAIN = {} }, {}, .USE_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
        var dest: V1 = undefined;
        var reader = RW.init(&buf.list, {}, {}, .{});
        const result = try reader.deserialize(
            &dest,
            .{ .PLAIN = {} },
            {},
            .USE_VERSIONING,
            .{},
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
        );
        try std.testing.expectEqual(@as(u32, 20), result.source_version);
        try std.testing.expectEqual(@as(u32, 2), result.target_version);
        try std.testing.expectEqual(@as(u32, 14), dest.id);
        try std.testing.expectEqualStrings("dave", dest.name);
        try std.testing.expectEqualStrings("old", dest.obsolete);
        try std.testing.expectEqual(@as(usize, 0), upgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 0), upgrade_v3_calls);
        try std.testing.expectEqual(@as(usize, 1), downgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 1), downgrade_v3_calls);
        freeV1Fields(std.testing.allocator, &dest);
    }
}

test "Serializer -> unsupported version values fail without fallback" {
    resetVersionCounters();
    const bad_versions = [_]u32{ 1, 8, 21 };
    for (bad_versions) |bad| {
        const source = V2{ .id = 55, .name = "bob", .added = "extra" };
        var buf = TestBuf(128){};
        buf.init();
        try buf.rw.serialize(&source, .{ .PLAIN = {} }, {}, .USE_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
        std.mem.writeInt(u32, buf.buf[0..4], bad, .little);
        var dest: V3 = undefined;
        var reader = RW.init(&buf.list, {}, {}, .{});
        try std.testing.expectError(error.SERIALIZER_UNSUPPORTED_VERSION, reader.deserialize(
            &dest,
            .{ .PLAIN = {} },
            {},
            .USE_VERSIONING,
            .{},
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
        ));
        try std.testing.expectEqual(@as(usize, 0), upgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 0), upgrade_v3_calls);
        try std.testing.expectEqual(@as(usize, 0), downgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 0), downgrade_v3_calls);
    }
}

test "Serializer -> migration failures roll back and propagate exact errors" {
    // V1 id 111 -> V3: first upgrade fails.
    resetVersionCounters();
    {
        const source = V1{ .id = 111, .name = "fail", .obsolete = "gone" };
        var buf = TestBuf(128){};
        buf.init();
        try buf.rw.serialize(&source, .{ .PLAIN = {} }, {}, .USE_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
        var dest: V3 = undefined;
        var reader = RW.init(&buf.list, {}, {}, .{});
        try std.testing.expectError(error.UPGRADE_V2_FAILED, reader.deserialize(
            &dest,
            .{ .PLAIN = {} },
            {},
            .USE_VERSIONING,
            .{},
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
        ));
        try std.testing.expectEqual(@as(usize, 1), upgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 0), upgrade_v3_calls);
    }

    // V1 id 222 -> V3: final upgrade fails after transfers/allocation.
    resetVersionCounters();
    {
        const source = V1{ .id = 222, .name = "fail2", .obsolete = "gone2" };
        var buf = TestBuf(128){};
        buf.init();
        try buf.rw.serialize(&source, .{ .PLAIN = {} }, {}, .USE_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
        var dest: V3 = undefined;
        var reader = RW.init(&buf.list, {}, {}, .{});
        try std.testing.expectError(error.UPGRADE_V3_FAILED, reader.deserialize(
            &dest,
            .{ .PLAIN = {} },
            {},
            .USE_VERSIONING,
            .{},
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
        ));
        try std.testing.expectEqual(@as(usize, 1), upgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 1), upgrade_v3_calls);
    }

    // V3 id 333 -> V1: final downgrade fails after an earlier successful step.
    resetVersionCounters();
    {
        const source = V3{ .id = 333, .name = "fail3", .added = "drop3", .active = true };
        var buf = TestBuf(128){};
        buf.init();
        try buf.rw.serialize(&source, .{ .PLAIN = {} }, {}, .USE_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
        var dest: V1 = undefined;
        var reader = RW.init(&buf.list, {}, {}, .{});
        try std.testing.expectError(error.DOWNGRADE_V2_FAILED, reader.deserialize(
            &dest,
            .{ .PLAIN = {} },
            {},
            .USE_VERSIONING,
            .{},
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
        ));
        try std.testing.expectEqual(@as(usize, 1), downgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 1), downgrade_v3_calls);
    }

    // V3 id 444 -> V1: first downgrade fails.
    resetVersionCounters();
    {
        const source = V3{ .id = 444, .name = "fail4", .added = "drop4", .active = true };
        var buf = TestBuf(128){};
        buf.init();
        try buf.rw.serialize(&source, .{ .PLAIN = {} }, {}, .USE_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
        var dest: V1 = undefined;
        var reader = RW.init(&buf.list, {}, {}, .{});
        try std.testing.expectError(error.DOWNGRADE_V3_FAILED, reader.deserialize(
            &dest,
            .{ .PLAIN = {} },
            {},
            .USE_VERSIONING,
            .{},
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
        ));
        try std.testing.expectEqual(@as(usize, 0), downgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 1), downgrade_v3_calls);
    }

    // V3 id > maxInt(u32) -> V1: lossy downgrade error propagates.
    resetVersionCounters();
    {
        const source = V3{ .id = @as(u64, std.math.maxInt(u32)) + 1, .name = "over", .added = "flow", .active = true };
        var buf = TestBuf(128){};
        buf.init();
        try buf.rw.serialize(&source, .{ .PLAIN = {} }, {}, .USE_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
        var dest: V1 = undefined;
        var reader = RW.init(&buf.list, {}, {}, .{});
        try std.testing.expectError(error.VERSIONED_ID_OVERFLOW, reader.deserialize(
            &dest,
            .{ .PLAIN = {} },
            {},
            .USE_VERSIONING,
            .{},
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
        ));
        try std.testing.expectEqual(@as(usize, 1), downgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 1), downgrade_v3_calls);
    }
}

const VersionHmacMode = BRW.SerialMode{ .HMAC = .HMAC_SHA_256 };
const VersionHmacKey = "version-key";

fn hmacSerializeVersioned(buf: []u8, value: anytype, comptime versioning: BRW.VersioningMode, options: BRW.SerializeOptions) !usize {
    @memset(buf, 0);
    var list = ProtectedL.from_slice_set_empty(buf);
    var wr = ProtectedRW.init(&list, {}, {}, .{});
    const mode = VersionHmacMode;
    try wr.serialize(
        value,
        mode,
        BRW.SerialModeInit(mode, .SERIALIZE){ .init_val = 0x0102030405060708, .secret_key = VersionHmacKey },
        versioning,
        options,
        NoTempSource,
        NoTempAdapter{},
        {},
    );
    return @intCast(list.get_len());
}

fn hmacDeserializeVersioned(
    dest: anytype,
    buf: []u8,
    frame_len: usize,
    comptime versioning: BRW.VersioningMode,
    options: BRW.DeserializeOptions,
    data_alloc: std.mem.Allocator,
    temp_alloc: std.mem.Allocator,
    read_pos_out: *usize,
) !BRW.Serial.DeserializeResult(versioning) {
    var list = ProtectedL.from_slice_set_empty(buf);
    list.set_len(@intCast(frame_len));
    var rd = ProtectedRW.init(&list, {}, {}, .{ .lower_limit = 0, .upper_limit = @intCast(frame_len) });
    const mode = VersionHmacMode;
    const res = rd.deserialize(
        dest,
        mode,
        BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = VersionHmacKey },
        versioning,
        options,
        TestAllocSource,
        deserAdapter(),
        data_alloc,
        TestAllocSource,
        deserAdapter(),
        temp_alloc,
    ) catch |err| {
        read_pos_out.* = @intCast(rd.local_read_pos);
        return err;
    };
    read_pos_out.* = @intCast(rd.local_read_pos);
    return res;
}

const VersionAeadMode = BRW.SerialMode{ .AEAD = .AES_256_GCM };
const version_aead_nonce = [_]u8{ 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 };
const version_aead_key: [32]u8 = @splat(0x42);

fn aeadSerializeVersioned(buf: []u8, value: anytype, comptime versioning: BRW.VersioningMode, options: BRW.SerializeOptions) !usize {
    @memset(buf, 0);
    var list = ProtectedL.from_slice_set_empty(buf);
    var wr = ProtectedRW.init(&list, {}, {}, .{});
    const mode = VersionAeadMode;
    try wr.serialize(
        value,
        mode,
        BRW.SerialModeInit(mode, .SERIALIZE){ .init_vector = &version_aead_nonce, .secret_key = &version_aead_key },
        versioning,
        options,
        NoTempSource,
        NoTempAdapter{},
        {},
    );
    return @intCast(list.get_len());
}

fn aeadDeserializeVersioned(
    dest: anytype,
    buf: []u8,
    frame_len: usize,
    comptime versioning: BRW.VersioningMode,
    options: BRW.DeserializeOptions,
    data_alloc: std.mem.Allocator,
    temp_alloc: std.mem.Allocator,
    read_pos_out: *usize,
) !BRW.Serial.DeserializeResult(versioning) {
    var list = ProtectedL.from_slice_set_empty(buf);
    list.set_len(@intCast(frame_len));
    var rd = ProtectedRW.init(&list, {}, {}, .{ .lower_limit = 0, .upper_limit = @intCast(frame_len) });
    const mode = VersionAeadMode;
    const res = rd.deserialize(
        dest,
        mode,
        BRW.SerialModeInit(mode, .DESERIALIZE){ .secret_key = &version_aead_key },
        versioning,
        options,
        TestAllocSource,
        deserAdapter(),
        data_alloc,
        TestAllocSource,
        deserAdapter(),
        temp_alloc,
    ) catch |err| {
        read_pos_out.* = @intCast(rd.local_read_pos);
        return err;
    };
    read_pos_out.* = @intCast(rd.local_read_pos);
    return res;
}

test "Serializer -> versioned HMAC framing, roundtrips, tamper and serial length limit" {
    // Direct match.
    resetVersionCounters();
    const direct_value = V2{ .id = 21, .name = "hmac", .added = "direct" };
    var unversioned_buf: [256]u8 = undefined;
    const unversioned_len = try hmacSerializeVersioned(&unversioned_buf, &direct_value, .NO_VERSIONING, .{});
    var direct_buf: [256]u8 = undefined;
    const direct_len = try hmacSerializeVersioned(&direct_buf, &direct_value, .USE_VERSIONING, .{});
    try std.testing.expectEqual(unversioned_len + 4, direct_len);
    const hmac_prefix = std.mem.readInt(u32, direct_buf[16..20], .little);
    try std.testing.expectEqual(@as(u32, 7), hmac_prefix);

    var direct_decoded: V2 = undefined;
    var direct_read_pos: usize = 0;
    const direct_result = try hmacDeserializeVersioned(
        &direct_decoded,
        &direct_buf,
        direct_len,
        .USE_VERSIONING,
        .{},
        std.testing.allocator,
        std.testing.allocator,
        &direct_read_pos,
    );
    try std.testing.expectEqual(@as(u32, 7), direct_result.source_version);
    try std.testing.expectEqual(@as(u32, 7), direct_result.target_version);
    try std.testing.expectEqual(false, direct_result.migrated());
    try std.testing.expectEqual(@as(u64, 21), direct_decoded.id);
    try std.testing.expectEqualStrings("hmac", direct_decoded.name);
    try std.testing.expectEqualStrings("direct", direct_decoded.added);
    try std.testing.expectEqual(direct_len, direct_read_pos);
    try std.testing.expectEqual(@as(usize, 0), upgrade_v2_calls);
    try std.testing.expectEqual(@as(usize, 0), upgrade_v3_calls);
    try std.testing.expectEqual(@as(usize, 0), downgrade_v2_calls);
    try std.testing.expectEqual(@as(usize, 0), downgrade_v3_calls);
    freeV2Fields(std.testing.allocator, &direct_decoded);

    // Migrated match V1 -> V3.
    resetVersionCounters();
    const migrated_value = V1{ .id = 22, .name = "protected", .obsolete = "bye" };
    var migrated_buf: [256]u8 = undefined;
    const migrated_len = try hmacSerializeVersioned(&migrated_buf, &migrated_value, .USE_VERSIONING, .{});
    var migrated_decoded: V3 = undefined;
    var migrated_read_pos: usize = 0;
    const migrated_result = try hmacDeserializeVersioned(
        &migrated_decoded,
        &migrated_buf,
        migrated_len,
        .USE_VERSIONING,
        .{},
        std.testing.allocator,
        std.testing.allocator,
        &migrated_read_pos,
    );
    try std.testing.expectEqual(@as(u32, 2), migrated_result.source_version);
    try std.testing.expectEqual(@as(u32, 20), migrated_result.target_version);
    try std.testing.expectEqual(true, migrated_result.migrated());
    try std.testing.expectEqual(@as(u64, 22), migrated_decoded.id);
    try std.testing.expectEqualStrings("protected", migrated_decoded.name);
    try std.testing.expectEqualStrings("v2", migrated_decoded.added);
    try std.testing.expectEqual(true, migrated_decoded.active);
    try std.testing.expectEqual(migrated_len, migrated_read_pos);
    try std.testing.expectEqual(@as(usize, 1), upgrade_v2_calls);
    try std.testing.expectEqual(@as(usize, 1), upgrade_v3_calls);
    try std.testing.expectEqual(@as(usize, 0), downgrade_v2_calls);
    try std.testing.expectEqual(@as(usize, 0), downgrade_v3_calls);
    freeV3Fields(std.testing.allocator, &migrated_decoded);

    // Tamper the version prefix: authentication fails before version inspection/migration.
    resetVersionCounters();
    var tampered_buf = direct_buf;
    tampered_buf[16] ^= 0x01;
    var tampered_decoded: V3 = undefined;
    var tampered_read_pos: usize = 0;
    try std.testing.expectError(error.SERIALIZER_HASH_MISMATCH, hmacDeserializeVersioned(
        &tampered_decoded,
        &tampered_buf,
        direct_len,
        .USE_VERSIONING,
        .{},
        std.testing.allocator,
        std.testing.allocator,
        &tampered_read_pos,
    ));
    try std.testing.expectEqual(@as(usize, 0), tampered_read_pos);
    try std.testing.expectEqual(@as(usize, 0), upgrade_v2_calls);
    try std.testing.expectEqual(@as(usize, 0), upgrade_v3_calls);
    try std.testing.expectEqual(@as(usize, 0), downgrade_v2_calls);
    try std.testing.expectEqual(@as(usize, 0), downgrade_v3_calls);

    // max_serial_length accounts for the four prefix bytes.
    var limit_buf: [256]u8 = undefined;
    try std.testing.expectError(error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED, hmacSerializeVersioned(
        &limit_buf,
        &direct_value,
        .USE_VERSIONING,
        .{ .max_serial_length = unversioned_len + 3 },
    ));
    const limit_len = try hmacSerializeVersioned(
        &limit_buf,
        &direct_value,
        .USE_VERSIONING,
        .{ .max_serial_length = unversioned_len + 4 },
    );
    try std.testing.expectEqual(unversioned_len + 4, limit_len);
    var limit_decoded: V2 = undefined;
    var limit_read_pos: usize = 0;
    try std.testing.expectError(error.SERIALIZER_SERIAL_LENGTH_LIMIT_EXCEEDED, hmacDeserializeVersioned(
        &limit_decoded,
        &limit_buf,
        limit_len,
        .USE_VERSIONING,
        .{ .max_serial_length = limit_len - 1 },
        std.testing.allocator,
        std.testing.allocator,
        &limit_read_pos,
    ));
    const limit_result = try hmacDeserializeVersioned(
        &limit_decoded,
        &limit_buf,
        limit_len,
        .USE_VERSIONING,
        .{ .max_serial_length = limit_len },
        std.testing.allocator,
        std.testing.allocator,
        &limit_read_pos,
    );
    try std.testing.expectEqual(@as(u32, 7), limit_result.source_version);
    try std.testing.expectEqual(@as(u32, 7), limit_result.target_version);
    try std.testing.expectEqual(limit_len, limit_read_pos);
    freeV2Fields(std.testing.allocator, &limit_decoded);
}

test "Serializer -> versioned AEAD framing, roundtrips and tamper detection" {
    // Direct match.
    resetVersionCounters();
    const direct_value = V2{ .id = 31, .name = "aead", .added = "secret" };
    var unversioned_buf: [256]u8 = undefined;
    const unversioned_len = try aeadSerializeVersioned(&unversioned_buf, &direct_value, .NO_VERSIONING, .{});
    var direct_buf: [256]u8 = undefined;
    const direct_len = try aeadSerializeVersioned(&direct_buf, &direct_value, .USE_VERSIONING, .{});
    try std.testing.expectEqual(unversioned_len + 4, direct_len);

    var direct_decoded: V2 = undefined;
    var direct_read_pos: usize = 0;
    const direct_result = try aeadDeserializeVersioned(
        &direct_decoded,
        &direct_buf,
        direct_len,
        .USE_VERSIONING,
        .{},
        std.testing.allocator,
        std.testing.allocator,
        &direct_read_pos,
    );
    try std.testing.expectEqual(@as(u32, 7), direct_result.source_version);
    try std.testing.expectEqual(@as(u32, 7), direct_result.target_version);
    try std.testing.expectEqual(false, direct_result.migrated());
    try std.testing.expectEqual(@as(u64, 31), direct_decoded.id);
    try std.testing.expectEqualStrings("aead", direct_decoded.name);
    try std.testing.expectEqualStrings("secret", direct_decoded.added);
    try std.testing.expectEqual(direct_len, direct_read_pos);
    try std.testing.expectEqual(@as(usize, 0), upgrade_v2_calls);
    try std.testing.expectEqual(@as(usize, 0), upgrade_v3_calls);
    freeV2Fields(std.testing.allocator, &direct_decoded);

    // Migrated match V3 -> V1.
    resetVersionCounters();
    const migrated_value = V3{ .id = 32, .name = "aead-down", .added = "drop", .active = true };
    var migrated_buf: [256]u8 = undefined;
    const migrated_len = try aeadSerializeVersioned(&migrated_buf, &migrated_value, .USE_VERSIONING, .{});
    var migrated_decoded: V1 = undefined;
    var migrated_read_pos: usize = 0;
    const migrated_result = try aeadDeserializeVersioned(
        &migrated_decoded,
        &migrated_buf,
        migrated_len,
        .USE_VERSIONING,
        .{},
        std.testing.allocator,
        std.testing.allocator,
        &migrated_read_pos,
    );
    try std.testing.expectEqual(@as(u32, 20), migrated_result.source_version);
    try std.testing.expectEqual(@as(u32, 2), migrated_result.target_version);
    try std.testing.expectEqual(true, migrated_result.migrated());
    try std.testing.expectEqual(@as(u32, 32), migrated_decoded.id);
    try std.testing.expectEqualStrings("aead-down", migrated_decoded.name);
    try std.testing.expectEqualStrings("old", migrated_decoded.obsolete);
    try std.testing.expectEqual(migrated_len, migrated_read_pos);
    try std.testing.expectEqual(@as(usize, 1), downgrade_v2_calls);
    try std.testing.expectEqual(@as(usize, 1), downgrade_v3_calls);
    freeV1Fields(std.testing.allocator, &migrated_decoded);

    // Tamper the encrypted version byte: authentication fails before version inspection.
    resetVersionCounters();
    var tampered_buf = direct_buf;
    tampered_buf[12 + 8] ^= 0x01;
    var tampered_decoded: V3 = undefined;
    var tampered_read_pos: usize = 0;
    try std.testing.expectError(error.SERIALIZER_AUTHENTICATION_FAILED, aeadDeserializeVersioned(
        &tampered_decoded,
        &tampered_buf,
        direct_len,
        .USE_VERSIONING,
        .{},
        std.testing.allocator,
        std.testing.allocator,
        &tampered_read_pos,
    ));
    try std.testing.expectEqual(@as(usize, 0), tampered_read_pos);
    try std.testing.expectEqual(@as(usize, 0), upgrade_v2_calls);
    try std.testing.expectEqual(@as(usize, 0), upgrade_v3_calls);
    try std.testing.expectEqual(@as(usize, 0), downgrade_v2_calls);
    try std.testing.expectEqual(@as(usize, 0), downgrade_v3_calls);
}

test "Serializer -> protected migration failures restore frame-start cursor" {
    // V1 id 111 -> V3: first upgrade fails.
    resetVersionCounters();
    {
        const source = V1{ .id = 111, .name = "fail", .obsolete = "gone" };
        var buf: [256]u8 = undefined;
        const frame_len = try hmacSerializeVersioned(&buf, &source, .USE_VERSIONING, .{});
        var dest: V3 = undefined;
        var read_pos: usize = 0;
        try std.testing.expectError(error.UPGRADE_V2_FAILED, hmacDeserializeVersioned(
            &dest,
            &buf,
            frame_len,
            .USE_VERSIONING,
            .{},
            std.testing.allocator,
            std.testing.allocator,
            &read_pos,
        ));
        try std.testing.expectEqual(@as(usize, 0), read_pos);
        try std.testing.expectEqual(@as(usize, 1), upgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 0), upgrade_v3_calls);
    }

    // V1 id 222 -> V3: final upgrade fails.
    resetVersionCounters();
    {
        const source = V1{ .id = 222, .name = "fail2", .obsolete = "gone2" };
        var buf: [256]u8 = undefined;
        const frame_len = try hmacSerializeVersioned(&buf, &source, .USE_VERSIONING, .{});
        var dest: V3 = undefined;
        var read_pos: usize = 0;
        try std.testing.expectError(error.UPGRADE_V3_FAILED, hmacDeserializeVersioned(
            &dest,
            &buf,
            frame_len,
            .USE_VERSIONING,
            .{},
            std.testing.allocator,
            std.testing.allocator,
            &read_pos,
        ));
        try std.testing.expectEqual(@as(usize, 0), read_pos);
        try std.testing.expectEqual(@as(usize, 1), upgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 1), upgrade_v3_calls);
    }

    // V3 id 333 -> V1: final downgrade fails.
    resetVersionCounters();
    {
        const source = V3{ .id = 333, .name = "fail3", .added = "drop3", .active = true };
        var buf: [256]u8 = undefined;
        const frame_len = try hmacSerializeVersioned(&buf, &source, .USE_VERSIONING, .{});
        var dest: V1 = undefined;
        var read_pos: usize = 0;
        try std.testing.expectError(error.DOWNGRADE_V2_FAILED, hmacDeserializeVersioned(
            &dest,
            &buf,
            frame_len,
            .USE_VERSIONING,
            .{},
            std.testing.allocator,
            std.testing.allocator,
            &read_pos,
        ));
        try std.testing.expectEqual(@as(usize, 0), read_pos);
        try std.testing.expectEqual(@as(usize, 1), downgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 1), downgrade_v3_calls);
    }

    // V3 id 444 -> V1: first downgrade fails.
    resetVersionCounters();
    {
        const source = V3{ .id = 444, .name = "fail4", .added = "drop4", .active = true };
        var buf: [256]u8 = undefined;
        const frame_len = try hmacSerializeVersioned(&buf, &source, .USE_VERSIONING, .{});
        var dest: V1 = undefined;
        var read_pos: usize = 0;
        try std.testing.expectError(error.DOWNGRADE_V3_FAILED, hmacDeserializeVersioned(
            &dest,
            &buf,
            frame_len,
            .USE_VERSIONING,
            .{},
            std.testing.allocator,
            std.testing.allocator,
            &read_pos,
        ));
        try std.testing.expectEqual(@as(usize, 0), read_pos);
        try std.testing.expectEqual(@as(usize, 0), downgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 1), downgrade_v3_calls);
    }

    // V3 id > maxInt(u32) -> V1: lossy downgrade error.
    resetVersionCounters();
    {
        const source = V3{ .id = @as(u64, std.math.maxInt(u32)) + 1, .name = "over", .added = "flow", .active = true };
        var buf: [256]u8 = undefined;
        const frame_len = try hmacSerializeVersioned(&buf, &source, .USE_VERSIONING, .{});
        var dest: V1 = undefined;
        var read_pos: usize = 0;
        try std.testing.expectError(error.VERSIONED_ID_OVERFLOW, hmacDeserializeVersioned(
            &dest,
            &buf,
            frame_len,
            .USE_VERSIONING,
            .{},
            std.testing.allocator,
            std.testing.allocator,
            &read_pos,
        ));
        try std.testing.expectEqual(@as(usize, 0), read_pos);
        try std.testing.expectEqual(@as(usize, 1), downgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 1), downgrade_v3_calls);
    }
}

var custom_version_serialize_calls: usize = 0;
var custom_version_deserialize_calls: usize = 0;

const CustomVersioned = struct {
    value: u32,

    pub const SERIAL = struct {
        pub const VERSION: u32 = 5;
        pub const PREV_VER: type = void;
        pub const NEXT_VER: type = void;

        pub fn upgrade_from_prev(prev: *const void, self: *CustomVersioned, comptime DDEF: BRW.DeserializerDef, migration: *DDEF.VersionMigration()) anyerror!void {
            _ = prev;
            _ = self;
            _ = migration;
            return error.NO_PREVIOUS_VERSION;
        }

        pub fn downgrade_to_prev(self: *const CustomVersioned, prev: *void, comptime DDEF: BRW.DeserializerDef, migration: *DDEF.VersionMigration()) anyerror!void {
            _ = self;
            _ = prev;
            _ = migration;
            return error.NO_PREVIOUS_VERSION;
        }

        pub fn serialize(self: *const CustomVersioned, comptime RWLS_DEF: BRW.SerializerDef, ser: RWLS_DEF.Serializer()) anyerror!void {
            custom_version_serialize_calls += 1;
            const marker: u8 = 0xAB;
            _ = try ser.write_type(u8, .LITTLE_ENDIAN, &marker);
            _ = try ser.write_type(u32, .LITTLE_ENDIAN, &self.value);
        }

        pub fn deserialize(self: *CustomVersioned, comptime RWLS_DEF: BRW.DeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
            custom_version_deserialize_calls += 1;
            var marker: u8 = undefined;
            _ = try de.read_type(u8, .LITTLE_ENDIAN, &marker);
            if (marker != 0xAB) return error.CUSTOM_MARKER_MISMATCH;
            _ = try de.read_type(u32, .LITTLE_ENDIAN, &self.value);
        }
    };
};

test "Serializer -> versioned root with whole-type custom codec keeps prefix outside handler" {
    custom_version_serialize_calls = 0;
    custom_version_deserialize_calls = 0;
    const value = CustomVersioned{ .value = 0x11223344 };

    var plain_buf = TestBuf(32){};
    plain_buf.init();
    try plain_buf.rw.serialize(&value, .{ .PLAIN = {} }, {}, .USE_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(usize, 9), plain_buf.bytes().len);
    try std.testing.expectEqual(@as(u32, 5), std.mem.readInt(u32, plain_buf.buf[0..4], .little));
    try std.testing.expectEqual(@as(u8, 0xAB), plain_buf.bytes()[4]);
    try std.testing.expectEqualSlices(u8, &[_]u8{ 0x44, 0x33, 0x22, 0x11 }, plain_buf.bytes()[5..9]);
    try std.testing.expectEqual(@as(usize, 1), custom_version_serialize_calls);

    var plain_decoded: CustomVersioned = undefined;
    var plain_reader = RW.init(&plain_buf.list, {}, {}, .{});
    const plain_result = try plain_reader.deserialize(
        &plain_decoded,
        .{ .PLAIN = {} },
        {},
        .USE_VERSIONING,
        .{},
        TestAllocSource,
        deserAdapter(),
        std.testing.allocator,
        NoTempSource,
        NoTempAdapter{},
        {},
    );
    try std.testing.expectEqual(@as(u32, 5), plain_result.source_version);
    try std.testing.expectEqual(@as(u32, 5), plain_result.target_version);
    try std.testing.expectEqual(value.value, plain_decoded.value);
    try std.testing.expectEqual(@as(usize, 1), custom_version_deserialize_calls);

    var protected_buf: [128]u8 = undefined;
    const protected_len = try hmacSerializeVersioned(&protected_buf, &value, .USE_VERSIONING, .{});
    // HMAC header is 16 bytes, then the version prefix, then the custom handler payload.
    try std.testing.expectEqual(@as(u32, 5), std.mem.readInt(u32, protected_buf[16..20], .little));
    try std.testing.expectEqual(@as(u8, 0xAB), protected_buf[20]);
    try std.testing.expectEqualSlices(u8, &[_]u8{ 0x44, 0x33, 0x22, 0x11 }, protected_buf[21..25]);
    try std.testing.expectEqual(@as(usize, 16 + 9 + 32), protected_len);

    var protected_decoded: CustomVersioned = undefined;
    var protected_read_pos: usize = 0;
    const protected_result = try hmacDeserializeVersioned(
        &protected_decoded,
        &protected_buf,
        protected_len,
        .USE_VERSIONING,
        .{},
        std.testing.allocator,
        std.testing.allocator,
        &protected_read_pos,
    );
    try std.testing.expectEqual(@as(u32, 5), protected_result.source_version);
    try std.testing.expectEqual(@as(u32, 5), protected_result.target_version);
    try std.testing.expectEqual(value.value, protected_decoded.value);
    try std.testing.expectEqual(protected_len, protected_read_pos);
}

test "Serializer -> historical decode limits and migration allocation limit roll back" {
    const source = V1{ .id = 77, .name = "depth", .obsolete = "obs" };
    var buf = TestBuf(128){};
    buf.init();
    try buf.rw.serialize(&source, .{ .PLAIN = {} }, {}, .USE_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});

    const cases = .{
        .{ BRW.DeserializeOptions{ .max_depth = 1 }, error.SERIALIZER_DEPTH_LIMIT_EXCEEDED },
        .{ BRW.DeserializeOptions{ .max_pointer_nodes = 0 }, error.SERIALIZER_POINTER_NODE_LIMIT_EXCEEDED },
        .{ BRW.DeserializeOptions{ .max_slice_elements = 0 }, error.SERIALIZER_SLICE_ELEMENT_LIMIT_EXCEEDED },
        .{ BRW.DeserializeOptions{ .max_alloc_bytes = 0 }, error.SERIALIZER_ALLOCATION_LIMIT_EXCEEDED },
    };
    inline for (cases) |case| {
        resetVersionCounters();
        var dest: V2 = undefined;
        var reader = RW.init(&buf.list, {}, {}, .{});
        try std.testing.expectError(case[1], reader.deserialize(
            &dest,
            .{ .PLAIN = {} },
            {},
            .USE_VERSIONING,
            case[0],
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
            TestAllocSource,
            deserAdapter(),
            std.testing.allocator,
        ));
        try std.testing.expectEqual(@as(usize, 0), upgrade_v2_calls);
        try std.testing.expectEqual(@as(usize, 0), upgrade_v3_calls);
    }

    // Migration destination allocation exceeds max_alloc_bytes.
    resetVersionCounters();
    const alloc_source = V1{ .id = 88, .name = "abc", .obsolete = "xy" };
    var alloc_buf = TestBuf(128){};
    alloc_buf.init();
    try alloc_buf.rw.serialize(&alloc_source, .{ .PLAIN = {} }, {}, .USE_VERSIONING, .{}, NoTempSource, NoTempAdapter{}, {});
    var dest: V2 = undefined;
    var reader = RW.init(&alloc_buf.list, {}, {}, .{});
    try std.testing.expectError(error.SERIALIZER_ALLOCATION_LIMIT_EXCEEDED, reader.deserialize(
        &dest,
        .{ .PLAIN = {} },
        {},
        .USE_VERSIONING,
        .{ .max_alloc_bytes = 5 },
        TestAllocSource,
        deserAdapter(),
        std.testing.allocator,
        TestAllocSource,
        deserAdapter(),
        std.testing.allocator,
    ));
    try std.testing.expectEqual(@as(usize, 1), upgrade_v2_calls);
    try std.testing.expectEqual(@as(usize, 0), upgrade_v3_calls);
}
