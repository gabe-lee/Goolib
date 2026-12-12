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

pub fn FieldAccessType(comptime InputType: type, comptime fields: []const []const u8) type {
    var Current = InputType;
    for (fields) |field_name| {
        const ti = @typeInfo(Current);
        const Target = if (ti == .pointer and ti.pointer.size == .one)
            ti.pointer.child
        else
            Current;

        Current = switch (@typeInfo(Target)) {
            .@"struct", .@"union" => @FieldType(Target, field_name),
            .array => if (std.mem.eql(u8, field_name, "len"))
                usize
            else
                ct_assert_unreachable(@src(), @typeName(Target) ++ " has no field '" ++ field_name ++ "'"),
            .pointer => |ptr| if (ptr.size == .slice) blk: {
                if (std.mem.eql(u8, field_name, "len")) break :blk usize;
                if (std.mem.eql(u8, field_name, "ptr")) break :blk @TypeOf(@as(Target, undefined).ptr);
                ct_assert_unreachable(@src(), @typeName(Target) ++ " has no field '" ++ field_name ++ "'");
            } else ct_assert_unreachable(@src(), "Cannot access field '" ++ field_name ++ "' on " ++ @typeName(Current)),
            else => ct_assert_unreachable(@src(), "Cannot access field '" ++ field_name ++ "' on " ++ @typeName(Current)),
        };
    }
    return Current;
}

pub inline fn field_access(value: anytype, comptime fields: []const []const u8) FieldAccessType(@TypeOf(value), fields) {
    if (fields.len == 0) {
        return value;
    }
    return field_access(@field(value, fields[0]), fields[1..]);
}

pub fn FieldAccessPtrType(comptime PtrType: type, comptime fields: []const []const u8) type {
    const info = @typeInfo(PtrType);
    if (info != .pointer or info.pointer.size != .one) {
        ct_assert_unreachable(@src(), "Expected a single-item pointer, found " ++ @typeName(PtrType));
    }
    if (fields.len == 0) {
        return PtrType;
    }

    const Child = info.pointer.child;
    var dummy: Child align(@max(@alignOf(Child), info.pointer.alignment)) = undefined;
    const dummy_ptr: PtrType = &dummy;

    return resolve_ptr_chain(dummy_ptr, fields);
}

fn resolve_ptr_chain(
    comptime dummy_ptr: anytype,
    comptime fields: []const []const u8,
) type {
    if (fields.len == 1) {
        return @TypeOf(&@field(dummy_ptr, fields[0]));
    }

    const NextType = @TypeOf(@field(dummy_ptr, fields[0]));
    const next_info = @typeInfo(NextType);

    if (next_info == .pointer and next_info.pointer.size == .one) {
        return FieldAccessPtrType(NextType, fields[1..]);
    }

    const CurrChild = @typeInfo(@TypeOf(dummy_ptr)).pointer.child;
    if (@typeInfo(CurrChild) == .@"union" and @typeInfo(CurrChild).@"union".tag_type != null) {
        const NextPtr = @TypeOf(&@field(dummy_ptr, fields[0]));
        return FieldAccessPtrType(NextPtr, fields[1..]);
    }

    return resolve_ptr_chain(&@field(dummy_ptr, fields[0]), fields[1..]);
}

pub inline fn field_access_ptr(ptr: anytype, comptime fields: []const []const u8) FieldAccessPtrType(@TypeOf(ptr), fields) {
    const ptr_info = @typeInfo(@TypeOf(ptr));
    if (comptime ptr_info != .pointer or ptr_info.pointer.size != .one) {
        ct_assert_unreachable(@src(), "field_access_ptr expects a single-item pointer, found " ++ @typeName(@TypeOf(ptr)));
    }

    if (fields.len == 0) {
        return ptr;
    }

    if (fields.len == 1) {
        return &@field(ptr, fields[0]);
    }

    const NextType = @TypeOf(@field(ptr, fields[0]));
    const next_info = @typeInfo(NextType);
    if (next_info == .pointer and next_info.pointer.size == .one) {
        return field_access_ptr(@field(ptr, fields[0]), fields[1..]);
    } else {
        return field_access_ptr(&@field(ptr, fields[0]), fields[1..]);
    }
}
