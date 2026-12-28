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
// 3. This notice may not be removed or altered from any source distribution.

const std = @import("std");
const build = @import("builtin");

/// std imports
const Allocator = std.mem.Allocator;
const Io = std.Io;
const math = std.math;
const DEBUG = std.debug.print;

/// Goolib imports
const Root = @import("./_root.zig");
const CONFIG = Root.CONFIG;
const Cast = Root.Cast;
const Type = Root.Types;
const Math = Root.Math;
const Assert = Root.Assert;
const Utils = Root.Utils;
const Common = Root.CommonTypes;
const Test = Root.Testing;
const AllocatorModule = Root.Allocator;
const AllocSource = AllocatorModule.AllocSource;
const AllocatorAdapter = AllocatorModule.AllocatorAdapter;
const Pointer = Root.Pointer;
const ListSlice = Root.ListSlice;

const dummy_alloc = AllocatorModule.Dummy.allocator_panic_free_noop;
const assert_with_reason = Assert.assert_with_reason;
const assert_with_reason_debug_only = Assert.assert_with_reason_debug_only;
const assert_unreachable = Assert.assert_unreachable;
const assert_unreachable_err = Assert.assert_unreachable_err;
const ct_assert_with_reason = Assert.ct_assert_with_reason;
const ct_assert_with_reason_debug_only = Assert.ct_assert_with_reason_debug_only;
const ct_assert_unreachable = Assert.ct_assert_unreachable;
const ct_assert_unreachable_err = Assert.ct_assert_unreachable_err;
const num_cast = Cast.num_cast;

const DEBUG_VAL = Utils.DebugPrint.debug_val;

pub const ReleaseSafety = enum {
    CAN_NEVER_RELEASE_AN_ID_THAT_IS_ALREADY_FREE,
    REALEASING_AN_ID_THAT_IS_ALREADY_FREE_IS_SAFE_NOOP,
};

pub const IdPoolDef = struct {
    ID_TYPE: type,
    ALLOC_SOURCE: AllocSource,
    RELEASE_SAFETY: ReleaseSafety = .REALEASING_AN_ID_THAT_IS_ALREADY_FREE_IS_SAFE_NOOP,
};

pub fn SimpleIdPool(comptime DEF: IdPoolDef) type {
    return struct {
        const Self = @This();

        const RELEASE_DUPLICATES_SAFE = DEF.RELEASE_SAFETY == .REALEASING_AN_ID_THAT_IS_ALREADY_FREE_IS_SAFE_NOOP;
        pub const ID = DEF.ID_TYPE;
        pub const ALLOC_SOURCE = DEF.ALLOC_SOURCE;
        pub const Pool = ListSlice.ListSlice(.{
            .ELEM = ID,
            .ALLOC_SOURCE = ALLOC_SOURCE,
            .FIELD_LAYOUT = .WHOLE_STRUCTS,
            .IDX = ID,
            .INDEX_LAYOUT = .SERIAL_INDEXES,
            .OWNERSHIP = .OWNED_ALLOCATED,
        });
        pub const PassedAlloc = Pool.PassedAlloc;
        pub const InitAlloc = Pool.InitAlloc;
        const Alloc = Pool.Alloc;

        pool: Pool = .{},
        next_unused: ID = 0,

        pub inline fn init_cap(self: *Self, cap: ID, alloc: InitAlloc) void {
            self.pool.free_if_owned_and_non_zero(Alloc.init_to_passed_alloc(alloc));
            self.pool = .allocate_new(cap, alloc);
            self.next_unused = 0;
        }

        pub inline fn uninit(self: *Self, alloc: PassedAlloc) void {
            self.pool.free_if_owned_and_non_zero(alloc);
            self.next_unused = 0;
        }

        pub fn claim(self: *Self) ID {
            if (self.pool.get_len() > 0) {
                const id = self.pool.pop();
                return id;
            }
            const id = self.next_unused;
            self.next_unused += 1;
            return id;
        }

        pub inline fn ensure_capacity(self: *Self, cap: ID, alloc: PassedAlloc) void {
            self.pool.grow_capacity_if_needed(cap, .GROW_BY_25_PERCENT, alloc);
        }
        pub inline fn ensure_capacity_for_n_more(self: *Self, count: ID, alloc: PassedAlloc) void {
            self.pool.grow_capacity_if_needed_for_n_more_elems(count, .GROW_BY_25_PERCENT, alloc);
        }
        pub inline fn ensure_capacity_exact(self: *Self, cap: ID, alloc: PassedAlloc) void {
            self.pool.grow_capacity_if_needed(cap, .GROW_EXACT_NEEDED, alloc);
        }
        pub inline fn ensure_capacity_for_n_more_exact(self: *Self, count: ID, alloc: PassedAlloc) void {
            self.pool.grow_capacity_if_needed_for_n_more_elems(count, .GROW_EXACT_NEEDED, alloc);
        }

        pub fn release(self: *Self, id: ID, alloc: PassedAlloc) void {
            if (comptime RELEASE_DUPLICATES_SAFE) {
                if (id >= self.next_unused) return;
                if (self.pool.find_first_implicit(id) != null) return;
            } else if (comptime Assert.SHOULD_ASSERT) {
                assert_with_reason(id < self.next_unused, @src(), "when release safety mode is `CAN_NEVER_RELEASE_AN_ID_THAT_IS_ALREADY_FREE`, the id to release MUST be less than the next unused ID, got {d} >= {d}", .{ id, self.next_unused });
                const already_free = self.pool.find_first_implicit(id) != null;
                assert_with_reason(!already_free, @src(), "when release safety mode is `CAN_NEVER_RELEASE_AN_ID_THAT_IS_ALREADY_FREE`, the id to release MUST not already be free, but found id {d} in free list", .{id});
            }
            if (id == self.next_unused - 1) {
                self.next_unused -= 1;
                return;
            }
            self.pool.append_one(id, alloc);
        }
        pub fn release_assume_cap(self: *Self, id: ID) void {
            if (comptime RELEASE_DUPLICATES_SAFE) {
                if (id >= self.next_unused) return;
                if (self.pool.find_first_implicit(id) != null) return;
            } else if (comptime Assert.SHOULD_ASSERT) {
                assert_with_reason(id < self.next_unused, @src(), "when release safety mode is `CAN_NEVER_RELEASE_AN_ID_THAT_IS_ALREADY_FREE`, the id to release MUST be less than the next unused ID, got {d} >= {d}", .{ id, self.next_unused });
                const already_free = self.pool.find_first_implicit(id) != null;
                assert_with_reason(!already_free, @src(), "when release safety mode is `CAN_NEVER_RELEASE_AN_ID_THAT_IS_ALREADY_FREE`, the id to release MUST not already be free, but found id {d} in free list", .{id});
            }
            if (id == self.next_unused - 1) {
                self.next_unused -= 1;
                return;
            }
            self.pool.append_one_assume_cap(id);
        }
    };
}
