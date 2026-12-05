//! Tests for the Box2D wrapper in `Physics_Box2D.zig`.
//!
//! ### License: Zlib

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
const Box2D = @import("./Physics_Box2D.zig");

const expect = std.testing.expect;
const expectEqual = std.testing.expectEqual;
const expectApproxEqAbs = std.testing.expectApproxEqAbs;

test "Box2D -> version and precision helpers" {
    const version = Box2D.version();
    try expectEqual(@as(c_int, 3), version.major);
    try expectEqual(@as(c_int, 2), version.minor);
    try expect(!Box2D.is_double_precision());
    try expectEqual(@as(f32, 1.0), Box2D.get_length_units_per_meter());
}

test "Box2D -> default definitions are populated" {
    const world_def = Box2D.WorldDef.default();
    try expectApproxEqAbs(@as(f32, -10.0), world_def.gravity.y, 0.001);

    const body_def = Box2D.BodyDef.default();
    try expectEqual(Box2D.BodyType.STATIC, body_def.body_type);

    const shape_def = Box2D.ShapeDef.default();
    try expect(shape_def.density >= 0);
    try expect(Box2D.Filter.default().category_bits != 0);
}

test "Box2D -> world, dynamic body, and shape simulation" {
    var world_def = Box2D.WorldDef.default();
    world_def.gravity = .{ .x = 0, .y = -10 };
    const world = Box2D.WorldId.create(&world_def);
    try expect(world.is_valid());
    defer world.destroy();

    var body_def = Box2D.BodyDef.default();
    body_def.body_type = .DYNAMIC;
    body_def.position = .{ .x = 0, .y = 10 };
    const body = world.create_body(&body_def);
    try expect(body.is_valid());
    try expectEqual(Box2D.BodyType.DYNAMIC, body.get_type());

    var shape_def = Box2D.ShapeDef.default();
    shape_def.density = 1;
    const circle = Box2D.Circle.new(.{ .x = 0, .y = 0 }, 0.5);
    const shape = body.create_circle_shape(&shape_def, &circle);
    try expect(shape.is_valid());
    try expectEqual(Box2D.ShapeType.CIRCLE, shape.get_type());
    try expect(body.get_shape_count() == 1);
    try expect(body.get_mass() > 0);

    const start_y = body.get_position().y;
    for (0..20) |_| {
        world.step(1.0 / 60.0, 4);
    }
    try expect(body.get_position().y < start_y);
    try expect(world.get_awake_body_count() >= 1);

    const bounds = body.compute_bounds();
    try expect(bounds.upper_bound.y > bounds.lower_bound.y);
}

test "Box2D -> shape factories create usable polygons" {
    const box = Box2D.Shapes.make_box(1, 1);
    try expectEqual(@as(c_int, 4), box.count);
    try expect(box.radius >= 0);

    const hull = Box2D.Shapes.compute_hull(&.{
        .{ .x = -1, .y = -1 },
        .{ .x = 1, .y = -1 },
        .{ .x = 1, .y = 1 },
        .{ .x = -1, .y = 1 },
    });
    try expectEqual(@as(c_int, 4), hull.count);

    const aabb = Box2D.AABB.new(.{ .x = -1, .y = -2 }, .{ .x = 3, .y = 4 });
    try expect(aabb.contains(.{ .x = 0, .y = 0 }));
    const general = aabb.to_aabb2();
    try expectEqual(@as(f32, -1), general.x_min);
    try expectEqual(@as(f32, 4), general.y_max);
}

test "Box2D -> joint creation and introspection" {
    var world_def = Box2D.WorldDef.default();
    world_def.gravity = .{};
    const world = Box2D.WorldId.create(&world_def);
    defer world.destroy();

    var ground_def = Box2D.BodyDef.default();
    ground_def.position = .{ .x = 0, .y = 0 };
    const ground = world.create_body(&ground_def);

    var body_def = Box2D.BodyDef.default();
    body_def.body_type = .DYNAMIC;
    body_def.position = .{ .x = 1, .y = 1 };
    const body = world.create_body(&body_def);

    var joint_def = Box2D.RevoluteJointDef.default();
    joint_def.base.body_id_a = ground;
    joint_def.base.body_id_b = body;
    joint_def.base.local_frame_a = Box2D.Transform.new(.{ .x = 0, .y = 0 }, Box2D.Rot.identity());
    joint_def.base.local_frame_b = Box2D.Transform.new(.{ .x = -1, .y = -1 }, Box2D.Rot.identity());
    const joint = Box2D.JointId.create_revolute(world, &joint_def);
    try expect(joint.is_valid());
    try expectEqual(Box2D.JointType.REVOLUTE, joint.get_type());
    try expectEqual(ground, joint.get_body_a());
    try expectEqual(body, joint.get_body_b());

    joint.revolute_enable_motor(true);
    joint.revolute_set_target_motor_speed(1.5);
    joint.revolute_set_max_motor_torque(100);
    joint.destroy();
}

test "Box2D -> id null checks" {
    try expect((Box2D.WorldId{}).is_null());
    try expect((Box2D.BodyId{}).is_null());
    try expect((Box2D.ShapeId{}).is_null());
    try expect((Box2D.JointId{}).is_null());
    try expect((Box2D.ChainId{}).is_null());
    try expect((Box2D.ContactId{}).is_null());
}

test "Box2D -> extended geometry, collision, tree, and recording helpers" {
    const circle = Box2D.Circle.new(.{}, 0.5);
    const mass = Box2D.Geometry.compute_circle_mass(&circle, 1.0);
    try expectApproxEqAbs(@as(f32, std.math.pi * 0.25), mass.mass, 0.001);

    try expect(Box2D.Validation.is_valid_float(1.0));
    try expect(Box2D.Validation.is_valid_vec2(.{ .x = 1, .y = 2 }));
    try expect(Box2D.Validation.is_valid_rot(Box2D.Rot.identity()));

    const other = Box2D.Circle.new(.{ .x = 0.5, .y = 0 }, 0.5);
    const manifold = Box2D.Collision.collide_circles(&circle, &other, Box2D.Transform.IDENTITY);
    try expect(manifold.point_count > 0);

    const tree = Box2D.DynamicTree.create(8) orelse return error.TestUnexpectedResult;
    defer tree.destroy();
    _ = tree.create_proxy(Box2D.AABB.new(.{ .x = -1, .y = -1 }, .{ .x = 1, .y = 1 }), 1, 7);
    try expectEqual(@as(c_int, 1), tree.get_proxy_count());

    const recording = Box2D.Recording.create(1024) orelse return error.TestUnexpectedResult;
    defer recording.destroy();
    try expect(recording.get_size() >= 0);
}

test "Box2D -> vector and rotation helpers" {
    const v = Box2D.Vec2.new(3, 4);
    try expectApproxEqAbs(@as(f32, 5), Box2D.MathX.length(v), 0.0001);
    const normalized = Box2D.MathX.normalize(v);
    try expectApproxEqAbs(@as(f32, 1), Box2D.MathX.length(normalized), 0.0001);

    const rotation = Box2D.Rot.from_angle(std.math.pi * 0.5);
    const rotated = rotation.rotate(.{ .x = 1, .y = 0 });
    try expectApproxEqAbs(@as(f32, 0), rotated.x, 0.0001);
    try expectApproxEqAbs(@as(f32, 1), rotated.y, 0.0001);

    const transform = Box2D.Transform.new(.{ .x = 1, .y = 2 }, rotation);
    const point = transform.transform_point(.{ .x = 0, .y = 0 });
    try expectApproxEqAbs(@as(f32, 1), point.x, 0.0001);
    try expectApproxEqAbs(@as(f32, 2), point.y, 0.0001);
}
