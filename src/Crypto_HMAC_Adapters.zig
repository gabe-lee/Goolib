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

/// A wrapper around `std.crypto.hash.sha3.KMac()` types
/// that forwards the core functionality with a fixed-length mac output
pub fn KMacFixedLen(comptime security_level: u11) type {
    const KMacImpl = std.crypto.hash.sha3.KMac(security_level);
    return struct {
        const Self = @This();
        /// The recommended output length, in bytes.
        pub const mac_length = KMacImpl.mac_length;
        /// The minimum output length, in bytes.
        pub const mac_length_min = KMacImpl.mac_length_min;
        /// The recommended key length, in bytes.
        pub const key_length = KMacImpl.key_length;
        /// The minimum key length, in bytes.
        pub const key_length_min = KMacImpl.key_length_min;
        /// The block length, or rate, in bytes.
        pub const block_length = KMacImpl.block_length;

        /// KMAC options can include a context string.
        pub const Options = KMacImpl.Options;

        kmac: KMacImpl,

        /// Initialize a state for the KMAC function, with an optional context and an arbitrary-long key.
        pub fn init_with_options(key: []const u8, options: Options) Self {
            return Self{ .kmac = KMacImpl.initWithOptions(key, options) };
        }

        /// Initialize a state for the KMAC function.
        pub fn init(key: []const u8) Self {
            return Self{ .kmac = KMacImpl.init(key) };
        }

        /// Add data to the state.
        pub fn update(self: *Self, b: []const u8) void {
            self.kmac.update(b);
        }

        /// Return an authentication tag for the current state.
        pub fn final(self: *Self, out: *[mac_length]u8) void {
            const out_many: [*]u8 = @ptrCast(out);
            return self.kmac.final(out_many[0..mac_length]);
        }

        /// Return an authentication tag for a message and a key, with an optional context.
        pub fn create_with_options(out: *[mac_length]u8, msg: []const u8, key: []const u8, options: Options) void {
            var ctx = Self.initWithOptions(key, options);
            ctx.update(msg);
            ctx.final(out);
        }

        /// Return an authentication tag for an entire message and a key.
        pub fn create(out: *[mac_length]u8, msg: []const u8, key: []const u8) void {
            var self = Self.init(key);
            self.update(msg);
            self.final(out);
        }
    };
}

pub const KMac128Fixed = KMacFixedLen(128);
pub const KMac256Fixed = KMacFixedLen(256);

/// A wrapper around `std.crypto.hash.Blake3`
/// that forwards the core functionality with a required key and
/// fixed-length mac output
pub const Blake3Fixed = struct {
    pub const B3 = std.crypto.hash.Blake3;
    pub const block_length = B3.block_length;
    pub const mac_length = B3.digest_length;
    pub const key_length = B3.key_length;

    b3: B3,

    /// Initialize a state for the Blake3 function.
    pub fn init(key: []const u8) Blake3Fixed {
        var full_key: [key_length]u8 = @splat(0);
        if (key.len <= key_length) {
            @memcpy(full_key[0..key.len], key);
        } else {
            var overlong = B3.initKdf("Goolib Blake3Adapter Overlong Key Hasher", .{});
            overlong.update(key);
            overlong.final(full_key[0..]);
        }

        return Blake3Fixed{ .b3 = B3.init(B3.Options{ .key = full_key }) };
    }

    /// Add data to the state.
    pub fn update(self: *Blake3Fixed, input: []const u8) void {
        self.b3.update(input);
    }

    /// Return an authentication tag for the current state.
    pub fn final(self: *Blake3Fixed, out: *[mac_length]u8) void {
        var out_many: [*]u8 = @ptrCast(out);
        self.b3.final(out_many[0..mac_length]);
    }
};

pub const Blake3Fixed_256 = Blake3Fixed;

pub const Blake2Core = enum {
    S,
    B,
};

/// A wrapper around `std.crypto.hash.Blake2` variants
/// that forwards the core functionality with a required key and
/// fixed-length mac output
pub fn Blake2Fixed(comptime B2_CORE: Blake2Core, comptime out_bits: usize) type {
    const B2 = switch (comptime B2_CORE) {
        .B => std.crypto.hash.blake2.Blake2b(out_bits),
        .S => std.crypto.hash.blake2.Blake2s(out_bits),
    };
    const OverlongB2 = switch (comptime B2_CORE) {
        .B => std.crypto.hash.blake2.Blake2b(512),
        .S => std.crypto.hash.blake2.Blake2s(256),
    };
    return struct {
        const Self = @This();

        pub const block_length = B2.block_length;
        pub const mac_length = B2.digest_length;
        pub const key_length = B2.key_length_max;
        const Salt = @typeInfo(@FieldType(B2.Options, "salt")).optional.child;
        const SALT_LEN = @typeInfo(Salt).array.len;
        const OVERLONG_SALT: Salt = [8]u8{ 'O', 'V', 'E', 'R', 'L', 'O', 'N', 'G' } ++ (@as([SALT_LEN - 8]u8, @splat(0)));
        const Context = @typeInfo(@FieldType(B2.Options, "context")).optional.child;
        const CTX_LEN = @typeInfo(Context).array.len;
        const OVERLONG_CTX: Context = [8]u8{ 'G', 'o', 'o', 'l', 'i', 'b', 0, 0 } ++ (@as([CTX_LEN - 8]u8, @splat(0)));

        b2: B2,

        /// Initialize a state for the Blake2 function.
        pub fn init(key: []const u8) Self {
            var full_key: [key_length]u8 = @splat(0);
            if (key.len <= key_length) {
                @memcpy(full_key[0..key.len], key);
            } else {
                var overlong = OverlongB2.init(.{ .salt = OVERLONG_SALT, .context = OVERLONG_CTX });
                overlong.update(key);
                overlong.final(&full_key);
            }
            return Self{ .b2 = B2.init(.{ .key = full_key[0..] }) };
        }

        /// Add data to the state.
        pub fn update(self: *Self, input: []const u8) void {
            self.b2.update(input);
        }

        /// Return an authentication tag for the current state.
        pub fn final(self: *Self, out: *[mac_length]u8) void {
            self.b2.final(out);
        }
    };
}

pub const Blake2sFixed_128 = Blake2Fixed(.S, 128);
pub const Blake2sFixed_160 = Blake2Fixed(.S, 160);
pub const Blake2sFixed_224 = Blake2Fixed(.S, 224);
pub const Blake2sFixed_256 = Blake2Fixed(.S, 256);
pub const Blake2bFixed_128 = Blake2Fixed(.B, 128);
pub const Blake2bFixed_160 = Blake2Fixed(.B, 160);
pub const Blake2bFixed_256 = Blake2Fixed(.B, 256);
pub const Blake2bFixed_384 = Blake2Fixed(.B, 384);
pub const Blake2bFixed_512 = Blake2Fixed(.B, 512);
