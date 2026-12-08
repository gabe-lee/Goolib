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
const testing = std.testing;

const Root = @import("./_root.zig");
const DataGridModule = Root.DataGrid;
const DataGrid = DataGridModule.DataGrid;
const GridDefinition = DataGridModule.GridDefinition;
const GridDefinitionNoElem = DataGridModule.GridDefinitionNoElem;
const GridDefinitionNoList = DataGridModule.GridDefinitionNoList;
const XOrder = DataGridModule.XOrder;
const YOrder = DataGridModule.YOrder;

const ROW_MAJOR_DEF = GridDefinition{
    .LIST_DEF = .{ .ELEM = u32, .OWNERSHIP = .OWNED_ALLOCATED },
    .ROW_COLUMN_ORDER = .ROW_MAJOR,
    .X_ORDER = .LEFT_TO_RIGHT,
    .Y_ORDER = .TOP_TO_BOTTOM,
};
const COLUMN_MAJOR_DEF = GridDefinition{
    .LIST_DEF = .{ .ELEM = u32, .OWNERSHIP = .OWNED_ALLOCATED },
    .ROW_COLUMN_ORDER = .COLUMN_MAJOR,
    .X_ORDER = .LEFT_TO_RIGHT,
    .Y_ORDER = .TOP_TO_BOTTOM,
};

fn fillLinear(comptime G: type, grid: G) void {
    var y: G.Idx = 0;
    while (y < grid.get_height()) : (y += 1) {
        var x: G.Idx = 0;
        while (x < grid.get_width()) : (x += 1) {
            grid.set_cell(x, y, @intCast(y * grid.get_width() + x));
        }
    }
}

fn expectCell(comptime G: type, grid: G, x: G.Idx, y: G.Idx, expected: G.Cell) !void {
    try testing.expectEqual(expected, grid.get_cell(x, y));
}

fn testIndexingAndScanlines(comptime DEF: GridDefinition) !void {
    const G = DataGrid(DEF);
    const alloc = testing.allocator;
    var grid = G.allocate_new(.new(4, 3), 0, alloc);
    defer grid.free(alloc);
    fillLinear(G, grid);

    var y: G.Idx = 0;
    while (y < grid.get_height()) : (y += 1) {
        var x: G.Idx = 0;
        while (x < grid.get_width()) : (x += 1) {
            const expected_idx: G.Idx = switch (DEF.ROW_COLUMN_ORDER) {
                .ROW_MAJOR => y * grid.root_size.x + x,
                .COLUMN_MAJOR => x * grid.root_size.y + y,
            };
            try testing.expectEqual(expected_idx, grid.get_idx(x, y));
            try testing.expectEqual(expected_idx, grid.get_idx_unchecked(x, y));
        }
    }

    // Scanlines must walk the underlying contiguous storage for the grid's
    // configured row/column-major layout.
    if (DEF.ROW_COLUMN_ORDER == .ROW_MAJOR) {
        const line = grid.get_h_scanline(0, 1, 4);
        var i: G.Idx = 0;
        while (i < 4) : (i += 1) {
            try testing.expectEqual(grid.get_cell(i, 1), line.get(i));
        }
    } else {
        const line = grid.get_v_scanline(1, 0, 3);
        var i: G.Idx = 0;
        while (i < 3) : (i += 1) {
            try testing.expectEqual(grid.get_cell(1, i), line.get(i));
        }
    }

    const start = grid.get_idx(1, 1);
    try testing.expectEqual(
        grid.get_idx_at_end_of_region_known_start_idx(start, 2, 2),
        grid.get_idx_at_end_of_region(1, 1, 2, 2),
    );
}

test "DataGrid -> indexing and scanlines (row major + column major)" {
    try testIndexingAndScanlines(ROW_MAJOR_DEF);
    try testIndexingAndScanlines(COLUMN_MAJOR_DEF);
}

test "DataGrid -> origin mapped access" {
    const G = DataGrid(ROW_MAJOR_DEF);
    const alloc = testing.allocator;
    var grid = G.allocate_new(.new(4, 3), 0, alloc);
    defer grid.free(alloc);
    fillLinear(G, grid);

    var y: G.Idx = 0;
    while (y < grid.get_height()) : (y += 1) {
        var x: G.Idx = 0;
        while (x < grid.get_width()) : (x += 1) {
            try testing.expectEqual(grid.get_cell(x, y), grid.get_cell_with_origin(.TOP_LEFT, x, y));
            try testing.expectEqual(grid.get_cell(3 - x, y), grid.get_cell_with_origin(.TOP_RIGHT, x, y));
            try testing.expectEqual(grid.get_cell(x, 2 - y), grid.get_cell_with_origin(.BOT_LEFT, x, y));
            try testing.expectEqual(grid.get_cell(3 - x, 2 - y), grid.get_cell_with_origin(.BOT_RIGHT, x, y));
        }
    }
}

fn testFill(comptime DEF: GridDefinition) !void {
    const G = DataGrid(DEF);
    const alloc = testing.allocator;
    var grid = G.allocate_new(.new(4, 4), 0, alloc);
    defer grid.free(alloc);

    grid.fill_rect(1, 1, 2, 2, 7);
    var y: G.Idx = 0;
    while (y < grid.get_height()) : (y += 1) {
        var x: G.Idx = 0;
        while (x < grid.get_width()) : (x += 1) {
            const inside = x >= 1 and x < 3 and y >= 1 and y < 3;
            try expectCell(G, grid, x, y, if (inside) 7 else 0);
        }
    }

    grid.fill_all(0);
    grid.fill_rect_with_origin(.BOT_RIGHT, 1, 1, 2, 2, DEF.X_ORDER, DEF.Y_ORDER, 9);
    y = 0;
    while (y < grid.get_height()) : (y += 1) {
        var x: G.Idx = 0;
        while (x < grid.get_width()) : (x += 1) {
            const inside = x >= 2 and y >= 2;
            try expectCell(G, grid, x, y, if (inside) 9 else 0);
        }
    }

    grid.fill_all(0);
    grid.fill_rect_xy_with_origin(.BOT_RIGHT, 1, 1, 3, 3, 5);
    y = 0;
    while (y < grid.get_height()) : (y += 1) {
        var x: G.Idx = 0;
        while (x < grid.get_width()) : (x += 1) {
            const inside = x >= 1 and x < 3 and y >= 1 and y < 3;
            try expectCell(G, grid, x, y, if (inside) 5 else 0);
        }
    }

    // A span whose direction opposes the storage order still includes the
    // anchor cell and extends exactly `width`/`height` cells.
    grid.fill_all(0);
    const opposite_x: XOrder = if (DEF.X_ORDER == .LEFT_TO_RIGHT) .RIGHT_TO_LEFT else .LEFT_TO_RIGHT;
    const opposite_y: YOrder = if (DEF.Y_ORDER == .TOP_TO_BOTTOM) .BOTTOM_TO_TOP else .TOP_TO_BOTTOM;
    grid.fill_rect_with_origin(.TOP_LEFT, 3, 3, 2, 2, opposite_x, opposite_y, 4);
    y = 0;
    while (y < grid.get_height()) : (y += 1) {
        var x: G.Idx = 0;
        while (x < grid.get_width()) : (x += 1) {
            const inside = x >= 2 and y >= 2;
            try expectCell(G, grid, x, y, if (inside) 4 else 0);
        }
    }
}

test "DataGrid -> fill rect variants (row major + column major)" {
    try testFill(ROW_MAJOR_DEF);
    try testFill(COLUMN_MAJOR_DEF);
}

fn testCopy(comptime DEF: GridDefinition) !void {
    const G = DataGrid(DEF);
    const alloc = testing.allocator;

    var src = G.allocate_new(.new(4, 4), 0, alloc);
    defer src.free(alloc);
    fillLinear(G, src);

    var dst = G.allocate_new(.new(4, 4), 0, alloc);
    defer dst.free(alloc);
    src.copy_rect_to(0, 0, 2, 2, dst, 1, 1);

    var y: G.Idx = 0;
    while (y < dst.get_height()) : (y += 1) {
        var x: G.Idx = 0;
        while (x < dst.get_width()) : (x += 1) {
            const inside = x >= 1 and x < 3 and y >= 1 and y < 3;
            const expected: G.Cell = if (inside) src.get_cell(x - 1, y - 1) else 0;
            try expectCell(G, dst, x, y, expected);
        }
    }

    // Overlap shifted right: a forward copy would clobber source cells that
    // have not been read yet.
    var grid = G.allocate_new(.new(4, 4), 0, alloc);
    defer grid.free(alloc);
    fillLinear(G, grid);
    grid.copy_rect_to_possible_overlap(0, 0, 2, 2, grid, 1, 0);
    try expectCell(G, grid, 0, 0, 0);
    try expectCell(G, grid, 1, 0, 0);
    try expectCell(G, grid, 2, 0, 1);
    try expectCell(G, grid, 3, 0, 3);
    try expectCell(G, grid, 0, 1, 4);
    try expectCell(G, grid, 1, 1, 4);
    try expectCell(G, grid, 2, 1, 5);
    try expectCell(G, grid, 3, 1, 7);

    // Overlap shifted down: reverse order must be used here as well.
    grid.fill_all(0);
    fillLinear(G, grid);
    grid.copy_rect_to_possible_overlap(0, 0, 2, 2, grid, 0, 1);
    try expectCell(G, grid, 0, 1, 0);
    try expectCell(G, grid, 1, 1, 1);
    try expectCell(G, grid, 0, 2, 4);
    try expectCell(G, grid, 1, 2, 5);
    try expectCell(G, grid, 2, 1, 6);
    try expectCell(G, grid, 3, 1, 7);
    try expectCell(G, grid, 0, 0, 0);
    try expectCell(G, grid, 3, 3, 15);
}

test "DataGrid -> copy rect and overlapping copy (row major + column major)" {
    try testCopy(ROW_MAJOR_DEF);
    try testCopy(COLUMN_MAJOR_DEF);
}

fn testRealloc(comptime DEF: GridDefinition) !void {
    const G = DataGrid(DEF);
    const alloc = testing.allocator;

    {
        var grid = G.allocate_new(.new(4, 4), 0, alloc);
        defer grid.free(alloc);
        fillLinear(G, grid);
        grid.realloc(6, 6, .TOP_LEFT, 99, alloc);

        try testing.expectEqual(@as(G.Idx, 6), grid.get_width());
        try testing.expectEqual(@as(G.Idx, 6), grid.get_height());
        var y: G.Idx = 0;
        while (y < 6) : (y += 1) {
            var x: G.Idx = 0;
            while (x < 6) : (x += 1) {
                const expected: G.Cell = if (x < 4 and y < 4) @intCast(y * 4 + x) else 99;
                try expectCell(G, grid, x, y, expected);
            }
        }
    }

    {
        var grid = G.allocate_new(.new(4, 4), 0, alloc);
        defer grid.free(alloc);
        fillLinear(G, grid);
        grid.realloc(2, 2, .BOTTOM_RIGHT, 99, alloc);

        try expectCell(G, grid, 0, 0, 10);
        try expectCell(G, grid, 1, 0, 11);
        try expectCell(G, grid, 0, 1, 14);
        try expectCell(G, grid, 1, 1, 15);
    }

    {
        var grid = G.allocate_new(.new(4, 4), 0, alloc);
        defer grid.free(alloc);
        fillLinear(G, grid);
        grid.realloc(6, 6, .MIDDLE_CENTER, 99, alloc);

        // Growing an even-sized grid to another even-sized grid centers the old
        // content exactly at a one-cell offset.
        var y: G.Idx = 0;
        while (y < 4) : (y += 1) {
            var x: G.Idx = 0;
            while (x < 4) : (x += 1) {
                try expectCell(G, grid, x + 1, y + 1, @intCast(y * 4 + x));
            }
        }
        try expectCell(G, grid, 0, 0, 99);
        try expectCell(G, grid, 5, 5, 99);
    }
}

test "DataGrid -> realloc anchors (row major + column major)" {
    try testRealloc(ROW_MAJOR_DEF);
    try testRealloc(COLUMN_MAJOR_DEF);
}

fn testRegions(comptime DEF: GridDefinition) !void {
    const G = DataGrid(DEF);
    const alloc = testing.allocator;
    var root = G.allocate_new(.new(4, 4), 0, alloc);
    defer root.free(alloc);

    const region = root.get_region(1, 1, 2, 2);
    try testing.expectEqual(@as(G.Idx, 1), region.get_offset().x);
    try testing.expectEqual(@as(G.Idx, 1), region.get_offset().y);
    region.fill_all(3);

    var y: G.Idx = 0;
    while (y < root.get_height()) : (y += 1) {
        var x: G.Idx = 0;
        while (x < root.get_width()) : (x += 1) {
            const inside = x >= 1 and x < 3 and y >= 1 and y < 3;
            try expectCell(G, root, x, y, if (inside) 3 else 0);
        }
    }

    // Regions nested inside regions must accumulate their parent's offset.
    const nested = region.get_region(1, 1, 1, 1);
    try testing.expectEqual(@as(G.Idx, 2), nested.get_offset().x);
    try testing.expectEqual(@as(G.Idx, 2), nested.get_offset().y);
    nested.set_cell(0, 0, 9);
    try expectCell(G, root, 2, 2, 9);
    region.set_cell(0, 0, 7);
    try expectCell(G, root, 1, 1, 7);

    const entire = root.get_entire_region();
    const source = G.RegionSource.existing_region(entire, null);
    const small = source.obtain_region(2, 2) orelse return error.TestUnexpectedResult;
    small.set_cell(0, 0, 11);
    try expectCell(G, root, 0, 0, 11);
    try testing.expect(source.obtain_region(5, 5) == null);

    // The fill value of an existing region source must fill only the obtained
    // sub-region (respecting the root offset), not the whole underlying grid.
    const fill_source = G.RegionSource.existing_region(root.get_entire_region(), 31);
    const filled = fill_source.obtain_region(2, 2) orelse return error.TestUnexpectedResult;
    try testing.expectEqual(@as(G.Idx, 2), filled.get_width());
    try expectCell(G, root, 0, 0, 31);
    try expectCell(G, root, 1, 1, 31);
    try expectCell(G, root, 2, 0, 0);

    const padded = source.obtain_region_with_padding(2, 2, 1, 1) orelse return error.TestUnexpectedResult;
    padded.set_cell(0, 0, 13);
    try expectCell(G, root, 1, 1, 13);

    const block = source.obtain_region_block(1, 1, 2, 2) orelse return error.TestUnexpectedResult;
    block[1][0].set_cell(0, 0, 17);
    try expectCell(G, root, 1, 0, 17);
    block[0][1].set_cell(0, 0, 19);
    try expectCell(G, root, 0, 1, 19);

    var root6 = G.allocate_new(.new(6, 6), 0, alloc);
    defer root6.free(alloc);
    const source6 = G.RegionSource.existing_region(root6.get_entire_region(), null);
    const padded_block = source6.obtain_region_block_with_padding(1, 1, 1, 1, 2, 2) orelse return error.TestUnexpectedResult;
    padded_block[1][0].set_cell(0, 0, 23);
    try expectCell(G, root6, 4, 1, 23);
    padded_block[0][1].set_cell(0, 0, 29);
    try expectCell(G, root6, 1, 4, 29);
}

test "DataGrid -> region offsets and region sources (row major + column major)" {
    try testRegions(ROW_MAJOR_DEF);
    try testRegions(COLUMN_MAJOR_DEF);
}

test "DataGrid -> definition builders preserve grid ownership" {
    const no_elem = GridDefinitionNoElem{
        .LIST_DEF = .{ .OWNERSHIP = .OWNED_ALLOCATED },
        .OWNERSHIP = .REGION,
    };
    try testing.expect(no_elem.Grid(u32).IS_REGION);
    try testing.expect(no_elem.with_ownership(.REGION).OWNERSHIP == .REGION);

    const no_list = GridDefinitionNoList{ .OWNERSHIP = .REGION };
    const built = no_list.Grid(.{ .ELEM = u32, .OWNERSHIP = .OWNED_ALLOCATED });
    try testing.expect(built.IS_REGION);
}

test "DataGrid -> lerp sub cell uses region size" {
    const F32_DEF = GridDefinition{
        .LIST_DEF = .{ .ELEM = f32, .OWNERSHIP = .OWNED_ALLOCATED },
    };
    const G = DataGrid(F32_DEF);
    const alloc = testing.allocator;
    var root = G.allocate_new(.new(4, 4), 0, alloc);
    defer root.free(alloc);

    const region = root.get_region(1, 1, 2, 2);
    region.set_cell(0, 0, 1);
    region.set_cell(1, 0, 2);
    region.set_cell(0, 1, 3);
    region.set_cell(1, 1, 4);

    try testing.expectApproxEqAbs(@as(f32, 2.5), region.lerp_sub_cell_implicit(1, 1), 1e-6);
    // Coordinates at/past the region edge must clamp to the region's own size,
    // not the root grid's size.
    try testing.expectApproxEqAbs(@as(f32, 4), region.lerp_sub_cell_implicit(2, 2), 1e-6);
    try testing.expectApproxEqAbs(@as(f32, 4), region.lerp_sub_cell_with_origin_implicit(.TOP_LEFT, 2, 2), 1e-6);
}
