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
const builtin = std.lang;
const SourceLocation = builtin.SourceLocation;
const mem = std.mem;
const assert = std.debug.assert;
const build = @import("builtin");
const Allocator = std.mem.Allocator;
const Writer = std.Io.Writer;
const fmt = std.fmt;
const math = std.math;

const Root = @import("./_root.zig");
const ANSI = Root.ANSI;
const BinarySearch = Root.BinarySearch;
const Assert = Root.Assert;
const Types = Root.Types;
const Test = Root.Testing;
const Utils = Root.Utils;
const GrowthMode = Root.CommonTypes.GrowthModel;
const assert_with_reason = Assert.assert_with_reason;
const assert_unreachable = Assert.assert_unreachable;
const warn_unconditional = Assert.warn_unconditional;
const assert_unreachable_always_panic = Assert.assert_unreachable_always_panic;
const num_cast = Root.Cast.num_cast;
const meta_ptr_align = Utils.meta_ptr_align;
const KindInfo = Types.KindInfo;

const CACHE_LINE = std.atomic.cache_line;

const DEBUG = std.debug.print;

pub const ClearOldMode = enum(u8) {
    DONT_MEMSET_OLD,
    MEMSET_OLD_UNDEFINED,
    FORCE_MEMSET_OLD_UNDEFINED,
    MEMSET_OLD_ZERO,
    FORCE_MEMSET_OLD_ZERO,
};
pub const InitNewMode = enum(u8) {
    DONT_MEMSET_NEW,
    MEMSET_NEW_UNDEFINED,
    FORCE_MEMSET_NEW_UNDEFINED,
    MEMSET_NEW_ZERO,
    FORCE_MEMSET_NEW_ZERO,
    MEMSET_NEW_CUSTOM,
    FORCE_MEMSET_NEW_CUSTOM,
};
pub const CopyMode = enum(u8) {
    DONT_COPY_EXISTING_DATA,
    COPY_EXISTING_DATA,
};
pub fn InitNew(comptime T: type) type {
    return union(InitNewMode) {
        const Self = @This();

        DONT_MEMSET_NEW: void,
        MEMSET_NEW_UNDEFINED: void,
        FORCE_MEMSET_NEW_UNDEFINED: void,
        MEMSET_NEW_ZERO: void,
        FORCE_MEMSET_NEW_ZERO: void,
        MEMSET_NEW_CUSTOM: T,
        FORCE_MEMSET_NEW_CUSTOM: T,

        pub inline fn dont_memset_new() Self {
            return Self{ .DONT_MEMSET_NEW = {} };
        }
        pub inline fn memset_new_undefined() Self {
            return Self{ .MEMSET_NEW_UNDEFINED = {} };
        }
        pub inline fn force_memset_new_undefined() Self {
            return Self{ .FORCE_MEMSET_NEW_UNDEFINED = {} };
        }
        pub inline fn memset_new_zero() Self {
            return Self{ .MEMSET_NEW_ZERO = {} };
        }
        pub inline fn force_memset_new_zero() Self {
            return Self{ .FORCE_MEMSET_NEW_ZERO = {} };
        }
        pub inline fn memset_new_custom(val: T) Self {
            return Self{ .MEMSET_NEW_CUSTOM = val };
        }
        pub inline fn force_memset_new_custom(val: T) Self {
            return Self{ .FORCE_MEMSET_NEW_CUSTOM = val };
        }

        pub fn init_new_custom_orelse_undefined(val: anytype) Self {
            const V = @TypeOf(val);
            if (Types.type_is_optional(V)) {
                if (val) |v| {
                    assert_with_reason(@TypeOf(v) == T, @src(), "type of `val` was not a T or ?T, got type `{s}`", .{@typeName(@TypeOf(val))});
                    return Self{ .memset_new_custom = v };
                } else {
                    return Self{ .memset_new_undefined = {} };
                }
            } else {
                assert_with_reason(V == T, @src(), "type of `val` was not a T or ?T, got type `{s}`", .{@typeName(@TypeOf(val))});
                return Self{ .memset_new_undefined = {} };
            }
        }
        pub fn init_new_custom_orelse_zero(val: anytype) Self {
            const V = @TypeOf(val);
            if (Types.type_is_optional(V)) {
                if (val) |v| {
                    assert_with_reason(@TypeOf(v) == T, @src(), "type of `val` was not a T or ?T, got type `{s}`", .{@typeName(@TypeOf(val))});
                    return Self{ .memset_new_custom = v };
                } else {
                    return Self{ .memset_new_zero = {} };
                }
            } else {
                assert_with_reason(V == T, @src(), "type of `val` was not a T or ?T, got type `{s}`", .{@typeName(@TypeOf(val))});
                return Self{ .memset_new_zero = {} };
            }
        }
    };
}

const AllocStage = enum {
    TRY_REMAP,
    TRY_REALLOC,
    COPY_DATA_FREE_OLD,
    RETURN_DATA,
    RETURN_ERROR,
};

pub fn realloc_list(ptr: anytype, len: anytype, cap: @TypeOf(len), need_len: @TypeOf(len), alloc_: Allocator, comptime GROW: GrowthMode, comptime ERROR: ErrorBehavior) ERROR.Payload(AllocErr, struct { @TypeOf(ptr), @TypeOf(len) }) {
    if (need_len <= cap) {
        return .{ ptr, cap };
    }
    const adjusted_need_len = switch (GROW) {
        .GROW_EXACT_NEEDED => need_len,
        .GROW_BY_100_PERCENT => need_len << 1,
        .GROW_BY_50_PERCENT => need_len + (need_len >> 1),
        .GROW_BY_25_PERCENT => need_len + (need_len >> 2),
    };
    const old_mem = ptr[0..num_cast(cap, usize)];
    var new_mem = old_mem;
    const PTR = @typeInfo(@TypeOf(ptr)).pointer;
    to_stage: switch (AllocStage.TRY_REMAP) {
        .TRY_REMAP => {
            if (alloc_.remap(ptr[0..num_cast(cap, usize)], adjusted_need_len)) |new_mem_| {
                new_mem = new_mem_;
                continue :to_stage .RETURN_DATA;
            }
            continue :to_stage .TRY_REALLOC;
        },
        .TRY_REALLOC => {
            if (alloc_.allocWithOptions(PTR.child, adjusted_need_len, if (PTR.attrs.@"align") |a| .fromByteUnits(a) else null, PTR.sentinel())) |new_mem_| {
                new_mem = new_mem_;
                continue :to_stage .COPY_DATA_FREE_OLD;
            } else |_| {
                continue :to_stage .RETURN_ERROR;
            }
        },
        .RETURN_ERROR => {
            switch (ERROR) {
                .ERRORS_ARE_UNREACHABLE => {
                    assert_unreachable(@src(), "allocator returned `OutOfMemory` error", .{});
                },
                .ERRORS_PANIC => {
                    @panic("allocator returned `OutOfMemory` error");
                },
                .RETURN_ERRORS_AND_WARN => {
                    Assert.warn_unconditional(@src(), "allocator returned `OutOfMemory` error", .{});
                    return AllocErr.OutOfMemory;
                },
                .RETURN_ERRORS => {
                    return AllocErr.OutOfMemory;
                },
            }
        },
        .COPY_DATA_FREE_OLD => {
            @memcpy(new_mem[0..old_mem.len], old_mem);
            alloc_.free(old_mem);
            continue :to_stage .RETURN_DATA;
        },
        .RETURN_DATA => {
            return .{ new_mem.ptr, num_cast(new_mem.len, @TypeOf(len)) };
        },
    }
}

pub inline fn realloc_list_refs(ptr_ptr: anytype, len: anytype, cap_ptr: *@TypeOf(len), need_len: @TypeOf(len), alloc_: Allocator, comptime GROW: GrowthMode, comptime ERROR: ErrorBehavior) ERROR.PayloadVoid(AllocErr) {
    if (comptime ERROR.does_error()) {
        ptr_ptr.*, cap_ptr.* = try realloc_list(ptr_ptr.*, len, cap_ptr.*, need_len, alloc_, GROW, ERROR);
    } else {
        ptr_ptr.*, cap_ptr.* = realloc_list(ptr_ptr.*, len, cap_ptr.*, need_len, alloc_, GROW, ERROR);
    }
    return;
}

pub fn alloc(comptime T: type, comptime ALIGN: Align, need_cap: anytype, alloc_: Allocator, comptime ERROR: ErrorBehavior) ERROR.Payload(AllocErr, ALIGN.ManyItemPointer(T)) {
    if (alloc_.alignedAlloc(T, ALIGN.get_align_for_alloc(@alignOf(T)), num_cast(need_cap, usize))) |new_mem| {
        return new_mem.ptr;
    } else |_| {
        switch (ERROR) {
            .ERRORS_ARE_UNREACHABLE => {
                assert_unreachable(@src(), "allocator returned `OutOfMemory` error", .{});
            },
            .ERRORS_PANIC => {
                @panic("allocator returned `OutOfMemory` error");
            },
            .RETURN_ERRORS_AND_WARN => {
                Assert.warn_unconditional(@src(), "allocator returned `OutOfMemory` error", .{});
                return AllocErr.OutOfMemory;
            },
            .RETURN_ERRORS => {
                return AllocErr.OutOfMemory;
            },
        }
    }
}
pub inline fn alloc_refs(comptime T: type, comptime ALIGN: Align, need_cap: anytype, ptr_ptr: ALIGN.ManyItemPointer(T), cap_ptr: *@TypeOf(need_cap), alloc_: Allocator, comptime ERROR: ErrorBehavior) ERROR.PayloadVoid(AllocErr) {
    if (comptime ERROR.does_error()) {
        ptr_ptr.* = try alloc(T, ALIGN, need_cap, alloc_, ERROR);
    } else {
        ptr_ptr.* = alloc(T, ALIGN, need_cap, alloc_, ERROR);
    }
    cap_ptr.* = need_cap;
    return;
}
pub inline fn free(ptr: anytype, cap: anytype, alloc_: Allocator) void {
    alloc_.free(ptr[0..cap]);
}

pub const AlignMode = enum(u8) {
    ALIGN_TO_TYPE,
    ALIGN_TO_MAX_OF_TYPE_AND_CACHE_LINE,
    CUSTOM_ALIGN,
};

pub const Align = union(AlignMode) {
    ALIGN_TO_TYPE: void,
    ALIGN_TO_MAX_OF_TYPE_AND_CACHE_LINE: void,
    CUSTOM_ALIGN: usize,

    pub fn align_to_type() Align {
        return Align{ .ALIGN_TO_TYPE = {} };
    }
    pub fn align_to_max_of_type_and_cache_line() Align {
        return Align{ .ALIGN_TO_MAX_OF_TYPE_AND_CACHE_LINE = {} };
    }
    pub fn custom_align(alignment: usize) Align {
        return Align{ .CUSTOM_ALIGN = alignment };
    }

    pub fn get_align(self: Align, type_align: usize) usize {
        return switch (self) {
            .ALIGN_TO_TYPE => type_align,
            .ALIGN_TO_MAX_OF_TYPE_AND_CACHE_LINE => @max(CACHE_LINE, type_align),
            .CUSTOM_ALIGN => |a| a,
        };
    }
    pub fn non_native_align(self: Align, type_align: usize) bool {
        return self.get_align(type_align) != type_align;
    }
    pub fn non_native_align_T(self: Align, comptime T: type) bool {
        return self.get_align_T(T) != @alignOf(T);
    }
    pub fn ManyItemPointer(comptime self: Align, comptime T: type) type {
        if (self.non_native_align_T(T)) {
            return [*]align(self.get_align_T(T)) T;
        } else {
            return [*]T;
        }
    }
    pub fn ManyItemPointerConst(comptime self: Align, comptime T: type) type {
        if (self.non_native_align_T(T)) {
            return [*]align(self.get_align_T(T)) const T;
        } else {
            return [*]const T;
        }
    }
    pub fn Pointer(comptime self: Align, comptime T: type) type {
        if (self.non_native_align_T(T)) {
            return *align(self.get_align_T(T)) T;
        } else {
            return *T;
        }
    }
    pub fn PointerConst(comptime self: Align, comptime T: type) type {
        if (self.non_native_align_T(T)) {
            return *align(self.get_align_T(T)) const T;
        } else {
            return *const T;
        }
    }
    pub fn Slice(comptime self: Align, comptime T: type) type {
        if (self.non_native_align_T(T)) {
            return []align(self.get_align_T(T)) T;
        } else {
            return []T;
        }
    }
    pub fn SliceConst(comptime self: Align, comptime T: type) type {
        if (self.non_native_align_T(T)) {
            return []align(self.get_align_T(T)) const T;
        } else {
            return []const T;
        }
    }
    pub fn get_align_T(self: Align, comptime T: type) usize {
        return switch (self) {
            .ALIGN_TO_TYPE => @alignOf(T),
            .ALIGN_TO_MAX_OF_TYPE_AND_CACHE_LINE => @max(CACHE_LINE, @alignOf(T)),
            .CUSTOM_ALIGN => |a| a,
        };
    }
    pub fn get_align_for_alloc(self: Align, type_align: usize) ?std.mem.Alignment {
        return switch (self) {
            .ALIGN_TO_TYPE => null,
            .ALIGN_TO_MAX_OF_TYPE_AND_CACHE_LINE => std.mem.Alignment.fromByteUnits(@max(CACHE_LINE, type_align)),
            .CUSTOM_ALIGN => |a| std.mem.Alignment.fromByteUnits(a),
        };
    }
};

pub const ErrorBehavior = Root.CommonTypes.ErrorBehavior;
pub const AllocErr = std.mem.Allocator.Error;

pub fn SmartAllocSettings(comptime CHILD_TYPE: type) type {
    return struct {
        old_align: Align = .ALIGN_TO_TYPE,
        new_align: Align = .ALIGN_TO_TYPE,
        copy_mode: CopyMode = .COPY_EXISTING_DATA,
        init_new_mode: InitNew(CHILD_TYPE) = .dont_memset_new(),
        clear_old_mode: ClearOldMode = .DONT_MEMSET_OLD,
        grow_mode: GrowthMode = .GROW_EXACT_NEEDED,
        trigger_debug_userdata: ?*anyopaque = null,
    };
}

pub const DebugConditionKind = enum(u8) {
    ALWAYS,
    POINTER_ADDRESS_EQUALS,
    POINTER_ADDRESS_GREATER_THAN_OR_EQUAL,
    CALLSITE_ARG_EQUALS,
};

pub const DebugTrigger = fn (state: AllocDebugState) AllocDebugTestResult;

/// These settings will ALWAYS override the ones in `SmartAllocSettings`
pub fn SmartAllocComptimeSettings(comptime CHILD_TYPE: type) type {
    return struct {
        OLD_ALIGN: ?Align = null,
        NEW_ALIGN: ?Align = null,
        COPY_MODE: ?CopyMode = null,
        INIT_NEW_MODE: ?InitNew(CHILD_TYPE) = null,
        CLEAR_OLD_MODE: ?ClearOldMode = null,
        GROW_MODE: ?GrowthMode = null,
        ERROR_MODE: ErrorBehavior = .ERRORS_ARE_UNREACHABLE,
        CALLSITE: ?std.lang.SourceLocation = null,
        CALLSITE_FMT: ?[]const u8 = null,
        CALLSITE_ARGS_OPAQUE: ?*const anyopaque = null,
        CALLSITE_ARGS_TYPE: ?type = null,
        TRIGGER_DEBUG: ?*const DebugTrigger = null,
    };
}

const SmartAllocStage = enum {
    ALLOC_NEW,
    COPY_OVER,
    MEMSET_OLD_AND_NEW,
    FREE_OLD,
    EVAL_DEBUG,
};

const SmartAllocDebugStage = enum {
    PRINT,
    TEST,
};

pub const AllocDebugState = struct {
    type_name: []const u8 = undefined,
    old_mem_byte_ptr: [*]u8 = Utils.invalid_ptr_many(u8),
    old_mem_byte_len: usize = 0,
    old_mem_byte_cap: usize = 0,
    old_mem_type_len: usize = 0,
    old_mem_type_cap: usize = 0,
    unused_bytes_in_old: usize = 0,
    unused_elems_in_old: usize = 0,
    old_align: usize = 0,
    growth_mode: GrowthMode = .GROW_EXACT_NEEDED,
    copy_mode: CopyMode = .COPY_EXISTING_DATA,
    init_new_mode: InitNewMode = .DONT_MEMSET_NEW,
    clear_old_mode: ClearOldMode = .DONT_MEMSET_OLD,
    new_mem_byte_ptr: [*]u8 = Utils.invalid_ptr_many(u8),
    new_mem_byte_len: usize = 0,
    new_mem_byte_cap: usize = 0,
    new_mem_type_len: usize = 0,
    new_mem_type_cap: usize = 0,
    unused_bytes_in_new: usize = 0,
    unused_elems_in_new: usize = 0,
    new_align: usize = 0,
    alloc_failure: bool = false,
    alloc_remap: bool = false,
    userdata: ?*anyopaque = null,
};

pub const AllocDebugTestResult = enum(u8) {
    CONTINUE,
    WARN_AND_CONTINUE,
    ALWAYS_PANIC,
    UNREACHABLE,
};

fn smart_alloc_internal(alloc_: Allocator, comptime T: type, old_ptr: [*]T, old_len: usize, old_cap: usize, new_cap_before_adjust: usize, settings: SmartAllocSettings(T), comptime comptime_settings: SmartAllocComptimeSettings(T)) t: {
    const PTR = @typeInfo(@TypeOf(old_ptr)).pointer;
    switch (comptime_settings.ERROR_MODE) {
        .RETURN_ERRORS, .RETURN_ERRORS_AND_WARN => {
            break :t AllocErr![]align(meta_ptr_align(PTR)) PTR.child;
        },
        .ERRORS_PANIC, .ERRORS_ARE_UNREACHABLE => {
            break :t []align(meta_ptr_align(PTR)) PTR.child;
        },
    }
} {
    if (old_cap == new_cap_before_adjust) return old_ptr[0..old_cap];
    const INFO = @typeInfo(@TypeOf(old_ptr)).pointer;
    const SIZE = @sizeOf(T);
    const SLICE = []align(meta_ptr_align(INFO)) T;
    const GROW = if (comptime_settings.GROW_MODE) |MODE| MODE else settings.grow_mode;
    const OLD_ALIGN = if (comptime_settings.OLD_ALIGN) |A| A.get_align(meta_ptr_align(INFO)) else settings.old_align.get_align(meta_ptr_align(INFO));
    const NEW_ALIGN = if (comptime_settings.NEW_ALIGN) |A| A.get_align(meta_ptr_align(INFO)) else settings.new_align.get_align(meta_ptr_align(INFO));
    const COPY = if (comptime_settings.COPY_MODE) |MODE| MODE else settings.copy_mode;
    const INIT_NEW = if (comptime_settings.INIT_NEW_MODE) |MODE| MODE else settings.init_new_mode;
    const CLEAR_OLD = if (comptime_settings.CLEAR_OLD_MODE) |MODE| MODE else settings.clear_old_mode;
    const old_byte_cap = @sizeOf(T) * old_cap;
    const new_cap = if (old_cap < new_cap_before_adjust) switch (GROW) {
        .GROW_EXACT_NEEDED => new_cap_before_adjust,
        .GROW_BY_25_PERCENT => new_cap_before_adjust + (new_cap_before_adjust >> 2),
        .GROW_BY_50_PERCENT => new_cap_before_adjust + (new_cap_before_adjust >> 1),
        .GROW_BY_100_PERCENT => new_cap_before_adjust << 1,
    } else new_cap_before_adjust;
    const new_byte_cap = @sizeOf(T) * new_cap;
    const copy_len = @min(old_cap, new_cap);
    const copy_byte_len = @sizeOf(T) * copy_len;
    const old_byte_ptr: [*]u8 = @ptrCast(@alignCast(old_ptr));
    const old_byte_slice = old_byte_ptr[0..old_byte_cap];
    var new_byte_ptr: [*]u8 = Utils.invalid_ptr_many(u8);
    var new_mem_used: SLICE = &.{};
    var new_mem_unused: SLICE = &.{};
    var new_mem_unused_bytes: []u8 = &.{};
    var new_mem_total: SLICE = &.{};
    var failure: bool = false;
    var remap: bool = false;
    next_stage: switch (SmartAllocStage.ALLOC_NEW) {
        .ALLOC_NEW => {
            if (new_byte_cap == 0) continue :next_stage .MEMSET_OLD_AND_NEW;
            if (old_byte_cap > 0 and OLD_ALIGN == NEW_ALIGN) {
                if (alloc_.rawRemap(old_byte_slice, .fromByteUnits(NEW_ALIGN), new_byte_cap, @returnAddress())) |new_ptr_| {
                    remap = true;
                    new_byte_ptr = new_ptr_;
                    const new_ptr_cast: [*]T = @ptrCast(@alignCast(new_byte_ptr));
                    new_mem_total = new_ptr_cast[0..new_cap];
                    switch (COPY) {
                        .COPY_EXISTING_DATA => {
                            new_mem_used = new_ptr_cast[0..copy_len];
                            new_mem_unused = new_ptr_cast[copy_len..new_cap];
                            new_mem_unused_bytes = new_ptr_[copy_byte_len..new_byte_cap];
                            continue :next_stage .MEMSET_OLD_AND_NEW;
                        },
                        .DONT_COPY_EXISTING_DATA => {
                            new_mem_used = new_ptr_cast[0..0];
                            new_mem_unused = new_ptr_cast[0..new_cap];
                            new_mem_unused_bytes = new_ptr_[0..new_byte_cap];
                            continue :next_stage .MEMSET_OLD_AND_NEW;
                        },
                    }
                }
            }
            new_byte_ptr = alloc_.rawAlloc(new_byte_cap, .fromByteUnits(NEW_ALIGN), @returnAddress()) orelse {
                failure = true;
                continue :next_stage .EVAL_DEBUG;
            };
            const new_ptr_cast: [*]T = @ptrCast(@alignCast(new_byte_ptr));
            new_mem_total = new_ptr_cast[0..new_cap];
            switch (COPY) {
                .COPY_EXISTING_DATA => {
                    new_mem_used = new_ptr_cast[0..copy_len];
                    new_mem_unused = new_ptr_cast[copy_len..new_cap];
                    new_mem_unused_bytes = new_byte_ptr[copy_byte_len..new_byte_cap];
                    continue :next_stage .COPY_OVER;
                },
                .DONT_COPY_EXISTING_DATA => {
                    new_mem_used = new_ptr_cast[0..0];
                    new_mem_unused = new_ptr_cast[0..new_cap];
                    new_mem_unused_bytes = new_byte_ptr[0..new_byte_cap];
                    continue :next_stage .MEMSET_OLD_AND_NEW;
                },
            }
        },
        .COPY_OVER => {
            const old_mem_used: SLICE = old_ptr[0..copy_len];
            @memcpy(new_mem_used, old_mem_used);
            continue :next_stage .MEMSET_OLD_AND_NEW;
        },
        .MEMSET_OLD_AND_NEW => {
            if (!remap) {
                const old_mem_bytes_ptr: [*]u8 = @ptrCast(old_ptr);
                const old_mem_bytes: []u8 = old_mem_bytes_ptr[0..old_byte_cap];
                switch (CLEAR_OLD) {
                    .MEMSET_OLD_UNDEFINED => {
                        @memset(old_mem_bytes, undefined);
                    },
                    .FORCE_MEMSET_OLD_UNDEFINED => {
                        Utils.Mem.secure_memset_undefined(u8, old_mem_bytes);
                    },
                    .MEMSET_OLD_ZERO => {
                        @memset(old_mem_bytes, 0);
                    },
                    .FORCE_MEMSET_OLD_ZERO => {
                        Utils.Mem.secure_zero(u8, old_mem_bytes);
                    },
                    .DONT_MEMSET_OLD => {},
                }
            }
            if (new_byte_cap > old_byte_cap) {
                switch (INIT_NEW) {
                    .MEMSET_NEW_UNDEFINED => {
                        @memset(new_mem_unused_bytes, 0xAA);
                    },
                    .FORCE_MEMSET_NEW_UNDEFINED => {
                        Utils.Mem.secure_memset_undefined(u8, new_mem_unused_bytes);
                    },
                    .MEMSET_NEW_ZERO => {
                        @memset(new_mem_unused_bytes, 0);
                    },
                    .FORCE_MEMSET_NEW_ZERO => {
                        Utils.Mem.secure_zero(u8, new_mem_unused_bytes);
                    },
                    .MEMSET_NEW_CUSTOM => |init_val| {
                        @memset(new_mem_unused, init_val);
                    },
                    .FORCE_MEMSET_NEW_CUSTOM => |init_val| {
                        Utils.Mem.secure_memset(T, new_mem_unused, init_val);
                    },
                    .DONT_MEMSET_NEW => {},
                }
            }
            continue :next_stage .FREE_OLD;
        },
        .FREE_OLD => {
            if (!remap and old_byte_cap > 0) {
                alloc_.rawFree(old_byte_slice, .fromByteUnits(OLD_ALIGN), @returnAddress());
            }
            continue :next_stage .EVAL_DEBUG;
        },
        .EVAL_DEBUG => {
            if (comptime_settings.TRIGGER_DEBUG) |trigger| {
                const state = AllocDebugState{
                    .type_name = @typeName(T),
                    .alloc_failure = failure,
                    .old_align = OLD_ALIGN,
                    .new_align = NEW_ALIGN,
                    .old_mem_byte_ptr = @intCast(old_byte_ptr),
                    .old_mem_byte_cap = @intCast(old_byte_cap),
                    .old_mem_type_cap = @intCast(old_cap),
                    .old_mem_byte_len = @intCast(old_byte_cap),
                    .old_mem_type_len = @intCast(old_len),
                    .copy_mode = COPY,
                    .clear_old_mode = CLEAR_OLD,
                    .growth_mode = GROW,
                    .init_new_mode = std.meta.activeTag(INIT_NEW),
                    .userdata = settings.trigger_debug_userdata,
                    .new_mem_byte_ptr = new_byte_ptr,
                    .new_mem_byte_cap = new_mem_total.len * SIZE,
                    .new_mem_type_cap = new_mem_total.len,
                    .new_mem_byte_len = @intCast(copy_byte_len),
                    .new_mem_type_len = @intCast(copy_len),
                    .alloc_remap = remap,
                    .unused_bytes_in_new = new_mem_unused.len * SIZE,
                    .unused_bytes_in_old = num_cast(old_cap - old_len, usize) * SIZE,
                    .unused_elems_in_new = new_mem_total.len - copy_len,
                    .unused_elems_in_old = num_cast(old_cap - old_len, usize),
                };
                const trigger_result = trigger(state);
                switch (trigger_result) {
                    .CONTINUE => {},
                    .WARN_AND_CONTINUE => {
                        if (comptime_settings.CALLSITE_FMT) |FMT| {
                            warn_unconditional(if (comptime_settings.CALLSITE) |site| site else @src(), FMT ++ "\nTRIGGERING STATE: {any}\n", Utils.dereference_opaque(comptime_settings.CALLSITE_ARGS_OPAQUE.?, comptime_settings.CALLSITE_ARGS_TYPE.?) ++ .{state});
                        } else {
                            warn_unconditional(if (comptime_settings.CALLSITE) |site| site else @src(), "\nsmart_alloc debug triggered\nTRIGGERING STATE: {any}\n", .{state});
                        }
                    },
                    .ALWAYS_PANIC => {
                        if (comptime_settings.CALLSITE_FMT) |FMT| {
                            assert_unreachable_always_panic(if (comptime_settings.CALLSITE) |site| site else @src(), FMT ++ "\nTRIGGERING STATE: {any}\n", Utils.dereference_opaque(comptime_settings.CALLSITE_ARGS_OPAQUE.?, comptime_settings.CALLSITE_ARGS_TYPE.?) ++ .{state});
                        } else {
                            assert_unreachable_always_panic(if (comptime_settings.CALLSITE) |site| site else @src(), "\nsmart_alloc debug triggered\nTRIGGERING STATE: {any}\n", .{state});
                        }
                    },
                    .UNREACHABLE => {
                        if (comptime_settings.CALLSITE_FMT) |FMT| {
                            assert_unreachable(if (comptime_settings.CALLSITE) |site| site else @src(), FMT ++ "\nTRIGGERING STATE: {any}\n", Utils.dereference_opaque(comptime_settings.CALLSITE_ARGS_OPAQUE.?, comptime_settings.CALLSITE_ARGS_TYPE.?) ++ .{state});
                        } else {
                            assert_unreachable(if (comptime_settings.CALLSITE) |site| site else @src(), "\nsmart_alloc debug triggered\nTRIGGERING STATE: {any}\n", .{state});
                        }
                    },
                }
            }
        },
    }
    return new_mem_total;
}

pub fn smart_alloc(alloc_: Allocator, old_ptr: anytype, old_len: anytype, old_cap: anytype, new_cap: usize, settings: SmartAllocSettings(Types.pointer_child_type(@TypeOf(old_ptr))), comptime comptime_settings: SmartAllocComptimeSettings(Types.pointer_child_type(@TypeOf(old_ptr)))) t: {
    const PTR = @typeInfo(@TypeOf(old_ptr)).pointer;
    switch (comptime_settings.ERROR_MODE) {
        .RETURN_ERRORS, .RETURN_ERRORS_AND_WARN => {
            break :t AllocErr![]align(meta_ptr_align(PTR)) PTR.child;
        },
        .ERRORS_PANIC, .ERRORS_ARE_UNREACHABLE => {
            break :t []align(meta_ptr_align(PTR)) PTR.child;
        },
    }
} {
    const T = Types.pointer_child_type(@TypeOf(old_ptr));
    return smart_alloc_internal(alloc_, T, old_ptr, @intCast(old_len), @intCast(old_cap), @intCast(new_cap), settings, comptime_settings);
}

pub fn smart_alloc_ptr_ptrs(alloc_: Allocator, ptr_ptr: anytype, len_ptr: anytype, cap_ptr: anytype, new_cap: anytype, settings: SmartAllocSettings(Types.pointer_child_type(@TypeOf(ptr_ptr.*))), comptime comptime_settings: SmartAllocComptimeSettings(Types.pointer_child_type(@TypeOf(ptr_ptr.*)))) switch (comptime_settings.ERROR_MODE) {
    .RETURN_ERRORS, .RETURN_ERRORS_AND_WARN => AllocErr!void,
    .ERRORS_PANIC, .ERRORS_ARE_UNREACHABLE => void,
} {
    const new_mem = if (comptime comptime_settings.ERROR_MODE.does_error()) ( //
        try smart_alloc(alloc_, ptr_ptr.*, len_ptr.*, cap_ptr.*, new_cap, settings, comptime_settings)) //
        else smart_alloc(alloc_, ptr_ptr.*, len_ptr.*, cap_ptr.*, new_cap, settings, comptime_settings);
    ptr_ptr.* = new_mem.ptr;
    cap_ptr.* = @intCast(new_mem.len);
    len_ptr.* = @min(len_ptr.*, cap_ptr.*);
    return;
}

pub fn smart_alloc_new(alloc_: Allocator, comptime T: type, new_cap: usize, settings: SmartAllocSettings(T), comptime comptime_settings: SmartAllocComptimeSettings(T)) switch (comptime_settings.ERROR_MODE) {
    .RETURN_ERRORS, .RETURN_ERRORS_AND_WARN => AllocErr![]T,
    .ERRORS_PANIC, .ERRORS_ARE_UNREACHABLE => []T,
} {
    var ptr: [*]T = Utils.invalid_ptr_many(T);
    var len: usize = 0;
    if (comptime comptime_settings.ERROR_MODE.does_error()) ( //
        try smart_alloc_ptr_ptrs(alloc_, &ptr, &len, new_cap, settings, comptime_settings)) //
    else smart_alloc_ptr_ptrs(alloc_, &ptr, &len, new_cap, settings, comptime_settings);
    return ptr[0..len];
}

pub fn smart_push_to_list_many_ptr(ptr_to_data_pointer: anytype, ptr_to_len: anytype, ptr_to_cap: anytype, val: Types.pointer_child_child_type(@TypeOf(ptr_to_data_pointer)), alloc_: Allocator, settings: SmartAllocSettings(Types.pointer_child_child_type(@TypeOf(ptr_to_data_pointer))), comptime comptime_settings: SmartAllocComptimeSettings(Types.pointer_child_child_type(@TypeOf(ptr_to_data_pointer)))) switch (comptime_settings.ERROR_MODE) {
    .RETURN_ERRORS, .RETURN_ERRORS_AND_WARN => AllocErr!void,
    .ERRORS_PANIC, .ERRORS_ARE_UNREACHABLE => void,
} {
    if (ptr_to_len.* >= ptr_to_cap.*) {
        if (comptime comptime_settings.ERROR_MODE.does_error()) ( //
            try smart_alloc_ptr_ptrs(alloc_, ptr_to_data_pointer, ptr_to_cap, @intCast(ptr_to_len.* + 1), settings, comptime_settings)) //
        else smart_alloc_ptr_ptrs(alloc_, ptr_to_data_pointer, ptr_to_cap, @intCast(ptr_to_len.* + 1), settings, comptime_settings);
    }
    ptr_to_data_pointer.*[ptr_to_len.*] = val;
    ptr_to_len.* += 1;
}

pub fn smart_push_to_list_slice(ptr_to_slice: anytype, ptr_to_cap: anytype, val: Types.pointer_child_child_type(@TypeOf(ptr_to_slice)), alloc_: Allocator, settings: SmartAllocSettings(Types.pointer_child_child_type(@TypeOf(ptr_to_slice))), comptime comptime_settings: SmartAllocComptimeSettings(Types.pointer_child_child_type(@TypeOf(ptr_to_slice)))) switch (comptime_settings.ERROR_MODE) {
    .RETURN_ERRORS, .RETURN_ERRORS_AND_WARN => AllocErr!void,
    .ERRORS_PANIC, .ERRORS_ARE_UNREACHABLE => void,
} {
    if (ptr_to_slice.*.len >= ptr_to_cap.*) {
        const new_mem = if (comptime comptime_settings.ERROR_MODE.does_error()) ( //
            try smart_alloc(alloc_, ptr_to_slice.*.ptr[0..ptr_to_cap.*], @intCast(ptr_to_slice.*.len + 1), settings, comptime_settings)) //
            else smart_alloc(alloc_, ptr_to_slice.*.ptr[0..ptr_to_cap.*], @intCast(ptr_to_slice.*.len + 1), settings, comptime_settings);
        ptr_to_cap.* = @intCast(new_mem.len);
        ptr_to_slice.* = new_mem[0..ptr_to_slice.*.len];
    }
    ptr_to_slice.*.ptr[ptr_to_slice.*.len] = val;
    ptr_to_slice.*.len += 1;
}
