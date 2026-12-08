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

const assert_with_reason = Assert.assert_with_reason;
const assert_with_reason_debug_only = Assert.assert_with_reason_debug_only;
const assert_unreachable = Assert.assert_unreachable;
const assert_unreachable_err = Assert.assert_unreachable_err;
const assert_unreachable_err_always_panic = Assert.assert_unreachable_err_always_panic;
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

pub fn GLSInternal(comptime DEF: ListDef, comptime NUM: DEF.IDX, comptime _E_INT: type, comptime _FIELD_ENUM: type, comptime _ORDERED_FIELD_NAMES: [NUM][]const u8, comptime _ORDERED_FIELD_TYPES: [NUM]type, comptime _ORDERED_FIELD_OFFSETS: [NUM + 1]DEF.IDX) type {
    @setEvalBranchQuota(1_000_000);
    return struct {
        pub const List = DEF.List();
        pub const IDX = DEF.IDX;
        /// Widened transient index arithmetic. Never wider than u64.
        pub const WIDE_IDX = if (@bitSizeOf(usize) <= 32) u64 else usize;
        pub const ELEM = DEF.ELEM;
        pub const FIELD_LAYOUT = DEF.FIELD_LAYOUT;
        pub const INDEX_LAYOUT = DEF.INDEX_LAYOUT;
        pub const NUM_FIELDS = NUM;
        pub const OWNERSHIP = DEF.OWNERSHIP;
        pub const ORDERED_FIELD_NAMES = _ORDERED_FIELD_NAMES;
        pub const ORDERED_FIELD_TYPES = _ORDERED_FIELD_TYPES;
        pub const ORDERED_FIELD_OFFSETS = _ORDERED_FIELD_OFFSETS;
        pub const ALLOC_MODE = DEF.ALLOC_SOURCE;
        pub const SPLIT = FIELD_LAYOUT == .SPLIT_FIELDS;
        pub const PACKED_BITS = FIELD_LAYOUT == .PACKED_BITS;
        pub const BITS: comptime_int = if (PACKED_BITS) @bitSizeOf(ELEM) else 0;
        /// Number of whole elements that fit in one backing block. Only meaningful when
        /// `BITS` evenly divides `BACKING_BITS`.
        const ELEMS_PER_BLOCK: comptime_int = if (PACKED_BITS) BACKING_BITS / BITS else 1;
        /// The integer type used to back sub-byte packed elements in .PACKED_BITS mode. `u64` is
        /// used on platforms where `usize` is narrower than the element bits so that
        /// every supported element size fits in a single block.
        pub const BACKING_INT = if (PACKED_BITS) (if (@bitSizeOf(usize) >= @bitSizeOf(ELEM)) usize else u64) else ELEM;
        pub const BACKING_BITS: comptime_int = if (PACKED_BITS) @bitSizeOf(BACKING_INT) else 0;
        pub const VALUE_INT = if (PACKED_BITS) @Int(.unsigned, BITS) else void;
        pub const IS_STRUCT = Type.type_is_struct(ELEM);
        pub const IS_UNION = Type.type_is_union(ELEM);
        pub const MAX_ALIGN = if (PACKED_BITS) @alignOf(BACKING_INT) else @alignOf(ELEM);
        pub const SERIAL_IDXS = switch (INDEX_LAYOUT) {
            .SERIAL_INDEXES => true,
            else => false,
        };
        pub const IS_OWNED = OWNERSHIP != .REFERENCED_MUTABLE and OWNERSHIP != .REFERENCED_IMMUTABLE;
        pub const IS_ALLOCATED = OWNERSHIP == .OWNED_ALLOCATED;
        pub const IS_REFERENCE = !IS_OWNED;
        pub const IS_CONST = OWNERSHIP == .REFERENCED_IMMUTABLE;
        pub const HAS_ROOT_OFFSET = switch (INDEX_LAYOUT) {
            .SERIAL_INDEXES => false,
            .RING_BUFFER => true,
            .GAP_BUFFER => false,
        };
        pub const HAS_HEADER = INDEX_LAYOUT == .GAP_BUFFER;
        pub const IS_GAP = INDEX_LAYOUT == .GAP_BUFFER;
        pub const IS_MUTABLE = !IS_CONST;
        pub const ENUM_INT = _E_INT;
        pub const Field = _FIELD_ENUM;
        pub const MemPtr = if (SPLIT) (if (IS_CONST) [*]align(MAX_ALIGN) const u8 else [*]align(MAX_ALIGN) u8) else if (PACKED_BITS) (if (IS_CONST) [*]const BACKING_INT else [*]BACKING_INT) else (if (IS_CONST) [*]const ELEM else [*]ELEM);
        pub const ElemPtr = if (SPLIT) build: {
            if (IS_STRUCT) {
                const old_info = Type.extract_struct_info(ELEM);
                var new_info = old_info;
                for (old_info.field_types[0..], new_info.field_types[0..], new_info.field_attrs[0..]) |old_t, *new_t, *new_attr| {
                    new_t.* = @Pointer(.one, .{}, old_t, null);
                    new_attr.* = .{};
                }
                const PtrStruct = new_info.build_struct_type();
                break :build PtrStruct;
            } else if (IS_UNION) {
                const old_info = Type.extract_union_info(ELEM);
                var new_info = old_info;
                for (old_info.field_types[0..], new_info.field_types[0..], new_info.field_attrs[0..]) |old_t, *new_t, *new_attr| {
                    new_t.* = @Pointer(.one, .{}, old_t, null);
                    new_attr.* = .{};
                }
                const UnionStruct = new_info.build_union_type();
                break :build UnionStruct;
            } else {
                break :build *ELEM;
            }
        } else *ELEM;
        pub const ElemPtrMany = if (SPLIT) build: {
            if (IS_STRUCT) {
                const old_info = Type.extract_struct_info(ELEM);
                var new_info = old_info;
                for (old_info.field_types[0..], new_info.field_types[0..], new_info.field_attrs[0..]) |old_t, *new_t, *new_attr| {
                    new_t.* = @Pointer(.many, .{}, old_t, null);
                    new_attr.* = .{};
                }
                const PtrStruct = new_info.build_struct_type();
                break :build PtrStruct;
            } else if (IS_UNION) {
                const old_info = Type.extract_union_info(ELEM);
                var new_info = old_info;
                for (old_info.field_types[0..], new_info.field_types[0..], new_info.field_attrs[0..]) |old_t, *new_t, *new_attr| {
                    new_t.* = @Pointer(.many, .{}, old_t, null);
                    new_attr.* = .{};
                }
                const UnionStruct = new_info.build_union_type();
                break :build UnionStruct;
            } else {
                break :build [*]ELEM;
            }
        } else [*]ELEM;
        pub const ElemPtrConst = if (SPLIT) build: {
            if (IS_STRUCT) {
                const old_info = Type.extract_struct_info(ELEM);
                var new_info = old_info;
                for (old_info.field_types[0..], new_info.field_types[0..], new_info.field_attrs[0..]) |old_t, *new_t, *new_attr| {
                    new_t.* = @Pointer(.one, .{ .@"const" = true }, old_t, null);
                    new_attr.* = .{};
                }
                const PtrStruct = new_info.build_struct_type();
                break :build PtrStruct;
            } else if (IS_UNION) {
                const old_info = Type.extract_union_info(ELEM);
                var new_info = old_info;
                for (old_info.field_types[0..], new_info.field_types[0..], new_info.field_attrs[0..]) |old_t, *new_t, *new_attr| {
                    new_t.* = @Pointer(.one, .{ .@"const" = true }, old_t, null);
                    new_attr.* = .{};
                }
                const UnionStruct = new_info.build_union_type();
                break :build UnionStruct;
            } else {
                break :build *const ELEM;
            }
        } else *const ELEM;
        pub const ElemPtrManyConst = if (SPLIT) build: {
            if (IS_STRUCT) {
                const old_info = Type.extract_struct_info(ELEM);
                var new_info = old_info;
                for (old_info.field_types[0..], new_info.field_types[0..], new_info.field_attrs[0..]) |old_t, *new_t, *new_attr| {
                    new_t.* = @Pointer(.many, .{ .@"const" = true }, old_t, null);
                    new_attr.* = .{};
                }
                const PtrStruct = new_info.build_struct_type();
                break :build PtrStruct;
            } else if (IS_UNION) {
                const old_info = Type.extract_union_info(ELEM);
                var new_info = old_info;
                for (old_info.field_types[0..], new_info.field_types[0..], new_info.field_attrs[0..]) |old_t, *new_t, *new_attr| {
                    new_t.* = @Pointer(.many, .{ .@"const" = true }, old_t, null);
                    new_attr.* = .{};
                }
                const UnionStruct = new_info.build_union_type();
                break :build UnionStruct;
            } else {
                break :build [*]const ELEM;
            }
        } else [*]const ELEM;
        pub const TrueIdx = struct {
            idx: IDX,
            /// For `.PACKED_BITS`, the starting bit index inside `idx`'s backing block.
            bit_idx: if (FIELD_LAYOUT == .PACKED_BITS) IDX else void = if (FIELD_LAYOUT == .PACKED_BITS) 0 else {},

            pub inline fn new(idx: IDX) TrueIdx {
                return TrueIdx{ .idx = idx };
            }
            pub inline fn new_packed(block_idx: IDX, bit_idx: IDX) TrueIdx {
                return TrueIdx{ .idx = block_idx, .bit_idx = bit_idx };
            }
        };
        pub const Slice = ListSlice(.{ .ELEM = ELEM, .IDX = IDX, .FIELD_LAYOUT = FIELD_LAYOUT, .INDEX_LAYOUT = INDEX_LAYOUT, .OWNERSHIP = .REFERENCED_MUTABLE, .ALLOC_SOURCE = ALLOC_MODE });
        pub const SliceConst = ListSlice(.{ .ELEM = ELEM, .IDX = IDX, .FIELD_LAYOUT = FIELD_LAYOUT, .INDEX_LAYOUT = INDEX_LAYOUT, .OWNERSHIP = .REFERENCED_IMMUTABLE, .ALLOC_SOURCE = ALLOC_MODE });
        pub const ListAlloc = ListSlice(.{ .ELEM = ELEM, .IDX = IDX, .FIELD_LAYOUT = FIELD_LAYOUT, .INDEX_LAYOUT = INDEX_LAYOUT, .OWNERSHIP = .OWNED_ALLOCATED, .ALLOC_SOURCE = ALLOC_MODE });
        pub const ListNotAlloc = ListSlice(.{ .ELEM = ELEM, .IDX = IDX, .FIELD_LAYOUT = FIELD_LAYOUT, .INDEX_LAYOUT = INDEX_LAYOUT, .OWNERSHIP = .OWNED_NOT_ALLOCATED, .ALLOC_SOURCE = ALLOC_MODE });
        pub const IdxElemPair = struct { IDX, ELEM };
        pub const NULL_IDX = math.maxInt(IDX);
        pub const MAX_LEN = math.maxInt(IDX);
        pub const PassedAlloc = List.PassedAlloc;
        pub const NilPassedAlloc = List.NilPassedAlloc;
        pub const CachedAlloc = List.CachedAlloc;
        pub const InitAlloc = List.InitAlloc;
        pub const Alloc = List.Alloc;

        pub const RootPtr = if (SPLIT)
            (if (IS_CONST) Alloc.ConstPointerAlign(u8, PowerOf2.align_of_type(ELEM)) else Alloc.PointerAlign(u8, PowerOf2.align_of_type(ELEM)))
        else if (PACKED_BITS)
            (if (IS_CONST) Alloc.ConstPointer(BACKING_INT) else Alloc.Pointer(BACKING_INT))
        else
            (if (IS_CONST) Alloc.ConstPointer(ELEM) else Alloc.Pointer(ELEM));

        //****************
        // GAP_BUFFER HEADER
        //****************
        pub const Header = extern struct {
            gap_start: IDX,
            gap_end: IDX,
            total_len: IDX,
        };
        const HEADER_NATURAL_ALIGN = @alignOf(Header);
        pub const HEADER_ROOT_ALIGN: usize = switch (FIELD_LAYOUT) {
            .WHOLE_STRUCTS, .SPLIT_FIELDS => @alignOf(ELEM),
            .PACKED_BITS => @alignOf(BACKING_INT),
        };
        pub const HeaderPtr = if (HEADER_ROOT_ALIGN >= HEADER_NATURAL_ALIGN)
            *Header
        else
            *align(HEADER_ROOT_ALIGN) Header;
        pub const HeaderPtrConst = if (HEADER_ROOT_ALIGN >= HEADER_NATURAL_ALIGN)
            *const Header
        else
            *align(HEADER_ROOT_ALIGN) const Header;

        /// Virtual root unit used to step back over the header. SPLIT uses a
        /// whole alignment-unit byte array so the step is exact.
        const HeaderUnit = switch (FIELD_LAYOUT) {
            .WHOLE_STRUCTS => ELEM,
            .SPLIT_FIELDS => [@alignOf(ELEM)]u8,
            .PACKED_BITS => BACKING_INT,
        };
        pub const HEADER_UNIT_BYTES = @sizeOf(HeaderUnit);
        const POINTER_GRANULARITY: usize = switch (Alloc.POINTER_SOURCE) {
            .NATIVE => 1,
            .STATIC_RESOLVER => |R| R.ADDRESS_GRANULARITY.value_as_type(usize),
        };
        pub const HEADER_MULTIPLE = Math.least_common_multiple(usize, POINTER_GRANULARITY, HEADER_UNIT_BYTES);
        pub const HEADER_BYTES = Math.round_up_to_multiple(@as(usize, @sizeOf(Header)), HEADER_MULTIPLE);
        pub const HEADER_UNITS = HEADER_BYTES / HEADER_UNIT_BYTES;
        comptime {
            if (IS_GAP) std.debug.assert(HEADER_BYTES >= @sizeOf(Header));
        }

        inline fn header_base_ptr_impl(root: RootPtr) @TypeOf(root) {
            if (comptime SPLIT) {
                return root.to_element(HeaderUnit).decrement(HEADER_UNITS).to_element_aligned(u8, PowerOf2.align_of_type(ELEM));
            } else {
                return root.decrement(HEADER_UNITS);
            }
        }
        pub inline fn header(self: List) HeaderPtr {
            assert_with_reason(self.root_cap > 0, @src(), "no header exists when root_cap is zero", .{});
            const base = header_base_ptr_impl(self.root_ptr).ptr_many_never_null();
            return @ptrCast(@alignCast(base));
        }
        pub inline fn header_const(self: List) HeaderPtrConst {
            assert_with_reason(self.root_cap > 0, @src(), "no header exists when root_cap is zero", .{});
            const base = header_base_ptr_impl(self.root_ptr).ptr_many_never_null();
            return @ptrCast(@alignCast(base));
        }
        inline fn hdr(self: List) if (IS_CONST) HeaderPtrConst else HeaderPtr {
            if (comptime IS_CONST) return header_const(self);
            return header(self);
        }
        pub inline fn total_allocation_units(cap: IDX) usize {
            return switch (FIELD_LAYOUT) {
                .WHOLE_STRUCTS => @as(usize, cap) + HEADER_UNITS,
                .SPLIT_FIELDS => HEADER_BYTES + @as(usize, end_stride()) * @as(usize, cap),
                .PACKED_BITS => @as(usize, packed_blocks_for_elems(cap)) + HEADER_UNITS,
            };
        }
        inline fn assert_gap_structural_owner() void {
            if (comptime IS_GAP and IS_REFERENCE) {
                @compileError("ListSlice: structural edits (insert/delete) are not allowed through REFERENCED_* views in .GAP_BUFFER mode; use an owned list or a non-gap IndexLayout");
            }
        }

        inline fn hydrate(ptr: anytype) @TypeOf(ptr).PtrManyNeverNull {
            return ptr.ptr_many_never_null();
        }

        //****************
        // INITIALIZE
        //****************
        pub inline fn new(cached_alloc: CachedAlloc) List {
            return List{ .alloc = .new(cached_alloc) };
        }
        pub inline fn from_slice_keep_data(data_slice: []ELEM) List {
            assert_plain_slice_constructor();
            if (comptime PACKED_BITS) @compileError(".PACKED_BITS lists use a backing slice of usize/u64; use an allocating constructor instead, or slice an existing .PACKED_BITS ListSlice");
            var list = List{
                .root_ptr = RootPtr.new_from_any(data_slice.ptr),
                .root_cap = @intCast(data_slice.len),
                .data_len = @intCast(data_slice.len),
            };
            init_external_header(&list, true);
            return list;
        }
        pub fn from_slice_set_empty(data_slice: []ELEM) List {
            assert_plain_slice_constructor();
            if (comptime PACKED_BITS) @compileError(".PACKED_BITS lists use a backing slice of usize/u64; use an allocating constructor instead, or slice an existing .PACKED_BITS ListSlice");
            var list = List{
                .root_ptr = RootPtr.new_from_any(data_slice.ptr),
                .root_cap = @intCast(data_slice.len),
            };
            init_external_header(&list, false);
            return list;
        }
        pub fn from_slice_const_keep_data(data_slice: []const ELEM) SliceConst {
            assert_plain_slice_constructor();
            if (comptime PACKED_BITS) @compileError(".PACKED_BITS lists use a backing slice of usize/u64 and cannot be built from an element slice, , slice an existing .PACKED_BITS ListSlice");
            return SliceConst{
                .root_ptr = RootPtr.new_from_any(data_slice.ptr),
                .root_cap = @intCast(data_slice.len),
                .data_len = @intCast(data_slice.len),
            };
        }
        inline fn packed_elems_for_blocks(blocks: usize) IDX {
            if (comptime !PACKED_BITS) return @intCast(blocks);
            const bits = if (PACKED_BITS) BITS else 1;
            const total_bits: WIDE_IDX = @as(WIDE_IDX, blocks) * BACKING_BITS;
            return @intCast(total_bits / bits);
        }
        inline fn assert_header_backing_constructor() void {
            if (comptime !HAS_HEADER) {
                @compileError("ListSlice: *_with_header constructors require an IndexLayout with a backing header");
            }
        }
        inline fn assert_plain_slice_constructor() void {
            if (comptime HAS_HEADER) {
                @compileError("ListSlice: this IndexLayout requires a backing header; use the corresponding *_with_header constructor");
            }
        }
        inline fn external_data_bytes(cap: IDX) usize {
            return switch (FIELD_LAYOUT) {
                .WHOLE_STRUCTS => @as(usize, cap) * @sizeOf(ELEM),
                .SPLIT_FIELDS => @as(usize, cap) * @as(usize, end_stride()),
                .PACKED_BITS => @as(usize, packed_blocks_for_elems(cap)) * @sizeOf(BACKING_INT),
            };
        }
        inline fn external_root_ptr(data_base: anytype) RootPtr {
            const P = @TypeOf(data_base);
            const IS_BACKING_CONST = @typeInfo(P).pointer.attrs.@"const";
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    const T = if (IS_BACKING_CONST) [*]const ELEM else [*]ELEM;
                    const ptr: T = @ptrCast(@alignCast(data_base));
                    return RootPtr.new_from_any(ptr);
                },
                .SPLIT_FIELDS => {
                    const T = if (IS_BACKING_CONST) [*]align(HEADER_ROOT_ALIGN) const u8 else [*]align(HEADER_ROOT_ALIGN) u8;
                    const ptr: T = @ptrCast(@alignCast(data_base));
                    return RootPtr.new_from_any(ptr);
                },
                .PACKED_BITS => {
                    const T = if (IS_BACKING_CONST) [*]const BACKING_INT else [*]BACKING_INT;
                    const ptr: T = @ptrCast(@alignCast(data_base));
                    return RootPtr.new_from_any(ptr);
                },
            }
        }
        inline fn external_header_parts(backing_slice: anytype, cap: IDX) struct { RootPtr, if (@typeInfo(@TypeOf(std.mem.sliceAsBytes(backing_slice))).pointer.attrs.@"const") HeaderPtrConst else HeaderPtr } {
            assert_header_backing_constructor();
            const bytes = std.mem.sliceAsBytes(backing_slice);
            if (cap == 0) return .{ undefined, undefined };
            const data_bytes = external_data_bytes(cap);
            assert_with_reason(bytes.len >= HEADER_BYTES + data_bytes, @src(), "backing slice is too small: need {d} header bytes and {d} data bytes, got {d} total bytes", .{ HEADER_BYTES, data_bytes, bytes.len });
            const base = bytes.ptr;
            const data_base = base + HEADER_BYTES;
            const root = external_root_ptr(data_base);
            const H = if (@typeInfo(@TypeOf(bytes)).pointer.attrs.@"const") HeaderPtrConst else HeaderPtr;
            const h: H = @ptrCast(@alignCast(base));
            return .{ root, h };
        }
        inline fn init_external_header(list: *List, keep_data: bool) void {
            if (comptime HAS_HEADER) {
                if (list.root_cap == 0) return;
                const h = header(list.*);
                if (keep_data) {
                    h.gap_start = list.data_len;
                    h.gap_end = list.root_cap;
                    h.total_len = list.data_len;
                } else {
                    h.gap_start = 0;
                    h.gap_end = list.root_cap;
                    h.total_len = 0;
                }
            }
        }
        pub fn from_packed_slice_keep_data(data_slice: []BACKING_INT) List {
            assert_plain_slice_constructor();
            if (comptime !PACKED_BITS) @compileError("from_packed_slice_keep_data is only available in .PACKED_BITS mode");
            const cap = packed_elems_for_blocks(data_slice.len);
            var list = List{
                .root_ptr = RootPtr.new_from_any(data_slice.ptr),
                .root_cap = cap,
                .data_len = cap,
            };
            init_external_header(&list, true);
            return list;
        }
        pub fn from_packed_slice_set_empty(data_slice: []BACKING_INT) List {
            assert_plain_slice_constructor();
            if (comptime !PACKED_BITS) @compileError("from_packed_slice_set_empty is only available in .PACKED_BITS mode");
            var list = List{
                .root_ptr = RootPtr.new_from_any(data_slice.ptr),
                .root_cap = packed_elems_for_blocks(data_slice.len),
            };
            init_external_header(&list, false);
            return list;
        }
        pub fn from_packed_slice_const_keep_data(data_slice: []const BACKING_INT) SliceConst {
            assert_plain_slice_constructor();
            if (comptime !PACKED_BITS) @compileError("from_packed_slice_const_keep_data is only available in .PACKED_BITS mode");
            const cap = packed_elems_for_blocks(data_slice.len);
            return SliceConst{
                .root_ptr = RootPtr.new_from_any(data_slice.ptr),
                .root_cap = cap,
                .data_len = cap,
            };
        }
        pub fn from_slice_with_header_keep_data(backing_slice: anytype, data_cap: IDX) List {
            const root, const h = external_header_parts(backing_slice, data_cap);
            const list = List{ .root_ptr = root, .root_cap = data_cap, .data_len = data_cap };
            if (data_cap > 0) h.gap_start = data_cap;
            if (data_cap > 0) h.gap_end = data_cap;
            if (data_cap > 0) h.total_len = data_cap;
            return list;
        }
        pub fn from_slice_with_header_set_empty(backing_slice: anytype, data_cap: IDX) List {
            if (comptime @typeInfo(@TypeOf(std.mem.sliceAsBytes(backing_slice))).pointer.attrs.@"const") {
                @compileError("initializing a header requires a mutable backing slice");
            }
            const root, const h = external_header_parts(backing_slice, data_cap);
            const list = List{ .root_ptr = root, .root_cap = data_cap };
            if (data_cap > 0) h.gap_start = 0;
            if (data_cap > 0) h.gap_end = data_cap;
            if (data_cap > 0) h.total_len = 0;
            return list;
        }
        pub fn from_slice_with_header_const_keep_data(backing_slice: anytype, data_cap: IDX) SliceConst {
            const root, const h = external_header_parts(backing_slice, data_cap);
            if (data_cap > 0) {
                if (comptime @TypeOf(h) == HeaderPtrConst) {
                    assert_with_reason(h.gap_start == data_cap and h.gap_end == data_cap and h.total_len == data_cap, @src(), "const backing must contain an initialized header describing the complete data range", .{});
                } else {
                    h.gap_start = data_cap;
                    h.gap_end = data_cap;
                    h.total_len = data_cap;
                }
            }
            return SliceConst{ .root_ptr = root, .root_cap = data_cap, .data_len = data_cap };
        }
        pub fn from_packed_slice_with_header_keep_data(backing_slice: anytype, data_cap: IDX) List {
            if (comptime !PACKED_BITS) @compileError("from_packed_slice_with_header_keep_data is only available in .PACKED_BITS mode");
            return from_slice_with_header_keep_data(backing_slice, data_cap);
        }
        pub fn from_packed_slice_with_header_set_empty(backing_slice: anytype, data_cap: IDX) List {
            if (comptime !PACKED_BITS) @compileError("from_packed_slice_with_header_set_empty is only available in .PACKED_BITS mode");
            return from_slice_with_header_set_empty(backing_slice, data_cap);
        }
        pub fn from_packed_slice_with_header_const_keep_data(backing_slice: anytype, data_cap: IDX) SliceConst {
            if (comptime !PACKED_BITS) @compileError("from_packed_slice_with_header_const_keep_data is only available in .PACKED_BITS mode");
            return from_slice_with_header_const_keep_data(backing_slice, data_cap);
        }
        pub fn allocate_new(init_cap: IDX, init_alloc: InitAlloc) ListAlloc {
            var list = ListAlloc.new(Alloc.init_to_cached_alloc(init_alloc));
            realloc_internal(&list, init_cap, Alloc.init_to_passed_alloc(init_alloc), .ERRORS_ARE_UNREACHABLE);
            return list;
        }
        pub fn allocate_new_set_len(init_cap: IDX, init_alloc: InitAlloc) ListAlloc {
            var list = ListAlloc.new(Alloc.init_to_cached_alloc(init_alloc));
            realloc_internal(&list, init_cap, Alloc.init_to_passed_alloc(init_alloc), .ERRORS_ARE_UNREACHABLE);
            if (comptime IS_GAP) {
                if (list.root_cap == 0) {
                    list.data_len = 0;
                } else {
                    const h = hdr(list);
                    list.data_len = init_cap;
                    h.gap_start = init_cap;
                    h.gap_end = list.root_cap;
                    h.total_len = init_cap;
                }
            } else {
                list.set_len_unchecked(init_cap);
            }
            return list;
        }
        pub fn allocate_new_might_error(init_cap: IDX, init_alloc: InitAlloc) AllocErr!ListAlloc {
            var list = ListAlloc.new(Alloc.init_to_cached_alloc(init_alloc));
            try realloc_internal(&list, init_cap, Alloc.init_to_passed_alloc(init_alloc), .RETURN_ERRORS);
            return list;
        }
        pub fn from_allocated_slice_keep_data(data_slice: []ELEM, alloc: CachedAlloc) ListAlloc {
            assert_plain_slice_constructor();
            if (comptime PACKED_BITS) @compileError(".PACKED_BITS lists use a backing slice of usize/u64; use an allocating constructor instead, or slice an existing .PACKED_BITS ListSlice");
            var list = ListAlloc{
                .root_ptr = RootPtr.new_from_any(data_slice.ptr),
                .root_cap = @intCast(data_slice.len),
                .data_len = @intCast(data_slice.len),
                .alloc = Alloc.new(alloc),
            };
            init_external_header(&list, true);
            return list;
        }
        pub fn from_allocated_slice_set_empty(data_slice: []ELEM, alloc: CachedAlloc) ListAlloc {
            assert_plain_slice_constructor();
            if (comptime PACKED_BITS) @compileError(".PACKED_BITS lists use a backing slice of usize/u64; use an allocating constructor instead, or slice an existing .PACKED_BITS ListSlice");
            var list = ListAlloc{
                .root_ptr = RootPtr.new_from_any(data_slice.ptr),
                .root_cap = @intCast(data_slice.len),
                .alloc = Alloc.new(alloc),
            };
            init_external_header(&list, false);
            return list;
        }
        pub fn from_allocated_packed_slice_keep_data(data_slice: []BACKING_INT, alloc: CachedAlloc) ListAlloc {
            assert_plain_slice_constructor();
            if (comptime !PACKED_BITS) @compileError("from_allocated_packed_slice_keep_data is only available in .PACKED_BITS mode");
            const cap = packed_elems_for_blocks(data_slice.len);
            var list = ListAlloc{
                .root_ptr = RootPtr.new_from_any(data_slice.ptr),
                .root_cap = cap,
                .data_len = cap,
                .alloc = Alloc.new(alloc),
            };
            init_external_header(&list, true);
            return list;
        }
        pub fn from_allocated_packed_slice_set_empty(data_slice: []BACKING_INT, alloc: CachedAlloc) ListAlloc {
            assert_plain_slice_constructor();
            if (comptime !PACKED_BITS) @compileError("from_allocated_packed_slice_set_empty is only available in .PACKED_BITS mode");
            var list = ListAlloc{
                .root_ptr = RootPtr.new_from_any(data_slice.ptr),
                .root_cap = packed_elems_for_blocks(data_slice.len),
                .alloc = Alloc.new(alloc),
            };
            init_external_header(&list, false);
            return list;
        }

        pub fn from_allocated_slice_with_header_keep_data(backing_slice: anytype, data_cap: IDX, alloc: CachedAlloc) ListAlloc {
            const root, const h = external_header_parts(backing_slice, data_cap);
            if (data_cap > 0) h.gap_start = data_cap;
            if (data_cap > 0) h.gap_end = data_cap;
            if (data_cap > 0) h.total_len = data_cap;
            return ListAlloc{ .root_ptr = root, .root_cap = data_cap, .data_len = data_cap, .alloc = Alloc.new(alloc) };
        }
        pub fn from_allocated_slice_with_header_set_empty(backing_slice: anytype, data_cap: IDX, alloc: CachedAlloc) ListAlloc {
            if (comptime @typeInfo(@TypeOf(std.mem.sliceAsBytes(backing_slice))).pointer.attrs.@"const") {
                @compileError("initializing a header requires a mutable backing slice");
            }
            const root, const h = external_header_parts(backing_slice, data_cap);
            if (data_cap > 0) h.gap_start = 0;
            if (data_cap > 0) h.gap_end = data_cap;
            if (data_cap > 0) h.total_len = 0;
            return ListAlloc{ .root_ptr = root, .root_cap = data_cap, .alloc = Alloc.new(alloc) };
        }
        pub fn from_allocated_packed_slice_with_header_keep_data(backing_slice: anytype, data_cap: IDX, alloc: CachedAlloc) ListAlloc {
            if (comptime !PACKED_BITS) @compileError("from_allocated_packed_slice_with_header_keep_data is only available in .PACKED_BITS mode");
            return from_allocated_slice_with_header_keep_data(backing_slice, data_cap, alloc);
        }
        pub fn from_allocated_packed_slice_with_header_set_empty(backing_slice: anytype, data_cap: IDX, alloc: CachedAlloc) ListAlloc {
            if (comptime !PACKED_BITS) @compileError("from_allocated_packed_slice_with_header_set_empty is only available in .PACKED_BITS mode");
            return from_allocated_slice_with_header_set_empty(backing_slice, data_cap, alloc);
        }

        //****************
        // ASSERT/UTILS
        //****************
        fn assert_valid_idx(self: List, idx: IDX, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(idx < self.data_len, src, "index `{d}` is out of bounds (len = {d})", .{ idx, self.data_len });
        }
        fn assert_idx_plus_count_less_equal_len(self: List, idx: IDX, count: IDX, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(idx + count <= self.data_len, src, "index plus count `{d} + {d}` is out of bounds (len = {d})", .{ idx, count, self.data_len });
        }
        fn assert_valid_idx_or_zero_if_len_is_zero(self: List, idx: IDX, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason((self.data_len == 0 and idx == 0) or (idx < self.data_len), src, "index `{d}` is out of bounds (len = {d})", .{ idx, self.data_len });
        }
        fn assert_valid_range(self: List, start: IDX, end_exclusive: IDX, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(start <= end_exclusive, src, "start index is after end index exclusive ({d} > {d})", .{ start, end_exclusive });
            assert_with_reason(end_exclusive <= get_len(
                self,
            ), src, "end_exclusive index is after data len ({d} > {d})", .{ end_exclusive, get_len(
                self,
            ) });
        }
        fn assert_valid_range_3(self: List, start: IDX, middle: IDX, end_exclusive: IDX, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(start <= middle, src, "start index is after middle index ({d} > {d})", .{ start, middle });
            assert_with_reason(middle <= end_exclusive, src, "middle index is after end_exclusive index ({d} > {d})", .{ middle, end_exclusive });
            assert_with_reason(end_exclusive <= get_len(
                self,
            ), src, "end_exclusive index is after data len ({d} > {d})", .{ end_exclusive, get_len(
                self,
            ) });
        }
        fn assert_valid_idx_or_len(self: List, idx: IDX, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(idx <= self.data_len, src, "index `{d}` is out of bounds (len = {d})", .{ idx, self.data_len });
        }
        fn assert_count_less_equal_slice_offset(self: List, count: IDX, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(count <= get_slice_offset(self), src, "count `{d}` greater than slice offset (offset = {d})", .{ count, get_slice_offset(self) });
        }
        fn assert_count_less_equal_len(self: List, count: IDX, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(count <= self.data_len, src, "count `{d}` is greater than len (len = {d})", .{ count, self.data_len });
        }
        fn assert_count_less_equal_data_unused_space(self: List, count: IDX, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(count <= (get_cap(
                self,
            ) - get_len(
                self,
            )), src, "count `{d}` greater than data cap minus data len (free space = {d})", .{ count, get_cap(
                self,
            ) - get_len(
                self,
            ) });
        }
        fn assert_count_less_equal_data_unused_space_for_overlapping_copy(self: List, count: IDX, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(count <= (get_cap(
                self,
            ) - get_len(
                self,
            )), src, "memory region to append/prepend/insert overlaps with own memory region, but copy len `{d}` is greater than data cap minus data len (free space = {d}): self needs to be reallocated, but reallocating invalidates the memory region to copy. Call `grow_capacity_if_needed_for_n_more_elems(vals.get_len())` first then re-aquire the new vals slice before attempting to copy over.", .{ count, get_cap(
                self,
            ) - get_len(
                self,
            ) });
        }
        fn assert_whole_struct_for_ptr(comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(!SPLIT, src, "cannot get whole struct pointer in .SPLIT_FIELDS mode", .{});
        }
        fn assert_whole_struct_for_zig_slice(comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(!SPLIT, src, "cannot get normal slice in .SPLIT_FIELDS mode", .{});
        }
        fn assert_start_less_end_exclusive(start: IDX, end_excl: IDX, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(start < end_excl, src, "start must be <= end_exclusive, got {d} > {d}", .{ start, end_excl });
        }
        fn assert_start_less_or_equal_end_exclusive(start: IDX, end_excl: IDX, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(start <= end_excl, src, "start must be <= end_exclusive, got {d} > {d}", .{ start, end_excl });
        }
        fn assert_serial_indexes(comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(SERIAL_IDXS, src, "indexes must be serially in order at this point", .{});
        }
        fn assert_owned(comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(IS_OWNED, src, "slice is not owned (reference to memory only)", .{});
        }
        fn assert_owned_not_allocated(comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(IS_OWNED and !IS_ALLOCATED, src, "slice is not owned OR list is allocated", .{});
        }
        fn assert_reference(comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(IS_REFERENCE, src, "list is not a reference to owned memory", .{});
        }
        fn assert_reference_mutable(comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(IS_REFERENCE and IS_MUTABLE, src, "list/slice is not a mutable reference to owned memory", .{});
        }
        fn assert_owned_allocated(comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(IS_ALLOCATED, src, "cannot alter capacity/memory pointer on non-owned or non-allocated memory", .{});
        }
        fn assert_len_less_equal_cap(self: List, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(get_len(
                self,
            ) <= get_cap(
                self,
            ), src, "len is > cap ({d} > {d})", .{ self.data_len, get_cap(
                self,
            ) });
        }
        fn assert_len_greater_equal_count(self: List, count: IDX, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(count <= get_len(
                self,
            ), src, "count is > len ({d} > {d})", .{ count, self.data_len });
        }
        fn assert_len_plus_count_less_equal_cap(self: List, count: IDX, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason((self.data_len + count) <= get_cap(
                self,
            ), src, "(len + count) is > cap (({d} + {d}) > {d})", .{ self.data_len, count, get_cap(
                self,
            ) });
        }
        fn assert_mutable(comptime src: ?std.lang.SourceLocation) void {
            comptime assert_with_reason(IS_MUTABLE, src, "pointer is not mutable", .{});
        }
        fn assert_immutable(comptime src: ?std.lang.SourceLocation) void {
            comptime assert_with_reason(!IS_MUTABLE, src, "pointer is mutable", .{});
        }
        fn assert_split_fields(comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(SPLIT, src, "fields are not split", .{});
        }
        fn assert_not_packed_bits(comptime src: ?std.lang.SourceLocation, comptime what: []const u8) void {
            assert_with_reason(!PACKED_BITS, src, "{s} is not available in .PACKED_BITS mode", .{what});
        }
        fn assert_not_ring_buffer(comptime src: ?std.lang.SourceLocation, comptime what: []const u8) void {
            assert_with_reason(INDEX_LAYOUT == .SERIAL_INDEXES, src, "{s} is not available in .RING_BUFFER or .GAP_BUFFER mode, use zig_split_slices_in_order_*() (whole-struct layouts) or get/field access instead", .{what});
        }
        fn assert_stack_can_support_sort_len(comptime SETTINGS: QuicksortSettings, data_len: IDX, comptime src: ?std.lang.SourceLocation) void {
            const needed_stack_len: u8 = @intCast(std.math.log2_int(IDX, data_len) + 2);
            assert_with_reason(SETTINGS.QUICKSORT_MAX_STACK >= needed_stack_len, src, "the provided `.QUICKSORT_MAX_STACK` setting ({d}) is too small, need stack len {d} for given the data len {d}", .{ SETTINGS.QUICKSORT_MAX_STACK, needed_stack_len, data_len });
        }
        fn assert_goolib_list(comptime T: type, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(@hasDecl(T, "LIST_DEF"), src, "type is not a Goolib List, got type `{s}`", .{@typeName(T)});
            assert_with_reason(@TypeOf(@field(T, "LIST_DEF")) == ListDef, src, "type is not a Goolib List (`LIST_DEF` decl is type `{s}`), got type `{s}`", .{ @typeName(@TypeOf(@field(T, "LIST_DEF"))), @typeName(T) });
            assert_with_reason(T == T.LIST_DEF.List(), src, "type is not a Goolib List (`T` != `T.LIST_DEF.List()`, got type `{s}`", .{@typeName(T)});
        }
        fn assert_goolib_list_ptr(comptime T: type, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(Type.type_is_pointer_or_slice(T), src, "type is not a pointer to Goolib List, got type `{s}`", .{@typeName(T)});
            const TT = @typeInfo(T).pointer.child;
            assert_goolib_list(TT, src);
        }
        fn assert_goolib_list_ptr_get_list_type(comptime T: type, comptime src: ?std.lang.SourceLocation) type {
            assert_with_reason(Type.type_is_pointer_or_slice(T), src, "type is not a pointer to Goolib List, got type `{s}`", .{@typeName(T)});
            const TT = @typeInfo(T).pointer.child;
            assert_goolib_list(TT, src);
            return TT;
        }
        fn assert_goolib_list_ptr_with_same_elem_type_get_list_type(comptime T: type, comptime src: ?std.lang.SourceLocation) type {
            assert_with_reason(Type.type_is_pointer_or_slice(T), src, "type is not a pointer to Goolib List, got type `{s}`", .{@typeName(T)});
            const TT = @typeInfo(T).pointer.child;
            assert_goolib_list_with_same_elem(TT, src);
            return TT;
        }
        fn assert_goolib_list_with_same_elem(comptime T: type, comptime src: ?std.lang.SourceLocation) void {
            assert_goolib_list(T, src);
            assert_with_reason(T.LIST_DEF.ELEM == ELEM, src, "Goolib list does not have matching element type (got `{s}`, need `{s}`)", .{ @typeName(T.LIST_DEF.ELEM), @typeName(ELEM) });
        }
        fn assert_goolib_list_ptr_with_same_elem(comptime T: type, comptime src: ?std.lang.SourceLocation) void {
            const TT = assert_goolib_list_ptr_get_list_type(T, src);
            assert_with_reason(TT.LIST_DEF.ELEM == ELEM, src, "Goolib list does not have matching element type (got `{s}`, need `{s}`)", .{ @typeName(TT.LIST_DEF.ELEM), @typeName(ELEM) });
        }
        inline fn assert_no_mem_overlap(a: []const ELEM, b: []const ELEM, comptime src: ?std.lang.SourceLocation) void {
            assert_with_reason(!memory_overlaps(ELEM, a, b), src, "memory slices cannot alias (overlap)", .{});
        }
        inline fn memory_overlaps(comptime T: type, a: []const T, b: []const T) bool {
            return (@intFromPtr(a.ptr) < @intFromPtr(b.ptr + b.len)) and (@intFromPtr(b.ptr) < @intFromPtr(a.ptr + a.len));
        }
        inline fn list_memory_overlaps(a: anytype, b: anytype) bool {
            const aa = list_value_or_ptr_deref(a);
            const AA = Type.child_type_or_type(@TypeOf(aa));
            const bb = list_value_or_ptr_deref(b);
            const BB = Type.child_type_or_type(@TypeOf(bb));
            if (aa.root_cap == 0 or bb.root_cap == 0) return false;
            if (AA.LIST_DEF.FIELD_LAYOUT != BB.LIST_DEF.FIELD_LAYOUT) {
                return false;
            }
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    const a_root = hydrate(aa.root_ptr);
                    const b_root = hydrate(bb.root_ptr);
                    return (@intFromPtr(a_root) < @intFromPtr(b_root + bb.root_cap)) and (@intFromPtr(b_root) < @intFromPtr(a_root + aa.root_cap));
                },
                .SPLIT_FIELDS => {
                    const a_root = hydrate(aa.root_ptr);
                    const b_root = hydrate(bb.root_ptr);
                    const a_stride: usize = @intCast(AA.IMPL.ORDERED_FIELD_OFFSETS[AA.IMPL.NUM_FIELDS]);
                    const b_stride: usize = @intCast(BB.IMPL.ORDERED_FIELD_OFFSETS[BB.IMPL.NUM_FIELDS]);
                    return (@intFromPtr(a_root) < @intFromPtr(b_root + b_stride * @as(usize, bb.root_cap))) and (@intFromPtr(b_root) < @intFromPtr(a_root + a_stride * @as(usize, aa.root_cap)));
                },
                .PACKED_BITS => {
                    const a_root = hydrate(aa.root_ptr);
                    const b_root = hydrate(bb.root_ptr);
                    const a_blocks: IDX = @intCast(packed_blocks_for_elems(@intCast(aa.root_cap)));
                    const b_blocks: IDX = @intCast(packed_blocks_for_elems(@intCast(bb.root_cap)));
                    return (@intFromPtr(a_root) < @intFromPtr(b_root + b_blocks)) and (@intFromPtr(b_root) < @intFromPtr(a_root + a_blocks));
                },
            }
        }

        inline fn list_shares_header(a: anytype, b: anytype) bool {
            const aa = list_value_or_ptr_deref(a);
            const AA = Type.child_type_or_type(@TypeOf(aa));
            const bb = list_value_or_ptr_deref(b);
            const BB = Type.child_type_or_type(@TypeOf(bb));
            if (comptime AA.LIST_DEF.INDEX_LAYOUT != .GAP_BUFFER or BB.LIST_DEF.INDEX_LAYOUT != .GAP_BUFFER) return false;
            if (aa.root_cap == 0 or bb.root_cap == 0) return false;
            const ah = AA.IMPL.header_const(list_value_or_ptr_deref(aa));
            const bh = BB.IMPL.header_const(list_value_or_ptr_deref(bb));
            return @intFromPtr(ah) == @intFromPtr(bh);
        }
        inline fn list_same_storage(a: anytype, b: anytype) bool {
            return list_memory_overlaps(a, b) or list_shares_header(a, b);
        }
        inline fn list_same_mapping(a: anytype, b: anytype) bool {
            const aa = list_value_or_ptr_deref(a);
            const AA = Type.child_type_or_type(@TypeOf(aa));
            const bb = list_value_or_ptr_deref(b);
            const BB = Type.child_type_or_type(@TypeOf(bb));
            if (comptime AA.LIST_DEF.IDX != BB.LIST_DEF.IDX or AA.LIST_DEF.FIELD_LAYOUT != BB.LIST_DEF.FIELD_LAYOUT or AA.LIST_DEF.INDEX_LAYOUT != BB.LIST_DEF.INDEX_LAYOUT) return false;
            if (aa.root_cap != bb.root_cap) return false;
            if (aa.root_cap == 0) return true;
            if (@intFromPtr(hydrate(aa.root_ptr)) != @intFromPtr(hydrate(bb.root_ptr))) return false;
            if (comptime AA.LIST_DEF.INDEX_LAYOUT == .RING_BUFFER) {
                if (aa.root_offset != bb.root_offset) return false;
            }
            if (comptime AA.LIST_DEF.INDEX_LAYOUT == .GAP_BUFFER) {
                if (!list_shares_header(aa, bb)) return false;
            }
            return true;
        }
        inline fn assert_gap_no_storage_alias(self: anytype, other: anytype, comptime src: ?std.lang.SourceLocation) void {
            if (comptime IS_GAP) {
                assert_with_reason(!list_same_storage(self, other), src, "GAP_BUFFER structural edits cannot consume a view into the same storage/header; make an explicit snapshot first", .{});
            }
        }

        inline fn end_stride() IDX {
            return ORDERED_FIELD_OFFSETS[NUM_FIELDS];
        }
        inline fn field_begin_stride(comptime field: Field) IDX {
            return ORDERED_FIELD_OFFSETS[@backingInt(field)];
        }
        inline fn field_begin_stride_fidx(comptime fidx: usize) IDX {
            return ORDERED_FIELD_OFFSETS[fidx];
        }
        pub fn FieldType(comptime field: Field) type {
            return ORDERED_FIELD_TYPES[@backingInt(field)];
        }
        pub inline fn FieldTypeFidx(comptime fidx: usize) type {
            return ORDERED_FIELD_TYPES[fidx];
        }
        inline fn get_root_offset(self: List) IDX {
            if (comptime HAS_ROOT_OFFSET) return self.root_offset;
            return 0;
        }
        inline fn get_slice_offset(self: List) IDX {
            if (comptime IS_REFERENCE) return self.slice_offset;
            return 0;
        }
        inline fn packed_blocks_for_elems(cap: IDX) IDX {
            if (comptime !PACKED_BITS) return cap;
            if (cap == 0) return 0;
            const total_bits: u128 = @as(u128, cap) * BITS;
            return @intCast((total_bits + (BACKING_BITS - 1)) / BACKING_BITS);
        }
        inline fn elem_to_raw(val: ELEM) VALUE_INT {
            return switch (@typeInfo(ELEM)) {
                .int, .float, .@"struct", .@"union" => @bitCast(val),
                .bool => @intFromBool(val),
                .@"enum" => @bitCast(@backingInt(val)),
                else => unreachable,
            };
        }
        inline fn raw_to_elem(raw: VALUE_INT) ELEM {
            return switch (@typeInfo(ELEM)) {
                .int, .float, .@"struct", .@"union" => @bitCast(raw),
                .bool => raw != 0,
                .@"enum" => @fromBackingInt(@bitCast(raw)),
                else => unreachable,
            };
        }
        inline fn packed_pattern_128(val: ELEM) u128 {
            var pattern: u128 = @intCast(elem_to_raw(val));
            comptime var width = BITS;
            inline while (width < 128) : (width *= 2) {
                pattern |= pattern << width;
            }
            return pattern;
        }
        inline fn packed_repeated_block(val: ELEM) BACKING_INT {
            return @truncate(packed_pattern_128(val));
        }
        inline fn packed_repeated_block_at(val: ELEM, block_idx: IDX) BACKING_INT {
            const phase: u7 = @intCast((@as(WIDE_IDX, block_idx) * BACKING_BITS) % BITS);
            return @truncate(packed_pattern_128(val) >> phase);
        }
        inline fn packed_get_raw(self: List, tidx: TrueIdx) VALUE_INT {
            const root = hydrate(self.root_ptr);
            const block_idx = tidx.idx;
            const bit_idx: IDX = tidx.bit_idx;
            if (comptime BITS == BACKING_BITS) return @intCast(root[block_idx]);
            if (bit_idx + BITS <= BACKING_BITS) {
                return @truncate(root[block_idx] >> @intCast(bit_idx));
            }
            const block_cap = packed_blocks_for_elems(self.root_cap);
            const lo: u128 = @intCast(root[block_idx]);
            const hi: u128 = if (block_idx + 1 < block_cap) @intCast(root[block_idx + 1]) else 0;
            const combined = lo | (hi << BACKING_BITS);
            return @truncate(combined >> @intCast(bit_idx));
        }
        inline fn packed_set_raw(self: List, tidx: TrueIdx, raw: VALUE_INT) void {
            const root = hydrate(self.root_ptr);
            const block_idx = tidx.idx;
            const bit_idx: IDX = tidx.bit_idx;
            if (comptime BITS == BACKING_BITS) {
                root[block_idx] = @intCast(raw);
                return;
            }
            const block_cap = packed_blocks_for_elems(self.root_cap);
            if (bit_idx + BITS <= BACKING_BITS) {
                const mask: BACKING_INT = ((@as(BACKING_INT, 1) << BITS) - 1) << @intCast(bit_idx);
                root[block_idx] = (root[block_idx] & ~mask) | (@as(BACKING_INT, raw) << @intCast(bit_idx));
                return;
            }
            const value: u128 = @intCast(raw);
            const value_mask: u128 = (@as(u128, 1) << BITS) - 1;
            const block_mask: u128 = (@as(u128, 1) << BACKING_BITS) - 1;
            const shifted_value = (value & value_mask) << @intCast(bit_idx);
            const shifted_mask = value_mask << @intCast(bit_idx);
            var combined: u128 = @intCast(root[block_idx]);
            if (block_idx + 1 < block_cap) {
                combined |= @as(u128, @intCast(root[block_idx + 1])) << BACKING_BITS;
            }
            combined = (combined & ~shifted_mask) | shifted_value;
            root[block_idx] = @intCast(combined & block_mask);
            assert_with_reason(block_idx + 1 < block_cap, @src(), "packed element straddles a backing block that is outside the allocated block range", .{});
            root[block_idx + 1] = @intCast((combined >> BACKING_BITS) & block_mask);
        }
        fn memset_packed_elementwise(self: List, val: ELEM, start: IDX, end_exclusive: IDX) void {
            var i = start;
            while (i < end_exclusive) : (i += 1) {
                set_true_idx(self, true_idx(self, i), val);
            }
        }
        fn memset_packed_physical(self: List, val: ELEM, start: IDX, end_exclusive: IDX) void {
            if (start == end_exclusive) return;
            if (comptime BACKING_BITS % BITS != 0) {
                var i = start;
                while (i < end_exclusive) : (i += 1) set_true_idx(self, physical_true_idx(i), val);
                return;
            }
            var idx = start;
            var tidx = physical_true_idx(idx);
            while (idx < end_exclusive and tidx.bit_idx != 0) {
                set_true_idx(self, tidx, val);
                idx += 1;
                tidx = physical_true_idx(idx);
            }
            const remaining = end_exclusive - idx;
            const num_blocks = @divFloor(remaining, ELEMS_PER_BLOCK);
            if (num_blocks > 0) {
                const root = hydrate(self.root_ptr);
                @memset(root[tidx.idx .. tidx.idx + num_blocks], packed_repeated_block(val));
                idx += num_blocks * ELEMS_PER_BLOCK;
            }
            while (idx < end_exclusive) : (idx += 1) set_true_idx(self, physical_true_idx(idx), val);
        }
        fn memset_packed_gap_logical(self: List, val: ELEM, start: IDX, end_exclusive: IDX) void {
            var idx = start;
            const h = hdr(self);
            const off = get_slice_offset(self);
            while (idx < end_exclusive) {
                const global = idx + off;
                const first = global < h.gap_start;
                const run = if (first) @min(end_exclusive - idx, h.gap_start - global) else end_exclusive - idx;
                const physical = if (first) global else global + (h.gap_end - h.gap_start);
                memset_packed_physical(self, val, physical, physical + run);
                idx += run;
            }
        }
        /// Requires `BACKING_BITS % BITS == 0`. Ring buffers additionally require
        /// the capacity to be a whole number of backing blocks.
        fn memset_packed_blockwise(self: List, val: ELEM, start: IDX, end_exclusive: IDX) void {
            var num_left = end_exclusive - start;
            var idx = start;
            var tidx = true_idx(self, start);
            while (num_left > 0 and tidx.bit_idx != 0) {
                set_true_idx(self, tidx, val);
                idx += 1;
                tidx = true_idx(self, idx);
                num_left -= 1;
            }
            if (num_left >= ELEMS_PER_BLOCK) {
                const num_blocks = @divFloor(num_left, ELEMS_PER_BLOCK);
                const num_elems = num_blocks * ELEMS_PER_BLOCK;
                const block_set = packed_repeated_block(val);
                const ptr = self.root_ptr.ptr_many_never_null();
                switch (comptime INDEX_LAYOUT) {
                    .SERIAL_INDEXES => {
                        const block_cap = packed_blocks_for_elems(self.root_cap);
                        assert_with_reason(tidx.idx + num_blocks <= block_cap, @src(), "packed memset would write past the backing block range", .{});
                        @memset(ptr[tidx.idx..(tidx.idx + num_blocks)], block_set);
                    },
                    .RING_BUFFER => {
                        const total_blocks = @divExact(self.root_cap, ELEMS_PER_BLOCK);
                        assert_with_reason(tidx.idx < total_blocks, @src(), "packed ring memset start block is out of range", .{});
                        const first_len = @min(num_blocks, total_blocks - tidx.idx);
                        const second_len = num_blocks - first_len;
                        @memset(ptr[tidx.idx..(tidx.idx + first_len)], block_set);
                        if (second_len > 0) @memset(ptr[0..second_len], block_set);
                    },
                    .GAP_BUFFER => unreachable,
                }
                idx += num_elems;
                tidx = true_idx(self, idx);
                num_left -= num_elems;
            }
            while (num_left > 0) {
                set_true_idx(self, tidx, val);
                idx += 1;
                tidx = true_idx(self, idx);
                num_left -= 1;
            }
        }
        /// Moves whole backing blocks. Requires source and destination block starts
        /// to be block-aligned and `num_blocks` to fit in the backing ring.
        fn move_packed_blocks(self: List, src_logical_start: IDX, dst_logical_start: IDX, num_blocks: IDX, forward: bool) void {
            const cap_blocks: IDX = @divExact(self.root_cap, ELEMS_PER_BLOCK);
            const src_block0 = true_idx(self, src_logical_start).idx;
            const dst_block0 = true_idx(self, dst_logical_start).idx;
            assert_with_reason(true_idx(self, src_logical_start).bit_idx == 0, @src(), "packed block move source must be block aligned", .{});
            assert_with_reason(true_idx(self, dst_logical_start).bit_idx == 0, @src(), "packed block move destination must be block aligned", .{});
            const base = self.root_ptr.ptr_many_never_null();
            var pieces: [3]RingMovePiece = undefined;
            var num_pieces: usize = 0;
            var idx: IDX = 0;
            while (idx < num_blocks) {
                const src_phys: IDX = @intCast((@as(WIDE_IDX, src_block0) + @as(WIDE_IDX, idx)) % @as(WIDE_IDX, cap_blocks));
                const dst_phys: IDX = @intCast((@as(WIDE_IDX, dst_block0) + @as(WIDE_IDX, idx)) % @as(WIDE_IDX, cap_blocks));
                const piece_len = @min(@min(num_blocks - idx, cap_blocks - src_phys), cap_blocks - dst_phys);
                assert_with_reason(num_pieces < pieces.len, @src(), "packed block move unexpectedly required more than {d} physical pieces", .{pieces.len});
                pieces[num_pieces] = .{ .src_phys = src_phys, .dst_phys = dst_phys, .len = piece_len };
                num_pieces += 1;
                idx += piece_len;
            }
            if (forward) {
                for (pieces[0..num_pieces]) |piece| {
                    @memmove(base[piece.dst_phys..][0..piece.len], base[piece.src_phys..][0..piece.len]);
                }
            } else {
                var i = num_pieces;
                while (i > 0) {
                    i -= 1;
                    const piece = pieces[i];
                    @memmove(base[piece.dst_phys..][0..piece.len], base[piece.src_phys..][0..piece.len]);
                }
            }
        }
        /// Blockwise packed move used when both endpoints start at the same bit
        /// offset within a backing block.
        fn move_packed_blockwise(self: List, old_start: IDX, old_end_exclusive: IDX, new_start: IDX) void {
            const len = old_end_exclusive - old_start;
            const phase: usize = @intCast(true_idx(self, old_start).bit_idx / BITS);
            const leading: IDX = @intCast((ELEMS_PER_BLOCK - phase) % ELEMS_PER_BLOCK);
            const forward = new_start < old_start;

            if (len <= leading) {
                if (forward) {
                    var i: IDX = 0;
                    while (i < len) : (i += 1) move_one_overwrite(self, old_start + i, new_start + i);
                } else {
                    var i = len;
                    while (i > 0) {
                        i -= 1;
                        move_one_overwrite(self, old_start + i, new_start + i);
                    }
                }
                return;
            }

            const after_leading = len - leading;
            const full_blocks: IDX = @divFloor(after_leading, ELEMS_PER_BLOCK);
            const block_elems = full_blocks * ELEMS_PER_BLOCK;
            const trailing = after_leading - block_elems;

            if (forward) {
                var i: IDX = 0;
                while (i < leading) : (i += 1) move_one_overwrite(self, old_start + i, new_start + i);
                if (full_blocks > 0) {
                    move_packed_blocks(self, old_start + leading, new_start + leading, full_blocks, true);
                }
                i = 0;
                while (i < trailing) : (i += 1) {
                    move_one_overwrite(self, old_start + leading + block_elems + i, new_start + leading + block_elems + i);
                }
            } else {
                var i = trailing;
                while (i > 0) {
                    i -= 1;
                    move_one_overwrite(self, old_start + leading + block_elems + i, new_start + leading + block_elems + i);
                }
                if (full_blocks > 0) {
                    move_packed_blocks(self, old_start + leading, new_start + leading, full_blocks, false);
                }
                i = leading;
                while (i > 0) {
                    i -= 1;
                    move_one_overwrite(self, old_start + i, new_start + i);
                }
            }
        }
        inline fn true_idx(self: List, idx: IDX) TrueIdx {
            const elem_idx = switch (comptime INDEX_LAYOUT) {
                .SERIAL_INDEXES => idx + get_root_offset(self) + get_slice_offset(self),
                .RING_BUFFER => blk: {
                    if (self.root_cap == 0) break :blk 0;
                    const wide_idx = @as(WIDE_IDX, idx) + @as(WIDE_IDX, get_root_offset(self)) + @as(WIDE_IDX, get_slice_offset(self));
                    break :blk @as(IDX, @intCast(wide_idx % @as(WIDE_IDX, self.root_cap)));
                },
                .GAP_BUFFER => blk: {
                    const global = idx + get_slice_offset(self);
                    const h = hdr(self);
                    const gs = h.gap_start;
                    if (global < gs) break :blk global;
                    break :blk global + (h.gap_end - gs);
                },
            };
            if (comptime PACKED_BITS) {
                const bit_pos = @as(WIDE_IDX, elem_idx) * BITS;
                return TrueIdx.new_packed(@intCast(bit_pos / BACKING_BITS), @intCast(bit_pos % BACKING_BITS));
            }
            return TrueIdx.new(elem_idx);
        }
        /// Maps a physical element index to its `TrueIdx`, bypassing the ring
        /// offset and slice offset. Used when re-laying-out a ring buffer.
        inline fn physical_true_idx(phys_idx: IDX) TrueIdx {
            if (comptime PACKED_BITS) {
                const bit_pos = @as(WIDE_IDX, phys_idx) * BITS;
                return TrueIdx.new_packed(@intCast(bit_pos / BACKING_BITS), @intCast(bit_pos % BACKING_BITS));
            }
            return TrueIdx.new(phys_idx);
        }

        //****************
        // GAP_BUFFER HELPERS
        //****************
        /// Global logical index -> physical element index.
        inline fn gap_phys(self: List, global: IDX) IDX {
            const h = hdr(self);
            const gs: IDX = h.gap_start;
            if (global < gs) return global;
            return global + (h.gap_end - gs);
        }
        inline fn gap_get_phys(self: List, phys: IDX) ELEM {
            return get_true_idx(self, physical_true_idx(phys));
        }
        inline fn gap_set_phys(self: List, phys: IDX, val: ELEM) void {
            set_true_idx(self, physical_true_idx(phys), val);
        }
        /// Move `count` physical elements from `src` to `dst`. @memmove semantics.
        inline fn gap_move_physical(self: *List, src: IDX, dst: IDX, count: IDX) void {
            if (count == 0 or src == dst) return;
            if (comptime PACKED_BITS) {
                gap_move_physical_packed(self, src, dst, count);
                return;
            }
            const root = hydrate(self.root_ptr);
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    @memmove(root[dst .. dst + count], root[src .. src + count]);
                },
                .SPLIT_FIELDS => {
                    inline for (0..NUM_FIELDS) |fidx| {
                        const slab = field_slice_from_root(self.*, root, fidx);
                        @memmove(slab[dst .. dst + count], slab[src .. src + count]);
                    }
                },
                .PACKED_BITS => unreachable,
            }
        }
        fn gap_move_physical_packed(self: *List, src: IDX, dst: IDX, count: IDX) void {
            if (count == 0 or src == dst) return;
            const src_tidx = physical_true_idx(src);
            const dst_tidx = physical_true_idx(dst);
            if (comptime BACKING_BITS % BITS == 0) {
                if (src_tidx.bit_idx == dst_tidx.bit_idx) {
                    const phase: IDX = src_tidx.bit_idx / BITS;
                    const leading = @min(count, (ELEMS_PER_BLOCK - phase) % ELEMS_PER_BLOCK);
                    const after_leading = count - leading;
                    const full_blocks = @divFloor(after_leading, ELEMS_PER_BLOCK);
                    if (full_blocks > 0) {
                        const block_elems = full_blocks * ELEMS_PER_BLOCK;
                        const trailing = after_leading - block_elems;
                        const src_blocks = physical_true_idx(src + leading).idx;
                        const dst_blocks = physical_true_idx(dst + leading).idx;
                        const root = hydrate(self.root_ptr);
                        if (dst < src) {
                            var i: IDX = 0;
                            while (i < leading) : (i += 1) gap_set_phys(self.*, dst + i, gap_get_phys(self.*, src + i));
                            @memmove(root[dst_blocks..][0..full_blocks], root[src_blocks..][0..full_blocks]);
                            i = 0;
                            while (i < trailing) : (i += 1) {
                                const off = leading + block_elems + i;
                                gap_set_phys(self.*, dst + off, gap_get_phys(self.*, src + off));
                            }
                        } else {
                            var i = trailing;
                            while (i > 0) {
                                i -= 1;
                                const off = leading + block_elems + i;
                                gap_set_phys(self.*, dst + off, gap_get_phys(self.*, src + off));
                            }
                            @memmove(root[dst_blocks..][0..full_blocks], root[src_blocks..][0..full_blocks]);
                            i = leading;
                            while (i > 0) {
                                i -= 1;
                                gap_set_phys(self.*, dst + i, gap_get_phys(self.*, src + i));
                            }
                        }
                        return;
                    }
                }
            }
            if (dst < src) {
                var i: IDX = 0;
                while (i < count) : (i += 1) gap_set_phys(self.*, dst + i, gap_get_phys(self.*, src + i));
            } else {
                var i = count;
                while (i > 0) {
                    i -= 1;
                    gap_set_phys(self.*, dst + i, gap_get_phys(self.*, src + i));
                }
            }
        }
        inline fn gap_move_to(self: *List, target: IDX) void {
            assert_gap_structural_owner();
            const h = hdr(self.*);
            const hs: IDX = h.gap_start;
            const he: IDX = h.gap_end;
            const gl: IDX = he - hs;
            if (target == hs) return;
            if (target > hs) {
                const d = target - hs;
                gap_move_physical(self, he, hs, d);
                h.gap_start = target;
                h.gap_end = target + gl;
            } else {
                const d = hs - target;
                gap_move_physical(self, target, target + gl, d);
                h.gap_start = target;
                h.gap_end = target + gl;
            }
        }
        inline fn gap_insert_slot(self: *List, idx: IDX) IDX {
            assert_gap_structural_owner();
            const h = hdr(self.*);
            if (idx != h.gap_start) gap_move_to(self, idx);
            const slot: IDX = h.gap_start;
            h.gap_start += 1;
            h.total_len += 1;
            self.data_len += 1;
            return slot;
        }
        inline fn gap_bulk_insert(self: *List, idx: IDX, count: IDX) IDX {
            assert_gap_structural_owner();
            if (count == 0) return idx;
            const h = hdr(self.*);
            if (idx != h.gap_start) gap_move_to(self, idx);
            const slot: IDX = h.gap_start;
            h.gap_start += count;
            h.total_len += count;
            self.data_len += count;
            return slot;
        }
        inline fn gap_remove_slot(self: *List, idx: IDX) void {
            assert_gap_structural_owner();
            const h = hdr(self.*);
            const gs: IDX = h.gap_start;
            if (idx + 1 == gs) {
                h.gap_start = gs - 1;
            } else if (idx == gs) {
                h.gap_end += 1;
            } else if (idx < gs) {
                gap_move_to(self, idx + 1);
                h.gap_start = idx;
            } else {
                gap_move_to(self, idx);
                h.gap_end += 1;
            }
            h.total_len -= 1;
            self.data_len -= 1;
        }
        inline fn gap_bulk_remove(self: *List, s: IDX, e: IDX) void {
            assert_gap_structural_owner();
            const count: IDX = e - s;
            if (count == 0) return;
            const h = hdr(self.*);
            const gs: IDX = h.gap_start;
            if (s <= gs and e >= gs) {
                const right = e - gs;
                h.gap_start = s;
                h.gap_end += right;
            } else if (e <= gs) {
                gap_move_to(self, e);
                h.gap_start = s;
            } else {
                gap_move_to(self, s);
                h.gap_end += count;
            }
            h.total_len -= count;
            self.data_len -= count;
        }
        fn gap_swap_remove(self: *List, idx: IDX) ELEM {
            assert_gap_structural_owner();
            const h = hdr(self.*);
            const gs: IDX = h.gap_start;
            const ge: IDX = h.gap_end;
            const phys = gap_phys(self.*, idx);
            const removed = gap_get_phys(self.*, phys);
            if (idx + 1 == gs) {
                h.gap_start = gs - 1;
            } else if (idx == gs) {
                h.gap_end = ge + 1;
            } else if (gs > 0) {
                gap_set_phys(self.*, phys, gap_get_phys(self.*, gs - 1));
                gap_set_phys(self.*, gs - 1, removed);
                h.gap_start = gs - 1;
            } else {
                gap_set_phys(self.*, phys, gap_get_phys(self.*, ge));
                gap_set_phys(self.*, ge, removed);
                h.gap_end = ge + 1;
            }
            h.total_len -= 1;
            self.data_len -= 1;
            return removed;
        }
        const GapInterval = struct { start: IDX, end: IDX };
        const GapIntervals = struct {
            items: [4]GapInterval = undefined,
            len: usize = 0,
            fn push(self: *GapIntervals, iv: GapInterval) void {
                if (iv.start < iv.end) {
                    self.items[self.len] = iv;
                    self.len += 1;
                }
            }
            fn count(self: GapIntervals) usize {
                var n: usize = 0;
                for (self.items[0..self.len]) |iv| n += iv.end - iv.start;
                return n;
            }
        };
        fn gap_subtract_one(in: *const GapIntervals, cut: GapInterval) GapIntervals {
            var out = GapIntervals{};
            for (in.items[0..in.len]) |iv| {
                if (iv.end <= cut.start or iv.start >= cut.end) {
                    out.push(iv);
                    continue;
                }
                if (iv.start < cut.start) out.push(.{ .start = iv.start, .end = cut.start });
                if (iv.end > cut.end) out.push(.{ .start = cut.end, .end = iv.end });
            }
            return out;
        }
        fn gap_subtract_many(in: *const GapIntervals, cut: *const GapIntervals) GapIntervals {
            var cur = in.*;
            for (cut.items[0..cut.len]) |c| cur = gap_subtract_one(&cur, c);
            return cur;
        }
        fn gap_pair_swap_difference(self: *List, target: GapIntervals, src: GapIntervals) void {
            const src_tail = gap_subtract_many(&src, &target);
            const tgt_tail = gap_subtract_many(&target, &src);
            if (src_tail.len == 0 or tgt_tail.len == 0) return;
            var remaining = src_tail.count();
            var si: usize = 0;
            var ti: usize = 0;
            var so: IDX = src_tail.items[0].start;
            var to: IDX = tgt_tail.items[0].start;
            while (remaining > 0) {
                while (si < src_tail.len and so >= src_tail.items[si].end) {
                    si += 1;
                    if (si < src_tail.len) so = src_tail.items[si].start;
                }
                while (ti < tgt_tail.len and to >= tgt_tail.items[ti].end) {
                    ti += 1;
                    if (ti < tgt_tail.len) to = tgt_tail.items[ti].start;
                }
                if (si >= src_tail.len or ti >= tgt_tail.len) break;
                const a = gap_phys(self.*, so);
                const b = gap_phys(self.*, to);
                const va = gap_get_phys(self.*, a);
                const vb = gap_get_phys(self.*, b);
                gap_set_phys(self.*, a, vb);
                gap_set_phys(self.*, b, va);
                so += 1;
                to += 1;
                remaining -= 1;
            }
        }
        fn gap_swap_remove_range(self: *List, s: IDX, e: IDX) void {
            assert_gap_structural_owner();
            const count: IDX = e - s;
            if (count == 0) return;
            const h = hdr(self.*);
            const gs: IDX = h.gap_start;
            const ge: IDX = h.gap_end;
            if (count == h.total_len) {
                h.gap_start = 0;
                h.gap_end = self.root_cap;
                h.total_len = 0;
                self.data_len = 0;
                return;
            }
            // 1. Touch/straddle: widen only.
            if (s <= gs and e >= gs) {
                const right = e - gs;
                h.gap_start = s;
                h.gap_end = ge + right;
                h.total_len -= count;
                self.data_len -= count;
                return;
            }
            // 2. Opposite-side disjoint copy.
            if (e <= gs) {
                if (self.root_cap - ge >= count) {
                    gap_move_physical(self, ge, s, count);
                    h.gap_end = ge + count;
                    h.total_len -= count;
                    self.data_len -= count;
                    return;
                }
            } else {
                const gl = ge - gs;
                if (gs >= count) {
                    gap_move_physical(self, gs - count, s + gl, count);
                    h.gap_start = gs - count;
                    h.total_len -= count;
                    self.data_len -= count;
                    return;
                }
            }
            // 3. Same-side source: pair S \ T with T \ S.
            const a: IDX = @min(count, gs);
            const b: IDX = count - a;
            var src = GapIntervals{};
            if (a > 0) src.push(.{ .start = gs - a, .end = gs });
            if (b > 0) src.push(.{ .start = gs, .end = gs + b });
            var tgt = GapIntervals{};
            tgt.push(.{ .start = s, .end = e });
            gap_pair_swap_difference(self, tgt, src);
            h.gap_start = gs - a;
            h.gap_end = ge + b;
            h.total_len -= count;
            self.data_len -= count;
        }
        inline fn gap_set_len(self: *List, new_len: IDX) void {
            assert_gap_structural_owner();
            const old_len = self.data_len;
            if (new_len == old_len) return;
            if (new_len < old_len) {
                gap_bulk_remove(self, new_len, old_len);
            } else {
                _ = gap_bulk_insert(self, old_len, new_len - old_len);
            }
        }
        /// Piecewise logical block move for gap buffers. Emits at most three
        /// physical pieces (the gap is one discontinuity in source and destination)
        /// and copies them in memmove order.
        fn gap_move_logical_block(self: List, old_start: IDX, old_end_exclusive: IDX, new_start: IDX) void {
            if (old_start == old_end_exclusive or old_start == new_start) return;
            const delta: i64 = @as(i64, @intCast(new_start)) - @as(i64, @intCast(old_start));
            const off = get_slice_offset(self);
            const a: IDX = old_start + off;
            const b: IDX = old_end_exclusive + off;
            const h = hdr(self);
            const gs: IDX = h.gap_start;
            var cuts: [2]IDX = undefined;
            var ncuts: usize = 0;
            if (a < gs and gs < b) {
                cuts[ncuts] = gs;
                ncuts += 1;
            }
            const dst_cross = @as(i64, @intCast(gs)) - delta;
            if (dst_cross > @as(i64, @intCast(a)) and dst_cross < @as(i64, @intCast(b))) {
                const c: IDX = @intCast(dst_cross);
                if (ncuts == 0 or cuts[0] != c) {
                    cuts[ncuts] = c;
                    ncuts += 1;
                }
            }
            if (ncuts == 2 and cuts[0] > cuts[1]) std.mem.swap(IDX, &cuts[0], &cuts[1]);
            var starts: [3]IDX = undefined;
            var ends: [3]IDX = undefined;
            var n: usize = 0;
            var prev = a;
            for (cuts[0..ncuts]) |c| {
                starts[n] = prev;
                ends[n] = c;
                n += 1;
                prev = c;
            }
            starts[n] = prev;
            ends[n] = b;
            n += 1;
            if (delta > 0) {
                var k = n;
                while (k > 0) {
                    k -= 1;
                    const p = starts[k];
                    const q = ends[k];
                    const dst_logical: IDX = @intCast(@as(i64, @intCast(p)) + delta);
                    gap_move_physical(@constCast(&self), gap_phys(self, p), gap_phys(self, dst_logical), q - p);
                }
            } else {
                var k: usize = 0;
                while (k < n) : (k += 1) {
                    const p = starts[k];
                    const q = ends[k];
                    const dst_logical: IDX = @intCast(@as(i64, @intCast(p)) + delta);
                    gap_move_physical(@constCast(&self), gap_phys(self, p), gap_phys(self, dst_logical), q - p);
                }
            }
        }
        inline fn normalize_gap_for_cap_change(self: *List, new_len: IDX) void {
            assert_gap_structural_owner();
            const h = hdr(self.*);
            if (new_len < self.data_len) {
                gap_bulk_remove(self, new_len, self.data_len);
            } else if (new_len > self.data_len) {
                gap_move_to(self, self.data_len);
            }
            h.gap_start = new_len;
            h.gap_end = self.root_cap;
            h.total_len = new_len;
            self.data_len = new_len;
        }
        fn reverse_physical_range(self: List, start: IDX, end_exclusive: IDX) void {
            var left = start;
            var right = end_exclusive;
            while (left + 1 < right) {
                right -= 1;
                swap_true_idx(self, physical_true_idx(left), physical_true_idx(right));
                left += 1;
            }
        }
        fn rotate_physical_left(self: List, start: IDX, end_exclusive: IDX, shift: IDX) void {
            if (shift == 0 or start + 1 >= end_exclusive) return;
            reverse_physical_range(self, start, start + shift);
            reverse_physical_range(self, start + shift, end_exclusive);
            reverse_physical_range(self, start, end_exclusive);
        }
        /// Rewrites a ring buffer so that its logical element `0` sits at physical
        /// element `0`, keeping the first `keep_len` elements. This must be called
        /// before changing `root_cap`, because changing the capacity also changes
        /// where a non-zero `root_offset` wraps.
        fn normalize_ring_for_cap_change(self: *List, keep_len: IDX) void {
            if (comptime INDEX_LAYOUT != .RING_BUFFER) return;
            const old_offset = self.root_offset;
            if (old_offset == 0) return;
            const seg_len = @min(self.root_cap, old_offset +| keep_len);
            if (seg_len > 1) {
                const shift = old_offset % seg_len;
                rotate_physical_left(self.*, 0, seg_len, shift);
            }
            self.root_offset = 0;
        }
        /// `.SPLIT_FIELDS` stores each field in its own slab whose position depends
        /// on the capacity. Re-lay-out the kept elements when the capacity changes.
        fn relayout_split_fields_for_cap_change(self: List, old_cap: IDX, new_cap: IDX, keep_len: IDX) void {
            if (comptime FIELD_LAYOUT != .SPLIT_FIELDS) return;
            if (old_cap == new_cap or keep_len == 0 or new_cap == 0) return;
            const root = hydrate(self.root_ptr);
            const keep: usize = @intCast(keep_len);
            if (new_cap > old_cap) {
                // Move later fields first so their destinations do not clobber
                // the still-unmoved sources of fields with smaller offsets.
                inline for (0..NUM_FIELDS) |k| {
                    const fidx = NUM_FIELDS - 1 - k;
                    const T = FieldTypeFidx(fidx);
                    const old_byte_off: usize = @as(usize, ORDERED_FIELD_OFFSETS[fidx]) * @as(usize, old_cap);
                    const new_byte_off: usize = @as(usize, ORDERED_FIELD_OFFSETS[fidx]) * @as(usize, new_cap);
                    const old_ptr: [*]T = @ptrCast(@alignCast(root + old_byte_off));
                    const new_ptr: [*]T = @ptrCast(@alignCast(root + new_byte_off));
                    @memmove(new_ptr[0..keep], old_ptr[0..keep]);
                }
            } else {
                // Shrinking moves fields towards the front; process them in
                // ascending order for the same reason.
                inline for (0..NUM_FIELDS) |fidx| {
                    const T = FieldTypeFidx(fidx);
                    const old_byte_off: usize = @as(usize, ORDERED_FIELD_OFFSETS[fidx]) * @as(usize, old_cap);
                    const new_byte_off: usize = @as(usize, ORDERED_FIELD_OFFSETS[fidx]) * @as(usize, new_cap);
                    const old_ptr: [*]T = @ptrCast(@alignCast(root + old_byte_off));
                    const new_ptr: [*]T = @ptrCast(@alignCast(root + new_byte_off));
                    @memmove(new_ptr[0..keep], old_ptr[0..keep]);
                }
            }
        }
        inline fn slice_idx_to_root_idx(self: List, idx: IDX) IDX {
            return idx + get_slice_offset(self);
        }
        inline fn root_idx_to_slice_idx(self: List, idx: IDX) IDX {
            return idx - get_slice_offset(self);
        }
        inline fn assign_val_to_elem_ptr(elem_ptr: ElemPtr, val: ELEM) void {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    elem_ptr.* = val;
                },
                .SPLIT_FIELDS => {
                    inline for (ORDERED_FIELD_NAMES[0..]) |fname| {
                        @field(elem_ptr, fname).* = @field(val, fname);
                    }
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot assign through an element pointer in .PACKED_BITS mode", .{});
                },
            }
        }
        inline fn field_slice_from_root(self: List, root: MemPtr, comptime FIDX: usize) if (IS_CONST) [*]const FieldTypeFidx(FIDX) else [*]FieldTypeFidx(FIDX) {
            const stride = ORDERED_FIELD_OFFSETS[FIDX] * self.root_cap;
            return @ptrCast(@alignCast(root + stride));
        }
        inline fn field_slice_from_field_idx(self: List, comptime FIDX: usize) if (IS_CONST) [*]const FieldTypeFidx(FIDX) else [*]FieldTypeFidx(FIDX) {
            return field_slice_from_root(self, hydrate(self.root_ptr), FIDX);
        }
        inline fn logical_to_physical(self: List, idx: IDX) IDX {
            return switch (comptime INDEX_LAYOUT) {
                .SERIAL_INDEXES => idx + get_root_offset(self) + get_slice_offset(self),
                .RING_BUFFER => blk: {
                    if (self.root_cap == 0) break :blk 0;
                    const wide_idx = @as(WIDE_IDX, idx) + @as(WIDE_IDX, get_root_offset(self)) + @as(WIDE_IDX, get_slice_offset(self));
                    break :blk @as(IDX, @intCast(wide_idx % @as(WIDE_IDX, self.root_cap)));
                },
                .GAP_BUFFER => blk: {
                    const global = idx + get_slice_offset(self);
                    const h = hdr(self);
                    const gs = h.gap_start;
                    break :blk if (global < gs) global else global + (h.gap_end - gs);
                },
            };
        }
        /// Memsets a logical range in a contiguous typed array. Ring buffers and
        /// gap buffers are handled with at most two physical slices.
        fn memset_logical(self: List, base: anytype, start: IDX, end_exclusive: IDX, val: anytype) void {
            const count = end_exclusive - start;
            if (count == 0) return;
            const phys_start = logical_to_physical(self, start);
            switch (comptime INDEX_LAYOUT) {
                .SERIAL_INDEXES => {
                    @memset(base[phys_start .. phys_start + count], val);
                },
                .RING_BUFFER => {
                    const first_len = @min(count, self.root_cap - phys_start);
                    const second_len = count - first_len;
                    @memset(base[phys_start .. phys_start + first_len], val);
                    if (second_len > 0) @memset(base[0..second_len], val);
                },
                .GAP_BUFFER => {
                    const h = hdr(self);
                    const global = start + get_slice_offset(self);
                    const gs = h.gap_start;
                    if (global >= gs) {
                        @memset(base[phys_start .. phys_start + count], val);
                    } else {
                        const first_len = @min(count, gs - global);
                        @memset(base[phys_start .. phys_start + first_len], val);
                        if (first_len < count) {
                            const rest = count - first_len;
                            const ge = h.gap_end;
                            @memset(base[ge .. ge + rest], val);
                        }
                    }
                },
            }
        }
        const RingMovePiece = struct {
            src_phys: IDX,
            dst_phys: IDX,
            len: IDX,
        };
        /// Moves a logical block within the same list. Ring buffers are split into
        /// at most three physical pieces (two possible source wraps and two possible
        /// destination wraps), then copied front-to-back or back-to-front exactly
        /// like `@memmove`.
        fn move_logical_typed(self: List, base: anytype, old_start: IDX, old_end_exclusive: IDX, new_start: IDX) void {
            const count = old_end_exclusive - old_start;
            if (count == 0 or old_start == new_start) return;
            const cap = self.root_cap;
            if (cap == 0) return;
            const off: IDX = @intCast((@as(WIDE_IDX, get_root_offset(self)) + @as(WIDE_IDX, get_slice_offset(self))) % @as(WIDE_IDX, cap));
            var pieces: [3]RingMovePiece = undefined;
            var num_pieces: usize = 0;
            var idx = old_start;
            while (idx < old_end_exclusive) {
                const src_phys: IDX = @intCast((@as(WIDE_IDX, off) + @as(WIDE_IDX, idx)) % @as(WIDE_IDX, cap));
                const dest_idx = new_start + (idx - old_start);
                const dst_phys: IDX = @intCast((@as(WIDE_IDX, off) + @as(WIDE_IDX, dest_idx)) % @as(WIDE_IDX, cap));
                const piece_len = @min(@min(old_end_exclusive - idx, cap - src_phys), cap - dst_phys);
                assert_with_reason(num_pieces < pieces.len, @src(), "ring move unexpectedly required more than {d} physical pieces", .{pieces.len});
                pieces[num_pieces] = .{ .src_phys = src_phys, .dst_phys = dst_phys, .len = piece_len };
                num_pieces += 1;
                idx += piece_len;
            }
            if (new_start < old_start) {
                for (pieces[0..num_pieces]) |piece| {
                    @memmove(base[piece.dst_phys..][0..piece.len], base[piece.src_phys..][0..piece.len]);
                }
            } else {
                var i = num_pieces;
                while (i > 0) {
                    i -= 1;
                    const piece = pieces[i];
                    @memmove(base[piece.dst_phys..][0..piece.len], base[piece.src_phys..][0..piece.len]);
                }
            }
        }
        inline fn root_field_ptr(self: List, comptime FIELD: Field) if (IS_CONST) [*]const FieldType(FIELD) else [*]FieldType(FIELD) {
            return field_slice_from_field_idx(self, @backingInt(FIELD));
        }
        pub inline fn contiguous_indexes_after_index_inclusive(self: List, start: IDX) IDX {
            switch (comptime INDEX_LAYOUT) {
                .SERIAL_INDEXES => return self.data_len - start,
                .RING_BUFFER => {
                    if (start >= self.data_len) return 0;
                    if (self.root_cap == 0) return 0;
                    const elem_idx: IDX = @intCast((@as(WIDE_IDX, start) + @as(WIDE_IDX, get_root_offset(self)) + @as(WIDE_IDX, get_slice_offset(self))) % @as(WIDE_IDX, self.root_cap));
                    return @min(self.root_cap - elem_idx, self.data_len - start);
                },
                .GAP_BUFFER => {
                    if (start >= self.data_len) return 0;
                    const global = start + get_slice_offset(self);
                    const h = hdr(self);
                    const gs = h.gap_start;
                    if (global >= gs) return self.data_len - start;
                    return @min(gs - global, self.data_len - start);
                },
            }
        }
        inline fn contiguous_indexes_after_index_inclusive_max(self: List, start: IDX, max: IDX) IDX {
            return @min(max, contiguous_indexes_after_index_inclusive(self, start));
        }
        inline fn get_list_def(comptime TT: type) ListDef {
            assert_goolib_list(TT, @src());
            return TT.LIST_DEF;
        }
        inline fn coerce_anytype_to_list_with_same_elem_type(val_: anytype) get_list_def(@TypeOf(val_)).List() {
            const VAL_ = @TypeOf(val_);
            assert_goolib_list_with_same_elem(VAL_, @src());
            const VAL_DEF: ListDef = VAL_.LIST_DEF;
            const VAL = VAL_DEF.List();
            return @as(VAL, val_);
        }
        inline fn coerce_anytype_to_list_ptr_with_same_elem_type(val_: anytype) *get_list_def(@typeInfo(@TypeOf(val_)).pointer.child).List() {
            const T_VAL = @TypeOf(val_);
            const T_VAL_LIST = assert_goolib_list_ptr_with_same_elem_type_get_list_type(T_VAL, @src());
            const VAL_LIST_DEF: ListDef = T_VAL_LIST.LIST_DEF;
            const VAL_LIST = VAL_LIST_DEF.List();
            return @as(*VAL_LIST, val_);
        }
        inline fn coerce_anytype_to_list_ptr_const_with_same_elem_type(val_: anytype) *const get_list_def(@typeInfo(@TypeOf(val_)).pointer.child).List() {
            const T_VAL = @TypeOf(val_);
            const T_VAL_LIST = assert_goolib_list_ptr_with_same_elem_type_get_list_type(T_VAL, @src());
            const VAL_LIST_DEF: ListDef = T_VAL_LIST.LIST_DEF;
            const VAL_LIST = VAL_LIST_DEF.List();
            return @as(*const VAL_LIST, val_);
        }
        inline fn coerce_anytype_to_list_or_list_ptr_with_same_elem_type(val_: anytype) switch (@typeInfo(@TypeOf(val_))) {
            .pointer => |p| if (p.attrs.@"const") *const get_list_def(p.child).List() else *get_list_def(p.child).List(),
            .@"struct" => get_list_def(@TypeOf(val_)).List(),
            else => unreachable,
        } {
            const V = @TypeOf(val_);
            return switch (@typeInfo(V)) {
                .pointer => |p| if (p.attrs.@"const") coerce_anytype_to_list_ptr_const_with_same_elem_type(val_) else coerce_anytype_to_list_ptr_with_same_elem_type(val_),
                .@"struct" => coerce_anytype_to_list_with_same_elem_type(val_),
                else => assert_unreachable(@src(), "type `{s}` cannot be coerced to a Goolib List with elem type `{s}`", .{ @typeName(@TypeOf(val_)), @typeName(ELEM) }),
            };
        }
        inline fn coerce_anytype_to_list_or_list_ptr_with_same_elem_type_get_list_type(val_: anytype) switch (@typeInfo(@TypeOf(val_))) {
            .pointer => |p| if (p.attrs.@"const") struct { *const get_list_def(p.child).List(), type } else struct { *get_list_def(p.child).List(), type },
            .@"struct" => struct { get_list_def(@TypeOf(val_)).List(), type },
            else => unreachable,
        } {
            const V = @TypeOf(val_);
            return switch (@typeInfo(V)) {
                .pointer => |p| if (p.attrs.@"const") .{ coerce_anytype_to_list_ptr_const_with_same_elem_type(val_), V } else .{ coerce_anytype_to_list_ptr_with_same_elem_type(val_), V },
                .@"struct" => .{ coerce_anytype_to_list_with_same_elem_type(val_), V },
                else => assert_unreachable(@src(), "type `{s}` cannot be coerced to a Goolib List with elem type `{s}`", .{ @typeName(@TypeOf(val_)), @typeName(ELEM) }),
            };
        }

        inline fn list_value_or_ptr_deref(v: anytype) Type.child_type_or_type(@TypeOf(v)) {
            return if (comptime @typeInfo(@TypeOf(v)) == .pointer) v.* else v;
        }
        pub inline fn FilterFnRT(comptime KIND: FuncParamType, comptime RT_CTX: type, comptime CT_CTX: type, comptime ERROR: ?type) type {
            return if (comptime ERROR) |E| switch (comptime KIND) {
                .RUNTIME_FN_PTR => *const fn (List, IDX, RT_CTX, CT_CTX) E!bool,
                .COMPTIME_FN_BODY, .COMPTIME_FN_PTR => void,
            } else switch (comptime KIND) {
                .RUNTIME_FN_PTR => *const fn (List, IDX, RT_CTX, CT_CTX) bool,
                .COMPTIME_FN_BODY, .COMPTIME_FN_PTR => void,
            };
        }
        pub inline fn FilterFnCT(comptime KIND: FuncParamType, comptime RT_CTX: type, comptime CT_CTX: type, comptime ERROR: ?type) type {
            return if (comptime ERROR) |E| switch (comptime KIND) {
                .RUNTIME_FN_PTR => void,
                .COMPTIME_FN_BODY => fn (List, IDX, RT_CTX, comptime CT_CTX) E!bool,
                .COMPTIME_FN_PTR => *const fn (List, IDX, RT_CTX, comptime CT_CTX) E!bool,
            } else switch (comptime KIND) {
                .RUNTIME_FN_PTR => void,
                .COMPTIME_FN_BODY => fn (List, IDX, RT_CTX, comptime CT_CTX) bool,
                .COMPTIME_FN_PTR => *const fn (List, IDX, RT_CTX, comptime CT_CTX) bool,
            };
        }
        inline fn eval_filter(
            self: List,
            idx: IDX,
            comptime ERROR: ?type,
            comptime KIND: FuncParamType,
            filter_ctx: anytype,
            comptime FILTER_CTX: anytype,
            filter: FilterFnRT(KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), ERROR),
            comptime FILTER: FilterFnCT(KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), ERROR),
        ) if (ERROR) |E| E!bool else bool {
            switch (comptime KIND) {
                .RUNTIME_FN_PTR => {
                    return filter(self, idx, filter_ctx, FILTER_CTX);
                },
                .COMPTIME_FN_BODY, .COMPTIME_FN_PTR => {
                    return FILTER(self, idx, filter_ctx, FILTER_CTX);
                },
            }
        }
        pub inline fn CompareIdxIdxFnRT(comptime KIND: FuncParamType, comptime RT_CTX: type, comptime CT_CTX: type) type {
            return switch (comptime KIND) {
                .RUNTIME_FN_PTR => *const fn (List, IDX, IDX, RT_CTX, CT_CTX) bool,
                .COMPTIME_FN_BODY, .COMPTIME_FN_PTR => void,
            };
        }
        pub inline fn CompareIdxIdxFnCT(comptime KIND: FuncParamType, comptime RT_CTX: type, comptime CT_CTX: type) type {
            return switch (comptime KIND) {
                .RUNTIME_FN_PTR => void,
                .COMPTIME_FN_BODY => fn (List, IDX, IDX, RT_CTX, comptime CT_CTX) bool,
                .COMPTIME_FN_PTR => *const fn (List, IDX, IDX, RT_CTX, comptime CT_CTX) bool,
            };
        }
        inline fn eval_compare_idx_idx(self: List, idx_a: IDX, idx_b: IDX, comptime KIND: FuncParamType, compare_ctx: anytype, comptime COMPARE_CTX: anytype, compare: CompareIdxIdxFnRT(KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)), comptime COMPARE: CompareIdxIdxFnCT(KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX))) bool {
            switch (comptime KIND) {
                .RUNTIME_FN_PTR => {
                    return compare(self, idx_a, idx_b, compare_ctx, COMPARE_CTX);
                },
                .COMPTIME_FN_BODY, .COMPTIME_FN_PTR => {
                    return COMPARE(self, idx_a, idx_b, compare_ctx, COMPARE_CTX);
                },
            }
        }
        pub inline fn CompareIdxValFnRT(comptime KIND: FuncParamType, comptime RT_CTX: type, comptime CT_CTX: type) type {
            return switch (comptime KIND) {
                .RUNTIME_FN_PTR => *const fn (List, IDX, ELEM, RT_CTX, CT_CTX) bool,
                .COMPTIME_FN_BODY, .COMPTIME_FN_PTR => void,
            };
        }
        pub inline fn CompareIdxValFnCT(comptime KIND: FuncParamType, comptime RT_CTX: type, comptime CT_CTX: type) type {
            return switch (comptime KIND) {
                .RUNTIME_FN_PTR => void,
                .COMPTIME_FN_BODY => fn (List, IDX, ELEM, RT_CTX, comptime CT_CTX) bool,
                .COMPTIME_FN_PTR => *const fn (List, IDX, ELEM, RT_CTX, comptime CT_CTX) bool,
            };
        }
        inline fn eval_compare_idx_val(self: List, idx_a: IDX, val_b: ELEM, comptime KIND: FuncParamType, compare_ctx: anytype, comptime COMPARE_CTX: anytype, compare: CompareIdxValFnRT(KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)), comptime COMPARE: CompareIdxValFnCT(KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX))) bool {
            switch (comptime KIND) {
                .RUNTIME_FN_PTR => {
                    return compare(self, idx_a, val_b, compare_ctx, COMPARE_CTX);
                },
                .COMPTIME_FN_BODY, .COMPTIME_FN_PTR => {
                    return COMPARE(self, idx_a, val_b, compare_ctx, COMPARE_CTX);
                },
            }
        }
        pub inline fn ForEachActionRT(comptime MODE: FuncParamType, comptime RT_CTX: type, comptime CT_CTX: type, comptime ERROR: ?type) type {
            if (comptime ERROR) |E| {
                return switch (comptime MODE) {
                    .RUNTIME_FN_PTR => *const fn (List, IDX, RT_CTX, CT_CTX) E!void,
                    .COMPTIME_FN_PTR, .COMPTIME_FN_BODY => void,
                };
            } else {
                return switch (comptime MODE) {
                    .RUNTIME_FN_PTR => *const fn (List, IDX, RT_CTX, CT_CTX) void,
                    .COMPTIME_FN_PTR, .COMPTIME_FN_BODY => void,
                };
            }
        }
        pub inline fn ForEachActionCT(comptime MODE: FuncParamType, comptime RT_CTX: type, comptime CT_CTX: type, comptime ERROR: ?type) type {
            if (comptime ERROR) |E| {
                return switch (comptime MODE) {
                    .RUNTIME_FN_PTR => void,
                    .COMPTIME_FN_PTR => *const fn (List, IDX, RT_CTX, comptime CT_CTX) E!void,
                    .COMPTIME_FN_BODY => fn (List, IDX, RT_CTX, comptime CT_CTX) E!void,
                };
            } else {
                return switch (comptime MODE) {
                    .RUNTIME_FN_PTR => void,
                    .COMPTIME_FN_PTR => *const fn (List, IDX, RT_CTX, comptime CT_CTX) void,
                    .COMPTIME_FN_BODY => fn (List, IDX, RT_CTX, comptime CT_CTX) void,
                };
            }
        }
        inline fn eval_for_each(
            self: List,
            idx: IDX,
            comptime ERROR: ?type,
            comptime KIND: FuncParamType,
            action_ctx: anytype,
            comptime ACTION_CTX: anytype,
            action: ForEachActionRT(KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ERROR),
            comptime ACTION: ForEachActionCT(KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ERROR),
        ) if (ERROR) |E| E!void else void {
            switch (comptime KIND) {
                .RUNTIME_FN_PTR => {
                    return action(self, idx, action_ctx, ACTION_CTX);
                },
                .COMPTIME_FN_BODY, .COMPTIME_FN_PTR => {
                    return ACTION(self, idx, action_ctx, ACTION_CTX);
                },
            }
        }
        pub inline fn NextIdxFnRT(comptime KIND: FuncParamType, comptime RT_CTX: type, comptime CT_CTX: type) type {
            return switch (comptime KIND) {
                .RUNTIME_FN_PTR => *const fn (List, IDX, ?IDX, RT_CTX, CT_CTX) ?IDX,
                .COMPTIME_FN_BODY, .COMPTIME_FN_PTR => void,
            };
        }
        pub inline fn NextIdxFnCT(comptime KIND: FuncParamType, comptime RT_CTX: type, comptime CT_CTX: type) type {
            return switch (comptime KIND) {
                .RUNTIME_FN_PTR => void,
                .COMPTIME_FN_BODY => fn (List, IDX, ?IDX, RT_CTX, comptime CT_CTX) ?IDX,
                .COMPTIME_FN_PTR => *const fn (List, IDX, ?IDX, RT_CTX, comptime CT_CTX) ?IDX,
            };
        }
        inline fn eval_next_idx(self: List, idx: IDX, end_idx_excluded: ?IDX, comptime KIND: FuncParamType, next_ctx: anytype, comptime NEXT_CTX: anytype, next: NextIdxFnRT(KIND, @TypeOf(next_ctx), @TypeOf(NEXT_CTX)), comptime NEXT: NextIdxFnCT(KIND, @TypeOf(next_ctx), @TypeOf(NEXT_CTX))) ?IDX {
            switch (comptime KIND) {
                .RUNTIME_FN_PTR => {
                    return next(self, idx, end_idx_excluded, next_ctx, NEXT_CTX);
                },
                .COMPTIME_FN_BODY, .COMPTIME_FN_PTR => {
                    return NEXT(self, idx, end_idx_excluded, next_ctx, NEXT_CTX);
                },
            }
        }

        //****************
        // SET
        //****************
        fn set_true_idx(self: List, tidx: TrueIdx, val: ELEM) void {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    hydrate(self.root_ptr)[tidx.idx] = val;
                },
                .SPLIT_FIELDS => {
                    const root = hydrate(self.root_ptr);
                    inline for (ORDERED_FIELD_NAMES[0..], 0..) |name, fidx| {
                        const field_slice = field_slice_from_root(self, root, fidx);
                        field_slice[tidx.idx] = @field(val, name);
                    }
                },
                .PACKED_BITS => {
                    packed_set_raw(self, tidx, elem_to_raw(val));
                },
            }
        }
        pub fn set(self: List, idx: IDX, val: ELEM) void {
            assert_valid_idx(self, idx, @src());
            set_true_idx(self, true_idx(self, idx), val);
        }
        pub fn set_last(self: List, val: ELEM) void {
            assert_len_greater_equal_count(self, 1, @src());
            set_true_idx(self, true_idx(self, get_len(self) - 1), val);
        }
        fn set_field_true_idx(self: List, comptime field: Field, tidx: TrueIdx, val: FieldType(field)) void {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    if (comptime IS_STRUCT) {
                        @field(&hydrate(self.root_ptr)[tidx.idx], @tagName(field)) = val;
                    } else {
                        hydrate(self.root_ptr)[tidx.idx] = val;
                    }
                },
                .SPLIT_FIELDS => {
                    const field_slice = root_field_ptr(self, field);
                    field_slice[tidx.idx] = val;
                },
                .PACKED_BITS => {
                    var elem_val = get_true_idx(self, tidx);
                    if (comptime IS_STRUCT or IS_UNION) {
                        @field(elem_val, @tagName(field)) = val;
                    } else {
                        elem_val = val;
                    }
                    set_true_idx(self, tidx, elem_val);
                },
            }
        }
        pub fn set_field(self: List, comptime field: Field, idx: IDX, val: FieldType(field)) void {
            assert_valid_idx(self, idx, @src());
            set_field_true_idx(self, field, true_idx(self, idx), val);
        }
        pub fn set_nth_from_end(self: List, n: IDX, val: ELEM) void {
            assert_len_greater_equal_count(self, 1 + n, @src());
            set_true_idx(self, true_idx(self, get_len(self) - 1 - n), val);
        }
        pub fn memset_range(self: List, val: ELEM, start: IDX, end_exclusive: IDX) void {
            assert_mutable(@src());
            assert_with_reason(start <= end_exclusive and end_exclusive <= get_len(self), @src(), "memset range exceeds logical data, end = {d}, len = {d}", .{ end_exclusive, get_len(self) });
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    memset_logical(self, hydrate(self.root_ptr), start, end_exclusive, val);
                },
                .SPLIT_FIELDS => {
                    const root = hydrate(self.root_ptr);
                    inline for (ORDERED_FIELD_NAMES[0..], 0..) |name, fidx| {
                        const field_slice = field_slice_from_root(self, root, fidx);
                        memset_logical(self, field_slice, start, end_exclusive, @field(val, name));
                    }
                },
                .PACKED_BITS => {
                    if (comptime INDEX_LAYOUT == .GAP_BUFFER) {
                        memset_packed_gap_logical(self, val, start, end_exclusive);
                    } else if (comptime BACKING_BITS % BITS == 0) {
                        // `BITS` evenly divides the backing block width. Whole blocks are
                        // `ELEMS_PER_BLOCK` consecutive elements. This works for ring buffers
                        // too: allocations round the capacity to a whole number of blocks, so
                        // the logical sequence wraps exactly on a block boundary.
                        if (comptime INDEX_LAYOUT == .SERIAL_INDEXES) {
                            memset_packed_blockwise(self, val, start, end_exclusive);
                        } else if (self.root_cap % ELEMS_PER_BLOCK == 0) {
                            memset_packed_blockwise(self, val, start, end_exclusive);
                        } else {
                            memset_packed_elementwise(self, val, start, end_exclusive);
                        }
                    } else {
                        memset_packed_elementwise(self, val, start, end_exclusive);
                    }
                },
            }
        }
        pub fn memset_len(self: List, val: ELEM) void {
            self.memset_range(val, 0, get_len(self));
        }
        pub fn memset_cap(self: List, val: ELEM) void {
            assert_mutable(@src());
            if (self.root_cap == 0) return;
            const root = hydrate(self.root_ptr);
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => @memset(root[0..self.root_cap], val),
                .SPLIT_FIELDS => {
                    inline for (ORDERED_FIELD_NAMES[0..], 0..) |name, fidx| {
                        const field_slice = field_slice_from_root(self, root, fidx);
                        @memset(field_slice[0..self.root_cap], @field(val, name));
                    }
                },
                .PACKED_BITS => {
                    const blocks = packed_blocks_for_elems(self.root_cap);
                    if (comptime BACKING_BITS % BITS == 0) {
                        @memset(root[0..blocks], packed_repeated_block(val));
                    } else {
                        var block_idx: IDX = 0;
                        while (block_idx < blocks) : (block_idx += 1) root[block_idx] = packed_repeated_block_at(val, block_idx);
                    }
                },
            }
        }
        /// Memsets only storage outside the current logical data range.
        /// For an owned GAP_BUFFER this is exactly the physical gap.
        pub fn memset_unused(self: List, val: ELEM) void {
            assert_mutable(@src());
            const cap = get_cap(self);
            if (self.data_len == cap) return;
            const root = hydrate(self.root_ptr);
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS, .SPLIT_FIELDS => {
                    if (comptime IS_GAP and !IS_REFERENCE) {
                        const h = hdr(self);
                        switch (comptime FIELD_LAYOUT) {
                            .WHOLE_STRUCTS => @memset(root[h.gap_start..h.gap_end], val),
                            .SPLIT_FIELDS => {
                                inline for (ORDERED_FIELD_NAMES[0..], 0..) |name, fidx| {
                                    const field_slice = field_slice_from_root(self, root, fidx);
                                    @memset(field_slice[h.gap_start..h.gap_end], @field(val, name));
                                }
                            },
                            .PACKED_BITS => unreachable,
                        }
                    } else if (comptime INDEX_LAYOUT == .SERIAL_INDEXES) {
                        const start = self.data_len + get_slice_offset(self);
                        switch (comptime FIELD_LAYOUT) {
                            .WHOLE_STRUCTS => @memset(root[start..self.root_cap], val),
                            .SPLIT_FIELDS => {
                                inline for (ORDERED_FIELD_NAMES[0..], 0..) |name, fidx| {
                                    const field_slice = field_slice_from_root(self, root, fidx);
                                    @memset(field_slice[start..self.root_cap], @field(val, name));
                                }
                            },
                            .PACKED_BITS => unreachable,
                        }
                    } else {
                        switch (comptime FIELD_LAYOUT) {
                            .WHOLE_STRUCTS => memset_logical(self, root, self.data_len, cap, val),
                            .SPLIT_FIELDS => {
                                inline for (ORDERED_FIELD_NAMES[0..], 0..) |name, fidx| {
                                    const field_slice = field_slice_from_root(self, root, fidx);
                                    memset_logical(self, field_slice, self.data_len, cap, @field(val, name));
                                }
                            },
                            .PACKED_BITS => unreachable,
                        }
                    }
                },
                .PACKED_BITS => {
                    if (comptime IS_GAP and !IS_REFERENCE) {
                        const h = hdr(self);
                        memset_packed_physical(self, val, h.gap_start, h.gap_end);
                    } else if (comptime INDEX_LAYOUT == .GAP_BUFFER) {
                        memset_packed_gap_logical(self, val, self.data_len, cap);
                    } else if (comptime INDEX_LAYOUT == .SERIAL_INDEXES) {
                        const start = self.data_len + get_slice_offset(self);
                        memset_packed_physical(self, val, start, self.root_cap);
                    } else if (comptime BACKING_BITS % BITS == 0) {
                        if (self.root_cap % ELEMS_PER_BLOCK == 0) {
                            memset_packed_blockwise(self, val, self.data_len, cap);
                        } else {
                            memset_packed_elementwise(self, val, self.data_len, cap);
                        }
                    } else {
                        memset_packed_elementwise(self, val, self.data_len, cap);
                    }
                },
            }
        }
        pub fn memset_field_range(self: List, comptime field: Field, val: FieldType(field), start: IDX, end_exclusive: IDX) void {
            assert_mutable(@src());
            assert_with_reason(start <= end_exclusive and end_exclusive <= get_len(self), @src(), "memset range exceeds logical data, end = {d}, len = {d}", .{ end_exclusive, get_len(self) });
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    if (comptime IS_STRUCT) {
                        const root = hydrate(self.root_ptr);
                        var i = start;
                        while (i < end_exclusive) : (i += 1) {
                            const tidx = true_idx(self, i);
                            @field(&root[tidx.idx], @tagName(field)) = val;
                        }
                    } else {
                        // The only field of a non-struct element is the whole element itself.
                        self.memset_range(val, start, end_exclusive);
                    }
                },
                .SPLIT_FIELDS => {
                    const fidx: usize = @intCast(@backingInt(field));
                    const field_slice = field_slice_from_root(self, hydrate(self.root_ptr), fidx);
                    memset_logical(self, field_slice, start, end_exclusive, val);
                },
                .PACKED_BITS => {
                    // `.PACKED_BITS` memsets a whole element at a time. A packed union
                    // field can be turned into a complete element via `@unionInit`. A
                    // packed struct can only do that when it has exactly one field,
                    // since otherwise sibling fields could not be preserved.
                    if (comptime IS_UNION) {
                        const full_val = @unionInit(ELEM, @tagName(field), val);
                        memset_range(self, full_val, start, end_exclusive);
                    } else if (comptime IS_STRUCT and NUM_FIELDS == 1) {
                        var val_full: ELEM = undefined;
                        @field(val_full, @tagName(field)) = val;
                        memset_range(self, val_full, start, end_exclusive);
                    } else {
                        var i = start;
                        while (i < end_exclusive) : (i += 1) set_field_true_idx(self, field, true_idx(self, i), val);
                    }
                },
            }
        }
        pub fn memset_field_len(self: List, comptime field: Field, val: FieldType(field)) void {
            self.memset_field_range(field, val, 0, get_len(self));
        }
        pub fn memset_field_cap(self: List, comptime field: Field, val: FieldType(field)) void {
            assert_mutable(@src());
            if (self.root_cap == 0) return;
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    if (comptime IS_STRUCT) {
                        const root = hydrate(self.root_ptr);
                        var i: IDX = 0;
                        while (i < self.root_cap) : (i += 1) @field(&root[i], @tagName(field)) = val;
                    } else {
                        self.memset_cap(val);
                    }
                },
                .SPLIT_FIELDS => {
                    const fidx: usize = @intCast(@backingInt(field));
                    const field_slice = field_slice_from_root(self, hydrate(self.root_ptr), fidx);
                    @memset(field_slice[0..self.root_cap], val);
                },
                .PACKED_BITS => {
                    if (comptime IS_UNION) {
                        self.memset_cap(@unionInit(ELEM, @tagName(field), val));
                    } else if (comptime IS_STRUCT and NUM_FIELDS == 1) {
                        var val_full: ELEM = undefined;
                        @field(val_full, @tagName(field)) = val;
                        self.memset_cap(val_full);
                    } else {
                        var i: IDX = 0;
                        while (i < self.root_cap) : (i += 1) set_field_true_idx(self, field, physical_true_idx(i), val);
                    }
                },
            }
        }
        //****************
        // GET
        //****************
        fn get_true_idx(self: List, tidx: TrueIdx) ELEM {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    return hydrate(self.root_ptr)[tidx.idx];
                },
                .SPLIT_FIELDS => {
                    var val: ELEM = undefined;
                    const root = hydrate(self.root_ptr);
                    inline for (ORDERED_FIELD_NAMES[0..], 0..) |name, fidx| {
                        const field_slice = field_slice_from_root(self, root, fidx);
                        @field(val, name) = field_slice[tidx.idx];
                    }
                    return val;
                },
                .PACKED_BITS => {
                    return raw_to_elem(packed_get_raw(self, tidx));
                },
            }
        }
        pub fn get(self: List, idx: IDX) ELEM {
            assert_valid_idx(self, idx, @src());
            return get_true_idx(self, true_idx(self, idx));
        }
        fn get_ptr_true_idx(self: List, tidx: TrueIdx) ElemPtr {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    return &hydrate(self.root_ptr)[tidx.idx];
                },
                .SPLIT_FIELDS => {
                    var ptr_container: ElemPtr = undefined;
                    const root = hydrate(self.root_ptr);
                    inline for (ORDERED_FIELD_NAMES[0..NUM_FIELDS], 0..) |f_name, fidx| {
                        const field_slice = field_slice_from_root(self, root, fidx);
                        @field(ptr_container, f_name) = &field_slice[tidx.idx];
                    }
                    return ptr_container;
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot get an element pointer in .PACKED_BITS mode", .{});
                },
            }
        }

        pub fn get_ptr(self: List, idx: IDX) ElemPtr {
            assert_valid_idx(self, idx, @src());
            assert_mutable(@src());
            return get_ptr_true_idx(self, true_idx(self, idx));
        }

        fn get_ptr_const_true_idx(self: List, tidx: TrueIdx) ElemPtrConst {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    return &hydrate(self.root_ptr)[tidx.idx];
                },
                .SPLIT_FIELDS => {
                    var ptr_container: ElemPtrConst = undefined;
                    const root = hydrate(self.root_ptr);
                    inline for (ORDERED_FIELD_NAMES[0..NUM_FIELDS], 0..) |f_name, fidx| {
                        const field_slice = field_slice_from_root(self, root, fidx);
                        @field(ptr_container, f_name) = &field_slice[tidx.idx];
                    }
                    return ptr_container;
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot get an element pointer in .PACKED_BITS mode", .{});
                },
            }
        }

        pub fn get_ptr_const(self: List, idx: IDX) ElemPtrConst {
            assert_valid_idx(self, idx, @src());
            return get_ptr_const_true_idx(self, true_idx(self, idx));
        }

        fn get_field_true_idx(self: List, comptime field: Field, tidx: TrueIdx) FieldType(field) {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    if (IS_STRUCT) {
                        return @field(&hydrate(self.root_ptr)[tidx.idx], @tagName(field));
                    } else {
                        return hydrate(self.root_ptr)[tidx.idx];
                    }
                },
                .SPLIT_FIELDS => {
                    const field_slice = root_field_ptr(self, field);
                    return field_slice[tidx.idx];
                },
                .PACKED_BITS => {
                    const val = get_true_idx(self, tidx);
                    if (comptime IS_STRUCT or IS_UNION) {
                        return @field(val, @tagName(field));
                    }
                    return val;
                },
            }
        }
        pub fn get_field(self: List, comptime field: Field, idx: IDX) FieldType(field) {
            assert_valid_idx(self, idx, @src());
            return get_field_true_idx(self, field, true_idx(self, idx));
        }
        fn get_field_ptr_true_idx(self: List, comptime field: Field, tidx: TrueIdx) *FieldType(field) {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    if (comptime IS_STRUCT) {
                        return &@field(&hydrate(self.root_ptr)[tidx.idx], @tagName(field));
                    } else {
                        return &hydrate(self.root_ptr)[tidx.idx];
                    }
                },
                .SPLIT_FIELDS => {
                    const field_slice = root_field_ptr(self, field);
                    return &field_slice[tidx.idx];
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot get a field pointer in .PACKED_BITS mode", .{});
                },
            }
        }
        pub fn get_field_ptr(self: List, comptime field: Field, idx: IDX) *FieldType(field) {
            assert_valid_idx(self, idx, @src());
            assert_mutable(@src());
            return get_field_ptr_true_idx(self, field, true_idx(self, idx));
        }
        fn get_field_ptr_const_true_idx(self: List, comptime field: Field, tidx: TrueIdx) *const FieldType(field) {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    if (comptime IS_STRUCT) {
                        return &@field(&hydrate(self.root_ptr)[tidx.idx], @tagName(field));
                    } else {
                        return &hydrate(self.root_ptr)[tidx.idx];
                    }
                },
                .SPLIT_FIELDS => {
                    const field_slice = root_field_ptr(self, field);
                    return &field_slice[tidx.idx];
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot get a field pointer in .PACKED_BITS mode", .{});
                },
            }
        }
        fn get_field_ptr_many_true_idx(self: List, comptime field: Field, tidx: TrueIdx) [*]FieldType(field) {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    if (comptime IS_STRUCT) {
                        return @ptrCast(&@field(&hydrate(self.root_ptr)[tidx.idx], @tagName(field)));
                    } else {
                        return @ptrCast(&hydrate(self.root_ptr)[tidx.idx]);
                    }
                },
                .SPLIT_FIELDS => {
                    const field_slice = root_field_ptr(self, field);
                    return @ptrCast(&field_slice[tidx.idx]);
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot get a field pointer in .PACKED_BITS mode", .{});
                },
            }
        }
        fn get_field_ptr_many_const_true_idx(self: List, comptime field: Field, tidx: TrueIdx) [*]const FieldType(field) {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    if (comptime IS_STRUCT) {
                        return @ptrCast(&@field(&hydrate(self.root_ptr)[tidx.idx], @tagName(field)));
                    } else {
                        return @ptrCast(&hydrate(self.root_ptr)[tidx.idx]);
                    }
                },
                .SPLIT_FIELDS => {
                    const field_slice = root_field_ptr(self, field);
                    return @ptrCast(&field_slice[tidx.idx]);
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot get a field pointer in .PACKED_BITS mode", .{});
                },
            }
        }
        pub fn get_field_ptr_const(self: List, comptime field: Field, idx: IDX) *const FieldType(field) {
            assert_valid_idx(self, idx, @src());
            return get_field_ptr_const_true_idx(self, field, true_idx(self, idx));
        }
        pub fn get_last(self: List) ELEM {
            assert_len_greater_equal_count(self, 1, @src());
            return get_true_idx(self, true_idx(self, get_len(self) - 1));
        }
        pub fn get_last_ptr(self: List) ElemPtr {
            assert_len_greater_equal_count(self, 1, @src());
            return get_ptr_true_idx(self, true_idx(self, get_len(self) - 1));
        }
        pub fn get_last_ptr_const(self: List) ElemPtrConst {
            assert_len_greater_equal_count(self, 1, @src());
            return get_ptr_const_true_idx(self, true_idx(self, get_len(self) - 1));
        }
        pub fn get_nth_from_end(self: List, n: IDX) ELEM {
            assert_len_greater_equal_count(self, 1 + n, @src());
            return get_true_idx(self, true_idx(self, get_len(self) - 1 - n));
        }
        pub fn get_nth_from_end_ptr(self: List, n: IDX) ElemPtr {
            assert_len_greater_equal_count(self, 1 + n, @src());
            return get_ptr_true_idx(self, true_idx(self, get_len(self) - 1 - n));
        }
        pub fn get_nth_from_end_ptr_const(self: List, n: IDX) ElemPtrConst {
            assert_len_greater_equal_count(self, 1 + n, @src());
            return get_ptr_const_true_idx(self, true_idx(self, get_len(self) - 1 - n));
        }

        //****************
        // SPECIAL PTRS
        //****************
        fn get_many_item_ptr_true_idx(self: List, tidx: TrueIdx) ElemPtrMany {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    return @ptrCast(&hydrate(self.root_ptr)[tidx.idx]);
                },
                .SPLIT_FIELDS => {
                    var ptr_container: ElemPtrMany = undefined;
                    const root = hydrate(self.root_ptr);
                    inline for (ORDERED_FIELD_NAMES[0..NUM_FIELDS], 0..) |f_name, fidx| {
                        const field_slice = field_slice_from_root(self, root, fidx);
                        @field(ptr_container, f_name) = @ptrCast(&field_slice[tidx.idx]);
                    }
                    return ptr_container;
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot get a multi-item pointer in .PACKED_BITS mode", .{});
                },
            }
        }
        fn get_many_item_ptr_const_true_idx(self: List, tidx: TrueIdx) ElemPtrManyConst {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    return @ptrCast(&hydrate(self.root_ptr)[tidx.idx]);
                },
                .SPLIT_FIELDS => {
                    var ptr_container: ElemPtrManyConst = undefined;
                    const root = hydrate(self.root_ptr);
                    inline for (ORDERED_FIELD_NAMES[0..NUM_FIELDS], 0..) |f_name, fidx| {
                        const field_slice = field_slice_from_root(self, root, fidx);
                        @field(ptr_container, f_name) = @ptrCast(&field_slice[tidx.idx]);
                    }
                    return ptr_container;
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot get a multi-item pointer in .PACKED_BITS mode", .{});
                },
            }
        }
        pub fn get_many_item_ptr(self: List, idx: IDX) ElemPtrMany {
            assert_valid_idx(self, idx, @src());
            assert_mutable(@src());
            return get_many_item_ptr_true_idx(self, true_idx(self, idx));
        }
        pub fn get_many_item_ptr_const(self: List, idx: IDX) ElemPtrManyConst {
            assert_valid_idx(self, idx, @src());
            return get_many_item_ptr_const_true_idx(self, true_idx(self, idx));
        }
        pub fn get_field_zig_slice(self: List, comptime field: Field) []FieldType(field) {
            assert_split_fields(@src());
            assert_not_ring_buffer(@src(), "get_field_zig_slice");
            return get_field_ptr_many_true_idx(self, field, true_idx(self, 0))[0..get_len(
                self,
            )];
        }
        pub fn get_field_zig_slice_const(self: List, comptime field: Field) []const FieldType(field) {
            assert_split_fields(@src());
            assert_not_ring_buffer(@src(), "get_field_zig_slice_const");
            return get_field_ptr_many_const_true_idx(self, field, true_idx(self, 0))[0..get_len(
                self,
            )];
        }
        pub fn get_field_many_item_ptr(self: List, comptime field: Field, idx: IDX) [*]FieldType(field) {
            assert_split_fields(@src());
            assert_not_ring_buffer(@src(), "get_field_many_item_ptr");
            return get_field_ptr_many_true_idx(self, field, true_idx(self, 0)) + idx;
        }
        pub fn get_field_many_item_ptr_const(self: List, comptime field: Field, idx: IDX) [*]const FieldType(field) {
            assert_split_fields(@src());
            assert_not_ring_buffer(@src(), "get_field_many_item_ptr_const");
            return get_field_ptr_many_const_true_idx(self, field, true_idx(self, 0)) + idx;
        }
        pub fn incr_many_item_pointer(ptr: ElemPtrMany, delta: IDX) ElemPtrMany {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    return ptr + delta;
                },
                .SPLIT_FIELDS => {
                    var ptrs = ptr;
                    inline for (ORDERED_FIELD_NAMES[0..NUM_FIELDS]) |f_name| {
                        @field(ptrs, f_name) += delta;
                    }
                    return ptrs;
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot use multi-item pointers in .PACKED_BITS mode", .{});
                },
            }
        }
        pub fn decr_many_item_pointer(ptr: ElemPtrMany, delta: IDX) ElemPtrMany {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    return ptr - delta;
                },
                .SPLIT_FIELDS => {
                    var ptrs = ptr;
                    inline for (ORDERED_FIELD_NAMES[0..NUM_FIELDS]) |f_name| {
                        @field(ptrs, f_name) -= delta;
                    }
                    return ptrs;
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot use multi-item pointers in .PACKED_BITS mode", .{});
                },
            }
        }
        pub fn move_many_item_pointer(ptr: ElemPtrMany, delta_: isize) ElemPtrMany {
            if (delta_ < 0) {
                const delta: IDX = @intCast(@abs(delta_));
                return decr_many_item_pointer(ptr, delta);
            } else {
                return incr_many_item_pointer(ptr, @intCast(delta_));
            }
        }
        pub fn incr_many_item_pointer_const(ptr: ElemPtrManyConst, delta: IDX) ElemPtrManyConst {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    return ptr + delta;
                },
                .SPLIT_FIELDS => {
                    var ptrs = ptr;
                    inline for (ORDERED_FIELD_NAMES[0..NUM_FIELDS]) |f_name| {
                        @field(ptrs, f_name) += delta;
                    }
                    return ptrs;
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot use multi-item pointers in .PACKED_BITS mode", .{});
                },
            }
        }
        pub fn decr_many_item_pointer_const(ptr: ElemPtrManyConst, delta: IDX) ElemPtrManyConst {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    return ptr - delta;
                },
                .SPLIT_FIELDS => {
                    var ptrs = ptr;
                    inline for (ORDERED_FIELD_NAMES[0..NUM_FIELDS]) |f_name| {
                        @field(ptrs, f_name) -= delta;
                    }
                    return ptrs;
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot use multi-item pointers in .PACKED_BITS mode", .{});
                },
            }
        }
        pub fn move_many_item_pointer_const(ptr: ElemPtrManyConst, delta_: isize) ElemPtrManyConst {
            if (delta_ < 0) {
                const delta: IDX = @intCast(@abs(delta_));
                return decr_many_item_pointer_const(ptr, delta);
            } else {
                return incr_many_item_pointer_const(ptr, @intCast(delta_));
            }
        }
        pub fn cast_ptr_to_many_item_ptr(ptr: ElemPtr) ElemPtrMany {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    return @ptrCast(ptr);
                },
                .SPLIT_FIELDS => {
                    var ptrs: ElemPtrMany = undefined;
                    inline for (ORDERED_FIELD_NAMES[0..NUM_FIELDS]) |f_name| {
                        @field(ptrs, f_name) = @ptrCast(@field(ptr, f_name));
                    }
                    return ptrs;
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot cast pointers in .PACKED_BITS mode", .{});
                },
            }
        }
        pub fn cast_ptr_to_many_item_ptr_const(ptr: ElemPtrConst) ElemPtrManyConst {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    return @ptrCast(ptr);
                },
                .SPLIT_FIELDS => {
                    var ptrs: ElemPtrManyConst = undefined;
                    inline for (ORDERED_FIELD_NAMES[0..NUM_FIELDS]) |f_name| {
                        @field(ptrs, f_name) = @ptrCast(@field(ptr, f_name));
                    }
                    return ptrs;
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot cast pointers in .PACKED_BITS mode", .{});
                },
            }
        }
        pub fn cast_many_item_ptr_to_ptr(ptrs: ElemPtrMany) ElemPtr {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    return @ptrCast(ptrs);
                },
                .SPLIT_FIELDS => {
                    var ptr: ElemPtr = undefined;
                    inline for (ORDERED_FIELD_NAMES[0..NUM_FIELDS]) |f_name| {
                        @field(ptr, f_name) = @ptrCast(@field(ptrs, f_name));
                    }
                    return ptr;
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot cast pointers in .PACKED_BITS mode", .{});
                },
            }
        }
        pub fn cast_many_item_ptr_to_ptr_const(ptrs: ElemPtrManyConst) ElemPtrConst {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    return @ptrCast(ptrs);
                },
                .SPLIT_FIELDS => {
                    var ptr: ElemPtrConst = undefined;
                    inline for (ORDERED_FIELD_NAMES[0..NUM_FIELDS]) |f_name| {
                        @field(ptr, f_name) = @ptrCast(@field(ptrs, f_name));
                    }
                    return ptr;
                },
                .PACKED_BITS => {
                    assert_unreachable(@src(), "cannot cast pointers in .PACKED_BITS mode", .{});
                },
            }
        }
        //****************
        // LEN/CAP
        //****************
        pub inline fn is_empty(self: List) bool {
            return self.get_len() == 0;
        }
        pub inline fn not_empty(self: List) bool {
            return self.get_len() > 0;
        }
        pub inline fn get_len(self: List) IDX {
            return self.data_len;
        }
        pub inline fn set_len(self: *List, new_len: IDX) void {
            if (comptime IS_GAP) {
                assert_with_reason(new_len <= self.root_cap, @src(), "new len {d} exceeds capacity {d}", .{ new_len, self.root_cap });
                if (comptime IS_REFERENCE) {
                    const h = hdr(self.*);
                    assert_with_reason(get_slice_offset(self.*) + new_len <= h.total_len, @src(), "reference len exceeds owner length", .{});
                    self.data_len = new_len;
                } else if (self.root_cap == 0) {
                    self.data_len = 0;
                } else {
                    gap_set_len(self, new_len);
                }
                return;
            }
            self.data_len = new_len;
            assert_len_less_equal_cap(self.*, @src());
        }
        pub inline fn incr_len(self: *List, count: IDX) void {
            if (comptime IS_GAP and !IS_REFERENCE) {
                gap_set_len(self, self.data_len + count);
                assert_len_less_equal_cap(self.*, @src());
                return;
            }
            self.data_len += count;
            assert_len_less_equal_cap(self.*, @src());
        }
        pub inline fn set_len_unchecked(self: *List, new_len: IDX) void {
            if (comptime IS_GAP and !IS_REFERENCE) {
                if (self.root_cap == 0) {
                    self.data_len = 0;
                } else {
                    gap_set_len(self, new_len);
                }
                return;
            }
            self.data_len = new_len;
        }
        pub inline fn set_len_to_cap(self: *List) void {
            if (comptime IS_GAP) {
                self.set_len(get_cap(self.*));
                return;
            }
            self.data_len = self.get_cap();
        }
        pub inline fn incr_len_unchecked(self: *List, count: IDX) void {
            if (comptime IS_GAP and !IS_REFERENCE) {
                gap_set_len(self, self.data_len + count);
                return;
            }
            self.data_len += count;
        }
        pub inline fn incr_len_to_cap(self: *List) void {
            if (comptime IS_GAP and !IS_REFERENCE) {
                gap_set_len(self, get_cap(self.*));
                return;
            }
            self.data_len = get_cap(self.*);
        }
        pub inline fn set_len_clamped(self: *List, new_len: IDX) void {
            const clamped = @min(new_len, get_cap(self.*));
            if (comptime IS_GAP) {
                if (comptime IS_REFERENCE) {
                    self.data_len = clamped;
                } else if (self.root_cap == 0) {
                    self.data_len = 0;
                } else {
                    gap_set_len(self, clamped);
                }
                return;
            }
            self.data_len = clamped;
        }
        pub inline fn incr_len_clamped(self: *List, count: IDX) void {
            const clamped = @min(self.data_len +| count, get_cap(self.*));
            if (comptime IS_GAP and !IS_REFERENCE) {
                gap_set_len(self, clamped);
                return;
            }
            self.data_len = clamped;
        }

        pub inline fn decr_len(self: *List, count: IDX) void {
            assert_len_greater_equal_count(self.*, count, @src());
            if (comptime IS_GAP and !IS_REFERENCE) {
                gap_set_len(self, self.data_len - count);
                return;
            }
            self.data_len -= count;
        }
        pub inline fn decr_len_unchecked(self: *List, count: IDX) void {
            if (comptime IS_GAP and !IS_REFERENCE) {
                gap_set_len(self, self.data_len - count);
                return;
            }
            self.data_len -= count;
        }
        pub inline fn decr_len_clamped(self: *List, count: IDX) void {
            const clamped = self.data_len -| count;
            if (comptime IS_GAP and !IS_REFERENCE) {
                gap_set_len(self, clamped);
                return;
            }
            self.data_len = clamped;
        }
        pub inline fn get_cap(self: List) IDX {
            if (comptime IS_REFERENCE) {
                if (comptime IS_GAP) {
                    if (self.root_cap == 0) return 0;
                    const total_len = hdr(self).total_len;
                    assert_with_reason(get_slice_offset(self) <= total_len, @src(), "slice offset exceeds owner length", .{});
                    return total_len - get_slice_offset(self);
                }
                return self.root_cap - get_slice_offset(self);
            }
            return self.root_cap;
        }
        pub inline fn set_root_cap(self: *List, new_cap: IDX) void {
            assert_owned_not_allocated(@src());
            if (comptime IS_GAP) {
                if (self.root_cap == 0) {
                    assert_with_reason(new_cap == 0, @src(), "cannot change GAP capacity without an existing header-plus-data backing region", .{});
                    self.root_ptr = undefined;
                    self.data_len = 0;
                    return;
                }
                const new_len = @min(self.data_len, new_cap);
                if (new_len < self.data_len) gap_bulk_remove(self, new_len, self.data_len);
                gap_move_to(self, new_len);
                relayout_split_fields_for_cap_change(self.*, self.root_cap, new_cap, new_len);
                self.root_cap = new_cap;
                self.data_len = new_len;
                if (new_cap == 0) {
                    self.root_ptr = undefined;
                    return;
                }
                const h = hdr(self.*);
                h.gap_start = new_len;
                h.gap_end = new_cap;
                h.total_len = new_len;
                return;
            }
            const old_cap = self.root_cap;
            const new_len = @min(self.data_len, new_cap);
            normalize_ring_for_cap_change(self, new_len);
            relayout_split_fields_for_cap_change(self.*, old_cap, new_cap, new_len);
            self.root_cap = new_cap;
            self.data_len = new_len;
            if (new_cap == 0) self.root_ptr = undefined;
        }
        pub inline fn incr_root_cap(self: *List, count: IDX) void {
            assert_owned_not_allocated(@src());
            if (comptime IS_GAP) return self.set_root_cap(self.root_cap + count);
            const old_cap = self.root_cap;
            const new_cap = old_cap + count;
            normalize_ring_for_cap_change(self, self.data_len);
            relayout_split_fields_for_cap_change(self.*, old_cap, new_cap, self.data_len);
            self.root_cap = new_cap;
        }
        pub inline fn incr_root_cap_clamped(self: *List, count: IDX) void {
            assert_owned_not_allocated(@src());
            if (comptime IS_GAP) return self.set_root_cap(self.root_cap +| count);
            const old_cap = self.root_cap;
            const new_cap = old_cap +| count;
            normalize_ring_for_cap_change(self, self.data_len);
            relayout_split_fields_for_cap_change(self.*, old_cap, new_cap, self.data_len);
            self.root_cap = new_cap;
        }
        pub inline fn decr_root_cap(self: *List, count: IDX) void {
            assert_owned_not_allocated(@src());
            if (comptime IS_GAP) return self.set_root_cap(self.root_cap - count);
            const old_cap = self.root_cap;
            const new_cap = old_cap - count;
            const new_len = @min(self.data_len, new_cap);
            normalize_ring_for_cap_change(self, new_len);
            relayout_split_fields_for_cap_change(self.*, old_cap, new_cap, new_len);
            self.root_cap = new_cap;
            self.data_len = new_len;
        }
        pub inline fn decr_root_cap_clamped(self: *List, count: IDX) void {
            assert_owned_not_allocated(@src());
            if (comptime IS_GAP) return self.set_root_cap(self.root_cap -| count);
            const old_cap = self.root_cap;
            const new_cap = old_cap -| count;
            const new_len = @min(self.data_len, new_cap);
            normalize_ring_for_cap_change(self, new_len);
            relayout_split_fields_for_cap_change(self.*, old_cap, new_cap, new_len);
            self.root_cap = new_cap;
            self.data_len = new_len;
        }
        inline fn incr_root_offset(self: *List, count: IDX) void {
            assert_with_reason(HAS_ROOT_OFFSET, @src(), "no root offet", .{});
            self.root_offset += count;
        }
        inline fn decr_root_offset(self: *List, count: IDX) void {
            assert_with_reason(HAS_ROOT_OFFSET, @src(), "no root offet", .{});
            self.root_offset -= count;
        }
        inline fn set_root_offset(self: *List, offset: IDX) void {
            assert_with_reason(HAS_ROOT_OFFSET, @src(), "no root offet", .{});
            self.root_offset = offset;
        }
        inline fn move_root_offset_backward(self: *List, count: IDX) void {
            const shift = count % self.root_cap;
            self.root_offset = if (shift == 0)
                self.root_offset
            else if (self.root_offset >= shift)
                self.root_offset - shift
            else
                self.root_cap - (shift - self.root_offset);
        }
        inline fn move_root_offset_forward(self: *List, count: IDX) void {
            self.root_offset = @intCast((@as(WIDE_IDX, self.root_offset) + @as(WIDE_IDX, count)) % @as(WIDE_IDX, self.root_cap));
        }
        pub inline fn get_unused_space(self: List) IDX {
            return get_cap(self) - get_len(self);
        }
        pub inline fn clear(self: *List) void {
            if (comptime IS_GAP and !IS_REFERENCE) {
                if (self.root_cap == 0) {
                    self.data_len = 0;
                    return;
                }
                const h = hdr(self.*);
                self.data_len = 0;
                h.gap_start = 0;
                h.gap_end = self.root_cap;
                h.total_len = 0;
                return;
            }
            self.set_len_unchecked(0);
        }
        //****************
        // SLICE
        //****************

        pub fn slice(self: List, start: IDX, end_exclusive: IDX) Slice {
            assert_valid_range(self, start, end_exclusive, @src());
            assert_mutable(@src());
            return Slice{
                .root_ptr = self.root_ptr,
                .root_cap = self.root_cap,
                .root_offset = self.root_offset,
                .data_len = end_exclusive - start,
                .slice_offset = get_slice_offset(self) + start,
            };
        }
        pub fn slice_const(self: List, start: IDX, end_exclusive: IDX) SliceConst {
            assert_valid_range(self, start, end_exclusive, @src());
            return SliceConst{
                .root_ptr = self.root_ptr.to_const(),
                .root_cap = self.root_cap,
                .root_offset = self.root_offset,
                .data_len = end_exclusive - start,
                .slice_offset = get_slice_offset(self) + start,
            };
        }
        pub fn slice_from_start(self: List, end_exclusive: IDX) Slice {
            return self.slice(0, end_exclusive);
        }
        pub fn slice_from_start_const(self: List, end_exclusive: IDX) SliceConst {
            return self.slice_const(0, end_exclusive);
        }
        pub fn slice_to_end(self: List, start: IDX) Slice {
            return self.slice(start, self.data_len);
        }
        pub fn slice_to_end_const(self: List, start: IDX) SliceConst {
            return self.slice_const(start, self.data_len);
        }
        pub fn slice_entire(self: List) Slice {
            return self.slice(0, self.data_len);
        }
        pub fn slice_entire_const(self: List) SliceConst {
            return self.slice_const(0, self.data_len);
        }
        pub fn zig_slice(self: List, start: IDX, end_exclusive: IDX) []ELEM {
            assert_valid_range(self, start, end_exclusive, @src());
            assert_mutable(@src());
            assert_not_packed_bits(@src(), "zig_slice");
            assert_not_ring_buffer(@src(), "zig_slice");
            assert_whole_struct_for_zig_slice(@src());
            if (self.root_cap == 0) return &.{};
            switch (comptime INDEX_LAYOUT) {
                .SERIAL_INDEXES => {
                    return @as([*]ELEM, @ptrCast(get_ptr_true_idx(self, true_idx(self, 0))))[start..end_exclusive];
                },
                .RING_BUFFER, .GAP_BUFFER => unreachable,
            }
        }
        pub fn zig_slice_const(self: List, start: IDX, end_exclusive: IDX) []const ELEM {
            assert_valid_range(self, start, end_exclusive, @src());
            assert_not_packed_bits(@src(), "zig_slice_const");
            assert_not_ring_buffer(@src(), "zig_slice_const");
            assert_whole_struct_for_zig_slice(@src());
            if (self.root_cap == 0) return &.{};
            switch (comptime INDEX_LAYOUT) {
                .SERIAL_INDEXES => {
                    return @as([*]const ELEM, @ptrCast(get_ptr_const_true_idx(self, true_idx(self, 0))))[start..end_exclusive];
                },
                .RING_BUFFER, .GAP_BUFFER => unreachable,
            }
        }
        pub fn zig_slice_from_start(self: List, end_exclusive: IDX) []ELEM {
            return self.zig_slice(0, end_exclusive);
        }
        pub fn zig_slice_from_start_const(self: List, end_exclusive: IDX) []const ELEM {
            return self.zig_slice_const(0, end_exclusive);
        }
        pub fn zig_slice_to_end(self: List, start: IDX) []ELEM {
            return self.zig_slice(start, self.data_len);
        }
        pub fn zig_slice_to_end_const(self: List, start: IDX) []const ELEM {
            return self.zig_slice_const(start, self.data_len);
        }
        pub fn zig_slice_entire(self: List) []ELEM {
            return self.zig_slice(0, self.data_len);
        }
        pub fn zig_slice_entire_const(self: List) []const ELEM {
            return self.zig_slice_const(0, self.data_len);
        }
        pub fn zig_split_slices_in_order(self: List, start: IDX, end_exclusive: IDX) [2][]ELEM {
            assert_valid_range(self, start, end_exclusive, @src());
            assert_mutable(@src());
            assert_not_packed_bits(@src(), "zig_split_slices_in_order");
            assert_whole_struct_for_zig_slice(@src());
            if (start == end_exclusive or self.root_cap == 0) return .{ &.{}, &.{} };
            switch (comptime INDEX_LAYOUT) {
                .SERIAL_INDEXES => return .{ self.zig_slice(start, end_exclusive), &.{} },
                .RING_BUFFER => {
                    const root = hydrate(self.root_ptr);
                    const phys_start = true_idx(self, start).idx;
                    const count = end_exclusive - start;
                    const first_len = @min(count, self.root_cap - phys_start);
                    const second_len = count - first_len;
                    return .{
                        root[phys_start .. phys_start + first_len],
                        root[0..second_len],
                    };
                },
                .GAP_BUFFER => {
                    const root = hydrate(self.root_ptr);
                    const h = hdr(self);
                    const gstart = start + get_slice_offset(self);
                    const gend = end_exclusive + get_slice_offset(self);
                    const gs: IDX = h.gap_start;
                    const ge: IDX = h.gap_end;
                    const gl: IDX = ge - gs;
                    if (gend <= gs) return .{ root[gstart..gend], &.{} };
                    if (gstart >= gs) return .{ root[gstart + gl .. gend + gl], &.{} };
                    return .{ root[gstart..gs], root[ge .. gend + gl] };
                },
            }
        }
        pub fn zig_split_slices_in_order_const(self: List, start: IDX, end_exclusive: IDX) [2][]const ELEM {
            assert_valid_range(self, start, end_exclusive, @src());
            assert_not_packed_bits(@src(), "zig_split_slices_in_order_const");
            assert_whole_struct_for_zig_slice(@src());
            if (start == end_exclusive or self.root_cap == 0) return .{ &.{}, &.{} };
            switch (comptime INDEX_LAYOUT) {
                .SERIAL_INDEXES => return .{ self.zig_slice_const(start, end_exclusive), &.{} },
                .RING_BUFFER => {
                    const root = hydrate(self.root_ptr);
                    const phys_start = true_idx(self, start).idx;
                    const count = end_exclusive - start;
                    const first_len = @min(count, self.root_cap - phys_start);
                    const second_len = count - first_len;
                    return .{
                        root[phys_start .. phys_start + first_len],
                        root[0..second_len],
                    };
                },
                .GAP_BUFFER => {
                    const root = hydrate(self.root_ptr);
                    const h = hdr(self);
                    const gstart = start + get_slice_offset(self);
                    const gend = end_exclusive + get_slice_offset(self);
                    const gs: IDX = h.gap_start;
                    const ge: IDX = h.gap_end;
                    const gl: IDX = ge - gs;
                    if (gend <= gs) return .{ root[gstart..gend], &.{} };
                    if (gstart >= gs) return .{ root[gstart + gl .. gend + gl], &.{} };
                    return .{ root[gstart..gs], root[ge .. gend + gl] };
                },
            }
        }
        pub fn zig_split_slices_in_order_from_start(self: List, end_exclusive: IDX) [2][]ELEM {
            return self.zig_split_slices_in_order(0, end_exclusive);
        }
        pub fn zig_split_slices_in_order_from_start_const(self: List, end_exclusive: IDX) [2][]const ELEM {
            return self.zig_split_slices_in_order_const(0, end_exclusive);
        }
        pub fn zig_split_slices_in_order_to_end(self: List, start: IDX) [2][]ELEM {
            return self.zig_split_slices_in_order(start, self.data_len);
        }
        pub fn zig_split_slices_in_order_to_end_const(self: List, start: IDX) [2][]const ELEM {
            return self.zig_split_slices_in_order_const(start, self.data_len);
        }
        pub fn zig_split_slices_in_order_entire(self: List) [2][]ELEM {
            return self.zig_split_slices_in_order(0, self.data_len);
        }
        pub fn zig_split_slices_in_order_entire_const(self: List) [2][]const ELEM {
            return self.zig_split_slices_in_order_const(0, self.data_len);
        }
        //****************
        // SLICE MOVEMENT
        //****************
        fn incr_slice_start_unchecked(self: *List, count: IDX) void {
            assert_reference(@src());
            self.slice_offset += count;
        }
        pub fn incr_slice_start(self: *List, count: IDX) void {
            assert_reference(@src());
            assert_count_less_equal_len(self.*, count, @src());
            self.slice_offset += count;
            self.decr_len(count);
        }
        fn decr_slice_start_unchecked(self: *List, count: IDX) void {
            assert_reference(@src());
            self.slice_offset -= count;
        }
        pub fn decr_slice_start(self: *List, count: IDX) void {
            assert_reference(@src());
            assert_count_less_equal_slice_offset(self.*, count, @src());
            self.slice_offset -= count;
            self.incr_len(count);
        }
        pub fn incr_slice_end(self: *List, count: IDX) void {
            assert_reference(@src());
            assert_count_less_equal_data_unused_space(self.*, count, @src());
            self.incr_len(count);
        }
        pub fn decr_slice_end(self: *List, count: IDX) void {
            assert_reference(@src());
            assert_count_less_equal_len(self.*, count, @src());
            self.decr_len(count);
        }
        pub fn slide_slice_lower(self: *List, count: IDX) void {
            assert_reference(@src());
            assert_count_less_equal_slice_offset(self.*, count, @src());
            decr_slice_start_unchecked(self, count);
        }
        pub fn slide_slice_higher(self: *List, count: IDX) void {
            assert_reference(@src());
            assert_count_less_equal_data_unused_space(self.*, count, @src());
            incr_slice_start_unchecked(self, count);
        }
        pub fn split_off_slice_from_start(self: *List, count: IDX) Slice {
            assert_reference(@src());
            assert_mutable(@src());
            assert_count_less_equal_len(self.*, count, @src());
            const new_slice = Slice{
                .root_ptr = self.root_ptr,
                .root_cap = self.root_cap,
                .root_offset = self.root_offset,
                .data_len = count,
                .slice_offset = get_slice_offset(self.*),
            };
            incr_slice_start_unchecked(self, count);
            self.decr_len_unchecked(count);
            return new_slice;
        }
        pub fn split_off_slice_from_start_const(self: *List, count: IDX) SliceConst {
            assert_reference(@src());
            assert_count_less_equal_len(self.*, count, @src());
            const new_slice = SliceConst{
                .root_ptr = self.root_ptr.to_const(),
                .root_cap = self.root_cap,
                .root_offset = self.root_offset,
                .data_len = count,
                .slice_offset = get_slice_offset(self.*),
            };
            incr_slice_start_unchecked(self, count);
            self.decr_len_unchecked(count);
            return new_slice;
        }
        pub fn split_off_slice_from_end(self: *List, count: IDX) Slice {
            assert_mutable(@src());
            assert_count_less_equal_len(self.*, count, @src());
            const new_slice = Slice{
                .root_ptr = self.root_ptr,
                .root_cap = self.root_cap,
                .root_offset = self.root_offset,
                .data_len = count,
                .slice_offset = get_slice_offset(self.*) + (get_len(self.*) - count),
            };
            self.decr_len_unchecked(count);
            return new_slice;
        }
        pub fn split_off_slice_from_end_const(self: *List, count: IDX) SliceConst {
            assert_count_less_equal_len(self.*, count, @src());
            const new_slice = SliceConst{
                .root_ptr = self.root_ptr.to_const(),
                .root_cap = self.root_cap,
                .root_offset = self.root_offset,
                .data_len = count,
                .slice_offset = get_slice_offset(self.*) + (get_len(self.*) - count),
            };
            self.decr_len_unchecked(count);
            return new_slice;
        }
        pub fn split_off_zig_slice_from_start(self: *List, count: IDX) []ELEM {
            assert_reference(@src());
            assert_count_less_equal_len(self.*, count, @src());
            const new_slice = self.zig_slice(0, count);
            incr_slice_start_unchecked(self, count);
            self.decr_len_unchecked(count);
            return new_slice;
        }
        pub fn split_off_zig_slice_from_start_const(self: *List, count: IDX) []const ELEM {
            assert_reference(@src());
            assert_count_less_equal_len(self.*, count, @src());
            const new_slice = self.zig_slice_const(0, count);
            incr_slice_start_unchecked(self, count);
            self.decr_len_unchecked(count);
            return new_slice;
        }
        pub fn split_off_zig_slice_from_end(self: *List, count: IDX) []ELEM {
            assert_count_less_equal_len(self.*, count, @src());
            const new_slice = self.zig_slice(self.data_len - count, self.data_len);
            self.decr_len_unchecked(count);
            return new_slice;
        }
        pub fn split_off_zig_slice_from_end_const(self: *List, count: IDX) []const ELEM {
            assert_count_less_equal_len(self.*, count, @src());
            const new_slice = self.zig_slice_const(self.data_len - count, self.data_len);
            self.decr_len_unchecked(count);
            return new_slice;
        }
        //****************
        // REVERSE/ROTATE
        //****************
        fn reverse_range_internal(self: List, start: IDX, end_exclusive: IDX) void {
            if (comptime PACKED_BITS or INDEX_LAYOUT != .SERIAL_INDEXES) {
                var left = start;
                var right = end_exclusive;
                while (left + 1 < right) {
                    right -= 1;
                    swap_true_idx(self, true_idx(self, left), true_idx(self, right));
                    left += 1;
                }
                return;
            }
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    switch (comptime INDEX_LAYOUT) {
                        .SERIAL_INDEXES => {
                            const tstart = true_idx(self, start);
                            const tend = true_idx(self, end_exclusive);
                            std.mem.reverse(ELEM, hydrate(self.root_ptr)[tstart.idx..tend.idx]);
                        },
                        .RING_BUFFER, .GAP_BUFFER => unreachable,
                    }
                },
                .SPLIT_FIELDS => {
                    const root = hydrate(self.root_ptr);
                    inline for (0..NUM_FIELDS) |fidx| {
                        const field_slice = field_slice_from_root(self, root, fidx);
                        switch (comptime INDEX_LAYOUT) {
                            .SERIAL_INDEXES => {
                                const tstart = true_idx(self, start);
                                const tend = true_idx(self, end_exclusive);
                                std.mem.reverse(FieldTypeFidx(fidx), field_slice[tstart.idx..tend.idx]);
                            },
                            .RING_BUFFER, .GAP_BUFFER => unreachable,
                        }
                    }
                },
                .PACKED_BITS => unreachable,
            }
        }
        pub fn reverse_range(self: List, start: IDX, end_exclusive: IDX) void {
            assert_valid_range(self, start, end_exclusive, @src());
            if (start == end_exclusive) return;
            reverse_range_internal(self, start, end_exclusive);
        }
        fn reverse_range_field_idx(self: List, comptime fidx: usize, start: IDX, end_exclusive: IDX) void {
            const field_ptr = field_slice_from_field_idx(self, fidx);
            switch (comptime INDEX_LAYOUT) {
                .SERIAL_INDEXES => {
                    const tstart = true_idx(self, start);
                    const tend = true_idx(self, end_exclusive);
                    std.mem.reverse(FieldTypeFidx(fidx), field_ptr[tstart.idx..tend.idx]);
                },
                .RING_BUFFER, .GAP_BUFFER => unreachable,
            }
        }
        pub fn reverse(self: List) void {
            self.reverse_range(0, self.data_len);
        }
        fn rotate_range_internal(self: List, start: IDX, end_exclusive: IDX, delta: i64) void {
            assert_with_reason(end_exclusive - start <= std.math.maxInt(i64), @src(), "range is too large (end_exclusive - start > std.math.maxInt(i64))", .{});
            const len: i64 = end_exclusive - start;
            const shift: IDX = @intCast(@mod(delta, len));
            rotate_range_right_internal(self, start, end_exclusive, shift);
        }
        pub fn rotate_range(self: List, start: IDX, end_exclusive: IDX, delta: i64) void {
            assert_valid_range(self, start, end_exclusive, @src());
            if (start == end_exclusive) return;
            rotate_range_internal(self, start, end_exclusive, delta);
        }
        pub fn rotate(self: List, delta: i64) void {
            return self.rotate_range(0, self.data_len, delta);
        }
        fn rotate_range_right_internal(self: List, start: IDX, end_exclusive: IDX, count: IDX) void {
            const len = end_exclusive - start;
            const shift = count % len;
            if (shift == 0) return;
            if (shift == 1) {
                move_one_left_displace_internal(self, end_exclusive - 1, start);
                return;
            }
            if (shift == len - 1) {
                move_one_right_displace_internal(self, start, end_exclusive - 1);
                return;
            }
            const boundary = end_exclusive - shift;
            reverse_range_internal(self, start, boundary);
            reverse_range_internal(self, boundary, end_exclusive);
            reverse_range_internal(self, start, end_exclusive);
        }
        pub fn rotate_range_right(self: List, start: IDX, end_exclusive: IDX, count: IDX) void {
            assert_valid_range(self, start, end_exclusive, @src());
            if (start == end_exclusive or count == 0) return;
            return rotate_range_right_internal(self, start, end_exclusive, count);
        }
        pub fn rotate_right(self: List, count: IDX) void {
            self.rotate_range_right(0, self.data_len, count);
        }
        fn rotate_range_left_internal(self: List, start: IDX, end_exclusive: IDX, count: IDX) void {
            const len = end_exclusive - start;
            const shift = count % len;
            if (shift == 0) return;
            if (shift == 1) {
                self.move_one_right_displace(start, end_exclusive - 1);
                return;
            }
            if (shift == len - 1) {
                self.move_one_left_displace(end_exclusive - 1, start);
                return;
            }
            const boundary = start + shift;
            reverse_range_internal(self, start, boundary);
            reverse_range_internal(self, boundary, end_exclusive);
            reverse_range_internal(self, start, end_exclusive);
        }
        pub fn rotate_range_left(self: List, start: IDX, end_exclusive: IDX, count: IDX) void {
            assert_valid_range(self, start, end_exclusive, @src());
            if (start == end_exclusive or count == 0) return;
            return rotate_range_left_internal(self, start, end_exclusive, count);
        }
        pub fn rotate_left(self: List, count: IDX) void {
            self.rotate_range_left(0, self.data_len, count);
        }
        pub fn move_block_displace(self: List, old_start: IDX, old_end_exclusive: IDX, new_start: IDX) void {
            if (old_start < new_start) {
                self.move_block_right_displace(old_start, old_end_exclusive, new_start);
            } else {
                self.move_block_left_displace(old_start, old_end_exclusive, new_start);
            }
        }
        //****************
        // MOVE ONE/BLOCK
        //****************
        pub fn move_block_right_displace(self: List, old_start: IDX, old_end_exclusive: IDX, new_start: IDX) void {
            assert_valid_range(self, old_start, old_end_exclusive, @src());
            assert_valid_idx(self, new_start, @src());
            assert_with_reason(old_start <= new_start, @src(), "old start must be <= new_start to move block right, got {d} > {d}", .{ old_start, new_start });
            if (old_start == new_start or old_start == old_end_exclusive) return;
            const block_len = old_end_exclusive - old_start;
            const new_end_exclusive = new_start + block_len;
            assert_with_reason(new_end_exclusive <= self.data_len, @src(), "end of block will exceed list length, len = {d}, new_end_exclusive = {d}", .{ self.data_len, new_end_exclusive });
            rotate_range_left_internal(self, old_start, new_end_exclusive, block_len);
        }
        pub fn move_block_left_displace(self: List, old_start: IDX, old_end_exclusive: IDX, new_start: IDX) void {
            assert_valid_range(self, old_start, old_end_exclusive, @src());
            assert_valid_idx(self, new_start, @src());
            assert_with_reason(old_start >= new_start, @src(), "old start must be >= new_start to move block left, got {d} < {d}", .{ old_start, new_start });
            if (old_start == new_start or old_start == old_end_exclusive) return;
            const block_len = old_end_exclusive - old_start;
            rotate_range_right_internal(self, new_start, old_end_exclusive, block_len);
        }
        pub fn move_block_overwrite_internal(self: List, old_start: IDX, old_end_exclusive: IDX, new_start: IDX) void {
            const len = old_end_exclusive - old_start;
            const new_end_exclusive = new_start + len;
            if (len == 0 or old_start == new_start) return;
            if (comptime PACKED_BITS) {
                if (comptime INDEX_LAYOUT == .GAP_BUFFER) {
                    gap_move_logical_block(self, old_start, old_end_exclusive, new_start);
                    return;
                }
                if (comptime BACKING_BITS % BITS == 0) {
                    if (self.root_cap % ELEMS_PER_BLOCK == 0 and true_idx(self, old_start).bit_idx == true_idx(self, new_start).bit_idx) {
                        move_packed_blockwise(self, old_start, old_end_exclusive, new_start);
                        return;
                    }
                }
                if (new_start < old_start) {
                    var i: IDX = 0;
                    while (i < len) : (i += 1) {
                        move_one_overwrite(self, old_start + i, new_start + i);
                    }
                } else {
                    var i = len;
                    while (i > 0) {
                        i -= 1;
                        move_one_overwrite(self, old_start + i, new_start + i);
                    }
                }
                return;
            }
            switch (comptime INDEX_LAYOUT) {
                .SERIAL_INDEXES => {
                    const t_old_start = true_idx(self, old_start);
                    const t_old_end_exclusive = true_idx(self, old_end_exclusive);
                    const t_new_start = true_idx(self, new_start);
                    const t_new_end_exclusive = true_idx(self, new_end_exclusive);
                    switch (comptime FIELD_LAYOUT) {
                        .WHOLE_STRUCTS => {
                            const root = hydrate(self.root_ptr);
                            @memmove(root[t_new_start.idx..t_new_end_exclusive.idx], root[t_old_start.idx..t_old_end_exclusive.idx]);
                        },
                        .SPLIT_FIELDS => {
                            const root = hydrate(self.root_ptr);
                            inline for (0..NUM_FIELDS) |fidx| {
                                const field_slice = field_slice_from_root(self, root, fidx);
                                @memmove(field_slice[t_new_start.idx..t_new_end_exclusive.idx], field_slice[t_old_start.idx..t_old_end_exclusive.idx]);
                            }
                        },
                        .PACKED_BITS => unreachable,
                    }
                },
                .RING_BUFFER => {
                    const root = hydrate(self.root_ptr);
                    switch (comptime FIELD_LAYOUT) {
                        .WHOLE_STRUCTS => {
                            move_logical_typed(self, root, old_start, old_end_exclusive, new_start);
                        },
                        .SPLIT_FIELDS => {
                            inline for (0..NUM_FIELDS) |fidx| {
                                const field_slice = field_slice_from_root(self, root, fidx);
                                move_logical_typed(self, field_slice, old_start, old_end_exclusive, new_start);
                            }
                        },
                        .PACKED_BITS => unreachable,
                    }
                },
                .GAP_BUFFER => {
                    gap_move_logical_block(self, old_start, old_end_exclusive, new_start);
                },
            }
        }
        pub fn move_block_right_overwrite(self: List, old_start: IDX, old_end_exclusive: IDX, new_start: IDX) void {
            assert_valid_range(self, old_start, old_end_exclusive, @src());
            assert_valid_range(self, new_start, new_start + (old_end_exclusive - old_start), @src());
            if (old_start == new_start or old_start == old_end_exclusive) return;
            assert_with_reason(old_start < new_start, @src(), "old start must be <= new_start to move block right, got {d} > {d}", .{ old_start, new_start });
            move_block_overwrite_internal(self, old_start, old_end_exclusive, new_start);
        }
        pub fn move_block_left_overwrite(self: List, old_start: IDX, old_end_exclusive: IDX, new_start: IDX) void {
            assert_valid_range(self, old_start, old_end_exclusive, @src());
            assert_valid_range(self, new_start, new_start + (old_end_exclusive - old_start), @src());
            if (old_start == new_start or old_start == old_end_exclusive) return;
            assert_with_reason(old_start > new_start, @src(), "old start must be >= new_start to move block left, got {d} < {d}", .{ old_start, new_start });
            move_block_overwrite_internal(self, old_start, old_end_exclusive, new_start);
        }
        pub fn move_one_displace(self: List, old_idx: IDX, new_idx: IDX) void {
            if (old_idx < new_idx) {
                self.move_one_right_displace(old_idx, new_idx);
            } else {
                self.move_one_left_displace(old_idx, new_idx);
            }
        }
        fn move_one_right_displace_internal(self: List, old_idx: IDX, new_idx: IDX) void {
            if (comptime PACKED_BITS) {
                const temp = get(self, old_idx);
                move_block_overwrite_internal(self, old_idx + 1, new_idx + 1, old_idx);
                set(self, new_idx, temp);
                return;
            }
            if (comptime INDEX_LAYOUT != .SERIAL_INDEXES) {
                const temp = get(self, old_idx);
                move_block_overwrite_internal(self, old_idx + 1, new_idx + 1, old_idx);
                set(self, new_idx, temp);
                return;
            }
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    switch (comptime INDEX_LAYOUT) {
                        .SERIAL_INDEXES => {
                            const t_old_idx = true_idx(self, old_idx);
                            const t_new_idx = true_idx(self, new_idx);
                            const root = hydrate(self.root_ptr);
                            const temp = root[t_old_idx.idx];
                            @memmove(root[t_old_idx.idx..t_new_idx.idx], root[(t_old_idx.idx + 1)..(t_new_idx.idx + 1)]);
                            root[t_new_idx.idx] = temp;
                        },
                        .RING_BUFFER, .GAP_BUFFER => unreachable,
                    }
                },
                .SPLIT_FIELDS => {
                    const t_old_idx = true_idx(self, old_idx);
                    const t_new_idx = true_idx(self, new_idx);
                    const root = hydrate(self.root_ptr);
                    inline for (0..NUM_FIELDS) |fidx| {
                        const field_slice = field_slice_from_root(self, root, fidx);
                        switch (comptime INDEX_LAYOUT) {
                            .SERIAL_INDEXES => {
                                const temp = field_slice[t_old_idx.idx];
                                @memmove(field_slice[t_old_idx.idx..t_new_idx.idx], field_slice[(t_old_idx.idx + 1)..(t_new_idx.idx + 1)]);
                                field_slice[t_new_idx.idx] = temp;
                            },
                            .RING_BUFFER, .GAP_BUFFER => unreachable,
                        }
                    }
                },
                .PACKED_BITS => unreachable,
            }
        }
        pub fn move_one_right_displace(self: List, old_idx: IDX, new_idx: IDX) void {
            assert_valid_idx(self, old_idx, @src());
            assert_valid_idx(self, new_idx, @src());
            if (old_idx == new_idx) return;
            assert_with_reason(old_idx < new_idx, @src(), "old_idx must be <= new_idx, got {d} > {d}", .{ old_idx, new_idx });
            move_one_right_displace_internal(self, old_idx, new_idx);
        }
        fn move_one_left_displace_internal(self: List, old_idx: IDX, new_idx: IDX) void {
            if (comptime PACKED_BITS) {
                const temp = get(self, old_idx);
                move_block_overwrite_internal(self, new_idx, old_idx, new_idx + 1);
                set(self, new_idx, temp);
                return;
            }
            if (comptime INDEX_LAYOUT != .SERIAL_INDEXES) {
                const temp = get(self, old_idx);
                move_block_overwrite_internal(self, new_idx, old_idx, new_idx + 1);
                set(self, new_idx, temp);
                return;
            }
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    switch (comptime INDEX_LAYOUT) {
                        .SERIAL_INDEXES => {
                            const t_old_idx = true_idx(self, old_idx);
                            const t_new_idx = true_idx(self, new_idx);
                            const root = hydrate(self.root_ptr);
                            const temp = root[t_old_idx.idx];
                            @memmove(root[(t_new_idx.idx + 1)..(t_old_idx.idx + 1)], root[t_new_idx.idx..t_old_idx.idx]);
                            root[t_new_idx.idx] = temp;
                        },
                        .RING_BUFFER, .GAP_BUFFER => unreachable,
                    }
                },
                .SPLIT_FIELDS => {
                    const t_old_idx = true_idx(self, old_idx);
                    const t_new_idx = true_idx(self, new_idx);
                    const root = hydrate(self.root_ptr);
                    inline for (0..NUM_FIELDS) |fidx| {
                        const field_slice = field_slice_from_root(self, root, fidx);
                        switch (comptime INDEX_LAYOUT) {
                            .SERIAL_INDEXES => {
                                const temp = field_slice[t_old_idx.idx];
                                @memmove(field_slice[(t_new_idx.idx + 1)..(t_old_idx.idx + 1)], field_slice[t_new_idx.idx..t_old_idx.idx]);
                                field_slice[t_new_idx.idx] = temp;
                            },
                            .RING_BUFFER, .GAP_BUFFER => unreachable,
                        }
                    }
                },
                .PACKED_BITS => unreachable,
            }
        }
        pub fn move_one_left_displace(self: List, old_idx: IDX, new_idx: IDX) void {
            assert_valid_idx(self, old_idx, @src());
            assert_valid_idx(self, new_idx, @src());
            if (old_idx == new_idx) return;
            assert_with_reason(old_idx > new_idx, @src(), "old_idx must be >= new_idx, got {d} < {d}", .{ old_idx, new_idx });
            move_one_left_displace_internal(self, old_idx, new_idx);
        }
        fn move_one_overwrite_true_idx(self: List, t_old_idx: TrueIdx, t_new_idx: TrueIdx) void {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    const root = hydrate(self.root_ptr);
                    root[t_new_idx.idx] = root[t_old_idx.idx];
                },
                .SPLIT_FIELDS => {
                    const root = hydrate(self.root_ptr);
                    inline for (0..NUM_FIELDS) |fidx| {
                        const field_slice = field_slice_from_root(self, root, fidx);
                        field_slice[t_new_idx.idx] = field_slice[t_old_idx.idx];
                    }
                },
                .PACKED_BITS => {
                    set_true_idx(self, t_new_idx, get_true_idx(self, t_old_idx));
                },
            }
        }
        pub fn move_one_overwrite(self: List, old_idx: IDX, new_idx: IDX) void {
            assert_valid_idx(self, old_idx, @src());
            assert_valid_idx(self, new_idx, @src());
            move_one_overwrite_true_idx(self, true_idx(self, old_idx), true_idx(self, new_idx));
        }
        fn swap_true_idx(self: List, idx_a: TrueIdx, idx_b: TrueIdx) void {
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    const root = hydrate(self.root_ptr);
                    const tmp = root[idx_a.idx];
                    root[idx_a.idx] = root[idx_b.idx];
                    root[idx_b.idx] = tmp;
                },
                .SPLIT_FIELDS => {
                    const root = hydrate(self.root_ptr);
                    inline for (0..NUM_FIELDS) |fidx| {
                        const field_slice = field_slice_from_root(self, root, fidx);
                        const tmp = field_slice[idx_a.idx];
                        field_slice[idx_a.idx] = field_slice[idx_b.idx];
                        field_slice[idx_b.idx] = tmp;
                    }
                },
                .PACKED_BITS => {
                    const tmp = get_true_idx(self, idx_a);
                    set_true_idx(self, idx_a, get_true_idx(self, idx_b));
                    set_true_idx(self, idx_b, tmp);
                },
            }
        }
        pub fn swap(self: List, idx_a: IDX, idx_b: IDX) void {
            assert_valid_idx(self, idx_a, @src());
            assert_valid_idx(self, idx_b, @src());
            swap_true_idx(self, true_idx(self, idx_a), true_idx(self, idx_b));
        }
        pub fn swap_already_have_b(self: List, idx_a: IDX, idx_b: IDX, val_b: ELEM) void {
            assert_valid_idx(self, idx_a, @src());
            assert_valid_idx(self, idx_b, @src());
            const tidx_a = true_idx(self, idx_a);
            const tidx_b = true_idx(self, idx_b);
            move_one_overwrite_true_idx(self, tidx_a, tidx_b);
            set_true_idx(self, tidx_a, val_b);
        }
        //****************
        // SHUFFLE
        //****************
        fn shuffle_range_biased_internal(self: List, start: IDX, end_exclusive: IDX, iterations: IDX, rand: Random) void {
            const len = end_exclusive - start;
            if (len <= 1) return;
            if (len == 2) {
                if (rand.boolean()) {
                    swap_true_idx(self, true_idx(self, start), true_idx(self, end_exclusive - 1));
                }
                return;
            }
            var n: IDX = 0;
            const first_idx = rand.intRangeLessThan(IDX, start, end_exclusive);
            var empty_idx: IDX = first_idx;
            var empty_true_idx: TrueIdx = true_idx(self, first_idx);
            const first_val = get_true_idx(self, empty_true_idx);
            while (n < iterations) : (n += 1) {
                const move_idx = find_different_idx: {
                    while (true) {
                        const possible_different_idx = rand.intRangeLessThan(IDX, start, end_exclusive);
                        if (possible_different_idx != empty_idx) break :find_different_idx possible_different_idx;
                    }
                };
                const move_true_idx: TrueIdx = true_idx(self, move_idx);
                move_one_overwrite_true_idx(self, move_true_idx, empty_true_idx);
                empty_idx = move_idx;
                empty_true_idx = move_true_idx;
            }
            set_true_idx(self, empty_true_idx, first_val);
        }
        pub fn shuffle_range_biased(self: List, start: IDX, end_exclusive: IDX, iterations: IDX, rand: Random) void {
            assert_valid_range(self, start, end_exclusive, @src());
            if (iterations == 0 or start == end_exclusive) return;
            shuffle_range_biased_internal(self, start, end_exclusive, iterations, rand);
        }
        pub fn shuffle_biased(self: List, iterations: IDX, rand: Random) void {
            self.shuffle_range_biased(0, self.data_len, iterations, rand);
        }
        fn shuffle_range_unbiased_internal(self: List, start: IDX, end_exclusive: IDX, min_iterations: IDX, rand: Random) void {
            assert_valid_range(self, start, end_exclusive, @src());
            const max_len = end_exclusive - start;
            if (max_len <= 1) return;
            var n: IDX = 0;
            // Do full Fisher-Yates shuffles until at least min_iterations items have been swapped
            while (n < min_iterations) {
                var len = max_len;
                while (len > 1) {
                    const start_plus_len = start + len;
                    const last_idx = start_plus_len - 1;
                    const rand_idx = rand.intRangeLessThan(IDX, start, start_plus_len);
                    if (last_idx != rand_idx) {
                        self.swap(last_idx, rand_idx);
                    }
                    n += 1;
                    len -= 1;
                }
            }
        }
        pub fn shuffle_range_unbiased(self: List, start: IDX, end_exclusive: IDX, iterations: IDX, rand: Random) void {
            assert_valid_range(self, start, end_exclusive, @src());
            if (iterations == 0 or start == end_exclusive) return;
            shuffle_range_unbiased_internal(self, start, end_exclusive, iterations, rand);
        }
        pub fn shuffle_unbiased(self: List, iterations: IDX, rand: Random) void {
            self.shuffle_range_unbiased(0, self.data_len, iterations, rand);
        }
        pub fn shuffle_range_unbiased_once(self: List, start: IDX, end_exclusive: IDX, rand: Random) void {
            assert_valid_range(self, start, end_exclusive, @src());
            shuffle_range_unbiased_internal(self, start, end_exclusive, 1, rand);
        }
        pub fn shuffle_unbiased_once(self: List, rand: Random) void {
            self.shuffle_range_unbiased(0, self.data_len, 1, rand);
        }
        //**************
        // ALLOC/REALLOC
        //**************
        fn copy_packed_physical_nonoverlap(src: List, dst: List, src_phys: IDX, dst_phys: IDX, count: IDX) void {
            const src_tidx = physical_true_idx(src_phys);
            const dst_tidx = physical_true_idx(dst_phys);
            if (comptime BACKING_BITS % BITS == 0) {
                if (src_tidx.bit_idx == dst_tidx.bit_idx) {
                    const phase: IDX = src_tidx.bit_idx / BITS;
                    const leading = @min(count, (ELEMS_PER_BLOCK - phase) % ELEMS_PER_BLOCK);
                    const after_leading = count - leading;
                    const full_blocks = @divFloor(after_leading, ELEMS_PER_BLOCK);
                    if (full_blocks > 0) {
                        var i: IDX = 0;
                        while (i < leading) : (i += 1) {
                            set_true_idx(dst, physical_true_idx(dst_phys + i), get_true_idx(src, physical_true_idx(src_phys + i)));
                        }
                        const src_blocks = physical_true_idx(src_phys + leading).idx;
                        const dst_blocks = physical_true_idx(dst_phys + leading).idx;
                        @memcpy(hydrate(dst.root_ptr)[dst_blocks..][0..full_blocks], hydrate(src.root_ptr)[src_blocks..][0..full_blocks]);
                        const block_elems = full_blocks * ELEMS_PER_BLOCK;
                        const trailing = after_leading - block_elems;
                        i = 0;
                        while (i < trailing) : (i += 1) {
                            const off = leading + block_elems + i;
                            set_true_idx(dst, physical_true_idx(dst_phys + off), get_true_idx(src, physical_true_idx(src_phys + off)));
                        }
                        return;
                    }
                }
            }
            var i: IDX = 0;
            while (i < count) : (i += 1) {
                set_true_idx(dst, physical_true_idx(dst_phys + i), get_true_idx(src, physical_true_idx(src_phys + i)));
            }
        }
        fn copy_packed_logical_nonoverlap(src: List, dst: List, count: IDX) void {
            var idx: IDX = 0;
            while (idx < count) {
                const src_run = contiguous_indexes_after_index_inclusive(src, idx);
                const dst_run = contiguous_indexes_after_index_inclusive(dst, idx);
                const run = @min(count - idx, @min(src_run, dst_run));
                copy_packed_physical_nonoverlap(src, dst, logical_to_physical(src, idx), logical_to_physical(dst, idx), run);
                idx += run;
            }
        }
        fn realloc_internal(self: *List, new_exact_cap: IDX, passed_alloc: PassedAlloc, comptime ERRORS: ErrorBehavior) ERRORS.PayloadVoid(Utils.Alloc.AllocErr) {
            comptime assert_owned_allocated(@src());
            const new_len = @min(self.data_len, new_exact_cap);
            if (comptime PACKED_BITS or INDEX_LAYOUT == .RING_BUFFER or INDEX_LAYOUT == .GAP_BUFFER) {
                const old = self.*;
                if (new_exact_cap == 0) {
                    if (old.root_cap != 0) free_allocated_root(old.alloc, old.root_ptr, old.root_cap, passed_alloc);
                    self.root_ptr = undefined;
                    self.root_cap = 0;
                    self.data_len = 0;
                    if (comptime HAS_ROOT_OFFSET) self.root_offset = 0;
                    return;
                }
                if (comptime FIELD_LAYOUT == .WHOLE_STRUCTS) {
                    if (old.root_cap != 0) {
                        const normalized = switch (comptime INDEX_LAYOUT) {
                            .SERIAL_INDEXES => false,
                            .RING_BUFFER => old.root_offset == 0,
                            .GAP_BUFFER => blk: {
                                const h = header_const(old);
                                break :blk h.gap_start == old.data_len and h.gap_end == old.root_cap;
                            },
                        };
                        if (normalized) {
                            const base = if (comptime IS_GAP) header_base_ptr_impl(old.root_ptr) else old.root_ptr;
                            const old_units = @as(usize, old.root_cap) + (if (comptime IS_GAP) HEADER_UNITS else 0);
                            const new_units = @as(usize, new_exact_cap) + (if (comptime IS_GAP) HEADER_UNITS else 0);
                            const new_mem = self.alloc.realloc_types(ELEM, base, old_units, new_units, passed_alloc);
                            if (new_mem.is_null()) return ERRORS.handle(@src(), AllocErr.OutOfMemory);
                            self.root_ptr = new_mem.to_non_null();
                            if (comptime IS_GAP) self.root_ptr = self.root_ptr.increment(HEADER_UNITS);
                            self.root_cap = new_exact_cap;
                            self.data_len = new_len;
                            if (comptime HAS_ROOT_OFFSET) self.root_offset = 0;
                            if (comptime IS_GAP) {
                                const h = hdr(self.*);
                                h.gap_start = new_len;
                                h.gap_end = new_exact_cap;
                                h.total_len = new_len;
                            }
                            return;
                        }
                    }
                }
                var resulting_cap = new_exact_cap;
                switch (comptime FIELD_LAYOUT) {
                    .WHOLE_STRUCTS => {
                        const new_units: usize = @as(usize, new_exact_cap) + (if (comptime IS_GAP) HEADER_UNITS else 0);
                        const new_mem = self.alloc.alloc_types(ELEM, @intCast(new_units), passed_alloc);
                        if (new_mem.is_null()) return ERRORS.handle(@src(), AllocErr.OutOfMemory);
                        self.root_ptr = new_mem.to_non_null();
                        if (comptime IS_GAP) self.root_ptr = self.root_ptr.increment(HEADER_UNITS);
                    },
                    .SPLIT_FIELDS => {
                        const A = comptime PowerOf2.align_of_type(ELEM);
                        const new_byte_cap: usize = @as(usize, end_stride()) * @as(usize, new_exact_cap) + (if (comptime IS_GAP) HEADER_BYTES else 0);
                        const new_mem = self.alloc.alloc_bytes_with_align(A, new_byte_cap, passed_alloc);
                        if (new_mem.is_null()) return ERRORS.handle(@src(), AllocErr.OutOfMemory);
                        self.root_ptr = new_mem.to_non_null();
                        if (comptime IS_GAP) self.root_ptr = self.root_ptr.increment(HEADER_BYTES).to_element_aligned(u8, PowerOf2.align_of_type(ELEM));
                    },
                    .PACKED_BITS => {
                        const new_blocks_data = packed_blocks_for_elems(new_exact_cap);
                        const new_blocks: usize = @as(usize, new_blocks_data) + (if (comptime IS_GAP) HEADER_UNITS else 0);
                        const new_mem = self.alloc.alloc_types(BACKING_INT, @intCast(new_blocks), passed_alloc);
                        if (new_mem.is_null()) return ERRORS.handle(@src(), AllocErr.OutOfMemory);
                        self.root_ptr = new_mem.to_non_null();
                        if (comptime IS_GAP) self.root_ptr = self.root_ptr.increment(HEADER_UNITS);
                        // Report the capacity the allocated backing blocks actually provide.
                        resulting_cap = packed_elems_for_blocks(@intCast(new_blocks_data));
                    },
                }
                self.root_cap = resulting_cap;
                self.data_len = new_len;
                if (comptime HAS_ROOT_OFFSET) self.root_offset = 0;
                if (comptime IS_GAP) {
                    const h = hdr(self.*);
                    h.gap_start = new_len;
                    h.gap_end = resulting_cap;
                    h.total_len = new_len;
                }
                if (new_len > 0) {
                    if (comptime PACKED_BITS) {
                        copy_packed_logical_nonoverlap(old, self.*, new_len);
                    } else {
                        old.copy_self_range_to_dest_range(0, new_len, self.*, 0);
                    }
                }
                if (old.root_cap != 0) free_allocated_root(old.alloc, old.root_ptr, old.root_cap, passed_alloc);
                return;
            }
            self.data_len = new_len;
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    if (new_exact_cap == 0) {
                        if (self.root_cap != 0) self.alloc.free_types(ELEM, self.root_ptr, @intCast(self.root_cap), passed_alloc);
                        self.root_ptr = undefined;
                        self.root_cap = 0;
                        return;
                    }
                    const new_mem = if (self.root_cap == 0)
                        self.alloc.alloc_types(ELEM, @intCast(new_exact_cap), passed_alloc)
                    else
                        self.alloc.realloc_types_custom_data_len(ELEM, self.root_ptr, @intCast(self.root_cap), @intCast(self.data_len), @intCast(new_exact_cap), passed_alloc);
                    if (new_mem.is_null()) return ERRORS.handle(@src(), AllocErr.OutOfMemory);
                    self.root_ptr = new_mem.to_non_null();
                    self.root_cap = new_exact_cap;
                },
                .SPLIT_FIELDS => {
                    const A = comptime PowerOf2.align_of_type(ELEM);
                    const old_byte_cap = end_stride() * self.root_cap;
                    const new_byte_cap = end_stride() * new_exact_cap;
                    if (new_exact_cap == 0) {
                        if (self.root_cap != 0) self.alloc.free_bytes_with_align(A, self.root_ptr, @intCast(old_byte_cap), passed_alloc);
                        self.root_ptr = undefined;
                        self.root_cap = 0;
                        return;
                    }
                    // remap/resize would require doing a @memmove on each field region to correctly reposition them,
                    // so might as well just alloc and go for the potentially faster @memcpy
                    const new_mem = self.alloc.alloc_bytes_with_align(A, new_byte_cap, passed_alloc);
                    if (new_mem.is_null()) return ERRORS.handle(@src(), AllocErr.OutOfMemory);
                    const new_root = new_mem.ptr_many_never_null();
                    if (self.data_len > 0) {
                        const old_root = hydrate(self.root_ptr);
                        inline for (ORDERED_FIELD_OFFSETS[0..NUM_FIELDS], ORDERED_FIELD_TYPES[0..]) |offset, t| {
                            const field_start_offset_old = offset * self.root_cap;
                            const field_start_offset_new = offset * new_exact_cap;
                            const field_ptr_old: [*]t = @ptrCast(@alignCast(old_root + field_start_offset_old));
                            const field_ptr_new: [*]t = @ptrCast(@alignCast(new_root + field_start_offset_new));
                            @memcpy(field_ptr_new[0..self.data_len], field_ptr_old[0..self.data_len]);
                        }
                    }
                    if (self.root_cap > 0) {
                        self.alloc.free_bytes_with_align(A, self.root_ptr, @intCast(old_byte_cap), passed_alloc);
                    }
                    self.root_ptr = new_mem.to_non_null();
                    self.root_cap = new_exact_cap;
                },
                .PACKED_BITS => unreachable,
            }
        }
        pub fn grow(self: *List, capacity: IDX, growth: Growth, alloc: PassedAlloc) void {
            const adjusted_capacity = growth.calc(capacity);
            realloc_internal(self, adjusted_capacity, alloc, .ERRORS_ARE_UNREACHABLE);
        }
        pub fn grow_capacity_if_needed(self: *List, need_capacity: IDX, growth: Growth, alloc: PassedAlloc) void {
            if (self.root_cap < need_capacity) {
                const adjusted_need_capacity = growth.calc(need_capacity);
                realloc_internal(self, adjusted_need_capacity, alloc, .ERRORS_ARE_UNREACHABLE);
            }
        }
        pub fn grow_capacity_if_needed_for_n_more_elems(self: *List, count: IDX, growth: Growth, alloc: PassedAlloc) void {
            const need_cap = self.data_len + count;
            self.grow_capacity_if_needed(need_cap, growth, alloc);
        }
        pub fn shrink_capacity_to_at_most(self: *List, new_max_cap: IDX, alloc: PassedAlloc) void {
            if (self.root_cap > new_max_cap) {
                realloc_internal(self, new_max_cap, alloc, .ERRORS_ARE_UNREACHABLE);
            }
        }
        pub fn shrink_capacity_reserve_at_most_n_free_space(self: *List, at_most_n_free_space: IDX, alloc: PassedAlloc) void {
            const curr_free_space = self.root_cap - self.data_len;
            if (curr_free_space > at_most_n_free_space) {
                const new_cap = self.data_len + at_most_n_free_space;
                realloc_internal(self, new_cap, alloc, .ERRORS_ARE_UNREACHABLE);
            }
        }
        pub fn resize_capacity_exact(self: *List, exact_cap: IDX, alloc: PassedAlloc) void {
            if (self.root_cap == exact_cap) return;
            realloc_internal(self, exact_cap, alloc, .ERRORS_ARE_UNREACHABLE);
        }
        pub fn grow_capacity_if_needed_might_error(self: *List, need_capacity: IDX, growth: Growth, alloc: PassedAlloc) AllocErr!void {
            if (self.root_cap < need_capacity) {
                const adjusted_need_capacity = growth.calc(need_capacity);
                return realloc_internal(self, adjusted_need_capacity, alloc, .RETURN_ERRORS);
            }
        }
        pub fn grow_capacity_if_needed_for_n_more_elems_might_error(self: *List, count: IDX, growth: Growth, alloc: PassedAlloc) AllocErr!void {
            const need_cap = self.data_len + count;
            return self.grow_capacity_if_needed_might_error(need_cap, growth, alloc);
        }
        pub fn shrink_capacity_to_at_most_might_error(self: *List, new_max_cap: IDX, alloc: PassedAlloc) AllocErr!void {
            if (self.root_cap > new_max_cap) {
                return realloc_internal(self, new_max_cap, alloc, .RETURN_ERRORS);
            }
        }
        pub fn shrink_capacity_reserve_at_most_n_free_space_might_error(self: *List, at_most_n_free_space: IDX, alloc: PassedAlloc) AllocErr!void {
            const curr_free_space = self.root_cap - self.data_len;
            if (curr_free_space > at_most_n_free_space) {
                const new_cap = self.data_len + at_most_n_free_space;
                return realloc_internal(self, new_cap, alloc, .RETURN_ERRORS);
            }
        }
        pub fn resize_capacity_exact_might_error(self: *List, exact_cap: IDX, alloc: PassedAlloc) AllocErr!void {
            if (self.root_cap == exact_cap) return;
            return realloc_internal(self, exact_cap, alloc, .RETURN_ERRORS);
        }
        inline fn free_allocated_root(alloc: Alloc, root_ptr: RootPtr, cap: IDX, alloc_fn: PassedAlloc) void {
            if (comptime IS_GAP) {
                const base = header_base_ptr_impl(root_ptr);
                const total = total_allocation_units(cap);
                switch (comptime FIELD_LAYOUT) {
                    .WHOLE_STRUCTS => alloc.free_types(ELEM, base, total, alloc_fn),
                    .SPLIT_FIELDS => {
                        const A = comptime PowerOf2.align_of_type(ELEM);
                        alloc.free_bytes_with_align(A, base, total, alloc_fn);
                    },
                    .PACKED_BITS => alloc.free_types(BACKING_INT, base, total, alloc_fn),
                }
                return;
            }
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    alloc.free_types(ELEM, root_ptr, @intCast(cap), alloc_fn);
                },
                .SPLIT_FIELDS => {
                    const A = comptime PowerOf2.align_of_type(ELEM);
                    const byte_cap = end_stride() * cap;
                    alloc.free_bytes_with_align(A, root_ptr, @intCast(byte_cap), alloc_fn);
                },
                .PACKED_BITS => {
                    const blocks = packed_blocks_for_elems(cap);
                    alloc.free_types(BACKING_INT, root_ptr, @intCast(blocks), alloc_fn);
                },
            }
        }
        fn free_internal(self: *List, alloc_fn: PassedAlloc) void {
            if (comptime IS_GAP) {
                const base = header_base_ptr_impl(self.root_ptr);
                const total = total_allocation_units(self.root_cap);
                switch (comptime FIELD_LAYOUT) {
                    .WHOLE_STRUCTS => self.alloc.free_types(ELEM, base, total, alloc_fn),
                    .SPLIT_FIELDS => {
                        const A = comptime PowerOf2.align_of_type(ELEM);
                        self.alloc.free_bytes_with_align(A, base, total, alloc_fn);
                    },
                    .PACKED_BITS => self.alloc.free_types(BACKING_INT, base, total, alloc_fn),
                }
                self.root_ptr = undefined;
                self.data_len = 0;
                self.root_cap = 0;
                return;
            }
            switch (comptime FIELD_LAYOUT) {
                .WHOLE_STRUCTS => {
                    self.alloc.free_types(ELEM, self.root_ptr, @intCast(self.root_cap), alloc_fn);
                    self.root_ptr = undefined;
                    self.data_len = 0;
                    self.root_cap = 0;
                },
                .SPLIT_FIELDS => {
                    const A = comptime PowerOf2.align_of_type(ELEM);
                    const byte_cap = end_stride() * self.root_cap;
                    self.alloc.free_bytes_with_align(A, self.root_ptr, @intCast(byte_cap), alloc_fn);
                    self.root_ptr = undefined;
                    self.data_len = 0;
                    self.root_cap = 0;
                },
                .PACKED_BITS => {
                    const blocks = packed_blocks_for_elems(self.root_cap);
                    self.alloc.free_types(BACKING_INT, self.root_ptr, @intCast(blocks), alloc_fn);
                    self.root_ptr = undefined;
                    self.data_len = 0;
                    self.root_cap = 0;
                },
            }
            if (comptime HAS_ROOT_OFFSET) self.root_offset = 0;
        }
        pub fn free(self: *List, alloc: PassedAlloc) void {
            assert_owned_allocated(@src());
            assert_with_reason(self.root_cap > 0, @src(), "cannot free zero-capacity memory", .{});
            free_internal(self, alloc);
        }
        pub fn free_if_non_zero(self: *List, alloc: PassedAlloc) void {
            assert_owned_allocated(@src());
            if (self.root_cap > 0) {
                free_internal(self, alloc);
            }
        }
        pub fn free_if_owned(self: *List, alloc: PassedAlloc) void {
            if (comptime IS_ALLOCATED) {
                assert_with_reason(self.root_cap > 0, @src(), "cannot free zero-capacity memory", .{});
                free_internal(self, alloc);
            }
        }
        pub fn free_if_owned_and_non_zero(self: *List, alloc: PassedAlloc) void {
            if (comptime IS_ALLOCATED) {
                if (self.root_cap > 0) {
                    free_internal(self, alloc);
                }
            }
        }
        //*********
        // COPY TO
        //*********
        pub fn copy_self_range_to_dest_range(self: List, self_start: IDX, self_end_exclusive: IDX, dest_: anytype, dest_start_: anytype) void {
            assert_valid_range(self, self_start, self_end_exclusive, @src());
            if (comptime @sizeOf(ELEM) == 0) return;
            var remaining_count: IDX = self_end_exclusive - self_start;
            if (remaining_count == 0) return;
            const dest = coerce_anytype_to_list_or_list_ptr_with_same_elem_type(dest_);
            const DEST = Type.child_type_or_type(@TypeOf(dest));
            const dest_val: DEST = if (comptime @typeInfo(@TypeOf(dest)) == .pointer) dest.* else dest;
            DEST.IMPL.assert_mutable(@src());
            const DEST_IDX = DEST.LIST_DEF.IDX;
            const dest_start = num_cast(dest_start_, DEST_IDX);
            DEST.IMPL.assert_idx_plus_count_less_equal_len(dest_val, @intCast(dest_start), @intCast(remaining_count), @src());
            const dest_end_exclusive: DEST_IDX = dest_start + num_cast(remaining_count, DEST_IDX);
            DEST.IMPL.assert_valid_idx_or_len(dest_val, @intCast(dest_end_exclusive), @src());
            const same_mapping = list_same_mapping(self, dest);
            const same_storage = list_same_storage(self, dest);
            if (same_mapping) {
                const dest_off: DEST_IDX = if (comptime DEST.IMPL.IS_REFERENCE) dest_val.slice_offset else 0;
                const src_global = self_start + get_slice_offset(self);
                const dst_global: DEST_IDX = dest_start + dest_off;
                const src_end = src_global + remaining_count;
                const dst_end = dst_global + @as(DEST_IDX, @intCast(remaining_count));
                const aliases = src_global < dst_end and dst_global < src_end;
                if (aliases) {
                    var root_dest = dest_val;
                    if (comptime DEST.IMPL.IS_REFERENCE) {
                        root_dest.slice_offset = 0;
                        root_dest.data_len = root_dest.root_cap;
                    }
                    DEST.IMPL.move_block_overwrite_internal(root_dest, @intCast(src_global), @intCast(src_end), @intCast(dst_global));
                    return;
                }
            } else if (same_storage) {
                assert_with_reason(false, @src(), "copy aliases shared storage with incompatible layouts/mappings; make an explicit snapshot first", .{});
                return;
            }
            if (comptime (FIELD_LAYOUT == .WHOLE_STRUCTS or FIELD_LAYOUT == .SPLIT_FIELDS) and FIELD_LAYOUT == DEST.LIST_DEF.FIELD_LAYOUT) {
                var read_idx = self_start;
                var write_idx = dest_start;
                while (remaining_count > 0) {
                    const src_run = contiguous_indexes_after_index_inclusive(self, read_idx);
                    const dst_run: DEST_IDX = DEST.IMPL.contiguous_indexes_after_index_inclusive(dest_val, write_idx);
                    const copy_len = @min(remaining_count, @min(src_run, @as(IDX, @intCast(dst_run))));
                    switch (comptime FIELD_LAYOUT) {
                        .WHOLE_STRUCTS => {
                            const src: [*]const ELEM = @ptrCast(self.get_ptr_const(read_idx));
                            const dst: [*]ELEM = @ptrCast(dest.get_ptr(write_idx));
                            @memcpy(dst[0..copy_len], src[0..copy_len]);
                        },
                        .SPLIT_FIELDS => {
                            inline for (0..NUM_FIELDS) |fidx| {
                                const src_field: Field = @fromBackingInt(@intCast(fidx));
                                const dst_field: DEST.Field = @fromBackingInt(@intCast(fidx));
                                const T = FieldTypeFidx(fidx);
                                const src: [*]const T = @ptrCast(self.get_field_ptr_const(src_field, read_idx));
                                const dst: [*]T = @ptrCast(dest.get_field_ptr(dst_field, write_idx));
                                @memcpy(dst[0..copy_len], src[0..copy_len]);
                            }
                        },
                        .PACKED_BITS => unreachable,
                    }
                    read_idx += copy_len;
                    write_idx += @intCast(copy_len);
                    remaining_count -= copy_len;
                }
                return;
            }
            var read_idx = self_start;
            var write_idx = dest_start;
            while (remaining_count > 0) {
                dest.set(write_idx, self.get(read_idx));
                read_idx += 1;
                write_idx += 1;
                remaining_count -= 1;
            }
        }
        pub fn copy_self_range_to_dest_start(self: List, self_start: IDX, self_end_exclusive: IDX, dest_: anytype) void {
            const dest = coerce_anytype_to_list_or_list_ptr_with_same_elem_type(dest_);
            self.copy_self_range_to_dest_range(self_start, self_end_exclusive, dest, 0);
        }
        pub fn copy_self_range_to_dest_end(self: List, self_start: IDX, self_end_exclusive: IDX, dest_: anytype) void {
            const dest = coerce_anytype_to_list_or_list_ptr_with_same_elem_type(dest_);
            assert_valid_range(self, self_start, self_end_exclusive, @src());
            const count = num_cast(self_end_exclusive - self_start, @TypeOf(dest.data_len));
            Type.child_type_or_type(@TypeOf(dest)).IMPL.assert_count_less_equal_len(list_value_or_ptr_deref(dest), count, @src());
            self.copy_self_range_to_dest_range(self_start, self_end_exclusive, dest, dest.data_len - count);
        }
        pub fn copy_self_start_to_dest_range(self: List, count: IDX, dest_: anytype, dest_start: anytype) void {
            const dest = coerce_anytype_to_list_or_list_ptr_with_same_elem_type(dest_);
            self.copy_self_range_to_dest_range(0, count, dest, dest_start);
        }
        pub fn copy_self_start_to_dest_start(self: List, count: IDX, dest_: anytype) void {
            const dest = coerce_anytype_to_list_or_list_ptr_with_same_elem_type(dest_);
            self.copy_self_range_to_dest_range(0, count, dest, 0);
        }
        pub fn copy_self_start_to_dest_end(self: List, count: IDX, dest_: anytype) void {
            const dest = coerce_anytype_to_list_or_list_ptr_with_same_elem_type(dest_);
            const cast_count = num_cast(count, @TypeOf(dest.data_len));
            Type.child_type_or_type(@TypeOf(dest)).IMPL.assert_count_less_equal_len(list_value_or_ptr_deref(dest), cast_count, @src());
            self.copy_self_range_to_dest_range(0, count, dest, dest.data_len - cast_count);
        }
        pub fn copy_self_end_to_dest_range(self: List, count: IDX, dest_: anytype, dest_start: anytype) void {
            const dest = coerce_anytype_to_list_or_list_ptr_with_same_elem_type(dest_);
            assert_count_less_equal_len(self, count, @src());
            self.copy_self_range_to_dest_range(self.data_len - count, self.data_len, dest, dest_start);
        }
        pub fn copy_self_end_to_dest_start(self: List, count: IDX, dest_: anytype) void {
            const dest = coerce_anytype_to_list_or_list_ptr_with_same_elem_type(dest_);
            assert_count_less_equal_len(self, count, @src());
            self.copy_self_range_to_dest_range(self.data_len - count, self.data_len, dest, 0);
        }
        pub fn copy_self_end_to_dest_end(self: List, count: IDX, dest_: anytype) void {
            const dest = coerce_anytype_to_list_or_list_ptr_with_same_elem_type(dest_);
            const cast_count = num_cast(count, @TypeOf(dest.data_len));
            Type.child_type_or_type(@TypeOf(dest)).IMPL.assert_count_less_equal_len(list_value_or_ptr_deref(dest), cast_count, @src());
            assert_count_less_equal_len(self, count, @src());
            self.copy_self_range_to_dest_range(self.data_len - count, self.data_len, dest, dest.data_len - cast_count);
        }
        pub fn copy_entire_self_to_dest_range(self: List, dest_: anytype, dest_start: anytype) void {
            const dest = coerce_anytype_to_list_or_list_ptr_with_same_elem_type(dest_);
            self.copy_self_range_to_dest_range(0, self.data_len, dest, dest_start);
        }
        pub fn copy_entire_self_to_dest_start(self: List, dest_: anytype) void {
            const dest = coerce_anytype_to_list_or_list_ptr_with_same_elem_type(dest_);
            self.copy_self_range_to_dest_range(0, self.data_len, dest, 0);
        }
        pub fn copy_entire_self_to_dest_end(self: List, dest_: anytype) void {
            const dest = coerce_anytype_to_list_or_list_ptr_with_same_elem_type(dest_);
            const cast_len = num_cast(self.data_len, @TypeOf(dest.data_len));
            Type.child_type_or_type(@TypeOf(dest)).IMPL.assert_count_less_equal_len(list_value_or_ptr_deref(dest), cast_len, @src());
            self.copy_self_range_to_dest_range(0, self.data_len, dest, dest.data_len - cast_len);
        }
        //************s
        // APPEND ONE
        //************
        fn append_idxs_internal(self: *List, n: IDX, comptime ALLOC: AllocMode, alloc: PassedAlloc, comptime GROWTH_MODE: GrowthMode, growth: Growth) IDX {
            switch (ALLOC) {
                .ASSUME_CAP => {
                    assert_with_reason(self.data_len + n <= self.root_cap, @src(), "appending {d} slots would exceed capacity, len = {d}, cap = {d}", .{ n, self.data_len, self.root_cap });
                },
                .REALLOC => {
                    self.grow_capacity_if_needed_for_n_more_elems(n, if (GROWTH_MODE == .CUSTOM_GROWTH) growth else Growth.GROW_BY_25_PERCENT, alloc);
                },
            }
            if (comptime IS_GAP) {
                assert_gap_structural_owner();
                gap_move_to(self, self.data_len);
            }
            const first_idx = self.data_len;
            self.data_len += n;
            if (comptime IS_GAP) {
                const h = hdr(self.*);
                h.gap_start += n;
                h.total_len += n;
            }
            return first_idx;
        }
        fn append_one_slot_internal(self: *List, comptime ALLOC: AllocMode, alloc: PassedAlloc, comptime GROWTH_MODE: GrowthMode, growth: Growth, comptime RETURN: ReturnMode) RETURN.RetType(ElemPtr, IDX) {
            assert_gap_structural_owner();
            var first_new_idx: IDX = undefined;
            if (comptime IS_REFERENCE) {
                first_new_idx = self.data_len;
                self.incr_slice_end(1);
            } else {
                first_new_idx = append_idxs_internal(self, 1, ALLOC, alloc, GROWTH_MODE, growth);
                switch (comptime INDEX_LAYOUT) {
                    .SERIAL_INDEXES, .RING_BUFFER, .GAP_BUFFER => {},
                }
            }
            return RETURN.ret_val(ElemPtr, IDX, if (comptime RETURN.returns_ptr()) self.get_ptr(first_new_idx) else undefined, first_new_idx);
        }
        pub inline fn append_one_slot_assume_cap_get_ptr(self: *List) ElemPtr {
            return append_one_slot_internal(self, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn append_one_slot_with_growth_get_ptr(self: *List, growth: Growth, alloc: PassedAlloc) ElemPtr {
            return append_one_slot_internal(self, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn append_one_slot_get_ptr(self: *List, alloc: PassedAlloc) ElemPtr {
            return append_one_slot_internal(self, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn append_one_slot_assume_cap_get_ptr_idx(self: *List) struct { ElemPtr, IDX } {
            return append_one_slot_internal(self, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_PTR_OR_SLICE_IDX);
        }
        pub inline fn append_one_slot_with_growth_get_ptr_idx(self: *List, growth: Growth, alloc: PassedAlloc) struct { ElemPtr, IDX } {
            return append_one_slot_internal(self, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_PTR_OR_SLICE_IDX);
        }
        pub inline fn append_one_slot_get_ptr_idx(self: *List, alloc: PassedAlloc) struct { ElemPtr, IDX } {
            return append_one_slot_internal(self, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_PTR_OR_SLICE_IDX);
        }
        pub inline fn append_one_slot_assume_cap_get_idx(self: *List) IDX {
            return append_one_slot_internal(self, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_IDX);
        }
        pub inline fn append_one_slot_with_growth_get_idx(self: *List, growth: Growth, alloc: PassedAlloc) IDX {
            return append_one_slot_internal(self, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_IDX);
        }
        pub inline fn append_one_slot_get_idx(self: *List, alloc: PassedAlloc) IDX {
            return append_one_slot_internal(self, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_IDX);
        }
        pub inline fn append_one_slot_assume_cap(self: *List) void {
            return append_one_slot_internal(self, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_VOID);
        }
        pub inline fn append_one_slot_with_growth(self: *List, growth: Growth, alloc: PassedAlloc) void {
            return append_one_slot_internal(self, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_VOID);
        }
        pub inline fn append_one_slot(self: *List, alloc: PassedAlloc) void {
            return append_one_slot_internal(self, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_VOID);
        }
        pub fn append_one_assume_cap_get_ptr(self: *List, val: ELEM) ElemPtr {
            const elem_ptr = append_one_slot_internal(self, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_PTR_OR_SLICE);
            assign_val_to_elem_ptr(elem_ptr, val);
            return elem_ptr;
        }
        pub fn append_one_with_growth_get_ptr(self: *List, val: ELEM, growth: Growth, alloc: PassedAlloc) ElemPtr {
            const elem_ptr = append_one_slot_internal(self, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_PTR_OR_SLICE);
            assign_val_to_elem_ptr(elem_ptr, val);
            return elem_ptr;
        }
        pub fn append_one_get_ptr(self: *List, val: ELEM, alloc: PassedAlloc) ElemPtr {
            const elem_ptr = append_one_slot_internal(self, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_PTR_OR_SLICE);
            assign_val_to_elem_ptr(elem_ptr, val);
            return elem_ptr;
        }
        pub fn append_one_assume_cap_get_ptr_idx(self: *List, val: ELEM) struct { ElemPtr, IDX } {
            const elem_ptr, const slot_idx = append_one_slot_internal(self, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_PTR_OR_SLICE_IDX);
            assign_val_to_elem_ptr(elem_ptr, val);
            return .{ elem_ptr, slot_idx };
        }
        pub fn append_one_with_growth_get_ptr_idx(self: *List, val: ELEM, growth: Growth, alloc: PassedAlloc) struct { ElemPtr, IDX } {
            const elem_ptr, const slot_idx = append_one_slot_internal(self, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_PTR_OR_SLICE_IDX);
            assign_val_to_elem_ptr(elem_ptr, val);
            return .{ elem_ptr, slot_idx };
        }
        pub fn append_one_get_ptr_idx(self: *List, val: ELEM, alloc: PassedAlloc) struct { ElemPtr, IDX } {
            const elem_ptr, const slot_idx = append_one_slot_internal(self, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_PTR_OR_SLICE_IDX);
            assign_val_to_elem_ptr(elem_ptr, val);
            return .{ elem_ptr, slot_idx };
        }
        pub fn append_one_assume_cap_get_idx(self: *List, val: ELEM) IDX {
            const slot_idx = append_one_slot_internal(self, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_IDX);
            set_true_idx(self.*, true_idx(self.*, slot_idx), val);
            return slot_idx;
        }
        pub fn append_one_with_growth_get_idx(self: *List, val: ELEM, growth: Growth, alloc: PassedAlloc) IDX {
            const slot_idx = append_one_slot_internal(self, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_IDX);
            set_true_idx(self.*, true_idx(self.*, slot_idx), val);
            return slot_idx;
        }
        pub fn append_one_get_idx(self: *List, val: ELEM, alloc: PassedAlloc) IDX {
            const slot_idx = append_one_slot_internal(self, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_IDX);
            set_true_idx(self.*, true_idx(self.*, slot_idx), val);
            return slot_idx;
        }
        pub fn append_one_assume_cap(self: *List, val: ELEM) void {
            const slot_idx = append_one_slot_internal(self, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_IDX);
            set_true_idx(self.*, true_idx(self.*, slot_idx), val);
        }
        pub fn append_one_with_growth(self: *List, val: ELEM, growth: Growth, alloc: PassedAlloc) void {
            const slot_idx = append_one_slot_internal(self, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_IDX);
            set_true_idx(self.*, true_idx(self.*, slot_idx), val);
        }
        pub fn append_one(self: *List, val: ELEM, alloc: PassedAlloc) void {
            const slot_idx = append_one_slot_internal(self, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_IDX);
            set_true_idx(self.*, true_idx(self.*, slot_idx), val);
        }
        //*************
        // APPEND MANY
        //*************
        fn append_many_slots_internal(self: *List, count: IDX, comptime ALLOC: AllocMode, alloc: PassedAlloc, comptime GROWTH_MODE: GrowthMode, growth: Growth, comptime RETURN: ReturnMode) RETURN.RetType(Slice, IDX) {
            assert_gap_structural_owner();
            var first_new_idx: IDX = undefined;
            if (comptime IS_REFERENCE) {
                first_new_idx = self.data_len;
                self.incr_slice_end(count);
            } else {
                first_new_idx = append_idxs_internal(self, count, ALLOC, alloc, GROWTH_MODE, growth);
                switch (comptime INDEX_LAYOUT) {
                    .SERIAL_INDEXES, .RING_BUFFER, .GAP_BUFFER => {},
                }
            }
            return RETURN.ret_val(Slice, IDX, if (comptime RETURN.returns_ptr()) self.slice(first_new_idx, self.data_len) else undefined, first_new_idx);
        }
        pub inline fn append_many_slots_assume_cap_get_slice(self: *List, count: IDX) Slice {
            return append_many_slots_internal(self, count, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn append_many_slots_with_growth_get_slice(self: *List, count: IDX, growth: Growth, alloc: PassedAlloc) Slice {
            return append_many_slots_internal(self, count, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn append_many_slots_get_slice(self: *List, count: IDX, alloc: PassedAlloc) Slice {
            return append_many_slots_internal(self, count, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn append_many_slots_assume_cap_get_slice_idx(self: *List, count: IDX) struct { Slice, IDX } {
            return append_many_slots_internal(self, count, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_PTR_OR_SLICE_IDX);
        }
        pub inline fn append_many_slots_with_growth_get_slice_idx(self: *List, count: IDX, growth: Growth, alloc: PassedAlloc) struct { Slice, IDX } {
            return append_many_slots_internal(self, count, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_PTR_OR_SLICE_IDX);
        }
        pub inline fn append_many_slots_get_slice_idx(self: *List, count: IDX, alloc: PassedAlloc) struct { Slice, IDX } {
            return append_many_slots_internal(self, count, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_PTR_OR_SLICE_IDX);
        }
        pub inline fn append_many_slots_assume_cap_get_idx(self: *List, count: IDX) IDX {
            return append_many_slots_internal(self, count, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_IDX);
        }
        pub inline fn append_many_slots_with_growth_get_idx(self: *List, count: IDX, growth: Growth, alloc: PassedAlloc) IDX {
            return append_many_slots_internal(self, count, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_IDX);
        }
        pub inline fn append_many_slots_get_idx(self: *List, count: IDX, alloc: PassedAlloc) IDX {
            return append_many_slots_internal(self, count, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_IDX);
        }
        pub inline fn append_many_slots_assume_cap(self: *List, count: IDX) void {
            return append_many_slots_internal(self, count, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_VOID);
        }
        pub inline fn append_many_slots_with_growth(self: *List, count: IDX, growth: Growth, alloc: PassedAlloc) void {
            return append_many_slots_internal(self, count, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_VOID);
        }
        pub inline fn append_many_slots(self: *List, count: IDX, alloc: PassedAlloc) void {
            return append_many_slots_internal(self, count, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_VOID);
        }
        fn append_many_internal(self: *List, vals_: anytype, comptime ALLOC: AllocMode, alloc: PassedAlloc, comptime GROWTH_MODE: GrowthMode, growth: Growth, comptime RETURN: ReturnMode) RETURN.RetType(Slice, IDX) {
            const vals = coerce_anytype_to_list_or_list_ptr_with_same_elem_type(vals_);
            const vals_len = vals.get_len();
            if (vals_len > 0) assert_gap_no_storage_alias(self, vals, @src());
            if (comptime ALLOC == .REALLOC and Assert.SHOULD_ASSERT) {
                if (list_memory_overlaps(self, vals)) {
                    assert_count_less_equal_data_unused_space_for_overlapping_copy(self.*, @intCast(vals_len), @src());
                }
            }
            const appended_slice, const first_new_idx = append_many_slots_internal(self, @intCast(vals_len), ALLOC, alloc, GROWTH_MODE, growth, .RETURN_PTR_OR_SLICE_IDX);
            vals.copy_entire_self_to_dest_start(appended_slice);
            return RETURN.ret_val(Slice, IDX, if (comptime RETURN.returns_ptr()) appended_slice else undefined, first_new_idx);
        }
        pub inline fn append_many_assume_cap_get_slice(self: *List, vals_: anytype) Slice {
            return append_many_internal(self, vals_, .ASSUME_CAP, NilPassedAlloc, .CUSTOM_GROWTH, .GROW_EXACT_NEEDED, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn append_many_with_growth_get_slice(self: *List, vals_: anytype, growth: Growth, alloc: PassedAlloc) Slice {
            return append_many_internal(self, vals_, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn append_many_get_slice(self: *List, vals_: anytype, alloc: PassedAlloc) Slice {
            return append_many_internal(self, vals_, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn append_many_assume_cap_get_ptr_idx(self: *List, vals_: anytype) struct { Slice, IDX } {
            return append_many_internal(self, vals_, .ASSUME_CAP, NilPassedAlloc, .CUSTOM_GROWTH, .GROW_EXACT_NEEDED, .RETURN_PTR_OR_SLICE_IDX);
        }
        pub inline fn append_many_with_growth_get_ptr_idx(self: *List, vals_: anytype, growth: Growth, alloc: PassedAlloc) struct { Slice, IDX } {
            return append_many_internal(self, vals_, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_PTR_OR_SLICE_IDX);
        }
        pub inline fn append_many_get_ptr_idx(self: *List, vals_: anytype, alloc: PassedAlloc) struct { Slice, IDX } {
            return append_many_internal(self, vals_, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_PTR_OR_SLICE_IDX);
        }
        pub inline fn append_many_assume_cap_get_idx(self: *List, vals_: anytype) IDX {
            return append_many_internal(self, vals_, .ASSUME_CAP, NilPassedAlloc, .CUSTOM_GROWTH, .GROW_EXACT_NEEDED, .RETURN_IDX);
        }
        pub inline fn append_many_with_growth_get_idx(self: *List, vals_: anytype, growth: Growth, alloc: PassedAlloc) IDX {
            return append_many_internal(self, vals_, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_IDX);
        }
        pub inline fn append_many_get_idx(self: *List, vals_: anytype, alloc: PassedAlloc) IDX {
            return append_many_internal(self, vals_, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_IDX);
        }
        pub inline fn append_many_assume_cap(self: *List, vals_: anytype) void {
            return append_many_internal(self, vals_, .ASSUME_CAP, NilPassedAlloc, .CUSTOM_GROWTH, .GROW_EXACT_NEEDED, .RETURN_VOID);
        }
        pub inline fn append_many_with_growth(self: *List, vals_: anytype, growth: Growth, alloc: PassedAlloc) void {
            return append_many_internal(self, vals_, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_VOID);
        }
        pub inline fn append_many(self: *List, vals_: anytype, alloc: PassedAlloc) void {
            return append_many_internal(self, vals_, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_VOID);
        }

        //*************
        // PREPEND ONE
        //*************
        fn prepend_one_slot_internal(self: *List, comptime ALLOC: AllocMode, alloc: PassedAlloc, comptime GROWTH_MODE: GrowthMode, growth: Growth, comptime RETURN: ReturnMode) RETURN.RetType(ElemPtr, IDX) {
            assert_gap_structural_owner();
            if (comptime IS_REFERENCE) {
                self.decr_slice_start(1);
            } else if (comptime INDEX_LAYOUT == .RING_BUFFER) {
                switch (ALLOC) {
                    .ASSUME_CAP => {
                        assert_with_reason(self.data_len + 1 <= self.root_cap, @src(), "prepending 1 slot would exceed capacity, len = {d}, cap = {d}", .{ self.data_len, self.root_cap });
                    },
                    .REALLOC => {
                        self.grow_capacity_if_needed_for_n_more_elems(1, if (GROWTH_MODE == .CUSTOM_GROWTH) growth else Growth.GROW_BY_25_PERCENT, alloc);
                    },
                }
                assert_with_reason(self.root_cap > 0, @src(), "cannot prepend to a zero-capacity ring buffer", .{});
                move_root_offset_backward(self, 1);
                self.data_len += 1;
            } else if (comptime INDEX_LAYOUT == .GAP_BUFFER) {
                switch (ALLOC) {
                    .ASSUME_CAP => {
                        assert_with_reason(self.data_len + 1 <= self.root_cap, @src(), "prepending 1 slot would exceed capacity, len = {d}, cap = {d}", .{ self.data_len, self.root_cap });
                    },
                    .REALLOC => {
                        self.grow_capacity_if_needed_for_n_more_elems(1, if (GROWTH_MODE == .CUSTOM_GROWTH) growth else Growth.GROW_BY_25_PERCENT, alloc);
                    },
                }
                _ = gap_insert_slot(self, 0);
            } else {
                const first_appended_idx = append_idxs_internal(self, 1, ALLOC, alloc, GROWTH_MODE, growth);
                switch (comptime INDEX_LAYOUT) {
                    .SERIAL_INDEXES => {
                        self.move_block_right_overwrite(0, first_appended_idx, 1);
                    },
                    .RING_BUFFER, .GAP_BUFFER => unreachable,
                }
            }
            return RETURN.ret_val(ElemPtr, IDX, if (comptime RETURN.returns_ptr()) self.get_ptr(0) else undefined, 0);
        }
        pub inline fn prepend_one_slot_assume_cap_get_ptr(self: *List) ElemPtr {
            return prepend_one_slot_internal(self, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn prepend_one_slot_with_growth_get_ptr(self: *List, growth: Growth, alloc: PassedAlloc) ElemPtr {
            return prepend_one_slot_internal(self, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn prepend_one_slot_get_ptr(self: *List, alloc: PassedAlloc) ElemPtr {
            return prepend_one_slot_internal(self, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn prepend_one_slot_assume_cap(self: *List) void {
            return prepend_one_slot_internal(self, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_VOID);
        }
        pub inline fn prepend_one_slot_with_growth(self: *List, growth: Growth, alloc: PassedAlloc) void {
            return prepend_one_slot_internal(self, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_VOID);
        }
        pub inline fn prepend_one_slot(self: *List, alloc: PassedAlloc) void {
            return prepend_one_slot_internal(self, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_VOID);
        }
        pub fn prepend_one_assume_cap_get_ptr(self: *List, val: ELEM) ElemPtr {
            const elem_ptr = prepend_one_slot_internal(self, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_PTR_OR_SLICE);
            assign_val_to_elem_ptr(elem_ptr, val);
            return elem_ptr;
        }
        pub fn prepend_one_with_growth_get_ptr(self: *List, val: ELEM, growth: Growth, alloc: PassedAlloc) ElemPtr {
            const elem_ptr = prepend_one_slot_internal(self, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_PTR_OR_SLICE);
            assign_val_to_elem_ptr(elem_ptr, val);
            return elem_ptr;
        }
        pub fn prepend_one_get_ptr(self: *List, val: ELEM, alloc: PassedAlloc) ElemPtr {
            const elem_ptr = prepend_one_slot_internal(self, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_PTR_OR_SLICE);
            assign_val_to_elem_ptr(elem_ptr, val);
            return elem_ptr;
        }
        pub fn prepend_one_assume_cap(self: *List, val: ELEM) void {
            prepend_one_slot_internal(self, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_VOID);
            set_true_idx(self.*, true_idx(self.*, 0), val);
        }
        pub fn prepend_one_with_growth(self: *List, val: ELEM, growth: Growth, alloc: PassedAlloc) void {
            prepend_one_slot_internal(self, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_VOID);
            set_true_idx(self.*, true_idx(self.*, 0), val);
        }
        pub fn prepend_one(self: *List, val: ELEM, alloc: PassedAlloc) void {
            prepend_one_slot_internal(self, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_VOID);
            set_true_idx(self.*, true_idx(self.*, 0), val);
        }
        //**************
        // PREPEND MANY
        //**************
        fn prepend_many_slots_internal(self: *List, count: IDX, comptime ALLOC: AllocMode, alloc: PassedAlloc, comptime GROWTH_MODE: GrowthMode, growth: Growth, comptime RETURN: ReturnMode) RETURN.RetType(Slice, IDX) {
            assert_gap_structural_owner();
            if (count > 0) {
                if (comptime IS_REFERENCE) {
                    insert_many_slots_internal(self, 0, count, ALLOC, alloc, GROWTH_MODE, growth, RETURN);
                } else if (comptime INDEX_LAYOUT == .RING_BUFFER) {
                    switch (ALLOC) {
                        .ASSUME_CAP => {
                            assert_with_reason(self.data_len + count <= self.root_cap, @src(), "prepending {d} slots would exceed capacity, len = {d}, cap = {d}", .{ count, self.data_len, self.root_cap });
                        },
                        .REALLOC => {
                            self.grow_capacity_if_needed_for_n_more_elems(count, if (GROWTH_MODE == .CUSTOM_GROWTH) growth else Growth.GROW_BY_25_PERCENT, alloc);
                        },
                    }
                    assert_with_reason(self.root_cap > 0, @src(), "cannot prepend to a zero-capacity ring buffer", .{});
                    move_root_offset_backward(self, count);
                    self.data_len += count;
                } else if (comptime INDEX_LAYOUT == .GAP_BUFFER) {
                    switch (ALLOC) {
                        .ASSUME_CAP => {
                            assert_with_reason(self.data_len + count <= self.root_cap, @src(), "prepending {d} slots would exceed capacity, len = {d}, cap = {d}", .{ count, self.data_len, self.root_cap });
                        },
                        .REALLOC => {
                            self.grow_capacity_if_needed_for_n_more_elems(count, if (GROWTH_MODE == .CUSTOM_GROWTH) growth else Growth.GROW_BY_25_PERCENT, alloc);
                        },
                    }
                    _ = gap_bulk_insert(self, 0, count);
                } else {
                    const first_appended_idx = append_idxs_internal(self, count, ALLOC, alloc, GROWTH_MODE, growth);
                    switch (comptime INDEX_LAYOUT) {
                        .SERIAL_INDEXES => {
                            self.move_block_right_overwrite(0, first_appended_idx, count);
                        },
                        .RING_BUFFER, .GAP_BUFFER => unreachable,
                    }
                }
            }
            return RETURN.ret_val(Slice, IDX, if (comptime RETURN.returns_ptr()) self.slice(0, count) else undefined, 0);
        }
        pub inline fn prepend_many_slots_assume_cap_get_slice(self: *List, count: IDX) Slice {
            return prepend_many_slots_internal(self, count, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn prepend_many_slots_with_growth_get_slice(self: *List, count: IDX, growth: Growth, alloc: PassedAlloc) Slice {
            return prepend_many_slots_internal(self, count, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn prepend_many_slots_get_slice(self: *List, count: IDX, alloc: PassedAlloc) Slice {
            return prepend_many_slots_internal(self, count, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn prepend_many_slots_assume_cap(self: *List, count: IDX) void {
            return prepend_many_slots_internal(self, count, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_VOID);
        }
        pub inline fn prepend_many_slots_with_growth(self: *List, count: IDX, growth: Growth, alloc: PassedAlloc) void {
            return prepend_many_slots_internal(self, count, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_VOID);
        }
        pub inline fn prepend_many_slots(self: *List, count: IDX, alloc: PassedAlloc) void {
            return prepend_many_slots_internal(self, count, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_VOID);
        }
        fn prepend_many_internal(self: *List, vals_: anytype, comptime ALLOC: AllocMode, alloc: PassedAlloc, comptime GROWTH_MODE: GrowthMode, growth: Growth, comptime RETURN: ReturnMode) RETURN.RetType(Slice, IDX) {
            const vals = coerce_anytype_to_list_or_list_ptr_with_same_elem_type(vals_);
            const vals_len = vals.get_len();
            if (vals_len > 0) assert_gap_no_storage_alias(self, vals, @src());
            if (comptime ALLOC == .REALLOC and Assert.SHOULD_ASSERT) {
                if (list_memory_overlaps(self, vals)) {
                    assert_count_less_equal_data_unused_space_for_overlapping_copy(self.*, @intCast(vals_len), @src());
                }
            }
            const prepended_slice = prepend_many_slots_internal(self, @intCast(vals_len), ALLOC, alloc, GROWTH_MODE, growth, .RETURN_PTR_OR_SLICE);
            vals.copy_entire_self_to_dest_start(prepended_slice);
            return RETURN.ret_val(Slice, IDX, if (comptime RETURN.returns_ptr()) prepended_slice else undefined, 0);
        }
        pub inline fn prepend_many_assume_cap_get_slice(self: *List, vals_: anytype) Slice {
            return prepend_many_internal(self, vals_, .ASSUME_CAP, NilPassedAlloc, .CUSTOM_GROWTH, .GROW_EXACT_NEEDED, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn prepend_many_with_growth_get_slice(self: *List, vals_: anytype, growth: Growth, alloc: PassedAlloc) Slice {
            return prepend_many_internal(self, vals_, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn prepend_many_get_slice(self: *List, vals_: anytype, alloc: PassedAlloc) Slice {
            return prepend_many_internal(self, vals_, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn prepend_many_assume_cap(self: *List, vals_: anytype) void {
            return prepend_many_internal(self, vals_, .ASSUME_CAP, NilPassedAlloc, .CUSTOM_GROWTH, .GROW_EXACT_NEEDED, .RETURN_VOID);
        }
        pub inline fn prepend_many_with_growth(self: *List, vals_: anytype, growth: Growth, alloc: PassedAlloc) void {
            return prepend_many_internal(self, vals_, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_VOID);
        }
        pub inline fn prepend_many(self: *List, vals_: anytype, alloc: PassedAlloc) void {
            return prepend_many_internal(self, vals_, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_VOID);
        }
        //**************
        // INSERT ONE
        //**************
        fn insert_one_slot_internal(self: *List, idx: IDX, comptime ALLOC: AllocMode, alloc: PassedAlloc, comptime GROWTH_MODE: GrowthMode, growth: Growth, comptime RETURN: ReturnMode) RETURN.RetType(ElemPtr, IDX) {
            assert_gap_structural_owner();
            if (idx == self.data_len) {
                return append_one_slot_internal(self, ALLOC, alloc, GROWTH_MODE, growth, RETURN);
            } else if (IS_OWNED and idx == 0) {
                assert_valid_idx(self.*, idx, @src());
                return prepend_one_slot_internal(self, ALLOC, alloc, GROWTH_MODE, growth, RETURN);
            } else {
                assert_valid_idx(self.*, idx, @src());
                if (comptime INDEX_LAYOUT == .GAP_BUFFER) {
                    switch (ALLOC) {
                        .ASSUME_CAP => {
                            assert_with_reason(self.data_len + 1 <= self.root_cap, @src(), "inserting 1 slot would exceed capacity, len = {d}, cap = {d}", .{ self.data_len, self.root_cap });
                        },
                        .REALLOC => {
                            self.grow_capacity_if_needed_for_n_more_elems(1, if (GROWTH_MODE == .CUSTOM_GROWTH) growth else Growth.GROW_BY_25_PERCENT, alloc);
                        },
                    }
                    _ = gap_insert_slot(self, idx);
                } else {
                    var first_appended_idx: IDX = undefined;
                    if (comptime IS_REFERENCE) {
                        first_appended_idx = self.data_len;
                        self.incr_slice_end(1);
                    } else {
                        first_appended_idx = append_idxs_internal(self, 1, ALLOC, alloc, GROWTH_MODE, growth);
                    }
                    switch (comptime INDEX_LAYOUT) {
                        .SERIAL_INDEXES => self.move_block_right_overwrite(idx, first_appended_idx, idx + 1),
                        .RING_BUFFER => {
                            if (comptime !IS_REFERENCE) {
                                if (idx < first_appended_idx - idx) {
                                    move_root_offset_backward(self, 1);
                                    self.move_block_left_overwrite(1, idx + 1, 0);
                                    return RETURN.ret_val(ElemPtr, IDX, if (comptime RETURN.returns_ptr()) self.get_ptr(idx) else undefined, idx);
                                }
                            }
                            self.move_block_right_overwrite(idx, first_appended_idx, idx + 1);
                        },
                        .GAP_BUFFER => unreachable,
                    }
                }
                return RETURN.ret_val(ElemPtr, IDX, if (comptime RETURN.returns_ptr()) self.get_ptr(idx) else undefined, idx);
            }
        }
        pub inline fn insert_one_slot_assume_cap_get_ptr(self: *List, idx: IDX) ElemPtr {
            return insert_one_slot_internal(self, idx, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn insert_one_slot_with_growth_get_ptr(self: *List, idx: IDX, growth: Growth, alloc: PassedAlloc) ElemPtr {
            return insert_one_slot_internal(self, idx, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn insert_one_slot_get_ptr(self: *List, idx: IDX, alloc: PassedAlloc) ElemPtr {
            return insert_one_slot_internal(self, idx, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn insert_one_slot_assume_cap(self: *List, idx: IDX) void {
            return insert_one_slot_internal(self, idx, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_VOID);
        }
        pub inline fn insert_one_slot_with_growth(self: *List, idx: IDX, growth: Growth, alloc: PassedAlloc) void {
            return insert_one_slot_internal(self, idx, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_VOID);
        }
        pub inline fn insert_one_slot(self: *List, idx: IDX, alloc: PassedAlloc) void {
            return insert_one_slot_internal(self, idx, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_VOID);
        }
        pub fn insert_one_assume_cap_get_ptr(self: *List, idx: IDX, val: ELEM) ElemPtr {
            const elem_ptr = insert_one_slot_internal(self, idx, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_PTR_OR_SLICE);
            assign_val_to_elem_ptr(elem_ptr, val);
            return elem_ptr;
        }
        pub fn insert_one_with_growth_get_ptr(self: *List, idx: IDX, val: ELEM, growth: Growth, alloc: PassedAlloc) ElemPtr {
            const elem_ptr = insert_one_slot_internal(self, idx, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_PTR_OR_SLICE);
            assign_val_to_elem_ptr(elem_ptr, val);
            return elem_ptr;
        }
        pub fn insert_one_get_ptr(self: *List, idx: IDX, val: ELEM, alloc: PassedAlloc) ElemPtr {
            const elem_ptr = insert_one_slot_internal(self, idx, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_PTR_OR_SLICE);
            assign_val_to_elem_ptr(elem_ptr, val);
            return elem_ptr;
        }
        pub fn insert_one_assume_cap(self: *List, idx: IDX, val: ELEM) void {
            const slot_idx = insert_one_slot_internal(self, idx, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_IDX);
            set_true_idx(self.*, true_idx(self.*, slot_idx), val);
        }
        pub fn insert_one_with_growth(self: *List, idx: IDX, val: ELEM, growth: Growth, alloc: PassedAlloc) void {
            const slot_idx = insert_one_slot_internal(self, idx, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_IDX);
            set_true_idx(self.*, true_idx(self.*, slot_idx), val);
        }
        pub fn insert_one(self: *List, idx: IDX, val: ELEM, alloc: PassedAlloc) void {
            const slot_idx = insert_one_slot_internal(self, idx, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_IDX);
            set_true_idx(self.*, true_idx(self.*, slot_idx), val);
        }
        //**************
        // INSERT MANY
        //**************
        fn insert_many_slots_internal(self: *List, idx: IDX, count: IDX, comptime ALLOC: AllocMode, alloc: PassedAlloc, comptime GROWTH_MODE: GrowthMode, growth: Growth, comptime RETURN: ReturnMode) RETURN.RetType(Slice, IDX) {
            assert_gap_structural_owner();
            if (idx == self.data_len) {
                return append_many_slots_internal(self, count, ALLOC, alloc, GROWTH_MODE, growth, RETURN);
            } else if (IS_OWNED and idx == 0) {
                assert_valid_idx(self.*, idx, @src());
                return prepend_many_slots_internal(self, count, ALLOC, alloc, GROWTH_MODE, growth, RETURN);
            } else {
                assert_valid_idx(self.*, idx, @src());
                const end_idx_exclusive = idx + count;
                if (comptime INDEX_LAYOUT == .GAP_BUFFER) {
                    switch (ALLOC) {
                        .ASSUME_CAP => {
                            assert_with_reason(self.data_len + count <= self.root_cap, @src(), "inserting {d} slots would exceed capacity, len = {d}, cap = {d}", .{ count, self.data_len, self.root_cap });
                        },
                        .REALLOC => {
                            self.grow_capacity_if_needed_for_n_more_elems(count, if (GROWTH_MODE == .CUSTOM_GROWTH) growth else Growth.GROW_BY_25_PERCENT, alloc);
                        },
                    }
                    _ = gap_bulk_insert(self, idx, count);
                } else {
                    var first_appended_idx: IDX = undefined;
                    if (comptime IS_REFERENCE) {
                        first_appended_idx = self.data_len;
                        self.incr_slice_end(count);
                    } else {
                        first_appended_idx = append_idxs_internal(self, count, ALLOC, alloc, GROWTH_MODE, growth);
                    }
                    switch (comptime INDEX_LAYOUT) {
                        .SERIAL_INDEXES => move_block_overwrite_internal(self.*, idx, first_appended_idx, end_idx_exclusive),
                        .RING_BUFFER => {
                            if (comptime !IS_REFERENCE) {
                                if (count > 0 and idx < first_appended_idx - idx) {
                                    move_root_offset_backward(self, count);
                                    move_block_overwrite_internal(self.*, count, end_idx_exclusive, 0);
                                    return RETURN.ret_val(Slice, IDX, if (comptime RETURN.returns_ptr()) self.slice(idx, end_idx_exclusive) else undefined, idx);
                                }
                            }
                            move_block_overwrite_internal(self.*, idx, first_appended_idx, end_idx_exclusive);
                        },
                        .GAP_BUFFER => unreachable,
                    }
                }
                return RETURN.ret_val(Slice, IDX, if (comptime RETURN.returns_ptr()) self.slice(idx, end_idx_exclusive) else undefined, idx);
            }
        }
        pub inline fn insert_many_slots_assume_cap_get_slice(self: *List, idx: IDX, count: IDX) Slice {
            return insert_many_slots_internal(self, idx, count, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn insert_many_slots_with_growth_get_slice(self: *List, idx: IDX, count: IDX, growth: Growth, alloc: PassedAlloc) Slice {
            return insert_many_slots_internal(self, idx, count, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn insert_many_slots_get_slice(self: *List, idx: IDX, count: IDX, alloc: PassedAlloc) Slice {
            return insert_many_slots_internal(self, idx, count, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn insert_many_slots_assume_cap(self: *List, idx: IDX, count: IDX) void {
            return insert_many_slots_internal(self, idx, count, .ASSUME_CAP, NilPassedAlloc, .DEFAULT_GROWTH, .GROW_EXACT_NEEDED, .RETURN_VOID);
        }
        pub inline fn insert_many_slots_with_growth(self: *List, idx: IDX, count: IDX, growth: Growth, alloc: PassedAlloc) void {
            return insert_many_slots_internal(self, idx, count, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_VOID);
        }
        pub inline fn insert_many_slots(self: *List, idx: IDX, count: IDX, alloc: PassedAlloc) void {
            return insert_many_slots_internal(self, idx, count, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_VOID);
        }
        fn insert_many_internal(self: *List, idx: IDX, vals_: anytype, comptime ALLOC: AllocMode, alloc: PassedAlloc, comptime GROWTH_MODE: GrowthMode, growth: Growth, comptime RETURN: ReturnMode) RETURN.RetType(Slice, IDX) {
            const vals = coerce_anytype_to_list_or_list_ptr_with_same_elem_type(vals_);
            const vals_len = vals.get_len();
            if (vals_len > 0) assert_gap_no_storage_alias(self, vals, @src());
            if (comptime ALLOC == .REALLOC and Assert.SHOULD_ASSERT) {
                if (list_memory_overlaps(self, vals)) {
                    assert_count_less_equal_data_unused_space_for_overlapping_copy(self.*, @intCast(vals_len), @src());
                }
            }
            const inserted_slice = insert_many_slots_internal(self, idx, @intCast(vals_len), ALLOC, alloc, GROWTH_MODE, growth, .RETURN_PTR_OR_SLICE);
            vals.copy_entire_self_to_dest_start(inserted_slice);
            return RETURN.ret_val(Slice, IDX, inserted_slice, idx);
        }
        pub inline fn insert_many_assume_cap_get_ptr(self: *List, idx: IDX, vals_: anytype) Slice {
            return insert_many_internal(self, idx, vals_, .ASSUME_CAP, NilPassedAlloc, .CUSTOM_GROWTH, .GROW_EXACT_NEEDED, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn insert_many_with_growth_get_ptr(self: *List, idx: IDX, vals_: anytype, growth: Growth, alloc: PassedAlloc) Slice {
            return insert_many_internal(self, idx, vals_, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn insert_many_get_ptr(self: *List, idx: IDX, vals_: anytype, alloc: PassedAlloc) Slice {
            return insert_many_internal(self, idx, vals_, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_PTR_OR_SLICE);
        }
        pub inline fn insert_many_assume_cap(self: *List, idx: IDX, vals_: anytype) void {
            return insert_many_internal(self, idx, vals_, .ASSUME_CAP, NilPassedAlloc, .CUSTOM_GROWTH, .GROW_EXACT_NEEDED, .RETURN_VOID);
        }
        pub inline fn insert_many_with_growth(self: *List, idx: IDX, vals_: anytype, growth: Growth, alloc: PassedAlloc) void {
            return insert_many_internal(self, idx, vals_, .REALLOC, alloc, .CUSTOM_GROWTH, growth, .RETURN_VOID);
        }
        pub inline fn insert_many(self: *List, idx: IDX, vals_: anytype, alloc: PassedAlloc) void {
            return insert_many_internal(self, idx, vals_, .REALLOC, alloc, .DEFAULT_GROWTH, .GROW_BY_25_PERCENT, .RETURN_VOID);
        }
        //**************
        // DELETE ONE
        //**************
        fn delete_one_internal(self: *List, idx: IDX, comptime STRATEGY: DeleteMode, comptime RETURN: DeleteReturnMode) if (RETURN == .RETURN_VAL) ELEM else void {
            assert_valid_idx(self.*, idx, @src());
            assert_gap_structural_owner();
            const val_or_void: if (RETURN == .RETURN_VAL) ELEM else void = if (RETURN == .RETURN_VAL) self.get(idx) else {};
            if (comptime INDEX_LAYOUT == .GAP_BUFFER) {
                if (comptime STRATEGY == .SWAP) {
                    _ = gap_swap_remove(self, idx);
                } else {
                    gap_remove_slot(self, idx);
                }
                return val_or_void;
            }
            if ((comptime INDEX_LAYOUT == .RING_BUFFER and STRATEGY == .ORDERED) and idx == 0) {
                if (comptime IS_REFERENCE) {
                    self.slice_offset += 1;
                } else {
                    move_root_offset_forward(self, 1);
                }
                self.decr_len_unchecked(1);
                return val_or_void;
            }
            if (idx == self.data_len - 1) {
                switch (comptime INDEX_LAYOUT) {
                    .SERIAL_INDEXES, .RING_BUFFER => {},
                    .GAP_BUFFER => unreachable,
                }
            } else if (idx == 0) {
                switch (comptime INDEX_LAYOUT) {
                    .SERIAL_INDEXES, .RING_BUFFER => {
                        switch (comptime STRATEGY) {
                            .ORDERED => {
                                move_block_overwrite_internal(self.*, 1, self.data_len, 0);
                            },
                            .SWAP => {
                                const last_idx = self.data_len - 1;
                                self.move_one_overwrite(last_idx, 0);
                            },
                        }
                    },
                    .GAP_BUFFER => unreachable,
                }
            } else {
                switch (comptime INDEX_LAYOUT) {
                    .SERIAL_INDEXES, .RING_BUFFER => {
                        switch (comptime STRATEGY) {
                            .ORDERED => {
                                if (comptime INDEX_LAYOUT == .RING_BUFFER and !IS_REFERENCE) {
                                    if (idx < self.data_len - idx - 1) {
                                        move_block_overwrite_internal(self.*, 0, idx, 1);
                                        move_root_offset_forward(self, 1);
                                    } else {
                                        move_block_overwrite_internal(self.*, idx + 1, self.data_len, idx);
                                    }
                                } else {
                                    move_block_overwrite_internal(self.*, idx + 1, self.data_len, idx);
                                }
                            },
                            .SWAP => {
                                const last_idx = self.data_len - 1;
                                self.move_one_overwrite(last_idx, idx);
                            },
                        }
                    },
                    .GAP_BUFFER => unreachable,
                }
            }
            self.decr_len_unchecked(1);
            return val_or_void;
        }
        pub fn delete_one(self: *List, idx: IDX) void {
            assert_valid_idx(self.*, idx, @src());
            delete_one_internal(self, idx, .ORDERED, .IGNORE_VAL);
        }
        pub fn remove_one(self: *List, idx: IDX) ELEM {
            assert_valid_idx(self.*, idx, @src());
            return delete_one_internal(self, idx, .ORDERED, .RETURN_VAL);
        }
        pub fn swap_delete_one(self: *List, idx: IDX) void {
            assert_valid_idx(self.*, idx, @src());
            delete_one_internal(self, idx, .SWAP, .IGNORE_VAL);
        }
        pub fn swap_remove_one(self: *List, idx: IDX) ELEM {
            assert_valid_idx(self.*, idx, @src());
            return delete_one_internal(self, idx, .SWAP, .RETURN_VAL);
        }
        pub fn pop(self: *List) ELEM {
            return self.remove_one(self.get_len() - 1);
        }
        pub fn try_pop(self: *List) ?ELEM {
            if (self.get_len() == 0) return null;
            return self.remove_one(self.get_len() - 1);
        }
        //**************
        // DELETE MANY
        //**************
        fn delete_many_internal(self: *List, start_idx: IDX, end_idx_exclusive: IDX, comptime STRATEGY: DeleteMode, comptime RETURN: DeleteReturnMode, dest_: anytype, comptime ALLOC: AllocMode, dest_alloc: Allocator, dest_growth: Growth) void {
            const count = end_idx_exclusive - start_idx;
            assert_gap_structural_owner();
            if (comptime RETURN == .RETURN_VAL) {
                assert_gap_no_storage_alias(self, dest_, @src());
                const slice_to_copy = self.slice_const(start_idx, end_idx_exclusive);
                switch (comptime ALLOC) {
                    .ASSUME_CAP => {
                        const dest = coerce_anytype_to_list_or_list_ptr_with_same_elem_type(dest_);
                        dest.append_many_assume_cap(slice_to_copy);
                    },
                    .REALLOC => {
                        const dest = coerce_anytype_to_list_ptr_with_same_elem_type(dest_);
                        dest.append_many_with_growth(slice_to_copy, dest_growth, dest_alloc);
                    },
                }
            }
            if (comptime INDEX_LAYOUT == .GAP_BUFFER) {
                if (comptime STRATEGY == .SWAP) {
                    gap_swap_remove_range(self, start_idx, end_idx_exclusive);
                } else {
                    gap_bulk_remove(self, start_idx, end_idx_exclusive);
                }
                return;
            }
            if ((comptime INDEX_LAYOUT == .RING_BUFFER and STRATEGY == .ORDERED) and start_idx == 0) {
                if (comptime IS_REFERENCE) {
                    self.slice_offset += count;
                } else {
                    move_root_offset_forward(self, count % self.root_cap);
                }
                self.decr_len_unchecked(count);
                return;
            }
            if (start_idx == self.data_len - count) {
                switch (comptime INDEX_LAYOUT) {
                    .SERIAL_INDEXES, .RING_BUFFER => {},
                    .GAP_BUFFER => unreachable,
                }
            } else if (start_idx == 0) {
                switch (comptime INDEX_LAYOUT) {
                    .SERIAL_INDEXES, .RING_BUFFER => {
                        switch (comptime STRATEGY) {
                            .ORDERED => {
                                move_block_overwrite_internal(self.*, count, self.data_len, 0);
                            },
                            .SWAP => {
                                const tail_count = self.data_len - end_idx_exclusive;
                                const num_to_move = @min(count, tail_count);
                                if (num_to_move > 0) {
                                    move_block_overwrite_internal(self.*, self.data_len - num_to_move, self.data_len, 0);
                                }
                            },
                        }
                    },
                    .GAP_BUFFER => unreachable,
                }
            } else {
                switch (comptime INDEX_LAYOUT) {
                    .SERIAL_INDEXES, .RING_BUFFER => {
                        switch (comptime STRATEGY) {
                            .ORDERED => {
                                if (comptime INDEX_LAYOUT == .RING_BUFFER and !IS_REFERENCE) {
                                    if (start_idx < self.data_len - end_idx_exclusive) {
                                        move_block_overwrite_internal(self.*, 0, start_idx, count);
                                        move_root_offset_forward(self, count % self.root_cap);
                                    } else {
                                        move_block_overwrite_internal(self.*, end_idx_exclusive, self.data_len, start_idx);
                                    }
                                } else {
                                    move_block_overwrite_internal(self.*, end_idx_exclusive, self.data_len, start_idx);
                                }
                            },
                            .SWAP => {
                                const tail_count = self.data_len - end_idx_exclusive;
                                const num_to_move = @min(count, tail_count);
                                if (num_to_move > 0) {
                                    move_block_overwrite_internal(self.*, self.data_len - num_to_move, self.data_len, start_idx);
                                }
                            },
                        }
                    },
                    .GAP_BUFFER => unreachable,
                }
            }
            self.decr_len_unchecked(count);
        }
        pub fn delete_range(self: *List, start_idx: IDX, end_idx_exclusive: IDX) void {
            assert_valid_range(self.*, start_idx, end_idx_exclusive, @src());
            if (start_idx == end_idx_exclusive) return;
            delete_many_internal(self, start_idx, end_idx_exclusive, .ORDERED, .IGNORE_VAL, {}, .ASSUME_CAP, dummy_alloc, .GROW_EXACT_NEEDED);
        }
        pub fn delete_count(self: *List, start_idx: IDX, count: IDX) void {
            const end_idx_exclusive = start_idx + count;
            assert_valid_range(self.*, start_idx, end_idx_exclusive, @src());
            if (count == 0) return;
            delete_many_internal(self, start_idx, end_idx_exclusive, .ORDERED, .IGNORE_VAL, {}, .ASSUME_CAP, dummy_alloc, .GROW_EXACT_NEEDED);
        }
        /// Remove range of elements from this list into destination list
        ///
        /// Elements overwrite beginning of destination list/slice
        pub fn remove_range(self: *List, start_idx: IDX, end_idx_exclusive: IDX, dest: anytype) void {
            assert_valid_range(self.*, start_idx, end_idx_exclusive, @src());
            if (start_idx == end_idx_exclusive) return;
            delete_many_internal(self, start_idx, end_idx_exclusive, .ORDERED, .RETURN_VAL, dest, .ASSUME_CAP, dummy_alloc, .GROW_EXACT_NEEDED);
        }
        /// Remove range of elements from this list into destination list
        ///
        /// Elements overwrite beginning of destination list/slice
        pub fn remove_count(self: *List, start_idx: IDX, count: IDX, dest: anytype) void {
            const end_idx_exclusive = start_idx + count;
            assert_valid_range(self.*, start_idx, end_idx_exclusive, @src());
            if (count == 0) return;
            delete_many_internal(self, start_idx, end_idx_exclusive, .ORDERED, .RETURN_VAL, dest, .ASSUME_CAP, dummy_alloc, .GROW_EXACT_NEEDED);
        }
        pub fn swap_delete_range(self: *List, start_idx: IDX, end_idx_exclusive: IDX) void {
            assert_valid_range(self.*, start_idx, end_idx_exclusive, @src());
            if (start_idx == end_idx_exclusive) return;
            delete_many_internal(self, start_idx, end_idx_exclusive, .SWAP, .IGNORE_VAL, {}, .ASSUME_CAP, dummy_alloc, .GROW_EXACT_NEEDED);
        }
        pub fn swap_delete_count(self: *List, start_idx: IDX, count: IDX) void {
            const end_idx_exclusive = start_idx + count;
            assert_valid_range(self.*, start_idx, end_idx_exclusive, @src());
            if (count == 0) return;
            delete_many_internal(self, start_idx, end_idx_exclusive, .SWAP, .IGNORE_VAL, {}, .ASSUME_CAP, dummy_alloc, .GROW_EXACT_NEEDED);
        }
        /// Remove range of elements from this list into destination list
        ///
        /// Elements overwrite beginning of destination list/slice
        pub fn swap_remove_range(self: *List, start_idx: IDX, end_idx_exclusive: IDX, dest: anytype) void {
            assert_valid_range(self.*, start_idx, end_idx_exclusive, @src());
            if (start_idx == end_idx_exclusive) return;
            delete_many_internal(self, start_idx, end_idx_exclusive, .SWAP, .RETURN_VAL, dest, .ASSUME_CAP, dummy_alloc, .GROW_EXACT_NEEDED);
        }
        /// Remove range of elements from this list into destination list
        ///
        /// Elements overwrite beginning of destination list/slice
        pub fn swap_remove_count(self: *List, start_idx: IDX, count: IDX, dest: anytype) void {
            const end_idx_exclusive = start_idx + count;
            assert_valid_range(self.*, start_idx, end_idx_exclusive, @src());
            if (count == 0) return;
            delete_many_internal(self, start_idx, end_idx_exclusive, .SWAP, .RETURN_VAL, dest, .ASSUME_CAP, dummy_alloc, .GROW_EXACT_NEEDED);
        }
        //*****************
        // DELETE FILTERED
        //*****************
        fn delete_filtered_internal(
            self: *List,
            start_idx: IDX,
            end_idx_exclusive: IDX,
            comptime STRATEGY: DeleteMode,
            comptime RETURN: DeleteReturnMode,
            comptime ALLOC: AllocMode,
            dest_: anytype,
            comptime DEST_ALLOC_SOURCE: AllocSource,
            dest_alloc: AllocAdapter(DEST_ALLOC_SOURCE).PassedAlloc,
            dest_growth: Growth,
            filter_ctx: anytype,
            comptime FILTER_CTX: anytype,
            comptime FILTER_FUNC_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
            comptime FILTER: FilterFnCT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
        ) IDX {
            const dest = switch (comptime RETURN) {
                .RETURN_VAL => coerce_anytype_to_list_ptr_with_same_elem_type(dest_),
                .IGNORE_VAL => {},
            };
            if (start_idx == end_idx_exclusive) return 0;
            if (comptime RETURN == .RETURN_VAL) assert_gap_no_storage_alias(self, dest, @src());
            switch (comptime STRATEGY) {
                .ORDERED => {
                    var idx_to_check = start_idx;
                    var idx_to_place_kept_elem = start_idx;
                    var num_deleted: IDX = 0;
                    while (idx_to_check < end_idx_exclusive) {
                        const should_delete = eval_filter(self.*, idx_to_check, null, FILTER_FUNC_KIND, filter_ctx, FILTER_CTX, filter, FILTER);
                        if (should_delete) {
                            switch (comptime RETURN) {
                                .RETURN_VAL => {
                                    switch (comptime ALLOC) {
                                        .REALLOC => {
                                            dest.append_one_with_growth(self.get(idx_to_check), dest_growth, dest_alloc);
                                        },
                                        .ASSUME_CAP => {
                                            dest.append_one_assume_cap(self.get(idx_to_check));
                                        },
                                    }
                                },
                                .IGNORE_VAL => {},
                            }
                            num_deleted += 1;
                            idx_to_check += 1;
                            break;
                        } else {
                            idx_to_check += 1;
                            idx_to_place_kept_elem += 1;
                        }
                    }
                    while (idx_to_check < end_idx_exclusive) {
                        const should_delete = eval_filter(self.*, idx_to_check, null, FILTER_FUNC_KIND, filter_ctx, FILTER_CTX, filter, FILTER);
                        if (should_delete) {
                            switch (comptime RETURN) {
                                .RETURN_VAL => {
                                    switch (comptime ALLOC) {
                                        .REALLOC => {
                                            dest.append_one_with_growth(self.get(idx_to_check), dest_growth, dest_alloc);
                                        },
                                        .ASSUME_CAP => {
                                            dest.append_one_assume_cap(self.get(idx_to_check));
                                        },
                                    }
                                },
                                .IGNORE_VAL => {},
                            }
                            num_deleted += 1;
                            idx_to_check += 1;
                        } else {
                            self.move_one_overwrite(idx_to_check, idx_to_place_kept_elem);
                            idx_to_check += 1;
                            idx_to_place_kept_elem += 1;
                        }
                    }
                    if (num_deleted > 0) {
                        self.move_block_left_overwrite(idx_to_check, get_len(
                            self.*,
                        ), idx_to_place_kept_elem);
                    }
                    self.decr_len_unchecked(num_deleted);
                    return num_deleted;
                },
                .SWAP => {
                    var last_idx_in_list = get_len(
                        self.*,
                    ) - 1;
                    var idx_to_check = start_idx;
                    var num_deleted: IDX = 0;
                    while (idx_to_check < end_idx_exclusive and last_idx_in_list >= end_idx_exclusive) {
                        const should_delete = eval_filter(self.*, idx_to_check, null, FILTER_FUNC_KIND, filter_ctx, FILTER_CTX, filter, FILTER);
                        if (should_delete) {
                            switch (comptime RETURN) {
                                .RETURN_VAL => {
                                    switch (comptime ALLOC) {
                                        .REALLOC => {
                                            dest.append_one_with_growth(self.get(idx_to_check), dest_growth, dest_alloc);
                                        },
                                        .ASSUME_CAP => {
                                            dest.append_one_assume_cap(self.get(idx_to_check));
                                        },
                                    }
                                },
                                .IGNORE_VAL => {},
                            }
                            self.move_one_overwrite(last_idx_in_list, idx_to_check);
                            num_deleted += 1;
                            idx_to_check += 1;
                            last_idx_in_list -= 1;
                        } else {
                            idx_to_check += 1;
                        }
                    }
                    if (idx_to_check < end_idx_exclusive) {
                        while (idx_to_check <= last_idx_in_list) {
                            const should_delete = eval_filter(self.*, idx_to_check, null, FILTER_FUNC_KIND, filter_ctx, FILTER_CTX, filter, FILTER);
                            if (should_delete) {
                                switch (comptime RETURN) {
                                    .RETURN_VAL => {
                                        switch (comptime ALLOC) {
                                            .REALLOC => {
                                                dest.append_one_with_growth(self.get(idx_to_check), dest_growth, dest_alloc);
                                            },
                                            .ASSUME_CAP => {
                                                dest.append_one_assume_cap(self.get(idx_to_check));
                                            },
                                        }
                                    },
                                    .IGNORE_VAL => {},
                                }
                                self.move_one_overwrite(last_idx_in_list, idx_to_check);
                                num_deleted += 1;
                                if (idx_to_check == last_idx_in_list) break;
                                last_idx_in_list -= 1;
                            } else {
                                idx_to_check += 1;
                            }
                        }
                    }
                    self.decr_len_unchecked(num_deleted);
                    return num_deleted;
                },
            }
        }
        pub inline fn delete_range_filtered(
            self: *List,
            start_idx: IDX,
            end_idx_exclusive: IDX,
            filter_ctx: anytype,
            comptime FILTER_CTX: anytype,
            comptime FILTER_FUNC_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
            comptime FILTER: FilterFnCT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
        ) IDX {
            assert_valid_range(self.*, start_idx, end_idx_exclusive, @src());
            return delete_filtered_internal(self, start_idx, end_idx_exclusive, .ORDERED, .IGNORE_VAL, .ASSUME_CAP, {}, .PASSED_ALLOCATOR_INTERFACE, dummy_alloc, .GROW_EXACT_NEEDED, filter_ctx, FILTER_CTX, FILTER_FUNC_KIND, filter, FILTER);
        }
        pub inline fn swap_delete_range_filtered(
            self: *List,
            start_idx: IDX,
            end_idx_exclusive: IDX,
            filter_ctx: anytype,
            comptime FILTER_CTX: anytype,
            comptime FILTER_FUNC_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
            comptime FILTER: FilterFnCT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
        ) IDX {
            assert_valid_range(self.*, start_idx, end_idx_exclusive, @src());
            return delete_filtered_internal(self, start_idx, end_idx_exclusive, .SWAP, .IGNORE_VAL, .ASSUME_CAP, {}, .PASSED_ALLOCATOR_INTERFACE, dummy_alloc, .GROW_EXACT_NEEDED, filter_ctx, FILTER_CTX, FILTER_FUNC_KIND, filter, FILTER);
        }
        pub inline fn remove_range_filtered_assume_dest_cap(
            self: *List,
            start_idx: IDX,
            end_idx_exclusive: IDX,
            dest: anytype,
            filter_ctx: anytype,
            comptime FILTER_CTX: anytype,
            comptime FILTER_FUNC_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
            comptime FILTER: FilterFnCT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
        ) IDX {
            assert_valid_range(self.*, start_idx, end_idx_exclusive, @src());
            return delete_filtered_internal(self, start_idx, end_idx_exclusive, .ORDERED, .RETURN_VAL, .ASSUME_CAP, dest, .PASSED_ALLOCATOR_INTERFACE, dummy_alloc, .GROW_EXACT_NEEDED, filter_ctx, FILTER_CTX, FILTER_FUNC_KIND, filter, FILTER);
        }
        pub inline fn swap_remove_range_filtered_assume_dest_cap(
            self: *List,
            start_idx: IDX,
            end_idx_exclusive: IDX,
            dest: anytype,
            filter_ctx: anytype,
            comptime FILTER_CTX: anytype,
            comptime FILTER_FUNC_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
            comptime FILTER: FilterFnCT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
        ) IDX {
            assert_valid_range(self.*, start_idx, end_idx_exclusive, @src());
            return delete_filtered_internal(self, start_idx, end_idx_exclusive, .SWAP, .RETURN_VAL, .ASSUME_CAP, dest, .PASSED_ALLOCATOR_INTERFACE, dummy_alloc, .GROW_EXACT_NEEDED, filter_ctx, FILTER_CTX, FILTER_FUNC_KIND, filter, FILTER);
        }
        pub inline fn remove_range_filtered(
            self: *List,
            start_idx: IDX,
            end_idx_exclusive: IDX,
            dest: anytype,
            comptime DEST_ALLOC_SOURCE: AllocSource,
            dest_alloc: AllocAdapter(DEST_ALLOC_SOURCE).PassedAlloc,
            dest_growth: Growth,
            filter_ctx: anytype,
            comptime FILTER_CTX: anytype,
            comptime FILTER_FUNC_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
            comptime FILTER: FilterFnCT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
        ) IDX {
            assert_valid_range(self.*, start_idx, end_idx_exclusive, @src());
            return delete_filtered_internal(self, start_idx, end_idx_exclusive, .ORDERED, .RETURN_VAL, .REALLOC, dest, DEST_ALLOC_SOURCE, dest_alloc, dest_growth, filter_ctx, FILTER_CTX, FILTER_FUNC_KIND, filter, FILTER);
        }
        pub inline fn swap_remove_range_filtered(
            self: *List,
            start_idx: IDX,
            end_idx_exclusive: IDX,
            dest: anytype,
            comptime DEST_ALLOC_SOURCE: AllocSource,
            dest_alloc: AllocAdapter(DEST_ALLOC_SOURCE).PassedAlloc,
            dest_growth: Growth,
            filter_ctx: anytype,
            comptime FILTER_CTX: anytype,
            comptime FILTER_FUNC_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
            comptime FILTER: FilterFnCT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
        ) IDX {
            assert_valid_range(self.*, start_idx, end_idx_exclusive, @src());
            return delete_filtered_internal(self, start_idx, end_idx_exclusive, .SWAP, .RETURN_VAL, .REALLOC, dest, DEST_ALLOC_SOURCE, dest_alloc, dest_growth, filter_ctx, FILTER_CTX, FILTER_FUNC_KIND, filter, FILTER);
        }
        pub inline fn delete_filtered(
            self: *List,
            filter_ctx: anytype,
            comptime FILTER_CTX: anytype,
            comptime FILTER_FUNC_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
            comptime FILTER: FilterFnCT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
        ) IDX {
            return delete_filtered_internal(self, 0, get_len(self.*), .ORDERED, .IGNORE_VAL, .ASSUME_CAP, {}, .PASSED_ALLOCATOR_INTERFACE, dummy_alloc, .GROW_EXACT_NEEDED, filter_ctx, FILTER_CTX, FILTER_FUNC_KIND, filter, FILTER);
        }
        pub inline fn swap_delete_filtered(
            self: *List,
            filter_ctx: anytype,
            comptime FILTER_CTX: anytype,
            comptime FILTER_FUNC_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
            comptime FILTER: FilterFnCT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
        ) IDX {
            return delete_filtered_internal(self, 0, get_len(self.*), .SWAP, .IGNORE_VAL, .ASSUME_CAP, {}, .PASSED_ALLOCATOR_INTERFACE, dummy_alloc, .GROW_EXACT_NEEDED, filter_ctx, FILTER_CTX, FILTER_FUNC_KIND, filter, FILTER);
        }
        pub inline fn remove_filtered_assume_dest_cap(
            self: *List,
            dest: anytype,
            filter_ctx: anytype,
            comptime FILTER_CTX: anytype,
            comptime FILTER_FUNC_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
            comptime FILTER: FilterFnCT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
        ) IDX {
            return delete_filtered_internal(self, 0, get_len(self.*), .ORDERED, .RETURN_VAL, .ASSUME_CAP, dest, .PASSED_ALLOCATOR_INTERFACE, dummy_alloc, .GROW_EXACT_NEEDED, filter_ctx, FILTER_CTX, FILTER_FUNC_KIND, filter, FILTER);
        }
        pub inline fn swap_remove_filtered_assume_dest_cap(
            self: *List,
            dest: anytype,
            filter_ctx: anytype,
            comptime FILTER_CTX: anytype,
            comptime FILTER_FUNC_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
            comptime FILTER: FilterFnCT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
        ) IDX {
            return delete_filtered_internal(self, 0, get_len(self.*), .SWAP, .RETURN_VAL, .ASSUME_CAP, dest, .PASSED_ALLOCATOR_INTERFACE, dummy_alloc, .GROW_EXACT_NEEDED, filter_ctx, FILTER_CTX, FILTER_FUNC_KIND, filter, FILTER);
        }
        pub inline fn remove_filtered(
            self: *List,
            dest: anytype,
            comptime DEST_ALLOC_SOURCE: AllocSource,
            dest_alloc: AllocAdapter(DEST_ALLOC_SOURCE).PassedAlloc,
            dest_growth: Growth,
            filter_ctx: anytype,
            comptime FILTER_CTX: anytype,
            comptime FILTER_FUNC_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
            comptime FILTER: FilterFnCT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
        ) IDX {
            return delete_filtered_internal(self, 0, get_len(self.*), .ORDERED, .RETURN_VAL, .REALLOC, dest, DEST_ALLOC_SOURCE, dest_alloc, dest_growth, filter_ctx, FILTER_CTX, FILTER_FUNC_KIND, filter, FILTER);
        }
        pub inline fn swap_remove_filtered(
            self: *List,
            dest: anytype,
            comptime DEST_ALLOC_SOURCE: AllocSource,
            dest_alloc: AllocAdapter(DEST_ALLOC_SOURCE).PassedAlloc,
            dest_growth: Growth,
            filter_ctx: anytype,
            comptime FILTER_CTX: anytype,
            comptime FILTER_FUNC_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
            comptime FILTER: FilterFnCT(FILTER_FUNC_KIND, @TypeOf(filter_ctx), @TypeOf(FILTER_CTX), null),
        ) IDX {
            return delete_filtered_internal(self, 0, get_len(self.*), .SWAP, .RETURN_VAL, .REALLOC, dest, DEST_ALLOC_SOURCE, dest_alloc, dest_growth, filter_ctx, FILTER_CTX, FILTER_FUNC_KIND, filter, FILTER);
        }
        //*****************
        // ROOT FLAT TREE
        //*****************
        /// Elements MUST be laid out in a 'n-ary flat array tree',
        /// starting at the root of the data
        /// and it is expected that if the data is a slice, it spans
        /// the entire data length
        pub fn root_tree__parent_idx_unchecked(self: List, idx: IDX, max_num_children_per_element: IDX) IDX {
            const new_idx_ = slice_idx_to_root_idx(self, idx);
            return root_idx_to_slice_idx(self, @divFloor(new_idx_ - 1, max_num_children_per_element));
        }
        /// Elements MUST be laid out in a 'n-ary flat array tree'
        /// starting at the root of the data
        /// and it is expected that if the data is a slice, it spans
        /// the entire data length
        pub fn root_tree__parent_idx_if_exists(self: List, idx: IDX, max_num_children_per_element: IDX) ?IDX {
            assert_valid_idx(self, idx, @src());
            var new_idx = slice_idx_to_root_idx(self, idx);
            if (new_idx == 0) return null;
            new_idx = @divFloor(new_idx - 1, max_num_children_per_element);
            return root_idx_to_slice_idx(self, new_idx);
        }
        /// Elements MUST be laid out in a 'n-ary flat array tree'
        /// starting at the root of the data
        /// and it is expected that if the data is a slice, it spans
        /// the entire data length
        pub fn root_tree__nth_child_idx_unchecked(self: List, idx: IDX, max_num_children_per_element: IDX, nth_child: IDX) IDX {
            const new_idx_ = slice_idx_to_root_idx(self, idx);
            return root_idx_to_slice_idx(self, (new_idx_ * max_num_children_per_element) + nth_child + 1);
        }
        /// Elements MUST be laid out in a 'n-ary flat array tree'
        /// starting at the root of the data
        /// and it is expected that if the data is a slice, it spans
        /// the entire data length
        pub fn root_tree__nth_child_idx_if_exists(self: List, idx: IDX, max_num_children_per_element: IDX, nth_child: IDX) ?IDX {
            assert_valid_idx(self, idx, @src());
            assert_with_reason(nth_child < max_num_children_per_element, @src(), "nth_child ({d}) exceeds maximum children per element ({d})", .{ nth_child, max_num_children_per_element });
            var new_idx_ = slice_idx_to_root_idx(self, idx);
            new_idx_ = root_idx_to_slice_idx(self, (new_idx_ * max_num_children_per_element) + nth_child + 1);
            if (new_idx_ >= get_len(
                self,
            )) return null;
            return new_idx_;
        }
        /// Elements MUST be laid out in a 'n-ary flat array tree'
        /// starting at the root of the data
        /// and it is expected that if the data is a slice, it spans
        /// the entire data length
        pub fn root_tree__first_child_idx_unchecked(self: List, idx: IDX, max_num_children_per_element: IDX) IDX {
            return self.root_tree__nth_child_idx_unchecked(idx, max_num_children_per_element, 0);
        }
        /// Elements MUST be laid out in a 'n-ary flat array tree'
        /// starting at the root of the data
        /// and it is expected that if the data is a slice, it spans
        /// the entire data length
        pub fn root_tree__first_child_idx_if_exists(self: List, idx: IDX, max_num_children_per_element: IDX) ?IDX {
            return self.root_tree__nth_child_idx_if_exists(idx, max_num_children_per_element, 0);
        }
        /// Elements MUST be laid out in a 'n-ary flat array tree'
        /// starting at the root of the data
        /// and it is expected that if the data is a slice, it spans
        /// the entire data length
        pub fn root_tree__last_child_idx_unchecked(self: List, idx: IDX, max_num_children_per_element: IDX) IDX {
            return self.root_tree__nth_child_idx_unchecked(idx, max_num_children_per_element, max_num_children_per_element - 1);
        }
        /// Elements MUST be laid out in a 'n-ary flat array tree'
        /// starting at the root of the data
        /// and it is expected that if the data is a slice, it spans
        /// the entire data length
        pub fn root_tree__last_child_idx_if_exists(self: List, idx: IDX, max_num_children_per_element: IDX) ?IDX {
            return self.root_tree__nth_child_idx_if_exists(idx, max_num_children_per_element, max_num_children_per_element - 1);
        }
        //*****************
        // LOCAL FLAT TREE
        //*****************
        /// Elements MUST be laid out in a 'n-ary flat array tree',
        /// starting at the start of the slice
        pub fn local_tree__parent_idx_unchecked(_: List, idx: IDX, max_num_children_per_element: IDX) IDX {
            return @divFloor(idx - 1, max_num_children_per_element);
        }
        /// Elements MUST be laid out in a 'n-ary flat array tree'
        /// starting at the start of the slice
        pub fn local_tree__parent_idx_if_exists(self: List, idx: IDX, max_num_children_per_element: IDX) ?IDX {
            assert_valid_idx(self, idx, @src());
            if (idx == 0) return null;
            return @divFloor(idx - 1, max_num_children_per_element);
        }
        /// Elements MUST be laid out in a 'n-ary flat array tree'
        /// starting at the start of the slice
        pub fn local_tree__nth_child_idx_unchecked(_: List, idx: IDX, max_num_children_per_element: IDX, nth_child: IDX) IDX {
            return (idx * max_num_children_per_element) + nth_child + 1;
        }
        /// Elements MUST be laid out in a 'n-ary flat array tree'
        /// starting at the start of the slice
        pub fn local_tree__nth_child_idx_if_exists(self: List, idx: IDX, max_num_children_per_element: IDX, nth_child: IDX) ?IDX {
            assert_valid_idx(self, idx, @src());
            assert_with_reason(nth_child < max_num_children_per_element, @src(), "nth_child ({d}) exceeds maximum children per element ({d})", .{ nth_child, max_num_children_per_element });
            const new_idx = (idx * max_num_children_per_element) + nth_child + 1;
            if (new_idx >= get_len(
                self,
            )) return null;
            return new_idx;
        }
        /// Elements MUST be laid out in a 'n-ary flat array tree'
        /// starting at the start of the slice
        pub fn local_tree__first_child_idx_unchecked(self: List, idx: IDX, max_num_children_per_element: IDX) IDX {
            return self.local_tree__nth_child_idx_unchecked(idx, max_num_children_per_element, 0);
        }
        /// Elements MUST be laid out in a 'n-ary flat array tree'
        /// starting at the start of the slice
        pub fn local_tree__first_child_idx_if_exists(self: List, idx: IDX, max_num_children_per_element: IDX) ?IDX {
            return self.local_tree__nth_child_idx_if_exists(idx, max_num_children_per_element, 0);
        }
        /// Elements MUST be laid out in a 'n-ary flat array tree'
        /// starting at the start of the slice
        pub fn local_tree__last_child_idx_unchecked(self: List, idx: IDX, max_num_children_per_element: IDX) IDX {
            return self.local_tree__nth_child_idx_unchecked(idx, max_num_children_per_element, max_num_children_per_element - 1);
        }
        /// Elements MUST be laid out in a 'n-ary flat array tree'
        /// starting at the start of the slice
        pub fn local_tree__last_child_idx_if_exists(self: List, idx: IDX, max_num_children_per_element: IDX) ?IDX {
            return self.local_tree__nth_child_idx_if_exists(idx, max_num_children_per_element, max_num_children_per_element - 1);
        }
        //*****************
        // FIND/BIN SEARCH
        //*****************

        fn eq_idx_val_implicit(self: List, idx_a: IDX, val_b: ELEM, _: void, comptime _: void) bool {
            return self.get(idx_a) == val_b;
        }
        fn nteq_idx_val_implicit(self: List, idx_a: IDX, val_b: ELEM, _: void, comptime _: void) bool {
            return self.get(idx_a) != val_b;
        }
        fn gt_idx_val_implicit(self: List, idx_a: IDX, val_b: ELEM, _: void, comptime _: void) bool {
            return self.get(idx_a) > val_b;
        }
        fn gteq_idx_val_implicit(self: List, idx_a: IDX, val_b: ELEM, _: void, comptime _: void) bool {
            return self.get(idx_a) >= val_b;
        }
        fn lt_idx_val_implicit(self: List, idx_a: IDX, val_b: ELEM, _: void, comptime _: void) bool {
            return self.get(idx_a) < val_b;
        }
        fn lteq_idx_val_implicit(self: List, idx_a: IDX, val_b: ELEM, _: void, comptime _: void) bool {
            return self.get(idx_a) <= val_b;
        }
        fn eq_idx_idx_implicit(self: List, idx_a: IDX, idx_b: IDX, _: void, comptime _: void) bool {
            return self.get(idx_a) == self.get(idx_b);
        }
        fn nteq_idx_idx_implicit(self: List, idx_a: IDX, idx_b: IDX, _: void, comptime _: void) bool {
            return self.get(idx_a) != self.get(idx_b);
        }
        fn gt_idx_idx_implicit(self: List, idx_a: IDX, idx_b: IDX, _: void, comptime _: void) bool {
            return self.get(idx_a) > self.get(idx_b);
        }
        fn gteq_idx_idx_implicit(self: List, idx_a: IDX, idx_b: IDX, _: void, comptime _: void) bool {
            return self.get(idx_a) >= self.get(idx_b);
        }
        fn lt_idx_idx_implicit(self: List, idx_a: IDX, idx_b: IDX, _: void, comptime _: void) bool {
            return self.get(idx_a) < self.get(idx_b);
        }
        fn lteq_idx_idx_implicit(self: List, idx_a: IDX, idx_b: IDX, _: void, comptime _: void) bool {
            return self.get(idx_a) <= self.get(idx_b);
        }

        pub fn find_advanced(
            self: List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
            comptime MODE: FindOneMode,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime COMPARE_FN_KIND: FuncParamType,
            equal_idx_val: CompareIdxValFnRT(COMPARE_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime EQUAL_IDX_VAL: CompareIdxValFnCT(COMPARE_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) ?IDX {
            assert_valid_range(self, start, end_excluded, @src());
            switch (comptime MODE) {
                .FIRST => {
                    var i: IDX = start;
                    while (i < end_excluded) {
                        if (eval_compare_idx_val(self, i, val, COMPARE_FN_KIND, compare_ctx, COMPARE_CTX, equal_idx_val, EQUAL_IDX_VAL)) {
                            return i;
                        }
                        i += 1;
                    }
                },
                .LAST => {
                    var i: IDX = end_excluded;
                    while (i > start) {
                        i -= 1;
                        if (eval_compare_idx_val(self, i, val, COMPARE_FN_KIND, compare_ctx, COMPARE_CTX, equal_idx_val, EQUAL_IDX_VAL)) {
                            return i;
                        }
                    }
                },
            }
            return null;
        }

        pub fn find_first_in_range(
            self: List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
            equal_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) ?IDX {
            return find_advanced(self, val, start, end_excluded, .FIRST, {}, {}, .RUNTIME_FN_PTR, equal_idx_val, {});
        }
        pub fn find_first_in_range_implicit(
            self: List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
        ) ?IDX {
            return find_advanced(self, val, start, end_excluded, .FIRST, {}, {}, .COMPTIME_FN_BODY, {}, eq_idx_val_implicit);
        }
        pub fn find_first(
            self: List,
            val: ELEM,
            equal_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) ?IDX {
            return find_advanced(self, val, 0, self.get_len(), .FIRST, {}, {}, .RUNTIME_FN_PTR, equal_idx_val, {});
        }
        pub fn find_first_implicit(
            self: List,
            val: ELEM,
        ) ?IDX {
            return find_advanced(self, val, 0, self.get_len(), .FIRST, {}, {}, .COMPTIME_FN_BODY, {}, eq_idx_val_implicit);
        }
        pub fn find_last_in_range(
            self: List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
            equal_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) ?IDX {
            return find_advanced(self, val, start, end_excluded, .LAST, {}, {}, .RUNTIME_FN_PTR, equal_idx_val, {});
        }
        pub fn find_last_in_range_implicit(
            self: List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
        ) ?IDX {
            return find_advanced(self, val, start, end_excluded, .LAST, {}, {}, .COMPTIME_FN_BODY, {}, eq_idx_val_implicit);
        }
        pub fn find_last(
            self: List,
            val: ELEM,
            equal_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) ?IDX {
            return find_advanced(self, val, 0, self.get_len(), .LAST, {}, {}, .RUNTIME_FN_PTR, equal_idx_val, {});
        }
        pub fn find_last_implicit(
            self: List,
            val: ELEM,
        ) ?IDX {
            return find_advanced(self, val, 0, self.get_len(), .LAST, {}, {}, .COMPTIME_FN_BODY, {}, eq_idx_val_implicit);
        }

        pub fn binary_search_advanced(
            self: List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime EQUAL_FN_KIND: FuncParamType,
            equal_idx_val: CompareIdxValFnRT(EQUAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime EQUAL_IDX_VAL: CompareIdxValFnCT(EQUAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_FN_KIND: FuncParamType,
            greater_idx_val: CompareIdxValFnRT(GREATER_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_IDX_VAL: CompareIdxValFnCT(GREATER_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) ?IDX {
            assert_valid_range(self, start, end_excluded, @src());
            var lo: IDX = start;
            var hi: IDX = end_excluded;
            while (lo < hi) {
                const mid = lo + ((hi - lo) / 2);
                if (eval_compare_idx_val(self, mid, val, EQUAL_FN_KIND, compare_ctx, COMPARE_CTX, equal_idx_val, EQUAL_IDX_VAL)) {
                    return mid;
                }
                if (eval_compare_idx_val(self, mid, val, GREATER_FN_KIND, compare_ctx, COMPARE_CTX, greater_idx_val, GREATER_IDX_VAL)) {
                    hi = mid;
                } else {
                    lo = mid + 1;
                }
            }
            return null;
        }

        pub fn binary_search_range(
            self: List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
            equal_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
            greater_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) ?IDX {
            return binary_search_advanced(self, val, start, end_excluded, {}, {}, .RUNTIME_FN_PTR, equal_idx_val, {}, .RUNTIME_FN_PTR, greater_idx_val, {});
        }
        pub fn binary_search(
            self: List,
            val: ELEM,
            equal_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
            greater_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) ?IDX {
            return binary_search_advanced(self, val, 0, get_len(self), {}, {}, .RUNTIME_FN_PTR, equal_idx_val, {}, .RUNTIME_FN_PTR, greater_idx_val, {});
        }
        pub fn binary_search_range_implicit(
            self: List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
        ) ?IDX {
            return binary_search_advanced(self, val, start, end_excluded, {}, {}, .COMPTIME_FN_BODY, {}, eq_idx_val_implicit, .COMPTIME_FN_BODY, {}, gt_idx_val_implicit);
        }
        pub fn binary_search_implicit(
            self: List,
            val: ELEM,
        ) ?IDX {
            return binary_search_advanced(self, val, 0, get_len(self), {}, {}, .COMPTIME_FN_BODY, {}, eq_idx_val_implicit, .COMPTIME_FN_BODY, {}, gt_idx_val_implicit);
        }

        pub fn binary_insert_location_advanced_right_bias(
            self: List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime GREATER_FN_KIND: FuncParamType,
            greater_idx_val: CompareIdxValFnRT(GREATER_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_IDX_VAL: CompareIdxValFnCT(GREATER_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) IDX {
            assert_valid_range(self, start, end_excluded, @src());
            var lo: IDX = start;
            var hi: IDX = end_excluded;
            while (lo < hi) {
                const mid = lo + ((hi - lo) / 2);
                if (eval_compare_idx_val(self, mid, val, GREATER_FN_KIND, compare_ctx, COMPARE_CTX, greater_idx_val, GREATER_IDX_VAL)) {
                    hi = mid;
                } else {
                    lo = mid + 1;
                }
            }
            return lo;
        }
        pub fn binary_insert_location_advanced_left_bias(
            self: List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime LESS_THAN_FN_KIND: FuncParamType,
            less_than_idx_val: CompareIdxValFnRT(LESS_THAN_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime LESS_THAN_IDX_VAL: CompareIdxValFnCT(LESS_THAN_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) IDX {
            assert_valid_range(self, start, end_excluded, @src());
            var lo: IDX = start;
            var hi: IDX = end_excluded;
            while (lo < hi) {
                const mid = lo + ((hi - lo) / 2);
                if (eval_compare_idx_val(self, mid, val, LESS_THAN_FN_KIND, compare_ctx, COMPARE_CTX, less_than_idx_val, LESS_THAN_IDX_VAL)) {
                    lo = mid + 1;
                } else {
                    hi = mid;
                }
            }
            return lo;
        }
        pub fn binary_insert_location_in_range(
            self: List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
            greater_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) IDX {
            return binary_insert_location_advanced_right_bias(self, val, start, end_excluded, {}, {}, .RUNTIME_FN_PTR, greater_idx_val, {});
        }
        pub fn binary_insert_location(
            self: List,
            val: ELEM,
            greater_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) IDX {
            return binary_insert_location_advanced_right_bias(self, val, 0, get_len(self), {}, {}, .RUNTIME_FN_PTR, greater_idx_val, {});
        }
        pub fn binary_insert_location_in_range_implicit(
            self: List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
        ) IDX {
            return binary_insert_location_advanced_right_bias(self, val, start, end_excluded, {}, {}, .COMPTIME_FN_BODY, {}, gt_idx_val_implicit);
        }
        pub fn binary_insert_location_implicit(
            self: List,
            val: ELEM,
        ) IDX {
            return binary_insert_location_advanced_right_bias(self, val, 0, get_len(self), {}, {}, .COMPTIME_FN_BODY, {}, gt_idx_val_implicit);
        }
        pub fn binary_insert_advanced_right_bias(
            self: *List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
            alloc: PassedAlloc,
            growth: Growth,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime GREATER_FN_KIND: FuncParamType,
            greater_idx_val: CompareIdxValFnRT(GREATER_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_IDX_VAL: CompareIdxValFnCT(GREATER_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) IDX {
            const idx = binary_insert_location_advanced_right_bias(self.*, val, start, end_excluded, compare_ctx, COMPARE_CTX, GREATER_FN_KIND, greater_idx_val, GREATER_IDX_VAL);
            insert_one_with_growth(self, idx, val, growth, alloc);
            return idx;
        }
        pub fn binary_insert_advanced_left_bias(
            self: *List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
            alloc: PassedAlloc,
            growth: Growth,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime LESS_THAN_FN_KIND: FuncParamType,
            less_than_idx_val: CompareIdxValFnRT(LESS_THAN_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime LESS_THAN_IDX_VAL: CompareIdxValFnCT(LESS_THAN_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) IDX {
            const idx = binary_insert_location_advanced_left_bias(self.*, val, start, end_excluded, compare_ctx, COMPARE_CTX, LESS_THAN_FN_KIND, less_than_idx_val, LESS_THAN_IDX_VAL);
            insert_one_with_growth(self, idx, val, growth, alloc);
            return idx;
        }
        pub fn binary_insert_in_range(
            self: *List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
            alloc: PassedAlloc,
            greater_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) IDX {
            const idx = binary_insert_location_in_range(self.*, val, start, end_excluded, greater_idx_val);
            insert_one_with_growth(self, idx, val, .GROW_BY_25_PERCENT, alloc);
            return idx;
        }
        pub fn binary_insert(
            self: *List,
            val: ELEM,
            alloc: PassedAlloc,
            greater_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) IDX {
            const idx = binary_insert_location(self.*, val, greater_idx_val);
            insert_one_with_growth(self, idx, val, .GROW_BY_25_PERCENT, alloc);
            return idx;
        }
        pub fn binary_insert_in_range_implicit(
            self: *List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
            alloc: PassedAlloc,
        ) IDX {
            const idx = binary_insert_location_in_range_implicit(self.*, val, start, end_excluded);
            insert_one_with_growth(self, idx, val, .GROW_BY_25_PERCENT, alloc);
            return idx;
        }
        pub fn binary_insert_implicit(
            self: *List,
            val: ELEM,
            alloc: PassedAlloc,
        ) IDX {
            const idx = binary_insert_location_implicit(self.*, val);
            insert_one_with_growth(self, idx, val, .GROW_BY_25_PERCENT, alloc);
            return idx;
        }
        pub fn binary_insert_in_range_assume_cap(
            self: *List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
            greater_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) IDX {
            const idx = binary_insert_location_in_range(self.*, val, start, end_excluded, greater_idx_val);
            insert_one_assume_cap(self, idx, val);
            return idx;
        }
        pub fn binary_insert_assume_cap(
            self: *List,
            val: ELEM,
            greater_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) IDX {
            const idx = binary_insert_location(self.*, val, greater_idx_val);
            insert_one_assume_cap(self, idx, val);
            return idx;
        }
        pub fn binary_insert_in_range_implicit_assume_cap(
            self: *List,
            val: ELEM,
            start: IDX,
            end_excluded: IDX,
        ) IDX {
            const idx = binary_insert_location_in_range_implicit(self.*, val, start, end_excluded);
            insert_one_assume_cap(self, idx, val);
            return idx;
        }
        pub fn binary_insert_implicit_assume_cap(
            self: *List,
            val: ELEM,
        ) IDX {
            const idx = binary_insert_location_implicit(self.*, val);
            insert_one_assume_cap(self, idx, val);
            return idx;
        }

        //*****************
        // SORTING
        //*****************

        pub fn median_index_of_3_advanced(
            self: List,
            idxs: [3]IDX,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime COMPARE_FN_KIND: FuncParamType,
            greater_than_idx_idx: CompareIdxIdxFnRT(COMPARE_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_IDX: CompareIdxIdxFnCT(COMPARE_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) IDX {
            var idxs_ = idxs;
            var tmp: IDX = undefined;
            // if (idxs[1] < idxs[0]) {
            if (eval_compare_idx_idx(self, idxs_[0], idxs_[1], COMPARE_FN_KIND, compare_ctx, COMPARE_CTX, greater_than_idx_idx, GREATER_THAN_IDX_IDX)) {
                tmp = idxs_[0];
                idxs_[0] = idxs_[1];
                idxs_[1] = tmp;
            }
            // if (idxs[2] < idxs[0]) {
            if (eval_compare_idx_idx(self, idxs_[0], idxs_[2], COMPARE_FN_KIND, compare_ctx, COMPARE_CTX, greater_than_idx_idx, GREATER_THAN_IDX_IDX)) {
                tmp = idxs_[0];
                idxs_[0] = idxs_[2];
                idxs_[2] = tmp;
            }
            // if (idxs[2] < idxs[1]) {
            if (eval_compare_idx_idx(self, idxs_[1], idxs_[2], COMPARE_FN_KIND, compare_ctx, COMPARE_CTX, greater_than_idx_idx, GREATER_THAN_IDX_IDX)) {
                return idxs_[2];
            }
            return idxs_[1];
        }
        pub fn median_index_of_3(self: List, idxs: [3]IDX, greater_than_idx_idx: *const fn (List, IDX, IDX, void, void) bool) IDX {
            return self.median_index_of_3_advanced(idxs, {}, {}, .RUNTIME_FN_PTR, greater_than_idx_idx, {});
        }

        fn build_heap_within_range_internal(
            self: List,
            heap_first_idx: IDX,
            heap_last_idx_exclusive: IDX,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime COMPARE_IDX_IDX_FN_KIND: FuncParamType,
            higher_in_heap_idx_idx: CompareIdxIdxFnRT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime HIGHER_IN_HEAP_IDX_IDX: CompareIdxIdxFnCT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime COMPARE_IDX_VAL_FN_KIND: FuncParamType,
            higher_in_heap_idx_val: CompareIdxValFnRT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime HIGHER_IN_HEAP_IDX_VAL: CompareIdxValFnCT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) void {
            const heap_len = heap_last_idx_exclusive - heap_first_idx;
            if (heap_len < 2) return;
            const position_of_first_elem_with_no_children = heap_len >> 1;
            var curr_parent_idx = heap_first_idx + position_of_first_elem_with_no_children;
            while (curr_parent_idx > heap_first_idx) {
                curr_parent_idx -= 1;
                heap_sift_down_within_range_internal(self, heap_first_idx, heap_len, curr_parent_idx, compare_ctx, COMPARE_CTX, COMPARE_IDX_IDX_FN_KIND, higher_in_heap_idx_idx, HIGHER_IN_HEAP_IDX_IDX, COMPARE_IDX_VAL_FN_KIND, higher_in_heap_idx_val, HIGHER_IN_HEAP_IDX_VAL);
            }
        }

        fn heap_sift_down_within_range_internal(
            self: List,
            heap_first_idx: IDX,
            heap_len: IDX,
            idx: IDX,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime COMPARE_IDX_IDX_FN_KIND: FuncParamType,
            higher_in_heap_idx_idx: CompareIdxIdxFnRT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime HIGHER_IN_HEAP_IDX_IDX: CompareIdxIdxFnCT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime COMPARE_IDX_VAL_FN_KIND: FuncParamType,
            higher_in_heap_idx_val: CompareIdxValFnRT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime HIGHER_IN_HEAP_IDX_VAL: CompareIdxValFnCT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) void {
            var hole_idx: IDX = idx;
            var hole_n: IDX = idx - heap_first_idx;
            const target_val = self.get(idx);
            const half_len = heap_len >> 1;
            while (hole_n < half_len) {
                var highest_child_n = (hole_n << 1) | 1; // Left child relative index
                var highest_child_idx = heap_first_idx + highest_child_n; // Left child absolute index
                const right_child_n = highest_child_n + 1;
                if (right_child_n < heap_len) {
                    const right_child_idx = highest_child_idx + 1;
                    if (eval_compare_idx_idx(self, right_child_idx, highest_child_idx, COMPARE_IDX_IDX_FN_KIND, compare_ctx, COMPARE_CTX, higher_in_heap_idx_idx, HIGHER_IN_HEAP_IDX_IDX)) {
                        highest_child_n = right_child_n;
                        highest_child_idx = right_child_idx;
                    }
                }
                if (!eval_compare_idx_val(self, highest_child_idx, target_val, COMPARE_IDX_VAL_FN_KIND, compare_ctx, COMPARE_CTX, higher_in_heap_idx_val, HIGHER_IN_HEAP_IDX_VAL)) {
                    break;
                }
                self.move_one_overwrite(highest_child_idx, hole_idx);
                hole_idx = highest_child_idx;
                hole_n = highest_child_n;
            }
            self.set(hole_idx, target_val);
        }
        pub inline fn heap_sift_down_within_range_avanced(
            self: List,
            heap_first_idx: IDX,
            heap_len: IDX,
            idx: IDX,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime COMPARE_IDX_IDX_FN_KIND: FuncParamType,
            higher_in_heap_idx_idx: CompareIdxIdxFnRT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime HIGHER_IN_HEAP_IDX_IDX: CompareIdxIdxFnCT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime COMPARE_IDX_VAL_FN_KIND: FuncParamType,
            higher_in_heap_idx_val: CompareIdxValFnRT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime HIGHER_IN_HEAP_IDX_VAL: CompareIdxValFnCT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) void {
            heap_sift_down_within_range_internal(self, heap_first_idx, heap_len, idx, compare_ctx, COMPARE_CTX, COMPARE_IDX_IDX_FN_KIND, higher_in_heap_idx_idx, HIGHER_IN_HEAP_IDX_IDX, COMPARE_IDX_VAL_FN_KIND, higher_in_heap_idx_val, HIGHER_IN_HEAP_IDX_VAL);
        }
        pub inline fn heap_sift_down_avanced(
            self: List,
            idx: IDX,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime COMPARE_IDX_IDX_FN_KIND: FuncParamType,
            higher_in_heap_idx_idx: CompareIdxIdxFnRT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime HIGHER_IN_HEAP_IDX_IDX: CompareIdxIdxFnCT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime COMPARE_IDX_VAL_FN_KIND: FuncParamType,
            higher_in_heap_idx_val: CompareIdxValFnRT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime HIGHER_IN_HEAP_IDX_VAL: CompareIdxValFnCT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) void {
            heap_sift_down_within_range_internal(self, 0, get_len(
                self,
            ), idx, compare_ctx, COMPARE_CTX, COMPARE_IDX_IDX_FN_KIND, higher_in_heap_idx_idx, HIGHER_IN_HEAP_IDX_IDX, COMPARE_IDX_VAL_FN_KIND, higher_in_heap_idx_val, HIGHER_IN_HEAP_IDX_VAL);
        }
        pub inline fn heap_sift_down_within_range(
            self: List,
            heap_first_idx: IDX,
            heap_len: IDX,
            idx: IDX,
            higher_in_heap_idx_idx: *const fn (List, IDX, IDX, void, void) bool,
            higher_in_heap_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) void {
            heap_sift_down_within_range_internal(self, heap_first_idx, heap_len, idx, {}, {}, .RUNTIME_FN_PTR, higher_in_heap_idx_idx, {}, .RUNTIME_FN_PTR, higher_in_heap_idx_val, {});
        }
        pub inline fn heap_sift_down(
            self: List,
            idx: IDX,
            higher_in_heap_idx_idx: *const fn (List, IDX, IDX, void, void) bool,
            higher_in_heap_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) void {
            heap_sift_down_within_range_internal(self, 0, get_len(
                self,
            ), idx, {}, {}, .RUNTIME_FN_PTR, higher_in_heap_idx_idx, {}, .RUNTIME_FN_PTR, higher_in_heap_idx_val, {});
        }
        // TODO more heap operations

        pub inline fn build_heap_within_range_advanced(
            self: List,
            start: IDX,
            end_excluded: IDX,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime COMPARE_IDX_IDX_FN_KIND: FuncParamType,
            higher_in_heap_idx_idx: CompareIdxIdxFnRT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime HIGHER_IN_HEAP_IDX_IDX: CompareIdxIdxFnCT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime COMPARE_IDX_VAL_FN_KIND: FuncParamType,
            higher_in_heap_idx_val: CompareIdxValFnRT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime HIGHER_IN_HEAP_IDX_VAL: CompareIdxValFnCT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) void {
            assert_valid_range(self, start, end_excluded, @src());
            if (start == end_excluded) return;
            build_heap_within_range_internal(self, start, end_excluded, compare_ctx, COMPARE_CTX, COMPARE_IDX_IDX_FN_KIND, higher_in_heap_idx_idx, HIGHER_IN_HEAP_IDX_IDX, COMPARE_IDX_VAL_FN_KIND, higher_in_heap_idx_val, HIGHER_IN_HEAP_IDX_VAL);
        }

        pub inline fn build_heap_advanced(
            self: List,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime COMPARE_IDX_IDX_FN_KIND: FuncParamType,
            higher_in_heap_idx_idx: CompareIdxIdxFnRT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime HIGHER_IN_HEAP_IDX_IDX: CompareIdxIdxFnCT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime COMPARE_IDX_VAL_FN_KIND: FuncParamType,
            higher_in_heap_idx_val: CompareIdxValFnRT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime HIGHER_IN_HEAP_IDX_VAL: CompareIdxValFnCT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) void {
            if (get_len(
                self,
            ) < 2) return;
            build_heap_within_range_internal(self, 0, get_len(
                self,
            ), compare_ctx, COMPARE_CTX, COMPARE_IDX_IDX_FN_KIND, higher_in_heap_idx_idx, HIGHER_IN_HEAP_IDX_IDX, COMPARE_IDX_VAL_FN_KIND, higher_in_heap_idx_val, HIGHER_IN_HEAP_IDX_VAL);
        }

        pub inline fn build_heap_within_range(
            self: List,
            start: IDX,
            end_excluded: IDX,
            higher_in_heap_idx_idx: *const fn (List, IDX, IDX, void, void) bool,
            higher_in_heap_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) void {
            assert_valid_range(self, start, end_excluded, @src());
            if (start == end_excluded) return;
            build_heap_within_range_internal(self, start, end_excluded, {}, {}, .RUNTIME_FN_PTR, higher_in_heap_idx_idx, {}, .RUNTIME_FN_PTR, higher_in_heap_idx_val, {});
        }

        pub inline fn build_heap(
            self: List,
            higher_in_heap_idx_idx: *const fn (List, IDX, IDX, void, void) bool,
            higher_in_heap_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) void {
            if (get_len(
                self,
            ) < 2) return;
            build_heap_within_range_internal(self, 0, get_len(
                self,
            ), {}, {}, .RUNTIME_FN_PTR, higher_in_heap_idx_idx, {}, .RUNTIME_FN_PTR, higher_in_heap_idx_val, {});
        }

        fn is_range_a_valid_heap_internal(
            self: List,
            heap_first_idx: IDX,
            heap_last_idx_exclusive: IDX,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime COMPARE_IDX_IDX_FN_KIND: FuncParamType,
            higher_in_heap_idx_idx: CompareIdxIdxFnRT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime HIGHER_IN_HEAP_IDX_IDX: CompareIdxIdxFnCT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) bool {
            const heap_len = heap_last_idx_exclusive - heap_first_idx;
            if (heap_len < 2) return true;
            var child_n: IDX = 1;
            while (child_n < heap_len) : (child_n += 1) {
                const parent_n = (child_n - 1) >> 1;
                const child_idx = heap_first_idx + child_n;
                const parent_idx = heap_first_idx + parent_n;
                if (eval_compare_idx_idx(self, child_idx, parent_idx, COMPARE_IDX_IDX_FN_KIND, compare_ctx, COMPARE_CTX, higher_in_heap_idx_idx, HIGHER_IN_HEAP_IDX_IDX)) {
                    return false;
                }
            }
            return true;
        }
        pub fn is_range_a_valid_heap_advanced(
            self: List,
            heap_first_idx: IDX,
            heap_last_idx_exclusive: IDX,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime COMPARE_IDX_IDX_FN_KIND: FuncParamType,
            higher_in_heap_idx_idx: CompareIdxIdxFnRT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime HIGHER_IN_HEAP_IDX_IDX: CompareIdxIdxFnCT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) bool {
            assert_valid_range(self, heap_first_idx, heap_last_idx_exclusive, @src());
            return is_range_a_valid_heap_internal(self, heap_first_idx, heap_last_idx_exclusive, compare_ctx, COMPARE_CTX, COMPARE_IDX_IDX_FN_KIND, higher_in_heap_idx_idx, HIGHER_IN_HEAP_IDX_IDX);
        }
        pub fn is_a_valid_heap_advanced(
            self: List,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime COMPARE_IDX_IDX_FN_KIND: FuncParamType,
            higher_in_heap_idx_idx: CompareIdxIdxFnRT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime HIGHER_IN_HEAP_IDX_IDX: CompareIdxIdxFnCT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) bool {
            return is_range_a_valid_heap_internal(self, 0, get_len(
                self,
            ), compare_ctx, COMPARE_CTX, COMPARE_IDX_IDX_FN_KIND, higher_in_heap_idx_idx, HIGHER_IN_HEAP_IDX_IDX);
        }
        pub fn is_range_a_valid_heap(
            self: List,
            heap_first_idx: IDX,
            heap_last_idx_exclusive: IDX,
            greater_than_idx_idx: *const fn (List, IDX, IDX, void, void) bool,
        ) bool {
            assert_valid_range(self, heap_first_idx, heap_last_idx_exclusive, @src());
            return is_range_a_valid_heap_internal(self, heap_first_idx, heap_last_idx_exclusive, {}, {}, .RUNTIME_FN_PTR, greater_than_idx_idx, {});
        }
        pub fn is_a_valid_heap(
            self: List,
            greater_than_idx_idx: *const fn (List, IDX, IDX, void, void) bool,
        ) bool {
            return is_range_a_valid_heap_internal(self, 0, get_len(
                self,
            ), {}, {}, .RUNTIME_FN_PTR, greater_than_idx_idx, {});
        }

        pub fn is_range_sorted_advanced(
            self: List,
            start: IDX,
            end_exclusive: IDX,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime GREATER_IDX_IDX_FN_KIND: FuncParamType,
            greater_than_idx_idx: CompareIdxIdxFnRT(GREATER_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_IDX: CompareIdxIdxFnCT(GREATER_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) bool {
            assert_valid_range(self, start, end_exclusive, @src());
            const len = end_exclusive - start;
            if (len < 2) return true;
            var left_idx = start;
            var right_idx = left_idx + 1;
            while (true) {
                if (eval_compare_idx_idx(
                    self,
                    left_idx,
                    right_idx,
                    GREATER_IDX_IDX_FN_KIND,
                    compare_ctx,
                    COMPARE_CTX,
                    greater_than_idx_idx,
                    GREATER_THAN_IDX_IDX,
                )) return false;
                left_idx += 1;
                right_idx += 1;
                if (right_idx >= end_exclusive) return true;
            }
        }

        pub inline fn is_sorted_advanced(
            self: List,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime GREATER_IDX_IDX_FN_KIND: FuncParamType,
            greater_than_idx_idx: CompareIdxIdxFnRT(GREATER_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_IDX: CompareIdxIdxFnCT(GREATER_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) bool {
            return self.is_range_sorted_advanced(0, get_len(
                self,
            ), compare_ctx, COMPARE_CTX, GREATER_IDX_IDX_FN_KIND, greater_than_idx_idx, GREATER_THAN_IDX_IDX);
        }

        pub inline fn is_sorted(self: List, greater_than_idx_idx: *const fn (List, IDX, IDX, void, void) bool) bool {
            return self.is_range_sorted_advanced(0, get_len(
                self,
            ), {}, {}, .RUNTIME_FN_PTR, greater_than_idx_idx, {});
        }

        pub inline fn is_range_sorted(self: List, start: IDX, end_exclusive: IDX, greater_than_idx_idx: *const fn (List, IDX, IDX, void, void) bool) bool {
            return self.is_range_sorted_advanced(start, end_exclusive, {}, {}, .RUNTIME_FN_PTR, greater_than_idx_idx, {});
        }

        pub fn heapsort_range_advanced(
            self: List,
            start: IDX,
            end_exclusive: IDX,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime COMPARE_IDX_IDX_FN_KIND: FuncParamType,
            greater_than_idx_idx: CompareIdxIdxFnRT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_IDX: CompareIdxIdxFnCT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime COMPARE_IDX_VAL_FN_KIND: FuncParamType,
            greater_than_idx_val: CompareIdxValFnRT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_VAL: CompareIdxValFnCT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) void {
            assert_valid_range(self, start, end_exclusive, @src());
            var heap_len = end_exclusive - start;
            if (heap_len < 2) return;
            build_heap_within_range_internal(self, start, end_exclusive, compare_ctx, COMPARE_CTX, COMPARE_IDX_IDX_FN_KIND, greater_than_idx_idx, GREATER_THAN_IDX_IDX, COMPARE_IDX_VAL_FN_KIND, greater_than_idx_val, GREATER_THAN_IDX_VAL);
            var heap_last_idx = end_exclusive - 1;
            while (heap_len > 2) {
                self.swap(start, heap_last_idx);
                heap_last_idx -= 1;
                heap_len -= 1;
                heap_sift_down_within_range_internal(self, start, heap_len, start, compare_ctx, COMPARE_CTX, COMPARE_IDX_IDX_FN_KIND, greater_than_idx_idx, GREATER_THAN_IDX_IDX, COMPARE_IDX_VAL_FN_KIND, greater_than_idx_val, GREATER_THAN_IDX_VAL);
            }
            self.swap(start, start + 1);
        }

        pub inline fn heapsort_advanced(
            self: List,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime COMPARE_IDX_IDX_FN_KIND: FuncParamType,
            greater_than_idx_idx: CompareIdxIdxFnRT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_IDX: CompareIdxIdxFnCT(COMPARE_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime COMPARE_IDX_VAL_FN_KIND: FuncParamType,
            greater_than_idx_val: CompareIdxValFnRT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_VAL: CompareIdxValFnCT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) void {
            self.heapsort_range_advanced(0, get_len(
                self,
            ), compare_ctx, COMPARE_CTX, COMPARE_IDX_IDX_FN_KIND, greater_than_idx_idx, GREATER_THAN_IDX_IDX, COMPARE_IDX_VAL_FN_KIND, greater_than_idx_val, GREATER_THAN_IDX_VAL);
        }

        pub fn heapsort_range(
            self: List,
            start: IDX,
            end_exclusive: IDX,
            greater_than_idx_idx: *const fn (List, IDX, IDX, void, void) bool,
            greater_than_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) void {
            self.heapsort_range_advanced(start, end_exclusive, {}, {}, .RUNTIME_FN_PTR, greater_than_idx_idx, {}, .RUNTIME_FN_PTR, greater_than_idx_val, {});
        }

        pub fn heapsort_range_implicit(
            self: List,
            start: IDX,
            end_exclusive: IDX,
        ) void {
            self.heapsort_range_advanced(start, end_exclusive, {}, {}, .COMPTIME_FN_BODY, {}, gt_idx_idx_implicit, .COMPTIME_FN_BODY, {}, gt_idx_val_implicit);
        }

        pub inline fn heapsort(
            self: List,
            greater_than_idx_idx: *const fn (List, IDX, IDX, void, void) bool,
            greater_than_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) void {
            self.heapsort_advanced({}, {}, .RUNTIME_FN_PTR, greater_than_idx_idx, {}, .RUNTIME_FN_PTR, greater_than_idx_val, {});
        }
        pub inline fn heapsort_implicit(
            self: List,
        ) void {
            self.heapsort_advanced({}, {}, .COMPTIME_FN_BODY, {}, gt_idx_idx_implicit, .COMPTIME_FN_BODY, {}, gt_idx_val_implicit);
        }

        pub fn insertion_sort_range_advanced(
            self: List,
            start: IDX,
            end_exclusive: IDX,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime COMPARE_IDX_VAL_FN_KIND: FuncParamType,
            greater_than_idx_val: CompareIdxValFnRT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_VAL: CompareIdxValFnCT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) void {
            assert_valid_range(self, start, end_exclusive, @src());
            const len = end_exclusive - start;
            if (len < 2) return;
            var idx_to_sort: IDX = start + 1;
            var idx_right: IDX = undefined;
            var idx_left: IDX = undefined;
            var val_to_sort: ELEM = undefined;
            while (true) {
                val_to_sort = self.get(idx_to_sort);
                idx_right = idx_to_sort;
                inner: while (true) {
                    idx_left = idx_right - 1;
                    if (eval_compare_idx_val(self, idx_left, val_to_sort, COMPARE_IDX_VAL_FN_KIND, compare_ctx, COMPARE_CTX, greater_than_idx_val, GREATER_THAN_IDX_VAL)) {
                        self.move_one_overwrite(idx_left, idx_right);
                        idx_right = idx_left;
                    } else {
                        break :inner;
                    }
                    if (idx_left == start) {
                        break :inner;
                    }
                }
                if (idx_right != idx_to_sort) {
                    self.set(idx_right, val_to_sort);
                }
                idx_to_sort += 1;
                if (idx_to_sort == end_exclusive) {
                    return;
                }
            }
        }

        pub inline fn insertion_sort_advanced(
            self: List,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime COMPARE_IDX_VAL_FN_KIND: FuncParamType,
            greater_than_idx_val: CompareIdxValFnRT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_VAL: CompareIdxValFnCT(COMPARE_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) void {
            self.insertion_sort_range_advanced(0, get_len(
                self,
            ), compare_ctx, COMPARE_CTX, COMPARE_IDX_VAL_FN_KIND, greater_than_idx_val, GREATER_THAN_IDX_VAL);
        }

        pub inline fn insertion_sort_range(self: List, start: IDX, end_exclusive: IDX, greater_than_idx_val: *const fn (List, IDX, ELEM, void, void) bool) void {
            self.insertion_sort_range_advanced(start, end_exclusive, {}, {}, .RUNTIME_FN_PTR, greater_than_idx_val, {});
        }
        pub inline fn insertion_sort_range_implicit(self: List, start: IDX, end_exclusive: IDX) void {
            self.insertion_sort_range_advanced(start, end_exclusive, {}, {}, .COMPTIME_FN_BODY, {}, gt_idx_val_implicit);
        }

        pub inline fn insertion_sort(self: List, greater_than_idx_val: *const fn (List, IDX, ELEM, void, void) bool) void {
            self.insertion_sort_range_advanced(0, get_len(self), {}, {}, .RUNTIME_FN_PTR, greater_than_idx_val, {});
        }
        pub inline fn insertion_sort_implicit(self: List) void {
            self.insertion_sort_range_advanced(0, get_len(self), {}, {}, .COMPTIME_FN_BODY, {}, gt_idx_val_implicit);
        }

        const PartitionResult = struct {
            sub_partition_left_hi: IDX,
            sub_partition_right_lo: IDX,
        };

        pub fn QuicksortPartition(comptime DEGENERATE_FALLBACK: bool) type {
            return struct {
                lo_idx: IDX,
                hi_idx: IDX,
                budget: if (DEGENERATE_FALLBACK) IDX else void = if (DEGENERATE_FALLBACK) undefined else {},

                pub fn new(lo: IDX, hi: IDX, budget: IDX) @This() {
                    var this = @This(){
                        .lo_idx = lo,
                        .hi_idx = hi,
                    };
                    if (comptime DEGENERATE_FALLBACK) {
                        this.budget = budget;
                    }
                    return this;
                }

                pub inline fn empty(partition: @This()) bool {
                    return partition.lo_idx > partition.hi_idx;
                }

                pub inline fn len(partition: @This()) IDX {
                    return (partition.hi_idx + 1) - partition.lo_idx;
                }
            };
        }

        fn sort_partition_median_of_3(
            self: List,
            first: IDX,
            last: IDX,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime COMPARE_FN_KIND: FuncParamType,
            greater_than_idx_idx: CompareIdxIdxFnRT(COMPARE_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_IDX: CompareIdxIdxFnCT(COMPARE_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) IdxElemPair {
            const len = (last + 1) - first;
            const mid = first + (len >> 1);
            const unsorted_idxs = [3]IDX{ first, mid, last };
            const med_idx = self.median_index_of_3_advanced(unsorted_idxs, compare_ctx, COMPARE_CTX, COMPARE_FN_KIND, greater_than_idx_idx, GREATER_THAN_IDX_IDX);
            return .{ med_idx, self.get(med_idx) };
        }

        fn sort_partition_hoare(
            self: List,
            first: IDX,
            last: IDX,
            comptime COUNT_PIVOT_DUPES: bool,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime LESSER_IDX_VAL_FN_KIND: FuncParamType,
            less_than_idx_val: CompareIdxValFnRT(LESSER_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime LESS_THAN_IDX_VAL: CompareIdxValFnCT(LESSER_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_IDX_VAL_FN_KIND: FuncParamType,
            greater_than_idx_val: CompareIdxValFnRT(GREATER_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_VAL: CompareIdxValFnCT(GREATER_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_IDX_IDX_FN_KIND: FuncParamType,
            greater_than_idx_idx: CompareIdxIdxFnRT(GREATER_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_IDX: CompareIdxIdxFnCT(GREATER_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime EQUAL_IDX_VAL_FN_KIND: FuncParamType,
            equal_idx_val: CompareIdxValFnRT(EQUAL_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime EQUAL_IDX_VAL: CompareIdxValFnCT(EQUAL_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) if (COUNT_PIVOT_DUPES) struct { PartitionResult, IDX } else PartitionResult {
            const median_idx, const pivot_elem = sort_partition_median_of_3(self, first, last, compare_ctx, COMPARE_CTX, GREATER_IDX_IDX_FN_KIND, greater_than_idx_idx, GREATER_THAN_IDX_IDX);
            self.swap_already_have_b(first, median_idx, pivot_elem);
            var left_idx = first;
            var right_idx = last;
            var pivot_dupes: if (COUNT_PIVOT_DUPES) IDX else void = if (COUNT_PIVOT_DUPES) 0 else {};
            while (true) {
                while (eval_compare_idx_val(self, left_idx, pivot_elem, LESSER_IDX_VAL_FN_KIND, compare_ctx, COMPARE_CTX, less_than_idx_val, LESS_THAN_IDX_VAL)) {
                    left_idx += 1;
                }
                if (comptime COUNT_PIVOT_DUPES) {
                    const is_dupe = eval_compare_idx_val(self, left_idx, pivot_elem, EQUAL_IDX_VAL_FN_KIND, compare_ctx, COMPARE_CTX, equal_idx_val, EQUAL_IDX_VAL);
                    pivot_dupes += @as(IDX, @intCast(@intFromBool(is_dupe)));
                }
                while (eval_compare_idx_val(self, right_idx, pivot_elem, GREATER_IDX_VAL_FN_KIND, compare_ctx, COMPARE_CTX, greater_than_idx_val, GREATER_THAN_IDX_VAL)) {
                    right_idx -= 1;
                }
                if (comptime COUNT_PIVOT_DUPES) {
                    const is_dupe = eval_compare_idx_val(self, right_idx, pivot_elem, EQUAL_IDX_VAL_FN_KIND, compare_ctx, COMPARE_CTX, equal_idx_val, EQUAL_IDX_VAL);
                    pivot_dupes += @as(IDX, @intCast(@intFromBool(is_dupe)));
                }
                if (left_idx >= right_idx) break;
                self.swap(left_idx, right_idx);
                left_idx += 1;
                right_idx -= 1;
            }
            if (comptime COUNT_PIVOT_DUPES) {
                return .{
                    PartitionResult{
                        .sub_partition_left_hi = right_idx,
                        .sub_partition_right_lo = right_idx + 1,
                    },
                    pivot_dupes,
                };
            } else {
                return PartitionResult{
                    .sub_partition_left_hi = right_idx,
                    .sub_partition_right_lo = right_idx + 1,
                };
            }
        }

        fn quicksort_partition_dutch_flag(
            self: List,
            first: IDX,
            last: IDX,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime LESSER_IDX_VAL_FN_KIND: FuncParamType,
            less_than_idx_val: CompareIdxValFnRT(LESSER_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime LESS_THAN_IDX_VAL: CompareIdxValFnCT(LESSER_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_IDX_VAL_FN_KIND: FuncParamType,
            greater_than_idx_val: CompareIdxValFnRT(GREATER_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_VAL: CompareIdxValFnCT(GREATER_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_IDX_IDX_FN_KIND: FuncParamType,
            greater_than_idx_idx: CompareIdxIdxFnRT(GREATER_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_IDX: CompareIdxIdxFnCT(GREATER_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) PartitionResult {
            const median_idx, const pivot_elem = sort_partition_median_of_3(self, first, last, compare_ctx, COMPARE_CTX, GREATER_IDX_IDX_FN_KIND, greater_than_idx_idx, GREATER_THAN_IDX_IDX);
            self.swap_already_have_b(first, median_idx, pivot_elem);
            var smallest_idx_with_same_order_as_pivot = first;
            var check_idx = first;
            var largest_idx_with_same_order_as_pivot = last;
            while (check_idx <= largest_idx_with_same_order_as_pivot) {
                if (eval_compare_idx_val(self, check_idx, pivot_elem, LESSER_IDX_VAL_FN_KIND, compare_ctx, COMPARE_CTX, less_than_idx_val, LESS_THAN_IDX_VAL)) {
                    self.swap(smallest_idx_with_same_order_as_pivot, check_idx);
                    smallest_idx_with_same_order_as_pivot += 1;
                    check_idx += 1;
                } else if (eval_compare_idx_val(self, check_idx, pivot_elem, GREATER_IDX_VAL_FN_KIND, compare_ctx, COMPARE_CTX, greater_than_idx_val, GREATER_THAN_IDX_VAL)) {
                    self.swap(largest_idx_with_same_order_as_pivot, check_idx);
                    largest_idx_with_same_order_as_pivot -= 1;
                } else {
                    check_idx += 1;
                }
            }
            return PartitionResult{
                .sub_partition_left_hi = smallest_idx_with_same_order_as_pivot - @as(IDX, @intCast(@intFromBool(smallest_idx_with_same_order_as_pivot > first))),
                .sub_partition_right_lo = largest_idx_with_same_order_as_pivot + 1,
            };
        }

        pub fn quicksort_range_advanced(
            self: List,
            start: IDX,
            end_excluded: IDX,
            comptime SETTINGS: QuicksortSettings,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime LESSER_IDX_VAL_FN_KIND: FuncParamType,
            less_than_idx_val: CompareIdxValFnRT(LESSER_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime LESS_THAN_IDX_VAL: CompareIdxValFnCT(LESSER_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_IDX_IDX_FN_KIND: FuncParamType,
            greater_than_idx_idx: CompareIdxIdxFnRT(GREATER_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_IDX: CompareIdxIdxFnCT(GREATER_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_IDX_VAL_FN_KIND: FuncParamType,
            greater_than_idx_val: CompareIdxValFnRT(GREATER_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_VAL: CompareIdxValFnCT(GREATER_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime EQUAL_IDX_VAL_FN_KIND: FuncParamType,
            equal_idx_val: CompareIdxValFnRT(EQUAL_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime EQUAL_IDX_VAL: CompareIdxValFnCT(EQUAL_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) void {
            assert_valid_range(self, start, end_excluded, @src());
            const len = end_excluded - start;
            if (len < 2) return;
            const last = end_excluded - 1;
            assert_stack_can_support_sort_len(SETTINGS, len, @src());
            const Partition = QuicksortPartition(SETTINGS.FALLBACK_WHEN_DEGENERATE);
            const degenerate_limit: IDX = if (comptime SETTINGS.FALLBACK_WHEN_DEGENERATE) (SETTINGS.DEGENERATE_DETECTION_FACTOR * @as(IDX, @intCast(math.log2_int(IDX, len)))) else math.maxInt(IDX);
            var stack: [SETTINGS.QUICKSORT_MAX_STACK]Partition = undefined;
            stack[0] = Partition.new(start, last, degenerate_limit);
            var stack_len: u8 = 1;
            var force_3_way = if (SETTINGS.SAME_ORDER_EXPECTATIONS == .DYNAMIC_BASED_ON_SAME_ORDER_DENSITY) false else {};
            var force_3_way_counter = if (SETTINGS.SAME_ORDER_EXPECTATIONS == .DYNAMIC_BASED_ON_SAME_ORDER_DENSITY) @as(IDX, 0) else {};
            next_partition: while (stack_len > 0) {
                stack_len -= 1;
                const part = stack[stack_len];
                if (comptime SETTINGS.FALLBACK_WHEN_DEGENERATE) {
                    if (part.budget <= 0) {
                        if (len <= SETTINGS.FALLBACK_WHEN_DEGENERATE_INSERTION_SORT_MAX_INPUT_LEN) {
                            return insertion_sort_range_advanced(
                                self,
                                start,
                                end_excluded,
                                compare_ctx,
                                COMPARE_CTX,
                                GREATER_IDX_VAL_FN_KIND,
                                greater_than_idx_val,
                                GREATER_THAN_IDX_VAL,
                            );
                        } else {
                            return heapsort_range_advanced(
                                self,
                                start,
                                end_excluded,
                                compare_ctx,
                                COMPARE_CTX,
                                GREATER_IDX_IDX_FN_KIND,
                                greater_than_idx_idx,
                                GREATER_THAN_IDX_IDX,
                                GREATER_IDX_VAL_FN_KIND,
                                greater_than_idx_val,
                                GREATER_THAN_IDX_VAL,
                            );
                        }
                    }
                }
                assert_with_reason(!part.empty(), @src(), "it should be impossible to have an empty partition here", .{});
                if (part.len() <= SETTINGS.QUICKSORT_TO_INSERTION_THRESHOLD) {
                    insertion_sort_range_advanced(
                        self,
                        part.lo_idx,
                        part.hi_idx + 1,
                        compare_ctx,
                        COMPARE_CTX,
                        GREATER_IDX_VAL_FN_KIND,
                        greater_than_idx_val,
                        GREATER_THAN_IDX_VAL,
                    );
                    continue :next_partition;
                }
                const partition_result = switch (comptime SETTINGS.SAME_ORDER_EXPECTATIONS) {
                    .MANY_ITEMS_WITH_SAME_ORDER_LIKELY, .USE_DUTCH_FLAG_3_WAY_PARTITION => quicksort_partition_dutch_flag(
                        self,
                        part.lo_idx,
                        part.hi_idx,
                        compare_ctx,
                        COMPARE_CTX,
                        LESSER_IDX_VAL_FN_KIND,
                        less_than_idx_val,
                        LESS_THAN_IDX_VAL,
                        GREATER_IDX_VAL_FN_KIND,
                        greater_than_idx_val,
                        GREATER_THAN_IDX_VAL,
                        GREATER_IDX_IDX_FN_KIND,
                        greater_than_idx_idx,
                        GREATER_THAN_IDX_IDX,
                    ),
                    .MANY_ITEMS_WITH_SAME_ORDER_RARE_OR_IMPOSSIBLE, .USE_HOARE_2_WAY_PARTITION => sort_partition_hoare(
                        self,
                        part.lo_idx,
                        part.hi_idx,
                        false,
                        compare_ctx,
                        COMPARE_CTX,
                        LESSER_IDX_VAL_FN_KIND,
                        less_than_idx_val,
                        LESS_THAN_IDX_VAL,
                        GREATER_IDX_VAL_FN_KIND,
                        greater_than_idx_val,
                        GREATER_THAN_IDX_VAL,
                        GREATER_IDX_IDX_FN_KIND,
                        greater_than_idx_idx,
                        GREATER_THAN_IDX_IDX,
                        EQUAL_IDX_VAL_FN_KIND,
                        equal_idx_val,
                        EQUAL_IDX_VAL,
                    ),
                    .DYNAMIC_BASED_ON_SAME_ORDER_DENSITY => blk: {
                        if (force_3_way) {
                            break :blk quicksort_partition_dutch_flag(
                                self,
                                part.lo_idx,
                                part.hi_idx,
                                compare_ctx,
                                COMPARE_CTX,
                                LESSER_IDX_VAL_FN_KIND,
                                less_than_idx_val,
                                LESS_THAN_IDX_VAL,
                                GREATER_IDX_VAL_FN_KIND,
                                greater_than_idx_val,
                                GREATER_THAN_IDX_VAL,
                                GREATER_IDX_IDX_FN_KIND,
                                greater_than_idx_idx,
                                GREATER_THAN_IDX_IDX,
                            );
                        } else {
                            const partition, const dupes = sort_partition_hoare(
                                self,
                                part.lo_idx,
                                part.hi_idx,
                                true,
                                compare_ctx,
                                COMPARE_CTX,
                                LESSER_IDX_VAL_FN_KIND,
                                less_than_idx_val,
                                LESS_THAN_IDX_VAL,
                                GREATER_IDX_VAL_FN_KIND,
                                greater_than_idx_val,
                                GREATER_THAN_IDX_VAL,
                                GREATER_IDX_IDX_FN_KIND,
                                greater_than_idx_idx,
                                GREATER_THAN_IDX_IDX,
                                EQUAL_IDX_VAL_FN_KIND,
                                equal_idx_val,
                                EQUAL_IDX_VAL,
                            );
                            const parent_len_float: f32 = @floatFromInt(part.len());
                            const dupes_float: f32 = @floatFromInt(dupes);
                            const density = dupes_float / parent_len_float;
                            if (density >= SETTINGS.DYNAMIC_PARTITION_SWAP_TO_3_WAY_THRESHOLD) {
                                force_3_way_counter += 1;
                                if (force_3_way_counter > SETTINGS.DYNAMIC_PARTITION_SWAP_TO_3_WAY_MAX_COUNT) {
                                    force_3_way = true;
                                }
                            }
                            break :blk partition;
                        }
                    },
                };
                const left_partition = Partition.new(part.lo_idx, partition_result.sub_partition_left_hi, if (SETTINGS.FALLBACK_WHEN_DEGENERATE) part.budget - 1 else 0);
                const right_partition = Partition.new(partition_result.sub_partition_right_lo, part.hi_idx, if (SETTINGS.FALLBACK_WHEN_DEGENERATE) part.budget - 1 else 0);
                const left_len = left_partition.len();
                const right_len = right_partition.len();
                const left_empty: u8 = @intCast(@intFromBool(left_len == 0));
                const right_empty: u8 = @intCast(@intFromBool(right_len == 0));
                const larger_partition, const larger_empty, const smaller_partition, const smaller_empty = if (left_len < right_len) .{
                    right_partition,
                    right_empty,
                    left_partition,
                    left_empty,
                } else .{
                    left_partition,
                    left_empty,
                    right_partition,
                    right_empty,
                };
                // add partitions larger first, smaller second,
                // and use the `larger_empty` and `smaller_empty` vars
                // to cull empty partitions. This ensures a stack of
                // size `log2(len) + 2` is always large enough
                stack[stack_len] = larger_partition;
                stack_len = stack_len + 1 - larger_empty;
                stack[stack_len] = smaller_partition;
                stack_len = stack_len + 1 - smaller_empty;
            }
        }
        pub fn quicksort_advanced(
            self: List,
            start: IDX,
            end_excluded: IDX,
            comptime SETTINGS: QuicksortSettings,
            compare_ctx: anytype,
            comptime COMPARE_CTX: anytype,
            comptime LESSER_IDX_VAL_FN_KIND: FuncParamType,
            less_than_idx_val: CompareIdxValFnRT(LESSER_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime LESS_THAN_IDX_VAL: CompareIdxValFnCT(LESSER_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_IDX_IDX_FN_KIND: FuncParamType,
            greater_than_idx_idx: CompareIdxIdxFnRT(GREATER_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_IDX: CompareIdxIdxFnCT(GREATER_IDX_IDX_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_IDX_VAL_FN_KIND: FuncParamType,
            greater_than_idx_val: CompareIdxValFnRT(GREATER_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime GREATER_THAN_IDX_VAL: CompareIdxValFnCT(GREATER_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime EQUAL_IDX_VAL_FN_KIND: FuncParamType,
            equal_idx_val: CompareIdxValFnRT(EQUAL_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
            comptime EQUAL_IDX_VAL: CompareIdxValFnCT(EQUAL_IDX_VAL_FN_KIND, @TypeOf(compare_ctx), @TypeOf(COMPARE_CTX)),
        ) void {
            quicksort_range_advanced(
                self,
                start,
                end_excluded,
                SETTINGS,
                compare_ctx,
                COMPARE_CTX,
                LESSER_IDX_VAL_FN_KIND,
                less_than_idx_val,
                LESS_THAN_IDX_VAL,
                GREATER_IDX_IDX_FN_KIND,
                greater_than_idx_idx,
                GREATER_THAN_IDX_IDX,
                GREATER_IDX_VAL_FN_KIND,
                greater_than_idx_val,
                GREATER_THAN_IDX_VAL,
                EQUAL_IDX_VAL_FN_KIND,
                equal_idx_val,
                EQUAL_IDX_VAL,
            );
        }
        pub fn quicksort_range(
            self: List,
            start: IDX,
            end_excluded: IDX,
            less_than_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
            greater_than_idx_idx: *const fn (List, IDX, IDX, void, void) bool,
            greater_than_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
            equal_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) void {
            quicksort_range_advanced(
                self,
                start,
                end_excluded,
                .{},
                {},
                {},
                .RUNTIME_FN_PTR,
                less_than_idx_val,
                {},
                .RUNTIME_FN_PTR,
                greater_than_idx_idx,
                {},
                .RUNTIME_FN_PTR,
                greater_than_idx_val,
                {},
                .RUNTIME_FN_PTR,
                equal_idx_val,
                {},
            );
        }
        pub fn quicksort_range_implicit(
            self: List,
            start: IDX,
            end_excluded: IDX,
        ) void {
            quicksort_range_advanced(
                self,
                start,
                end_excluded,
                .{},
                {},
                {},
                .COMPTIME_FN_BODY,
                {},
                lt_idx_val_implicit,
                .COMPTIME_FN_BODY,
                {},
                gt_idx_idx_implicit,
                .COMPTIME_FN_BODY,
                {},
                gt_idx_val_implicit,
                .COMPTIME_FN_BODY,
                {},
                eq_idx_val_implicit,
            );
        }
        pub fn quicksort(
            self: List,
            less_than_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
            greater_than_idx_idx: *const fn (List, IDX, IDX, void, void) bool,
            greater_than_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
            equal_idx_val: *const fn (List, IDX, ELEM, void, void) bool,
        ) void {
            quicksort_range_advanced(
                self,
                0,
                get_len(
                    self,
                ),
                .{},
                {},
                {},
                .RUNTIME_FN_PTR,
                less_than_idx_val,
                {},
                .RUNTIME_FN_PTR,
                greater_than_idx_idx,
                {},
                .RUNTIME_FN_PTR,
                greater_than_idx_val,
                {},
                .RUNTIME_FN_PTR,
                equal_idx_val,
                {},
            );
        }
        pub fn quicksort_implicit(
            self: List,
        ) void {
            quicksort_range_advanced(
                self,
                0,
                get_len(
                    self,
                ),
                .{},
                {},
                {},
                .COMPTIME_FN_BODY,
                {},
                lt_idx_val_implicit,
                .COMPTIME_FN_BODY,
                {},
                gt_idx_idx_implicit,
                .COMPTIME_FN_BODY,
                {},
                gt_idx_val_implicit,
                .COMPTIME_FN_BODY,
                {},
                eq_idx_val_implicit,
            );
        }

        pub fn ForEachReturn(comptime FILTER_MODE: FilterMode, comptime FILTER_ERROR: if (FILTER_MODE == .USE_FILTERING_FUNC) ?type else void, comptime ACTION_ERROR: ?type) type {
            const OPT_FE: ?type = if (FILTER_MODE == .USE_FILTERING_FUNC) FILTER_ERROR else null;
            const ERR: ?type = if (ACTION_ERROR) |AE|
                if (OPT_FE) |FE|
                    (if (AE == anyerror or FE == anyerror) anyerror else AE || FE)
                else
                    AE
            else
                OPT_FE;

            return if (ERR) |E| E!IDX else IDX;
        }

        pub inline fn CT_IdxFn(comptime RT_CTX: type, comptime CT_CTX: type) type {
            return fn (List, IDX, ?IDX, RT_CTX, comptime CT_CTX) ?IDX;
        }
        pub inline fn simple_next_idx(comptime RT_CTX: type, comptime CT_CTX: type) CT_IdxFn(RT_CTX, CT_CTX) {
            const PROTO = struct {
                fn _next(self: List, idx: IDX, end_excluded: ?IDX, _: RT_CTX, comptime _: CT_CTX) ?IDX {
                    const possible_idx = idx + 1;
                    if (possible_idx >= get_len(
                        self,
                    )) return null;
                    if (end_excluded) |end| {
                        if (possible_idx >= end) return null;
                    }
                    return possible_idx;
                }
            };
            return PROTO._next;
        }
        pub inline fn simple_prev_idx(comptime RT_CTX: type, comptime CT_CTX: type) CT_IdxFn(RT_CTX, CT_CTX) {
            const PROTO = struct {
                fn _prev(_: List, idx: IDX, end_excluded: ?IDX, _: RT_CTX, comptime _: CT_CTX) ?IDX {
                    if (idx == 0) return null;
                    const possible_idx = idx - 1;
                    if (end_excluded) |end| {
                        if (possible_idx <= end) return null;
                    }
                    return possible_idx;
                }
            };
            return PROTO._prev;
        }

        pub fn for_each_complete_advanced(
            self: List,
            start: IDX,
            end_excluded: ?IDX,
            max_count: IDX,
            action_ctx: anytype,
            comptime ACTION_CTX: anytype,
            comptime NEXT_FN_KIND: FuncParamType,
            next: NextIdxFnRT(NEXT_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX)),
            comptime NEXT: NextIdxFnCT(NEXT_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX)),
            comptime ACTION_ERROR: ?type,
            comptime ACTION_FN_KIND: FuncParamType,
            action: ForEachActionRT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
            comptime ACTION: ForEachActionCT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
            comptime FILTER_MODE: FilterMode,
            comptime FILTER_ERROR: if (FILTER_MODE == .USE_FILTERING_FUNC) ?type else void,
            comptime FILTER_FN_KIND: if (FILTER_MODE == .USE_FILTERING_FUNC) FuncParamType else void,
            filter: if (FILTER_MODE == .USE_FILTERING_FUNC) FilterFnRT(FILTER_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), FILTER_ERROR) else void,
            comptime FILTER: if (FILTER_MODE == .USE_FILTERING_FUNC) FilterFnCT(FILTER_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), FILTER_ERROR) else void,
        ) ForEachReturn(FILTER_MODE, FILTER_ERROR, ACTION_ERROR) {
            if (get_len(
                self,
            ) == 0 or max_count == 0) return 0;
            if (end_excluded) |end| {
                const idx_min = @min(start, end);
                const idx_max = @max(start, end);
                assert_valid_range(self, idx_min, idx_max, @src());
                if (start == end) return 0;
            } else {
                assert_valid_idx(self, start, @src());
            }
            const USE_FILTER = comptime FILTER_MODE == .USE_FILTERING_FUNC;
            var possible_idx: ?IDX = start;
            var count: IDX = 0;
            while (possible_idx) |idx| {
                const use_this_val = if (comptime USE_FILTER)
                    (if (comptime FILTER_ERROR != null)
                        try eval_filter(self, idx, FILTER_ERROR, FILTER_FN_KIND, action_ctx, ACTION_CTX, filter, FILTER)
                    else
                        eval_filter(self, idx, FILTER_ERROR, FILTER_FN_KIND, action_ctx, ACTION_CTX, filter, FILTER))
                else
                    true;
                if (use_this_val) {
                    count += 1;
                    if (comptime ACTION_ERROR != null) {
                        try eval_for_each(self, idx, ACTION_ERROR, ACTION_FN_KIND, action_ctx, ACTION_CTX, action, ACTION);
                    } else {
                        eval_for_each(self, idx, ACTION_ERROR, ACTION_FN_KIND, action_ctx, ACTION_CTX, action, ACTION);
                    }
                    if (count == max_count) break;
                }
                possible_idx = eval_next_idx(self, idx, end_excluded, NEXT_FN_KIND, action_ctx, ACTION_CTX, next, NEXT);
            }
            return count;
        }

        pub inline fn for_each_in_range_filtered_advanced(
            self: List,
            start: IDX,
            end_excluded: ?IDX,
            max_count: IDX,
            action_ctx: anytype,
            comptime ACTION_CTX: anytype,
            comptime ACTION_ERROR: ?type,
            comptime ACTION_FN_KIND: FuncParamType,
            action: ForEachActionRT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
            comptime ACTION: ForEachActionCT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
            comptime FILTER_ERROR: ?type,
            comptime FILTER_FN_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), FILTER_ERROR),
            comptime FILTER: FilterFnCT(FILTER_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), FILTER_ERROR),
        ) ForEachReturn(.USE_FILTERING_FUNC, FILTER_ERROR, ACTION_ERROR) {
            return for_each_complete_advanced(
                self,
                start,
                end_excluded,
                max_count,
                action_ctx,
                ACTION_CTX,
                .COMPTIME_FN_BODY,
                {},
                simple_next_idx(@TypeOf(action_ctx), @TypeOf(ACTION_CTX)),
                ACTION_ERROR,
                ACTION_FN_KIND,
                action,
                ACTION,
                .USE_FILTERING_FUNC,
                FILTER_ERROR,
                FILTER_FN_KIND,
                filter,
                FILTER,
            );
        }
        pub inline fn for_each_in_range_filtered(
            self: List,
            start: IDX,
            end_excluded: ?IDX,
            max_count: IDX,
            action: *const fn (List, IDX, void, void) void,
            filter: *const fn (List, IDX, void, void) bool,
        ) ForEachReturn(.USE_FILTERING_FUNC, null, null) {
            return for_each_complete_advanced(
                self,
                start,
                end_excluded,
                max_count,
                {},
                {},
                .COMPTIME_FN_BODY,
                {},
                simple_next_idx(void, void),
                null,
                .RUNTIME_FN_PTR,
                action,
                {},
                .USE_FILTERING_FUNC,
                null,
                .RUNTIME_FN_PTR,
                filter,
                {},
            );
        }
        pub inline fn for_each_in_range_filtered_with_context(
            self: List,
            start: IDX,
            end_excluded: ?IDX,
            max_count: IDX,
            context: anytype,
            action: *const fn (List, IDX, @TypeOf(context), void) void,
            filter: *const fn (List, IDX, @TypeOf(context), void) bool,
        ) ForEachReturn(.USE_FILTERING_FUNC, null, null) {
            return for_each_complete_advanced(
                self,
                start,
                end_excluded,
                max_count,
                context,
                {},
                .COMPTIME_FN_BODY,
                {},
                simple_next_idx(@TypeOf(context), void),
                null,
                .RUNTIME_FN_PTR,
                action,
                {},
                .USE_FILTERING_FUNC,
                null,
                .RUNTIME_FN_PTR,
                filter,
                {},
            );
        }

        pub inline fn for_each_filtered_advanced(
            self: List,
            max_count: IDX,
            action_ctx: anytype,
            comptime ACTION_CTX: anytype,
            comptime ACTION_ERROR: ?type,
            comptime ACTION_FN_KIND: FuncParamType,
            action: ForEachActionRT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
            comptime ACTION: ForEachActionCT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
            comptime FILTER_ERROR: ?type,
            comptime FILTER_FN_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), FILTER_ERROR),
            comptime FILTER: FilterFnCT(FILTER_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), FILTER_ERROR),
        ) ForEachReturn(.USE_FILTERING_FUNC, FILTER_ERROR, ACTION_ERROR) {
            return for_each_complete_advanced(
                self,
                0,
                null,
                max_count,
                action_ctx,
                ACTION_CTX,
                .COMPTIME_FN_BODY,
                {},
                simple_next_idx(@TypeOf(action_ctx), @TypeOf(ACTION_CTX)),
                ACTION_ERROR,
                ACTION_FN_KIND,
                action,
                ACTION,
                .USE_FILTERING_FUNC,
                FILTER_ERROR,
                FILTER_FN_KIND,
                filter,
                FILTER,
            );
        }

        pub inline fn for_each_filtered(
            self: List,
            max_count: IDX,
            action: *const fn (List, IDX, void, void) void,
            filter: *const fn (List, IDX, void, void) bool,
        ) ForEachReturn(.USE_FILTERING_FUNC, null, null) {
            return for_each_complete_advanced(
                self,
                0,
                null,
                max_count,
                {},
                {},
                .COMPTIME_FN_BODY,
                {},
                simple_next_idx(void, void),
                null,
                .RUNTIME_FN_PTR,
                action,
                {},
                .USE_FILTERING_FUNC,
                null,
                .RUNTIME_FN_PTR,
                filter,
                {},
            );
        }
        pub inline fn for_each_filtered_with_context(
            self: List,
            max_count: IDX,
            context: anytype,
            action: *const fn (List, IDX, @TypeOf(context), void) void,
            filter: *const fn (List, IDX, @TypeOf(context), void) bool,
        ) ForEachReturn(.USE_FILTERING_FUNC, null, null) {
            return for_each_complete_advanced(
                self,
                0,
                null,
                max_count,
                context,
                {},
                .COMPTIME_FN_BODY,
                {},
                simple_next_idx(@TypeOf(context), void),
                null,
                .RUNTIME_FN_PTR,
                action,
                {},
                .USE_FILTERING_FUNC,
                null,
                .RUNTIME_FN_PTR,
                filter,
                {},
            );
        }

        pub inline fn for_each_in_range_advanced(
            self: List,
            start: IDX,
            end_excluded: ?IDX,
            max_count: IDX,
            action_ctx: anytype,
            comptime ACTION_CTX: anytype,
            comptime ACTION_ERROR: ?type,
            comptime ACTION_FN_KIND: FuncParamType,
            action: ForEachActionRT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
            comptime ACTION: ForEachActionCT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
        ) ForEachReturn(.NO_FILTERING, {}, ACTION_ERROR) {
            return for_each_complete_advanced(
                self,
                start,
                end_excluded,
                max_count,
                action_ctx,
                ACTION_CTX,
                .COMPTIME_FN_BODY,
                {},
                simple_next_idx(@TypeOf(action_ctx), @TypeOf(ACTION_CTX)),
                ACTION_ERROR,
                ACTION_FN_KIND,
                action,
                ACTION,
                .NO_FILTERING,
                {},
                {},
                {},
                {},
            );
        }
        pub inline fn for_each_in_range(
            self: List,
            start: IDX,
            end_excluded: ?IDX,
            max_count: IDX,
            action: *const fn (List, IDX, void, void) void,
        ) ForEachReturn(.NO_FILTERING, {}, null) {
            return for_each_complete_advanced(
                self,
                start,
                end_excluded,
                max_count,
                {},
                {},
                .COMPTIME_FN_BODY,
                {},
                simple_next_idx(void, void),
                null,
                .RUNTIME_FN_PTR,
                action,
                {},
                .NO_FILTERING,
                {},
                {},
                {},
                {},
            );
        }
        pub inline fn for_each_in_range_with_context(
            self: List,
            start: IDX,
            end_excluded: ?IDX,
            max_count: IDX,
            context: anytype,
            action: *const fn (List, IDX, @TypeOf(context), void) void,
        ) ForEachReturn(.NO_FILTERING, {}, null) {
            return for_each_complete_advanced(
                self,
                start,
                end_excluded,
                max_count,
                context,
                {},
                .COMPTIME_FN_BODY,
                {},
                simple_next_idx(@TypeOf(context), void),
                null,
                .RUNTIME_FN_PTR,
                action,
                {},
                .NO_FILTERING,
                {},
                {},
                {},
                {},
            );
        }

        pub inline fn for_each_advanced(
            self: List,
            max_count: IDX,
            action_ctx: anytype,
            comptime ACTION_CTX: anytype,
            comptime ACTION_ERROR: ?type,
            comptime ACTION_FN_KIND: FuncParamType,
            action: ForEachActionRT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
            comptime ACTION: ForEachActionCT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
        ) ForEachReturn(.NO_FILTERING, {}, ACTION_ERROR) {
            return for_each_complete_advanced(
                self,
                0,
                null,
                max_count,
                action_ctx,
                ACTION_CTX,
                .COMPTIME_FN_BODY,
                {},
                simple_next_idx(@TypeOf(action_ctx), @TypeOf(ACTION_CTX)),
                ACTION_ERROR,
                ACTION_FN_KIND,
                action,
                ACTION,
                .NO_FILTERING,
                {},
                {},
                {},
                {},
            );
        }

        pub inline fn for_each(
            self: List,
            max_count: IDX,
            action: *const fn (List, IDX, void, void) void,
        ) ForEachReturn(.NO_FILTERING, {}, null) {
            return for_each_complete_advanced(
                self,
                0,
                null,
                max_count,
                {},
                {},
                .COMPTIME_FN_BODY,
                {},
                simple_next_idx(void, void),
                null,
                .RUNTIME_FN_PTR,
                action,
                {},
                .NO_FILTERING,
                {},
                {},
                {},
                {},
            );
        }
        pub inline fn for_each_with_context(
            self: List,
            max_count: IDX,
            context: anytype,
            action: *const fn (List, IDX, @TypeOf(context), void) void,
        ) ForEachReturn(.NO_FILTERING, {}, null) {
            return for_each_complete_advanced(
                self,
                0,
                null,
                max_count,
                context,
                {},
                .COMPTIME_FN_BODY,
                {},
                simple_next_idx(@TypeOf(context), void),
                null,
                .RUNTIME_FN_PTR,
                action,
                {},
                .NO_FILTERING,
                {},
                {},
                {},
                {},
            );
        }
        pub inline fn for_each_in_range_filtered_reverse_advanced(
            self: List,
            start: IDX,
            end_excluded: ?IDX,
            max_count: IDX,
            action_ctx: anytype,
            comptime ACTION_CTX: anytype,
            comptime ACTION_ERROR: ?type,
            comptime ACTION_FN_KIND: FuncParamType,
            action: ForEachActionRT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
            comptime ACTION: ForEachActionCT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
            comptime FILTER_ERROR: ?type,
            comptime FILTER_FN_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), FILTER_ERROR),
            comptime FILTER: FilterFnCT(FILTER_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), FILTER_ERROR),
        ) ForEachReturn(.USE_FILTERING_FUNC, FILTER_ERROR, ACTION_ERROR) {
            return for_each_complete_advanced(
                self,
                start,
                end_excluded,
                max_count,
                action_ctx,
                ACTION_CTX,
                .COMPTIME_FN_BODY,
                {},
                simple_prev_idx(@TypeOf(action_ctx), @TypeOf(ACTION_CTX)),
                ACTION_ERROR,
                ACTION_FN_KIND,
                action,
                ACTION,
                .USE_FILTERING_FUNC,
                FILTER_ERROR,
                FILTER_FN_KIND,
                filter,
                FILTER,
            );
        }
        pub inline fn for_each_in_range_filtered_reverse(
            self: List,
            start: IDX,
            end_excluded: ?IDX,
            max_count: IDX,
            action: *const fn (List, IDX, void, void) void,
            filter: *const fn (List, IDX, void, void) bool,
        ) ForEachReturn(.USE_FILTERING_FUNC, null, null) {
            return for_each_complete_advanced(
                self,
                start,
                end_excluded,
                max_count,
                {},
                {},
                .COMPTIME_FN_BODY,
                {},
                simple_prev_idx(void, void),
                null,
                .RUNTIME_FN_PTR,
                action,
                {},
                .USE_FILTERING_FUNC,
                null,
                .RUNTIME_FN_PTR,
                filter,
                {},
            );
        }

        pub inline fn for_each_in_range_filtered_reverse_with_context(
            self: List,
            start: IDX,
            end_excluded: ?IDX,
            max_count: IDX,
            context: anytype,
            action: *const fn (List, IDX, @TypeOf(context), void) void,
            filter: *const fn (List, IDX, @TypeOf(context), void) bool,
        ) ForEachReturn(.USE_FILTERING_FUNC, null, null) {
            return for_each_complete_advanced(
                self,
                start,
                end_excluded,
                max_count,
                context,
                {},
                .COMPTIME_FN_BODY,
                {},
                simple_prev_idx(@TypeOf(context), void),
                null,
                .RUNTIME_FN_PTR,
                action,
                {},
                .USE_FILTERING_FUNC,
                null,
                .RUNTIME_FN_PTR,
                filter,
                {},
            );
        }

        pub inline fn for_each_filtered_reverse_advanced(
            self: List,
            max_count: IDX,
            action_ctx: anytype,
            comptime ACTION_CTX: anytype,
            comptime ACTION_ERROR: ?type,
            comptime ACTION_FN_KIND: FuncParamType,
            action: ForEachActionRT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
            comptime ACTION: ForEachActionCT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
            comptime FILTER_ERROR: ?type,
            comptime FILTER_FN_KIND: FuncParamType,
            filter: FilterFnRT(FILTER_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), FILTER_ERROR),
            comptime FILTER: FilterFnCT(FILTER_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), FILTER_ERROR),
        ) ForEachReturn(.USE_FILTERING_FUNC, FILTER_ERROR, ACTION_ERROR) {
            return for_each_complete_advanced(
                self,
                get_len(
                    self,
                ) -| 1,
                null,
                max_count,
                action_ctx,
                ACTION_CTX,
                .COMPTIME_FN_BODY,
                {},
                simple_prev_idx(@TypeOf(action_ctx), @TypeOf(ACTION_CTX)),
                ACTION_ERROR,
                ACTION_FN_KIND,
                action,
                ACTION,
                .USE_FILTERING_FUNC,
                FILTER_ERROR,
                FILTER_FN_KIND,
                filter,
                FILTER,
            );
        }

        pub inline fn for_each_filtered_reverse(
            self: List,
            max_count: IDX,
            action: *const fn (List, IDX, void, void) void,
            filter: *const fn (List, IDX, void, void) bool,
        ) ForEachReturn(.USE_FILTERING_FUNC, null, null) {
            return for_each_complete_advanced(
                self,
                get_len(
                    self,
                ) -| 1,
                null,
                max_count,
                {},
                {},
                .COMPTIME_FN_BODY,
                {},
                simple_prev_idx(void, void),
                null,
                .RUNTIME_FN_PTR,
                action,
                {},
                .USE_FILTERING_FUNC,
                null,
                .RUNTIME_FN_PTR,
                filter,
                {},
            );
        }
        pub inline fn for_each_filtered_reverse_with_context(
            self: List,
            max_count: IDX,
            context: anytype,
            action: *const fn (List, IDX, @TypeOf(context), void) void,
            filter: *const fn (List, IDX, @TypeOf(context), void) bool,
        ) ForEachReturn(.USE_FILTERING_FUNC, null, null) {
            return for_each_complete_advanced(
                self,
                get_len(
                    self,
                ) -| 1,
                null,
                max_count,
                context,
                {},
                .COMPTIME_FN_BODY,
                {},
                simple_prev_idx(@TypeOf(context), void),
                null,
                .RUNTIME_FN_PTR,
                action,
                {},
                .USE_FILTERING_FUNC,
                null,
                .RUNTIME_FN_PTR,
                filter,
                {},
            );
        }

        pub inline fn for_each_in_range_reverse_advanced(
            self: List,
            start: IDX,
            end_excluded: ?IDX,
            max_count: IDX,
            action_ctx: anytype,
            comptime ACTION_CTX: anytype,
            comptime ACTION_ERROR: ?type,
            comptime ACTION_FN_KIND: FuncParamType,
            action: ForEachActionRT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
            comptime ACTION: ForEachActionCT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
        ) ForEachReturn(.NO_FILTERING, {}, ACTION_ERROR) {
            return for_each_complete_advanced(
                self,
                start,
                end_excluded,
                max_count,
                action_ctx,
                ACTION_CTX,
                .COMPTIME_FN_BODY,
                {},
                simple_prev_idx(@TypeOf(action_ctx), @TypeOf(ACTION_CTX)),
                ACTION_ERROR,
                ACTION_FN_KIND,
                action,
                ACTION,
                .NO_FILTERING,
                {},
                {},
                {},
                {},
            );
        }
        pub inline fn for_each_in_range_reverse(
            self: List,
            start: IDX,
            end_excluded: ?IDX,
            max_count: IDX,
            action: *const fn (List, IDX, void, void) void,
        ) ForEachReturn(.NO_FILTERING, {}, null) {
            return for_each_complete_advanced(
                self,
                start,
                end_excluded,
                max_count,
                {},
                {},
                .COMPTIME_FN_BODY,
                {},
                simple_prev_idx(void, void),
                null,
                .RUNTIME_FN_PTR,
                action,
                {},
                .NO_FILTERING,
                {},
                {},
                {},
                {},
            );
        }

        pub inline fn for_each_in_range_reverse_with_context(
            self: List,
            start: IDX,
            end_excluded: ?IDX,
            max_count: IDX,
            context: anytype,
            action: *const fn (List, IDX, @TypeOf(context), void) void,
        ) ForEachReturn(.NO_FILTERING, {}, null) {
            return for_each_complete_advanced(
                self,
                start,
                end_excluded,
                max_count,
                context,
                {},
                .COMPTIME_FN_BODY,
                {},
                simple_prev_idx(@TypeOf(context), void),
                null,
                .RUNTIME_FN_PTR,
                action,
                {},
                .NO_FILTERING,
                {},
                {},
                {},
                {},
            );
        }

        pub inline fn for_each_reverse_advanced(
            self: List,
            max_count: IDX,
            action_ctx: anytype,
            comptime ACTION_CTX: anytype,
            comptime ACTION_ERROR: ?type,
            comptime ACTION_FN_KIND: FuncParamType,
            action: ForEachActionRT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
            comptime ACTION: ForEachActionCT(ACTION_FN_KIND, @TypeOf(action_ctx), @TypeOf(ACTION_CTX), ACTION_ERROR),
        ) ForEachReturn(.NO_FILTERING, {}, ACTION_ERROR) {
            return for_each_complete_advanced(
                self,
                get_len(
                    self,
                ) -| 1,
                null,
                max_count,
                action_ctx,
                ACTION_CTX,
                .COMPTIME_FN_BODY,
                {},
                simple_prev_idx(@TypeOf(action_ctx), @TypeOf(ACTION_CTX)),
                ACTION_ERROR,
                ACTION_FN_KIND,
                action,
                ACTION,
                .NO_FILTERING,
                {},
                {},
                {},
                {},
            );
        }

        pub inline fn for_each_reverse(
            self: List,
            max_count: IDX,
            action: *const fn (List, IDX, void, void) void,
        ) ForEachReturn(.NO_FILTERING, {}, null) {
            return for_each_complete_advanced(
                self,
                get_len(
                    self,
                ) -| 1,
                null,
                max_count,
                {},
                {},
                .COMPTIME_FN_BODY,
                {},
                simple_prev_idx(void, void),
                null,
                .RUNTIME_FN_PTR,
                action,
                {},
                .NO_FILTERING,
                {},
                {},
                {},
                {},
            );
        }
        pub inline fn for_each_reverse_with_context(
            self: List,
            max_count: IDX,
            context: anytype,
            action: *const fn (List, IDX, @TypeOf(context), void) void,
        ) ForEachReturn(.NO_FILTERING, {}, null) {
            return for_each_complete_advanced(
                self,
                get_len(
                    self,
                ) -| 1,
                null,
                max_count,
                context,
                {},
                .COMPTIME_FN_BODY,
                {},
                simple_prev_idx(@TypeOf(context), void),
                null,
                .RUNTIME_FN_PTR,
                action,
                {},
                .NO_FILTERING,
                {},
                {},
                {},
                {},
            );
        }

        pub fn std_reader(self: List, buffer: []u8) StdReader {
            return StdReader{
                .iface = std.Io.Reader{
                    .vtable = &StdReader.VTABLE,
                    .buffer = buffer,
                    .seek = 0,
                    .end = 0,
                },
                .list = self,
                .read_pos = 0,
            };
        }
        pub const StdReader = struct {
            const SIZE_NOT_1_BYTE = @sizeOf(ELEM) != 1;

            iface: std.Io.Reader,
            list: List,
            read_pos: IDX,
            partial_elem: if (FIELD_LAYOUT == .SPLIT_FIELDS or FIELD_LAYOUT == .PACKED_BITS or SIZE_NOT_1_BYTE) ELEM else void = if (FIELD_LAYOUT == .SPLIT_FIELDS or FIELD_LAYOUT == .PACKED_BITS or SIZE_NOT_1_BYTE) undefined else {},
            partial_byte_pos: if (SIZE_NOT_1_BYTE) IDX else void = if (SIZE_NOT_1_BYTE) @sizeOf(ELEM) else {},

            pub fn interface(reader: *StdReader) *std.Io.Reader {
                return &reader.iface;
            }

            const VTABLE = std.Io.Reader.VTable{
                .stream = stream_impl,
            };

            fn stream_impl(r: *std.Io.Reader, w: *std.Io.Writer, limit_: std.Io.Limit) std.Io.Reader.StreamError!usize {
                const self: *StdReader = @fieldParentPtr("iface", r);
                if (!limit_.nonzero()) return 0;

                var limit = limit_;
                var total_written_bytes: usize = 0;

                if (comptime SIZE_NOT_1_BYTE) {
                    if (self.partial_byte_pos < @sizeOf(ELEM)) {
                        const partial_bytes: *[@sizeOf(ELEM)]u8 = @ptrCast(&self.partial_elem);
                        const partial_remaining = partial_bytes[self.partial_byte_pos..@sizeOf(ELEM)];
                        const partial_to_write = limit.minInt(partial_remaining.len);

                        const num_partial_written_bytes = try w.write(partial_remaining[0..partial_to_write]);
                        self.partial_byte_pos += @intCast(num_partial_written_bytes);
                        total_written_bytes += num_partial_written_bytes;
                        limit = limit.subtract(num_partial_written_bytes).?;
                        if (self.partial_byte_pos < @sizeOf(ELEM) or !limit.nonzero()) {
                            return total_written_bytes;
                        }
                    }
                }
                if (comptime SIZE_NOT_1_BYTE) {
                    assert_with_reason_debug_only(self.partial_byte_pos == @sizeOf(ELEM), @src(), "all partial bytes must be consumed at this point", .{});
                }
                const remaining_elems: usize = @intCast(self.list.get_len() - self.read_pos);
                if (remaining_elems == 0) {
                    if (total_written_bytes == 0) return error.EndOfStream;
                    return total_written_bytes;
                }
                switch (comptime FIELD_LAYOUT) {
                    .WHOLE_STRUCTS => switch (comptime INDEX_LAYOUT) {
                        .SERIAL_INDEXES => {
                            const available_bytes = remaining_elems * @sizeOf(ELEM);
                            const to_write_bytes = limit.minInt(available_bytes);
                            const elem_slice = self.list.zig_slice_const(self.read_pos, self.read_pos + @as(IDX, @truncate(std.math.divCeil(usize, to_write_bytes, @sizeOf(ELEM)) catch unreachable)));
                            const byte_slice = std.mem.sliceAsBytes(elem_slice);
                            const num_written_bytes = try w.write(byte_slice[0..to_write_bytes]);
                            total_written_bytes += num_written_bytes;
                            const whole_elems = num_written_bytes / @sizeOf(ELEM);
                            const remainder_bytes = num_written_bytes % @sizeOf(ELEM);
                            self.read_pos += @intCast(whole_elems);
                            if (comptime SIZE_NOT_1_BYTE) {
                                if (remainder_bytes > 0) {
                                    self.partial_elem = self.list.get(self.read_pos);
                                    self.read_pos += 1;
                                    self.partial_byte_pos = @intCast(remainder_bytes);
                                }
                            }
                        },
                        .RING_BUFFER, .GAP_BUFFER => {
                            const byte_slice: *[@sizeOf(ELEM)]u8 = @ptrCast(&self.partial_elem);
                            while (self.read_pos < self.list.get_len() and limit.nonzero()) {
                                self.partial_elem = self.list.get(self.read_pos);
                                const to_write_bytes = limit.minInt(@sizeOf(ELEM));
                                const num_written_bytes = try w.write(byte_slice[0..to_write_bytes]);
                                total_written_bytes += num_written_bytes;
                                if (num_written_bytes > 0) {
                                    self.read_pos += 1;
                                    if (comptime SIZE_NOT_1_BYTE) {
                                        self.partial_byte_pos = @intCast(num_written_bytes);
                                    }
                                }
                                if (num_written_bytes < to_write_bytes) {
                                    break;
                                }
                                limit = limit.subtract(num_written_bytes).?;
                            }
                        },
                    },
                    .SPLIT_FIELDS => switch (comptime INDEX_LAYOUT) {
                        .SERIAL_INDEXES, .RING_BUFFER, .GAP_BUFFER => {
                            const byte_slice: *[@sizeOf(ELEM)]u8 = @ptrCast(&self.partial_elem);
                            while (self.read_pos < self.list.get_len() and limit.nonzero()) {
                                self.partial_elem = self.list.get(self.read_pos);
                                const to_write_bytes = limit.minInt(@sizeOf(ELEM));
                                const num_written_bytes = try w.write(byte_slice[0..to_write_bytes]);
                                total_written_bytes += num_written_bytes;
                                if (num_written_bytes > 0) {
                                    self.read_pos += 1;
                                    if (comptime SIZE_NOT_1_BYTE) {
                                        self.partial_byte_pos = @intCast(num_written_bytes);
                                    }
                                }
                                if (num_written_bytes < to_write_bytes) {
                                    break;
                                }
                                limit = limit.subtract(num_written_bytes).?;
                            }
                        },
                    },
                    .PACKED_BITS => switch (comptime INDEX_LAYOUT) {
                        .SERIAL_INDEXES, .RING_BUFFER, .GAP_BUFFER => {
                            const byte_slice: *[@sizeOf(ELEM)]u8 = @ptrCast(&self.partial_elem);
                            while (self.read_pos < self.list.get_len() and limit.nonzero()) {
                                self.partial_elem = self.list.get(self.read_pos);
                                const to_write_bytes = limit.minInt(@sizeOf(ELEM));
                                const num_written_bytes = try w.write(byte_slice[0..to_write_bytes]);
                                total_written_bytes += num_written_bytes;
                                if (num_written_bytes > 0) {
                                    self.read_pos += 1;
                                    if (comptime SIZE_NOT_1_BYTE) {
                                        self.partial_byte_pos = @intCast(num_written_bytes);
                                    }
                                }
                                if (num_written_bytes < to_write_bytes) {
                                    break;
                                }
                                limit = limit.subtract(num_written_bytes).?;
                            }
                        },
                    },
                }
                return total_written_bytes;
            }
        };

        pub fn std_writer(self: *List, buffer: []u8) StdWriter {
            return StdWriter{
                .iface = std.Io.Writer{
                    .vtable = &StdWriter.VTABLE,
                    .buffer = buffer,
                    .end = 0,
                },
                .list = self,
                .write_pos = 0,
            };
        }
        pub fn std_writer_with_alloc(self: *List, buffer: []u8, alloc: PassedAlloc, growth: Growth) StdWriter {
            return StdWriter{
                .iface = std.Io.Writer{
                    .vtable = &StdWriter.VTABLE,
                    .buffer = buffer,
                    .end = 0,
                },
                .list = self,
                .write_pos = 0,
                .alloc = alloc,
                .growth = growth,
            };
        }

        pub const StdWriter = struct {
            const SIZE_NOT_1_BYTE = @sizeOf(ELEM) != 1;

            iface: std.Io.Writer,
            list: *List,
            write_pos: IDX,
            alloc: ?PassedAlloc = null,
            growth: Growth = .GROW_BY_25_PERCENT,
            partial_elem: if (FIELD_LAYOUT == .SPLIT_FIELDS or FIELD_LAYOUT == .PACKED_BITS or SIZE_NOT_1_BYTE) ELEM else void = if (FIELD_LAYOUT == .SPLIT_FIELDS or FIELD_LAYOUT == .PACKED_BITS or SIZE_NOT_1_BYTE) undefined else {},
            partial_byte_pos: if (SIZE_NOT_1_BYTE) IDX else void = if (SIZE_NOT_1_BYTE) 0 else {},

            pub fn interface(writer: *StdWriter) *std.Io.Writer {
                return &writer.iface;
            }

            pub fn has_uncommitted_partial_bytes(self: *const StdWriter) bool {
                if (comptime SIZE_NOT_1_BYTE) {
                    return self.partial_byte_pos > 0;
                }
                return false;
            }

            const VTABLE = std.Io.Writer.VTable{
                .drain = drain_impl,
            };

            fn drain_impl(w: *std.Io.Writer, data: []const []const u8, splat: usize) std.Io.Writer.Error!usize {
                const self: *StdWriter = @fieldParentPtr("iface", w);
                var wrote_any_bytes = false;

                if (w.end > 0) {
                    const buffered = w.buffer[0..w.end];
                    const num_buf_written = self.write_bytes(buffered);
                    if (num_buf_written < buffered.len) {
                        const unwritten = buffered.len - num_buf_written;
                        @memmove(w.buffer[0..unwritten], w.buffer[num_buf_written..w.end]);
                        w.end = unwritten;
                        if (num_buf_written == 0) return error.WriteFailed;
                        return 0;
                    }
                    w.end = 0;
                    wrote_any_bytes = true;
                }

                if (data.len == 0) return 0;

                var total_data_consumed: usize = 0;

                for (data[0 .. data.len - 1]) |slice_| {
                    if (slice_.len == 0) continue;
                    const num_written = self.write_bytes(slice_);
                    total_data_consumed += num_written;
                    if (num_written < slice_.len) {
                        if (total_data_consumed == 0 and !wrote_any_bytes) return error.WriteFailed;
                        return total_data_consumed;
                    }
                }

                const pattern = data[data.len - 1];
                if (pattern.len > 0) {
                    var s: usize = 0;
                    while (s < splat) : (s += 1) {
                        const num_written = self.write_bytes(pattern);
                        total_data_consumed += num_written;
                        if (num_written < pattern.len) {
                            if (total_data_consumed == 0 and !wrote_any_bytes) return error.WriteFailed;
                            return total_data_consumed;
                        }
                    }
                }

                return total_data_consumed;
            }

            fn get_as_much_space_for_elems_up_to_n(self: *StdWriter, count: IDX) usize {
                const required_len = self.write_pos + count;
                const current_len = self.list.get_len();
                if (required_len > current_len) {
                    if (self.alloc) |alloc| {
                        const extra_needed = required_len - current_len;
                        const grow_result = self.list.grow_capacity_if_needed_for_n_more_elems_might_error(extra_needed, self.growth, alloc);
                        if (grow_result) |_| {
                            self.list.incr_len_unchecked(extra_needed);
                        } else |_| {
                            const spare_cap = self.list.get_cap() - current_len;
                            const can_add = @min(extra_needed, spare_cap);
                            self.list.incr_len_unchecked(can_add);
                        }
                    }
                }
                if (self.write_pos >= self.list.get_len()) return 0;
                const available = @min(self.list.get_len() - self.write_pos, count);
                return @intCast(available);
            }

            fn write_bytes(self: *StdWriter, source: []const u8) usize {
                if (source.len == 0) return 0;
                var total_written_bytes: usize = 0;
                var remaining_source = source;

                if (comptime SIZE_NOT_1_BYTE) {
                    if (self.partial_byte_pos > 0) {
                        const needed_to_complete_whole_elem = @sizeOf(ELEM) - self.partial_byte_pos;
                        const bytes_to_write_to_partial = @min(needed_to_complete_whole_elem, remaining_source.len);
                        const partial_bytes: *[@sizeOf(ELEM)]u8 = @ptrCast(&self.partial_elem);
                        @memcpy(partial_bytes[self.partial_byte_pos..][0..bytes_to_write_to_partial], remaining_source[0..bytes_to_write_to_partial]);
                        self.partial_byte_pos += @intCast(bytes_to_write_to_partial);
                        total_written_bytes += bytes_to_write_to_partial;
                        remaining_source = remaining_source[bytes_to_write_to_partial..];

                        if (self.partial_byte_pos < @sizeOf(ELEM)) {
                            return total_written_bytes;
                        }

                        assert_with_reason(self.write_pos < self.list.get_len(), @src(), "slot must have existed from prior partial write for partial elem commit. If this is not the case, you made a partial write then reduced the list length before the partial elem could be completed", .{});

                        self.list.set(self.write_pos, self.partial_elem);
                        self.write_pos += 1;
                        self.partial_byte_pos = 0;
                    }
                }

                if (comptime SIZE_NOT_1_BYTE) {
                    assert_with_reason_debug_only(self.partial_byte_pos == 0, @src(), "all partial bytes must be committed at this point", .{});
                }
                if (remaining_source.len == 0) return total_written_bytes;

                switch (comptime FIELD_LAYOUT) {
                    .WHOLE_STRUCTS => switch (comptime INDEX_LAYOUT) {
                        .SERIAL_INDEXES => {
                            const needed_elems = std.math.divCeil(usize, remaining_source.len, @sizeOf(ELEM)) catch unreachable;
                            const available_elems_space = self.get_as_much_space_for_elems_up_to_n(@as(IDX, @intCast(@min(std.math.maxInt(IDX), needed_elems))));
                            const available_bytes = available_elems_space * @sizeOf(ELEM);
                            const to_write_bytes = @min(available_bytes, remaining_source.len);
                            const whole_elems = to_write_bytes / @sizeOf(ELEM);
                            const remainder_bytes = to_write_bytes % @sizeOf(ELEM);

                            if (whole_elems > 0) {
                                const elem_slice = self.list.zig_slice(self.write_pos, self.write_pos + @as(IDX, @intCast(whole_elems)));
                                const byte_slice = std.mem.sliceAsBytes(elem_slice);
                                @memcpy(byte_slice, remaining_source[0 .. whole_elems * @sizeOf(ELEM)]);
                                self.write_pos += @intCast(whole_elems);
                            }

                            if (comptime SIZE_NOT_1_BYTE) {
                                if (remainder_bytes > 0) {
                                    const partial_bytes: *[@sizeOf(ELEM)]u8 = @ptrCast(&self.partial_elem);
                                    @memcpy(partial_bytes[0..remainder_bytes], remaining_source[whole_elems * @sizeOf(ELEM) .. to_write_bytes]);
                                    self.partial_byte_pos = @intCast(remainder_bytes);
                                }
                            }
                            total_written_bytes += to_write_bytes;
                        },
                        .RING_BUFFER, .GAP_BUFFER => {
                            const partial_bytes: *[@sizeOf(ELEM)]u8 = @ptrCast(&self.partial_elem);
                            const needed_elems = std.math.divCeil(usize, remaining_source.len, @sizeOf(ELEM)) catch unreachable;
                            var available_elems_space = self.get_as_much_space_for_elems_up_to_n(@as(IDX, @intCast(@min(std.math.maxInt(IDX), needed_elems))));
                            while (available_elems_space > 0 and remaining_source.len >= @sizeOf(ELEM)) {
                                @memcpy(partial_bytes, remaining_source[0..@sizeOf(ELEM)]);
                                self.list.set(self.write_pos, self.partial_elem);
                                self.write_pos += 1;
                                remaining_source = remaining_source[@sizeOf(ELEM)..];
                                total_written_bytes += @sizeOf(ELEM);
                                available_elems_space -= 1;
                            }
                            if (comptime SIZE_NOT_1_BYTE) {
                                if (available_elems_space > 0 and remaining_source.len > 0) {
                                    const remainder_bytes = remaining_source.len;
                                    assert_with_reason_debug_only(remainder_bytes < @sizeOf(ELEM), @src(), "remainder must be less than elem size", .{});
                                    @memcpy(partial_bytes[0..remainder_bytes], remaining_source);
                                    self.partial_byte_pos = @intCast(remainder_bytes);
                                    total_written_bytes += remainder_bytes;
                                }
                            }
                        },
                    },
                    .SPLIT_FIELDS => switch (comptime INDEX_LAYOUT) {
                        .SERIAL_INDEXES, .RING_BUFFER, .GAP_BUFFER => {
                            const partial_bytes: *[@sizeOf(ELEM)]u8 = @ptrCast(&self.partial_elem);
                            const needed_elems = std.math.divCeil(usize, remaining_source.len, @sizeOf(ELEM)) catch unreachable;
                            var available_elems_space = self.get_as_much_space_for_elems_up_to_n(@as(IDX, @intCast(@min(std.math.maxInt(IDX), needed_elems))));
                            while (available_elems_space > 0 and remaining_source.len >= @sizeOf(ELEM)) {
                                @memcpy(partial_bytes, remaining_source[0..@sizeOf(ELEM)]);
                                self.list.set(self.write_pos, self.partial_elem);
                                self.write_pos += 1;
                                remaining_source = remaining_source[@sizeOf(ELEM)..];
                                total_written_bytes += @sizeOf(ELEM);
                                available_elems_space -= 1;
                            }

                            if (comptime SIZE_NOT_1_BYTE) {
                                if (available_elems_space > 0 and remaining_source.len > 0) {
                                    const remainder_bytes = remaining_source.len;
                                    assert_with_reason_debug_only(remainder_bytes < @sizeOf(ELEM), @src(), "remainder must be less than elem size", .{});
                                    @memcpy(partial_bytes[0..remainder_bytes], remaining_source);
                                    self.partial_byte_pos = @intCast(remainder_bytes);
                                    total_written_bytes += remainder_bytes;
                                }
                            }
                        },
                    },
                    .PACKED_BITS => switch (comptime INDEX_LAYOUT) {
                        .SERIAL_INDEXES, .RING_BUFFER, .GAP_BUFFER => {
                            const partial_bytes: *[@sizeOf(ELEM)]u8 = @ptrCast(&self.partial_elem);
                            const needed_elems = std.math.divCeil(usize, remaining_source.len, @sizeOf(ELEM)) catch unreachable;
                            var available_elems_space = self.get_as_much_space_for_elems_up_to_n(@as(IDX, @intCast(@min(std.math.maxInt(IDX), needed_elems))));
                            while (available_elems_space > 0 and remaining_source.len >= @sizeOf(ELEM)) {
                                @memcpy(partial_bytes, remaining_source[0..@sizeOf(ELEM)]);
                                self.list.set(self.write_pos, self.partial_elem);
                                self.write_pos += 1;
                                remaining_source = remaining_source[@sizeOf(ELEM)..];
                                total_written_bytes += @sizeOf(ELEM);
                                available_elems_space -= 1;
                            }
                            if (comptime SIZE_NOT_1_BYTE) {
                                if (available_elems_space > 0 and remaining_source.len > 0) {
                                    const remainder_bytes = remaining_source.len;
                                    assert_with_reason_debug_only(remainder_bytes < @sizeOf(ELEM), @src(), "remainder must be less than elem size", .{});
                                    @memcpy(partial_bytes[0..remainder_bytes], remaining_source);
                                    self.partial_byte_pos = @intCast(remainder_bytes);
                                    total_written_bytes += remainder_bytes;
                                }
                            }
                        },
                    },
                }

                return total_written_bytes;
            }
        };
        pub fn forward_linked_traverser_static_stack(
            self: List,
            comptime FIRST_CHILD_FIELDS: []const Field,
            comptime OPT_NEXT_SIBLING_FIELD: ?Field,
            comptime MAX_STACK_MODE: TrackMaxStackMode,
            stack: ForwardLinkedTraverser(FIRST_CHILD_FIELDS, OPT_NEXT_SIBLING_FIELD, MAX_STACK_MODE).Stack,
        ) ForwardLinkedTraverser(FIRST_CHILD_FIELDS, OPT_NEXT_SIBLING_FIELD, MAX_STACK_MODE) {
            return ForwardLinkedTraverser(FIRST_CHILD_FIELDS, OPT_NEXT_SIBLING_FIELD, MAX_STACK_MODE).init_static_stack(self, stack);
        }
        pub fn forward_linked_traverser_pre_allocated_stack(
            self: List,
            comptime FIRST_CHILD_FIELDS: []const Field,
            comptime OPT_NEXT_SIBLING_FIELD: ?Field,
            comptime MAX_STACK_MODE: TrackMaxStackMode,
            stack: ForwardLinkedTraverser(FIRST_CHILD_FIELDS, OPT_NEXT_SIBLING_FIELD, MAX_STACK_MODE).Stack,
            stack_alloc: InitAlloc,
            stack_growth: Growth,
        ) ForwardLinkedTraverser(FIRST_CHILD_FIELDS, OPT_NEXT_SIBLING_FIELD, MAX_STACK_MODE) {
            return ForwardLinkedTraverser(FIRST_CHILD_FIELDS, OPT_NEXT_SIBLING_FIELD, MAX_STACK_MODE).init_stack_is_allocated(self, stack, stack_alloc, stack_growth);
        }
        pub fn forward_linked_traverser_allocate_new_stack(
            self: List,
            comptime FIRST_CHILD_FIELDS: []const Field,
            comptime OPT_NEXT_SIBLING_FIELD: ?Field,
            comptime MAX_STACK_MODE: TrackMaxStackMode,
            stack_capacity: IDX,
            stack_alloc: InitAlloc,
            stack_growth: Growth,
        ) ForwardLinkedTraverser(FIRST_CHILD_FIELDS, OPT_NEXT_SIBLING_FIELD, MAX_STACK_MODE) {
            return ForwardLinkedTraverser(FIRST_CHILD_FIELDS, OPT_NEXT_SIBLING_FIELD, MAX_STACK_MODE).init_allocate_new_stack(self, stack_capacity, stack_alloc, stack_growth);
        }
        pub fn ForwardLinkedTraverser(comptime FIRST_CHILD_FIELDS: []const Field, comptime OPT_NEXT_SIBLING_FIELD: ?Field, comptime MAX_STACK_MODE: TrackMaxStackMode) type {
            return struct {
                const ListSelfTraverser = @This();

                list: List,
                stack: Stack = .{},
                alloc: Alloc = .{},
                passed_alloc: Alloc.PassedAlloc = Alloc.NilPassedAlloc,
                stack_growth: Growth = .GROW_EXACT_NEEDED,
                max_stack_len: if (MAX_STACK_MODE == .TRACK_MAX_STACK_LEN) IDX else void = if (MAX_STACK_MODE == .TRACK_MAX_STACK_LEN) 0 else {},

                pub fn init_static_stack(list: List, stack: Stack) ListSelfTraverser {
                    return ListSelfTraverser{
                        .list = list,
                        .stack = stack,
                    };
                }
                pub fn init_stack_is_allocated(list: List, stack_in: Stack, init_alloc: InitAlloc, stack_growth: Growth) ListSelfTraverser {
                    var stack = stack_in;
                    stack.alloc = Alloc.new_from_init_alloc(init_alloc);
                    return ListSelfTraverser{
                        .list = list,
                        .stack = stack,
                        .alloc = Alloc.new_from_init_alloc(init_alloc),
                        .passed_alloc = Alloc.init_to_passed_alloc(init_alloc),
                        .stack_growth = stack_growth,
                    };
                }
                pub fn init_allocate_new_stack(list: List, stack_capacity: IDX, init_alloc: InitAlloc, stack_growth: Growth) ListSelfTraverser {
                    const stack = Stack.allocate_new(stack_capacity, init_alloc);
                    return ListSelfTraverser{
                        .list = list,
                        .stack = stack,
                        .alloc = Alloc.new_from_init_alloc(init_alloc),
                        .passed_alloc = Alloc.init_to_passed_alloc(init_alloc),
                        .stack_growth = stack_growth,
                    };
                }

                const NUM_CHILD_PATHS = FIRST_CHILD_FIELDS.len;
                pub const StackFrame = struct {
                    this: IDX,
                    next_child_for_each_path: [NUM_CHILD_PATHS]IDX,
                    curr_path: IDX,
                };
                pub const HAS_NEXT_SIBLING_FIELD = OPT_NEXT_SIBLING_FIELD != null;
                pub const NEXT_SIBLING_FIELD = if (OPT_NEXT_SIBLING_FIELD) |F| F else {};
                pub const Stack = ListSlice(.{ .ELEM = StackFrame, .IDX = IDX, .FIELD_LAYOUT = .WHOLE_STRUCTS, .INDEX_LAYOUT = .SERIAL_INDEXES, .OWNERSHIP = .OWNED_ALLOCATED, .ALLOC_SOURCE = ALLOC_MODE });
                pub const AllowedPaths = union(enum) {
                    ALL: void,
                    WHITELIST: [NUM_CHILD_PATHS]bool,

                    pub fn all_child_paths() AllowedPaths {
                        return AllowedPaths{ .ALL = {} };
                    }
                    pub fn only_child_paths(comptime paths: []const Field) AllowedPaths {
                        return AllowedPaths{ .WHITELIST = comptime make: {
                            var out: [NUM_CHILD_PATHS]bool = @splat(false);
                            next_allowed: for (paths) |allowed_path| {
                                for (FIRST_CHILD_FIELDS, 0..) |path, p| {
                                    if (path == allowed_path) {
                                        out[p] = true;
                                        continue :next_allowed;
                                    }
                                }
                                assert_unreachable(@src(), "field `{s}` is not one of the registered child paths for the traverser", .{@tagName(allowed_path)});
                            }
                            break :make out;
                        } };
                    }
                    pub fn exclude_child_paths(comptime paths: []const Field) AllowedPaths {
                        return AllowedPaths{
                            .WHITELIST = comptime make: {
                                var out: [NUM_CHILD_PATHS]bool = @splat(true);
                                next_excluded: for (paths) |excluded_path| {
                                    for (FIRST_CHILD_FIELDS, 0..) |path, p| {
                                        if (path == excluded_path) {
                                            out[p] = false;
                                            continue :next_excluded;
                                        }
                                    }
                                    assert_unreachable(@src(), "field `{s}` is not one of the registered child paths for the traverser", .{@tagName(excluded_path)});
                                }
                                break :make out;
                            },
                        };
                    }
                    inline fn path_is_allowed(comptime self: AllowedPaths, comptime path_idx: IDX) bool {
                        switch (comptime self) {
                            .ALL => {
                                return true;
                            },
                            .WHITELIST => |ALLOWED| {
                                return ALLOWED[path_idx];
                            },
                        }
                    }
                };
                inline fn get_next_child(self: ListSelfTraverser, depth: IDX) IDX {
                    const frame = &hydrate(self.stack.root_ptr)[depth];
                    return frame.next_child_for_each_path[frame.curr_path];
                }
                inline fn push_stack_frame(self: *ListSelfTraverser, root: IDX, comptime allowed_paths: AllowedPaths) IDX {
                    const new_frame = StackFrame{
                        .this = root,
                        .next_child_for_each_path = make: {
                            var out: [NUM_CHILD_PATHS]IDX = undefined;
                            inline for (FIRST_CHILD_FIELDS, 0..) |FIRST_CHILD_FIELD, i| {
                                if (comptime allowed_paths.path_is_allowed(@intCast(i))) {
                                    out[i] = self.list.get_field(FIRST_CHILD_FIELD, root);
                                } else {
                                    out[i] = NULL_IDX;
                                }
                            }
                            break :make out;
                        },
                        .curr_path = 0,
                    };
                    const new_depth = self.stack.append_one_with_growth_get_idx(new_frame, self.stack_growth, self.passed_alloc);
                    if (comptime MAX_STACK_MODE == .TRACK_MAX_STACK_LEN) {
                        self.max_stack_len = @max(self.max_stack_len, new_depth);
                    }
                    return new_depth;
                }
                inline fn increment_next_child(self: *ListSelfTraverser, depth: IDX, curr_child_idx: IDX) void {
                    var next = if (comptime HAS_NEXT_SIBLING_FIELD) self.list.get_field(NEXT_SIBLING_FIELD, curr_child_idx) else NULL_IDX;
                    const frame = &hydrate(self.stack.root_ptr)[depth];
                    frame.next_child_for_each_path[frame.curr_path] = next;
                    while (next == NULL_IDX and frame.curr_path < (NUM_CHILD_PATHS - 1)) {
                        frame.curr_path += 1;
                        next = frame.next_child_for_each_path[frame.curr_path];
                    }
                }
                inline fn pop_stack_frame(self: *ListSelfTraverser, depth: IDX) struct { IDX, bool } {
                    self.stack.data_len = depth;
                    const more_to_process = depth > 0;
                    const new_depth = @max(1, depth) - 1;
                    return .{ new_depth, more_to_process };
                }
                inline fn do_action_on_all_nodes_unordered_no_gaps(
                    self: *ListSelfTraverser,
                    root: u32,
                    action_context: anytype,
                    comptime ACTION_CONTEXT: anytype,
                    comptime ACTION_ERROR: ?type,
                    comptime ACTION_FN_KIND: FuncParamType,
                    action: ForEachActionRT(ACTION_FN_KIND, @TypeOf(action_context), @TypeOf(ACTION_CONTEXT), ACTION_ERROR),
                    comptime ACTION: ForEachActionCT(ACTION_FN_KIND, @TypeOf(action_context), @TypeOf(ACTION_CONTEXT), ACTION_ERROR),
                ) if (ACTION_ERROR) |AE| AE!void else void {
                    return self.list.for_each_in_range_advanced(root, null, MAX_LEN, action_context, ACTION_CONTEXT, ACTION_ERROR, ACTION_FN_KIND, action, ACTION);
                }
                pub fn do_action_on_all_nodes(
                    self: *ListSelfTraverser,
                    comptime ORDER: Order,
                    comptime allowed_paths: AllowedPaths,
                    root: IDX,
                    action_context: anytype,
                    comptime ACTION_CONTEXT: anytype,
                    comptime ACTION_ERROR: ?type,
                    comptime ACTION_FN_KIND: FuncParamType,
                    action: ForEachActionRT(ACTION_FN_KIND, @TypeOf(action_context), @TypeOf(ACTION_CONTEXT), ACTION_ERROR),
                    comptime ACTION: ForEachActionCT(ACTION_FN_KIND, @TypeOf(action_context), @TypeOf(ACTION_CONTEXT), ACTION_ERROR),
                ) if (ACTION_ERROR) |AE| (if (ORDER == .ANY_ORDER_NO_IDX_GAPS_ROOT_IDX_TO_LAST_IDX) AE else (AE || AllocErr || TraverserError))!void else (AllocErr || TraverserError)!void {
                    if (comptime ORDER == .ANY_ORDER_NO_IDX_GAPS_ROOT_IDX_TO_LAST_IDX) {
                        return self.do_action_on_all_nodes_unordered_no_gaps(root, action_context, ACTION_CONTEXT, ACTION_ERROR, ACTION_FN_KIND, action, ACTION);
                    }
                    self.stack.data_len = 0;
                    if (root == NULL_IDX) return;
                    if (root >= self.list.get_len()) {
                        return TraverserError.index_out_of_bounds;
                    }
                    if (comptime ORDER == .PARENTS_FIRST or ORDER == .ANY_ORDER_MIGHT_HAVE_IDX_GAPS) {
                        if (comptime ACTION_ERROR != null) {
                            try eval_for_each(self.list, root, ACTION_ERROR, ACTION_FN_KIND, action_context, ACTION_CONTEXT, action, ACTION);
                        } else {
                            eval_for_each(self.list, root, ACTION_ERROR, ACTION_FN_KIND, action_context, ACTION_CONTEXT, action, ACTION);
                        }
                    }
                    var depth = self.push_stack_frame(root, allowed_paths);
                    var more_to_process: bool = true;
                    loop: while (more_to_process) {
                        const curr_child_idx = self.get_next_child(depth);
                        if (curr_child_idx != NULL_IDX) {
                            if (curr_child_idx >= self.list.get_len()) {
                                return TraverserError.index_out_of_bounds;
                            }
                            self.stack.grow_capacity_if_needed_for_n_more_elems(1, self.stack_growth, self.passed_alloc);
                            self.increment_next_child(depth, curr_child_idx);
                            if (comptime ORDER == .PARENTS_FIRST or ORDER == .ANY_ORDER_MIGHT_HAVE_IDX_GAPS) {
                                if (comptime ACTION_ERROR != null) {
                                    try eval_for_each(self.list, curr_child_idx, ACTION_ERROR, ACTION_FN_KIND, action_context, ACTION_CONTEXT, action, ACTION);
                                } else {
                                    eval_for_each(self.list, curr_child_idx, ACTION_ERROR, ACTION_FN_KIND, action_context, ACTION_CONTEXT, action, ACTION);
                                }
                            }
                            depth = self.push_stack_frame(curr_child_idx, allowed_paths);
                            continue :loop;
                        }
                        if (comptime ORDER == .CHILDREN_FIRST) {
                            if (comptime ACTION_ERROR != null) {
                                try eval_for_each(self.list, hydrate(self.stack.root_ptr)[depth].this, ACTION_ERROR, ACTION_FN_KIND, action_context, ACTION_CONTEXT, action, ACTION);
                            } else {
                                eval_for_each(self.list, hydrate(self.stack.root_ptr)[depth].this, ACTION_ERROR, ACTION_FN_KIND, action_context, ACTION_CONTEXT, action, ACTION);
                            }
                        }
                        depth, more_to_process = self.pop_stack_frame(depth);
                    }
                    return;
                }
            };
        }
    };
}
