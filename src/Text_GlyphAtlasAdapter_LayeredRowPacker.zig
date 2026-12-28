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
const LayeredRowPackerModule = Root.RectPacker.LayeredRowPackerModule;
const LayeredRowPackerDef = LayeredRowPackerModule.PackerDef;
const LayeredRowPacker = LayeredRowPackerModule.LayeredRowPacker;
const LayeredRowPackedAtlas = LayeredRowPackerModule.LayeredRowPackedAtlas;
const AtlasAdapterModule = Root.Text.GlyphAtlasAdapter;
const AtlasSource = AtlasAdapterModule.GlyphAtlasSource;
const AtlasTypeDef = AtlasAdapterModule.GlyphAtlasAdapterTypeDef;
const AtlasAdapter = AtlasAdapterModule.GlyphAtlasAdapter;
pub const GlyphLocation = AtlasAdapterModule.GlyphLocation;
pub const ReleaseMode = Root.RectPacker.LayeredRowPackerModule.ReleaseMode;
pub const LockKind = Root.Threading.LocksModule.LockKind;
const BitTrackedBlocksPoolModule = Root.Pool.BitTrackedBlocksModule;
const LockMode = BitTrackedBlocksPoolModule.LockMode;
const BackPointStrategy = BitTrackedBlocksPoolModule.BackPointStrategy;
const Rect2 = Root.Rect2.Rect2;
const Vec2 = Root.Vec2.Vec2;
const IdPool = Root.IdPool.SimpleIdPool;
const IdPoolDef = Root.IdPool.IdPoolDef;
const TextCommon = Root.Text.CommonTypes;
pub const HashMapOverrides = LayeredRowPackerModule.HashMapOverrides;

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

pub const FontSourceKind = TextCommon.FontSourceKind;
pub const FontSource = TextCommon.FontSource;

pub const FRect = Rect2(f32);
pub const IRect = Rect2(i32);
pub const FVec = Vec2(f32);
pub const IVec = Vec2(i32);
pub const Vec_26_6 = Vec2(Fixed_26_6);
pub const Vec_16_16 = Vec2(Fixed_16_16);
pub const Fixed_26_6 = TextCommon.Fixed_26_6;
pub const Fixed_16_16 = TextCommon.Fixed_16_16;
pub const YDirection = TextCommon.YDirection;

pub const FontSize = TextCommon.FontSize;
pub const PixelOffset = TextCommon.PixelOffset;
pub const GlyphRasterKey = TextCommon.GlyphRasterKey;

pub const AtlasDef = struct {
    ATLAS_SIZE_TYPE: type,
    OFFSET_SIZE_TYPE: type,
    RASTER_SIZE_TYPE: type,
    RECT_IDX: type = u32,
    ROW_IDX: type = u16,
    LAYER_IDX: type = u8,
    RELEASE_MODE: ReleaseMode = .CLAIM_AND_RELEASE,
    ALLOC_SOURCE: AllocSource = .CACHED_ALLOCATOR_INTERFACE,
    LOCK_KIND: LockKind = .NONE,
    LOCK_ASSERTS: bool = false,
    HOLE_POOL_BACK_STRATEGY: BackPointStrategy = .SORTED_BLOCKS_BINARY_SEARCH,
    HOLE_POOL_SLOTS_PER_BLOCK: comptime_int = 64,
    HOLE_POOL_STATE_UINT: type = usize,
    /// Extra userdata stored on each glyph atlas location
    EXTRA_USERDATA_TYPE: type = void,
    /// Integer type to use for stable IDs for each unique
    /// glyph. This will be stored alongside any `EXTRA_USERDATA_TYPE`.
    /// If `null`, no stable IDs are included/stored
    ///
    /// A stable ID is guaranteed not to change as long as a glyph
    /// exists in the atlas, even when the backing hash-map reallocates.
    /// Ids are recycled when glyphs are removed from the atlas, and
    /// new glyhps eagerly consume free IDs to save memory.
    ///
    /// The use case for this is optimized rendering, where you use the
    /// glyph's stable ID as an index into a GPU storage buffer,
    /// and write the glyph's stable data (such as texture coords)
    /// into that storage buffer, then instead of passing the entire glyph
    /// vertex data for every instance, you just pass the stable ID and
    /// lookup the data in the storage buffer.
    GLYPH_STABLE_ID_TYPE: ?type = null,
    /// An override replacement for `GlyphRasterKey.hash()`
    CUSTOM_HASH: ?fn (GlyphRasterKey) u64,
    /// An override replacement for `GlyphRasterKey.eql()`
    CUSTOM_KEYS_EQUAL: ?fn (GlyphRasterKey, GlyphRasterKey) bool,
    HASH_MAP_OVERRIDES: HashMapOverrides,

    pub fn PACKED_USERDATA(comptime self: AtlasDef) type {
        return struct {
            min_pos_to_pen_pos: Vec2(self.OFFSET_SIZE_TYPE),
            stable_id: if (self.GLYPH_STABLE_ID_TYPE) |ID| ID else void,
            extra: self.EXTRA_USERDATA_TYPE,
        };
    }
    pub fn RETURN_USERDATA(comptime self: AtlasDef) type {
        return struct {
            stable_id: if (self.GLYPH_STABLE_ID_TYPE) |ID| ID else void,
            extra: self.EXTRA_USERDATA_TYPE,
        };
    }

    pub fn PACKER_DEF(comptime self: AtlasDef) LayeredRowPackerDef {
        return LayeredRowPackerDef{
            .SIZE_TYPE = self.ATLAS_SIZE_TYPE,
            .ALLOC_SOURCE = self.ALLOC_SOURCE,
            .HOLE_POOL_BACK_STRATEGY = self.HOLE_POOL_BACK_STRATEGY,
            .HOLE_POOL_SLOTS_PER_BLOCK = self.HOLE_POOL_SLOTS_PER_BLOCK,
            .HOLE_POOL_STATE_UINT = self.HOLE_POOL_STATE_UINT,
            .LAYER_IDX = self.LAYER_IDX,
            .LOCK_ASSERTS = self.LOCK_ASSERTS,
            .LOCK_KIND = self.LOCK_KIND,
            .RECT_IDX = self.RECT_IDX,
            .RELEASE_MODE = self.RELEASE_MODE,
            .ROW_IDX = self.ROW_IDX,
            .USERDATA_TYPE = self.PACKED_USERDATA(),
        };
    }
};

pub fn LayerdRowPackerGlyphAtlas(comptime DEF: AtlasDef) type {
    if (comptime DEF.GLYPH_STABLE_ID_TYPE) |ID| {
        ct_assert_with_reason(Type.type_is_unsigned_int(ID), @src(), "`GLYPH_STABLE_ID_TYPE` must be an unsigned integer type if included, got {s}", .{@typeName(ID)});
    }
    return struct {
        const Self = @This();

        const USE_STABLE_ID = DEF.GLYPH_STABLE_ID_TYPE != null;

        const HASH = if (DEF.CUSTOM_HASH) |FN| FN else GlyphRasterKey.hash;
        const KEY_EQL = if (DEF.CUSTOM_KEYS_EQUAL) |FN| FN else GlyphRasterKey.eql;

        pub const LOCK_ASSERTS = DEF.LOCK_ASSERTS;
        pub const Lock = DEF.LOCK_KIND.lock_type(LOCK_ASSERTS);
        pub const LockIo = DEF.LOCK_KIND.io_type();
        pub const LockInit = DEF.LOCK_KIND.init_lock(LOCK_ASSERTS);
        pub const LockIoInit = DEF.LOCK_KIND.null_io();

        const Atlas = LayeredRowPackedAtlas(GlyphRasterKey, HASH, KEY_EQL, DEF.HASH_MAP_OVERRIDES, DEF.PACKER_DEF());
        const AtlasAllocPassed = Atlas.PassedAlloc;
        const AtlasNilPassedAlloc = Atlas.Alloc.NilPassedAlloc;
        const AtlasAllocInit = Atlas.InitAlloc;
        pub const AtlasIdx = DEF.ROW_PACKER_DEF.IDX;
        pub const AtlasThresholdVal = Atlas.ThresholdVal;

        const IdList = if (USE_STABLE_ID) IdPool(.{
            .ALLOC_SOURCE = Atlas.Alloc.ALLOC_SOURCE,
            .ID_TYPE = GlyphStableId,
            .RELEASE_SAFETY = .CAN_NEVER_RELEASE_AN_ID_THAT_IS_ALREADY_FREE,
        }) else void;
        const IdListInit = if (USE_STABLE_ID) IdList{} else {};

        pub const GlyphStableId = if (USE_STABLE_ID) DEF.GLYPH_STABLE_ID_TYPE.? else void;
        const PackUserdata = DEF.PACKED_USERDATA();
        pub const Userdata = DEF.RETURN_USERDATA();

        pub const AABB = Atlas.AABB;
        pub const Rect = Atlas.Rect;
        pub const PackedRect = Atlas.PackedRect;
        pub const RasterRect = Rect2(DEF.RASTER_SIZE_TYPE);
        pub const GlyphLoc = GlyphLocation(DEF.ATLAS_SIZE_TYPE, DEF.LAYER_IDX, Userdata);
        // pub const PackedAABB = Atlas.PackedAABB;

        /// The atlas that holds the glyph locations
        altas: Atlas = .{},
        /// If stable IDs are included on glyphs, this is a list of free ID's that have been returned to the pool
        stable_id_pool: IdList = IdListInit,

        pub const InitOptions = struct {
            atlas_alloc_init: AtlasAllocInit = Atlas.Alloc.NilInitAlloc,
            atlas_hash_map_init_cap: AtlasIdx = 100,
            atlas_row_packer_init_cap: AtlasIdx = 16,
            atlas_hole_tracker_init_cap: 0,
            atlas_initial_region: Rect,
            atlas_default_height_fit_threshold: AtlasThresholdVal = .threshold_val(0.8, 6),
            io: LockIo = LockIoInit,
        };

        pub fn init(self: *Self, opts: InitOptions) void {
            self.altas.init(opts.atlas_hash_map_init_cap, opts.atlas_row_packer_init_cap, opts.atlas_hole_tracker_init_cap, opts.atlas_initial_region, opts.atlas_default_height_fit_threshold, opts.atlas_alloc_init, opts.io);
        }

        pub fn uninit(self: *Self, atlas_alloc: AtlasAllocPassed) void {
            self.altas.uninit(atlas_alloc);
        }

        /// Return the glyph location for a given glyph raster key, if it already exists in the atlas.
        /// It is intended that this method is queried first before doing any rasteriaization sizing/caluculation
        ///
        /// Glyph locations are always oriented with the 'min_position' of the rect as the top-left corner, with y values increasing
        /// in the downward direction.
        pub inline fn get_existing_glyph_location(self: *const Self, glyph_key: GlyphRasterKey) ?GlyphLoc {
            const hydrated_rect_or_null = self.altas.lookup_rect_if_exists(glyph_key);
            if (hydrated_rect_or_null) |hydrated_rect| {
                return GlyphLoc{
                    .layer = hydrated_rect.layer_idx,
                    .rect = hydrated_rect.rect,
                    .min_pos_to_pen_pos = hydrated_rect.userdata.min_pos_to_pen_pos,
                    .userdata = Userdata{
                        .stable_id = hydrated_rect.userdata.stable_id,
                        .extra = hydrated_rect.userdata.extra,
                    },
                };
            }
            return null;
        }

        /// Return the location of a new atlas location for a given glyph raster key and the raster size that results from the
        /// rasterization process of the key. Strictly speaking, the implementation MAY choose to check whether the glyph key already exists
        /// in the atlas and return that location, but it is intended that `get_existing_glyph_location` is queried first and that result is used
        /// if it exists, and as such it is generally more efficient for an implementation to assume that if this method is called,
        /// the glyph raster key DOES NOT exist in the atlas.
        ///
        /// Glyph locations are always oriented with the 'min_position' of the rect as the top-left corner, with y values increasing
        /// in the downward direction.
        ///
        /// If this returns an error, it means space for the glyph could not be found in the atlas, and/or the atlas does not
        /// have the ability to expand itself to fit the glyph, or some other error occured.
        pub inline fn add_new_glyph(self: Self, glyph_key: GlyphRasterKey, raster_size_rect: RasterRect, raster_rect_y_dir: YDirection, userdata: Userdata) anyerror!GlyphLoc {
            // TODO
        }
    };
}
