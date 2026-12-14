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

pub const Dummy = @import("./Io_Dummy.zig");

// pub const IoSourceKind = enum {
//     NO_IO_USE,
//     PASSED_IO_INTERFACE,
//     CACHED_IO_INTERFACE,
//     STATIC_IO_INTERFACE_PTR,
// };

// pub const IoSource = union(IoSourceKind) {
//     NO_IO_USE: void,
//     PASSED_IO_INTERFACE: void,
//     CACHED_IO_INTERFACE: void,
//     STATIC_IO_INTERFACE_PTR: *const Io,

//     pub fn no_io() IoSource {
//         return IoSource{ .NO_IO_USE = {} };
//     }
//     pub fn passed_io_interface() IoSource {
//         return IoSource{ .PASSED_IO_INTERFACE = {} };
//     }
//     pub fn cached_io_interface() IoSource {
//         return IoSource{ .CACHED_IO_INTERFACE = {} };
//     }
//     pub fn static_io_interface_ptr(comptime ptr: *const Io) IoSource {
//         return IoSource{ .STATIC_IO_INTERFACE_PTR = ptr };
//     }

//     pub fn CachedToPassed(comptime self: IoSource) IoSource {
//         return switch (comptime self) {
//             .NO_IO_USE,
//             .PASSED_IO_INTERFACE,
//             .STATIC_IO_INTERFACE_PTR,
//             => self,
//             .CACHED_IO_INTERFACE => IoSource.passed_io_interface(),
//         };
//     }

//     pub fn STATIC_TYPE(comptime self: IoSource) type {
//         return switch (comptime self) {
//             .NO_IO_USE => void,
//             .PASSED_IO_INTERFACE => void,
//             .CACHED_IO_INTERFACE => void,
//             .STATIC_IO_INTERFACE_PTR => *const Io,
//         };
//     }
//     pub fn STATIC_TYPE_INIT(comptime self: IoSource) self.STATIC_TYPE() {
//         return switch (comptime self) {
//             .NO_IO_USE => {},
//             .PASSED_IO_INTERFACE => {},
//             .CACHED_IO_INTERFACE => {},
//             .STATIC_IO_INTERFACE_PTR => |PTR| PTR,
//         };
//     }
//     pub fn CACHED_TYPE(comptime self: IoSource) type {
//         return switch (comptime self) {
//             .NO_IO_USE => void,
//             .PASSED_IO_INTERFACE => void,
//             .CACHED_IO_INTERFACE => Io,
//             .STATIC_IO_INTERFACE_PTR => void,
//         };
//     }
//     pub fn CACHED_TYPE_INIT(comptime self: IoSource) self.CACHED_TYPE() {
//         return switch (comptime self) {
//             .NO_IO_USE => {},
//             .PASSED_IO_INTERFACE => {},
//             .CACHED_IO_INTERFACE => Dummy.io_undefined,
//             .STATIC_IO_INTERFACE_PTR => {},
//         };
//     }
//     pub fn INIT_TYPE(comptime self: IoSource) type {
//         return switch (comptime self) {
//             .NO_IO_USE => void,
//             .PASSED_IO_INTERFACE => Io,
//             .CACHED_IO_INTERFACE => Io,
//             .STATIC_IO_INTERFACE_PTR => void,
//         };
//     }
//     pub fn INIT_TYPE_NIL(comptime self: IoSource) self.INIT_TYPE() {
//         return switch (comptime self) {
//             .NO_IO_USE => {},
//             .PASSED_IO_INTERFACE => Dummy.io_undefined,
//             .CACHED_IO_INTERFACE => Dummy.io_undefined,
//             .STATIC_IO_INTERFACE_PTR => {},
//         };
//     }
//     pub fn PASSED_TYPE(comptime self: IoSource) type {
//         return switch (comptime self) {
//             .NO_IO_USE => void,
//             .PASSED_IO_INTERFACE => Io,
//             .CACHED_IO_INTERFACE => void,
//             .STATIC_IO_INTERFACE_PTR => void,
//         };
//     }
//     pub fn PASSED_TYPE_NIL(comptime self: IoSource) self.PASSED_TYPE() {
//         return switch (comptime self) {
//             .NO_IO_USE => {},
//             .PASSED_IO_INTERFACE => Dummy.io_undefined,
//             .CACHED_IO_INTERFACE => {},
//             .STATIC_IO_INTERFACE_PTR => {},
//         };
//     }
//     pub fn USE_CACHED(comptime self: IoSource) bool {
//         return self == .CACHED_IO_INTERFACE;
//     }
//     pub fn USE_STATIC(comptime self: IoSource) bool {
//         return self == .STATIC_IO_INTERFACE_PTR;
//     }
//     pub fn USE_PASSED(comptime self: IoSource) bool {
//         return self == .PASSED_IO_INTERFACE;
//     }
// };

// pub fn IoAdapter(comptime SOURCE: IoSource) type {
//     return struct {
//         const Self = @This();

//         const STATIC: SOURCE.STATIC_TYPE() = SOURCE.STATIC_TYPE_INIT();
//         cached: SOURCE.CACHED_TYPE() = SOURCE.CACHED_TYPE_INIT(),

//         pub const StaticIo = SOURCE.STATIC_TYPE();
//         pub const CachedIo = SOURCE.CACHED_TYPE();
//         pub const PassedIo = SOURCE.PASSED_TYPE();
//         pub const InitIo = SOURCE.INIT_TYPE();

//         pub inline fn io_adapter(cached: CachedIo) Self {
//             return Self{ .cached = cached };
//         }

//         pub inline fn io(self: Self, passed: PassedIo) Io {
//             return switch (comptime SOURCE) {
//                 .NO_IO_USE => Dummy.io_undefined,
//                 .CACHED_IO_INTERFACE => self.cached,
//                 .PASSED_IO_INTERFACE => passed,
//                 .STATIC_IO_INTERFACE_PTR => STATIC.*,
//             };
//         }

//         pub inline fn init_to_cached(init: InitIo) CachedIo {
//             switch (comptime SOURCE) {
//                 .CACHED_IO_INTERFACE => return init,
//                 else => return {},
//             }
//         }
//         pub inline fn init_to_passed(init: InitIo) PassedIo {
//             switch (comptime SOURCE) {
//                 .PASSED_IO_INTERFACE => return init,
//                 else => return {},
//             }
//         }

//         pub inline fn io_adapter_from_init(init: InitIo) Self {
//             Self{ .cached = init_to_cached(init) };
//         }

//         pub inline fn io_adapter_and_passed_from_init(init: InitIo) struct { Self, PassedIo } {
//             return .{
//                 Self{ .cached = init_to_cached(init) },
//                 init_to_passed(init),
//             };
//         }

//         pub inline fn io_from_init(init: InitIo) Io {
//             const self, const passed = io_adapter_and_passed_from_init(init);
//             return self.io(passed);
//         }
//     };
// }

// pub fn IoAdapterNoIo() type {
//     return IoAdapter(.no_io());
// }
// pub fn IoAdapterCached() type {
//     return IoAdapter(.cached_io_interface());
// }
// pub fn IoAdapterPassed() type {
//     return IoAdapter(.passed_io_interface());
// }
// pub fn IoAdapterStaticPtr(comptime ptr: *const Io) type {
//     return IoAdapter(.static_io_interface_ptr(ptr));
// }

// pub inline fn io_adapter_no_io() IoAdapterNoIo() {
//     return IoAdapterNoIo(){};
// }

// pub inline fn io_adapter_cached(cached: Io) IoAdapterCached() {
//     return IoAdapterCached().io_adapter(cached);
// }

// pub inline fn io_adapter_passed() IoAdapterPassed() {
//     return IoAdapterPassed().io_adapter({});
// }

// pub inline fn io_adapter_static_ptr(comptime ptr: *const Io) IoAdapterStaticPtr(ptr) {
//     return IoAdapterStaticPtr(ptr).io_adapter({});
// }

// pub const IoProvider = fn () Io;
