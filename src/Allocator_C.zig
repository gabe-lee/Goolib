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
const Allocator = std.mem.Allocator;
const Root = @import("./_root.zig");
const ListSliceModule = Root.ListSlice;
const ListSlice = ListSliceModule.ListSlice;
const Utils = Root.Utils;
const AllocModule = Root.Allocator;
const AllocSource = Root.Allocator.AllocSource;
const AllocAdapter = Root.Allocator.AllocatorAdapter;
const Assert = Root.Assert;
const Math = Root.Math;
const PowerOf2 = Math.PowerOf2;

const ct_assert_with_reason = Assert.ct_assert_with_reason;
const ct_assert_unreachable = Assert.ct_assert_unreachable;

pub const MAX_ALIGN_C = @alignOf(std.c.max_align_t);
pub const MAX_ALIGN_C_STD_ALIGN = std.mem.Alignment.fromByteUnits(@as(usize, MAX_ALIGN_C));
pub const MAX_ALIGN_C_POW_2 = PowerOf2.alignment_power(@as(usize, MAX_ALIGN_C));
pub const ENOMEM = if (build.link_libc) @backingInt(std.c.E.NOMEM) else 12;

pub const AllocatorC99 = struct {
    object: *anyopaque,
    vtable: *const VTable,

    pub const VTable = struct {
        /// Should return a pointer to the new memory or `null` on error
        ///
        /// Must be aligned to `MAX_ALIGN_C`, which is the align of the largest aligned type for the build target
        ///
        /// If libc is linked, it should also set `std.c._errno().* = ENOMEM` on allocation failure;
        malloc: *const fn (obj: *anyopaque, bytes: usize) ?*anyopaque,

        /// Should return a pointer to the new memory or `null` on error
        ///
        /// Memory MUST be zeroed
        ///
        /// Must be aligned to `MAX_ALIGN_C`, which is the align of the largest aligned type for the build target
        ///
        /// If libc is linked, it should also set `std.c._errno().* = ENOMEM` on allocation failure;
        calloc: *const fn (obj: *anyopaque, element_count: usize, element_size: usize) ?*anyopaque,

        /// Should return a pointer to the new memory or `null` on error
        ///
        /// Must be aligned to `MAX_ALIGN_C`, which is the align of the largest aligned type for the build target
        ///
        /// If libc is linked, it should also set `std.c._errno().* = ENOMEM` on allocation failure;
        realloc: *const fn (obj: *anyopaque, mem: ?*anyopaque, new_bytes: usize) ?*anyopaque,

        /// Free the memory unconditionally
        free: *const fn (obj: *anyopaque, mem: ?*anyopaque) void,
    };

    /// Returns a pointer to the new memory or `null` on error
    ///
    /// Pointers are always aligned to `MAX_ALIGN_C`, which is the align of the largest aligned C type for the build target
    pub inline fn malloc(self: AllocatorC99, bytes: usize) ?*anyopaque {
        return self.vtable.malloc(self.object, bytes);
    }
    /// Returns a pointer to the new memory or `null` on error
    ///
    /// Memory is memset to all `0` values
    ///
    /// Pointers are always aligned to `MAX_ALIGN_C`, which is the align of the largest aligned C type for the build target
    pub inline fn calloc(self: AllocatorC99, element_count: usize, element_size: usize) ?*anyopaque {
        return self.vtable.calloc(self.object, element_count, element_size);
    }
    /// Returns a pointer to the new memory or `null` on error
    ///
    /// Pointers are always aligned to `MAX_ALIGN_C`, which is the align of the largest aligned C type for the build target
    pub inline fn realloc(self: AllocatorC99, mem: ?*anyopaque, new_bytes: usize) ?*anyopaque {
        return self.vtable.realloc(self.object, mem, new_bytes);
    }
    /// Frees the memory unconditionally
    pub inline fn free(self: AllocatorC99, mem: ?*anyopaque) void {
        return self.vtable.free(self.object, mem);
    }

    /// This is one option for providing an allocator to a C library,
    /// when the Zig library is the one being compiled, and is linking/importing a C library
    ///
    /// Requires comptime-known AllocatorC99, which cannot be changed at runtime
    ///
    /// (The concrete implementation can still be initialized or have its settings changed at runtime)
    pub fn StaticFuncs(comptime self: AllocatorC99) type {
        return struct {
            pub fn malloc(bytes: usize) callconv(.c) ?*anyopaque {
                return self.vtable.malloc(self.object, bytes);
            }
            pub fn calloc(element_count: usize, element_size: usize) callconv(.c) ?*anyopaque {
                return self.vtable.calloc(self.object, element_count, element_size);
            }
            pub fn realloc(mem: ?*anyopaque, new_bytes: usize) callconv(.c) ?*anyopaque {
                return self.vtable.realloc(self.object, mem, new_bytes);
            }
            pub fn free(mem: ?*anyopaque) callconv(.c) void {
                return self.vtable.free(self.object, mem);
            }
        };
    }

    /// This is one option for providing an allocator to a C library,
    /// when the Zig library is the one being compiled, and is linking/importing a C library
    ///
    /// Requires comptime-known pointer to where a AllocatorC99 will be, but it may be initialized at runtime
    ///
    /// (The concrete implementation can also be initialized or have its settings changed at runtime)
    pub fn StaticPtrFuncs(comptime self: *const AllocatorC99) type {
        return struct {
            pub fn malloc(bytes: usize) callconv(.c) ?*anyopaque {
                return self.*.vtable.malloc(self.object, bytes);
            }
            pub fn calloc(element_count: usize, element_size: usize) callconv(.c) ?*anyopaque {
                return self.*.vtable.calloc(self.object, element_count, element_size);
            }
            pub fn realloc(mem: ?*anyopaque, new_bytes: usize) callconv(.c) ?*anyopaque {
                return self.*.vtable.realloc(self.object, mem, new_bytes);
            }
            pub fn free(mem: ?*anyopaque) callconv(.c) void {
                return self.*.vtable.free(self.object, mem);
            }
        };
    }

    /// This is one option for providing an allocator to a C library
    /// when the C library is the one being compiled and linking against the Zig library
    ///
    /// Requires comptime-known AllocatorC99, which cannot be changed at runtime
    ///
    /// (The concrete implementation can still be initialized or have its settings changed at runtime)
    pub fn ExportStaticFuncs(comptime self: AllocatorC99) type {
        return struct {
            pub export fn malloc(bytes: usize) callconv(.c) ?*anyopaque {
                return self.vtable.malloc(self.object, bytes);
            }
            pub export fn calloc(element_count: usize, element_size: usize) callconv(.c) ?*anyopaque {
                return self.vtable.calloc(self.object, element_count, element_size);
            }
            pub export fn realloc(mem: ?*anyopaque, new_bytes: usize) callconv(.c) ?*anyopaque {
                return self.vtable.realloc(self.object, mem, new_bytes);
            }
            pub export fn free(mem: ?*anyopaque) callconv(.c) void {
                return self.vtable.free(self.object, mem);
            }
        };
    }

    /// This is one option for providing an allocator to a C library
    /// when the C library is the one being compiled and linking against the Zig library
    ///
    /// Requires comptime-known pointer to where a AllocatorC99 will be, but it may be initialized at runtime
    ///
    /// (The concrete implementation can also be initialized or have its settings changed at runtime)
    pub fn ExportStaticPtrFuncs(comptime self: *const AllocatorC99) type {
        return struct {
            pub export fn malloc(bytes: usize) callconv(.c) ?*anyopaque {
                return self.*.vtable.malloc(self.object, bytes);
            }
            pub export fn calloc(element_count: usize, element_size: usize) callconv(.c) ?*anyopaque {
                return self.*.vtable.calloc(self.object, element_count, element_size);
            }
            pub export fn realloc(mem: ?*anyopaque, new_bytes: usize) callconv(.c) ?*anyopaque {
                return self.*.vtable.realloc(self.object, mem, new_bytes);
            }
            pub export fn free(mem: ?*anyopaque) callconv(.c) void {
                return self.*.vtable.free(self.object, mem);
            }
        };
    }

    /// This is one option for providing an allocator to a C library,
    /// when the Zig library is the one being compiled, and is linking/importing a C library
    ///
    /// This is for C libraries that provide callbacks that expect the userdata parameter first
    pub fn CallbacksUserdataFirst() type {
        return struct {
            pub fn malloc(userdata: ?*anyopaque, bytes: usize) callconv(.c) ?*anyopaque {
                const self: *const AllocatorC99 = @ptrCast(@alignCast(userdata.?));
                return self.vtable.malloc(self.object, bytes);
            }
            pub fn calloc(userdata: ?*anyopaque, element_count: usize, element_size: usize) callconv(.c) ?*anyopaque {
                const self: *const AllocatorC99 = @ptrCast(@alignCast(userdata.?));
                return self.vtable.calloc(self.object, element_count, element_size);
            }
            pub fn realloc(userdata: ?*anyopaque, mem: ?*anyopaque, new_bytes: usize) callconv(.c) ?*anyopaque {
                const self: *const AllocatorC99 = @ptrCast(@alignCast(userdata.?));
                return self.vtable.realloc(self.object, mem, new_bytes);
            }
            pub fn free(userdata: ?*anyopaque, mem: ?*anyopaque) callconv(.c) void {
                const self: *const AllocatorC99 = @ptrCast(@alignCast(userdata.?));
                return self.vtable.free(self.object, mem);
            }
        };
    }

    /// This is one option for providing an allocator to a C library,
    /// when the C library is the one being compiled and linking against the Zig library
    ///
    /// This is for C libraries that provide callbacks that expect the userdata parameter first
    pub fn ExportCallbacksUserdataFirst() type {
        return struct {
            pub export fn malloc(userdata: ?*anyopaque, bytes: usize) callconv(.c) ?*anyopaque {
                const self: *const AllocatorC99 = @ptrCast(@alignCast(userdata.?));
                return self.vtable.malloc(self.object, bytes);
            }
            pub export fn calloc(userdata: ?*anyopaque, element_count: usize, element_size: usize) callconv(.c) ?*anyopaque {
                const self: *const AllocatorC99 = @ptrCast(@alignCast(userdata.?));
                return self.vtable.calloc(self.object, element_count, element_size);
            }
            pub export fn realloc(userdata: ?*anyopaque, mem: ?*anyopaque, new_bytes: usize) callconv(.c) ?*anyopaque {
                const self: *const AllocatorC99 = @ptrCast(@alignCast(userdata.?));
                return self.vtable.realloc(self.object, mem, new_bytes);
            }
            pub export fn free(userdata: ?*anyopaque, mem: ?*anyopaque) callconv(.c) void {
                const self: *const AllocatorC99 = @ptrCast(@alignCast(userdata.?));
                return self.vtable.free(self.object, mem);
            }
        };
    }

    /// This is one option for providing an allocator to a C library,
    /// when the Zig library is the one being compiled, and is linking/importing a C library
    ///
    /// This is for C libraries that provide callbacks that expect the userdata parameter last
    pub fn CallbacksUserdataLast() type {
        return struct {
            pub fn malloc(bytes: usize, userdata: ?*anyopaque) callconv(.c) ?*anyopaque {
                const self: *const AllocatorC99 = @ptrCast(@alignCast(userdata.?));
                return self.vtable.malloc(self.object, bytes);
            }
            pub fn calloc(element_count: usize, element_size: usize, userdata: ?*anyopaque) callconv(.c) ?*anyopaque {
                const self: *const AllocatorC99 = @ptrCast(@alignCast(userdata.?));
                return self.vtable.calloc(self.object, element_count, element_size);
            }
            pub fn realloc(mem: ?*anyopaque, new_bytes: usize, userdata: ?*anyopaque) callconv(.c) ?*anyopaque {
                const self: *const AllocatorC99 = @ptrCast(@alignCast(userdata.?));
                return self.vtable.realloc(self.object, mem, new_bytes);
            }
            pub fn free(mem: ?*anyopaque, userdata: ?*anyopaque) callconv(.c) void {
                const self: *const AllocatorC99 = @ptrCast(@alignCast(userdata.?));
                return self.vtable.free(self.object, mem);
            }
        };
    }

    /// This is one option for providing an allocator to a C library,
    /// when the C library is the one being compiled and linking against the Zig library
    ///
    /// This is for C libraries that provide callbacks that expect the userdata parameter last
    pub fn ExportCallbacksUserdataLast() type {
        return struct {
            pub export fn malloc(bytes: usize, userdata: ?*anyopaque) callconv(.c) ?*anyopaque {
                const self: *const AllocatorC99 = @ptrCast(@alignCast(userdata.?));
                return self.vtable.malloc(self.object, bytes);
            }
            pub export fn calloc(element_count: usize, element_size: usize, userdata: ?*anyopaque) callconv(.c) ?*anyopaque {
                const self: *const AllocatorC99 = @ptrCast(@alignCast(userdata.?));
                return self.vtable.calloc(self.object, element_count, element_size);
            }
            pub export fn realloc(mem: ?*anyopaque, new_bytes: usize, userdata: ?*anyopaque) callconv(.c) ?*anyopaque {
                const self: *const AllocatorC99 = @ptrCast(@alignCast(userdata.?));
                return self.vtable.realloc(self.object, mem, new_bytes);
            }
            pub export fn free(mem: ?*anyopaque, userdata: ?*anyopaque) callconv(.c) void {
                const self: *const AllocatorC99 = @ptrCast(@alignCast(userdata.?));
                return self.vtable.free(self.object, mem);
            }
        };
    }
};

const ZC99AllocInternalMode = enum {
    MALLOC,
    CALLOC,
    REALLOC,
};

pub const CAllocationHeader = struct {
    total_size: usize align(MAX_ALIGN_C),
};

/// Wraps any zig `Allocator` or custom allocating type according to `ALLOC_SOURCE`, and provides C-compatable
/// functions via the 'callback' functions or static helper struct types depending on the use case
///
/// `.PASSED_ALLOCATOR_INTERFACE` and `.COMPILANT_INSTANTIATED_ALLOCATOR_PASSED_PTR` sources effectively become their 'cached' versions
/// by caching a `passed` field alongside the allocator adapter (void if not a 'passed' source). This is because the raw C99 allocator signatures
/// have no concept ot a passed allocator parapeter, and the C libraries that provide memory function callbacks either provide no userdata parameter,
/// or if they do, they must be passed a pointer to THIS instance for method compatability, not the 'passed' allocator instance
pub fn ZigToC99AllocatorWrapper(comptime ALLOC_SOURCE: AllocSource) type {
    ct_assert_with_reason(@alignOf(usize) <= MAX_ALIGN_C and @sizeOf(usize) <= MAX_ALIGN_C, @src(), "the size/align of usize was somehow larger then the max C type align for this target ({d} > {d})", .{ @sizeOf(usize), MAX_ALIGN_C });
    ct_assert_with_reason(ALLOC_SOURCE.ACCEPTS_NATIVE_POINTERS(), @src(), "C allocators are only valid for allocator sources that accept native pointers", .{});
    ct_assert_with_reason(@sizeOf(CAllocationHeader) == MAX_ALIGN_C, @src(), "size of CAllocationHeader ({d}) did not equal MAX_ALIGN_C ({d})", .{ @sizeOf(CAllocationHeader), MAX_ALIGN_C });
    ct_assert_with_reason(@alignOf(CAllocationHeader) == MAX_ALIGN_C, @src(), "align of CAllocationHeader ({d}) did not equal MAX_ALIGN_C ({d})", .{ @alignOf(CAllocationHeader), MAX_ALIGN_C });
    return struct {
        const Self = @This();
        const Alloc = AllocAdapter(ALLOC_SOURCE);

        alloc: Alloc = .{},
        passed: Alloc.PassedAlloc = Alloc.NilPassedAlloc,

        pub fn new(alloc: Alloc, passed_alloc: Alloc.PassedAlloc) Self {
            return Self{
                .alloc = alloc,
                .passed = passed_alloc,
            };
        }

        fn alloc_internal(self: Self, bytes: usize, comptime MODE: ZC99AllocInternalMode, old: if (MODE == .REALLOC) []u8 else void) ?*anyopaque {
            if (math.maxInt(usize) - MAX_ALIGN_C < bytes) {
                if (comptime build.link_libc) {
                    std.c._errno().* = ENOMEM;
                }
                return null;
            }
            const bytes_plus_header = bytes + MAX_ALIGN_C;
            const ptr_or_null: ?[*]u8 = switch (comptime MODE) {
                .MALLOC, .CALLOC => self.alloc.alloc_raw_native(bytes_plus_header, MAX_ALIGN_C_POW_2, self.passed),
                .REALLOC => self.alloc.realloc_raw_native(old, old.len, bytes_plus_header, MAX_ALIGN_C_POW_2, self.passed),
            };
            if (ptr_or_null == null) {
                if (comptime build.link_libc) {
                    std.c._errno().* = ENOMEM;
                }

                return null;
            }
            const header: [*]CAllocationHeader = @ptrCast(@alignCast(ptr_or_null.?));
            header[0].total_size = bytes_plus_header;
            const ptr: [*]u8 = @ptrCast(header + 1);
            switch (comptime MODE) {
                .REALLOC, .MALLOC => {},
                .CALLOC => {
                    Utils.Mem.secure_memset(u8, ptr[0..bytes], 0);
                },
            }
            return @ptrCast(ptr);
        }
        inline fn get_size_and_total_ptr(mem: *anyopaque) struct { usize, [*]u8 } {
            const data_ptr: [*]u8 = @ptrCast(mem);
            const total_ptr: [*]u8 = data_ptr - MAX_ALIGN_C;
            const header: *CAllocationHeader = @ptrCast(@alignCast(total_ptr));
            return .{ header.total_size, total_ptr };
        }

        /// Returns a pointer to the new memory or `null` on error
        ///
        /// Pointers are always aligned to `MAX_ALIGN_C`, which is the align of the largest aligned C type for the build target
        ///
        /// The allocation will be `@sizeOf(CAllocationHeader)` bytes (`MAX_ALIGN_C` bytes) larger than requested, and the length of the allocation
        /// will be stored in the header. This allows O(1) retrieval of the length with no additional auxiliary tracker.
        pub inline fn malloc(self: Self, bytes: usize) ?*anyopaque {
            return self.alloc_internal(bytes, .MALLOC, {});
        }

        /// Returns a pointer to the new memory or `null` on error
        ///
        /// Memory is memset to all `0` values
        ///
        /// Pointers are always aligned to `MAX_ALIGN_C`, which is the align of the largest aligned C type for the build target
        ///
        /// The allocation will be `@sizeOf(CAllocationHeader)` bytes (`MAX_ALIGN_C` bytes) larger than requested, and the length of the allocation
        /// will be stored in the header. This allows O(1) retrieval of the length with no additional auxiliary tracker.
        pub inline fn calloc(self: Self, element_count: usize, element_size: usize) ?*anyopaque {
            const bytes: usize, const overflow: u1 = @mulWithOverflow(element_count, element_size);
            if (overflow == 1) {
                if (comptime build.link_libc) {
                    std.c._errno().* = ENOMEM;
                }
                return null;
            }
            return self.alloc_internal(bytes, .CALLOC, {});
        }

        /// Returns a pointer to the new memory or `null` on error
        ///
        /// Pointers are always aligned to `MAX_ALIGN_C`, which is the align of the largest aligned C type for the build target
        ///
        /// The allocation will be `@sizeOf(CAllocationHeader)` bytes (`MAX_ALIGN_C` bytes) larger than requested, and the length of the allocation
        /// will be stored in the header. This allows O(1) retrieval of the length with no additional auxiliary tracker.
        pub inline fn realloc(self: Self, mem: ?*anyopaque, new_bytes: usize) ?*anyopaque {
            if (mem == null) return self.alloc_internal(new_bytes, .MALLOC, {});
            const total_size, const total_ptr = get_size_and_total_ptr(mem.?);
            return self.alloc_internal(new_bytes, .REALLOC, total_ptr[0..total_size]);
        }

        /// Frees the memory unconditionally.
        pub inline fn free(self: Self, mem: ?*anyopaque) void {
            if (mem == null) return;
            const total_size, const total_ptr = get_size_and_total_ptr(mem.?);
            self.alloc.free_raw_native(total_ptr[0..total_size], MAX_ALIGN_C_POW_2, self.passed);
        }

        /// This is one option for providing an allocator to a C library,
        /// when the C library is the one being compiled and linking against the Zig library
        ///
        /// Requires comptime-known `ZigToC99AllocatorWrapper`, which cannot be changed at runtime
        pub fn ExportStaticFuncs(comptime alloc_wrapper: Self) type {
            return struct {
                pub export fn malloc(bytes: usize) callconv(.c) ?*anyopaque {
                    return alloc_wrapper.malloc(bytes);
                }
                pub export fn calloc(element_count: usize, element_size: usize) callconv(.c) ?*anyopaque {
                    return alloc_wrapper.calloc(element_count, element_size);
                }
                pub export fn realloc(mem: ?*anyopaque, new_bytes: usize) callconv(.c) ?*anyopaque {
                    return alloc_wrapper.realloc(mem, new_bytes);
                }
                pub export fn free(mem: ?*anyopaque) callconv(.c) void {
                    return alloc_wrapper.free(mem);
                }
            };
        }

        /// This is one option for providing an allocator to a C library,
        /// when the C library is the one being compiled and linking against the Zig library
        ///
        /// Requires comptime-known `ZigToC99AllocatorWrapper`, which cannot be changed at runtime
        pub fn ExportStaticFuncsPtr(comptime alloc_wrapper: *const Self) type {
            return struct {
                pub export fn malloc(bytes: usize) callconv(.c) ?*anyopaque {
                    return alloc_wrapper.*.malloc(bytes);
                }
                pub export fn calloc(element_count: usize, element_size: usize) callconv(.c) ?*anyopaque {
                    return alloc_wrapper.*.calloc(element_count, element_size);
                }
                pub export fn realloc(mem: ?*anyopaque, new_bytes: usize) callconv(.c) ?*anyopaque {
                    return alloc_wrapper.*.realloc(mem, new_bytes);
                }
                pub export fn free(mem: ?*anyopaque) callconv(.c) void {
                    return alloc_wrapper.*.free(mem);
                }
            };
        }

        /// This is one option for providing an allocator to a C library,
        /// when the Zig library is the one being compiled, and is linking/importing a C library
        ///
        /// Requires comptime-known `ZigToC99AllocatorWrapper`, which cannot be changed at runtime
        pub fn StaticFuncs(comptime alloc_wrapper: Self) type {
            return struct {
                pub fn malloc(bytes: usize) callconv(.c) ?*anyopaque {
                    return alloc_wrapper.malloc(bytes);
                }
                pub fn calloc(element_count: usize, element_size: usize) callconv(.c) ?*anyopaque {
                    return alloc_wrapper.calloc(element_count, element_size);
                }
                pub fn realloc(mem: ?*anyopaque, new_bytes: usize) callconv(.c) ?*anyopaque {
                    return alloc_wrapper.realloc(mem, new_bytes);
                }
                pub fn free(mem: ?*anyopaque) callconv(.c) void {
                    return alloc_wrapper.free(mem);
                }
            };
        }

        /// This is one option for providing an allocator to a C library,
        /// when the Zig library is the one being compiled, and is linking/importing a C library
        ///
        /// Requires comptime-known `ZigToC99AllocatorWrapper`, which cannot be changed at runtime
        pub fn StaticFuncsPtr(comptime alloc_wrapper: *const Self) type {
            return struct {
                pub fn malloc(bytes: usize) callconv(.c) ?*anyopaque {
                    return alloc_wrapper.*.malloc(bytes);
                }
                pub fn calloc(element_count: usize, element_size: usize) callconv(.c) ?*anyopaque {
                    return alloc_wrapper.*.calloc(element_count, element_size);
                }
                pub fn realloc(mem: ?*anyopaque, new_bytes: usize) callconv(.c) ?*anyopaque {
                    return alloc_wrapper.*.realloc(mem, new_bytes);
                }
                pub fn free(mem: ?*anyopaque) callconv(.c) void {
                    return alloc_wrapper.*.free(mem);
                }
            };
        }

        /// This is one option for providing an allocator to a C library,
        /// when the C library is the one being compiled and linking against the Zig library
        ///
        /// This is for memory callbacks that accept the user allocator structure as the first parameter
        pub fn ExportCallbacksUserdataFirst() type {
            return struct {
                pub export fn malloc(userdata: ?*anyopaque, bytes: usize) callconv(.c) ?*anyopaque {
                    const alloc_wrapper: *Self = @ptrCast(@alignCast(userdata.?));
                    return alloc_wrapper.malloc(bytes);
                }
                pub export fn calloc(userdata: ?*anyopaque, element_count: usize, element_size: usize) callconv(.c) ?*anyopaque {
                    const alloc_wrapper: *Self = @ptrCast(@alignCast(userdata.?));
                    return alloc_wrapper.calloc(element_count, element_size);
                }
                pub export fn realloc(userdata: ?*anyopaque, mem: ?*anyopaque, new_bytes: usize) callconv(.c) ?*anyopaque {
                    const alloc_wrapper: *Self = @ptrCast(@alignCast(userdata.?));
                    return alloc_wrapper.realloc(mem, new_bytes);
                }
                pub export fn free(userdata: ?*anyopaque, mem: ?*anyopaque) callconv(.c) void {
                    const alloc_wrapper: *Self = @ptrCast(@alignCast(userdata.?));
                    return alloc_wrapper.free(mem);
                }
            };
        }

        /// This is one option for providing an allocator to a C library,
        /// when the Zig library is the one being compiled, and is linking/importing a C library
        ///
        /// This is for memory callbacks that accept the user allocator structure as the first parameter
        pub fn CallbacksUserdataFirst() type {
            return struct {
                pub fn malloc(userdata: ?*anyopaque, bytes: usize) callconv(.c) ?*anyopaque {
                    const alloc_wrapper: *Self = @ptrCast(@alignCast(userdata.?));
                    return alloc_wrapper.malloc(bytes);
                }
                pub fn calloc(userdata: ?*anyopaque, element_count: usize, element_size: usize) callconv(.c) ?*anyopaque {
                    const alloc_wrapper: *Self = @ptrCast(@alignCast(userdata.?));
                    return alloc_wrapper.calloc(element_count, element_size);
                }
                pub fn realloc(userdata: ?*anyopaque, mem: ?*anyopaque, new_bytes: usize) callconv(.c) ?*anyopaque {
                    const alloc_wrapper: *Self = @ptrCast(@alignCast(userdata.?));
                    return alloc_wrapper.realloc(mem, new_bytes);
                }
                pub fn free(userdata: ?*anyopaque, mem: ?*anyopaque) callconv(.c) void {
                    const alloc_wrapper: *Self = @ptrCast(@alignCast(userdata.?));
                    return alloc_wrapper.free(mem);
                }
            };
        }

        /// This is one option for providing an allocator to a C library,
        /// when the C library is the one being compiled and linking against the Zig library
        ///
        /// This is for memory callbacks that accept the user allocator structure as the last parameter
        pub fn ExportCallbacksUserdataLast() type {
            return struct {
                pub export fn malloc(bytes: usize, userdata: ?*anyopaque) callconv(.c) ?*anyopaque {
                    const alloc_wrapper: *Self = @ptrCast(@alignCast(userdata.?));
                    return alloc_wrapper.malloc(bytes);
                }
                pub export fn calloc(element_count: usize, element_size: usize, userdata: ?*anyopaque) callconv(.c) ?*anyopaque {
                    const alloc_wrapper: *Self = @ptrCast(@alignCast(userdata.?));
                    return alloc_wrapper.calloc(element_count, element_size);
                }
                pub export fn realloc(mem: ?*anyopaque, new_bytes: usize, userdata: ?*anyopaque) callconv(.c) ?*anyopaque {
                    const alloc_wrapper: *Self = @ptrCast(@alignCast(userdata.?));
                    return alloc_wrapper.realloc(mem, new_bytes);
                }
                pub export fn free(mem: ?*anyopaque, userdata: ?*anyopaque) callconv(.c) void {
                    const alloc_wrapper: *Self = @ptrCast(@alignCast(userdata.?));
                    return alloc_wrapper.free(mem);
                }
            };
        }

        /// This is one option for providing an allocator to a C library,
        /// when the Zig library is the one being compiled, and is linking/importing a C library
        ///
        /// This is for memory callbacks that accept the user allocator structure as the last parameter
        pub fn CallbacksUserdataLast() type {
            return struct {
                pub fn malloc(bytes: usize, userdata: ?*anyopaque) callconv(.c) ?*anyopaque {
                    const alloc_wrapper: *Self = @ptrCast(@alignCast(userdata.?));
                    return alloc_wrapper.malloc(bytes);
                }
                pub fn calloc(element_count: usize, element_size: usize, userdata: ?*anyopaque) callconv(.c) ?*anyopaque {
                    const alloc_wrapper: *Self = @ptrCast(@alignCast(userdata.?));
                    return alloc_wrapper.calloc(element_count, element_size);
                }
                pub fn realloc(mem: ?*anyopaque, new_bytes: usize, userdata: ?*anyopaque) callconv(.c) ?*anyopaque {
                    const alloc_wrapper: *Self = @ptrCast(@alignCast(userdata.?));
                    return alloc_wrapper.realloc(mem, new_bytes);
                }
                pub fn free(mem: ?*anyopaque, userdata: ?*anyopaque) callconv(.c) void {
                    const alloc_wrapper: *Self = @ptrCast(@alignCast(userdata.?));
                    return alloc_wrapper.free(mem);
                }
            };
        }
    };
}
