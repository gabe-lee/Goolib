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
const ListSlice = Root.ListSlice;

const dummy_alloc = AllocatorModule.Dummy.allocator_panic_free_noop;
const assert_with_reason = Assert.assert_with_reason;
const assert_with_reason_debug_only = Assert.assert_with_reason_debug_only;
const assert_unreachable = Assert.assert_unreachable;
const assert_unreachable_err = Assert.assert_unreachable_err;
const num_cast = Cast.num_cast;

const DEBUG_VAL = Utils.DebugPrint.debug_val;

pub const Bitmap = @import("./FileFormat_Bitmap.zig");
pub const PNG = @import("./FileFormat_PNG.zig");

comptime {
    if (build.is_test) {
        _ = @import("./FileFormat_Bitmap.zig");
        _ = @import("./FileFormat_PNG.zig");
    }
}

pub const DataSourceKind = enum(u8) {
    FILE,
    BYTES_ALIGNED,
    BYTES_UNALIGNED,
};

// pub fn AlignedBytesConst(comptime ALIGN: comptime_int) type {
//     return struct {
//         data: []align(ALIGN) const u8,
//         cursor: usize = 0,
//     };
// }
// pub const BytesConst = struct {
//     data: []align(NATIVE_DATA_ALIGN) const u8,
//     cursor: usize = 0,
// };

// pub const FileReader

// pub const InputDataSource = union(DataSourceKind) {
//     FILE: File,
//     BYTES_ALIGNED: []align(NATIVE_DATA_ALIGN) const u8,
//     BYTES_UNALIGNED: []const u8,
// };
