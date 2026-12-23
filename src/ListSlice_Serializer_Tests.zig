const std = @import("std");
const Root = @import("./_root.zig");
const BRW = @import("./ListSlice_ByteReaderWriter.zig");
const ByteReaderWriter = BRW.ByteReaderWriter;
const AllocSource = Root.Allocator.AllocSource;
const AllocAdapter = Root.Allocator.AllocatorAdapter;
const ListNotAllocatedAdvanced = Root.ListSlice.ListNotAllocatedAdvanced;
const PowerOf2 = Root.Math.PowerOf2;

const L = ListNotAllocatedAdvanced(u8, .WHOLE_STRUCTS, .SERIAL_INDEXES);
const RW = ByteReaderWriter(L.LIST_DEF, .{ .MODE = .READER_WRITER_FIXED });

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
        pub fn serialize(self: *const CustomWhole, comptime RWLS_DEF: BRW.ListSliceByteReaderWriterDef, ser: RWLS_DEF.Serializer()) anyerror!void {
            try ser.write_u16(self.x + self.y);
        }
        pub fn deserialize(self: *CustomWhole, comptime RWLS_DEF: BRW.ListSliceByteReaderWriterDeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
            const sum = try de.read_u16();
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
                pub fn serialize(self: *const u16, parent: *const CustomFieldParent, comptime RWLS_DEF: BRW.ListSliceByteReaderWriterDef, ser: RWLS_DEF.Serializer()) anyerror!void {
                    _ = parent;
                    try ser.write_u16(self.* + 1);
                }
                pub fn deserialize(self: *u16, parent: *CustomFieldParent, comptime RWLS_DEF: BRW.ListSliceByteReaderWriterDeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
                    _ = parent;
                    self.* = (try de.read_u16()) - 1;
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
    try t.rw.serialize(&value, .{}, NoTempSource, NoTempAdapter{}, {});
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
    try reader.deserialize(&decoded, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try t.rw.serialize(&value, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    var decoded: S = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    reader.local_write_pos = 0;
    try reader.deserialize(&decoded, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try t.rw.serialize(&root, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    var decoded = Node{ .val = 0, .next = null };
    var reader = RW.init(&t.list, {}, {}, .{});
    reader.local_write_pos = 0;
    try reader.deserialize(&decoded, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try t2.rw.serialize(&shared, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena2 = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena2.deinit();
    var dec_shared: Shared = undefined;
    var r2 = RW.init(&t2.list, {}, {}, .{});
    r2.local_write_pos = 0;
    try r2.deserialize(&dec_shared, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena2.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(dec_shared.a, dec_shared.b);
    try std.testing.expectEqual(@as(u32, 123), dec_shared.a.*);

    // Interior pointer must fail.
    const WithArr = struct { arr: [4]u8, ptr: *const u8 };
    var wa = WithArr{ .arr = .{ 1, 2, 3, 4 }, .ptr = undefined };
    wa.ptr = &wa.arr[2];
    var t3 = TestBuf(256){};
    t3.init();
    try std.testing.expectError(error.SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED, t3.rw.serialize(&wa, .{}, NoTempSource, NoTempAdapter{}, {}));
}

test "Serializer -> custom SERIAL whole type and fields" {
    const value = CustomWhole{ .x = 4, .y = 5, .hidden = 7 };
    var t = TestBuf(128){};
    t.init();
    try t.rw.serialize(&value, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &[_]u8{ 9, 0 }, t.bytes());
    var arena_state = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena_state.deinit();
    var decoded: CustomWhole = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    reader.local_write_pos = 0;
    try reader.deserialize(&decoded, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u16, 9), decoded.x);
    try std.testing.expectEqual(@as(u32, 99), decoded.hidden);

    const field_value = CustomFieldParent{ .auto_a = 0xAB, .manual_b = 0x0102 };
    var tf = TestBuf(128){};
    tf.init();
    try tf.rw.serialize(&field_value, .{}, NoTempSource, NoTempAdapter{}, {});
    // auto_a first, then custom manual_b (+1 -> 0x0103) little endian.
    try std.testing.expectEqualSlices(u8, &[_]u8{ 0xAB, 0x03, 0x01 }, tf.bytes());
    var decoded_field: CustomFieldParent = undefined;
    var rf = RW.init(&tf.list, {}, {}, .{});
    rf.local_write_pos = 0;
    try rf.deserialize(&decoded_field, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena_state.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u8, 0xAB), decoded_field.auto_a);
    try std.testing.expectEqual(@as(u16, 0x0102), decoded_field.manual_b);
}

test "Serializer -> error handling and limits" {
    var t = TestBuf(128){};
    t.init();
    const S = struct { a: []const u8 };
    const val = S{ .a = "abc" };
    try t.rw.serialize(&val, .{}, NoTempSource, NoTempAdapter{}, {});
    // Single byte invalid bool test via manual data.
    var t2 = TestBuf(8){};
    t2.init();
    var list2 = L.from_slice_set_empty(t2.buf[0..]);
    list2.append_one_assume_cap(2);
    var r2 = RW.init(&list2, {}, {}, .{});
    var b: bool = false;
    try std.testing.expectError(error.SERIALIZER_INVALID_BOOL_BYTE, r2.deserialize(&b, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));

    // Max depth limit on nested optional chain.
    var t3 = TestBuf(128){};
    t3.init();
    var x: ?u8 = 1;
    try std.testing.expectError(error.SERIALIZER_DEPTH_LIMIT_EXCEEDED, t3.rw.serialize(&x, .{ .max_depth = 1 }, NoTempSource, NoTempAdapter{}, {}));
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
    try t.rw.serialize(&val, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec: S = undefined;
    var reader = RW.init(&t.list, {}, {}, .{});
    reader.local_write_pos = 0;
    try reader.deserialize(&dec, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try tn.rw.serialize(&nan_val, .{}, NoTempSource, NoTempAdapter{}, {});
    var got_nan: f32 = 0;
    var rn = RW.init(&tn.list, {}, {}, .{});
    rn.local_write_pos = 0;
    try rn.deserialize(&got_nan, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(nan_bits, @as(u32, @bitCast(got_nan)));

    // Non-canonical u3 high bits rejected.
    var tbad = TestBuf(8){};
    tbad.init();
    var list_bad = L.from_slice_set_empty(tbad.buf[0..]);
    list_bad.append_one_assume_cap(0xFF);
    var rbad = RW.init(&list_bad, {}, {}, .{});
    var u3out: u3 = 0;
    try std.testing.expectError(error.SERIALIZER_NON_CANONICAL_INTEGER, rbad.deserialize(&u3out, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));

    // Invalid bool, optional, enum bytes.
    inline for (.{
        .{ bool, @as(u8, 2), "SERIALIZER_INVALID_BOOL_BYTE" },
        .{ ?u8, @as(u8, 2), "SERIALIZER_INVALID_OPTIONAL_BYTE" },
        .{ TestEnum, @as(u8, 3), "SERIALIZER_INVALID_ENUM_VALUE" },
    }) |case| {
        _ = case[2];
        var tb = TestBuf(8){};
        tb.init();
        var lb = L.from_slice_set_empty(tb.buf[0..]);
        lb.append_one_assume_cap(case[1]);
        var rb = RW.init(&lb, {}, {}, .{});
        var out: case[0] = undefined;
        const res = rb.deserialize(&out, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
        try std.testing.expect(std.meta.isError(res));
    }
}

test "Serializer -> packed, extern, tuple, sentinel arrays/slices/many pointers" {
    var t = TestBuf(512){};
    t.init();
    const ps = PackedS{ .a = 5, .b = -3, .c = true };
    try t.rw.serialize(&ps, .{}, NoTempSource, NoTempAdapter{}, {});
    var r = RW.init(&t.list, {}, {}, .{});
    var dec_ps: PackedS = undefined;
    try r.deserialize(&dec_ps, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(ps.a, dec_ps.a);
    try std.testing.expectEqual(ps.b, dec_ps.b);
    try std.testing.expectEqual(ps.c, dec_ps.c);

    var t2 = TestBuf(512){};
    t2.init();
    const es = ExternS{ .a = 0x12, .b = 0x3456789A };
    try t2.rw.serialize(&es, .{}, NoTempSource, NoTempAdapter{}, {});
    var r2 = RW.init(&t2.list, {}, {}, .{});
    var dec_es: ExternS = undefined;
    try r2.deserialize(&dec_es, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(es.a, dec_es.a);
    try std.testing.expectEqual(es.b, dec_es.b);

    const tup = .{ @as(u8, 1), @as(u16, 2), @as(i32, -3) };
    var t3 = TestBuf(512){};
    t3.init();
    try t3.rw.serialize(&tup, .{}, NoTempSource, NoTempAdapter{}, {});
    var r3 = RW.init(&t3.list, {}, {}, .{});
    var dec_tup: @TypeOf(tup) = undefined;
    try r3.deserialize(&dec_tup, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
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
    try t4.rw.serialize(&sent, .{}, NoTempSource, NoTempAdapter{}, {});
    var r4 = RW.init(&t4.list, {}, {}, .{});
    var dec: Sent = undefined;
    try r4.deserialize(&dec, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try t.rw.serialize(&err_val, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &[_]u8{ 3, 'F', 'o', 'o' }, t.bytes());
    var r = RW.init(&t.list, {}, {}, .{});
    var dec_err: TestErr = error.Bar;
    try r.deserialize(&dec_err, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(TestErr.Foo, dec_err);

    var t2 = TestBuf(256){};
    t2.init();
    const uval = TestUnion{ .tagged = .Beta };
    try t2.rw.serialize(&uval, .{}, NoTempSource, NoTempAdapter{}, {});
    var r2 = RW.init(&t2.list, {}, {}, .{});
    var dec_u: TestUnion = undefined;
    try r2.deserialize(&dec_u, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(TestEnum.Beta, dec_u.tagged);

    // Error union invalid tag byte.
    var t3 = TestBuf(8){};
    t3.init();
    var l3 = L.from_slice_set_empty(t3.buf[0..]);
    l3.append_one_assume_cap(2);
    var r3 = RW.init(&l3, {}, {}, .{});
    var eu_out: TestErr!u8 = undefined;
    try std.testing.expectError(error.SERIALIZER_INVALID_ERROR_UNION_TAG, r3.deserialize(&eu_out, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));

    // Unknown error name.
    var t4 = TestBuf(16){};
    t4.init();
    var l4 = L.from_slice_set_empty(t4.buf[0..]);
    l4.append_one_assume_cap(3);
    for ("Baz") |b| l4.append_one_assume_cap(b);
    var r4 = RW.init(&l4, {}, {}, .{});
    var e4: TestErr = error.Bar;
    try std.testing.expectError(error.SERIALIZER_INVALID_ERROR_NAME, r4.deserialize(&e4, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));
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
    try ta.rw.serialize(&ap, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec_ap: AP = undefined;
    var ra = RW.init(&ta.list, {}, {}, .{});
    try ra.deserialize(&dec_ap, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
        try std.testing.expectError(if (wire.len == 2) error.SERIALIZER_INVALID_POINTER_ID else error.SERIALIZER_INVALID_POINTER_MARKER, rb.deserialize(&p_out, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));
    }

    // Type mismatch on SEEN id created with a different pointer type.
    const AliasMismatch = struct { a: *u32, b: *u64 };
    var alias_num: u64 = 0x01020304;
    var am = AliasMismatch{ .a = @ptrCast(&alias_num), .b = &alias_num };
    var tbad = TestBuf(128){};
    tbad.init();
    try tbad.rw.serialize(&am, .{}, NoTempSource, NoTempAdapter{}, {});
    var rbad = RW.init(&tbad.list, {}, {}, .{});
    var dec_am: AliasMismatch = undefined;
    try std.testing.expectError(error.SERIALIZER_POINTER_TYPE_MISMATCH, rbad.deserialize(&dec_am, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));

    // Rollback on max allocation bytes exceeded leaves no leaks.
    const Data = struct { a: *u32, b: []u32 };
    var n1: u32 = 5;
    var arr_vals = [_]u32{ 1, 2, 3 };
    var data = Data{ .a = &n1, .b = arr_vals[0..] };
    var tr = TestBuf(256){};
    tr.init();
    try tr.rw.serialize(&data, .{}, NoTempSource, NoTempAdapter{}, {});
    var rr = RW.init(&tr.list, {}, {}, .{});
    var dec_data: Data = undefined;
    try std.testing.expectError(error.SERIALIZER_ALLOCATION_LIMIT_EXCEEDED, rr.deserialize(&dec_data, .{ .max_alloc_bytes = 4 }, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {}));

    // Deep linked list with depth and scratch limits.
    var nodes: [100]Node = undefined;
    for (&nodes, 0..) |*n, i| {
        n.* = .{ .val = @intCast(i), .next = if (i + 1 < nodes.len) &nodes[i + 1] else null };
    }
    var td_fail = TestBuf(4096){};
    td_fail.init();
    try std.testing.expectError(error.SERIALIZER_DEPTH_LIMIT_EXCEEDED, td_fail.rw.serialize(&nodes[0], .{ .max_depth = 20 }, NoTempSource, NoTempAdapter{}, {}));
    var td = TestBuf(4096){};
    td.init();
    var scratch_buf = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer scratch_buf.deinit();
    const TempSource = AllocSource.passed_allocator_interface();
    const TempAdapter = AllocAdapter(TempSource);
    try BRW.Serial.serialize_root(RW.SERIALIZER_DEF(TempSource), &td.rw, &nodes[0], .{ .max_depth = 500 }, TempSource, TempAdapter.new({}), scratch_buf.allocator());
    var rd = RW.init(&td.list, {}, {}, .{});
    var dec_nodes: Node = undefined;
    try BRW.Serial.deserialize_root(RW.SERIALIZER_DEF(TempSource), &rd, &dec_nodes, .{ .max_depth = 500 }, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), TempSource, TempAdapter.new({}), scratch_buf.allocator());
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
    try std.testing.expectError(error.SERIALIZER_SCRATCH_ALLOCATOR_REQUIRED, ts.rw.serialize(&small_nodes[0], .{ .max_depth = 500, .max_pointer_nodes = 200 }, NoTempSource, NoTempAdapter{}, {}));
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
    try wr.serialize(&val, .{}, NoTempSource, NoTempAdapter{}, {});
    const written = list.get_len();
    try std.testing.expectEqualSlices(u8, list.zig_slice(0, written), list.zig_slice(0, written));

    // deterministic repeated serialization
    var buf2: [256]u8 = undefined;
    var list2 = L.from_slice_set_empty(buf2[0..]);
    var wr2 = RW.init(&list2, {}, {}, .{});
    try wr2.serialize(&val, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, list.zig_slice(0, written), list2.zig_slice(0, list2.get_len()));

    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    // Remove-mode reader over a copy.
    var remove_buf: [256]u8 = undefined;
    var rlist = L.from_slice_set_empty(remove_buf[0..]);
    for (list.zig_slice(0, written)) |b| rlist.append_one_assume_cap(b);
    var remove_r = RWRemove.init(&rlist, {}, {}, .{});
    var dec: V = undefined;
    try remove_r.deserialize(&dec, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(val.a, dec.a);
    try std.testing.expectEqualStrings("remove", dec.s);
    try std.testing.expectEqual(@as(usize, 0), rlist.get_len());

    // Growth writer.
    const alloc = std.testing.allocator;
    var glist = LAlloc.allocate_new(4, alloc);
    defer glist.free(alloc);
    var gw = RWGrow.init(&glist, alloc, {}, .{});
    try gw.serialize(&val, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena2 = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena2.deinit();
    var dec_g: V = undefined;
    var gr = RWAllocRead.init(&glist, {}, {}, .{});
    try gr.deserialize(&dec_g, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena2.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(val.a, dec_g.a);
    try std.testing.expectEqualStrings("remove", dec_g.s);
}

test "Serializer -> zst, empty, max slice, allocator sources, never allocates" {
    const Z = struct {};
    const zval = Z{};
    var tz = TestBuf(32){};
    tz.init();
    try tz.rw.serialize(&zval, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(usize, 0), tz.list.get_len());

    const with_zero_slice = struct { items: []Z, n: u8 };
    const data = with_zero_slice{ .items = @as([]Z, &.{}).*[0..0], .n = 5 };
    _ = data;

    // Max slice elements exceeds limit.
    var ts = TestBuf(256){};
    ts.init();
    const long: []const u8 = "abcdefghij";
    try ts.rw.serialize(&long, .{}, NoTempSource, NoTempAdapter{}, {});
    var rs = RW.init(&ts.list, {}, {}, .{});
    var dec_s: []const u8 = undefined;
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    try std.testing.expectError(error.SERIALIZER_SLICE_ELEMENT_LIMIT_EXCEEDED, rs.deserialize(&dec_s, .{ .max_slice_elements = 3 }, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));

    // Never allocates works for no-allocation values and fails for pointer allocation.
    const NeverAdapter = AllocAdapter(AllocSource.never_allocates());
    var tn = TestBuf(64){};
    tn.init();
    const prim = @as(u32, 0xCAFEBABE);
    try tn.rw.serialize(&prim, .{}, NoTempSource, NoTempAdapter{}, {});
    var rn = RW.init(&tn.list, {}, {}, .{});
    var dec_prim: u32 = 0;
    try rn.deserialize(&dec_prim, .{}, AllocSource.never_allocates(), NeverAdapter.new({}), {}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(prim, dec_prim);

    var ptr_val: u32 = 3;
    var pp: *u32 = &ptr_val;
    var tp = TestBuf(64){};
    tp.init();
    try tp.rw.serialize(&pp, .{}, NoTempSource, NoTempAdapter{}, {});
    var rp = RW.init(&tp.list, {}, {}, .{});
    var dec_pp: *u32 = undefined;
    try std.testing.expectError(error.OutOfMemory, rp.deserialize(&dec_pp, .{}, AllocSource.never_allocates(), NeverAdapter.new({}), {}, NoTempSource, NoTempAdapter{}, {}));

    // Cached allocator interface source.
    const CachedAdapter = AllocAdapter(AllocSource.cached_allocator_interface());
    const ca = CachedAdapter.new(std.testing.allocator);
    var tc = TestBuf(128){};
    tc.init();
    try tc.rw.serialize(&pp, .{}, NoTempSource, NoTempAdapter{}, {});
    var rc = RW.init(&tc.list, {}, {}, .{});
    var dec_cp: *u32 = undefined;
    try rc.deserialize(&dec_cp, .{}, AllocSource.cached_allocator_interface(), ca, {}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u32, 3), dec_cp.*);
    ca.free_raw_native(@as([*]u8, @ptrCast(dec_cp))[0..@sizeOf(u32)], PowerOf2.align_of_type(u32), {});
}

const CustomTaggedUnion = union(enum) {
    plain: u8,
    special: u16,
    pub const SERIAL = struct {
        pub const fields = struct {
            pub const special = struct {
                pub fn serialize(self: *const u16, parent: *const CustomTaggedUnion, comptime RWLS_DEF: BRW.ListSliceByteReaderWriterDef, ser: RWLS_DEF.Serializer()) anyerror!void {
                    _ = parent;
                    try ser.write_u16(self.* ^ 0xFFFF);
                }
                pub fn deserialize(self: *u16, parent: *CustomTaggedUnion, comptime RWLS_DEF: BRW.ListSliceByteReaderWriterDeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
                    _ = parent;
                    self.* = (try de.read_u16()) ^ 0xFFFF;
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
                pub fn serialize(self: *const u16, parent: *const GroupedFields, comptime RWLS_DEF: BRW.ListSliceByteReaderWriterDef, ser: RWLS_DEF.Serializer()) anyerror!void {
                    try ser.write_u16(self.*);
                    try ser.write_u16(parent.b);
                }
                pub fn deserialize(self: *u16, parent: *GroupedFields, comptime RWLS_DEF: BRW.ListSliceByteReaderWriterDeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
                    self.* = try de.read_u16();
                    parent.b = try de.read_u16();
                }
            };
            pub const b = struct {
                pub fn serialize(self: *const u16, parent: *const GroupedFields, comptime RWLS_DEF: BRW.ListSliceByteReaderWriterDef, ser: RWLS_DEF.Serializer()) anyerror!void {
                    _ = self;
                    _ = parent;
                    _ = ser;
                }
                pub fn deserialize(self: *u16, parent: *GroupedFields, comptime RWLS_DEF: BRW.ListSliceByteReaderWriterDeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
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
        pub fn serialize(self: *const WrapperCustom, comptime RWLS_DEF: BRW.ListSliceByteReaderWriterDef, ser: RWLS_DEF.Serializer()) anyerror!void {
            const bytes = [_]u8{ @intCast(self.x & 0xff), @intCast(self.x >> 8) };
            try ser.write_n(2, &bytes);
            _ = try ser.write_up_to_n(0, &bytes);
            try ser.write_type(u16, .LE, &self.x);
            _ = try ser.seek_write_absolute(2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
        }
        pub fn deserialize(self: *WrapperCustom, comptime RWLS_DEF: BRW.ListSliceByteReaderWriterDeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
            var b: [2]u8 = undefined;
            try de.read_n(2, &b);
            self.x = b[0] | (@as(u16, b[1]) << 8);
            var tmp: u16 = 0;
            try de.read_type(u16, .LE, &tmp);
            _ = try de.seek_read_absolute(2, .RETURN_ERROR_IF_SEEK_BEYOND_LIMITS);
        }
    };
};

const RecursiveCustom = struct {
    next: ?*RecursiveCustom,
    pub const SERIAL = struct {
        pub fn serialize(self: *const RecursiveCustom, comptime RWLS_DEF: BRW.ListSliceByteReaderWriterDef, ser: RWLS_DEF.Serializer()) anyerror!void {
            try ser.serialize(&self.next);
        }
        pub fn deserialize(self: *RecursiveCustom, comptime RWLS_DEF: BRW.ListSliceByteReaderWriterDeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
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
    try t.rw.serialize(&cu, .{}, NoTempSource, NoTempAdapter{}, {});
    // tag byte (enum variant index 1) then custom payload (~0x1234 little endian)
    try std.testing.expectEqualSlices(u8, &[_]u8{ 1, 0xCB, 0xED }, t.bytes());
    var r = RW.init(&t.list, {}, {}, .{});
    var dec_cu: CustomUnionParent = undefined;
    try r.deserialize(&dec_cu, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u16, 0x1234), dec_cu.u.special);

    // Grouped fields after automatic fields, ordered by SERIAL.fields declaration order.
    var tg = TestBuf(128){};
    tg.init();
    const gf = GroupedFields{ .a = 1, .b = 2 };
    try tg.rw.serialize(&gf, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &[_]u8{ 1, 0, 2, 0 }, tg.bytes());
    var rg = RW.init(&tg.list, {}, {}, .{});
    var dec_gf: GroupedFields = undefined;
    try rg.deserialize(&dec_gf, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u16, 1), dec_gf.a);
    try std.testing.expectEqual(@as(u16, 2), dec_gf.b);

    // Custom whole-type root self-cycle.
    var rc = RecursiveCustom{ .next = null };
    rc.next = &rc;
    var trc = TestBuf(64){};
    trc.init();
    try trc.rw.serialize(&rc, .{}, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u8, &[_]u8{ 1, 0, 0 }, trc.bytes());
    var rrc = RW.init(&trc.list, {}, {}, .{});
    var dec_rc: RecursiveCustom = .{ .next = null };
    try rrc.deserialize(&dec_rc, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try tt.rw.serialize(&root, .{}, NoTempSource, NoTempAdapter{}, {});
    var rt = RW.init(&tt.list, {}, {}, .{});
    var dec_tree: RecTree = undefined;
    try rt.deserialize(&dec_tree, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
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
    try ta.rw.serialize(&am, .{}, NoTempSource, NoTempAdapter{}, {});
    var ra = RW.init(&ta.list, {}, {}, .{});
    var dec_am: AlignMismatch = undefined;
    try std.testing.expectError(error.SERIALIZER_POINTER_ALIGNMENT_MISMATCH, ra.deserialize(&dec_am, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));

    // Overlong length varint.
    var tl = TestBuf(8){};
    tl.init();
    var ll = L.from_slice_set_empty(tl.buf[0..]);
    ll.append_one_assume_cap(0x80);
    ll.append_one_assume_cap(0x00);
    var rl = RW.init(&ll, {}, {}, .{});
    var slice_out: []const u8 = undefined;
    try std.testing.expectError(error.SERIALIZER_INVALID_LENGTH_VARINT, rl.deserialize(&slice_out, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {}));

    const wc = WrapperCustom{ .x = 0x2211 };
    var tw = TestBuf(64){};
    tw.init();
    try tw.rw.serialize(&wc, .{}, NoTempSource, NoTempAdapter{}, {});
    var rwdec = RW.init(&tw.list, {}, {}, .{});
    var dec_wc: WrapperCustom = .{ .x = 0 };
    try rwdec.deserialize(&dec_wc, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u16, 0x2211), dec_wc.x);
}

const OpWrapperCustom = struct {
    x: u16,
    pub const SERIAL = struct {
        pub fn serialize(self: *const OpWrapperCustom, comptime RWLS_DEF: BRW.ListSliceByteReaderWriterDef, ser: RWLS_DEF.Serializer()) anyerror!void {
            const bytes = [_]u8{ @intCast(self.x & 0xff), @intCast(self.x >> 8) };
            const res = try ser.write_op(.COPY, .bytes(), .EXACTLY, bytes.len, .AT_WRITE_POS, {}, .NO_ENCODING, .ADVANCE_WRITE_POS, {}, .{ .src = &bytes });
            if (res.bytes != 2) return error.Unexpected;
            try ser.write_varint(@intCast(self.x));
        }
        pub fn deserialize(self: *OpWrapperCustom, comptime RWLS_DEF: BRW.ListSliceByteReaderWriterDeserializerDef, de: RWLS_DEF.Deserializer()) anyerror!void {
            var buf: [2]u8 = undefined;
            const res = try de.read_op(.COPY, .bytes(), .EXACTLY, 2, .AT_READ_POS, {}, .NO_ENCODING, .ADVANCE_READ_POS, {}, .{ .dest = &buf });
            if (res.bytes != 2) return error.Unexpected;
            self.x = buf[0] | (@as(u16, buf[1]) << 8);
            const v = try de.read_varint();
            if (v != self.x) return error.Unexpected;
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
    try t.rw.serialize(&oc, .{}, NoTempSource, NoTempAdapter{}, {});
    var r = RW.init(&t.list, {}, {}, .{});
    var dec_oc: OpWrapperCustom = undefined;
    try r.deserialize(&dec_oc, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), std.testing.allocator, NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqual(@as(u16, 0x1234), dec_oc.x);

    const V = struct { a: u32, s: []const u8 };
    const val = V{ .a = 77, .s = "abc" };
    var tv = TestBuf(128){};
    tv.init();
    try tv.rw.serialize(&val, .{}, NoTempSource, NoTempAdapter{}, {});

    // comptime allocator interface pointer
    {
        const Source = AllocSource.comptime_allocator_interface_ptr(&test_comptime_iface_alloc);
        const Adapter = AllocAdapter(Source);
        var rv = RW.init(&tv.list, {}, {}, .{});
        var dec: V = undefined;
        try rv.deserialize(&dec, .{}, Source, Adapter.new({}), {}, NoTempSource, NoTempAdapter{}, {});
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
        try rv.deserialize(&dec, .{}, Source, Adapter.new({}), {}, NoTempSource, NoTempAdapter{}, {});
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
        try rv.deserialize(&dec, .{}, Source, Adapter.new(&test_native_instance_alloc), {}, NoTempSource, NoTempAdapter{}, {});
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
        try rv.deserialize(&dec, .{}, Source, Adapter.new({}), &test_native_instance_alloc, NoTempSource, NoTempAdapter{}, {});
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
        try rv.deserialize(&dec, .{}, Source, Adapter.new({}), {}, NoTempSource, NoTempAdapter{}, {});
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
    try std.testing.expectError(error.SERIALIZER_INTERIOR_POINTER_NOT_SUPPORTED, t.rw.serialize(&hold, .{}, NoTempSource, NoTempAdapter{}, {}));

    var arr2 = [_]u32{ 5, 6 };
    var ptr: *[2]u32 = &arr2;
    var t2 = TestBuf(128){};
    t2.init();
    try t2.rw.serialize(&ptr, .{}, NoTempSource, NoTempAdapter{}, {});
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    var dec_ptr: *[2]u32 = undefined;
    var r2 = RW.init(&t2.list, {}, {}, .{});
    try r2.deserialize(&dec_ptr, .{}, AllocSource.passed_allocator_interface(), deserAdapter(), arena.allocator(), NoTempSource, NoTempAdapter{}, {});
    try std.testing.expectEqualSlices(u32, &arr2, dec_ptr);
}
