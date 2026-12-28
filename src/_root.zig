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
const CONFIG_STRUCT = @import("config");
pub const CONFIG = CONFIG_STRUCT.OPTS;

pub const VERSION = "0.9.0";
pub const NAME = "Goolib";

const Empty = CommonTypes.Empty;

pub const AABB2 = @import("./AABB2.zig");
pub const Allocator = @import("./Allocator.zig");
pub const ANSI = @import("./ANSI.zig");
pub const Assert = @import("./Assert.zig");
pub const Bezier = @import("./Bezier.zig");
pub const Box2D = if (CONFIG.INCLUDE_BOX2D) @import("./Physics_Box2D.zig") else Empty;
pub const Cast = @import("./Cast.zig");
pub const Color = @import("./Color.zig");
pub const CommonTypes = @import("./CommonTypes.zig");
pub const Compression = @import("./Compression.zig");
pub const DataGrid = @import("./DataGrid.zig");
pub const Enums = @import("./Enums.zig");
pub const EnumMap = @import("./EnumMap.zig");
pub const FileFormat = @import("./FileFormat.zig");
pub const Flags = @import("./Flags.zig");
pub const FrameTimingManager = @import("./FrameTimingManager.zig");
pub const Fuzz = @import("./Fuzz.zig");
pub const SerialUnion = @import("./SerialUnion.zig");
pub const HashMap = @import("./HashMap.zig");
pub const IdPool = @import("./IdPool.zig");
pub const ImageUtils = @import("./ImageUtils.zig");
pub const Io = @import("./Io.zig");
pub const KeyedMutex = @import("./KeyedMutex.zig");
pub const Layout = @import("./Layout.zig");
pub const ListSlice = @import("./ListSlice.zig");
pub const Math = @import("./Math.zig");
pub const Matrix = @import("./Matrix.zig");
pub const Measurement = @import("./Measurement.zig");
pub const MSDF_Generator_Bezier = @import("./MSDF_Generator_Bezier.zig");
pub const Observer = @import("./Observer.zig");
pub const ParametricStateSystem = @import("./ParametricStateSystem.zig");
pub const Physics = @import("./Physics.zig");

pub const Pointer = @import("./Pointer.zig");
pub const Pool = @import("./Pool.zig");
pub const QuickWriter = @import("./QuickWriter.zig");
pub const Rand = @import("./Rand.zig");
pub const Reader = @import("./Reader.zig");
pub const Rect2 = @import("./Rect2.zig");
pub const RectPacker = @import("./RectPacker.zig");
pub const SDL3 = if (CONFIG.INCLUDE_SDL) @import("./SDL3.zig") else Empty;
pub const Serializer = @import("./Serializer.zig");
pub const Shape = @import("./Shape.zig");
pub const SweepPruneList = @import("./SweepPruneList.zig");
pub const Testing = @import("./Testing.zig");
pub const Text = @import("./Text.zig");
pub const Threading = @import("./Threading.zig");
pub const Time = @import("./Time.zig");
pub const Types = @import("./Types.zig");
pub const Utils = @import("./Utils.zig");
pub const Vec2 = @import("./Vec2.zig");
pub const Vec3 = @import("./Vec3.zig");
pub const Vec4 = @import("./Vec4.zig");

comptime {
    if (build.is_test) {
        _ = @import("./AABB2.zig");
        _ = @import("./Allocator.zig");
        _ = @import("./ANSI.zig");
        _ = @import("./Assert.zig");
        _ = if (CONFIG.INCLUDE_BOX2D) @import("./Physics_Box2D.zig") else Empty;
        _ = @import("./Cast.zig");
        _ = @import("./Color.zig");
        _ = @import("./CommonTypes.zig");
        _ = @import("./Compression.zig");
        _ = @import("./DataGrid.zig");
        _ = @import("./Enums.zig");
        _ = @import("./EnumMap.zig");
        _ = @import("./FileFormat.zig");
        _ = @import("./Flags.zig");
        _ = @import("./FrameTimingManager.zig");
        _ = @import("./Fuzz.zig");
        _ = @import("./SerialUnion.zig");
        _ = @import("./HashMap.zig");
        _ = @import("./IdPool.zig");
        _ = @import("./ImageUtils.zig");
        _ = @import("./Layout.zig");
        _ = @import("./ListSlice.zig");
        _ = @import("./Math.zig");
        _ = @import("./Matrix.zig");
        _ = @import("./Measurement.zig");
        _ = @import("./MSDF_Generator_Bezier.zig");
        _ = @import("./Observer.zig");
        _ = @import("./ParametricStateSystem.zig");
        _ = @import("./Physics.zig");
        _ = @import("./Pointer.zig");
        _ = @import("./Pool.zig");
        _ = @import("./QuickWriter.zig");
        _ = @import("./Rand.zig");
        _ = @import("./Reader.zig");
        _ = @import("./Rect2.zig");
        _ = @import("./RectPacker.zig");
        _ = if (CONFIG.INCLUDE_SDL) @import("./SDL3.zig") else Empty;
        _ = @import("./Serializer.zig");
        _ = @import("./Shape.zig");
        _ = @import("./SweepPruneList.zig");
        _ = @import("./Testing.zig");
        _ = @import("./Text.zig");
        _ = @import("./Threading.zig");
        _ = @import("./Time.zig");
        _ = @import("./Types.zig");
        _ = @import("./Utils.zig");
        _ = @import("./Vec2.zig");
        _ = @import("./Vec3.zig");
        _ = @import("./Vec4.zig");
    }
}
