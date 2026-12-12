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
const KindInfo = Type.KindInfo;
const Assert = Root.Assert;
const Utils = Root.Utils;
const Common = Root.CommonTypes;
const Test = Root.Testing;
const dummy_alloc = Root.Allocator.Dummy.allocator_panic_free_noop;
const AllocModule = Root.Allocator;
const AllocSource = AllocModule.AllocSource;
const AllocAdapter = AllocModule.AllocatorAdapter;
const Random = std.Random;
const Io = std.Io;
const Growth = Common.GrowthModel;
const FuncParamType = Common.FuncParamType;
const ErrorBehavior = Common.ErrorBehavior;
const AllocErr = Utils.Alloc.AllocErr;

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
const FieldLayout = GLS.FieldLayout;

/// A prototype struct for `BackingList`
fn BackingListSlot(comptime KEY: type, comptime VAL: type) type {
    return struct {
        state: CellState,
        key: KEY,
        val: VAL,
    };
}

/// This defines a backing list with a Struct-of-Arrays layout where the `state`, `key`, and `val`
/// fields of the prototype `BackingListSlot(VAL)` struct are all stored in separate contiguous memory regions,
fn BackingList(comptime KEY: type, comptime VAL: type) type {
    return ListSlice(.{
        .ELEM = BackingListSlot(KEY, VAL),
        .IDX = u64,
        .FIELD_LAYOUT = .SPLIT_FIELDS,
        .INDEX_LAYOUT = .SERIAL_INDEXES,
        .OWNERSHIP = .OWNED_ALLOCATED,
        .ALLOC_SOURCE = .PASSED_ALLOCATOR_INTERFACE,
    });
}

pub const DefaultHash = std.hash.Wyhash;

const GetMode = enum {
    VAL,
    PTR,
    PTR_CONST,

    pub fn Type(comptime self: GetMode, comptime opt: OptMode, comptime T: type) type {
        return switch (comptime self) {
            .VAL => switch (comptime opt) {
                .MUST_EXIST => T,
                .OPTIONAL => ?T,
            },
            .PTR => switch (comptime opt) {
                .MUST_EXIST => *T,
                .OPTIONAL => ?*T,
            },
            .PTR_CONST => switch (comptime opt) {
                .MUST_EXIST => *const T,
                .OPTIONAL => ?*const T,
            },
        };
    }
};
const OptMode = enum {
    MUST_EXIST,
    OPTIONAL,
};

pub const Overrides = struct {
    OVERRIDE_MAX_LOAD_PERCENT: ?MaxLoad = null,
    OVERRIDE_SIMD_LANE_COUNT: ?comptime_int = null,
};

pub const MaxLoadRational = struct {
    numerator: comptime_int,
    denominator: comptime_int,
};

pub const MaxLoad = union(enum) {
    RATIONAL: MaxLoadRational,
    BIT_SHIFT: comptime_int,

    pub fn fraction(comptime numerator: comptime_int, comptime denominator: comptime_int) MaxLoad {
        return MaxLoad{ .RATIONAL = .{ .numerator = numerator, .denominator = denominator } };
    }
    pub fn bit_shift(comptime shift: comptime_int) MaxLoad {
        return MaxLoad{ .BIT_SHIFT = shift };
    }

    pub fn calc(comptime self: MaxLoad, val: anytype) @TypeOf(val) {
        return switch (comptime self) {
            .RATIONAL => |frac| (val * frac.numerator) / frac.denominator,
            .BIT_SHIFT => |shift| val - (val >> shift),
        };
    }
};
const CellState = enum(u8) {
    EMPTY = 0b10000000,
    DELETED = 0b11111110,
    _,

    const FILLED_MASK_HI: u64 = 0b01111111;
    const EMPTY_MASK_LO: u8 = 0b10000000;

    inline fn raw(self: CellState) u8 {
        return @backingInt(self);
    }
    inline fn empty() CellState {
        return CellState.EMPTY;
    }
    inline fn deleted() CellState {
        return CellState.DELETED;
    }
    inline fn filled(hash_result: u64) CellState {
        return @fromBackingInt(@as(u8, @truncate(hash_result & FILLED_MASK_HI)));
    }
    inline fn is_filled(self: CellState) bool {
        return (@backingInt(self) & EMPTY_MASK_LO) == 0;
    }
    inline fn is_empty(self: CellState) bool {
        return self == .EMPTY;
    }
    inline fn is_deleted(self: CellState) bool {
        return self == .DELETED;
    }
    inline fn is_empty_or_deleted(self: CellState) bool {
        return (@backingInt(self) & EMPTY_MASK_LO) == EMPTY_MASK_LO;
    }
};

pub fn SwissHashMap(
    comptime KEY: type,
    comptime VAL: type,
    comptime HASH: fn (KEY) u64,
    comptime KEYS_EQUAL: fn (KEY, KEY) bool,
    comptime OVERRIDES: Overrides,
    comptime ALLOC_SOURCE: AllocSource,
) type {
    if (comptime OVERRIDES.OVERRIDE_MAX_LOAD_PERCENT) |MAX| {
        switch (MAX) {
            .RATIONAL => |frac| {
                assert_with_reason(frac.denominator > 0 and frac.numerator > 0 and frac.numerator <= frac.denominator, @src(), "when overriding the max-load values, `denominator` and `numerator` must be greater than 0, and `numerator` must be <= `denominator`, got `{d}/{d}`", .{ frac.numerator, frac.denominator });
            },
            .BIT_SHIFT => |shift| {
                assert_with_reason(shift > 0, @src(), "when overriding the max-load values, `shift` must be greater than 0, got `{d}`", .{shift});
            },
        }
    }
    return struct {
        const Self = @This();

        val_list: ValPtr = .{},
        state_list: StatePtr = .{},
        keys_list: KeyPtr = .{},
        len: u64 = 0,
        cap: u64 = 0,
        mask: u64 = 0,
        dead: u64 = 0,
        alloc: Alloc = .{},

        pub const Alloc = AllocAdapter(ALLOC_SOURCE);
        pub const ValPtr = Alloc.Pointer(VAL);
        pub const StatePtr = Alloc.Pointer(CellState);
        pub const KeyPtr = Alloc.Pointer(KEY);
        pub const PassedAlloc = Alloc.PassedAlloc;
        pub const InitAlloc = Alloc.InitAlloc;
        pub const CachedAlloc = Alloc.CachedAlloc;

        pub const SIMD_SIZE: comptime_int = @max(1, @min(64, if (OVERRIDES.OVERRIDE_SIMD_LANE_COUNT) |CNT| round_pow_2: {
            var out: comptime_int = @max(1, CNT);
            out -= 1;
            out |= out >> 1;
            out |= out >> 2;
            out |= out >> 4;
            out |= out >> 8;
            out |= out >> 16;
            out |= out >> 32;
            out += 1;
            break :round_pow_2 out;
        } else std.simd.suggestVectorLength(u8) orelse 1));
        const MAX_LOAD: MaxLoad = if (OVERRIDES.OVERRIDE_MAX_LOAD_PERCENT) |MAX| MAX else MaxLoad.bit_shift(3);
        const StateVector = @Vector(SIMD_SIZE, u8);
        const BoolVector = @Vector(SIMD_SIZE, bool);
        const EMPTY_STATE_VECTOR: StateVector = @splat(@backingInt(CellState.EMPTY));
        const DELETED_STATE_VECTOR: StateVector = @splat(@backingInt(CellState.DELETED));
        const BoolVectorInt = @Int(.unsigned, SIMD_SIZE);
        const INVALID_IDX = math.maxInt(u64);
        const List = BackingList(KEY, VAL);
        pub const HashParts = struct {
            code: u64,
            state: CellState,
        };
        pub fn init_capacity(cap: u64, init_alloc: InitAlloc) Self {
            var self = Self{
                .alloc = Alloc.new_from_init_alloc(init_alloc),
            };
            self.grow(cap, Alloc.init_to_passed_alloc(init_alloc));
            return self;
        }
        pub fn init_empty(cached_alloc: CachedAlloc) Self {
            return Self{ .alloc = Alloc.new(cached_alloc) };
        }
        pub fn clear(self: *Self) void {
            if (self.cap != 0) {
                @memset(self.state_list.ptr_many_never_null()[0..self.cap], CellState.EMPTY);
            }
            self.len = 0;
            self.dead = 0;
        }
        pub fn uninit(self: *Self, passed_alloc: PassedAlloc) void {
            if (self.cap != 0) {
                self.alloc.free_types(VAL, self.val_list, self.cap, passed_alloc);
                self.alloc.free_types(KEY, self.keys_list, self.cap, passed_alloc);
                self.alloc.free_types(CellState, self.state_list, self.cap + SIMD_SIZE, passed_alloc);
            }
            self.* = .{};
        }

        inline fn h1(key_hash: u64) u64 {
            return key_hash >> 7;
        }
        inline fn h2(key_hash: u64) CellState {
            return CellState.filled(key_hash);
        }
        inline fn h1_h2(key_hash: u64) struct { u64, CellState } {
            return .{ h1(key_hash), CellState.filled(key_hash) };
        }
        pub inline fn hash(key: KEY) u64 {
            return HASH(key);
        }
        pub inline fn hash_parts(key: KEY) HashParts {
            const hash_ = HASH(key);
            return HashParts{
                .code = h1(hash_),
                .state = h2(hash_),
            };
        }
        pub inline fn hash_to_parts(hash_: u64) HashParts {
            return HashParts{
                .code = h1(hash_),
                .state = h2(hash_),
            };
        }
        pub inline fn keys_equal(key_a: KEY, key_b: KEY) bool {
            return KEYS_EQUAL(key_a, key_b);
        }

        inline fn set_cells_empty(self: Self, start: u64, end_exclusive: u64) void {
            @memset(self.state_list.slice_range_never_null(start, end_exclusive), CellState.EMPTY);
        }

        pub fn contains_hash_parts(self: Self, key: KEY, key_hash_parts: HashParts) bool {
            if (self.cap == 0) return false;
            const self_state_list = self.state_list.ptr_many_never_null();
            const self_keys_list = self.keys_list.ptr_many_never_null();
            if (comptime SIMD_SIZE > 1) {
                var index: u64 = key_hash_parts.code & self.mask;
                const key_state_vec: StateVector = @splat(key_hash_parts.state.raw());
                while (true) {
                    const stored_state_vec: StateVector = @as(*align(1) const StateVector, @ptrCast(&self_state_list[index])).*;
                    const match_state_vec: BoolVector = stored_state_vec == key_state_vec;
                    var match_state_int: BoolVectorInt = @bitCast(match_state_vec);
                    while (match_state_int != 0) {
                        const lane: u64 = @ctz(match_state_int);
                        const pos: u64 = (index + lane) & self.mask;
                        if (KEYS_EQUAL(key, self_keys_list[pos])) return true;
                        match_state_int &= (match_state_int - 1);
                    }
                    const empty_state_vec: BoolVector = stored_state_vec == EMPTY_STATE_VECTOR;
                    const empty_state_int: BoolVectorInt = @bitCast(empty_state_vec);
                    if (empty_state_int != 0) return false;
                    index = (index + SIMD_SIZE) & self.mask;
                }
            } else {
                var index: u64 = key_hash_parts.code & self.mask;
                while (true) {
                    const stored_state = self_state_list[index];
                    if (stored_state == key_hash_parts.state) {
                        if (KEYS_EQUAL(key, self_keys_list[index])) return true;
                    }
                    if (stored_state.is_empty()) return false;
                    index = (index + 1) & self.mask;
                }
            }
        }
        pub inline fn contains_hash(self: Self, key: KEY, key_hash: u64) bool {
            return self.contains_hash_parts(key, hash_to_parts(key_hash));
        }
        pub inline fn contains(self: Self, key: KEY) bool {
            return self.contains_hash(key, HASH(key));
        }
        fn get_internal(self: Self, key: KEY, key_hash_parts: HashParts, comptime MODE: GetMode, comptime OPT: OptMode) MODE.Type(OPT, VAL) {
            if (self.cap == 0) {
                switch (comptime OPT) {
                    .MUST_EXIST => assert_unreachable(@src(), "hash map contains 0 items, nothing to get", .{}),
                    .OPTIONAL => return null,
                }
            }
            const self_state_list = self.state_list.ptr_many_never_null();
            const self_keys_list = self.keys_list.ptr_many_never_null();
            const self_val_list = self.val_list.ptr_many_never_null();
            if (comptime SIMD_SIZE > 1) {
                var index: u64 = key_hash_parts.code & self.mask;
                const key_state_vec: StateVector = @splat(key_hash_parts.state.raw());
                while (true) {
                    const stored_state_vec: StateVector = @as(*align(1) const StateVector, @ptrCast(&self_state_list[index])).*;
                    const match_state_vec: BoolVector = stored_state_vec == key_state_vec;
                    var match_state_int: BoolVectorInt = @bitCast(match_state_vec);
                    while (match_state_int != 0) {
                        const lane: u64 = @ctz(match_state_int);
                        const pos: u64 = (index + lane) & self.mask;
                        if (KEYS_EQUAL(key, self_keys_list[pos])) return switch (comptime MODE) {
                            .VAL => self_val_list[pos],
                            .PTR => &self_val_list[pos],
                            .PTR_CONST => &self_val_list[pos],
                        };
                        match_state_int &= (match_state_int - 1);
                    }
                    const empty_state_vec: BoolVector = stored_state_vec == EMPTY_STATE_VECTOR;
                    const empty_state_int: BoolVectorInt = @bitCast(empty_state_vec);
                    if (empty_state_int != 0) {
                        switch (comptime OPT) {
                            .MUST_EXIST => {
                                assert_unreachable(@src(), "key not contained in hash map", .{});
                                return undefined;
                            },
                            .OPTIONAL => {
                                return null;
                            },
                        }
                    }
                    index = (index + SIMD_SIZE) & self.mask;
                }
            } else {
                var index: u64 = key_hash_parts.code & self.mask;
                while (true) {
                    const stored_state = self_state_list[index];
                    if (stored_state == key_hash_parts.state) {
                        if (KEYS_EQUAL(key, self_keys_list[index])) return switch (comptime MODE) {
                            .VAL => self_val_list[index],
                            .PTR => &self_val_list[index],
                            .PTR_CONST => &self_val_list[index],
                        };
                    }
                    if (stored_state.is_empty()) {
                        switch (comptime OPT) {
                            .MUST_EXIST => {
                                assert_unreachable(@src(), "key not contained in hash map", .{});
                                return undefined;
                            },
                            .OPTIONAL => {
                                return null;
                            },
                        }
                    }
                    index = (index + 1) & self.mask;
                }
            }
        }
        pub fn get_key_hash_parts(self: Self, key: KEY, key_hash_parts: HashParts) VAL {
            return self.get_internal(key, key_hash_parts, .VAL, .MUST_EXIST);
        }
        pub fn get_key_hash(self: Self, key: KEY, key_hash: u64) VAL {
            const parts = hash_to_parts(key_hash);
            return self.get_internal(key, parts, .VAL, .MUST_EXIST);
        }
        pub fn get(self: Self, key: KEY) VAL {
            const parts = hash_parts(key);
            return self.get_internal(key, parts, .VAL, .MUST_EXIST);
        }
        pub fn get_if_exists_key_hash_parts(self: Self, key: KEY, key_hash_parts: HashParts) ?VAL {
            return self.get_internal(key, key_hash_parts, .VAL, .OPTIONAL);
        }
        pub fn get_if_exists_key_hash(self: Self, key: KEY, key_hash: u64) ?VAL {
            const parts = hash_to_parts(key_hash);
            return self.get_internal(key, parts, .VAL, .OPTIONAL);
        }
        pub fn get_if_exists(self: Self, key: KEY) ?VAL {
            const parts = hash_parts(key);
            return self.get_internal(key, parts, .VAL, .OPTIONAL);
        }
        pub fn get_ptr_key_hash_parts(self: Self, key: KEY, key_hash_parts: HashParts) *VAL {
            return self.get_internal(key, key_hash_parts, .PTR, .MUST_EXIST);
        }
        pub fn get_ptr_key_hash(self: Self, key: KEY, key_hash: u64) *VAL {
            const parts = hash_to_parts(key_hash);
            return self.get_internal(key, parts, .PTR, .MUST_EXIST);
        }
        pub fn get_ptr(self: Self, key: KEY) *VAL {
            const parts = hash_parts(key);
            return self.get_internal(key, parts, .PTR, .MUST_EXIST);
        }
        pub fn get_ptr_if_exists_key_hash_parts(self: Self, key: KEY, key_hash_parts: HashParts) ?*VAL {
            return self.get_internal(key, key_hash_parts, .PTR, .OPTIONAL);
        }
        pub fn get_ptr_if_exists_key_hash(self: Self, key: KEY, key_hash: u64) ?*VAL {
            const parts = hash_to_parts(key_hash);
            return self.get_internal(key, parts, .PTR, .OPTIONAL);
        }
        pub fn get_ptr_if_exists(self: Self, key: KEY) ?*VAL {
            const parts = hash_parts(key);
            return self.get_internal(key, parts, .PTR, .OPTIONAL);
        }
        pub fn get_ptr_const_key_hash_parts(self: Self, key: KEY, key_hash_parts: HashParts) *const VAL {
            return self.get_internal(key, key_hash_parts, .PTR_CONST, .MUST_EXIST);
        }
        pub fn get_ptr_const_key_hash(self: Self, key: KEY, key_hash: u64) *const VAL {
            const parts = hash_to_parts(key_hash);
            return self.get_internal(key, parts, .PTR_CONST, .MUST_EXIST);
        }
        pub fn get_ptr_const(self: Self, key: KEY) *const VAL {
            const parts = hash_parts(key);
            return self.get_internal(key, parts, .PTR_CONST, .MUST_EXIST);
        }
        pub fn get_ptr_const_if_exists_key_hash_parts(self: Self, key: KEY, key_hash_parts: HashParts) ?*const VAL {
            return self.get_internal(key, key_hash_parts, .PTR_CONST, .OPTIONAL);
        }
        pub fn get_ptr_const_if_exists_key_hash(self: Self, key: KEY, key_hash: u64) ?*const VAL {
            const parts = hash_to_parts(key_hash);
            return self.get_internal(key, parts, .PTR_CONST, .OPTIONAL);
        }
        pub fn get_ptr_const_if_exists(self: Self, key: KEY) ?*const VAL {
            const parts = hash_parts(key);
            return self.get_internal(key, parts, .PTR_CONST, .OPTIONAL);
        }

        fn set_state(self: Self, index: u64, state: CellState) void {
            const self_state_list = self.state_list.ptr_many_never_null();
            if (comptime SIMD_SIZE > 1) {
                const mirrored_index = ((index -% SIMD_SIZE) & self.mask) + SIMD_SIZE;
                self_state_list[index] = state;
                self_state_list[mirrored_index] = state;
            } else {
                self_state_list[index] = state;
            }
        }

        fn pow2_ceil(value: u64) u64 {
            var out = value - 1;
            out |= out >> 1;
            out |= out >> 2;
            out |= out >> 4;
            out |= out >> 8;
            out |= out >> 16;
            out |= out >> 32;
            return out + 1;
        }

        fn grow_internal(self: *Self, min_slots: u64, passed_alloc: PassedAlloc) void {
            var new_cap: u64 = pow2_ceil(@max(SIMD_SIZE, self.cap << 1));
            while (MAX_LOAD.calc(new_cap) <= min_slots) {
                new_cap <<= 1;
            }
            const new_state_cap = new_cap + SIMD_SIZE;
            const old_vals = self.val_list;
            const old_keys = self.keys_list;
            const old_states = self.state_list;
            const old_cap = self.cap;
            const old_state_cap = self.cap + SIMD_SIZE;
            self.val_list = self.alloc.alloc_types(VAL, new_cap, passed_alloc).to_non_null();
            self.keys_list = self.alloc.alloc_types(KEY, new_cap, passed_alloc).to_non_null();
            self.state_list = self.alloc.alloc_types(CellState, new_state_cap, passed_alloc).to_non_null();
            self.cap = new_cap;
            self.mask = new_cap - 1;
            self.len = 0;
            self.dead = 0;
            self.set_cells_empty(0, new_state_cap);
            var old_idx: u64 = 0;
            while (old_idx < old_cap) : (old_idx += 1) {
                const old_state: CellState = old_states.get_at_index(@intCast(old_idx));
                if (old_state.is_filled()) {
                    self.insert_remap(old_keys.get_at_index(@intCast(old_idx)), old_vals.get_at_index(@intCast(old_idx)));
                }
            }
            if (old_cap != 0) {
                self.alloc.free_types(VAL, old_vals, @intCast(old_cap), passed_alloc);
                self.alloc.free_types(KEY, old_keys, @intCast(old_cap), passed_alloc);
                self.alloc.free_types(CellState, old_states, @intCast(old_state_cap), passed_alloc);
            }
        }

        pub inline fn grow(self: *Self, min_capacity: u64, passed_alloc: PassedAlloc) void {
            if (self.cap < min_capacity) {
                return self.grow_internal(min_capacity, passed_alloc);
            }
        }

        fn insert_remap(self: *Self, key: KEY, val: VAL) void {
            const self_state_list = self.state_list.ptr_many_never_null();
            const self_keys_list = self.keys_list.ptr_many_never_null();
            const self_val_list = self.val_list.ptr_many_never_null();
            const key_hash_parts: HashParts = hash_parts(key);
            if (comptime SIMD_SIZE > 1) {
                var index = key_hash_parts.code & self.mask;
                while (true) {
                    const stored_state_vec: StateVector = @as(*align(1) const StateVector, @ptrCast(&self_state_list[index])).*;

                    const empty_state_vec: BoolVector = stored_state_vec == EMPTY_STATE_VECTOR;
                    const empty_state_int: BoolVectorInt = @bitCast(empty_state_vec);

                    if (empty_state_int != 0) {
                        const lane = @ctz(empty_state_int);
                        const true_index = (index + lane) & self.mask;

                        self.set_state(true_index, key_hash_parts.state);
                        self_keys_list[true_index] = key;
                        self_val_list[true_index] = val;
                        self.len += 1;
                        return;
                    }
                    index = (index + SIMD_SIZE) & self.mask;
                }
            } else {
                var index: u64 = key_hash_parts.code & self.mask;
                while (true) {
                    const stored_state = self_state_list[index];
                    if (stored_state.is_empty()) {
                        self_keys_list[index] = key;
                        self.set_state(index, key_hash_parts.state);
                        self_val_list[index] = val;
                        self.len += 1;
                        return;
                    }
                    index = (index + 1) & self.mask;
                }
            }
        }

        pub fn insert_key_hash_parts_get_idx_assume_cap(self: *Self, key: KEY, key_hash_parts: HashParts) u64 {
            const self_state_list = self.state_list.ptr_many_never_null();
            const self_keys_list = self.keys_list.ptr_many_never_null();
            if (comptime SIMD_SIZE > 1) {
                var index = key_hash_parts.code & self.mask;
                var first_deleted: u64 = INVALID_IDX;
                const key_state_vec: StateVector = @splat(key_hash_parts.state.raw());
                while (true) {
                    const stored_state_vec: StateVector = @as(*align(1) const StateVector, @ptrCast(&self_state_list[index])).*;
                    const match_state_vec: BoolVector = stored_state_vec == key_state_vec;
                    var match_state_int: BoolVectorInt = @bitCast(match_state_vec);
                    while (match_state_int != 0) {
                        const lane: u64 = @ctz(match_state_int);
                        const true_index: u64 = (index + lane) & self.mask;
                        if (KEYS_EQUAL(key, self_keys_list[true_index])) {
                            return true_index;
                        }
                        match_state_int &= (match_state_int - 1);
                    }
                    const empty_state_vec: BoolVector = stored_state_vec == EMPTY_STATE_VECTOR;
                    const empty_state_int: BoolVectorInt = @bitCast(empty_state_vec);
                    const deleted_state_vec: BoolVector = stored_state_vec == DELETED_STATE_VECTOR;
                    const deleted_state_int: BoolVectorInt = @bitCast(deleted_state_vec);

                    if (empty_state_int != 0) {
                        var target_index = first_deleted;
                        if (target_index == INVALID_IDX) {
                            const avail_state_int: BoolVectorInt = empty_state_int | deleted_state_int;
                            const lane = @ctz(avail_state_int);
                            target_index = (index + lane) & self.mask;
                        }

                        if (self_state_list[target_index].is_deleted()) {
                            self.dead -= 1;
                        }
                        self.set_state(target_index, key_hash_parts.state);
                        self_keys_list[target_index] = key;
                        self.len += 1;
                        return target_index;
                    }
                    if (first_deleted == INVALID_IDX and deleted_state_int != 0) {
                        const lane = @ctz(deleted_state_int);
                        first_deleted = (index + lane) & self.mask;
                    }

                    index = (index + SIMD_SIZE) & self.mask;
                }
            } else {
                var index: u64 = key_hash_parts.code & self.mask;
                var first_deleted: u64 = INVALID_IDX;
                while (true) {
                    const stored_state = self_state_list[index];
                    if (stored_state == key_hash_parts.state and KEYS_EQUAL(self_keys_list[index], key)) {
                        return index;
                    }
                    if (stored_state.is_deleted()) {
                        if (first_deleted == INVALID_IDX) {
                            first_deleted = index;
                        }
                    }
                    if (stored_state.is_empty()) {
                        const target_index = if (first_deleted != INVALID_IDX) first_deleted else index;
                        self_keys_list[target_index] = key;
                        self.set_state(target_index, key_hash_parts.state);
                        self.len += 1;
                        if (target_index == first_deleted) {
                            self.dead -= 1;
                        }
                        return target_index;
                    }
                    index = (index + 1) & self.mask;
                }
            }
        }
        pub fn insert_key_hash_parts_get_idx(self: *Self, key: KEY, key_hash_parts: HashParts, passed_alloc: PassedAlloc) u64 {
            const len_plus_dead_plus_one = self.len + self.dead + 1;
            if (len_plus_dead_plus_one >= MAX_LOAD.calc(self.cap)) {
                self.grow_internal(len_plus_dead_plus_one, passed_alloc);
            }
            return self.insert_key_hash_parts_get_idx_assume_cap(key, key_hash_parts);
        }
        pub inline fn insert_key_hash_get_idx_assume_cap(self: *Self, key: KEY, key_hash: u64) u64 {
            const key_hash_parts = hash_to_parts(key_hash);
            return self.insert_key_hash_parts_get_idx_assume_cap(key, key_hash_parts);
        }
        pub inline fn insert_key_hash_get_idx(self: *Self, key: KEY, key_hash: u64, passed_alloc: PassedAlloc) u64 {
            const key_hash_parts = hash_to_parts(key_hash);
            return self.insert_key_hash_parts_get_idx(key, key_hash_parts, passed_alloc);
        }
        pub inline fn insert_key_get_idx_assume_cap(self: *Self, key: KEY) u64 {
            const key_hash_parts = hash_parts(key);
            return self.insert_key_hash_parts_get_idx_assume_cap(key, key_hash_parts);
        }
        pub inline fn insert_key_get_idx(self: *Self, key: KEY, passed_alloc: PassedAlloc) u64 {
            const key_hash_parts = hash_parts(key);
            return self.insert_key_hash_parts_get_idx(key, key_hash_parts, passed_alloc);
        }
        pub inline fn insert_key_hash_parts_get_ptr_assume_cap(self: *Self, key: KEY, key_hash_parts: HashParts) *VAL {
            const idx = self.insert_key_hash_parts_get_idx_assume_cap(key, key_hash_parts);
            return &self.val_list.ptr_many_never_null()[idx];
        }
        pub inline fn insert_key_hash_parts_get_ptr(self: *Self, key: KEY, key_hash_parts: HashParts, passed_alloc: PassedAlloc) *VAL {
            const idx = self.insert_key_hash_parts_get_idx(key, key_hash_parts, passed_alloc);
            return &self.val_list.ptr_many_never_null()[idx];
        }
        pub inline fn insert_key_hash_get_ptr_assume_cap(self: *Self, key: KEY, key_hash: u64) *VAL {
            const idx = self.insert_key_hash_get_idx_assume_cap(key, key_hash);
            return &self.val_list.ptr_many_never_null()[idx];
        }
        pub inline fn insert_key_hash_get_ptr(self: *Self, key: KEY, key_hash: u64, passed_alloc: PassedAlloc) *VAL {
            const idx = self.insert_key_hash_get_idx(key, key_hash, passed_alloc);
            return &self.val_list.ptr_many_never_null()[idx];
        }
        pub inline fn insert_key_get_ptr_assume_cap(self: *Self, key: KEY) *VAL {
            const idx = self.insert_key_get_idx_assume_cap(key);
            return &self.val_list.ptr_many_never_null()[idx];
        }
        pub inline fn insert_key_get_ptr(self: *Self, key: KEY, passed_alloc: PassedAlloc) *VAL {
            const idx = self.insert_key_get_idx(key, passed_alloc);
            return &self.val_list.ptr_many_never_null()[idx];
        }
        pub inline fn insert_hash_parts_assume_cap(self: *Self, key: KEY, val: VAL, key_hash_parts: HashParts) void {
            const idx = self.insert_key_hash_parts_get_idx_assume_cap(key, key_hash_parts);
            self.val_list.set_at_index(@intCast(idx), val);
        }
        pub inline fn insert_hash_parts(self: *Self, key: KEY, val: VAL, key_hash_parts: HashParts, passed_alloc: PassedAlloc) void {
            const idx = self.insert_key_hash_parts_get_idx(key, key_hash_parts, passed_alloc);
            self.val_list.set_at_index(@intCast(idx), val);
        }
        pub inline fn insert_hash_assume_cap(self: *Self, key: KEY, val: VAL, key_hash: u64) void {
            const idx = self.insert_key_hash_get_idx_assume_cap(key, key_hash);
            self.val_list.set_at_index(@intCast(idx), val);
        }
        pub inline fn insert_hash(self: *Self, key: KEY, val: VAL, key_hash: u64, passed_alloc: PassedAlloc) void {
            const idx = self.insert_key_hash_get_idx(key, key_hash, passed_alloc);
            self.val_list.set_at_index(@intCast(idx), val);
        }
        pub inline fn insert_assume_cap(self: *Self, key: KEY, val: VAL) void {
            const idx = self.insert_key_get_idx_assume_cap(key);
            self.val_list.set_at_index(@intCast(idx), val);
        }
        pub inline fn insert(self: *Self, key: KEY, val: VAL, passed_alloc: PassedAlloc) void {
            const idx = self.insert_key_get_idx(key, passed_alloc);
            self.val_list.set_at_index(@intCast(idx), val);
        }

        pub fn remove_key_hash_parts(self: *Self, key: KEY, key_hash_parts: HashParts) VAL {
            if (self.cap == 0) {
                assert_unreachable(@src(), "key `{}` did not exist in hash map", .{key});
            }
            const self_state_list = self.state_list.ptr_many_never_null();
            const self_keys_list = self.keys_list.ptr_many_never_null();
            const self_val_list = self.val_list.ptr_many_never_null();
            if (comptime SIMD_SIZE > 1) {
                var index: u64 = key_hash_parts.code & self.mask;
                const key_state_vec: StateVector = @splat(key_hash_parts.state.raw());
                while (true) {
                    const stored_state_vec: StateVector = @as(*align(1) const StateVector, @ptrCast(&self_state_list[index])).*;
                    const match_state_vec: BoolVector = stored_state_vec == key_state_vec;
                    var match_state_int: BoolVectorInt = @bitCast(match_state_vec);
                    while (match_state_int != 0) {
                        const lane: u64 = @ctz(match_state_int);
                        const pos: u64 = (index + lane) & self.mask;
                        if (KEYS_EQUAL(key, self_keys_list[pos])) {
                            self.set_state(pos, .DELETED);
                            self.len -= 1;
                            self.dead += 1;
                            return self_val_list[pos];
                        }
                        match_state_int &= (match_state_int - 1);
                    }
                    const empty_state_vec: BoolVector = stored_state_vec == EMPTY_STATE_VECTOR;
                    const empty_state_int: BoolVectorInt = @bitCast(empty_state_vec);
                    if (empty_state_int != 0) {
                        assert_unreachable(@src(), "key `{}` did not exist in hash map", .{key});
                    }

                    index = (index + SIMD_SIZE) & self.mask;
                }
            } else {
                var index: u64 = key_hash_parts.code & self.mask;
                while (true) {
                    const stored_state: CellState = self_state_list[index];
                    if (stored_state.is_empty()) {
                        assert_unreachable(@src(), "key `{}` did not exist in hash map", .{key});
                    }
                    if (stored_state == key_hash_parts.state and KEYS_EQUAL(self_keys_list[index], key)) {
                        self.set_state(index, CellState.DELETED);
                        self.len -= 1;
                        self.dead += 1;
                        return self_val_list[index];
                    }
                    index = (index + 1) & self.mask;
                }
            }
        }
        pub inline fn remove_key_hash(self: *Self, key: KEY, key_hash: u64) VAL {
            return self.remove_key_hash_parts(key, hash_to_parts(key_hash));
        }
        pub inline fn remove_key(self: *Self, key: KEY) VAL {
            return self.remove_key_hash_parts(key, hash_parts(key));
        }
        pub fn remove_key_hash_parts_if_exists(self: *Self, key: KEY, key_hash_parts: HashParts) ?VAL {
            if (self.cap == 0) return null;
            const self_state_list = self.state_list.ptr_many_never_null();
            const self_keys_list = self.keys_list.ptr_many_never_null();
            const self_val_list = self.val_list.ptr_many_never_null();
            if (comptime SIMD_SIZE > 1) {
                var index: u64 = key_hash_parts.code & self.mask;
                const key_state_vec: StateVector = @splat(key_hash_parts.state.raw());
                while (true) {
                    const stored_state_vec: StateVector = @as(*align(1) const StateVector, @ptrCast(&self_state_list[index])).*;
                    const match_state_vec: BoolVector = stored_state_vec == key_state_vec;
                    var match_state_int: BoolVectorInt = @bitCast(match_state_vec);
                    while (match_state_int != 0) {
                        const lane: u64 = @ctz(match_state_int);
                        const pos: u64 = (index + lane) & self.mask;
                        if (KEYS_EQUAL(key, self_keys_list[pos])) {
                            self.set_state(pos, .DELETED);
                            self.len -= 1;
                            self.dead += 1;
                            return self_val_list[pos];
                        }
                        match_state_int &= (match_state_int - 1);
                    }
                    const empty_state_vec: BoolVector = stored_state_vec == EMPTY_STATE_VECTOR;
                    const empty_state_int: BoolVectorInt = @bitCast(empty_state_vec);
                    if (empty_state_int != 0) return null;

                    index = (index + SIMD_SIZE) & self.mask;
                }
            } else {
                var index: u64 = key_hash_parts.code & self.mask;
                while (true) {
                    const stored_state: CellState = self_state_list[index];
                    if (stored_state.is_empty()) return null;
                    if (stored_state == key_hash_parts.state and KEYS_EQUAL(self_keys_list[index], key)) {
                        self.set_state(index, CellState.DELETED);
                        self.len -= 1;
                        self.dead += 1;
                        return self_val_list[index];
                    }
                    index = (index + 1) & self.mask;
                }
            }
        }
        pub inline fn remove_key_hash_if_exists(self: *Self, key: KEY, key_hash: u64) ?VAL {
            return self.remove_key_hash_parts_if_exists(key, hash_to_parts(key_hash));
        }
        pub inline fn remove_key_if_exists(self: *Self, key: KEY) ?VAL {
            return self.remove_key_hash_parts_if_exists(key, hash_parts(key));
        }
        pub inline fn delete_key_hash_parts(self: *Self, key: KEY, key_hash_parts: HashParts) void {
            _ = self.remove_key_hash_parts(key, key_hash_parts);
        }
        pub inline fn delete_key_hash(self: *Self, key: KEY, key_hash: u64) void {
            _ = self.remove_key_hash(key, key_hash);
        }
        pub inline fn delete_key(self: *Self, key: KEY) void {
            _ = self.remove_key(key);
        }
        pub inline fn delete_key_hash_parts_report_existed(self: *Self, key: KEY, key_hash_parts: HashParts) bool {
            return self.remove_key_hash_parts_if_exists(key, key_hash_parts) != null;
        }
        pub inline fn delete_key_hash_report_existed(self: *Self, key: KEY, key_hash: u64) bool {
            return self.remove_key_hash_if_exists(key, key_hash) != null;
        }
        pub inline fn delete_key_report_existed(self: *Self, key: KEY) bool {
            return self.remove_key_if_exists(key) != null;
        }

        pub inline fn iterator(self: *const Self) Iterator {
            return Iterator.init(self);
        }

        pub const Iterator = struct {
            map: *const Self,
            curr: u64 = 0,

            pub fn init(map: *const Self) Iterator {
                return Iterator{
                    .map = map,
                };
            }

            pub fn next_val(self: *Iterator) ?VAL {
                while (self.curr < self.map.cap) {
                    const state = self.map.state_list.get_at_index(@intCast(self.curr));

                    if (state.is_filled()) {
                        const val = self.map.val_list.get_at_index(@intCast(self.curr));
                        self.curr += 1;
                        return val;
                    }
                    self.curr += 1;
                }
                return null;
            }
            pub fn next_key_val(self: *Iterator) ?KeyVal {
                while (self.curr < self.map.cap) {
                    const state = self.map.state_list.get_at_index(@intCast(self.curr));

                    if (state.is_filled()) {
                        const val = self.map.val_list.get_at_index(@intCast(self.curr));
                        const key = self.map.keys_list.get_at_index(@intCast(self.curr));
                        self.curr += 1;
                        return KeyVal{ .key = key, .val = val };
                    }
                    self.curr += 1;
                }
                return null;
            }
            pub fn next_key_val_ptr(self: *Iterator) ?KeyValPtr {
                while (self.curr < self.map.cap) {
                    const state = self.map.state_list.get_at_index(@intCast(self.curr));

                    if (state.is_filled()) {
                        const val: *VAL = &self.map.val_list.increment(@intCast(self.curr)).ptr_many_never_null()[0];
                        const key = self.map.keys_list.get_at_index(@intCast(self.curr));
                        self.curr += 1;
                        return KeyValPtr{ .key = key, .val = val };
                    }
                    self.curr += 1;
                }
                return null;
            }
            pub fn next_key_val_ptr_const(self: *Iterator) ?KeyValPtrConst {
                while (self.curr < self.map.cap) {
                    const state = self.map.state_list.get_at_index(@intCast(self.curr));

                    if (state.is_filled()) {
                        const val: *const VAL = &self.map.val_list.increment(@intCast(self.curr)).ptr_many_never_null()[0];
                        const key = self.map.keys_list.get_at_index(@intCast(self.curr));
                        self.curr += 1;
                        return KeyValPtrConst{ .key = key, .val = val };
                    }
                    self.curr += 1;
                }
                return null;
            }
            pub fn next_key(self: *Iterator) ?KEY {
                while (self.curr < self.map.cap) {
                    const state = self.map.state_list.get_at_index(@intCast(self.curr));

                    if (state.is_filled()) {
                        const key = self.map.keys_list.get_at_index(@intCast(self.curr));
                        self.curr += 1;
                        return key;
                    }
                    self.curr += 1;
                }
                return null;
            }
        };
        pub const KeyVal = struct {
            key: KEY,
            val: VAL,
        };
        pub const KeyValPtr = struct {
            key: KEY,
            val: *VAL,
        };
        pub const KeyValPtrConst = struct {
            key: KEY,
            val: *const VAL,
        };
    };
}

pub fn GlobalSwissHashMap(
    comptime KEY: type,
    comptime VAL: type,
    comptime HASH: fn (KEY) u64,
    comptime KEYS_EQUAL: fn (KEY, KEY) bool,
    comptime OVERRIDES: Overrides,
    comptime ALLOC_SOURCE: AllocSource,
) type {
    return struct {
        const Self = @This();
        const Map = SwissHashMap(KEY, VAL, HASH, KEYS_EQUAL, OVERRIDES, ALLOC_SOURCE);

        var map: Map = .{};

        pub const SIMD_SIZE: comptime_int = Map.SIMD_SIZE;
        pub const HashParts = Map.HashParts;
        pub const PassedAlloc = Map.PassedAlloc;
        pub const InitAlloc = Map.InitAlloc;
        pub const CachedAlloc = Map.CachedAlloc;

        pub inline fn init_capacity(cap: u64, init_alloc: InitAlloc) void {
            map = Map.init_capacity(cap, init_alloc);
        }
        pub inline fn init_empty(cached_alloc: CachedAlloc) void {
            map = Map.init_empty(cached_alloc);
        }
        pub inline fn uninit(passed_alloc: PassedAlloc) void {
            map.uninit(passed_alloc);
        }
        pub inline fn hash(key: KEY) u64 {
            return HASH(key);
        }
        pub inline fn hash_parts(key: KEY) HashParts {
            return Map.hash_parts(key);
        }
        pub inline fn hash_to_parts(hash_: u64) HashParts {
            return Map.hash_to_parts(hash_);
        }
        pub inline fn keys_equal(key_a: KEY, key_b: KEY) bool {
            return KEYS_EQUAL(key_a, key_b);
        }

        pub inline fn contains_hash_parts(key: KEY, key_hash_parts: HashParts) bool {
            return map.contains_hash_parts(key, key_hash_parts);
        }
        pub inline fn contains_hash(key: KEY, key_hash: u64) bool {
            return map.contains_hash(key, key_hash);
        }
        pub inline fn contains(key: KEY) bool {
            return map.contains(key);
        }
        pub inline fn get_key_hash_parts(key: KEY, key_hash_parts: HashParts) VAL {
            return map.get_key_hash_parts(key, key_hash_parts);
        }
        pub inline fn get_key_hash(key: KEY, key_hash: u64) VAL {
            return map.get_key_hash(key, key_hash);
        }
        pub inline fn get(key: KEY) VAL {
            return map.get(key);
        }
        pub inline fn get_if_exists_key_hash_parts(key: KEY, key_hash_parts: HashParts) ?VAL {
            return map.get_if_exists_key_hash_parts(key, key_hash_parts);
        }
        pub inline fn get_if_exists_key_hash(key: KEY, key_hash: u64) ?VAL {
            return map.get_if_exists_key_hash(key, key_hash);
        }
        pub inline fn get_if_exists(key: KEY) ?VAL {
            return map.get_if_exists(key);
        }
        pub inline fn get_ptr_key_hash_parts(key: KEY, key_hash_parts: HashParts) *VAL {
            return map.get_ptr_const_key_hash_parts(key, key_hash_parts);
        }
        pub inline fn get_ptr_key_hash(key: KEY, key_hash: u64) *VAL {
            return map.get_ptr_key_hash(key, key_hash);
        }
        pub inline fn get_ptr(key: KEY) *VAL {
            return map.get_ptr(key);
        }
        pub inline fn get_ptr_if_exists_key_hash_parts(key: KEY, key_hash_parts: HashParts) ?*VAL {
            return map.get_ptr_if_exists_key_hash_parts(key, key_hash_parts);
        }
        pub inline fn get_ptr_if_exists_key_hash(key: KEY, key_hash: u64) ?*VAL {
            return map.get_ptr_if_exists_key_hash(key, key_hash);
        }
        pub inline fn get_ptr_if_exists(key: KEY) ?*VAL {
            return map.get_ptr_if_exists(key);
        }
        pub inline fn get_ptr_const_key_hash_parts(key: KEY, key_hash_parts: HashParts) *const VAL {
            return map.get_ptr_const_key_hash_parts(key, key_hash_parts);
        }
        pub inline fn get_ptr_const_key_hash(key: KEY, key_hash: u64) *const VAL {
            return map.get_ptr_const_key_hash(key, key_hash);
        }
        pub inline fn get_ptr_const(key: KEY) *const VAL {
            return map.get_ptr_const(key);
        }
        pub inline fn get_ptr_const_if_exists_key_hash_parts(key: KEY, key_hash_parts: HashParts) ?*const VAL {
            return map.get_ptr_const_if_exists_key_hash_parts(key, key_hash_parts);
        }
        pub inline fn get_ptr_const_if_exists_key_hash(key: KEY, key_hash: u64) ?*const VAL {
            return map.get_ptr_const_if_exists_key_hash(key, key_hash);
        }
        pub inline fn get_ptr_const_if_exists(key: KEY) ?*const VAL {
            return map.get_ptr_const_if_exists(key);
        }

        pub inline fn grow(min_capacity: u64, alloc: PassedAlloc) void {
            return map.grow(min_capacity, alloc);
        }

        pub inline fn insert_key_hash_parts_get_idx_assume_cap(key: KEY, key_hash_parts: HashParts) u64 {
            return map.insert_key_hash_parts_get_idx_assume_cap(key, key_hash_parts);
        }
        pub inline fn insert_key_hash_parts_get_idx(key: KEY, key_hash_parts: HashParts, alloc: PassedAlloc) u64 {
            return map.insert_key_hash_parts_get_idx(key, key_hash_parts, alloc);
        }
        pub inline fn insert_key_hash_get_idx_assume_cap(key: KEY, key_hash: u64) u64 {
            return map.insert_key_hash_get_idx_assume_cap(key, key_hash);
        }
        pub inline fn insert_key_hash_get_idx(key: KEY, key_hash: u64, alloc: PassedAlloc) u64 {
            return map.insert_key_hash_get_idx(key, key_hash, alloc);
        }
        pub inline fn insert_key_get_idx_assume_cap(key: KEY) u64 {
            return map.insert_key_get_idx_assume_cap(key);
        }
        pub inline fn insert_key_get_idx(key: KEY, alloc: PassedAlloc) u64 {
            return map.insert_key_get_idx(key, alloc);
        }
        pub inline fn insert_key_hash_parts_get_ptr_assume_cap(key: KEY, key_hash_parts: HashParts) *VAL {
            return map.insert_key_hash_parts_get_ptr_assume_cap(key, key_hash_parts);
        }
        pub inline fn insert_key_hash_parts_get_ptr(key: KEY, key_hash_parts: HashParts, alloc: PassedAlloc) *VAL {
            return map.insert_key_hash_parts_get_ptr(key, key_hash_parts, alloc);
        }
        pub inline fn insert_key_hash_get_ptr_assume_cap(key: KEY, key_hash: u64) *VAL {
            return map.insert_key_hash_get_ptr_assume_cap(key, key_hash);
        }
        pub inline fn insert_key_hash_get_ptr(key: KEY, key_hash: u64, alloc: PassedAlloc) *VAL {
            return map.insert_key_hash_get_ptr(key, key_hash, alloc);
        }
        pub inline fn insert_key_get_ptr_assume_cap(key: KEY) *VAL {
            return map.insert_key_get_ptr_assume_cap(key);
        }
        pub inline fn insert_key_get_ptr(key: KEY, alloc: PassedAlloc) *VAL {
            return map.insert_key_get_ptr(key, alloc);
        }
        pub inline fn insert_hash_parts_assume_cap(key: KEY, val: VAL, key_hash_parts: HashParts) void {
            return map.insert_hash_parts_assume_cap(key, val, key_hash_parts);
        }
        pub inline fn insert_hash_parts(key: KEY, val: VAL, key_hash_parts: HashParts, alloc: PassedAlloc) void {
            return map.insert_hash_parts(key, val, key_hash_parts, alloc);
        }
        pub inline fn insert_hash_assume_cap(key: KEY, val: VAL, key_hash: u64) void {
            return map.insert_hash_assume_cap(key, val, key_hash);
        }
        pub inline fn insert_hash(key: KEY, val: VAL, key_hash: u64, alloc: PassedAlloc) void {
            return map.insert_hash(key, val, key_hash, alloc);
        }
        pub inline fn insert_assume_cap(key: KEY, val: VAL) void {
            return map.insert_assume_cap(key, val);
        }
        pub inline fn insert(key: KEY, val: VAL, alloc: PassedAlloc) void {
            return map.insert(key, val, alloc);
        }

        pub inline fn remove_key_hash_parts(key: KEY, key_hash_parts: HashParts) VAL {
            return map.remove_key_hash_parts(key, key_hash_parts);
        }
        pub inline fn remove_key_hash(key: KEY, key_hash: u64) VAL {
            return map.remove_key_hash(key, key_hash);
        }
        pub inline fn remove_key(key: KEY) VAL {
            return map.remove_key(key);
        }
        pub inline fn remove_key_hash_parts_if_exists(key: KEY, key_hash_parts: HashParts) ?VAL {
            return map.remove_key_hash_parts_if_exists(key, key_hash_parts);
        }
        pub inline fn remove_key_hash_if_exists(key: KEY, key_hash: u64) ?VAL {
            return map.remove_key_hash_if_exists(key, key_hash);
        }
        pub inline fn remove_key_if_exists(key: KEY) ?VAL {
            return map.remove_key_if_exists(key);
        }
        pub inline fn delete_key_hash_parts(key: KEY, key_hash_parts: HashParts) void {
            return map.delete_key_hash_parts(key, key_hash_parts);
        }
        pub inline fn delete_key_hash(key: KEY, key_hash: u64) void {
            return map.delete_key_hash(key, key_hash);
        }
        pub inline fn delete_key(key: KEY) void {
            return map.delete_key(key);
        }
        pub inline fn delete_key_hash_parts_report_existed(key: KEY, key_hash_parts: HashParts) bool {
            return map.delete_key_hash_parts_report_existed(key, key_hash_parts);
        }
        pub inline fn delete_key_hash_report_existed(key: KEY, key_hash: u64) bool {
            return map.delete_key_hash_report_existed(key, key_hash);
        }
        pub inline fn delete_key_report_existed(key: KEY) bool {
            return map.delete_key_report_existed(key);
        }

        pub inline fn iterator() Iterator {
            return Iterator.init();
        }

        pub const Iterator = struct {
            curr: u64 = 0,

            pub fn init() Iterator {
                return Iterator{};
            }

            pub fn next_val(self: *Iterator) ?VAL {
                while (self.curr < map.cap) {
                    const state = map.state_list.get_at_index(@intCast(self.curr));

                    if (state.is_filled()) {
                        const val = map.val_list.get_at_index(@intCast(self.curr));
                        self.curr += 1;
                        return val;
                    }
                    self.curr += 1;
                }
                return null;
            }
            pub fn next_key_val(self: *Iterator) ?KeyVal {
                while (self.curr < map.cap) {
                    const state = map.state_list.get_at_index(@intCast(self.curr));

                    if (state.is_filled()) {
                        const val = map.val_list.get_at_index(@intCast(self.curr));
                        const key = map.keys_list.get_at_index(@intCast(self.curr));
                        self.curr += 1;
                        return KeyVal{ .key = key, .val = val };
                    }
                    self.curr += 1;
                }
                return null;
            }
            pub fn next_key_val_ptr(self: *Iterator) ?KeyValPtr {
                while (self.curr < map.cap) {
                    const state = map.state_list.get_at_index(@intCast(self.curr));

                    if (state.is_filled()) {
                        const val: *VAL = &map.val_list.increment(@intCast(self.curr)).ptr_many_never_null()[0];
                        const key = map.keys_list.get_at_index(@intCast(self.curr));
                        self.curr += 1;
                        return KeyValPtr{ .key = key, .val = val };
                    }
                    self.curr += 1;
                }
                return null;
            }
            pub fn next_key_val_ptr_const(self: *Iterator) ?KeyValPtrConst {
                while (self.curr < map.cap) {
                    const state = map.state_list.get_at_index(@intCast(self.curr));

                    if (state.is_filled()) {
                        const val: *const VAL = &map.val_list.increment(@intCast(self.curr)).ptr_many_never_null()[0];
                        const key = map.keys_list.get_at_index(@intCast(self.curr));
                        self.curr += 1;
                        return KeyValPtr{ .key = key, .val = val };
                    }
                    self.curr += 1;
                }
                return null;
            }
            pub fn next_key(self: *Iterator) ?KEY {
                while (self.curr < map.cap) {
                    const state = map.state_list.get_at_index(@intCast(self.curr));

                    if (state.is_filled()) {
                        const key = map.keys_list.get_at_index(@intCast(self.curr));
                        self.curr += 1;
                        return key;
                    }
                    self.curr += 1;
                }
                return null;
            }
        };
        pub const KeyVal = Map.KeyVal;
        pub const KeyValPtr = Map.KeyValPtr;
        pub const KeyValPtrConst = Map.KeyValPtrConst;
    };
}
