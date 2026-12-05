//! Zig bindings for the Box2D public interface.
//!
//! The raw translated header is available as `C` for escape-hatch use.  The
//! public surface follows the rest of Goolib: PascalCase types, snake_case
//! methods, enums for C constants, Zig slices for contiguous arrays, and
//! conversions between wrapper types and their C ABI counterparts.
//!
//! ### License: Zlib
//! ### Dependency Licenses:
//! - Box2D: (MIT) https://github.com/erincatto/box2d/blob/main/LICENSE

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
const math = std.math;

/// Goolib imports
const Root = @import("./_root.zig");
const CONFIG = Root.CONFIG;
const Cast = Root.Cast;
const Common = Root.CommonTypes;
const Test = Root.Testing;
const AllocatorModule = Root.Allocator;

const dummy_alloc = AllocatorModule.Dummy.allocator_panic_free_noop;
const num_cast = Cast.num_cast;

comptime {
    if (build.is_test) {
        _ = @import("./Physics_Box2D_Tests.zig");
    }
}

/// The Box2D license:
///
/// MIT License
///
/// Copyright (c) 2026 Erin Catto
///
/// Permission is hereby granted, free of charge, to any person obtaining a copy
/// of this software and associated documentation files (the "Software"), to deal
/// in the Software without restriction, including without limitation the rights
/// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
/// copies of the Software, and to permit persons to whom the Software is
/// furnished to do so, subject to the following conditions:
///
/// The above copyright notice and this permission notice shall be included in all
/// copies or substantial portions of the Software.
///
/// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
/// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
/// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
/// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
/// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
/// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
/// SOFTWARE.
pub const C = @import("box2d");

const c_non_opaque_conversions = Cast.c_non_opaque_conversions;
const c_enum_conversions = Cast.c_enum_conversions;

fn c_opaque_conversions(comptime ZIG_TYPE: type, comptime C_TYPE: type) type {
    const Opaque = Cast.c_opaque_conversions(ZIG_TYPE, C_TYPE);
    return struct {
        pub const to_c = Opaque.to_c_ptr;
        pub const from_c = Opaque.from_c_ptr;
        pub const to_c_ptr = Opaque.to_c_ptr;
        pub const to_c_ptr_const = Opaque.to_c_ptr_const;
        pub const from_c_ptr = Opaque.from_c_ptr;
        pub const from_c_ptr_const = Opaque.from_c_ptr_const;
    };
}

// -----------------------------------------------------------------------------
// Primitive and math types
// -----------------------------------------------------------------------------

/// Box2D works in single precision by default.  The library's `Vec2` type has
/// the exact same memory layout and all the expected vector helpers.
pub const Vec2 = Root.Vec2.define_vec2_type(f32);

pub const Vec2Utils = struct {
    pub const to_c = c_non_opaque_conversions(Vec2, C.b2Vec2).to_c;
    pub const from_c = c_non_opaque_conversions(Vec2, C.b2Vec2).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Vec2, C.b2Vec2).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Vec2, C.b2Vec2).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Vec2, C.b2Vec2).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Vec2, C.b2Vec2).from_c_ptr_const;
};

pub const CosSin = extern struct {
    cosine: f32 = 0,
    sine: f32 = 0,

    pub const to_c = c_non_opaque_conversions(CosSin, C.b2CosSin).to_c;
    pub const from_c = c_non_opaque_conversions(CosSin, C.b2CosSin).from_c;
};

pub const Rot = extern struct {
    c: f32 = 1,
    s: f32 = 0,

    pub const to_c = c_non_opaque_conversions(Rot, C.b2Rot).to_c;
    pub const from_c = c_non_opaque_conversions(Rot, C.b2Rot).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Rot, C.b2Rot).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Rot, C.b2Rot).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Rot, C.b2Rot).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Rot, C.b2Rot).from_c_ptr_const;

    pub const IDENTITY = Rot{ .c = 1, .s = 0 };

    pub fn identity() Rot {
        return IDENTITY;
    }

    pub fn from_angle(radians: f32) Rot {
        return Rot{ .c = @cos(radians), .s = @sin(radians) };
    }

    pub fn from_cos_sin(cosine: f32, sine: f32) Rot {
        return Rot{ .c = cosine, .s = sine };
    }

    pub fn angle(self: Rot) f32 {
        return std.math.atan2(self.s, self.c);
    }

    pub fn x_axis(self: Rot) Vec2 {
        return .{ .x = self.c, .y = self.s };
    }

    pub fn y_axis(self: Rot) Vec2 {
        return .{ .x = -self.s, .y = self.c };
    }

    pub fn rotate(self: Rot, vector: Vec2) Vec2 {
        return .{
            .x = self.c * vector.x - self.s * vector.y,
            .y = self.s * vector.x + self.c * vector.y,
        };
    }

    pub fn inverse_rotate(self: Rot, vector: Vec2) Vec2 {
        return .{
            .x = self.c * vector.x + self.s * vector.y,
            .y = -self.s * vector.x + self.c * vector.y,
        };
    }

    pub fn normalized(self: Rot) Rot {
        return Rot.from_c(C.b2NormalizeRot(self.to_c()));
    }

    pub fn inverted(self: Rot) Rot {
        return Rot.from_c(C.b2InvertRot(self.to_c()));
    }
};

pub const Transform = extern struct {
    p: Vec2 = .{},
    q: Rot = Rot.IDENTITY,

    pub const to_c = c_non_opaque_conversions(Transform, C.b2Transform).to_c;
    pub const from_c = c_non_opaque_conversions(Transform, C.b2Transform).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Transform, C.b2Transform).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Transform, C.b2Transform).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Transform, C.b2Transform).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Transform, C.b2Transform).from_c_ptr_const;

    pub const IDENTITY = Transform{};

    pub fn new(position: Vec2, rotation: Rot) Transform {
        return .{ .p = position, .q = rotation };
    }

    pub fn transform_point(self: Transform, point: Vec2) Vec2 {
        return Vec2{
            .x = self.q.c * point.x - self.q.s * point.y + self.p.x,
            .y = self.q.s * point.x + self.q.c * point.y + self.p.y,
        };
    }

    pub fn inverse_transform_point(self: Transform, point: Vec2) Vec2 {
        const px = point.x - self.p.x;
        const py = point.y - self.p.y;
        return .{
            .x = self.q.c * px + self.q.s * py,
            .y = -self.q.s * px + self.q.c * py,
        };
    }
};

pub const WorldTransform = Transform;
pub const Pos = Vec2;

pub const Mat22 = extern struct {
    cx: Vec2 = .{},
    cy: Vec2 = .{},

    pub const to_c = c_non_opaque_conversions(Mat22, C.b2Mat22).to_c;
    pub const from_c = c_non_opaque_conversions(Mat22, C.b2Mat22).from_c;
};

/// Box2D stores an AABB as lower/upper corners, so the wrapper keeps that
/// layout.  `to_aabb2`/`from_aabb2` convert to the general library AABB.
pub const AABB = extern struct {
    lower_bound: Vec2 = .{},
    upper_bound: Vec2 = .{},

    pub const to_c = c_non_opaque_conversions(AABB, C.b2AABB).to_c;
    pub const from_c = c_non_opaque_conversions(AABB, C.b2AABB).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(AABB, C.b2AABB).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(AABB, C.b2AABB).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(AABB, C.b2AABB).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(AABB, C.b2AABB).from_c_ptr_const;

    pub const AABB2 = Root.AABB2.define_aabb2_type(f32);

    pub fn new(lower_bound: Vec2, upper_bound: Vec2) AABB {
        return .{ .lower_bound = lower_bound, .upper_bound = upper_bound };
    }

    pub fn to_aabb2(self: AABB) AABB2 {
        return .{
            .x_min = self.lower_bound.x,
            .x_max = self.upper_bound.x,
            .y_min = self.lower_bound.y,
            .y_max = self.upper_bound.y,
        };
    }

    pub fn from_aabb2(value: AABB2) AABB {
        return .{
            .lower_bound = .{ .x = value.x_min, .y = value.y_min },
            .upper_bound = .{ .x = value.x_max, .y = value.y_max },
        };
    }

    pub fn contains(self: AABB, point: Vec2) bool {
        return point.x >= self.lower_bound.x and point.x <= self.upper_bound.x and
            point.y >= self.lower_bound.y and point.y <= self.upper_bound.y;
    }
};

pub const Plane = extern struct {
    normal: Vec2 = .{},
    offset: f32 = 0,

    pub const to_c = c_non_opaque_conversions(Plane, C.b2Plane).to_c;
    pub const from_c = c_non_opaque_conversions(Plane, C.b2Plane).from_c;
};

pub const MassData = extern struct {
    mass: f32 = 0,
    center: Vec2 = .{},
    rotational_inertia: f32 = 0,

    pub const to_c = c_non_opaque_conversions(MassData, C.b2MassData).to_c;
    pub const from_c = c_non_opaque_conversions(MassData, C.b2MassData).from_c;
};

pub const Circle = extern struct {
    center: Vec2 = .{},
    radius: f32 = 0,

    pub const to_c = c_non_opaque_conversions(Circle, C.b2Circle).to_c;
    pub const from_c = c_non_opaque_conversions(Circle, C.b2Circle).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Circle, C.b2Circle).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Circle, C.b2Circle).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Circle, C.b2Circle).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Circle, C.b2Circle).from_c_ptr_const;

    pub fn new(center: Vec2, radius: f32) Circle {
        return .{ .center = center, .radius = radius };
    }
};

pub const Capsule = extern struct {
    center1: Vec2 = .{},
    center2: Vec2 = .{},
    radius: f32 = 0,

    pub const to_c = c_non_opaque_conversions(Capsule, C.b2Capsule).to_c;
    pub const from_c = c_non_opaque_conversions(Capsule, C.b2Capsule).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Capsule, C.b2Capsule).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Capsule, C.b2Capsule).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Capsule, C.b2Capsule).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Capsule, C.b2Capsule).from_c_ptr_const;
};

pub const Segment = extern struct {
    point1: Vec2 = .{},
    point2: Vec2 = .{},

    pub const to_c = c_non_opaque_conversions(Segment, C.b2Segment).to_c;
    pub const from_c = c_non_opaque_conversions(Segment, C.b2Segment).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Segment, C.b2Segment).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Segment, C.b2Segment).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Segment, C.b2Segment).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Segment, C.b2Segment).from_c_ptr_const;
};

pub const Polygon = extern struct {
    vertices: [8]Vec2 = std.mem.zeroes([8]Vec2),
    normals: [8]Vec2 = std.mem.zeroes([8]Vec2),
    centroid: Vec2 = .{},
    radius: f32 = 0,
    count: c_int = 0,

    pub const to_c = c_non_opaque_conversions(Polygon, C.b2Polygon).to_c;
    pub const from_c = c_non_opaque_conversions(Polygon, C.b2Polygon).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Polygon, C.b2Polygon).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Polygon, C.b2Polygon).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Polygon, C.b2Polygon).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(Polygon, C.b2Polygon).from_c_ptr_const;
};

pub const Hull = extern struct {
    points: [8]Vec2 = std.mem.zeroes([8]Vec2),
    count: c_int = 0,

    pub const to_c = c_non_opaque_conversions(Hull, C.b2Hull).to_c;
    pub const from_c = c_non_opaque_conversions(Hull, C.b2Hull).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Hull, C.b2Hull).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Hull, C.b2Hull).to_c_ptr_const;
};

pub const ShapeProxy = extern struct {
    points: [8]Vec2 = std.mem.zeroes([8]Vec2),
    count: c_int = 0,
    radius: f32 = 0,

    pub const to_c = c_non_opaque_conversions(ShapeProxy, C.b2ShapeProxy).to_c;
    pub const from_c = c_non_opaque_conversions(ShapeProxy, C.b2ShapeProxy).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ShapeProxy, C.b2ShapeProxy).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ShapeProxy, C.b2ShapeProxy).to_c_ptr_const;
};

pub const RayCastInput = extern struct {
    origin: Vec2 = .{},
    translation: Vec2 = .{},
    max_fraction: f32 = 0,

    pub const to_c = c_non_opaque_conversions(RayCastInput, C.b2RayCastInput).to_c;
    pub const from_c = c_non_opaque_conversions(RayCastInput, C.b2RayCastInput).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(RayCastInput, C.b2RayCastInput).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(RayCastInput, C.b2RayCastInput).to_c_ptr_const;
};

pub const ShapeCastInput = extern struct {
    proxy: ShapeProxy = .{},
    translation: Vec2 = .{},
    max_fraction: f32 = 0,
    can_encroach: bool = false,

    pub const to_c = c_non_opaque_conversions(ShapeCastInput, C.b2ShapeCastInput).to_c;
    pub const from_c = c_non_opaque_conversions(ShapeCastInput, C.b2ShapeCastInput).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ShapeCastInput, C.b2ShapeCastInput).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ShapeCastInput, C.b2ShapeCastInput).to_c_ptr_const;
};

pub const CastOutput = extern struct {
    normal: Vec2 = .{},
    point: Vec2 = .{},
    fraction: f32 = 0,
    iterations: c_int = 0,
    hit: bool = false,

    pub const to_c = c_non_opaque_conversions(CastOutput, C.b2CastOutput).to_c;
    pub const from_c = c_non_opaque_conversions(CastOutput, C.b2CastOutput).from_c;
};

pub const WorldCastOutput = CastOutput;

pub const RayResult = extern struct {
    shape_id: ShapeId = .{},
    point: Vec2 = .{},
    normal: Vec2 = .{},
    fraction: f32 = 0,
    node_visits: c_int = 0,
    leaf_visits: c_int = 0,
    hit: bool = false,

    pub const to_c = c_non_opaque_conversions(RayResult, C.b2RayResult).to_c;
    pub const from_c = c_non_opaque_conversions(RayResult, C.b2RayResult).from_c;
};

pub const SegmentDistanceResult = extern struct {
    closest1: Vec2 = .{},
    closest2: Vec2 = .{},
    fraction1: f32 = 0,
    fraction2: f32 = 0,
    distance_squared: f32 = 0,

    pub const to_c = c_non_opaque_conversions(SegmentDistanceResult, C.b2SegmentDistanceResult).to_c;
    pub const from_c = c_non_opaque_conversions(SegmentDistanceResult, C.b2SegmentDistanceResult).from_c;
};

pub const TreeStats = extern struct {
    node_visits: c_int = 0,
    leaf_visits: c_int = 0,

    pub const to_c = c_non_opaque_conversions(TreeStats, C.b2TreeStats).to_c;
    pub const from_c = c_non_opaque_conversions(TreeStats, C.b2TreeStats).from_c;
};

pub const ChainStatus = enum(c_uint) {
    SUCCESS = C.b2_chainStatusSuccess,
    CORNER_TOUCH = C.b2_chainStatusCornerTouch,
    OVERLAP = C.b2_chainStatusOverlap,
    _,

    pub const to_c = c_enum_conversions(ChainStatus, C.b2ChainStatus).to_c;
    pub const from_c = c_enum_conversions(ChainStatus, C.b2ChainStatus).from_c;
};

pub const ToiState = enum(c_uint) {
    UNKNOWN = C.b2_toiStateUnknown,
    FAILED = C.b2_toiStateFailed,
    OVERLAPPED = C.b2_toiStateOverlapped,
    HIT = C.b2_toiStateHit,
    SEPARATED = C.b2_toiStateSeparated,
    _,

    pub const to_c = c_enum_conversions(ToiState, C.b2TOIState).to_c;
    pub const from_c = c_enum_conversions(ToiState, C.b2TOIState).from_c;
};

pub const TaskType = enum(c_uint) {
    PAIRS = C.b2_taskPairs,
    COLLIDE = C.b2_taskCollide,
    TREE_REBUILD = C.b2_taskTreeRebuild,
    ISLAND_SPLIT = C.b2_taskIslandSplit,
    SOLVER = C.b2_taskSolver,
    FINALIZE = C.b2_taskFinalize,
    CONTINUOUS = C.b2_taskContinuous,
    SENSORS = C.b2_taskSensors,
    _,

    pub const to_c = c_enum_conversions(TaskType, C.b2TaskType).to_c;
    pub const from_c = c_enum_conversions(TaskType, C.b2TaskType).from_c;
};

pub const ReplayQueryType = enum(c_uint) {
    OVERLAP_AABB = C.b2_replayQueryOverlapAABB,
    OVERLAP_SHAPE = C.b2_replayQueryOverlapShape,
    CAST_RAY = C.b2_replayQueryCastRay,
    CAST_SHAPE = C.b2_replayQueryCastShape,
    COLLIDE_MOVER = C.b2_replayQueryCollideMover,
    CAST_RAY_CLOSEST = C.b2_replayQueryCastRayClosest,
    CAST_MOVER = C.b2_replayQueryCastMover,
    _,

    pub const to_c = c_enum_conversions(ReplayQueryType, C.b2ReplayQueryType).to_c;
    pub const from_c = c_enum_conversions(ReplayQueryType, C.b2ReplayQueryType).from_c;
};

pub const SimplexCache = extern struct {
    count: u16 = 0,
    index_a: [3]u8 = .{ 0, 0, 0 },
    index_b: [3]u8 = .{ 0, 0, 0 },

    pub const to_c = c_non_opaque_conversions(SimplexCache, C.b2SimplexCache).to_c;
    pub const from_c = c_non_opaque_conversions(SimplexCache, C.b2SimplexCache).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(SimplexCache, C.b2SimplexCache).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(SimplexCache, C.b2SimplexCache).from_c_ptr;
};

pub const SimplexVertex = extern struct {
    w_a: Vec2 = .{},
    w_b: Vec2 = .{},
    w: Vec2 = .{},
    a: f32 = 0,
    index_a: c_int = 0,
    index_b: c_int = 0,

    pub const to_c = c_non_opaque_conversions(SimplexVertex, C.b2SimplexVertex).to_c;
    pub const from_c = c_non_opaque_conversions(SimplexVertex, C.b2SimplexVertex).from_c;
};

pub const Simplex = extern struct {
    v1: SimplexVertex = .{},
    v2: SimplexVertex = .{},
    v3: SimplexVertex = .{},
    count: c_int = 0,

    pub const to_c = c_non_opaque_conversions(Simplex, C.b2Simplex).to_c;
    pub const from_c = c_non_opaque_conversions(Simplex, C.b2Simplex).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Simplex, C.b2Simplex).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Simplex, C.b2Simplex).from_c_ptr;
};

pub const ShapeCastPairInput = extern struct {
    proxy_a: ShapeProxy = .{},
    proxy_b: ShapeProxy = .{},
    transform: Transform = Transform.IDENTITY,
    translation_b: Vec2 = .{},
    max_fraction: f32 = 0,
    can_encroach: bool = false,

    pub const to_c = c_non_opaque_conversions(ShapeCastPairInput, C.b2ShapeCastPairInput).to_c;
    pub const from_c = c_non_opaque_conversions(ShapeCastPairInput, C.b2ShapeCastPairInput).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ShapeCastPairInput, C.b2ShapeCastPairInput).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ShapeCastPairInput, C.b2ShapeCastPairInput).to_c_ptr_const;
};

pub const Sweep = extern struct {
    local_center: Vec2 = .{},
    c1: Vec2 = .{},
    c2: Vec2 = .{},
    q1: Rot = Rot.IDENTITY,
    q2: Rot = Rot.IDENTITY,

    pub const to_c = c_non_opaque_conversions(Sweep, C.b2Sweep).to_c;
    pub const from_c = c_non_opaque_conversions(Sweep, C.b2Sweep).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Sweep, C.b2Sweep).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(Sweep, C.b2Sweep).to_c_ptr_const;
};

pub const ToiInput = extern struct {
    proxy_a: ShapeProxy = .{},
    proxy_b: ShapeProxy = .{},
    sweep_a: Sweep = .{},
    sweep_b: Sweep = .{},
    max_fraction: f32 = 0,

    pub const to_c = c_non_opaque_conversions(ToiInput, C.b2TOIInput).to_c;
    pub const from_c = c_non_opaque_conversions(ToiInput, C.b2TOIInput).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ToiInput, C.b2TOIInput).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ToiInput, C.b2TOIInput).to_c_ptr_const;
};

pub const ToiOutput = extern struct {
    state: ToiState = .UNKNOWN,
    point: Vec2 = .{},
    normal: Vec2 = .{},
    fraction: f32 = 0,

    pub const to_c = c_non_opaque_conversions(ToiOutput, C.b2TOIOutput).to_c;
    pub const from_c = c_non_opaque_conversions(ToiOutput, C.b2TOIOutput).from_c;
};

pub const LocalManifoldPoint = extern struct {
    point: Vec2 = .{},
    separation: f32 = 0,
    id: u16 = 0,

    pub const to_c = c_non_opaque_conversions(LocalManifoldPoint, C.b2LocalManifoldPoint).to_c;
    pub const from_c = c_non_opaque_conversions(LocalManifoldPoint, C.b2LocalManifoldPoint).from_c;
};

pub const LocalManifold = extern struct {
    normal: Vec2 = .{},
    points: [2]LocalManifoldPoint = .{ .{}, .{} },
    point_count: c_int = 0,

    pub const to_c = c_non_opaque_conversions(LocalManifold, C.b2LocalManifold).to_c;
    pub const from_c = c_non_opaque_conversions(LocalManifold, C.b2LocalManifold).from_c;
};

pub const BoxCastInput = extern struct {
    box: AABB = .{},
    translation: Vec2 = .{},
    max_fraction: f32 = 0,

    pub const to_c = c_non_opaque_conversions(BoxCastInput, C.b2BoxCastInput).to_c;
    pub const from_c = c_non_opaque_conversions(BoxCastInput, C.b2BoxCastInput).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(BoxCastInput, C.b2BoxCastInput).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(BoxCastInput, C.b2BoxCastInput).to_c_ptr_const;
};

pub const PlaneResult = extern struct {
    plane: Plane = .{},
    point: Vec2 = .{},
    hit: bool = false,

    pub const to_c = c_non_opaque_conversions(PlaneResult, C.b2PlaneResult).to_c;
    pub const from_c = c_non_opaque_conversions(PlaneResult, C.b2PlaneResult).from_c;
};

pub const CollisionPlane = extern struct {
    plane: Plane = .{},
    push_limit: f32 = 0,
    push: f32 = 0,
    clip_velocity: bool = false,

    pub const to_c = c_non_opaque_conversions(CollisionPlane, C.b2CollisionPlane).to_c;
    pub const from_c = c_non_opaque_conversions(CollisionPlane, C.b2CollisionPlane).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(CollisionPlane, C.b2CollisionPlane).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(CollisionPlane, C.b2CollisionPlane).from_c_ptr;
};

pub const PlaneSolverResult = extern struct {
    delta: Vec2 = .{},
    iteration_count: c_int = 0,

    pub const to_c = c_non_opaque_conversions(PlaneSolverResult, C.b2PlaneSolverResult).to_c;
    pub const from_c = c_non_opaque_conversions(PlaneSolverResult, C.b2PlaneSolverResult).from_c;
};

pub const Task = extern struct {
    function: ?*const C.b2TaskCallbackFcn = null,
    context: ?*anyopaque = null,
    task_type: TaskType = .PAIRS,
    deferred: bool = false,

    pub const to_c = c_non_opaque_conversions(Task, C.b2Task).to_c;
    pub const from_c = c_non_opaque_conversions(Task, C.b2Task).from_c;
};

pub const TaskBatch = extern struct {
    tasks: ?[*]const Task = null,
    count: c_int = 0,
    join_tasks: ?[*]const Task = null,
    join_count: c_int = 0,

    pub const to_c = c_non_opaque_conversions(TaskBatch, C.b2TaskBatch).to_c;
    pub const from_c = c_non_opaque_conversions(TaskBatch, C.b2TaskBatch).from_c;

    pub fn task_slice(self: TaskBatch) []const Task {
        if (self.tasks == null) return &.{};
        return self.tasks.?[0..@intCast(self.count)];
    }

    pub fn join_task_slice(self: TaskBatch) []const Task {
        if (self.join_tasks == null) return &.{};
        return self.join_tasks.?[0..@intCast(self.join_count)];
    }
};

pub const ChainData = extern struct {
    points: ?[*]Vec2 = null,
    count: c_int = 0,

    pub const to_c = c_non_opaque_conversions(ChainData, C.b2ChainData).to_c;
    pub const from_c = c_non_opaque_conversions(ChainData, C.b2ChainData).from_c;

    pub fn point_slice(self: ChainData) []Vec2 {
        if (self.points == null) return &.{};
        return self.points.?[0..@intCast(self.count)];
    }
};

pub const ChainResult = extern struct {
    chains: ?[*]ChainData = null,
    chain_count: c_int = 0,
    status: ChainStatus = .SUCCESS,

    pub const to_c = c_non_opaque_conversions(ChainResult, C.b2ChainResult).to_c;
    pub const from_c = c_non_opaque_conversions(ChainResult, C.b2ChainResult).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ChainResult, C.b2ChainResult).to_c_ptr;

    pub fn chain_slice(self: ChainResult) []ChainData {
        if (self.chains == null) return &.{};
        return self.chains.?[0..@intCast(self.chain_count)];
    }

    pub fn free(self: *ChainResult) void {
        C.b2FreeChains(self.to_c_ptr());
    }
};

pub const ChainSegment = extern struct {
    ghost1: Vec2 = .{},
    segment: Segment = .{},
    ghost2: Vec2 = .{},
    chain_id: c_int = 0,

    pub const to_c = c_non_opaque_conversions(ChainSegment, C.b2ChainSegment).to_c;
    pub const from_c = c_non_opaque_conversions(ChainSegment, C.b2ChainSegment).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ChainSegment, C.b2ChainSegment).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ChainSegment, C.b2ChainSegment).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ChainSegment, C.b2ChainSegment).to_c_ptr_const;
};

pub const DistanceInput = extern struct {
    proxy_a: ShapeProxy = .{},
    proxy_b: ShapeProxy = .{},
    transform: Transform = Transform.IDENTITY,
    use_radii: bool = false,

    pub const to_c = c_non_opaque_conversions(DistanceInput, C.b2DistanceInput).to_c;
    pub const from_c = c_non_opaque_conversions(DistanceInput, C.b2DistanceInput).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(DistanceInput, C.b2DistanceInput).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(DistanceInput, C.b2DistanceInput).to_c_ptr_const;
};

pub const DistanceOutput = extern struct {
    point_a: Vec2 = .{},
    point_b: Vec2 = .{},
    normal: Vec2 = .{},
    distance: f32 = 0,
    iterations: c_int = 0,
    simplex_count: c_int = 0,

    pub const to_c = c_non_opaque_conversions(DistanceOutput, C.b2DistanceOutput).to_c;
    pub const from_c = c_non_opaque_conversions(DistanceOutput, C.b2DistanceOutput).from_c;
};

pub const ReplayInfo = extern struct {
    frame_count: c_int = 0,
    worker_count: c_int = 0,
    time_step: f32 = 0,
    sub_step_count: c_int = 0,
    length_scale: f32 = 0,
    bounds: AABB = .{},

    pub const to_c = c_non_opaque_conversions(ReplayInfo, C.b2ReplayInfo).to_c;
    pub const from_c = c_non_opaque_conversions(ReplayInfo, C.b2ReplayInfo).from_c;
};

pub const ReplayQueryInfo = extern struct {
    query_type: ReplayQueryType = .OVERLAP_AABB,
    filter: QueryFilter = .{},
    aabb: AABB = .{},
    origin: Vec2 = .{},
    translation: Vec2 = .{},
    hit_count: c_int = 0,

    pub const to_c = c_non_opaque_conversions(ReplayQueryInfo, C.b2ReplayQueryInfo).to_c;
    pub const from_c = c_non_opaque_conversions(ReplayQueryInfo, C.b2ReplayQueryInfo).from_c;
};

pub const ReplayQueryHit = extern struct {
    shape_id: ShapeId = .{},
    point: Vec2 = .{},
    normal: Vec2 = .{},
    fraction: f32 = 0,

    pub const to_c = c_non_opaque_conversions(ReplayQueryHit, C.b2ReplayQueryHit).to_c;
    pub const from_c = c_non_opaque_conversions(ReplayQueryHit, C.b2ReplayQueryHit).from_c;
};

pub const DebugDraw = extern struct {
    draw_polygon: ?*const fn (transform: WorldTransform, vertices: ?[*]const Vec2, vertex_count: c_int, color: HexColor, context: ?*anyopaque) callconv(.c) void = null,
    draw_solid_polygon: ?*const fn (transform: WorldTransform, vertices: ?[*]const Vec2, vertex_count: c_int, radius: f32, color: HexColor, context: ?*anyopaque) callconv(.c) void = null,
    draw_circle: ?*const fn (center: Vec2, radius: f32, color: HexColor, context: ?*anyopaque) callconv(.c) void = null,
    draw_solid_circle: ?*const fn (transform: WorldTransform, center: Vec2, radius: f32, color: HexColor, context: ?*anyopaque) callconv(.c) void = null,
    draw_solid_capsule: ?*const fn (p1: Vec2, p2: Vec2, radius: f32, color: HexColor, context: ?*anyopaque) callconv(.c) void = null,
    draw_line: ?*const fn (p1: Vec2, p2: Vec2, color: HexColor, context: ?*anyopaque) callconv(.c) void = null,
    draw_transform: ?*const fn (transform: WorldTransform, context: ?*anyopaque) callconv(.c) void = null,
    draw_point: ?*const fn (p: Vec2, size: f32, color: HexColor, context: ?*anyopaque) callconv(.c) void = null,
    draw_string: ?*const fn (p: Vec2, text: ?[*:0]const u8, color: HexColor, context: ?*anyopaque) callconv(.c) void = null,
    draw_bounds: ?*const fn (aabb: AABB, color: HexColor, context: ?*anyopaque) callconv(.c) void = null,
    drawing_bounds: AABB = .{},
    force_scale: f32 = 0,
    joint_scale: f32 = 0,
    draw_contacts: bool = false,
    draw_anchor_a: bool = false,
    draw_shapes: bool = false,
    draw_chain_normals: bool = false,
    draw_joints: bool = false,
    draw_joint_extras: bool = false,
    draw_bounds_enabled: bool = false,
    draw_mass: bool = false,
    draw_body_names: bool = false,
    draw_graph_colors: bool = false,
    draw_contact_features: bool = false,
    draw_contact_normals: bool = false,
    draw_contact_forces: bool = false,
    draw_friction_forces: bool = false,
    draw_islands: bool = false,
    context: ?*anyopaque = null,

    pub const to_c = c_non_opaque_conversions(DebugDraw, C.b2DebugDraw).to_c;
    pub const from_c = c_non_opaque_conversions(DebugDraw, C.b2DebugDraw).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(DebugDraw, C.b2DebugDraw).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(DebugDraw, C.b2DebugDraw).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(DebugDraw, C.b2DebugDraw).to_c_ptr_const;

    pub fn default() DebugDraw {
        return DebugDraw.from_c(C.b2DefaultDebugDraw());
    }
};

pub const DynamicTree = opaque {
    pub const to_c = c_opaque_conversions(DynamicTree, C.b2DynamicTree).to_c;
    pub const to_c_ptr = c_opaque_conversions(DynamicTree, C.b2DynamicTree).to_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(DynamicTree, C.b2DynamicTree).to_c_ptr_const;

    pub fn create(proxy_capacity: c_int) ?*DynamicTree {
        const result = C.b2CreateDynamicTree(proxy_capacity);
        return if (result == null) null else @ptrCast(result);
    }

    pub fn destroy(self: *DynamicTree) void {
        C.b2DestroyDynamicTree(self.to_c_ptr());
    }

    pub fn create_proxy(self: *DynamicTree, aabb: AABB, category_bits: u64, user_data: u64) c_int {
        return C.b2CreateTreeProxy(self.to_c_ptr(), aabb.to_c(), category_bits, user_data);
    }

    pub fn destroy_proxy(self: *DynamicTree, proxy_id: c_int) void {
        C.b2DestroyTreeProxy(self.to_c_ptr(), proxy_id);
    }

    pub fn move_proxy(self: *DynamicTree, proxy_id: c_int, aabb: AABB) void {
        C.b2DynamicTree_MoveProxy(self.to_c_ptr(), proxy_id, aabb.to_c());
    }

    pub fn set_category_bits(self: *DynamicTree, proxy_id: c_int, category_bits: u64) void {
        C.b2DynamicTree_SetCategoryBits(self.to_c_ptr(), proxy_id, category_bits);
    }

    pub fn get_category_bits(self: *DynamicTree, proxy_id: c_int) u64 {
        return C.b2DynamicTree_GetCategoryBits(self.to_c_ptr(), proxy_id);
    }

    pub fn overlap_aabb(self: *const DynamicTree, aabb: AABB, mask_bits: u64, callback: ?*const C.b2TreeQueryCallbackFcn, context: ?*anyopaque) TreeStats {
        return TreeStats.from_c(C.b2DynamicTree_OverlapAABB(self.to_c_ptr_const(), aabb.to_c(), mask_bits, callback, context));
    }

    pub fn overlap_aabb_all(self: *const DynamicTree, aabb: AABB, callback: ?*const C.b2TreeQueryCallbackFcn, context: ?*anyopaque) TreeStats {
        return TreeStats.from_c(C.b2DynamicTree_OverlapAABBAll(self.to_c_ptr_const(), aabb.to_c(), callback, context));
    }

    pub fn cast_ray(self: *const DynamicTree, input: *const RayCastInput, mask_bits: u64, callback: ?*const C.b2TreeRayCastCallbackFcn, context: ?*anyopaque) TreeStats {
        return TreeStats.from_c(C.b2DynamicTree_CastRay(self.to_c_ptr_const(), input.to_c_ptr_const(), mask_bits, callback, context));
    }

    pub fn cast_box(self: *const DynamicTree, input: *const BoxCastInput, mask_bits: u64, callback: ?*const C.b2TreeBoxCastCallbackFcn, context: ?*anyopaque) TreeStats {
        return TreeStats.from_c(C.b2DynamicTree_CastBox(self.to_c_ptr_const(), input.to_c_ptr_const(), mask_bits, callback, context));
    }

    pub fn get_height(self: *const DynamicTree) c_int {
        return C.b2DynamicTree_GetHeight(self.to_c_ptr_const());
    }

    pub fn get_area_ratio(self: *const DynamicTree) f32 {
        return C.b2DynamicTree_GetAreaRatio(self.to_c_ptr_const());
    }

    pub fn get_root_bounds(self: *const DynamicTree) AABB {
        return AABB.from_c(C.b2DynamicTree_GetRootBounds(self.to_c_ptr_const()));
    }

    pub fn get_proxy_count(self: *const DynamicTree) c_int {
        return C.b2DynamicTree_GetProxyCount(self.to_c_ptr_const());
    }

    pub fn get_byte_count(self: *const DynamicTree) usize {
        return C.b2DynamicTree_GetByteCount(self.to_c_ptr_const());
    }

    pub fn get_user_data(self: *const DynamicTree, proxy_id: c_int) u64 {
        return C.b2DynamicTree_GetUserData(self.to_c_ptr_const(), proxy_id);
    }

    pub fn get_proxy_bounds(self: *const DynamicTree, proxy_id: c_int) AABB {
        return AABB.from_c(C.b2DynamicTree_GetProxyBounds(self.to_c_ptr_const(), proxy_id));
    }

    pub fn validate(self: *const DynamicTree) void {
        C.b2DynamicTree_Validate(self.to_c_ptr_const());
    }
};

pub const Recording = opaque {
    pub const to_c = c_opaque_conversions(Recording, C.b2Recording).to_c;
    pub const to_c_ptr = c_opaque_conversions(Recording, C.b2Recording).to_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Recording, C.b2Recording).to_c_ptr_const;

    pub fn create(byte_capacity: c_int) ?*Recording {
        const result = C.b2CreateRecording(byte_capacity);
        return if (result == null) null else @ptrCast(result);
    }

    pub fn create_from_file(path: [:0]const u8) ?*Recording {
        const result = C.b2CreateRecordingFromFile(path.ptr);
        return if (result == null) null else @ptrCast(result);
    }

    pub fn destroy(self: *Recording) void {
        C.b2DestroyRecording(self.to_c_ptr());
    }

    pub fn get_data(self: *const Recording) []const u8 {
        const data = C.b2Recording_GetData(self.to_c_ptr_const());
        const size = C.b2Recording_GetSize(self.to_c_ptr_const());
        if (data == null or size <= 0) return &.{};
        return data[0..@intCast(size)];
    }

    pub fn get_size(self: *const Recording) c_int {
        return C.b2Recording_GetSize(self.to_c_ptr_const());
    }

    pub fn save_to_file(self: *const Recording, path: [:0]const u8) bool {
        return C.b2Recording_SaveToFile(self.to_c_ptr_const(), path.ptr);
    }
};

pub const Replay = opaque {
    pub const to_c = c_opaque_conversions(Replay, C.b2Replay).to_c;
    pub const to_c_ptr = c_opaque_conversions(Replay, C.b2Replay).to_c_ptr;
    pub const to_c_ptr_const = c_opaque_conversions(Replay, C.b2Replay).to_c_ptr_const;

    pub fn create(data: []const u8, worker_count: c_int) ?*Replay {
        const result = C.b2CreateReplay(data.ptr, @intCast(data.len), worker_count);
        return if (result == null) null else @ptrCast(result);
    }

    pub fn destroy(self: *Replay) void {
        C.b2DestroyReplay(self.to_c_ptr());
    }

    pub fn step_frame(self: *Replay) bool {
        return C.b2Replay_StepFrame(self.to_c_ptr());
    }

    pub fn get_world_id(self: *const Replay) WorldId {
        return WorldId.from_c(C.b2Replay_GetWorldId(self.to_c_ptr_const()));
    }

    pub fn restart(self: *Replay) void {
        C.b2Replay_Restart(self.to_c_ptr());
    }

    pub fn seek_frame(self: *Replay, target_frame: c_int) void {
        C.b2Replay_SeekFrame(self.to_c_ptr(), target_frame);
    }

    pub fn get_frame(self: *const Replay) c_int {
        return C.b2Replay_GetFrame(self.to_c_ptr_const());
    }

    pub fn get_info(self: *const Replay) ReplayInfo {
        return ReplayInfo.from_c(C.b2Replay_GetInfo(self.to_c_ptr_const()));
    }

    pub fn is_at_end(self: *const Replay) bool {
        return C.b2Replay_IsAtEnd(self.to_c_ptr_const());
    }

    pub fn has_diverged(self: *const Replay) bool {
        return C.b2Replay_HasDiverged(self.to_c_ptr_const());
    }

    pub fn get_diverge_frame(self: *const Replay) c_int {
        return C.b2Replay_GetDivergeFrame(self.to_c_ptr_const());
    }

    pub fn set_keyframe_policy(self: *Replay, budget_bytes: usize, min_interval_frames: c_int) void {
        C.b2Replay_SetKeyframePolicy(self.to_c_ptr(), budget_bytes, min_interval_frames);
    }

    pub fn get_keyframe_budget(self: *const Replay) usize {
        return C.b2Replay_GetKeyframeBudget(self.to_c_ptr_const());
    }

    pub fn get_keyframe_min_interval(self: *const Replay) c_int {
        return C.b2Replay_GetKeyframeMinInterval(self.to_c_ptr_const());
    }

    pub fn get_keyframe_interval(self: *const Replay) c_int {
        return C.b2Replay_GetKeyframeInterval(self.to_c_ptr_const());
    }

    pub fn get_keyframe_bytes(self: *const Replay) usize {
        return C.b2Replay_GetKeyframeBytes(self.to_c_ptr_const());
    }

    pub fn draw_frame_queries(self: *Replay, draw: *DebugDraw, query_index: c_int) void {
        C.b2Replay_DrawFrameQueries(self.to_c_ptr(), draw.to_c_ptr(), query_index);
    }

    pub fn get_frame_query_count(self: *const Replay) c_int {
        return C.b2Replay_GetFrameQueryCount(self.to_c_ptr_const());
    }

    pub fn get_frame_query(self: *const Replay, index: c_int) ReplayQueryInfo {
        return ReplayQueryInfo.from_c(C.b2Replay_GetFrameQuery(self.to_c_ptr_const(), index));
    }

    pub fn get_frame_query_hit(self: *const Replay, query_index: c_int, hit_index: c_int) ReplayQueryHit {
        return ReplayQueryHit.from_c(C.b2Replay_GetFrameQueryHit(self.to_c_ptr_const(), query_index, hit_index));
    }

    pub fn get_body_count(self: *const Replay) c_int {
        return C.b2Replay_GetBodyCount(self.to_c_ptr_const());
    }

    pub fn get_body_id(self: *const Replay, index: c_int) BodyId {
        return BodyId.from_c(C.b2Replay_GetBodyId(self.to_c_ptr_const(), index));
    }
};

pub const Version = extern struct {
    major: c_int = 0,
    minor: c_int = 0,
    revision: c_int = 0,

    pub const to_c = c_non_opaque_conversions(Version, C.b2Version).to_c;
    pub const from_c = c_non_opaque_conversions(Version, C.b2Version).from_c;
};

// -----------------------------------------------------------------------------
// Enums
// -----------------------------------------------------------------------------

pub const BodyType = enum(c_uint) {
    STATIC = C.b2_staticBody,
    KINEMATIC = C.b2_kinematicBody,
    DYNAMIC = C.b2_dynamicBody,
    _,

    pub const to_c = c_enum_conversions(BodyType, C.b2BodyType).to_c;
    pub const from_c = c_enum_conversions(BodyType, C.b2BodyType).from_c;
};

pub const ShapeType = enum(c_uint) {
    CIRCLE = C.b2_circleShape,
    CAPSULE = C.b2_capsuleShape,
    SEGMENT = C.b2_segmentShape,
    POLYGON = C.b2_polygonShape,
    CHAIN_SEGMENT = C.b2_chainSegmentShape,
    _,

    pub const to_c = c_enum_conversions(ShapeType, C.b2ShapeType).to_c;
    pub const from_c = c_enum_conversions(ShapeType, C.b2ShapeType).from_c;
};

pub const JointType = enum(c_uint) {
    DISTANCE = C.b2_distanceJoint,
    FILTER = C.b2_filterJoint,
    MOTOR = C.b2_motorJoint,
    MOVER = C.b2_moverJoint,
    POGO = C.b2_pogoJoint,
    PRISMATIC = C.b2_prismaticJoint,
    REVOLUTE = C.b2_revoluteJoint,
    WELD = C.b2_weldJoint,
    WHEEL = C.b2_wheelJoint,
    MOTION_LOCK = C.b2_motionLockJoint,
    _,

    pub const to_c = c_enum_conversions(JointType, C.b2JointType).to_c;
    pub const from_c = c_enum_conversions(JointType, C.b2JointType).from_c;
};

pub const HexColor = enum(c_uint) {
    _,

    pub const to_c = c_enum_conversions(HexColor, C.b2HexColor).to_c;
    pub const from_c = c_enum_conversions(HexColor, C.b2HexColor).from_c;
};

// -----------------------------------------------------------------------------
// Definitions and descriptors
// -----------------------------------------------------------------------------

pub const Filter = extern struct {
    category_bits: u64 = 0,
    mask_bits: u64 = 0,
    group_index: c_int = 0,

    pub const to_c = c_non_opaque_conversions(Filter, C.b2Filter).to_c;
    pub const from_c = c_non_opaque_conversions(Filter, C.b2Filter).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(Filter, C.b2Filter).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(Filter, C.b2Filter).from_c_ptr;

    pub fn default() Filter {
        return Filter.from_c(C.b2DefaultFilter());
    }
};

pub const QueryFilter = extern struct {
    category_bits: u64 = 0,
    mask_bits: u64 = 0,

    pub const to_c = c_non_opaque_conversions(QueryFilter, C.b2QueryFilter).to_c;
    pub const from_c = c_non_opaque_conversions(QueryFilter, C.b2QueryFilter).from_c;

    pub fn default() QueryFilter {
        return QueryFilter.from_c(C.b2DefaultQueryFilter());
    }
};

pub const SurfaceMaterial = extern struct {
    friction: f32 = 0,
    restitution: f32 = 0,
    rolling_resistance: f32 = 0,
    tangent_speed: f32 = 0,
    user_material_id: u64 = 0,
    custom_color: u32 = 0,

    pub const to_c = c_non_opaque_conversions(SurfaceMaterial, C.b2SurfaceMaterial).to_c;
    pub const from_c = c_non_opaque_conversions(SurfaceMaterial, C.b2SurfaceMaterial).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(SurfaceMaterial, C.b2SurfaceMaterial).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(SurfaceMaterial, C.b2SurfaceMaterial).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(SurfaceMaterial, C.b2SurfaceMaterial).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(SurfaceMaterial, C.b2SurfaceMaterial).from_c_ptr_const;

    pub fn default() SurfaceMaterial {
        return SurfaceMaterial.from_c(C.b2DefaultSurfaceMaterial());
    }
};

pub const Capacity = extern struct {
    static_shape_count: c_int = 0,
    dynamic_shape_count: c_int = 0,
    static_body_count: c_int = 0,
    dynamic_body_count: c_int = 0,
    contact_count: c_int = 0,
    arena_byte_count: c_int = 0,

    pub const to_c = c_non_opaque_conversions(Capacity, C.b2Capacity).to_c;
    pub const from_c = c_non_opaque_conversions(Capacity, C.b2Capacity).from_c;
};

pub const WorldDef = extern struct {
    gravity: Vec2 = .{ .x = 0, .y = -10 },
    restitution_threshold: f32 = 0,
    restitution_iterations: c_int = 0,
    enable_restitution_propagation: bool = false,
    hit_event_threshold: f32 = 0,
    contact_hertz: f32 = 0,
    contact_damping_ratio: f32 = 0,
    contact_speed: f32 = 0,
    maximum_linear_speed: f32 = 0,
    friction_callback: ?*const C.b2FrictionCallbackFcn = null,
    restitution_callback: ?*const C.b2RestitutionCallbackFcn = null,
    enable_sleep: bool = false,
    enable_continuous: bool = false,
    worker_count: c_int = 0,
    enqueue_task: ?*const C.b2EnqueueTaskCallbackFcn = null,
    finish_task: ?*const C.b2FinishTaskCallbackFcn = null,
    user_task_context: ?*anyopaque = null,
    user_data: ?*anyopaque = null,
    capacity: Capacity = .{},
    internal_value: c_int = 0,

    pub const to_c = c_non_opaque_conversions(WorldDef, C.b2WorldDef).to_c;
    pub const from_c = c_non_opaque_conversions(WorldDef, C.b2WorldDef).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(WorldDef, C.b2WorldDef).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(WorldDef, C.b2WorldDef).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(WorldDef, C.b2WorldDef).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(WorldDef, C.b2WorldDef).from_c_ptr_const;

    pub fn default() WorldDef {
        return WorldDef.from_c(C.b2DefaultWorldDef());
    }
};

pub const BodyDef = extern struct {
    body_type: BodyType = .STATIC,
    position: Vec2 = .{},
    rotation: Rot = Rot.IDENTITY,
    linear_velocity: Vec2 = .{},
    angular_velocity: f32 = 0,
    linear_damping: f32 = 0,
    angular_damping: f32 = 0,
    gravity_scale: f32 = 0,
    sleep_threshold: f32 = 0,
    safety_factor: f32 = 0,
    name: ?[*:0]const u8 = null,
    user_data: ?*anyopaque = null,
    fixed_rotation: bool = false,
    enable_sleep: bool = false,
    is_awake: bool = false,
    is_bullet: bool = false,
    is_enabled: bool = false,
    allow_fast_rotation: bool = false,
    enable_contact_recycling: bool = false,
    internal_value: c_int = 0,

    pub const to_c = c_non_opaque_conversions(BodyDef, C.b2BodyDef).to_c;
    pub const from_c = c_non_opaque_conversions(BodyDef, C.b2BodyDef).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(BodyDef, C.b2BodyDef).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(BodyDef, C.b2BodyDef).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(BodyDef, C.b2BodyDef).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(BodyDef, C.b2BodyDef).from_c_ptr_const;

    pub fn default() BodyDef {
        return BodyDef.from_c(C.b2DefaultBodyDef());
    }
};

pub const ShapeDef = extern struct {
    user_data: ?*anyopaque = null,
    material: SurfaceMaterial = .{},
    density: f32 = 0,
    filter: Filter = .{},
    enable_custom_filtering: bool = false,
    is_sensor: bool = false,
    enable_sensor_events: bool = false,
    enable_contact_events: bool = false,
    enable_hit_events: bool = false,
    enable_pre_solve_events: bool = false,
    invoke_contact_creation: bool = false,
    update_body_mass: bool = false,
    internal_value: c_int = 0,

    pub const to_c = c_non_opaque_conversions(ShapeDef, C.b2ShapeDef).to_c;
    pub const from_c = c_non_opaque_conversions(ShapeDef, C.b2ShapeDef).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ShapeDef, C.b2ShapeDef).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ShapeDef, C.b2ShapeDef).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ShapeDef, C.b2ShapeDef).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ShapeDef, C.b2ShapeDef).from_c_ptr_const;

    pub fn default() ShapeDef {
        return ShapeDef.from_c(C.b2DefaultShapeDef());
    }
};

pub const ChainDef = extern struct {
    user_data: ?*anyopaque = null,
    points: ?[*]const Vec2 = null,
    point_count: c_int = 0,
    ghost1: Vec2 = .{},
    ghost2: Vec2 = .{},
    materials: ?[*]const SurfaceMaterial = null,
    material_count: c_int = 0,
    filter: Filter = .{},
    is_loop: bool = false,
    enable_sensor_events: bool = false,
    internal_value: c_int = 0,

    pub const to_c = c_non_opaque_conversions(ChainDef, C.b2ChainDef).to_c;
    pub const from_c = c_non_opaque_conversions(ChainDef, C.b2ChainDef).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ChainDef, C.b2ChainDef).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(ChainDef, C.b2ChainDef).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ChainDef, C.b2ChainDef).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(ChainDef, C.b2ChainDef).from_c_ptr_const;

    pub fn default() ChainDef {
        return ChainDef.from_c(C.b2DefaultChainDef());
    }

    pub fn set_points(def: *ChainDef, points: []const Vec2) void {
        def.points = points.ptr;
        def.point_count = @intCast(points.len);
    }
};

pub const JointDef = extern struct {
    user_data: ?*anyopaque = null,
    body_id_a: BodyId = .{},
    body_id_b: BodyId = .{},
    local_frame_a: Transform = Transform.IDENTITY,
    local_frame_b: Transform = Transform.IDENTITY,
    force_threshold: f32 = 0,
    torque_threshold: f32 = 0,
    constraint_hertz: f32 = 0,
    constraint_damping_ratio: f32 = 0,
    draw_scale: f32 = 0,
    collide_connected: bool = false,

    pub const to_c = c_non_opaque_conversions(JointDef, C.b2JointDef).to_c;
    pub const from_c = c_non_opaque_conversions(JointDef, C.b2JointDef).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(JointDef, C.b2JointDef).to_c_ptr;
    pub const from_c_ptr = c_non_opaque_conversions(JointDef, C.b2JointDef).from_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(JointDef, C.b2JointDef).to_c_ptr_const;
    pub const from_c_ptr_const = c_non_opaque_conversions(JointDef, C.b2JointDef).from_c_ptr_const;
};

pub const DistanceJointDef = extern struct {
    base: JointDef = .{},
    length: f32 = 0,
    enable_spring: bool = false,
    lower_spring_force: f32 = 0,
    upper_spring_force: f32 = 0,
    hertz: f32 = 0,
    damping_ratio: f32 = 0,
    enable_limit: bool = false,
    min_length: f32 = 0,
    max_length: f32 = 0,
    enable_motor: bool = false,
    max_motor_force: f32 = 0,
    motor_speed: f32 = 0,
    internal_value: c_int = 0,

    pub const to_c = c_non_opaque_conversions(DistanceJointDef, C.b2DistanceJointDef).to_c;
    pub const from_c = c_non_opaque_conversions(DistanceJointDef, C.b2DistanceJointDef).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(DistanceJointDef, C.b2DistanceJointDef).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(DistanceJointDef, C.b2DistanceJointDef).to_c_ptr_const;

    pub fn default() DistanceJointDef {
        return DistanceJointDef.from_c(C.b2DefaultDistanceJointDef());
    }
};

pub const FilterJointDef = extern struct {
    base: JointDef = .{},
    internal_value: c_int = 0,

    pub const to_c = c_non_opaque_conversions(FilterJointDef, C.b2FilterJointDef).to_c;
    pub const from_c = c_non_opaque_conversions(FilterJointDef, C.b2FilterJointDef).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(FilterJointDef, C.b2FilterJointDef).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(FilterJointDef, C.b2FilterJointDef).to_c_ptr_const;

    pub fn default() FilterJointDef {
        return FilterJointDef.from_c(C.b2DefaultFilterJointDef());
    }
};

pub const RevoluteJointDef = extern struct {
    base: JointDef = .{},
    target_angle: f32 = 0,
    enable_spring: bool = false,
    hertz: f32 = 0,
    damping_ratio: f32 = 0,
    enable_limit: bool = false,
    lower_angle: f32 = 0,
    upper_angle: f32 = 0,
    enable_motor: bool = false,
    max_motor_torque: f32 = 0,
    motor_speed: f32 = 0,
    internal_value: c_int = 0,

    pub const to_c = c_non_opaque_conversions(RevoluteJointDef, C.b2RevoluteJointDef).to_c;
    pub const from_c = c_non_opaque_conversions(RevoluteJointDef, C.b2RevoluteJointDef).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(RevoluteJointDef, C.b2RevoluteJointDef).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(RevoluteJointDef, C.b2RevoluteJointDef).to_c_ptr_const;

    pub fn default() RevoluteJointDef {
        return RevoluteJointDef.from_c(C.b2DefaultRevoluteJointDef());
    }
};

pub const WeldJointDef = extern struct {
    base: JointDef = .{},
    linear_hertz: f32 = 0,
    angular_hertz: f32 = 0,
    linear_damping_ratio: f32 = 0,
    angular_damping_ratio: f32 = 0,
    internal_value: c_int = 0,

    pub const to_c = c_non_opaque_conversions(WeldJointDef, C.b2WeldJointDef).to_c;
    pub const from_c = c_non_opaque_conversions(WeldJointDef, C.b2WeldJointDef).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(WeldJointDef, C.b2WeldJointDef).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(WeldJointDef, C.b2WeldJointDef).to_c_ptr_const;

    pub fn default() WeldJointDef {
        return WeldJointDef.from_c(C.b2DefaultWeldJointDef());
    }
};

pub const MotorJointDef = extern struct {
    base: JointDef = .{},
    linear_velocity: Vec2 = .{},
    max_velocity_force: f32 = 0,
    angular_velocity: f32 = 0,
    max_velocity_torque: f32 = 0,
    linear_hertz: f32 = 0,
    linear_damping_ratio: f32 = 0,
    max_spring_force: f32 = 0,
    angular_hertz: f32 = 0,
    angular_damping_ratio: f32 = 0,
    max_spring_torque: f32 = 0,
    internal_value: c_int = 0,

    pub const to_c = c_non_opaque_conversions(MotorJointDef, C.b2MotorJointDef).to_c;
    pub const from_c = c_non_opaque_conversions(MotorJointDef, C.b2MotorJointDef).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(MotorJointDef, C.b2MotorJointDef).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(MotorJointDef, C.b2MotorJointDef).to_c_ptr_const;

    pub fn default() MotorJointDef {
        return MotorJointDef.from_c(C.b2DefaultMotorJointDef());
    }
};

pub const MoverJointDef = extern struct {
    base: JointDef = .{},
    linear_velocity: Vec2 = .{},
    max_velocity_force: Vec2 = .{},
    internal_value: c_int = 0,

    pub const to_c = c_non_opaque_conversions(MoverJointDef, C.b2MoverJointDef).to_c;
    pub const from_c = c_non_opaque_conversions(MoverJointDef, C.b2MoverJointDef).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(MoverJointDef, C.b2MoverJointDef).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(MoverJointDef, C.b2MoverJointDef).to_c_ptr_const;

    pub fn default() MoverJointDef {
        return MoverJointDef.from_c(C.b2DefaultMoverJointDef());
    }
};

pub const PogoJointDef = extern struct {
    base: JointDef = .{},
    normal: Vec2 = .{},
    hertz: f32 = 0,
    damping_ratio: f32 = 0,
    rest_length: f32 = 0,
    max_tension_force: f32 = 0,
    max_compression_force: f32 = 0,
    impulse: f32 = 0,
    velocity: f32 = 0,
    internal_value: c_int = 0,

    pub const to_c = c_non_opaque_conversions(PogoJointDef, C.b2PogoJointDef).to_c;
    pub const from_c = c_non_opaque_conversions(PogoJointDef, C.b2PogoJointDef).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PogoJointDef, C.b2PogoJointDef).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PogoJointDef, C.b2PogoJointDef).to_c_ptr_const;

    pub fn default() PogoJointDef {
        return PogoJointDef.from_c(C.b2DefaultPogoJointDef());
    }
};

pub const PrismaticJointDef = extern struct {
    base: JointDef = .{},
    enable_spring: bool = false,
    hertz: f32 = 0,
    damping_ratio: f32 = 0,
    target_translation: f32 = 0,
    enable_limit: bool = false,
    lower_translation: f32 = 0,
    upper_translation: f32 = 0,
    enable_motor: bool = false,
    max_motor_force: f32 = 0,
    motor_speed: f32 = 0,
    internal_value: c_int = 0,

    pub const to_c = c_non_opaque_conversions(PrismaticJointDef, C.b2PrismaticJointDef).to_c;
    pub const from_c = c_non_opaque_conversions(PrismaticJointDef, C.b2PrismaticJointDef).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(PrismaticJointDef, C.b2PrismaticJointDef).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(PrismaticJointDef, C.b2PrismaticJointDef).to_c_ptr_const;

    pub fn default() PrismaticJointDef {
        return PrismaticJointDef.from_c(C.b2DefaultPrismaticJointDef());
    }
};

pub const WheelJointDef = extern struct {
    base: JointDef = .{},
    enable_spring: bool = false,
    hertz: f32 = 0,
    damping_ratio: f32 = 0,
    enable_limit: bool = false,
    lower_translation: f32 = 0,
    upper_translation: f32 = 0,
    enable_motor: bool = false,
    max_motor_torque: f32 = 0,
    motor_speed: f32 = 0,
    internal_value: c_int = 0,

    pub const to_c = c_non_opaque_conversions(WheelJointDef, C.b2WheelJointDef).to_c;
    pub const from_c = c_non_opaque_conversions(WheelJointDef, C.b2WheelJointDef).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(WheelJointDef, C.b2WheelJointDef).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(WheelJointDef, C.b2WheelJointDef).to_c_ptr_const;

    pub fn default() WheelJointDef {
        return WheelJointDef.from_c(C.b2DefaultWheelJointDef());
    }
};

pub const MotionLockJointDef = extern struct {
    base: JointDef = .{},
    lock_linear_x: bool = false,
    lock_linear_y: bool = false,
    internal_value: c_int = 0,

    pub const to_c = c_non_opaque_conversions(MotionLockJointDef, C.b2MotionLockJointDef).to_c;
    pub const from_c = c_non_opaque_conversions(MotionLockJointDef, C.b2MotionLockJointDef).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(MotionLockJointDef, C.b2MotionLockJointDef).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(MotionLockJointDef, C.b2MotionLockJointDef).to_c_ptr_const;

    pub fn default() MotionLockJointDef {
        return MotionLockJointDef.from_c(C.b2DefaultMotionLockJointDef());
    }
};

pub const ExplosionDef = extern struct {
    mask_bits: u64 = 0,
    position: Vec2 = .{},
    radius: f32 = 0,
    falloff: f32 = 0,
    impulse_per_length: f32 = 0,

    pub const to_c = c_non_opaque_conversions(ExplosionDef, C.b2ExplosionDef).to_c;
    pub const from_c = c_non_opaque_conversions(ExplosionDef, C.b2ExplosionDef).from_c;
    pub const to_c_ptr = c_non_opaque_conversions(ExplosionDef, C.b2ExplosionDef).to_c_ptr;
    pub const to_c_ptr_const = c_non_opaque_conversions(ExplosionDef, C.b2ExplosionDef).to_c_ptr_const;

    pub fn default() ExplosionDef {
        return ExplosionDef.from_c(C.b2DefaultExplosionDef());
    }
};

pub const SensorBeginTouchEvent = extern struct {
    sensor_shape_id: ShapeId = .{},
    visitor_shape_id: ShapeId = .{},

    pub const to_c = c_non_opaque_conversions(SensorBeginTouchEvent, C.b2SensorBeginTouchEvent).to_c;
    pub const from_c = c_non_opaque_conversions(SensorBeginTouchEvent, C.b2SensorBeginTouchEvent).from_c;
};

pub const SensorEndTouchEvent = extern struct {
    sensor_shape_id: ShapeId = .{},
    visitor_shape_id: ShapeId = .{},

    pub const to_c = c_non_opaque_conversions(SensorEndTouchEvent, C.b2SensorEndTouchEvent).to_c;
    pub const from_c = c_non_opaque_conversions(SensorEndTouchEvent, C.b2SensorEndTouchEvent).from_c;
};

pub const SensorEvents = extern struct {
    begin_events: ?[*]const SensorBeginTouchEvent = null,
    end_events: ?[*]const SensorEndTouchEvent = null,
    begin_count: c_int = 0,
    end_count: c_int = 0,

    pub const to_c = c_non_opaque_conversions(SensorEvents, C.b2SensorEvents).to_c;
    pub const from_c = c_non_opaque_conversions(SensorEvents, C.b2SensorEvents).from_c;

    pub fn begins(self: SensorEvents) []const SensorBeginTouchEvent {
        if (self.begin_events == null) return &.{};
        return self.begin_events.?[0..@intCast(self.begin_count)];
    }

    pub fn ends(self: SensorEvents) []const SensorEndTouchEvent {
        if (self.end_events == null) return &.{};
        return self.end_events.?[0..@intCast(self.end_count)];
    }
};

pub const ContactBeginTouchEvent = extern struct {
    shape_id_a: ShapeId = .{},
    shape_id_b: ShapeId = .{},
    contact_id: ContactId = .{},

    pub const to_c = c_non_opaque_conversions(ContactBeginTouchEvent, C.b2ContactBeginTouchEvent).to_c;
    pub const from_c = c_non_opaque_conversions(ContactBeginTouchEvent, C.b2ContactBeginTouchEvent).from_c;
};

pub const ContactEndTouchEvent = extern struct {
    shape_id_a: ShapeId = .{},
    shape_id_b: ShapeId = .{},
    contact_id: ContactId = .{},

    pub const to_c = c_non_opaque_conversions(ContactEndTouchEvent, C.b2ContactEndTouchEvent).to_c;
    pub const from_c = c_non_opaque_conversions(ContactEndTouchEvent, C.b2ContactEndTouchEvent).from_c;
};

pub const ContactHitEvent = extern struct {
    shape_id_a: ShapeId = .{},
    shape_id_b: ShapeId = .{},
    contact_id: ContactId = .{},
    point: Vec2 = .{},
    normal: Vec2 = .{},
    approach_speed: f32 = 0,

    pub const to_c = c_non_opaque_conversions(ContactHitEvent, C.b2ContactHitEvent).to_c;
    pub const from_c = c_non_opaque_conversions(ContactHitEvent, C.b2ContactHitEvent).from_c;
};

pub const ContactEvents = extern struct {
    begin_events: ?[*]const ContactBeginTouchEvent = null,
    end_events: ?[*]const ContactEndTouchEvent = null,
    hit_events: ?[*]const ContactHitEvent = null,
    begin_count: c_int = 0,
    end_count: c_int = 0,
    hit_count: c_int = 0,

    pub const to_c = c_non_opaque_conversions(ContactEvents, C.b2ContactEvents).to_c;
    pub const from_c = c_non_opaque_conversions(ContactEvents, C.b2ContactEvents).from_c;

    pub fn begins(self: ContactEvents) []const ContactBeginTouchEvent {
        if (self.begin_events == null) return &.{};
        return self.begin_events.?[0..@intCast(self.begin_count)];
    }

    pub fn ends(self: ContactEvents) []const ContactEndTouchEvent {
        if (self.end_events == null) return &.{};
        return self.end_events.?[0..@intCast(self.end_count)];
    }

    pub fn hits(self: ContactEvents) []const ContactHitEvent {
        if (self.hit_events == null) return &.{};
        return self.hit_events.?[0..@intCast(self.hit_count)];
    }
};

pub const BodyMoveEvent = extern struct {
    user_data: ?*anyopaque = null,
    transform: WorldTransform = WorldTransform.IDENTITY,
    body_id: BodyId = .{},
    fell_asleep: bool = false,

    pub const to_c = c_non_opaque_conversions(BodyMoveEvent, C.b2BodyMoveEvent).to_c;
    pub const from_c = c_non_opaque_conversions(BodyMoveEvent, C.b2BodyMoveEvent).from_c;
};

pub const BodyEvents = extern struct {
    move_events: ?[*]const BodyMoveEvent = null,
    move_count: c_int = 0,

    pub const to_c = c_non_opaque_conversions(BodyEvents, C.b2BodyEvents).to_c;
    pub const from_c = c_non_opaque_conversions(BodyEvents, C.b2BodyEvents).from_c;

    pub fn moves(self: BodyEvents) []const BodyMoveEvent {
        if (self.move_events == null) return &.{};
        return self.move_events.?[0..@intCast(self.move_count)];
    }
};

pub const JointEvent = extern struct {
    joint_id: JointId = .{},
    user_data: ?*anyopaque = null,

    pub const to_c = c_non_opaque_conversions(JointEvent, C.b2JointEvent).to_c;
    pub const from_c = c_non_opaque_conversions(JointEvent, C.b2JointEvent).from_c;
};

pub const JointEvents = extern struct {
    joint_events: ?[*]const JointEvent = null,
    count: c_int = 0,

    pub const to_c = c_non_opaque_conversions(JointEvents, C.b2JointEvents).to_c;
    pub const from_c = c_non_opaque_conversions(JointEvents, C.b2JointEvents).from_c;

    pub fn events(self: JointEvents) []const JointEvent {
        if (self.joint_events == null) return &.{};
        return self.joint_events.?[0..@intCast(self.count)];
    }
};

pub const ContactData = extern struct {
    contact_id: ContactId = .{},
    shape_id_a: ShapeId = .{},
    shape_id_b: ShapeId = .{},
    manifold: Manifold = .{},

    pub const to_c = c_non_opaque_conversions(ContactData, C.b2ContactData).to_c;
    pub const from_c = c_non_opaque_conversions(ContactData, C.b2ContactData).from_c;
};

pub const ManifoldPoint = extern struct {
    anchor_a: Vec2 = .{},
    anchor_b: Vec2 = .{},
    separation: f32 = 0,
    normal_impulse: f32 = 0,
    tangent_impulse: f32 = 0,
    total_normal_impulse: f32 = 0,
    normal_velocity: f32 = 0,
    base_separation: f32 = 0,
    id: u16 = 0,
    persisted: bool = false,

    pub const to_c = c_non_opaque_conversions(ManifoldPoint, C.b2ManifoldPoint).to_c;
    pub const from_c = c_non_opaque_conversions(ManifoldPoint, C.b2ManifoldPoint).from_c;
};

pub const Manifold = extern struct {
    normal: Vec2 = .{},
    rolling_impulse: f32 = 0,
    points: [2]ManifoldPoint = .{ .{}, .{} },
    point_count: c_int = 0,

    pub const to_c = c_non_opaque_conversions(Manifold, C.b2Manifold).to_c;
    pub const from_c = c_non_opaque_conversions(Manifold, C.b2Manifold).from_c;
};

pub const Profile = extern struct {
    step: f32 = 0,
    pairs: f32 = 0,
    collide: f32 = 0,
    solve: f32 = 0,
    solver_setup: f32 = 0,
    constraints: f32 = 0,
    prepare_constraints: f32 = 0,
    integrate_velocities: f32 = 0,
    warm_start: f32 = 0,
    solve_impulses: f32 = 0,
    integrate_positions: f32 = 0,
    relax_impulses: f32 = 0,
    restitution: f32 = 0,
    store_impulses: f32 = 0,
    split_islands: f32 = 0,
    transforms: f32 = 0,
    sensor_hits: f32 = 0,
    joint_events: f32 = 0,
    hit_events: f32 = 0,
    refit: f32 = 0,
    bullets: f32 = 0,
    sleep_islands: f32 = 0,
    sensors: f32 = 0,

    pub const to_c = c_non_opaque_conversions(Profile, C.b2Profile).to_c;
    pub const from_c = c_non_opaque_conversions(Profile, C.b2Profile).from_c;
};

pub const Counters = extern struct {
    byte_count: usize = 0,
    body_count: c_int = 0,
    shape_count: c_int = 0,
    contact_count: c_int = 0,
    joint_count: c_int = 0,
    island_count: c_int = 0,
    stack_used: c_int = 0,
    static_tree_height: c_int = 0,
    tree_height: c_int = 0,
    task_count: c_int = 0,
    enqueue_count: c_int = 0,
    color_counts: [24]c_int = std.mem.zeroes([24]c_int),
    awake_contact_count: c_int = 0,
    recycled_contact_count: c_int = 0,

    pub const to_c = c_non_opaque_conversions(Counters, C.b2Counters).to_c;
    pub const from_c = c_non_opaque_conversions(Counters, C.b2Counters).from_c;
};

// -----------------------------------------------------------------------------
// Id handles
// -----------------------------------------------------------------------------

pub const WorldId = extern struct {
    index1: u16 = 0,
    generation: u16 = 0,

    pub const to_c = c_non_opaque_conversions(WorldId, C.b2WorldId).to_c;
    pub const from_c = c_non_opaque_conversions(WorldId, C.b2WorldId).from_c;

    pub fn is_null(self: WorldId) bool {
        return self.index1 == 0;
    }

    pub fn is_valid(self: WorldId) bool {
        return C.b2World_IsValid(self.to_c());
    }

    pub fn create(def: *const WorldDef) WorldId {
        return WorldId.from_c(C.b2CreateWorld(def.to_c_ptr_const()));
    }

    pub fn destroy(self: WorldId) void {
        C.b2DestroyWorld(self.to_c());
    }

    pub fn step(self: WorldId, time_step: f32, sub_step_count: c_int) void {
        C.b2World_Step(self.to_c(), time_step, sub_step_count);
    }

    pub fn get_bounds(self: WorldId) AABB {
        return AABB.from_c(C.b2World_GetBounds(self.to_c()));
    }

    pub fn set_gravity(self: WorldId, gravity: Vec2) void {
        C.b2World_SetGravity(self.to_c(), Vec2Utils.to_c(gravity));
    }

    pub fn get_gravity(self: WorldId) Vec2 {
        return Vec2Utils.from_c(C.b2World_GetGravity(self.to_c()));
    }

    pub fn enable_sleeping(self: WorldId, enabled: bool) void {
        C.b2World_EnableSleeping(self.to_c(), enabled);
    }

    pub fn is_sleeping_enabled(self: WorldId) bool {
        return C.b2World_IsSleepingEnabled(self.to_c());
    }

    pub fn enable_continuous(self: WorldId, enabled: bool) void {
        C.b2World_EnableContinuous(self.to_c(), enabled);
    }

    pub fn is_continuous_enabled(self: WorldId) bool {
        return C.b2World_IsContinuousEnabled(self.to_c());
    }

    pub fn set_restitution_threshold(self: WorldId, value: f32) void {
        C.b2World_SetRestitutionThreshold(self.to_c(), value);
    }

    pub fn get_restitution_threshold(self: WorldId) f32 {
        return C.b2World_GetRestitutionThreshold(self.to_c());
    }

    pub fn set_hit_event_threshold(self: WorldId, value: f32) void {
        C.b2World_SetHitEventThreshold(self.to_c(), value);
    }

    pub fn get_hit_event_threshold(self: WorldId) f32 {
        return C.b2World_GetHitEventThreshold(self.to_c());
    }

    pub fn set_contact_tuning(self: WorldId, hertz: f32, damping_ratio: f32, push_speed: f32) void {
        C.b2World_SetContactTuning(self.to_c(), hertz, damping_ratio, push_speed);
    }

    pub fn set_max_linear_speed(self: WorldId, maximum_speed: f32) void {
        C.b2World_SetMaxLinearSpeed(self.to_c(), maximum_speed);
    }

    pub fn get_max_linear_speed(self: WorldId) f32 {
        return C.b2World_GetMaxLinearSpeed(self.to_c());
    }

    pub fn get_awake_body_count(self: WorldId) c_int {
        return C.b2World_GetAwakeBodyCount(self.to_c());
    }

    pub fn get_profile(self: WorldId) Profile {
        return Profile.from_c(C.b2World_GetProfile(self.to_c()));
    }

    pub fn get_counters(self: WorldId) Counters {
        return Counters.from_c(C.b2World_GetCounters(self.to_c()));
    }

    pub fn get_max_capacity(self: WorldId) Capacity {
        return Capacity.from_c(C.b2World_GetMaxCapacity(self.to_c()));
    }

    pub fn get_state_hash(self: WorldId) u64 {
        return C.b2World_GetStateHash(self.to_c());
    }

    pub fn set_user_data(self: WorldId, user_data: ?*anyopaque) void {
        C.b2World_SetUserData(self.to_c(), user_data);
    }

    pub fn get_user_data(self: WorldId) ?*anyopaque {
        return C.b2World_GetUserData(self.to_c());
    }

    pub fn get_body_events(self: WorldId) BodyEvents {
        return BodyEvents.from_c(C.b2World_GetBodyEvents(self.to_c()));
    }

    pub fn get_sensor_events(self: WorldId) SensorEvents {
        return SensorEvents.from_c(C.b2World_GetSensorEvents(self.to_c()));
    }

    pub fn get_contact_events(self: WorldId) ContactEvents {
        return ContactEvents.from_c(C.b2World_GetContactEvents(self.to_c()));
    }

    pub fn get_joint_events(self: WorldId) JointEvents {
        return JointEvents.from_c(C.b2World_GetJointEvents(self.to_c()));
    }

    pub fn explode(self: WorldId, explosion: *const ExplosionDef) void {
        C.b2World_Explode(self.to_c(), explosion.to_c_ptr_const());
    }

    pub fn begin_step(self: WorldId, time_step: f32, sub_step_count: c_int) TaskBatch {
        return TaskBatch.from_c(C.b2World_BeginStep(self.to_c(), time_step, sub_step_count));
    }

    pub fn continue_step(self: WorldId) TaskBatch {
        return TaskBatch.from_c(C.b2World_ContinueStep(self.to_c()));
    }

    pub fn draw(self: WorldId, draw_config: *DebugDraw) void {
        C.b2World_Draw(self.to_c(), draw_config.to_c_ptr());
    }

    pub fn get_snapshot(self: WorldId, image: []u8) c_int {
        return C.b2World_GetSnapshot(self.to_c(), image.ptr, @intCast(image.len));
    }

    pub fn restore_from_snapshot(self: WorldId, image: []const u8) bool {
        return C.b2World_RestoreFromSnapshot(self.to_c(), image.ptr, @intCast(image.len));
    }

    pub fn dump_memory_stats(self: WorldId) void {
        C.b2World_DumpMemoryStats(self.to_c());
    }

    pub fn enable_restitution_propagation(self: WorldId, enabled: bool) void {
        C.b2World_EnableRestitutionPropagation(self.to_c(), enabled);
    }

    pub fn is_restitution_propagation_enabled(self: WorldId) bool {
        return C.b2World_IsRestitutionPropagationEnabled(self.to_c());
    }

    pub fn enable_sse2_fallback(self: WorldId, enabled: bool) void {
        C.b2World_EnableSSE2Fallback(self.to_c(), enabled);
    }

    pub fn enable_warm_starting(self: WorldId, enabled: bool) void {
        C.b2World_EnableWarmStarting(self.to_c(), enabled);
    }

    pub fn is_warm_starting_enabled(self: WorldId) bool {
        return C.b2World_IsWarmStartingEnabled(self.to_c());
    }

    pub fn set_contact_recycle_distance(self: WorldId, distance: f32) void {
        C.b2World_SetContactRecycleDistance(self.to_c(), distance);
    }

    pub fn get_contact_recycle_distance(self: WorldId) f32 {
        return C.b2World_GetContactRecycleDistance(self.to_c());
    }

    pub fn get_contact_tuning(self: WorldId) struct { hertz: f32, damping_ratio: f32, push_speed: f32 } {
        var hertz: f32 = 0;
        var damping_ratio: f32 = 0;
        var push_speed: f32 = 0;
        C.b2World_GetContactTuning(self.to_c(), &hertz, &damping_ratio, &push_speed);
        return .{ .hertz = hertz, .damping_ratio = damping_ratio, .push_speed = push_speed };
    }

    pub fn set_restitution_iterations(self: WorldId, iterations: c_int) void {
        C.b2World_SetRestitutionIterations(self.to_c(), iterations);
    }

    pub fn get_restitution_iterations(self: WorldId) c_int {
        return C.b2World_GetRestitutionIterations(self.to_c());
    }

    pub fn set_worker_count(self: WorldId, count: c_int) void {
        C.b2World_SetWorkerCount(self.to_c(), count);
    }

    pub fn get_worker_count(self: WorldId) c_int {
        return C.b2World_GetWorkerCount(self.to_c());
    }

    pub fn overlap_shape(self: WorldId, origin: Vec2, proxy: *const ShapeProxy, filter: QueryFilter, callback: ?*const C.b2OverlapResultCallbackFcn, context: ?*anyopaque) TreeStats {
        return TreeStats.from_c(C.b2World_OverlapShape(self.to_c(), Vec2Utils.to_c(origin), proxy.to_c_ptr_const(), filter.to_c(), callback, context));
    }

    pub fn cast_ray(self: WorldId, origin: Vec2, translation: Vec2, filter: QueryFilter, callback: ?*const C.b2CastResultCallbackFcn, context: ?*anyopaque) TreeStats {
        return TreeStats.from_c(C.b2World_CastRay(self.to_c(), Vec2Utils.to_c(origin), Vec2Utils.to_c(translation), filter.to_c(), callback, context));
    }

    pub fn cast_shape(self: WorldId, origin: Vec2, proxy: *const ShapeProxy, translation: Vec2, filter: QueryFilter, callback: ?*const C.b2CastResultCallbackFcn, context: ?*anyopaque) TreeStats {
        return TreeStats.from_c(C.b2World_CastShape(self.to_c(), Vec2Utils.to_c(origin), proxy.to_c_ptr_const(), Vec2Utils.to_c(translation), filter.to_c(), callback, context));
    }

    pub fn cast_mover(self: WorldId, origin: Vec2, mover: *const Capsule, translation: Vec2, filter: QueryFilter) f32 {
        return C.b2World_CastMover(self.to_c(), Vec2Utils.to_c(origin), mover.to_c_ptr_const(), Vec2Utils.to_c(translation), filter.to_c());
    }

    pub fn collide_mover(self: WorldId, origin: Vec2, mover: *const Capsule, filter: QueryFilter, callback: ?*const C.b2PlaneResultCallbackFcn, context: ?*anyopaque) void {
        C.b2World_CollideMover(self.to_c(), Vec2Utils.to_c(origin), mover.to_c_ptr_const(), filter.to_c(), callback, context);
    }

    pub fn rebuild_static_tree(self: WorldId) void {
        C.b2World_RebuildStaticTree(self.to_c());
    }

    pub fn set_custom_filter_callback(self: WorldId, callback: ?*const C.b2CustomFilterCallbackFcn, context: ?*anyopaque) void {
        C.b2World_SetCustomFilterCallback(self.to_c(), callback, context);
    }

    pub fn set_friction_callback(self: WorldId, callback: ?*const C.b2FrictionCallbackFcn) void {
        C.b2World_SetFrictionCallback(self.to_c(), callback);
    }

    pub fn set_restitution_callback(self: WorldId, callback: ?*const C.b2RestitutionCallbackFcn) void {
        C.b2World_SetRestitutionCallback(self.to_c(), callback);
    }

    pub fn set_pre_solve_callback(self: WorldId, pre_solve: ?*const C.b2PreSolveCallbackFcn, pre_continuous: ?*const C.b2PreContinuousCallbackFcn, context: ?*anyopaque) void {
        C.b2World_SetPreSolveCallback(self.to_c(), pre_solve, pre_continuous, context);
    }

    pub fn start_recording(self: WorldId, recording: ?*Recording) void {
        C.b2World_StartRecording(self.to_c(), if (recording) |value| value.to_c_ptr() else null);
    }

    pub fn stop_recording(self: WorldId) void {
        C.b2World_StopRecording(self.to_c());
    }

    pub fn create_from_snapshot(image: []const u8, worker_count: c_int) WorldId {
        return WorldId.from_c(C.b2CreateWorldFromSnapshot(image.ptr, @intCast(image.len), worker_count));
    }

    pub fn create_body(self: WorldId, def: *const BodyDef) BodyId {
        return BodyId.from_c(C.b2CreateBody(self.to_c(), def.to_c_ptr_const()));
    }

    pub fn cast_ray_closest(self: WorldId, origin: Vec2, translation: Vec2, filter: QueryFilter) RayResult {
        return RayResult.from_c(C.b2World_CastRayClosest(self.to_c(), Vec2Utils.to_c(origin), Vec2Utils.to_c(translation), filter.to_c()));
    }

    pub fn overlap_aabb(self: WorldId, origin: Vec2, aabb: AABB, filter: QueryFilter, callback: ?*const C.b2OverlapResultCallbackFcn, context: ?*anyopaque) TreeStats {
        return TreeStats.from_c(C.b2World_OverlapAABB(self.to_c(), Vec2Utils.to_c(origin), aabb.to_c(), filter.to_c(), callback, context));
    }
};

pub const BodyId = extern struct {
    index1: i32 = 0,
    world0: u16 = 0,
    generation: u16 = 0,

    pub const to_c = c_non_opaque_conversions(BodyId, C.b2BodyId).to_c;
    pub const from_c = c_non_opaque_conversions(BodyId, C.b2BodyId).from_c;

    pub fn is_null(self: BodyId) bool {
        return self.index1 == 0;
    }

    pub fn is_valid(self: BodyId) bool {
        return C.b2Body_IsValid(self.to_c());
    }

    pub fn destroy(self: BodyId) void {
        C.b2DestroyBody(self.to_c());
    }

    pub fn get_type(self: BodyId) BodyType {
        return BodyType.from_c(C.b2Body_GetType(self.to_c()));
    }

    pub fn set_type(self: BodyId, body_type: BodyType) void {
        C.b2Body_SetType(self.to_c(), body_type.to_c());
    }

    pub fn get_position(self: BodyId) Vec2 {
        return Vec2Utils.from_c(C.b2Body_GetPosition(self.to_c()));
    }

    pub fn get_rotation(self: BodyId) Rot {
        return Rot.from_c(C.b2Body_GetRotation(self.to_c()));
    }

    pub fn get_transform(self: BodyId) Transform {
        return Transform.from_c(C.b2Body_GetTransform(self.to_c()));
    }

    pub fn set_transform(self: BodyId, position: Vec2, rotation: Rot) void {
        C.b2Body_SetTransform(self.to_c(), Vec2Utils.to_c(position), rotation.to_c());
    }

    pub fn get_local_point(self: BodyId, world_point: Vec2) Vec2 {
        return Vec2Utils.from_c(C.b2Body_GetLocalPoint(self.to_c(), Vec2Utils.to_c(world_point)));
    }

    pub fn get_world_point(self: BodyId, local_point: Vec2) Vec2 {
        return Vec2Utils.from_c(C.b2Body_GetWorldPoint(self.to_c(), Vec2Utils.to_c(local_point)));
    }

    pub fn get_linear_velocity(self: BodyId) Vec2 {
        return Vec2Utils.from_c(C.b2Body_GetLinearVelocity(self.to_c()));
    }

    pub fn set_linear_velocity(self: BodyId, velocity: Vec2) void {
        C.b2Body_SetLinearVelocity(self.to_c(), Vec2Utils.to_c(velocity));
    }

    pub fn get_angular_velocity(self: BodyId) f32 {
        return C.b2Body_GetAngularVelocity(self.to_c());
    }

    pub fn set_angular_velocity(self: BodyId, velocity: f32) void {
        C.b2Body_SetAngularVelocity(self.to_c(), velocity);
    }

    pub fn apply_force(self: BodyId, force: Vec2, point: Vec2, wake: bool) void {
        C.b2Body_ApplyForce(self.to_c(), Vec2Utils.to_c(force), Vec2Utils.to_c(point), wake);
    }

    pub fn apply_force_to_center(self: BodyId, force: Vec2, wake: bool) void {
        C.b2Body_ApplyForceToCenter(self.to_c(), Vec2Utils.to_c(force), wake);
    }

    pub fn apply_torque(self: BodyId, torque: f32, wake: bool) void {
        C.b2Body_ApplyTorque(self.to_c(), torque, wake);
    }

    pub fn apply_linear_impulse(self: BodyId, impulse: Vec2, point: Vec2, wake: bool) void {
        C.b2Body_ApplyLinearImpulse(self.to_c(), Vec2Utils.to_c(impulse), Vec2Utils.to_c(point), wake);
    }

    pub fn apply_linear_impulse_to_center(self: BodyId, impulse: Vec2, wake: bool) void {
        C.b2Body_ApplyLinearImpulseToCenter(self.to_c(), Vec2Utils.to_c(impulse), wake);
    }

    pub fn apply_angular_impulse(self: BodyId, impulse: f32, wake: bool) void {
        C.b2Body_ApplyAngularImpulse(self.to_c(), impulse, wake);
    }

    pub fn get_mass(self: BodyId) f32 {
        return C.b2Body_GetMass(self.to_c());
    }

    pub fn get_rotational_inertia(self: BodyId) f32 {
        return C.b2Body_GetRotationalInertia(self.to_c());
    }

    pub fn get_local_center(self: BodyId) Vec2 {
        return Vec2Utils.from_c(C.b2Body_GetLocalCenter(self.to_c()));
    }

    pub fn get_world_center(self: BodyId) Vec2 {
        return Vec2Utils.from_c(C.b2Body_GetWorldCenter(self.to_c()));
    }

    pub fn get_mass_data(self: BodyId) MassData {
        return MassData.from_c(C.b2Body_GetMassData(self.to_c()));
    }

    pub fn set_mass_data(self: BodyId, data: MassData) void {
        C.b2Body_SetMassData(self.to_c(), data.to_c());
    }

    pub fn set_linear_damping(self: BodyId, damping: f32) void {
        C.b2Body_SetLinearDamping(self.to_c(), damping);
    }

    pub fn get_linear_damping(self: BodyId) f32 {
        return C.b2Body_GetLinearDamping(self.to_c());
    }

    pub fn set_angular_damping(self: BodyId, damping: f32) void {
        C.b2Body_SetAngularDamping(self.to_c(), damping);
    }

    pub fn get_angular_damping(self: BodyId) f32 {
        return C.b2Body_GetAngularDamping(self.to_c());
    }

    pub fn set_gravity_scale(self: BodyId, scale: f32) void {
        C.b2Body_SetGravityScale(self.to_c(), scale);
    }

    pub fn get_gravity_scale(self: BodyId) f32 {
        return C.b2Body_GetGravityScale(self.to_c());
    }

    pub fn is_awake(self: BodyId) bool {
        return C.b2Body_IsAwake(self.to_c());
    }

    pub fn set_awake(self: BodyId, awake: bool) void {
        C.b2Body_SetAwake(self.to_c(), awake);
    }

    pub fn set_fixed_rotation(self: BodyId, fixed_rotation: bool) void {
        C.b2Body_SetFixedRotation(self.to_c(), fixed_rotation);
    }

    pub fn is_fixed_rotation(self: BodyId) bool {
        return C.b2Body_IsFixedRotation(self.to_c());
    }

    pub fn set_bullet(self: BodyId, bullet: bool) void {
        C.b2Body_SetBullet(self.to_c(), bullet);
    }

    pub fn is_bullet(self: BodyId) bool {
        return C.b2Body_IsBullet(self.to_c());
    }

    pub fn get_world(self: BodyId) WorldId {
        return WorldId.from_c(C.b2Body_GetWorld(self.to_c()));
    }

    pub fn get_shape_count(self: BodyId) c_int {
        return C.b2Body_GetShapeCount(self.to_c());
    }

    pub fn get_shapes(self: BodyId, buffer: []ShapeId) []ShapeId {
        const count = C.b2Body_GetShapes(self.to_c(), @ptrCast(buffer.ptr), @intCast(buffer.len));
        return buffer[0..@intCast(count)];
    }

    pub fn get_joint_count(self: BodyId) c_int {
        return C.b2Body_GetJointCount(self.to_c());
    }

    pub fn get_joints(self: BodyId, buffer: []JointId) []JointId {
        const count = C.b2Body_GetJoints(self.to_c(), @ptrCast(buffer.ptr), @intCast(buffer.len));
        return buffer[0..@intCast(count)];
    }

    pub fn get_contact_capacity(self: BodyId) c_int {
        return C.b2Body_GetContactCapacity(self.to_c());
    }

    pub fn get_contact_data(self: BodyId, buffer: []ContactData) []ContactData {
        const count = C.b2Body_GetContactData(self.to_c(), @ptrCast(buffer.ptr), @intCast(buffer.len));
        return buffer[0..@intCast(count)];
    }

    pub fn compute_bounds(self: BodyId) AABB {
        return AABB.from_c(C.b2Body_ComputeBounds(self.to_c()));
    }

    pub fn create_circle_shape(self: BodyId, def: *const ShapeDef, circle: *const Circle) ShapeId {
        return ShapeId.from_c(C.b2CreateCircleShape(self.to_c(), def.to_c_ptr_const(), circle.to_c_ptr_const()));
    }

    pub fn clear_forces(self: BodyId) void {
        C.b2Body_ClearForces(self.to_c());
    }

    pub fn disable(self: BodyId) void {
        C.b2Body_Disable(self.to_c());
    }

    pub fn enable(self: BodyId) void {
        C.b2Body_Enable(self.to_c());
    }

    pub fn enable_contact_events(self: BodyId, enabled: bool) void {
        C.b2Body_EnableContactEvents(self.to_c(), enabled);
    }

    pub fn enable_contact_recycling(self: BodyId, enabled: bool) void {
        C.b2Body_EnableContactRecycling(self.to_c(), enabled);
    }

    pub fn enable_hit_events(self: BodyId, enabled: bool) void {
        C.b2Body_EnableHitEvents(self.to_c(), enabled);
    }

    pub fn enable_sleeping(self: BodyId, enabled: bool) void {
        C.b2Body_EnableSleeping(self.to_c(), enabled);
    }

    pub fn get_local_point_velocity(self: BodyId, local_point: Vec2) Vec2 {
        return Vec2Utils.from_c(C.b2Body_GetLocalPointVelocity(self.to_c(), Vec2Utils.to_c(local_point)));
    }

    pub fn get_world_point_velocity(self: BodyId, world_point: Vec2) Vec2 {
        return Vec2Utils.from_c(C.b2Body_GetWorldPointVelocity(self.to_c(), Vec2Utils.to_c(world_point)));
    }

    pub fn get_local_vector(self: BodyId, world_vector: Vec2) Vec2 {
        return Vec2Utils.from_c(C.b2Body_GetLocalVector(self.to_c(), Vec2Utils.to_c(world_vector)));
    }

    pub fn get_world_vector(self: BodyId, local_vector: Vec2) Vec2 {
        return Vec2Utils.from_c(C.b2Body_GetWorldVector(self.to_c(), Vec2Utils.to_c(local_vector)));
    }

    pub fn get_max_extent(self: BodyId) f32 {
        return C.b2Body_GetMaxExtent(self.to_c());
    }

    pub fn get_max_extent_from_origin(self: BodyId) f32 {
        return C.b2Body_GetMaxExtentFromOrigin(self.to_c());
    }

    pub fn get_min_extent(self: BodyId) f32 {
        return C.b2Body_GetMinExtent(self.to_c());
    }

    pub fn get_name(self: BodyId) ?[*:0]const u8 {
        return @ptrCast(C.b2Body_GetName(self.to_c()));
    }

    pub fn set_name(self: BodyId, name: [:0]const u8) void {
        C.b2Body_SetName(self.to_c(), name.ptr);
    }

    pub fn get_safety_factor(self: BodyId) f32 {
        return C.b2Body_GetSafetyFactor(self.to_c());
    }

    pub fn set_safety_factor(self: BodyId, safety_factor: f32) void {
        C.b2Body_SetSafetyFactor(self.to_c(), safety_factor);
    }

    pub fn get_sleep_threshold(self: BodyId) f32 {
        return C.b2Body_GetSleepThreshold(self.to_c());
    }

    pub fn set_sleep_threshold(self: BodyId, threshold: f32) void {
        C.b2Body_SetSleepThreshold(self.to_c(), threshold);
    }

    pub fn get_user_data(self: BodyId) ?*anyopaque {
        return C.b2Body_GetUserData(self.to_c());
    }

    pub fn set_user_data(self: BodyId, user_data: ?*anyopaque) void {
        C.b2Body_SetUserData(self.to_c(), user_data);
    }

    pub fn is_contact_recycling_enabled(self: BodyId) bool {
        return C.b2Body_IsContactRecyclingEnabled(self.to_c());
    }

    pub fn is_enabled(self: BodyId) bool {
        return C.b2Body_IsEnabled(self.to_c());
    }

    pub fn is_sleeping_enabled(self: BodyId) bool {
        return C.b2Body_IsSleepingEnabled(self.to_c());
    }

    pub fn set_target_transform(self: BodyId, target: WorldTransform, time_step: f32, wake: bool) void {
        C.b2Body_SetTargetTransform(self.to_c(), target.to_c(), time_step, wake);
    }

    pub fn update_mass_from_shapes(self: BodyId) void {
        C.b2Body_UpdateMassFromShapes(self.to_c());
    }

    pub fn wake_touching(self: BodyId) void {
        C.b2Body_WakeTouching(self.to_c());
    }

    pub fn create_chain_segment_shape(self: BodyId, def: *const ShapeDef, segment: *const ChainSegment) ShapeId {
        return ShapeId.from_c(C.b2CreateChainSegmentShape(self.to_c(), def.to_c_ptr_const(), segment.to_c_ptr_const()));
    }

    pub fn create_capsule_shape(self: BodyId, def: *const ShapeDef, capsule: *const Capsule) ShapeId {
        return ShapeId.from_c(C.b2CreateCapsuleShape(self.to_c(), def.to_c_ptr_const(), capsule.to_c_ptr_const()));
    }

    pub fn create_segment_shape(self: BodyId, def: *const ShapeDef, segment: *const Segment) ShapeId {
        return ShapeId.from_c(C.b2CreateSegmentShape(self.to_c(), def.to_c_ptr_const(), segment.to_c_ptr_const()));
    }

    pub fn create_polygon_shape(self: BodyId, def: *const ShapeDef, polygon: *const Polygon) ShapeId {
        return ShapeId.from_c(C.b2CreatePolygonShape(self.to_c(), def.to_c_ptr_const(), polygon.to_c_ptr_const()));
    }

    pub fn create_chain(self: BodyId, def: *const ChainDef) ChainId {
        return ChainId.from_c(C.b2CreateChain(self.to_c(), def.to_c_ptr_const()));
    }
};

pub const ShapeId = extern struct {
    index1: i32 = 0,
    world0: u16 = 0,
    generation: u16 = 0,

    pub const to_c = c_non_opaque_conversions(ShapeId, C.b2ShapeId).to_c;
    pub const from_c = c_non_opaque_conversions(ShapeId, C.b2ShapeId).from_c;

    pub fn is_null(self: ShapeId) bool {
        return self.index1 == 0;
    }

    pub fn is_valid(self: ShapeId) bool {
        return C.b2Shape_IsValid(self.to_c());
    }

    pub fn destroy(self: ShapeId, update_body_mass: bool) void {
        C.b2DestroyShape(self.to_c(), update_body_mass);
    }

    pub fn get_type(self: ShapeId) ShapeType {
        return ShapeType.from_c(C.b2Shape_GetType(self.to_c()));
    }

    pub fn get_body(self: ShapeId) BodyId {
        return BodyId.from_c(C.b2Shape_GetBody(self.to_c()));
    }

    pub fn get_world(self: ShapeId) WorldId {
        return WorldId.from_c(C.b2Shape_GetWorld(self.to_c()));
    }

    pub fn is_sensor(self: ShapeId) bool {
        return C.b2Shape_IsSensor(self.to_c());
    }

    pub fn set_density(self: ShapeId, density: f32, update_body_mass: bool) void {
        C.b2Shape_SetDensity(self.to_c(), density, update_body_mass);
    }

    pub fn get_density(self: ShapeId) f32 {
        return C.b2Shape_GetDensity(self.to_c());
    }

    pub fn set_friction(self: ShapeId, friction: f32) void {
        C.b2Shape_SetFriction(self.to_c(), friction);
    }

    pub fn get_friction(self: ShapeId) f32 {
        return C.b2Shape_GetFriction(self.to_c());
    }

    pub fn set_restitution(self: ShapeId, restitution: f32) void {
        C.b2Shape_SetRestitution(self.to_c(), restitution);
    }

    pub fn get_restitution(self: ShapeId) f32 {
        return C.b2Shape_GetRestitution(self.to_c());
    }

    pub fn set_filter(self: ShapeId, filter: Filter) void {
        C.b2Shape_SetFilter(self.to_c(), filter.to_c());
    }

    pub fn get_filter(self: ShapeId) Filter {
        return Filter.from_c(C.b2Shape_GetFilter(self.to_c()));
    }

    pub fn test_point(self: ShapeId, point: Vec2) bool {
        return C.b2Shape_TestPoint(self.to_c(), Vec2Utils.to_c(point));
    }

    pub fn cast_ray(self: ShapeId, origin: Vec2, translation: Vec2) WorldCastOutput {
        return WorldCastOutput.from_c(C.b2Shape_CastRay(self.to_c(), Vec2Utils.to_c(origin), Vec2Utils.to_c(translation)));
    }

    pub fn get_circle(self: ShapeId) Circle {
        return Circle.from_c(C.b2Shape_GetCircle(self.to_c()));
    }

    pub fn get_capsule(self: ShapeId) Capsule {
        return Capsule.from_c(C.b2Shape_GetCapsule(self.to_c()));
    }

    pub fn get_segment(self: ShapeId) Segment {
        return Segment.from_c(C.b2Shape_GetSegment(self.to_c()));
    }

    pub fn get_polygon(self: ShapeId) Polygon {
        return Polygon.from_c(C.b2Shape_GetPolygon(self.to_c()));
    }

    pub fn get_bounds(self: ShapeId) AABB {
        return AABB.from_c(C.b2Shape_GetBounds(self.to_c()));
    }

    pub fn compute_mass_data(self: ShapeId) MassData {
        return MassData.from_c(C.b2Shape_ComputeMassData(self.to_c()));
    }

    pub fn get_closest_point(self: ShapeId, target: Vec2) Vec2 {
        return Vec2Utils.from_c(C.b2Shape_GetClosestPoint(self.to_c(), Vec2Utils.to_c(target)));
    }

    pub fn apply_wind(self: ShapeId, wind: Vec2, drag: f32, lift: f32, wake: bool) void {
        C.b2Shape_ApplyWind(self.to_c(), Vec2Utils.to_c(wind), drag, lift, wake);
    }

    pub fn are_contact_events_enabled(self: ShapeId) bool {
        return C.b2Shape_AreContactEventsEnabled(self.to_c());
    }

    pub fn are_hit_events_enabled(self: ShapeId) bool {
        return C.b2Shape_AreHitEventsEnabled(self.to_c());
    }

    pub fn are_pre_solve_events_enabled(self: ShapeId) bool {
        return C.b2Shape_ArePreSolveEventsEnabled(self.to_c());
    }

    pub fn are_sensor_events_enabled(self: ShapeId) bool {
        return C.b2Shape_AreSensorEventsEnabled(self.to_c());
    }

    pub fn enable_contact_events(self: ShapeId, enabled: bool) void {
        C.b2Shape_EnableContactEvents(self.to_c(), enabled);
    }

    pub fn enable_hit_events(self: ShapeId, enabled: bool) void {
        C.b2Shape_EnableHitEvents(self.to_c(), enabled);
    }

    pub fn enable_pre_solve_events(self: ShapeId, enabled: bool) void {
        C.b2Shape_EnablePreSolveEvents(self.to_c(), enabled);
    }

    pub fn enable_sensor_events(self: ShapeId, enabled: bool) void {
        C.b2Shape_EnableSensorEvents(self.to_c(), enabled);
    }

    pub fn get_chain_segment(self: ShapeId) ChainSegment {
        return ChainSegment.from_c(C.b2Shape_GetChainSegment(self.to_c()));
    }

    pub fn get_contact_capacity(self: ShapeId) c_int {
        return C.b2Shape_GetContactCapacity(self.to_c());
    }

    pub fn get_contact_data(self: ShapeId, buffer: []ContactData) []ContactData {
        const count = C.b2Shape_GetContactData(self.to_c(), @ptrCast(buffer.ptr), @intCast(buffer.len));
        return buffer[0..@intCast(count)];
    }

    pub fn get_parent_chain(self: ShapeId) ChainId {
        return ChainId.from_c(C.b2Shape_GetParentChain(self.to_c()));
    }

    pub fn get_sensor_capacity(self: ShapeId) c_int {
        return C.b2Shape_GetSensorCapacity(self.to_c());
    }

    pub fn get_sensor_data(self: ShapeId, buffer: []ShapeId) []ShapeId {
        const count = C.b2Shape_GetSensorData(self.to_c(), @ptrCast(buffer.ptr), @intCast(buffer.len));
        return buffer[0..@intCast(count)];
    }

    pub fn get_surface_material(self: ShapeId) SurfaceMaterial {
        return SurfaceMaterial.from_c(C.b2Shape_GetSurfaceMaterial(self.to_c()));
    }

    pub fn set_surface_material(self: ShapeId, material: *const SurfaceMaterial) void {
        C.b2Shape_SetSurfaceMaterial(self.to_c(), @ptrCast(material));
    }

    pub fn get_user_data(self: ShapeId) ?*anyopaque {
        return C.b2Shape_GetUserData(self.to_c());
    }

    pub fn set_user_data(self: ShapeId, user_data: ?*anyopaque) void {
        C.b2Shape_SetUserData(self.to_c(), user_data);
    }

    pub fn get_user_material(self: ShapeId) u64 {
        return C.b2Shape_GetUserMaterial(self.to_c());
    }

    pub fn set_user_material(self: ShapeId, material: u64) void {
        C.b2Shape_SetUserMaterial(self.to_c(), material);
    }

    pub fn set_capsule(self: ShapeId, capsule: *const Capsule) void {
        C.b2Shape_SetCapsule(self.to_c(), capsule.to_c_ptr_const());
    }

    pub fn set_chain_segment(self: ShapeId, segment: *const ChainSegment) void {
        C.b2Shape_SetChainSegment(self.to_c(), segment.to_c_ptr_const());
    }

    pub fn set_circle(self: ShapeId, circle: *const Circle) void {
        C.b2Shape_SetCircle(self.to_c(), circle.to_c_ptr_const());
    }

    pub fn set_polygon(self: ShapeId, polygon: *const Polygon) void {
        C.b2Shape_SetPolygon(self.to_c(), polygon.to_c_ptr_const());
    }

    pub fn set_segment(self: ShapeId, segment: *const Segment) void {
        C.b2Shape_SetSegment(self.to_c(), segment.to_c_ptr_const());
    }
};

pub const ChainId = extern struct {
    index1: i32 = 0,
    world0: u16 = 0,
    generation: u16 = 0,

    pub const to_c = c_non_opaque_conversions(ChainId, C.b2ChainId).to_c;
    pub const from_c = c_non_opaque_conversions(ChainId, C.b2ChainId).from_c;

    pub fn is_null(self: ChainId) bool {
        return self.index1 == 0;
    }

    pub fn is_valid(self: ChainId) bool {
        return C.b2Chain_IsValid(self.to_c());
    }

    pub fn destroy(self: ChainId) void {
        C.b2DestroyChain(self.to_c());
    }

    pub fn get_world(self: ChainId) WorldId {
        return WorldId.from_c(C.b2Chain_GetWorld(self.to_c()));
    }

    pub fn get_segment_count(self: ChainId) c_int {
        return C.b2Chain_GetSegmentCount(self.to_c());
    }

    pub fn get_segments(self: ChainId, buffer: []ShapeId) []ShapeId {
        const count = C.b2Chain_GetSegments(self.to_c(), @ptrCast(buffer.ptr), @intCast(buffer.len));
        return buffer[0..@intCast(count)];
    }

    pub fn get_surface_material(self: ChainId, segment_index: c_int) SurfaceMaterial {
        return SurfaceMaterial.from_c(C.b2Chain_GetSurfaceMaterial(self.to_c(), segment_index));
    }

    pub fn set_surface_material(self: ChainId, material: *const SurfaceMaterial, segment_index: c_int) void {
        C.b2Chain_SetSurfaceMaterial(self.to_c(), @ptrCast(material), segment_index);
    }

    pub fn set_all_surface_materials(self: ChainId, material: *const SurfaceMaterial) void {
        C.b2Chain_SetAllSurfaceMaterials(self.to_c(), @ptrCast(material));
    }
};

pub const JointId = extern struct {
    index1: i32 = 0,
    world0: u16 = 0,
    generation: u16 = 0,

    pub const to_c = c_non_opaque_conversions(JointId, C.b2JointId).to_c;
    pub const from_c = c_non_opaque_conversions(JointId, C.b2JointId).from_c;

    pub fn is_null(self: JointId) bool {
        return self.index1 == 0;
    }

    pub fn is_valid(self: JointId) bool {
        return C.b2Joint_IsValid(self.to_c());
    }

    pub fn destroy(self: JointId) void {
        C.b2DestroyJoint(self.to_c());
    }

    pub fn get_type(self: JointId) JointType {
        return JointType.from_c(C.b2Joint_GetType(self.to_c()));
    }

    pub fn get_body_a(self: JointId) BodyId {
        return BodyId.from_c(C.b2Joint_GetBodyA(self.to_c()));
    }

    pub fn get_body_b(self: JointId) BodyId {
        return BodyId.from_c(C.b2Joint_GetBodyB(self.to_c()));
    }

    pub fn get_world(self: JointId) WorldId {
        return WorldId.from_c(C.b2Joint_GetWorld(self.to_c()));
    }

    pub fn set_collide_connected(self: JointId, should_collide: bool) void {
        C.b2Joint_SetCollideConnected(self.to_c(), should_collide);
    }

    pub fn get_collide_connected(self: JointId) bool {
        return C.b2Joint_GetCollideConnected(self.to_c());
    }

    pub fn wake_bodies(self: JointId) void {
        C.b2Joint_WakeBodies(self.to_c());
    }

    pub fn get_constraint_force(self: JointId) Vec2 {
        return Vec2Utils.from_c(C.b2Joint_GetConstraintForce(self.to_c()));
    }

    pub fn get_constraint_torque(self: JointId) f32 {
        return C.b2Joint_GetConstraintTorque(self.to_c());
    }

    pub fn create_distance(world: WorldId, def: *const DistanceJointDef) JointId {
        return JointId.from_c(C.b2CreateDistanceJoint(world.to_c(), def.to_c_ptr_const()));
    }

    pub fn create_filter(world: WorldId, def: *const FilterJointDef) JointId {
        return JointId.from_c(C.b2CreateFilterJoint(world.to_c(), def.to_c_ptr_const()));
    }

    pub fn create_revolute(world: WorldId, def: *const RevoluteJointDef) JointId {
        return JointId.from_c(C.b2CreateRevoluteJoint(world.to_c(), def.to_c_ptr_const()));
    }

    pub fn create_weld(world: WorldId, def: *const WeldJointDef) JointId {
        return JointId.from_c(C.b2CreateWeldJoint(world.to_c(), def.to_c_ptr_const()));
    }

    pub fn create_motor(world: WorldId, def: *const MotorJointDef) JointId {
        return JointId.from_c(C.b2CreateMotorJoint(world.to_c(), def.to_c_ptr_const()));
    }

    pub fn create_mover(world: WorldId, def: *const MoverJointDef) JointId {
        return JointId.from_c(C.b2CreateMoverJoint(world.to_c(), def.to_c_ptr_const()));
    }

    pub fn create_pogo(world: WorldId, def: *const PogoJointDef) JointId {
        return JointId.from_c(C.b2CreatePogoJoint(world.to_c(), def.to_c_ptr_const()));
    }

    pub fn create_prismatic(world: WorldId, def: *const PrismaticJointDef) JointId {
        return JointId.from_c(C.b2CreatePrismaticJoint(world.to_c(), def.to_c_ptr_const()));
    }

    pub fn create_wheel(world: WorldId, def: *const WheelJointDef) JointId {
        return JointId.from_c(C.b2CreateWheelJoint(world.to_c(), def.to_c_ptr_const()));
    }

    pub fn create_motion_lock(world: WorldId, def: *const MotionLockJointDef) JointId {
        return JointId.from_c(C.b2CreateMotionLockJoint(world.to_c(), def.to_c_ptr_const()));
    }

    pub fn revolute_enable_motor(self: JointId, enabled: bool) void {
        C.b2RevoluteJoint_EnableMotor(self.to_c(), enabled);
    }

    pub fn revolute_set_target_motor_speed(self: JointId, speed: f32) void {
        C.b2RevoluteJoint_SetTargetMotorSpeed(self.to_c(), speed);
    }

    pub fn revolute_set_max_motor_torque(self: JointId, torque: f32) void {
        C.b2RevoluteJoint_SetMaxMotorTorque(self.to_c(), torque);
    }

    pub fn revolute_enable_limit(self: JointId, enabled: bool) void {
        C.b2RevoluteJoint_EnableLimit(self.to_c(), enabled);
    }

    pub fn revolute_set_limits(self: JointId, lower: f32, upper: f32) void {
        C.b2RevoluteJoint_SetLimits(self.to_c(), lower, upper);
    }

    pub fn revolute_get_current_angle(self: JointId) f32 {
        return C.b2RevoluteJoint_GetCurrentAngle(self.to_c());
    }

    pub fn distance_enable_spring(self: JointId, enabled: bool) void {
        C.b2DistanceJoint_EnableSpring(self.to_c(), enabled);
    }

    pub fn distance_set_spring_hertz(self: JointId, hertz: f32) void {
        C.b2DistanceJoint_SetSpringHertz(self.to_c(), hertz);
    }

    pub fn distance_set_spring_damping_ratio(self: JointId, ratio: f32) void {
        C.b2DistanceJoint_SetSpringDampingRatio(self.to_c(), ratio);
    }

    pub fn distance_get_current_length(self: JointId) f32 {
        return C.b2DistanceJoint_GetCurrentLength(self.to_c());
    }

    pub fn get_angular_separation(self: JointId) f32 {
        return C.b2Joint_GetAngularSeparation(self.to_c());
    }

    pub fn get_linear_separation(self: JointId) f32 {
        return C.b2Joint_GetLinearSeparation(self.to_c());
    }

    pub fn get_constraint_tuning(self: JointId) struct { hertz: f32, damping_ratio: f32 } {
        var hertz: f32 = 0;
        var damping_ratio: f32 = 0;
        C.b2Joint_GetConstraintTuning(self.to_c(), &hertz, &damping_ratio);
        return .{ .hertz = hertz, .damping_ratio = damping_ratio };
    }

    pub fn set_constraint_tuning(self: JointId, hertz: f32, damping_ratio: f32) void {
        C.b2Joint_SetConstraintTuning(self.to_c(), hertz, damping_ratio);
    }

    pub fn get_force_threshold(self: JointId) f32 {
        return C.b2Joint_GetForceThreshold(self.to_c());
    }

    pub fn set_force_threshold(self: JointId, threshold: f32) void {
        C.b2Joint_SetForceThreshold(self.to_c(), threshold);
    }

    pub fn get_torque_threshold(self: JointId) f32 {
        return C.b2Joint_GetTorqueThreshold(self.to_c());
    }

    pub fn set_torque_threshold(self: JointId, threshold: f32) void {
        C.b2Joint_SetTorqueThreshold(self.to_c(), threshold);
    }

    pub fn get_local_frame_a(self: JointId) Transform {
        return Transform.from_c(C.b2Joint_GetLocalFrameA(self.to_c()));
    }

    pub fn set_local_frame_a(self: JointId, frame: Transform) void {
        C.b2Joint_SetLocalFrameA(self.to_c(), frame.to_c());
    }

    pub fn get_local_frame_b(self: JointId) Transform {
        return Transform.from_c(C.b2Joint_GetLocalFrameB(self.to_c()));
    }

    pub fn set_local_frame_b(self: JointId, frame: Transform) void {
        C.b2Joint_SetLocalFrameB(self.to_c(), frame.to_c());
    }

    pub fn get_user_data(self: JointId) ?*anyopaque {
        return C.b2Joint_GetUserData(self.to_c());
    }

    pub fn set_user_data(self: JointId, user_data: ?*anyopaque) void {
        C.b2Joint_SetUserData(self.to_c(), user_data);
    }

    pub fn distance_enable_limit(self: JointId, enabled: bool) void {
        C.b2DistanceJoint_EnableLimit(self.to_c(), enabled);
    }

    pub fn distance_is_limit_enabled(self: JointId) bool {
        return C.b2DistanceJoint_IsLimitEnabled(self.to_c());
    }

    pub fn distance_set_limits(self: JointId, min_length: f32, max_length: f32) void {
        C.b2DistanceJoint_SetLimits(self.to_c(), min_length, max_length);
    }

    pub fn distance_get_lower_limit(self: JointId) f32 {
        return C.b2DistanceJoint_GetLowerLimit(self.to_c());
    }

    pub fn distance_get_upper_limit(self: JointId) f32 {
        return C.b2DistanceJoint_GetUpperLimit(self.to_c());
    }

    pub fn distance_enable_motor(self: JointId, enabled: bool) void {
        C.b2DistanceJoint_EnableMotor(self.to_c(), enabled);
    }

    pub fn distance_is_motor_enabled(self: JointId) bool {
        return C.b2DistanceJoint_IsMotorEnabled(self.to_c());
    }

    pub fn distance_set_target_motor_speed(self: JointId, speed: f32) void {
        C.b2DistanceJoint_SetTargetMotorSpeed(self.to_c(), speed);
    }

    pub fn distance_get_target_motor_speed(self: JointId) f32 {
        return C.b2DistanceJoint_GetTargetMotorSpeed(self.to_c());
    }

    pub fn distance_set_max_motor_force(self: JointId, force: f32) void {
        C.b2DistanceJoint_SetMaxMotorForce(self.to_c(), force);
    }

    pub fn distance_get_max_motor_force(self: JointId) f32 {
        return C.b2DistanceJoint_GetMaxMotorForce(self.to_c());
    }

    pub fn distance_get_current_motor_force(self: JointId) f32 {
        return C.b2DistanceJoint_GetCurrentMotorForce(self.to_c());
    }

    pub fn distance_get_rest_length(self: JointId) f32 {
        return C.b2DistanceJoint_GetRestLength(self.to_c());
    }

    pub fn distance_set_rest_length(self: JointId, length: f32) void {
        C.b2DistanceJoint_SetRestLength(self.to_c(), length);
    }

    pub fn distance_is_spring_enabled(self: JointId) bool {
        return C.b2DistanceJoint_IsSpringEnabled(self.to_c());
    }

    pub fn distance_get_spring_hertz(self: JointId) f32 {
        return C.b2DistanceJoint_GetSpringHertz(self.to_c());
    }

    pub fn distance_get_spring_damping_ratio(self: JointId) f32 {
        return C.b2DistanceJoint_GetSpringDampingRatio(self.to_c());
    }

    pub fn distance_set_spring_force_range(self: JointId, lower_force: f32, upper_force: f32) void {
        C.b2DistanceJoint_SetSpringForceRange(self.to_c(), lower_force, upper_force);
    }

    pub fn distance_get_spring_force_range(self: JointId) struct { lower_force: f32, upper_force: f32 } {
        var lower_force: f32 = 0;
        var upper_force: f32 = 0;
        C.b2DistanceJoint_GetSpringForceRange(self.to_c(), &lower_force, &upper_force);
        return .{ .lower_force = lower_force, .upper_force = upper_force };
    }

    pub fn distance_get_spring_force(self: JointId) f32 {
        return C.b2DistanceJoint_GetSpringForce(self.to_c());
    }

    pub fn motor_set_linear_velocity(self: JointId, velocity: Vec2) void {
        C.b2MotorJoint_SetLinearVelocity(self.to_c(), Vec2Utils.to_c(velocity));
    }

    pub fn motor_get_linear_velocity(self: JointId) Vec2 {
        return Vec2Utils.from_c(C.b2MotorJoint_GetLinearVelocity(self.to_c()));
    }

    pub fn motor_set_angular_velocity(self: JointId, velocity: f32) void {
        C.b2MotorJoint_SetAngularVelocity(self.to_c(), velocity);
    }

    pub fn motor_get_angular_velocity(self: JointId) f32 {
        return C.b2MotorJoint_GetAngularVelocity(self.to_c());
    }

    pub fn motor_set_max_velocity_force(self: JointId, force: f32) void {
        C.b2MotorJoint_SetMaxVelocityForce(self.to_c(), force);
    }

    pub fn motor_get_max_velocity_force(self: JointId) f32 {
        return C.b2MotorJoint_GetMaxVelocityForce(self.to_c());
    }

    pub fn motor_set_max_velocity_torque(self: JointId, torque: f32) void {
        C.b2MotorJoint_SetMaxVelocityTorque(self.to_c(), torque);
    }

    pub fn motor_get_max_velocity_torque(self: JointId) f32 {
        return C.b2MotorJoint_GetMaxVelocityTorque(self.to_c());
    }

    pub fn motor_set_linear_hertz(self: JointId, hertz: f32) void {
        C.b2MotorJoint_SetLinearHertz(self.to_c(), hertz);
    }

    pub fn motor_get_linear_hertz(self: JointId) f32 {
        return C.b2MotorJoint_GetLinearHertz(self.to_c());
    }

    pub fn motor_set_linear_damping_ratio(self: JointId, damping: f32) void {
        C.b2MotorJoint_SetLinearDampingRatio(self.to_c(), damping);
    }

    pub fn motor_get_linear_damping_ratio(self: JointId) f32 {
        return C.b2MotorJoint_GetLinearDampingRatio(self.to_c());
    }

    pub fn motor_set_angular_hertz(self: JointId, hertz: f32) void {
        C.b2MotorJoint_SetAngularHertz(self.to_c(), hertz);
    }

    pub fn motor_get_angular_hertz(self: JointId) f32 {
        return C.b2MotorJoint_GetAngularHertz(self.to_c());
    }

    pub fn motor_set_angular_damping_ratio(self: JointId, damping: f32) void {
        C.b2MotorJoint_SetAngularDampingRatio(self.to_c(), damping);
    }

    pub fn motor_get_angular_damping_ratio(self: JointId) f32 {
        return C.b2MotorJoint_GetAngularDampingRatio(self.to_c());
    }

    pub fn motor_set_max_spring_force(self: JointId, force: f32) void {
        C.b2MotorJoint_SetMaxSpringForce(self.to_c(), force);
    }

    pub fn motor_get_max_spring_force(self: JointId) f32 {
        return C.b2MotorJoint_GetMaxSpringForce(self.to_c());
    }

    pub fn motor_set_max_spring_torque(self: JointId, torque: f32) void {
        C.b2MotorJoint_SetMaxSpringTorque(self.to_c(), torque);
    }

    pub fn motor_get_max_spring_torque(self: JointId) f32 {
        return C.b2MotorJoint_GetMaxSpringTorque(self.to_c());
    }

    pub fn mover_set_linear_velocity(self: JointId, velocity: Vec2) void {
        C.b2MoverJoint_SetLinearVelocity(self.to_c(), Vec2Utils.to_c(velocity));
    }

    pub fn mover_get_linear_velocity(self: JointId) Vec2 {
        return Vec2Utils.from_c(C.b2MoverJoint_GetLinearVelocity(self.to_c()));
    }

    pub fn mover_set_max_velocity_force(self: JointId, force: Vec2) void {
        C.b2MoverJoint_SetMaxVelocityForce(self.to_c(), Vec2Utils.to_c(force));
    }

    pub fn mover_get_max_velocity_force(self: JointId) Vec2 {
        return Vec2Utils.from_c(C.b2MoverJoint_GetMaxVelocityForce(self.to_c()));
    }

    pub fn pogo_set_rest_length(self: JointId, length: f32) void {
        C.b2PogoJoint_SetRestLength(self.to_c(), length);
    }

    pub fn pogo_get_rest_length(self: JointId) f32 {
        return C.b2PogoJoint_GetRestLength(self.to_c());
    }

    pub fn pogo_set_spring_hertz(self: JointId, hertz: f32) void {
        C.b2PogoJoint_SetSpringHertz(self.to_c(), hertz);
    }

    pub fn pogo_get_spring_hertz(self: JointId) f32 {
        return C.b2PogoJoint_GetSpringHertz(self.to_c());
    }

    pub fn pogo_set_spring_damping_ratio(self: JointId, ratio: f32) void {
        C.b2PogoJoint_SetSpringDampingRatio(self.to_c(), ratio);
    }

    pub fn pogo_get_spring_damping_ratio(self: JointId) f32 {
        return C.b2PogoJoint_GetSpringDampingRatio(self.to_c());
    }

    pub fn pogo_get_current_length(self: JointId) f32 {
        return C.b2PogoJoint_GetCurrentLength(self.to_c());
    }

    pub fn pogo_get_current_speed(self: JointId) f32 {
        return C.b2PogoJoint_GetCurrentSpeed(self.to_c());
    }

    pub fn pogo_get_impulse(self: JointId) f32 {
        return C.b2PogoJoint_GetImpulse(self.to_c());
    }

    pub fn prismatic_enable_spring(self: JointId, enabled: bool) void {
        C.b2PrismaticJoint_EnableSpring(self.to_c(), enabled);
    }

    pub fn prismatic_is_spring_enabled(self: JointId) bool {
        return C.b2PrismaticJoint_IsSpringEnabled(self.to_c());
    }

    pub fn prismatic_set_spring_hertz(self: JointId, hertz: f32) void {
        C.b2PrismaticJoint_SetSpringHertz(self.to_c(), hertz);
    }

    pub fn prismatic_get_spring_hertz(self: JointId) f32 {
        return C.b2PrismaticJoint_GetSpringHertz(self.to_c());
    }

    pub fn prismatic_set_spring_damping_ratio(self: JointId, ratio: f32) void {
        C.b2PrismaticJoint_SetSpringDampingRatio(self.to_c(), ratio);
    }

    pub fn prismatic_get_spring_damping_ratio(self: JointId) f32 {
        return C.b2PrismaticJoint_GetSpringDampingRatio(self.to_c());
    }

    pub fn prismatic_set_target_translation(self: JointId, translation: f32) void {
        C.b2PrismaticJoint_SetTargetTranslation(self.to_c(), translation);
    }

    pub fn prismatic_get_target_translation(self: JointId) f32 {
        return C.b2PrismaticJoint_GetTargetTranslation(self.to_c());
    }

    pub fn prismatic_enable_limit(self: JointId, enabled: bool) void {
        C.b2PrismaticJoint_EnableLimit(self.to_c(), enabled);
    }

    pub fn prismatic_is_limit_enabled(self: JointId) bool {
        return C.b2PrismaticJoint_IsLimitEnabled(self.to_c());
    }

    pub fn prismatic_get_lower_limit(self: JointId) f32 {
        return C.b2PrismaticJoint_GetLowerLimit(self.to_c());
    }

    pub fn prismatic_get_upper_limit(self: JointId) f32 {
        return C.b2PrismaticJoint_GetUpperLimit(self.to_c());
    }

    pub fn prismatic_set_limits(self: JointId, lower: f32, upper: f32) void {
        C.b2PrismaticJoint_SetLimits(self.to_c(), lower, upper);
    }

    pub fn prismatic_enable_motor(self: JointId, enabled: bool) void {
        C.b2PrismaticJoint_EnableMotor(self.to_c(), enabled);
    }

    pub fn prismatic_is_motor_enabled(self: JointId) bool {
        return C.b2PrismaticJoint_IsMotorEnabled(self.to_c());
    }

    pub fn prismatic_set_target_motor_speed(self: JointId, speed: f32) void {
        C.b2PrismaticJoint_SetTargetMotorSpeed(self.to_c(), speed);
    }

    pub fn prismatic_get_target_motor_speed(self: JointId) f32 {
        return C.b2PrismaticJoint_GetTargetMotorSpeed(self.to_c());
    }

    pub fn prismatic_set_max_motor_force(self: JointId, force: f32) void {
        C.b2PrismaticJoint_SetMaxMotorForce(self.to_c(), force);
    }

    pub fn prismatic_get_max_motor_force(self: JointId) f32 {
        return C.b2PrismaticJoint_GetMaxMotorForce(self.to_c());
    }

    pub fn prismatic_get_current_translation(self: JointId) f32 {
        return C.b2PrismaticJoint_GetCurrentTranslation(self.to_c());
    }

    pub fn prismatic_get_current_speed(self: JointId) f32 {
        return C.b2PrismaticJoint_GetCurrentSpeed(self.to_c());
    }

    pub fn prismatic_get_current_motor_force(self: JointId) f32 {
        return C.b2PrismaticJoint_GetCurrentMotorForce(self.to_c());
    }

    pub fn revolute_enable_spring(self: JointId, enabled: bool) void {
        C.b2RevoluteJoint_EnableSpring(self.to_c(), enabled);
    }

    pub fn revolute_is_spring_enabled(self: JointId) bool {
        return C.b2RevoluteJoint_IsSpringEnabled(self.to_c());
    }

    pub fn revolute_set_spring_hertz(self: JointId, hertz: f32) void {
        C.b2RevoluteJoint_SetSpringHertz(self.to_c(), hertz);
    }

    pub fn revolute_get_spring_hertz(self: JointId) f32 {
        return C.b2RevoluteJoint_GetSpringHertz(self.to_c());
    }

    pub fn revolute_set_spring_damping_ratio(self: JointId, ratio: f32) void {
        C.b2RevoluteJoint_SetSpringDampingRatio(self.to_c(), ratio);
    }

    pub fn revolute_get_spring_damping_ratio(self: JointId) f32 {
        return C.b2RevoluteJoint_GetSpringDampingRatio(self.to_c());
    }

    pub fn revolute_set_target_angle(self: JointId, angle: f32) void {
        C.b2RevoluteJoint_SetTargetAngle(self.to_c(), angle);
    }

    pub fn revolute_get_target_angle(self: JointId) f32 {
        return C.b2RevoluteJoint_GetTargetAngle(self.to_c());
    }

    pub fn revolute_is_limit_enabled(self: JointId) bool {
        return C.b2RevoluteJoint_IsLimitEnabled(self.to_c());
    }

    pub fn revolute_get_lower_limit(self: JointId) f32 {
        return C.b2RevoluteJoint_GetLowerLimit(self.to_c());
    }

    pub fn revolute_get_upper_limit(self: JointId) f32 {
        return C.b2RevoluteJoint_GetUpperLimit(self.to_c());
    }

    pub fn revolute_is_motor_enabled(self: JointId) bool {
        return C.b2RevoluteJoint_IsMotorEnabled(self.to_c());
    }

    pub fn revolute_get_target_motor_speed(self: JointId) f32 {
        return C.b2RevoluteJoint_GetTargetMotorSpeed(self.to_c());
    }

    pub fn revolute_get_max_motor_torque(self: JointId) f32 {
        return C.b2RevoluteJoint_GetMaxMotorTorque(self.to_c());
    }

    pub fn revolute_get_current_speed(self: JointId) f32 {
        return C.b2RevoluteJoint_GetCurrentSpeed(self.to_c());
    }

    pub fn revolute_get_current_motor_torque(self: JointId) f32 {
        return C.b2RevoluteJoint_GetCurrentMotorTorque(self.to_c());
    }

    pub fn weld_set_linear_hertz(self: JointId, hertz: f32) void {
        C.b2WeldJoint_SetLinearHertz(self.to_c(), hertz);
    }

    pub fn weld_get_linear_hertz(self: JointId) f32 {
        return C.b2WeldJoint_GetLinearHertz(self.to_c());
    }

    pub fn weld_set_linear_damping_ratio(self: JointId, ratio: f32) void {
        C.b2WeldJoint_SetLinearDampingRatio(self.to_c(), ratio);
    }

    pub fn weld_get_linear_damping_ratio(self: JointId) f32 {
        return C.b2WeldJoint_GetLinearDampingRatio(self.to_c());
    }

    pub fn weld_set_angular_hertz(self: JointId, hertz: f32) void {
        C.b2WeldJoint_SetAngularHertz(self.to_c(), hertz);
    }

    pub fn weld_get_angular_hertz(self: JointId) f32 {
        return C.b2WeldJoint_GetAngularHertz(self.to_c());
    }

    pub fn weld_set_angular_damping_ratio(self: JointId, ratio: f32) void {
        C.b2WeldJoint_SetAngularDampingRatio(self.to_c(), ratio);
    }

    pub fn weld_get_angular_damping_ratio(self: JointId) f32 {
        return C.b2WeldJoint_GetAngularDampingRatio(self.to_c());
    }

    pub fn wheel_enable_spring(self: JointId, enabled: bool) void {
        C.b2WheelJoint_EnableSpring(self.to_c(), enabled);
    }

    pub fn wheel_is_spring_enabled(self: JointId) bool {
        return C.b2WheelJoint_IsSpringEnabled(self.to_c());
    }

    pub fn wheel_set_spring_hertz(self: JointId, hertz: f32) void {
        C.b2WheelJoint_SetSpringHertz(self.to_c(), hertz);
    }

    pub fn wheel_get_spring_hertz(self: JointId) f32 {
        return C.b2WheelJoint_GetSpringHertz(self.to_c());
    }

    pub fn wheel_set_spring_damping_ratio(self: JointId, ratio: f32) void {
        C.b2WheelJoint_SetSpringDampingRatio(self.to_c(), ratio);
    }

    pub fn wheel_get_spring_damping_ratio(self: JointId) f32 {
        return C.b2WheelJoint_GetSpringDampingRatio(self.to_c());
    }

    pub fn wheel_enable_limit(self: JointId, enabled: bool) void {
        C.b2WheelJoint_EnableLimit(self.to_c(), enabled);
    }

    pub fn wheel_is_limit_enabled(self: JointId) bool {
        return C.b2WheelJoint_IsLimitEnabled(self.to_c());
    }

    pub fn wheel_set_limits(self: JointId, lower: f32, upper: f32) void {
        C.b2WheelJoint_SetLimits(self.to_c(), lower, upper);
    }

    pub fn wheel_get_lower_limit(self: JointId) f32 {
        return C.b2WheelJoint_GetLowerLimit(self.to_c());
    }

    pub fn wheel_get_upper_limit(self: JointId) f32 {
        return C.b2WheelJoint_GetUpperLimit(self.to_c());
    }

    pub fn wheel_enable_motor(self: JointId, enabled: bool) void {
        C.b2WheelJoint_EnableMotor(self.to_c(), enabled);
    }

    pub fn wheel_is_motor_enabled(self: JointId) bool {
        return C.b2WheelJoint_IsMotorEnabled(self.to_c());
    }

    pub fn wheel_set_target_motor_speed(self: JointId, speed: f32) void {
        C.b2WheelJoint_SetTargetMotorSpeed(self.to_c(), speed);
    }

    pub fn wheel_get_target_motor_speed(self: JointId) f32 {
        return C.b2WheelJoint_GetTargetMotorSpeed(self.to_c());
    }

    pub fn wheel_set_max_motor_torque(self: JointId, torque: f32) void {
        C.b2WheelJoint_SetMaxMotorTorque(self.to_c(), torque);
    }

    pub fn wheel_get_max_motor_torque(self: JointId) f32 {
        return C.b2WheelJoint_GetMaxMotorTorque(self.to_c());
    }

    pub fn wheel_get_current_motor_torque(self: JointId) f32 {
        return C.b2WheelJoint_GetCurrentMotorTorque(self.to_c());
    }

    pub fn motion_lock_enable_linear_lock(self: JointId, axis: c_int, enabled: bool) void {
        C.b2MotionLockJoint_EnableLinearLock(self.to_c(), axis, enabled);
    }

    pub fn motion_lock_is_linear_lock_enabled(self: JointId, axis: c_int) bool {
        return C.b2MotionLockJoint_IsLinearLockEnabled(self.to_c(), axis);
    }
};

pub const ContactId = extern struct {
    index1: i32 = 0,
    world0: u16 = 0,
    padding: i16 = 0,
    generation: u32 = 0,

    pub const to_c = c_non_opaque_conversions(ContactId, C.b2ContactId).to_c;
    pub const from_c = c_non_opaque_conversions(ContactId, C.b2ContactId).from_c;

    pub fn is_null(self: ContactId) bool {
        return self.index1 == 0;
    }

    pub fn is_valid(self: ContactId) bool {
        return C.b2Contact_IsValid(self.to_c());
    }

    pub fn get_data(self: ContactId) ContactData {
        return ContactData.from_c(C.b2Contact_GetData(self.to_c()));
    }
};

// -----------------------------------------------------------------------------
// Module-level helpers
// -----------------------------------------------------------------------------

pub fn version() Version {
    return Version.from_c(C.b2GetVersion());
}

pub fn is_double_precision() bool {
    return C.b2IsDoublePrecision();
}

pub fn is_avx2_available() bool {
    return C.b2IsAVX2Available();
}

pub fn set_allocator(alloc_fn: ?*const C.b2AllocCallbackFcn, free_fn: ?*const C.b2FreeCallbackFcn) void {
    C.b2SetAllocator(alloc_fn, free_fn);
}

pub fn get_byte_count() usize {
    return C.b2GetByteCount();
}

pub fn set_log_callback(callback: ?*const C.b2LogCallbackFcn) void {
    C.b2SetLogCallback(callback);
}

pub fn set_assert_callback(callback: ?*const C.b2AssertCallbackFcn) void {
    C.b2SetAssertCallback(callback);
}

pub fn get_ticks() u64 {
    return C.b2GetTicks();
}

pub fn get_milliseconds(ticks: u64) f32 {
    return C.b2GetMilliseconds(ticks);
}

pub fn get_milliseconds_and_reset(ticks: *u64) f32 {
    return C.b2GetMillisecondsAndReset(ticks);
}

pub fn internal_assert(condition: [:0]const u8, file_name: [:0]const u8, line_number: c_int) c_int {
    return C.b2InternalAssert(condition.ptr, file_name.ptr, line_number);
}

pub fn get_graph_color(index: c_int) HexColor {
    return HexColor.from_c(C.b2GetGraphColor(index));
}

pub fn validate_recording(data: []const u8, worker_count: c_int) bool {
    return C.b2ValidateRecording(data.ptr, @intCast(data.len), worker_count);
}

pub fn yield() void {
    C.b2Yield();
}

pub fn hash(initial_hash: u32, data: []const u8) u32 {
    return C.b2Hash(initial_hash, data.ptr, @intCast(data.len));
}

pub fn set_length_units_per_meter(units: f32) void {
    C.b2SetLengthUnitsPerMeter(units);
}

pub fn get_length_units_per_meter() f32 {
    return C.b2GetLengthUnitsPerMeter();
}

pub const Shapes = struct {
    pub fn make_circle(center: Vec2, radius: f32) Circle {
        return .{ .center = center, .radius = radius };
    }

    pub fn make_box(half_width: f32, half_height: f32) Polygon {
        return Polygon.from_c(C.b2MakeBox(half_width, half_height));
    }

    pub fn make_square(half_width: f32) Polygon {
        return Polygon.from_c(C.b2MakeSquare(half_width));
    }

    pub fn make_rounded_box(half_width: f32, half_height: f32, radius: f32) Polygon {
        return Polygon.from_c(C.b2MakeRoundedBox(half_width, half_height, radius));
    }

    pub fn make_offset_box(half_width: f32, half_height: f32, center: Vec2, rotation: Rot) Polygon {
        return Polygon.from_c(C.b2MakeOffsetBox(half_width, half_height, Vec2Utils.to_c(center), rotation.to_c()));
    }

    pub fn make_polygon(hull: *const Hull, radius: f32) Polygon {
        return Polygon.from_c(C.b2MakePolygon(@ptrCast(hull), radius));
    }

    pub fn make_offset_rounded_box(half_width: f32, half_height: f32, center: Vec2, rotation: Rot, radius: f32) Polygon {
        return Polygon.from_c(C.b2MakeOffsetRoundedBox(half_width, half_height, Vec2Utils.to_c(center), rotation.to_c(), radius));
    }

    pub fn make_offset_polygon(hull: *const Hull, position: Vec2, rotation: Rot) Polygon {
        return Polygon.from_c(C.b2MakeOffsetPolygon(@ptrCast(hull), Vec2Utils.to_c(position), rotation.to_c()));
    }

    pub fn make_offset_rounded_polygon(hull: *const Hull, position: Vec2, rotation: Rot, radius: f32) Polygon {
        return Polygon.from_c(C.b2MakeOffsetRoundedPolygon(@ptrCast(hull), Vec2Utils.to_c(position), rotation.to_c(), radius));
    }

    pub fn make_proxy(points: []const Vec2, radius: f32) ShapeProxy {
        return ShapeProxy.from_c(C.b2MakeProxy(@ptrCast(points.ptr), @intCast(points.len), radius));
    }

    pub fn make_offset_proxy(points: []const Vec2, radius: f32, position: Vec2, rotation: Rot) ShapeProxy {
        return ShapeProxy.from_c(C.b2MakeOffsetProxy(@ptrCast(points.ptr), @intCast(points.len), radius, Vec2Utils.to_c(position), rotation.to_c()));
    }

    pub fn transform_polygon(transform: Transform, polygon: *const Polygon) Polygon {
        return Polygon.from_c(C.b2TransformPolygon(transform.to_c(), polygon.to_c_ptr_const()));
    }

    pub fn compute_chains(polygons: []const Polygon, weld_tolerance: f32) ChainResult {
        return ChainResult.from_c(C.b2ComputeChains(@ptrCast(polygons.ptr), @intCast(polygons.len), weld_tolerance));
    }

    pub fn free_chains(result: *ChainResult) void {
        C.b2FreeChains(result.to_c_ptr());
    }

    pub fn compute_hull(points: []const Vec2) Hull {
        return Hull.from_c(C.b2ComputeHull(@ptrCast(points.ptr), @intCast(points.len)));
    }

    pub fn validate_hull(hull: *const Hull) bool {
        return C.b2ValidateHull(hull.to_c_ptr_const());
    }
};

pub const MathX = struct {
    pub fn dot(a: Vec2, b: Vec2) f32 {
        return a.x * b.x + a.y * b.y;
    }

    pub fn cross(a: Vec2, b: Vec2) f32 {
        return a.x * b.y - a.y * b.x;
    }

    pub fn cross_scalar_vector(s: f32, v: Vec2) Vec2 {
        return .{ .x = -s * v.y, .y = s * v.x };
    }

    pub fn cross_vector_scalar(v: Vec2, s: f32) Vec2 {
        return .{ .x = s * v.y, .y = -s * v.x };
    }

    pub fn length(v: Vec2) f32 {
        return @sqrt(v.x * v.x + v.y * v.y);
    }

    pub fn length_squared(v: Vec2) f32 {
        return v.x * v.x + v.y * v.y;
    }

    pub fn distance(a: Vec2, b: Vec2) f32 {
        return length(.{ .x = a.x - b.x, .y = a.y - b.y });
    }

    pub fn normalize(v: Vec2) Vec2 {
        const len = length(v);
        if (len == 0) return .{};
        return .{ .x = v.x / len, .y = v.y / len };
    }

    pub fn lerp(a: Vec2, b: Vec2, t: f32) Vec2 {
        return .{ .x = a.x + (b.x - a.x) * t, .y = a.y + (b.y - a.y) * t };
    }

    pub fn atan2(y: f32, x: f32) f32 {
        return C.b2Atan2(y, x);
    }

    pub fn compute_cos_sin(radians: f32) CosSin {
        return CosSin.from_c(C.b2ComputeCosSin(radians));
    }

    pub fn compute_rotation_between_unit_vectors(from: Vec2, to: Vec2) Rot {
        return Rot.from_c(C.b2ComputeRotationBetweenUnitVectors(Vec2Utils.to_c(from), Vec2Utils.to_c(to)));
    }

    pub fn get_sweep_transform(sweep: *const Sweep, time: f32) Transform {
        return Transform.from_c(C.b2GetSweepTransform(sweep.to_c_ptr_const(), time));
    }
};

/// Shape measurement, containment, and casting helpers.
pub const Geometry = struct {
    pub fn compute_circle_mass(shape: *const Circle, density: f32) MassData {
        return MassData.from_c(C.b2ComputeCircleMass(shape.to_c_ptr_const(), density));
    }

    pub fn compute_capsule_mass(shape: *const Capsule, density: f32) MassData {
        return MassData.from_c(C.b2ComputeCapsuleMass(shape.to_c_ptr_const(), density));
    }

    pub fn compute_polygon_mass(shape: *const Polygon, density: f32) MassData {
        return MassData.from_c(C.b2ComputePolygonMass(shape.to_c_ptr_const(), density));
    }

    pub fn compute_circle_bounds(shape: *const Circle, transform: WorldTransform) AABB {
        return AABB.from_c(C.b2ComputeCircleBounds(shape.to_c_ptr_const(), transform.to_c()));
    }

    pub fn compute_capsule_bounds(shape: *const Capsule, transform: WorldTransform) AABB {
        return AABB.from_c(C.b2ComputeCapsuleBounds(shape.to_c_ptr_const(), transform.to_c()));
    }

    pub fn compute_polygon_bounds(shape: *const Polygon, transform: WorldTransform) AABB {
        return AABB.from_c(C.b2ComputePolygonBounds(shape.to_c_ptr_const(), transform.to_c()));
    }

    pub fn compute_segment_bounds(shape: *const Segment, transform: WorldTransform) AABB {
        return AABB.from_c(C.b2ComputeSegmentBounds(shape.to_c_ptr_const(), transform.to_c()));
    }

    pub fn point_in_circle(shape: *const Circle, point: Vec2) bool {
        return C.b2PointInCircle(shape.to_c_ptr_const(), Vec2Utils.to_c(point));
    }

    pub fn point_in_capsule(shape: *const Capsule, point: Vec2) bool {
        return C.b2PointInCapsule(shape.to_c_ptr_const(), Vec2Utils.to_c(point));
    }

    pub fn point_in_polygon(shape: *const Polygon, point: Vec2) bool {
        return C.b2PointInPolygon(shape.to_c_ptr_const(), Vec2Utils.to_c(point));
    }

    pub fn cast_ray_circle(shape: *const Circle, input: *const RayCastInput) CastOutput {
        return CastOutput.from_c(C.b2CastRayCircle(shape.to_c_ptr_const(), input.to_c_ptr_const()));
    }

    pub fn cast_ray_capsule(shape: *const Capsule, input: *const RayCastInput) CastOutput {
        return CastOutput.from_c(C.b2CastRayCapsule(shape.to_c_ptr_const(), input.to_c_ptr_const()));
    }

    pub fn cast_ray_polygon(shape: *const Polygon, input: *const RayCastInput) CastOutput {
        return CastOutput.from_c(C.b2CastRayPolygon(shape.to_c_ptr_const(), input.to_c_ptr_const()));
    }

    pub fn cast_ray_segment(shape: *const Segment, input: *const RayCastInput, one_sided: bool) CastOutput {
        return CastOutput.from_c(C.b2CastRaySegment(shape.to_c_ptr_const(), input.to_c_ptr_const(), one_sided));
    }

    pub fn cast_shape_circle(shape: *const Circle, input: *const ShapeCastInput) CastOutput {
        return CastOutput.from_c(C.b2CastShapeCircle(shape.to_c_ptr_const(), input.to_c_ptr_const()));
    }

    pub fn cast_shape_capsule(shape: *const Capsule, input: *const ShapeCastInput) CastOutput {
        return CastOutput.from_c(C.b2CastShapeCapsule(shape.to_c_ptr_const(), input.to_c_ptr_const()));
    }

    pub fn cast_shape_polygon(shape: *const Polygon, input: *const ShapeCastInput) CastOutput {
        return CastOutput.from_c(C.b2CastShapePolygon(shape.to_c_ptr_const(), input.to_c_ptr_const()));
    }

    pub fn cast_shape_segment(shape: *const Segment, input: *const ShapeCastInput) CastOutput {
        return CastOutput.from_c(C.b2CastShapeSegment(shape.to_c_ptr_const(), input.to_c_ptr_const()));
    }
};

/// Pairwise shape collision helpers returning local manifolds.
pub const Collision = struct {
    pub fn collide_circles(a: *const Circle, b: *const Circle, transform: Transform) LocalManifold {
        return LocalManifold.from_c(C.b2CollideCircles(a.to_c_ptr_const(), b.to_c_ptr_const(), transform.to_c()));
    }

    pub fn collide_capsule_and_circle(a: *const Capsule, b: *const Circle, transform: Transform) LocalManifold {
        return LocalManifold.from_c(C.b2CollideCapsuleAndCircle(a.to_c_ptr_const(), b.to_c_ptr_const(), transform.to_c()));
    }

    pub fn collide_capsules(a: *const Capsule, b: *const Capsule, transform: Transform) LocalManifold {
        return LocalManifold.from_c(C.b2CollideCapsules(a.to_c_ptr_const(), b.to_c_ptr_const(), transform.to_c()));
    }

    pub fn collide_segment_and_circle(a: *const Segment, b: *const Circle, transform: Transform) LocalManifold {
        return LocalManifold.from_c(C.b2CollideSegmentAndCircle(a.to_c_ptr_const(), b.to_c_ptr_const(), transform.to_c()));
    }

    pub fn collide_segment_and_capsule(a: *const Segment, b: *const Capsule, transform: Transform) LocalManifold {
        return LocalManifold.from_c(C.b2CollideSegmentAndCapsule(a.to_c_ptr_const(), b.to_c_ptr_const(), transform.to_c()));
    }

    pub fn collide_segment_and_polygon(a: *const Segment, b: *const Polygon, transform: Transform) LocalManifold {
        return LocalManifold.from_c(C.b2CollideSegmentAndPolygon(a.to_c_ptr_const(), b.to_c_ptr_const(), transform.to_c()));
    }

    pub fn collide_polygon_and_circle(a: *const Polygon, b: *const Circle, transform: Transform) LocalManifold {
        return LocalManifold.from_c(C.b2CollidePolygonAndCircle(a.to_c_ptr_const(), b.to_c_ptr_const(), transform.to_c()));
    }

    pub fn collide_polygon_and_capsule(a: *const Polygon, b: *const Capsule, transform: Transform) LocalManifold {
        return LocalManifold.from_c(C.b2CollidePolygonAndCapsule(a.to_c_ptr_const(), b.to_c_ptr_const(), transform.to_c()));
    }

    pub fn collide_polygons(a: *const Polygon, b: *const Polygon, transform: Transform) LocalManifold {
        return LocalManifold.from_c(C.b2CollidePolygons(a.to_c_ptr_const(), b.to_c_ptr_const(), transform.to_c()));
    }

    pub fn collide_chain_segment_and_circle(a: *const ChainSegment, b: *const Circle, transform: Transform) LocalManifold {
        return LocalManifold.from_c(C.b2CollideChainSegmentAndCircle(a.to_c_ptr_const(), b.to_c_ptr_const(), transform.to_c()));
    }

    pub fn collide_chain_segment_and_capsule(a: *const ChainSegment, b: *const Capsule, transform: Transform, cache: *SimplexCache) LocalManifold {
        return LocalManifold.from_c(C.b2CollideChainSegmentAndCapsule(a.to_c_ptr_const(), b.to_c_ptr_const(), transform.to_c(), cache.to_c_ptr()));
    }

    pub fn collide_chain_segment_and_polygon(a: *const ChainSegment, b: *const Polygon, transform: Transform, cache: *SimplexCache) LocalManifold {
        return LocalManifold.from_c(C.b2CollideChainSegmentAndPolygon(a.to_c_ptr_const(), b.to_c_ptr_const(), transform.to_c(), cache.to_c_ptr()));
    }

    pub fn solve_planes(target_delta: Vec2, planes: []CollisionPlane) PlaneSolverResult {
        return PlaneSolverResult.from_c(C.b2SolvePlanes(Vec2Utils.to_c(target_delta), @ptrCast(planes.ptr), @intCast(planes.len)));
    }

    pub fn clip_vector(vector: Vec2, planes: []const CollisionPlane) Vec2 {
        return Vec2Utils.from_c(C.b2ClipVector(Vec2Utils.to_c(vector), @ptrCast(planes.ptr), @intCast(planes.len)));
    }

    pub fn cast_shape(input: *const ShapeCastPairInput) CastOutput {
        return CastOutput.from_c(C.b2CastShape(input.to_c_ptr_const()));
    }
};

pub const Distance = struct {
    pub fn compute_segment_distance(p1: Vec2, q1: Vec2, p2: Vec2, q2: Vec2) SegmentDistanceResult {
        return SegmentDistanceResult.from_c(C.b2ComputeSegmentDistance(Vec2Utils.to_c(p1), Vec2Utils.to_c(q1), Vec2Utils.to_c(p2), Vec2Utils.to_c(q2)));
    }

    pub fn compute_shape_distance(input: *const DistanceInput, cache: *SimplexCache, simplexes: []Simplex) DistanceOutput {
        return DistanceOutput.from_c(C.b2ComputeShapeDistance(input.to_c_ptr_const(), cache.to_c_ptr(), @ptrCast(simplexes.ptr), @intCast(simplexes.len)));
    }

    pub fn compute_time_of_impact(input: *const ToiInput) ToiOutput {
        return ToiOutput.from_c(C.b2ComputeTimeOfImpact(input.to_c_ptr_const()));
    }
};

pub const Validation = struct {
    pub fn is_valid_float(value: f32) bool {
        return C.b2IsValidFloat(value);
    }

    pub fn is_valid_vec2(value: Vec2) bool {
        return C.b2IsValidVec2(Vec2Utils.to_c(value));
    }

    pub fn is_valid_pos(value: Vec2) bool {
        return C.b2IsValidPos(Vec2Utils.to_c(value));
    }

    pub fn is_valid_rot(value: Rot) bool {
        return C.b2IsValidRot(value.to_c());
    }

    pub fn is_valid_transform(value: Transform) bool {
        return C.b2IsValidTransform(value.to_c());
    }

    pub fn is_valid_world_transform(value: WorldTransform) bool {
        return C.b2IsValidWorldTransform(value.to_c());
    }

    pub fn is_valid_aabb(value: AABB) bool {
        return C.b2IsValidAABB(value.to_c());
    }

    pub fn is_valid_plane(value: Plane) bool {
        return C.b2IsValidPlane(value.to_c());
    }

    pub fn is_valid_ray(value: *const RayCastInput) bool {
        return C.b2IsValidRay(value.to_c_ptr_const());
    }
};

test "Box2D -> exported declarations are present" {
    std.testing.refAllDecls(@This());
    inline for (.{
        WorldId,       BodyId,       ShapeId,           ChainId,          JointId,        ContactId,
        DynamicTree,   Recording,    Replay,            Shapes,           MathX,          Geometry,
        Collision,     Distance,     Validation,        DebugDraw,        WorldDef,       BodyDef,
        ShapeDef,      ChainDef,     JointDef,          DistanceJointDef, FilterJointDef, MotorJointDef,
        MoverJointDef, PogoJointDef, PrismaticJointDef, RevoluteJointDef, WeldJointDef,   MotionLockJointDef,
        WheelJointDef, ExplosionDef, Task,              TaskBatch,        ChainResult,    Simplex,
        Sweep,         ToiInput,     ReplayInfo,        ReplayQueryInfo,  ReplayQueryHit,
    }) |T| {
        std.testing.refAllDecls(T);
    }
    inline for (.{ BodyType, ShapeType, JointType, ChainStatus, ToiState, TaskType, ReplayQueryType }) |E| {
        inline for (@typeInfo(E).@"enum".field_names) |field_name| {
            _ = @backingInt(@field(E, field_name));
        }
    }
}

pub const World = WorldId;
pub const Body = BodyId;
pub const Shape = ShapeId;
pub const Chain = ChainId;
pub const Joint = JointId;
pub const Contact = ContactId;
pub const Physics = struct {};
