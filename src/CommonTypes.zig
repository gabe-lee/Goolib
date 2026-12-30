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
const math = std.math;

const Root = @import("./_root.zig");
const Math = Root.Math;
const Assert = Root.Assert;
const SliceChild = Root.Types.SliceChild;

const assert_unreachable = Assert.assert_unreachable;

/// A placeholder type intended for use in methods that take an `anytype` parameter
///
/// This signals to the function that either:
/// - It should infer the type/value of this parameter based on the types/values of other paremeters provided
/// - It should choose some default type/value for this parameter
pub const Auto = struct {};

/// An alternative to `void: {}`
pub const Empty = struct {};

pub const ComptimeTypePointerConst = struct {
    T: type,
    ptr: *const anyopaque,

    pub fn comptime_type_pointer(comptime T: type, comptime ptr: *const T) ComptimeTypePointerConst {
        return ComptimeTypePointerConst{
            .T = T,
            .ptr = ptr,
        };
    }

    pub fn Type(comptime self: ComptimeTypePointer) type {
        return *const self.T;
    }

    pub fn typed(comptime self: ComptimeTypePointerConst) *const self.T {
        return @ptrCast(@alignCast(self.ptr));
    }
};
pub const ComptimeTypePointer = struct {
    T: type,
    ptr: *anyopaque,

    pub fn comptime_type_pointer(comptime T: type, comptime ptr: *T) ComptimeTypePointer {
        return ComptimeTypePointer{
            .T = T,
            .ptr = ptr,
        };
    }

    pub fn Type(comptime self: ComptimeTypePointer) type {
        return *self.T;
    }

    pub fn typed(comptime self: ComptimeTypePointer) *self.T {
        return @ptrCast(@alignCast(self.ptr));
    }
};
pub const ComptimeTypeOptionalPointerConst = struct {
    T: type,
    ptr: ?*const anyopaque,

    pub fn comptime_type_pointer(comptime T: type, comptime ptr: ?*const T) ComptimeTypeOptionalPointerConst {
        return ComptimeTypeOptionalPointerConst{
            .T = T,
            .ptr = ptr,
        };
    }

    pub fn Type(comptime self: ComptimeTypePointer) type {
        return ?*const self.T;
    }

    pub fn typed(comptime self: ComptimeTypeOptionalPointerConst) ?*const self.T {
        return @ptrCast(@alignCast(self.ptr));
    }
};
pub const ComptimeTypeOptionalPointer = struct {
    T: type,
    ptr: ?*anyopaque,

    pub fn comptime_type_pointer(comptime T: type, comptime ptr: ?*T) ComptimeTypeOptionalPointer {
        return ComptimeTypeOptionalPointer{
            .T = T,
            .ptr = ptr,
        };
    }

    pub fn Type(comptime self: ComptimeTypePointer) type {
        return ?*self.T;
    }

    pub fn typed(comptime self: ComptimeTypeOptionalPointer) ?*self.T {
        return @ptrCast(@alignCast(self.ptr));
    }
};

/// TODO documentation
pub const ShapeWinding = enum(i8) {
    /// TODO documentation
    COLINEAR = 0,
    /// TODO documentation
    WINDING_CCW = 1,
    /// TODO documentation
    WINDING_CW = -1,
};

pub const Side = enum {
    LEFT,
    RIGHT,
};

pub const FuncParamType = enum {
    RUNTIME_FN_PTR,
    COMPTIME_FN_PTR,
    COMPTIME_FN_BODY,
};

/// A type describing a user-defined option for whether a function (or all/some
/// of a type's methods) should return errors when they occur,
/// or whether they should panic or be 'unreachable'
pub const ErrorBehavior = enum {
    /// Errors are returned
    RETURN_ERRORS,
    /// Errors are returned, but when they occur a warning is also written to STDERR
    RETURN_ERRORS_AND_WARN,
    /// Errors *ALWAYS* panic
    ERRORS_PANIC,
    /// Errors only panic in 'safe' modes, otherwise they are 'unreachable'
    ERRORS_ARE_UNREACHABLE,

    pub inline fn handle(comptime self: ErrorBehavior, comptime src: ?std.lang.SourceLocation, err: anytype) if (self.does_error()) @TypeOf(err) else noreturn {
        return switch (self) {
            .RETURN_ERRORS => err,
            .RETURN_ERRORS_AND_WARN => warn: {
                Assert.warn_with_reason(false, src, "an error was returned from this function: {s}", .{@errorName(err)});
                break :warn err;
            },
            .ERRORS_PANIC => {
                Assert.assert_unreachable_always_panic(src, "an error was returned from this function: {s}", .{@errorName(err)});
                unreachable;
            },
            .ERRORS_ARE_UNREACHABLE => {
                Assert.assert_unreachable(src, "an error was returned from this function: {s}", .{@errorName(err)});
                unreachable;
            },
        };
    }

    pub inline fn panic(comptime self: ErrorBehavior, comptime src: ?std.lang.SourceLocation, err: anyerror) noreturn {
        return switch (self) {
            .ERRORS_PANIC => {
                Assert.assert_unreachable_always_panic(src, "an error was returned from this function: {s}", .{@errorName(err)});
                unreachable;
            },
            .RETURN_ERRORS, .RETURN_ERRORS_AND_WARN, .ERRORS_ARE_UNREACHABLE => {
                Assert.assert_unreachable(src, "an error was returned from this function: {s}", .{@errorName(err)});
                unreachable;
            },
        };
    }

    pub inline fn does_error(comptime self: ErrorBehavior) bool {
        return switch (self) {
            .RETURN_ERRORS, .RETURN_ERRORS_AND_WARN => true,
            .ERRORS_PANIC, .ERRORS_ARE_UNREACHABLE => false,
        };
    }
    pub inline fn Payload(comptime self: ErrorBehavior, comptime ERROR: type, comptime PAYLOAD: type) type {
        return switch (self) {
            .RETURN_ERRORS, .RETURN_ERRORS_AND_WARN => ERROR!PAYLOAD,
            .ERRORS_PANIC, .ERRORS_ARE_UNREACHABLE => PAYLOAD,
        };
    }
    pub inline fn PayloadVoid(comptime self: ErrorBehavior, comptime ERROR: type) type {
        return switch (self) {
            .RETURN_ERRORS, .RETURN_ERRORS_AND_WARN => ERROR!void,
            .ERRORS_PANIC, .ERRORS_ARE_UNREACHABLE => void,
        };
    }
};

pub fn PossibleErrorBuilder(comptime ERRORS: bool) type {
    const PROTO = struct {
        inline fn PossibleError_E(comptime T: type) type {
            return anyerror!T;
        }
        inline fn PossibleError_N(comptime T: type) type {
            return T;
        }
    };
    return if (ERRORS) PROTO.PossibleError_E else PROTO.PossibleError_N;
}
pub fn PossibleErrorBuilderFromMode(comptime ERRORS_MODE: ErrorBehavior) type {
    return PossibleErrorBuilder(comptime ERRORS_MODE.does_error());
}

pub const SliceRange = struct {
    start: usize = 0,
    end: usize = 0,

    pub inline fn len(self: SliceRange) usize {
        return self.end - self.start;
    }

    pub fn new_with_len(start: usize, len_: usize) SliceRange {
        return SliceRange{ .start = start, .end = start + len_ };
    }
    pub fn new_with_end(start: usize, end: usize) SliceRange {
        return SliceRange{ .start = start, .end = end };
    }

    pub fn get_slice(self: SliceRange, slice: anytype) []SliceChild(@TypeOf(slice)) {
        return slice[self.start..self.end];
    }
};

pub const SliceRangeSmall = struct {
    start: u32 = 0,
    end: u32 = 0,

    pub inline fn len(self: SliceRangeSmall) u32 {
        return self.end - self.start;
    }

    pub fn new_with_len(start: u32, len_: u32) SliceRangeSmall {
        return SliceRangeSmall{ .start = start, .end = start + len_ };
    }
    pub fn new_with_end(start: u32, end: u32) SliceRangeSmall {
        return SliceRangeSmall{ .start = start, .end = end };
    }

    pub fn get_slice(self: SliceRange, slice: anytype) []SliceChild(@TypeOf(slice)) {
        return slice[self.start..self.end];
    }
};

const CyclesPossible = enum(u8) {
    CYCLES_IMPOSSIBLE,
    CYCLES_POSSIBLE,
    CYCLES_INFINITE,
};

pub const StaticDynamic = enum(u8) {
    STATIC,
    DYNAMIC,
};

pub const CacheAllocator = enum(u8) {
    CACHE_ALLOCATOR,
    PROVIDE_ALLOCATOR_ON_FUNC_CALLS,
};

pub const DebugMode = enum(u8) {
    NO_DEBUG,
    ASSERT_DEBUG,
};

/// TODO documentation
pub const AssertBehavior = enum {
    /// TODO documentation
    IGNORE,
    /// TODO documentation
    PANIC_IN_SAFE_MODES,
    /// TODO documentation
    ALWAYS_PANIC,
};

/// TODO documentation
pub const WarnBehavior = enum {
    /// TODO documentation
    IGNORE,
    /// TODO documentation
    WARN_IN_DEBUG,
    /// TODO documentation
    WARN_IN_SAFE_MODES,
    /// TODO documentation
    ALWAYS_WARN,
};

/// TODO documentation
pub const GrowthModel = enum {
    /// TODO documentation
    GROW_EXACT_NEEDED,
    /// TODO documentation
    GROW_BY_100_PERCENT,
    /// TODO documentation
    GROW_BY_50_PERCENT,
    /// TODO documentation
    GROW_BY_25_PERCENT,

    pub fn calc(self: GrowthModel, input: anytype) @TypeOf(input) {
        const T = @TypeOf(input);
        if (Root.Types.type_is_int(T)) {
            switch (self) {
                .GROW_EXACT_NEEDED => return input,
                .GROW_BY_25_PERCENT => return input + (input >> 2),
                .GROW_BY_50_PERCENT => return input + (input >> 1),
                .GROW_BY_100_PERCENT => return input << 1,
            }
        } else if (Root.Types.type_is_float(T)) {
            switch (self) {
                .GROW_EXACT_NEEDED => return input,
                .GROW_BY_25_PERCENT => return input + (input * 0.25),
                .GROW_BY_50_PERCENT => return input + (input * 0.5),
                .GROW_BY_100_PERCENT => return input * 2.0,
            }
        } else {
            assert_unreachable(@src(), "type `{s}` is not a numeric type", .{@typeName(T)});
        }
    }
};

/// TODO documentation
pub const SortAlgorithm = enum {
    // BUBBlE_SORT,
    // HEAP_SORT,
    ///TODO documentation
    INSERTION_SORT,
    /// TODO documentation
    QUICK_SORT_PIVOT_FIRST,
    /// TODO documentation
    QUICK_SORT_PIVOT_MIDDLE,
    /// TODO documentation
    QUICK_SORT_PIVOT_LAST,
    /// TODO documentation
    QUICK_SORT_PIVOT_RANDOM,
    /// TODO documentation
    QUICK_SORT_PIVOT_MEDIAN_OF_3,
    /// TODO documentation
    QUICK_SORT_PIVOT_MEDIAN_OF_3_RANDOM,
};

/// TODO documentation
pub const ReadError = error{
    /// TODO documentation
    read_buffer_too_short,
    /// TODO documentation
    destination_too_short_for_given_range,
};

/// TODO documentation
pub const WriteError = error{
    write_buffer_too_short,
};

pub const Nullability = enum {
    NOT_NULLABLE,
    NULLABLE,
};

pub const NullPropagation = enum {
    DO_NOT_PROPOGATE_NULL,
    PROPOGATE_NULL,
};

pub const NullOperation = enum {
    DISALLOW,
    ALLOW_AS_NOOP,
};

pub const Mutability = enum {
    IMMUTABLE,
    MUTABLE,
};

pub const SandboxMode = enum {
    NO_SANDBOXING,
    INCLUDE_SANDBOX_GUARDS,

    pub const SANDBOX_IN_SAFE_BUILD_ONLY: SandboxMode = if (Assert.should_assert()) SandboxMode.INCLUDE_SANDBOX_GUARDS else SandboxMode.NO_SANDBOXING;
};

pub const LenMutability = enum {
    LEN_IS_IMMUTABLE,
    LEN_CAN_ONLY_SHRINK,
    LEN_CAN_ONLY_GROW,
    LEN_CAN_SHRINK_OR_GROW,
};
pub const CapMutability = enum {
    CAPACITY_IS_IMMUTABLE,
    CAPACITY_CAN_ONLY_SHRINK,
    CAPACITY_CAN_ONLY_GROW,
    CAPACITY_CAN_SHRINK_OR_GROW,
};

pub const Reallocatability = enum {
    CAN_REALLOC_MEMORY,
    CANNOT_REALLOC_MEMORY,
};

pub const MemoryAllocationStatus = enum {
    /// The indicated region of memory references existing memory
    /// on the stack or an existing allocation.
    /// It cannot be re-allocated, and altering the pointer address and/or
    /// length of the region must respect the original region limits.
    REFERENCE_TO_EXISTING_MEMORY,
    /// The indicated region of memory was allocated. It should be freed
    /// when no longer needed, and is unsafe to alter the pointer address and/or
    /// length of the memory by any other means than re-allocation
    ALLOCATED_MEMORY,
};

// pub const FalseSharingMode = enum(u8) {
//     /// No false-shaing mitigations
//     IGNORE_FALSE_SHARING,
//     /// Always forces pointer to be aligned to the platform
//     /// cache-line size, and adds an extra (unusble) buffer
//     /// of elements at least as large as the cache-line size
//     /// before and after all allocation methods
//     ///
//     /// This prevents false sharing bewteen this memory region and those adjacent to it,
//     /// but not necessarily between region elements
//     PREVENT_FALSE_SHARING_FOR_REGION,
//     /// Asserts that individual elements MUST be aligned to at least
//     /// the size of a platform cache-line, thereby guaranteeing
//     /// no false sharing can occur between elements.
//     ///
//     /// When combined with `MEM_PARADIGM == .OBJECT_FIELDS_STORED_IN_SEPARATE_REGIONS`,
//     /// this asserts that each individual FIELD is on it's own cache line, which can
//     /// GREATLY increase the memory footprint with a lot of wasted space
//     PREVENT_FALSE_SHARING_PER_ELEMENT,
// };

pub const MemoryParadigm = enum {
    OBJECTS_STORED_WHOLE,
    OBJECT_FIELDS_STORED_IN_SEPARATE_REGIONS,
};

pub const CapReallocMutability = enum {
    REALLOC_MUST_HAVE_SAME_CAPACITY,
    REALLOC_CAN_GROW_CAP_ONLY,
    REALLOC_CAN_SHRINK_CAP_ONLY,
    REALLOC_CAN_GROW_OR_SHRINK_CAP,
};

pub const PosMutability = enum {
    POS_IS_IMMUTABLE,
    POS_CAN_INCREASE_ONLY,
    POS_CAN_DECREASE_ONLY,
    POS_CAN_INCREASE_OR_DECREASE,
};

pub const PtrMutability = enum {
    PTR_IS_IMMUTABLE,
    PTR_ADDR_CAN_INCREASE_ONLY,
    PTR_ADDR_CAN_DECREASE_ONLY,
    PTR_ADDR_CAN_INCREASE_OR_DECREASE,
};

pub const PathKind = enum(u8) {
    ABSOLUTE,
    RELATIVE_CWD,
};

pub const Path = union(PathKind) {
    ABSOLUTE: []const u8,
    RELATIVE_CWD: []const u8,
};

pub const TuplePointer = struct { tuple_type: type, opaque_ptr: *anyopaque };

pub fn ArrayLen(comptime N: comptime_int, comptime T: type) type {
    return struct {
        arr: [N]T,
        len: usize,

        const Self = @This();

        pub inline fn slice(self: *Self) []T {
            return self.arr[0..self.len];
        }
        pub inline fn slice_const(self: *const Self) []const T {
            return self.arr[0..self.len];
        }
    };
}

pub const Alignment = enum(u64) {
    _1 = 1 << 0,
    _2 = 1 << 1,
    _4 = 1 << 2,
    _8 = 1 << 3,
    _16 = 1 << 4,
    _32 = 1 << 5,
    _64 = 1 << 6,
    _128 = 1 << 7,
    _256 = 1 << 8,
    _512 = 1 << 9,
    _1024 = 1 << 10,
    _2048 = 1 << 11,
    _4096 = 1 << 12,
    _8192 = 1 << 13,
    _16384 = 1 << 14,
    _32768 = 1 << 15,
    _65536 = 1 << 16,
    _L_17 = 1 << 17,
    _L_18 = 1 << 18,
    _L_19 = 1 << 19,
    _L_20 = 1 << 20,
    _L_21 = 1 << 21,
    _L_22 = 1 << 22,
    _L_23 = 1 << 23,
    _L_24 = 1 << 24,
    _L_25 = 1 << 25,
    _L_26 = 1 << 26,
    _L_27 = 1 << 27,
    _L_28 = 1 << 28,
    _L_29 = 1 << 29,
    _L_30 = 1 << 30,
    _L_31 = 1 << 31,
    _L_32 = 1 << 32,
    _L_33 = 1 << 33,
    _L_34 = 1 << 34,
    _L_35 = 1 << 35,
    _L_36 = 1 << 36,
    _L_37 = 1 << 37,
    _L_38 = 1 << 38,
    _L_39 = 1 << 39,
    _L_40 = 1 << 40,
    _L_41 = 1 << 41,
    _L_42 = 1 << 42,
    _L_43 = 1 << 43,
    _L_44 = 1 << 44,
    _L_45 = 1 << 45,
    _L_46 = 1 << 46,
    _L_47 = 1 << 47,
    _L_48 = 1 << 48,
    _L_49 = 1 << 49,
    _L_50 = 1 << 50,
    _L_51 = 1 << 51,
    _L_52 = 1 << 52,
    _L_53 = 1 << 53,
    _L_54 = 1 << 54,
    _L_55 = 1 << 55,
    _L_56 = 1 << 56,
    _L_57 = 1 << 57,
    _L_58 = 1 << 58,
    _L_59 = 1 << 59,
    _L_60 = 1 << 60,
    _L_61 = 1 << 61,
    _L_62 = 1 << 62,
    _L_63 = 1 << 63,

    pub fn from_address(addr: usize) Alignment {
        return @fromBackingInt(@intCast(@as(u64, 1) << @as(math.Log2Int(u64), @intCast(@ctz(addr)))));
    }
    pub fn from_pointer(ptr: anytype) Alignment {
        return @fromBackingInt(@intCast(@as(u64, 1) << @as(math.Log2Int(u64), @intCast(@ctz(@intFromPtr(ptr))))));
    }
    pub fn to_usize(self: Alignment) usize {
        return @intCast(@backingInt(self));
    }
    pub fn to_uint(self: Alignment, comptime T: type) T {
        return @intCast(@backingInt(self));
    }
    pub fn to_std_align(self: Alignment) std.mem.Alignment {
        const raw: usize = @intCast(@backingInt(self));
        const log2: math.Log2Int(usize) = @intCast(63 - @clz(raw));
        return @fromBackingInt(@intCast(log2));
    }
    pub fn from_uint(alignment: anytype) Alignment {
        return @fromBackingInt(@intCast(@as(u64, @intCast(alignment))));
    }
    pub fn from_std_align(alignment: std.mem.Alignment) Alignment {
        const log2: math.Log2Int(usize) = @backingInt(alignment);
        const raw: usize = @as(usize, 1) << log2;
        return @fromBackingInt(@intCast(@as(u64, @intCast(raw))));
    }
    pub fn from_type(comptime T: type) Alignment {
        return @fromBackingInt(@intCast(@as(u64, @alignOf(T))));
    }
    pub fn align_address_forward(self: Alignment, addr: anytype) @TypeOf(addr) {
        const T = @TypeOf(addr);
        const alignment: T = self.to_uint(T);
        return std.mem.alignForward(T, addr, alignment);
    }
    pub fn align_address_backward(self: Alignment, addr: anytype) @TypeOf(addr) {
        const T = @TypeOf(addr);
        const alignment: T = self.to_uint(T);
        return std.mem.alignBackward(T, addr, alignment);
    }
};

pub const Endian = enum(u8) {
    /// The smallest (least significant) bytes are at the beginning of
    /// the memory offset, then increase in significance
    LITTLE_ENDIAN = 0,
    /// The largest (most significant) bytes are at the beginning of
    /// the memory offset, then decrease in significance
    BIG_ENDIAN = 1,
    /// The native endian-ness of the current target. This is usually LITTLE_ENDIAN
    pub const NATIVE = if (build.cpu.arch.endian() == .little) Endian.LITTLE_ENDIAN else Endian.BIG_ENDIAN;
    pub fn to_zig(self: Endian) std.lang.Endian {
        return switch (self) {
            .LITTLE_ENDIAN => std.lang.Endian.little,
            .BIG_ENDIAN => std.lang.Endian.big,
        };
    }

    pub inline fn native_is_little_endian() bool {
        return NATIVE == .LITTLE_ENDIAN;
    }
    pub inline fn native_is_big_endian() bool {
        return NATIVE == .BIG_ENDIAN;
    }
};

pub const AngleType = enum {
    RADIANS,
    DEGREES,
};

pub const ComptimeRuntime = enum {
    RUNTIME,
    COMPTIME,
};

pub const FillRule = enum {
    NONZERO,
    EVEN,
    ODD,
    POSITIVE,
    NEGATIVE,

    pub fn should_be_filled(self: FillRule, sum_of_intersection_slopes: anytype) bool {
        return switch (self) {
            .NONZERO => sum_of_intersection_slopes != 0,
            .EVEN => sum_of_intersection_slopes & 1 == 1,
            .ODD => sum_of_intersection_slopes & 1 == 0,
            .POSITIVE => sum_of_intersection_slopes > 0,
            .NEGATIVE => sum_of_intersection_slopes < 0,
        };
    }
};

pub const ThreadingMode = enum(u8) {
    SINGLE_THREADED,
    MULTI_THREAD_SAFE,
};

pub const PerpendicularZero = enum(u8) {
    PERP_ZERO_IS_ZERO,
    PERP_ZERO_IS_LAST_COMPONENT_1,
};
pub const NormalizeZero = enum(u8) {
    NORM_ZERO_IS_ZERO,
    NORM_ZERO_IS_LAST_COMPONENT_1,
};
pub const Plane3D = enum(u8) {
    XY,
    YZ,
    XZ,
};

pub const PadForGpu = enum(u8) {
    NO_PADDING,
    PAD_FOR_GPU,
};

pub const RowColumnOrder = enum(u8) {
    ROW_MAJOR,
    COLUMN_MAJOR,
};

pub const ParamRefType = enum(u8) {
    VALUE,
    POINTER,
    CONST_POINTER,
};

pub const ShouldTranslate = enum(u8) {
    IGNORE_TRANSLATIONS,
    PREFORM_TRANSLATIONS,
};

pub const Trinary = enum(u2) {
    UNDEFINED,
    FALSE,
    TRUE,
};

pub const Bool32 = BoolInt(u32);
pub const Bool16 = BoolInt(u16);
pub const Bool8 = BoolInt(u8);

pub const Bool1 = enum(u1) {
    FALSE = 0,
    TRUE = 1,

    pub fn multiply(self: Bool1, val: anytype) Math.Upgraded2Numbers(u1, @TypeOf(val)).T {
        return Math.upgrade_multiply(@backingInt(self), val);
    }
    pub fn multiply_out(self: Bool1, val: anytype, comptime OUT: type) OUT {
        return Math.upgrade_multiply_out(@backingInt(self), val, OUT);
    }

    pub fn is_true(self: Bool1) bool {
        return @backingInt(self) == 1;
    }
    pub fn is_false(self: Bool1) bool {
        return @backingInt(self) == 0;
    }
};

pub fn BoolInt(comptime INT: type) type {
    return enum(INT) {
        FALSE = 0,
        TRUE = 1,
        _,

        const Self = @This();

        pub inline fn raw(self: Self) INT {
            return @backingInt(self);
        }
        pub inline fn new(cond: bool) Self {
            return @fromBackingInt(@as(INT, @intCast(@intFromBool(cond))));
        }
        pub inline fn new_raw(state: INT) Self {
            return @fromBackingInt(state);
        }
        pub inline fn is_true(self: Self) bool {
            return @backingInt(self) != 0;
        }
        pub inline fn is_false(self: Self) bool {
            return @backingInt(self) == 0;
        }
        pub inline fn and_(self: Self, other: Self) Self {
            return new(self.is_true() and other.is_true());
        }
        pub inline fn or_(self: Self, other: Self) Self {
            return new(self.is_true() or other.is_true());
        }
        pub inline fn xor(self: Self, other: Self) Self {
            return new(self.is_true() != other.is_true());
        }
        pub inline fn invert(self: Self) Self {
            return new(!self.is_true());
        }
        pub inline fn multiply(self: Self, val: anytype) Math.Upgraded2Numbers(INT, @TypeOf(val)).T {
            return Math.upgrade_multiply(@backingInt(self), val);
        }
        pub inline fn multiply_out(self: Self, val: anytype, comptime OUT: type) OUT {
            return Math.upgrade_multiply_out(@backingInt(self), val, OUT);
        }
    };
}

pub const IncludeOffests = enum(u8) {
    DO_NOT_INCLUDE_OFFSETS,
    INCLUDE_OFFSETS,
};

pub const ArchSize = enum(u8) {
    _32,
    _64,

    pub const THIS_SIZE: ArchSize = if (@sizeOf(usize) == 4) ._32 else ._64;
};

pub const WarningMode = enum(u8) {
    IGNORE,
    WARN,
    PANIC,
};
pub const ContinueMode = enum(u8) {
    CONTINUE,
    STOP,
};
pub const ContinueModeWithUnreachable = enum(u8) {
    CONTINUE,
    STOP,
    UNREACHABLE,
};

pub fn HashFn(comptime T: type) type {
    return fn (object: T) u64;
}

pub fn HashFnUserdata(comptime T: type, comptime USERDATA: type) type {
    return fn (object: T, userdata: USERDATA) u64;
}

pub fn GetFn(comptime DATA_STRUCTURE: type, comptime IDX_TYPE: type, comptime ELEM_TYPE: type) type {
    return fn (data: DATA_STRUCTURE, idx: IDX_TYPE) ELEM_TYPE;
}
pub fn GetFnUserdata(comptime DATA_STRUCTURE: type, comptime IDX_TYPE: type, comptime ELEM_TYPE: type, comptime USERDATA_TYPE: type) type {
    return fn (data: DATA_STRUCTURE, idx: IDX_TYPE, userdata: USERDATA_TYPE) ELEM_TYPE;
}
pub fn SetFn(comptime DATA_STRUCTURE: type, comptime IDX_TYPE: type, comptime ELEM_TYPE: type) type {
    return fn (data: DATA_STRUCTURE, idx: IDX_TYPE, val: ELEM_TYPE) DATA_STRUCTURE;
}
pub fn SetFnUserdata(comptime DATA_STRUCTURE: type, comptime IDX_TYPE: type, comptime ELEM_TYPE: type, comptime USERDATA_TYPE: type) type {
    return fn (data: DATA_STRUCTURE, idx: IDX_TYPE, val: ELEM_TYPE, userdata: USERDATA_TYPE) DATA_STRUCTURE;
}

pub const YDirection = enum {
    Y_INCREASES_UPWARD,
    Y_INCREASES_DOWNWARD,

    pub const Y_UP = YDirection.Y_INCREASES_UPWARD;
    pub const Y_DOWN = YDirection.Y_INCREASES_DOWNWARD;
};

pub const XDirection = enum {
    X_INCREASES_RIGHTWARD,
    X_INCREASES_LEFTWARD,

    pub const X_RIGHT = XDirection.X_INCREASES_RIGHTWARD;
    pub const X_LEFT = XDirection.X_INCREASES_LEFTWARD;
};

pub const XYOrigin = enum {
    TOP_LEFT,
    TOP_RIGHT,
    BOT_LEFT,
    BOT_RIGHT,

    pub fn from_dirs(x_dir_: XDirection, y_dir_: YDirection) XYOrigin {
        return switch (x_dir_) {
            .X_INCREASES_RIGHTWARD => switch (y_dir_) {
                .Y_INCREASES_DOWNWARD => .TOP_LEFT,
                .Y_INCREASES_UPWARD => .BOT_LEFT,
            },
            .X_INCREASES_LEFTWARD => switch (y_dir_) {
                .Y_INCREASES_DOWNWARD => .TOP_RIGHT,
                .Y_INCREASES_UPWARD => .BOT_RIGHT,
            },
        };
    }

    pub fn y_dir(self: XYOrigin) YDirection {
        return switch (self) {
            .TOP_LEFT, .TOP_RIGHT => YDirection.Y_INCREASES_DOWNWARD,
            .BOT_LEFT, .BOT_RIGHT => YDirection.Y_INCREASES_UPWARD,
        };
    }

    pub fn x_dir(self: XYOrigin) XDirection {
        return switch (self) {
            .TOP_LEFT, .BOT_LEFT => XDirection.X_INCREASES_RIGHTWARD,
            .TOP_RIGHT, .BOT_RIGHT => XDirection.X_INCREASES_LEFTWARD,
        };
    }
};
